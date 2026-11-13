<!-- /autoplan restore point: "/Users/luca/Projects/daily-planner/.claude/worktrees/calendar-settings-01f003/.gstack/tmp/autoplan/claude-anytime-blocks-999d3e-autoplan-restore-20261113-204925.md" -->
## Implementation plan
# Plan: Anytime blocks

Branch: `claude/anytime-blocks-999d3e` · Base: `main` @ 9d97e15

**Status (2026-11-13): planned, not built.** The user answered D1–D5 on
2026-11-13 and accepted every recommendation. D6–D12 follow from earlier plans
and weren't asked. The /autoplan CEO review's taste decisions (D8 back to its
first rule, anytime → timed refused when it would start before now, R10
accepted) and one user challenge (gating PR 2's drags on use) wait for the
final approval gate. The plan ends with the
review's accepted requirements, after Docs: they're part of the plan, not
TODO lines.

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
  blocks on today (`Plan.swift:109`), because Plan didn't draw them
  (plan-today.md:300-301). An anytime block on tomorrow passes that check, but
  no view offers Remove for it (plan-tomorrow R11).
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
- **Remove for sighted touch users on Plan's timeline blocks (iPhone and
  iPad).** On iOS, Remove from Today or Tomorrow on a timeline block is a
  VoiceOver action only: `BlockContent`'s context menu is Mac-only
  (`BlockView.swift:220`) because a long press is the block's lift. Plan's
  strip rows don't share the problem: nothing else claims their long press,
  so they get the menu on iOS in PR 1 (E8). A follow-up todo covers timeline
  blocks.
- **Ticking or opening a row on Plan's strip.** Plan doesn't tick or open:
  plan-today D12 and plan-tomorrow R10 for the checkbox, and `PlanDayView`
  passes no `onOpen` to its timeline.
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
  anytime". It never hides, so what sits above the timeline doesn't depend on
  whether the day has anytime blocks. Empty, it costs about one row of grid: a
  44 pt row on iPhone or 32 pt on the Mac, scaled with Dynamic Type, plus 2 × 4 pt
  padding and a divider. The hint is one line in `PlanStyle.emptyHintFont`,
  `.tertiary`, led at a row title's inset and centred on the row beside
  "Anytime". At large sizes it scales down to 85% before it truncates, so
  "anytime" isn't the word cut off. With an empty backlog it reads "None"
  instead, since there's nothing to drag. VoiceOver reads the strip as E8
  says. With rows, it grows as on Today: up to
  three rows, then it scrolls at three and a half (two and two and a half at
  accessibility sizes). Hover and pending states never change its height (D12).
  Rejected: a strip that shows only while dragging. The
  timeline would jump down mid-drag, and a cancelled system drag isn't reported,
  so the strip could stay up until the next drop. *(The design review also
  weighed the CEO voice's all-day band and kept the strip. Events are
  read-only and external, while anytime rows tick, drag, count and get
  removed, so one band would blur what a drop on an event means. Tomorrow
  shows no events, so the band would exist only on today. And the Today tab
  already ships the strip.)*

- **D3: Strip ↔ timeline drags work on both tabs.**
  - **Plan (today and tomorrow):** both directions, always, since the strip
    always shows (D2).
  - **Today tab:** anytime → timed always works, because the rows are where
    that drag starts. Timed → anytime works only while the strip shows, meaning
    the day has at least one anytime block. Otherwise, use Plan Today or the
    "Move to Anytime" action.
  - **Non-drag paths, both tabs:** "Move to Anytime" on open timed blocks and
    "Move to Timeline" on open anytime rows. They're VoiceOver actions on both
    platforms, and Mac context menu items. On iPhone and iPad a sighted user
    has no "Move to Anytime" on a timeline block, since its long press is the
    lift. So while the Today tab's strip is hidden, the way there is Plan
    Today. A strip row's long-press menu holds "Move to Timeline" (E8).

  Rejected: Today always showing the strip (a row of grid lost for good), and
  dragging on Plan only.

- **D4: On today, an anytime block dropped above the now-line lands on the first
  grid line at or after now,** like a new block from the backlog (plan-today
  D7). The hover ghost and the time pill show it there, so it never starts out
  missed (R10 covers the minute when now is on a grid line). A
  drop below the now-line lands where it was dropped. "Move to Timeline" places
  the block after the later of the day's last block and now. This holds on both
  tabs. An anytime block that can't fit between that line and midnight isn't
  placed at all: the drop is refused and the block stays anytime, and "Move to
  Timeline" isn't offered for it. Backlog tasks keep plan-today D7's exception
  and end at midnight. *(Added by the CEO review's outside voice: placing such a
  block before now makes it missed at once and shrinks today's "planned"
  without any work done. Taste decision, at the final gate.)*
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
- **D8: Only open blocks switch.** Timed → anytime takes any open timed block,
  missed or under way included: it stays on the day, so tonight's review still
  sees it. Anytime → timed takes any open anytime block. Done blocks keep their
  slot or row on both sides, since they record what happened. *(The CEO spec
  review restricted this on today to blocks that hadn't started, so a miss
  couldn't vanish through anytime-then-Remove. Both CEO voices showed that the
  restriction protects nothing: a missed block can already be moved to a later
  time and then removed, since `Block.move` doesn't check now
  (`Block.swift:122-128`). So D8 is back to its first rule, and the hole in
  plan-today D9 is filed as a todo. Taste decision, at the final gate.)*
- **D9: A drop on today's strip is always allowed,** even at 23:50. An anytime
  block has no time to check against now.
- **D10: The strip keeps backlog order** (`Block.anytime(on:from:)`). A block
  dropped on the strip takes its place in that order, not the drop point. On
  Plan, open rows come first and done rows after them, each group in backlog
  order. Plan can't act on done rows, and since Plan never ticks, nothing jumps.
  The Today tab keeps pure backlog order, so a tick doesn't move a row. *(The
  open-first order is from the design review; taste decision, at the final
  gate.)*
- **D11: Plan's strip rows have no checkbox and no tap,** like Plan's timeline
  blocks. A done row, ticked on the Today tab, keeps its done fill and secondary
  title without the checkbox symbol. Open rows offer Remove (D5) and, in PR 2,
  Move to Timeline.
- **D12: Hover feedback on the strip never changes its height** (D2: no jump
  mid-drag). While a backlog row or a lifted timeline block is over the strip,
  the strip's block column (from the gutter's trailing edge to the trailing
  inset, in `TimelineStyle.shape`; on an overflowing strip, its visible area)
  tints with `PlanStyle.ghostFill` and takes a dashed outline in
  `PlanStyle.ghostStroke`.
  - **Empty strip:** a dashed ghost row replaces the hint, in the same
    height, drawn by `TodoGhost` (E8). It shows the task's or block's title,
    and its length once known; an unestimated task shows none until the
    prompt sets one. That row is the outline then, so the strip draws no
    second dashed box around it.
  - **Strip with rows:** it adds no row, since the block lands in its order
    anyway (D10).
  - **A lifted block over Anytime:** its held ghost fades out, and its
    original stays at `TimelineStyle.originOpacity`, so nothing on the
    timeline suggests it will land there (E9).
  - **While an anytime drop waits on its estimate prompt:** the tint stays,
    and on an empty strip the ghost row stays too, as the timeline's pending
    ghost does.

  *(The design review added the lifted block's ghost row and fade-out, and
  the outline rules.)*
- **D13: A block that lands on the strip is shown landing.** After a saved
  strip drop, an "Add to … (Anytime)" or a "Move to Anytime", the strip
  scrolls to the new row (a `ScrollViewReader` keyed by the block id). The row
  then tints with `PlanStyle.ghostFill` for about a second and fades out. With
  Reduce Motion the scroll jumps, and the tint appears and disappears without
  a fade. Without this, a block that lands in backlog order out of view, or in
  an overflowing strip, shows nothing but a change in the capacity bar.
  *(Design review; reopens the CEO review's CP4.)*
- **D14: Each empty target says what a drop there means.** On an empty Plan
  day, the strip's hint stays "Drag a task here to do it anytime".
  `EmptyPlanMessage`'s hint changes from "Drag a task from the backlog onto
  the timeline." to "Drag a backlog task here to give it a time." The centred
  title stays the strongest text, so timed planning still reads as the main
  path. *(Design review; resolves R11.)*

### Engineering decisions (not product calls)

- **E1: Two PRs.** PR 1 covers items 1 and 2: Plan's strip, Remove, creation by
  drop and by "Add to … (Anytime)". It's low risk and fixes the stuck block
  from plan-tomorrow R11 on its own. PR 2 covers item 3: the payload, strip rows
  as drag sources, timed → anytime through the lift, and the Move actions. Its
  risk is in gestures, and a throwaway spike (S1–S4) goes first.
  - Today nothing outside previews creates an anytime block (no
    `startMinute: nil` in `DailyPlanner/` outside `#Preview` code), so R11's
    stuck block is only reachable through data from the removed debug seed.
    Creation and removal therefore ship together in PR 1, never apart, on
    every platform: on iOS a strip row's long-press menu holds Remove (E8).
  - Queue cost of the split: one extra pregate macOS test build (up to 15
    minutes, plan-tomorrow R8, re-measure) and one extra review. User-facing
    references split cleanly: PR 1 ticks TODOS items 1 and 2 and adds the
    Step 2 SPEC sentence, and PR 2 ticks item 3 and adds the § 2 sentence.
- **E2: `Todo.plan(on:startMinute: Int?, minutes:today:in:)`.** Nil plans an
  anytime block. The bounds check becomes `0 < minutes <= 1440` for anytime, and
  stays as it is for timed blocks. Existing callers compile unchanged. The
  duplicate guard (`isPlannable`), the estimate rule and the save-or-restore
  path stay the same. (PR 1)
- **E3: `Block.isRemovableFromPlan(today:now:)`** returns true for an open
  anytime block on today (D5). One guard in `Models/Plan.swift`, where the
  review session may edit the remove functions too (R1). The doc comments that
  name the old rule change with it: `isRemovableFromPlan`'s, `removeFromPlan`'s
  ("on today and anytime", `Plan.swift:78-86`), and `BlockRemoval`'s own
  ("Only tomorrow's timeline passes one", `BlockView.swift:73-74`) and its
  `allows`'s (`:77-79`), since the strip passes one too. (PR 1)
- **E4: `Block.makeAnytime() -> Bool` and `Block.schedule(atStartMinute:) -> Bool`**
  go in `Models/Block.swift`, next to `move` and `resize`.
  - `makeAnytime` requires `isReschedulable` (open and timed; D8) and clears
    `startMinute`.
  - `schedule` requires an open anytime block and a start that fits
    `0...1440` with its length (`BlockLength.end`). It doesn't check now: the
    caller places the block (D4, E11), as with `Todo.plan`.
  - Both return false and change nothing otherwise.

  No schema change. (PR 2)
- **E5: `PlanDragItem` carries a todo or a block.** It stores
  `source: Source`, with `enum Source { case todo(UUID), block(UUID) }`, under
  the same private type, so `project.yml` doesn't change. The bytes are the bare
  UUID for a todo (as now) and `block:<UUID>` for a block. `init(todoID:)` stays
  and builds `.todo`. `PlanDragItemTests` changes in two places, which compare
  `item.todoID` (`PlanDragItemTests.swift:9`, `:22`): they compare `source`
  instead. The doc comments on `UTType.planDragItem` and `PlanDragItem`
  (`PlanDragItem.swift:6`, `:12`), which describe a backlog row's todo id,
  name both sources. (PR 2)
- **E6: The drag state knows its source.** `TimelineDrop.Ghost` gains
  `kind: PlanDragKind` (`.task` for a backlog row, `.anytimeBlock` for a strip
  row), which the drag start sets. `PlanDragKind` lives in `Support/PlanDrop.swift`
  (E17). Each target declares what it takes: `TimelineDrop.accepts:
  Set<PlanDragKind>` and `AnytimeDrop.accepts`, and its delegate proposes
  `.forbidden` for any other kind. The strip takes only `.task`, so a strip row
  dropped back on its own strip is refused. Plan's timeline takes both. Today's
  timeline takes only `.anytimeBlock`, since the Today tab has no backlog.
  `Ghost` also gains `isEstimated: Bool`, false for an unestimated backlog task
  (its `minutes` stays the 30-minute drawing length), so the strip shows no
  length for it (D12). (PR 1 adds `kind` with `.task` only and `isEstimated`,
  PR 2 adds `.anytimeBlock`)
- **E7: `TimelineDrop.perform` takes the decoded `PlanDragItem`,** not a todo
  UUID: `(PlanDragItem, Double, Date)`. `PlanDayView` dispatches a todo to
  `Todo.plan`, as now, and a block to `Block.schedule`. The block is resolved by
  id among the day's open anytime blocks, and a stale id is ignored. The Today
  tab passes a `TimelineDrop` with `earliestStart` at the first grid line at or
  after now (D4), and its `perform` ignores todos. On both tabs a drop whose
  captured day isn't the day shown (`clock.today` on the Today tab) is
  ignored, and the block id is resolved only among the shown day's open
  anytime blocks, so a decode after midnight can't move yesterday's block.
  The routing itself is `PlanDrop.route` (E17). (PR 2)
- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `isTargeted: TimelineDrop.Ghost?`
  and one `AnytimeStrip.Actions` value** of optional inputs (closures,
  `BlockRemoval` and `AnytimeDrop`), so call sites name only what they use:
  - `toggle` and `open`. Nil draws no checkbox and no tap (D11). Today passes
    both, as now.
  - `removal: BlockRemoval?`, as on the timeline: a VoiceOver action, and a
    context menu item on open rows on every platform. On iOS that's a
    long-press menu, which timeline blocks can't have (their long press lifts
    them) but Plan's strip rows can, since nothing else claims it. In PR 2 the
    menu also holds "Move to Timeline", on both tabs (the Today tab's menu holds
    only that), and S1 checks that it coexists with the rows' `.onDrag`: UIKit
    hands a long press that starts moving from the menu to the drag.
  - `drop: AnytimeDrop?` takes backlog drags. `AnytimeDrop` holds
    `hover: TimelineDrop.Ghost?`, `pending: TimelineDrop.Ghost?` (D12, E12) and
    `perform: @MainActor (PlanDragItem, Date) -> Void`. The date is the day
    shown, captured in `performDrop` before the payload decodes, as
    `TimelineDropDelegate` does (`DayTimeline.swift:894-905`). Its delegate,
    `AnytimeDropDelegate`, lives in `AnytimeStrip.swift` and keeps its own
    targeted state for the tint. `validateDrop` needs a `.task` hover and the
    private type, and the proposal is `.copy`, never `.move` (plan-tomorrow
    R13).
  - `PlanDayView`'s handler mirrors `handleDrop` (`PlanDayView.swift:268-275`):
    it clears `dragged`, ignores a drop whose day is no longer the one shown (a
    decode after midnight, D9) or whose todo has left the backlog, restores the
    drawer, and otherwise schedules the todo with `.anytime` (E12). In PR 1,
    `PlanDragItem` is still a todo id. With E5's `source` in PR 2, the handler
    ignores a `.block`, even under a stale `.task` hover.
  - In PR 2: `dragStart: ((Block) -> Void)?` makes open rows drag sources, and
    `schedule: ((Block) -> Int?)?` adds "Move to Timeline" and returns the start
    the block landed on (nil if refused), so the row can announce it (E15).
    The source row isn't dimmed during a drag: a cancelled system drag isn't
    reported, so a dim could stick. The drag preview is the `AnytimeRow`
    itself (its fill, no checkbox) at `PlanStyle.dragPreviewWidth`, like a
    backlog row's.

  `emptyHint` draws the empty row (D2). VoiceOver reads it as "Anytime, none",
  with the hint "Use a backlog task's Add to Today (Anytime) action" (or
  Tomorrow), since VoiceOver users don't drag. With an empty backlog the row
  reads "None", and VoiceOver hears "Anytime, none" with no hint (D2).
  `isTargeted: TimelineDrop.Ghost?` (PR 2) carries the lifted timeline
  block's title and length, for the tint and, on an empty strip, its ghost row
  (D12). `TodoGhost`, now `private` in
  `DayTimeline.swift:1041-1066`, becomes internal and gains `minutes: Int?`, a
  trailing length label that the timeline leaves nil, so the strip draws the
  same ghost (PR 1). `TodoGhost` keeps its fixed `size`: the strip measures its
  row's width with `onGeometryChange` and passes that width with its row
  height.
- **E9: Timed → anytime extends the block's own lift.** It isn't a system drag,
  since a second long press on timeline blocks would fight the lift. A lifted
  block's gesture keeps reporting after the pointer leaves the timeline: UIKit
  recognizers track a touch outside their view, and so does the Mac's
  `DragGesture`. S2 checks both.
  - Two `DayTimeline` inputs, following `BlockRemoval`'s pattern
    (`BlockView.swift:75-85`), since the timeline has no `today` or `now` dates:
    - `anytimeMove: AnytimeMove?`, `{ allows: (Block) -> Bool, perform: (Block) -> Bool }`.
      The view passes `allows` as `isReschedulable` and `perform` as
      `BlockEditing.makeAnytime`. Both tabs pass it (E14).
    - `anytimeTarget: AnytimeTarget?`, `{ onHover: (TimelineDrop.Ghost?) -> Void }`,
      which passes the hovering block's title and length, and nil when it
      leaves. Nil means no strip sits above the timeline: the Today tab with an
      empty strip.
  - A lift **may go anytime** when both inputs are set, it's a **move** (not a
    resize) and `anytimeMove.allows(block)` (D8). That's decided once, at
    `.began` (`DayTimeline.swift:643-660`), and stored in `DragTracker`
    (`DayTimeline.swift:296-298`), not in `BlockLift`: the tracker outlives the
    drag's end, which the Mac's rebuild branch needs, while the lift's
    `cancel()` clears it.
  - **Auto-scroll is per lift:** the `EdgeAutoScroll` built at `.began` gets
    `stopsPastTop` only for a lift that may go anytime. Every other lift (a
    resize, or any lift while no strip shows) keeps today's full-speed scroll
    past the top.
  - A lift that may go anytime is **over Anytime** while
    `EdgeAutoScroll.isPastTop(x:y:offset:width:margin:wasOver:)` holds (E10) and `allows`
    still holds, checked again on entering that state. Every call site passes
    the pointer in content coordinates, `contentY(location.y)`
    (`DayTimeline.swift:697-699`), with `scrollOffset.y` and the timeline's
    width, so a pointer that leaves sideways (over the backlog pane on iPad or
    the Mac) doesn't count. Then the held ghost fades out and the original
    stays at `TimelineStyle.originOpacity` (D12). The drag pill hides, and iOS
    gives a `.selection` tap on entering; the rigid tap stays for bounds.
    Entering takes the pointer past `-margin`, and leaving takes it 8 pt back
    inside the timeline (E10), so a finger resting at the edge doesn't flicker.
    `onHover` fires only when that state changes, not on every sample.
  - Releasing there ends the lift with no timeline drop and calls
    `anytimeMove.perform`. A saved one bumps `drops`, so iOS gives the light
    tap a saved move gives. If `perform` refuses (the block was ticked or
    removed elsewhere meanwhile), the ghost fades back as on a cancel, nothing
    is written and there's no tap. Moving back below the edge returns to a normal
    move.
  - **The Mac's release.** `isMacDragging`'s reset cancels the lift, and
    `onEnded` rebuilds the drop from the translation when it finds the lift
    gone (`DayTimeline.swift:488-492`, `:783-799`). The two can run in either
    order. So `onEnded` decides "past the top" itself, from the eligibility
    stored in `DragTracker` and `isPastTop(x:y:offset:width:margin:wasOver:)` with
    `contentY(value.location.y)`, `value.location.x` and the current scroll
    offset, and calls `perform` instead of `commit` in both of its branches.
    Otherwise a release over the strip would move the block to the top of the
    visible range. S2 logs the order.
  - **Every way a lift ends calls `onHover(nil)`** if it was over Anytime: a
    release (over Anytime or not), a cancel, `release(unlessAmong:)` when the
    block leaves mid-drag (`DayTimeline.swift:484-486`), the Mac's
    `isMacDragging` reset (`:490-492`) and the timeline disappearing
    (`onDisappear`). Without that, the strip can stay lit.
  - "Above the top edge" is the whole rule, so the views share no coordinate
    space. On both tabs the strip sits right above the timeline, where the
    finger goes. Anything higher counts too: the capacity bar, the all-day row,
    the navigation bar.
- **E10: `EdgeAutoScroll` gains `stopsPastTop` and `isPastTop`.**
  - `stopsPastTop: Bool` is an init parameter. When set, a pointer above the
    top edge scrolls at speed 0 instead of full speed. The 44 pt zone inside the
    edge still scrolls, at full speed at the edge itself.
  - `static func isPastTop(x:y:offset:width:margin:wasOver:) -> Bool` takes a
    content point and the scroll offset, as `travel(from:to:offset:visibleHeight:)`
    does (`EdgeAutoScroll.swift:102`).
    - **Entering:** `wasOver` is false, and it's true when `y - offset <
      -margin` and `0...width` contains `x`.
    - **Staying:** `wasOver` is true, and it stays true until `y - offset > 8`
      (8 pt inside the timeline) or x leaves `0...width`. That hysteresis keeps
      a finger at the edge from flickering.
    - `margin` defaults to 0. R2's fallback sets it to half a strip row, and
      between the edge and the margin nothing scrolls (`stopsPastTop`) and
      nothing lights. iOS's `.changed` and `.ended` and the
    Mac's two `onEnded` branches all call it, so the conversion lives in one
    tested place. (PR 2)
- **E11: Placement moves into `BlockDrag`** as `placedStart(atMinute:minutes:hours:earliest:)`
  and `appendedStart(after:minutes:hours:earliest:)`, which wrap
  `placementBounds` and the existing functions. `earliest` is a grid line, as
  `placementBounds` takes it: callers pass `BlockDrag.firstLine(atOrAfter:)`
  of now's minute on today, and nil on later days. That way `PlanDayView`,
  `TodayView` and the drop delegate place a block the same way. Today
  `PlanDayView.startMinute` does this privately. For anytime → timed they're
  called through `placedStartIfFits` and `appendedStartIfFits`, which return
  nil when the placed start would fall before `earliest` (D4): the drop
  delegate then proposes `.forbidden` with no ghost. VoiceOver omits the row's
  "Move to Timeline", as is its convention. The Mac's context menu shows it
  disabled rather than leaving it out, as macOS keeps unavailable commands
  visible. (PR 2)
- **E12: The pending drop knows its target and its origin.** `PlanDayView.PendingDrop.minute: Double?`
  becomes `placement: .at(Double) | .append | .anytime`, and it gains
  `origin: .drop | .action`, so a prompt opened by "Add to …" announces and one
  opened by a drop doesn't (E15). Its `minutes` becomes `Int?`, nil until the
  prompt's `onChange` reports one: the timeline's waiting ghost draws
  `minutes ?? PlanStyle.unknownEstimateGhostMinutes` as now, and the strip
  shows no length while it's nil (D12). For `.anytime` the timeline's
  `pending` is nil and the strip draws the pending state (D12). The
  estimate prompt path is otherwise unchanged, including the rule that discards
  a pending drop once its day is in the past. (PR 1)
- **E13: `BlockEditing`** gains `makeAnytime(_:)` and
  `schedule(_:at:)`, which are animated, saved and logged like `move`. Its
  `plan` takes `startMinute: Int?`.
- **E14: "Move to Anytime" uses `DayTimeline.anytimeMove`** (E9), passed on
  both tabs whether or not `anytimeTarget` is set, so the action stays on the
  Today tab when its strip is hidden (D3). `BlockContent` offers it where
  `allows` is true, as a VoiceOver action and a Mac context menu item. That
  gives the Today tab's Mac blocks a context menu for the first time, holding
  only this item. (PR 2)
- **E15: The non-drag actions announce their result,** as `BlockContent`'s move
  and remove do (`AccessibilityNotification.Announcement`). Drops stay silent:
  sighted users see where the block lands.
  - "Add to Today" / "Add to Tomorrow" (the existing timed action, which is
    silent today, `PlanBacklogList.swift:36-41`) and "Add to … (Anytime)":
    "<title> added to Today" or "<title> added to Today, anytime". With an
    estimate, it fires from `PlanDayView.add` once the block exists. Through
    the prompt, `place` sets `@State pendingAnnouncement: String?` when a plan
    from an `.action` drop succeeds, and the sheet's `onDismiss`
    (`PlanDayView.swift:85`) posts and clears it. `onConfirm` and `onCancel`
    have already cleared `pendingDrop` by then, so `onDismiss` can't read it.
    Cancel and the midnight discard leave `pendingAnnouncement` nil, so they
    announce nothing.
  - Remove on a strip row: "<title> removed", as on the timeline.
  - "Move to Anytime": "<title> moved to anytime". "Move to Timeline": "Moved
    to <start> to <end>", from the start `schedule` returns.
  - Nothing is announced when the edit returns false.
  - Every one of these posts at high announcement priority: each removes or
    moves the element that has VoiceOver focus, and the focus move would cut a
    default-priority announcement off.

  PR 1 for both Adds and the strip's Remove, PR 2 for the Moves.
- **E16: Saved drops give the iOS light tap they give now; the Mac gives
  none.** A strip drop on Plan goes through `place`, which bumps `planned`. A
  release over Anytime bumps `drops` (E9). An anytime → timed drop on the
  Today tab gets the same `.sensoryFeedback(.impact(weight: .light))` on a
  saved `schedule`, from a counter in `TodayView`. (PR 1 for the strip drop,
  PR 2 for the rest)
- **E17: The drop rules live in `Support/PlanDrop.swift`,** so hostless tests
  reach them:
  - `enum PlanDragKind { case task, anytimeBlock }`, the `Ghost.kind` of E6.
  - `PlanDrop.route(_ item: PlanDragItem, droppedOn day: Date, shown: Date,
    backlogIDs: Set<UUID>, anytimeBlockIDs: Set<UUID>, accepts: Set<PlanDragKind>)
    -> Route`, where `Route` is `.plan(todoID)`, `.schedule(blockID)` or
    `.ignore`. It ignores a drop for a day that isn't the one shown, a kind the
    target doesn't take, and an id that names no backlog todo or open anytime
    block of the shown day.
  - `PlanDayView` and `TodayView` call it from their drop handlers. In PR 1 it
    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)
- **E18: VoiceOver reads Plan top to bottom.** The order is the all-day row
  (sort priority 24×60+3), then the capacity bar, then the Anytime strip
  (+2), then the grid summary (+1), then the blocks. The capacity bar has no
  priority today. `PlanDayView` gives it `24×60+2.5` at its call site, so the
  calendar session's `CapacityBar` file stays untouched. (PR 1)

## Design

### Data flow

```
Backlog row (Plan) ── system drag, kind .task ──┬─► Plan's strip ─► Todo.plan(startMinute: nil)        PR 1
                                                └─► timeline ─────► Todo.plan(startMinute: s)          as now
