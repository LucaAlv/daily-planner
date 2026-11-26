<!-- /autoplan restore point: "/Users/luca/Projects/daily-planner/.claude/worktrees/plan-calendar-events-ecf9c7/.gstack/tmp/autoplan/claude-plan-calendar-events-ecf9c7-autoplan-restore-20261113-204927.md" -->
## URGENT, outside this plan

None.

## Implementation plan
# Plan: Calendar events on Plan, and busy time in the capacity bar

Branch: `claude/plan-calendar-events-ecf9c7` · Base: `main` @ 9d97e15 (calendar
settings and opening a calendar event, #38)

**Status (2026-11-15): built, the PR is open.** Not run by the agent that built it: Step 2b's one-off check on the Mac with real calendars (E6, which gates shipping) and the manual checks under "Manual verification". Approved on 2026-11-14. D3 is answered: all-day
events never count. At /autoplan's first gate you took every recommendation
(`rec`): the taste calls stand (D2, D7, D8, D9 and D3's whole-day rule),
capacity hours become a TODO for a later slice (R8, uc1b), and free events
get their own look in this slice (D10, uc2b). The eng review ran again on
those changes, and at the second gate you approved the plan (`rec`: d10 a,
p1 a). See "Answered questions".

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

This slice does four things:

1. Plan shows tomorrow's events, as it already shows today's (D1), and
   events on Plan open on tap (D2).
2. Both days' capacity bars subtract busy time (D3, D4), and Add to … steps
   over busy events (D7).
3. The store caches two days instead of one (E1, E2).
4. Free timed events look different from busy ones, on Today and Plan (D10).

Planned in parallel with three other batches, each in its own worktree:
anytime blocks (also edits `Views/PlanDayView.swift`, for a strip with
Remove), review and block-lifecycle fixes, and the evening reminder (likely
edits `Views/SettingsView.swift`). This slice keeps its edits in those two
files local to events, capacity, Add to …'s placement (D7) and one footer
string (R5).

### Not in this slice (stay unchecked)

- **The 14-day accuracy factor next to the capacity bar.** It should keep
  waiting; see "The accuracy factor" below.
- **A per-calendar "counts as busy" option.** Only if R2 turns out to need
  one.
- **Capacity hours apart from the timeline's visible hours.** A TODO for a
  later slice (R8; you chose it at the gate, uc1b).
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
  `DayEvents` drop those off the day. Its samples sit on the launch day (late
  in the evening, the free "Lunch with Sam" can spill past midnight), so
  tomorrow shows next to nothing until E5.
- **Pregate** runs the macOS test build on any `DailyPlanner/**` change, so
  batch the view edits (as plan-today did).

## Decisions

D2, D7, D8, D9 and D3's whole-day rule were taste calls; you confirmed them
at the gate on 2026-11-14. D10 is the User Challenge you accepted there.
D3's all-day half was answered on 2026-11-13 (A). The rest follow from the
todo, the SPEC or earlier plans.

- **D1: Plan shows the planned day's events on both days.** Tomorrow gets
  what Plan Today already has: timed events in the lane, all-day events in the
  row above the capacity bar, read-only. Currently the "Nothing planned" hint
  hides behind visible events on both days (`PlanDayView`'s overlay), because
  it would run into them. On Plan that also hides "Drag a task from the backlog
  onto the timeline." on any day with events, which is most days. *(Decided
  by the /autoplan design review, C7:)* on Plan, on both days, the hint shows
  whenever the day has no committed blocks, events or not. When the event lane
  is reserved, it centres in the blocks column, so it never runs into events;
  that column is empty whenever the hint shows. *(Geometry from the /autoplan
  eng review:)* the column is the one `DayTimeline` lays blocks out in: inset
  on the leading side by the hour gutter, and split from the lane by
  `EventLane.areas(width:gap:)` applied to the same content width. That width
  comes from one new function, `TimelineStyle.contentWidth(_:gutterWidth:)`,
  which `DayTimeline.areas(of:width:)` then calls in place of its own formula
  (a one-line code hunk). Its input is the width inside the timeline's
  leading inset, which is what `DayTimeline` measures (its `GeometryReader`
  sits inside `.padding(.leading, TimelineStyle.leadingInset)`). The overlay
  sees the whole timeline, so it passes its width minus `leadingInset` and
  places the hint at `leadingInset + gutterWidth + gutterSpacing`, as
  `frame(span:slot:in:)` places blocks. On a Mac set to always show scroll
  bars the overlay is also about 15pt wider than the scroll content; the
  hint's own padding (16pt) absorbs that, so it still clears the lane.
  *(Corrected by the eng review's second pass.)* The hint follows the timeline's Dynamic Type cap,
  as `AnytimeStrip` and `AllDayEventsRow` do: a wrapper applies
  `.dynamicTypeSize(...DynamicTypeSize.accessibility1)` and the content reads
  the gutter as `@ScaledMetric(relativeTo: .caption)`. This slice owns when
  and where the hint shows; its text belongs to the anytime batch (its D14),
  so the copy stays as it is here. The Today tab keeps its current overlay.
  While a placement waits for its estimate (`pendingDrop != nil`), the hint
  hides, since the waiting ghost sits in that column; Cancel brings it back.
  A live drag's hover ghost can still pass under the hint, as it already
  does on a day without events: `PlanDayView` can't see the timeline's
  hover (the `dragged` ghost survives a cancelled drag), and a hover
  callback from `DayTimeline` belongs after the anytime batch's PR 2 drop
  rework (a TODO). *(Codex, eng review's second pass; a taste call,
  confirmed at the second gate, d10 a.)*

- **D2: Events on Plan open on tap, on both days.** *(Auto-decided yes by
  /autoplan as a taste call; confirmed at the gate, d1 a.)*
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
  | Timed, covering the whole day (a multi-day event's middle day) | No: it sits in the all-day row (taste call, see below) |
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
    - What counts is what the lane draws: a timed event covering the whole
      day sits in the all-day row (that's where `DayEvents` puts it, so it
      doesn't take a lane column over the whole range), so it doesn't count
      either. A multi-day timed event (a trip, a conference) then counts on
      its first and last days, where the lane draws it, and not on the days
      between. *(Changed by the /autoplan CEO review as a taste call: the
      rule matches what you see, protects multi-day markers the way A
      protects all-day ones, and drops a code branch. The earlier version
      counted those middle days in full.)*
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
    counts as planned, and the meeting still reduces free time. That's SPEC's
    "free = range minus events", and free has never subtracted planned work.
    The bar only turns amber when the total planned exceeds free time; it
    can't see that one block sits on a meeting, or that free time is split
    into gaps too short for a long task. A marker on blocks that overlap a
    busy event is a follow-up TODO (Docs).
  - **Spans are the lane's spans:** wall-clock minutes from
    `DayEvents.Timed`, clipped to the day. An event from 22:00 to 01:00 counts
    22:00–24:00 on its first day and 00:00–01:00 on the next. DST days use
    wall-clock minutes, as the lane and blocks do.
  - **Clipped to the Settings range** and, on today, to now (D10 of
    plan-today): a meeting that's half over counts its remaining half.

- **D5: The bar's wording doesn't change.** "6h 30m planned · 9h free" now
  means free after events. No "(3h events)" breakdown and no new VoiceOver
  text. The events are drawn right below it. The one exception is D8.

- **D8: The bar says when calendar events can't count.** *(Added by the
  /autoplan CEO review as a taste call.)* Without full calendar access the
  store returns no events, so free time would read as if the calendar were
  empty. When `CalendarEventStore.access` is anything but `.granted` (not
  asked, denied, add-only or restricted), the capacity bar shows a note on
  its own line below the capsule, in `.footnote` and `.secondary`, never
  amber, even over capacity: "Calendar events not counted. Allow access in
  Settings." when access can be granted (not asked, denied, add-only), and
  "Calendar events not counted: calendar access is restricted." when it
  can't. VoiceOver hears it as a separate sentence after the value. The text
  comes from a new `CalendarAccess.capacityNote: String?` (nil when granted),
  next to `explanation`, so it's tested hostless. Not tappable: Settings
  explains each state and offers its action. *(The cause and the fix in the
  text were added by the /autoplan DX review.)* With access, and in previews without a store,
  nothing changes. `CapacityBar` gains one optional note parameter; the style
  values go in `PlanStyle`. *(Wording and placement decided by the /autoplan
  design review.)*

- **D9: VoiceOver says "free" on free events.** *(Reopened from a deferral by
  the /autoplan CEO review as a taste call.)* Free events now behave
  differently (they don't count, and D7 doesn't step over them), so
  `EventContent`'s accessibility label adds "free" for `.free` timed events,
  on Today and Plan alike, after the times: "Gym, 07:00 to 08:00, free,
  calendar event, Home". Busy events get no extra word. All-day events don't
  get it: under D3 they never count and never push a task, whatever their
  Show As, so "free" would tell nothing. *(Scope narrowed by the /autoplan
  design review.)* Sighted users get the same cue from D10.

- **D10: Free timed events look different.** *(A User Challenge from the
  /autoplan design review, accepted at the gate as uc2b.)* On Today and
  Plan, a timed event shown as Free (`availability == .free`, the same test
  as D9's word) is drawn with half the busy fill and a dashed 1pt outline in
  place of the hairline; the calendar's colour bar and the title stay as
  they are. So a sighted user sees why Add to … lands on the free Gym but
  steps over the Standup. Busy, tentative, unavailable and `.unknown` events
  keep today's look. All-day events don't change: under D3 they never count,
  whatever their Show As.
  - `EventFill` gains `isFree: Bool = false`. The all-day row keeps the
    default; `DayTimeline`'s one `EventFill(color:)` call passes
    `isFree: placement.event.event.availability == .free` (one code line).
  - Tokens in `TimelineStyle`, next to `eventFill`:
    `eventFreeFill(in:)` (`.secondary` at 0.05 light, 0.1 dark, half of
    `eventFill`), `eventFreeStrokeWidth = 1` and `eventFreeDash: [CGFloat] =
    [4, 3]`. The dashed outline is drawn in `.secondary`, a hierarchical
    style, so it gets darker under Increased Contrast with no extra code.
  - No hostless test: it's a view branch on one enum case, which D9's
    label shares; the previews and the contrast check below cover it.

- **D6: Settings says events count.** The Calendars footer ends "Calendars
  turned off here don't show on Today." It becomes "Calendars turned off here
  don't show on Today or Plan, and don't count against free time." (the note
  calendar-settings left for this todo). The Timeline footer ("the hours the
  capacity bar counts as free") stays.

- **D7: "Add to …" steps over busy events.** *(Added by the /autoplan CEO
  review as a taste call; confirmed at the gate, d2 a and d3 a.)* Add to Today
  and Add to Tomorrow, the path without a drag and the one VoiceOver uses,
  still start after the day's last block (or at the range start, or now's line
  on today). If that slot overlaps a busy event, the task moves past it, until
  it fits before the end of the placement bounds. If nothing fits, it keeps
  the current placement after the last block, overlapping the event. Exactly,
  with `(lower, upper) = dayBounds(bounds)` and
  `length = BlockLength.clamped(minutes)`:
  1. The candidate is `max(firstLine(atOrAfter: latest block end), lower)`, or
     `lower` with no blocks. The bounds are the ones `startMinute` already
     builds (`placementBounds`: widened for stray blocks, and starting at
     now's line on today), so the candidate starts no earlier than the
     current placement would (late at night, `placementBounds` and step 4's
     `endingByMidnight` can still start a task before now, as they do now).
  2. While `candidate..<candidate + length` overlaps a span in `avoiding`,
     move the candidate to `firstLine(atOrAfter:)` that span's end (at or
     after, so back-to-back events chain; an off-grid end snaps up to the
     next line).
  3. If `candidate + length <= upper`, return the candidate.
  4. Otherwise return the current result, `clampedStart` and
     `endingByMidnight` included.

  With no busy spans, step 1's candidate is exactly the current result
  whenever it fits, so every existing `appendedStart` case is unchanged. Cite
  it as "plan-calendar-events D7" in code and tests: plan-today's D7 is
  already cited in `BlockDrag` and `PlanDayView`.
  - Why: once tomorrow's meetings are drawn, Add to Tomorrow would put a task
    on top of the 09:30 standup, and a VoiceOver user wouldn't know.
  - Busy means D3's busy spans: free events and all-day events never push a
    task.
  - Drops don't change: a drop lands where you drop it, even on a meeting.
    Blocks still never avoid each other ("overlaps are intentional").
  - The contract stays "append": it never reaches back into an earlier gap,
    so blocks added in a row stay in order. Finding the first free slot
    anywhere was considered and left out (it reorders what you add).
  - Every Add to … on Plan posts a VoiceOver announcement, since D7 can now
    land a task well past the previous one: "Read chapter 4 added to Tomorrow
    at 10:00" ("Today" on today; times formatted with `TimelineHours.label`,
    as `BlockView`'s "Moved to …"). When step 4's fallback places it over
    busy events, it names the first one it overlaps: "… added to Tomorrow at
    16:00, overlapping Design review", or "… overlapping Design review and 1
    more". Only busy events are named. For a task without an estimate, the
    announcement comes after the estimate prompt resolves; a cancelled prompt
    announces nothing. *(Added by the /autoplan CEO review; extended to every
    add by the design review. The "<title> added to Tomorrow" prefix is the
    anytime batch's E15 text for the same action, so the merged branches post
    one announcement, not two (eng review, R5).)*
  - The announcement is posted only when `editing.plan(…)` returns `true`
    (the branch that already does `planned += 1`). When it returns `false`
    (`Todo.plan` refused, or the save threw and was rolled back), VoiceOver
    hears "Couldn't add <title>. It's still in the backlog." when the task is
    still in `backlog` right after (a rolled-back save: retrying is safe, and
    the cause is already logged), and just "Couldn't add <title>." when it
    isn't: `Todo.plan` also refuses a task planned or closed meanwhile, say
    in another window while the estimate prompt was open, and then it's no
    longer in the backlog. *(Added by the /autoplan DX review; the second
    variant from Codex in the eng review's second pass.)* If the anytime
    batch's `EditResult` (its E13) lands first,
    `.saved` is success, `.unchanged` is the failure, and `.unsaved` adds its
    ", not saved yet"; `PlanAnnouncement` builds all three (R5). *(Eng
    review, second pass.)*
  - Both are posted at high priority, as `BacklogView.announceSaveFailure`
    does: the added task's backlog row disappears and takes VoiceOver focus
    with it, which cuts a default-priority announcement off. `place` builds
    the text only for an add (`minute == nil`; drops stay silent). With an
    estimate, it posts right after `editing.plan` returns. Through the
    estimate prompt, it stores the text, success or failure alike, in
    `@State pendingAnnouncement: String?` and the sheet's `onDismiss` posts
    and clears it, because a dismissing sheet also cuts announcements off;
    the anytime batch's E15 plans the same mechanism. `place` gets an
    explicit `viaPrompt: Bool` from its two callers (`schedule` passes
    `false`, the prompt's `onConfirm` `true`) rather than inferring it from
    `pendingDrop`, which `onConfirm` clears right after. Cancel and the
    midnight discard leave it nil. *(Eng review; failures and `viaPrompt`
    from its second pass.)*
  - The text is built by a pure helper in its own Support file,
    `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)`,
    `PlanAnnouncement.overlap(start:minutes:busy:)` (the ", overlapping …"
    clause `added` ends with, empty when nothing overlaps) and
    `PlanAnnouncement.couldntAdd(title:stillInBacklog:)`, not in `BlockDrag`: it's strings,
    not placement, and `BlockDrag.swift` is a file the anytime batch also
    rewrites. `busy` is the day's busy timed events (`DayEvents.busyTimed`);
    the event named is the first overlapping one in that order (start, then
    longer first, then id, as `DayEvents.timed` sorts). `locale` defaults to
    `.current` and the tests pass `de_DE`, as `TimelineTests` does, so they
    don't depend on the machine. Hostless tests cover it (Tests). The anytime
    batch's other announcement strings (", anytime", ", not saved yet") join
    this enum when the branches meet, so one type owns every Add string and
    the failure texts. Its "Move to Timeline" announcement ("Moved to <start>
    to <end>") appends `overlap(…)` too, on Today and Plan, since D7's
    fallback can land that move on a meeting as well. *(Codex, eng review's
    second pass.)* *(Eng review; replaces
    `BlockDrag.addedAnnouncement(start:minutes:busy:)`.)*
  - Build the `startMinute` hunk as its own small commit, so it rebases onto
    the anytime batch's `.append` case if that lands first (R5).
  - After the anytime batch merges, its "Move to Timeline" (anytime to
    timed, its PR 2) also places without a drag, through
    `BlockDrag.appendedStartIfFits`, so it steps over busy events too: its
    wrappers take `avoiding:` with no default and pass the day's busy spans.
    One rule for every placement without a drag. *(Eng review; part of this
    taste call.)*

- **If a taste call is declined, or R6 fails:**
  - D2 declined: drop the two `opensEvents` arguments, E6's `DayTimeline` and
    `EventView` comment edits, the D2 manual checks, and SPEC's "tap one for
    its details".
  - R6 fails (iOS only; the Mac's events take clicks either way): stop and
    raise it before shipping. The fallback (on iOS, Plan passes
    `opensEvents: false` to `DayTimeline` and keeps `AllDayEventsRow`'s
    `true`; SPEC then says "tap an event for its details; on iPhone and iPad,
    in the all-day row") gives identical-looking events different behaviour
    across tabs and devices, so it needs your OK. *(Changed by the /autoplan
    design review.)*
  - D7 declined: drop the `BlockDrag` change and its tests, the `startMinute`
    hunk, the overlap clause of the announcement and its tests (the "added
    to Tomorrow at 10:00" announcement stays), the "Move to Timeline" rule,
    its Step 1 work and the Add to Tomorrow manual checks.
  - D8 declined: drop the `CapacityBar` note and its manual check.
  - D9 declined: drop the label change and its manual check.
  - The whole-day timed rule declined (back to counting middle days): E4 adds
    `0..<1440` for each whole-day timed event that isn't free, and the tests
    flip.

### Engineering decisions (not product calls)

- **E1: A two-day cache, least recently used out.** A new Foundation-only
  `CalendarEventCache` in `Support/` holds events by start of day, at most two
  days. Asking for a day marks it used; storing a third day drops the one used
  longest ago. `Sendable`, not `Equatable` (nothing compares caches). The
  store holds it `@ObservationIgnored`, like the current `cached`: reads from
  `body` reorder it, and an observed property would redraw in a loop.
  `store` on a cached day replaces its events and marks it used.
  `refetchAll(_ fetch: (Date) -> [CalendarEvent]) -> Bool` refetches every
  cached day through the closure without reordering them and says whether any
  changed, so the store's refetch logic is tested hostless too; the store
  passes its EventKit fetch. It replaces each day through a private
  `replaceIfCached`, which does nothing for a day that isn't cached.
  `events(on:)` is a mutating read (it marks the day used). The key is the
  exact `Date` the store passes, always `Calendar.current.startOfDay(for:)`,
  as now; the cache knows no calendar, and its doc comment says callers must
  pass start-of-day keys. The public surface is four members: `events(on:)`,
  `store`, `refetchAll` and `removeAll`. Tests check eviction through
  `events(on:)` returning nil, so there's no `days` property that only tests
  would read. *(`replaceIfCached` and `refetchAll` from the /autoplan DX
  review; `replaceIfCached` private and `days` dropped by the eng review.)*
  An empty day is a hit: `events(on:)` returns `[]`, not nil, for a cached
  day with no events, so a weekend doesn't fetch on every minute's redraw.
  - The DEBUG stub (`-seedEvents`, previews) goes through the same cache:
    the store's `events(on:)` checks the cache first, and only its fetch
    differs (EventKit, or the stub's fixed events filtered by the calendar
    selection). So the simulator checks under `-seedEvents` see the cache's
    fetches in the log too, and the `store == nil` branch moves from
    `events(on:)` into that one fetch function. *(Eng review, second
    pass.)*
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
  | A view asks for another day (launch, Plan's switch to Tomorrow, the first redraw after midnight, the 18:00 flip on activation) | Fetches that day synchronously, caches it, drops the least recently used day past two |
  | `EKEventStoreChanged`, foreground (`refresh()`) | Refetches each cached day (at most two). Bumps `revision` once if any changed. Notifications already queued on main collapse into one refetch (below) |
  | Time zone change | Clears the cache and bumps `revision`; views ask again with their new day starts. (Now it refetches the old day's start, which is wrong for a moment.) |
  | Calendar shown or hidden in Settings, access changes | Clears the cache, as now |
  | Midnight | Nothing: `DayClock` moves `today`, views ask for the new days, and a miss fetches. P keeps its date, so Plan on Tomorrow at 23:50 asks for the same day at 00:10 (now labelled Today), which is already cached |

  `revision` stays one counter for both days. A change to tomorrow redraws
  Today too, which then compares equal `DayEvents` and draws nothing new. Per
  day revisions aren't worth it for two days.

  *(Added by the /autoplan eng review:)*
  - **Accepted cost: a day nothing shows any more stays cached.** If Plan
    Tomorrow is never opened, the cache after midnight is yesterday and
    today, and every activation and store change refetches yesterday too,
    until a third day replaces it. That's at most one extra fetch per
    refetch. Dropping days that weren't read since the last refetch was
    rejected: a day still on screen that didn't redraw would then miss its
    next change.
  - **One refetch per burst.** One edit in Calendar.app can post
    `EKEventStoreChanged` more than once (reports describe one for the event
    and one for its calendar), and an iCloud sync posts many. The handler
    sets `refetchScheduled` and, if it wasn't set, refetches on the next
    main-queue turn (`DispatchQueue.main.async`), clearing the flag; the
    calendar list reload goes with it. Notifications already queued
    collapse into that one round, with no delay anyone sees. A trailing
    debounce (a second or two) would also merge notifications spread over
    time, at the cost of delaying every update: a TODO, only if the check
    below still logs more than one round per edit. *(Eng review, second
    pass.)*
  - **Budget for the refetch.** A store change or an activation now refetches
    two days on the main thread. PR #22 measured one fetch at 3.8–16.5 ms
    (Intel Mac, debug build), so one round is up to about 33 ms. Budget: a
    round of two refetches within two frames at 60 Hz (33 ms) in the DEBUG
    fetch log on that Mac, and one round per Calendar.app edit. After 18:00
    an activation can also flip P to tomorrow and miss the cache: that
    fetch is R1's first-fetch case, logged with the day it names, and
    counted apart. Two remedies, by failure: more than one round per edit
    means the trailing debounce above; one round over 33 ms means running
    the EventKit query off the main actor and publishing on main (compare,
    then bump `revision` only on a change). Both are TODOs, built only if
    the check fails. *(Budget and remedies corrected by the eng review's
    second pass: the first one-frame budget could fail on one round, and a
    debounce doesn't make a round cheaper.)*
- **E3: The fetch stays synchronous.** The first switch to Tomorrow fetches in
  `PlanDayView`'s body, like Today's first fetch, so the all-day row is there
  at the first layout. Later switches hit the cache. The DEBUG fetch log
  already prints each fetch's time; it also names the day fetched, so the
  checks can tell today's fetch from tomorrow's. Check the first switch with
  it (R1).
- **E4: The busy rule lives in `DayEvents`.** A `busy: [Range<Int>]` property
  next to `timed` and `allDay`, built from the same classification, so the lane
  and the bar can't disagree about where an event is. `PlanDayView` passes
  `dayEvents.busy` to `DayCapacity` on both days. It's the lane's spans whose
  events aren't free and aren't zero-length. Nothing in the all-day row adds
  a span: neither all-day events nor whole-day timed ones.
  Zero-length is tested on the `CalendarEvent` (`end <= start`), not on the
  span: the lane gives every event at least a minute, and on the fall-back day
  an event in the repeated hour runs backwards on the wall clock but still has
  a real duration, so it counts its lane span. Order: `timed` order;
  `DayCapacity` doesn't care, and tests compare in that order. Shape *(from
  the /autoplan DX review)*: `Timed.isBusy` holds the rule, `busyTimed` is
  `timed.filter(\.isBusy)`, and `busy` is `busyTimed.map(\.span)`, so D7's
  announcement can name events without applying the rule a second time. All
  three are computed, so `DayEvents`' private memberwise `init`, its
  synthesized `Equatable` and `static let empty` don't change, and there's
  no stored copy to keep in step. *(Computed, per the /autoplan eng review;
  an earlier line said the init gains a stored property.)*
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
  - Ids stay unique per occurrence (`CalendarEvent.id`'s promise): tomorrow's
    timed events are built `on: now` with `start: 1440 + …`, so their ids
    differ from today's (whose starts are under 1440), and `allDayEvent`'s id
    gains the day's start, since tomorrow repeats today's all-day titles.
- **E6: Delete the DEBUG calendar-facts log.** `logCalendarFactsOnce` and its
  helpers in `CalendarEventStore` exist to inform this decision. The facts are
  in PR #22 and in D3, so the log goes. One check first *(added by the
  /autoplan CEO review)*: it never sampled timed events outside subscribed
  calendars, so widen it once to timed `.unknown` events grouped by calendar
  type, run it on the Mac with real calendars, and record the result in D3.
  If timed "not supported" events turn up only on subscribed calendars, the
  rule stands; if personal calendars report it too, raise it before
  shipping (a rule by calendar kind is cheaper than the per-calendar option
  in R2). The fetch timing log stays (E3). This is a human step on the Mac:
  build and run the Mac app, then read the log with the command under
  "Commands" below. The widened log logs calendar types and availability
  only, never titles or ids at `.public`, and Step 2b's second commit
  deletes it before anything ships.
  Stale comments go with it: `CalendarEvent.Availability`'s "Kept for Plan
  Tomorrow's busy minutes", the store's "One day is enough for Today", and
  `PlanDayView`'s "Tomorrow shows none yet". With D1 and D2, more become false
  and get comment-only edits: `PlanDayView`'s overlay ("Hidden behind today's
  events, as on the Today tab" becomes the day's events),
  `DayTimeline.opensEvents` ("Plan's events stay untappable for now"),
  `EventContent.opens` ("Plan leaves it off") and `EventContent.isNarrow`
  ("not every timeline opens events"). `DayTimeline.swift` is shared with
  other batches, so its hunks are this one comment line, C7's one code line
  and D10's one code line (R5). The store and
  `CalendarEvent` comments go in Step 2; the view comments in Step 3.

## Design

```
CalendarEventStore.events(on: day)
   └─ cache hit? ── yes ─► events
          └─ no ─► fetch(day) ─► cache.store(events, on: day)   (drops the least recently used day past two)

PlanDayView(day: P)                      P is today or tomorrow
   dayEvents = DayEvents(events: store.events(on: P), on: P)
   ├─ allDayRow:   AllDayEventsRow(events: dayEvents.allDay, opensEvents: true)   (D2)
   ├─ capacityBar: DayCapacity(planned: …, hours: settings, busy: dayEvents.busy, from: nowMinute on today)
   └─ timeline:    DayTimeline(… events: dayEvents.timed, opensEvents: true)       (D2)
```

`CalendarEventCache` (sketch; names may change in implementation):

```swift
nonisolated struct CalendarEventCache: Sendable {
    static let capacity = 2
    /// A cached day's events; marks the day used.
    mutating func events(on day: Date) -> [CalendarEvent]?
    /// Caches a fetched day, dropping the least recently used past `capacity`.
    mutating func store(_ events: [CalendarEvent], on day: Date)
    /// Refetches every cached day, keeping their order. True if any changed.
    mutating func refetchAll(_ fetch: (Date) -> [CalendarEvent]) -> Bool
    mutating func removeAll()
    /// Replaces a refetched day without marking it used. True if it changed.
    private mutating func replaceIfCached(_ events: [CalendarEvent], on day: Date) -> Bool
}
```

Placement and its announcement (eng review), with `(lower, upper) =
dayBounds(bounds)`:

```
startMinute(atMinute: nil, on: day, minutes)          Add to … (no drag)
   ├─ blocks = Block.timeline(on: day); bounds = placementBounds(drawn hours, earliest: now's line on today)
   ├─ busy   = DayEvents(events: store.events(on: day), on: day).busy
   └─ BlockDrag.appendedStart(after: blocks, avoiding: busy, minutes, bounds)
        candidate = blocks empty ? lower : max(firstLine(atOrAfter: last end), lower)
        while candidate..<candidate+length overlaps a busy span:
            candidate = firstLine(atOrAfter: that span's end)      strictly later each time, so it ends
        candidate + length <= upper ? candidate : the current result (clampedStart, endingByMidnight)

place(todo, start, viaPrompt) ── editing.plan ──┬─ true  ─► PlanAnnouncement.added(…)  (ends with overlap(…))
                                                └─ false ─► PlanAnnouncement.couldntAdd(title, stillInBacklog: backlog contains it)
   either text, high priority ──┬─ viaPrompt false: post now
                                └─ viaPrompt true: pendingAnnouncement → the sheet's onDismiss posts and clears it
```

### Interaction states on Plan (design review)

```
  FEATURE          | EMPTY                  | NO ACCESS              | SUCCESS                 | PARTIAL (hidden cals)
  -----------------|------------------------|------------------------|-------------------------|----------------------
  Events on Plan   | no lane, no row        | no lane, no row        | lane + all-day row      | shown calendars only
  Capacity bar     | range as free          | range + "Calendar      | range minus busy        | hidden don't count
                   |                        | events not counted"    |                         | (Settings footer, D6)
  Drag hint (C7)   | shows (no blocks)      | shows (no blocks)      | shows in blocks column  | as success
                   |                        |                        | until a block exists    |
  Add to …         | range start, announced | as empty               | after last block, past  | past shown busy only
                   |                        |                        | busy events, announced  |
```

Loading: none; the fetch is synchronous (E3). Fetch errors: the store can't
see one; EventKit returns an empty list, which shows as EMPTY or NO ACCESS.

Journey (evening, planning tomorrow):

```
  STEP | USER DOES                       | USER FEELS             | PLAN SPECIFIES
  -----|---------------------------------|------------------------|-------------------------------
  1    | Opens Plan, Tomorrow            | oriented               | events in lane and row (D1)
  2    | Reads the bar                   | trusts the number      | busy subtracted (D3, D4), or
       |                                 |                        | "not counted" (D8)
  3    | Sees an empty day               | knows what to do       | drag hint stays (C7)
  4    | Drags or adds tasks             | in control             | D7 steps over meetings,
       |                                 |                        | announces every add
  5    | Taps a meeting                  | informed               | details popover/sheet (D2)
  6    | Closes the app                  | done for tonight       | bar amber only if over
```

### `PlanDayView` hunks (kept local, R5)

- `dayEvents`: drops the `isToday ? … : []` guard, and its comment.
- `capacity(nowMinute:)`: `busy: dayEvents.busy` in both `DayCapacity` calls.
- `startMinute(atMinute:on:minutes:)`: the append path passes
  `avoiding:` the busy spans of its own `day` argument (a pending drop's day,
  built with `DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day)`),
  not `self.day`'s, to `BlockDrag.appendedStart` (D7). The drop path doesn't
  change.
- `allDayRow` and `timeline`: `opensEvents: true` (if D2 is yes).
- The empty-plan overlay: shows whenever there are no committed blocks, and
  insets to the blocks column when the lane is reserved, on both sides, under
  the timeline's Dynamic Type cap (C7).
- The Add path posts its VoiceOver announcement at high priority, through
  `pendingAnnouncement` and the sheet's `onDismiss` when the estimate prompt
  is involved (D7).
- `.task { await calendarEvents?.requestAccessIfNeeded() }`, as `TodayView`
  has: Plan now counts events, so a first launch that lands on Plan (the
  morning gate, or the evening) asks for access there instead of showing
  D8's note until Today or Settings is visited. The call does nothing once
  access is decided. *(Eng review.)*
- The type's doc comment: events on both days.
- Previews: "Tomorrow, events" (the E5 samples, so the bar reads 15h free,
  with the hint beside the lane), "Tomorrow, events, planned" at
  `.accessibility3` (blocks keep about 70% of the width beside the lane),
  "Tomorrow, no access" (the D8 note), and the "Today, events" preview's bar
  now subtracts what's left of the events after 14:00.

## Files

| File | Change |
| --- | --- |
| `Support/CalendarEventCache.swift` | New: the two-day cache (E1) |
| `Support/CalendarEvent.swift` | `DayEvents.busy` (D3, E4); the `Availability` comment |
| `Services/CalendarEventStore.swift` | The cache, refetch of each cached day, time zone clears (E2); facts log removed (E6); the DEBUG `init(fixedEvents:)` gains `access: CalendarAccess = .granted`, for the "Tomorrow, no access" preview |
| `Support/SampleEvents.swift` | Tomorrow's samples; `allDayEvent(availability:)` (E5) |
| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)` with no default for `avoiding`, so a missed call site (say, after the anytime merge) fails to compile instead of silently skipping D7 |
| `Support/PlanAnnouncement.swift` | New: `added(title:dayName:start:minutes:busy:locale:)`, `overlap(start:minutes:busy:)` and `couldntAdd(title:stillInBacklog:)` (D7, eng review) |
| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy cases (D7); the existing `appendedStart` calls pass `avoiding: []` |
| `DailyPlannerTests/PlanAnnouncementTests.swift` | New: the announcement cases, in `de_DE` (D7) |
| `Views/PlanDayView.swift` | The hunks above |
| `Views/SettingsView.swift` | The Calendars footer (D6) |
| `Views/TimelineStyle.swift` | `contentWidth(_:gutterWidth:)`, the width right of the gutter that blocks and the lane share (C7, eng review); `eventFreeFill(in:)`, `eventFreeStrokeWidth`, `eventFreeDash` (D10) |
| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; "free" in `EventContent`'s label for timed events (D9); `DayTimeline.areas(of:width:)` calls `TimelineStyle.contentWidth` instead of its own formula, one line, same result (C7); `EventFill(isFree:)` and `DayTimeline`'s one call passing it (D10) |
| `Views/CapacityBar.swift` | An optional note for "calendar events not counted" (D8) |
| `Views/PlanStyle.swift` | The note's font and colour (D8) |
| `Support/CalendarAccess.swift` | `explanation`: "Today and Plan show your events once you allow access." and "Today and Plan show no calendar events. Turn on Full Access in System Settings." (design review); `capacityNote` (D8) |
| `DailyPlannerTests/CalendarSelectionTests.swift` | `capacityNote` for each access state (D8) |
| `DailyPlannerTests/CalendarEventCacheTests.swift` | New (see Tests) |
| `DailyPlannerTests/CalendarEventTests.swift` | Busy-rule cases, and capacity from events |
| `DailyPlannerTests/TodayBlocksTests.swift` | `SampleEventsTests` covers tomorrow's samples (E5) |
| `docs/SPEC.md`, `docs/TODOS.md` | See "Docs" |

The new files need `xcodegen generate`. Not touched: `DayCapacity`,
`TodayView`, `PlanView`, `DailyPlannerApp`. `DayTimeline` gets one comment
line and two code lines (`areas(of:width:)` for C7, the `EventFill` call for
D10), none near the drop input the anytime batch's PR 2 reworks.

## Steps

One commit per step, except D7's `startMinute` hunk, which is its own
commit inside Step 3 (R5), and Step 2b's two commits.

1. **Support, test first.** `CalendarEventCache` (with `refetchAll`),
   `DayEvents.busy`/`busyTimed`, `BlockDrag.appendedStart(avoiding:)`,
   `PlanAnnouncement`, and `CalendarAccess.capacityNote`, with their tests.
2. **Store.** *(Split by the /autoplan eng review, so a human step doesn't
   block the agent.)*
   - **2a.** The cache, the refetch of each cached day, the time zone clear,
     the day named in the DEBUG fetch log (E3), and the store and
     `CalendarEvent` comments. An agent does this alone; Step 3 follows.
   - **2b. E6's one-off check, which gates shipping, not Step 3.** One
     commit widens the DEBUG facts log (E6). The owner builds that commit on
     the Mac, runs it with real calendars, reads the log and records the
     result in D3. A second commit deletes the facts log and its helpers.
     Both are DEBUG-only, so the widened log never reaches a release build,
     and nothing ships before the second commit. The Mac's hitch, R1 and
     refetch-budget checks run on a build after that second commit: the
     facts log reruns a 60-day query on every fetch until it finds a match,
     which the logged fetch time leaves out but a hitch includes. *(Eng
     review, second pass.)*
3. **Plan, samples and views.** The `PlanDayView` hunks (D7's `startMinute`
   hunk as its own commit), E5's samples and their tests, previews, the
   Settings footer (D6), the bar's note (D8), the "free" labels (D9),
   `CalendarAccess.explanation`'s two strings, `TimelineStyle.contentWidth`
   and `DayTimeline`'s one-line use of it (C7), the free-event look (D10),
   and E6's view comments, batched for the pregate.
4. **Docs.** SPEC, TODOS, and a status line at the top of this plan.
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
  - A whole-day timed event doesn't count, busy or free (it's in the all-day
    row); a multi-day timed event counts on its first and last days only.
  - A zero-length event doesn't count.
  - All-day events never count, for every availability and for both end
    conventions (next midnight and 23:59:59).
  - On the spring-forward day, busy spans equal the lane's spans.
  - On the fall-back day, an event from 02:30 CEST to 02:15 CET (the repeated
    hour) counts its lane span, its real duration.
- **Capacity from events** (`CalendarEventTests`, which has the Berlin
  helpers): a hand-built day matching E5 (Standup 09:30–10:00, Dentist
  11:00–12:00, Design review 14:00–15:00 and 1:1 14:30–15:30, a free Gym
  07:00–08:00, an all-day busy event and an all-day `.unknown` holiday) gives
  `DayCapacity(planned: [], hours: .default, busy: day.busy)` 15h free, and
  with a 09:00–18:00 range, 6h free (9h minus 3h). On today at 14:00
  (`from: 840`), a 13:30–14:30 meeting counts 30 minutes.
- **Samples** (`SampleEventsTests` in `TodayBlocksTests`): at launch hours 0,
  12 and 23, tomorrow's own samples (by their ids) are all on tomorrow: 5
  timed and 2 all-day, with the birthday selection default changing nothing.
  Tomorrow's busy spans give 15h free at every hour (today's free "Lunch with
  Sam" can spill past midnight at 23:50 but doesn't count). Every sample id is
  unique.
- **`CalendarEventCacheTests`** (new):
  - A stored day is returned; an unknown day is nil.
  - A third day drops the least recently used: store A, store B, read A,
    store C, and B is gone while A and C stay.
  - Storing a cached day again doesn't evict the other day: store A, store
    B, store A, and B is still there (an LRU that queued A twice would drop
    it). *(Eng review.)*
  - `store` on a cached day replaces it and marks it used.
  - `removeAll` empties it: every day's `events(on:)` is nil.
  - An empty day is a hit: store `[]` for A, and `events(on: A)` is `[]`,
    not nil. *(Eng review, second pass.)*
- **Append over busy events** (`BlockDragTests`, D7):
  - With no busy spans, every existing `appendedStart` case is unchanged.
  - After a block ending at 09:30, with a 09:30–10:00 busy event, a 30m task
    starts at 10:00.
  - Back-to-back events (09:30–10:00, 10:00–11:00) push it to 11:00;
    overlapping and unsorted spans give the same result.
  - A task that ends exactly when the next event starts stays put; a gap too
    short for it is skipped.
  - An exact fit at the end after stepping over: bounds 360..<1440, a block
    ending at 1320, a busy span 1320..<1380, a 60m task starts at 1380
    (`candidate + length == upper` returns the candidate, not the fallback).
    *(Eng review, second pass.)*
  - Busy spans before the start don't move it.
  - When nothing fits before the range end, it starts after the last block,
    as before. With no blocks and a busy span covering the bounds
    (360..<1440), it starts at the lower bound, 360.
  - On today at 14:07 (bounds 855..<1440), after a block at 540..<600 and with
    a busy span 840..<900, a 30m task starts at 900, not before now.
  - After a block ending at 600, bounds 360..<1440, a busy span ending off the
    grid (600..<610) moves a 30m task to 615.
  - Against E5's busy spans, four 1h appends from an empty day land at 360,
    420, 480 and 600 (the manual check, as a unit test).
  - A task longer than the bounds, with busy spans present, gets exactly
    the current result (`endingByMidnight`): a 6h task on 20:00–24:00 with a
    busy span 21:00–22:00 starts at 18:00. *(Eng review.)*
- **Add announcement** (`PlanAnnouncementTests`, new, D7; every case in
  `de_DE`, so times read "10:00" on any machine): "Read chapter 4 added to
  Tomorrow at 10:00" with no overlap, and "… added to Today at …" on today;
  one overlap names it; three name the first "and 2 more"; two overlapping
  events with the same start name the longer one, and with the same start and
  length the lower id (`busyTimed` order); free events are never named;
  `couldntAdd` gives "Couldn't add Read chapter 4. It's still in the
  backlog." when still in the backlog and "Couldn't add Read chapter 4."
  when not; `overlap` is empty with no overlap. *(Moved out of
  `BlockDragTests` by the eng review.)*
- **`CalendarAccess.capacityNote`** (`CalendarSelectionTests`, D8): nil when
  granted; the "Allow access in Settings." text for not asked, denied and
  add-only; the restricted text for restricted.
- **`refetchAll`** (`CalendarEventCacheTests`): refetches every cached day
  through the closure, returns false when nothing changed and true when one
  day did, and keeps which day goes next (store A, store B, read A,
  `refetchAll`, store C: B is gone). It asks the closure for cached days only.

Not unit-tested, since there's no host: the store's wiring of the cache to
EventKit and notifications, and the views. The checks below cover them.

## Manual verification

### Commands *(added by the /autoplan DX review)*

The simulators on this Mac run iOS 27.2: iPhone 18 Pro for the main checks,
iPhone 17e as the smallest iPhone, iPad mini (A20 Pro) for the narrow iPad.

```bash
xcodegen generate
xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/CalendarEventCacheTests
xcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build CODE_SIGNING_ALLOWED=NO
xcrun simctl boot "iPhone 18 Pro" || true
xcrun simctl install "iPhone 18 Pro" build/Build/Products/Debug-iphonesimulator/DailyPlanner.app
xcrun simctl launch "iPhone 18 Pro" de.lucaveh.DailyPlanner -seedEvents
xcrun simctl privacy "iPhone 18 Pro" revoke calendar de.lucaveh.DailyPlanner
xcrun simctl privacy "iPhone 18 Pro" reset calendar de.lucaveh.DailyPlanner
xcrun simctl spawn "iPhone 18 Pro" log stream --predicate 'subsystem == "de.lucaveh.DailyPlanner" AND category == "Calendar"'
log stream --predicate 'subsystem == "de.lucaveh.DailyPlanner" AND category == "Calendar"'
```

The simulator is named, not `booted`: with several simulators booted
(three were, during the review), `booted` picks one of them, which was an
iPhone 17. `boot` fails harmlessly when it's already booted. The first `log
stream` reads the simulator's log, the second the Mac app's. *(Eng review.)*
The second test line is the fast inner loop for one suite while building
Step 1. On the Plan tab, the switch in the toolbar picks Tomorrow. For the
Mac, run the debug build with a scratch home so the real store isn't
touched: `open -n -a <built app> --env CFFIXED_USER_HOME=<scratch dir>`
(calendar access is per app, so real calendars still show).

**iPhone 18 Pro simulator with `-seedEvents`:**

- Plan on Tomorrow shows E5's events in the lane and the all-day row, and the
  bar reads "Nothing planned · 15h free". Dropping a 1h task makes it
  "1h planned · 15h free".
- With the Settings range at 09:00–18:00, tomorrow reads "6h free": the
  meetings take a real share of a working day.
- Revoking calendar access (`xcrun simctl privacy "iPhone 18 Pro" revoke
  calendar de.lucaveh.DailyPlanner`, then relaunch without `-seedEvents`): Plan's bar
  shows the "not counted" note with "Allow access in Settings." (D8). Granting
  access again and returning to the app removes the note and counts events,
  without a relaunch. With VoiceOver, a free event reads "free" (D9).
- With VoiceOver on, fill tomorrow until Add to … has no free slot left: the
  next add announces the event it overlaps (D7).
- On a tomorrow with no blocks (remove the dropped one first), Add to
  Tomorrow with 1h tasks fills 06:00, 07:00 and 08:00 (the free Gym event
  doesn't push), then lands the fourth at 10:00, past the Standup (D7).
- Add to Tomorrow on a task with no estimate: the waiting ghost sits where D7
  places it, moves when the prompt's length changes, and the block lands where
  the ghost was.
- Switching to Today and back shows each day's events. With the
  `xcrun simctl spawn … log stream` command open, the first switch to
  Tomorrow logs one fetch naming tomorrow and later switches log none: the
  stub goes through the cache (E1). *(Eng review, second pass.)*
- Plan Today's bar drops by the busy minutes still ahead of now.
- Turning Home off in Settings removes the Dentist from the lane and adds 1h
  to tomorrow's free time.
- Tapping an event on either day opens the details sheet (D2). A backlog drop
  over an event still lands on that slot (R6), and a tap-and-hold on an event
  doesn't start a drag. A block drag across the lane still works.
- The Calendars footer reads the new text.
- Plan on Tomorrow with no blocks shows the drag hint left of the lane, in at
  most three lines (C7). With the estimate prompt open for a task without
  an estimate (iPad, where the ghost stays visible), the hint is hidden;
  Cancel brings it back.
- With blocks planned beside the lane, their titles stay readable at the
  default size and at accessibility3, on the iPhone 17e simulator (the
  smallest installed), including overlapping short events.
- Free events look different (D10): on Plan Tomorrow the free Gym is
  lighter with a dashed outline, the Standup and the meetings aren't; on the
  Today tab the free "Lunch with Sam" looks the same way. The all-day row
  doesn't change.
- With Increased Contrast and in dark mode, free and busy events stay
  distinguishable by VoiceOver and by the dashed outline (D10).
- With VoiceOver, every Add to Tomorrow announces where the task went (D7);
  an add that can't happen announces "Couldn't add …" and the task stays in
  the backlog. Planning the same task in a second window (Mac) while the
  first window's estimate prompt is open, then confirming, announces just
  "Couldn't add <title>." Each is heard in full: once for a task with an estimate (the
  row disappears under focus), and once after the estimate prompt closes for
  one without. After the anytime batch has merged, an add is announced
  once, not twice. *(Eng review.)*
- After `xcrun simctl privacy "iPhone 18 Pro" reset calendar
  de.lucaveh.DailyPlanner`, a launch that opens on Plan (no `-seedEvents`)
  asks for calendar access there. *(Eng review.)*

**iPhone 18 Pro simulator with real events** (no `-seedEvents`; add three or
four events for today and tomorrow in the simulator's Calendar app, then
read the log with the `xcrun simctl spawn … log stream` command):

- The first switch of Plan to Tomorrow logs one fetch naming tomorrow, with
  its time (R1, measured on iOS as well as the Intel Mac); later switches
  log none. *(Eng review.)*

**iPad mini (A20 Pro) simulator with `-seedEvents`:**

- Tapping an event on Plan opens the popover pointing at it (D2).
- A backlog drag from the left pane dropped over an event lands on that slot,
  and a tap-and-hold on an event doesn't start a drag (R6).

**Mac with real calendars** (the cache's timings and EventKit's change
notifications only show here; build after Step 2b's deletion commit, so the
facts log's extra query doesn't skew the times):

- Switching Plan to Tomorrow and back shows no visible hitch. The DEBUG log
  shows one fetch for the first switch and none on later switches or redraws;
  fetches happen again only on activation (`refresh()`) or a store change
  (E3).
- On a day with a known meeting, free time drops by its length. A personal
  all-day event doesn't change the bar, and neither does a holiday.
- An event added or moved in Calendar.app updates the lane and the bar on
  Plan Tomorrow without a relaunch, while the Today tab stays right (both
  cached days refetch).
- Two windows, one on Today and one on Plan Tomorrow: no fetches in the log
  from redraws while both are open; only activation or a store change
  refetches, once per cached day. The same holds on a day with no events
  (Plan Today on an empty day over a few minutes: no fetch per minute).
- Clicking an event on Plan opens the popover beside it (D2), and a backlog
  drop over a now-clickable event still lands.
- Optional, by setting the Mac's clock: leave Plan on Tomorrow at 23:58 and
  cross midnight. The switch reads Today with the same date and events; then
  switch to Tomorrow, which fetches the new day.
- An activation (switch to another app and back) logs one round of two
  refetches, one per cached day, within the 33 ms budget (E2). One edit in
  Calendar.app logs one round. An activation after 18:00 that flips Plan to
  tomorrow logs that day's first fetch separately (R1). If a check fails,
  record the times and counts and add the matching TODO from E2. *(Eng
  review.)*
- Changing the Mac's time zone in System Settings (Date & Time, set the time
  zone manually) with Today and Plan Tomorrow open: the log shows each
  view's day fetched again, and events sit at their new wall-clock times on
  both (E2). Set it back after. *(Eng review.)*

## Risks

- **R1: The first switch to Tomorrow fetches in the body.** Up to about 16 ms
  after launch on the Intel Mac, more on a slow device. If it shows as a
  hitch, fetch tomorrow right after today's first fetch (still synchronous,
  but at launch instead of at the tap), or move both to one two-day fetch.
  Measured on the Mac and, since the eng review, on the iOS simulator with
  real events (Manual verification).
- **R2: Subscribed timed events count.** "Not supported" reads as busy for
  timed events, so a subscribed sports-fixtures or shared team calendar takes
  free time, and Add to … steps over its events too (D7). The remedy now is turning it off in Settings, which also hides
  it. If that's missed: the per-calendar "counts as busy" option
  (`CalendarEvent.calendarID` makes it possible).
- **R3: Unanswered invitations count.** They show on the timeline and report
  busy or tentative. Declining one frees the time. Accepted.
- **R4: Free events look like busy ones.** They now behave differently: they
  don't count, and Add to … doesn't step over them, so a sighted user would
  see Add land on one grey event and skip another. VoiceOver hears "free"
  (D9), and since the gate (uc2b) free timed events look different too
  (D10). What's left: the dashed outline must stay visible in dark mode and
  under Increased Contrast (Manual verification).
- **R5: Merging with the parallel batches.** The anytime batch's shared note
  plans, in `PlanDayView`, a strip between `capacityBar` and `timeline` and
  `PendingDrop.minute: Double?` becoming `placement: .at | .append |
  .anytime`, plus an "Add to … (Anytime)" path; additive changes to
  `Support/BlockDrag.swift`; and in its PR 2, a rework of `DayTimeline`'s drop
  input. D7's `startMinute` hunk sits on the same append branch that becomes
  `.append`, and both batches add to `BlockDrag.swift`. The evening reminder
  may edit `SettingsView`. This slice's hunks are the ones listed above;
  whoever merges second rebases.

  *(Rewritten by the /autoplan eng review, which read the anytime plan on
  its branch at 6b9ff6d, and checked again at f2e433c in its second pass.)*
  Four more places meet, each with one owner:
  - **Placement** (anytime E11, E12). Its `BlockDrag.appendedStart(after:
    minutes:hours:earliest:)` and `appendedStartIfFits` wrap this slice's
    `appendedStart`, so they take `avoiding:` with no default and pass it
    through; `avoiding` having no default makes a missed one fail to
    compile. Every placement without a drag steps over busy events: `.append`
    (Add to …) and, in anytime's PR 2, "Move to Timeline". "Add to …
    (Anytime)" places no time, and a drop (`.at`) is unchanged. D7 tells an
    add from a drop by `PendingDrop.minute == nil` now, and by `.append`
    after anytime's E12.
  - **The Add announcement** (anytime E15 announces the same action). One
    announcement per add, built by `PlanAnnouncement` (D7): anytime's
    "<title> added to Tomorrow" with this slice's time and overlap appended,
    posted at high priority, through `pendingAnnouncement` and the sheet's
    `onDismiss` after the prompt, failures included. At f2e433c anytime's E15
    also announces a failed add, as "Couldn't add <title>"; the merged
    branches use `couldntAdd(title:stillInBacklog:)`, whose short form is
    exactly that text and whose long form adds "It's still in the backlog."
    when it is. The block id `plan` returns feeds anytime's landing (its
    D13); D7's announcement doesn't touch it. Anytime's E13 changes
    `BlockEditing.plan` to return `EditResult` (`.unchanged`, `.saved`,
    `.unsaved`) with the new block's id: whoever merges second maps D7's
    `true`/`false` onto it (`.saved` announces, `.unchanged` is the failure,
    `.unsaved` appends anytime's ", not saved yet"), and `PlanAnnouncement`
    owns all of those strings.
  - **`EmptyPlanMessage`** (anytime D14 changes its hint text). This slice
    owns when and where it shows (C7); anytime owns the words.
  - **`BlockDrag.swift`** both add to it; the announcement text no longer
    goes there, which leaves this slice one changed function in it.

  The shared notes folder has a note for the anytime session listing this
  slice's hunks, including `startMinute` and `BlockDrag` for D7, and an idea
  for the evening-reminder batch (a "Tomorrow: N events, Xh free" line, C6).
  The eng review adds these four to the anytime note.
- **R6: Drops over a tappable event.** Today has tappable events but no
  drops; Plan has drops but untappable events. On iOS the event loses
  `.allowsHitTesting(false)` when it opens, so check that a backlog drop over
  an event still reaches the timeline's drop delegate, and that a tap-and-hold
  on an event doesn't start a drag. If it breaks, stop and raise it before
  shipping; the iOS-only fallback in the list above needs your OK.
- **R7: Multi-day timed events don't count on their middle days.** A trip or
  conference entered with times leaves the days between at full free time,
  like an all-day event. If that's missed, count whole-day timed events that
  aren't free (the earlier version of this rule).
- **R8: The default range makes free time large.** The default 06:00–24:00
  range is 18 hours, so 3h of meetings reads "15h free" and the bar rarely
  turns amber. Setting the Settings range to working hours already makes the
  number meaningful (a block outside the range still shows). Separating
  capacity hours from visible hours is a TODO for a later slice: you chose
  it at the gate (uc1b), and nothing in this slice changes for it.
  *Done since: the bar counts working hours of their own, 09:00–18:00 by
  default (`docs/plans/capacity-hours.md`).*

## Docs

**`docs/SPEC.md` § 3, Step 2:**

- "On today, new blocks start no earlier than now, the timeline shows today's
  calendar events, and the capacity bar counts from now." becomes "The
  timeline shows the day's calendar events, read-only; tap one for its
  details. On today, new blocks start no earlier than now, and the capacity bar
  counts from now."
- Capacity bar: "Free time is the visible hour range minus calendar events:
  timed events in the timeline count unless shown as Free, events in the
  all-day row don't, and overlapping events count once. Without calendar
  access the bar says events aren't counted."
- Timeline (Today and Plan): "Events shown as Free are drawn lighter, with a
  dashed outline." (D10)

**`docs/TODOS.md`:** tick "Calendar events on Plan Tomorrow". In the ticked
"Capacity bar" line, drop "(… ships with no events subtracted … the calendar
item below passes them)", which is no longer true. Add, under Step 2, the
follow-ups this slice leaves, each only "if missed in daily use": "Show
As" in the event details, R2's per-calendar option, a marker on blocks that
overlap a busy event (D4), event hit targets and keyboard focus (Today and
Plan), and scrolling to a task after Add to … on iPhone. Also update
`CalendarAccess.explanation`'s two strings (Files). The free-event style is
built here (D10), so it's no longer a TODO.

One more TODO, not "if missed" but chosen at the gate (uc1b): **capacity
hours apart from the timeline's visible hours.** The capacity bar would
count free time within working hours of their own (say 09:00–18:00) while
the timeline keeps showing the wider Settings range, so the default 18h range
stops reading "15h free" on a day with 3h of meetings (R8). A later slice:
it changes Settings, `DayCapacity`'s range and SPEC's "visible hour range".

*(Added by the /autoplan eng review, written in Step 4 like the rest:)*
three more TODOs, also "if seen". Coalesce `EKEventStoreChanged` bursts with a
short trailing debounce, if E2's refetch checks fail or sync bursts show as
hitches.
Hide the empty-plan hint while a drag hovers the timeline, once
`DayTimeline` reports its hover (after the anytime batch's PR 2 drop
rework).
Limit the event details' link to http, https and mailto: `EventDetails`
(from #38) opens any scheme an event's URL has through `Link`, though it
shows the URL (shortened in the middle) and needs a tap, as Calendar.app
does.

## The accuracy factor (not in this slice)

The todo "Capacity bar: show the 14-day accuracy factor next to it" should
keep waiting, as it says:

- **Its blocker isn't touched here.** Untouched confirms record the planned
  time and read 1.0× (review-day-summary P1). Until it's clear how many done
  blocks are confirmed at the default, the factor may just echo the plan.
- **The bar's free time changes in this slice.** Judge the corrected free
  number for a while before scaling the planned side. Changing both at once
  makes it hard to tell which one is off.
- **History is short.** The day summary shipped in #27 on 2026-11-12, so
  the 14-day window isn't full yet.
- **Same code.** It would edit `DayCapacity` and `CapacityBar`, which this
  slice leaves alone. Doing it after avoids a three-way merge with the anytime
  batch in `PlanDayView`.

What would unblock it: count, now, the done blocks whose actual time equals
their planned time (a one-off DEBUG query; it doesn't depend on this slice).
If most do, the confirm's default needs rethinking before the factor means
anything. Revisit once the 14-day window is full. That count, not more
calendar polish, is the better next step: the review loop and honest
estimates are what set this app apart; subtracting meetings is what others
already do.

## Open questions

None. The gates answered them on 2026-11-14 (see below), and the plan is
approved.

## Answered questions

1. **All-day events and free time (D3),** answered on 2026-11-13: A, all-day
   events never count, whatever their Show As. B (the todo's rule, under which
   iCloud all-day events would fill the bar) and C (only Out of Office) were
   rejected.
2. **The /autoplan gate,** answered on 2026-11-14 with `rec` (every
   recommendation):
   - uc1 b: capacity hours apart from visible hours become a TODO for a
     later slice (R8, Docs).
   - uc2 b: free timed events get their own look in this slice (D10).
   - d1 a: events on Plan open on tap (D2).
   - d2 a: Add to … steps over busy events, and after the anytime merge so
     does Move to Timeline (D7).
   - d3 a: every add is announced, naming a busy event it overlaps (D7).
   - d4 a: the bar's note says the cause and the fix (D8).
   - d5 a: VoiceOver says "free" on free timed events (D9).
   - d6 a: a multi-day timed event's middle days don't count (D3).
   - d7 a: if R6 fails on iOS, stop and ask before the fallback.
   - d8 a: the bar's wording stays (D5).
   - d9 a: no extra Settings line about all-day events.
   - p1 b: take the recommended changes; approval comes at the next gate,
     after the eng review of these changes.
3. **The second /autoplan gate,** answered on 2026-11-14 with `rec`:
   - d10 a: the drag hint hides while the estimate prompt waits; hiding it
     during a live drag is a TODO after the anytime batch's PR 2 (C7).
   - p1 a: approved as-is.

## Acceptance criteria

The review's accepted requirements, phase by phase. The decisions above are
the source of truth: where a bullet below conflicts with them, the decision
text wins, and a later bullet that says it refines or replaces an earlier one
wins over it. Terms: UC1 is R8 (capacity hours) and UC2 is R4 (a free-event
style), both User Challenges at /autoplan's final gate; C6 and C7 are review
proposals (the evening-reminder idea and the drag hint); "CEO voices", "spec
pass" and "design review" are /autoplan review phases, recorded in the
review record.


<!-- autoplan-accepted:ceo -->
- D1: Plan shows the planned day's events on both days (lane and all-day row); verified by the manual checks on Tomorrow with `-seedEvents` and real calendars.
- D2: `opensEvents: true` on Plan's `DayTimeline` and `AllDayEventsRow` on both days; verified manually, including R6 (a backlog drop over an event still lands; tap-and-hold doesn't start a drag).
- D3: busy rule: timed events count unless Free (tentative, unavailable and `.unknown` count); whole-day timed events count 0..<1440; zero-length events don't; all-day events never count. Tests: the `DayEvents.busy` cases in Tests.
- D4: overlapping events count once; blocks don't reduce busy time; spans are the lane's wall-clock spans; clipped to the Settings range and to now on today. Tests: capacity-from-events cases (15h free; 30 minutes left of a 13:30–14:30 meeting at 14:00).
- D5: bar wording unchanged.
- D6: Calendars footer reads "Calendars turned off here don't show on Today or Plan, and don't count against free time."
- D7: Add to … steps over busy events, falls back to after the last block when nothing fits; drops unchanged. Tests: the append-over-busy cases in Tests; manual check of the fourth Add landing at 10:00.
- E1–E6 as written: two-day LRU cache with its tests; fetch triggers per the E2 table (time zone change clears and bumps revision); synchronous fetch with a DEBUG timing check of the first switch; `DayEvents.busy` in Support; tomorrow's samples reading 15h free; facts log and stale comments removed.
- Docs: SPEC and TODOS changes as written, including the deferred free-event style and VoiceOver "free" follow-up.
- Refines D2: as confirmed at the final gate; if R6's drop check fails, only `AllDayEventsRow` opens and Plan's timed events stay untappable.
- Refines D3/E4: zero-length is `event.end <= event.start` on the `CalendarEvent`; a fall-back-day event in the repeated hour counts its lane span (test in Tests).
- Refines D7: the four-step algorithm in D7, with busy spans taken from `startMinute`'s own `day` argument; confirmed at the final gate.
- Refines E1: `CalendarEventCache` is `Sendable` (not `Equatable`) and held `@ObservationIgnored` by the store.
- Refines E5: sample ids unique per occurrence (timed built with `start: 1440 + …`, all-day ids include the day); `SampleEventsTests` checks tomorrow at launch hours 0, 12 and 23 (counts, 15h free, unique ids).
- Refines E6: also the stale comments on `DayTimeline.opensEvents` and `EventContent.opens` (comment-only hunks).
- Refines Docs: TODOS also gets R2's per-calendar "counts as busy" follow-up, only if missed in daily use.
- Refines Manual verification: the fetch-count and hitch checks run on the Mac with real calendars, not under `-seedEvents`.
- Refines D7 (spec pass 2): the candidate starts at `max(firstLine(atOrAfter: latest block end), lower of dayBounds(bounds))`, or that lower bound with no blocks; it walks past overlapping busy spans to `firstLine(atOrAfter:)` their ends; it is returned when `candidate + BlockLength.clamped(minutes) <= upper of dayBounds(bounds)`, else the current `clampedStart`/`endingByMidnight` result. With no busy spans every existing `appendedStart` test passes unchanged. Extra tests: now 14:07 with block 540..<600 and busy 840..<900 gives 900 for 30m; a busy span 600..<610 gives 615. Cited as "plan-calendar-events D7".
- Refines D2/D7/R6 fallbacks: the plan's "If a taste call is declined, or R6 fails" list governs what is dropped; the R6 fallback is iOS-only (timed events untappable on iOS, all-day row still opens) with the matching SPEC wording.
- Refines Tests: a whole-day timed event shown as Free doesn't count; `store` on a cached day replaces and marks used; `update` on an uncached day returns false; `SampleEventsTests` counts tomorrow's own sample ids (5 timed, 2 all-day) and 15h free at launch hours 0, 12 and 23.
- Refines E6 and Steps: also `PlanDayView`'s overlay comment and `EventContent.isNarrow`'s comment; store and `CalendarEvent` comments in Step 2; the Settings footer and view comments in Step 3; Step 4 is docs only.
- Refines Manual verification: an iPad simulator check (popover points at the event; a backlog drop over an event lands); the Mac fetch checks expect no fetch on redraws or later switches, with refetches only on activation or a store change.
- Refines D6 (spec pass 3): only the footer's last sentence changes, to "Calendars turned off here don't show on Today or Plan, and don't count against free time."; its first sentence stays.
- Refines Tests (spec pass 3): D7 with no blocks and a busy span covering the bounds starts at 360; the off-grid test is "after a block ending at 600, bounds 360..<1440, 30m, gives 615"; `DayEvents.busy` lists `timed` order, then whole-day spans.
- Refines Manual verification (spec pass 3): the Add to Tomorrow sequence starts on a tomorrow with no blocks; the estimate-prompt ghost follows D7 and the block lands where it was; tap-and-hold on an event doesn't start a drag (iPhone, iPad); on the Mac a backlog drop over a clickable event still lands.
- Refines Docs and R5 (spec pass 3): TODOS' ticked "Capacity bar" line loses its "ships with no events subtracted" note; after merging with the anytime batch, `.append` passes `avoiding:`, `.anytime` never calls `appendedStart`, `.at` is unchanged; the R6 fallback is iOS-only.
- Refines D3/E4 (CEO voices, taste): nothing in the all-day row counts, including whole-day timed events; a multi-day timed event counts on its first and last days only; tests flip accordingly (supersedes "whole-day timed events count 0..<1440").
- Refines D4 (CEO voices): the bar doesn't show a block sitting on a meeting; a marker for that is a TODO.
- Adds D7 (CEO voices, taste): when the fallback overlaps a busy event, VoiceOver announces it; the contract stays "append"; the `startMinute` hunk is its own commit; manual check with VoiceOver.
- Adds D8 (CEO voices, taste): without full access the capacity bar shows and speaks a note that calendar events aren't counted; `CapacityBar` gains an optional note; manual check by revoking access.
- Adds D9 (CEO voices, taste): event accessibility labels add "free" for free events, on Today and Plan; manual VoiceOver check.
- Adds E6 one-off check (CEO voices): before deleting the facts log, widen it to timed `.unknown` events by calendar type, run it on the Mac and record the result in D3; raise before shipping if personal calendars report it.
- Adds E3 (CEO Section 8): the DEBUG fetch log names the day fetched.
- Adds Tests (CEO voices): the E5 day with a 09:00–18:00 range gives 6h free; manual check at that range.
- Refines Docs (CEO voices): TODOS follow-ups are R4's style plus a details "Show As" row, R2's option, and a marker on blocks over busy events; SPEC says events in the all-day row don't count and that the bar notes missing calendar access.
<!-- /autoplan-accepted:ceo -->

<!-- autoplan-accepted:design -->
- C7: on Plan, on both days, the empty-plan hint shows whenever the day has no committed blocks, events or not; when the event lane is reserved it centres in the blocks column (trailing inset of lane width plus gap via `EventLane.areas`); Today unchanged; preview "Tomorrow, events" and an iPhone/Mac check (hint left of the lane, at most three lines).
- D8: when access is anything but `.granted`, the capacity bar shows "Calendar events not counted" on its own line below the capsule in `.footnote` and `.secondary`, never amber; VoiceOver appends it as its own sentence after the value; not tappable; hidden without a store; preview "Tomorrow, no access"; revoke-access check.
- D9 (replaces the CEO bullet that added "free" to all-day labels too): "free" only in `EventContent`'s label for `.free` timed events, after the times ("Gym, 07:00 to 08:00, free, calendar event, Home"); no word for busy; all-day labels unchanged; VoiceOver check on Today and Plan.
- D7: every Add to … on Plan announces where the task went ("Added at 10:00", times via `TimelineHours.label`); the fallback names the earliest-starting busy event ("Added at 16:00, overlapping Design review", "… and 1 more"); only busy events are named; after the estimate prompt for tasks without an estimate; VoiceOver checks for normal, fallback and estimate-prompt adds.
- R6 (replaces the CEO "Refines D2" fallback): if the drop or tap-and-hold checks fail on iOS, stop and raise it before shipping; the all-day-row-only fallback ships only with the user's OK.
- `CalendarAccess.explanation`: "Today and Plan show your events once you allow access." and "Today and Plan show no calendar events. Turn on Full Access in System Settings."
- Previews and checks: "Tomorrow, events, planned" at `.accessibility3`; block titles readable beside the lane on the smallest iOS 26 iPhone simulator with overlapping short events; free and busy distinguishable under Increased Contrast and dark mode (by VoiceOver, and by shape if UC2 is approved).
- Replaces CEO bullet "D3: … whole-day timed events count 0..<1440": they don't count (the lane rule); replaces CEO "Refines Tests (spec pass 3): … then whole-day spans": `DayEvents.busy` is in `timed` order only; replaces CEO "Docs: … VoiceOver 'free' follow-up": spoken "free" is in this slice (D9).
- Docs: TODOS also gets event hit targets and keyboard focus (Today and Plan), scrolling to the task after Add on iPhone, and the free-event style if UC2 is declined.
<!-- /autoplan-accepted:design -->

<!-- autoplan-accepted:dx -->
- D7: the Add announcement is posted only when `editing.plan(…)` returns true; on false VoiceOver hears, at high priority, "Couldn't add <title>. It's still in the backlog."; a cancelled estimate prompt announces nothing; the text comes from `BlockDrag.addedAnnouncement(start:minutes:busy:)` taking `DayEvents.busyTimed`, ties on start broken by id; hostless tests: no overlap, one, three ("and 2 more"), a tie, free events never named; the four-add sequence against E5's spans lands at 360, 420, 480, 600.
- E4: `Timed.isBusy` holds the busy rule; `busyTimed` is `timed.filter(\.isBusy)`; `busy` is `busyTimed.map(\.span)`.
- D7: `BlockDrag.appendedStart(after:avoiding:minutes:bounds:)` has no default for `avoiding`; existing tests pass `avoiding: []` unchanged.
- D8 (replaces the design bullet's note text): "Calendar events not counted. Allow access in Settings." for not asked, denied and add-only; "Calendar events not counted: calendar access is restricted." for restricted; from `CalendarAccess.capacityNote: String?` (nil when granted) with hostless tests; the DEBUG `CalendarEventStore(fixedEvents:)` init gains `access: CalendarAccess = .granted` so "Tomorrow, no access" builds; manual check that re-granting access removes the note without a relaunch.
- E1: `CalendarEventCache` uses `replaceIfCached` (instead of `update`) and `refetchAll(_:) -> Bool`, tested hostless (refetches every cached day, true only on a change, keeps LRU order); its doc comment requires start-of-day keys.
- E6: the widened facts check is a human step on the Mac using the log stream command; it logs calendar types and availability only, and is deleted in the same Step 2 commit.
- Steps and commands: one commit per step except D7's `startMinute` hunk; Step 1 includes `addedAnnouncement`, `busyTimed`, `capacityNote` and `refetchAll`; Step 3 includes `CalendarAccess.explanation`; the Commands block (generate, test, one-suite inner loop, iOS build, install, launch with `-seedEvents`, privacy revoke and reset, log stream, Mac scratch home) and the installed iOS 27.2 simulators (iPhone 18 Pro, iPhone 17e, iPad mini (A20 Pro)) replace "iPhone 17 Pro" and "iOS 26".
- Acceptance criteria: the decisions are the source of truth; UC1 = R8, UC2 = R4; review terms are defined at the heading.
<!-- /autoplan-accepted:dx -->

<!-- autoplan-accepted:eng -->
- R5 (anytime merge): the anytime batch's `appendedStart(after:minutes:hours:earliest:)` and `appendedStartIfFits` take `avoiding:` with no default and pass the day's busy spans; every placement without a drag steps over busy events, including anytime's "Move to Timeline" (part of the D7 taste call); "Add to … (Anytime)" and drops are unchanged; this slice owns when and where `EmptyPlanMessage` shows, anytime owns its words; the shared note for the anytime session records these owners.
- D7 announcement: one per add, text "<title> added to Tomorrow at 10:00" ("Today" on today), with ", overlapping <first busy event in `busyTimed` order>" and " and N more" on the fallback; "Couldn't add <title>. It's still in the backlog." when `editing.plan` returns false; both at high priority; with an estimate posted once the block exists, through the prompt stored in `pendingAnnouncement` and posted by the sheet's `onDismiss`; cancel and the midnight discard post nothing. Built by `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)` and `couldntAdd(title:)` in `Support/PlanAnnouncement.swift` (not `BlockDrag`); tests in `PlanAnnouncementTests`, in `de_DE`, including same-start ties (longer first, then lower id) and the failure text.
- C7 geometry: the hint centres in `DayTimeline`'s blocks column: inset on the leading side by the gutter and on the trailing side by the lane, both from `TimelineStyle.contentWidth(_:gutterWidth:)`, which `DayTimeline.areas(of:width:)` also calls (one code line, same result); the hint follows the timeline's `accessibility1` cap with the gutter read as `@ScaledMetric(relativeTo: .caption)`, like `AnytimeStrip`; regression check: the "Today, events", "Planned, accessibility3" and "Tomorrow, events, planned" previews before and after, and the iPhone 17e check.
- Plan asks for calendar access on appear (`.task { await calendarEvents?.requestAccessIfNeeded() }`); manual check after a privacy reset.
- E4: `isBusy`, `busyTimed` and `busy` are computed; `DayEvents`' init, `Equatable` and `empty` are unchanged.
- E1: `CalendarEventCache`'s public surface is `events(on:)`, `store`, `refetchAll`, `removeAll`; `replaceIfCached` is private; no `days`; tests check eviction through `events(on:)`, plus "storing a cached day again keeps the other" and "`refetchAll` asks only for cached days".
- E2: accepted cost: a day no view shows stays cached and refetched until replaced; budget: both refetches on an activation within 16.7 ms in the Mac's DEBUG log, and one refetch round per Calendar.app edit; if either fails, a trailing-debounce TODO.
- D7 test: a task longer than the bounds with busy spans gets the current result (6h task on 20:00–24:00 with busy 21:00–22:00 starts at 18:00).
- Steps: Step 2 splits into 2a (cache and store, agent) and 2b (the widened facts log committed, run by the owner on the Mac, result into D3, then a commit deleting it); 2b gates shipping, not Step 3.
- Manual verification: simulator commands name "iPhone 18 Pro" (with `simctl boot` first) instead of `booted`; the simulator log uses `xcrun simctl spawn "iPhone 18 Pro" log stream`; added checks: one announcement per add heard in full (and once after the anytime merge), Plan asks for access, the first switch on the iOS simulator with real events, the Mac refetch budget, and a Mac time zone change.
- Docs: TODOS also gets coalescing store-change bursts (if E2's checks fail) and limiting the event link to http, https and mailto.
- Superseded accepted bullets (build from the Decisions, Tests and Manual verification sections; these lines above are history): CEO "D3: … whole-day timed events count 0..<1440" → they don't count (D3, E4); CEO "Refines Tests: … `update` on an uncached day" → `replaceIfCached`, now private; CEO "Refines Tests (spec pass 3): … then whole-day spans" → `timed` order only; CEO "Docs: … VoiceOver 'free' follow-up" → "free" is in this slice (D9); CEO "Refines D2: … only `AllDayEventsRow` opens" → the iOS-only fallback needs the user's OK (R6); design "D8: … 'Calendar events not counted'" text → the DX text from `capacityNote`; design "smallest iOS 26 iPhone simulator" → iPhone 17e on iOS 27.2; DX "`BlockDrag.addedAnnouncement`" and "Added at 10:00" → `PlanAnnouncement` and "<title> added to Tomorrow at 10:00"; design "D7: … names the earliest-starting busy event" and DX "ties on start broken by id" → the first overlapping event in `busyTimed` order (start, longer first, id); design "C7: … (trailing inset of lane width plus gap via `EventLane.areas`)" → inset on both sides from `TimelineStyle.contentWidth` (C7 geometry above); DX "E6: … deleted in the same Step 2 commit" → Step 2b's second commit; DX "Steps and commands: one commit per step except D7's `startMinute` hunk" → also Step 2b's two commits; CEO "Refines Docs and R5 (spec pass 3): … `.anytime` never calls `appendedStart`" → "Add to … (Anytime)" doesn't, anytime's "Move to Timeline" does, with `avoiding:` (R5).
- Gate (2026-11-14, `rec`): uc1 b adds the TODO "capacity hours apart from the timeline's visible hours" (R8, Docs, Not in this slice); uc2 b adds D10: free timed events (`availability == .free`) on Today and Plan get half the busy fill (`TimelineStyle.eventFreeFill(in:)`, 0.05 light, 0.1 dark) and a dashed 1pt `.secondary` outline (`eventFreeStrokeWidth = 1`, `eventFreeDash = [4, 3]`) through `EventFill(isFree:)` (default false), with `DayTimeline`'s one call passing it; the all-day row is unchanged; SPEC's timeline line; manual checks on Plan, Today, dark mode and Increased Contrast; no unit test (a view branch).
- E2 (second pass): queued `EKEventStoreChanged` notifications collapse into one refetch round (`refetchScheduled` and one `DispatchQueue.main.async` hop, calendar list included); budget one round of two refetches within 33 ms on the Intel Mac debug build and one round per Calendar.app edit; an activation's P flip after 18:00 is counted apart (R1); remedies by failure, both TODOs: a trailing debounce for extra rounds, an off-main EventKit query for a slow round.
- E1 (second pass): an empty cached day is a hit (`[]`, not nil), with a test; the DEBUG stub goes through the cache (the `store == nil` branch moves into the one fetch function), with a `-seedEvents` fetch-count check.
- Steps (second pass): the Mac hitch, R1 and refetch-budget checks run on a build after Step 2b's deletion commit.
- C7 (second pass): `TimelineStyle.contentWidth`'s input is the width inside the timeline's leading inset; the overlay subtracts `leadingInset` and places the hint at `leadingInset + gutterWidth + gutterSpacing`; legacy Mac scroll bars (about 15pt) are absorbed by the hint's padding; the hint hides while `pendingDrop != nil` and returns on Cancel (taste at the second gate); hiding it during a live hover is a TODO after the anytime batch's PR 2.
- D7 (second pass): failures after the estimate prompt also go through `pendingAnnouncement`; `place` takes an explicit `viaPrompt`; `PlanAnnouncement.couldntAdd(title:stillInBacklog:)` says "Couldn't add <title>. It's still in the backlog." only when it is, else "Couldn't add <title>."; `PlanAnnouncement.overlap(start:minutes:busy:)` is its own function, which anytime's Move to Timeline appends after the merge (Today and Plan); with anytime's `EditResult`, `.saved` announces, `.unchanged` is the failure, `.unsaved` appends ", not saved yet", all built by `PlanAnnouncement`.
- Tests (second pass): exact fit after a step-over (block ending 1320, busy 1320..<1380, 60m → 1380); an empty day is a hit; `couldntAdd`'s two forms; `overlap` empty without an overlap. Manual: two-window "Couldn't add <title>."; hint hidden while the prompt waits.
- R2 says `.unknown` events also push Add to …; Files lists `Views/PlanStyle.swift`; the Goal lists four things.
- Superseded by the second pass: the first eng bullet "E2: … within 16.7 ms … trailing-debounce TODO" → 33 ms per round, coalescing built, two TODOs by failure; the first eng "D7 announcement: … 'Couldn't add <title>. It's still in the backlog.' when `editing.plan` returns false" → only when still in the backlog; the first eng "C7 geometry … both from `TimelineStyle.contentWidth`" → its input is the width inside the leading inset; the first eng "R5 … anytime's E15 says nothing" (R5 text) → it says "Couldn't add <title>", the short form; CEO "Docs: … including the deferred free-event style" and design "Docs: … the free-event style if UC2 is declined" → UC2 accepted, built as D10.
<!-- /autoplan-accepted:eng -->
## Review record

### CEO phase: Step 0 (SELECTIVE EXPANSION)

<!-- autoplan-baseline-edits:ceo {"sourceSha256":"76e9acbf21e41e695cb05899d3fb37928e85c4e958f4992f4b96ac784fcd35bd","replacements":[{"oldText":"events never count. One question is still open (D2, see \"Open questions\").\nNothing is built yet.\n","newText":"events never count. Taste calls from /autoplan wait for your confirmation\n(D2, D7, D8, D9 and D3's whole-day rule), plus one User Challenge (R8); see\n\"Open questions\". Nothing is built yet.\n"},{"oldText":"1. Plan shows tomorrow's events, as it already shows today's (D1).\n2. Both days' capacity bars subtract busy time (D3, D4).\n","newText":"1. Plan shows tomorrow's events, as it already shows today's (D1), and\n   events on Plan open on tap (D2).\n2. Both days' capacity bars subtract busy time (D3, D4), and Add to … steps\n   over busy events (D7).\n"},{"oldText":"files local to events, capacity and one footer string (R5).\n","newText":"files local to events, capacity, Add to …'s placement (D7) and one footer\nstring (R5).\n"},{"oldText":"- **A per-calendar \"counts as busy\" option.** Only if R2 or the all-day\n  answer turns out to need one.\n","newText":"- **A per-calendar \"counts as busy\" option.** Only if R2 turns out to need\n  one.\n"},{"oldText":"  `DayEvents` drop those off the day. Its samples are all on the launch day,\n  so tomorrow shows none until E5.\n","newText":"  `DayEvents` drop those off the day. Its samples sit on the launch day (late\n  in the evening, the free \"Lunch with Sam\" can spill past midnight), so\n  tomorrow shows next to nothing until E5.\n"},{"oldText":"D2 is an open question for you. D3's all-day half was answered on\n2026-11-13 (A). The rest follow from the todo, the SPEC or earlier plans.\n","newText":"D2, D7, D8, D9 and D3's whole-day rule are taste calls for you to confirm.\nD3's all-day half was answered on 2026-11-13 (A). The rest follow from the\ntodo, the SPEC or earlier plans.\n"},{"oldText":"  row above the capacity bar, read-only. The \"Nothing planned for tomorrow\"\n  hint hides behind visible events, as it already does on today (it would run\n  into them).\n","newText":"  row above the capacity bar, read-only. Currently the \"Nothing planned\" hint\n  hides behind visible events on both days (`PlanDayView`'s overlay), because\n  it would run into them. On Plan that also hides \"Drag a task from the backlog\n  onto the timeline.\" on any day with events; whether to keep it visible\n  beside the lane is open (C7, decided in the design review). Until then the\n  default is the current overlay: the hint hides when timed events reserve the\n  lane.\n"},{"oldText":"- **D2: Events on Plan open on tap, on both days.** *(Open question 1.)*\n","newText":"- **D2: Events on Plan open on tap, on both days.** *(Open question 1;\n  auto-decided yes by /autoplan as a taste call, for you to confirm at its\n  final gate.)*\n"},{"oldText":"  | Timed, covering the whole day (a multi-day event's middle day) | Yes, the whole day |\n","newText":"  | Timed, covering the whole day (a multi-day event's middle day) | No: it sits in the all-day row (taste call, see below) |\n"},{"oldText":"    - Cost: a timed event covering the whole day still counts, and it's drawn\n      in the all-day row (that's where `DayEvents` puts it, so it doesn't take\n      a lane column over the whole range). It's rare, and counting it keeps\n      one event behaving the same on all its days: its first and last days\n      count from the lane.\n","newText":"    - What counts is what the lane draws: a timed event covering the whole\n      day sits in the all-day row (that's where `DayEvents` puts it, so it\n      doesn't take a lane column over the whole range), so it doesn't count\n      either. A multi-day timed event (a trip, a conference) then counts on\n      its first and last days, where the lane draws it, and not on the days\n      between. *(Changed by the /autoplan CEO review as a taste call: the\n      rule matches what you see, protects multi-day markers the way A\n      protects all-day ones, and drops a code branch. The earlier version\n      counted those middle days in full.)*\n"},{"oldText":"    counts as planned, and the meeting still reduces free time, so the bar\n    shows the conflict. That's SPEC's \"free = range minus events\", and free\n    has never subtracted planned work.\n","newText":"    counts as planned, and the meeting still reduces free time. That's SPEC's\n    \"free = range minus events\", and free has never subtracted planned work.\n    The bar only turns amber when the total planned exceeds free time; it\n    can't see that one block sits on a meeting, or that free time is split\n    into gaps too short for a long task. A marker on blocks that overlap a\n    busy event is a follow-up TODO (Docs).\n"},{"oldText":"  text. The events are drawn right below it.\n","newText":"  text. The events are drawn right below it. The one exception is D8.\n\n- **D8: The bar says when calendar events can't count.** *(Added by the\n  /autoplan CEO review as a taste call.)* Without full calendar access the\n  store returns no events, so free time would read as if the calendar were\n  empty. When `CalendarEventStore.access` isn't `.granted`, the capacity bar\n  adds a short note that events aren't counted (wording settled in the design\n  review), spoken too. With access, and in previews without a store, nothing\n  changes. `CapacityBar` gains one optional note parameter.\n\n- **D9: VoiceOver says \"free\" on free events.** *(Reopened from a deferral by\n  the /autoplan CEO review as a taste call.)* Free events now behave\n  differently (they don't count, and D7 doesn't step over them), so\n  `EventContent`'s and `AllDayEventView`'s accessibility labels add \"free\"\n  for `.free` events, on Today and Plan alike. The visual style for free\n  events stays a follow-up (R4).\n"},{"oldText":"  capacity bar counts as free\") stays.\n\n","newText":"  capacity bar counts as free\") stays.\n\n- **D7: \"Add to …\" steps over busy events.** *(Added by the /autoplan CEO\n  review as a taste call, for you to confirm at its final gate.)* Add to Today\n  and Add to Tomorrow, the path without a drag and the one VoiceOver uses,\n  still start after the day's last block (or at the range start, or now's line\n  on today). If that slot overlaps a busy event, the task moves past it, until\n  it fits before the end of the placement bounds. If nothing fits, it keeps\n  the current placement after the last block, overlapping the event. Exactly,\n  with `(lower, upper) = dayBounds(bounds)` and\n  `length = BlockLength.clamped(minutes)`:\n  1. The candidate is `max(firstLine(atOrAfter: latest block end), lower)`, or\n     `lower` with no blocks. The bounds are the ones `startMinute` already\n     builds (`placementBounds`: widened for stray blocks, and starting at\n     now's line on today), so the candidate starts no earlier than the\n     current placement would (late at night, `placementBounds` and step 4's\n     `endingByMidnight` can still start a task before now, as they do now).\n  2. While `candidate..<candidate + length` overlaps a span in `avoiding`,\n     move the candidate to `firstLine(atOrAfter:)` that span's end (at or\n     after, so back-to-back events chain; an off-grid end snaps up to the\n     next line).\n  3. If `candidate + length <= upper`, return the candidate.\n  4. Otherwise return the current result, `clampedStart` and\n     `endingByMidnight` included.\n\n  With no busy spans, step 1's candidate is exactly the current result\n  whenever it fits, so every existing `appendedStart` case is unchanged. Cite\n  it as \"plan-calendar-events D7\" in code and tests: plan-today's D7 is\n  already cited in `BlockDrag` and `PlanDayView`.\n  - Why: once tomorrow's meetings are drawn, Add to Tomorrow would put a task\n    on top of the 09:30 standup, and a VoiceOver user wouldn't know.\n  - Busy means D3's busy spans: free events and all-day events never push a\n    task.\n  - Drops don't change: a drop lands where you drop it, even on a meeting.\n    Blocks still never avoid each other (\"overlaps are intentional\").\n  - The contract stays \"append\": it never reaches back into an earlier gap,\n    so blocks added in a row stay in order. Finding the first free slot\n    anywhere was considered and left out (it reorders what you add).\n  - When step 4's fallback places the task over a busy event, VoiceOver\n    announces it (\"Added at 16:00, overlapping Design review\"), so the\n    fallback isn't silent for the path D7 exists for. *(Added by the\n    /autoplan CEO review.)*\n  - Build the `startMinute` hunk as its own small commit, so it rebases onto\n    the anytime batch's `.append` case if that lands first (R5).\n\n- **If a taste call is declined, or R6 fails:**\n  - D2 declined: drop the two `opensEvents` arguments, E6's `DayTimeline` and\n    `EventView` comment edits, the D2 manual checks, and SPEC's \"tap one for\n    its details\".\n  - R6 fails (iOS only; the Mac's events take clicks either way): on iOS,\n    Plan passes `opensEvents: false` to `DayTimeline` and keeps\n    `AllDayEventsRow`'s `true`. SPEC then says \"tap an event for its details;\n    on iPhone and iPad, in the all-day row\".\n  - D7 declined: drop the `BlockDrag` change and its tests, the `startMinute`\n    hunk, the overlap announcement, its Step 1 work and the Add to Tomorrow\n    manual checks.\n  - D8 declined: drop the `CapacityBar` note and its manual check.\n  - D9 declined: drop the two label changes and their manual check.\n  - The whole-day timed rule declined (back to counting middle days): E4 adds\n    `0..<1440` for each whole-day timed event that isn't free, and the tests\n    flip.\n\n"},{"oldText":"  longest ago.\n","newText":"  longest ago. `Sendable`, not `Equatable` (nothing compares caches). The\n  store holds it `@ObservationIgnored`, like the current `cached`: reads from\n  `body` reorder it, and an observed property would redraw in a loop.\n  `store` on a cached day replaces its events and marks it used; `update` on\n  a day that isn't cached does nothing and returns false. The key is the\n  exact `Date` the store passes, always `Calendar.current.startOfDay(for:)`,\n  as now; the cache knows no calendar.\n"},{"oldText":"  | A view asks for another day (launch, Plan's switch to Tomorrow, the first redraw after midnight, the 18:00 flip on activation) | Fetches that day synchronously, caches it, drops the older day past two |\n","newText":"  | A view asks for another day (launch, Plan's switch to Tomorrow, the first redraw after midnight, the 18:00 flip on activation) | Fetches that day synchronously, caches it, drops the least recently used day past two |\n"},{"oldText":"  already prints each fetch's time; check the first switch with it (R1).\n","newText":"  already prints each fetch's time; it also names the day fetched, so the\n  checks can tell today's fetch from tomorrow's. Check the first switch with\n  it (R1).\n"},{"oldText":"  `dayEvents.busy` to `DayCapacity` on both days. It's the lane's spans that\n  aren't free and aren't zero-length, plus `0..<1440` for each whole-day timed\n  event that isn't free. All-day events never add a span.\n","newText":"  `dayEvents.busy` to `DayCapacity` on both days. It's the lane's spans whose\n  events aren't free and aren't zero-length. Nothing in the all-day row adds\n  a span: neither all-day events nor whole-day timed ones.\n  Zero-length is tested on the `CalendarEvent` (`end <= start`), not on the\n  span: the lane gives every event at least a minute, and on the fall-back day\n  an event in the repeated hour runs backwards on the wall clock but still has\n  a real duration, so it counts its lane span. Order: `timed` order;\n  `DayCapacity` doesn't care, and tests compare in that order. `DayEvents`' private memberwise `init` and `static let empty` gain\n  the property.\n"},{"oldText":"  callers don't change).\n","newText":"  callers don't change).\n  - Ids stay unique per occurrence (`CalendarEvent.id`'s promise): tomorrow's\n    timed events are built `on: now` with `start: 1440 + …`, so their ids\n    differ from today's (whose starts are under 1440), and `allDayEvent`'s id\n    gains the day's start, since tomorrow repeats today's all-day titles.\n"},{"oldText":"  in PR #22 and in D3, so the log goes. The fetch timing log stays (E3).\n","newText":"  in PR #22 and in D3, so the log goes. One check first *(added by the\n  /autoplan CEO review)*: it never sampled timed events outside subscribed\n  calendars, so widen it once to timed `.unknown` events grouped by calendar\n  type, run it on the Mac with real calendars, and record the result in D3.\n  If timed \"not supported\" events turn up only on subscribed calendars, the\n  rule stands; if personal calendars report it too, raise it before\n  shipping (a rule by calendar kind is cheaper than the per-calendar option\n  in R2). The fetch timing log stays (E3).\n"},{"oldText":"  `PlanDayView`'s \"Tomorrow shows none yet\".\n","newText":"  `PlanDayView`'s \"Tomorrow shows none yet\". With D1 and D2, more become false\n  and get comment-only edits: `PlanDayView`'s overlay (\"Hidden behind today's\n  events, as on the Today tab\" becomes the day's events),\n  `DayTimeline.opensEvents` (\"Plan's events stay untappable for now\"),\n  `EventContent.opens` (\"Plan leaves it off\") and `EventContent.isNarrow`\n  (\"not every timeline opens events\"). `DayTimeline.swift` is shared with\n  other batches, so that hunk is one comment line (R5). The store and\n  `CalendarEvent` comments go in Step 2; the view comments in Step 3.\n"},{"oldText":"          └─ no ─► fetch(day) ─► cache.store(events, on: day)   (drops the older day past two)\n","newText":"          └─ no ─► fetch(day) ─► cache.store(events, on: day)   (drops the least recently used day past two)\n"},{"oldText":"nonisolated struct CalendarEventCache: Equatable, Sendable {\n","newText":"nonisolated struct CalendarEventCache: Sendable {\n"},{"oldText":"- `capacity(nowMinute:)`: `busy: dayEvents.busy` in both `DayCapacity` calls.\n","newText":"- `capacity(nowMinute:)`: `busy: dayEvents.busy` in both `DayCapacity` calls.\n- `startMinute(atMinute:on:minutes:)`: the append path passes\n  `avoiding:` the busy spans of its own `day` argument (a pending drop's day,\n  built with `DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day)`),\n  not `self.day`'s, to `BlockDrag.appendedStart` (D7). The drop path doesn't\n  change.\n"},{"oldText":"| `Support/SampleEvents.swift` | Tomorrow's samples; `allDayEvent(availability:)` (E5) |\n","newText":"| `Support/SampleEvents.swift` | Tomorrow's samples; `allDayEvent(availability:)` (E5) |\n| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)`, `avoiding` defaulting to `[]` (D7) |\n| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy cases (D7) |\n"},{"oldText":"| `Views/SettingsView.swift` | The Calendars footer (D6) |\n","newText":"| `Views/SettingsView.swift` | The Calendars footer (D6) |\n| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; \"free\" in `EventView`'s two event labels (D9) |\n| `Views/CapacityBar.swift` | An optional note for \"calendar events not counted\" (D8) |\n"},{"oldText":"| `DailyPlannerTests/CalendarEventTests.swift` | Busy-rule cases |\n| `DailyPlannerTests/DayCapacityTests.swift` | Events into capacity, end to end |\n","newText":"| `DailyPlannerTests/CalendarEventTests.swift` | Busy-rule cases, and capacity from events |\n| `DailyPlannerTests/TodayBlocksTests.swift` | `SampleEventsTests` covers tomorrow's samples (E5) |\n"},{"oldText":"`CapacityBar`, `DayTimeline`, `EventView`, `TodayView`, `PlanView`,\n`DailyPlannerApp`.\n","newText":"`TodayView`, `PlanView`, `DailyPlannerApp`, and no code in `DayTimeline`.\n"},{"oldText":"1. **Support, test first.** `CalendarEventCache` and `DayEvents.busy` with\n   their tests.\n2. **Store.** The cache, the refetch of each cached day, the time zone clear,\n   and E6's deletions.\n3. **Plan and samples.** The `PlanDayView` hunks, E5's samples, previews.\n4. **Docs.** The Settings footer, SPEC, TODOS, and a status line at the top\n   of this plan.\n","newText":"1. **Support, test first.** `CalendarEventCache`, `DayEvents.busy` and\n   `BlockDrag.appendedStart(avoiding:)` with their tests.\n2. **Store.** First E6's one-off check on the Mac (widened facts log, result\n   into D3). Then the cache, the refetch of each cached day, the time zone\n   clear, E6's deletions and its store and `CalendarEvent` comments.\n3. **Plan, samples and views.** The `PlanDayView` hunks (D7's `startMinute`\n   hunk as its own commit), E5's samples and their tests, previews, the\n   Settings footer (D6), the bar's note (D8), the \"free\" labels (D9), and\n   E6's view comments, batched for the pregate.\n4. **Docs.** SPEC, TODOS, and a status line at the top of this plan.\n"},{"oldText":"  - A whole-day timed event counts `0..<1440`.\n","newText":"  - A whole-day timed event doesn't count, busy or free (it's in the all-day\n    row); a multi-day timed event counts on its first and last days only.\n"},{"oldText":"- **Capacity from events** (`DayCapacityTests`): the E5 day (two overlapping\n  meetings, a free one, an all-day busy one, a holiday) reads 15h free.\n  On today at 14:00, a 13:30–14:30 meeting counts 30 minutes.\n","newText":"  - On the fall-back day, an event from 02:30 CEST to 02:15 CET (the repeated\n    hour) counts its lane span, its real duration.\n- **Capacity from events** (`CalendarEventTests`, which has the Berlin\n  helpers): a hand-built day matching E5 (Standup 09:30–10:00, Dentist\n  11:00–12:00, Design review 14:00–15:00 and 1:1 14:30–15:30, a free Gym\n  07:00–08:00, an all-day busy event and an all-day `.unknown` holiday) gives\n  `DayCapacity(planned: [], hours: .default, busy: day.busy)` 15h free, and\n  with a 09:00–18:00 range, 6h free (9h minus 3h). On today at 14:00\n  (`from: 840`), a 13:30–14:30 meeting counts 30 minutes.\n- **Samples** (`SampleEventsTests` in `TodayBlocksTests`): at launch hours 0,\n  12 and 23, tomorrow's own samples (by their ids) are all on tomorrow: 5\n  timed and 2 all-day, with the birthday selection default changing nothing.\n  Tomorrow's busy spans give 15h free at every hour (today's free \"Lunch with\n  Sam\" can spill past midnight at 23:50 but doesn't count). Every sample id is\n  unique.\n"},{"oldText":"  - `days` lists the cached days; `removeAll` empties it.\n","newText":"  - `days` lists the cached days; `removeAll` empties it.\n  - `store` on a cached day replaces it and marks it used; `update` on an\n    uncached day returns false and caches nothing.\n- **Append over busy events** (`BlockDragTests`, D7):\n  - With no busy spans, every existing `appendedStart` case is unchanged.\n  - After a block ending at 09:30, with a 09:30–10:00 busy event, a 30m task\n    starts at 10:00.\n  - Back-to-back events (09:30–10:00, 10:00–11:00) push it to 11:00;\n    overlapping and unsorted spans give the same result.\n  - A task that ends exactly when the next event starts stays put; a gap too\n    short for it is skipped.\n  - Busy spans before the start don't move it.\n  - When nothing fits before the range end, it starts after the last block,\n    as before. With no blocks and a busy span covering the bounds\n    (360..<1440), it starts at the lower bound, 360.\n  - On today at 14:07 (bounds 855..<1440), after a block at 540..<600 and with\n    a busy span 840..<900, a 30m task starts at 900, not before now.\n  - After a block ending at 600, bounds 360..<1440, a busy span ending off the\n    grid (600..<610) moves a 30m task to 615.\n"},{"oldText":"- Switching to Today and back shows each day's events with no visible hitch.\n  The DEBUG log shows one fetch for the first switch and none after (E3).\n","newText":"- With the Settings range at 09:00–18:00, tomorrow reads \"6h free\": the\n  meetings take a real share of a working day.\n- Revoking calendar access (`xcrun simctl privacy booted revoke calendar\n  de.lucaveh.DailyPlanner`, then relaunch without `-seedEvents`): Plan's bar\n  shows the \"not counted\" note (D8). With VoiceOver, a free event reads\n  \"free\" (D9).\n- With VoiceOver on, fill tomorrow until Add to … has no free slot left: the\n  next add announces the event it overlaps (D7).\n- On a tomorrow with no blocks (remove the dropped one first), Add to\n  Tomorrow with 1h tasks fills 06:00, 07:00 and 08:00 (the free Gym event\n  doesn't push), then lands the fourth at 10:00, past the Standup (D7).\n- Add to Tomorrow on a task with no estimate: the waiting ghost sits where D7\n  places it, moves when the prompt's length changes, and the block lands where\n  the ghost was.\n- Switching to Today and back shows each day's events.\n"},{"oldText":"  over an event still lands on that slot (R6). A block drag across the lane\n  still works.\n","newText":"  over an event still lands on that slot (R6), and a tap-and-hold on an event\n  doesn't start a drag. A block drag across the lane still works.\n"},{"oldText":"**Mac with real calendars:**\n\n","newText":"**iPad simulator with `-seedEvents`:**\n\n- Tapping an event on Plan opens the popover pointing at it (D2).\n- A backlog drag from the left pane dropped over an event lands on that slot,\n  and a tap-and-hold on an event doesn't start a drag (R6).\n\n**Mac with real calendars** (the `-seedEvents` stub never fetches, so the\ncache and fetch checks belong here):\n\n- Switching Plan to Tomorrow and back shows no visible hitch. The DEBUG log\n  shows one fetch for the first switch and none on later switches or redraws;\n  fetches happen again only on activation (`refresh()`) or a store change\n  (E3).\n"},{"oldText":"- Two windows, one on Today and one on Plan Tomorrow: no repeated fetches in\n  the log while both are open.\n- Clicking an event on Plan opens the popover beside it (D2).\n","newText":"- Two windows, one on Today and one on Plan Tomorrow: no fetches in the log\n  from redraws while both are open; only activation or a store change\n  refetches, once per cached day.\n- Clicking an event on Plan opens the popover beside it (D2), and a backlog\n  drop over a now-clickable event still lands.\n"},{"oldText":"- **R5: Merging with the parallel batches.** The anytime batch edits\n  `PlanDayView` (its strip with Remove likely sits next to `allDayRow` in the\n  same stack); the evening reminder may edit `SettingsView`. This slice's\n  hunks are the ones listed above; whoever merges second rebases. A note for\n  the anytime session is in the shared notes folder.\n","newText":"- **R5: Merging with the parallel batches.** The anytime batch's shared note\n  plans, in `PlanDayView`, a strip between `capacityBar` and `timeline` and\n  `PendingDrop.minute: Double?` becoming `placement: .at | .append |\n  .anytime`, plus an \"Add to … (Anytime)\" path; additive changes to\n  `Support/BlockDrag.swift`; and in its PR 2, a rework of `DayTimeline`'s drop\n  input. D7's `startMinute` hunk sits on the same append branch that becomes\n  `.append`, and both batches add to `BlockDrag.swift`. The rule after either\n  merge order: `.append` passes `avoiding:` the day's busy spans; `.anytime`\n  never calls `appendedStart`; `.at` (a drop) is unchanged. The evening\n  reminder may edit `SettingsView`. This slice's hunks are the ones listed\n  above; whoever merges second rebases. The shared\n  notes folder has a note for the anytime session listing these hunks,\n  including `startMinute` and `BlockDrag` for D7, and an idea for the\n  evening-reminder batch (a \"Tomorrow: N events, Xh free\" line, C6). Both\n  are already written.\n"},{"oldText":"  untappable and open only the all-day row.\n- **R7: Whole-day timed events count from the all-day row** (the second cost\n  under D3's A). Rare. If it confuses, count them only on the days they're in the\n  lane.\n","newText":"  untappable on iOS and open only the all-day row there; the Mac keeps both.\n- **R7: Multi-day timed events don't count on their middle days.** A trip or\n  conference entered with times leaves the days between at full free time,\n  like an all-day event. If that's missed, count whole-day timed events that\n  aren't free (the earlier version of this rule).\n- **R8: The default range makes free time large.** The default 06:00–24:00\n  range is 18 hours, so 3h of meetings reads \"15h free\" and the bar rarely\n  turns amber. Setting the Settings range to working hours already makes the\n  number meaningful (a block outside the range still shows). Separating\n  capacity hours from visible hours is a decision for you at /autoplan's final\n  gate (a User Challenge), not part of this slice.\n"},{"oldText":"  timed events count unless shown as Free, all-day events don't, and\n  overlapping events count once.\"\n","newText":"  timed events in the timeline count unless shown as Free, events in the\n  all-day row don't, and overlapping events count once. Without calendar\n  access the bar says events aren't counted.\"\n"},{"oldText":"**`docs/TODOS.md`:** tick \"Calendar events on Plan Tomorrow\". Add, under Step\n2, the follow-ups this slice leaves: R4's free-event style, and R2's\nper-calendar option, each only \"if missed in daily use\".\n","newText":"**`docs/TODOS.md`:** tick \"Calendar events on Plan Tomorrow\". In the ticked\n\"Capacity bar\" line, drop \"(… ships with no events subtracted … the calendar\nitem below passes them)\", which is no longer true. Add, under Step 2, the\nfollow-ups this slice leaves, each only \"if missed in daily use\": R4's\nfree-event style (and \"Show As\" in the event details), R2's per-calendar\noption, and a marker on blocks that overlap a busy event (D4).\n"},{"oldText":"- **History is short.** The day summary shipped in #27, so the 14-day window\n  is barely full.\n","newText":"- **History is short.** The day summary shipped in #27 on 2026-11-12, so\n  the 14-day window isn't full yet.\n"},{"oldText":"What would unblock it: two weeks of reviews with this bar, then a count of\ndone blocks whose actual time equals the planned time in the window. If most\ndo, the confirm's default needs rethinking before the factor means anything.\n","newText":"What would unblock it: count, now, the done blocks whose actual time equals\ntheir planned time (a one-off DEBUG query; it doesn't depend on this slice).\nIf most do, the confirm's default needs rethinking before the factor means\nanything. Revisit once the 14-day window is full. That count, not more\ncalendar polish, is the better next step: the review loop and honest\nestimates are what set this app apart; subtracting meetings is what others\nalready do.\n"},{"oldText":"   leave Plan's events untappable.\n","newText":"   leave Plan's events untappable. /autoplan auto-decided yes; confirm at its\n   final gate.\n2. **Add to … steps over busy events (D7).** Yes (recommended), or keep\n   appending right after the last block, meetings or not. /autoplan\n   auto-decided yes; confirm at its final gate.\n3. **The drag hint beside events, on either day (C7).** Decided in the\n   design review.\n4. **Whole-day timed events follow the lane (D3), the overlap announcement\n   (D7), the \"not counted\" note (D8) and \"free\" for VoiceOver (D9).**\n   /autoplan auto-decided yes as taste calls; confirm at its final gate.\n5. **Capacity hours apart from visible hours (R8).** A User Challenge at\n   /autoplan's final gate; not in this slice either way.\n"},{"oldText":"   rejected.\n","newText":"   rejected.\n\n## Acceptance criteria\n\nThe review's accepted requirements, phase by phase. A later bullet that says\nit refines an earlier one wins.\n\n"}]} -->

Methodology loaded: `plan-ceo-review` (SKILL.md + sections/review-sections.md),
2,223 lines, ranges 1–600, 601–1200, 1201–1800, 1801–2223 (EOF).

**Pre-review audit.** Only this plan differs from `main` (9d97e15). No stashes.
Hot files in the last 30 days: `docs/TODOS.md` (26), `Views/DayTimeline.swift`
(15), `Views/TodayView.swift` (13). Three sibling batches run in their own
worktrees (anytime blocks, review lifecycle, evening reminder); none has
landed. `origin/main` has no commit since 2026-11-13 touching
`CalendarEventStore`, `PlanDayView` or `CalendarEvent` (already-done check).
Brain cache is cold; no binding decisions on this branch.

**Taste calibration.** Good references: `Support/DayCapacity.swift` (pure value
type, clamps, label and spoken label side by side, fully tested) and
`Support/CalendarSelection.swift` (Foundation-only rules the store maps
EventKit onto). Pattern to avoid: logic that only lives in a view body
(`PlanDayView.dayEvents`' `isToday ? … : []` guard is exactly that).

**Landscape.** Motion treats a Busy all-day event as blocking the whole day
and a Free one as open ([Motion KB](https://help.usemotion.com/product-and-feature-guides/calendar/events/scheduling-all-day-events-in-motion-blocking-or-allowing-tasks)).
Reclaim notes all-day events are the exception to busy-by-default in Google
and Outlook ([Reclaim help](https://help.reclaim.ai/en/articles/4129406)).
Sunsama lets you exclude multi-day all-day events from import, for travel-day
annotations ([Sunsama](https://help.sunsama.com/docs/importing-meetings)).
- Layer 1: honour Show As, with all-day events free by default (Google,
  Outlook).
- Layer 3: on iCloud, all-day events report busy and Show As is often not
  editable, so honouring it would zero the bar for markers. "All-day never
  counts" is the iCloud-correct reading of the same intent. Matches D3 A.

**0A Premise challenge.** The real problem: the capacity bar's free time
ignores meetings, so it overstates free time on exactly the days that need
care, and Plan Tomorrow hides tomorrow's meetings, so you plan blind and then
cross-check Calendar. Target: plan around real commitments with a bar you can
trust. Do nothing: SPEC's promise ("free = range minus events") stays broken
and Plan Tomorrow over-commits meeting-heavy days. The plan fixes the pain
directly, not a proxy.

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | `DayCapacity` already takes and merges busy spans | `Support/DayCapacity.swift:23`, `:31` | verified |
| P2 | Every caller passes no busy spans | `Views/PlanDayView.swift:197-205` | verified |
| P3 | The store caches one day | `Services/CalendarEventStore.swift:63`, `:143` | verified |
| P4 | Only two callers ask for events, for today and P | `Views/TodayView.swift:35`, `Views/PlanDayView.swift:163`, `Views/PlanView.swift:140` | verified |
| P5 | Hidden calendars are filtered in the fetch | `Services/CalendarEventStore.swift:252-254` | verified |
| P6 | Cancelled and declined events are dropped | `Services/CalendarEventStore.swift:272-274` | verified |
| P7 | Whole-day timed events go to the all-day row | `Support/CalendarEvent.swift:105` | verified |
| P8 | The stub returns fixed events for every day | `Services/CalendarEventStore.swift:135-138` | verified |
| P9 | Tests compile only Models and Support | `project.yml:56-59` | verified |
| P10 | Pregate runs the macOS test build on `DailyPlanner/**` | `.gstack/pregate.json` guard `xcodebuild-macos-tests` | verified |
| P11 | calDAV all-day events report busy; subscribed report not supported | PR #22 Facts table | measured elsewhere (PR #22) |
| P12 | Fetches take 3.8–16.5 ms after a 72.6 ms first one | PR #22 timings | measured elsewhere; re-measure (R1) |
| P13 | iCloud events often lack Show As | Apple Community threads, Calendly help | unverified (community reports) |

unverified=1 (P13). It supports D3 A but D3 A was your call, so it doesn't
block anything.

**0B Existing code leverage.**
- Busy merge and clipping: `DayCapacity.busyMinutes` (reused, unchanged).
- Event minutes on the day: `DayEvents.Timed.span` (reused by `busy`).
- Calendar filtering: `CalendarSelection` in the fetch (reused).
- Event details on tap: `opensEvents` on `DayTimeline` and `AllDayEventsRow`,
  shipped in #38 (reused).
- Append placement: `BlockDrag.appendedStart` (extended with `avoiding:`).
- Only new code: `CalendarEventCache` (replaces the one-day tuple) and
  `DayEvents.busy`. Rebuilding the cache inside the store instead was rejected:
  the eviction rule then has no hostless test.

REALITY: premise-table pass 13 premises, unverified=1 (P13, community reports) DailyPlanner/Support/DayCapacity.swift:23
REALITY: already-done pass no commit on origin/main since 2026-11-13 touches the named files DailyPlanner/Services/CalendarEventStore.swift:63
REALITY: surface-check pass named commands exist: xcodegen generate, xcodebuild test (pregate guard), -seedEvents (SampleEvents.launchArgument) .gstack/pregate.json:13
REALITY: binding-decisions pass no branch decisions; plan honours calendar-settings D1/D2/D5 and plan-today D3/D10/D11 docs/plans/plan-today.md:176
REALITY: numbers finding 15h free is computed from E5 samples [estimated until run]; fetch timings are PR #22's [re-measure before gate] DailyPlanner/Support/SampleEvents.swift:30
REALITY: deferred-asks pass no linked issue; the todo's asks are all covered (tomorrow's events, busy spans on both bars, the all-day decision) docs/TODOS.md:113
REALITY: pr-count pass no ship-policy; one PR for this batch (default) docs/plans/plan-calendar-events.md:1

**0C Dream state.**

```
  CURRENT STATE                 THIS PLAN                       12-MONTH IDEAL
  Plan shows today's      --->  Both days show events;    --->  Plan is one honest picture:
  events only; the bar          the bar subtracts busy          meetings, tasks and free time
  ignores them; tomorrow        time (all-day never);           agree; adding work avoids
  is planned blind              Add to … avoids meetings        meetings; the bar scales by
                                                                your pace (accuracy factor);
                                                                the evening reminder says
                                                                "3 meetings, 15h free"
```

It moves toward the ideal: the busy rule and the two-day cache are what the
accuracy factor and an evening summary would build on.

**0D.** No new approach decision. The approach is settled in the plan, D3's
all-day half is your answer, and D2 is a taste call for the final gate.

**0E Mode.** SELECTIVE EXPANSION (autoplan override; auto-decided). About 11
files change, 1 new type. It adds a capability to shipped code, so harden the
scope and offer cherry-picks one by one.

**0G HOLD checks.**
1. Complexity: 11 files is over 8, but 7 are tests, docs or one-line hunks;
   one new type. Fewer moving parts isn't possible without losing the cache's
   test.
2. Minimum change for the goal: `DayEvents.busy`, the cache, the `PlanDayView`
   hunks. Deferrable without blocking: E6's log deletion and D2's taps. Both
   are in the blast radius and small, so they stay (P2).
3. Invariants kept: `DayCapacity` unchanged; Today unchanged; drops unchanged.

**0G 10x check.** The 10x version is a Plan view that plans around your
calendar for you: free time is real open time, adding work lands in real gaps,
and the bar says whether tomorrow fits at your actual pace. This plan delivers
the first two parts' foundation (busy spans everyone shares) for little extra.

**Delight scan and cherry-picks** (each auto-decided under SELECTIVE
EXPANSION):

| # | Proposal | Effort | Decision | Reasoning |
| --- | --- | --- | --- | --- |
| C1 | Add to … steps over busy events (D7) | S | ACCEPTED (taste) | In the blast radius (`PlanDayView`, `BlockDrag`), under a day (P2). Without it, the non-drag and VoiceOver path drops tasks onto meetings the moment tomorrow's events are drawn |
| C2 | Bar shows the busy share ("3h events" or a second segment) | S | SKIPPED | D5 keeps the label; the events are drawn right under it (P5) |
| C3 | Free events drawn lighter or outlined | S | DEFERRED | Touches `EventView` and Today, outside the radius (P3); pending write in Docs → TODOS |
| C4 | VoiceOver reads "free" on free events | S | DEFERRED | Same files as C3; folded into the same pending TODO |
| C5 | The drop ghost tints when it overlaps an event | M | SKIPPED | `DayTimeline` belongs to other batches too; a drop on a meeting is a deliberate choice |
| C6 | The evening reminder says "Tomorrow: N events, Xh free" | M | DEFERRED | Belongs to the evening-reminder batch; noted in the shared notes folder for it |
| C7 | Keep the "drag a task" hint visible when events reserve the lane | S | PENDING (design phase) | UI placement question; owner: Phase 2 |

**Decision ledger (CEO)**

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
| --- | --- | --- | --- | --- | --- |
| D3 (user) | All-day events and free time | A: never count | — | approved | User reply "Never count (A)", 2026-11-13 |
| D2 (CEO, 0D) | Event taps on Plan | yes (`opensEvents: true` on both days) | no taps | approved (taste) | /autoplan auto-decision, recommended option; surfaced at the gate |
| C1 (CEO, 0G) | Add to … over busy events | D7 as written | keep append-after-last-block | approved (taste) | /autoplan auto-decision, P2; surfaced at the gate |
| C2 (CEO, 0G) | Busy share in the bar | skipped | — | declined | /autoplan auto-decision, P5 |
| C3+C4 (CEO, 0G) | Free events look and read different | deferred | — | deferred | /autoplan auto-decision, P3; pending TODOS write (Docs) |
| C5 (CEO, 0G) | Drop ghost tint over events | skipped | — | declined | /autoplan auto-decision, P5 |
| C6 (CEO, 0G) | Evening reminder summary | deferred to its batch | — | deferred | /autoplan auto-decision, P3; shared notes |
| C7 (Design) | Drag hint with events | pending | — | unresolved | owner: Phase 2 |

<!-- autoplan-accepted:ceo -->
- D1: Plan shows the planned day's events on both days (lane and all-day row); verified by the manual checks on Tomorrow with `-seedEvents` and real calendars.
- D2: `opensEvents: true` on Plan's `DayTimeline` and `AllDayEventsRow` on both days; verified manually, including R6 (a backlog drop over an event still lands; tap-and-hold doesn't start a drag).
- D3: busy rule: timed events count unless Free (tentative, unavailable and `.unknown` count); whole-day timed events count 0..<1440; zero-length events don't; all-day events never count. Tests: the `DayEvents.busy` cases in Tests.
- D4: overlapping events count once; blocks don't reduce busy time; spans are the lane's wall-clock spans; clipped to the Settings range and to now on today. Tests: capacity-from-events cases (15h free; 30 minutes left of a 13:30–14:30 meeting at 14:00).
- D5: bar wording unchanged.
- D6: Calendars footer reads "Calendars turned off here don't show on Today or Plan, and don't count against free time."
- D7: Add to … steps over busy events, falls back to after the last block when nothing fits; drops unchanged. Tests: the append-over-busy cases in Tests; manual check of the fourth Add landing at 10:00.
- E1–E6 as written: two-day LRU cache with its tests; fetch triggers per the E2 table (time zone change clears and bumps revision); synchronous fetch with a DEBUG timing check of the first switch; `DayEvents.busy` in Support; tomorrow's samples reading 15h free; facts log and stale comments removed.
- Docs: SPEC and TODOS changes as written, including the deferred free-event style and VoiceOver "free" follow-up.
- Refines D2: as confirmed at the final gate; if R6's drop check fails, only `AllDayEventsRow` opens and Plan's timed events stay untappable.
- Refines D3/E4: zero-length is `event.end <= event.start` on the `CalendarEvent`; a fall-back-day event in the repeated hour counts its lane span (test in Tests).
- Refines D7: the four-step algorithm in D7, with busy spans taken from `startMinute`'s own `day` argument; confirmed at the final gate.
- Refines E1: `CalendarEventCache` is `Sendable` (not `Equatable`) and held `@ObservationIgnored` by the store.
- Refines E5: sample ids unique per occurrence (timed built with `start: 1440 + …`, all-day ids include the day); `SampleEventsTests` checks tomorrow at launch hours 0, 12 and 23 (counts, 15h free, unique ids).
- Refines E6: also the stale comments on `DayTimeline.opensEvents` and `EventContent.opens` (comment-only hunks).
- Refines Docs: TODOS also gets R2's per-calendar "counts as busy" follow-up, only if missed in daily use.
- Refines Manual verification: the fetch-count and hitch checks run on the Mac with real calendars, not under `-seedEvents`.
- Refines D7 (spec pass 2): the candidate starts at `max(firstLine(atOrAfter: latest block end), lower of dayBounds(bounds))`, or that lower bound with no blocks; it walks past overlapping busy spans to `firstLine(atOrAfter:)` their ends; it is returned when `candidate + BlockLength.clamped(minutes) <= upper of dayBounds(bounds)`, else the current `clampedStart`/`endingByMidnight` result. With no busy spans every existing `appendedStart` test passes unchanged. Extra tests: now 14:07 with block 540..<600 and busy 840..<900 gives 900 for 30m; a busy span 600..<610 gives 615. Cited as "plan-calendar-events D7".
- Refines D2/D7/R6 fallbacks: the plan's "If a taste call is declined, or R6 fails" list governs what is dropped; the R6 fallback is iOS-only (timed events untappable on iOS, all-day row still opens) with the matching SPEC wording.
- Refines Tests: a whole-day timed event shown as Free doesn't count; `store` on a cached day replaces and marks used; `update` on an uncached day returns false; `SampleEventsTests` counts tomorrow's own sample ids (5 timed, 2 all-day) and 15h free at launch hours 0, 12 and 23.
- Refines E6 and Steps: also `PlanDayView`'s overlay comment and `EventContent.isNarrow`'s comment; store and `CalendarEvent` comments in Step 2; the Settings footer and view comments in Step 3; Step 4 is docs only.
- Refines Manual verification: an iPad simulator check (popover points at the event; a backlog drop over an event lands); the Mac fetch checks expect no fetch on redraws or later switches, with refetches only on activation or a store change.
- Refines D6 (spec pass 3): only the footer's last sentence changes, to "Calendars turned off here don't show on Today or Plan, and don't count against free time."; its first sentence stays.
- Refines Tests (spec pass 3): D7 with no blocks and a busy span covering the bounds starts at 360; the off-grid test is "after a block ending at 600, bounds 360..<1440, 30m, gives 615"; `DayEvents.busy` lists `timed` order, then whole-day spans.
- Refines Manual verification (spec pass 3): the Add to Tomorrow sequence starts on a tomorrow with no blocks; the estimate-prompt ghost follows D7 and the block lands where it was; tap-and-hold on an event doesn't start a drag (iPhone, iPad); on the Mac a backlog drop over a clickable event still lands.
- Refines Docs and R5 (spec pass 3): TODOS' ticked "Capacity bar" line loses its "ships with no events subtracted" note; after merging with the anytime batch, `.append` passes `avoiding:`, `.anytime` never calls `appendedStart`, `.at` is unchanged; the R6 fallback is iOS-only.
- Refines D3/E4 (CEO voices, taste): nothing in the all-day row counts, including whole-day timed events; a multi-day timed event counts on its first and last days only; tests flip accordingly (supersedes "whole-day timed events count 0..<1440").
- Refines D4 (CEO voices): the bar doesn't show a block sitting on a meeting; a marker for that is a TODO.
- Adds D7 (CEO voices, taste): when the fallback overlaps a busy event, VoiceOver announces it; the contract stays "append"; the `startMinute` hunk is its own commit; manual check with VoiceOver.
- Adds D8 (CEO voices, taste): without full access the capacity bar shows and speaks a note that calendar events aren't counted; `CapacityBar` gains an optional note; manual check by revoking access.
- Adds D9 (CEO voices, taste): event accessibility labels add "free" for free events, on Today and Plan; manual VoiceOver check.
- Adds E6 one-off check (CEO voices): before deleting the facts log, widen it to timed `.unknown` events by calendar type, run it on the Mac and record the result in D3; raise before shipping if personal calendars report it.
- Adds E3 (CEO Section 8): the DEBUG fetch log names the day fetched.
- Adds Tests (CEO voices): the E5 day with a 09:00–18:00 range gives 6h free; manual check at that range.
- Refines Docs (CEO voices): TODOS follow-ups are R4's style plus a details "Show As" row, R2's option, and a marker on blocks over busy events; SPEC says events in the all-day row don't count and that the bar notes missing calendar access.
<!-- /autoplan-accepted:ceo -->

**0H CEO plan and spec review.** Saved at
`~/.gstack/projects/LucaAlv-daily-planner/ceo-plans/2026-11-13-plan-calendar-events.md`.
Spec review: 3 launches (scores 7, 7, 8). Pass 1 raised 20 issues, pass 2 16
(including a real D7 bug: the first algorithm skipped the bounds' lower clamp
and would have broken three existing `BlockDragTests`), pass 3 17. All applied;
pass 3's fixes verified 17 of 17 by text check, not re-reviewed (cap). Metrics
appended to `analytics/spec-review.jsonl` (iterations 3, found 53, fixed 35,
remaining 17, score 8). Document approval: A, approve both documents
(auto-decided; they reflect the ledger exactly).

**0I Temporal interrogation** (human team / CC+gstack):
- Hour 1, foundations (~1h / ~10 min): `DayEvents` is where the lane's minutes
  come from; `DayCapacity` already unions busy spans; `appendedStart` and
  `placementBounds` define Add to …; the stub never touches the cache.
- Hours 2–3, core logic (~3h / ~30 min): `CalendarEventCache` and its tests;
  `DayEvents.busy` (zero-length on the event, fall-back hour, whole-day spans);
  D7's four steps with the `dayBounds` clamp. Ambiguity they'd hit, now
  answered in the plan: the cache key, the busy order, `update` on an uncached
  day, which day's busy spans `startMinute` uses.
- Hours 4–5, integration (~3h / ~30 min): the store swap (refetch both days,
  time zone clears, `@ObservationIgnored`); `PlanDayView` hunks; samples with
  unique ids. Surprise risks: the anytime batch's `PendingDrop.placement`
  rewrite on the same branch (R5), drops over tappable events (R6).
- Hours 6+, polish and tests (~4h / ~40 min): previews, the stale comments,
  manual checks on iPhone, iPad and the Mac; the Mac fetch-count check is the
  only proof the cache works with EventKit.
- Feasibility blockers: none. Pending choices: D2 and D7 (final gate), C7
  (design phase).

### CEO phase: dual voices

Both voices reviewed snapshot `ceo aed64679…` (Implementation plan only).

**Claude CEO subagent** (completed, INPUT matched): approve with changes.
- F1 high: the 06:00–24:00 default makes "15h free" nearly meaningless;
  capacity should be working hours minus meetings.
- F2 medium: D4's "the bar shows the conflict" is false; D7's fallback is
  silent.
- F3 medium: whole-day timed events contradict "all-day events don't";
  adopt R7's alternative (what's in the lane counts).
- F4 medium: timed `.unknown` counting rests on thin evidence and E6 deletes
  the only tool to check it.
- F5 medium: #27 merged 2026-11-12, so the 14-day window isn't full; the
  default-confirm count can run now.
- F6 medium: D7's hunk sits where the anytime batch restructures; make it a
  separate commit.
- F7 medium: this is parity with Sunsama, Motion and others; keep it lean and
  put the accuracy count next.
- Agreed: D3-A, D2 with the iOS-only fallback, D6, deferring the accuracy
  factor, E1, E3.

**Codex CEO voice** (completed, `OUTSIDE_STATUS: completed provider=codex`,
model gpt-6-astra): VERDICT FINDINGS.
1. High: calendar whitespace isn't usable capacity; the 18h default is an
   assumption about someone's life.
2. High: D4's conflict claim is false; positions and fragmentation are
   invisible to the bar.
3. High: D7 silently falls back onto a meeting and never reaches earlier
   gaps.
4. High: missing calendar access reads as an empty calendar (maximum free).
5. High: no user control over what counts (subscribed calendars, genuine
   all-day commitments).
6. Medium: free vs busy now drives behaviour but isn't explained (look,
   VoiceOver, details).
7. Medium: acceptance criteria test arithmetic, not the evening habit.

```
CEO DUAL VOICES — CONSENSUS TABLE:
  Dimension                            Claude  Codex  Consensus
  1. Premises valid?                    partly  partly CONFIRMED: D4's conflict claim is false (fixed)
  2. Right problem to solve?            yes*    yes*   CONFIRMED: right problem; the 18h baseline undercuts it (User Challenge)
  3. Scope calibration correct?         lean    grow   DISAGREE: Codex wants overrides now; Claude keeps them "if missed" (taste: keep lean)
  4. Alternatives sufficiently explored? no     no     CONFIRMED: R7's lane rule, a kind-based rule, D7's slot search were thin (addressed)
  5. Competitive/market risks covered?  no      no     CONFIRMED: parity feature; the distinctive loop is the review and estimates
  6. 6-month trajectory sound?          risk    risk   CONFIRMED: trust risk if free time stays large or silently wrong
```

Dispositions (each auto-decided, logged in the audit trail):

| # | Finding | Voices | Disposition |
| --- | --- | --- | --- |
| V1 | D4 conflict wording false | both | Fixed (mechanical); overlap marker → TODO |
| V2 | 18h default makes free time meaningless | both | **User Challenge UC1** (separate capacity hours from visible hours); mitigation now: 09–18 test and manual check, R8 |
| V3 | Whole-day timed events vs "all-day don't" | Claude | Taste: adopted the lane rule (D3), R7 rewritten |
| V4 | Timed `.unknown` evidence; E6 deletes the tool | Claude (+Codex 5) | Mechanical: one-off widened log before E6, result into D3 |
| V5 | Stale accuracy-factor fact; count can run now | Claude | Fixed (mechanical) |
| V6 | D7 coupling with the anytime batch | Claude | Mechanical: separate rebasable commit |
| V7 | D7 fallback silent; earlier gaps | both / Codex | Taste: VoiceOver announces the overlap; contract stays "append" |
| V8 | Missing access reads as empty calendar | Codex | Taste: D8 note on the bar |
| V9 | Free/busy unexplained | Codex | Taste: D9 spoken "free"; visual style and details row stay TODO |
| V10 | User control over what counts | Codex | Deferred (R2 TODO "if missed"); Claude's F7 argues lean |
| V11 | Test the habit, not the arithmetic | Codex | Skipped: personal app; "if missed in daily use" already encodes the check; the accuracy count (V5) is the next measurable step |
| V12 | Fold the Refines bullets | Claude (note) | Skipped for now: the plan body is authoritative and agrees with them |

### CEO phase: review sections

**Current scope.** Mode SELECTIVE EXPANSION (auto-decided). Approved: D3-A
(user), D2, D7 incl. overlap announcement, D8, D9, D3's lane rule (taste,
gate). Deferred: C3 visual style, details "Show As", R2 per-calendar option,
overlap marker, C6 (evening batch). Rejected: C2, C5, V11. Pending: C7
(design phase), UC1 (gate).

**Section 1: Architecture.**

```
                ┌───────────────── EventKit (EKEventStore) ─────────────────┐
                │ EKEventStoreChanged · didBecomeActive · TZ change          │
                └──────────────┬────────────────────────────────────────────┘
                               │ fetch(day) ≤ 2 per refetch
  CalendarSelection ──filter──►│
                       ┌───────▼─────────────────────────┐
                       │ CalendarEventStore (@Observable) │  revision ↑ on change
                       │  @ObservationIgnored cache:      │
                       │  CalendarEventCache (≤2 days,LRU)│◄── NEW (Support)
                       └───────┬─────────────────────────┘
                 events(on: today)            events(on: P)
                       │                            │
                ┌──────▼──────┐              ┌──────▼─────────────────────────┐
                │ TodayView   │              │ PlanDayView(day: P)             │
                │ DayEvents   │              │  DayEvents(…).timed/allDay/busy │◄── busy NEW
                └─────────────┘              │   ├─ AllDayEventsRow(opens)     │
                                             │   ├─ CapacityBar(cap, note D8)  │
                                             │   │    └ DayCapacity(busy:)     │ unchanged
                                             │   ├─ DayTimeline(opens)         │
                                             │   └─ startMinute → BlockDrag    │
                                             │        .appendedStart(avoiding:)│◄── D7 NEW
                                             └─────────────────────────────────┘
```

Data flow, four paths for `events(on:)` → bar:
- Happy: cached or fetched events → `DayEvents.busy` → `DayCapacity` subtracts.
- Nil: no store (previews) → `[]` → bar = range; D8 doesn't show (no store
  to ask).
- Empty: access granted, no events → `[]` → bar = range, correct.
- Error: access not granted, or every calendar hidden → `[]`. Not granted
  now shows D8's note. Every calendar hidden is a user choice; the Settings
  footer says hidden calendars don't count (D6).

Cache state (per day key):

```
  absent ──events(on:) miss──► cached(used) ──another day stored──► (LRU) evicted
     ▲                             │  ▲                                   │
     │        removeAll (TZ, Settings, access)                           │
     └─────────────────────────────┘  └── refetch: update in place ──────┘
  Invalid: a third live day (capacity 2 drops LRU); update on absent day (no-op).
```

Coupling: new `PlanDayView → BlockDrag(avoiding:)` and `PlanDayView →
store.access` (D8). Both are narrow parameters. Scaling: two days, a handful
of events; nothing grows. SPOF: EventKit; its failure is an empty list (see
Section 2). Security: no new surface. Rollback: revert the PR; no data or
schema touched, minutes. Value test: no new process artifacts; the shared
notes serve the sibling batches (their consumers) and retire on merge.
Finding: none beyond those fixed in Step 0 and the voices.

**Section 2: Error & Rescue Map.**

```
  CODEPATH                     | WHAT CAN GO WRONG                     | CLASS
  -----------------------------|---------------------------------------|------------------
  store.events(on:)            | access not granted                    | AccessUnavailable
                               | every calendar hidden                 | EmptySelection
                               | EventKit returns nothing (pre-grant)  | StaleStore
  store.refetch()              | events changed mid-read (sync burst)  | ChangedDuringBurst
  CalendarEventCache           | third day stored                      | Eviction (expected)
  DayEvents.busy               | backwards wall clock (fall-back hour) | DSTRepeat
  BlockDrag.appendedStart      | no slot fits before the bound         | NoFreeSlot
  PlanDayView.startMinute      | day changed under a pending prompt    | StaleDay

  CLASS              | RESCUED? | RESCUE ACTION                          | USER SEES
  -------------------|----------|----------------------------------------|---------------------------
  AccessUnavailable  | Y        | D8 note; Settings explains (D3 of calendar-settings) | "events not counted"
  EmptySelection     | Y        | Footer explains (D6)                   | full free time, by choice
  StaleStore         | Y        | reset on grant (existing)              | events appear after grant
  ChangedDuringBurst | Y        | next notification refetches; revision  | brief stale lane, then right
  Eviction           | Y        | refetch on next ask                    | nothing
  DSTRepeat          | Y        | real duration (existing DayEvents)     | correct minutes
  NoFreeSlot         | Y        | fallback after last block + VoiceOver announcement (D7) | overlap, announced
  StaleDay           | Y        | existing onChange(clock.today) guard   | prompt closes if past
```

No catch-alls; EventKit's fetch doesn't throw. No GAP rows.

**Section 3: Security & Threat Model.** No new endpoints, inputs, secrets or
dependencies. Calendar data stays on device and in memory; the DEBUG fetch log
prints counts and timings only; E6 removes a log, and the one-off check logs
calendar types and availability, never titles (keep `privacy: .public` only
for those). D7's VoiceOver announcement reads an event title aloud, which is
what the event's own label already does. Threat: none above Low. No issues
found.

**Section 4: Data flow & interaction edge cases.**

```
  EKEvent ─► calendarEvent() ─► [CalendarEvent] ─► cache ─► DayEvents(on: P)
     │ cancelled/declined: dropped     │ hidden calendar: never fetched
     │ nil dates: dropped              ▼
     │                         timed (lane) ──► busy (not free, not zero-length)
     │                         allDay (row) ──► never busy
     ▼
  DayCapacity(busy:, from: now on today) ─► CapacityBar(+ D8 note)
```

Async ordering: every path runs on the main actor (`queue: .main`
observers, `body`), so a refetch can't interleave with a body read; no awaits
between cache read and use. Interaction edge cases:

| Interaction | Edge case | Handled? | How |
| --- | --- | --- | --- |
| Switch Today/Tomorrow | first switch | Yes | sync fetch (E3), R1 fallback |
| Switch during estimate prompt | sheet is modal | Yes | can't switch |
| Add to … twice fast | second add | Yes | appends after the first, steps over events |
| Add with no slot left | fallback | Yes | overlap + announcement (D7) |
| Add while an event changes | spans read at call time | Yes | next redraw shows the new event |
| Drop on an event | deliberate | Yes | lands there (D7 leaves drops alone) |
| Tap event during block drag | gesture conflict | Check | R6 manual checks |
| Midnight while Plan open | P keeps its date | Yes | cache hit (E2) |
| Many events (columns) | lane layout | Yes | existing EventLane; union in DayCapacity |
| Event across midnight | split per day | Yes | DayEvents clipping, tests |

No unhandled edge case.

**Section 5: Code quality.** New code follows repo patterns: Foundation-only
Support types with hostless tests, the store mapping EventKit onto them, view
hunks that only pass values. Naming: `CalendarEventCache`, `DayEvents.busy`,
`appendedStart(avoiding:)` say what they do. D7's loop branches twice; fine.
Not over-engineered: the cache type exists for its test. No duplication: busy
reuses the lane's spans, the union stays in `DayCapacity`. No issues found.

**Section 6: Test review.**

```
  NEW THING                          TYPE   TEST IN PLAN                       FAILURE/EDGE
  DayEvents.busy                     unit   availability, all-day, whole-day,   fall-back hour,
                                            midnight, zero-length, DST         spring-forward
  busy → DayCapacity                 unit   15h (6–24), 6h (9–18), from:840    overlap union
  CalendarEventCache                 unit   hit/miss, LRU, update, store,      update on absent
                                            removeAll
  BlockDrag.appendedStart(avoiding:) unit   step over, chain, gap, fallback,   now clamp, off-grid,
                                            unchanged without spans            no blocks
  SampleEvents tomorrow              unit   ids, counts, 15h at 0/12/23        spill at 23:50
  Store wiring (cache, refetch, TZ)  manual Mac fetch-count checks             activation refetch
  PlanDayView hunks                  manual iPhone/iPad/Mac checks             estimate ghost, drawer
  D8 note                            manual revoke access                      preview without store
  D9 labels                          manual VoiceOver                          Today too
  E6 one-off check                   manual Mac run, result in D3              —
```

Assertion check (no_claim):
- busy rule: rejects counting free, all-day or whole-day timed events;
  no_claim=EventKit's real availability values (hand-built events; PR #22 and
  E6's check stand in).
- cache: rejects evicting the most recently read day; no_claim=the store
  actually routes through it (manual Mac check).
- D7: rejects landing on a busy span when a slot exists and rejects changing
  any existing case; no_claim=that `startMinute` passes the right day's spans
  (manual estimate-ghost check).
- samples: rejects duplicate ids and off-day samples; no_claim=none beyond
  protects.
2am Friday test: the unchanged-`appendedStart` regression set. Hostile QA:
fall-back-hour event, a span covering the bounds, a third day. Chaos: change
time zone with Plan open (manual, optional). Flakiness: none; fixtures use a
fixed calendar and fixed dates. Gaps: none beyond the stated manual coverage.

**Section 7: Performance.** At most two EventKit fetches per refetch
(foreground, store change), 3.8–16.5 ms each [measured: PR #22, Intel Mac,
debug]; first fetch 72.6 ms at launch. Memory: two days of events. `body`
builds `DayEvents` a few times per render plus once in `startMinute` for an
add; each is a pass over a handful of events. Slowest new paths: first switch
fetch (≤16 ms, R1), refetch on activation (≤2× 16 ms). No issues found.

**Section 8: Observability.** A personal app with no telemetry; the DEBUG
fetch log is the instrument. Finding (mechanical, accepted): the fetch log
line should name the day it fetched, so the E3 and two-window checks can tell
today's fetch from tomorrow's. Added to E3. Debuggability three weeks later:
the log and the plan's E2 table explain every fetch. No dashboards or alerts
apply.

**Section 9: Deployment & rollout.** No schema change, no migration, no
feature flag (personal app, one user). Rollout: merge, build, run the manual
checks. Rollback: revert the PR. Deploy-time risk window: none (single
binary). Post-deploy: the Mac checks with real calendars in the first hour of
use. No issues found.

**Section 10: Long-term trajectory.** Debt: the accumulating "Refines"
bullets in the acceptance criteria (doc debt, accepted; plan body is
authoritative). Reversibility 5/5: no data, no schema. Path dependency: busy
spans in `DayEvents` and a two-day cache make an evening summary (C6), a gap
finder and capacity hours (UC1) easy later. 1-year question: obvious, the E2
table documents the cache. Retrospective on cherry-picks: C1 (D7) was right;
the voices sharpened its failure behaviour. No rejected expansion turned out
to be load-bearing.

**Section 11: Design & UX.**
- Information architecture on Plan: all-day row → capacity bar (+ D8 note) →
  timeline with the event lane. The bar now summarizes what the lane shows.
- Interaction states:

  ```
  FEATURE        | LOADING        | EMPTY           | ERROR (no access) | SUCCESS        | PARTIAL (hidden cals)
  events on Plan | none (sync)    | no lane         | no lane + D8 note | lane + row     | shown calendars only
  capacity bar   | n/a            | range as free   | range + D8 note   | range − busy   | hidden don't count (D6)
  Add to …       | n/a            | range start     | as empty          | steps over     | over shown only
  ```
- Journey: evening, Plan on Tomorrow, see meetings, read honest free time,
  drag around them; Add avoids them.
- AI slop: none; no new generic UI. DESIGN.md doesn't exist yet (TODO).
- Responsive: iPhone drawer and Mac/iPad two panes both covered by checks.
- Accessibility: D7 announcement, D9 "free", event buttons from #38.
- C7 (drag hint beside events) is for Phase 2; /autoplan runs the design
  review next.

```
  Plan tab ─► [Today|Tomorrow] ─► all-day row ─tap─► event details (D2)
                    │                 │
                    │            capacity bar ── no access ─► "not counted" (D8)
                    ▼
               timeline ─drag task─► drop slot (may overlap a meeting)
                    │
               backlog "Add to …" ─► after last block, past busy events (D7)
                                     └─ no slot ─► overlap + VoiceOver note
```

### CEO phase: required outputs

**NOT in scope.**
- Deferred (TODOS, pending write in Docs): free-event visual style and a
  "Show As" row in details (C3); per-calendar "counts as busy" (R2, V10);
  a marker on blocks that overlap a busy event (V1).
- Deferred elsewhere: evening reminder summary (C6, shared notes).
- Deferred to the gate: capacity hours apart from visible hours (UC1).
- Rejected: busy share in the bar (C2, D5 keeps the label); drop ghost tint
  (C5); a personal outcome trial (V11).
- Not this slice: the 14-day accuracy factor (its own todo; count first).

**What already exists.**
- `DayCapacity` busy union and clipping: reused unchanged.
- `DayEvents` classification and wall-clock spans: reused for `busy`.
- `CalendarSelection` filtering in the fetch: reused.
- `opensEvents` on `DayTimeline` and `AllDayEventsRow` (#38): reused.
- `BlockDrag.appendedStart` and `placementBounds`: extended, not replaced.
- `SampleEvents` helpers: extended for tomorrow.

**Dream state delta.** After this plan, Plan shows both days' commitments and
an honest free figure, Add avoids meetings, and missing calendar data is
visible. Still missing for the 12-month ideal: capacity hours separate from
the visible range (UC1), conflict markers, the accuracy factor, and an
evening summary.

**Error & Rescue Registry.** As in Section 2: 8 codepaths, 8 classes, all
rescued, 0 critical gaps.

**Failure Modes Registry.**

```
  CODEPATH               | FAILURE MODE              | RESCUED? | TEST?  | USER SEES?            | LOGGED?
  -----------------------|---------------------------|----------|--------|-----------------------|--------
  events(on:)            | no access                 | Y        | manual | D8 note               | n/a
  events(on:)            | all calendars hidden      | Y        | n/a    | full free (by choice) | n/a
  refetch                | sync burst mid-read       | Y        | manual | brief stale lane      | DEBUG
  first switch fetch     | slow device hitch         | Y (R1)   | manual | short pause           | DEBUG timing
  CalendarEventCache     | thrash (3 live days)      | Y        | unit   | nothing               | DEBUG
  DayEvents.busy         | DST repeated hour         | Y        | unit   | correct minutes       | n/a
  appendedStart          | no free slot              | Y        | unit   | overlap, announced    | n/a
  opensEvents on iOS     | drop swallowed by event   | Y (R6)   | manual | drop lands            | n/a
  timed .unknown rule    | personal cals report it   | Y (E6)   | manual | raised before ship    | DEBUG once
```

No row is unrescued, untested and silent: 0 critical gaps.

**Scope expansion decisions.** Accepted: C1 (D7), plus voice taste calls D8,
D9, the lane rule. Deferred: C3, C4's details half, C6, R2, overlap marker.
Skipped: C2, C5, V11.

**Diagrams produced:** system architecture, data flow with shadow paths,
cache state machine, error flow (Section 2 tables), user flow. Deployment
sequence and rollback flowchart: n/a (revert one PR, no migration).

**Stale diagram audit.** `CalendarEventStore`'s access-state diagram (doc
comment) stays accurate; its prose about the one-day cache changes with E6.
`PlanDayView` has no ASCII diagram. No stale diagrams.

#### Implementation Tasks (CEO review)

- [ ] **T1 (P1, human: ~3h / CC: ~20min)** — Support — `DayEvents.busy` with the lane rule and tests
  - Surfaced by: Step 0 D3 and voices V3 — busy = lane spans not free, not zero-length
  - Files: `DailyPlanner/Support/CalendarEvent.swift`, `DailyPlannerTests/CalendarEventTests.swift`
  - Verify: `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **T2 (P1, human: ~2h / CC: ~15min)** — Support — `CalendarEventCache` (2-day LRU) with tests
  - Surfaced by: Step 0 E1 and spec passes 1–3
  - Files: `DailyPlanner/Support/CalendarEventCache.swift`, `DailyPlannerTests/CalendarEventCacheTests.swift`
  - Verify: same test command
- [ ] **T3 (P1, human: ~2h / CC: ~15min)** — Support — `appendedStart(avoiding:)` per D7's four steps
  - Surfaced by: 0G C1; spec pass 2 bug (lower clamp)
  - Files: `DailyPlanner/Support/BlockDrag.swift`, `DailyPlannerTests/BlockDragTests.swift`
  - Verify: existing `appendedStart` tests unchanged, new cases pass
- [ ] **T4 (P1, human: ~1h / CC: ~10min)** — Store — one-off widened facts log on the Mac, result into D3
  - Surfaced by: voice V4 (timed `.unknown` evidence)
  - Files: `DailyPlanner/Services/CalendarEventStore.swift` (temporary), plan D3
  - Verify: log lines grouped by calendar type recorded in D3
- [ ] **T5 (P1, human: ~2h / CC: ~15min)** — Store — swap in the cache, refetch both days, TZ clears, delete facts log, name the day in the fetch log
  - Surfaced by: E2, E6, Section 8
  - Files: `DailyPlanner/Services/CalendarEventStore.swift`, `DailyPlanner/Support/CalendarEvent.swift`
  - Verify: Mac fetch-count checks
- [ ] **T6 (P1, human: ~3h / CC: ~20min)** — Plan — `PlanDayView` hunks, D7 hunk as its own commit, overlap announcement
  - Surfaced by: D1, D2, D7, V6, V7
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: iPhone and iPad manual checks
- [ ] **T7 (P2, human: ~2h / CC: ~15min)** — Views — D8 note, D9 labels, D6 footer, stale comments, samples and previews
  - Surfaced by: V8, V9, D6, E6, E5
  - Files: `DailyPlanner/Views/CapacityBar.swift`, `DailyPlanner/Views/EventView.swift`, `DailyPlanner/Views/DayTimeline.swift`, `DailyPlanner/Views/SettingsView.swift`, `DailyPlanner/Support/SampleEvents.swift`, `DailyPlannerTests/TodayBlocksTests.swift`
  - Verify: revoke-access and VoiceOver checks; SampleEventsTests
- [ ] **T8 (P2, human: ~1h / CC: ~10min)** — Docs — SPEC, TODOS (tick, stale note, follow-ups), plan status
  - Surfaced by: Docs section, V1, V5
  - Files: `docs/SPEC.md`, `docs/TODOS.md`, `docs/plans/plan-calendar-events.md`
  - Verify: read-through

```
  +====================================================================+
  |            MEGA PLAN REVIEW — COMPLETION SUMMARY                   |
  +====================================================================+
  | Mode selected        | SELECTIVE EXPANSION (auto-decided)          |
  | System Audit         | only the plan differs from main; 3 sibling  |
  |                      | batches; anytime batch overlaps PlanDayView |
  |                      | and BlockDrag                               |
  | Step 0               | D3-A (user); C1→D7 accepted; spec loop 3x   |
  | Section 1  (Arch)    | 0 new issues (Step 0/voices fixed earlier)  |
  | Section 2  (Errors)  | 8 error paths mapped, 0 GAPS                |
  | Section 3  (Security)| 0 issues found, 0 High severity             |
  | Section 4  (Data/UX) | 10 edge cases mapped, 0 unhandled           |
  | Section 5  (Quality) | 0 issues found                              |
  | Section 6  (Tests)   | Diagram produced, 0 gaps                    |
  | Section 7  (Perf)    | 0 issues found                              |
  | Section 8  (Observ)  | 1 gap found (day in fetch log; accepted)    |
  | Section 9  (Deploy)  | 0 risks flagged                             |
  | Section 10 (Future)  | Reversibility: 5/5, debt items: 1           |
  | Section 11 (Design)  | 0 new issues; C7 handed to Phase 2          |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (9 items)                           |
  | What already exists  | written                                     |
  | Dream state delta    | written                                     |
  | Error/rescue registry| 8 rows, 0 CRITICAL GAPS                     |
  | Failure modes        | 9 total, 0 CRITICAL GAPS                    |
  | TODOS.md updates     | 3 items proposed (pending write in Docs)    |
  | Scope proposals      | 7 proposed, 1 accepted (+3 voice taste)     |
  | CEO plan             | written                                     |
  | Outside voice        | codex completed                             |
  | Lake Score           | N/A (no coverage-scored questions asked)    |
  | Diagrams produced    | 5 (architecture, data flow, state, error,   |
  |                      | user flow)                                  |
  | Stale diagrams found | 0                                           |
  | Unresolved decisions | 2 (UC1 at gate; C7 to design)               |
  | Reality rows         | 7/7 rows (PLAN_REALITY), 1 unverified       |
  +====================================================================+
```

**Unresolved decisions.** UC1 (capacity hours vs visible hours) waits for the
final gate. C7 (the drag hint beside events) belongs to the design phase.

### Design phase

<!-- autoplan-baseline-edits:design {"sourceSha256":"0bd0f33648fbae5903a0bdf3b761d6d3a9d3c22a155a4a70a00cd530ec3f7b26","replacements":[{"oldText":"(D2, D7, D8, D9 and D3's whole-day rule), plus one User Challenge (R8); see\n\"Open questions\". Nothing is built yet.\n","newText":"(D2, D7, D8, D9 and D3's whole-day rule), plus two User Challenges (R8, the\ncapacity hours; R4, a free-event style); see \"Open questions\". Nothing is\nbuilt yet.\n"},{"oldText":"- **A different look for free events.** They draw like busy ones (R4).\n","newText":"- **A different look for free events,** unless you approve it at the final\n  gate (R4, a User Challenge).\n"},{"oldText":"  onto the timeline.\" on any day with events; whether to keep it visible\n  beside the lane is open (C7, decided in the design review). Until then the\n  default is the current overlay: the hint hides when timed events reserve the\n  lane.\n","newText":"  onto the timeline.\" on any day with events, which is most days. *(Decided\n  by the /autoplan design review, C7:)* on Plan, on both days, the hint shows\n  whenever the day has no committed blocks, events or not. When the event lane\n  is reserved, it centres in the blocks column (a trailing inset of the lane's\n  width plus its gap, from `EventLane.areas(width:gap:)`), so it never runs into\n  events; that column is empty whenever the hint shows. The copy stays as it\n  is. The Today tab keeps its current overlay.\n"},{"oldText":"  empty. When `CalendarEventStore.access` isn't `.granted`, the capacity bar\n  adds a short note that events aren't counted (wording settled in the design\n  review), spoken too. With access, and in previews without a store, nothing\n  changes. `CapacityBar` gains one optional note parameter.\n","newText":"  empty. When `CalendarEventStore.access` is anything but `.granted` (not\n  asked, denied, add-only or restricted), the capacity bar shows \"Calendar\n  events not counted\" on its own line below the capsule, in `.footnote` and\n  `.secondary`, never amber, even over capacity. VoiceOver hears it as a\n  separate sentence after the value: \"Nothing planned, 18 hours free.\n  Calendar events not counted.\" Not tappable: Settings already explains each\n  state and offers its action. With access, and in previews without a store,\n  nothing changes. `CapacityBar` gains one optional note parameter; the style\n  values go in `PlanStyle`. *(Wording and placement decided by the /autoplan\n  design review.)*\n"},{"oldText":"  `EventContent`'s and `AllDayEventView`'s accessibility labels add \"free\"\n  for `.free` events, on Today and Plan alike. The visual style for free\n  events stays a follow-up (R4).\n","newText":"  `EventContent`'s accessibility label adds \"free\" for `.free` timed events,\n  on Today and Plan alike, after the times: \"Gym, 07:00 to 08:00, free,\n  calendar event, Home\". Busy events get no extra word. All-day events don't\n  get it: under D3 they never count and never push a task, whatever their\n  Show As, so \"free\" would tell nothing. *(Scope narrowed by the /autoplan\n  design review.)* A visual style for free events is a User Challenge at the\n  final gate (R4).\n"},{"oldText":"  - When step 4's fallback places the task over a busy event, VoiceOver\n    announces it (\"Added at 16:00, overlapping Design review\"), so the\n    fallback isn't silent for the path D7 exists for. *(Added by the\n    /autoplan CEO review.)*\n","newText":"  - Every Add to … on Plan posts a VoiceOver announcement, since D7 can now\n    land a task well past the previous one: \"Added at 10:00\" (times formatted\n    with `TimelineHours.label`, as `BlockView`'s \"Moved to …\"). When step 4's\n    fallback places it over busy events, it names the earliest-starting one:\n    \"Added at 16:00, overlapping Design review\", or \"… overlapping Design\n    review and 1 more\". Only busy events are named. For a task without an\n    estimate, the announcement comes after the estimate prompt resolves.\n    *(Added by the /autoplan CEO review; extended to every add by the design\n    review.)*\n"},{"oldText":"  - R6 fails (iOS only; the Mac's events take clicks either way): on iOS,\n    Plan passes `opensEvents: false` to `DayTimeline` and keeps\n    `AllDayEventsRow`'s `true`. SPEC then says \"tap an event for its details;\n    on iPhone and iPad, in the all-day row\".\n","newText":"  - R6 fails (iOS only; the Mac's events take clicks either way): stop and\n    raise it before shipping. The fallback (on iOS, Plan passes\n    `opensEvents: false` to `DayTimeline` and keeps `AllDayEventsRow`'s\n    `true`; SPEC then says \"tap an event for its details; on iPhone and iPad,\n    in the all-day row\") gives identical-looking events different behaviour\n    across tabs and devices, so it needs your OK. *(Changed by the /autoplan\n    design review.)*\n"},{"oldText":"  - D9 declined: drop the two label changes and their manual check.\n","newText":"  - D9 declined: drop the label change and its manual check.\n"},{"oldText":"}\n```\n\n","newText":"}\n```\n\n### Interaction states on Plan (design review)\n\n```\n  FEATURE          | EMPTY                  | NO ACCESS              | SUCCESS                 | PARTIAL (hidden cals)\n  -----------------|------------------------|------------------------|-------------------------|----------------------\n  Events on Plan   | no lane, no row        | no lane, no row        | lane + all-day row      | shown calendars only\n  Capacity bar     | range as free          | range + \"Calendar      | range minus busy        | hidden don't count\n                   |                        | events not counted\"    |                         | (Settings footer, D6)\n  Drag hint (C7)   | shows (no blocks)      | shows (no blocks)      | shows in blocks column  | as success\n                   |                        |                        | until a block exists    |\n  Add to …         | range start, announced | as empty               | after last block, past  | past shown busy only\n                   |                        |                        | busy events, announced  |\n```\n\nLoading: none; the fetch is synchronous (E3). Fetch errors: the store can't\nsee one; EventKit returns an empty list, which shows as EMPTY or NO ACCESS.\n\nJourney (evening, planning tomorrow):\n\n```\n  STEP | USER DOES                       | USER FEELS             | PLAN SPECIFIES\n  -----|---------------------------------|------------------------|-------------------------------\n  1    | Opens Plan, Tomorrow            | oriented               | events in lane and row (D1)\n  2    | Reads the bar                   | trusts the number      | busy subtracted (D3, D4), or\n       |                                 |                        | \"not counted\" (D8)\n  3    | Sees an empty day               | knows what to do       | drag hint stays (C7)\n  4    | Drags or adds tasks             | in control             | D7 steps over meetings,\n       |                                 |                        | announces every add\n  5    | Taps a meeting                  | informed               | details popover/sheet (D2)\n  6    | Closes the app                  | done for tonight       | bar amber only if over\n```\n\n"},{"oldText":"- `allDayRow` and `timeline`: `opensEvents: true` (if D2 is yes).\n","newText":"- `allDayRow` and `timeline`: `opensEvents: true` (if D2 is yes).\n- The empty-plan overlay: shows whenever there are no committed blocks, and\n  insets to the blocks column when the lane is reserved (C7).\n- The Add path posts its VoiceOver announcement (D7).\n"},{"oldText":"- Previews: \"Tomorrow, events\" (the E5 samples, so the bar reads 15h free),\n  and the \"Today, events\" preview's bar now subtracts what's left of the\n  events after 14:00.\n","newText":"- Previews: \"Tomorrow, events\" (the E5 samples, so the bar reads 15h free,\n  with the hint beside the lane), \"Tomorrow, events, planned\" at\n  `.accessibility3` (blocks keep about 70% of the width beside the lane),\n  \"Tomorrow, no access\" (the D8 note), and the \"Today, events\" preview's bar\n  now subtracts what's left of the events after 14:00.\n"},{"oldText":"| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; \"free\" in `EventView`'s two event labels (D9) |\n| `Views/CapacityBar.swift` | An optional note for \"calendar events not counted\" (D8) |\n","newText":"| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; \"free\" in `EventContent`'s label for timed events (D9) |\n| `Views/CapacityBar.swift` | An optional note for \"calendar events not counted\" (D8) |\n| `Support/CalendarAccess.swift` | `explanation`: \"Today and Plan show your events once you allow access.\" and \"Today and Plan show no calendar events. Turn on Full Access in System Settings.\" (design review) |\n"},{"oldText":"- The Calendars footer reads the new text.\n","newText":"- The Calendars footer reads the new text.\n- Plan on Tomorrow with no blocks shows the drag hint left of the lane, in at\n  most three lines (C7).\n- With blocks planned beside the lane, their titles stay readable at the\n  default size and at accessibility3, on the smallest iOS 26 iPhone simulator,\n  including overlapping short events.\n- With Increased Contrast and in dark mode, free and busy events stay\n  distinguishable by VoiceOver and, if the free style is approved, by shape.\n- With VoiceOver, every Add to Tomorrow announces where the task went (D7).\n"},{"oldText":"- **R4: Free events look like busy ones.** A lane full of grey events next to\n  a bar that still shows free time may puzzle. If it does, a follow-up gives\n  free events a lighter or outlined style, on Today too.\n","newText":"- **R4: Free events look like busy ones.** They now behave differently: they\n  don't count, and Add to … doesn't step over them, so a sighted user sees\n  Add land on one grey event and skip another. VoiceOver hears \"free\" (D9).\n  Both design voices want a visual style in this slice (a lighter fill and a\n  dashed 1pt outline on free timed events, Today and Plan): a User Challenge\n  at the final gate.\n"},{"oldText":"  on an event doesn't start a drag. If it breaks, keep Plan's timed events\n  untappable on iOS and open only the all-day row there; the Mac keeps both.\n","newText":"  on an event doesn't start a drag. If it breaks, stop and raise it before\n  shipping; the iOS-only fallback in the list above needs your OK.\n"},{"oldText":"free-event style (and \"Show As\" in the event details), R2's per-calendar\noption, and a marker on blocks that overlap a busy event (D4).\n","newText":"free-event style if not approved at the gate (and \"Show As\" in the event\ndetails), R2's per-calendar option, a marker on blocks that overlap a busy\nevent (D4), event hit targets and keyboard focus (Today and Plan), and\nscrolling to a task after Add to … on iPhone. Also update\n`CalendarAccess.explanation`'s two strings (Files).\n"},{"oldText":"   design review.\n","newText":"   design review: it stays, in the blocks column.\n"},{"oldText":"   /autoplan's final gate; not in this slice either way.\n","newText":"   /autoplan's final gate; not in this slice either way.\n6. **A visual style for free events in this slice (R4).** A User Challenge at\n   /autoplan's final gate: both design voices want free timed events drawn\n   with a lighter fill and a dashed 1pt outline (new `TimelineStyle` tokens),\n   on Today and Plan, now that free events behave differently. Recommended:\n   yes.\n"}]} -->

Methodology loaded: `plan-design-review` (SKILL.md + sections/review-sections.md),
1,576 lines, ranges 1–600, 601–1200, 1201–1576 (EOF). Skipped per /autoplan:
scope gate, preamble, the skill's own outside voices, report and dashboard.

**Step 0.** UI scope: Plan's planning step (all-day row, capacity bar, event
lane, empty hint, Add to …), event labels on Today and Plan, the Settings
footer, the access copy. No DESIGN.md (an open TODO says to run
/design-consultation); tokens live in `PlanStyle` and `TimelineStyle`.
- 0A initial rating: **5/10**. The logic is exact; what the user sees was
  open in five places (D8's note, C7's hint, D9's scope, Add feedback, free vs
  busy by sight). A 10 names every string, placement, style token and state,
  with checks at the smallest iPhone and at large text.
- 0C reuse: `CapacityBar`, `EmptyPlanMessage`, `EventLane.areas`,
  `EventContent`/`AllDayEventView`, `BlockView`'s announcement pattern,
  `TimelineHours.label`, `PlanStyle`/`TimelineStyle` tokens.
- 0D focus: all seven passes (auto-decided, P1).
- 0.5 mockups: DESIGN_READY, but skipped (auto-decided, P5/P3): the changes
  are a note on an existing bar, a hint's placement and existing event views
  on another day; the SwiftUI previews the plan lists are the faithful visual
  reference, and generated images can't show the app's real components.

**Claude design subagent** (completed, INPUT `design 774da61f…` matched):
decided C7 (keep the hint, centred in the blocks column) and D8 ("Calendar
events not counted", footnote line below the capsule, every non-granted
state, spoken as its own sentence). Findings: H1 the hint vanishes on most
days; H2 D8 unspecified; H3 free events look like busy ones but behave
differently (bring a minimal free style in); H4 announce every Add, not only
the fallback; M1 "free" only on timed events; M2 access copy says only
"Today"; M3 contradictory acceptance bullets; M4 blocks lose ~30% width
beside the lane (preview at accessibility3); M5 Add can land off-screen on
iPhone (optional scroll).

**Codex design voice** (completed, `OUTSIDE_STATUS: completed provider=codex`,
gpt-6-astra), verbatim:

```tool-output
1. High — "Free" describes the calculation, not the user's remaining time. Use "6h 30m planned of 9h capacity", show counted hours, resolve R8 before approval.
2. High — Whole-day timed events expose a rendering decision as scheduling policy. Count non-free timed events on every day they occupy, including middle days.
3. High — Free events need a visual distinction in this release: outlined treatment, visible "Free" label where space permits, "Doesn't reduce capacity" in details.
4. High — D7's fallback remains silent for sighted users: show "Added at 16:00 · overlaps Design review" with Undo, a persistent overlap marker, multiple-conflict wording; prohibit automatic placement before now.
5. High — R6's fallback breaks the event-opening contract: treat tap, scroll and drop as joint acceptance; don't silently remove timed-event details on iOS.
6. High — The new tap interaction has no usable-target strategy: 44×44 targets, test the smallest iPhone, narrow iPad multitasking, minimum Mac window with overlapping short events and large text.
7. Medium — Accessibility stops at spoken labels: keyboard focus and activation, focus return, Increased Contrast, no color-only cues.
8. Medium — C7: keep the hint visible while no tasks exist, regardless of events; task column on wide layouts, beneath the capacity summary on compact; "No tasks planned".
9. Medium — D8: "Calendar events aren't counted — calendar access is off." below the label, a Calendar Settings action, distinguish "no calendars selected".
10. Medium — Calendar visibility is an inadequate correction mechanism: add a per-calendar "Counts toward capacity" control now.
Recommendation: Revise before implementation because the plan specifies calendar arithmetic more completely than the user-facing meaning, feedback, and controls needed to trust it.
VERDICT: FINDINGS
```

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD (classifier: OPERATE, app UI):
═══════════════════════════════════════════════════════════════
  Check                                    Claude  Codex  Consensus
  ─────────────────────────────────────── ─────── ─────── ─────────
  1. Brand unmistakable in first screen?   —       —      NOT SPEC'D (existing tab, n/a)
  2. One strong visual anchor?             yes     yes    CONFIRMED (the timeline)
  3. Scannable by headlines only?          yes     no*    DISAGREE (*Codex: "free" misreads)
  4. Each section has one job?             yes     yes    CONFIRMED (row, bar, timeline)
  5. Cards actually necessary?             —       —      NOT SPEC'D (no cards used)
  6. Motion improves hierarchy?            —       —      NOT SPEC'D (bar animation unchanged)
  7. Premium without decorative shadows?   —       —      NOT SPEC'D (native, no shadows)
  ─────────────────────────────────────── ─────── ─────── ─────────
  Hard rejections triggered:               none    none   CONFIRMED none
═══════════════════════════════════════════════════════════════
```

Cross-voice: both kept the hint (C7), both want a visual free style, both find
Add's feedback thin, both want D8 specified. They disagree on the bar's
wording (Codex: "of capacity"), on counting middle days of multi-day timed
events (Codex: count them; CEO Claude voice: don't), on a per-calendar
control now (Codex: yes), and on D8's length and action.

**Pass 1 Information architecture: 6 → 8.** Order on Plan: all-day row
(markers), capacity bar (+ note), timeline (blocks 70%, lane 30%), backlog.
Right for planning. Gap: the only instruction vanished on days with events
(C7). Decided: keep it, in the blocks column (both voices; structural, P5).
Remaining: the lane's 30% width costs block titles on iPhone (M4, checks and
an accessibility3 preview added; no behaviour change).

**Pass 2 Interaction states: 5 → 8.** Added the state table to the plan
(empty, no access, success, partial; loading and fetch errors explicitly
none). Decided D8's wording, placement and states (Claude's version, taste:
shorter, no dash, Settings already offers the action). Declined a separate
"no calendars selected" note (hiding every calendar is a choice the Settings
footer explains). Remaining: none in scope.

**Pass 3 Journey: 6 → 8.** Storyboard added to the plan. Breaks fixed: the
empty-day hint (C7), silent adds for VoiceOver (every Add announces, taste,
P1). Still open at the gate: "15h free" on the default range (UC1) and
free/busy by sight (UC2).

**Pass 4 AI slop: 8 → 9.** Native components only, no cards, no decorative
patterns; hard rejections none. The vague spots (D8 "short note", "free"
placement) are now exact strings.

**Pass 5 Design system: 5 → 7.** No DESIGN.md (existing TODO). New values go
in `PlanStyle` (the note) and `TimelineStyle` (free style, if approved); the
note reuses `.footnote` and `.secondary`. Remaining: DESIGN.md itself.

**Pass 6 Responsive & accessibility: 5 → 8.** Added: checks on the smallest
iOS 26 iPhone with overlapping short events at accessibility3, Increased
Contrast and dark mode, every Add announced, "free" only where it means
something (timed events, exact label order), access copy naming Plan. R6's
fallback no longer ships silently (needs your OK). Deferred (Today too, so
outside this slice): 44pt event hit targets and keyboard focus on events.

**Pass 7 Unresolved decisions.**

```
  DECISION NEEDED                         | IF DEFERRED, WHAT HAPPENS
  ----------------------------------------|----------------------------------------------
  Free events' visual style (UC2)         | Add looks random to sighted users (R4)
  Capacity hours vs visible hours (UC1)   | "15h free" barely moves on the default range
  Visible toast + Undo after Add          | sighted users read the timeline instead (TODO)
  Scroll to a task after Add on iPhone    | the drawer can hide where it landed (TODO)
  44pt hit targets, keyboard focus        | narrow events stay hard to hit (TODO, Today too)
```

Resolved here: C7, D8, D9's scope, Add announcements, R6's fallback, access
copy, the a11y checks. Two go to the gate (UC1, UC2); three are TODOs.

**NOT in scope (design).** Visible toast with Undo (Codex 4): a new UI
pattern the app doesn't have; the block appears in the timeline. Overlap
marker on blocks: stays a TODO (D4). Per-calendar "counts toward capacity"
(Codex 10): deferred, voices disagree, R2. Rewording the bar to "of
capacity" (Codex 1): D5 stands, tied to UC1. Counting middle days of
multi-day timed events (Codex 2): the CEO taste call stands, Codex's dissent
goes to the gate. "No calendars selected" note and a Settings button in the
bar (Codex 9): declined. 44pt targets and keyboard focus (Codex 6, 7):
TODO. Scroll after Add (M5): TODO.

**What already exists.** `CapacityBar` and `PlanStyle` tokens;
`EmptyPlanMessage`; `EventLane.areas(width:gap:)` for the inset;
`EventContent` labels and `TimelineStyle.eventStrokeWidth`; `BlockView`'s
`AccessibilityNotification.Announcement` pattern and `TimelineHours.label`;
the event details popover and sheet from #38.

**TODOS.md updates (pending write in the plan's Docs step).** Event hit
targets and keyboard focus (Today and Plan); scroll to the task after Add on
iPhone; the free style if UC2 is declined. Each "if missed in daily use".

#### Implementation Tasks (design review)

- [ ] **T1 (P1, human: ~1h / CC: ~10min)** — Plan — keep the drag hint, inset to the blocks column beside the lane
  - Surfaced by: Pass 1 / C7 (both voices)
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: preview "Tomorrow, events"; iPhone and Mac check, at most three lines
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — CapacityBar — "Calendar events not counted" footnote line and spoken sentence
  - Surfaced by: Pass 2 / D8
  - Files: `DailyPlanner/Views/CapacityBar.swift`, `DailyPlanner/Views/PlanStyle.swift`, `DailyPlanner/Views/PlanDayView.swift`
  - Verify: preview "Tomorrow, no access"; revoke-access check with VoiceOver
- [ ] **T3 (P1, human: ~1h / CC: ~10min)** — Plan — announce every Add, with the overlap wording
  - Surfaced by: Pass 3 / H4
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: VoiceOver check on Add to Tomorrow (normal, fallback, estimate prompt)
- [ ] **T4 (P2, human: ~30min / CC: ~5min)** — Events — "free" on timed events only, exact order
  - Surfaced by: Pass 6 / M1
  - Files: `DailyPlanner/Views/EventView.swift`
  - Verify: VoiceOver on Today and Plan
- [ ] **T5 (P2, human: ~15min / CC: ~5min)** — Access copy — "Today and Plan show …"
  - Surfaced by: Pass 6 / M2
  - Files: `DailyPlanner/Support/CalendarAccess.swift`
  - Verify: Settings sheet in each access state
- [ ] **T6 (P2, human: ~1h / CC: ~10min)** — Previews and checks — accessibility3, smallest iPhone, Increased Contrast
  - Surfaced by: Pass 6 / M4, Codex 6–7
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: the manual checks listed

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope: Plan step, labels   |
  | Step 0               | 5/10 initial; all 7 passes; mockups skipped |
  | Pass 1  (Info Arch)  | 6/10 → 8/10 after fixes                     |
  | Pass 2  (States)     | 5/10 → 8/10 after fixes                     |
  | Pass 3  (Journey)    | 6/10 → 8/10 after fixes                     |
  | Pass 4  (AI Slop)    | 8/10 → 9/10 after fixes                     |
  | Pass 5  (Design Sys) | 5/10 → 7/10 after fixes                     |
  | Pass 6  (Responsive) | 5/10 → 8/10 after fixes                     |
  | Pass 7  (Decisions)  | 7 resolved, 5 deferred (2 to the gate)      |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (8 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 3 items proposed                            |
  | Approved Mockups     | 0 generated, 0 approved (skipped)           |
  | Decisions made       | 7 added to plan                             |
  | Decisions deferred   | 5 (2 User Challenges, 3 TODOs)              |
  | Overall design score | 5/10 → 7/10                                 |
  +====================================================================+
```

Pass 5 stays below 8 until DESIGN.md exists; nothing in this slice fixes that.

**Unresolved decisions (design).** UC2, the free-event style, waits for the
final gate; UC1 is carried from the CEO phase.

<!-- autoplan-accepted:design -->
- C7: on Plan, on both days, the empty-plan hint shows whenever the day has no committed blocks, events or not; when the event lane is reserved it centres in the blocks column (trailing inset of lane width plus gap via `EventLane.areas`); Today unchanged; preview "Tomorrow, events" and an iPhone/Mac check (hint left of the lane, at most three lines).
- D8: when access is anything but `.granted`, the capacity bar shows "Calendar events not counted" on its own line below the capsule in `.footnote` and `.secondary`, never amber; VoiceOver appends it as its own sentence after the value; not tappable; hidden without a store; preview "Tomorrow, no access"; revoke-access check.
- D9 (replaces the CEO bullet that added "free" to all-day labels too): "free" only in `EventContent`'s label for `.free` timed events, after the times ("Gym, 07:00 to 08:00, free, calendar event, Home"); no word for busy; all-day labels unchanged; VoiceOver check on Today and Plan.
- D7: every Add to … on Plan announces where the task went ("Added at 10:00", times via `TimelineHours.label`); the fallback names the earliest-starting busy event ("Added at 16:00, overlapping Design review", "… and 1 more"); only busy events are named; after the estimate prompt for tasks without an estimate; VoiceOver checks for normal, fallback and estimate-prompt adds.
- R6 (replaces the CEO "Refines D2" fallback): if the drop or tap-and-hold checks fail on iOS, stop and raise it before shipping; the all-day-row-only fallback ships only with the user's OK.
- `CalendarAccess.explanation`: "Today and Plan show your events once you allow access." and "Today and Plan show no calendar events. Turn on Full Access in System Settings."
- Previews and checks: "Tomorrow, events, planned" at `.accessibility3`; block titles readable beside the lane on the smallest iOS 26 iPhone simulator with overlapping short events; free and busy distinguishable under Increased Contrast and dark mode (by VoiceOver, and by shape if UC2 is approved).
- Replaces CEO bullet "D3: … whole-day timed events count 0..<1440": they don't count (the lane rule); replaces CEO "Refines Tests (spec pass 3): … then whole-day spans": `DayEvents.busy` is in `timed` order only; replaces CEO "Docs: … VoiceOver 'free' follow-up": spoken "free" is in this slice (D9).
- Docs: TODOS also gets event hit targets and keyboard focus (Today and Plan), scrolling to the task after Add on iPhone, and the free-event style if UC2 is declined.
<!-- /autoplan-accepted:design -->

### DX phase (DX POLISH)

<!-- autoplan-baseline-edits:dx {"sourceSha256":"dbcdf4868f6ca647bf0e96c41e460fa0f196fa8d88fbb6e9c89a17b5df30f593","replacements":[{"oldText":"  asked, denied, add-only or restricted), the capacity bar shows \"Calendar\n  events not counted\" on its own line below the capsule, in `.footnote` and\n  `.secondary`, never amber, even over capacity. VoiceOver hears it as a\n  separate sentence after the value: \"Nothing planned, 18 hours free.\n  Calendar events not counted.\" Not tappable: Settings already explains each\n  state and offers its action. With access, and in previews without a store,\n","newText":"  asked, denied, add-only or restricted), the capacity bar shows a note on\n  its own line below the capsule, in `.footnote` and `.secondary`, never\n  amber, even over capacity: \"Calendar events not counted. Allow access in\n  Settings.\" when access can be granted (not asked, denied, add-only), and\n  \"Calendar events not counted: calendar access is restricted.\" when it\n  can't. VoiceOver hears it as a separate sentence after the value. The text\n  comes from a new `CalendarAccess.capacityNote: String?` (nil when granted),\n  next to `explanation`, so it's tested hostless. Not tappable: Settings\n  explains each state and offers its action. *(The cause and the fix in the\n  text were added by the /autoplan DX review.)* With access, and in previews without a store,\n"},{"oldText":"    estimate, the announcement comes after the estimate prompt resolves.\n    *(Added by the /autoplan CEO review; extended to every add by the design\n    review.)*\n","newText":"    estimate, the announcement comes after the estimate prompt resolves; a\n    cancelled prompt announces nothing. *(Added by the /autoplan CEO review;\n    extended to every add by the design review.)*\n  - The announcement is posted only when `editing.plan(…)` returns `true`\n    (the branch that already does `planned += 1`). When it returns `false`\n    (`Todo.plan` refused, or the save threw and was rolled back), VoiceOver\n    hears, at high priority as `BacklogView.announceSaveFailure` does,\n    \"Couldn't add <title>. It's still in the backlog.\" Nothing changed, so\n    retrying is safe; the cause is already logged. *(Added by the /autoplan\n    DX review.)*\n  - The text is built by a pure helper in Support,\n    `BlockDrag.addedAnnouncement(start:minutes:busy:)`, taking the day's busy\n    timed events (`DayEvents.busyTimed`); ties on start break by event id.\n    Hostless tests cover it (Tests).\n"},{"oldText":"  `store` on a cached day replaces its events and marks it used; `update` on\n  a day that isn't cached does nothing and returns false. The key is the\n  exact `Date` the store passes, always `Calendar.current.startOfDay(for:)`,\n  as now; the cache knows no calendar.\n","newText":"  `store` on a cached day replaces its events and marks it used;\n  `replaceIfCached` on a day that isn't cached does nothing and returns false.\n  `refetchAll(_ fetch: (Date) -> [CalendarEvent]) -> Bool` refetches every\n  cached day through the closure without reordering them and says whether any\n  changed, so the store's refetch logic is tested hostless too; the store\n  passes its EventKit fetch. `events(on:)` is a mutating read (it marks the\n  day used). The key is the exact `Date` the store passes, always\n  `Calendar.current.startOfDay(for:)`, as now; the cache knows no calendar,\n  and its doc comment says callers must pass start-of-day keys.\n  *(`replaceIfCached` and `refetchAll` from the /autoplan DX review.)*\n"},{"oldText":"  `DayCapacity` doesn't care, and tests compare in that order. `DayEvents`' private memberwise `init` and `static let empty` gain\n","newText":"  `DayCapacity` doesn't care, and tests compare in that order. Shape *(from\n  the /autoplan DX review)*: `Timed.isBusy` holds the rule, `busyTimed` is\n  `timed.filter(\\.isBusy)`, and `busy` is `busyTimed.map(\\.span)`, so D7's\n  announcement can name events without applying the rule a second time. `DayEvents`' private memberwise `init` and `static let empty` gain\n"},{"oldText":"  in R2). The fetch timing log stays (E3).\n","newText":"  in R2). The fetch timing log stays (E3). This is a human step on the Mac:\n  build and run the Mac app, then read the log with the command under\n  \"Commands\" below. The widened log logs calendar types and availability\n  only, never titles or ids at `.public`, and it's deleted in the same Step 2\n  commit, so it never ships.\n"},{"oldText":"    mutating func update(_ events: [CalendarEvent], on day: Date) -> Bool\n","newText":"    mutating func replaceIfCached(_ events: [CalendarEvent], on day: Date) -> Bool\n    /// Refetches every cached day, keeping their order. True if any changed.\n    mutating func refetchAll(_ fetch: (Date) -> [CalendarEvent]) -> Bool\n"},{"oldText":"| `Services/CalendarEventStore.swift` | The cache, refetch of each cached day, time zone clears (E2); facts log removed (E6) |\n","newText":"| `Services/CalendarEventStore.swift` | The cache, refetch of each cached day, time zone clears (E2); facts log removed (E6); the DEBUG `init(fixedEvents:)` gains `access: CalendarAccess = .granted`, for the \"Tomorrow, no access\" preview |\n"},{"oldText":"| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)`, `avoiding` defaulting to `[]` (D7) |\n| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy cases (D7) |\n","newText":"| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)` with no default for `avoiding`, so a missed call site (say, after the anytime merge) fails to compile instead of silently skipping D7; `addedAnnouncement(start:minutes:busy:)` (D7) |\n| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy and announcement cases (D7); the existing `appendedStart` calls pass `avoiding: []` |\n"},{"oldText":"| `Support/CalendarAccess.swift` | `explanation`: \"Today and Plan show your events once you allow access.\" and \"Today and Plan show no calendar events. Turn on Full Access in System Settings.\" (design review) |\n","newText":"| `Support/CalendarAccess.swift` | `explanation`: \"Today and Plan show your events once you allow access.\" and \"Today and Plan show no calendar events. Turn on Full Access in System Settings.\" (design review); `capacityNote` (D8) |\n| `DailyPlannerTests/CalendarSelectionTests.swift` | `capacityNote` for each access state (D8) |\n"},{"oldText":"One commit per step.\n","newText":"One commit per step, except D7's `startMinute` hunk, which is its own\ncommit inside Step 3 (R5).\n"},{"oldText":"1. **Support, test first.** `CalendarEventCache`, `DayEvents.busy` and\n   `BlockDrag.appendedStart(avoiding:)` with their tests.\n","newText":"1. **Support, test first.** `CalendarEventCache` (with `refetchAll`),\n   `DayEvents.busy`/`busyTimed`, `BlockDrag.appendedStart(avoiding:)` and\n   `addedAnnouncement`, and `CalendarAccess.capacityNote`, with their tests.\n"},{"oldText":"   Settings footer (D6), the bar's note (D8), the \"free\" labels (D9), and\n   E6's view comments, batched for the pregate.\n","newText":"   Settings footer (D6), the bar's note (D8), the \"free\" labels (D9),\n   `CalendarAccess.explanation`'s two strings, and E6's view comments,\n   batched for the pregate.\n"},{"oldText":"  - `update` returns false for equal events, true for changed ones, and\n    doesn't change which day goes next.\n","newText":"  - `replaceIfCached` returns false for equal events, true for changed ones,\n    and doesn't change which day goes next.\n"},{"oldText":"  - `store` on a cached day replaces it and marks it used; `update` on an\n    uncached day returns false and caches nothing.\n","newText":"  - `store` on a cached day replaces it and marks it used; `replaceIfCached`\n    on an uncached day returns false and caches nothing.\n"},{"oldText":"    grid (600..<610) moves a 30m task to 615.\n","newText":"    grid (600..<610) moves a 30m task to 615.\n  - Against E5's busy spans, four 1h appends from an empty day land at 360,\n    420, 480 and 600 (the manual check, as a unit test).\n- **Add announcement** (`BlockDragTests`, D7): \"Added at 10:00\" with no\n  overlap; one overlap names it; three name the earliest-starting one \"and 2\n  more\"; a tie on start picks the lower id; free events are never named.\n- **`CalendarAccess.capacityNote`** (`CalendarSelectionTests`, D8): nil when\n  granted; the \"Allow access in Settings.\" text for not asked, denied and\n  add-only; the restricted text for restricted.\n- **`refetchAll`** (`CalendarEventCacheTests`): refetches every cached day\n  through the closure, returns false when nothing changed and true when one\n  day did, and keeps which day goes next.\n"},{"oldText":"**iPhone 17 Pro simulator with `-seedEvents`:**\n","newText":"### Commands *(added by the /autoplan DX review)*\n\nThe simulators on this Mac run iOS 27.2: iPhone 18 Pro for the main checks,\niPhone 17e as the smallest iPhone, iPad mini (A20 Pro) for the narrow iPad.\n\n```bash\nxcodegen generate\nxcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO\nxcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/CalendarEventCacheTests\nxcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build CODE_SIGNING_ALLOWED=NO\nxcrun simctl install booted build/Build/Products/Debug-iphonesimulator/DailyPlanner.app\nxcrun simctl launch booted de.lucaveh.DailyPlanner -seedEvents\nxcrun simctl privacy booted revoke calendar de.lucaveh.DailyPlanner\nxcrun simctl privacy booted reset calendar de.lucaveh.DailyPlanner\nlog stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Calendar\"'\n```\n\nThe second test line is the fast inner loop for one suite while building\nStep 1. On the Plan tab, the switch in the toolbar picks Tomorrow. For the\nMac, run the debug build with a scratch home so the real store isn't\ntouched: `open -n -a <built app> --env CFFIXED_USER_HOME=<scratch dir>`\n(calendar access is per app, so real calendars still show).\n\n**iPhone 18 Pro simulator with `-seedEvents`:**\n"},{"oldText":"  shows the \"not counted\" note (D8). With VoiceOver, a free event reads\n  \"free\" (D9).\n","newText":"  shows the \"not counted\" note with \"Allow access in Settings.\" (D8). Granting\n  access again and returning to the app removes the note and counts events,\n  without a relaunch. With VoiceOver, a free event reads \"free\" (D9).\n"},{"oldText":"  default size and at accessibility3, on the smallest iOS 26 iPhone simulator,\n  including overlapping short events.\n","newText":"  default size and at accessibility3, on the iPhone 17e simulator (the\n  smallest installed), including overlapping short events.\n"},{"oldText":"- With VoiceOver, every Add to Tomorrow announces where the task went (D7).\n","newText":"- With VoiceOver, every Add to Tomorrow announces where the task went (D7);\n  an add that can't happen announces \"Couldn't add …\" and the task stays in\n  the backlog.\n"},{"oldText":"**iPad simulator with `-seedEvents`:**\n","newText":"**iPad mini (A20 Pro) simulator with `-seedEvents`:**\n"},{"oldText":"The review's accepted requirements, phase by phase. A later bullet that says\nit refines an earlier one wins.\n","newText":"The review's accepted requirements, phase by phase. The decisions above are\nthe source of truth: where a bullet below conflicts with them, the decision\ntext wins, and a later bullet that says it refines or replaces an earlier one\nwins over it. Terms: UC1 is R8 (capacity hours) and UC2 is R4 (a free-event\nstyle), both User Challenges at /autoplan's final gate; C6 and C7 are review\nproposals (the evening-reminder idea and the drag hint); \"CEO voices\", \"spec\npass\" and \"design review\" are /autoplan review phases, recorded in the\nreview record.\n"}]} -->

Methodology loaded: `plan-devex-review` (SKILL.md + sections/review-sections.md),
1,870 lines, ranges 1–600, 601–1200, 1201–1800, 1801–1870 (EOF). Skipped per
/autoplan: preamble, the skill's own outside voice, report and dashboard.

**Applicability.** The phase ran because the scope detector matched "debug"
and "REST" (5 term matches), not because this is a developer product. The
skill's own product-type gate finds no API, CLI, SDK or platform. The real
developer surface is the implementer's: this plan, its build and test
commands, the `-seedEvents` launch argument, the DEBUG logs and previews.
The review is scoped to that (auto-decided, P6).

**Step 0.**
- Product type: internal implementation plan plus dev tooling (closest:
  Documentation).
- Persona (0A, auto-decided P6): **an AI coding agent implementing step by
  step**. This repo's PRs come from Claude Code sessions (CLAUDE.md's agent
  skills, the sibling batches). It reads the plan literally, can't ask
  mid-step, retries blindly and pays per token. Secondary: the owner running
  the manual checks.

```
TARGET DEVELOPER PERSONA
========================
Who:       an AI coding agent in a fresh worktree of this repo
Context:   picks up the approved plan and builds it step by step, one commit each
Tolerance: stalls at the first step it can't run or verify alone
Expects:   exact commands, exact strings, tests that pin behaviour, no human steps hidden in a step
```

- Empathy narrative (0B, predicted from the plan and repo, not observed):
  "I open the plan and the Decisions are clear: the busy rule, the cache, D7's
  four steps. Step 1 is fine: Support types with hostless tests, and
  `xcodebuild test` is spelled out. Then I look for how to see my work. The
  plan says 'iPhone 17 Pro simulator with -seedEvents', but this Mac has only
  iOS 27.2 devices and no iPhone 17 Pro, and nothing tells me how to pass a
  launch argument or where the built app lands. Step 2 opens with 'E6's
  one-off check on the Mac': I can't read a person's real calendars, so I
  stop. In Step 3 I need D7's announcement to name the overlapped event, but
  `busy` is just ranges, so I re-derive the rule in the view. The acceptance
  list says whole-day timed events count, then that they don't; I pick the
  wrong one half the time."
- Benchmark (0C): no external peers for an internal plan; web research not
  run (Aside unavailable; nothing comparable to search). The comparison is
  this repo's own plans: calendar-settings listed exact `xcrun simctl
  privacy` commands; plan-today listed the test command but not the
  simulator path. Clock: fresh worktree → "Plan on Tomorrow shows E5's
  events and reads 15h free" in a simulator.

| Path | Start → result | Time | Evidence |
| --- | --- | --- | --- |
| This plan before review | worktree → seeded Plan Tomorrow | ~15–20 min, ~6 commands to work out | estimated (native voice) |
| Tests only | worktree → green hostless tests | ~5 min, 2 commands | estimated |
| This plan after review | worktree → seeded Plan Tomorrow | ~5–7 min, commands copy-pasted | estimated, build time unmeasured |

- TTHW target (auto-decided, P5): **Competitive (2–5 min) for the tests,
  about 5–7 min to the seeded simulator** (a full iOS build sets the floor).
- Magical moment (0D, auto-decided P5): the hostless capacity test reading
  15h free for E5's day, then the same 15h on Plan Tomorrow. Vehicle: the
  copy-paste command block (existing capabilities only, DX POLISH).
- Mode (0E): DX POLISH (override).

**Journey map (0F).**

```
STAGE           | DEVELOPER DOES                         | FRICTION POINTS                       | STATUS
----------------|----------------------------------------|---------------------------------------|--------
1. Discover     | reads Goal, Decisions, Steps           | contradictory acceptance bullets      | fixed (source-of-truth note, glossary)
2. Install      | xcodegen generate                      | none                                  | ok
3. Hello World  | tests, then seeded simulator           | no build/install/launch commands;     | fixed (Commands block, real devices)
                |                                        | named simulator doesn't exist         |
4. Real Usage   | builds Steps 1–4                       | E6 human step hidden in Step 2;       | fixed (marked human, procedure);
                |                                        | busy can't name events; D7 logic in   | fixed (busyTimed, Support helper)
                |                                        | an untested view                      |
5. Debug        | DEBUG fetch log, previews              | no log command; no-access preview     | fixed (log stream; DEBUG init access)
                |                                        | unbuildable                           |
6. Upgrade      | merges with the anytime batch          | defaulted `avoiding:` lets a missed   | fixed (no default)
                |                                        | call site compile                     |
```

**First-time developer report (0G, predicted).**

```
Persona: AI coding agent
T+0:00  Reads the plan. Decisions clear.
T+0:30  Step 1: writes the cache and busy rule; `xcodebuild test` green.
T+1:00  Looks for the simulator: "iPhone 17 Pro" not installed; guesses a device.
T+1:30  Step 2 says run E6's check on the Mac with real calendars: blocked.
T+2:00  Step 3: needs event titles for D7's announcement; re-applies the rule in the view.
T+3:00  Reads acceptance: whole-day events count, then don't. Writes the wrong test. Stops.
```

Every point is addressed in the plan now (see passes).

**Dual voices.** Claude DX subagent: completed, INPUT `dx 91a7e4ec…` matched.
Codex DX voice: **unavailable** (`MODEL_QUOTA_EXHAUSTED`: the account hit its
usage limit; gstack skips Codex for the rest of this run). Findings are
`[subagent-only]`.

Native findings: Critical CAP4 (D7 would announce "Added" when the add
failed); High CAP6 ×2 (silent failed add; D8 note names no fix or cause);
High: contradictory acceptance bullets; `busy` can't feed D7's names;
defaulted `avoiding:` makes D7 skippable. Medium: D7 logic untested in a
view; D8 condition untested; no-access preview unbuildable; missing commands;
cache wiring only checkable on a real-calendar Mac; E6 blocks an agent; D8
recovery unchecked; `explanation` unassigned to a step; users can't tell
all-day events never count; undefined terms and the commit rule. Low: cache
naming, start-of-day key doc.

```
DX DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Getting started < 5 min?          no      N/A    N/A (outside voice unavailable)
  2. API/CLI naming guessable?         partly  N/A    N/A
  3. Error messages actionable?        no      N/A    N/A
  4. Docs findable & complete?         partly  N/A    N/A
  5. Upgrade path safe?                partly  N/A    N/A
  6. Dev environment friction-free?    partly  N/A    N/A
Single-voice critical: CAP4 on Add's announcement (fixed below).
```

**Pass 1 Getting started: 6 → 8.** Added the Commands block (generate, test,
the one-suite inner loop, iOS build with a known derived-data path, install,
launch with `-seedEvents`, privacy revoke/reset, log stream, Mac scratch
home) and named the installed simulators. Residual: an iOS build is minutes,
not seconds.

**Pass 2 API design: 6 → 8.** `busyTimed`/`Timed.isBusy` (D7 names events
without a second rule); `appendedStart` with no default for `avoiding`
(compile error instead of a silent regression after merges);
`replaceIfCached` instead of `update`; `refetchAll` in the cache. Mechanical
renames and shapes inside accepted scope.

**Pass 3 Errors: 4 (CAP4) → 8.**

```
ERROR PATH MATRIX (agent-ready-v1)
Path                              | Class      | what | fix  | recovery | code | context | trace | redaction | channel | Cap
Add fails (refused / save threw)  | expected   | pass | pass | pass     | N/A  | pass    | N/A   | pass      | pass    | — (was CAP4:channel)
Add falls back over a busy event  | degraded   | pass | N/A  | pass     | N/A  | pass    | N/A   | pass      | pass    | —
No Full Access (D8)               | expected   | pass | pass | pass     | N/A  | pass    | N/A   | pass      | pass    | — (was CAP6:fix,context)
E6 check: personal cals .unknown  | unexpected | pass | pass | pass     | N/A  | pass    | N/A   | pass      | log     | —
```

What an agent saw before: "Added at 10:00" after a failed add. Now: only on
success; on failure "Couldn't add <title>. It's still in the backlog." (high
priority). D8 now reads "Calendar events not counted. Allow access in
Settings." or "…: calendar access is restricted." Codes are N/A for UI copy;
`CalendarAccess` cases are the internal codes. EventKit's fetch exposes no
failure signal; the plan says so.

**Pass 4 Documentation: 5 → 7.** Source-of-truth rule and a glossary at the
acceptance criteria; E6 marked as a human step with its procedure; the
commit rule reconciled. Residual: the acceptance list still accumulates
bullets per phase (the review tool's format); the decisions win.

**Pass 5 Upgrade path: 7 → 8.** No schema or public API change. The merge
rule with the anytime batch is explicit (R5) and the no-default `avoiding:`
makes a missed rebase fail to compile.

**Pass 6 Dev environment: 6 → 8.** More logic moved into hostless tests (the
announcement text, the four-add sequence, `capacityNote`, `refetchAll`); the
DEBUG store init takes `access`, so the no-access preview builds; prior
learning applied: **hostless-tests-skip-views** (confidence 9/10, from
2026-11-11): views need the iOS build too, now in the Commands block; prior
learning applied: **mac-app-scratch-store** (8/10, 2026-11-12): the Mac
check runs on a scratch home.

**Pass 7 Community: 5 → 5.** A personal, private repo; the "community" is the
sibling batches, served by the shared notes folder (written). No issues
beyond that; not applicable in the usual sense.

**Pass 8 Measurement: 4 → 6.** The DEBUG fetch log names the day (E3), the
fetch-count checks run on the Mac. TTHW isn't instrumented, which is fine for
one developer; /devex-review after shipping can compare the 5–7 minute
estimate.

```
+====================================================================+
|              DX PLAN REVIEW — SCORECARD                             |
+====================================================================+
| Dimension            | Score  | Prior  | Trend  |
|----------------------|--------|--------|--------|
| Getting Started      |  8/10  |  6/10  |  ↑     |
| API/CLI/SDK          |  8/10  |  6/10  |  ↑     |
| Error Messages       |  8/10  |  4/10  |  ↑     |
| Documentation        |  7/10  |  5/10  |  ↑     |
| Upgrade Path         |  8/10  |  7/10  |  ↑     |
| Dev Environment      |  8/10  |  6/10  |  ↑     |
| Community            |  5/10  |  5/10  |  =     |
| DX Measurement       |  6/10  |  4/10  |  ↑     |
+--------------------------------------------------------------------+
| TTHW                 | ~5–7 min | ~15–20 min | ↑ (estimated)        |
| Competitive Rank     | Needs Work → Competitive (tests); Needs Work (simulator) |
| Magical Moment       | designed via the copy-paste command block    |
| Product Type         | internal plan + dev tooling                  |
| Mode                 | POLISH                                       |
| Overall DX           |  7/10  |  5/10  |  ↑     |
+====================================================================+
| DX PRINCIPLE COVERAGE                                               |
| Zero Friction      | covered (commands)                             |
| Learn by Doing     | covered (tests pin behaviour)                  |
| Fight Uncertainty  | covered (announcements, D8 fix text)           |
| Opinionated + Escape Hatches | covered (decline list)               |
| Code in Context    | covered (exact strings, algorithm)             |
| Magical Moments    | covered                                        |
| Agents Are Users   | covered (human steps marked; no hidden blockers)|
+====================================================================+
```

TTHW stays estimated until someone times it; nothing here is measured.

```
DX IMPLEMENTATION CHECKLIST
============================
[x] Time to hello world < 5–7 min (tests ~5 min; simulator ~5–7, estimated)
[x] Installation is one command (xcodegen generate)
[x] First run produces meaningful output (green tests; seeded Plan Tomorrow)
[x] Magical moment delivered via the copy-paste command block
[x] Every error path meets the agent-ready contract (Pass 3)
[x] Names guessable (busyTimed, replaceIfCached, refetchAll, capacityNote)
[n/a] Every parameter has a default (avoiding deliberately has none)
[x] Commands copy-paste complete
[x] Examples show real use (E5 day, four-add sequence)
[n/a] Upgrade guide, deprecations, codemods (no public API)
[n/a] Types, CI, free tier, changelog, search, community (personal app)
```

**NOT in scope (DX).** A launch argument to fake "no access" on a simulator
(the DEBUG init's `access` covers previews; YAGNI). Telling users in Settings
that all-day events never count: a product call, declined for now (the
SPEC states it; the D6 footer stays short; taste, recorded). Measuring TTHW
for real (later /devex-review).

**What already exists.** `xcodebuild test` and pregate; `-seedEvents`;
`BacklogView.announceSaveFailure`'s high-priority announcement; the DEBUG
fetch log; `CalendarSelectionTests` for `CalendarAccess`; `BlockDragTests`.

**TODOS.md updates.** None new from DX.

#### Implementation Tasks (DX review)

- [ ] **T1 (P1, human: ~30min / CC: ~5min)** — Plan — announce only on a successful add; announce failures
  - Surfaced by: Pass 3 CAP4/CAP6
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: VoiceOver check for a refused add
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Support — `busyTimed`, `addedAnnouncement`, four-add test
  - Surfaced by: Pass 2, Pass 6
  - Files: `DailyPlanner/Support/CalendarEvent.swift`, `DailyPlanner/Support/BlockDrag.swift`, `DailyPlannerTests/BlockDragTests.swift`, `DailyPlannerTests/CalendarEventTests.swift`
  - Verify: hostless tests
- [ ] **T3 (P1, human: ~15min / CC: ~5min)** — Support — no default for `avoiding:`
  - Surfaced by: Pass 2, Pass 5
  - Files: `DailyPlanner/Support/BlockDrag.swift`, `DailyPlannerTests/BlockDragTests.swift`
  - Verify: existing tests compile with `avoiding: []` and pass
- [ ] **T4 (P2, human: ~30min / CC: ~5min)** — Support — `CalendarAccess.capacityNote` with tests; DEBUG store `access`
  - Surfaced by: Pass 3, Pass 6
  - Files: `DailyPlanner/Support/CalendarAccess.swift`, `DailyPlannerTests/CalendarSelectionTests.swift`, `DailyPlanner/Services/CalendarEventStore.swift`
  - Verify: hostless tests; "Tomorrow, no access" preview builds
- [ ] **T5 (P2, human: ~30min / CC: ~5min)** — Support — `replaceIfCached`, `refetchAll` with tests
  - Surfaced by: Pass 2, Pass 6
  - Files: `DailyPlanner/Support/CalendarEventCache.swift`, `DailyPlannerTests/CalendarEventCacheTests.swift`
  - Verify: hostless tests

**Unresolved decisions (DX).** None new. Outside coverage for DX is missing
(Codex quota), recorded as unavailable.

<!-- autoplan-accepted:dx -->
- D7: the Add announcement is posted only when `editing.plan(…)` returns true; on false VoiceOver hears, at high priority, "Couldn't add <title>. It's still in the backlog."; a cancelled estimate prompt announces nothing; the text comes from `BlockDrag.addedAnnouncement(start:minutes:busy:)` taking `DayEvents.busyTimed`, ties on start broken by id; hostless tests: no overlap, one, three ("and 2 more"), a tie, free events never named; the four-add sequence against E5's spans lands at 360, 420, 480, 600.
- E4: `Timed.isBusy` holds the busy rule; `busyTimed` is `timed.filter(\.isBusy)`; `busy` is `busyTimed.map(\.span)`.
- D7: `BlockDrag.appendedStart(after:avoiding:minutes:bounds:)` has no default for `avoiding`; existing tests pass `avoiding: []` unchanged.
- D8 (replaces the design bullet's note text): "Calendar events not counted. Allow access in Settings." for not asked, denied and add-only; "Calendar events not counted: calendar access is restricted." for restricted; from `CalendarAccess.capacityNote: String?` (nil when granted) with hostless tests; the DEBUG `CalendarEventStore(fixedEvents:)` init gains `access: CalendarAccess = .granted` so "Tomorrow, no access" builds; manual check that re-granting access removes the note without a relaunch.
- E1: `CalendarEventCache` uses `replaceIfCached` (instead of `update`) and `refetchAll(_:) -> Bool`, tested hostless (refetches every cached day, true only on a change, keeps LRU order); its doc comment requires start-of-day keys.
- E6: the widened facts check is a human step on the Mac using the log stream command; it logs calendar types and availability only, and is deleted in the same Step 2 commit.
- Steps and commands: one commit per step except D7's `startMinute` hunk; Step 1 includes `addedAnnouncement`, `busyTimed`, `capacityNote` and `refetchAll`; Step 3 includes `CalendarAccess.explanation`; the Commands block (generate, test, one-suite inner loop, iOS build, install, launch with `-seedEvents`, privacy revoke and reset, log stream, Mac scratch home) and the installed iOS 27.2 simulators (iPhone 18 Pro, iPhone 17e, iPad mini (A20 Pro)) replace "iPhone 17 Pro" and "iOS 26".
- Acceptance criteria: the decisions are the source of truth; UC1 = R8, UC2 = R4; review terms are defined at the heading.
<!-- /autoplan-accepted:dx -->

### Eng phase (FULL_REVIEW)

**History: the first eng invocation's applied baseline-edits record**, moved
here verbatim when the gate's uc1b and uc2b reopened Eng (source SHA
`d78d0753aeaeff8ec113acb8823a788105d71f143c0954feb901d11b3f249bd2`):

~~~~~~text
<!-- autoplan-baseline-edits:eng {"sourceSha256":"d78d0753aeaeff8ec113acb8823a788105d71f143c0954feb901d11b3f249bd2","replacements":[{"oldText":"  is reserved, it centres in the blocks column (a trailing inset of the lane's\n  width plus its gap, from `EventLane.areas(width:gap:)`), so it never runs into\n  events; that column is empty whenever the hint shows. The copy stays as it\n  is. The Today tab keeps its current overlay.\n","newText":"  is reserved, it centres in the blocks column, so it never runs into events;\n  that column is empty whenever the hint shows. *(Geometry from the /autoplan\n  eng review:)* the column is the one `DayTimeline` lays blocks out in: inset\n  on the leading side by the hour gutter, and split from the lane by\n  `EventLane.areas(width:gap:)` applied to the same content width. That width\n  comes from one new function, `TimelineStyle.contentWidth(_:gutterWidth:)`,\n  which `DayTimeline.areas(of:width:)` then calls in place of its own formula\n  (a one-line code hunk). The hint follows the timeline's Dynamic Type cap,\n  as `AnytimeStrip` and `AllDayEventsRow` do: a wrapper applies\n  `.dynamicTypeSize(...DynamicTypeSize.accessibility1)` and the content reads\n  the gutter as `@ScaledMetric(relativeTo: .caption)`. This slice owns when\n  and where the hint shows; its text belongs to the anytime batch (its D14),\n  so the copy stays as it is here. The Today tab keeps its current overlay.\n"},{"oldText":"    land a task well past the previous one: \"Added at 10:00\" (times formatted\n    with `TimelineHours.label`, as `BlockView`'s \"Moved to …\"). When step 4's\n    fallback places it over busy events, it names the earliest-starting one:\n    \"Added at 16:00, overlapping Design review\", or \"… overlapping Design\n    review and 1 more\". Only busy events are named. For a task without an\n    estimate, the announcement comes after the estimate prompt resolves; a\n    cancelled prompt announces nothing. *(Added by the /autoplan CEO review;\n    extended to every add by the design review.)*\n","newText":"    land a task well past the previous one: \"Read chapter 4 added to Tomorrow\n    at 10:00\" (\"Today\" on today; times formatted with `TimelineHours.label`,\n    as `BlockView`'s \"Moved to …\"). When step 4's fallback places it over\n    busy events, it names the first one it overlaps: \"… added to Tomorrow at\n    16:00, overlapping Design review\", or \"… overlapping Design review and 1\n    more\". Only busy events are named. For a task without an estimate, the\n    announcement comes after the estimate prompt resolves; a cancelled prompt\n    announces nothing. *(Added by the /autoplan CEO review; extended to every\n    add by the design review. The \"<title> added to Tomorrow\" prefix is the\n    anytime batch's E15 text for the same action, so the merged branches post\n    one announcement, not two (eng review, R5).)*\n"},{"oldText":"    hears, at high priority as `BacklogView.announceSaveFailure` does,\n    \"Couldn't add <title>. It's still in the backlog.\" Nothing changed, so\n    retrying is safe; the cause is already logged. *(Added by the /autoplan\n","newText":"    hears \"Couldn't add <title>. It's still in the backlog.\" Nothing changed,\n    so retrying is safe; the cause is already logged. *(Added by the /autoplan\n"},{"oldText":"  - The text is built by a pure helper in Support,\n    `BlockDrag.addedAnnouncement(start:minutes:busy:)`, taking the day's busy\n    timed events (`DayEvents.busyTimed`); ties on start break by event id.\n    Hostless tests cover it (Tests).\n","newText":"  - Both are posted at high priority, as `BacklogView.announceSaveFailure`\n    does: the added task's backlog row disappears and takes VoiceOver focus\n    with it, which cuts a default-priority announcement off. `place` builds\n    the text only for an add (`minute == nil`; drops stay silent). With an\n    estimate, it posts right after `editing.plan` returns. Through the\n    estimate prompt, it stores the text in `@State pendingAnnouncement:\n    String?` and the sheet's `onDismiss` posts and clears it, because a\n    dismissing sheet also cuts announcements off; the anytime batch's E15\n    plans the same mechanism. Cancel and the midnight discard leave it nil.\n    *(Eng review.)*\n  - The text is built by a pure helper in its own Support file,\n    `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)` and\n    `PlanAnnouncement.couldntAdd(title:)`, not in `BlockDrag`: it's strings,\n    not placement, and `BlockDrag.swift` is a file the anytime batch also\n    rewrites. `busy` is the day's busy timed events (`DayEvents.busyTimed`);\n    the event named is the first overlapping one in that order (start, then\n    longer first, then id, as `DayEvents.timed` sorts). `locale` defaults to\n    `.current` and the tests pass `de_DE`, as `TimelineTests` does, so they\n    don't depend on the machine. Hostless tests cover it (Tests). The anytime\n    batch's other announcement strings can join this enum when the branches\n    meet. *(Eng review; replaces `BlockDrag.addedAnnouncement(start:minutes:busy:)`.)*\n"},{"oldText":"    the anytime batch's `.append` case if that lands first (R5).\n","newText":"    the anytime batch's `.append` case if that lands first (R5).\n  - After the anytime batch merges, its \"Move to Timeline\" (anytime to\n    timed, its PR 2) also places without a drag, through\n    `BlockDrag.appendedStartIfFits`, so it steps over busy events too: its\n    wrappers take `avoiding:` with no default and pass the day's busy spans.\n    One rule for every placement without a drag. *(Eng review; part of this\n    taste call.)*\n"},{"oldText":"    hunk, the overlap announcement, its Step 1 work and the Add to Tomorrow\n    manual checks.\n","newText":"    hunk, the overlap clause of the announcement and its tests (the \"added\n    to Tomorrow at 10:00\" announcement stays), the \"Move to Timeline\" rule,\n    its Step 1 work and the Add to Tomorrow manual checks.\n"},{"oldText":"  `store` on a cached day replaces its events and marks it used;\n  `replaceIfCached` on a day that isn't cached does nothing and returns false.\n","newText":"  `store` on a cached day replaces its events and marks it used.\n"},{"oldText":"  passes its EventKit fetch. `events(on:)` is a mutating read (it marks the\n  day used). The key is the exact `Date` the store passes, always\n  `Calendar.current.startOfDay(for:)`, as now; the cache knows no calendar,\n  and its doc comment says callers must pass start-of-day keys.\n  *(`replaceIfCached` and `refetchAll` from the /autoplan DX review.)*\n","newText":"  passes its EventKit fetch. It replaces each day through a private\n  `replaceIfCached`, which does nothing for a day that isn't cached.\n  `events(on:)` is a mutating read (it marks the day used). The key is the\n  exact `Date` the store passes, always `Calendar.current.startOfDay(for:)`,\n  as now; the cache knows no calendar, and its doc comment says callers must\n  pass start-of-day keys. The public surface is four members: `events(on:)`,\n  `store`, `refetchAll` and `removeAll`. Tests check eviction through\n  `events(on:)` returning nil, so there's no `days` property that only tests\n  would read. *(`replaceIfCached` and `refetchAll` from the /autoplan DX\n  review; `replaceIfCached` private and `days` dropped by the eng review.)*\n"},{"oldText":"  day revisions aren't worth it for two days.\n","newText":"  day revisions aren't worth it for two days.\n\n  *(Added by the /autoplan eng review:)*\n  - **Accepted cost: a day nothing shows any more stays cached.** If Plan\n    Tomorrow is never opened, the cache after midnight is yesterday and\n    today, and every activation and store change refetches yesterday too,\n    until a third day replaces it. That's at most one extra fetch per\n    refetch. Dropping days that weren't read since the last refetch was\n    rejected: a day still on screen that didn't redraw would then miss its\n    next change.\n  - **Budget for the refetch.** A store change or an activation now refetches\n    two days, so up to twice today's work, on the main thread. Budget: both\n    refetches together within one frame at 60 Hz (16.7 ms), read from the\n    DEBUG fetch log on the Intel Mac's debug build (the Mac checks). One\n    edit in Calendar.app can post `EKEventStoreChanged` more than once\n    (reports describe one for the event and one for its calendar), so the\n    check also counts refetch rounds per edit. If the refetches are over\n    budget, an edit logs more than one round, or sync bursts show as\n    hitches, coalesce the notifications with a short trailing debounce, the\n    usual remedy (a TODO, not built now: it delays every update and has no\n    host to test it).\n"},{"oldText":"  announcement can name events without applying the rule a second time. `DayEvents`' private memberwise `init` and `static let empty` gain\n  the property.\n","newText":"  announcement can name events without applying the rule a second time. All\n  three are computed, so `DayEvents`' private memberwise `init`, its\n  synthesized `Equatable` and `static let empty` don't change, and there's\n  no stored copy to keep in step. *(Computed, per the /autoplan eng review;\n  an earlier line said the init gains a stored property.)*\n"},{"oldText":"  only, never titles or ids at `.public`, and it's deleted in the same Step 2\n  commit, so it never ships.\n","newText":"  only, never titles or ids at `.public`, and Step 2b's second commit\n  deletes it before anything ships.\n"},{"oldText":"  other batches, so that hunk is one comment line (R5). The store and\n","newText":"  other batches, so its hunks are this one comment line and C7's one code\n  line (R5). The store and\n"},{"oldText":"    /// Replaces a refetched day without marking it used. True if it changed.\n    mutating func replaceIfCached(_ events: [CalendarEvent], on day: Date) -> Bool\n","newText":""},{"oldText":"    var days: [Date] { get }\n    mutating func removeAll()\n}\n","newText":"    mutating func removeAll()\n    /// Replaces a refetched day without marking it used. True if it changed.\n    private mutating func replaceIfCached(_ events: [CalendarEvent], on day: Date) -> Bool\n}\n```\n\nPlacement and its announcement (eng review), with `(lower, upper) =\ndayBounds(bounds)`:\n\n```\nstartMinute(atMinute: nil, on: day, minutes)          Add to … (no drag)\n   ├─ blocks = Block.timeline(on: day); bounds = placementBounds(drawn hours, earliest: now's line on today)\n   ├─ busy   = DayEvents(events: store.events(on: day), on: day).busy\n   └─ BlockDrag.appendedStart(after: blocks, avoiding: busy, minutes, bounds)\n        candidate = blocks empty ? lower : max(firstLine(atOrAfter: last end), lower)\n        while candidate..<candidate+length overlaps a busy span:\n            candidate = firstLine(atOrAfter: that span's end)      strictly later each time, so it ends\n        candidate + length <= upper ? candidate : the current result (clampedStart, endingByMidnight)\n\nplace(todo, start) ── editing.plan ──┬─ true  ─► PlanAnnouncement.added(…) ─┬─ estimate known: post now, high priority\n                                     │                                     └─ via the prompt: pendingAnnouncement → sheet onDismiss posts\n                                     └─ false ─► PlanAnnouncement.couldntAdd(title), high priority\n"},{"oldText":"  insets to the blocks column when the lane is reserved (C7).\n- The Add path posts its VoiceOver announcement (D7).\n","newText":"  insets to the blocks column when the lane is reserved, on both sides, under\n  the timeline's Dynamic Type cap (C7).\n- The Add path posts its VoiceOver announcement at high priority, through\n  `pendingAnnouncement` and the sheet's `onDismiss` when the estimate prompt\n  is involved (D7).\n- `.task { await calendarEvents?.requestAccessIfNeeded() }`, as `TodayView`\n  has: Plan now counts events, so a first launch that lands on Plan (the\n  morning gate, or the evening) asks for access there instead of showing\n  D8's note until Today or Settings is visited. The call does nothing once\n  access is decided. *(Eng review.)*\n"},{"oldText":"| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)` with no default for `avoiding`, so a missed call site (say, after the anytime merge) fails to compile instead of silently skipping D7; `addedAnnouncement(start:minutes:busy:)` (D7) |\n| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy and announcement cases (D7); the existing `appendedStart` calls pass `avoiding: []` |\n","newText":"| `Support/BlockDrag.swift` | `appendedStart(after:avoiding:minutes:bounds:)` with no default for `avoiding`, so a missed call site (say, after the anytime merge) fails to compile instead of silently skipping D7 |\n| `Support/PlanAnnouncement.swift` | New: `added(title:dayName:start:minutes:busy:locale:)` and `couldntAdd(title:)` (D7, eng review) |\n| `DailyPlannerTests/BlockDragTests.swift` | Append-over-busy cases (D7); the existing `appendedStart` calls pass `avoiding: []` |\n| `DailyPlannerTests/PlanAnnouncementTests.swift` | New: the announcement cases, in `de_DE` (D7) |\n"},{"oldText":"| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; \"free\" in `EventContent`'s label for timed events (D9) |\n","newText":"| `Views/TimelineStyle.swift` | `contentWidth(_:gutterWidth:)`, the width right of the gutter that blocks and the lane share (C7, eng review) |\n| `Views/DayTimeline.swift`, `Views/EventView.swift` | Stale comments (E6, with D2): one in `DayTimeline`, two in `EventView`; \"free\" in `EventContent`'s label for timed events (D9); `DayTimeline.areas(of:width:)` calls `TimelineStyle.contentWidth` instead of its own formula, one line, same result (C7) |\n"},{"oldText":"`TodayView`, `PlanView`, `DailyPlannerApp`, and no code in `DayTimeline`.\n","newText":"`TodayView`, `PlanView`, `DailyPlannerApp`. `DayTimeline` gets one comment\nline and one code line (`areas(of:width:)`), neither near the drop input the\nanytime batch's PR 2 reworks.\n"},{"oldText":"commit inside Step 3 (R5).\n","newText":"commit inside Step 3 (R5), and Step 2b's two commits.\n"},{"oldText":"   `DayEvents.busy`/`busyTimed`, `BlockDrag.appendedStart(avoiding:)` and\n   `addedAnnouncement`, and `CalendarAccess.capacityNote`, with their tests.\n2. **Store.** First E6's one-off check on the Mac (widened facts log, result\n   into D3). Then the cache, the refetch of each cached day, the time zone\n   clear, E6's deletions and its store and `CalendarEvent` comments.\n","newText":"   `DayEvents.busy`/`busyTimed`, `BlockDrag.appendedStart(avoiding:)`,\n   `PlanAnnouncement`, and `CalendarAccess.capacityNote`, with their tests.\n2. **Store.** *(Split by the /autoplan eng review, so a human step doesn't\n   block the agent.)*\n   - **2a.** The cache, the refetch of each cached day, the time zone clear,\n     the day named in the DEBUG fetch log (E3), and the store and\n     `CalendarEvent` comments. An agent does this alone; Step 3 follows.\n   - **2b. E6's one-off check, which gates shipping, not Step 3.** One\n     commit widens the DEBUG facts log (E6). The owner builds that commit on\n     the Mac, runs it with real calendars, reads the log and records the\n     result in D3. A second commit deletes the facts log and its helpers.\n     Both are DEBUG-only, so the widened log never reaches a release build,\n     and nothing ships before the second commit.\n"},{"oldText":"   `CalendarAccess.explanation`'s two strings, and E6's view comments,\n","newText":"   `CalendarAccess.explanation`'s two strings, `TimelineStyle.contentWidth`\n   and `DayTimeline`'s one-line use of it (C7), and E6's view comments,\n"},{"oldText":"  - `replaceIfCached` returns false for equal events, true for changed ones,\n    and doesn't change which day goes next.\n  - `days` lists the cached days; `removeAll` empties it.\n  - `store` on a cached day replaces it and marks it used; `replaceIfCached`\n    on an uncached day returns false and caches nothing.\n","newText":"  - Storing a cached day again doesn't evict the other day: store A, store\n    B, store A, and B is still there (an LRU that queued A twice would drop\n    it). *(Eng review.)*\n  - `store` on a cached day replaces it and marks it used.\n  - `removeAll` empties it: every day's `events(on:)` is nil.\n"},{"oldText":"- **Add announcement** (`BlockDragTests`, D7): \"Added at 10:00\" with no\n  overlap; one overlap names it; three name the earliest-starting one \"and 2\n  more\"; a tie on start picks the lower id; free events are never named.\n","newText":"  - A task longer than the bounds, with busy spans present, gets exactly\n    the current result (`endingByMidnight`): a 6h task on 20:00–24:00 with a\n    busy span 21:00–22:00 starts at 18:00. *(Eng review.)*\n- **Add announcement** (`PlanAnnouncementTests`, new, D7; every case in\n  `de_DE`, so times read \"10:00\" on any machine): \"Read chapter 4 added to\n  Tomorrow at 10:00\" with no overlap, and \"… added to Today at …\" on today;\n  one overlap names it; three name the first \"and 2 more\"; two overlapping\n  events with the same start name the longer one, and with the same start and\n  length the lower id (`busyTimed` order); free events are never named;\n  `couldntAdd` gives \"Couldn't add Read chapter 4. It's still in the\n  backlog.\" *(Moved out of `BlockDragTests` by the eng review.)*\n"},{"oldText":"  day did, and keeps which day goes next.\n","newText":"  day did, and keeps which day goes next (store A, store B, read A,\n  `refetchAll`, store C: B is gone). It asks the closure for cached days only.\n"},{"oldText":"xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/DailyPlanner.app\nxcrun simctl launch booted de.lucaveh.DailyPlanner -seedEvents\nxcrun simctl privacy booted revoke calendar de.lucaveh.DailyPlanner\nxcrun simctl privacy booted reset calendar de.lucaveh.DailyPlanner\nlog stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Calendar\"'\n```\n\n","newText":"xcrun simctl boot \"iPhone 18 Pro\" || true\nxcrun simctl install \"iPhone 18 Pro\" build/Build/Products/Debug-iphonesimulator/DailyPlanner.app\nxcrun simctl launch \"iPhone 18 Pro\" de.lucaveh.DailyPlanner -seedEvents\nxcrun simctl privacy \"iPhone 18 Pro\" revoke calendar de.lucaveh.DailyPlanner\nxcrun simctl privacy \"iPhone 18 Pro\" reset calendar de.lucaveh.DailyPlanner\nxcrun simctl spawn \"iPhone 18 Pro\" log stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Calendar\"'\nlog stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Calendar\"'\n```\n\nThe simulator is named, not `booted`: with several simulators booted\n(three were, during the review), `booted` picks one of them, which was an\niPhone 17. `boot` fails harmlessly when it's already booted. The first `log\nstream` reads the simulator's log, the second the Mac app's. *(Eng review.)*\n"},{"oldText":"- Revoking calendar access (`xcrun simctl privacy booted revoke calendar\n  de.lucaveh.DailyPlanner`, then relaunch without `-seedEvents`): Plan's bar\n","newText":"- Revoking calendar access (`xcrun simctl privacy \"iPhone 18 Pro\" revoke\n  calendar de.lucaveh.DailyPlanner`, then relaunch without `-seedEvents`): Plan's bar\n"},{"oldText":"  the backlog.\n","newText":"  the backlog. Each is heard in full: once for a task with an estimate (the\n  row disappears under focus), and once after the estimate prompt closes for\n  one without. After the anytime batch has merged, an add is announced\n  once, not twice. *(Eng review.)*\n- After `xcrun simctl privacy \"iPhone 18 Pro\" reset calendar\n  de.lucaveh.DailyPlanner`, a launch that opens on Plan (no `-seedEvents`)\n  asks for calendar access there. *(Eng review.)*\n\n**iPhone 18 Pro simulator with real events** (no `-seedEvents`; add three or\nfour events for today and tomorrow in the simulator's Calendar app, then\nread the log with the `xcrun simctl spawn … log stream` command):\n\n- The first switch of Plan to Tomorrow logs one fetch naming tomorrow, with\n  its time (R1, measured on iOS as well as the Intel Mac); later switches\n  log none. *(Eng review.)*\n"},{"oldText":"  switch to Tomorrow, which fetches the new day.\n","newText":"  switch to Tomorrow, which fetches the new day.\n- An activation (switch to another app and back) logs two refetches, one per\n  cached day, together within the 16.7 ms budget (E2). One edit in\n  Calendar.app logs one round of two refetches. If either fails, record the\n  times and counts and add the coalescing TODO. *(Eng review.)*\n- Changing the Mac's time zone in System Settings (Date & Time, set the time\n  zone manually) with Today and Plan Tomorrow open: the log shows each\n  view's day fetched again, and events sit at their new wall-clock times on\n  both (E2). Set it back after. *(Eng review.)*\n"},{"oldText":"  but at launch instead of at the tap), or move both to one two-day fetch.\n","newText":"  but at launch instead of at the tap), or move both to one two-day fetch.\n  Measured on the Mac and, since the eng review, on the iOS simulator with\n  real events (Manual verification).\n"},{"oldText":"  `.append`, and both batches add to `BlockDrag.swift`. The rule after either\n  merge order: `.append` passes `avoiding:` the day's busy spans; `.anytime`\n  never calls `appendedStart`; `.at` (a drop) is unchanged. The evening\n  reminder may edit `SettingsView`. This slice's hunks are the ones listed\n  above; whoever merges second rebases. The shared\n  notes folder has a note for the anytime session listing these hunks,\n  including `startMinute` and `BlockDrag` for D7, and an idea for the\n  evening-reminder batch (a \"Tomorrow: N events, Xh free\" line, C6). Both\n  are already written.\n","newText":"  `.append`, and both batches add to `BlockDrag.swift`. The evening reminder\n  may edit `SettingsView`. This slice's hunks are the ones listed above;\n  whoever merges second rebases.\n\n  *(Rewritten by the /autoplan eng review, which read the anytime plan on\n  its branch, at 6b9ff6d.)* Four more places meet, each with one owner:\n  - **Placement** (anytime E11, E12). Its `BlockDrag.appendedStart(after:\n    minutes:hours:earliest:)` and `appendedStartIfFits` wrap this slice's\n    `appendedStart`, so they take `avoiding:` with no default and pass it\n    through; `avoiding` having no default makes a missed one fail to\n    compile. Every placement without a drag steps over busy events: `.append`\n    (Add to …) and, in anytime's PR 2, \"Move to Timeline\". \"Add to …\n    (Anytime)\" places no time, and a drop (`.at`) is unchanged. D7 tells an\n    add from a drop by `PendingDrop.minute == nil` now, and by `.append`\n    after anytime's E12.\n  - **The Add announcement** (anytime E15 announces the same action). One\n    announcement per add, built by `PlanAnnouncement` (D7): anytime's\n    \"<title> added to Tomorrow\" with this slice's time and overlap appended,\n    posted at high priority, through `pendingAnnouncement` and the sheet's\n    `onDismiss` after the prompt. On a failed add, this slice says \"Couldn't\n    add …\" (DX review), where anytime's E15 says nothing; the failure line\n    stays.\n  - **`EmptyPlanMessage`** (anytime D14 changes its hint text). This slice\n    owns when and where it shows (C7); anytime owns the words.\n  - **`BlockDrag.swift`** both add to it; the announcement text no longer\n    goes there, which leaves this slice one changed function in it.\n\n  The shared notes folder has a note for the anytime session listing this\n  slice's hunks, including `startMinute` and `BlockDrag` for D7, and an idea\n  for the evening-reminder batch (a \"Tomorrow: N events, Xh free\" line, C6).\n  The eng review adds these four to the anytime note.\n"},{"oldText":"`CalendarAccess.explanation`'s two strings (Files).\n\n","newText":"`CalendarAccess.explanation`'s two strings (Files).\n\n*(Added by the /autoplan eng review, written in Step 4 like the rest:)* two\nmore TODOs, also \"if seen\". Coalesce `EKEventStoreChanged` bursts with a\nshort trailing debounce, if E2's refetch checks fail or sync bursts show as\nhitches.\nLimit the event details' link to http, https and mailto: `EventDetails`\n(from #38) opens any scheme an event's URL has through `Link`, though it\nshows the URL (shortened in the middle) and needs a tap, as Calendar.app\ndoes.\n\n"},{"oldText":"   appending right after the last block, meetings or not. /autoplan\n","newText":"   appending right after the last block, meetings or not. Once the anytime\n   batch has merged, its \"Move to Timeline\" follows the same rule. /autoplan\n"}]} -->
~~~~~~

Methodology loaded: `plan-eng-review` (SKILL.md + sections/review-sections.md),
2,109 lines, ranges 1–600, 601–1200, 1201–1800, 1801–2109 (EOF). Skipped per
/autoplan: preamble, the skill's own questions (auto-decided by the six
principles), its outside-voice block (the phase's dual voices replace it),
the report file, review log and dashboard (the final gate covers them).

**Target:** this plan's Implementation plan, after the CEO, design and DX
amendments; snapshot `eng 309a0cf2…e5e8`. Evidence read: `PlanDayView`,
`BlockDrag`, `CalendarEvent`/`DayEvents`, `CalendarEventStore`, `DayCapacity`,
`EventLane`, `TimelineStyle`, `DayTimeline` (its `areas(of:width:)`),
`AnytimeStrip`, `EventView`, `EventDetails`, `TimelineHours`, `BacklogView`,
`Models/Plan.swift`, `RootView`, `PlanDay`, the tests named in Tests, and the
anytime plan on `claude/anytime-blocks-999d3e` at 6b9ff6d.

#### Step 0: Scope Challenge

**What already solves each sub-problem.**

| Sub-problem | Existing code | Plan |
| --- | --- | --- |
| Union and clip busy spans | `DayCapacity.busyMinutes(_:within:)`, `DayCapacity.swift:31` | Reused unchanged |
| Classify a day's events | `DayEvents.init(events:on:)`, `CalendarEvent.swift:87` | Extended (`busy`, computed) |
| Place without a drag | `BlockDrag.appendedStart`, `BlockDrag.swift:73` | Extended (`avoiding:`) |
| Cache a day's events | `CalendarEventStore.cached`, `CalendarEventStore.swift:63` | Replaced by a two-day cache |
| Explain access states | `CalendarAccess.explanation` | Extended (`capacityNote`) |
| Align with the hour gutter outside `DayTimeline` | `AnytimeStrip.swift:16,25`, `EventView.swift:112,120` | Reused for C7 (eng review) |
| A high-priority announcement | `BacklogView.announceSaveFailure`, `BacklogView.swift:123` | Reused for D7 |
| Wall-clock time labels | `TimelineHours.label(forMinute:locale:)`, `TimelineHours.swift:97` | Reused, with a fixed locale in tests |

**Minimum change.** The todo needs D1, D3, D4 and E1–E5; D2, D7, D8, D9 and
C7 are taste calls the gate confirms. Nothing in the plan can be deferred
without losing the todo's goal except those taste calls, which have decline
paths written. /autoplan never reduces scope (P2).

**Complexity.** Proposed changed files: 13 source (2 new:
`CalendarEventCache`, `PlanAnnouncement`), 6 test (2 new), 2 docs; 21 in
all. New types: 2. The gate trips (8+ files, 2+ types). Structure question
`plan-eng-review-structure`, auto-decided (P5): **Original arrangement**. The
smaller one (the cache inside the store, the announcement text in
`BlockDrag`) saves two files but loses the cache's hostless tests and puts
strings back into the file the anytime batch rewrites. Scope record: feature
answers none (P2, no cuts); structure A, auto-decided; accepted scope the
plan as amended below; pending remedies none. Result: **scope accepted
as-is**.

**Search** (Aside not installed; host WebSearch, two queries):
- **[Layer 1]** A two-entry LRU is an array of `(day, events)`; `NSCache`
  is no fit (eviction order unspecified, a class, not `Sendable`).
- **[Layer 1]** `EKEventStoreChanged`: Apple's guide says to treat cached
  events as stale and refetch; community reports describe several
  notifications per edit and a trailing debounce as the usual fix
  ([Updating with notifications](https://developer.apple.com/documentation/eventkit/updating-with-notifications),
  [Stack Overflow, "gets called several times"](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/12205484/ekeventstorechangednotification-gets-called-several-times)).
  Adopted as a measured budget with the debounce as its remedy (E2).
- **[Layer 1]** Announcements around a sheet's dismissal: no Apple
  documentation found on interruption; forum threads describe focus jumping
  after a sheet closes. The plan follows the repo's own pattern (high
  priority, `BacklogView`) and posts from `onDismiss`, as the anytime plan's
  E15 does; a VoiceOver check confirms it.

**TODOS cross-reference.** The todo itself is "Calendar events on Plan
Tomorrow"; the ticked "Capacity bar" line carries a stale note the Docs step
removes; the accuracy factor waits (its own section). Nothing in TODOS blocks
this plan.

**Distribution.** No new artifact, target or dependency; the app builds as
now (`xcodegen generate`, then `xcodebuild`). Nothing deferred.

**Scope Challenge findings.**
- [CRITICAL] (confidence: 9/10) docs/plans/plan-calendar-events.md R5
  ("`.anytime` never calls `appendedStart`") — the anytime plan collides in
  four places R5 didn't list: its E11 wraps `appendedStart` and its PR 2's
  "Move to Timeline" appends through `appendedStartIfFits`
  (anytime-blocks.md:416-427); its E15 announces the same Add action
  ("<title> added to Tomorrow", :448-462); its E12 replaces
  `PendingDrop.minute` (:429-437); its D14 rewrites `EmptyPlanMessage`'s
  hint (:216-221). Merged naively: two announcements per add, or a Move to
  Timeline that lands on meetings. Reviewer: eng subagent, verified.
- [INFORMATIONAL] (confidence: 9/10) Manual verification's Commands
  (`xcrun simctl install booted …`) — three simulators were booted
  (`xcrun simctl list devices booted`), and `booted` resolved to an iPhone 17
  (`simctl getenv booted HOME` → device 7F68BD82), not the iPhone 18 Pro the
  checks name. Reviewer: primary.

Dispositions: N1 accepted (R5 rewritten, D7 text aligned, shared note
updated; mechanical, P4/P5; Move to Timeline folded into the D7 taste call).
N15 accepted (devices named, `boot` first, simulator `log stream` added;
mechanical, P1).

**Premise table.**

| # | Claim in the plan | Receipt | Verdict |
| --- | --- | --- | --- |
| 1 | `DayCapacity` takes `busy:` and unions and clips it | `DailyPlanner/Support/DayCapacity.swift:23`, `:31` | true |
| 2 | Every caller passes no busy spans | `DailyPlanner/Views/PlanDayView.swift:199-205` | true |
| 3 | `events(on:)` is synchronous and caches one day | `DailyPlanner/Services/CalendarEventStore.swift:63`, `:130-147` | true |
| 4 | Tomorrow shows no events (the `isToday` guard) | `DailyPlanner/Views/PlanDayView.swift:162-163` | true |
| 5 | The hint hides behind visible events | `DailyPlanner/Views/PlanDayView.swift:241-243` | true |
| 6 | P is clamped to today or tomorrow | `DailyPlanner/Support/PlanDay.swift:37` | true |
| 7 | The time zone change refetches the old day | `DailyPlanner/Services/CalendarEventStore.swift:99-103` | true |
| 8 | `Todo.plan` rolls back a failed save, so retrying is safe | `DailyPlanner/Models/Plan.swift:45-55` | true |
| 9 | `-seedEvents` never fetches and returns the samples for every day | `DailyPlanner/Services/CalendarEventStore.swift:135-140` | true |
| 10 | Only Today and Settings ask for access | `DailyPlanner/Views/TodayView.swift:76`, `DailyPlanner/Views/SettingsView.swift:123` | true (finding N14) |
| 11 | Blocks and lane share one content width in `DayTimeline` | `DailyPlanner/Views/DayTimeline.swift:808-810` | true (finding N3) |
| 12 | `TimelineHours.label` defaults to the current locale | `DailyPlanner/Support/TimelineHours.swift:97` | true (finding N7) |
| 13 | Fetches take 72.6 ms first, 3.8–16.5 ms after (Intel Mac, debug) | PR #22 body, line 55 | true, cited; re-measured in the Mac checks |
| 14 | The installed simulators are iOS 27.2 iPhone 18 Pro, iPhone 17e, iPad mini (A20 Pro) | `xcrun simctl list devices available` | true |

unverified=0.

```
REALITY: premise-table pass 14 claims, unverified=0 DailyPlanner/Support/DayCapacity.swift:23
REALITY: already-done pass origin/main is 9d97e15, the plan's base; no commit since touches the named files or symbols DailyPlanner/Services/CalendarEventStore.swift:63
REALITY: surface-check finding `simctl … booted` hit an iPhone 17 with three booted (fixed: named device); xcodebuild -only-testing, -derivedDataPath, simctl privacy revoke/reset calendar, open --env and log stream --predicate verified docs/plans/plan-calendar-events.md:742
REALITY: binding-decisions pass gstack-decision-search returned none; the user's D3 answer (A) is kept everywhere docs/plans/plan-calendar-events.md:1006
REALITY: numbers pass 15h, 6h, 360/420/480/600, 900, 615, 360, 18:00 re-derived by hand against DailyPlanner/Support/BlockDrag.swift:73-130 [measured: hand derivation]; 30 min against DailyPlanner/Support/DayCapacity.swift:23-27 [measured: hand derivation]; fetch timings from commit 93035a5 (PR #22) [measured: PR #22 body]; re-measured by the Mac check at docs/plans/plan-calendar-events.md:823 [re-measure before gate]
REALITY: deferred-asks pass no linked issue (gh issue search "calendar": none); the todo's asks all covered, its all-day rule replaced by the user's answer docs/plans/plan-calendar-events.md:16
REALITY: pr-count pass no .gstack/ship-policy.json: one PR for this slice, Step 2b's commits inside it docs/plans/plan-calendar-events.md:622
```

#### Dual voices

**Claude eng subagent** (completed; `INPUT: eng 309a0cf2…e5e8` matched the
snapshot; it read the 921-line prompt in full). Verdict: the core design
holds; the D7 test vectors, the loop's termination, the rollback claim and
the closure's isolation check out. Findings: High 1 (anytime merge, four
places); Medium 3 (announcement cut off by the sheet and focus move; C7's
inset copies `DayTimeline`'s geometry and ignores the gutter; contradictory
acceptance bullets); Medium-low 1 (two fetches per store change); Low 9
(yesterday stays cached; locale-dependent tests; E4 stored vs computed; tie
order; helper in `BlockDrag`; cache surface; Step 2 blocked by a human;
missing time-zone and iOS checks; only Today asks for access). Security: no
new surface; the event link opens any URL scheme (existing, #38).

**Codex eng voice:** **unavailable**. Re-probed at this phase:
`MODEL_QUOTA_EXHAUSTED` ("try again at 1:57 AM"). Findings are
`[subagent-only]`.

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Architecture sound?               yes*    N/A    N/A (*with the merge fixes)
  2. Test coverage sufficient?         partly  N/A    N/A
  3. Perf risks + budget/bench named?  partly  N/A    N/A
  4. Security threats covered?         yes     N/A    N/A
  5. Error paths handled?              partly  N/A    N/A
  6. Deployment risk manageable?       partly  N/A    N/A
CONFIRMED = native + outside agree; primary cannot replace outside. DISAGREE → taste.
Missing/disabled voice = N/A, never CONFIRMED. Flag any single-voice critical finding.
```

Single-voice critical finding: the anytime merge (N1), verified by the
primary against the anytime plan's text and accepted.

#### Section 1: Architecture

```
                         EventKit (EKEventStore)
                                  │ fetch(day)            EKEventStoreChanged, activation, time zone, access, Settings
                                  ▼                                  │
 CalendarEventStore ── owns ──► CalendarEventCache [NEW]  ◄──────────┘ refetchAll / removeAll
   events(on: startOfDay) ─ hit ─► events                  (two days, least recently used out)
          │
          ▼
 DayEvents(events:on:) ── timed ──► EventLane ──► DayTimeline (lane)   AllDayEventsRow ◄── allDay
          │  └─ busyTimed / busy [NEW, computed]
          ├──────────────► DayCapacity(busy:) ──► CapacityBar (+ capacityNote [NEW] ◄── CalendarAccess)
          ├──────────────► BlockDrag.appendedStart(avoiding:) [CHANGED] ◄── PlanDayView.startMinute
          └──────────────► PlanAnnouncement.added / couldntAdd [NEW] ◄── PlanDayView.place / onDismiss
 TimelineStyle.contentWidth [NEW] ◄── DayTimeline.areas(of:width:)  and  PlanDayView's empty-plan hint (C7)
```

- **Boundaries.** All rules stay in Support and are tested hostless; the
  store owns the cache and EventKit; views only wire. No new dependency, no
  new auth boundary, no data written.
- **Data flow and failure per new path.** Cache miss → synchronous fetch in
  `body` (failure: a slow fetch is a hitch, visible; R1 and the iOS check).
  Store change → two refetches (failure: bursts multiply them, a visible
  hitch at worst; E2 budget). Time zone → clear and refetch (failure: stale
  keys; cleared, manual check). Add → placement, then announcement (failure:
  cut off, silent for VoiceOver users; fixed by high priority and
  `onDismiss`, VoiceOver check). Missing access → empty events (failure:
  free time overstated; D8 note, Plan now asks for access).
- **Design twice** (new module: `CalendarEventCache`). Shape A (the plan):
  a value-type LRU the store owns, four members, the policy hidden. Shape B:
  views declare the days they show (`store.retain(days:)`) and the store
  keeps exactly those. B moves a caching policy into every view and breaks
  when a window closes without telling the store. A hides more behind less:
  picked. `PlanAnnouncement` is a pure string builder, no state; one shape.
- **Red flags.** (2) information leakage: the content-width formula lived in
  `DayTimeline` and would have been copied into the hint → one function
  (N3). (6) two ways to do one task: two announcements for one Add after the
  merge, and two `appendedStart` entry points → one helper, `avoiding:` on
  both (N1). (7) importable internals: `replaceIfCached` and a test-only
  `days` → private and dropped (N11). (1), (3), (4), (5), (8): none found.
- **Distribution:** none (no new artifact).

Findings:
- [CRITICAL] (confidence: 9/10) R5 — see N1 above.
- [INFORMATIONAL] (confidence: 8/10) docs/plans/plan-calendar-events.md D1
  (C7) and `DailyPlanner/Views/DayTimeline.swift:809` ("let areaWidth =
  max(0, width - gutterWidth - TimelineStyle.gutterSpacing -
  TimelineStyle.trailingInset)") — N3: the hint's inset needs the gutter,
  which is a capped `@ScaledMetric` inside `DayTimeline`; a trailing-only
  inset centres the hint over the hour labels.
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Views/TodayView.swift:76`
  ("`.task { await calendarEvents?.requestAccessIfNeeded() }`") — N14: only
  Today asks; Plan, which now counts events, doesn't.
- [INFORMATIONAL] (confidence: 7/10) E2 — N6: a day no view shows any more
  stays cached and refetched.

Dispositions: N1 accepted (above). N3 accepted: `TimelineStyle.contentWidth`
shared, the hint capped and inset on both sides (mechanical, P5; R5 now
allows one code line in `DayTimeline`). N14 accepted: Plan asks on appear
(mechanical, P1). N6 accepted as a written cost in E2 (mechanical, P5: the
alternative misses changes to a day still on screen).

#### Section 2: Code quality

- [INFORMATIONAL] (confidence: 9/10) docs/plans/plan-calendar-events.md
  Acceptance criteria — N4: superseded bullets stand beside their
  replacements (CEO D3 "whole-day timed events count 0..<1440", CEO Tests
  "`update` on an uncached day" and "then whole-day spans", CEO Docs
  "VoiceOver 'free' follow-up", CEO "Refines D2" fallback, design D8 text
  and "iOS 26").
- [INFORMATIONAL] (confidence: 9/10) E4 ("`DayEvents`' private memberwise
  `init` and `static let empty` gain the property") against `busy =
  busyTimed.map(\.span)` — N8: stored or computed?
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Support/TimelineHours.swift:97`
  ("`static func label(forMinute minute: Int, locale: Locale = .current)`")
  — N7: "Added at 10:00" tests would depend on the machine's locale.
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Support/CalendarEvent.swift:123-124`
  (timed sorted by start, then longer first, then id) against D7's "ties on
  start break by event id" — N9: two orders for one choice.
- [INFORMATIONAL] (confidence: 7/10) D7's `BlockDrag.addedAnnouncement` — N10:
  strings and calendar types in the placement file the anytime batch also
  rewrites.
- [INFORMATIONAL] (confidence: 8/10) E1's sketch (`replaceIfCached` public,
  `days`) — N11: wider than its one caller needs; `days` only serves tests.
- [INFORMATIONAL] (confidence: 8/10) Steps, Step 2 ("First E6's one-off
  check on the Mac") — N12: an agent stops at the first step of Step 2.

Dispositions (all mechanical): N4 accepted: the immutable accepted blocks
stay; the eng block lists every superseded bullet and its replacement. N7
accepted: `locale:` parameter, tests in `de_DE`. N8 accepted: computed. N9
accepted: `busyTimed` order, with a same-start test. N10 accepted:
`Support/PlanAnnouncement.swift`. N11 accepted: `replaceIfCached` private,
`days` dropped, eviction tested through `events(on:)`. N12 accepted: Step 2
split into 2a (agent) and 2b (owner on the Mac, gates shipping).

Shared code: one extraction, `TimelineStyle.contentWidth(_:gutterWidth:)`.
Callers: `DayTimeline.areas(of:width:)` (`DayTimeline.swift:808-811`,
existing) and the C7 hint (proposed, D1). Lines: about 3 added, 1 replaced
in `DayTimeline`; net +2 source lines, and a copy of the formula avoided.
Blast radius: every block and event frame on Today and Plan, so the formula
moves verbatim (regression contract below).

#### Section 3: Tests

Framework: Swift Testing (`import Testing`, `@Test`), hostless
`DailyPlannerTests` (Models + Support). No LLM or prompt changes: no evals.

```
CODE PATHS                                                   USER FLOWS
[+] Support/CalendarEvent.swift  DayEvents                   [+] Plan, Tomorrow (evening)
  ├── Timed.isBusy / busyTimed / busy                          ├── [★★ PLANNED] events in lane + row — manual, -seedEvents
  │   ├── [★★★ PLANNED] busy, free, tentative, unavailable,    ├── [★★★ PLANNED] bar 15h / 6h free — unit + manual
  │   │                 .unknown (parametrised)                ├── [★★★ PLANNED] four adds 360/420/480/600 — unit + manual
  │   ├── [★★★ PLANNED] crosses midnight, both days            ├── [★★ PLANNED] estimate prompt ghost + landing — manual
  │   ├── [★★★ PLANNED] whole-day timed, multi-day ends        └── [★★ PLANNED] hint left of the lane — manual (C7)
  │   ├── [★★★ PLANNED] zero-length; fall-back repeated hour [+] VoiceOver
  │   └── [★★★ PLANNED] all-day × availability × end style    ├── [★★ PLANNED] announcement heard in full (row vanishes,
[+] Support/BlockDrag.swift  appendedStart(avoiding:)          │                 sheet closes) — manual
  ├── [★★★ EXISTING] no busy spans: every current case         ├── [★★ PLANNED] fallback names the event — unit + manual
  ├── [★★★ PLANNED] step over one, chain, unsorted, overlap    ├── [★★ PLANNED] "Couldn't add" on failure — unit text + manual
  ├── [★★★ PLANNED] exact fit stays; short gap skipped         └── [★★ PLANNED] one announcement after the anytime merge — manual
  ├── [★★★ PLANNED] off-grid end → 615; before-now → 900     [+] Access
  ├── [★★★ PLANNED] nothing fits → current result (360)        ├── [★★ PLANNED] note on revoke, gone on re-grant — manual
  └── [★★★ PLANNED] longer than bounds → 18:00 [eng]           └── [★★ PLANNED] Plan asks on first launch — manual [eng]
[+] Support/PlanAnnouncement.swift [NEW]                     [+] Store (Mac, real calendars)
  ├── [★★★ PLANNED] no overlap; Today/Tomorrow; de_DE          ├── [★★ PLANNED] one fetch per first switch, none on redraw
  ├── [★★★ PLANNED] one, three ("and 2 more"); free never      ├── [★★ PLANNED] Calendar.app edit: one round, both days
  ├── [★★★ PLANNED] same start → longer; then lower id [eng]   ├── [★★ PLANNED] activation within 16.7 ms [eng]
  └── [★★★ PLANNED] couldntAdd text                            ├── [★★ PLANNED] time zone change refetches [eng]
[+] Support/CalendarEventCache.swift [NEW]                     └── [★★ PLANNED] iOS sim real events: first switch [eng]
  ├── [★★★ PLANNED] hit / miss; LRU third day; removeAll     [+] Tap and drop (D2, R6)
  ├── [★★★ PLANNED] store again keeps the other day [eng]      └── [★★ PLANNED] sheet/popover; drop over event lands — manual
  └── [★★★ PLANNED] refetchAll: changed flag, LRU kept, cached days only
[+] Support/CalendarAccess.swift capacityNote
  └── [★★★ PLANNED] every access state
[+] Support/SampleEvents.swift tomorrow
  └── [★★★ PLANNED] hours 0/12/23: counts, 15h, unique ids
[+] Services/CalendarEventStore.swift (wiring)       [GAP] no host: manual Mac checks only
[+] Views (PlanDayView, CapacityBar, EventView, DayTimeline.areas) [GAP] no host: previews + manual checks

COVERAGE (planned): code paths 20/22 (91%) with ★★★ unit tests (1 existing, 19
planned); the 2 GAPs are the store's EventKit wiring and the views, which the
test target can't host. User flows: 17, none automated end to end (4 have
unit-tested logic); all 17 have manual checks.
QUALITY: ★★★ 20  |  ★★ 17 (manual)  |  GAPS: 2 code (no host), 0 without a check
```

**Regression rule.** Two existing behaviours are at risk:
- `appendedStart` without events: the approved contract (CEO block, "With
  no busy spans every existing `appendedStart` test passes unchanged";
  existing tests pass `avoiding: []`) is carried forward.
- `DayTimeline.areas(of:width:)` moving to `TimelineStyle.contentWidth`
  (N3): the contract is the same result for every width and gutter, because
  the expression moves verbatim. It has no host, so the "Today, events",
  "Planned, accessibility3" and new "Tomorrow, events, planned" previews are
  compared before and after Step 3, and the iPhone 17e check covers block
  titles beside the lane. Auto-decided (mechanical, P1: cover how, not
  whether).

**Tests added by this review:** a task longer than the bounds with busy
spans (18:00); storing a cached day again keeps the other; same-start ties
in the announcement; the announcement in `de_DE`; `couldntAdd`'s text;
`refetchAll` asks only for cached days. Value cards are in the test plan
artifact. **Rejected:** `DayEvents.empty.busy` is empty (computed from an
empty list, so no regression could make it fail); the test-only `days`
property (tests go through `events(on:)`).

**Tests made obsolete:** none.

Test plan artifact:
`~/.gstack/projects/LucaAlv-daily-planner/luca-claude-plan-calendar-events-ecf9c7-eng-review-test-plan-20261114-012221.md`.

Findings:
- [INFORMATIONAL] (confidence: 8/10) Manual verification — N13: the time
  zone change E2 introduces, and R1's first switch on iOS, have no check.
- [INFORMATIONAL] (confidence: 7/10) `DailyPlanner/Views/PlanDayView.swift:89-92`
  ("`place(drop.todo, …)`" then "`pendingDrop = nil`" in `onConfirm`) — N2:
  an announcement posted there competes with the sheet's dismissal and the
  vanished backlog row's focus move.

Dispositions: N13 accepted: Mac time zone check, iOS simulator real-event
check (mechanical, P1). N2 accepted with N1: high priority, posted from
`onDismiss` after the prompt (mechanical, P1).

#### Section 4: Performance

- [INFORMATIONAL] (confidence: 6/10) E2 refetch — N5: each store change and
  Mac activation now fetches two days on the main thread (PR #22: 3.8–16.5
  ms each, Intel, debug), and one edit may post several notifications.
  Scale: two fetches per notification, notifications per edit unknown
  (reports say two). Medium confidence, verify this is actually an issue.
- [INFORMATIONAL] (confidence: 7/10) E2 — N6 (Section 1): at most one extra
  day refetched.
- No N+1 or unbounded work: the cache holds two days; `DayEvents` is built
  a few times per `body` from tens of events, as Today already does; the
  minute tick reads the cache only.
- The hot path is the first fetch of a day in `body`: budget R1 (about 16
  ms, measured on the Mac and now on the iOS simulator).

Dispositions: N5 accepted as a budget (two refetches within 16.7 ms, one
round per edit) with a measured trigger for a trailing debounce TODO
(mechanical, P3: no change without a measurement). N6 as above.

#### NOT in scope (eng)

- **Coalescing `EKEventStoreChanged`:** only if the E2 checks fail (TODO).
- **Refetching only days still read:** rejected (E2); it misses changes to a
  day on screen that didn't redraw.
- **Limiting event link schemes** to http, https and mailto: existing code
  from #38, outside this slice (TODO).
- **Removing `DayCapacity`'s `busy: []` default:** its two callers are
  adjacent in `capacity(nowMinute:)`, both changed in one hunk; the default
  keeps the existing tests and previews unchanged.
- **Moving the hint into `DayTimeline`:** `DayTimeline` is shared with the
  anytime batch's PR 2; one code line there is the limit.

#### What already exists (eng)

`DayCapacity`'s union and clipping, `DayEvents`' classification, `BlockDrag`'s
placement and bounds, `EventLane.areas`, the capped-gutter pattern of
`AnytimeStrip` and `AllDayEventsRow`, `BacklogView`'s high-priority
announcement, `TimelineHours.label`, the DEBUG fetch timing log, and the
`-seedEvents` stub are reused; the one-day `cached` tuple is rebuilt as
`CalendarEventCache`. The anytime batch's E15 announcement mechanism
(`pendingAnnouncement`, `onDismiss`) is shared by design, not copied: one
`PlanAnnouncement` helper builds the text for both.

#### Failure modes

| New path | Realistic failure | Test or handling | User sees |
| --- | --- | --- | --- |
| Cache miss in `body` | Slow first fetch | R1 budget, Mac and iOS checks | A hitch (visible) |
| Store change, activation | Bursts multiply refetches | E2 budget, Mac checks, debounce TODO | A hitch at worst (visible) |
| Time zone change | Stale start-of-day keys | Cleared; Mac check | Nothing wrong |
| Access not granted | Events read as empty | D8 note; Plan asks for access | The note (visible) |
| D7 placement | Lands on a meeting, or loops | Unit tests; each step strictly later | Announcement names it |
| Add announcement | Cut off by the sheet or focus | High priority, `onDismiss`; VoiceOver check | Full announcement |
| Add fails | Silent failure | "Couldn't add …", high priority | The failure (heard) |
| Anytime merge | Two announcements; Move to Timeline on meetings | R5 owners; `avoiding:` without default fails to compile; manual check | One announcement |
| C7 hint | Over hour labels at large sizes | Shared width, cap, both insets; iPhone 17e check | A readable hint |

Critical gaps (no test, no handling, silent): **0**.

#### Worktree parallelization

| Step | Modules touched | Depends on |
| --- | --- | --- |
| 1 Support | `Support/`, `DailyPlannerTests/` | — |
| 2a Store | `Services/` | 1 |
| 2b Facts check (owner, Mac) | `Services/` (DEBUG) | 2a |
| 3 Views | `Views/`, `Support/SampleEvents`, `DailyPlannerTests/` | 1, 2a |
| 4 Docs | `docs/` | 3 |

Lane A: 1 → 2a → 3 → 4 (one agent). Lane B: 2b, the owner on the Mac, in
parallel with 3, merging before shipping. Conflict flag: 2b and 3 don't
share files; 2b's two commits touch only `CalendarEventStore`'s DEBUG block.

#### Implementation Tasks

Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~1h / CC: ~10min)** — PlanDayView, PlanAnnouncement — Post one high-priority Add announcement, via `onDismiss` after the prompt
  - Surfaced by: Scope Challenge N1, Section 3 N2
  - Files: `DailyPlanner/Views/PlanDayView.swift`, `DailyPlanner/Support/PlanAnnouncement.swift`, `DailyPlannerTests/PlanAnnouncementTests.swift`
  - Verify: `-only-testing:DailyPlannerTests/PlanAnnouncementTests`; VoiceOver check on iPhone 18 Pro
- [ ] **T2 (P1, human: ~30min / CC: ~5min)** — shared note — Record the anytime merge owners (placement with `avoiding:`, Move to Timeline, announcement, hint)
  - Surfaced by: Scope Challenge N1
  - Files: the shared notes folder's note for the anytime session
  - Verify: the note lists the four places and their owners
- [ ] **T3 (P2, human: ~1h / CC: ~10min)** — C7 hint — Share `TimelineStyle.contentWidth`; cap and inset the hint on both sides
  - Surfaced by: Section 1 N3
  - Files: `DailyPlanner/Views/TimelineStyle.swift`, `DailyPlanner/Views/DayTimeline.swift`, `DailyPlanner/Views/PlanDayView.swift`
  - Verify: previews before and after; iPhone 17e at accessibility3
- [ ] **T4 (P2, human: ~15min / CC: ~2min)** — PlanDayView — Ask for calendar access on Plan's appear
  - Surfaced by: Section 1 N14
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: privacy reset, launch onto Plan
- [ ] **T5 (P2, human: ~30min / CC: ~5min)** — Support — Computed `busy`, `busyTimed` order for the named event, `locale:` on the announcement
  - Surfaced by: Section 2 N7, N8, N9
  - Files: `DailyPlanner/Support/CalendarEvent.swift`, `DailyPlanner/Support/PlanAnnouncement.swift`
  - Verify: `CalendarEventTests`, `PlanAnnouncementTests`
- [ ] **T6 (P2, human: ~30min / CC: ~5min)** — CalendarEventCache — Make `replaceIfCached` private, drop `days`, test through `events(on:)`
  - Surfaced by: Section 2 N11
  - Files: `DailyPlanner/Support/CalendarEventCache.swift`, `DailyPlannerTests/CalendarEventCacheTests.swift`
  - Verify: `-only-testing:DailyPlannerTests/CalendarEventCacheTests`
- [ ] **T7 (P2, human: ~15min / CC: ~2min)** — Steps — Split Step 2 into 2a and the owner's 2b
  - Surfaced by: Section 2 N12
  - Files: this plan (done in the review)
  - Verify: Step 3 doesn't wait on 2b
- [ ] **T8 (P2, human: ~1h / CC: ~10min)** — Manual checks — Named simulator, simulator log stream, time zone, iOS real events, refetch budget
  - Surfaced by: Scope Challenge N15, Section 3 N13, Section 4 N5
  - Files: this plan (done in the review)
  - Verify: run the Commands block on the iPhone 18 Pro by name
- [ ] **T9 (P3, human: ~2h / CC: ~15min)** — CalendarEventStore — Debounce `EKEventStoreChanged` only if the E2 checks fail
  - Surfaced by: Section 4 N5
  - Files: `DailyPlanner/Services/CalendarEventStore.swift`
  - Verify: one refetch round per Calendar.app edit in the log

#### TODOS.md updates (all phases)

Not written before your approval: they're Step 4's work (Docs). Collected
from every phase: R4's free-event style if UC2 is declined (and "Show As" in
the details); R2's per-calendar "counts as busy" option; a marker on blocks
over busy events (D4); event hit targets and keyboard focus (design);
scrolling to the task after Add on iPhone (design); coalescing store-change
bursts if E2's checks fail (eng); limiting event link schemes (eng). Each is
"if missed in daily use". Auto-decided A (add), P3. UC1 (capacity hours)
waits for the gate.

#### Unresolved decisions (this review)

None. The taste calls and User Challenges belong to the final gate.

#### Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=1 verdict=complete`; the one unverified number is PR #22's fetch timing, re-measured in Step 5), 0 unverified premises in the table
- Architecture Review: 4 issues found (N1, N3, N6, N14)
- Code Quality Review: 7 issues found (N4, N7, N8, N9, N10, N11, N12)
- Test Review: diagram produced, 2 gaps identified (N2, N13); 2 code paths without a host, both with manual checks
- Performance Review: 1 issue found (N5), N6 counted under Architecture
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 7 items proposed (written in Step 4)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: codex, unavailable (`MODEL_QUOTA_EXHAUSTED`); native eng subagent completed
- Parallelization: 2 lanes, 1 parallel (2b) / 4 sequential
- Lake Score: N/A (no answer scored for completeness; all auto-decided)

<!-- autoplan-accepted:eng -->
- R5 (anytime merge): the anytime batch's `appendedStart(after:minutes:hours:earliest:)` and `appendedStartIfFits` take `avoiding:` with no default and pass the day's busy spans; every placement without a drag steps over busy events, including anytime's "Move to Timeline" (part of the D7 taste call); "Add to … (Anytime)" and drops are unchanged; this slice owns when and where `EmptyPlanMessage` shows, anytime owns its words; the shared note for the anytime session records these owners.
- D7 announcement: one per add, text "<title> added to Tomorrow at 10:00" ("Today" on today), with ", overlapping <first busy event in `busyTimed` order>" and " and N more" on the fallback; "Couldn't add <title>. It's still in the backlog." when `editing.plan` returns false; both at high priority; with an estimate posted once the block exists, through the prompt stored in `pendingAnnouncement` and posted by the sheet's `onDismiss`; cancel and the midnight discard post nothing. Built by `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)` and `couldntAdd(title:)` in `Support/PlanAnnouncement.swift` (not `BlockDrag`); tests in `PlanAnnouncementTests`, in `de_DE`, including same-start ties (longer first, then lower id) and the failure text.
- C7 geometry: the hint centres in `DayTimeline`'s blocks column: inset on the leading side by the gutter and on the trailing side by the lane, both from `TimelineStyle.contentWidth(_:gutterWidth:)`, which `DayTimeline.areas(of:width:)` also calls (one code line, same result); the hint follows the timeline's `accessibility1` cap with the gutter read as `@ScaledMetric(relativeTo: .caption)`, like `AnytimeStrip`; regression check: the "Today, events", "Planned, accessibility3" and "Tomorrow, events, planned" previews before and after, and the iPhone 17e check.
- Plan asks for calendar access on appear (`.task { await calendarEvents?.requestAccessIfNeeded() }`); manual check after a privacy reset.
- E4: `isBusy`, `busyTimed` and `busy` are computed; `DayEvents`' init, `Equatable` and `empty` are unchanged.
- E1: `CalendarEventCache`'s public surface is `events(on:)`, `store`, `refetchAll`, `removeAll`; `replaceIfCached` is private; no `days`; tests check eviction through `events(on:)`, plus "storing a cached day again keeps the other" and "`refetchAll` asks only for cached days".
- E2: accepted cost: a day no view shows stays cached and refetched until replaced; budget: both refetches on an activation within 16.7 ms in the Mac's DEBUG log, and one refetch round per Calendar.app edit; if either fails, a trailing-debounce TODO.
- D7 test: a task longer than the bounds with busy spans gets the current result (6h task on 20:00–24:00 with busy 21:00–22:00 starts at 18:00).
- Steps: Step 2 splits into 2a (cache and store, agent) and 2b (the widened facts log committed, run by the owner on the Mac, result into D3, then a commit deleting it); 2b gates shipping, not Step 3.
- Manual verification: simulator commands name "iPhone 18 Pro" (with `simctl boot` first) instead of `booted`; the simulator log uses `xcrun simctl spawn "iPhone 18 Pro" log stream`; added checks: one announcement per add heard in full (and once after the anytime merge), Plan asks for access, the first switch on the iOS simulator with real events, the Mac refetch budget, and a Mac time zone change.
- Docs: TODOS also gets coalescing store-change bursts (if E2's checks fail) and limiting the event link to http, https and mailto.
- Superseded accepted bullets (build from the Decisions, Tests and Manual verification sections; these lines above are history): CEO "D3: … whole-day timed events count 0..<1440" → they don't count (D3, E4); CEO "Refines Tests: … `update` on an uncached day" → `replaceIfCached`, now private; CEO "Refines Tests (spec pass 3): … then whole-day spans" → `timed` order only; CEO "Docs: … VoiceOver 'free' follow-up" → "free" is in this slice (D9); CEO "Refines D2: … only `AllDayEventsRow` opens" → the iOS-only fallback needs the user's OK (R6); design "D8: … 'Calendar events not counted'" text → the DX text from `capacityNote`; design "smallest iOS 26 iPhone simulator" → iPhone 17e on iOS 27.2; DX "`BlockDrag.addedAnnouncement`" and "Added at 10:00" → `PlanAnnouncement` and "<title> added to Tomorrow at 10:00"; design "D7: … names the earliest-starting busy event" and DX "ties on start broken by id" → the first overlapping event in `busyTimed` order (start, longer first, id); design "C7: … (trailing inset of lane width plus gap via `EventLane.areas`)" → inset on both sides from `TimelineStyle.contentWidth` (C7 geometry above); DX "E6: … deleted in the same Step 2 commit" → Step 2b's second commit; DX "Steps and commands: one commit per step except D7's `startMinute` hunk" → also Step 2b's two commits; CEO "Refines Docs and R5 (spec pass 3): … `.anytime` never calls `appendedStart`" → "Add to … (Anytime)" doesn't, anytime's "Move to Timeline" does, with `avoiding:` (R5).
- Gate (2026-11-14, `rec`): uc1 b adds the TODO "capacity hours apart from the timeline's visible hours" (R8, Docs, Not in this slice); uc2 b adds D10: free timed events (`availability == .free`) on Today and Plan get half the busy fill (`TimelineStyle.eventFreeFill(in:)`, 0.05 light, 0.1 dark) and a dashed 1pt `.secondary` outline (`eventFreeStrokeWidth = 1`, `eventFreeDash = [4, 3]`) through `EventFill(isFree:)` (default false), with `DayTimeline`'s one call passing it; the all-day row is unchanged; SPEC's timeline line; manual checks on Plan, Today, dark mode and Increased Contrast; no unit test (a view branch).
- E2 (second pass): queued `EKEventStoreChanged` notifications collapse into one refetch round (`refetchScheduled` and one `DispatchQueue.main.async` hop, calendar list included); budget one round of two refetches within 33 ms on the Intel Mac debug build and one round per Calendar.app edit; an activation's P flip after 18:00 is counted apart (R1); remedies by failure, both TODOs: a trailing debounce for extra rounds, an off-main EventKit query for a slow round.
- E1 (second pass): an empty cached day is a hit (`[]`, not nil), with a test; the DEBUG stub goes through the cache (the `store == nil` branch moves into the one fetch function), with a `-seedEvents` fetch-count check.
- Steps (second pass): the Mac hitch, R1 and refetch-budget checks run on a build after Step 2b's deletion commit.
- C7 (second pass): `TimelineStyle.contentWidth`'s input is the width inside the timeline's leading inset; the overlay subtracts `leadingInset` and places the hint at `leadingInset + gutterWidth + gutterSpacing`; legacy Mac scroll bars (about 15pt) are absorbed by the hint's padding; the hint hides while `pendingDrop != nil` and returns on Cancel (taste at the second gate); hiding it during a live hover is a TODO after the anytime batch's PR 2.
- D7 (second pass): failures after the estimate prompt also go through `pendingAnnouncement`; `place` takes an explicit `viaPrompt`; `PlanAnnouncement.couldntAdd(title:stillInBacklog:)` says "Couldn't add <title>. It's still in the backlog." only when it is, else "Couldn't add <title>."; `PlanAnnouncement.overlap(start:minutes:busy:)` is its own function, which anytime's Move to Timeline appends after the merge (Today and Plan); with anytime's `EditResult`, `.saved` announces, `.unchanged` is the failure, `.unsaved` appends ", not saved yet", all built by `PlanAnnouncement`.
- Tests (second pass): exact fit after a step-over (block ending 1320, busy 1320..<1380, 60m → 1380); an empty day is a hit; `couldntAdd`'s two forms; `overlap` empty without an overlap. Manual: two-window "Couldn't add <title>."; hint hidden while the prompt waits.
- R2 says `.unknown` events also push Add to …; Files lists `Views/PlanStyle.swift`; the Goal lists four things.
- Superseded by the second pass: the first eng bullet "E2: … within 16.7 ms … trailing-debounce TODO" → 33 ms per round, coalescing built, two TODOs by failure; the first eng "D7 announcement: … 'Couldn't add <title>. It's still in the backlog.' when `editing.plan` returns false" → only when still in the backlog; the first eng "C7 geometry … both from `TimelineStyle.contentWidth`" → its input is the width inside the leading inset; the first eng "R5 … anytime's E15 says nothing" (R5 text) → it says "Couldn't add <title>", the short form; CEO "Docs: … including the deferred free-event style" and design "Docs: … the free-event style if UC2 is declined" → UC2 accepted, built as D10.
<!-- /autoplan-accepted:eng -->

### Eng phase, second invocation (after the gate)

<!-- autoplan-baseline-edits:eng {"sourceSha256":"917e475a48fd3d38ae586c55cc0fe16e68b8436a0e5cddab3fbd6d41e3091f8d","replacements":[{"oldText":"This slice does three things:\n","newText":"This slice does four things:\n"},{"oldText":"D2, D7, D8, D9 and D3's whole-day rule are taste calls for you to confirm.\n","newText":"D2, D7, D8, D9 and D3's whole-day rule were taste calls; you confirmed them\nat the gate on 2026-11-14. D10 is the User Challenge you accepted there.\n"},{"oldText":"  (a one-line code hunk). The hint follows the timeline's Dynamic Type cap,\n","newText":"  (a one-line code hunk). Its input is the width inside the timeline's\n  leading inset, which is what `DayTimeline` measures (its `GeometryReader`\n  sits inside `.padding(.leading, TimelineStyle.leadingInset)`). The overlay\n  sees the whole timeline, so it passes its width minus `leadingInset` and\n  places the hint at `leadingInset + gutterWidth + gutterSpacing`, as\n  `frame(span:slot:in:)` places blocks. On a Mac set to always show scroll\n  bars the overlay is also about 15pt wider than the scroll content; the\n  hint's own padding (16pt) absorbs that, so it still clears the lane.\n  *(Corrected by the eng review's second pass.)* The hint follows the timeline's Dynamic Type cap,\n"},{"oldText":"  so the copy stays as it is here. The Today tab keeps its current overlay.\n","newText":"  so the copy stays as it is here. The Today tab keeps its current overlay.\n  While a placement waits for its estimate (`pendingDrop != nil`), the hint\n  hides, since the waiting ghost sits in that column; Cancel brings it back.\n  A live drag's hover ghost can still pass under the hint, as it already\n  does on a day without events: `PlanDayView` can't see the timeline's\n  hover (the `dragged` ghost survives a cancelled drag), and a hover\n  callback from `DayTimeline` belongs after the anytime batch's PR 2 drop\n  rework (a TODO). *(Codex, eng review's second pass; a taste call at the\n  gate.)*\n"},{"oldText":"- **D2: Events on Plan open on tap, on both days.** *(Open question 1;\n  auto-decided yes by /autoplan as a taste call, for you to confirm at its\n  final gate.)*\n","newText":"- **D2: Events on Plan open on tap, on both days.** *(Auto-decided yes by\n  /autoplan as a taste call; confirmed at the gate, d1 a.)*\n"},{"oldText":"  review as a taste call, for you to confirm at its final gate.)* Add to Today\n","newText":"  review as a taste call; confirmed at the gate, d2 a and d3 a.)* Add to Today\n"},{"oldText":"    hears \"Couldn't add <title>. It's still in the backlog.\" Nothing changed,\n    so retrying is safe; the cause is already logged. *(Added by the /autoplan\n    DX review.)*\n","newText":"    hears \"Couldn't add <title>. It's still in the backlog.\" when the task is\n    still in `backlog` right after (a rolled-back save: retrying is safe, and\n    the cause is already logged), and just \"Couldn't add <title>.\" when it\n    isn't: `Todo.plan` also refuses a task planned or closed meanwhile, say\n    in another window while the estimate prompt was open, and then it's no\n    longer in the backlog. *(Added by the /autoplan DX review; the second\n    variant from Codex in the eng review's second pass.)* If the anytime\n    batch's `EditResult` (its E13) lands first,\n    `.saved` is success, `.unchanged` is the failure, and `.unsaved` adds its\n    \", not saved yet\"; `PlanAnnouncement` builds all three (R5). *(Eng\n    review, second pass.)*\n"},{"oldText":"    estimate prompt, it stores the text in `@State pendingAnnouncement:\n    String?` and the sheet's `onDismiss` posts and clears it, because a\n    dismissing sheet also cuts announcements off; the anytime batch's E15\n    plans the same mechanism. Cancel and the midnight discard leave it nil.\n    *(Eng review.)*\n","newText":"    estimate prompt, it stores the text, success or failure alike, in\n    `@State pendingAnnouncement: String?` and the sheet's `onDismiss` posts\n    and clears it, because a dismissing sheet also cuts announcements off;\n    the anytime batch's E15 plans the same mechanism. `place` gets an\n    explicit `viaPrompt: Bool` from its two callers (`schedule` passes\n    `false`, the prompt's `onConfirm` `true`) rather than inferring it from\n    `pendingDrop`, which `onConfirm` clears right after. Cancel and the\n    midnight discard leave it nil. *(Eng review; failures and `viaPrompt`\n    from its second pass.)*\n"},{"oldText":"    `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)` and\n    `PlanAnnouncement.couldntAdd(title:)`, not in `BlockDrag`: it's strings,\n","newText":"    `PlanAnnouncement.added(title:dayName:start:minutes:busy:locale:)`,\n    `PlanAnnouncement.overlap(start:minutes:busy:)` (the \", overlapping …\"\n    clause `added` ends with, empty when nothing overlaps) and\n    `PlanAnnouncement.couldntAdd(title:stillInBacklog:)`, not in `BlockDrag`: it's strings,\n"},{"oldText":"    batch's other announcement strings can join this enum when the branches\n    meet. *(Eng review; replaces `BlockDrag.addedAnnouncement(start:minutes:busy:)`.)*\n","newText":"    batch's other announcement strings (\", anytime\", \", not saved yet\") join\n    this enum when the branches meet, so one type owns every Add string and\n    the failure texts. Its \"Move to Timeline\" announcement (\"Moved to <start>\n    to <end>\") appends `overlap(…)` too, on Today and Plan, since D7's\n    fallback can land that move on a meeting as well. *(Codex, eng review's\n    second pass.)* *(Eng review; replaces\n    `BlockDrag.addedAnnouncement(start:minutes:busy:)`.)*\n"},{"oldText":"  review; `replaceIfCached` private and `days` dropped by the eng review.)*\n","newText":"  review; `replaceIfCached` private and `days` dropped by the eng review.)*\n  An empty day is a hit: `events(on:)` returns `[]`, not nil, for a cached\n  day with no events, so a weekend doesn't fetch on every minute's redraw.\n  - The DEBUG stub (`-seedEvents`, previews) goes through the same cache:\n    the store's `events(on:)` checks the cache first, and only its fetch\n    differs (EventKit, or the stub's fixed events filtered by the calendar\n    selection). So the simulator checks under `-seedEvents` see the cache's\n    fetches in the log too, and the `store == nil` branch moves from\n    `events(on:)` into that one fetch function. *(Eng review, second\n    pass.)*\n"},{"oldText":"  | `EKEventStoreChanged`, foreground (`refresh()`) | Refetches each cached day (at most two). Bumps `revision` once if any changed |\n","newText":"  | `EKEventStoreChanged`, foreground (`refresh()`) | Refetches each cached day (at most two). Bumps `revision` once if any changed. Notifications already queued on main collapse into one refetch (below) |\n"},{"oldText":"    next change.\n","newText":"    next change.\n  - **One refetch per burst.** One edit in Calendar.app can post\n    `EKEventStoreChanged` more than once (reports describe one for the event\n    and one for its calendar), and an iCloud sync posts many. The handler\n    sets `refetchScheduled` and, if it wasn't set, refetches on the next\n    main-queue turn (`DispatchQueue.main.async`), clearing the flag; the\n    calendar list reload goes with it. Notifications already queued\n    collapse into that one round, with no delay anyone sees. A trailing\n    debounce (a second or two) would also merge notifications spread over\n    time, at the cost of delaying every update: a TODO, only if the check\n    below still logs more than one round per edit. *(Eng review, second\n    pass.)*\n"},{"oldText":"    two days, so up to twice today's work, on the main thread. Budget: both\n    refetches together within one frame at 60 Hz (16.7 ms), read from the\n    DEBUG fetch log on the Intel Mac's debug build (the Mac checks). One\n    edit in Calendar.app can post `EKEventStoreChanged` more than once\n    (reports describe one for the event and one for its calendar), so the\n    check also counts refetch rounds per edit. If the refetches are over\n    budget, an edit logs more than one round, or sync bursts show as\n    hitches, coalesce the notifications with a short trailing debounce, the\n    usual remedy (a TODO, not built now: it delays every update and has no\n    host to test it).\n","newText":"    two days on the main thread. PR #22 measured one fetch at 3.8–16.5 ms\n    (Intel Mac, debug build), so one round is up to about 33 ms. Budget: a\n    round of two refetches within two frames at 60 Hz (33 ms) in the DEBUG\n    fetch log on that Mac, and one round per Calendar.app edit. After 18:00\n    an activation can also flip P to tomorrow and miss the cache: that\n    fetch is R1's first-fetch case, logged with the day it names, and\n    counted apart. Two remedies, by failure: more than one round per edit\n    means the trailing debounce above; one round over 33 ms means running\n    the EventKit query off the main actor and publishing on main (compare,\n    then bump `revision` only on a change). Both are TODOs, built only if\n    the check fails. *(Budget and remedies corrected by the eng review's\n    second pass: the first one-frame budget could fail on one round, and a\n    debounce doesn't make a round cheaper.)*\n"},{"oldText":"place(todo, start) ── editing.plan ──┬─ true  ─► PlanAnnouncement.added(…) ─┬─ estimate known: post now, high priority\n                                     │                                     └─ via the prompt: pendingAnnouncement → sheet onDismiss posts\n                                     └─ false ─► PlanAnnouncement.couldntAdd(title), high priority\n","newText":"place(todo, start, viaPrompt) ── editing.plan ──┬─ true  ─► PlanAnnouncement.added(…)  (ends with overlap(…))\n                                                └─ false ─► PlanAnnouncement.couldntAdd(title, stillInBacklog: backlog contains it)\n   either text, high priority ──┬─ viaPrompt false: post now\n                                └─ viaPrompt true: pendingAnnouncement → the sheet's onDismiss posts and clears it\n"},{"oldText":"| `Support/PlanAnnouncement.swift` | New: `added(title:dayName:start:minutes:busy:locale:)` and `couldntAdd(title:)` (D7, eng review) |\n","newText":"| `Support/PlanAnnouncement.swift` | New: `added(title:dayName:start:minutes:busy:locale:)`, `overlap(start:minutes:busy:)` and `couldntAdd(title:stillInBacklog:)` (D7, eng review) |\n"},{"oldText":"| `Views/CapacityBar.swift` | An optional note for \"calendar events not counted\" (D8) |\n","newText":"| `Views/CapacityBar.swift` | An optional note for \"calendar events not counted\" (D8) |\n| `Views/PlanStyle.swift` | The note's font and colour (D8) |\n"},{"oldText":"     and nothing ships before the second commit.\n","newText":"     and nothing ships before the second commit. The Mac's hitch, R1 and\n     refetch-budget checks run on a build after that second commit: the\n     facts log reruns a 60-day query on every fetch until it finds a match,\n     which the logged fetch time leaves out but a hitch includes. *(Eng\n     review, second pass.)*\n"},{"oldText":"  - `removeAll` empties it: every day's `events(on:)` is nil.\n","newText":"  - `removeAll` empties it: every day's `events(on:)` is nil.\n  - An empty day is a hit: store `[]` for A, and `events(on: A)` is `[]`,\n    not nil. *(Eng review, second pass.)*\n"},{"oldText":"    short for it is skipped.\n","newText":"    short for it is skipped.\n  - An exact fit at the end after stepping over: bounds 360..<1440, a block\n    ending at 1320, a busy span 1320..<1380, a 60m task starts at 1380\n    (`candidate + length == upper` returns the candidate, not the fallback).\n    *(Eng review, second pass.)*\n"},{"oldText":"  backlog.\" *(Moved out of `BlockDragTests` by the eng review.)*\n","newText":"  backlog.\" when still in the backlog and \"Couldn't add Read chapter 4.\"\n  when not; `overlap` is empty with no overlap. *(Moved out of\n  `BlockDragTests` by the eng review.)*\n"},{"oldText":"- Switching to Today and back shows each day's events.\n","newText":"- Switching to Today and back shows each day's events. With the\n  `xcrun simctl spawn … log stream` command open, the first switch to\n  Tomorrow logs one fetch naming tomorrow and later switches log none: the\n  stub goes through the cache (E1). *(Eng review, second pass.)*\n"},{"oldText":"  most three lines (C7).\n","newText":"  most three lines (C7). With the estimate prompt open for a task without\n  an estimate (iPad, where the ghost stays visible), the hint is hidden;\n  Cancel brings it back.\n"},{"oldText":"  the backlog. Each is heard in full: once for a task with an estimate (the\n","newText":"  the backlog. Planning the same task in a second window (Mac) while the\n  first window's estimate prompt is open, then confirming, announces just\n  \"Couldn't add <title>.\" Each is heard in full: once for a task with an estimate (the\n"},{"oldText":"**Mac with real calendars** (the `-seedEvents` stub never fetches, so the\ncache and fetch checks belong here):\n","newText":"**Mac with real calendars** (the cache's timings and EventKit's change\nnotifications only show here; build after Step 2b's deletion commit, so the\nfacts log's extra query doesn't skew the times):\n"},{"oldText":"  refetches, once per cached day.\n","newText":"  refetches, once per cached day. The same holds on a day with no events\n  (Plan Today on an empty day over a few minutes: no fetch per minute).\n"},{"oldText":"- An activation (switch to another app and back) logs two refetches, one per\n  cached day, together within the 16.7 ms budget (E2). One edit in\n  Calendar.app logs one round of two refetches. If either fails, record the\n  times and counts and add the coalescing TODO. *(Eng review.)*\n","newText":"- An activation (switch to another app and back) logs one round of two\n  refetches, one per cached day, within the 33 ms budget (E2). One edit in\n  Calendar.app logs one round. An activation after 18:00 that flips Plan to\n  tomorrow logs that day's first fetch separately (R1). If a check fails,\n  record the times and counts and add the matching TODO from E2. *(Eng\n  review.)*\n"},{"oldText":"  free time. The remedy now is turning it off in Settings, which also hides\n","newText":"  free time, and Add to … steps over its events too (D7). The remedy now is turning it off in Settings, which also hides\n"},{"oldText":"  its branch, at 6b9ff6d.)* Four more places meet, each with one owner:\n","newText":"  its branch at 6b9ff6d, and checked again at f2e433c in its second pass.)*\n  Four more places meet, each with one owner:\n"},{"oldText":"    `onDismiss` after the prompt. On a failed add, this slice says \"Couldn't\n    add …\" (DX review), where anytime's E15 says nothing; the failure line\n    stays.\n","newText":"    `onDismiss` after the prompt, failures included. At f2e433c anytime's E15\n    also announces a failed add, as \"Couldn't add <title>\"; the merged\n    branches use `couldntAdd(title:stillInBacklog:)`, whose short form is\n    exactly that text and whose long form adds \"It's still in the backlog.\"\n    when it is. The block id `plan` returns feeds anytime's landing (its\n    D13); D7's announcement doesn't touch it. Anytime's E13 changes\n    `BlockEditing.plan` to return `EditResult` (`.unchanged`, `.saved`,\n    `.unsaved`) with the new block's id: whoever merges second maps D7's\n    `true`/`false` onto it (`.saved` announces, `.unchanged` is the failure,\n    `.unsaved` appends anytime's \", not saved yet\"), and `PlanAnnouncement`\n    owns all of those strings.\n"},{"oldText":"*(Added by the /autoplan eng review, written in Step 4 like the rest:)* two\nmore TODOs, also \"if seen\". Coalesce `EKEventStoreChanged` bursts with a\n","newText":"*(Added by the /autoplan eng review, written in Step 4 like the rest:)*\nthree more TODOs, also \"if seen\". Coalesce `EKEventStoreChanged` bursts with a\n"},{"oldText":"hitches.\n","newText":"hitches.\nHide the empty-plan hint while a drag hovers the timeline, once\n`DayTimeline` reports its hover (after the anytime batch's PR 2 drop\nrework).\n"}]} -->

Methodology loaded: `plan-eng-review` (SKILL.md + sections/review-sections.md),
2,109 lines, ranges 1–600, 601–1200, 1201–1800, 1801–2109 (EOF), the same
bytes as the first invocation (SHA-256 `f69136f1…`). Skipped per /autoplan,
as before: preamble, the skill's own questions, its outside-voice block, the
report file, review log and dashboard.

**Why it ran.** At the gate (2026-11-14) you answered `rec`. uc1 b and uc2
b change the plan, so /autoplan applies them and re-runs Eng before asking
for approval again (B2). Applied before this snapshot:
- uc1 b: capacity hours apart from visible hours become a TODO for a later
  slice (R8, Docs, "Not in this slice").
- uc2 b: D10, free timed events drawn with half the fill and a dashed 1pt
  outline on Today and Plan (`EventFill(isFree:)`, three `TimelineStyle`
  tokens, one more `DayTimeline` code line).
- The gate's answers recorded under "Answered questions"; Open questions
  cleared; status line updated.

**Target:** the Implementation plan as amended, snapshot `eng 112e3cd2…5c94`.
Evidence read again where the amendments or findings touch it:
`EventView`'s `EventFill` (`EventView.swift:7-27`, `:178`), `TimelineStyle`'s
event tokens (`TimelineStyle.swift:78-95`), `DayTimeline`'s width reading
(`DayTimeline.swift:390-392`, `:505`) and `EventFill` call (`:407`),
`CalendarEventStore`'s stub branch and facts log (`:135-147`, `:325-341`),
and the anytime plan at f2e433c (E13, E15).

#### Step 0: Scope Challenge

- **What exists for D10:** `EventFill` already draws every timed and all-day
  event (`EventView.swift:7`); `TimelineStyle.eventFill(in:)` is the busy
  fill (`TimelineStyle.swift:87`). D10 is one parameter, three tokens and a
  call-site argument; nothing new is needed.
- **Minimum change:** uc1 b adds only a TODO. D10 is the smallest form the
  design voices proposed.
- **Complexity:** 22 changed files now (`Views/PlanStyle.swift` added to the
  table, D10 adds no file), 2 new types. The gate trips again; /autoplan
  never reduces scope (P2); structure question auto-decided: **Original
  arrangement**, for the first invocation's reasons. Result: **scope
  accepted as-is**.
- **Search:** no new pattern. The zero-delay coalesce below is the standard
  "collapse queued notifications into one main-queue hop" [Layer 1].
- **Distribution:** none.

Scope Challenge findings:
- [INFORMATIONAL] (confidence: 9/10) R5, anytime plan at f2e433c
  (anytime-blocks.md:520 "`enum EditResult { case unchanged, saved, unsaved
  }`"; :558-559 "A failed "Add to …" … announces "Couldn't add <title>"") —
  S1: R5 was written against 6b9ff6d. At f2e433c anytime's `plan` returns
  `EditResult`, its failure text differs from this slice's, and it adds ",
  not saved yet". Reviewer: eng subagent; verified.

Disposition: S1 accepted (mechanical, P4): R5 names the mapping (`.saved`
announces, `.unchanged` is the failure, `.unsaved` appends ", not saved
yet"), one failure text (this slice's), `PlanAnnouncement` owns every Add
string; the shared note asks the anytime plan to record `avoiding:` and the
failure text itself.

**Premise table (new claims).**

| # | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| 1 | `EventFill` draws timed and all-day events, one call each | `DailyPlanner/Views/DayTimeline.swift:407`, `DailyPlanner/Views/EventView.swift:178` | true |
| 2 | The busy fill is `.secondary` at 0.1 light, 0.2 dark | `DailyPlanner/Views/TimelineStyle.swift:87-89` | true |
| 3 | `DayTimeline` measures its width inside the leading inset | `DailyPlanner/Views/DayTimeline.swift:390-392`, `:505` | true (finding E2-5) |
| 4 | The facts log reruns a 60-day query on every fetch until a match | `DailyPlanner/Services/CalendarEventStore.swift:325-335` | true (finding E2-3) |
| 5 | The stub returns fixed events before any cache | `DailyPlanner/Services/CalendarEventStore.swift:135-141` | true (finding E2-8) |
| 6 | An empty cached day is a hit today | `DailyPlanner/Services/CalendarEventStore.swift:143` | true (kept by a new test) |
| 7 | Anytime's `plan` returns `EditResult` and announces "Couldn't add <title>" | anytime-blocks.md:516-563 at f2e433c | true (S1) |
| 8 | Two refetches can take up to about 33 ms | PR #22 body, line 55 (3.8–16.5 ms per fetch) | true, cited |

unverified=0.

```
REALITY: premise-table pass 8 new claims, unverified=0 DailyPlanner/Views/DayTimeline.swift:390
REALITY: already-done pass origin/main is still 9d97e15; nothing since touches the named files DailyPlanner/Services/CalendarEventStore.swift:63
REALITY: surface-check pass the Commands block is unchanged since the first invocation's check; DispatchQueue.main.async and StrokeStyle(dash:) are platform APIs DailyPlanner/Services/CalendarEventStore.swift:82
REALITY: binding-decisions pass the gate's answers (uc1 b, uc2 b, d1–d9 a, p1 b) are applied and none is undone docs/plans/plan-calendar-events.md:1101
REALITY: numbers pass 33 ms is two times the 16.5 ms per fetch from commit 93035a5 (PR #22) [measured: PR #22 body]; 1380 for the exact-fit test re-derived by hand against DailyPlanner/Support/BlockDrag.swift:73-130 [measured: hand derivation]
REALITY: deferred-asks pass no linked issue; uc1's capacity hours are a TODO you chose docs/plans/plan-calendar-events.md:57
REALITY: pr-count pass one PR for this slice docs/plans/plan-calendar-events.md:622
```

#### Dual voices

**Codex eng voice** (completed, `OUTSIDE_STATUS: completed provider=codex`,
model gpt-6-astra; its quota had reset by this run). Verbatim:

```
CODEX SAYS (eng — architecture challenge):
════════════════════════════════════════════════════════════
1. **Medium — R5 misses the anytime branch’s changed success contract.** D7 assumes `editing.plan(...) -> Bool`, matching [BlockEditing.swift:37](/Users/luca/Projects/daily-planner/.claude/worktrees/plan-calendar-events-ecf9c7/DailyPlanner/Views/BlockEditing.swift:37). However, the parallel plan’s E13 changes it to return the created block’s ID with an `EditResult`; E15 already specifies failed-Add announcements, contrary to R5’s claim that it says nothing. Resolving this as merely duplicate announcement code risks losing landing feedback or announcing the wrong result.

   Recommendation: Specify the merged result handling and announcement ownership against the current anytime E13/E15 because success, failure, landing feedback and prompt dismissal now share a changed API.

2. **Medium — “Move to Timeline” inherits the overlap fallback without its warning.** R5 routes that action through D7’s append algorithm, but only Add receives the overlap-aware announcement. The anytime plan’s E15 announces only the moved time range. For example, at 16:00 with bounds ending at 17:00, no timed blocks, and a busy event covering 16:00–17:00, a 30-minute move falls back to 16:00. The anytime `IfFits` check accepts it because it is not before `earliest`. VoiceOver then announces an ordinary successful move despite the conflict.

   Recommendation: Extend overlap reporting to Move to Timeline on both Today and Plan, with a merged-branch test for this fallback, because passing `avoiding:` does not guarantee a conflict-free result.

3. **Medium — The failed-Add announcement can assert a false backlog state.** D7 says every `false` result means “It’s still in the backlog.” [Todo.plan’s guard](/Users/luca/Projects/daily-planner/.claude/worktrees/plan-calendar-events-ecf9c7/DailyPlanner/Models/Plan.swift:19) also refuses tasks already planned or closed elsewhere. Open an estimate prompt, plan the task in another window, then confirm: this call fails, but the task is already absent from the backlog. Existing tests explicitly cover duplicate planning and closed tasks.

   Recommendation: Use neutral failure wording or distinguish refusal from a rolled-back save and check current backlog membership because a rejected operation does not establish that retrying from the backlog is possible.

4. **Medium — C7’s “blocks column is empty whenever the hint shows” assumption is false during placement.** The proposed visibility condition checks committed blocks only. [DayTimeline.swift:449](/Users/luca/Projects/daily-planner/.claude/worktrees/plan-calendar-events-ecf9c7/DailyPlanner/Views/DayTimeline.swift:449) draws hover and estimate-prompt ghosts in that same column before any block is committed. On an event-filled empty day, dragging through the viewport centre therefore puts the newly visible hint over the placement preview. The existing event-lane guard currently suppresses that hint in this scenario.

   Recommendation: Suppress the hint while a timeline hover or pending placement is active, and verify drag exit and prompt cancellation restore it, because committed-block emptiness does not mean the column contains no placement UI. Use actual hover state rather than `dragged != nil`, which the code documents can survive cancellation.

VERDICT: FINDINGSVERDICT: clean
════════════════════════════════════════════════════════════
```

(The CLI's text ended "VERDICT: FINDINGSVERDICT: clean / FINDINGS: P2"; the
result checker read it as completed with findings.)

**Claude eng subagent** (completed; `INPUT: eng 112e3cd2…5c94` matched the
snapshot; it read the 1,142-line prompt in full). Verdict: sound, ship after
the medium items; the D7 algorithm, its test values, the two-day bound, the
observation pattern and the time-zone handling check out. Findings: Medium 3
(R5 stale against anytime at f2e433c; the refetch budget and its remedy;
the widened facts log skews the Mac perf checks); Low-medium 1 (an empty day
must be a cache hit); Low 7 (C7's width is measured inside the leading
inset; a failed add after the prompt isn't deferred; two D7 test gaps and
R2's wording; `-seedEvents` never touches the cache; store-change bursts
cost twice; `dayEvents` rebuilt per body; the any-scheme event link now
reachable from Plan); doc nits (PlanStyle missing from Files, "three
things", the deferred free-style bullet).

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Architecture sound?               yes*    yes*   CONFIRMED (*with the merge fixes)
  2. Test coverage sufficient?         partly  partly CONFIRMED: gaps added (empty day, exact fit, hint restore)
  3. Perf risks + budget/bench named?  no      —      single-voice (Claude): budget corrected
  4. Security threats covered?         yes     —      single-voice (Claude): link schemes stay a TODO
  5. Error paths handled?              partly  no     CONFIRMED: failure announcements fixed
  6. Deployment risk manageable?       yes*    partly CONFIRMED: merge contract with anytime at f2e433c
CONFIRMED = native + outside agree; primary cannot replace outside. DISAGREE → taste.
Missing/disabled voice = N/A, never CONFIRMED. Flag any single-voice critical finding.
```

Confirmed 4/6, 0 disagreements, 2 single-voice. No critical finding.
Codex 1 confirms the Claude reviewer's finding 1 (both voices).

**Cross-model dispositions (Codex):**
- X1 (= Claude 1, confirmed): accepted (R5 maps `EditResult`, names the
  block id's use for anytime's landing).
- X2: accepted (mechanical, P1): `PlanAnnouncement.overlap(…)` is a
  separate function; anytime's Move to Timeline appends it on Today and
  Plan after the merge; recorded in R5 and the shared note. The
  merged-branch test belongs to whoever merges second.
- X3: accepted (mechanical, P1): `couldntAdd(title:stillInBacklog:)`; the
  short form is anytime's text; a Mac two-window check added.
- X4: partly accepted, a **taste call** for the gate: the hint hides while a
  placement waits for its estimate (`pendingDrop`), Cancel restores it; a
  live hover ghost can still pass under it, as on days without events today,
  because `PlanDayView` can't see the timeline's hover and a hover callback
  belongs after the anytime batch's PR 2 drop rework (TODO). The
  alternative: add a hover callback to `DayTimeline` now.

#### Section 1: Architecture

The first invocation's dependency graph stands; D10 adds one edge:

```
DayEvents.Timed.event.availability ── == .free ──► DayTimeline ──► EventFill(isFree:) ──► TimelineStyle.eventFreeFill / eventFreeStrokeWidth / eventFreeDash
                                                     (all-day row: EventFill(color:) unchanged)
CalendarEventStore.events(on:) ─► cache hit? ─ no ─► fetchEvents(day) ─┬─ EventKit (store)
                                                                       └─ DEBUG stub: fixedEvents filtered by selection
EKEventStoreChanged ×N ─► refetchScheduled? ─ no ─► DispatchQueue.main.async { loadCalendars(); refetchAll } (one round)
```

- **Design twice:** no new module in this pass (D10 is a parameter on an
  existing view).
- **Red flags:** (2) information leakage: the "is free" test lives in two
  places, D9's label and D10's fill. Both read `availability == .free` on
  the same `CalendarEvent`, one enum case; a shared `Timed.isFree` would
  add a Support property for one comparison, so it stays inline
  (accepted, P5). (6) two ways to do one task: the stub's separate
  `events(on:)` path → one fetch function under the cache (E2-8). Others:
  none.

Findings:
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/DayTimeline.swift:390-392`
  ("GeometryReader { proxy in … areas(of: lane, width: proxy.size.width)")
  inside `:505` ("`.padding(.leading, TimelineStyle.leadingInset)`") —
  E2-5: C7's "same content width" was off by `leadingInset` (8pt) and, on a
  Mac with legacy scroll bars, about 15pt.
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Services/CalendarEventStore.swift:135-141`
  ("guard let store else { … return fixedEvents.filter …") — E2-8:
  `-seedEvents` and previews skip the cache, so no simulator check can see
  it.
- [INFORMATIONAL] (confidence: 7/10) `DailyPlanner/Services/CalendarEventStore.swift:82-89`
  ("addObserver(forName: .EKEventStoreChanged … self?.refetch()") — E2-9:
  each queued notification refetches two days now.

Dispositions (mechanical): E2-5 accepted (the input is the width inside the
inset; the overlay subtracts it and offsets the hint; the scroll-bar
tolerance is written down). E2-8 accepted (the stub's branch moves below the
cache; a `-seedEvents` fetch-count check added). E2-9 accepted (a
`refetchScheduled` flag and one main-queue hop; the trailing debounce stays
a TODO).

#### Section 2: Code quality

- [INFORMATIONAL] (confidence: 8/10) docs/plans/plan-calendar-events.md D7
  ("`place` builds the text only for an add (`minute == nil`…)") — E2-6:
  only success went through `pendingAnnouncement`; a failure after the
  prompt was posted while the sheet closed. And "via the prompt" was
  implied by `pendingDrop`, which `onConfirm` clears right after `place`.
- [INFORMATIONAL] (confidence: 9/10) Files table, Goal, superseded list —
  E2-12: `Views/PlanStyle.swift` (D8's note style) missing; "three things"
  over a list of four; the CEO block's "deferred free-event style" bullet
  not superseded.

Dispositions (mechanical): E2-6 accepted (both through
`pendingAnnouncement`; an explicit `viaPrompt` argument). E2-12 accepted
(row added, "four things", superseded in the eng block).

#### Section 3: Tests

The first invocation's diagram stands, with these changes:

```
[+] Support/CalendarEventCache.swift
  └── [★★★ PLANNED] empty day is a hit ([] not nil) [eng 2]
[+] Support/BlockDrag.swift appendedStart(avoiding:)
  └── [★★★ PLANNED] exact fit at the end after a step-over → 1380 [eng 2]
[+] Views/EventView.swift EventFill(isFree:) [NEW, D10]      [GAP] no host: previews ("Tomorrow, events",
                                                                    "Today, events", dark) + manual check
USER FLOWS
  ├── [★★ PLANNED] free Gym / "Lunch with Sam" look lighter and dashed; all-day row unchanged — manual [D10]
  ├── [★★ PLANNED] dashed outline visible in dark mode and Increased Contrast — manual [D10]
  ├── [★★ PLANNED] -seedEvents: one fetch on the first switch, none after — manual [eng 2]
  ├── [★★ PLANNED] failed add after the prompt heard in full — manual [eng 2]
  ├── [★★ PLANNED] empty day: no fetch per minute on the Mac — manual [eng 2]
  ├── [★★ PLANNED] hint hidden while the estimate prompt waits; Cancel restores it — manual [Codex X4]
  └── [★★ PLANNED] "Couldn't add <title>." after planning it in a second window — manual [Codex X3]

COVERAGE (planned): code paths 22/25 with ★★★ unit tests (1 existing, 21
planned); the 3 GAPs are the store's EventKit wiring, the views and
`EventFill(isFree:)`, which the test target can't host. User flows: 24,
all with manual checks.
```

- **D10 has no unit test:** a view branch on one enum case; the value bar's
  question 2 (what regression would a test catch that the previews don't?)
  has no answer without a host. Rejected with that reason.
- **Regression rule:** `EventFill`'s default (`isFree: false`) keeps every
  existing call drawing as now; the all-day row keeps the default. Checked
  by the existing previews, unchanged except where an event is free.
- Test plan artifact updated (D10 and the second pass's checks):
  `~/.gstack/projects/LucaAlv-daily-planner/luca-claude-plan-calendar-events-ecf9c7-eng-review-test-plan-20261114-012221.md`.

Findings:
- [INFORMATIONAL] (confidence: 9/10) Tests, `CalendarEventCacheTests` — E2-4:
  no test that an empty day is a hit.
- [INFORMATIONAL] (confidence: 8/10) Tests, `BlockDragTests` — E2-7: no exact
  fit at the end after a step-over; R2 didn't say `.unknown` events push
  Add.

Dispositions (mechanical): E2-4 and E2-7 accepted.

#### Section 4: Performance

- [INFORMATIONAL] (confidence: 8/10) E2 (first invocation's budget,
  "within one frame at 60 Hz (16.7 ms)") against PR #22's 3.8–16.5 ms per
  fetch — E2-2: one round of two refetches can exceed the budget on its
  own, and the named remedy (a debounce) cuts rounds, not a round's cost;
  an activation after 18:00 adds a first fetch for the flipped P.
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Services/CalendarEventStore.swift:325-335`
  — E2-3: the widened facts log's 60-day query runs inside fetches until it
  matches, so Mac hitch and budget checks taken before Step 2b's deletion
  measure it too.
- [INFORMATIONAL] (confidence: 5/10) `DailyPlanner/Views/PlanDayView.swift:162-164`
  (`dayEvents` is a computed property read by the all-day row, the bar, the
  timeline and the overlay) — E2-10: rebuilt about five times per body.
  Medium confidence, verify this is actually an issue: tens of events in
  practice.

Dispositions: E2-2 accepted (mechanical, P3: budget two frames, 33 ms, per
round; one round per edit; the P flip counted apart; remedies by failure).
E2-3 accepted (mechanical: Mac perf checks after 2b's deletion). E2-10
rejected (P5: computing it once means threading it through the anytime
batch's contested hunks for no measured cost; revisit with a profile).

#### Security

- E2-11 (Claude, Low): D2 makes `EventDetails`' any-scheme `Link` reachable
  from Plan as well as Today. Kept as the TODO, not built here (mechanical,
  P5): limiting schemes changes Today's existing behaviour too, and meeting
  links often use app schemes (`tel:`, `facetime:`, `msteams:`), so it
  deserves its own decision.

#### NOT in scope (second pass)

- **Computing `dayEvents` once per body:** no measured cost (E2-10).
- **A shared `Timed.isFree`:** one enum comparison in two views.
- **Limiting event link schemes:** a TODO (E2-11).
- **A trailing debounce, an off-main refetch:** TODOs behind E2's checks.

#### What already exists (second pass)

`EventFill` and `TimelineStyle`'s event tokens (D10 adds a parameter and
three tokens); the current store's empty-day hit (kept by a test); the
first invocation's list stands.

#### Failure modes (second pass)

| New path | Realistic failure | Test or handling | User sees |
| --- | --- | --- | --- |
| D10 style | Dashed outline invisible in dark mode | `.secondary` stroke; dark and Increased Contrast check | A visible outline |
| Coalesced refetch | A change lost between flag and hop | The flag clears before the refetch reads the store; any later notification schedules again | Current events |
| Stub through cache | Settings toggle not reflected under `-seedEvents` | `setShown` clears the cache, as for EventKit; "Turning Home off" check | Updated lane |
| Failed add after prompt | Announcement cut off | `pendingAnnouncement` for failures too | The failure, heard |

Critical gaps: **0**.

#### Implementation Tasks (second pass)

- [ ] **T10 (P2, human: ~1h / CC: ~10min)** — EventView, TimelineStyle, DayTimeline — Draw free timed events lighter with a dashed outline (D10)
  - Surfaced by: gate uc2 b
  - Files: `DailyPlanner/Views/EventView.swift`, `DailyPlanner/Views/TimelineStyle.swift`, `DailyPlanner/Views/DayTimeline.swift`
  - Verify: previews; dark mode and Increased Contrast check
- [ ] **T11 (P2, human: ~30min / CC: ~5min)** — CalendarEventStore — Coalesce queued store-change notifications; route the stub through the cache
  - Surfaced by: Section 1 E2-8, E2-9
  - Files: `DailyPlanner/Services/CalendarEventStore.swift`
  - Verify: `-seedEvents` fetch-count check; one round per Calendar.app edit
- [ ] **T12 (P2, human: ~30min / CC: ~5min)** — PlanDayView — Defer failure announcements after the prompt; explicit `viaPrompt`
  - Surfaced by: Section 2 E2-6
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: VoiceOver check of a failed add through the prompt
- [ ] **T13 (P2, human: ~15min / CC: ~3min)** — C7 hint — Subtract the leading inset and offset the hint like `frame(span:slot:in:)`
  - Surfaced by: Section 1 E2-5
  - Files: `DailyPlanner/Views/PlanDayView.swift`
  - Verify: hint left of the lane on iPhone 17e and the Mac
- [ ] **T14 (P2, human: ~15min / CC: ~3min)** — Tests — Empty day is a hit; exact fit after a step-over
  - Surfaced by: Section 3 E2-4, E2-7
  - Files: `DailyPlannerTests/CalendarEventCacheTests.swift`, `DailyPlannerTests/BlockDragTests.swift`
  - Verify: `-only-testing` runs of both suites
- [ ] **T15 (P3, human: ~1h / CC: ~10min)** — TODOS — Capacity hours apart from visible hours (uc1 b)
  - Surfaced by: gate uc1 b
  - Files: `docs/TODOS.md`
  - Verify: the TODO reads as in Docs

#### TODOS.md updates (all phases, second pass)

Step 4 writes them. Changed by the gate: R4's free-event style is no longer
a TODO (built, D10); capacity hours apart from visible hours is added
(uc1 b). The rest stand: "Show As" in event details, R2's per-calendar
option, a marker on blocks over busy events, event hit targets and keyboard
focus, scrolling after Add on iPhone, a trailing debounce or off-main
refetch if E2's checks fail, limiting event link schemes.

#### Completion summary (second pass)

- Step 0: Scope Challenge — scope accepted as-is (S1 = Claude 1 = Codex X1; Codex X2 on the merge contract)
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=1 verdict=complete`; the one unverified number is PR #22's fetch time, re-measured in Step 5), 0 unverified premises in the table
- Architecture Review: 4 issues found (E2-5, E2-8, E2-9; Codex X4)
- Code Quality Review: 2 issues found (E2-6, E2-12); Codex X3 counted here too (3)
- Test Review: diagram produced, 2 gaps identified (E2-4, E2-7); 3 code paths without a host, all with manual checks
- Performance Review: 3 issues found (E2-2, E2-3, E2-10; one rejected)
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 9 items (written in Step 4)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: codex, completed (4 findings); native eng subagent completed (11 findings and doc nits)
- Parallelization: 2 lanes, as in the first invocation
- Lake Score: N/A

<!-- AUTONOMOUS DECISION LOG -->
## Decision Audit Trail

| # | Phase | Decision | Classification | Principle | Rationale | Rejected |
|---|-------|----------|----------------|-----------|-----------|----------|
| 1 | Intake | Skip /office-hours | Mechanical | P6 | Plan doc already states problem, alternatives and the user's D3 answer | Run /office-hours |
| 2 | CEO 0E | Mode SELECTIVE EXPANSION | Mechanical | override | Added capability on shipped code | HOLD, EXPANSION, REDUCTION |
| 3 | CEO 0D | D2: events on Plan open on tap | Taste | P1 | Same event, same behaviour on both tabs; two arguments | Leave untappable |
| 4 | CEO 0G | C1: Add to … steps over busy events | Taste | P2 | In blast radius, under a day; protects the VoiceOver path | Keep append after last block |
| 5 | CEO 0G | C2: busy share in the bar | Mechanical | P5 | D5 keeps the label simple; events drawn below | Add "(3h events)" |
| 6 | CEO 0G | C3+C4: free events look/read different | Mechanical | P3 | Outside blast radius (EventView, Today) | Build now |
| 7 | CEO 0G | C5: drop ghost tint | Mechanical | P5 | Deliberate drops; DayTimeline shared with other batches | Build now |
| 8 | CEO 0G | C6: evening reminder summary | Mechanical | P3 | Owned by the evening-reminder batch | Build here |
| 9 | CEO 0H | Spec review fixes, passes 1–3 (53 issues) | Mechanical | P1 | Each fix tightens accepted scope or corrects a false claim; none changes a user decision | Leave issues open |
| 10 | CEO 0H | Approve CEO plan and working plan | Mechanical | P6 | Both reflect the ledger; pass 3 fixes verified 17 of 17 | Revise again (cap reached) |
| 11 | CEO voices | V1: fix D4's conflict claim; overlap marker to TODOS | Mechanical | P5 | Both voices: the claim is false | Keep wording |
| 12 | CEO voices | V2: capacity hours vs visible hours | User Challenge | — | Both voices want the baseline changed; the SPEC's model is the user's; asked at the gate. Mitigation now: 09–18 test and check, R8 | Change the model in this slice |
| 13 | CEO voices | V3: whole-day timed events follow the lane | Taste | P5 | Rule matches what's drawn; protects multi-day markers; drops a branch | Count middle days in full |
| 14 | CEO voices | V4: one-off widened facts log before E6 | Mechanical | P1 | Evidence for timed `.unknown` before deleting the only tool | Delete without checking |
| 15 | CEO voices | V5: accuracy-factor facts and next step | Mechanical | P3 | #27 merged 2026-11-12; the count can run now | Keep "two weeks with this bar" |
| 16 | CEO voices | V6: D7 hunk as its own commit | Mechanical | P3 | Rebases onto the anytime batch's `.append` | One commit |
| 17 | CEO voices | V7: D7 announces overlaps; stays "append" | Taste | P1 | Fallback must not be silent for VoiceOver; earlier-gap search reorders adds | Silent fallback / slot search |
| 18 | CEO voices | V8: D8 note when access isn't granted | Taste | P1 | Zero silent failures: an empty calendar and no access look alike otherwise | No note |
| 19 | CEO voices | V9: D9 spoken "free" | Taste | P1 | Free now changes behaviour; one string per label | Defer with C3 |
| 20 | CEO voices | V10: user override of what counts | Mechanical | P3 | Keep lean; R2 TODO "if missed"; voices disagree | Build now |
| 21 | CEO voices | V11: personal outcome trial | Mechanical | P5 | Personal app; "if missed in daily use" is the check | Add a trial |
| 22 | CEO S8 | Day named in the DEBUG fetch log | Mechanical | P2 | One line, makes E3's check readable | Leave as is |
| 23 | Design 0D | Review all seven passes | Mechanical | P1 | Full coverage | Narrow focus |
| 24 | Design 0.5 | Skip mockups | Mechanical | P5 | Previews show the real components; images can't, and cost money | Generate variants |
| 25 | Design P1 | C7: keep the hint, in the blocks column | Mechanical | P5 | Both voices; the only instruction otherwise vanishes on most days | Hide behind events |
| 26 | Design P2 | D8: "Calendar events not counted", footnote line, all non-granted states | Taste | P5 | Shorter, no dash, Settings already offers the action | Codex's longer copy + button |
| 27 | Design P6 | D9: "free" on timed events only | Mechanical | P5 | All-day events behave the same whatever their Show As | Label all-day too |
| 28 | Design P3 | Announce every Add | Taste | P1 | D7 can move a task far; VoiceOver needs to hear where | Fallback only |
| 29 | Design P6 | R6 fallback needs the user's OK | Taste | P1 | Codex: silent asymmetry breaks the open-event contract | Ship fallback silently |
| 30 | Design P6 | Access copy names Plan | Mechanical | P2 | D8 sends users to that state; two strings | Leave "Today" |
| 31 | Design P1-6 | Free-event visual style now | User Challenge | — | Both design voices add scope the plan deferred; the gate asks | Defer (R4) |
| 32 | Design P3 | Visible toast + Undo, overlap marker now | Mechanical | P3 | New UI pattern; block is visible in the timeline; TODO | Build now |
| 33 | Design P7 | Per-calendar "counts" control now | Mechanical | P3 | Voices disagree across phases; R2 TODO | Build now |
| 34 | Design P2 | Count middle days of multi-day timed events | Taste | P5 | Keep the CEO lane rule; Codex dissent shown at the gate | Count them |
| 35 | Design P2 | Reword the bar to "of capacity" | Taste | P5 | D5 stands; belongs with UC1 | Reword now |
| 36 | Design P6 | 44pt event targets, keyboard focus | Mechanical | P3 | Applies to Today too; TODO | Build now |
| 37 | Design P6 | Accessibility3 preview and constrained checks | Mechanical | P1 | Lane costs 30% width; verify readability | No check |
| 38 | Design P2 | "No calendars selected" note | Mechanical | P5 | Deliberate Settings choice, footer explains | Add a second note |
| 39 | DX 0A | Persona: AI coding agent implementing step by step | Mechanical | P6 | Repo PRs come from Claude Code sessions | Owner only |
| 40 | DX 0C | Benchmark against this repo's plans; no web search | Mechanical | P5 | No external peers for an internal plan | Search generic peers |
| 41 | DX 0C | TTHW target: tests ~5 min, simulator ~5–7 min | Mechanical | P5 | iOS build sets the floor | Champion (<2 min) |
| 42 | DX P3 | Announce only on success; announce failures | Mechanical | P1 | CAP4: failure must not read as success | Announce every attempt |
| 43 | DX P3 | D8 note names its fix and cause | Taste | P1 | CAP6; design chose a shorter note | Keep "Calendar events not counted" |
| 44 | DX P2 | busyTimed / Timed.isBusy | Mechanical | P5 | One rule, D7 can name events | Re-derive in the view |
| 45 | DX P2 | No default for `avoiding:` | Mechanical | P1 | A missed rebase fails to compile | Default `[]` |
| 46 | DX P6 | Helpers in Support with hostless tests (announcement, capacityNote, refetchAll) | Mechanical | P1 | Views have no host | Logic in views |
| 47 | DX P1 | Commands block, real simulator names | Mechanical | P1 | iPhone 17 Pro / iOS 26 don't exist here | Leave prose |
| 48 | DX P4 | Source-of-truth rule and glossary at acceptance | Mechanical | P5 | Contradictory accumulated bullets | Rewrite accepted blocks (immutable) |
| 49 | DX P4 | E6 marked human, procedure, deleted in Step 2 | Mechanical | P1 | Agents stall on hidden human steps | Leave implicit |
| 50 | DX NIS | Settings line "All-day events never count" | Taste | P5 | Footer stays short; SPEC states it | Add the line |
| 51 | Eng 0 | Structure: original arrangement (cache and announcement as Support types) | Mechanical | P5 | Hostless tests; keeps strings out of BlockDrag | Fold into store and BlockDrag |
| 52 | Eng 0 | N1: anytime merge owners (placement, announcement, hint) | Mechanical | P4 | One announcement and one append rule per action; read from the anytime plan | Leave to whoever merges second |
| 53 | Eng 0 | Move to Timeline steps over busy events after the merge | Taste | P1 | Same no-drag path as Add; folded into D7 | Let anytime decide |
| 54 | Eng 0 | N15: name the simulator, not `booted` | Mechanical | P1 | `booted` hit an iPhone 17 with three booted | Keep `booted` |
| 55 | Eng voices | Codex unavailable, subagent-only | Mechanical | P6 | MODEL_QUOTA_EXHAUSTED on re-probe | Wait for reset |
| 56 | Eng S1 | N3: shared `contentWidth`, hint capped and inset both sides | Mechanical | P5 | One geometry; repo's capped-gutter pattern | Trailing inset only / copy the formula |
| 57 | Eng S1 | N14: Plan asks for calendar access | Mechanical | P1 | Plan now counts events | Note only |
| 58 | Eng S1 | N6: unread day stays cached (accepted cost) | Mechanical | P5 | Dropping it misses changes to a day on screen | Lazy refetch |
| 59 | Eng S2 | N4: list superseded accepted bullets in the eng block | Mechanical | P5 | Accepted blocks are immutable | Rewrite earlier blocks |
| 60 | Eng S2 | N7–N11: locale param, computed busy, busyTimed order, PlanAnnouncement file, narrower cache API | Mechanical | P5 | Explicit, testable, fewer conflicts | Keep as planned |
| 61 | Eng S2 | N12: split Step 2 (2a agent, 2b owner) | Mechanical | P6 | Agent shouldn't stall on a human step | One step |
| 62 | Eng S3 | N2: high priority, post from onDismiss | Mechanical | P1 | Sheet and focus move cut announcements | Default priority in onConfirm |
| 63 | Eng S3 | N13: time zone and iOS real-event checks; added tests | Mechanical | P1 | New behaviour needs a check | Skip |
| 64 | Eng S4 | N5: refetch budget, debounce only if measured over | Mechanical | P3 | No change without a measurement | Debounce now |
| 65 | Eng TODOS | Seven TODOs written in Step 4 | Mechanical | P3 | All "if missed in daily use"; written after approval | Write now |
| 66 | Gate | uc1 b: capacity hours apart from visible hours, a TODO | User answer | — | `rec` | Keep the SPEC model only |
| 67 | Gate | uc2 b: free timed events look different (D10) | User answer | — | `rec` | Keep it a TODO |
| 68 | Gate | d1–d9 a, p1 b | User answer | — | `rec` | — |
| 69 | Eng2 0 | S1/X1: R5 against anytime f2e433c (EditResult mapping, one owner of Add strings) | Mechanical | P4 | Both voices; anytime's contract changed | Leave to the merge |
| 70 | Eng2 X2 | Move to Timeline appends the overlap clause | Mechanical | P1 | D7's fallback can land a move on a meeting | Silent overlap |
| 71 | Eng2 X3 | couldntAdd(title:stillInBacklog:) | Mechanical | P1 | Todo.plan also refuses tasks planned elsewhere | One text |
| 72 | Eng2 X4 | Hint hides while the estimate prompt waits; hover a TODO | Taste | P3 | PlanDayView can't see hover; DayTimeline's drop input is contested | Hover callback now |
| 73 | Eng2 S4 | Refetch budget 33 ms per round, remedies by failure | Mechanical | P3 | One round could fail 16.7 ms; a debounce doesn't make a round cheaper | Keep 16.7 ms |
| 74 | Eng2 S4 | Mac perf checks after Step 2b's deletion | Mechanical | P1 | The facts log's query skews hitches | Measure any time |
| 75 | Eng2 S3 | Empty-day hit and exact-fit tests; R2 wording | Mechanical | P1 | Cheap regressions to catch | Skip |
| 76 | Eng2 S1 | C7 width inside the leading inset | Mechanical | P5 | Match DayTimeline's measurement | Approximate |
| 77 | Eng2 S2 | Failures through pendingAnnouncement; explicit viaPrompt | Mechanical | P5 | Same cut-off as success; no inference from pendingDrop | Post failures at once |
| 78 | Eng2 S1 | Stub goes through the cache | Mechanical | P1 | One path; simulator can check the cache | Keep two paths |
| 79 | Eng2 S1 | Zero-delay coalesce of store changes | Mechanical | P2 | Two fetches per notification now | TODO only |
| 80 | Eng2 S4 | dayEvents computed once per body | Mechanical | P5 | Rejected: no measured cost; contested hunks | Compute once |
| 81 | Eng2 Sec | Event link schemes stay a TODO | Mechanical | P5 | Changes Today too; app-scheme meeting links | Allowlist now |
| 82 | Eng2 S2 | Doc nits: PlanStyle row, four things, superseded bullets | Mechanical | P5 | Accuracy | Leave |
| 83 | Eng2 S3 | No unit test for D10 | Mechanical | P5 | View branch, no host; previews and manual checks | Snapshot test |
