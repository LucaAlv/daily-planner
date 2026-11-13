# Plan: Calendar events on Plan, and busy time in the capacity bar

Branch: `claude/plan-calendar-events-ecf9c7` · Base: `main` @ 9d97e15 (calendar
settings and opening a calendar event, #38)

**Status (2026-11-13): planned, waiting for approval.** D3 is answered: all-day
events never count. One question is still open (D2, see "Open questions").
Nothing is built yet.

## Goal

One todo from `docs/TODOS.md` → "3. Review + Plan Tomorrow" → Step 2:

> Calendar events on Plan Tomorrow: Plan Today already shows today's events,
> read-only (plan-today D11). Left: show tomorrow's (`CalendarEventStore`
> caches one day, so widen that), and pass busy spans to both days' capacity
> bars. Busy rule: timed events count unless "Show As: Free"; all-day events
> fill the range only when explicitly busy, tentative or unavailable. Checked
> on the iOS 26 simulator and a Mac with real calendars: subscribed calendars
> report "not supported" (`.unknown`), so holidays don't count, but all-day
> events on calDAV calendars report busy, so one fills the whole bar: decide
> whether the rule should keep that. All-day events end at 23:59:59.

What SPEC says now:

- Step 2: "On today, new blocks start no earlier than now, the timeline shows
  today's calendar events, and the capacity bar counts from now."
- Capacity bar: "Free time is the visible hour range minus calendar events."

So the bar has promised to subtract events since Plan Tomorrow shipped, and
it never has: `DayCapacity` takes `busy:` (plan-tomorrow T4), and every
caller still passes `[]`.

This slice does three things:

1. Plan shows tomorrow's events, as it already shows today's (D1).
2. Both days' capacity bars subtract busy time (D3, D4).
3. The store caches two days instead of one (E1, E2).

Planned in parallel with three other batches, each in its own worktree:
anytime blocks (also edits `Views/PlanDayView.swift`, for a strip with
Remove), review and block-lifecycle fixes, and the evening reminder (likely
edits `Views/SettingsView.swift`). This slice keeps its edits in those two
files local to events, capacity and one footer string (R5).

### Not in this slice (stay unchecked)

- **The 14-day accuracy factor next to the capacity bar.** It should keep
  waiting; see "The accuracy factor" below.
- **A per-calendar "counts as busy" option.** Only if R2 or the all-day
  answer turns out to need one.
- **A different look for free events.** They draw like busy ones (R4).
- **Anytime blocks on Plan.** The anytime batch owns them.

## Constraints from the repo

- **Tests are hostless.** `DailyPlannerTests` compiles only `Models` and
  `Support`, so the busy rule and the cache's eviction go in Support,
  Foundation-only, like `DayEvents` and `CalendarSelection`. The EventKit
  mapping in `CalendarEventStore` stays untested, as now.
- **`events(on:)` is synchronous and called from `body`.** Today fetches in its
  body so the all-day row is there at the first layout, before the scroll to
  now (`TodayView.swift`). Plan's all-day row sits above its timeline too, so
  the same holds there.
- **Fetch cost.** PR #22 measured, on the Intel Mac in a debug build with real
  calendars: 72.6 ms for the first fetch, 3.8–16.5 ms after. That's why the
  fetch stayed synchronous.
- **`DayCapacity` already merges.** `busyMinutes(_:within:)` clips each span
  to the range (and to `from` on today), sorts, and sums the union. It's
  tested (`overlappingBusySpansAreMerged`, `busySpansAreClippedToTheRange`,
  `busyTimeBeforeFromDoesntCount`). Nothing in it changes.
- **The capacity range is the Settings range,** unwidened. Events outside it
  don't count, which is what "visible hour range" means.
- **Hidden calendars, cancelled events and declined invitations** never reach
  `events(on:)`, so they don't count either, with no new code.
- **P, the planned day, is a date** (plan-today D3). It keeps its date across
  midnight and is clamped to today or tomorrow. So the app only ever asks the
  store for two days at a time: today (the Today tab) and P.