"Add to … (Anytime)" ──────────────────────────────────────────────► Todo.plan(startMinute: nil)        PR 1

Strip row (Plan, Today) ── system drag, kind .anytimeBlock ─┬─► timeline ─► Block.schedule(atStartMinute: s)   PR 2
                                                            ├─► before now ─► refused, stays anytime (D4)   PR 2
                                                            └─► strip ────► refused (.forbidden)           PR 2
"Move to Timeline" ────────────────────────────────────────────────────────► Block.schedule(atStartMinute: a)  PR 2

Timeline block ── own lift past the top edge (a move) ─► strip ───────────► Block.makeAnytime()              PR 2
"Move to Anytime" (open timed blocks) ─────────────────────────────────────► Block.makeAnytime()              PR 2

Plan's strip row ── "Remove from Today/Tomorrow" ──────────────────────────► Block.removeFromPlan          PR 1
```

`s` is placed by `BlockDrag.placedStart` and `a` by `BlockDrag.appendedStart`,
with `earliest` set to the first grid line at or after now on today (D4) and
nil on tomorrow (E11).

Shadow paths, each of which ends with nothing written:
- **Nil:** the payload doesn't decode (foreign bytes) → `loadTransferable`
  fails and `perform` never runs. A stale id (planned or removed meanwhile) →
  the dispatch finds no backlog todo or open anytime block and ignores it.
- **Empty:** a drop with no `hover` (a drag this view didn't start) → refused
  by `validateDrop`.
- **Error:** the save fails → `Todo.plan` removes the block and restores the
  estimate and rethrows; `BlockEditing` logs it. `makeAnytime` and `schedule`
  follow `move`: the change stays in memory, the failure is logged, and the next
  save retries it.

### Plan's layout

```
┌ all-day row ──────────────┐  today, with all-day events (as now)
├ capacity bar ─────────────┤  unchanged: anytime blocks already count
├ Anytime strip ────────────┤  always on Plan (D2); a drop target (D1)
├ timeline ─────────────────┤  a lifted block past its top edge → Anytime (E9)
└ drawer (iPhone) ──────────┘
```

The strip goes in both `PlanDayView` layouts: the compact `VStack` and the
`twoPanes` column. It sits right above `timeline`, with the same `.bar`
background and bottom divider as the all-day row. On iPhone, a strip-row drag
lowers the drawer like a backlog drag (`lowerDrawer`), so the timeline is
there to drop on.

### The Today tab (PR 2)

- The strip's rows get `dragStart` (sets `dragged`, kind `.anytimeBlock`) and
  "Move to Timeline". The strip still hides when empty.
- `DayTimeline` gets a `drop` (strip rows only, E6 and E7), an `anytimeMove`
  (E9, E14) and, while the strip shows, an `anytimeTarget` (E9). A saved drop
  gives the light tap (E16).
- Today's timeline now fills at least the visible height, as Plan's does
  (`TimelineContent`'s `minHeight` when `drop` is set), so a short range takes
  drops below its last line.

## Files

| File | PR | Change |
| --- | --- | --- |
| `Models/Plan.swift` | 1 | `plan` takes `startMinute: Int?` (E2); `isRemovableFromPlan` allows today's anytime, and its and `removeFromPlan`'s doc comments (E3) |
| `Models/Block.swift` | 2 | `makeAnytime()`, `schedule(atStartMinute:)` (E4) |
| `Support/PlanDragItem.swift` | 2 | Todo or block source and its doc comments (E5) |
| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPastTop(x:y:offset:width:margin:wasOver:)` (E10) |
| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest`, and the fits check (E11) |
| `Support/PlanDrop.swift` (new) | 1, 2 | `PlanDragKind`, `PlanDrop.route` (E6, E17) |
| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, Plan's open-first order, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `isTargeted` |
| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement and origin (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13); strip-row drags, block drops (E7), `anytimeMove` and `anytimeTarget` (E9, E14) |
| `Views/PlanBacklogList.swift` | 1 | Second action: "Add to … (Anytime)" (D1) |
| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start; `makeAnytime`, `schedule` (E13) |
| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6). PR 2: `perform` takes `PlanDragItem` (E7), `anytimeMove`, `anytimeTarget`, per-lift auto-scroll, the lift past the top edge and the Mac release (E9, E14) |
| `Views/BlockView.swift` | 1, 2 | PR 1: `BlockRemoval`'s and its `allows`'s doc comments (E3). PR 2: "Move to Anytime" action and Mac menu item (E14) |
| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` and `anytimeTarget`, drop haptic (E16) |
| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint and outline |
| `DailyPlannerTests/…` | 1, 2 | See Tests |
| `docs/SPEC.md`, `docs/TODOS.md` | 1, 2 | See Docs |

## Steps

Batch the view edits: `.gstack/pregate.json` runs the macOS test build on any
`DailyPlanner/**` change.

**PR 1: Plan's strip, Remove, and creating anytime blocks**

1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2),
   `isRemovableFromPlan` for today's anytime blocks with the doc comments
   (E3), and `Support/PlanDrop.swift` with the `.task` route (E17). Update the
   existing test that expects today's anytime blocks to be refused.
2. **`AnytimeStrip`:** `Actions`, the empty row, removal, the drop target and
   its delegate, and the hover and pending states (E8, D11, D12). `TodoGhost`
   becomes internal with an optional length, and `Ghost` gains `kind` (E6). Today's call site passes
   `Actions(toggle:open:)` and otherwise doesn't change. Previews: Plan's strip
   empty, with rows, with a done row, hovered (empty and with rows), pending,
   with an empty backlog ("None"), and overflowing with a new row landing below
   the fold (D13); Today's previews unchanged.
3. **`PlanDayView` and `PlanBacklogList`:** the strip in both layouts, the
   strip's drop handler (E8), the pending drop's `placement` and `origin`
   (E12), "Add to … (Anytime)" with the estimate prompt (D6), the Add
   announcements (E15), the strip drop's haptic (E16), Remove on the strip,
   `EmptyPlanMessage`'s new hint (D14) and the capacity bar's VoiceOver order
   (E18).
   Previews: tomorrow with Review's carried anytime block (the R11 case),
   today with an empty strip, and an iPhone layout with the all-day row and a
   full strip.
4. **Docs:** SPEC, TODOS (tick items 1 and 2, add the follow-ups), and a status
   note at the top of this plan.
