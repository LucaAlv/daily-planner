# Plan: Anytime blocks

Branch: `claude/anytime-blocks-999d3e` · Base: `main` @ 9d97e15

**Status (2026-11-13): planned, not built.** The user answered D1–D5 on
2026-11-13 and accepted every recommendation. D6–D12 follow from earlier plans
and weren't asked.

## Goal

An anytime block is a block with `startMinute == nil`: committed to a day,
with no time. Today draws them in the Anytime strip above the timeline. Three
gaps remain, and they share the strip, the drop target and the payload, so
they're planned together. All three are in `docs/TODOS.md`:

1. § 2 Today: "A way to create anytime blocks: nothing does yet, except
   Review's Tomorrow carrying one forward. Candidates: Plan Tomorrow's strip as
   a drop target (needs its own empty state, since Today hides the strip when
   empty), or a Backlog "Add to Today (anytime)" action that needs no drag
   infrastructure"
2. § 3 Step 2: "Show the planned day's anytime blocks on Plan, with Remove
   (today's already show on the Today tab, so tomorrow is the real gap):
   Review's Tomorrow can carry one forward, and it then counts in the capacity
   bar but shows nowhere (plan R6, R11)"
3. § 2 Today: "Drag a block between the Anytime strip and the timeline
   (anytime ↔ timed; shares the drop-on-grid target with Plan Tomorrow's
   backlog drag). Until then an anytime block can't be given a time"

What exists now:

- `Views/AnytimeStrip.swift` draws the strip on the Today tab only. Rows tick
  and open, and nothing drags. `TodayView` hides the strip when the day has no
  anytime blocks.
- `Block.anytime(on:from:)` lists a day's open and done anytime blocks in
  backlog order. `Block.committed` and `Block.remaining` count them, so the
  capacity bar includes them on both days (plan-tomorrow D8, plan-today D10).
- `PlanDayView` draws no strip. `Block.isRemovableFromPlan` refuses anytime
  blocks on today "since Plan doesn't draw them". An anytime block on tomorrow
  passes that check, but no view offers Remove for it (plan-tomorrow R11).
- `Todo.plan` takes `startMinute: Int`, so it can't create an anytime block.
  `Block.move(toStartMinute:)` and `resize` refuse anytime blocks
  (`isReschedulable`).
- Backlog rows drag to Plan's timeline as `PlanDragItem` (a todo id under the
  private type `de.lucaveh.DailyPlanner.plan-drag-item`, #36) through system
  drag and drop. Timeline blocks move with their own gesture (a 0.3 s UIKit
  long press on iOS, a `DragGesture` on the Mac), which stays inside the
  timeline's scroll view. `docs/plans/today-block-drag.md` O-M6 left
  strip ↔ timeline drags to "system drag and drop in their own slices".

### Not in this slice (stay unchecked or become follow-ups)

- **A Backlog tab "Add to Today (anytime)" action** (rejected, D1).
- **An empty strip on the Today tab.** Today still hides it (D3). While it's
  hidden, a timed block on Today becomes anytime through Plan Today or the
  "Move to Anytime" action.
- **Remove for sighted iPhone users.** On iOS, Remove from Today or Tomorrow is
  a VoiceOver action only, for timeline blocks too: `BlockContent`'s context menu
  is Mac-only because a long press is the block's lift. Strip rows follow the
  same rule (E7). This becomes a follow-up todo that covers every block on Plan.
- **Ticking or opening a row on Plan's strip.** Plan doesn't tick or open
  (plan-today D12, plan-tomorrow D9 and R10).
- **Reordering rows inside the strip.** The strip keeps backlog order (D10).
- **Auto-scroll during a system drag at the Mac's top edge.** It's the existing
  todo, and a strip row dragged onto the timeline is a system drag too.
- **Undo** (the app-wide todo).

## Decisions

### Asked, and answered on 2026-11-13

- **D1: Anytime blocks are created by dropping a backlog task on Plan's strip,**
  on today and tomorrow. Plan's backlog rows also get a non-drag path, as
  plan-tomorrow D11 did for the timeline: an "Add to Today (Anytime)" or "Add to
  Tomorrow (Anytime)" VoiceOver action, plus a Mac context menu item next to
  "Add to Today". Review's Tomorrow keeps carrying anytime blocks forward as
  anytime. Rejected: a Backlog tab action. It plans without the capacity bar in
  view, and plan-today's notes already said the strip drop makes it less needed.

- **D2: Plan always shows the strip, on both days.** It's a slim row between the
  capacity bar and the timeline. When the day has no anytime blocks, the row
  shows "Anytime" in the gutter and a muted hint, "Drag a task here to do it
  anytime". The layout never changes with the strip's contents. It costs one row
  of grid (44 pt on iPhone, 32 pt on the Mac). With rows, it behaves as on Today:
  up to three rows, then it scrolls at three and a half (two and two and a half
  at accessibility sizes). Rejected: a strip that shows only while dragging. The
  timeline would jump down mid-drag, and a cancelled system drag isn't reported,
  so the strip could stay up until the next drop.

- **D3: Strip ↔ timeline drags work on both tabs.**
  - **Plan (today and tomorrow):** both directions, always, since the strip
    always shows (D2).
  - **Today tab:** anytime → timed always works, because the rows are where
    that drag starts. Timed → anytime works only while the strip shows, meaning
    the day has at least one anytime block. Otherwise, use Plan Today or the
    "Move to Anytime" action.
  - **Non-drag paths, both tabs:** "Move to Anytime" on open timed blocks and
    "Move to Timeline" on open anytime rows. They're VoiceOver actions on both
    platforms, and Mac context menu items.

  Rejected: Today always showing the strip (a row of grid lost for good), and
  dragging on Plan only.

- **D4: On today, an anytime block dropped above the now-line lands on the first
  grid line after now,** like a new block from the backlog (plan-today D7). The
  hover ghost and the time pill show it there, so it never starts out missed. A
  drop below the now-line lands where it was dropped. A block that can't fit
  before midnight still ends at midnight. "Move to Timeline" places the block
  after the later of the day's last block and now. This holds on both tabs.
  Rejected: landing where dropped, as a timed block's move does.

- **D5: Remove from Today takes an open anytime block off today until the day
  ends.** An anytime block isn't missed until the day is over, so removing one is
  like removing a later timed block: the block is deleted and the task goes back
  to the backlog. The rule is in `Block.isRemovableFromPlan`, so it applies on
  Plan only, since the Today tab has no removal. Tomorrow's anytime blocks get
  Remove from Tomorrow, as timed ones do. Rejected: leaving today's anytime
  blocks to tonight's review.

### Following from earlier decisions (not asked)

- **D6: An unestimated task dropped on the strip asks for its estimate,** as a
  timeline drop does (plan-tomorrow D5 and D6): a preset commits at once,
  Custom needs Add, and the estimate is saved on the task if it had none. "Add
  to … (Anytime)" prompts too. Anytime blocks count in the capacity bar, so
  they need a length.
- **D7: A block keeps its length across the switch.** Timed → anytime keeps
  `plannedMinutes`, including a resize, and anytime → timed places a block of
  that length. The hover ghost uses it.
- **D8: Only open blocks switch.** Timed → anytime is open to any open timed
  block (`isReschedulable`), including one that's missed or under way on today.
  It stays on the day, so tonight's review still sees it. D9 of plan-today was
  about deleting blocks, which would hide the miss, and doesn't apply. Done
  blocks keep their slot or row on both sides, since they record what happened.
- **D9: A drop on today's strip is always allowed,** even at 23:50. An anytime
  block has no time to check against now.
- **D10: The strip keeps backlog order** (`Block.anytime(on:from:)`). A block
  dropped on the strip takes its place in that order, not the drop point.
- **D11: Plan's strip rows have no checkbox and no tap,** like Plan's timeline
  blocks. A done row, ticked on the Today tab, keeps its done fill and secondary
  title without the checkbox symbol. Open rows offer Remove (D5) and, in PR 2,
  Move to Timeline.
- **D12: Hover feedback on the strip.** While a backlog row or a strip-bound
  timeline block is over the strip, the strip tints with `PlanStyle.ghostFill`
  and shows a dashed ghost row with the task's title and length, drawn like
  `TodoGhost`. It sits after the rows, or in place of the hint. While a drop
  waits on its estimate prompt, the ghost row stays, as the timeline's pending
  ghost does.

### Engineering decisions (not product calls)

- **E1: Two PRs.** PR 1 covers items 1 and 2: Plan's strip, Remove, creation by
  drop and by "Add to … (Anytime)". It's low risk and fixes the stuck block
  from plan-tomorrow R11 on its own. PR 2 covers item 3: the payload, strip rows
  as drag sources, timed → anytime through the lift, and the Move actions. Its
  risk is in gestures, and a throwaway spike (S1–S4) goes first.
- **E2: `Todo.plan(on:startMinute: Int?, minutes:today:in:)`.** Nil plans an
  anytime block. The bounds check becomes `0 < minutes <= 1440` for anytime, and
  stays as it is for timed blocks. Existing callers compile unchanged. The
  duplicate guard (`isPlannable`), the estimate rule and the save-or-restore
  path stay the same. (PR 1)
- **E3: `Block.isRemovableFromPlan(today:now:)`** returns true for an open
  anytime block on today (D5). It's one guard and its doc comment, in
  `Models/Plan.swift`, where the review session may edit the remove functions
  too (R1). (PR 1)
- **E4: `Block.makeAnytime() -> Bool` and `Block.schedule(atStartMinute:) -> Bool`**
  go in `Models/Block.swift`, next to `move` and `resize`.
  - `makeAnytime` requires `isReschedulable` (open and timed) and clears
    `startMinute`.
  - `schedule` requires an open anytime block and a start that fits
    `0...1440` with its length (`BlockLength.end`).
  - Neither checks now. The caller places the block (D4), as with `Todo.plan`.
  - Both return false and change nothing otherwise.

  No schema change. (PR 2)
- **E5: `PlanDragItem` carries a todo or a block.** It becomes
  `enum Source { case todo(UUID), block(UUID) }`, under the same private type,
  so `project.yml` doesn't change. The bytes are the bare UUID for a todo (as
  now, so the existing tests still pass) and `block:<UUID>` for a block.
  `PlanDragItem(todoID:)` stays as a convenience. (PR 2)
