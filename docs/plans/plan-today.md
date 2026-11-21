# Plan: Plan today, and the morning gate

Branch: `claude/plan-today-morning-gate-3b22dc` · Base: `main` @ 6cb0337

**Status (2026-11-13): implemented on this branch.** Hostless tests pass on
macOS. R1 checked on the iPhone 17 Pro simulator (iOS 27.2): the date subtitle
shows under the centred switch, so no fallback was needed. Plan Today's events
hide its empty-state hint, as on the Today tab. Not yet checked by hand: the
gate flow with `-clockOffsetDays`, drops and Remove on today, the after-midnight
review, iPad, and the Mac (two windows, a relaunch over a store from `main` for
R6).

**Review fixes (2026-11-13, after the PR #37 review):**
- The carry target was the reviewed day (a shadowed binding in `PlanView`).
  The step logic now lives in `Models/PlanStep.swift`, with tests.
- D2 changed, with the user's answer: today is reviewed only when P is
  tomorrow *and* it's 18:00 or later. Before, picking Tomorrow in the morning
  made today, still under way, a review step that hid the switch.
- D16 also deletes a block this `finish` carried to today when the same review
  completes the task.
- When P changes under an open review (the 18:00 flip, or a past P moved up
  to today), its carry-over choices are cleared, so a row chosen as "Today"
  never lands on tomorrow.
- The Mac also activates on `NSApplication.didBecomeActiveNotification`, the
  gate checks `morningGateDay` before fetching, and a window ⌘N opened skips
  the gate once.

## Goal

The Plan tab can only plan `clock.tomorrow`. A day that wasn't planned the
evening before can't be planned that morning, and nothing catches a skipped
evening before Today shows. This slice makes the Plan tab plan **today or
tomorrow** and adds the morning gate. It covers three todos from `docs/TODOS.md`
→ "3. Review + Plan Tomorrow", planned together because they depend on each
other:

1. Step 2: "Plan today, not only tomorrow: the Plan tab is fixed to
   `clock.tomorrow`, so a day that wasn't planned the evening before can't be
   planned that morning. Candidates: a Today · Tomorrow switch on Plan, or the
   backlog as a drop source on Today. Decide whether a drop may land before the
   now-line, and how it fits the morning gate (review unreviewed days first?)"
2. Step 1: "Morning gate: on first launch after a skipped evening, review
   unreviewed days before showing Today"
3. Step 1: "Morning gate: decide Tomorrow's target day for reviews finished
   after midnight (the evening session passes `today + 1`)"

What `docs/SPEC.md` § 3 says now:

> **Step 1: Review.** Covers *every unreviewed past day plus today*, so skipped
> evenings don't get lost. If the evening session was skipped, the first launch
> the next morning asks you to review the unreviewed days before showing Today.

> **Not-done blocks:** pick an outcome for each: **Tomorrow** (goes onto
> tomorrow's plan), **Backlog** (back to the brain dump) or **Drop** (the task
> is cancelled).

> **Step 2: Plan tomorrow.** Two panes. […] Tomorrow's timeline fills the rest.

The earlier plans left these questions for this slice:
`docs/plans/evening-review.md` D4 and R11 (the morning gate reuses `ReviewView`
with another `targetDay`; that file says "the fix is in the caller only"), and
`docs/plans/plan-tomorrow.md` "Target day" (Review and Plan share one target
day, so "that decision later changes one line").

### Not in this slice (stay unchecked)

- **The backlog as a drop source on Today** (rejected, D1).
- **Subtracting calendar events from the capacity bar**, on either day. The busy
  rule is still open in "Calendar events on Plan Tomorrow" (D11).
- **Anytime blocks on Plan.** Today's are drawn on the Today tab's strip, and
  Plan's timeline still draws none for either day. They count in the capacity
  bar, as tomorrow's already do (plan-tomorrow R6).
- **An evening-hour setting.** The 18:00 cutoff (D3) is a constant until the
  Evening reminder todo gives the hour a home.
- **Opening an event from Plan Today.** The calendar session may add an event
  tap to `DayTimeline`. Plan Today picks it up once both have merged.

## Decisions

All of these were put to the user and answered on 2026-11-13. Two rounds, every
recommendation accepted.

- **D1: Plan today with a Today · Tomorrow switch on the Plan tab.** It reuses
  everything Plan Tomorrow already has: the backlog pane and drawer, the drop,
  the estimate prompt, the capacity bar, Add to … and Remove. The Today tab stays
  where you do the work: tick, move, open. Rejected: the backlog as a drop source
  on Today. It would copy the two-pane layout into `TodayView`, where the calendar
  session is also working, and on iPhone a drawer would clash with Today's
  all-day row and anytime strip.

- **D2: The Plan tab plans one day, P (today or tomorrow).**
  - The review step covers every unreviewed day **before P**: past days and
    today when P is tomorrow (unchanged), past days only when P is today.
  - Review's not-done outcome Tomorrow carries a block **to P**. It's labelled
    by P: "Tomorrow" when P is tomorrow, "Today" when P is today.
    `ReviewChoice.tomorrow` keeps its name in code.
  - The planning step shows P's timeline.

  When P is tomorrow, the evening session behaves exactly as it does now.

- **D3: Which side the switch opens on.** The *standard day* is today before
  18:00 and tomorrow from 18:00, as a date.
  - At launch and each time the app becomes active, P follows the standard day,
    but **only when the standard day's date changed** since the last time it was
    applied. A side you picked yourself stays until then, so a trip to Mail
    doesn't reset it.
  - P is held as a date, never as "the day after today". When midnight passes
    while the app is open, P keeps its date: Tomorrow at 23:50 Saturday is
    Sunday, and it still reads Sunday at 00:10, now labelled "Today". If the
    date falls behind today (P was today), it moves up to today. If it's ever
    more than one day ahead (a time zone change), it comes back to tomorrow.
  - The cutoff is the constant `PlanDay.eveningHour = 18`.
  - Known edge: you start planning today at 17:55, background the app and come
    back at 18:05. The standard day changed, so P flips to tomorrow. The
    subtitle shows the date, and Today is one tap away.

- **D4: Tomorrow's target day for reviews finished after midnight is P.**
  Because of D3, a review started Saturday evening and finished at 00:30 Sunday
  carries to Sunday, with or without a trip to the background: at 23:59 the
  standard day is Sunday (tomorrow), and at 00:40 it's Sunday (today), so P
  doesn't move. A cold launch after midnight also opens on Sunday, and with
  Saturday unfinished the gate opens too (D5). Rejected: a late-night cutoff
  (a second day boundary; `DayClock` would need a refresh at the cutoff) and
  keeping `today + 1` (Saturday's block lands on Monday).

- **D5: What fires the morning gate ("first launch after a skipped evening").**
  The first time the app becomes active on a calendar day (a cold launch or a
  return from the background, since iOS keeps apps suspended for days), when
  any past day is unreviewed.
  - At most once a day. The day it fired is stored in `@AppStorage`, so a
    relaunch or a second Mac or iPad window doesn't fire it again.
  - Never mid-use. Crossing midnight with the app open doesn't fire it. The next
    activation does.
  - You can skip it: tap another tab. The days stay unreviewed, and Plan's
    "Review (n)" keeps offering them.

- **D6: What the gate does.** It selects the Plan tab, nothing more. There's no
  new screen and no modal. P follows D3, so:
  - in the morning it reviews past days (carrying to today), then plans today,
    and you tap Today when you're done;
  - from 18:00 it runs the normal evening session: past days and today, carrying
    to tomorrow. That way leftovers from a late catch-up aren't put on today and
    decided a second time.

  The SPEC line changes to say so (see "Docs").

- **D7: New blocks on today never start in the past.** *Changed 2026-11-20
  for drops: a task dropped above the now-line lands where it's dropped, so
  something done but never planned can be recorded. It shows as missed until
  ticked. Add to Today and Move to Timeline still place after now.
  `TimelineDrop.earliestStart` is gone.*
  - A drop lands on the grid line nearest to where it's dropped, above the
    now-line too. The hover ghost and the time pill show it there.
  - Add to Today places the block after the later of the day's last block and
    now.
  - Moving and resizing existing blocks stay free, as on the Today tab.
  - One exception, for Add to Today: a task that can't fit before midnight
    still ends at midnight (settings-hour-range D3), even if it then starts
    before now. Example: a 2h task added at 23:30.

- **D8: Carried-over blocks keep their start time,** as Review's Tomorrow does
  now ("blocks stay put"). If you review yesterday at 08:30 and send "Morning
  run, 07:00" to Today, it lands at 07:00 and Plan Today shows it as missed
  straight away, so you drag it somewhere. Rejected: moving such blocks to the
  next line after now (they would pile into one slot) and making them anytime
  blocks (nothing can give an anytime block a time yet).

- **D9: Remove from Today only removes blocks that haven't started.** That means
  open, timed blocks that start after now. A block that has started, or was
  missed, goes through tonight's review, so the miss counts in the stats. The
  Today tab gets no removal.

- **D10: On today, the capacity bar counts what's left of the day.**
  - Planned: the open timed blocks that haven't ended, counting only their
    minutes after now, plus open anytime blocks.
  - Free: from the later of now and the range start, to the range end.
  - The wording stays the same ("2h 30m planned · 7h free"). Done blocks don't
    count.

- **D11: Calendar events on Plan Today: shown, not subtracted.** Plan Today shows
  today's timed events and the all-day row, read-only, as the Today tab does.
  `CalendarEventStore` already caches today, so the calendar session's files
  don't change. The capacity bar doesn't subtract them until the busy rule in
  "Calendar events on Plan Tomorrow" is settled for both days. Tomorrow still
  shows no events.

- **D12: How Plan Today draws blocks.** No checkboxes, like tomorrow: Plan is for
  planning, Today is for doing. It does add the now-line, redrawn every minute,
  and the missed style for past open blocks. On open it scrolls to now, as
  Today does.

- **D13: Where the switch sits.** A segmented "Today | Tomorrow" control in the
  toolbar's centre (`.principal`), shown on the planning step only. On iPhone
  the Plan tab uses the inline title. The bar always shows the switch, which
  addresses "Tomorrow's title goes blank once the timeline scrolls". The review
  step keeps its current title and subtitle ("Yesterday", "12 November · 1 of
  2"), since the carry-over button already names its target. The planning
  step's subtitle stays the date. If iOS 26 hides the subtitle beside a centred
  control, the date moves into the capacity bar's row instead, decided in
  previews (risk R1).

### Engineering decisions (not product calls)

- **E1: A moved block records where it went.** `Block.movedDay(finishedAt:)`
  infers "Moved to …" as the finish day + 1, which is wrong once the carry-over
  can go to the finish day itself (morning gate). Add an optional
  `Block.movedTo: Date?`, which `DayReview.finish` sets for Tomorrow. A model
  test pins that the store opens with the new attribute (`Store` builds a fresh
  schema).
  - `movedDay` returns `movedTo` when the task still has a block that day, which
    is the existing rule. Blocks moved before this build fall back to the old
    inference.
  - Additive and optional, so it's CloudKit-safe, and SwiftData's lightweight
    migration handles the local store.
  - A per-day value on `DayReview` was rejected: a re-review rewrites it, as it
    already rewrites `reviewedAt`.
- **E2: The date logic lives in Support and Models, so hostless tests reach it.**
  - New `Support/PlanDay.swift`: `eveningHour`, `standard(now:calendar:)`,
    `resolved(current:lastStandard:now:calendar:)` (D3: follow only when the
    standard day changed) and `clamped(_:today:calendar:)`.
  - `BlockDrag.placementBounds(hours:earliest:)`: the bounds a drop and Add to …
    place into, with the earliest start for D7. It never builds an empty or
    backwards `Range`, even when now is past the range end or close to midnight.
  - `DayReview.gateIsDue(blocks:reviews:today:lastGateDay:)` (D5) in
    `Review.swift`.
  - `Block.remaining(on:nowMinute:from:)` and `DayCapacity(planned:hours:busy:from:)`
    (D10).
- **E3: Where the state lives.** `RootView` holds P, the last standard day it
  applied, and the gate. It's the only view that knows both the tab selection
  and the scene phase, and the gate has to switch tabs.
  - `@State planDay: Date` and `@State appliedStandard: Date?`.
  - `@AppStorage("morningGateDay")`, stored as a `Double` (reference-date
    seconds).
  - `PlanView(planDay: Binding<Date>)` reads the clamped value.
  - Activation is `onChange(of: scenePhase, initial: true)` on `.active`. It
    calls `clock.refresh()` first, because the App-level refresh may run after
    it, then resolves P, then checks the gate.
  - The gate fetches blocks and reviews through `modelContext` at that moment.
    There's no `@Query` in `RootView`, which would redraw the whole tab view on
    every block change.
- **E4: Rename `PlanTomorrowView` to `PlanDayView(day:)`,** with `git mv`, as
  the first commit, so a conflict with another branch shows up as a rename. No
  other session owns the file. The same goes for `PlanTomorrowPreview` and
  `EmptyTomorrowMessage`, which becomes a message for either day: "Nothing
  planned for today" or "Nothing planned for tomorrow".
- **E5: A DEBUG launch argument, `-clockOffsetDays N`,** so the simulators can
  test the gate. `DailyPlannerApp` builds `DayClock(now: { .now + N days })`.
  Plan a block for tomorrow, relaunch with `-clockOffsetDays 2`, and that day is
  now yesterday and unreviewed. It's two lines in `DailyPlannerApp.swift`, next
  to the existing `SampleEvents` argument.

## Design

### Data flow

```
RootView ── scenePhase .active ─► clock.refresh()
   │                              planDay = PlanDay.resolved(planDay, appliedStandard, now)
   │                              gateIsDue(...)? → selection = .plan, morningGateDay = today
   │
   └─ PlanView(planDay: $planDay)
        day = PlanDay.clamped(planDay, today)
        unreviewed = unreviewedDays(includingToday: day > today)
        ├─ review step:   ReviewView(day: unreviewed.first, targetDay: day,
        │                            carryTitle: day == today ? "Today" : "Tomorrow")
        │                 finish(... targetDay: day) → new block on `day`, old block movedTo = day
        └─ planning step: PlanDayView(day: day)
                          toolbar .principal: Picker [Today | Tomorrow] → planDay
```

### `PlanDayView(day:)` on today

`isToday = day == clock.today`. Tomorrow stays as it is now.

- **Timeline.** A `TimelineView(.everyMinute)` around the capacity bar and the
  timeline, for today only.
  - `nowMinute: TimelineGeometry.minuteIfToday(...)` gives the now-line, the
    missed style and the scroll to now (D12).
  - `events:` gets today's `DayEvents.timed` (D11). `AllDayEventsRow` sits above
    the capacity bar when today has all-day events.
  - Still no `onToggle`.
- **Drop and Add to Today (D7).** `TimelineDrop.earliestStart` is the first grid
  line at or after now. The drop delegate and `PlanDayView.startMinute` both
  place into `BlockDrag.placementBounds(hours:earliest:)`, so the ghost, the
  pill and the block agree. Add to … appends with the same bounds. The menu item
  reads "Add to Today" or "Add to Tomorrow" (`PlanBacklogList` takes the title).
- **The guards follow the shown day.** `handleDrop` checks `day == self.day`
  instead of `clock.tomorrow`. On a day change, `onChange(of: clock.today)`
  discards a pending drop only when its day is now in the past. A drop pending
  for tomorrow at 23:59 is still valid at 00:00, because today can be planned
  now.
- **Removal (D9).** "Remove from Today", with `BlockRemoval.allows` checking
  that the block starts after now. `Block.removeFromPlan(today:now:)` checks
  again when the action runs.
- **Capacity (D10).** `DayCapacity(planned: Block.remaining(...), hours: settings, from: nowMinute)`.

### Model changes

- **`Todo.plan`:** the guard `target > today` becomes `target >= today`. The
  start isn't checked against now: the caller places it (D7), and the
  midnight-fit exception would break a strict check. The re-check against a
  stale drop is unchanged.
- **`Block.removeFromPlan(today:now:)`:** an open block on a later day, as now,
  or an open timed block on today that starts after `now`'s minute. Anytime
  blocks on today are refused, since Plan doesn't draw them.
- **`Block.movedTo: Date?`** (E1), set in `DayReview.finish` for `.tomorrow`.
  `movedDay(finishedAt:)` uses it first.
- **`DayReview.finish`:** the doc comment changes from "the evening session
  passes today + 1" to "the session's planned day (D2)". The code doesn't change
  apart from E1.

### Local changes in files other sessions also touch

These were agreed in the brief: keep them small and named here.

- **`Views/DayTimeline.swift`:** `TimelineDrop.earliestStart: Int? = nil`, and
  `TimelineDropDelegate.dropUpdated` places into
  `BlockDrag.placementBounds(hours:earliest:)`. `content(for:)` passes
  `removal` only when `removal.allows(block)`. Three small hunks, none of them
  in the events lane, where the calendar session's event tap would go.
- **`Views/BlockView.swift`:** `BlockRemoval.allows: (Block) -> Bool`, which
  defaults to `{ _ in true }`.
- **`Views/TodayView.swift`:** `EmptyDayMessage`'s hint "Plan tomorrow from the
  Plan tab." becomes "Plan your day from the Plan tab.". One string.
- **`DailyPlannerApp.swift`:** the E5 DEBUG argument.
- **`PlanDragItem`** is reused as it is.

### Files

| File | Change |
| --- | --- |
| `Support/PlanDay.swift` | New: `eveningHour`, `standard`, `resolved`, `clamped` (D3, E2) |
| `Support/BlockDrag.swift` | `placementBounds(hours:earliest:)` (D7) |
| `Support/DayCapacity.swift` | `from:` minute: free counts from now (D10) |
| `Models/Plan.swift` | `plan` allows today; `removeFromPlan(today:now:)` (D9); `Block.remaining` (D10) |
| `Models/Block.swift` | `movedTo: Date?` (E1) |
| `Models/Review.swift` | `finish` sets `movedTo`; `movedDay` reads it; `DayReview.gateIsDue` (D5) |
| `Views/PlanTomorrowView.swift` → `Views/PlanDayView.swift` | Day parameter, today mode (D7, D9–D12), previews for today |
| `Views/PlanBacklogList.swift` | "Add to …" title from the day |
| `Views/PlanView.swift` | `planDay` binding, P-based review and target (D2), switch (D13), titles |
| `Views/ReviewView.swift` | `carryTitle` for the not-done outcome and its accessibility label (D2) |
| `Views/RootView.swift` | P state, activation, gate (D3, D5, D6, E3) |
| `Views/DayTimeline.swift`, `Views/BlockView.swift`, `Views/TodayView.swift`, `DailyPlannerApp.swift` | The local changes above |
| `DailyPlannerTests/PlanDayTests.swift` | New (see Tests) |
| `DailyPlannerTests/PlanTests.swift`, `ReviewTests.swift`, `BlockDragTests.swift`, `DayCapacityTests.swift` | New cases |
| `docs/SPEC.md`, `docs/TODOS.md` | See "Docs" |

`DayClock.swift` doesn't change: `tomorrow` and `day(after:calendar:)` already
do what `PlanDay` needs.

## Steps

One PR, since the three todos share the P model. Batch the view edits, because
`.gstack/pregate.json` runs the macOS test build on any `DailyPlanner/**`
change.

1. **Rename** `PlanTomorrowView` to `PlanDayView` with no behaviour change (E4).
   Run `xcodegen generate`. Commit.
2. **Date logic and tests:** `PlanDay`, `BlockDrag.placementBounds`,
   `DayCapacity(from:)`, `Block.remaining`, `Todo.plan` on today,
   `removeFromPlan(today:now:)`. Write the tests first (see Tests).
3. **Review:** `Block.movedTo`, `finish` and `movedDay`, `gateIsDue`, with tests.
4. **`PlanDayView` today mode**, plus the `DayTimeline` and `BlockView` hunks.
   Previews: today at 08:30 with a carried-over 07:00 block, today at 14:00
   with events, and today at 23:30.
5. **`PlanView` and `ReviewView`:** binding, P-based review and target, carry
   label, switch, titles. Previews: morning (P = today, yesterday unreviewed),
   evening, and P = today with nothing to review.
6. **`RootView` and the app:** activation, P resolution, gate, the E5 argument,
   and Today's empty-state string.
7. **Docs:** SPEC, TODOS, and a status note at the top of this plan.
8. **Verify:** `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   the iOS simulator build, then the manual checks below.

## Tests

Hostless, in `DailyPlannerTests`, which compiles only Models and Support. Date
fixtures use `Calendar.date(byAdding:)`. The DST cases use a fixed
Europe/Berlin calendar, as `DayClockTests` does.

- **`PlanDayTests`** (new):
  - `standard`: 17:59 is today; 18:00 is tomorrow; 00:40 is today; 18:00 on
    28 March 2026 in Berlin is 29 March, and on the 29th (23 hours long) it's
    the 30th.
  - `resolved` follows a changed standard day: applied today at 08:00, active
    again at 19:00, so P becomes tomorrow.
  - `resolved` keeps a manual pick when the standard day hasn't changed: Today
    picked at 19:00, active again at 19:05, so it stays today.
  - **Midnight keeps P** (D4): standard Sunday applied at 23:59 Saturday,
    active again at 00:40 Sunday, so P stays Sunday.
  - The next morning after a gate day: last applied Saturday (today), active at
    08:00 Sunday, so P is Sunday.
  - `resolved` with no previous value returns the standard day.
  - `clamped`: a past P becomes today; P two days ahead becomes tomorrow; today
    and tomorrow pass through.
- **`BlockDragTests`** (placement bounds and D7):
  - At 14:07, a drop at 09:00 lands at 14:15. A drop at 16:00 lands at 16:00.
  - Now exactly on a grid line (14:15) is a valid start.
  - Now before the range start leaves the bounds unchanged.
  - Now past the range end (range 06:00–17:00, now 18:10) lands at 18:15, past
    the range. The timeline widens to fit it.
  - At 23:30, a 2h task ends at midnight (starts 22:00), so D3 wins.
  - At 23:58, the bounds aren't empty and nothing traps.
  - Appending after blocks that end before now starts at now's grid line;
    appending after a block that ends after now starts at its end.
- **`DayCapacityTests`:**
  - `from:` inside the range counts free from now; before the range counts the
    full range; after the range is 0, and the label reads "0m free".
  - Busy spans before `from` don't count.
- **`PlanTests`:**
  - `plan` on today creates a block; on yesterday it returns nil. The duplicate
    guard still holds on today: a todo with an open block today isn't
    plannable.
  - `removeFromPlan(today:now:)` on today: removes a block that starts after
    now; refuses one that starts at or before now; refuses an anytime block;
    future days are unchanged; a closed block is refused.
  - `Block.remaining`: a block that spans now counts only its rest; a block that
    has ended counts 0; done blocks are excluded; open anytime blocks count in
    full; moved, backlog and dropped blocks are excluded.
- **`ReviewTests`:**
  - `finish` with `targetDay` = today (the morning gate): yesterday's block
    lands on today with its start, even if that time has passed (D8), and
    `movedTo` is today.
  - `movedDay` returns `movedTo` when it's set. It falls back to finish + 1 for
    a block without one. It returns nil when the task no longer has a block on
    `movedTo`.
  - The existing tests for "no duplicate on the target day" and for Drop
    closing a block just carried still pass with `targetDay` = today.
  - `gateIsDue`: a past day unreviewed and the gate not yet fired today gives
    true; already fired today gives false; only today unreviewed gives false;
    nothing unreviewed gives false; a past day with only blocks without a todo
    gives false.

## Manual verification

On the iPhone 17 Pro and iPad Pro 13" simulators (iOS 26) and on the Mac
(macOS 15.7). To get "yesterday" on a simulator, use `-clockOffsetDays` (E5).

- **The switch:**
  - Opens on Today before 18:00 and on Tomorrow from 18:00.
  - A side picked by hand survives backgrounding and coming back.
  - The bar shows the switch while the timeline scrolls (D13).
  - The date subtitle is there. If iOS hides it, use the fallback (R1).
- **Plan Today:**
  - The now-line moves.
  - Past open blocks look missed.
  - Today's timed events and all-day row show.
  - No checkboxes.
  - Opening scrolls to now.
  - The capacity bar counts down over a minute boundary.
- **Drops on today:**
  - The hover ghost and pill above the now-line sit on the first line after
    now, and the block lands there.
  - The estimate prompt path works.
  - Add to Today appends after now.
  - A drop below the now-line lands where it was dropped.
  - On iPhone the drawer lowers and comes back as on Tomorrow.
- **Remove from Today:**
  - Offered on a later block (Mac context menu, VoiceOver action).
  - Not offered on a missed or current block.
- **The gate:**
  1. Plan a block for tomorrow.
  2. Relaunch with `-clockOffsetDays 2` before 18:00 (or with an offset that
     makes it the morning).
  3. The app opens on Plan with yesterday's review. Its not-done outcome reads
     "Today".
  4. Finish leads into Plan Today, and the carried-over block sits at its old
     time, styled missed.

  Then check the rest:
  - Relaunching the same day doesn't fire the gate again.
  - Tapping Today skips it. "Review (n)" still shows on Plan.
  - From 18:00 the gate runs the evening session, whose outcome reads
    "Tomorrow".
  - On the Mac with two windows, only one window switches.
- **After midnight:** with a block on today unreviewed, start the review at
  23:55 and finish it after 00:00. The block lands on the new today, and the
  switch reads "Today" with the same date. This can't be faked with the offset
  argument while the app runs, so wait for a real midnight, or set the Mac's
  clock by hand for the Mac app.
- **The evening session is unchanged:**
  - Review today, carry to tomorrow.
  - Skip to Plan, then Review (n).
  - Re-reviewing a day shows "Moved to …" with the right day.

## Risks

- **R1: iOS 26's toolbar.** A `.principal` item with a navigation subtitle and
  the Plan tab's inline title is untested. Fallback: the date in the capacity
  bar's row. Check it in previews before building on it.
- **R2: The standard day flips at 18:00 between activations** (D3's known edge).
  It's accepted: the switch and the date show it, and it never flips mid-use.
- **R3: macOS `scenePhase` is coarse.** A view's scene phase on the Mac follows
  the app more than the window. That's fine, because the gate day is shared in
  `@AppStorage`, so whichever window sees `.active` first takes the gate.
- **R4: Every activation fetches every block, to check the gate.** That's the
  same cost as the existing all-block `@Query`s. It joins the "Scope Today's
  block fetch to the day" todo and issue #11's "bound the query".
- **R5: Carried-over blocks in the past (D8)** stay missed if never moved, and
  come back in tonight's review. That's correct, but it's a second decision for
  the same task. The "Catch-up shortcut" todo may become more pressing.
- **R6: A schema change (E1).** It's additive and optional, so SwiftData migrates
  the local store automatically. Check a relaunch over a store from `main` on
  the Mac before merging.
- **R7: Overlap with the parallel branches.** These are the `DayTimeline`,
  `BlockView`, `TodayView` and `DailyPlannerApp` hunks above. The calendar
  session may edit `TodayView` and `DayTimeline` for an event tap, and
  `DailyPlannerApp` for its store. Whoever merges second rebases. The hunks are
  small and away from the events lane.
- **R8: Planning today makes the "today" side of backlog derivation matter
  more.** A task planned for tomorrow isn't in the backlog, so it can't also be
  dropped on today. To move it, switch to Tomorrow, remove it, then plan it on
  Today. That's acceptable for now, and noted for the backlog todos.

## Docs

**`docs/SPEC.md` § 3:**

- **Step 1:** "If the evening session was skipped, the first time the app opens
  on a new day it shows the Plan tab: review the unreviewed days, then plan
  today, before going to Today."
- **Not-done blocks:** "**Tomorrow** (goes onto the plan of the day being
  planned; it reads **Today** when that's today) …"
- **Step 2** becomes "Plan tomorrow (or today)". Add: "A Today · Tomorrow
  switch picks the day: Today before 18:00, Tomorrow from 18:00, or either by
  hand. Review covers the unreviewed days before the chosen day. On today, new
  blocks start no earlier than now, the timeline shows today's calendar events,
  and the capacity bar counts from now."

**`docs/TODOS.md`:** tick the three items, and update the todos below.

### Todos this reshapes or unblocks

- **"Calendar events on Plan Tomorrow".** Plan Today shows today's events (D11).
  What's left: tomorrow's events (widen `CalendarEventStore`'s one-day cache)
  and the busy rule, which now applies to both days' capacity bars. Reword it
  to say so.
- **"Show tomorrow's anytime blocks on Plan Tomorrow".** It becomes "Show the
  planned day's anytime blocks on Plan", for today and tomorrow, with Remove.
  Today's already show on the Today tab, so tomorrow is still the real gap.
- **The anytime todos:**
  - "A way to create anytime blocks": Plan's strip as a drop target now serves
    today too, which makes a Backlog "Add to Today (anytime)" action less
    needed.
  - "Drag a block between the Anytime strip and the timeline" shares
    `PlanDayView`'s drop target on both days.
- **"Tomorrow's title goes blank once the timeline scrolls".** The switch keeps
  the bar filled (D13). Tick the blank-title half once it's checked. The
  "large title draws under the capacity bar on overscroll" half goes away with
  the inline title on iPhone. Check it, then tick or reword.
- **"Decide what Remove from Tomorrow does to a completed task's replanned
  block".** Now it's Remove from Today or Tomorrow, so reword the item.
- **"Capacity bar: show the 14-day accuracy factor".** It applies to both days.
  On today it scales the remaining planned time.
- **"Evening reminder".** It can supply `PlanDay.eveningHour` once it exists.
- **"Catch-up shortcut".** The gate makes catch-up reviews more frequent (R5).
- **"Scope Today's block fetch to the day"** and issue #11's "bound the query":
  the gate adds one more all-block fetch per activation (R4).