5. **Verify:** `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   the macOS and iOS simulator builds (hostless tests don't compile views),
   then the PR 1 manual checks.

**PR 2: Strip ↔ timeline**

6. **Spike (throwaway, not merged)** on the iPhone 17 Pro simulator and the
   Mac:
   - **S1:** an `.onDrag` on an `AnytimeRow`. On iOS, a tap still opens, a tap
     on the checkbox still ticks, and a long press starts a system drag; in an
     overflowing strip, a swipe still scrolls; a long press that doesn't move
     opens the row's menu, and one that moves starts the drag. On the Mac, a
     click opens, a click on the checkbox ticks, and a click-drag starts a
     system drag.
   - **S2:** a lifted timeline block's UIKit long press, and the Mac's
     `DragGesture`, keep reporting with the pointer over the strip and the bars
     above the timeline. On the Mac, log the order on release: `isMacDragging`'s
     reset, then `onEnded` (E9).
   - **S3:** a strip-row drag lowers the iPhone drawer, and the strip refuses
     its own row. (Hover between the two drop targets is checked in PR 1.)
   - **S4:** dragging the last row out of Today's strip, which hides the strip
     and its drag source on drop, doesn't strand the drag.

   If S1 fails, the fallback is a drag handle on the trailing edge of rows on
   both tabs, so the strip behaves the same everywhere; it's put to the user
   before it's built. If S2 fails, timed → anytime falls back to "Move to
   Anytime" only, which is also put to the user.
7. **Model, tests first:** `makeAnytime`, `schedule` (E4), the fits check (E11),
   `PlanDragItem`'s block source and the two test edits (E5),
   `EdgeAutoScroll.stopsPastTop` and `isPastTop(x:y:offset:width:margin:wasOver:)`
   (E10), placement in `BlockDrag` (E11), and `PlanDrop.route`'s
   `.anytimeBlock` path (E17).
8. **Anytime → timed:** strip rows as drag sources, "Move to Timeline",
   `.anytimeBlock` in `Ghost.kind` (E6), `TimelineDrop.perform` with
   `PlanDragItem`, `PlanDayView`'s dispatch, the strip handler ignoring
   `.block` (E8), Today's timeline drop (E7) and its haptic (E16).
9. **Timed → anytime:** `anytimeMove` and `anytimeTarget`, eligibility and
   auto-scroll decided at `.began`, the lift past the top edge, every
   `onHover(nil)` exit and the Mac release (E9), the strip's targeted state,
   and "Move to Anytime" (E14), on both tabs.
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
- **`PlanDropTests`** (new): `route` of a `.task` item for a backlog todo on the
  shown day gives `.plan`; it gives `.ignore` for a day that isn't the one
  shown (a decode after midnight), a todo no longer in the backlog, and a
  target whose `accepts` lacks `.task`.

**PR 2**

- **`TodayBlocksTests` (block edits):**
  - `makeAnytime()` on an open timed block, missed or under way included (D8),
    clears the start, keeps the length, and moves the block from
    `timeline(on:)` to `anytime(on:)`. It returns false and changes nothing on
    a done block, an anytime block, and a moved, backlog or dropped block.
  - `schedule(atStartMinute:)` on an open anytime block sets the start and
    keeps the length. It returns false on a timed block, a done anytime block,
    a start below 0, and a block that would end past midnight (23:30 with
    60 min). 1380 with 60 min is fine.
- **`PlanDropTests`:** `route` of a `.block` item for an open anytime block
  of the shown day gives `.schedule`; it gives `.ignore` for a block of another
  day, a block that's no longer anytime or open, a strip target (`accepts` is
  `.task` only), and a `.todo` item on the Today tab (`accepts` is
  `.anytimeBlock` only).
- **`PlanDragItemTests`:**
  - `.block` round-trips through the transfer representation, and so does
    `.todo`.
  - A bare UUID decodes as `.todo`, as before.
  - `block:` followed by junk throws, and so does `block:` with nothing after.
  - The type and visibility tests stay; the two that read `todoID` compare
    `source` instead (E5).
- **`EdgeAutoScrollTests`:**
  - `isPastTop(x:y:offset:width:margin:wasOver:)` with offsets 0, 120 and 900: true
    for a y just above the visible top (`offset - 1`) with x inside the width,
    false at the top (`offset`) and below, false for x below 0 or past the
    width. With a margin of 22, true only above `offset - 22`. With
    `wasOver` true it stays true up to `offset + 8` and turns false past it,
    and turns false when x leaves the width.
  - With `stopsPastTop`, a pointer above the top edge has velocity 0 and
    `canScroll` is false. Inside the top zone it still scrolls up, at full speed
    right at the edge. The bottom edge is unchanged.
  - Without it, a pointer past the top scrolls at full speed (the existing
    `fullSpeedAtTheEdgeAndPastIt` still passes).
- **`BlockDragTests`:** the new `placedStart(…hours:earliest:)` and
  `appendedStart(…hours:earliest:)` pass `hours` and `earliest` through to
  `placementBounds` (one case each, with a non-nil `earliest`). D4's placement
  itself is already pinned by `aDropAboveNowLandsOnTheFirstLineAfterIt` and
  `appendingStartsAfterTheLaterOfTheLastBlockAndNow`
  (`BlockDragTests.swift:249`, `:283`). `placedStartIfFits` and
  `appendedStartIfFits` return nil at 23:30 for a 2 h block and at 23:50 for a
  15-minute one (`earliest` past what fits before midnight), and the start for
  a block that fits.

## Manual verification

On the iPhone 17 Pro and iPad Pro 13" simulators (iOS 26) and the Mac
(macOS 15.7). To get an anytime block onto tomorrow from a fresh store: drop a
task on Plan Today's strip, then from 18:00 run the evening review and choose
Tomorrow for it. `-clockOffsetDays` then makes that tomorrow today.

**PR 1**

- **The strip on Plan:**
  - It shows on Today and on Tomorrow, empty with the hint, and with rows.
  - With rows: no checkboxes, no tap. A done row (ticked on the Today tab)
    looks done.
  - It sits between the capacity bar and the timeline in both layouts. On
    iPhone, with the all-day row, it leaves a usable timeline above the
    peeking drawer.
- **R11's block:** carry an anytime block to tomorrow in Review (recipe above).
  It shows on Plan Tomorrow's strip, and Remove from Tomorrow (VoiceOver, Mac
  context menu) deletes it, puts the task back in the backlog and announces
  "<title> removed".
- **Creating:**
  - Drag a backlog task onto the strip, on both days. The strip tints and
    outlines, the ghost row replaces the hint on an empty strip, a strip with
    rows doesn't grow, and the block lands in backlog order. The capacity bar
    goes up by its length.
  - Move a backlog drag between the strip and the timeline: only one target
    shows its ghost at a time, and the timeline's ghost clears over the strip.
  - An unestimated task gets the prompt, and the strip's pending state waits
    with it. Cancel: the pending state clears and nothing is created.
  - "Add to Today (Anytime)" works from VoiceOver and the Mac menu, prompts for
    an unestimated task, and announces the result (E15), heard in full after the
    prompt closes, on iOS and the Mac. The timed "Add to Today" announces too.
  - The strip's pending ghost row shows no length for an unestimated task until
    the prompt sets one.
  - On iPhone, a strip drop gives the light tap a timeline drop gives (E16).
  - VoiceOver reads the empty strip as "Anytime, none" with the Add hint.
  - "Add to Today" from VoiceOver on a task with an estimate is heard in full
    too, although its row leaves the list (E15).
  - The "Empty" and "Today, empty" previews: the strip says "Drag a task here
    to do it anytime", and the timeline says "Drag a backlog task here to give
    it a time" under its title (D14).
  - With an empty backlog, the empty strip reads "None".
  - A drop or "Add to … (Anytime)" into an overflowing strip scrolls to the new
    row and tints it for about a second; with Reduce Motion, no animation
    (D13).
  - VoiceOver on Plan reads the all-day row, then the capacity bar, then
    Anytime, then the grid (E18).
  - Plan's strip lists open rows before done ones (D10).
  - On iPhone, the drawer lowers for the drag and comes back after it.
- **Remove from Today on today's strip:** offered on an open row at any time of
  day, never on a done row.
- **iPhone and iPad:** a long press on an open strip row on Plan opens a menu
  with Remove from Today (or Tomorrow), with no VoiceOver needed.
- **Today tab:** unchanged. It hides an empty strip, and its rows tick and open.

**PR 2**

- **Anytime → timed:**
  - Drag a strip row onto the timeline on Plan Tomorrow. It lands where
    dropped, and the strip loses the row.
  - On Plan Today and the Today tab: a drop above the now-line shows the ghost
    and pill at the first line at or after now and lands there. A drop below lands
    where dropped. At 23:30 a 2 h strip row is refused (no ghost) and stays
    anytime, and "Move to Timeline" isn't offered for it (D4).
  - Dropping a strip row back on its own strip is refused.
  - A dragged strip row isn't dimmed, and its preview is the row itself.
  - Late in the day, the Mac menu shows "Move to Timeline" disabled for a
    block that can't fit (E11).
  - "Move to Timeline" appends after the last block, or after now on today,
    and announces where the block went.
- **Timed → anytime:**
  - Lift a later block and drag it up past the timeline's top. The strip
    lights, the held ghost fades out while the original stays faded, the pill
    hides, and on iPhone there's a light selection tap. Over an empty strip,
    a ghost row shows the block's title and length. Release: the block is in
    the strip with its length, scrolled into view (D13).
  - Rest a finger right at the top edge: the strip doesn't flicker on and off
    (E10's hysteresis).
  - On the Mac, the same release goes anytime, not to the top of the visible
    range (E9).
  - Drag back below the edge before releasing: a normal move. Cancel the lift
    (iPhone: switch apps mid-hold): the strip unlights.
  - Hold inside the top zone: the timeline still auto-scrolls up.
  - With the timeline scrolled to the top, move a block to the first slot: it
    lands there, and an overshoot past the edge lights the strip, which moving
    back down undoes (R2).
  - iPad and Mac: drag a lifted block up and left over the backlog pane. The
    strip doesn't light (E9's x check).
  - A resize drag past the top doesn't light the strip and still scrolls at
    full speed.
  - A missed or under-way block on today goes anytime like any other and loses
    the missed style (D8).
  - iPhone and iPad (PR 2): the strip row's long-press menu also offers "Move
    to Timeline", and a long press that moves still starts the drag (S1).
  - On the Today tab with no anytime rows, a block dragged past the top
    auto-scrolls as before and never goes anytime. "Move to Anytime" (Mac menu,
    VoiceOver) still works there, and the strip appears with the block.
  - "Move to Anytime" works from VoiceOver and the Mac context menu on both
    tabs and announces the result (E15).
  - On iPhone, a release over Anytime and an anytime → timed drop on the Today
    tab each give the light tap (E16).
- **No regressions:**
  - Backlog → timeline drops.
  - Block move and resize, and edge auto-scroll at both edges.
  - The checkbox and tap on Today's strip rows.
  - Tapping a calendar event on the Today tab still opens it, now that the
    timeline takes drops.
  - Foreign text dragged onto either timeline is still refused.

## Risks

- **R1: Overlap with the parallel sessions.**
  - The calendar session edits `PlanDayView` (events, capacity bar busy spans).
    This batch adds the strip between the capacity bar and the timeline, the
    pending drop's `placement`, the Add announcements, and in PR 2 the drop
    dispatch. The hunks stay out of `dayEvents`, `allDayRow` and
    `capacity(nowMinute:)`.
  - The review session may edit the remove functions in `Models/Plan.swift`.
    This batch changes one guard in `isRemovableFromPlan`, two doc comments,
    and widens `plan`'s signature.
  - `DayTimeline` in PR 1 changes in two small places: `TodoGhost` becomes
    internal with an optional length label, and `Ghost` gains `kind`. `TodayView` and `DayTimeline` in PR 2 may also be touched by
    the calendar session for event taps. This batch stays out of the events
    lane.

  Whoever merges second rebases. The note in the shared session notes folder
  lists these hunks.
- **R2: The top edge changes meaning where a strip shows.** Today, dragging a
  block past the top edge scrolls at full speed. With a strip above (E9, E10),
  that's Anytime instead for a move, and fast
  scrolling up happens in the 44 pt zone inside the edge. Someone who
  overshoots to scroll gets the highlight and the dimmed ghost before
  releasing, and moving back down cancels it. The same goes for a move to the
  first slot with the timeline scrolled to the top, where the first hour line
  sits 12 pt below the edge. Check both on a device. Fallback: Anytime needs
  the pointer more than half a strip row past the edge (`margin`, E10).
- **R3: Strip rows as drag sources on iOS** compete with their tap, the
  checkbox and the overflow scroll (S1). Fallback: a drag handle on the row's
  trailing edge, on both tabs.
- **R4: A shorter timeline on iPhone.** Plan's always-on strip takes a row, and
  more with rows: up to 3.5 rows, below a capacity bar and up to 2.5 all-day
  rows, above the peeking drawer. At accessibility sizes the caps drop to 2.5
  and 1.5. Accepted with D2. Target: at least 3 hours of grid visible on the
  iPhone 17 Pro at default text size in that worst case. The design review's
  rough count leaves about 325 pt, about 5 hours [estimated; measure in the
  preview]. If it shows less, Plan's strip caps at 2.5 rows on compact width.
- **R5: The Today tab's timeline takes drops** (E7). It now fills the visible
  height, and its `TimelineDrop` doc comments ("Today doesn't pass one") change.
  A foreign drag is still refused, because `hover` is set only by a strip-row
  drag. Event taps go through the same content, so their check is in the
  manual list.
- **R6: Layout shifts after an edit on the Today tab.** Dragging the last row
  out hides the strip, and the timeline grows upward. "Move to Anytime" on a
  Today tab with a hidden strip shows it, and the timeline shrinks. Adding a
  row to a shown strip grows it. Each happens after the edit, not under the
  finger, so it's accepted. S4 checks that the vanishing drag source doesn't
  break the drag.
- **R7: Stale payloads.** A strip row's block can be gone by the time the drop
  decodes: midnight, sync, removed in another window. `perform` resolves the
  block by id among the day's open anytime blocks, and `schedule` re-checks.
  The pending-drop midnight rule (plan-tomorrow R12) covers anytime drops
  waiting on the prompt. `hover` outliving a cancelled drag is the existing
  behaviour (plan-tomorrow R13 note); its `kind` outlives it the same way, and
  only decides which target proposes `.copy`.
- **R8: The capacity bar on a switch, on today.** `remaining` counts an
  anytime block in full but a timed one only after now. Sending a missed or
  under-way block to anytime raises today's "planned" by what had passed of
  it, since the work is still to do (D8). Anytime → timed never lands before
  now (D4), so it counts in full. On tomorrow, nothing changes.
- **R9: Pregate cost.** Every `DailyPlanner/**` commit runs the macOS test
  build, so batch the view edits.
- **R10: A placed block can start at once.** Two cases:
  - Placement uses the first grid line at or after now (plan-today D7), and
    now's minute sits on a grid line one minute in fifteen. A block dropped or
    added then, at 14:15:30 say, starts at 14:15.
  - Late in the day, a backlog task is kept before midnight (plan-today D7's
    exception): a 2 h task dropped at 23:30 lands at 22:00. Anytime blocks are
    refused instead (D4).

  Either way Remove (plan-today D9) refuses the block straight away. It can
  still go anytime (D8) or move. The first case holds for backlog drops today
  as well. Accepted for this plan and filed as a todo, since fixing it means
  changing one of plan-today's rules (D7's placement or D9's "after now").
- **R11: Two drag hints on an empty Plan day.** Resolved by the design
  review: each target says what a drop there means (D14). The all-day band
  was weighed and the separate strip kept (D2's note).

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
- Add: "Remove from Today or Tomorrow for sighted touch users on Plan's
  timeline blocks (iPhone and iPad): it's a VoiceOver action only on iOS,
  because a long press lifts the block. Plan's strip rows have a long-press
  menu since the anytime PR."
- Add: "Misses can leave Review: a missed block can be moved to a later time
  (or sent to anytime) and then removed. If review history matters, record the
  miss on the block independently of where it sits now (plan-today D9)."
- Add: "Anytime blocks as the day's list: change an anytime block's length
  without giving it a time, and reorder the strip apart from the backlog, if
  daily use leans on the strip."
- Add: "A 'Today' toggle in quick entry that captures straight onto today's
  strip, if planning anytime work from the Plan tab proves slow."
- Add: "A placed block can start at once: on now's grid line (at 14:15:30 it
  lands at 14:15), or, for a backlog task late in the day, when it's kept
  before midnight (2 h at 23:30 lands at 22:00). Remove then refuses it
  straight away. Decide whether placement should change (plan-today D7) or
  'hasn't started' should include a start equal to now's minute (D9)" (R10).
- Add: "Reveal a block placed by a menu action ('Add to …', 'Move to
  Timeline') when it lands outside the visible part of the timeline: sighted
  Mac users get no feedback otherwise (VoiceOver users get an announcement)."
- Add, if R2's fallback ships: note the threshold in the auto-scroll item.

<!-- autoplan-accepted:ceo -->
- PR 1 ships creating anytime blocks and removing them together, never one without the other. E1 states the split's queue cost (one extra pregate build and review) and which TODOS and SPEC lines each PR changes. Verify: PR 1's diff contains both the strip drop / Add to … (Anytime) path and Remove on the strip.
- The non-drag actions announce their result through `AccessibilityNotification.Announcement` at high priority (E15): the timed "Add to Today/Tomorrow" "<title> added to Today" and Add to … (Anytime) "<title> added to Today, anytime" (or Tomorrow), fired once the block exists, and through the estimate prompt from the sheet's `onDismiss` (the pending drop's `origin` is `.action`, E12); strip Remove "<title> removed"; Move to Anytime "<title> moved to anytime"; Move to Timeline "Moved to <start> to <end>" from the start `schedule` returns. Drops stay silent. No announcement when the edit returns false. Verify: the manual VoiceOver checks in PR 1 and PR 2, on iOS and the Mac.
- The empty strip on Plan reads to VoiceOver as "Anytime, none" with the hint "Use a backlog task's Add to Today (Anytime) action" (Tomorrow on tomorrow). Verify: the PR 1 manual VoiceOver check.
- (Taste, provisional until the final gate) D8: any open timed block can go anytime, missed or under way included, by a move lift or "Move to Anytime"; `Block.makeAnytime()` requires `isReschedulable`. Verify: the `makeAnytime` tests and the PR 2 missed-block check.
- The strip's height never changes with hover or pending state (D12): tint and dashed outline always; the ghost row only replaces the empty hint; a lifted timeline block only tints and outlines. Verify: the PR 1 hover checks and previews.
- The drag state carries its source (`TimelineDrop.Ghost.kind`, E6): the strip accepts only `.task` and refuses its own rows; Plan's timeline accepts both; Today's timeline accepts only `.anytimeBlock`. Verify: the PR 2 manual check for a row dropped on its own strip.
- "Move to Anytime" reaches `BlockContent` through `DayTimeline.anytimeMove`, passed on both tabs whether or not the strip shows, and is offered where `allows` is true (E14). Verify: the PR 2 Today-tab check with a hidden strip.
- Timed → anytime by lift (E9, E10): `DayTimeline` takes `anytimeMove: AnytimeMove?` (`allows`, `perform`) and `anytimeTarget: AnytimeTarget?` (`onHover`); whether a lift may go anytime (both set, a move, `allows`) is decided at `.began`, and only such a lift gets `stopsPastTop`, so every other lift keeps full-speed scroll past the top; `onHover` fires on change only, and every lift exit calls `onHover(false)` (release, cancel, `release(unlessAmong:)`, the Mac's `isMacDragging` reset, `onDisappear`); the Mac's `onEnded` decides past-the-top with `EdgeAutoScroll.isPastTop(x:y:offset:width:margin:)` from `contentY(value.location.y)`, `value.location.x` and the scroll offset, whichever order the reset and `onEnded` run in, and calls `perform`, not `commit`; a saved release bumps `drops`. Verify: `EdgeAutoScrollTests` (`isPastTop` with non-zero offsets, `stopsPastTop`), spike S2's release-order log, and the PR 2 Mac, cancel and resize-scroll checks.
- Spec-review corrections carried into the plan: the doc comments of `isRemovableFromPlan`, `removeFromPlan` and `BlockRemoval.allows` change with E3; `PlanDragItemTests`' two `todoID` reads compare `source` (E5); `earliest` is a grid line (E11); the new `BlockDragTests` only check pass-through; PR 1's manual list checks hover between the strip and the timeline; the S1 fallback handle goes on both tabs; R6 and R8 reflect D3 and D8. Verify: the Steps, Tests and Manual verification sections as written.
- The strip's drop (E8): `AnytimeDrop` holds `hover`, `pending` and `perform(PlanDragItem, Date)` with the day captured in `performDrop`; `PlanDayView`'s handler clears `dragged`, ignores a drop for a day no longer shown or a todo no longer in the backlog, restores the drawer, and in PR 2 ignores a `.block`. Verify: the PR 1 creating checks; a drop decoded after midnight is a code-review check.
- The strip's ghost row shows a length only once known (D12); `TodoGhost` becomes internal with an optional length label that the timeline leaves nil. Verify: the PR 1 pending check.
- Saved drops give the iOS light tap (E16): a strip drop through `planned`, a release over Anytime through `drops`, an anytime → timed drop on the Today tab through a `TodayView` counter. Verify: the PR 1 and PR 2 haptic checks on iPhone.
- R10's edge (a placed block can start at once on now's grid line, and a backlog task kept before midnight late in the day) is accepted for this plan and filed as a TODO with PR 1. Verify: the TODOS diff.
- Drop routing (E6, E7, E17): `Support/PlanDrop.swift` holds `PlanDragKind` and `PlanDrop.route`, which ignores a drop for a day other than the one shown, a kind the target doesn't accept (`TimelineDrop.accepts`, `AnytimeDrop.accepts`), and an id that names no backlog todo or open anytime block of the shown day; both tabs route through it. Verify: `PlanDropTests` (PR 1 `.task`, PR 2 `.anytimeBlock`).
- Lift eligibility (E9): stored in `DragTracker` so the Mac's rebuild branch still has it; `allows` re-checked on entering the over-Anytime state; a refused release fades back with no write and no tap; `isPastTop(x:y:offset:width:margin:)` gets content coordinates (`contentY`) at all four call sites and ignores a pointer outside the timeline's width. Verify: `EdgeAutoScrollTests` and the PR 2 first-slot and backlog-pane checks.
- Prompt-path announcement (E15): `place` sets `pendingAnnouncement` for a successful `.action` plan, and the sheet's `onDismiss` posts and clears it; Cancel and the midnight discard announce nothing; every E15 announcement posts at high priority. Verify: the PR 1 VoiceOver checks, direct and through the prompt.
- No made-up length (D12, E6, E12): `Ghost.isEstimated` and an optional `PendingDrop.minutes` let the strip show no length for an unestimated task; `TodoGhost` keeps its fixed size, with the strip passing its measured row width. Verify: the PR 1 pending check.
- R11 (two drag hints on an empty Plan day) is owned by the design phase; PR 1 leaves both until it decides. Verify: the "Empty" and "Today, empty" previews.
- iOS Remove on Plan's strip rows (E1, E8): a long-press context menu on open strip rows on iPhone and iPad holds Remove from Today/Tomorrow in PR 1, so creation never ships without a sighted way back; PR 2 adds "Move to Timeline" to that menu on both tabs, and S1 checks the menu coexists with `.onDrag`. Verify: the PR 1 iPhone/iPad menu check and S1.
- (Taste, provisional until the final gate) Anytime → timed on today never lands before now (D4, E11): `placedStartIfFits` and `appendedStartIfFits` return nil when the placed start would fall before `earliest`, the drop is refused with no ghost and "Move to Timeline" isn't offered; backlog tasks keep plan-today D7's midnight exception. Verify: the `BlockDragTests` fits cases and the PR 2 23:30 check.
- Three TODOs are added with PR 1 beyond those listed before: the review-history hole (misses leave Review through move or anytime and then Remove), anytime length editing and strip reordering, and a quick-entry "Today" toggle. Verify: the TODOS diff.
<!-- /autoplan-accepted:ceo -->
## Review record

/autoplan run `claude-anytime-blocks-999d3e-20261113-204925`, started
2026-11-13. Base `main` @ 9d97e15. UI scope: yes (nine view files). DX scope:
yes by the scope tool's term count ("action" ×13, VoiceOver actions), so the DX
phase runs even though this is an end-user app.

### Phase 1: CEO review, Step 0

**Pre-review system audit.**

- `origin/main` is at 9d97e15, this branch's base. No commit since touches
  `AnytimeStrip`, `PlanDayView`, `Plan.swift`, `DayTimeline` or `TodayView`, so
  none of this plan is already done.
- No stashes. No TODO or FIXME comments in the touched Swift files.
- Busiest files in the last 30 days: `Views/DayTimeline.swift` (15 commits),
  `Views/TodayView.swift` (13), `Models/Block.swift` (9) and
  `Views/BlockView.swift` (9). PR 2 adds to the first and third.
- In flight, in sibling worktrees on the same base: review-lifecycle (may edit
  `Plan.swift`'s remove functions), evening-reminder, and plan-calendar-events
  (edits `PlanDayView`'s events and capacity bar). R1 covers the overlap.
- Related TODOS: "Scope Today's block fetch to the day" (Plan's strip reads
  the same all-block `@Query`), "⌥↑/⌥↓ move … the focused block" (a later
  keyboard path to anytime), and app-wide undo.

**Retrospective check.** Earlier reviews fixed the drop payload twice: plain
text dropped into text fields (plan-tomorrow R13, fixed by the private type in
#36), and a `.move` proposal made TextEdit delete dragged text (fixed by
proposing `.copy`). This plan reuses both fixes for the strip's delegate. The
recurring hotspot is `DayTimeline.swift` (1241 lines, the busiest file).
E7 and E9 add another drop source and a new lift exit to it, an architectural
concern carried into Section 1.

**Taste calibration.**
- Patterns to follow: `Support/BlockDrag.swift` (pure, tested placement math),
  `Models/Plan.swift` (`plan` and `removeFromPlan`: documented guards and a
  save-or-restore path), and `Support/EdgeAutoScroll.swift` (gesture rules kept
  out of the view, so hostless tests reach them).
- Patterns to avoid: `DayTimeline.swift`'s size, and placement logic duplicated
  between `PlanDayView.startMinute` and `TimelineDropDelegate.dropUpdated`,
  which E11 consolidates.

**Landscape check** (WebSearch; Aside not installed; queries named no user
data).
- **Layer 1:** a day list of committed but untimed tasks beside a timeline,
  with drag from the list onto a slot, is the standard shape. Things 3 has
  Today with This Evening and an Anytime list; Sunsama and Ellie put a day
  column beside the calendar and timebox by dragging.
- **Layer 2:** 2026 time-blocking apps (TimeFinder's task bucket, ToBlock's
  Plan Tomorrow with unscheduled tasks, DayBox's inbox → timeline) all pair an
  unscheduled bucket with drag-to-slot and carry-forward.
- **Layer 3:** the plan follows that convention. One place it departs, on
  purpose: the strip is secondary to the timeline (a slim row) where most of
  those apps make the untimed list primary. That fits this app's
  timeline-first SPEC, so no eureka.
- Sources: [TimeFinder](https://appshunter.io/ios/app/timefinder/id1347447233),
  [ToBlock](https://apps.apple.com/us/app/toblock/id6760194705),
  [DayBox](https://apps.apple.com/app/id6761196431),
  [Ellie](https://ellieplanner.com/comparisons/sunsama-alternative),
  [Things 3 vs Sunsama](https://akiflow.com/blog/sunsama-vs-things-3).

**Prior learnings applied:** `hostless-tests-skip-views` (confidence 9/10,
2026-11-11). The plan's verify steps already build for macOS and the iOS
simulator as well as running the tests. Brain context is cold (no digests).

#### 0A. Premise challenge

The real problem: SPEC makes "anytime" half of what a block is, but the app
can only display and tick one. It can't create one, can't show or remove one on
Plan, and can't give one a time or take a time away. The plan addresses that
directly, not a proxy.

The do-nothing cost is smaller than the plan's Goal implies. Nothing outside
previews creates an anytime block (grep: no `startMinute: nil` in
`DailyPlanner/` outside previews), so a fresh store never gets one, and
plan-tomorrow R11's stuck block is reachable only through data from the
removed debug seed. Doing nothing leaves a dead strip and a dead SPEC concept
rather than a live bug. The real risk is shipping creation without removal,
which PR 1 avoids by bundling them (E1 now says so).

SPEC's "Stay lean: add features only when they are missed in daily use"
argues for proving PR 1 before investing in PR 2's gestures. The user asked for
all three todos and answered D3 for drag on both tabs, so the premise stands
(P6). Whether to gate PR 2 on PR 1's use goes to the outside voices.

#### 0B. Existing code leverage

| Sub-problem | Existing code | Plan |
| --- | --- | --- |
| Draw the strip | `Views/AnytimeStrip.swift` | Reused with optional inputs (E8) |
| List a day's anytime blocks | `Block.anytime(on:from:)` (`Block.swift:157`) | Reused as is |
| Count them in capacity | `Block.committed` / `remaining` (`Plan.swift:67`, `:120`) | Unchanged |
| Take a drop | `TimelineDropDelegate`, `PlanDragItem` (`PlanDragItem.swift:9`) | Same pattern for the strip; payload extended (E5) |
| Ask for an estimate | `EstimatePrompt`, `PendingDrop` | Reused; placement enum (E12) |
| Remove | `BlockRemoval`, `isRemovableFromPlan` (`Plan.swift:103`) | Reused; one guard (E3) |
| Place a block | `BlockDrag.placementBounds/placedStart/appendedStart` | Wrapped, not rebuilt (E11) |
| Auto-scroll | `EdgeAutoScroll` | One flag (E10) |
| Lift and commit | `BlockLift`, `BlockEditing` | Extended (E9, E13) |

Nothing is rebuilt. The one new mechanism is the lift's exit past the
timeline's top (E9). The alternative, system drag for timeline blocks, would
fight the 0.3 s hold (`TimelineStyle.swift:143`), as today-block-drag O-M6 found.

**Premise table**

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | Today hides an empty strip | `TodayView.swift:41`, `:44` | verified |
| P2 | Nothing outside previews creates anytime blocks; Review carries them | grep of `DailyPlanner/`; `Review.swift:337` | verified |
| P3 | Plan draws no strip | `PlanDayView.swift` (no `AnytimeStrip`) | verified |
| P4 | Today's anytime blocks aren't removable | `Plan.swift:109` | verified |
| P5 | `Todo.plan` can't create an anytime block | `Plan.swift:31-32` | verified |
| P6 | Move and resize refuse anytime blocks | `Block.swift:117`, `:122` | verified |
| P7 | Backlog drags use a private type | `PlanDragItem.swift:9`, `project.yml:29` | verified |
| P8 | Block context menus are Mac-only | `BlockView.swift:220-223` | verified |
| P9 | A pointer past the top edge scrolls at full speed | `EdgeAutoScroll.swift:23-25` | verified |
| P10 | A timeline with a drop fills the visible height | `DayTimeline.swift:508` | verified |
| P11 | R11's stuck block is live in normal use | P2 | corrected: reachable only through seed data |

unverified=0

**Reality rows**

- REALITY: premise-table pass 11 premises, 10 verified and 1 corrected (P11), unverified=0 `DailyPlanner/Models/Plan.swift:109`
- REALITY: already-done pass origin/main @ 9d97e15 equals the base; no commit since touches the named files `DailyPlanner/Views/PlanDayView.swift:1`
- REALITY: surface-check pass the `DailyPlanner` scheme target, the `-clockOffsetDays` argument and `.gstack/pregate.json` exist `project.yml:17`
- REALITY: binding-decisions pass no logged branch decisions; D1–D5 are the user's answers and no overruled default comes back `docs/plans/anytime-blocks.md:73`
- REALITY: numbers pass 44/32 pt rows [measured: `DailyPlanner/Views/TimelineStyle.swift:112-117`], 3/3.5 and 2/2.5 rows [measured: `DailyPlanner/Views/TimelineStyle.swift:123-124`], 44 pt zone [measured: `DailyPlanner/Support/EdgeAutoScroll.swift:30`], 0.3 s hold [measured: `DailyPlanner/Views/TimelineStyle.swift:143`], ~19 files [estimated], 15 min pregate [re-measure before gate: `docs/plans/plan-tomorrow.md:860`]
- REALITY: deferred-asks pass no linked issue (`gh issue list --search anytime` is empty) `docs/TODOS.md:42`
- REALITY: pr-count finding no ship-policy, so the default is one PR per wave; the two-PR split didn't state its queue cost (fixed in E1) `docs/plans/anytime-blocks.md:153`

`PLAN_REALITY: phase=ceo rows=7/7 missing=none unverified=0 verdict=complete`

#### 0C. Dream state

```
  CURRENT STATE                  THIS PLAN                       12-MONTH IDEAL
  Anytime exists in the   --->   Create on Plan (drop, action);  --->   Anytime is the day's untimed
  model; Today shows and         show and remove on Plan, both          list: synced, keyboard-movable
  ticks it; nothing              days; drag and Move actions            (⌥ shortcuts), removable by
  creates one; Plan is           between strip and timeline             touch on iPhone, counted in
  blind to it                    on both tabs                           review stats like timed blocks
```

The plan moves straight toward the ideal. Left for later: sighted Remove on
iPhone, the keyboard path (an existing TODO) and CloudKit.

#### 0D. Alternatives

No new approach decision was needed. D3 settles drag versus action-only, and
today-block-drag O-M6 rules out moving timeline blocks to system drag. For the
record: B (PR 1 plus Move actions only, no drag) costs about half of PR 2, but
it drops the drag the user asked for in item 3. C (one system-drag mechanism
for every cross-container move) would replace a shipped, tuned gesture.

#### 0E. Mode

SELECTIVE EXPANSION, set by the /autoplan override. The file-count rule (more
than 15 changed files, about 19 estimated) would recommend SCOPE REDUCTION.
The two-PR split keeps each review near 8 and 12 files.

#### 0F/0G. Selective expansion

HOLD SCOPE checks:
1. Complexity: about 19 files and no new services. One new view-level type
   (`AnytimeDrop`) and one new payload case. Fewer moving parts would mean
   dropping Today-tab drags, which D3 settled.
2. Minimum change: PR 1 is the minimum for items 1 and 2. PR 2 is the minimum
   for item 3 given D3. Nothing in either PR can be deferred without dropping a
   todo.
3. Invariants kept: blocks stay put (SPEC), the `.copy` proposal and private
   type (R13), the D7 placement rule (plan-today), and hostless tests for the
   logic.

10x check: an anytime block today is a block with no time. The 10x version
makes the strip the day's to-do list on every surface: capture straight into
it, tick it from a widget, and review it with the same stats. Most of that is
out of v1's scope (widgets) or other todos (capture). The plan builds the
foundation that version needs (creation, conversion, removal) without
over-reaching.

Platform potential: `PlanDragItem.Source` (E5) makes later cross-container
drags cheap, for example dragging a block back onto the backlog to remove it,
which could become the sighted iPhone Remove.

Delight scan and cherry-picks (each auto-decided, logged in the audit trail):

| # | Proposal | Effort | Decision | Reasoning |
| --- | --- | --- | --- | --- |
| CP1 | VoiceOver announces each new action's result | S | ACCEPTED | P1 and P2: in the blast radius, matches `BlockContent`'s existing announcements (E15) |
| CP2 | The empty strip tells VoiceOver users how to add without dragging | S | ACCEPTED | P1: the empty row's only instruction is a drag (E8) |
| CP3 | iOS context menu on strip rows, for sighted Remove | M | DEFERRED (taste) | Would make strip rows removable while timeline blocks aren't, and competes with S1's drag source. The plan already adds the follow-up todo |
| CP4 | Highlight the row that just landed in the strip | S | SKIPPED (taste) | Visual polish belongs to the design phase |
| CP5 | Capacity bar shows the anytime share | M | SKIPPED | Not requested; the calendar session owns the capacity bar |
| CP6 | State the PR split's queue cost | S | ACCEPTED | Mechanical: the pr-count reality row (E1) |
| CP7 | Backlog tab "Add to Today (anytime)" | S | REJECTED | The user declined it in D1 (P4) |
| CP8 | ⌥ keyboard shortcut to anytime | S | SKIPPED | Covered by the existing "⌥↑/⌥↓ move" TODO |

#### Decision ledger

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| D1–D5 (user) | Creation, empty strip, drag scope, above-now, Remove today | As written in Decisions | — | approved | User answers, 2026-11-13, this session |
| MODE (autoplan) | Review mode | SELECTIVE EXPANSION | — | approved | /autoplan override |
| CP1 (CEO) | Announcements, E15 | Added | — | approved | Auto-decision P1/P2 |
| CP2 (CEO) | Empty strip VoiceOver hint, E8 | Added | — | approved | Auto-decision P1 |
| CP3 (CEO) | iOS strip context menu | Not in scope | — | deferred | Taste auto-decision; follow-up TODO already in Docs |
| CP4 (CEO) | Landing highlight | Not in scope | — | declined | Taste auto-decision; design phase may reopen |
| CP5 (CEO) | Capacity anytime share | Not in scope | — | declined | Auto-decision P3 |
| CP6 (CEO) | Queue cost in E1 | Added | — | approved | Mechanical (reality row) |
| CP7 (CEO) | Backlog tab action | Not in scope | — | declined | User's D1 |
| CP8 (CEO) | ⌥ shortcut | Not in scope | — | declined | Existing TODO covers it |
| P11 (CEO) | R11 reachability wording | Corrected in E1 | — | approved | Factual correction, no behavior change |
| SR-C1 (CEO, spec review) | D8 vs plan-today D9 | On today only blocks that haven't started go anytime | (a) allow missed blocks and accept the loophole; (c) record the original start (schema) | approved (taste) | Auto-decision P1/P5; surfaced at the final gate |
| SR-mech (CEO, spec review) | The 23 other findings | Applied as listed below | — | approved | Mechanical fixes within D1–D5 and accepted scope |
| SR2-R10 (CEO, spec review 2) | Block placed on now's grid line starts at once | Accepted, R10 and a TODO | Change placement to strictly after now (touches plan-today D7) | approved (taste) | Auto-decision P3/P6; surfaced at the final gate |
| SR2-mech (CEO, spec review 2) | Launch 2's other findings | Applied as listed below | — | approved | Mechanical fixes within accepted scope |
| SR3-mech (CEO, spec review 3) | Launch 3's 21 findings | Applied; R10 widened; E17 added | — | approved | Mechanical fixes within accepted scope |
| 0H-APPROVAL (CEO) | Working plan and CEO summary | Approved, spec not re-verified | — | approved | /autoplan auto-decision (option A) |

#### 0H. Spec review loop

Baseline edits for the amendments below (exact replacements against the CEO checkpoint):

<!-- autoplan-baseline-edits:ceo {"sourceSha256":"ce3a0cd5ee9fd7ca36d1607d5c7a02b474162e9425b03a233eb8c030014e0869","replacements":[{"oldText":"and weren't asked.\n","newText":"and weren't asked. The /autoplan CEO review's taste decisions (D8 back to its\nfirst rule, anytime → timed refused when it would start before now, R10\naccepted) and one user challenge (gating PR 2's drags on use) wait for the\nfinal approval gate. The plan ends with the\nreview's accepted requirements, after Docs: they're part of the plan, not\nTODO lines.\n"},{"oldText":"  blocks on today \"since Plan doesn't draw them\". An anytime block on tomorrow\n  passes that check, but no view offers Remove for it (plan-tomorrow R11).\n","newText":"  blocks on today (`Plan.swift:109`), because Plan didn't draw them\n  (plan-today.md:300-301). An anytime block on tomorrow passes that check, but\n  no view offers Remove for it (plan-tomorrow R11).\n"},{"oldText":"- **Remove for sighted iPhone users.** On iOS, Remove from Today or Tomorrow is\n  a VoiceOver action only, for timeline blocks too: `BlockContent`'s context menu\n  is Mac-only because a long press is the block's lift. Strip rows follow the\n  same rule (E7). This becomes a follow-up todo that covers every block on Plan.\n- **Ticking or opening a row on Plan's strip.** Plan doesn't tick or open\n  (plan-today D12, plan-tomorrow D9 and R10).\n","newText":"- **Remove for sighted touch users on Plan's timeline blocks (iPhone and\n  iPad).** On iOS, Remove from Today or Tomorrow on a timeline block is a\n  VoiceOver action only: `BlockContent`'s context menu is Mac-only\n  (`BlockView.swift:220`) because a long press is the block's lift. Plan's\n  strip rows don't share the problem: nothing else claims their long press,\n  so they get the menu on iOS in PR 1 (E8). A follow-up todo covers timeline\n  blocks.\n- **Ticking or opening a row on Plan's strip.** Plan doesn't tick or open:\n  plan-today D12 and plan-tomorrow R10 for the checkbox, and `PlanDayView`\n  passes no `onOpen` to its timeline.\n"},{"oldText":"  anytime\". The layout never changes with the strip's contents. It costs one row\n  of grid (44 pt on iPhone, 32 pt on the Mac). With rows, it behaves as on Today:\n  up to three rows, then it scrolls at three and a half (two and two and a half\n  at accessibility sizes). Rejected: a strip that shows only while dragging. The\n","newText":"  anytime\". It never hides, so what sits above the timeline doesn't depend on\n  whether the day has anytime blocks. Empty, it costs about one row of grid: a\n  44 pt row on iPhone or 32 pt on the Mac, scaled with Dynamic Type, plus 2 × 4 pt\n  padding and a divider. The hint is one line and truncates at the end at large\n  sizes, and VoiceOver reads it in full. With rows, it grows as on Today: up to\n  three rows, then it scrolls at three and a half (two and two and a half at\n  accessibility sizes). Hover and pending states never change its height (D12).\n  Rejected: a strip that shows only while dragging. The\n"},{"oldText":"  grid line after now,** like a new block from the backlog (plan-today D7). The\n  hover ghost and the time pill show it there, so it never starts out missed. A\n  drop below the now-line lands where it was dropped. A block that can't fit\n  before midnight still ends at midnight. \"Move to Timeline\" places the block\n  after the later of the day's last block and now. This holds on both tabs.\n","newText":"  grid line at or after now,** like a new block from the backlog (plan-today\n  D7). The hover ghost and the time pill show it there, so it never starts out\n  missed (R10 covers the minute when now is on a grid line). A\n  drop below the now-line lands where it was dropped. \"Move to Timeline\" places\n  the block after the later of the day's last block and now. This holds on both\n  tabs. An anytime block that can't fit between that line and midnight isn't\n  placed at all: the drop is refused and the block stays anytime, and \"Move to\n  Timeline\" isn't offered for it. Backlog tasks keep plan-today D7's exception\n  and end at midnight. *(Added by the CEO review's outside voice: placing such a\n  block before now makes it missed at once and shrinks today's \"planned\"\n  without any work done. Taste decision, at the final gate.)*\n"},{"oldText":"- **D8: Only open blocks switch.** Timed → anytime is open to any open timed\n  block (`isReschedulable`), including one that's missed or under way on today.\n  It stays on the day, so tonight's review still sees it. D9 of plan-today was\n  about deleting blocks, which would hide the miss, and doesn't apply. Done\n  blocks keep their slot or row on both sides, since they record what happened.\n","newText":"- **D8: Only open blocks switch.** Timed → anytime takes any open timed block,\n  missed or under way included: it stays on the day, so tonight's review still\n  sees it. Anytime → timed takes any open anytime block. Done blocks keep their\n  slot or row on both sides, since they record what happened. *(The CEO spec\n  review restricted this on today to blocks that hadn't started, so a miss\n  couldn't vanish through anytime-then-Remove. Both CEO voices showed that the\n  restriction protects nothing: a missed block can already be moved to a later\n  time and then removed, since `Block.move` doesn't check now\n  (`Block.swift:122-128`). So D8 is back to its first rule, and the hole in\n  plan-today D9 is filed as a todo. Taste decision, at the final gate.)*\n"},{"oldText":"- **D12: Hover feedback on the strip.** While a backlog row or a strip-bound\n  timeline block is over the strip, the strip tints with `PlanStyle.ghostFill`\n  and shows a dashed ghost row with the task's title and length, drawn like\n  `TodoGhost`. It sits after the rows, or in place of the hint. While a drop\n  waits on its estimate prompt, the ghost row stays, as the timeline's pending\n","newText":"- **D12: Hover feedback on the strip never changes its height** (D2: no jump\n  mid-drag). While a backlog row or a strip-bound timeline block is over the\n  strip, the strip tints with `PlanStyle.ghostFill` and takes a dashed outline\n  in `PlanStyle.ghostStroke`. On an empty strip, a dashed ghost row replaces\n  the hint, in the same height: the backlog task's title, and its length once\n  known. An unestimated task shows no length until the prompt sets one. The row\n  is drawn by `TodoGhost` (E8). A strip with rows adds no row, since the block lands in\n  backlog order anyway (D10). A lifted timeline block only tints and outlines,\n  whatever the rows. While an anytime drop waits on its estimate prompt, the\n  tint (and the ghost row on an empty strip) stays, as the timeline's pending\n"},{"oldText":"    Creation and removal therefore ship together in PR 1, never apart.\n","newText":"    Creation and removal therefore ship together in PR 1, never apart, on\n    every platform: on iOS a strip row's long-press menu holds Remove (E8).\n"},{"oldText":"  anytime block on today (D5). It's one guard and its doc comment, in\n  `Models/Plan.swift`, where the review session may edit the remove functions\n  too (R1). (PR 1)\n","newText":"  anytime block on today (D5). One guard in `Models/Plan.swift`, where the\n  review session may edit the remove functions too (R1). The doc comments that\n  name the old rule change with it: `isRemovableFromPlan`'s, `removeFromPlan`'s\n  (\"on today and anytime\", `Plan.swift:78-86`), and `BlockRemoval`'s own\n  (\"Only tomorrow's timeline passes one\", `BlockView.swift:73-74`) and its\n  `allows`'s (`:77-79`), since the strip passes one too. (PR 1)\n"},{"oldText":"  - `makeAnytime` requires `isReschedulable` (open and timed) and clears\n","newText":"  - `makeAnytime` requires `isReschedulable` (open and timed; D8) and clears\n"},{"oldText":"    `0...1440` with its length (`BlockLength.end`).\n  - Neither checks now. The caller places the block (D4), as with `Todo.plan`.\n","newText":"    `0...1440` with its length (`BlockLength.end`). It doesn't check now: the\n    caller places the block (D4, E11), as with `Todo.plan`.\n"},{"oldText":"- **E5: `PlanDragItem` carries a todo or a block.** It becomes\n  `enum Source { case todo(UUID), block(UUID) }`, under the same private type,\n  so `project.yml` doesn't change. The bytes are the bare UUID for a todo (as\n  now, so the existing tests still pass) and `block:<UUID>` for a block.\n  `PlanDragItem(todoID:)` stays as a convenience. (PR 2)\n- **E6: `TimelineDrop.perform` takes the decoded `PlanDragItem`,** not a todo\n","newText":"- **E5: `PlanDragItem` carries a todo or a block.** It stores\n  `source: Source`, with `enum Source { case todo(UUID), block(UUID) }`, under\n  the same private type, so `project.yml` doesn't change. The bytes are the bare\n  UUID for a todo (as now) and `block:<UUID>` for a block. `init(todoID:)` stays\n  and builds `.todo`. `PlanDragItemTests` changes in two places, which compare\n  `item.todoID` (`PlanDragItemTests.swift:9`, `:22`): they compare `source`\n  instead. The doc comments on `UTType.planDragItem` and `PlanDragItem`\n  (`PlanDragItem.swift:6`, `:12`), which describe a backlog row's todo id,\n  name both sources. (PR 2)\n- **E6: The drag state knows its source.** `TimelineDrop.Ghost` gains\n  `kind: PlanDragKind` (`.task` for a backlog row, `.anytimeBlock` for a strip\n  row), which the drag start sets. `PlanDragKind` lives in `Support/PlanDrop.swift`\n  (E17). Each target declares what it takes: `TimelineDrop.accepts:\n  Set<PlanDragKind>` and `AnytimeDrop.accepts`, and its delegate proposes\n  `.forbidden` for any other kind. The strip takes only `.task`, so a strip row\n  dropped back on its own strip is refused. Plan's timeline takes both. Today's\n  timeline takes only `.anytimeBlock`, since the Today tab has no backlog.\n  `Ghost` also gains `isEstimated: Bool`, false for an unestimated backlog task\n  (its `minutes` stays the 30-minute drawing length), so the strip shows no\n  length for it (D12). (PR 1 adds `kind` with `.task` only and `isEstimated`,\n  PR 2 adds `.anytimeBlock`)\n- **E7: `TimelineDrop.perform` takes the decoded `PlanDragItem`,** not a todo\n"},{"oldText":"  tab passes a `TimelineDrop` whose `hover` only a strip-row drag sets, with\n  `earliestStart` at now's next grid line (D4), and its `perform` ignores todos.\n  (PR 2)\n- **E7: `AnytimeStrip` grows optional inputs** instead of a second view:\n  - `onToggle` and `onOpen` become optional. Nil draws no checkbox and no tap\n    (D11).\n  - `removal: BlockRemoval?`, as on the timeline: a VoiceOver action, and a Mac\n    context menu item on open rows.\n  - `emptyHint: String?` draws the empty row (D2). VoiceOver reads it as\n    \"Anytime, none\", with the hint \"Use a backlog task's Add to Today\n    (Anytime) action\" (or Tomorrow), since VoiceOver users don't drag.\n  - `drop: AnytimeDrop?` takes backlog drags. The delegate is a small one next\n    to `TimelineDropDelegate`: `validateDrop` needs a backlog `hover` and the\n    private type, and the proposal is `.copy`, never `.move` (plan-tomorrow R13).\n    It also carries the pending ghost (D12).\n  - In PR 2: `onDragStart: ((Block) -> Void)?` makes open rows drag sources,\n    `onSchedule` adds \"Move to Timeline\", and `isTargeted` lights the strip for a\n    lifted timeline block.\n","newText":"  tab passes a `TimelineDrop` with `earliestStart` at the first grid line at or\n  after now (D4), and its `perform` ignores todos. On both tabs a drop whose\n  captured day isn't the day shown (`clock.today` on the Today tab) is\n  ignored, and the block id is resolved only among the shown day's open\n  anytime blocks, so a decode after midnight can't move yesterday's block.\n  The routing itself is `PlanDrop.route` (E17). (PR 2)\n- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `isTargeted: Bool`\n  and one `AnytimeStrip.Actions` value** of optional inputs (closures,\n  `BlockRemoval` and `AnytimeDrop`), so call sites name only what they use:\n  - `toggle` and `open`. Nil draws no checkbox and no tap (D11). Today passes\n    both, as now.\n  - `removal: BlockRemoval?`, as on the timeline: a VoiceOver action, and a\n    context menu item on open rows on every platform. On iOS that's a\n    long-press menu, which timeline blocks can't have (their long press lifts\n    them) but Plan's strip rows can, since nothing else claims it. In PR 2 the\n    menu also holds \"Move to Timeline\", on both tabs (the Today tab's menu holds\n    only that), and S1 checks that it coexists with the rows' `.onDrag`: UIKit\n    hands a long press that starts moving from the menu to the drag.\n  - `drop: AnytimeDrop?` takes backlog drags. `AnytimeDrop` holds\n    `hover: TimelineDrop.Ghost?`, `pending: TimelineDrop.Ghost?` (D12, E12) and\n    `perform: @MainActor (PlanDragItem, Date) -> Void`. The date is the day\n    shown, captured in `performDrop` before the payload decodes, as\n    `TimelineDropDelegate` does (`DayTimeline.swift:894-905`). Its delegate,\n    `AnytimeDropDelegate`, lives in `AnytimeStrip.swift` and keeps its own\n    targeted state for the tint. `validateDrop` needs a `.task` hover and the\n    private type, and the proposal is `.copy`, never `.move` (plan-tomorrow\n    R13).\n  - `PlanDayView`'s handler mirrors `handleDrop` (`PlanDayView.swift:268-275`):\n    it clears `dragged`, ignores a drop whose day is no longer the one shown (a\n    decode after midnight, D9) or whose todo has left the backlog, restores the\n    drawer, and otherwise schedules the todo with `.anytime` (E12). In PR 1,\n    `PlanDragItem` is still a todo id. With E5's `source` in PR 2, the handler\n    ignores a `.block`, even under a stale `.task` hover.\n  - In PR 2: `dragStart: ((Block) -> Void)?` makes open rows drag sources, and\n    `schedule: ((Block) -> Int?)?` adds \"Move to Timeline\" and returns the start\n    the block landed on (nil if refused), so the row can announce it (E15).\n"},{"oldText":"  If the list gets long, the inputs go into one `AnytimeStrip.Editing` value.\n  Today passes what it passes now. In PR 2 it adds `onDragStart` and\n  `onSchedule`.\n- **E8: Timed → anytime extends the block's own lift.** It isn't a system drag,\n","newText":"  `emptyHint` draws the empty row (D2). VoiceOver reads it as \"Anytime, none\",\n  with the hint \"Use a backlog task's Add to Today (Anytime) action\" (or\n  Tomorrow), since VoiceOver users don't drag. `isTargeted` (PR 2) tints the\n  strip for a lifted timeline block (D12). `TodoGhost`, now `private` in\n  `DayTimeline.swift:1041-1066`, becomes internal and gains `minutes: Int?`, a\n  trailing length label that the timeline leaves nil, so the strip draws the\n  same ghost (PR 1). `TodoGhost` keeps its fixed `size`: the strip measures its\n  row's width with `onGeometryChange` and passes that width with its row\n  height.\n- **E9: Timed → anytime extends the block's own lift.** It isn't a system drag,\n"},{"oldText":"  - `DayTimeline` gets `anytimeTarget: AnytimeTarget?` (`onHover: (Bool) -> Void`,\n    `perform: (Block) -> Bool`). Nil means no strip sits above it: the Today tab\n    with an empty strip.\n  - While a block is lifted for a **move** (not a resize) and the pointer is\n    above the timeline's top edge (`EdgeAutoScroll.pointerY < 0`), the lift is\n    over Anytime. The ghost stays at the top, held as now, and dims to\n    `TimelineStyle.originOpacity`. The drag pill hides, `onHover(true)` lights\n    the strip, and iOS gives the rigid tap it gives at a bound.\n  - Releasing there ends the lift with no timeline drop and calls `perform`,\n    which runs `BlockEditing.makeAnytime`. Moving back below the edge returns to\n    a normal move.\n","newText":"  - Two `DayTimeline` inputs, following `BlockRemoval`'s pattern\n    (`BlockView.swift:75-85`), since the timeline has no `today` or `now` dates:\n    - `anytimeMove: AnytimeMove?`, `{ allows: (Block) -> Bool, perform: (Block) -> Bool }`.\n      The view passes `allows` as `isReschedulable` and `perform` as\n      `BlockEditing.makeAnytime`. Both tabs pass it (E14).\n    - `anytimeTarget: AnytimeTarget?`, `{ onHover: (Bool) -> Void }`. Nil means\n      no strip sits above the timeline: the Today tab with an empty strip.\n  - A lift **may go anytime** when both inputs are set, it's a **move** (not a\n    resize) and `anytimeMove.allows(block)` (D8). That's decided once, at\n    `.began` (`DayTimeline.swift:643-660`), and stored in `DragTracker`\n    (`DayTimeline.swift:296-298`), not in `BlockLift`: the tracker outlives the\n    drag's end, which the Mac's rebuild branch needs, while the lift's\n    `cancel()` clears it.\n  - **Auto-scroll is per lift:** the `EdgeAutoScroll` built at `.began` gets\n    `stopsPastTop` only for a lift that may go anytime. Every other lift (a\n    resize, or any lift while no strip shows) keeps today's full-speed scroll\n    past the top.\n  - A lift that may go anytime is **over Anytime** while\n    `EdgeAutoScroll.isPastTop(x:y:offset:width:)` holds (E10) and `allows`\n    still holds, checked again on entering that state. Every call site passes\n    the pointer in content coordinates, `contentY(location.y)`\n    (`DayTimeline.swift:697-699`), with `scrollOffset.y` and the timeline's\n    width, so a pointer that leaves sideways (over the backlog pane on iPad or\n    the Mac) doesn't count. Then the ghost stays at\n    the top, held as now, and dims to `TimelineStyle.originOpacity`. The drag\n    pill hides, and iOS gives the rigid tap it gives at a bound. `onHover`\n    fires only when that state changes, not on every sample.\n  - Releasing there ends the lift with no timeline drop and calls\n    `anytimeMove.perform`. A saved one bumps `drops`, so iOS gives the light\n    tap a saved move gives. If `perform` refuses (the block was ticked or\n    removed elsewhere meanwhile), the ghost fades back as on a cancel, nothing\n    is written and there's no tap. Moving back below the edge returns to a normal\n    move.\n  - **The Mac's release.** `isMacDragging`'s reset cancels the lift, and\n    `onEnded` rebuilds the drop from the translation when it finds the lift\n    gone (`DayTimeline.swift:488-492`, `:783-799`). The two can run in either\n    order. So `onEnded` decides \"past the top\" itself, from the eligibility\n    stored in `DragTracker` and `isPastTop(x:y:offset:width:)` with\n    `contentY(value.location.y)`, `value.location.x` and the current scroll\n    offset, and calls `perform` instead of `commit` in both of its branches.\n    Otherwise a release over the strip would move the block to the top of the\n    visible range. S2 logs the order.\n  - **Every way a lift ends calls `onHover(false)`** if it was over Anytime: a\n    release (over Anytime or not), a cancel, `release(unlessAmong:)` when the\n    block leaves mid-drag (`DayTimeline.swift:484-486`), the Mac's\n    `isMacDragging` reset (`:490-492`) and the timeline disappearing\n    (`onDisappear`). Without that, the strip can stay lit.\n"},{"oldText":"- **E9: `EdgeAutoScroll` gains `stopsPastTop: Bool`.** When set, a pointer above\n  the top edge scrolls at speed 0 instead of full speed. The 44 pt zone inside\n  the edge still scrolls, at full speed at the edge itself. `TimelineContent`\n  sets it when `anytimeTarget` isn't nil. It lives in Support, so the hostless\n  tests cover it (R2). (PR 2)\n- **E10: Placement moves into `BlockDrag`** as `placedStart(atMinute:minutes:hours:earliest:)`\n","newText":"- **E10: `EdgeAutoScroll` gains `stopsPastTop` and `isPastTop`.**\n  - `stopsPastTop: Bool` is an init parameter. When set, a pointer above the\n    top edge scrolls at speed 0 instead of full speed. The 44 pt zone inside the\n    edge still scrolls, at full speed at the edge itself.\n  - `static func isPastTop(x:y:offset:width:margin:) -> Bool` takes a content\n    point and the scroll offset, as `travel(from:to:offset:visibleHeight:)` does\n    (`EdgeAutoScroll.swift:102`). It's true when `y - offset < -margin` and\n    `0...width` contains `x`. `margin` defaults to 0; R2's fallback sets it to\n    half a strip row, and between the edge and the margin nothing scrolls\n    (`stopsPastTop`) and nothing lights. iOS's `.changed` and `.ended` and the\n    Mac's two `onEnded` branches all call it, so the conversion lives in one\n    tested place. (PR 2)\n- **E11: Placement moves into `BlockDrag`** as `placedStart(atMinute:minutes:hours:earliest:)`\n"},{"oldText":"  `placementBounds` and the existing functions. That way `PlanDayView`,\n","newText":"  `placementBounds` and the existing functions. `earliest` is a grid line, as\n  `placementBounds` takes it: callers pass `BlockDrag.firstLine(atOrAfter:)`\n  of now's minute on today, and nil on later days. That way `PlanDayView`,\n"},{"oldText":"  `PlanDayView.startMinute` does this privately. (PR 2)\n- **E11: The pending drop knows its target.** `PlanDayView.PendingDrop.minute: Double?`\n  becomes `placement: .at(Double) | .append | .anytime`. The estimate prompt\n  path is otherwise unchanged, including the rule that discards a pending drop\n  once its day is in the past. (PR 1)\n- **E12: `BlockEditing`** gains `makeAnytime(_:)` and `schedule(_:at:)`, which\n  are animated, saved and logged like `move`. Its `plan` takes `startMinute: Int?`.\n- **E13: \"Move to Anytime\" is an optional action on `BlockContent`,** next to\n  `removal`: a VoiceOver action, and a Mac context menu item. That gives the\n  Today tab's Mac blocks a context menu for the first time, holding only this\n  item. (PR 2)\n- **E14: Every new action announces its result,** as `BlockContent`'s move and\n  remove do (`AccessibilityNotification.Announcement`): \"<title> moved to\n  anytime\", \"Moved to 2:15 PM to 3:00 PM\", \"<title> added to Today, anytime\"\n  (or Tomorrow), and \"<title> removed\" from the strip. Nothing is announced\n  when the edit returns false. (PR 1 for Add and Remove, PR 2 for the Moves)\n","newText":"  `PlanDayView.startMinute` does this privately. For anytime → timed they're\n  called through `placedStartIfFits` and `appendedStartIfFits`, which return\n  nil when the placed start would fall before `earliest` (D4): the drop\n  delegate then proposes `.forbidden` with no ghost, and the row offers no\n  \"Move to Timeline\". (PR 2)\n- **E12: The pending drop knows its target and its origin.** `PlanDayView.PendingDrop.minute: Double?`\n  becomes `placement: .at(Double) | .append | .anytime`, and it gains\n  `origin: .drop | .action`, so a prompt opened by \"Add to …\" announces and one\n  opened by a drop doesn't (E15). Its `minutes` becomes `Int?`, nil until the\n  prompt's `onChange` reports one: the timeline's waiting ghost draws\n  `minutes ?? PlanStyle.unknownEstimateGhostMinutes` as now, and the strip\n  shows no length while it's nil (D12). For `.anytime` the timeline's\n  `pending` is nil and the strip draws the pending state (D12). The\n  estimate prompt path is otherwise unchanged, including the rule that discards\n  a pending drop once its day is in the past. (PR 1)\n- **E13: `BlockEditing`** gains `makeAnytime(_:)` and\n  `schedule(_:at:)`, which are animated, saved and logged like `move`. Its\n  `plan` takes `startMinute: Int?`.\n- **E14: \"Move to Anytime\" uses `DayTimeline.anytimeMove`** (E9), passed on\n  both tabs whether or not `anytimeTarget` is set, so the action stays on the\n  Today tab when its strip is hidden (D3). `BlockContent` offers it where\n  `allows` is true, as a VoiceOver action and a Mac context menu item. That\n  gives the Today tab's Mac blocks a context menu for the first time, holding\n  only this item. (PR 2)\n- **E15: The non-drag actions announce their result,** as `BlockContent`'s move\n  and remove do (`AccessibilityNotification.Announcement`). Drops stay silent:\n  sighted users see where the block lands.\n  - \"Add to Today\" / \"Add to Tomorrow\" (the existing timed action, which is\n    silent today, `PlanBacklogList.swift:36-41`) and \"Add to … (Anytime)\":\n    \"<title> added to Today\" or \"<title> added to Today, anytime\". With an\n    estimate, it fires from `PlanDayView.add` once the block exists. Through\n    the prompt, `place` sets `@State pendingAnnouncement: String?` when a plan\n    from an `.action` drop succeeds, and the sheet's `onDismiss`\n    (`PlanDayView.swift:85`) posts and clears it. `onConfirm` and `onCancel`\n    have already cleared `pendingDrop` by then, so `onDismiss` can't read it.\n    Cancel and the midnight discard leave `pendingAnnouncement` nil, so they\n    announce nothing.\n  - Remove on a strip row: \"<title> removed\", as on the timeline.\n  - \"Move to Anytime\": \"<title> moved to anytime\". \"Move to Timeline\": \"Moved\n    to <start> to <end>\", from the start `schedule` returns.\n  - Nothing is announced when the edit returns false.\n  - Every one of these posts at high announcement priority: each removes or\n    moves the element that has VoiceOver focus, and the focus move would cut a\n    default-priority announcement off.\n\n  PR 1 for both Adds and the strip's Remove, PR 2 for the Moves.\n- **E16: Saved drops give the iOS light tap they give now; the Mac gives\n  none.** A strip drop on Plan goes through `place`, which bumps `planned`. A\n  release over Anytime bumps `drops` (E9). An anytime → timed drop on the\n  Today tab gets the same `.sensoryFeedback(.impact(weight: .light))` on a\n  saved `schedule`, from a counter in `TodayView`. (PR 1 for the strip drop,\n  PR 2 for the rest)\n- **E17: The drop rules live in `Support/PlanDrop.swift`,** so hostless tests\n  reach them:\n  - `enum PlanDragKind { case task, anytimeBlock }`, the `Ghost.kind` of E6.\n  - `PlanDrop.route(_ item: PlanDragItem, droppedOn day: Date, shown: Date,\n    backlogIDs: Set<UUID>, anytimeBlockIDs: Set<UUID>, accepts: Set<PlanDragKind>)\n    -> Route`, where `Route` is `.plan(todoID)`, `.schedule(blockID)` or\n    `.ignore`. It ignores a drop for a day that isn't the one shown, a kind the\n    target doesn't take, and an id that names no backlog todo or open anytime\n    block of the shown day.\n  - `PlanDayView` and `TodayView` call it from their drop handlers. In PR 1 it\n    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)\n"},{"oldText":"Backlog row (Plan) ── system drag, PlanDragItem.todo ──┬─► Plan's strip ─► Todo.plan(startMinute: nil)    PR 1\n                                                       └─► timeline ─────► Todo.plan(startMinute: s)      as now\n\"Add to … (Anytime)\" ─────────────────────────────────────────────────────► Todo.plan(startMinute: nil)    PR 1\n","newText":"Backlog row (Plan) ── system drag, kind .task ──┬─► Plan's strip ─► Todo.plan(startMinute: nil)        PR 1\n                                                └─► timeline ─────► Todo.plan(startMinute: s)          as now\n\"Add to … (Anytime)\" ──────────────────────────────────────────────► Todo.plan(startMinute: nil)        PR 1\n"},{"oldText":"Strip row (Plan, Today) ── system drag, PlanDragItem.block ─► timeline ──► Block.schedule(atStartMinute: s)   PR 2\n\"Move to Timeline\" ───────────────────────────────────────────────────────► Block.schedule(at: appended s)    PR 2\n","newText":"Strip row (Plan, Today) ── system drag, kind .anytimeBlock ─┬─► timeline ─► Block.schedule(atStartMinute: s)   PR 2\n                                                            ├─► before now ─► refused, stays anytime (D4)   PR 2\n                                                            └─► strip ────► refused (.forbidden)           PR 2\n\"Move to Timeline\" ────────────────────────────────────────────────────────► Block.schedule(atStartMinute: a)  PR 2\n"},{"oldText":"Timeline block ── own lift, pointer past the top edge ─► strip ──────────► Block.makeAnytime()               PR 2\n\"Move to Anytime\" ────────────────────────────────────────────────────────► Block.makeAnytime()               PR 2\n","newText":"Timeline block ── own lift past the top edge (a move) ─► strip ───────────► Block.makeAnytime()              PR 2\n\"Move to Anytime\" (open timed blocks) ─────────────────────────────────────► Block.makeAnytime()              PR 2\n"},{"oldText":"Plan's strip row ── \"Remove from Today/Tomorrow\" ─────────────────────────► Block.removeFromPlan              PR 1\n","newText":"Plan's strip row ── \"Remove from Today/Tomorrow\" ──────────────────────────► Block.removeFromPlan          PR 1\n"},{"oldText":"`s` is placed by `BlockDrag` with `earliest` set to now's next grid line on\ntoday (D4) and nil on tomorrow.\n","newText":"`s` is placed by `BlockDrag.placedStart` and `a` by `BlockDrag.appendedStart`,\nwith `earliest` set to the first grid line at or after now on today (D4) and\nnil on tomorrow (E11).\n\nShadow paths, each of which ends with nothing written:\n- **Nil:** the payload doesn't decode (foreign bytes) → `loadTransferable`\n  fails and `perform` never runs. A stale id (planned or removed meanwhile) →\n  the dispatch finds no backlog todo or open anytime block and ignores it.\n- **Empty:** a drop with no `hover` (a drag this view didn't start) → refused\n  by `validateDrop`.\n- **Error:** the save fails → `Todo.plan` removes the block and restores the\n  estimate and rethrows; `BlockEditing` logs it. `makeAnytime` and `schedule`\n  follow `move`: the change stays in memory, the failure is logged, and the next\n  save retries it.\n"},{"oldText":"├ timeline ─────────────────┤  a lifted block past its top edge → Anytime (E8)\n","newText":"├ timeline ─────────────────┤  a lifted block past its top edge → Anytime (E9)\n"},{"oldText":"- The strip's rows get `onDragStart` (sets `dragged`) and \"Move to Timeline\".\n  The strip still hides when empty.\n- `DayTimeline` gets a `drop` (strip rows only, E6) and, while the strip shows,\n  an `anytimeTarget` (E8).\n","newText":"- The strip's rows get `dragStart` (sets `dragged`, kind `.anytimeBlock`) and\n  \"Move to Timeline\". The strip still hides when empty.\n- `DayTimeline` gets a `drop` (strip rows only, E6 and E7), an `anytimeMove`\n  (E9, E14) and, while the strip shows, an `anytimeTarget` (E9). A saved drop\n  gives the light tap (E16).\n"},{"oldText":"| `Models/Plan.swift` | 1 | `plan` takes `startMinute: Int?` (E2); `isRemovableFromPlan` allows today's anytime (E3) |\n","newText":"| `Models/Plan.swift` | 1 | `plan` takes `startMinute: Int?` (E2); `isRemovableFromPlan` allows today's anytime, and its and `removeFromPlan`'s doc comments (E3) |\n"},{"oldText":"| `Support/PlanDragItem.swift` | 2 | Todo or block source (E5) |\n| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop` (E9) |\n| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest` (E10) |\n| `Views/AnytimeStrip.swift` | 1, 2 | Optional toggle/open, removal, empty row, drop target, ghost row (E7, D11, D12); drag source, Move to Timeline, targeted state |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, pending anytime drop (E11), Add to … (Anytime); strip-row drags, block drops (E6), anytime target (E8) |\n","newText":"| `Support/PlanDragItem.swift` | 2 | Todo or block source and its doc comments (E5) |\n| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPastTop(x:y:offset:width:margin:)` (E10) |\n| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest`, and the fits check (E11) |\n| `Support/PlanDrop.swift` (new) | 1, 2 | `PlanDragKind`, `PlanDrop.route` (E6, E17) |\n| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states (E8, D11, D12); drag source, Move to Timeline, `isTargeted` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement and origin (E12), Add to … (Anytime), announcements (E15); strip-row drags, block drops (E7), `anytimeMove` and `anytimeTarget` (E9, E14) |\n"},{"oldText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start; `makeAnytime`, `schedule` (E12) |\n| `Views/DayTimeline.swift` | 2 | `TimelineDrop.perform` takes `PlanDragItem` (E6); `anytimeTarget` and the lift past the top edge (E8) |\n| `Views/BlockView.swift` | 2 | \"Move to Anytime\" action and Mac menu item (E13) |\n| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, anytime target |\n| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint |\n","newText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start; `makeAnytime`, `schedule` (E13) |\n| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6). PR 2: `perform` takes `PlanDragItem` (E7), `anytimeMove`, `anytimeTarget`, per-lift auto-scroll, the lift past the top edge and the Mac release (E9, E14) |\n| `Views/BlockView.swift` | 1, 2 | PR 1: `BlockRemoval`'s and its `allows`'s doc comments (E3). PR 2: \"Move to Anytime\" action and Mac menu item (E14) |\n| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` and `anytimeTarget`, drop haptic (E16) |\n| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint and outline |\n"},{"oldText":"1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2), and\n   `isRemovableFromPlan` for today's anytime blocks (E3). Update the existing\n   test that expects today's anytime blocks to be refused.\n2. **`AnytimeStrip`:** optional toggle and open, removal, the empty row, the\n   drop target and the ghost row (E7, D11, D12). Today's call site doesn't\n   change. Previews: Plan's strip empty, with rows, with a done row, hovered,\n   and pending; Today's previews unchanged.\n","newText":"1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2),\n   `isRemovableFromPlan` for today's anytime blocks with the doc comments\n   (E3), and `Support/PlanDrop.swift` with the `.task` route (E17). Update the\n   existing test that expects today's anytime blocks to be refused.\n2. **`AnytimeStrip`:** `Actions`, the empty row, removal, the drop target and\n   its delegate, and the hover and pending states (E8, D11, D12). `TodoGhost`\n   becomes internal with an optional length, and `Ghost` gains `kind` (E6). Today's call site passes\n   `Actions(toggle:open:)` and otherwise doesn't change. Previews: Plan's strip\n   empty, with rows, with a done row, hovered (empty and with rows) and\n   pending; Today's previews unchanged.\n"},{"oldText":"   pending drop's `placement` (E11), \"Add to … (Anytime)\" with the estimate\n   prompt (D6), and Remove on the strip. Previews: tomorrow with Review's\n   carried anytime block (the R11 case), today with an empty strip, and an\n   iPhone layout with the all-day row and a full strip.\n","newText":"   strip's drop handler (E8), the pending drop's `placement` and `origin`\n   (E12), \"Add to … (Anytime)\" with the estimate prompt (D6), the Add\n   announcements (E15), the strip drop's haptic (E16), and Remove on the strip.\n   Previews: tomorrow with Review's carried anytime block (the R11 case),\n   today with an empty strip, and an iPhone layout with the all-day row and a\n   full strip.\n"},{"oldText":"   the iOS simulator build, then the PR 1 manual checks.\n","newText":"   the macOS and iOS simulator builds (hostless tests don't compile views),\n   then the PR 1 manual checks.\n"},{"oldText":"   - **S1:** an `.onDrag` on an `AnytimeRow`. A tap still opens, a tap on the\n     checkbox still ticks, and a long press starts a system drag. In an\n     overflowing strip, a swipe still scrolls.\n","newText":"   - **S1:** an `.onDrag` on an `AnytimeRow`. On iOS, a tap still opens, a tap\n     on the checkbox still ticks, and a long press starts a system drag; in an\n     overflowing strip, a swipe still scrolls; a long press that doesn't move\n     opens the row's menu, and one that moves starts the drag. On the Mac, a\n     click opens, a click on the checkbox ticks, and a click-drag starts a\n     system drag.\n"},{"oldText":"     `DragGesture`, keep reporting with the pointer over the inset above the\n     scroll view.\n   - **S3:** the strip's `onDrop` and the timeline's side by side. Hover moves\n     cleanly between them, and the iPhone drawer lowers for a strip drag.\n","newText":"     `DragGesture`, keep reporting with the pointer over the strip and the bars\n     above the timeline. On the Mac, log the order on release: `isMacDragging`'s\n     reset, then `onEnded` (E9).\n   - **S3:** a strip-row drag lowers the iPhone drawer, and the strip refuses\n     its own row. (Hover between the two drop targets is checked in PR 1.)\n"},{"oldText":"   If S1 fails, the rows get a drag handle. If S2 fails, timed → anytime falls\n   back to \"Move to Anytime\" only, which is then put to the user.\n7. **Model, tests first:** `makeAnytime`, `schedule` (E4), `PlanDragItem`'s\n   block source (E5), `EdgeAutoScroll.stopsPastTop` (E9), and placement in\n   `BlockDrag` (E10).\n","newText":"   If S1 fails, the fallback is a drag handle on the trailing edge of rows on\n   both tabs, so the strip behaves the same everywhere; it's put to the user\n   before it's built. If S2 fails, timed → anytime falls back to \"Move to\n   Anytime\" only, which is also put to the user.\n7. **Model, tests first:** `makeAnytime`, `schedule` (E4), the fits check (E11),\n   `PlanDragItem`'s block source and the two test edits (E5),\n   `EdgeAutoScroll.stopsPastTop` and `isPastTop(x:y:offset:width:margin:)`\n   (E10), placement in `BlockDrag` (E11), and `PlanDrop.route`'s\n   `.anytimeBlock` path (E17).\n"},{"oldText":"   `TimelineDrop.perform` with `PlanDragItem`, `PlanDayView`'s dispatch, and\n   Today's timeline drop (E6).\n9. **Timed → anytime:** `anytimeTarget` and the lift past the top edge (E8),\n   the strip's targeted state, and \"Move to Anytime\" (E13), on both tabs.\n","newText":"   `.anytimeBlock` in `Ghost.kind` (E6), `TimelineDrop.perform` with\n   `PlanDragItem`, `PlanDayView`'s dispatch, the strip handler ignoring\n   `.block` (E8), Today's timeline drop (E7) and its haptic (E16).\n9. **Timed → anytime:** `anytimeMove` and `anytimeTarget`, eligibility and\n   auto-scroll decided at `.began`, the lift past the top edge, every\n   `onHover(false)` exit and the Mac release (E9), the strip's targeted state,\n   and \"Move to Anytime\" (E14), on both tabs.\n"},{"oldText":"  creation path).\n","newText":"  creation path).\n- **`PlanDropTests`** (new): `route` of a `.task` item for a backlog todo on the\n  shown day gives `.plan`; it gives `.ignore` for a day that isn't the one\n  shown (a decode after midnight), a todo no longer in the backlog, and a\n  target whose `accepts` lacks `.task`.\n"},{"oldText":"  - `makeAnytime` on an open timed block clears the start, keeps the length,\n    and moves the block from `timeline(on:)` to `anytime(on:)`. It returns\n    false on a done block, on an anytime block, and on a moved, backlog or\n    dropped block.\n","newText":"  - `makeAnytime()` on an open timed block, missed or under way included (D8),\n    clears the start, keeps the length, and moves the block from\n    `timeline(on:)` to `anytime(on:)`. It returns false and changes nothing on\n    a done block, an anytime block, and a moved, backlog or dropped block.\n"},{"oldText":"  - A missed timed block (open, ended before now) can go anytime (D8), and\n    `Block.remaining` then counts it in full.\n","newText":"- **`PlanDropTests`:** `route` of a `.block` item for an open anytime block\n  of the shown day gives `.schedule`; it gives `.ignore` for a block of another\n  day, a block that's no longer anytime or open, a strip target (`accepts` is\n  `.task` only), and a `.todo` item on the Today tab (`accepts` is\n  `.anytimeBlock` only).\n"},{"oldText":"  - The type and visibility tests stay.\n- **`EdgeAutoScrollTests`:**\n","newText":"  - The type and visibility tests stay; the two that read `todoID` compare\n    `source` instead (E5).\n- **`EdgeAutoScrollTests`:**\n  - `isPastTop(x:y:offset:width:margin:)` with offsets 0, 120 and 900: true\n    for a y just above the visible top (`offset - 1`) with x inside the width,\n    false at the top (`offset`) and below, false for x below 0 or past the\n    width. With a margin of 22, true only above `offset - 22`.\n"},{"oldText":"  `appendedStart(…hours:earliest:)` match the existing two-step calls. On\n  today at 14:07, a drop at 09:00 lands at 14:15, so D4 is pinned through the\n  new entry point.\n","newText":"  `appendedStart(…hours:earliest:)` pass `hours` and `earliest` through to\n  `placementBounds` (one case each, with a non-nil `earliest`). D4's placement\n  itself is already pinned by `aDropAboveNowLandsOnTheFirstLineAfterIt` and\n  `appendingStartsAfterTheLaterOfTheLastBlockAndNow`\n  (`BlockDragTests.swift:249`, `:283`). `placedStartIfFits` and\n  `appendedStartIfFits` return nil at 23:30 for a 2 h block and at 23:50 for a\n  15-minute one (`earliest` past what fits before midnight), and the start for\n  a block that fits.\n"},{"oldText":"(macOS 15.7). Use `-clockOffsetDays` to get a carried anytime block onto\ntoday.\n","newText":"(macOS 15.7). To get an anytime block onto tomorrow from a fresh store: drop a\ntask on Plan Today's strip, then from 18:00 run the evening review and choose\nTomorrow for it. `-clockOffsetDays` then makes that tomorrow today.\n"},{"oldText":"- **R11's block:** carry an anytime block to tomorrow in Review. It shows on\n  Plan Tomorrow's strip, and Remove from Tomorrow (VoiceOver, Mac context menu)\n  deletes it and puts the task back in the backlog.\n","newText":"- **R11's block:** carry an anytime block to tomorrow in Review (recipe above).\n  It shows on Plan Tomorrow's strip, and Remove from Tomorrow (VoiceOver, Mac\n  context menu) deletes it, puts the task back in the backlog and announces\n  \"<title> removed\".\n"},{"oldText":"  - Drag a backlog task onto the strip, on both days. The strip tints, the ghost\n    row shows, and the block lands in backlog order. The capacity bar goes up by\n    its length.\n  - An unestimated task gets the prompt, and the ghost row waits with it.\n  - \"Add to Today (Anytime)\" works from VoiceOver and the Mac menu, and\n    VoiceOver announces the result (E14).\n  - VoiceOver reads the empty strip as \"Anytime, none\" with the Add hint.\n","newText":"  - Drag a backlog task onto the strip, on both days. The strip tints and\n    outlines, the ghost row replaces the hint on an empty strip, a strip with\n    rows doesn't grow, and the block lands in backlog order. The capacity bar\n    goes up by its length.\n  - Move a backlog drag between the strip and the timeline: only one target\n    shows its ghost at a time, and the timeline's ghost clears over the strip.\n  - An unestimated task gets the prompt, and the strip's pending state waits\n    with it. Cancel: the pending state clears and nothing is created.\n  - \"Add to Today (Anytime)\" works from VoiceOver and the Mac menu, prompts for\n    an unestimated task, and announces the result (E15), heard in full after the\n    prompt closes, on iOS and the Mac. The timed \"Add to Today\" announces too.\n  - The strip's pending ghost row shows no length for an unestimated task until\n    the prompt sets one.\n  - On iPhone, a strip drop gives the light tap a timeline drop gives (E16).\n  - VoiceOver reads the empty strip as \"Anytime, none\" with the Add hint.\n  - \"Add to Today\" from VoiceOver on a task with an estimate is heard in full\n    too, although its row leaves the list (E15).\n  - The \"Empty\" and \"Today, empty\" previews: how the strip's hint and the\n    timeline's empty message read together (R11, the design phase's call).\n"},{"oldText":"  day, never on a done row.\n","newText":"  day, never on a done row.\n- **iPhone and iPad:** a long press on an open strip row on Plan opens a menu\n  with Remove from Today (or Tomorrow), with no VoiceOver needed.\n"},{"oldText":"    and pill at the next line after now and lands there. A drop below lands\n    where dropped. A 2 h block at 23:30 ends at midnight.\n  - \"Move to Timeline\" appends after the last block, or after now on today.\n","newText":"    and pill at the first line at or after now and lands there. A drop below lands\n    where dropped. At 23:30 a 2 h strip row is refused (no ghost) and stays\n    anytime, and \"Move to Timeline\" isn't offered for it (D4).\n  - Dropping a strip row back on its own strip is refused.\n  - \"Move to Timeline\" appends after the last block, or after now on today,\n    and announces where the block went.\n"},{"oldText":"  - Lift a timeline block and drag it up past the timeline's top. The strip\n    lights, the ghost dims, the pill hides, and on iPhone there's a tap. Release:\n    the block is in the strip with its length.\n  - Drag back below the edge before releasing: a normal move.\n","newText":"  - Lift a later block and drag it up past the timeline's top. The strip\n    lights, the ghost dims, the pill hides, and on iPhone there's a tap.\n    Release: the block is in the strip with its length.\n  - On the Mac, the same release goes anytime, not to the top of the visible\n    range (E9).\n  - Drag back below the edge before releasing: a normal move. Cancel the lift\n    (iPhone: switch apps mid-hold): the strip unlights.\n"},{"oldText":"  - A resize drag past the top doesn't light the strip.\n","newText":"  - With the timeline scrolled to the top, move a block to the first slot: it\n    lands there, and an overshoot past the edge lights the strip, which moving\n    back down undoes (R2).\n  - iPad and Mac: drag a lifted block up and left over the backlog pane. The\n    strip doesn't light (E9's x check).\n  - A resize drag past the top doesn't light the strip and still scrolls at\n    full speed.\n  - A missed or under-way block on today goes anytime like any other and loses\n    the missed style (D8).\n  - iPhone and iPad (PR 2): the strip row's long-press menu also offers \"Move\n    to Timeline\", and a long press that moves still starts the drag (S1).\n"},{"oldText":"    auto-scrolls as before and never goes anytime.\n","newText":"    auto-scrolls as before and never goes anytime. \"Move to Anytime\" (Mac menu,\n    VoiceOver) still works there, and the strip appears with the block.\n"},{"oldText":"    tabs. Both Move actions announce where the block went (E14).\n  - A missed block on today can go anytime and loses the missed style.\n","newText":"    tabs and announces the result (E15).\n  - On iPhone, a release over Anytime and an anytime → timed drop on the Today\n    tab each give the light tap (E16).\n"},{"oldText":"  - The checkbox and tap on Today's strip rows.\n","newText":"  - The checkbox and tap on Today's strip rows.\n  - Tapping a calendar event on the Today tab still opens it, now that the\n    timeline takes drops.\n"},{"oldText":"    pending drop's `placement`, and in PR 2 the drop dispatch. The hunks stay\n    out of `dayEvents`, `allDayRow` and `capacity(nowMinute:)`.\n","newText":"    pending drop's `placement`, the Add announcements, and in PR 2 the drop\n    dispatch. The hunks stay out of `dayEvents`, `allDayRow` and\n    `capacity(nowMinute:)`.\n"},{"oldText":"    This batch changes one guard in `isRemovableFromPlan` and widens `plan`'s\n    signature.\n  - `TodayView` and `DayTimeline` (PR 2) may also be touched by the calendar\n    session for event taps. This batch stays out of the events lane.\n","newText":"    This batch changes one guard in `isRemovableFromPlan`, two doc comments,\n    and widens `plan`'s signature.\n  - `DayTimeline` in PR 1 changes in two small places: `TodoGhost` becomes\n    internal with an optional length label, and `Ghost` gains `kind`. `TodayView` and `DayTimeline` in PR 2 may also be touched by\n    the calendar session for event taps. This batch stays out of the events\n    lane.\n"},{"oldText":"  block past the top edge scrolls at full speed. With a strip above (E8, E9),\n  that's Anytime instead, and fast scrolling up happens in the 44 pt zone inside\n  the edge. Someone who overshoots to scroll gets the highlight and the dimmed\n  ghost before releasing, and moving back down cancels it. Check on a device.\n  Fallback: Anytime needs the pointer more than half a strip row past the edge.\n","newText":"  block past the top edge scrolls at full speed. With a strip above (E9, E10),\n  that's Anytime instead for a move, and fast\n  scrolling up happens in the 44 pt zone inside the edge. Someone who\n  overshoots to scroll gets the highlight and the dimmed ghost before\n  releasing, and moving back down cancels it. The same goes for a move to the\n  first slot with the timeline scrolled to the top, where the first hour line\n  sits 12 pt below the edge. Check both on a device. Fallback: Anytime needs\n  the pointer more than half a strip row past the edge (`margin`, E10).\n"},{"oldText":"  trailing edge.\n","newText":"  trailing edge, on both tabs.\n"},{"oldText":"  and 1.5. Accepted with D2. Check the worst case in a preview.\n- **R5: The Today tab's timeline takes drops** (E6). It now fills the visible\n","newText":"  and 1.5. Accepted with D2. Target: at least 3 hours of grid visible on the\n  iPhone 17 Pro at default text size in that worst case [estimated; measure in\n  the preview]. If it shows less, Plan's strip caps at 2.5 rows on compact\n  width.\n- **R5: The Today tab's timeline takes drops** (E7). It now fills the visible\n"},{"oldText":"  drag.\n- **R6: Layout shifts after a drop on the Today tab.** Dragging the last row\n  out hides the strip, and the timeline grows upward. Making the first anytime\n  block can't happen there (D3), but adding a row to a shown strip grows it.\n  This happens after the drop, not under the finger, so it's accepted. S4 checks\n  that the vanishing drag source doesn't break the drag.\n","newText":"  drag. Event taps go through the same content, so their check is in the\n  manual list.\n- **R6: Layout shifts after an edit on the Today tab.** Dragging the last row\n  out hides the strip, and the timeline grows upward. \"Move to Anytime\" on a\n  Today tab with a hidden strip shows it, and the timeline shrinks. Adding a\n  row to a shown strip grows it. Each happens after the edit, not under the\n  finger, so it's accepted. S4 checks that the vanishing drag source doesn't\n  break the drag.\n"},{"oldText":"  behaviour (plan-tomorrow R13 note).\n- **R8: The capacity bar moves on a switch, on today only.** `remaining` counts\n  an anytime block in full but a timed one only after now. Sending a missed\n  block to anytime raises today's \"planned\" by its length, since the work is\n  still to do. On tomorrow, nothing changes.\n","newText":"  behaviour (plan-tomorrow R13 note); its `kind` outlives it the same way, and\n  only decides which target proposes `.copy`.\n- **R8: The capacity bar on a switch, on today.** `remaining` counts an\n  anytime block in full but a timed one only after now. Sending a missed or\n  under-way block to anytime raises today's \"planned\" by what had passed of\n  it, since the work is still to do (D8). Anytime → timed never lands before\n  now (D4), so it counts in full. On tomorrow, nothing changes.\n"},{"oldText":"  build, so batch the view edits.\n","newText":"  build, so batch the view edits.\n- **R10: A placed block can start at once.** Two cases:\n  - Placement uses the first grid line at or after now (plan-today D7), and\n    now's minute sits on a grid line one minute in fifteen. A block dropped or\n    added then, at 14:15:30 say, starts at 14:15.\n  - Late in the day, a backlog task is kept before midnight (plan-today D7's\n    exception): a 2 h task dropped at 23:30 lands at 22:00. Anytime blocks are\n    refused instead (D4).\n\n  Either way Remove (plan-today D9) refuses the block straight away. It can\n  still go anytime (D8) or move. The first case holds for backlog drops today\n  as well. Accepted for this plan and filed as a todo, since fixing it means\n  changing one of plan-today's rules (D7's placement or D9's \"after now\").\n- **R11: Two drag hints on an empty Plan day.** The strip's hint and the\n  timeline's `EmptyPlanMessage` (\"Drag a task from the backlog onto the\n  timeline\", `PlanDayView.swift:348-364`) show together. Owner: the /autoplan\n  design phase, which runs next; until it decides, PR 1 leaves both. Checked in\n  the \"Empty\" and \"Today, empty\" previews. The CEO review's native voice also\n  asked the design phase to weigh showing anytime blocks in the all-day band,\n  as Calendar does, instead of a separate strip (D2 is the user's call, so any\n  change goes to the gate).\n"},{"oldText":"- Add: \"Remove from Today or Tomorrow for sighted iPhone users: it's a\n  VoiceOver action only on iOS, for timeline blocks and strip rows alike,\n  because a long press lifts the block.\"\n","newText":"- Add: \"Remove from Today or Tomorrow for sighted touch users on Plan's\n  timeline blocks (iPhone and iPad): it's a VoiceOver action only on iOS,\n  because a long press lifts the block. Plan's strip rows have a long-press\n  menu since the anytime PR.\"\n- Add: \"Misses can leave Review: a missed block can be moved to a later time\n  (or sent to anytime) and then removed. If review history matters, record the\n  miss on the block independently of where it sits now (plan-today D9).\"\n- Add: \"Anytime blocks as the day's list: change an anytime block's length\n  without giving it a time, and reorder the strip apart from the backlog, if\n  daily use leans on the strip.\"\n- Add: \"A 'Today' toggle in quick entry that captures straight onto today's\n  strip, if planning anytime work from the Plan tab proves slow.\"\n- Add: \"A placed block can start at once: on now's grid line (at 14:15:30 it\n  lands at 14:15), or, for a backlog task late in the day, when it's kept\n  before midnight (2 h at 23:30 lands at 22:00). Remove then refuses it\n  straight away. Decide whether placement should change (plan-today D7) or\n  'hasn't started' should include a start equal to now's minute (D9)\" (R10).\n"}]} -->


**Launch 1** (Claude subagent, both inputs read in full): **6/10, FAIL.**
Every finding was applied except C1, which went to a taste decision:

- **Consistency.**
  - C1 (High) went to taste: D8 → on today, only blocks that haven't started.
  - C2 and C3 (High, Med): the strip's height never changes (D12).
  - C4 (Low): R6 rewritten.
  - C5 (Low): the timed Add announces too (E15).
  - C6 (Low): `AnytimeDropDelegate` lives in `AnytimeStrip.swift`, `TodoGhost`
    becomes internal, and the Files table shows `DayTimeline` in PR 1.
  - C7 (Trivial): citations fixed, "sighted touch users (iPhone and iPad)".
- **Completeness.**
  - 1: `onMakeAnytime` input (E14).
  - 2: `Ghost.kind` (E6).
  - 3: every `onHover(false)` exit (E9).
  - 4: manual checks added: the Remove announcement, the Add prompt and its
    cancel, event taps, the recipe for an anytime block on tomorrow.
  - 5: `EdgeAutoScroll.isPastTop` with a test (E10).
  - 6: doc comments (E3). The two empty-day hints go to the design phase.
- **Clarity.**
  - 1: the `AnytimeStrip.Actions` value, decided now (E8).
  - 2: `schedule` returns `Int?` (E8).
  - 3: where announcements fire (E15).
  - 4: `earliest` is a grid line (E11).
  - 5: `source` storage and the test edits (E5).
  - 6: the timeline's `pending` is nil for `.anytime` (E12).
  - 7: S2 wording.
- **Scope.** 1: the `BlockDragTests` only check pass-through.
- **Feasibility.**
  - 1 (High): the Mac's release order (E9, S2).
  - 2: hover between targets is now a PR 1 manual check, and S3 slims.
  - 3: the S1 fallback handle goes on both tabs.

**Launch 2** (Claude subagent, both inputs read in full): **7/10, FAIL**, with
Scope passing. All 24 findings are new, none repeated from launch 1. 22 were
applied. Completeness 4 became R10 (accepted, filed as a todo). Feasibility 4
(PR 2 depends on S1 and S2) needed no change, since the fallbacks are defined:

- **Completeness.**
  - 1: `stopsPastTop` is now per lift, decided at `.began` (E9, E10).
  - 2: `AnytimeDrop`'s shape and its handler: day captured, midnight, clean-up,
    `.block` ignored in PR 2 (E8).
  - 3: haptics (E16).
  - 4: R10, a block placed on now's grid line starts at once. The edge already
    exists for backlog drops; fixing it changes a plan-today rule.
  - 5: no made-up length on the ghost row (D12).
  - 6: what a D8 reversal changes (D8).
- **Consistency.**
  - 1: the CEO table's numbers.
  - 2: the pending drop's `origin` (E12).
  - 3: D2's wording.
  - 4: `TodoGhost` gains an optional length, R1 updated.
  - 5: the Mac order is "either order", citation fixed (E9).
  - 6: the CEO E15 wording narrowed.
  - 7: the diagram's `schedule(atStartMinute:)`, D2's cost, R8's midnight case.
- **Clarity.**
  - 1: `anytimeMove` and `anytimeTarget`, following `BlockRemoval`, with
    `onHover` firing on change only (E9, E14).
  - 2: `AnytimeDrop` (E8).
  - 3: the two empty-day hints are now a Phase 2 (design) item, not a todo.
  - 4: R4's floor: 3 hours, or cap the strip at 2.5 rows on compact width.
  - 5: S1's Mac criteria.
  - 6: `isTargeted` tagged PR 2.
  - 7: one-line hint that truncates, read in full by VoiceOver (D2).
- **Feasibility.**
  - 1: the post-prompt announcement fires from `onDismiss` at high priority
    (E15).
  - 2: `EdgeAutoScroll.isPastTop(y:offset:)`, tested with non-zero offsets
    (E10).

**Launch 3** (Claude subagent, both inputs read in full): **7/10, FAIL**, with
Scope passing. 20 new findings and 1 advisory, none repeated from launches 1
and 2. All were applied:

- **Completeness.**
  - 1: the two empty-day hints became R11, owned by the design phase, with a
    preview check.
  - 2: late-day placement widens R10.
  - 3: a day guard on both tabs (E7).
  - 4: a refused release fades back (E9).
  - 5: drop routing moves into `Support/PlanDrop.swift` with `PlanDropTests`
    (E17).
  - 6: an x check, plus first-slot overshoot in R2 and the manual list.
  - 7: every announcement at high priority (E15).
- **Consistency.**
  - 1: "at or after now" everywhere.
  - 2 and 3: CEO summary fixes.
  - 4: the status line names the pending taste decisions.
  - 5: more doc comments (E3, E5).
- **Clarity.**
  - 1: content coordinates at every `isPastTop` call (E9).
  - 2: the status line says the closing requirements are part of the plan.
  - 3: `TodoGhost` keeps its size and the strip passes its measured width.
  - 4: `accepts` sets, and `Actions` described as optional inputs.
  - 5: the fallback's `margin` defined (E10).
- **Advisory:** S1's fallback is also put to the user.
- **Feasibility.**
  - 1: eligibility lives in `DragTracker`.
  - 2: `pendingAnnouncement`.
  - 3: `Ghost.isEstimated` and an optional `PendingDrop.minutes`.

**Loop outcome:** three launches, the cap. Launch 3's fixes weren't
re-reviewed (no fourth launch on changed input), and each was checked against
the amended plan text instead: **issues verified: 21 of 21** (applied edits,
not a verdict). Latest score 7/10. **Decision: spec not re-verified** after
launch 3 (DONE_WITH_CONCERNS, 7/10). The dual voices and Eng phase review the
final text.

**Design-phase item (R11):** an empty Plan day shows two drag hints at once,
the strip's and the timeline's (`EmptyPlanMessage`, `PlanDayView.swift:348-364`).

**0H document approval:** auto-decided **A**: approve the working plan and the
CEO summary as they stand and continue to 0I. Both reflect the decisions in the
ledger. The taste decisions (D8, R10) stay open for the final gate.

#### 0I. Temporal interrogation

```
  HOUR 1 (foundations):   Todo.plan(startMinute: nil), isRemovableFromPlan's guard,
                          PlanDrop.route (.task), tests first; hostless tests only
                          reach Models and Support, so build views separately
  HOUR 2-3 (core logic):  AnytimeStrip.Actions, the empty row and its VoiceOver hint,
                          AnytimeDropDelegate, PlanDayView's strip in both layouts,
                          PendingDrop's placement/origin/optional minutes
  HOUR 4-5 (integration): two adjacent onDrop targets sharing `dragged`; the estimate
                          prompt's onDismiss announcement; the iPhone drawer and the
                          worst-case layout (R4); previews compile on macOS and iOS
  HOUR 6+ (polish/tests): VoiceOver checks on iOS and the Mac; Remove on the strip;
                          PR 2's spike (S1-S4) before any lift work, then E9's
                          Mac release path, the riskiest code in the plan
```

Effort: PR 1 about 2 days for a person, about 1.5 h for CC + gstack. PR 2,
spike included, about 4 days for a person, about 4 h for CC + gstack.
Feasibility blockers: S1 and S2, both gated, with fallbacks that go to the user.
No other pending choices.

### Phase 1: CEO review, dual voices

Both voices reviewed the snapshot `b937db6b…fc206` (the plan after the spec
loop). The native voice echoed that hash; Codex got the same file inlined.

**Native voice (Claude subagent):**
- F1 (Critical): on iOS, PR 1 ships creation without a sighted removal, against
  E1's own rule. Fix: an iOS context menu on Plan's strip rows.
- F2 (High): D8's restriction protects nothing, because `Block.move` already
  lets a missed block move later and then be removed. Fix: reverse D8 and file
  the review-history hole.
- F3 (High): that anytime blocks are wanted is unproven. Fix: gate PR 2 on
  use, with a trigger and a stop rule.
- F4 (High): if PR 2 goes ahead, split it: anytime → timed and the Move
  actions first, the top-edge lift deferred, and no timed → anytime drag on the
  Today tab.
- F5 (Medium-High): the all-day band was a skipped alternative to a separate
  strip.
- F6 (Medium): a quick-entry "Today" toggle was a skipped creation path.
- F7 (Medium): the plan is heavy and its line numbers will rot.

**Outside voice (Codex, gpt-6-astra, completed):**
- 1 (High): no complete touch workflow on iPhone or iPad.
- 2 (High): D8 restricts replanning without protecting history.
- 3 (High): R10's late-day placement shrinks the capacity bar's "planned"
  with no work done. Fix: refuse it and keep the block anytime.
- 4 (Medium): anytime-first use has no length editing or reordering.
- 5 (High): gesture infrastructure comes before evidence. Fix: an
  action-based workflow first, drags gated on use.

```
CEO DUAL VOICES — CONSENSUS TABLE:
  Dimension                             Claude              Codex               Consensus
  1. Premises valid?                    No (F2, F3, F1)     No (2, 5, 1)        CONFIRMED: D8's premise is false; daily-use need unproven
  2. Right problem to solve?            PR 1 yes, PR 2 not yet   Commitments yes, gestures not first   CONFIRMED
  3. Scope calibration correct?         No: PR 1 short on iOS, PR 2 long   Same   CONFIRMED
  4. Alternatives sufficiently explored? No (all-day band, quick entry, actions only)   No (actions first, list management)   CONFIRMED (different alternatives)
  5. Competitive/market risks covered?  Low; drift from Calendar/Things habits   Not raised   N/A (single voice)
  6. 6-month trajectory sound?          Regret: top-edge scroll, rotting PR 2 spec   Regret: gestures before evidence   CONFIRMED
```

**Dispositions:**
- **Both voices, applied:**
  - iOS Remove through a long-press menu on Plan's strip rows in PR 1 (E1, E8;
    reverses CP3).
  - D8 back to its first rule (taste, at the gate), with the review-history
    hole filed as a todo.
- **Both voices, user challenge (not applied):** gate PR 2's drags on observed
  use and ship an action-based anytime ↔ timed path first. This changes the
  direction you set (item 3 is "drag", and D3 put the drags on both tabs), so
  it waits for the final gate. Native F4's split (2a/2b, no Today-tab
  timed → anytime drag) is that challenge's fallback.
- **Codex only, taste, applied:** anytime → timed never lands before now
  (D4, E11).
- **Codex only, deferred:** anytime length editing and strip reordering (todo).
- **Native only, deferred or routed:**
  - F5's all-day band goes to the design phase (R11). D2 is the user's call.
  - F6's quick-entry toggle becomes a todo.
  - F7: kept as is (P6). If the user challenge is accepted, PR 2 shrinks to an
    appendix anyway.

### Phase 1: CEO review sections

Mode: SELECTIVE EXPANSION. Governing rows: D1–D5 (user), CP1, CP2, CP6
(accepted), CP3 (reversed by the voices), SR-C1 (reversed), SR2-R10, SR3,
0H-APPROVAL, and the voices' dispositions above.

**Section 1: Architecture.**

```
  RootView ─► PlanView ─► PlanDayView ──┬─► AllDayEventsRow
                                         ├─► CapacityBar
                                         ├─► AnytimeStrip ◄── Actions(removal, drop, dragStart*, schedule*)
                                         │      └─ AnytimeDropDelegate ─► PlanDrop.route ─► Todo.plan(nil)
                                         ├─► DayTimeline ◄── drop(accepts), anytimeMove*, anytimeTarget*
                                         │      └─ TimelineDropDelegate ─► PlanDrop.route ─► Todo.plan / Block.schedule*
                                         └─► PlanDrawer ─► PlanBacklogList (Add to …, Add to … (Anytime))
  RootView ─► TodayView ──┬─► AnytimeStrip ◄── Actions(toggle, open, dragStart*, schedule*)
                          └─► DayTimeline ◄── drop(.anytimeBlock)*, anytimeMove*, anytimeTarget*
  Support: PlanDrop (new), PlanDragItem (Source*), EdgeAutoScroll (isPastTop*), BlockDrag (fits*)
  Models:  Todo.plan(startMinute: Int?), Block.makeAnytime()*, Block.schedule()*, isRemovableFromPlan
  (* = PR 2)
```

- **Block placement state machine:**

  ```
            plan(nil)            schedule(s)           remove
  backlog ───────────► ANYTIME ─────────────► TIMED ─────────► (deleted, task back in backlog)
     ▲                  │  ▲   makeAnytime()    │
     │   remove (D5)    │  └────────────────────┘
     └──────────────────┘
  Done, moved, backlog and dropped blocks: no transitions here (guards: isOpen, isReschedulable).
  ```

  Invalid transitions are refused by the model guards (E2–E4), not the views.
- **Coupling:** `DayTimeline` gains `anytimeMove`, `anytimeTarget` and a
  `PlanDragItem`-typed `perform`. That's the hotspot named in Step 0. The rules
  go to Support (`EdgeAutoScroll.isPastTop`, `PlanDrop.route`, `BlockDrag`
  fits), so the view grows by wiring, not logic. **WARNING:** the user challenge,
  if accepted, removes most of this growth.
- **Scaling:** the strip reads the same all-block `@Query`. That's the existing
  "Scope Today's block fetch" todo, with no new cost class.
- **Security:** local only, a private `ownProcess` type, `.copy` proposals.
  Nothing new.
- **Rollback:** no schema change, so reverting either PR is safe. Anytime
  blocks created by PR 1 stay valid data for the old build (Today shows them).

**Section 2: Error and rescue map.**

```
  CODEPATH                      | WHAT CAN GO WRONG               | HANDLING
  ------------------------------|---------------------------------|-----------------------------------------------
  Todo.plan(startMinute: nil)   | save throws                     | block deleted, estimate restored, rethrown; BlockEditing logs, returns false
                                | not plannable / bad length      | returns nil, nothing written
  Block.removeFromPlan          | save throws                     | removal stays pending in memory, logged (as now)
  Block.makeAnytime / schedule  | save throws                     | change stays in memory, logged, retried by the next save (as move)
                                | guard fails                     | returns false, nothing written, no announcement, no tap
  PlanDragItem decode           | foreign or corrupt bytes        | loadTransferable fails, perform never runs
  PlanDrop.route                | stale id, other day, wrong kind | .ignore, nothing written
  Estimate prompt               | cancelled / midnight            | pendingDrop cleared, nothing written, no announcement
```

**WARNING:** a failed save on a VoiceOver "Add" is silent (E15 announces only
success), as the existing timed Add already is. A save failure on the local
store is rare and the task stays in the backlog, so the state is consistent.
No change.

**Section 3: Security.** No new attack surface: no network, no new
persistence, and the only new input is the drag payload. It's parsed as a UUID
(or `block:` plus a UUID) under a private type visible only to the process, and
a foreign drag is refused by type and by a nil `hover`. No issues found.

**Section 4: Data flow and interaction edge cases.**

- **Async ordering:** the invariant is that a drop lands only on the day shown,
  and only for a backlog todo or an open anytime block at decode time. The
  payload decodes after `performDrop` returns.
  - Order A: the decode lands before midnight, so the route matches and it
    lands.
  - Order B: midnight passes before the decode, so the captured day isn't the
    day shown and the route ignores it (E7, E8, E17).
  - The same holds for a todo planned from another window first: it's no
    longer in the backlog, so it's ignored.

  `PlanDropTests` pin both orders with fixed days.

```
  INTERACTION                  | EDGE CASE                         | HANDLED? | HOW
  -----------------------------|-----------------------------------|----------|-------------------------------------
  Backlog → strip drop         | second Mac window                 | yes      | hover nil there, refused
                               | unestimated task, prompt cancelled| yes      | pending cleared, nothing written
                               | decode after midnight             | yes      | day guard (E8, E17)
  Strip row → timeline         | lands before now late in the day  | yes      | refused, stays anytime (D4, E11)
                               | row dropped on its own strip      | yes      | accepts = .task only (E6)
  Lift past the top            | block ticked/removed mid-lift     | yes      | perform refuses, fades back (E9)
                               | tab switch mid-lift               | yes      | onDisappear clears hover (E9)
                               | sideways over the backlog pane    | yes      | x check (E10)
  Strip                        | zero rows / many rows             | yes      | hint row / scroll at 3.5 rows
  Remove on strip (iOS menu)   | done row                          | yes      | removal only on open rows
```

**Section 5: Code quality.** New code follows the repo's patterns:
- model guards that return Bool, `BlockEditing` commits, Support rules with
  hostless tests, `BlockRemoval`-style inputs.
- DRY holds: `TodoGhost` is shared and placement is consolidated (E11).

One watch item: `TimelineContent.handle(_:for:)` gains the over-Anytime branch.
Keep the decision in `isPastTop` and the stored eligibility so the method
doesn't pass five branches. No further issues found.

**Section 6: Tests.**

```
  NEW CODEPATH                         | TEST TYPE        | IN PLAN
  -------------------------------------|------------------|--------------------------------
  Todo.plan(nil), bounds, dup guard    | unit (hostless)  | PlanTests
  isRemovableFromPlan today's anytime  | unit             | PlanTests (incl. updated case)
  PlanDrop.route (.task, .anytimeBlock)| unit             | PlanDropTests (new)
  makeAnytime / schedule               | unit             | TodayBlocksTests
  PlanDragItem.Source bytes            | unit             | PlanDragItemTests
  EdgeAutoScroll stopsPastTop/isPastTop| unit             | EdgeAutoScrollTests
  BlockDrag wrappers and fits          | unit             | BlockDragTests
  Strip UI, drop delegate, menus       | manual + preview | Manual verification
  Announcements, haptics               | manual           | Manual verification (iOS + Mac)
```

- The test for a 2 am Friday ship: `PlanDropTests` and `PlanTests`.
- Hostile QA: a drop decoded at 00:00:01, and a 2 h strip row at 23:30.
  Both are covered.
- Flakiness: the date tests use fixed calendars, as `DayClockTests` does. No
  gaps beyond what's manual by design.

**Section 7: Performance.** The strip filters the existing all-block query once
per render, like the timeline. Lift tracking keeps its class-based tracker, so
nothing redraws per sample. No issues found.

**Section 8: Observability.** New saves log through `BlockEditing`'s logger
under the "Plan" and "Today" categories, as today. A drop the route ignores
isn't logged; it lands nowhere, which the user sees. No dashboards apply to a
local personal app. No issues found.

**Section 9: Deployment.** There's no migration, no schema change and no flag.
PR 1 can ship alone, and either PR reverts cleanly. The post-merge check is the
manual list on the simulators and the Mac. No issues found.

**Section 10: Long-term trajectory.**
- **Reversibility:** 4 of 5 (no schema; a removed strip leaves valid data).
- **Debt:** `DayTimeline`'s growth, and a heavy PR 2 spec if PR 2 waits (F7).
- **Platform potential:** `PlanDragItem.Source` and `PlanDrop` make later
  cross-container drags cheap.
- **Retrospective on cherry-picks:** deferring CP3 was wrong. Both voices showed
  the iOS menu is what makes E1 true, so it's reversed.

**Section 11: Design and UX.**

```
  Plan tab ─► [all-day] [capacity] [Anytime strip] [timeline] (+ drawer on iPhone)
     strip empty ──drag task──► strip lit (tint, ghost row) ──drop──► row in backlog order
         │                                   └─ unestimated ─► prompt ─► row / cancel ─► nothing
         └─ long-press row (iOS) / right-click (Mac) ─► Remove  (PR 2: Move to Timeline)
  Today tab ─► [all-day] [strip if rows] [timeline]
     strip row ──drag (PR 2)──► timeline slot ≥ now ─► timed block
     timeline block ──lift past top (PR 2, strip shown)──► strip
```

- **Information architecture:** the planned day's commitments read top to
  bottom: events, capacity, untimed, timed.
- **State coverage:** the strip has empty (hint), hover (tint, ghost),
  pending (tint), rows, overflow (scroll) and done-row states. The error state
  is a silent no-op (Section 2).
- **Accessibility:**
  - VoiceOver actions on rows, an empty-strip hint, and announcements at high
    priority.
  - 44 pt rows on iOS and a Dynamic Type cap.
  - The iOS menu gives sighted touch users the same Remove.
- **AI slop risk:** low. The strip reuses the timeline's own fill, ghost and
  row styles.
- **DESIGN.md:** doesn't exist yet (open todo).
- **Responsive:** R4's iPhone floor.

Consider the deeper design review: /autoplan's design phase runs next.

### Phase 1: CEO required outputs

**NOT in scope:**
- **Deferred to TODOS (with PR 1):**
  - Sighted Remove on Plan's timeline blocks on iOS.
  - R10's placement edge.
  - The review-history hole.
  - Anytime length editing and strip reordering.
  - A quick-entry "Today" toggle.
  - R2's fallback threshold note, if it ships.
- **Rejected:**
  - A Backlog tab "Add to Today (anytime)" (user, D1).
  - A capacity-bar anytime share (CP5, not requested).
  - The landing highlight (CP4, design may reopen).
  - A ⌥ shortcut (an existing todo covers it).
- **Pending at the gate:** gating PR 2's drags (user challenge), and the all-day
  band instead of a strip (design phase, then the user).

**What already exists:** see 0B's table. Every sub-problem reuses existing code.
The new pieces are the strip's drop delegate, `PlanDrop`, the lift's exit past
the top, and the iOS menu on strip rows.

**Dream state delta:** after this plan, anytime is a working day list on Plan,
creatable, removable and convertible, with Today able to give a block a time.
Left for the 12-month ideal: sighted iOS removal for timeline blocks, keyboard
moves, length editing for anytime blocks, a recorded miss history, and sync.

**Error and rescue registry:** the Section 2 table, 7 codepaths, no critical
gaps.

**Failure modes registry:**

```
  CODEPATH                 | FAILURE MODE                  | RESCUED? | TEST? | USER SEES?            | LOGGED?
  -------------------------|-------------------------------|----------|-------|-----------------------|--------
  Todo.plan(nil)           | save fails                    | Y        | Y     | task stays in backlog | Y
  removeFromPlan (strip)   | save fails                    | Y        | Y     | row gone, retried     | Y
  makeAnytime / schedule   | save fails                    | Y        | N*    | change shown, retried | Y
  drop decode              | foreign/corrupt/after midnight| Y        | Y     | nothing lands         | N
  lift past top (Mac)      | release order                 | Y        | spike | block goes anytime    | N
  late anytime → timed     | would start before now        | Y        | Y     | drop refused          | N
  * the same untested path as `move` today; the guards are tested
```

No critical gaps: no row is unrescued, untested and silent at once.

```
  +====================================================================+
  |            MEGA PLAN REVIEW — COMPLETION SUMMARY                   |
  +====================================================================+
  | Mode selected        | SELECTIVE EXPANSION                         |
  | System Audit         | DayTimeline is the hotspot; no prior work   |
  |                      | on main; 3 sibling sessions overlap (R1)    |
  | Step 0               | D1-D5 binding; CP1/2/6 accepted; spec loop  |
  |                      | 3 launches (6, 7, 7/10), 21/21 verified     |
  | Section 1  (Arch)    | 1 issue (DayTimeline growth, WARNING)       |
  | Section 2  (Errors)  | 7 error paths mapped, 0 GAPS (1 WARNING)    |
  | Section 3  (Security)| 0 issues found, 0 High severity             |
  | Section 4  (Data/UX) | 11 edge cases mapped, 0 unhandled           |
  | Section 5  (Quality) | 1 watch item                                |
  | Section 6  (Tests)   | Diagram produced, 0 gaps                    |
  | Section 7  (Perf)    | 0 issues found                              |
  | Section 8  (Observ)  | 0 gaps found                                |
  | Section 9  (Deploy)  | 0 risks flagged                             |
  | Section 10 (Future)  | Reversibility: 4/5, debt items: 2           |
  | Section 11 (Design)  | 0 new issues; R11 + all-day band to design  |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (12 items)                          |
  | What already exists  | written                                     |
  | Dream state delta    | written                                     |
  | Error/rescue registry| 7 rows, 0 CRITICAL GAPS                     |
  | Failure modes        | 6 total, 0 CRITICAL GAPS                    |
  | TODOS.md updates     | 6 items proposed (added with PR 1)          |
  | Scope proposals      | 8 proposed, 3 accepted (+CP3 reversed in)   |
  | CEO plan             | written                                     |
  | Outside voice        | codex (gpt-6-astra) completed               |
  | Lake Score           | N/A (no coverage-scored questions asked)    |
  | Diagrams produced    | 5 (architecture, state, data flow, layout,  |
  |                      | user flow)                                  |
  | Stale diagrams found | 0                                           |
  | Unresolved decisions | 1 user challenge + 3 taste (at the gate)    |
  | Reality rows         | 7/7 rows, 0 unverified                      |
  +====================================================================+
```

**Unresolved decisions (for the final gate):**
- UC1: gate PR 2's drags on use.
- Taste: D8 back to its first rule.
- Taste: anytime → timed never before now.
- Taste: R10 accepted with a todo.

### Implementation tasks (CEO)

- [ ] **T1 (P1, human: ~1h / CC: ~10min)**: AnytimeStrip: iOS long-press
  menu on Plan's strip rows with Remove.
  - Surfaced by: dual voices F1 / Codex 1.
  - Files: `Views/AnytimeStrip.swift`.
  - Verify: the PR 1 iPhone/iPad menu check.
- [ ] **T2 (P1, human: ~1h / CC: ~10min)**: Block and tests: D8 back to its
  first rule (`makeAnytime()` on any open timed block).
  - Surfaced by: dual voices F2 / Codex 2.
  - Files: `Models/Block.swift`, `DailyPlannerTests/TodayBlocksTests.swift`.
  - Verify: the `makeAnytime` tests.
- [ ] **T3 (P1, human: ~1h / CC: ~10min)**: BlockDrag: `placedStartIfFits`
  and `appendedStartIfFits` for anytime → timed.
  - Surfaced by: Codex 3.
  - Files: `Support/BlockDrag.swift`, `DailyPlannerTests/BlockDragTests.swift`.
  - Verify: the fits tests.
- [ ] **T4 (P1, human: ~2h / CC: ~15min)**: Support: `PlanDrop.route` and
  `PlanDragKind`, with tests.
  - Surfaced by: spec review launch 3, completeness 5.
  - Files: `Support/PlanDrop.swift`, `DailyPlannerTests/PlanDropTests.swift`.
  - Verify: `xcodebuild test`.
- [ ] **T5 (P2, human: ~15min / CC: ~2min)**: TODOS: add the six follow-ups
  with PR 1.
  - Surfaced by: NOT in scope.
  - Files: `docs/TODOS.md`.
  - Verify: the diff.

### Phase 2: Design review

Baseline edits for the design amendments (exact replacements against the design checkpoint):

<!-- autoplan-baseline-edits:design {"sourceSha256":"938ecafded8e1f0f0c6d92b2cc186a9049350a31b8a219c24cf51b70ee409e98","replacements":[{"oldText":"  padding and a divider. The hint is one line and truncates at the end at large\n  sizes, and VoiceOver reads it in full. With rows, it grows as on Today: up to\n","newText":"  padding and a divider. The hint is one line in `PlanStyle.emptyHintFont`,\n  `.tertiary`, led at a row title's inset and centred on the row beside\n  \"Anytime\". At large sizes it scales down to 85% before it truncates, so\n  \"anytime\" isn't the word cut off. With an empty backlog it reads \"None\"\n  instead, since there's nothing to drag. VoiceOver reads the strip as E8\n  says. With rows, it grows as on Today: up to\n"},{"oldText":"  so the strip could stay up until the next drop.\n","newText":"  so the strip could stay up until the next drop. *(The design review also\n  weighed the CEO voice's all-day band and kept the strip. Events are\n  read-only and external, while anytime rows tick, drag, count and get\n  removed, so one band would blur what a drop on an event means. Tomorrow\n  shows no events, so the band would exist only on today. And the Today tab\n  already ships the strip.)*\n"},{"oldText":"    platforms, and Mac context menu items.\n","newText":"    platforms, and Mac context menu items. On iPhone and iPad a sighted user\n    has no \"Move to Anytime\" on a timeline block, since its long press is the\n    lift. So while the Today tab's strip is hidden, the way there is Plan\n    Today. A strip row's long-press menu holds \"Move to Timeline\" (E8).\n"},{"oldText":"  dropped on the strip takes its place in that order, not the drop point.\n","newText":"  dropped on the strip takes its place in that order, not the drop point. On\n  Plan, open rows come first and done rows after them, each group in backlog\n  order. Plan can't act on done rows, and since Plan never ticks, nothing jumps.\n  The Today tab keeps pure backlog order, so a tick doesn't move a row. *(The\n  open-first order is from the design review; taste decision, at the final\n  gate.)*\n"},{"oldText":"  mid-drag). While a backlog row or a strip-bound timeline block is over the\n  strip, the strip tints with `PlanStyle.ghostFill` and takes a dashed outline\n  in `PlanStyle.ghostStroke`. On an empty strip, a dashed ghost row replaces\n  the hint, in the same height: the backlog task's title, and its length once\n  known. An unestimated task shows no length until the prompt sets one. The row\n  is drawn by `TodoGhost` (E8). A strip with rows adds no row, since the block lands in\n  backlog order anyway (D10). A lifted timeline block only tints and outlines,\n  whatever the rows. While an anytime drop waits on its estimate prompt, the\n  tint (and the ghost row on an empty strip) stays, as the timeline's pending\n  ghost does.\n","newText":"  mid-drag). While a backlog row or a lifted timeline block is over the strip,\n  the strip's block column (from the gutter's trailing edge to the trailing\n  inset, in `TimelineStyle.shape`; on an overflowing strip, its visible area)\n  tints with `PlanStyle.ghostFill` and takes a dashed outline in\n  `PlanStyle.ghostStroke`.\n  - **Empty strip:** a dashed ghost row replaces the hint, in the same\n    height, drawn by `TodoGhost` (E8). It shows the task's or block's title,\n    and its length once known; an unestimated task shows none until the\n    prompt sets one. That row is the outline then, so the strip draws no\n    second dashed box around it.\n  - **Strip with rows:** it adds no row, since the block lands in its order\n    anyway (D10).\n  - **A lifted block over Anytime:** its held ghost fades out, and its\n    original stays at `TimelineStyle.originOpacity`, so nothing on the\n    timeline suggests it will land there (E9).\n  - **While an anytime drop waits on its estimate prompt:** the tint stays,\n    and on an empty strip the ghost row stays too, as the timeline's pending\n    ghost does.\n\n  *(The design review added the lifted block's ghost row and fade-out, and\n  the outline rules.)*\n- **D13: A block that lands on the strip is shown landing.** After a saved\n  strip drop, an \"Add to … (Anytime)\" or a \"Move to Anytime\", the strip\n  scrolls to the new row (a `ScrollViewReader` keyed by the block id). The row\n  then tints with `PlanStyle.ghostFill` for about a second and fades out. With\n  Reduce Motion the scroll jumps, and the tint appears and disappears without\n  a fade. Without this, a block that lands in backlog order out of view, or in\n  an overflowing strip, shows nothing but a change in the capacity bar.\n  *(Design review; reopens the CEO review's CP4.)*\n- **D14: Each empty target says what a drop there means.** On an empty Plan\n  day, the strip's hint stays \"Drag a task here to do it anytime\".\n  `EmptyPlanMessage`'s hint changes from \"Drag a task from the backlog onto\n  the timeline.\" to \"Drag a backlog task here to give it a time.\" The centred\n  title stays the strongest text, so timed planning still reads as the main\n  path. *(Design review; resolves R11.)*\n"},{"oldText":"- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `isTargeted: Bool`\n","newText":"- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `isTargeted: TimelineDrop.Ghost?`\n"},{"oldText":"    the block landed on (nil if refused), so the row can announce it (E15).\n","newText":"    the block landed on (nil if refused), so the row can announce it (E15).\n    The source row isn't dimmed during a drag: a cancelled system drag isn't\n    reported, so a dim could stick. The drag preview is the `AnytimeRow`\n    itself (its fill, no checkbox) at `PlanStyle.dragPreviewWidth`, like a\n    backlog row's.\n"},{"oldText":"  Tomorrow), since VoiceOver users don't drag. `isTargeted` (PR 2) tints the\n  strip for a lifted timeline block (D12). `TodoGhost`, now `private` in\n","newText":"  Tomorrow), since VoiceOver users don't drag. With an empty backlog the row\n  reads \"None\", and VoiceOver hears \"Anytime, none\" with no hint (D2).\n  `isTargeted: TimelineDrop.Ghost?` (PR 2) carries the lifted timeline\n  block's title and length, for the tint and, on an empty strip, its ghost row\n  (D12). `TodoGhost`, now `private` in\n"},{"oldText":"    - `anytimeTarget: AnytimeTarget?`, `{ onHover: (Bool) -> Void }`. Nil means\n      no strip sits above the timeline: the Today tab with an empty strip.\n","newText":"    - `anytimeTarget: AnytimeTarget?`, `{ onHover: (TimelineDrop.Ghost?) -> Void }`,\n      which passes the hovering block's title and length, and nil when it\n      leaves. Nil means no strip sits above the timeline: the Today tab with an\n      empty strip.\n"},{"oldText":"    `EdgeAutoScroll.isPastTop(x:y:offset:width:)` holds (E10) and `allows`\n","newText":"    `EdgeAutoScroll.isPastTop(x:y:offset:width:margin:wasOver:)` holds (E10) and `allows`\n"},{"oldText":"    the Mac) doesn't count. Then the ghost stays at\n    the top, held as now, and dims to `TimelineStyle.originOpacity`. The drag\n    pill hides, and iOS gives the rigid tap it gives at a bound. `onHover`\n    fires only when that state changes, not on every sample.\n","newText":"    the Mac) doesn't count. Then the held ghost fades out and the original\n    stays at `TimelineStyle.originOpacity` (D12). The drag pill hides, and iOS\n    gives a `.selection` tap on entering; the rigid tap stays for bounds.\n    Entering takes the pointer past `-margin`, and leaving takes it 8 pt back\n    inside the timeline (E10), so a finger resting at the edge doesn't flicker.\n    `onHover` fires only when that state changes, not on every sample.\n"},{"oldText":"    stored in `DragTracker` and `isPastTop(x:y:offset:width:)` with\n","newText":"    stored in `DragTracker` and `isPastTop(x:y:offset:width:margin:wasOver:)` with\n"},{"oldText":"  - **Every way a lift ends calls `onHover(false)`** if it was over Anytime: a\n","newText":"  - **Every way a lift ends calls `onHover(nil)`** if it was over Anytime: a\n"},{"oldText":"  - `static func isPastTop(x:y:offset:width:margin:) -> Bool` takes a content\n    point and the scroll offset, as `travel(from:to:offset:visibleHeight:)` does\n    (`EdgeAutoScroll.swift:102`). It's true when `y - offset < -margin` and\n    `0...width` contains `x`. `margin` defaults to 0; R2's fallback sets it to\n    half a strip row, and between the edge and the margin nothing scrolls\n    (`stopsPastTop`) and nothing lights. iOS's `.changed` and `.ended` and the\n","newText":"  - `static func isPastTop(x:y:offset:width:margin:wasOver:) -> Bool` takes a\n    content point and the scroll offset, as `travel(from:to:offset:visibleHeight:)`\n    does (`EdgeAutoScroll.swift:102`).\n    - **Entering:** `wasOver` is false, and it's true when `y - offset <\n      -margin` and `0...width` contains `x`.\n    - **Staying:** `wasOver` is true, and it stays true until `y - offset > 8`\n      (8 pt inside the timeline) or x leaves `0...width`. That hysteresis keeps\n      a finger at the edge from flickering.\n    - `margin` defaults to 0. R2's fallback sets it to half a strip row, and\n      between the edge and the margin nothing scrolls (`stopsPastTop`) and\n      nothing lights. iOS's `.changed` and `.ended` and the\n"},{"oldText":"  delegate then proposes `.forbidden` with no ghost, and the row offers no\n  \"Move to Timeline\". (PR 2)\n","newText":"  delegate then proposes `.forbidden` with no ghost. VoiceOver omits the row's\n  \"Move to Timeline\", as is its convention. The Mac's context menu shows it\n  disabled rather than leaving it out, as macOS keeps unavailable commands\n  visible. (PR 2)\n"},{"oldText":"    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)\n","newText":"    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)\n- **E18: VoiceOver reads Plan top to bottom.** The order is the all-day row\n  (sort priority 24×60+3), then the capacity bar, then the Anytime strip\n  (+2), then the grid summary (+1), then the blocks. The capacity bar has no\n  priority today. `PlanDayView` gives it `24×60+2.5` at its call site, so the\n  calendar session's `CapacityBar` file stays untouched. (PR 1)\n"},{"oldText":"| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPastTop(x:y:offset:width:margin:)` (E10) |\n","newText":"| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPastTop(x:y:offset:width:margin:wasOver:)` (E10) |\n"},{"oldText":"| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states (E8, D11, D12); drag source, Move to Timeline, `isTargeted` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement and origin (E12), Add to … (Anytime), announcements (E15); strip-row drags, block drops (E7), `anytimeMove` and `anytimeTarget` (E9, E14) |\n","newText":"| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, Plan's open-first order, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `isTargeted` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement and origin (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13); strip-row drags, block drops (E7), `anytimeMove` and `anytimeTarget` (E9, E14) |\n"},{"oldText":"   empty, with rows, with a done row, hovered (empty and with rows) and\n   pending; Today's previews unchanged.\n","newText":"   empty, with rows, with a done row, hovered (empty and with rows), pending,\n   with an empty backlog (\"None\"), and overflowing with a new row landing below\n   the fold (D13); Today's previews unchanged.\n"},{"oldText":"   announcements (E15), the strip drop's haptic (E16), and Remove on the strip.\n","newText":"   announcements (E15), the strip drop's haptic (E16), Remove on the strip,\n   `EmptyPlanMessage`'s new hint (D14) and the capacity bar's VoiceOver order\n   (E18).\n"},{"oldText":"   `EdgeAutoScroll.stopsPastTop` and `isPastTop(x:y:offset:width:margin:)`\n","newText":"   `EdgeAutoScroll.stopsPastTop` and `isPastTop(x:y:offset:width:margin:wasOver:)`\n"},{"oldText":"   `onHover(false)` exit and the Mac release (E9), the strip's targeted state,\n","newText":"   `onHover(nil)` exit and the Mac release (E9), the strip's targeted state,\n"},{"oldText":"  - `isPastTop(x:y:offset:width:margin:)` with offsets 0, 120 and 900: true\n","newText":"  - `isPastTop(x:y:offset:width:margin:wasOver:)` with offsets 0, 120 and 900: true\n"},{"oldText":"    width. With a margin of 22, true only above `offset - 22`.\n","newText":"    width. With a margin of 22, true only above `offset - 22`. With\n    `wasOver` true it stays true up to `offset + 8` and turns false past it,\n    and turns false when x leaves the width.\n"},{"oldText":"  - The \"Empty\" and \"Today, empty\" previews: how the strip's hint and the\n    timeline's empty message read together (R11, the design phase's call).\n","newText":"  - The \"Empty\" and \"Today, empty\" previews: the strip says \"Drag a task here\n    to do it anytime\", and the timeline says \"Drag a backlog task here to give\n    it a time\" under its title (D14).\n  - With an empty backlog, the empty strip reads \"None\".\n  - A drop or \"Add to … (Anytime)\" into an overflowing strip scrolls to the new\n    row and tints it for about a second; with Reduce Motion, no animation\n    (D13).\n  - VoiceOver on Plan reads the all-day row, then the capacity bar, then\n    Anytime, then the grid (E18).\n  - Plan's strip lists open rows before done ones (D10).\n"},{"oldText":"  - Dropping a strip row back on its own strip is refused.\n","newText":"  - Dropping a strip row back on its own strip is refused.\n  - A dragged strip row isn't dimmed, and its preview is the row itself.\n  - Late in the day, the Mac menu shows \"Move to Timeline\" disabled for a\n    block that can't fit (E11).\n"},{"oldText":"    lights, the ghost dims, the pill hides, and on iPhone there's a tap.\n    Release: the block is in the strip with its length.\n","newText":"    lights, the held ghost fades out while the original stays faded, the pill\n    hides, and on iPhone there's a light selection tap. Over an empty strip,\n    a ghost row shows the block's title and length. Release: the block is in\n    the strip with its length, scrolled into view (D13).\n  - Rest a finger right at the top edge: the strip doesn't flicker on and off\n    (E10's hysteresis).\n"},{"oldText":"  iPhone 17 Pro at default text size in that worst case [estimated; measure in\n  the preview]. If it shows less, Plan's strip caps at 2.5 rows on compact\n  width.\n","newText":"  iPhone 17 Pro at default text size in that worst case. The design review's\n  rough count leaves about 325 pt, about 5 hours [estimated; measure in the\n  preview]. If it shows less, Plan's strip caps at 2.5 rows on compact width.\n"},{"oldText":"- **R11: Two drag hints on an empty Plan day.** The strip's hint and the\n  timeline's `EmptyPlanMessage` (\"Drag a task from the backlog onto the\n  timeline\", `PlanDayView.swift:348-364`) show together. Owner: the /autoplan\n  design phase, which runs next; until it decides, PR 1 leaves both. Checked in\n  the \"Empty\" and \"Today, empty\" previews. The CEO review's native voice also\n  asked the design phase to weigh showing anytime blocks in the all-day band,\n  as Calendar does, instead of a separate strip (D2 is the user's call, so any\n  change goes to the gate).\n","newText":"- **R11: Two drag hints on an empty Plan day.** Resolved by the design\n  review: each target says what a drop there means (D14). The all-day band\n  was weighed and the separate strip kept (D2's note).\n"},{"oldText":"  'hasn't started' should include a start equal to now's minute (D9)\" (R10).\n","newText":"  'hasn't started' should include a start equal to now's minute (D9)\" (R10).\n- Add: \"Reveal a block placed by a menu action ('Add to …', 'Move to\n  Timeline') when it lands outside the visible part of the timeline: sighted\n  Mac users get no feedback otherwise (VoiceOver users get an announcement).\"\n"}]} -->


**Pre-review audit.**
- UI scope: Plan's strip (new on both days), its drop target, menus and
  hover states, the Today tab's strip-row drags and the lift to the strip,
  `EmptyPlanMessage`, and VoiceOver order.
- DESIGN.md: none. The open todo says to run /design-consultation once
  capture and planning have UI. Tokens live in `PlanStyle` and
  `TimelineStyle`.
- Prior design reviews: none logged.
- The designer is installed (`DESIGN_READY`), but /autoplan's design
  checklist puts the dual voices in Step 0.5's place. Mockups would also need
  a mid-pipeline board choice from the user. So no mockups were generated;
  the passes use the plan text and code as evidence.

**Step 0.**
- **0A:** 7/10. The behaviour is specified in unusual detail, but three
  moments go unspecified visually: the empty day's two hints, a lifted block
  over Anytime, and a drop that lands out of view. A 10 names every state's
  tokens and motion, and leaves no screen where two instructions or two
  ghosts compete.
- **0B:** no DESIGN.md, so the review proceeds on universal principles plus
  the existing tokens (the /design-consultation todo stays open).
- **0C:** existing pieces to reuse:
  - `AnytimeRow` and `BlockFill`.
  - `TimelineStyle`'s anytime row metrics.
  - `PlanStyle`'s ghost tokens (`ghostFill`, `ghostStroke`, `ghostDash`).
  - `TodoGhost`.
  - The all-day row's `.bar` and divider.
  - `EmptyPlanMessage`.
  - `BlockContent`'s announcements.
- **0D:** focus areas auto-decided to all seven passes (override P1).

**Dual voices.**
- **Claude subagent (design, independent review):** completed on input
  `4cd5147f…2617`. 14 findings: 3 high (F1–F3) and 11 medium. No critical
  ones.
- **Codex says (design, UX challenge):** unavailable. The run hit Codex's
  usage limit ("try again at Nov 14th, 2026 1:57 AM"), so no review ran. This
  is missing coverage, not a pass. Every design finding below is
  `[single-model]`.

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD:
═══════════════════════════════════════════════════════════════
  Check                                    Claude  Codex  Consensus
  ─────────────────────────────────────── ─────── ─────── ─────────
  1. Brand unmistakable in first screen?   N/A (in-app strip, app UI)  N/A  N/A
  2. One strong visual anchor?             YES (the timeline)          N/A  N/A
  3. Scannable by headlines only?          YES after D14               N/A  N/A
  4. Each section has one job?             YES after D14               N/A  N/A
  5. Cards actually necessary?             YES, none used (rows reuse block fill)  N/A  N/A
  6. Motion improves hierarchy?            YES (D13 landing, Reduce Motion honoured)  N/A  N/A
  7. Premium without decorative shadows?   YES (no decorative shadows)  N/A  N/A
  ─────────────────────────────────────── ─────── ─────── ─────────
  Hard rejections triggered:               none    N/A    N/A
═══════════════════════════════════════════════════════════════
```

**Pass 1: Information architecture, 6 → 9.**
- F1 (high): two drag hints on an empty day, the secondary target's read
  first. Auto-fixed as D14: each target says what a drop there means.
- F5: VoiceOver read the capacity bar last. Auto-fixed as E18.
- F6: capacity on top, then the all-day row and the strip as one band.
  Taste, declined: it moves the all-day row across the calendar session's
  hunks (R1) for a modest gain, so the current order stays. The gate shows it.
- The all-day band question was decided here: keep the strip (D2's note).
- It isn't 10 because DESIGN.md is still missing as the reference.

```
  Plan (iPhone, both days)                 reading order (visual = VoiceOver, E18)
  ┌───────────────────────────────┐
  │ Today | Tomorrow   (toolbar)  │        0  navigation
  │ [all-day row]   today only    │        1  events that bound the day
  │ 6h 30m planned · 9h free      │        2  capacity
  │ Anytime  Drag a task here …   │        3  untimed commitments (D2, D14)
  │ 09:00 ───────────────────     │        4  timed plan; empty: "Nothing planned
  │ 10:00 ───────────────────     │           for today / Drag a backlog task here
  │ ...                           │           to give it a time" (D14)
  │ [drawer: backlog]             │        5  the source
  └───────────────────────────────┘
```

**Pass 2: Interaction state coverage, 6 → 9.**

```
  FEATURE                 | LOADING      | EMPTY                               | ERROR                    | SUCCESS                               | PARTIAL
  ------------------------|--------------|-------------------------------------|--------------------------|---------------------------------------|---------------------------
  Plan's strip            | n/a (@Query) | hint; "None" with empty backlog     | n/a                      | rows, open before done (D10)          | overflow scrolls at 3.5 rows
  Backlog → strip drop    | n/a          | ghost row replaces the hint (D12)   | save fails: row stays in backlog, logged | scroll to row + 1 s tint (D13)   | prompt open: tint/ghost waits
  Strip row → timeline    | n/a          | —                                   | refused late: .forbidden, no ghost; Mac menu item disabled (E11) | lands ≥ now, pill shows time | —
  Lift → strip            | n/a          | ghost row with the block (D12)      | refused at release: fades back, no tap | row appears, scrolled into view | —
  Remove (menu, VO)       | n/a          | —                                   | save fails: stays removed in memory, logged | row gone, announced          | —
```

- F3 (high): a drop that lands out of view was invisible. Auto-fixed as D13.
- F10: refused "Move to Timeline" vanished on the Mac. Auto-fixed: shown
  disabled (E11).
- F11: an empty backlog under a "drag here" hint. Auto-fixed: "None".
- F4: menu actions on the Mac can place a block out of view. Deferred as a
  todo: it's a gap in the existing timed "Add to …" too.

**Pass 3: User journey, 7 → 9.**

```
  STEP | USER DOES                              | USER FEELS                | PLAN SPECIFIES?
  -----|----------------------------------------|---------------------------|------------------------------------------
  1    | Opens Plan Tomorrow at 19:00           | "what's tomorrow?"        | strip and capacity above the grid (D2)
  2    | Drags "Call the plumber" to Anytime    | quick commit, no slot hunt| tint, ghost row, lands in order (D12, D13)
  3    | Long-presses a wrong row (iPhone)      | "undo that"               | menu → Remove (E8)
  4    | Next day 14:00, a gap opens             | "fit it in now"           | drag row → slot ≥ now, pill shows time (D4)
  5    | 10:00 block missed                     | "later, sometime"         | lift past the top → strip, no flicker (E9, E10)
  6    | Evening review                          | honest record             | anytime blocks reviewed like timed (D8)
```

- F2 (high): the held ghost at the top contradicted the release. Auto-fixed:
  the ghost fades and the strip shows the block (D12, E9).
- F7: flicker and the wrong haptic at the edge. Auto-fixed: hysteresis and
  a `.selection` tap (E9, E10).
- F8: no sighted touch path on the Today tab while its strip is hidden.
  Auto-fixed as documentation (D3).
- Time horizons:
  - 5 seconds: the strip reads as "untimed".
  - 5 minutes: drop, remove and convert all have feedback.
  - 5 years: review stays honest (the miss-history todo).

**Pass 4: AI slop risk, 8 → 9.** This is OPERATE (app UI). No hard
rejections, no cards, no decorative shadows. The strip reuses the timeline's
own fill, ghost and type styles, so it reads as part of the timeline rather
than a new widget. F13's specifics (named fonts, inset and outline extent, no
nested dashes, scaling before truncation) moved it from adequate to specific.

**Pass 5: Design system alignment, 6 → 8.** Every new visual names a token:
- `PlanStyle.ghostFill`, `ghostStroke` and `emptyHintFont`.
- `TimelineStyle.shape`, `originOpacity` and the anytime row metrics.

No new component introduces a vocabulary of its own. It isn't higher because
DESIGN.md doesn't exist yet (the existing todo).

**Pass 6: Responsive and accessibility, 7 → 9.**
- **Layouts:** iPhone (the compact stack above the drawer) and iPad and the
  Mac (the pane plus the column) are both specified.
- **R4's floor:** re-estimated at about 5 hours.
- **Touch:** 44 pt rows on iOS.
- **VoiceOver:**
  - actions, an empty hint, high-priority announcements;
  - reading order (E18, from F5);
  - the D2/E8 conflict resolved (F14).
- **Dynamic Type:** text scales to 85% before it truncates (F13).
- **Haptics:** a selection tap on entering Anytime, distinct from the bound
  tap.
- **Not covered:** keyboard focus for the strip on the Mac and iPad is the
  existing "⌥ move" todo.

**Pass 7: Unresolved design decisions.**

```
  DECISION NEEDED                         | IF DEFERRED, WHAT HAPPENS
  ----------------------------------------|----------------------------------------------
  F6 layout order (capacity on top)       | none (kept as is; taste at the gate)
  F9 open-before-done on Plan (D10)       | adopted provisionally; the gate can revert to pure backlog order
  F4 reveal menu-placed blocks (Mac)      | todo; sighted Mac users may not see where "Add to …" landed
```

Resolved here: F1 (R11), F2, F3, F5, F7, F8, F10, F11, F12, F13, F14.

**NOT in scope (design):**
- F6's reordering (declined, taste).
- Revealing menu-placed blocks (todo).
- Keyboard focus on the strip (the existing "⌥ move" todo).
- DESIGN.md (the existing todo).
- Mockups (not generated in /autoplan).

**What already exists:**
- `AnytimeRow` and `BlockFill`.
- The `PlanStyle` ghost tokens and `TodoGhost`.
- The all-day row's `.bar` styling.
- `EmptyPlanMessage`.
- `BlockContent`'s announcement copy ("Moved to … to …").
- `BacklogView`'s high-priority announcement.

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope: strip, drops, menus |
  | Step 0               | 7/10; all 7 passes                          |
  | Pass 1  (Info Arch)  | 6/10 → 9/10 after fixes                     |
  | Pass 2  (States)     | 6/10 → 9/10 after fixes                     |
  | Pass 3  (Journey)    | 7/10 → 9/10 after fixes                     |
  | Pass 4  (AI Slop)    | 8/10 → 9/10 after fixes                     |
  | Pass 5  (Design Sys) | 6/10 → 8/10 after fixes                     |
  | Pass 6  (Responsive) | 7/10 → 9/10 after fixes                     |
  | Pass 7  (Decisions)  | 11 resolved, 1 deferred, 2 taste at gate    |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (5 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 1 item proposed (reveal menu-placed blocks) |
  | Approved Mockups     | 0 generated, 0 approved                     |
  | Decisions made       | 11 added to plan (auto-decided)             |
  | Decisions deferred   | 1 (F4)                                      |
  | Overall design score | 6/10 → 8/10                                 |
  +====================================================================+
```

**Unresolved decisions (for the gate):**
- F6: keep the current layout order (taste).
- F9: open rows before done rows on Plan (taste, adopted).

### Implementation tasks (design)

- [ ] **T1 (P1, human: ~30min / CC: ~3min)**: PlanDayView:
  `EmptyPlanMessage`'s hint becomes "Drag a backlog task here to give it a
  time".
  - Surfaced by: Pass 1 F1 (D14).
  - Files: `Views/PlanDayView.swift`.
  - Verify: the "Empty" and "Today, empty" previews.
- [ ] **T2 (P1, human: ~2h / CC: ~15min)**: AnytimeStrip: landing scroll
  and a 1 s tint, honouring Reduce Motion.
  - Surfaced by: Pass 2 F3 (D13).
  - Files: `Views/AnytimeStrip.swift`, `Views/PlanStyle.swift`.
  - Verify: the overflow preview and the manual check.
- [ ] **T3 (P1, human: ~1h / CC: ~10min)**: DayTimeline: the held ghost
  fades over Anytime, and `onHover` carries the ghost.
  - Surfaced by: Pass 3 F2 (D12, E9).
  - Files: `Views/DayTimeline.swift`, `Views/AnytimeStrip.swift`.
  - Verify: the PR 2 lift check.
- [ ] **T4 (P1, human: ~1h / CC: ~10min)**: EdgeAutoScroll: `isPastTop`
  hysteresis (`wasOver`, 8 pt).
  - Surfaced by: Pass 3 F7 (E10).
  - Files: `Support/EdgeAutoScroll.swift`,
    `DailyPlannerTests/EdgeAutoScrollTests.swift`.
  - Verify: the hysteresis tests.
- [ ] **T5 (P2, human: ~30min / CC: ~3min)**: PlanDayView: the capacity
  bar's VoiceOver sort priority.
  - Surfaced by: Pass 1 F5 (E18).
  - Files: `Views/PlanDayView.swift`.
  - Verify: the VoiceOver order check.
- [ ] **T6 (P2, human: ~1h / CC: ~10min)**: AnytimeStrip: "None" with an
  empty backlog, open rows before done ones on Plan, and the one-line hint
  that scales down.
  - Surfaced by: Pass 2 F11, Pass 1 F9, Pass 4 F13.
  - Files: `Views/AnytimeStrip.swift`.
  - Verify: the previews.
- [ ] **T7 (P2, human: ~30min / CC: ~3min)**: Mac menu: "Move to Timeline"
  shown disabled when it can't fit.
  - Surfaced by: Pass 2 F10 (E11).
  - Files: `Views/AnytimeStrip.swift`.
  - Verify: the PR 2 late-day check.

<!-- autoplan-accepted:design -->
- D14 (resolves R11): on an empty Plan day the strip's hint stays "Drag a task here to do it anytime" and `EmptyPlanMessage`'s hint becomes "Drag a backlog task here to give it a time."; the centred title stays the strongest text. Replaces the CEO block's R11 line ("PR 1 leaves both until it decides"). Verify: the "Empty" and "Today, empty" previews.
- D12 (replaces the CEO block's "a lifted timeline block only tints and outlines"): a lifted block over Anytime fades its held ghost and keeps the original at `TimelineStyle.originOpacity`; the strip's block column tints and outlines; on an empty strip a `TodoGhost` row shows the block's title and length and is the outline itself (no nested dashed box). `AnytimeTarget.onHover` carries a `TimelineDrop.Ghost?` (nil on leaving) and `AnytimeStrip.isTargeted` is a `TimelineDrop.Ghost?`; every lift exit calls `onHover(nil)`, replacing the CEO block's `onHover(false)`. Verify: the PR 2 lift checks.
- D13: after a saved strip drop, "Add to … (Anytime)" or "Move to Anytime", the strip scrolls to the new row and tints it with `PlanStyle.ghostFill` for about a second, fading out; with Reduce Motion the scroll jumps and the tint appears and disappears without a fade. Verify: the overflow preview and the PR 1/PR 2 landing checks.
- E10 hysteresis (replaces the CEO block's `isPastTop(x:y:offset:width:margin:)` signature): `isPastTop(x:y:offset:width:margin:wasOver:)` enters past `-margin` and, once over, stays over until the pointer is 8 pt inside the timeline or leaves the width; entering gives iOS a `.selection` tap, not the bound's rigid tap. Verify: `EdgeAutoScrollTests` hysteresis cases and the edge-resting check.
- E18: VoiceOver reads Plan as all-day row, capacity bar, Anytime strip, grid; `PlanDayView` gives the capacity bar sort priority 24×60+2.5 at its call site. Verify: the PR 1 VoiceOver order check.
- D2 and E8 empty-row details: one line in `PlanStyle.emptyHintFont`, `.tertiary`, at a row title's inset; scales to 85% before truncating; "None" (and no VoiceOver hint) when the backlog is empty. Verify: the previews.
- E11: when an anytime block can't fit, the Mac context menu shows "Move to Timeline" disabled; VoiceOver omits it. Verify: the PR 2 late-day check.
- E8 (PR 2): a dragged strip row isn't dimmed, and its preview is the `AnytimeRow` itself at `PlanStyle.dragPreviewWidth`. Verify: the PR 2 drag check.
- D3: on iPhone and iPad, a sighted user reaches anytime from the Today tab through Plan Today while the Today strip is hidden; documented, no new UI. Verify: the D3 text and SPEC.
- (Taste, provisional until the final gate) D10 on Plan: open rows before done rows, each group in backlog order; the Today tab keeps pure backlog order. Verify: the PR 1 order check.
- A TODO is added with PR 1: reveal a block placed by a menu action when it lands outside the visible timeline (Mac). Verify: the TODOS diff.
<!-- /autoplan-accepted:design -->

<!-- AUTONOMOUS DECISION LOG -->
## Decision Audit Trail

| # | Phase | Decision | Classification | Principle | Rationale | Rejected |
|---|-------|----------|----------------|-----------|-----------|----------|
| 1 | Intake | Skip /office-hours | Mechanical | P6 | The plan already holds the problem and the user's D1–D5; CEO challenges premises anyway (hook auto-decided) | Run /office-hours |
| 2 | CEO | Mode: SELECTIVE EXPANSION | Mechanical | Override | /autoplan sets the mode; the split keeps each PR reviewable | SCOPE REDUCTION (file count) |
| 3 | CEO | CP1: announce each new action's result | Mechanical | P1, P2 | In blast radius, S effort, matches existing announcements | Silent actions |
| 4 | CEO | CP2: VoiceOver hint on the empty strip | Mechanical | P1 | The empty row's only instruction is a drag | Drag-only hint |
| 5 | CEO | CP3: defer iOS context menu on strip rows | Taste | P3, P5 | Inconsistent with timeline blocks; competes with S1; follow-up todo already planned | Add it in PR 1 |
| 6 | CEO | CP4: skip landing highlight | Taste | P3 | Visual polish is the design phase's call | Add it now |
| 7 | CEO | CP5: skip anytime share in capacity bar | Mechanical | P3 | Not requested; calendar session owns the bar | Add it |
| 8 | CEO | CP6: state the split's queue cost | Mechanical | P1 | pr-count reality row | Leave unstated |
| 9 | CEO | CP7: reject Backlog tab action | Mechanical | P4 | User declined it in D1 | Add it |
| 10 | CEO | CP8: skip ⌥ shortcut to anytime | Mechanical | P4 | Existing TODO covers keyboard moves | Add it |
| 11 | CEO | P11: correct R11 reachability wording | Mechanical | P5 | Factual; creation and removal ship together | Keep the old wording |
| 12 | CEO | SR-C1: on today only blocks that haven't started go anytime (D8) | Taste | P1, P5 | Keeps plan-today D9 (a miss always reaches review); mirrors `isRemovableFromPlan` | Allow missed blocks (loophole); record the original start (schema change) |
| 13 | CEO | Spec review launch 1: apply the 23 mechanical fixes | Mechanical | P1, P5 | Consistency, completeness and feasibility gaps inside accepted scope | Leave them for implementation |
| 14 | CEO | R10: accept "placed on now's grid line starts at once" and file a todo | Taste | P3, P6 | Pre-exists for backlog drops; a fix changes plan-today D7 or D9, which are the user's | Use the first line strictly after now for every placement |
| 15 | CEO | Spec review launch 2: apply the remaining fixes | Mechanical | P1, P5 | Gaps inside accepted scope (per-lift scroll, eligibility input, drop handler, origin, haptics) | Leave them for implementation |
| 16 | CEO | Spec review launch 3: apply all 21 fixes, widen R10, add E17 (`Support/PlanDrop.swift`) | Mechanical | P1, P5 | Testable routing, day guard, Mac eligibility storage, announcement timing; R10's late-day case is the same family | Leave routing in views (untested) |
| 17 | CEO | 0H: approve the working plan and CEO summary (spec not re-verified after launch 3) | Mechanical | P6 | Three-launch cap reached; 21 of 21 fixes verified against the text | Revise further before 0I |
| 18 | CEO | iOS long-press menu with Remove on Plan's strip rows in PR 1 (reverses CP3) | Mechanical | P1 | Both voices: E1's "never apart" fails on iOS without it; no lift conflict on strip rows | Keep it deferred |
| 19 | CEO | D8 back to its first rule (any open timed block can go anytime) | Taste | P5 | Both voices: the restriction protects nothing (`Block.move` already allows move-then-remove) | Keep the today restriction |
| 20 | CEO | Anytime → timed never lands before now; refused instead | Taste | P1 | Codex: avoids a missed-at-once block and a shrunken "planned" | Keep plan-today D7's midnight exception for anytime blocks |
| 21 | CEO | Gate PR 2's drags on use (action-based first) | User Challenge | — | Both voices recommend it; changes the user's item 3 and D3 | — (at the final gate) |
| 22 | CEO | Defer anytime length editing / reordering and a quick-entry Today toggle to TODOS | Mechanical | P3 | Single-voice expansions outside this slice | Add now |
| 23 | CEO | Route the all-day band alternative to the design phase | Taste | P3 | Native voice only; D2 is the user's call | Change D2 now |
| 24 | Design | Focus areas: all 7 passes | Mechanical | P1 | Override: all dimensions | Narrow focus |
| 25 | Design | Skip Step 0.5 mockups in /autoplan | Mechanical | P6 | The design checklist puts the dual voices in Step 0.5's place; mockups would need a mid-pipeline board choice | Generate mockups |
| 26 | Design | F1: each empty target says what a drop means (D14) | Mechanical | P5 | Structural: two competing instructions | Leave both hints |
| 27 | Design | F2: fade the held ghost over Anytime; strip shows the block (D12) | Mechanical | P5 | Structural: the screen contradicted the release | Dimmed ghost at the top |
| 28 | Design | F3: scroll to and tint the landed row (D13) | Mechanical | P1 | Missing success state | No feedback |
| 29 | Design | F5: VoiceOver order with the capacity bar (E18) | Mechanical | P5 | Structural: reading order broke | Leave it |
| 30 | Design | F6: keep the current layout order | Taste | P3 | Avoids the calendar session's hunks; modest gain | Capacity on top, one untimed band |
| 31 | Design | F7: hysteresis and a selection tap (E9, E10) | Mechanical | P5 | Flicker and a haptic with the wrong meaning | Single threshold, rigid tap |
| 32 | Design | F8: document the sighted touch path on Today (D3) | Mechanical | P5 | Accuracy | Leave the claim |
| 33 | Design | F9: open rows before done rows on Plan (D10) | Taste | P1 | Actionable rows stay in view | Pure backlog order |
| 34 | Design | F10: show "Move to Timeline" disabled on the Mac (E11) | Mechanical | P5 | macOS convention | Hide it |
| 35 | Design | F11: "None" with an empty backlog | Mechanical | P5 | Missing empty state | "Drag a task here" with nothing to drag |
| 36 | Design | F12: strip-row drag source and preview (E8) | Mechanical | P5 | Missing spec | Leave to the implementer |
| 37 | Design | F13: name the hint font, inset, outline extent; scale before truncating | Mechanical | P5 | Specificity | Leave vague |
| 38 | Design | F14: resolve D2 vs E8 on VoiceOver | Mechanical | P5 | Contradiction | Leave both |
| 39 | Design | F4: defer revealing menu-placed blocks to a TODO | Mechanical | P3 | Pre-existing gap in the timed Add too | Build it now |

<!-- autoplan-accepted:ceo -->
- PR 1 ships creating anytime blocks and removing them together, never one without the other. E1 states the split's queue cost (one extra pregate build and review) and which TODOS and SPEC lines each PR changes. Verify: PR 1's diff contains both the strip drop / Add to … (Anytime) path and Remove on the strip.
- The non-drag actions announce their result through `AccessibilityNotification.Announcement` at high priority (E15): the timed "Add to Today/Tomorrow" "<title> added to Today" and Add to … (Anytime) "<title> added to Today, anytime" (or Tomorrow), fired once the block exists, and through the estimate prompt from the sheet's `onDismiss` (the pending drop's `origin` is `.action`, E12); strip Remove "<title> removed"; Move to Anytime "<title> moved to anytime"; Move to Timeline "Moved to <start> to <end>" from the start `schedule` returns. Drops stay silent. No announcement when the edit returns false. Verify: the manual VoiceOver checks in PR 1 and PR 2, on iOS and the Mac.
- The empty strip on Plan reads to VoiceOver as "Anytime, none" with the hint "Use a backlog task's Add to Today (Anytime) action" (Tomorrow on tomorrow). Verify: the PR 1 manual VoiceOver check.
- (Taste, provisional until the final gate) D8: any open timed block can go anytime, missed or under way included, by a move lift or "Move to Anytime"; `Block.makeAnytime()` requires `isReschedulable`. Verify: the `makeAnytime` tests and the PR 2 missed-block check.
- The strip's height never changes with hover or pending state (D12): tint and dashed outline always; the ghost row only replaces the empty hint; a lifted timeline block only tints and outlines. Verify: the PR 1 hover checks and previews.
- The drag state carries its source (`TimelineDrop.Ghost.kind`, E6): the strip accepts only `.task` and refuses its own rows; Plan's timeline accepts both; Today's timeline accepts only `.anytimeBlock`. Verify: the PR 2 manual check for a row dropped on its own strip.
- "Move to Anytime" reaches `BlockContent` through `DayTimeline.anytimeMove`, passed on both tabs whether or not the strip shows, and is offered where `allows` is true (E14). Verify: the PR 2 Today-tab check with a hidden strip.
- Timed → anytime by lift (E9, E10): `DayTimeline` takes `anytimeMove: AnytimeMove?` (`allows`, `perform`) and `anytimeTarget: AnytimeTarget?` (`onHover`); whether a lift may go anytime (both set, a move, `allows`) is decided at `.began`, and only such a lift gets `stopsPastTop`, so every other lift keeps full-speed scroll past the top; `onHover` fires on change only, and every lift exit calls `onHover(false)` (release, cancel, `release(unlessAmong:)`, the Mac's `isMacDragging` reset, `onDisappear`); the Mac's `onEnded` decides past-the-top with `EdgeAutoScroll.isPastTop(x:y:offset:width:margin:)` from `contentY(value.location.y)`, `value.location.x` and the scroll offset, whichever order the reset and `onEnded` run in, and calls `perform`, not `commit`; a saved release bumps `drops`. Verify: `EdgeAutoScrollTests` (`isPastTop` with non-zero offsets, `stopsPastTop`), spike S2's release-order log, and the PR 2 Mac, cancel and resize-scroll checks.
- Spec-review corrections carried into the plan: the doc comments of `isRemovableFromPlan`, `removeFromPlan` and `BlockRemoval.allows` change with E3; `PlanDragItemTests`' two `todoID` reads compare `source` (E5); `earliest` is a grid line (E11); the new `BlockDragTests` only check pass-through; PR 1's manual list checks hover between the strip and the timeline; the S1 fallback handle goes on both tabs; R6 and R8 reflect D3 and D8. Verify: the Steps, Tests and Manual verification sections as written.
- The strip's drop (E8): `AnytimeDrop` holds `hover`, `pending` and `perform(PlanDragItem, Date)` with the day captured in `performDrop`; `PlanDayView`'s handler clears `dragged`, ignores a drop for a day no longer shown or a todo no longer in the backlog, restores the drawer, and in PR 2 ignores a `.block`. Verify: the PR 1 creating checks; a drop decoded after midnight is a code-review check.
- The strip's ghost row shows a length only once known (D12); `TodoGhost` becomes internal with an optional length label that the timeline leaves nil. Verify: the PR 1 pending check.
- Saved drops give the iOS light tap (E16): a strip drop through `planned`, a release over Anytime through `drops`, an anytime → timed drop on the Today tab through a `TodayView` counter. Verify: the PR 1 and PR 2 haptic checks on iPhone.
- R10's edge (a placed block can start at once on now's grid line, and a backlog task kept before midnight late in the day) is accepted for this plan and filed as a TODO with PR 1. Verify: the TODOS diff.
- Drop routing (E6, E7, E17): `Support/PlanDrop.swift` holds `PlanDragKind` and `PlanDrop.route`, which ignores a drop for a day other than the one shown, a kind the target doesn't accept (`TimelineDrop.accepts`, `AnytimeDrop.accepts`), and an id that names no backlog todo or open anytime block of the shown day; both tabs route through it. Verify: `PlanDropTests` (PR 1 `.task`, PR 2 `.anytimeBlock`).
- Lift eligibility (E9): stored in `DragTracker` so the Mac's rebuild branch still has it; `allows` re-checked on entering the over-Anytime state; a refused release fades back with no write and no tap; `isPastTop(x:y:offset:width:margin:)` gets content coordinates (`contentY`) at all four call sites and ignores a pointer outside the timeline's width. Verify: `EdgeAutoScrollTests` and the PR 2 first-slot and backlog-pane checks.
- Prompt-path announcement (E15): `place` sets `pendingAnnouncement` for a successful `.action` plan, and the sheet's `onDismiss` posts and clears it; Cancel and the midnight discard announce nothing; every E15 announcement posts at high priority. Verify: the PR 1 VoiceOver checks, direct and through the prompt.
- No made-up length (D12, E6, E12): `Ghost.isEstimated` and an optional `PendingDrop.minutes` let the strip show no length for an unestimated task; `TodoGhost` keeps its fixed size, with the strip passing its measured row width. Verify: the PR 1 pending check.
- R11 (two drag hints on an empty Plan day) is owned by the design phase; PR 1 leaves both until it decides. Verify: the "Empty" and "Today, empty" previews.
- iOS Remove on Plan's strip rows (E1, E8): a long-press context menu on open strip rows on iPhone and iPad holds Remove from Today/Tomorrow in PR 1, so creation never ships without a sighted way back; PR 2 adds "Move to Timeline" to that menu on both tabs, and S1 checks the menu coexists with `.onDrag`. Verify: the PR 1 iPhone/iPad menu check and S1.
- (Taste, provisional until the final gate) Anytime → timed on today never lands before now (D4, E11): `placedStartIfFits` and `appendedStartIfFits` return nil when the placed start would fall before `earliest`, the drop is refused with no ghost and "Move to Timeline" isn't offered; backlog tasks keep plan-today D7's midnight exception. Verify: the `BlockDragTests` fits cases and the PR 2 23:30 check.
- Three TODOs are added with PR 1 beyond those listed before: the review-history hole (misses leave Review through move or anytime and then Remove), anytime length editing and strip reordering, and a quick-entry "Today" toggle. Verify: the TODOS diff.
<!-- /autoplan-accepted:ceo -->