- **E6: `TimelineDrop.perform` takes the decoded `PlanDragItem`,** not a todo
  UUID: `(PlanDragItem, Double, Date)`. `PlanDayView` dispatches a todo to
  `Todo.plan`, as now, and a block to `Block.schedule`. The block is resolved by
  id among the day's open anytime blocks, and a stale id is ignored. The Today
  tab passes a `TimelineDrop` whose `hover` only a strip-row drag sets, with
  `earliestStart` at now's next grid line (D4), and its `perform` ignores todos.
  (PR 2)
- **E7: `AnytimeStrip` grows optional inputs** instead of a second view:
  - `onToggle` and `onOpen` become optional. Nil draws no checkbox and no tap
    (D11).
  - `removal: BlockRemoval?`, as on the timeline: a VoiceOver action, and a Mac
    context menu item on open rows.
  - `emptyHint: String?` draws the empty row (D2).
  - `drop: AnytimeDrop?` takes backlog drags. The delegate is a small one next
    to `TimelineDropDelegate`: `validateDrop` needs a backlog `hover` and the
    private type, and the proposal is `.copy`, never `.move` (plan-tomorrow R13).
    It also carries the pending ghost (D12).
  - In PR 2: `onDragStart: ((Block) -> Void)?` makes open rows drag sources,
    `onSchedule` adds "Move to Timeline", and `isTargeted` lights the strip for a
    lifted timeline block.

  If the list gets long, the inputs go into one `AnytimeStrip.Editing` value.
  Today passes what it passes now. In PR 2 it adds `onDragStart` and
  `onSchedule`.