- **`-seedEvents`'s stub** returns the same fixed events for every day and lets
  `DayEvents` drop those off the day. Its samples are all on the launch day,
  so tomorrow shows none until E5.
- **Pregate** runs the macOS test build on any `DailyPlanner/**` change, so
  batch the view edits (as plan-today did).

## Decisions

D2 is an open question for you. D3's all-day half was answered on
2026-11-13 (A). The rest follow from the todo, the SPEC or earlier plans.

- **D1: Plan shows the planned day's events on both days.** Tomorrow gets
  what Plan Today already has: timed events in the lane, all-day events in the
  row above the capacity bar, read-only. The "Nothing planned for tomorrow"
  hint hides behind visible events, as it already does on today (it would run
  into them).

- **D2: Events on Plan open on tap, on both days.** *(Open question 1.)*
  Pass `opensEvents: true` to `DayTimeline` and `AllDayEventsRow`, as Today
  does: the same read-only popover on the Mac and iPad, a sheet on iPhone.
  calendar-settings D5 left Plan untappable "until that todo decides", and
  plan-today said Plan Today picks it up once both had merged. They have.
  - Why: on Plan you're deciding what fits around the meeting, and its
    details (where it is, the agenda) are what you'd check. Today and Plan
    drawing the same event but only one opening it reads as a bug.
  - Cost: two arguments, plus R6 (drops over a tappable event).
  - Recommended: yes.

- **D3: The busy rule.** *(The all-day half was answered on 2026-11-13: A,
  never count.)*

  | Event | Counts as busy? |
  | --- | --- |
  | Timed, Show As Busy, Tentative or Unavailable | Yes, its minutes on the day |
  | Timed, Show As Free | No |
  | Timed, "not supported" (`.unknown`: subscribed calendars) | Yes (R2) |
  | Timed, covering the whole day (a multi-day event's middle day) | Yes, the whole day |
  | Zero-length (start = end) | No: it takes no time |
  | All-day | **No**, whatever its Show As |

  **The all-day question.** The todo's rule fills the whole range for an
  all-day event that's busy, tentative or unavailable. PR #22's facts: holidays
  (subscribed) report "not supported", so they wouldn't count, but personal
  all-day events on calDAV calendars (iCloud) report busy. So "Sam's visit" or
  "Trash day" on your own calendar would leave "0m free" and turn the bar amber
  whenever anything is planned.

  The options, with A chosen:

  - **A. All-day events never count.** *(Chosen.)* One rule you can say
    in a sentence: "Timed events take free time unless shown as Free; all-day
    events never do." Personal all-day events are mostly markers (a visit, a
    trip, a deadline, a birthday dinner), not hours you can't work in. A bar
    that zeroes on every marker teaches you to ignore it. The all-day row sits
    right above the bar, so the event is still in view while you plan.
    - Cost: a real all-day commitment (an all-day workshop, a vacation
      entered as all-day) doesn't reduce free time. Enter it with times if you
      want it to count.
    - Cost: a timed event covering the whole day still counts, and it's drawn
      in the all-day row (that's where `DayEvents` puts it, so it doesn't take
      a lane column over the whole range). It's rare, and counting it keeps
      one event behaving the same on all its days: its first and last days
      count from the lane.
  - **B. Keep the todo's rule.** *(Rejected.)* Busy, tentative and unavailable all-day events
    fill the range. Holidays don't. The way out for a marker is Show As: Free
    on each event. Apple Community threads report that iCloud events often
    don't offer Show As, especially in the Mac Calendar, and that the default
    for all-day events varies by OS version. So for iCloud calendars the only
    reliable way out would be hiding the calendar in Settings, which also
    hides its events.
  - **C. Only "unavailable" all-day events count.** *(Rejected.)* That's Exchange or
    Outlook's Out of Office: an explicit choice, unlike calDAV's default busy.
    iCloud and most calDAV calendars never report it, so in practice this is A
    plus a rule you'd rarely see. And for a personal planner, "out of the
    office" doesn't mean "no time for your own tasks".