- **E8: Timed → anytime extends the block's own lift.** It isn't a system drag,
  since a second long press on timeline blocks would fight the lift. A lifted
  block's gesture keeps reporting after the pointer leaves the timeline: UIKit
  recognizers track a touch outside their view, and so does the Mac's
  `DragGesture`. S2 checks both.
  - `DayTimeline` gets `anytimeTarget: AnytimeTarget?` (`onHover: (Bool) -> Void`,
    `perform: (Block) -> Bool`). Nil means no strip sits above it: the Today tab
    with an empty strip.
  - While a block is lifted for a **move** (not a resize) and the pointer is
    above the timeline's top edge (`EdgeAutoScroll.pointerY < 0`), the lift is
    over Anytime. The ghost stays at the top, held as now, and dims to
    `TimelineStyle.originOpacity`. The drag pill hides, `onHover(true)` lights
    the strip, and iOS gives the rigid tap it gives at a bound.
  - Releasing there ends the lift with no timeline drop and calls `perform`,
    which runs `BlockEditing.makeAnytime`. Moving back below the edge returns to
    a normal move.
  - "Above the top edge" is the whole rule, so the views share no coordinate
    space. On both tabs the strip sits right above the timeline, where the
    finger goes. Anything higher counts too: the capacity bar, the all-day row,
    the navigation bar.
- **E9: `EdgeAutoScroll` gains `stopsPastTop: Bool`.** When set, a pointer above
  the top edge scrolls at speed 0 instead of full speed. The 44 pt zone inside
  the edge still scrolls, at full speed at the edge itself. `TimelineContent`
  sets it when `anytimeTarget` isn't nil. It lives in Support, so the hostless
  tests cover it (R2). (PR 2)
- **E10: Placement moves into `BlockDrag`** as `placedStart(atMinute:minutes:hours:earliest:)`
  and `appendedStart(after:minutes:hours:earliest:)`, which wrap
  `placementBounds` and the existing functions. That way `PlanDayView`,
  `TodayView` and the drop delegate place a block the same way. Today
  `PlanDayView.startMinute` does this privately. (PR 2)
- **E11: The pending drop knows its target.** `PlanDayView.PendingDrop.minute: Double?`
  becomes `placement: .at(Double) | .append | .anytime`. The estimate prompt
  path is otherwise unchanged, including the rule that discards a pending drop
  once its day is in the past. (PR 1)
- **E12: `BlockEditing`** gains `makeAnytime(_:)` and `schedule(_:at:)`, which
  are animated, saved and logged like `move`. Its `plan` takes `startMinute: Int?`.
- **E13: "Move to Anytime" is an optional action on `BlockContent`,** next to
  `removal`: a VoiceOver action, and a Mac context menu item. That gives the
  Today tab's Mac blocks a context menu for the first time, holding only this
  item. (PR 2)

## Design

### Data flow

```
Backlog row (Plan) ── system drag, PlanDragItem.todo ──┬─► Plan's strip ─► Todo.plan(startMinute: nil)    PR 1
                                                       └─► timeline ─────► Todo.plan(startMinute: s)      as now
"Add to … (Anytime)" ─────────────────────────────────────────────────────► Todo.plan(startMinute: nil)    PR 1

Strip row (Plan, Today) ── system drag, PlanDragItem.block ─► timeline ──► Block.schedule(atStartMinute: s)   PR 2
"Move to Timeline" ───────────────────────────────────────────────────────► Block.schedule(at: appended s)    PR 2

Timeline block ── own lift, pointer past the top edge ─► strip ──────────► Block.makeAnytime()               PR 2
"Move to Anytime" ────────────────────────────────────────────────────────► Block.makeAnytime()               PR 2

Plan's strip row ── "Remove from Today/Tomorrow" ─────────────────────────► Block.removeFromPlan              PR 1
```