- **D4: How busy time adds up.**
  - **Overlapping events count once.** 09:00–10:00 and 09:30–11:00 are 2h
    busy, not 2h 30m. That's `DayCapacity`'s union, unchanged. Blocks still
    count in full when they overlap each other ("two overlapping hours of
    tasks are still two hours of work").
  - **Blocks don't free up event time.** A block planned during a meeting
    counts as planned, and the meeting still reduces free time, so the bar
    shows the conflict. That's SPEC's "free = range minus events", and free
    has never subtracted planned work.
  - **Spans are the lane's spans:** wall-clock minutes from
    `DayEvents.Timed`, clipped to the day. An event from 22:00 to 01:00 counts
    22:00–24:00 on its first day and 00:00–01:00 on the next. DST days use
    wall-clock minutes, as the lane and blocks do.
  - **Clipped to the Settings range** and, on today, to now (D10 of
    plan-today): a meeting that's half over counts its remaining half.

- **D5: The bar's wording doesn't change.** "6h 30m planned · 9h free" now
  means free after events. No "(3h events)" breakdown and no new VoiceOver
  text. The events are drawn right below it.

- **D6: Settings says events count.** The Calendars footer ends "Calendars
  turned off here don't show on Today." It becomes "Calendars turned off here
  don't show on Today or Plan, and don't count against free time." (the note
  calendar-settings left for this todo). The Timeline footer ("the hours the
  capacity bar counts as free") stays.

### Engineering decisions (not product calls)

- **E1: A two-day cache, least recently used out.** A new Foundation-only
  `CalendarEventCache` in `Support/` holds events by start of day, at most two
  days. Asking for a day marks it used; storing a third day drops the one used
  longest ago.
  - Why two: the app only ever shows today and P (see Constraints). With one
    day, the Today tab and Plan Tomorrow would evict each other on every
    redraw and refetch each time, and two Mac windows would make it worse.
  - Why least recently used: at midnight the old today lingers until the new
    tomorrow is first asked for, and it's the one evicted then. No clock in
    the store: views pass the day, as now.
  - Rejected: one two-day fetch window. The window's start would have to
    follow whichever view asks first, and around midnight Today and Plan can
    ask for days on either side of it.
  - Rejected: a dictionary that only grows. Every `EKEventStoreChanged` would
    refetch every day ever shown.
- **E2: When the store fetches.**

  | What happens | What the store does |
  | --- | --- |
  | A view asks for a cached day | Returns it, no fetch |
  | A view asks for another day (launch, Plan's switch to Tomorrow, the first redraw after midnight, the 18:00 flip on activation) | Fetches that day synchronously, caches it, drops the older day past two |
  | `EKEventStoreChanged`, foreground (`refresh()`) | Refetches each cached day (at most two). Bumps `revision` once if any changed |
  | Time zone change | Clears the cache and bumps `revision`; views ask again with their new day starts. (Now it refetches the old day's start, which is wrong for a moment.) |
  | Calendar shown or hidden in Settings, access changes | Clears the cache, as now |
  | Midnight | Nothing: `DayClock` moves `today`, views ask for the new days, and a miss fetches. P keeps its date, so Plan on Tomorrow at 23:50 asks for the same day at 00:10 (now labelled Today), which is already cached |

  `revision` stays one counter for both days. A change to tomorrow redraws
  Today too, which then compares equal `DayEvents` and draws nothing new. Per
  day revisions aren't worth it for two days.
- **E3: The fetch stays synchronous.** The first switch to Tomorrow fetches in
  `PlanDayView`'s body, like Today's first fetch, so the all-day row is there
  at the first layout. Later switches hit the cache. The DEBUG fetch log
  already prints each fetch's time; check the first switch with it (R1).
- **E4: The busy rule lives in `DayEvents`.** A `busy: [Range<Int>]` property
  next to `timed` and `allDay`, built from the same classification, so the lane
  and the bar can't disagree about where an event is. `PlanDayView` passes
  `dayEvents.busy` to `DayCapacity` on both days. It's the lane's spans that
  aren't free and aren't zero-length, plus `0..<1440` for each whole-day timed
  event that isn't free. All-day events never add a span.
- **E5: `-seedEvents` gets tomorrow.** `SampleEvents.events(now:)` adds events
  on the day after `now`, at fixed times, chosen so the bar reads a round
  number (Settings range 06:00–24:00, 18h):
  - "Standup" 09:30–10:00, busy (30m)
  - "Dentist" 11:00–12:00, Home, busy (1h)
  - "Design review" 14:00–15:00 and "1:1 with Alex" 14:30–15:30, busy,
    overlapping (1h 30m once merged)
  - "Gym" 07:00–08:00, free (doesn't count)
  - "Sam's visit", all-day, Home, **busy** (doesn't count: all-day, like a
    real iCloud one)
  - "Founders' Day", all-day, Holidays, `.unknown` (doesn't count)

  Tomorrow reads "Nothing planned · 15h free".
  `allDayEvent` gains an `availability` parameter (default `.free`, so existing
  callers don't change).
- **E6: Delete the DEBUG calendar-facts log.** `logCalendarFactsOnce` and its
  helpers in `CalendarEventStore` exist to inform this decision. The facts are
  in PR #22 and in D3, so the log goes. The fetch timing log stays (E3).
  Stale comments go with it: `CalendarEvent.Availability`'s "Kept for Plan
  Tomorrow's busy minutes", the store's "One day is enough for Today", and
  `PlanDayView`'s "Tomorrow shows none yet".

## Design

```
CalendarEventStore.events(on: day)
   └─ cache hit? ── yes ─► events
          └─ no ─► fetch(day) ─► cache.store(events, on: day)   (drops the older day past two)

PlanDayView(day: P)                      P is today or tomorrow
   dayEvents = DayEvents(events: store.events(on: P), on: P)
   ├─ allDayRow:   AllDayEventsRow(events: dayEvents.allDay, opensEvents: true)   (D2)
   ├─ capacityBar: DayCapacity(planned: …, hours: settings, busy: dayEvents.busy, from: nowMinute on today)
   └─ timeline:    DayTimeline(… events: dayEvents.timed, opensEvents: true)       (D2)
```

`CalendarEventCache` (sketch; names may change in implementation):

```swift
nonisolated struct CalendarEventCache: Equatable, Sendable {
    static let capacity = 2
    /// A cached day's events; marks the day used.
    mutating func events(on day: Date) -> [CalendarEvent]?
    /// Caches a fetched day, dropping the least recently used past `capacity`.
    mutating func store(_ events: [CalendarEvent], on day: Date)
    /// Replaces a refetched day without marking it used. True if it changed.
    mutating func update(_ events: [CalendarEvent], on day: Date) -> Bool
    var days: [Date] { get }
    mutating func removeAll()
}
```

### `PlanDayView` hunks (kept local, R5)

- `dayEvents`: drops the `isToday ? … : []` guard, and its comment.
- `capacity(nowMinute:)`: `busy: dayEvents.busy` in both `DayCapacity` calls.
- `allDayRow` and `timeline`: `opensEvents: true` (if D2 is yes).
- The type's doc comment: events on both days.
- Previews: "Tomorrow, events" (the E5 samples, so the bar reads 15h free),
  and the "Today, events" preview's bar now subtracts what's left of the
  events after 14:00.

## Files

| File | Change |
| --- | --- |
| `Support/CalendarEventCache.swift` | New: the two-day cache (E1) |
| `Support/CalendarEvent.swift` | `DayEvents.busy` (D3, E4); the `Availability` comment |
| `Services/CalendarEventStore.swift` | The cache, refetch of each cached day, time zone clears (E2); facts log removed (E6) |
| `Support/SampleEvents.swift` | Tomorrow's samples; `allDayEvent(availability:)` (E5) |
| `Views/PlanDayView.swift` | The hunks above |
| `Views/SettingsView.swift` | The Calendars footer (D6) |
| `DailyPlannerTests/CalendarEventCacheTests.swift` | New (see Tests) |
| `DailyPlannerTests/CalendarEventTests.swift` | Busy-rule cases |
| `DailyPlannerTests/DayCapacityTests.swift` | Events into capacity, end to end |
| `docs/SPEC.md`, `docs/TODOS.md` | See "Docs" |

The new files need `xcodegen generate`. Not touched: `DayCapacity`,
`CapacityBar`, `DayTimeline`, `EventView`, `TodayView`, `PlanView`,
`DailyPlannerApp`.

## Steps

One commit per step.

1. **Support, test first.** `CalendarEventCache` and `DayEvents.busy` with
   their tests.
2. **Store.** The cache, the refetch of each cached day, the time zone clear,
   and E6's deletions.
3. **Plan and samples.** The `PlanDayView` hunks, E5's samples, previews.
4. **Docs.** The Settings footer, SPEC, TODOS, and a status line at the top
   of this plan.
5. **Verify.** `xcodegen generate && xcodebuild test -scheme DailyPlanner
   -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`, the iOS simulator
   build, then the manual checks below.

## Tests

Hostless, in `DailyPlannerTests`. Busy-rule fixtures use the fixed
Europe/Berlin calendar `CalendarEventTests` already builds.

- **`DayEvents.busy`** (`CalendarEventTests`):
  - A busy timed event counts its span; one shown as Free doesn't.
  - Tentative, unavailable and `.unknown` timed events count (parametrised).
  - An event crossing midnight counts from 00:00 on its second day, and to
    24:00 on its first.
  - A whole-day timed event counts `0..<1440`.
  - A zero-length event doesn't count.
  - All-day events never count, for every availability and for both end
    conventions (next midnight and 23:59:59).
  - On the spring-forward day, busy spans equal the lane's spans.
- **Capacity from events** (`DayCapacityTests`): the E5 day (two overlapping
  meetings, a free one, an all-day busy one, a holiday) reads 15h free.
  On today at 14:00, a 13:30–14:30 meeting counts 30 minutes.
- **`CalendarEventCacheTests`** (new):
  - A stored day is returned; an unknown day is nil.
  - A third day drops the least recently used: store A, store B, read A,
    store C, and B is gone while A and C stay.
  - `update` returns false for equal events, true for changed ones, and
    doesn't change which day goes next.
  - `days` lists the cached days; `removeAll` empties it.

Not unit-tested, since there's no host: the store's wiring of the cache to
EventKit and notifications, and the views. The checks below cover them.

## Manual verification

**iPhone 17 Pro simulator with `-seedEvents`:**

- Plan on Tomorrow shows E5's events in the lane and the all-day row, and the
  bar reads "Nothing planned · 15h free". Dropping a 1h task makes it
  "1h planned · 15h free".
- Switching to Today and back shows each day's events with no visible hitch.
  The DEBUG log shows one fetch for the first switch and none after (E3).
- Plan Today's bar drops by the busy minutes still ahead of now.
- Turning Home off in Settings removes the Dentist from the lane and adds 1h
  to tomorrow's free time.
- Tapping an event on either day opens the details sheet (D2). A backlog drop
  over an event still lands on that slot (R6). A block drag across the lane
  still works.
- The Calendars footer reads the new text.

**Mac with real calendars:**

- On a day with a known meeting, free time drops by its length. A personal
  all-day event doesn't change the bar, and neither does a holiday.
- An event added or moved in Calendar.app updates the lane and the bar on
  Plan Tomorrow without a relaunch, while the Today tab stays right (both
  cached days refetch).
- Two windows, one on Today and one on Plan Tomorrow: no repeated fetches in
  the log while both are open.
- Clicking an event on Plan opens the popover beside it (D2).
- Optional, by setting the Mac's clock: leave Plan on Tomorrow at 23:58 and
  cross midnight. The switch reads Today with the same date and events; then
  switch to Tomorrow, which fetches the new day.

## Risks

- **R1: The first switch to Tomorrow fetches in the body.** Up to about 16 ms
  after launch on the Intel Mac, more on a slow device. If it shows as a
  hitch, fetch tomorrow right after today's first fetch (still synchronous,
  but at launch instead of at the tap), or move both to one two-day fetch.
- **R2: Subscribed timed events count.** "Not supported" reads as busy for
  timed events, so a subscribed sports-fixtures or shared team calendar takes
  free time. The remedy now is turning it off in Settings, which also hides
  it. If that's missed: the per-calendar "counts as busy" option
  (`CalendarEvent.calendarID` makes it possible).
- **R3: Unanswered invitations count.** They show on the timeline and report
  busy or tentative. Declining one frees the time. Accepted.
- **R4: Free events look like busy ones.** A lane full of grey events next to
  a bar that still shows free time may puzzle. If it does, a follow-up gives
  free events a lighter or outlined style, on Today too.
- **R5: Merging with the parallel batches.** The anytime batch edits
  `PlanDayView` (its strip with Remove likely sits next to `allDayRow` in the
  same stack); the evening reminder may edit `SettingsView`. This slice's
  hunks are the ones listed above; whoever merges second rebases. A note for
  the anytime session is in the shared notes folder.
- **R6: Drops over a tappable event.** Today has tappable events but no
  drops; Plan has drops but untappable events. On iOS the event loses
  `.allowsHitTesting(false)` when it opens, so check that a backlog drop over
  an event still reaches the timeline's drop delegate, and that a tap-and-hold
  on an event doesn't start a drag. If it breaks, keep Plan's timed events
  untappable and open only the all-day row.
- **R7: Whole-day timed events count from the all-day row** (the second cost
  under D3's A). Rare. If it confuses, count them only on the days they're in the
  lane.

## Docs

**`docs/SPEC.md` § 3, Step 2:**

- "On today, new blocks start no earlier than now, the timeline shows today's
  calendar events, and the capacity bar counts from now." becomes "The
  timeline shows the day's calendar events, read-only; tap one for its
  details. On today, new blocks start no earlier than now, and the capacity bar
  counts from now."
- Capacity bar: "Free time is the visible hour range minus calendar events:
  timed events count unless shown as Free, all-day events don't, and
  overlapping events count once."

**`docs/TODOS.md`:** tick "Calendar events on Plan Tomorrow". Add, under Step
2, the follow-ups this slice leaves: R4's free-event style, and R2's
per-calendar option, each only "if missed in daily use".

## The accuracy factor (not in this slice)

The todo "Capacity bar: show the 14-day accuracy factor next to it" should
keep waiting, as it says:

- **Its blocker isn't touched here.** Untouched confirms record the planned
  time and read 1.0× (review-day-summary P1). Until it's clear how many done
  blocks are confirmed at the default, the factor may just echo the plan.
- **The bar's free time changes in this slice.** Judge the corrected free
  number for a while before scaling the planned side. Changing both at once
  makes it hard to tell which one is off.
- **History is short.** The day summary shipped in #27, so the 14-day window
  is barely full.
- **Same code.** It would edit `DayCapacity` and `CapacityBar`, which this
  slice leaves alone. Doing it after avoids a three-way merge with the anytime
  batch in `PlanDayView`.

What would unblock it: two weeks of reviews with this bar, then a count of
done blocks whose actual time equals the planned time in the window. If most
do, the confirm's default needs rethinking before the factor means anything.

## Open questions

1. **Events on Plan open on tap (D2).** Yes, as on Today (recommended), or
   leave Plan's events untappable.

## Answered questions

1. **All-day events and free time (D3),** answered on 2026-11-13: A, all-day
   events never count, whatever their Show As. B (the todo's rule, under which
   iCloud all-day events would fill the bar) and C (only Out of Office) were
   rejected.