`s` is placed by `BlockDrag` with `earliest` set to now's next grid line on
today (D4) and nil on tomorrow.

### Plan's layout

```
┌ all-day row ──────────────┐  today, with all-day events (as now)
├ capacity bar ─────────────┤  unchanged: anytime blocks already count
├ Anytime strip ────────────┤  always on Plan (D2); a drop target (D1)
├ timeline ─────────────────┤  a lifted block past its top edge → Anytime (E8)
└ drawer (iPhone) ──────────┘
```

The strip goes in both `PlanDayView` layouts: the compact `VStack` and the
`twoPanes` column. It sits right above `timeline`, with the same `.bar`
background and bottom divider as the all-day row. On iPhone, a strip-row drag
lowers the drawer like a backlog drag (`lowerDrawer`), so the timeline is
there to drop on.

### The Today tab (PR 2)

- The strip's rows get `onDragStart` (sets `dragged`) and "Move to Timeline".
  The strip still hides when empty.
- `DayTimeline` gets a `drop` (strip rows only, E6) and, while the strip shows,
  an `anytimeTarget` (E8).
- Today's timeline now fills at least the visible height, as Plan's does
  (`TimelineContent`'s `minHeight` when `drop` is set), so a short range takes
  drops below its last line.

## Files

| File | PR | Change |
| --- | --- | --- |
| `Models/Plan.swift` | 1 | `plan` takes `startMinute: Int?` (E2); `isRemovableFromPlan` allows today's anytime (E3) |
| `Models/Block.swift` | 2 | `makeAnytime()`, `schedule(atStartMinute:)` (E4) |
| `Support/PlanDragItem.swift` | 2 | Todo or block source (E5) |
| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop` (E9) |
| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest` (E10) |
| `Views/AnytimeStrip.swift` | 1, 2 | Optional toggle/open, removal, empty row, drop target, ghost row (E7, D11, D12); drag source, Move to Timeline, targeted state |
| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, pending anytime drop (E11), Add to … (Anytime); strip-row drags, block drops (E6), anytime target (E8) |
| `Views/PlanBacklogList.swift` | 1 | Second action: "Add to … (Anytime)" (D1) |
| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start; `makeAnytime`, `schedule` (E12) |
| `Views/DayTimeline.swift` | 2 | `TimelineDrop.perform` takes `PlanDragItem` (E6); `anytimeTarget` and the lift past the top edge (E8) |
| `Views/BlockView.swift` | 2 | "Move to Anytime" action and Mac menu item (E13) |
| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, anytime target |
| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint |
| `DailyPlannerTests/…` | 1, 2 | See Tests |
| `docs/SPEC.md`, `docs/TODOS.md` | 1, 2 | See Docs |

## Steps

Batch the view edits: `.gstack/pregate.json` runs the macOS test build on any
`DailyPlanner/**` change.

**PR 1: Plan's strip, Remove, and creating anytime blocks**

1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2), and
   `isRemovableFromPlan` for today's anytime blocks (E3). Update the existing
   test that expects today's anytime blocks to be refused.
2. **`AnytimeStrip`:** optional toggle and open, removal, the empty row, the
   drop target and the ghost row (E7, D11, D12). Today's call site doesn't
   change. Previews: Plan's strip empty, with rows, with a done row, hovered,
   and pending; Today's previews unchanged.
3. **`PlanDayView` and `PlanBacklogList`:** the strip in both layouts, the
   pending drop's `placement` (E11), "Add to … (Anytime)" with the estimate
   prompt (D6), and Remove on the strip. Previews: tomorrow with Review's
   carried anytime block (the R11 case), today with an empty strip, and an
   iPhone layout with the all-day row and a full strip.
4. **Docs:** SPEC, TODOS (tick items 1 and 2, add the follow-ups), and a status
   note at the top of this plan.
5. **Verify:** `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   the iOS simulator build, then the PR 1 manual checks.

**PR 2: Strip ↔ timeline**

6. **Spike (throwaway, not merged)** on the iPhone 17 Pro simulator and the
   Mac:
   - **S1:** an `.onDrag` on an `AnytimeRow`. A tap still opens, a tap on the
     checkbox still ticks, and a long press starts a system drag. In an
     overflowing strip, a swipe still scrolls.
   - **S2:** a lifted timeline block's UIKit long press, and the Mac's
     `DragGesture`, keep reporting with the pointer over the inset above the
     scroll view.
   - **S3:** the strip's `onDrop` and the timeline's side by side. Hover moves
     cleanly between them, and the iPhone drawer lowers for a strip drag.
   - **S4:** dragging the last row out of Today's strip, which hides the strip
     and its drag source on drop, doesn't strand the drag.

   If S1 fails, the rows get a drag handle. If S2 fails, timed → anytime falls
   back to "Move to Anytime" only, which is then put to the user.
7. **Model, tests first:** `makeAnytime`, `schedule` (E4), `PlanDragItem`'s
   block source (E5), `EdgeAutoScroll.stopsPastTop` (E9), and placement in
   `BlockDrag` (E10).
8. **Anytime → timed:** strip rows as drag sources, "Move to Timeline",
   `TimelineDrop.perform` with `PlanDragItem`, `PlanDayView`'s dispatch, and
   Today's timeline drop (E6).
9. **Timed → anytime:** `anytimeTarget` and the lift past the top edge (E8),
   the strip's targeted state, and "Move to Anytime" (E13), on both tabs.
10. **Docs:** SPEC, TODOS (tick item 3), status note.
11. **Verify:** as step 5, plus the PR 2 manual checks.

## Tests

These are hostless, in `DailyPlannerTests`, which compiles only Models and
Support. Fixtures follow `PlanTests` and `TodayBlocksTests`.

**PR 1**

- **`PlanTests`:**
  - `plan(startMinute: nil)` creates an open anytime block on today and on
    tomorrow. The estimate is set when there was none and kept when there was
    one. The todo leaves the backlog.
  - Anytime lengths: 0 and −15 return nil; 1440 plans; 1441 and a huge value
    return nil without trapping.
  - The duplicate guard holds. A todo with an open anytime block today isn't
    plannable, timed or anytime, and a second anytime plan returns nil.
  - A failed save leaves the todo in the backlog with its estimate restored,
    for anytime too.
  - `isRemovableFromPlan` on today: an open anytime block is removable at
    08:00 and at 23:59. A done anytime block isn't. Yesterday's isn't.
    Tomorrow's is, as now.
  - `removeFromPlan` of today's anytime block deletes it, and the todo is back
    in the backlog.
  - Update `removeOnTodayTakesOnlyABlockThatHasntStarted`: its anytime case
    flips to removable.
- **`TodayBlocksTests`:** an anytime block planned by `plan` shows in
  `anytime(on:)` and not in `timeline(on:)` (a round trip through the real
  creation path).

**PR 2**

- **`TodayBlocksTests` (block edits):**
  - `makeAnytime` on an open timed block clears the start, keeps the length,
    and moves the block from `timeline(on:)` to `anytime(on:)`. It returns
    false on a done block, on an anytime block, and on a moved, backlog or
    dropped block.
  - `schedule(atStartMinute:)` on an open anytime block sets the start and
    keeps the length. It returns false on a timed block, a done anytime block,
    a start below 0, and a block that would end past midnight (23:30 with
    60 min). 1380 with 60 min is fine.
  - A missed timed block (open, ended before now) can go anytime (D8), and
    `Block.remaining` then counts it in full.
- **`PlanDragItemTests`:**
  - `.block` round-trips through the transfer representation, and so does
    `.todo`.
  - A bare UUID decodes as `.todo`, as before.
  - `block:` followed by junk throws, and so does `block:` with nothing after.
  - The type and visibility tests stay.
- **`EdgeAutoScrollTests`:**
  - With `stopsPastTop`, a pointer above the top edge has velocity 0 and
    `canScroll` is false. Inside the top zone it still scrolls up, at full speed
    right at the edge. The bottom edge is unchanged.
  - Without it, a pointer past the top scrolls at full speed (the existing
    `fullSpeedAtTheEdgeAndPastIt` still passes).
- **`BlockDragTests`:** the new `placedStart(…hours:earliest:)` and
  `appendedStart(…hours:earliest:)` match the existing two-step calls. On
  today at 14:07, a drop at 09:00 lands at 14:15, so D4 is pinned through the
  new entry point.

## Manual verification

On the iPhone 17 Pro and iPad Pro 13" simulators (iOS 26) and the Mac
(macOS 15.7). Use `-clockOffsetDays` to get a carried anytime block onto
today.

**PR 1**

- **The strip on Plan:**
  - It shows on Today and on Tomorrow, empty with the hint, and with rows.
  - With rows: no checkboxes, no tap. A done row (ticked on the Today tab)
    looks done.
  - It sits between the capacity bar and the timeline in both layouts. On
    iPhone, with the all-day row, it leaves a usable timeline above the
    peeking drawer.
- **R11's block:** carry an anytime block to tomorrow in Review. It shows on
  Plan Tomorrow's strip, and Remove from Tomorrow (VoiceOver, Mac context menu)
  deletes it and puts the task back in the backlog.
- **Creating:**
  - Drag a backlog task onto the strip, on both days. The strip tints, the ghost
    row shows, and the block lands in backlog order. The capacity bar goes up by
    its length.
  - An unestimated task gets the prompt, and the ghost row waits with it.
  - "Add to Today (Anytime)" works from VoiceOver and the Mac menu.
  - On iPhone, the drawer lowers for the drag and comes back after it.
- **Remove from Today on today's strip:** offered on an open row at any time of
  day, never on a done row.
- **Today tab:** unchanged. It hides an empty strip, and its rows tick and open.

**PR 2**

- **Anytime → timed:**
  - Drag a strip row onto the timeline on Plan Tomorrow. It lands where
    dropped, and the strip loses the row.
  - On Plan Today and the Today tab: a drop above the now-line shows the ghost
    and pill at the next line after now and lands there. A drop below lands
    where dropped. A 2 h block at 23:30 ends at midnight.
  - "Move to Timeline" appends after the last block, or after now on today.
- **Timed → anytime:**
  - Lift a timeline block and drag it up past the timeline's top. The strip
    lights, the ghost dims, the pill hides, and on iPhone there's a tap. Release:
    the block is in the strip with its length.
  - Drag back below the edge before releasing: a normal move.
  - Hold inside the top zone: the timeline still auto-scrolls up.
  - A resize drag past the top doesn't light the strip.
  - On the Today tab with no anytime rows, a block dragged past the top
    auto-scrolls as before and never goes anytime.
  - "Move to Anytime" works from VoiceOver and the Mac context menu on both
    tabs.
  - A missed block on today can go anytime and loses the missed style.
- **No regressions:**
  - Backlog → timeline drops.
  - Block move and resize, and edge auto-scroll at both edges.
  - The checkbox and tap on Today's strip rows.
  - Foreign text dragged onto either timeline is still refused.

## Risks

- **R1: Overlap with the parallel sessions.**
  - The calendar session edits `PlanDayView` (events, capacity bar busy spans).
    This batch adds the strip between the capacity bar and the timeline, the
    pending drop's `placement`, and in PR 2 the drop dispatch. The hunks stay
    out of `dayEvents`, `allDayRow` and `capacity(nowMinute:)`.
  - The review session may edit the remove functions in `Models/Plan.swift`.
    This batch changes one guard in `isRemovableFromPlan` and widens `plan`'s
    signature.
  - `TodayView` and `DayTimeline` (PR 2) may also be touched by the calendar
    session for event taps. This batch stays out of the events lane.

  Whoever merges second rebases. The note in the shared session notes folder
  lists these hunks.
- **R2: The top edge changes meaning where a strip shows.** Today, dragging a
  block past the top edge scrolls at full speed. With a strip above (E8, E9),
  that's Anytime instead, and fast scrolling up happens in the 44 pt zone inside
  the edge. Someone who overshoots to scroll gets the highlight and the dimmed
  ghost before releasing, and moving back down cancels it. Check on a device.
  Fallback: Anytime needs the pointer more than half a strip row past the edge.
- **R3: Strip rows as drag sources on iOS** compete with their tap, the
  checkbox and the overflow scroll (S1). Fallback: a drag handle on the row's
  trailing edge.
- **R4: A shorter timeline on iPhone.** Plan's always-on strip takes a row, and
  more with rows: up to 3.5 rows, below a capacity bar and up to 2.5 all-day
  rows, above the peeking drawer. At accessibility sizes the caps drop to 2.5
  and 1.5. Accepted with D2. Check the worst case in a preview.
- **R5: The Today tab's timeline takes drops** (E6). It now fills the visible
  height, and its `TimelineDrop` doc comments ("Today doesn't pass one") change.
  A foreign drag is still refused, because `hover` is set only by a strip-row
  drag.
- **R6: Layout shifts after a drop on the Today tab.** Dragging the last row
  out hides the strip, and the timeline grows upward. Making the first anytime
  block can't happen there (D3), but adding a row to a shown strip grows it.
  This happens after the drop, not under the finger, so it's accepted. S4 checks
  that the vanishing drag source doesn't break the drag.
- **R7: Stale payloads.** A strip row's block can be gone by the time the drop
  decodes: midnight, sync, removed in another window. `perform` resolves the
  block by id among the day's open anytime blocks, and `schedule` re-checks.
  The pending-drop midnight rule (plan-tomorrow R12) covers anytime drops
  waiting on the prompt. `hover` outliving a cancelled drag is the existing
  behaviour (plan-tomorrow R13 note).
- **R8: The capacity bar moves on a switch, on today only.** `remaining` counts
  an anytime block in full but a timed one only after now. Sending a missed
  block to anytime raises today's "planned" by its length, since the work is
  still to do. On tomorrow, nothing changes.
- **R9: Pregate cost.** Every `DailyPlanner/**` commit runs the macOS test
  build, so batch the view edits.

## Docs

**`docs/SPEC.md`:**

- § 2 Today, Anytime strip: "**Anytime strip** above the timeline, for tasks
  committed to today without a specific time. Drag a block between the strip
  and the timeline to give it a time or take its time away." (PR 2 adds the
  second sentence.)
- § 3 Step 2: add "An Anytime strip sits above the timeline, also when empty:
  drag a task onto it to commit it to the day without a time. Open blocks can
  be removed from the plan: on today, timed blocks that haven't started and
  anytime blocks." (PR 1)

**`docs/TODOS.md`:**

- PR 1: tick "A way to create anytime blocks" and "Show the planned day's
  anytime blocks on Plan, with Remove".
- PR 2: tick "Drag a block between the Anytime strip and the timeline".
- Add: "Remove from Today or Tomorrow for sighted iPhone users: it's a
  VoiceOver action only on iOS, for timeline blocks and strip rows alike,
  because a long press lifts the block."
- Add, if R2's fallback ships: note the threshold in the auto-scroll item.
