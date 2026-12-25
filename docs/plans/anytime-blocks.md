<!-- /autoplan restore point: "/Users/luca/Projects/daily-planner/.claude/worktrees/calendar-settings-01f003/.gstack/tmp/autoplan/claude-anytime-blocks-999d3e-autoplan-restore-20261113-204925.md" -->
## Implementation plan
# Plan: Anytime blocks

Branch: `claude/anytime-blocks-999d3e` · Base: `main` @ 9d97e15

**Status (2026-12-23): the rest of E9 and E10 built** on
`claude/anytime-strip-212-213-214`, which PR 3 had left out:
- Hysteresis and the auto-scroll pause (#214). The rule is
  `LiftToAnytime.isOverStrip` rather than `EdgeAutoScroll.isPastTop`, with
  `EdgeAutoScroll.leaveInset` and `isPaused` as planned. `LiftPointer` holds
  the state (`isOverStrip`) rather than the tracker's `overAnytime`, so the
  Mac's rebuild reads what was drawn. Entering takes
  `TimelineStyle.anytimeDropReach` (16 pt) above the edge, and up to there the
  grid still scrolls, so there's no `stopsPastTop`. A release never enters the
  strip: it drops there only while the strip is lit.
- Leaving sideways (#213): `DragPhase` carries the whole point, and the
  tracker keeps the timeline's width, as planned.
- The `.selection` tap on entering (#212). Which change gives which tap moved
  out of the view into `LiftFeedback`. While the strip is lit, step ticks and
  the bound's rigid tap are off, so only entering taps.

**Status (2026-12-14): PR 3's drags built** on
`claude/anytime-drags-and-expand`, asked for after daily use: strip rows
drag onto the grid, and a lifted block drops onto the strip. One change from
D3: on the Timeline tab the strip appears, empty, once a lifted block starts
moving, so timed → anytime works on a day with no anytime blocks too. It
takes the block only after the finger moves up onto it (`LiftToAnytime`). The same branch
adds an expand chevron to the strip (every row, up to 3/5 of the page).

**Status (2026-11-15): PR 1 and PR 2 built.** PR 1 (Plan's strip, Remove,
creating anytime blocks) is LucaAlv/daily-planner#43 on
`claude/anytime-blocks-999d3e`; PR 2 (Move to Anytime and Move to Timeline)
stacks on it as `claude/anytime-blocks-move-999d3e`. PR 3 (the drags) stays
deferred.

**Status (2026-11-14): approved, not built.** The user answered D1–D5 on
2026-11-13 and accepted every recommendation. D6–D12 follow from earlier plans
and weren't asked. At the /autoplan final gate on 2026-11-14 the user took every
recommendation. The user challenge is accepted: PR 2 ships the Move actions,
and the strip ↔ timeline drags wait as PR 3 until daily use shows they're
wanted. The taste decisions stay as planned: D8 back to its first rule,
anytime → timed refused when it would start before now, R10 accepted, E19 (a
DEBUG time-of-day launch argument), PR 1 keeping the drag vocabulary
(`PlanDragKind`, `Ghost.kind`) and anytime → timed keeping the first line at
or after now. The eng review then ran again on this version, and the gate's
second revision (2026-11-14, `rec`) kept its touch path for Move to Anytime
(E23) and approved the plan as written.

The plan ends with the review's accepted requirements, after Docs: they're
part of the plan, not TODO lines. They come in phase blocks (CEO, then
design, then DX, then eng). Where a later block's entry says it replaces an
earlier one, the later one wins; the earlier blocks are kept as they were
reviewed. The eng block's PR-split entry wins over any earlier block that
puts drag, lift, spike, payload or `.anytimeBlock` work in PR 2 or calls a
decision provisional.

**Start here (PR 1):** read D1–D5, D12–D14, E2, E3, E6–E8, E12, E13, E15–E17,
E19, E21, E22 and E24, then Steps 1–5. Step 1's focused test run is the first green.

**Spike results (PR 3):** to fill in before PR 3's code, one row per S-item:
S-id, platform, pass or fail, and evidence (for S2, the logged order of the
Mac's release events). A failed S-item names the fallback taken and the user's
answer.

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
- **Strip ↔ timeline drags (PR 3, deferred).** The final gate accepted uc1:
  PR 2 ships Move to Anytime and Move to Timeline, and the drags (strip rows
  as drag sources, the timeline taking their drops, a lifted block going
  anytime past the top edge) wait until daily use shows they're wanted. Their
  spec stays in this plan, marked PR 3.
- **An empty strip on the Today tab.** Today still hides it (D3). While it's
  hidden, a timed block on Today becomes anytime through "Move to Anytime":
  the Mac menu, VoiceOver, or on iPhone and iPad the task detail (E23).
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
    platforms, and Mac context menu items. On iPhone and iPad a timeline
    block has no menu, since its long press is the lift, so "Move to
    Anytime" is a button in the task detail the block opens on the Today tab
    (E23). A strip row's long-press menu holds "Move to Timeline" (E8).

  Rejected: Today always showing the strip (a row of grid lost for good), and
  dragging on Plan only. *(The final gate accepted uc1 on 2026-11-14: the
  drags are PR 3, deferred until daily use shows they're wanted; PR 2 ships
  the non-drag paths on both tabs.)*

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
  without any work done. Taste decision, kept at the gate on 2026-11-14.)*
  The drop ships with PR 3 (uc1), "Move to Timeline" with PR 2.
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
  plan-today D9 is filed as a todo. Taste decision, kept at the gate on 2026-11-14.)*
- **D9: A drop on today's strip is always allowed,** even at 23:50. An anytime
  block has no time to check against now.
- **D10: The strip keeps backlog order** (`Block.anytime(on:from:)`). A block
  dropped on the strip takes its place in that order, not the drop point. On
  Plan, open rows come first and done rows after them, each group in backlog
  order, from `Block.anytime(on:from:openFirst: true)` in Models, so a hostless
  test pins it. Plan can't act on done rows, and since Plan never ticks, nothing jumps.
  The Today tab keeps pure backlog order, so a tick doesn't move a row. *(The
  open-first order is from the design review; taste decision, kept at the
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
  - **A lifted block over Anytime (PR 3):** its held ghost fades out, and its
    original stays at `TimelineStyle.originOpacity`, so nothing on the
    timeline suggests it will land there (E9).
  - **While an anytime drop waits on its estimate prompt:** the tint stays,
    and on an empty strip the ghost row stays too, as the timeline's pending
    ghost does.

  *(The design review added the lifted block's ghost row and fade-out, and
  the outline rules.)*
- **D13: A block that lands on the strip is shown landing.** After a saved
  strip drop, an "Add to … (Anytime)" or a "Move to Anytime", the strip
  scrolls to the new row (`.scrollPosition(id:)` on the strip's one
  `ScrollView`, E8). The row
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

- **E1: Two PRs now, a third deferred.** PR 1 covers items 1 and 2: Plan's
  strip, Remove, creation by drop and by "Add to … (Anytime)". It's low risk
  and fixes the stuck block from plan-tomorrow R11 on its own. PR 2 gives item
  3 its non-drag path: Move to Anytime and Move to Timeline on both tabs, with
  the model (E4) and placement (E11). PR 3, deferred by the gate's uc1 until
  daily use shows drags are wanted, covers the drags: the payload's block
  source, strip rows as drag sources, and timed → anytime through the lift.
  Its risk is in gestures, and a throwaway spike (S1–S4) goes first.
  - Today nothing outside previews creates an anytime block (no
    `startMinute: nil` in `DailyPlanner/` outside `#Preview` code), so R11's
    stuck block is only reachable through data from the removed debug seed.
    Creation and removal therefore ship together in PR 1, never apart, on
    every platform: on iOS a strip row's long-press menu holds Remove (E8).
  - Queue cost of the split: one extra pregate macOS test build (up to 15
    minutes, plan-tomorrow R8, re-measure) and one extra review per PR; PR 3
    isn't scheduled. User-facing references split cleanly: PR 1 ticks TODOS
    items 1 and 2 and adds the Step 2 SPEC sentence, PR 2 adds the § 2 Move
    sentence and leaves item 3 open, and PR 3 ticks item 3.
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
  `allows`'s (`:77-79`), since the strip passes one too. The anytime branch
  comes after the check that now is on today (`TimelineGeometry.minuteIfToday`
  isn't nil): with `clock.today` stale after midnight, yesterday's anytime
  block stays unremovable, so it still reaches review. (PR 1)
- **E4: `Block.makeAnytime() -> Bool` and `Block.makeTimed(atStartMinute:) -> Bool`**
  go in `Models/Block.swift`, next to `move` and `resize`. The pair is named
  for what it does to the block; "schedule" already names `PlanDayView`'s
  private plan-or-prompt function.
  - `makeAnytime` requires `isReschedulable` (open and timed; D8) and clears
    `startMinute`.
  - `makeTimed` requires an open anytime block and a start that fits
    `0...1440` with its length (`BlockLength.end`). It doesn't check now: the
    caller places the block (D4, E11), as with `Todo.plan`.
  - Both return false and change nothing otherwise.

  No schema change. (PR 2)
- **E5: `PlanDragItem` carries a task or an anytime block.** It stores
  `source: Source`, with `enum Source { case task(UUID), anytimeBlock(UUID) }`
  and `var kind: PlanDragKind`, under
  the same private type, so `project.yml` doesn't change. The bytes are the bare
  UUID for a task (as now) and `block:<UUID>` for an anytime block.
  `init(todoID:)` stays and builds `.task`. `PlanDragItemTests` changes in two places, which compare
  `item.todoID` (`PlanDragItemTests.swift:9`, `:22`): they compare `source`
  instead. The doc comments on `UTType.planDragItem` and `PlanDragItem`
  (`PlanDragItem.swift:6`, `:12`), which describe a backlog row's todo id,
  name both sources. (PR 3)
- **E6: The drag state knows its source.** `TimelineDrop.Ghost` gains
  `kind: PlanDragKind` (`.task` for a backlog row, `.anytimeBlock` for a strip
  row), which the drag start sets, the same case names as `PlanDragItem.Source`
  (E5). `PlanDragKind` lives in `Support/PlanDrop.swift`
  (E17). Each target declares what it takes: `TimelineDrop.accepts:
  Set<PlanDragKind>` and `AnytimeDrop.accepts`, and its delegate proposes
  `.forbidden` for any other kind. The strip takes only `.task`, so a strip row
  dropped back on its own strip is refused. Plan's timeline takes both. Today's
  timeline takes only `.anytimeBlock`, since the Today tab has no backlog.
  `Ghost.minutes` becomes `Int?`, nil for an unestimated backlog task, with a
  computed `drawingMinutes` that falls back to
  `PlanStyle.unknownEstimateGhostMinutes` for the timeline. The strip shows no
  length while it's nil (D12), and nothing has to tell a guessed 30 from a real
  one. (PR 1 adds `kind` with `.task` only and the optional `minutes`, PR 3
  adds `.anytimeBlock`)
- **E7: `TimelineDrop.perform` takes a `Landing`,** not a todo UUID:
  `struct Landing { item: PlanDragItem?; minute: Double?; day: Date }`, with the
  minute (nil on the strip, which has none) and the day captured in
  `performDrop`. `Landing` lives in
  `Support/PlanDrop.swift` (E17), `nonisolated` and `Sendable` like
  `PlanDragItem`: it's built in `loadTransferable`'s completion, and the
  project defaults to MainActor isolation. A nil `item` means the payload
  didn't decode: the delegate logs that at `.error` (the error's domain and
  code, public; foreign bytes are bad input, not an app bug), and the handler
  runs the same clean-up as an ignored drop (clear `dragged`, restore the
  drawer). `performDrop` has already returned by then, so without this the
  drawer would stay down. `PlanDayView` dispatches a todo to
  `Todo.plan`, as now, and a block to `Block.makeTimed`. The block is resolved by
  id among the day's open anytime blocks, and a stale id is ignored. The Today
  tab passes a `TimelineDrop` with `earliestStart` at the first grid line at or
  after now (D4), and its `perform` ignores todos. On both tabs a drop whose
  captured day isn't the day shown (`clock.today` on the Today tab) is
  ignored, and the block id is resolved only among the shown day's open
  anytime blocks, so a decode after midnight can't move yesterday's block.
  The routing itself is `PlanDrop.route` (E17). (PR 1 for `Landing`, the
  timeline's `perform` and the decode-failure clean-up, which today leaves the
  drawer down, `DayTimeline.swift:902`; PR 3 for blocks and the Today tab).
  `loadTransferable`'s completion sees only the error, so `PlanDragItem`'s
  importing closure throws a typed error saying whether the bytes had the
  `block:` prefix and how long they were, never their content. Both
  delegates decode through one helper, `PlanDrop.load` (E17), so the capture,
  decode and clean-up can't drift apart.
- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `liftedGhost: TimelineDrop.Ghost?`
  and one `AnytimeStrip.Actions` value** of optional inputs (closures,
  `BlockRemoval` and `AnytimeDrop`), so call sites name only what they use:
  - `toggle` and `open`. Nil draws no checkbox and no tap (D11). Today passes
    both, as now.
  - `removal: BlockRemoval?`, as on the timeline: a VoiceOver action, and a
    context menu item on open rows on every platform. On iOS that's a
    long-press menu, which timeline blocks can't have (their long press lifts
    them) but Plan's strip rows can, since nothing else claims it. In PR 2 the
    menu also holds "Move to Timeline", on both tabs (the Today tab's menu holds
    only that). In PR 3, S1 checks that it coexists with the rows' `.onDrag`:
    UIKit hands a long press that starts moving from the menu to the drag.
  - `drop: AnytimeDrop?` takes backlog drags. `AnytimeDrop` holds
    `hover: TimelineDrop.Ghost?`, `pending: TimelineDrop.Ghost?` (D12, E12),
    `accepts: Set<PlanDragKind>` (`[.task]`, E6), `day: Date` (the day shown)
    and `perform: @MainActor (Landing) -> Void` (E7). The day is
    captured in `performDrop` before the payload decodes, as
    `TimelineDropDelegate.performDrop` does. Its delegate,
    `AnytimeDropDelegate`, lives in `AnytimeStrip.swift` and keeps its own
    targeted state for the tint. `validateDrop` needs a hover whose kind is in
    `accepts` and the private type, and the proposal is `.copy`, never `.move`
    (plan-tomorrow R13). A decode failure logs and cleans up as E7 says.
  - `PlanDayView`'s handler mirrors `handleDrop` (`PlanDayView.swift:268-275`):
    it clears `dragged`, ignores a drop whose day is no longer the one shown (a
    decode after midnight, D9) or whose todo has left the backlog, restores the
    drawer, and otherwise schedules the todo with `.anytime` (E12). In PR 1,
    `PlanDragItem` is still a todo id. With E5's `source` in PR 3, the handler
    ignores an `.anytimeBlock` payload, even under a stale `.task` hover.
  - In PR 2: `moveToTimeline: MoveToTimeline?` adds "Move to Timeline". It
    holds `start: (Block) -> Int?`, side-effect free, which says where the
    block would land (nil when it can't, E11 and E22), and
    `perform: (Block) -> (start: Int, result: EditResult)?`, which computes
    the start again, moves the block and returns where it landed and whether
    it saved, so the row can announce it (E15). Nil from `perform` means
    refused and announces "Doesn't fit before midnight". The strip reads
    `start` to omit the VoiceOver action or disable the Mac item. On today it
    sits inside the minute `TimelineView`, on Plan and on the Today tab
    (which draws it outside, `TodayView.swift:44-55`), so that state follows
    the clock.
  - In PR 3: `dragStart: ((Block) -> Void)?` makes open rows drag sources.
    The source row isn't dimmed during a drag: a cancelled system drag isn't
    reported, so a dim could stick. The drag preview is the `AnytimeRow`
    itself (its fill, no checkbox) at `PlanStyle.dragPreviewWidth`, like a
    backlog row's.

  `emptyHint` draws the empty row (D2). VoiceOver reads it as "Anytime, none",
  with the hint "Use a backlog task's Add to Today (Anytime) action" (or
  Tomorrow), since VoiceOver users don't drag. With an empty backlog the row
  reads "None", and VoiceOver hears "Anytime, none" with no hint (D2).
  `liftedGhost: TimelineDrop.Ghost?` (PR 3) carries the lifted timeline
  block's title and length, for the tint and, on an empty strip, its ghost row
  (D12). `TodoGhost`, now `private` in
  `DayTimeline.swift:1041-1066`, becomes internal and gains `minutes: Int?`, a
  trailing length label that the timeline leaves nil, so the strip draws the
  same ghost (PR 1). `TodoGhost` keeps its fixed `size`: the strip measures its
  row's width with `onGeometryChange` and passes that width with its row
  height.

  The rows always sit in one `ScrollView` (`.scrollBounceBehavior(.basedOnSize)`),
  not a `VStack` that becomes a `ScrollView` at the overflow threshold
  (`AnytimeStrip.swift:65-69`), so a fourth row doesn't swap the container
  and reset row identity. Up to the cap its height is n·h + (n − 1)·gap for n
  rows, as the `VStack` measures today; the overflow formula applies only
  past the cap. Rows are identified by `Block.id` (a UUID), never
  `persistentModelID`, which changes on the first save. The landing (D13)
  uses `.scrollPosition(id:)` with `.scrollTargetLayout()` on the rows'
  stack. `landingID` belongs to the parent (`PlanDayView`, and `TodayView` in
  PR 2) and comes in as `landing: UUID?`. `@Query` delivers a saved insert in
  a later pass (`PlanView.swift:138-139`), so the strip acts only once
  `blocks` contains that id (an `onChange` of that, not of `landing`) and
  starts the tint then. The tint timer and the hover state live in the
  strip, so neither re-renders `PlanDayView`.
- **E9: Timed → anytime extends the block's own lift (PR 3; PR 2 adds only
  `anytimeMove`'s `allows` and `perform`, for E14).** It isn't a system drag,
  since a second long press on timeline blocks would fight the lift. A lifted
  block's gesture keeps reporting after the pointer leaves the timeline: UIKit
  recognizers track a touch outside their view, and so does the Mac's
  `DragGesture`. S2 checks both.
  - One `DayTimeline` input, following `BlockRemoval`'s pattern, since the
    timeline has no `today` or `now` dates: `anytimeMove: AnytimeMove?`, with
    `allows: (Block) -> Bool`, `perform: (Block) -> EditResult` and
    `onStripHover: ((TimelineDrop.Ghost?) -> Void)?`. The view passes `allows` as
    `isReschedulable` and `perform` as `BlockEditing.makeAnytime`; both tabs
    pass it (E14). `onStripHover` passes the hovering block's title and length,
    and nil when it leaves. A nil `onStripHover` means no strip sits above the
    timeline (the Today tab with an empty strip), so only the action works.
  - A lift **may go anytime** when `onStripHover` is set, it's a **move** (not
    a resize) and `anytimeMove.allows(block)` (D8). That's decided once, in
    `TimelineContent.handle(_:for:)`'s `.began` case, and stored in
    `TimelineContent.DragTracker`, not in `BlockLift`: the tracker outlives the
    drag's end, which the Mac's rebuild branch needs, while the lift's
    `cancel()` clears it. The tracker also holds `overAnytime`, the hysteresis
    state `isPastTop` takes as `wasOver` (E10). The Mac's `isMacDragging` reset
    may call `onStripHover(nil)`, but it doesn't clear `overAnytime`, so
    `onEnded` still reads what was drawn. The next `.began` clears it. The
    eligibility and `overAnytime` are keyed to the lifted block's id, as
    `tracker.start` is, so a rebuild for another block doesn't read them. The
    tracker doesn't redraw the timeline, so the one function that sets
    `overAnytime` also sets a `@State` copy, which fades the ghost and hides
    the pill.
  - **Auto-scroll is per lift:** the `EdgeAutoScroll` built at `.began` gets
    `stopsPastTop` only for a lift that may go anytime. Every other lift (a
    resize, or any lift while no strip shows) keeps today's full-speed scroll
    past the top.
  - A lift that may go anytime is **over Anytime** while
    `EdgeAutoScroll.isPastTop(x:y:offset:width:margin:wasOver:)` holds (E10) and `allows`
    still holds, checked again on entering that state. `DragPhase.changed`
    and `.ended` carry the pointer's `CGPoint`, not just its y (iOS's
    `BlockHoldDrag` and the Mac's `macDrag` both have it), and
    `TimelineContent` keeps its width in the tracker (`onGeometryChange`).
    Every call site passes
    the pointer in content coordinates, `TimelineContent.contentY(_:)`, with
    `scrollOffset.y`, the timeline's
    width, so a pointer that leaves sideways (over the backlog pane on iPad or
    the Mac) doesn't count, and `tracker.overAnytime` as `wasOver`. Then the
    held ghost fades out and the original
    stays at `TimelineStyle.originOpacity` (D12). The drag pill hides, and iOS
    gives a `.selection` tap on entering; the rigid tap stays for bounds.
    Entering takes the pointer past `-margin`, and leaving takes it 8 pt back
    inside the timeline (E10), so a finger resting at the edge doesn't flicker.
    `onStripHover` fires only when that state changes, not on every sample.
  - Releasing there ends the lift with no timeline drop and calls
    `anytimeMove.perform`. Only `.saved` bumps `drops`, so iOS gives the light
    tap a saved move gives (E13). If `perform` returns `.unchanged` (the block
    was ticked or removed elsewhere meanwhile), the ghost fades back as on a
    cancel, nothing is written and there's no tap. Moving back below the edge returns to a normal
    move.
  - **The Mac's release.** `isMacDragging`'s reset cancels the lift, and
    `onEnded` rebuilds the drop from the translation when it finds the lift
    gone (`TimelineContent`'s `isMacDragging` change handler and
    `macDrag(for:)`'s `onEnded`). The two can run in either order. So `onEnded`
    decides "past the top" itself, from the eligibility and `overAnytime`
    stored in `DragTracker` and `isPastTop(x:y:offset:width:margin:wasOver:)`
    with `contentY(value.location.y)`, `value.location.x` and the current scroll
    offset, and calls `perform` instead of `commit` in both of its branches.
    Otherwise a release over the strip would move the block to the top of the
    visible range. S2 logs the order.
  - **Every way a lift ends calls `onStripHover(nil)`** if it was over
    Anytime: a release (over Anytime or not), a cancel, `release(unlessAmong:)`
    when the block leaves mid-drag (the `movableIDs` change handler), the Mac's
    `isMacDragging` reset and the timeline disappearing (`onDisappear`).
    Without that, the strip can stay lit. The call goes in two places: the
    existing `onChange(of: preview != nil)` handler, which all of them but
    `onDisappear` pass through, and `onDisappear`. The tracker's
    `overAnytime` itself survives for `onEnded`.
  - "Above the top edge" is the whole rule, so the views share no coordinate
    space. On both tabs the strip sits right above the timeline, where the
    finger goes. Anything higher counts too: the capacity bar, the all-day row,
    the navigation bar.
- **E10: `EdgeAutoScroll` gains `stopsPastTop` and `isPastTop`.**
  - `stopsPastTop: Bool` is an init parameter. When set, a pointer above the
    top edge scrolls at speed 0 instead of full speed. The 44 pt zone inside the
    edge still scrolls, at full speed at the edge itself.
  - `isPaused: Bool`, set while the lift is over Anytime, makes the velocity
    0 everywhere. Without it, the 8 pt band where the strip stays lit scrolls
    at about 500–600 pt/s [measured: `EdgeAutoScroll.swift:146`,
    600 × ((44 − y) / 44)²], so the grid races under a lit strip.
  - `static func isPastTop(x:y:offset:width:margin:wasOver:) -> Bool` takes a
    content point and the scroll offset, as `travel(from:to:offset:visibleHeight:)`
    does (`EdgeAutoScroll.swift:102`).
    - **Entering:** `wasOver` is false, and it's true when `y - offset <
      -margin` and `0...width` contains `x`.
    - **Staying:** `wasOver` is true, and it stays true until
      `y - offset > EdgeAutoScroll.leaveInset` (8 pt inside the timeline) or x
      leaves `0...width`. That hysteresis keeps a finger at the edge from
      flickering.
    - `margin` defaults to 0. R2's fallback sets it to
      `EdgeAutoScroll.anytimeFallbackMargin` (half a strip row), and
      between the edge and the margin nothing scrolls (`stopsPastTop`) and
      nothing lights. iOS's `.changed` and `.ended` and the
    Mac's two `onEnded` branches all call it, so the conversion lives in one
    tested place. (PR 3)
- **E11: Placement moves into `BlockDrag`** as `placedStart(atMinute:minutes:hours:earliest:)`
  and `appendedStart(after:minutes:hours:earliest:)`, which wrap
  `placementBounds` and the existing functions. `earliest` is a grid line, as
  `placementBounds` takes it: callers pass `BlockDrag.firstLine(atOrAfter:)`
  of now's minute on today, read when the block is placed (after any
  estimate prompt, as `PlanDayView.swift:303-307` does now), and nil on later
  days. That way `PlanDayView`,
  `TodayView` and the drop delegate place a block the same way. Today
  `PlanDayView.startMinute` does this privately. For anytime → timed they're
  called through `placedStartIfFits` and `appendedStartIfFits`, which return
  nil when the placed start would fall before `earliest` (D4), and
  `appendedStartIfFits` also when it would start before the end of the day's
  last block: `appendedStart` clamps back to fit (`BlockDrag.swift:73-77`,
  pinned by `noRoomLeftClampsToFit`), so after a block ending at 23:50 a 1 h
  block would land on top of it. With a Settings range that ends before
  midnight, the range's end stands in for midnight. In PR 3 the drop
  delegate proposes `.forbidden` with no ghost. `perform` computes it
  again, and a drop that no longer fits (the minute rolled over between hover
  and drop) is ignored with a debug log line saying so. VoiceOver omits the row's
  "Move to Timeline", as is its convention. The Mac's context menu shows it
  disabled rather than leaving it out, as macOS keeps unavailable commands
  visible, with `.help("Doesn't fit before midnight")` saying why. If macOS
  doesn't show help on a disabled menu item, the reason goes in the title.
  (PR 2; the drop delegate's use comes with PR 3)
- **E12: The pending drop knows its target and its origin.** `PlanDayView.PendingDrop.minute: Double?`
  becomes `placement: .at(Double) | .append | .anytime(fromAction: Bool)`, so
  only real combinations exist: a drop on the timeline (`.at`), "Add to …"
  (`.append`), and a strip drop or "Add to … (Anytime)". A prompt opened by an
  action announces and one opened by a drop doesn't (E15). Its `minutes`
  becomes `Int?`, nil until the
  prompt's `onChange` reports one: the timeline's waiting ghost draws
  `minutes ?? PlanStyle.unknownEstimateGhostMinutes` as now, and the strip
  shows no length while it's nil (D12). For `.anytime` the timeline's
  `pending` is nil and the strip draws the pending state (D12). The
  estimate prompt path is otherwise unchanged, including the rule that discards
  a pending drop once its day is in the past. (PR 1)
- **E13: `BlockEditing`** gains `makeAnytime(_:)` and
  `makeTimed(_:at:)`, which are animated, saved and logged like `move`. Its
  `plan` takes `startMinute: Int?`.
  - **Saved means saved.** `commit` and `remove` return
    `enum EditResult { case unchanged, saved, unsaved }`, not a Bool that's true
    even when the save failed. `EditResult` lives in `Support`, with
    `changed: Bool` (`!= .unchanged`), so hostless tests reach it. `move` and
    `resize` return `changed`, and `toggle` stays `Void`, so the timeline's
    existing behaviour doesn't change.
    The new edits and `plan` hand the result to their callers. Haptics and the
    plain announcements fire only on `.saved` (E15, E16). On `.unsaved` the
    change stays in memory, as now, for the next save to retry.
  - `plan` returns the created block's id, or nil when the plan failed, for
    the landing (D13): `Todo.plan` rolls back and rethrows, so a plan is never
    left unsaved. `BlockRemoval.perform` returns `EditResult` too, on the strip and
    the timeline, and `BlockContent`'s remove maps it, so Remove can say
    ", not saved yet" (E15).
  - **Log lines that diagnose.** A failed save logs the operation, the block's
    UUID, its day and the start or length, and `(error as NSError).domain` and
    `.code`, all `privacy: .public`. It logs no titles.
- **E14: "Move to Anytime" uses `DayTimeline.anytimeMove`** (E9), passed on
  both tabs. In PR 2 it carries only `allows` and `perform`; PR 3 adds
  `onStripHover`, nil while the Today tab's strip is hidden, so the action
  stays there too (D3). `BlockContent` offers it where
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
    the prompt, `onConfirm` stores it in `@State pendingAnnouncement: String?`
    when a plan from an action succeeds (E24), and the sheet's `onDismiss`
    (`PlanDayView.swift:85`) posts and clears it. `onConfirm` and `onCancel`
    have already cleared `pendingDrop` by then, so `onDismiss` can't read it.
    Cancel and the midnight discard leave `pendingAnnouncement` nil, so they
    announce nothing.
  - Remove on a strip row: "<title> removed", as on the timeline.
  - "Move to Anytime": "<title> moved to anytime". "Move to Timeline": "Moved
    to <start> to <end>", from the start `moveToTimeline` returns.
  - The plain announcement needs `.saved` (E13). On `.unsaved` it adds ", not
    saved yet" ("<title> moved to anytime, not saved yet"); on `.unchanged`
    nothing is announced.
  - A failed "Add to …" or "Add to … (Anytime)" (a save that rolled back, or a
    task planned meanwhile) announces "Couldn't add <title>". The task stays in
    the backlog, so the same action is the retry.
  - Every one of these posts at high announcement priority: each removes or
    moves the element that has VoiceOver focus, and the focus move would cut a
    default-priority announcement off.

  PR 1 for both Adds and the strip's Remove, PR 2 for the Moves.
- **E16: Saved drops give the iOS light tap they give now; the Mac gives
  none.** A strip drop on Plan goes through `place`, which bumps `planned`. A
  release over Anytime bumps `drops` on `.saved` only (E9, E13). An
  anytime → timed drop on the Today tab gets the same
  `.sensoryFeedback(.impact(weight: .light))` on a `.saved` `makeTimed`, from a
  counter in `TodayView`. (PR 1 for the strip drop,
  PR 3 for the rest)
- **E17: The drop rules live in `Support/PlanDrop.swift`,** so hostless tests
  reach them:
  - `enum PlanDragKind { case task, anytimeBlock }`, the `Ghost.kind` of E6
    and `PlanDragItem.Source.kind` of E5.
  - `Landing` (E7). `PlanDragKind`, `Landing`, `PlanDrop`, `Route` and
    `Reason` are `nonisolated` and `Sendable`.
  - `PlanDrop.load(_ provider: NSItemProvider, minute: Double?, day: Date,
    perform:)`, the one decode path both delegates use (E7).
  - `PlanDrop.route(_ landing: Landing, shown: Date, backlogIDs: Set<UUID>,
    accepts: Set<PlanDragKind>) -> Route`, where `Route` is `.plan(todoID)` or
    `.ignore(Reason)`, and `Reason` is `.undecodable`, `.otherDay`,
    `.notAccepted` or `.staleID`. PR 3 adds the `anytimeBlockIDs` parameter
    and `.placeBlock(blockID)`. It compares days by their start of day. It
    checks the payload's own kind against `accepts`: in PR 1 the payload is
    still a todo id (`PlanDragItem.todoID`), so its kind is `.task`, and PR 3
    reads `item.source.kind`. The hover only decides which target proposes
    `.copy`. The handlers log the
    reason at `.debug`, so a drop that did nothing says why.
  - `PlanDayView` and `TodayView` call it from their drop handlers. In PR 1 it
    has the `.task` path only, and PR 3 adds `.anytimeBlock`. (PR 1, PR 3)
- **E19: A DEBUG time-of-day launch argument, `-clockTime HH:mm`,** next to
  `-clockOffsetDays` in `DailyPlannerApp.swift`'s `DayClock(now:)` closure. It
  sets today's wall-clock time and lets the clock run on from there, and it
  combines with `-clockOffsetDays`. The time-of-day manual checks name it
  (18:05 for the evening review, 23:30 and 23:50 for late placement, 08:00 for
  Remove), so they can be reproduced on demand. It's not for midnight
  checks: the shifted midnight posts no `NSCalendarDayChanged`, so those use
  `-clockOffsetDays` and a relaunch. It works without `-clockOffsetDays` too
  (the clock is swapped today only when `offsetDays != 0`,
  `DailyPlannerApp.swift:38`). It shifts by whole minutes and keeps the real
  seconds, so `TimelineView(.everyMinute)` ticks line up. The parse and the
  shift live in `Support/DayClock.swift`, with hostless tests. *(DX review; taste decision,
  kept at the gate: one file outside the plan's list.)* (PR 1)
- **E20: The values the device checks may tune have one home each:**
  `EdgeAutoScroll.leaveInset` (8 pt), `EdgeAutoScroll.anytimeFallbackMargin`
  (half a strip row), `PlanStyle.landingTintDuration` (about 1 s),
  `PlanStyle.hintMinimumScale` (0.85) and `PlanStyle.compactStripMaxRows`
  (2.5, R4's fallback). Call sites read the constant. (PR 1 for the style
  values, PR 3 for the scroll values)
- **E18: VoiceOver reads Plan top to bottom.** The order is the all-day row
  (sort priority 24×60+3), then the capacity bar, then the Anytime strip
  (+2), then the grid summary (+1), then the blocks. The capacity bar has no
  priority today. `PlanDayView` gives it `24×60+2.5` at its call site, so the
  calendar session's `CapacityBar` file stays untouched. (PR 1)
- **E21: The review session lets go of removed blocks.** `ReviewSession`
  keeps strong `Block` references for rows marked done (`watches`,
  `Review.swift:206`) and reads `outcomeRaw` again after a failed finish.
  With D5, an anytime block marked done in the evening review can be removed
  on Plan Today while `PlanView` keeps the session. Every read of a watched
  block (`watch`, `outcomeChanged` and `finishing`'s re-watch,
  `Review.swift:229-260`) first checks `block.isDeleted ||
  block.modelContext == nil`; a deleted block is skipped and its id leaves
  `markedDone`, `watches`, `unconfirmedMinutes` and the draft's marked-done
  choice. That needs no new API and covers every path. The hole already
  exists for timed blocks that start after now; D5 widens it. *(Eng review.)*
  (PR 1)
- **E22: One guard for a stale clock.** After midnight, until
  `DayClock.refresh` runs, `clock.today` is still yesterday. A plan or a move
  on the shown day that `clock.today` calls today then needs now to be on
  that day: `TimelineGeometry.clockIsBehind(day:today:now:)`, true when the
  day is today and `minuteIfToday` is nil. Otherwise it's refused and
  debug-logged: a strip drop and Add to … (Anytime) (PR 1), a timed drop and
  Add to … too (PR 1; today a nil minute just drops `earliest`,
  `PlanDayView.swift:303-307`), and Move to Timeline and Move to Anytime
  (PR 2). Remove follows the same rule (E3). *(Eng rerun.)*
- **E23: Move to Anytime for touch, in the task detail.** On iPhone and iPad
  a timeline block's long press is its lift, so it has no menu, and with the
  lift in PR 3 a sighted touch user would have no way to make a timed block
  anytime. The task detail that a Today-tab block opens (`TodayView`'s
  `open`, `TodoDetailView`) gets a "Move to Anytime" button when that block
  is open and timed (`anytimeMove.allows`). It calls the same
  `BlockEditing.makeAnytime`, announces as E15 says, and leaves the detail
  open; the block lands in the strip (D13), which appears if it was hidden.
  `TodayView` keeps the opened block's id with the todo, and `TodoDetailView`
  takes an optional `BlockAction` (title and `perform`), so the Backlog's
  detail doesn't change. Plan doesn't open blocks (D11), so on Plan the touch
  path is the Today tab. *(Eng rerun, Codex; taste decision at the gate.)*
  (PR 2)
- **E24: The announcements' wording and timing are testable.**
  `PlanAnnouncement.text(origin:kind:result:title:day:)` in `Support` returns
  E15's text, or nil, for an action or a drop, timed or anytime, and a saved,
  unsaved, unchanged or failed result. `place` returns its result and sets no
  announcement; `add` posts directly once the block exists; the prompt's
  `onConfirm` stores the text and the sheet's `onDismiss` posts it; setting a
  new `pendingDrop` clears it, so a later cancelled prompt can't post an old
  one. *(Eng rerun.)* (PR 1)

## Design

### Data flow

```
Backlog row (Plan) ── system drag, kind .task ──┬─► Plan's strip ─► Todo.plan(startMinute: nil)        PR 1
                                                └─► timeline ─────► Todo.plan(startMinute: s)          as now
"Add to … (Anytime)" ──────────────────────────────────────────────► Todo.plan(startMinute: nil)        PR 1

Strip row (Plan, Today) ── system drag, kind .anytimeBlock ─┬─► timeline ─► Block.makeTimed(atStartMinute: s)   PR 3
                                                            ├─► before now ─► refused, stays anytime (D4)   PR 3
                                                            └─► strip ────► refused (.forbidden)           PR 3
"Move to Timeline" ────────────────────────────────────────────────────────► Block.makeTimed(atStartMinute: a)  PR 2

Timeline block ── own lift past the top edge (a move) ─► strip ───────────► Block.makeAnytime()              PR 3
"Move to Anytime" (open timed blocks) ─────────────────────────────────────► Block.makeAnytime()              PR 2

Plan's strip row ── "Remove from Today/Tomorrow" ──────────────────────────► Block.removeFromPlan          PR 1
```

`s` is placed by `BlockDrag.placedStart` and `a` by `BlockDrag.appendedStart`,
with `earliest` set to the first grid line at or after now on today (D4) and
nil on tomorrow (E11).

Shadow paths, each of which ends with nothing written:
- **Nil:** the payload doesn't decode (foreign bytes) → `perform` gets a
  `Landing` with a nil item; the delegate logs at `.error` and the handler
  cleans up (E7). A stale id (planned or removed meanwhile) →
  the dispatch finds no backlog todo or open anytime block and ignores it.
- **Empty:** a drop with no `hover` (a drag this view didn't start) → refused
  by `validateDrop`.
- **Error:** the save fails → `Todo.plan` removes the block and restores the
  estimate and rethrows; `BlockEditing` logs it. `makeAnytime` and `makeTimed`
  follow `move`: the change stays in memory, the failure is logged, and the next
  save retries it.

### Plan's layout

```
┌ all-day row ──────────────┐  today, with all-day events (as now)
├ capacity bar ─────────────┤  unchanged: anytime blocks already count
├ Anytime strip ────────────┤  always on Plan (D2); a drop target (D1)
├ timeline ─────────────────┤  PR 3: a lifted block past its top edge → Anytime (E9)
└ drawer (iPhone) ──────────┘
```

The strip goes in both `PlanDayView` layouts: the compact `VStack` and the
`twoPanes` column. It sits right above `timeline`, with the same `.bar`
background and bottom divider as the all-day row. In PR 3, on iPhone, a
strip-row drag lowers the drawer like a backlog drag (`lowerDrawer`), so the
timeline is there to drop on.

### The Today tab

- **PR 2:** the strip's rows get "Move to Timeline" in their menu and as a
  VoiceOver action, and `DayTimeline` gets an `anytimeMove` with `allows` and
  `perform`, so open timed blocks offer "Move to Anytime" (E14). The strip
  still hides when empty and appears when a block lands in it.
- **PR 3 (deferred):** the strip's rows get `dragStart` (sets `dragged`, kind
  `.anytimeBlock`); `DayTimeline` gets a `drop` (strip rows only, E6 and E7)
  and `onStripHover` while the strip shows (E9); a saved drop gives the light
  tap (E16). The timeline then fills at least the visible height, as Plan's
  does (`TimelineContent`'s `minHeight` when `drop` is set), so a short range
  takes drops below its last line.

## Files

| File | PR | Change |
| --- | --- | --- |
| `Models/Plan.swift` | 1 | `plan` takes `startMinute: Int?` (E2); `isRemovableFromPlan` allows today's anytime, and its and `removeFromPlan`'s doc comments (E3) |
| `Models/Review.swift` | 1 | The review session skips and drops deleted blocks (E21) |
| `Models/Block.swift` | 1, 2 | PR 1: `anytime(on:from:openFirst:)` (D10). PR 2: `makeAnytime()`, `makeTimed(atStartMinute:)` (E4) |
| `Support/PlanDragItem.swift` | 3 | Task or anytime-block source and its doc comments (E5) |
| `Support/EdgeAutoScroll.swift` | 3 | `stopsPastTop`, `isPaused`, `isPastTop(x:y:offset:width:margin:wasOver:)` (E10) |
| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest`, and the fits check with no back-clamp (E11) |
| `Support/TimelineGeometry.swift` | 1 | `clockIsBehind(day:today:now:)` (E22) |
| `Support/EditResult.swift` (new) | 1 | `EditResult` and `changed` (E13) |
| `Support/PlanAnnouncement.swift` (new) | 1 | The announcement text (E24) |
| `Support/DayClock.swift` | 1 | `-clockTime` parse and shift (E19) |
| `Support/PlanDrop.swift` (new) | 1, 3 | `PlanDragKind`, `Landing`, `PlanDrop.load`, `PlanDrop.route` (E6, E7, E17) |
| `Views/AnytimeStrip.swift` | 1, 2, 3 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, one `ScrollView` for the rows, the landing scroll and tint (E8, D10–D13). PR 2: Move to Timeline. PR 3: drag source, `liftedGhost` |
| `Views/PlanDayView.swift` | 1, 2, 3 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13). PR 2: Move to Timeline, and `anytimeMove` for Move to Anytime (E14). PR 3: strip-row drags, block drops (E7), `onStripHover` (E9) |
| `Views/PlanBacklogList.swift` | 1 | Second action: "Add to … (Anytime)" (D1) |
| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start, returning the new block's id, `EditResult` and the log lines; `makeAnytime`, `makeTimed` (E13) |
| `Views/DayTimeline.swift` | 1, 2, 3 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6), `perform` takes a `Landing` (E7). PR 2: `anytimeMove` with `allows` and `perform` (E14). PR 3: `DragPhase` with a point and the timeline's width, `onStripHover`, per-lift auto-scroll paused over Anytime, the lift past the top edge and the Mac release (E9, E10) |
| `Views/BlockView.swift` | 1, 2 | PR 1: `BlockRemoval`'s and its `allows`'s doc comments (E3), `perform` returning `EditResult` (E13). PR 2: "Move to Anytime" action and Mac menu item (E14) |
| `Views/TodayView.swift` | 2, 3 | PR 2: Move to Timeline on strip rows, `anytimeMove` for Move to Anytime, the strip's landing (D13), the strip inside the minute `TimelineView` (E8), the opened block for the detail's Move to Anytime (E23). PR 3: strip-row drags, timeline drop, `onStripHover`, drop haptic (E16) |
| `Views/TodoDetailView.swift` | 2 | An optional block action: Move to Anytime (E23) |
| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint and outline, the tunable values (E20) |
| `DailyPlannerApp.swift` | 1 | DEBUG `-clockTime HH:mm` (E19) |
| `DailyPlannerTests/…` | 1, 2, 3 | See Tests |
| `docs/SPEC.md`, `docs/TODOS.md` | 1, 2, 3 | See Docs |

## Steps

Batch the view edits: `.gstack/pregate.json` runs the macOS test build on any
`DailyPlanner/**` change.

**PR 1: Plan's strip, Remove, and creating anytime blocks**

Commit order: first `EditResult` with its log lines (E13) and the review
session's guard (E21), then E19, then the feature (steps 1–5), so the
feature's diff reads on its own. Each `DailyPlanner/**` commit runs the
pregate build (R9), so that's two extra runs.

1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2),
   `isRemovableFromPlan` for today's anytime blocks with the doc comments
   (E3), `Block.anytime(on:from:openFirst:)` (D10), the review session's
   clean-up (E21), the stale-clock guard (E22), the announcement text (E24),
   and `Support/PlanDrop.swift` with `Landing`, `load` and the `.task` route
   (E7, E17). Update the
   existing test that expects today's anytime blocks to be refused. Run
   `xcodegen generate` right after adding the new files (the project is
   generated and git-ignored), then the focused run:
   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests -only-testing:DailyPlannerTests/ReviewTests -only-testing:DailyPlannerTests/TodayBlocksTests -only-testing:DailyPlannerTests/PlanAnnouncementTests`.
   Swift Testing filters by suite here; a single test needs its full
   identifier.
2. **`AnytimeStrip`:** `Actions`, the empty row, removal, the drop target and
   its delegate, and the hover and pending states (E8, D11, D12). `TodoGhost`
   becomes internal with an optional length, and `Ghost` gains `kind` (E6). Today's call site passes
   `Actions(toggle:open:)` and otherwise doesn't change; its rows now sit in
   the strip's one `ScrollView` (E8), which looks the same. D10's open-first
   order was confirmed at the gate. Previews: Plan's strip
   empty, with rows, with a done row, hovered (empty and with rows), pending,
   with an empty backlog ("None"), and overflowing with a new row landing below
   the fold (D13); Today's previews unchanged.
3. **`PlanDayView` and `PlanBacklogList`:** the strip in both layouts, the
   strip's drop handler (E8), the timeline's `perform` with a `Landing` (E7),
   the pending drop's `placement` (E12), "Add to … (Anytime)" with the estimate prompt (D6), the Add
   announcements (E15), the strip drop's haptic (E16), Remove on the strip,
   `EmptyPlanMessage`'s new hint (D14) and the capacity bar's VoiceOver order
   (E18).
   Previews: tomorrow with Review's carried anytime block (the R11 case),
   today with an empty strip, and an iPhone layout with the all-day row and a
   full strip.
4. **Docs:** SPEC, TODOS (tick items 1 and 2, add the follow-ups), and a status
   note at the top of this plan.
5. **Verify:** `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   then the builds, since hostless tests don't compile views:
   `xcodebuild build -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
   and
   `xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
   (generic, so it doesn't depend on which simulators are installed).
   Then the PR 1 manual checks.

**PR 2: Move to Anytime and Move to Timeline**

6. **Model, tests first:** `makeAnytime`, `makeTimed` (E4), and placement in
   `BlockDrag` with the fits check (E11).
7. **The Move actions, on both tabs:** "Move to Timeline" in the strip rows'
   menu and as a VoiceOver action (E8), "Move to Anytime" on open timed
   blocks through `DayTimeline.anytimeMove` with `allows` and `perform`
   (E14), "Move to Anytime" in the Today tab's task detail for touch
   (E23), their announcements (E15), the landing on the strip (D13), and the
   Today tab's strip inside the minute `TimelineView` (E8).
8. **Docs:** SPEC, TODOS (item 3 stays open for PR 3), status note.
9. **Verify:** as step 5, plus the PR 2 manual checks.

**PR 3: Strip ↔ timeline drags (deferred until daily use shows they're wanted, uc1)**

Not scheduled. When it is, check this part against the code again, since PR 1
and PR 2 will have changed the files under it.

10. **Spike (throwaway, not merged)** on an iPhone simulator (iPhone 18 Pro
    or iPhone 17, iOS 27.2) and the Mac:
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
11. **Model, tests first:** `PlanDragItem`'s block source and the two test
    edits (E5), `EdgeAutoScroll.stopsPastTop`, `isPaused` and
    `isPastTop(x:y:offset:width:margin:wasOver:)` (E10), and
    `PlanDrop.route`'s `.anytimeBlock` path (E17).
12. **Anytime → timed:** strip rows as drag sources, `.anytimeBlock` in
    `Ghost.kind` (E6), `PlanDayView`'s block dispatch from the `Landing`
    (E7), the strip handler ignoring `.anytimeBlock` payloads (E8), Today's
    timeline drop (E7) and its haptic (E16).
13. **Timed → anytime:** `onStripHover`, eligibility and auto-scroll decided
    at `.began`, `DragPhase` with a point and the timeline's width, the lift
    past the top edge, auto-scroll paused over Anytime (E10), the
    `onStripHover(nil)` exits and the Mac release (E9), and the strip's
    `liftedGhost` state, on both tabs.
14. **Docs:** SPEC, TODOS (tick item 3), status note.
15. **Verify:** as step 5, plus the PR 3 manual checks.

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
  - With `now` on the next day and `today` still the old day (a stale clock),
    today's open anytime block isn't removable (E3).
  - `plan(startMinute: nil)` for a day before today returns nil.
  - With `now` before today (a time-zone change), today's open anytime block
    isn't removable.
  - `removeFromPlan` of today's anytime block deletes it, and the todo is back
    in the backlog.
  - Update `removeOnTodayTakesOnlyABlockThatHasntStarted`: `anytime` moves
    from the refused loop to the removable assertions, a done anytime block
    on today joins the refused loop, and the final count stays 5 (seven
    blocks, two removed).
- **`TodayBlocksTests`:** an anytime block planned by `plan` shows in
  `anytime(on:)` and not in `timeline(on:)` (a round trip through the real
  creation path). `anytime(on:from:openFirst: true)` lists open rows before
  done ones, each group in backlog order; without it the order is pure
  backlog order (D10).
- **`ReviewTests`:** in an in-memory container, mark a block done, then
  `context.delete` it and save, then call `finishing { throw … }`: nothing
  reads the deleted block, and its id leaves `markedDone` (E21).
- **`PlanAnnouncementTests`** (new): one row per origin (action, drop), kind
  (timed, anytime) and result (saved, unsaved, unchanged, failed), with E15's
  exact text or nil (E24).
- **`TimelineTests`:** `clockIsBehind` is true for today when now is the next
  day or the day before, and false for today at 00:00 and 23:59 and for
  tomorrow (E22).
- **`DayClockTests`:** `-clockTime` parses `08:00` and refuses `25:99` and
  `8`; the shift keeps the real seconds, holds on a DST day, and adds to
  `-clockOffsetDays` (E19).
- **`EditResultTests`** (new): `.unsaved` and `.saved` count as changed,
  `.unchanged` doesn't (E13).
- **`PlanDropTests`** (new): `route` of a `.task` item for a backlog todo on the
  shown day gives `.plan`. Each refusal asserts its exact reason, with every
  other input valid: `.ignore(.otherDay)` for a day that isn't the one shown (a
  decode after midnight), `.ignore(.staleID)` for a todo no longer in the
  backlog, `.ignore(.notAccepted)` for a target whose `accepts` lacks `.task`,
  and `.ignore(.undecodable)` for a nil item. A `shown` day and a
  `landing.day` that aren't at midnight still match (E17).

**PR 2**

- **`TodayBlocksTests` (block edits):**
  - `makeAnytime()` on an open timed block, missed or under way included (D8),
    clears the start, keeps the length, and moves the block from
    `timeline(on:)` to `anytime(on:)`. It returns false and changes nothing on
    a done block, an anytime block, and a moved, backlog or dropped block.
  - `makeTimed(atStartMinute:)` on an open anytime block sets the start and
    keeps the length. It returns false on a timed block, a done anytime block,
    a start below 0, and a block that would end past midnight (23:30 with
    60 min). 1380 with 60 min is fine. A corrupt `plannedMinutes` (0, or
    huge) follows `BlockLength`'s rule.
  - `remaining` counts an under-way block made anytime in full (R8).
- **`BlockDragTests`:** the new `placedStart(…hours:earliest:)` and
  `appendedStart(…hours:earliest:)` pass `hours` and `earliest` through to
  `placementBounds` (one case each, with a non-nil `earliest`). D4's placement
  itself is already pinned by `aDropAboveNowLandsOnTheFirstLineAfterIt` and
  `appendingStartsAfterTheLaterOfTheLastBlockAndNow`
  (`BlockDragTests.swift:249`, `:283`). `placedStartIfFits` and
  `appendedStartIfFits` return nil at 23:30 for a 2 h block and at 23:50 for a
  15-minute one (`earliest` past what fits before midnight), and the start for
  a block that fits, including one that fits exactly
  (`earliest == 1440 − minutes`). `appendedStartIfFits` returns nil after a
  block at 23:00–23:50 for a 1 h block (where `appendedStart` clamps back to
  23:00), and with a Settings range ending at 20:00 for a 1 h block after
  19:30.

**PR 3 (deferred)**

- **`PlanDropTests`:** `route` of an `.anytimeBlock` item for an open
  anytime block of the shown day gives `.placeBlock`. It gives
  `.ignore(.staleID)` for a block of another day or one that's no longer
  anytime or open, and `.ignore(.notAccepted)` for a strip target (`accepts` is
  `.task` only) and for a `.task` item on the Today tab (`accepts` is
  `.anytimeBlock` only), each with its exact reason. An `.anytimeBlock` id
  that names only a backlog todo, and a `.task` id that names only an anytime
  block, each give `.ignore(.staleID)`.
- **`PlanDragItemTests`:**
  - `.anytimeBlock` round-trips through the transfer representation, and so
    does `.task`; each `source.kind` matches.
  - A bare UUID decodes as `.task`, as before.
  - `block:` followed by junk throws, and so does `block:` with nothing after.
    So do `BLOCK:<uuid>`, `block: <uuid>` and `block:block:<uuid>`.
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
  - With `isPaused`, the velocity is 0 everywhere, including y 0…8 inside the
    top edge. With `stopsPastTop` and a margin of 22, nothing scrolls between
    the edge and −22.

## Manual verification

On the iPhone 18 Pro (or iPhone 17) and iPad Pro 13-inch (M5) simulators
(iOS 27.2) and the Mac (macOS 26.6; the app targets macOS 15). Time-of-day checks use E19's `-clockTime` (with
`-clockOffsetDays` where a day must pass). To get an anytime block onto
tomorrow from a fresh store: drop a task on Plan Today's strip, relaunch with
`-clockTime 18:05`, run the evening review and choose Tomorrow for it.
Relaunching with `-clockOffsetDays 1` then makes that tomorrow today.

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
    (D13). So does the drop that adds a fourth row to a strip of three.
  - VoiceOver on Plan reads the all-day row, then the capacity bar, then
    Anytime, then the grid (E18).
  - Plan's strip lists open rows before done ones (D10).
  - On iPhone, the drawer lowers for the drag and comes back after it.
- **Remove from Today on today's strip:** offered on an open row at any time of
  day (try `-clockTime 08:00` and `-clockTime 23:55`), never on a done row.
- **Failure paths, with the Mac's Console filtered to the app's subsystem:** a
  drop that does nothing logs its reason at debug level (E17).
- **iPhone and iPad:** a long press on an open strip row on Plan opens a menu
  with Remove from Today (or Tomorrow), with no VoiceOver needed.
- **Review, then Remove (E21):** in the evening review, Mark as Done an
  anytime row, Skip to Plan, Remove that row on Plan Today, go back to Review
  and Finish. No crash, and the row is gone from the review.
- **Today tab:** unchanged. It hides an empty strip, and its rows tick and open.
- **No regressions:** backlog → timeline drops, and an unestimated task's
  timeline ghost keeps its current height (`drawingMinutes`, E6).

**PR 2**

- **Move to Timeline:**
  - From a strip row's menu (a long press on iPhone and iPad, the Mac's
    context menu) and as a VoiceOver action, on both tabs: the block lands
    after the last block, or after now on today, and the announcement says
    where.
  - With `-clockTime 23:30` a 2 h strip row isn't offered "Move to Timeline"
    (D4). With `-clockTime 23:50` the Mac menu shows it disabled for a block
    that can't fit, with the "Doesn't fit before midnight" help text (E11), or
    the reason in the title if the help doesn't show.
  - Open a row's Mac menu just before the block stops fitting and choose
    "Move to Timeline" just after: it's refused, and "Doesn't fit before
    midnight" is announced (E8).
  - With a block at 23:00–23:50, a 1 h strip row isn't offered "Move to
    Timeline" (E11).
- **Move to Anytime:**
  - Works from VoiceOver and the Mac context menu on both tabs and announces
    the result (E15); the block lands in the strip, scrolled into view (D13).
  - A missed or under-way block on today goes anytime like any other and
    loses the missed style (D8).
  - On the Today tab with no anytime rows it still works, and the strip
    appears with the block.
  - iPhone and iPad: tap a timed block on the Today tab; its task detail
    offers "Move to Anytime", the block moves, and the detail stays open
    (E23). The Backlog's task detail has no such button.
- **No regressions:** block move and resize, edge auto-scroll at both edges,
  and the checkbox and tap on Today's strip rows.

**PR 3 (deferred)**

- **Anytime → timed by drag:**
  - Drag a strip row onto the timeline on Plan Tomorrow. It lands where
    dropped, and the strip loses the row.
  - On Plan Today and the Today tab: a drop above the now-line shows the
    ghost and pill at the first line at or after now and lands there. A drop
    below lands where dropped. With `-clockTime 23:30` a 2 h strip row is
    refused (no ghost) and stays anytime (D4).
  - Dropping a strip row back on its own strip is refused.
  - A dragged strip row isn't dimmed, and its preview is the row itself.
  - iPhone and iPad: a long press on a strip row that moves starts the drag,
    and one that doesn't opens the menu (S1).
- **Timed → anytime by lift:**
  - Lift a later block and drag it up past the timeline's top. The strip
    lights, the held ghost fades out while the original stays faded, the pill
    hides, and on iPhone there's a light selection tap. Over an empty strip,
    a ghost row shows the block's title and length. Release: the block is in
    the strip with its length, scrolled into view (D13).
  - Rest a finger right at the top edge: the strip doesn't flicker on and off
    (E10's hysteresis).
  - Scrolled to mid-day, light the strip, then rest the lift 4 pt inside the
    edge: the grid doesn't scroll while the strip is lit (E10's pause).
  - On the Mac, the same release goes anytime, not to the top of the visible
    range (E9). So does a release 4 pt inside the edge after hovering above it
    (`overAnytime` survives the reset).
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
  - On the Today tab with no anytime rows, a block dragged past the top
    auto-scrolls as before and never goes anytime.
  - On iPhone, a release over Anytime and an anytime → timed drop on the
    Today tab each give the light tap (E16).
- **No regressions:**
  - Tapping a calendar event on the Today tab still opens it, now that the
    timeline takes drops.
  - Foreign text dragged onto either timeline is still refused.

## Risks

- **R1: Overlap with the parallel sessions.**
  - The calendar session edits `PlanDayView` (events, capacity bar busy spans).
    This batch adds the strip between the capacity bar and the timeline, the
    pending drop's `placement`, the Add announcements, and in PR 3 the drop
    dispatch. The hunks stay out of `dayEvents`, `allDayRow` and
    `capacity(nowMinute:)`.
  - The review session may edit the remove functions in `Models/Plan.swift`.
    This batch changes one guard in `isRemovableFromPlan`, two doc comments,
    and widens `plan`'s signature. E21 adds a clean-up to `ReviewSession`
    in `Models/Review.swift`, the review session's file.
  - `DayTimeline` in PR 1 changes in three small places: `TodoGhost` becomes
    internal with an optional length label, `Ghost` gains `kind`, and
    `perform` takes a `Landing`. `TodayView` and `DayTimeline` in PR 2 and PR 3 may also be touched by
    the calendar session for event taps. This batch stays out of the events
    lane.

  Whoever merges second rebases. The note in the shared session notes folder
  lists these hunks. After a rebase, check that `CapacityBar` still sets no
  VoiceOver sort priority of its own (E18).
- **R2 (PR 3): The top edge changes meaning where a strip shows.** Today, dragging a
  block past the top edge scrolls at full speed. With a strip above (E9, E10),
  that's Anytime instead for a move, and fast
  scrolling up happens in the 44 pt zone inside the edge. Someone who
  overshoots to scroll gets the highlight and the dimmed ghost before
  releasing, and moving back down cancels it. The same goes for a move to the
  first slot with the timeline scrolled to the top, where the first hour line
  sits 12 pt below the edge. Check both on a device. Fallback: Anytime needs
  the pointer more than half a strip row past the edge (`margin`, E10).
- **R3 (PR 3): Strip rows as drag sources on iOS** compete with their tap, the
  checkbox and the overflow scroll (S1). Fallback: a drag handle on the row's
  trailing edge, on both tabs.
- **R4: A shorter timeline on iPhone.** Plan's always-on strip takes a row, and
  more with rows: up to 3.5 rows, below a capacity bar and up to 2.5 all-day
  rows, above the peeking drawer. At accessibility sizes the caps drop to 2.5
  and 1.5. Accepted with D2. Target: at least 3 hours of grid visible on the
  iPhone 18 Pro (or iPhone 17) at default text size in that worst case. The design review's
  rough count leaves about 325 pt, about 5 hours [estimated; measure in the
  preview]. If it shows less, Plan's strip caps at 2.5 rows on compact width.
  Measure with the drawer at peek and at its medium detent (0.45 of the
  pane, `PlanStyle.swift:39`), where planning with tasks usually rests: there
  the grid is about 55% of the peek figure.
- **R5 (PR 3): The Today tab's timeline takes drops** (E7). It now fills the visible
  height, and its `TimelineDrop` doc comments ("Today doesn't pass one") change.
  A foreign drag is still refused, because `hover` is set only by a strip-row
  drag. Event taps go through the same content, so their check is in the
  manual list.
- **R6: Layout shifts after an edit on the Today tab.** In PR 3, dragging the
  last row out hides the strip, and the timeline grows upward. "Move to Anytime" on a
  Today tab with a hidden strip shows it, and the timeline shrinks. Adding a
  row to a shown strip grows it. Each happens after the edit, not under the
  finger, so it's accepted. S4 checks that the vanishing drag source doesn't
  break the drag.
- **R7 (PR 3): Stale payloads.** A strip row's block can be gone by the time the drop
  decodes: midnight, sync, removed in another window. `perform` resolves the
  block by id among the day's open anytime blocks, and `makeTimed` re-checks.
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
  committed to today without a specific time. Move to Timeline gives a block
  a time, and Move to Anytime takes it away." (PR 2 adds the second sentence;
  PR 3 adds that a block can also be dragged between the strip and the
  timeline.)
- § 3 Step 2: add "An Anytime strip sits above the timeline, also when empty:
  drag a task onto it to commit it to the day without a time. Open blocks can
  be removed from the plan: on today, timed blocks that haven't started and
  anytime blocks." (PR 1)

**`docs/TODOS.md`:**

- PR 1: tick "A way to create anytime blocks" and "Show the planned day's
  anytime blocks on Plan, with Remove".
- PR 2: under "Drag a block between the Anytime strip and the timeline", note
  that Move to Anytime and Move to Timeline ship as its non-drag path and that
  the drag waits until daily use shows it's wanted (uc1). PR 3 ticks it.
- Add: "Remove from Today or Tomorrow for sighted touch users on Plan's
  timeline blocks (iPhone and iPad): it's a VoiceOver action only on iOS,
  because a long press lifts the block. Plan's strip rows have a long-press
  menu since the anytime PR."
- Add: "Misses can leave Review: a missed block can be moved to a later time
  (or sent to anytime) and then removed. Move to Anytime then Remove works
  at any hour, even at 23:59 when no later time is left. If review history
  matters, record the miss on the block independently of where it sits now
  (plan-today D9)."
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
- Add, if R2's fallback ships with PR 3: note the threshold in the auto-scroll item.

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

<!-- autoplan-accepted:dx -->
- E13 `EditResult` (replaces the CEO and design blocks' "Nothing is announced when the edit returns false" and "a saved release bumps `drops`"): `BlockEditing.commit` and `remove` return `.unchanged`, `.saved` or `.unsaved`; `move`, `resize` and `toggle` keep their Bool (`!= .unchanged`); haptics and plain announcements fire only on `.saved`; `.unsaved` keeps the change in memory and announces "…, not saved yet". Verify: the build and a code-review check of each success cue.
- E13 log lines: a failed save logs the operation, block UUID, day, start or length, and the NSError domain and code, all `privacy: .public`, no titles. Verify: code review.
- E7/E8 `Landing { item: PlanDragItem?, minute, day }` (replaces the CEO block's `perform(PlanDragItem, Date)` and `(PlanDragItem, Double, Date)`): a nil item means the payload didn't decode; the delegate logs at `.fault` and the handler clears `dragged` and restores the drawer. `AnytimeDrop` carries `accepts`. Verify: code review and the PR 1 drawer check.
- E17 `Route` is `.plan`, `.placeBlock` or `.ignore(Reason)` with `.undecodable`, `.otherDay`, `.notAccepted`, `.staleID`; it checks `item.source.kind` against `accepts`; handlers debug-log the reason; `PlanDropTests` asserts each exact reason with every other input valid (replaces the CEO block's `.schedule` and bare `.ignore`). Verify: `PlanDropTests`.
- E9 one input (replaces the design block's `AnytimeTarget.onHover` and `onHover(nil)`): `DayTimeline.anytimeMove: AnytimeMove?` with `allows`, `perform -> EditResult` and `onStripHover: ((TimelineDrop.Ghost?) -> Void)?`; nil `onStripHover` means action only. `TimelineContent.DragTracker` holds `overAnytime`, which the Mac's reset doesn't clear before `onEnded` reads it; the next `.began` clears it. Verify: the PR 2 Mac 4-pt check.
- Naming (replaces the CEO block's `schedule`, `Source { todo, block }`, `Ghost.isEstimated` and `PendingDrop.origin`, and the design block's `isTargeted`): `Block.makeTimed(atStartMinute:)`, `BlockEditing.makeTimed(_:at:)`, `Actions.moveToTimeline`, `Source { task, anytimeBlock }` with `kind`, `Ghost.minutes: Int?` with `drawingMinutes`, `AnytimeStrip.liftedGhost`, `PendingDrop.placement` `.at | .append | .anytime(fromAction:)`. Verify: the build.
- E15: a failed "Add to …" or "Add to … (Anytime)" announces "Couldn't add <title>" at high priority. Verify: the PR 1 VoiceOver checks.
- E11: the disabled Mac "Move to Timeline" carries `.help("Doesn't fit before midnight")`. Verify: the PR 2 late-day check.
- E20: `EdgeAutoScroll.leaveInset`, `EdgeAutoScroll.anytimeFallbackMargin`, `PlanStyle.landingTintDuration`, `PlanStyle.hintMinimumScale`, `PlanStyle.compactStripMaxRows`; call sites read them. Verify: code review.
- Steps: step 1 runs `xcodegen generate` after adding files and the focused `-only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests` run; step 5 names the macOS and iOS simulator build commands; steps 2 and 7 are tagged provisional (D10; D4 and D8); the status note gains Start here, a precedence rule for the accepted blocks, and a spike-results table for PR 2. Verify: the Steps and status text.
- (Taste, provisional until the final gate) E19: DEBUG `-clockTime HH:mm` in `DailyPlannerApp.swift`, combining with `-clockOffsetDays`; the time-of-day manual checks name it. Verify: the R11 recipe and the late-day checks.
<!-- /autoplan-accepted:dx -->

<!-- autoplan-accepted:eng -->
- uc1, accepted at the final gate on 2026-11-14 (the user's `rec`), and the PR split (replaces every earlier block's PR 2 tag on drag, lift, spike, block-payload, `.anytimeBlock` routing, drop-target, drag-preview and lift-haptic items, including "PR 2 Mac 4-pt check", "in PR 2 ignores a `.block`" and "a spike-results table for PR 2"): PR 2 ships Move to Anytime and Move to Timeline on both tabs with the model (E4), placement (E11), announcements (E15) and the landing (D13); the strip ↔ timeline drags, the lift past the top edge (E9, E10), the block payload (E5), `.anytimeBlock` routing (E17), Today's timeline drop, spikes S1–S4 and their spike-results table are PR 3, deferred until daily use shows drags are wanted. Spike results are filled in before PR 3's code. Verify: the Steps, Tests and Manual verification sections split into PR 2 and PR 3.
- Gate outcomes (replace every earlier "provisional until the final gate" tag): D4, D8, D10, R10, F6, E19 and PR 1 keeping `PlanDragKind`, `Ghost.kind` and `accepts` were kept as recommended. Verify: the decision texts.
- E3 guard order: today's open anytime block is removable only while now is on today (`TimelineGeometry.minuteIfToday` isn't nil), checked before the anytime branch, so a stale `clock.today` or a now before today never makes it removable. Verify: the PlanTests stale-clock and time-zone cases.
- E7 and E17 (replaces the CEO and DX blocks' PR 2 timing for `perform` with a `Landing`, and the DX block's `.fault` level): `Landing { item: PlanDragItem?, minute: Double?, day }` lives in `Support/PlanDrop.swift` with `PlanDragKind`, `PlanDrop.load`, `PlanDrop.route`, `Route` and `Reason`, all `nonisolated` and `Sendable`, in PR 1; the strip's landing has no minute. `TimelineDrop.perform` takes a `Landing` in PR 1. Both delegates decode through `PlanDrop.load`; a decode failure logs at `.error` (domain and code) and cleans up, and `PlanDragItem`'s importing closure throws a typed error with the `block:` prefix flag and the byte length, never the content. Verify: `PlanDropTests` build hostless; the PR 1 drawer check.
- E17 in PR 1: `route(_:shown:backlogIDs:accepts:)` returns `.plan` or `.ignore(Reason)`, compares days by start of day, and reads the payload's todo id as kind `.task`; PR 3 adds `anytimeBlockIDs`, `.placeBlock` and `item.source.kind`. Verify: `PlanDropTests` with non-midnight days.
- D10 order source: `Block.anytime(on:from:openFirst:)` in Models gives Plan's open-first order; the Today tab calls it without `openFirst`. Verify: the `TodayBlocksTests` order case.
- E8 Move to Timeline (replaces the CEO block's "from the start `schedule` returns" and the DX naming's `Int?` return): `moveToTimeline: MoveToTimeline?` with a side-effect-free `start: (Block) -> Int?` and `perform: (Block) -> (start: Int, result: EditResult)?`, which computes the start again; nil from `perform` announces "Doesn't fit before midnight" at high priority; the strip reads `start` to omit the VoiceOver action or disable the Mac item, and on today it sits inside the minute `TimelineView` on both tabs. Verify: the PR 2 late-day and stale-menu checks.
- E8: `AnytimeDrop` carries `day: Date`, the day shown. Verify: the build.
- E8 and D13 landing (replaces D13's `ScrollViewReader`): the rows always sit in one `ScrollView` with `.scrollBounceBehavior(.basedOnSize)`, height n·h + (n − 1)·gap up to the cap; rows are identified by `Block.id`; the landing uses `.scrollPosition(id:)` with `.scrollTargetLayout()`; `landingID` belongs to the parent and comes in as `landing: UUID?`; the strip acts once `blocks` contains that id and starts the tint then; the tint timer and hover state live in the strip. `BlockEditing.plan` returns the created block's id, or nil when the plan failed. Verify: the overflow preview, the fourth-row landing check, and Today's strip previews.
- E9 lift state (PR 3; adds to the DX block's E9 entry): `DragPhase.changed` and `.ended` carry a `CGPoint`; `TimelineContent` keeps its width in the tracker; eligibility and `overAnytime` are keyed to the lifted block's id; one function sets the tracker's `overAnytime` and a `@State` copy that draws the ghost fade and hides the pill; `onStripHover(nil)` is called from the `onChange(of: preview != nil)` handler and `onDisappear`. In PR 2, `anytimeMove` carries only `allows` and `perform`. Verify: spike S2 and the PR 3 lift, cancel and Mac checks.
- E10 `isPaused` (PR 3): while a lift is over Anytime the auto-scroll velocity is 0 everywhere, the 0–8 pt band inside the edge included. Verify: the `EdgeAutoScrollTests` `isPaused` case and the PR 3 no-scroll-under-a-lit-strip check.
- E11: `appendedStartIfFits` returns nil when it would start before the end of the day's last block (no back-clamp onto it) as well as before `earliest`; a Settings range ending before midnight stands in for midnight; a drop's `perform` checks the fit again (PR 3), ignoring a drop that no longer fits with a debug log line; `earliest` is read when the block is placed, after any estimate prompt; if macOS shows no help on a disabled menu item, the reason goes in its title. Verify: the `BlockDragTests` overflow cases and the PR 2 late-day checks.
- E13: `EditResult` lives in `Support` with `changed` (`!= .unchanged`); `move` and `resize` return `changed`, and `toggle` stays `Void`; `BlockRemoval.perform` returns `EditResult` on the strip and the timeline, and `BlockContent`'s remove maps it, so Remove says ", not saved yet" on `.unsaved`. Verify: `EditResultTests` and a code-review check.
- E19 (replaces the DX block's E19 entry where they differ): `-clockTime HH:mm` works with or without `-clockOffsetDays`, shifts by whole minutes and keeps the real seconds; the parse and shift live in `Support/DayClock.swift`; it isn't for midnight checks (no `NSCalendarDayChanged` at the shifted midnight), which use `-clockOffsetDays` and a relaunch. Verify: `DayClockTests`.
- E21 (replaces the first eng run's prune entry): every read of a watched block in `ReviewSession` (`watch`, `outcomeChanged`, `finishing`'s re-watch) first checks `block.isDeleted || block.modelContext == nil`; a deleted block is skipped and its id leaves `markedDone`, `watches`, `unconfirmedMinutes` and the draft's marked-done choice. Verify: the `ReviewTests` real-delete case and the review-then-Remove manual check.
- E22: `TimelineGeometry.clockIsBehind(day:today:now:)` (the day is today and `minuteIfToday` is nil) refuses, with a debug log line, a strip drop, Add to … (Anytime), a timed drop and Add to … (PR 1), and Move to Timeline and Move to Anytime (PR 2). Verify: the `TimelineTests` cases.
- (Taste, at the gate as d8) E23: on iPhone and iPad the task detail a Today-tab block opens offers "Move to Anytime" when that block is open and timed (`anytimeMove.allows`); it calls `BlockEditing.makeAnytime`, announces as E15 says, stays open, and the block lands in the strip; `TodayView` keeps the opened block's id and `TodoDetailView` takes an optional `BlockAction`, so the Backlog's detail doesn't change (replaces the design block's "a sighted user reaches anytime from the Today tab through Plan Today"). Verify: the PR 2 touch check.
- E24: `PlanAnnouncement.text(origin:kind:result:title:day:)` in `Support` holds E15's wording; `place` returns its result and sets no announcement; `add` posts directly; the prompt's `onConfirm` stores the text and the sheet's `onDismiss` posts it; a new `pendingDrop` clears it. Verify: `PlanAnnouncementTests`.
- PR 1 commit order: `EditResult` with its log lines (E13) and E21 first, then E19, then the feature, about two extra pregate runs. Verify: the PR's commit list.
- Tests added: PlanTests (stale clock, now before today, a day before today), TodayBlocksTests (open-first order, corrupt length, `remaining` after anytime), ReviewTests (real delete), PlanDropTests (non-midnight days; PR 3 kind and id cross-match), PlanDragItemTests (PR 3: `BLOCK:`, `block: `, `block:block:`), EdgeAutoScrollTests (PR 3: `isPaused`, the margin band), BlockDragTests (exact fit, no back-clamp, a 20:00 range), PlanAnnouncementTests, TimelineTests (`clockIsBehind`), DayClockTests (`-clockTime`), EditResultTests. Verify: the Tests list.
- Tests (Sonnet 2, corrected): `removeOnTodayTakesOnlyABlockThatHasntStarted` moves `anytime` from the refused loop to the removable assertions, adds a done anytime block on today to the refused loop, and its final count stays 5. Verify: `PlanTests`.
- Steps and devices (replaces the DX block's two-suite focused run and its iOS simulator build command): step 1's focused run adds `ReviewTests`, `TodayBlocksTests` and `PlanAnnouncementTests`; step 5's iOS build uses `-destination 'generic/platform=iOS Simulator'`; manual checks run on the iPhone 18 Pro or iPhone 17 and iPad Pro 13-inch (M5) simulators on iOS 27.2 and on the Mac on macOS 26.6. Verify: the Steps and Manual verification text.
- R1: after a rebase, `CapacityBar` still sets no VoiceOver sort priority of its own (E18). R4 is measured at the drawer's peek and at its medium detent. Verify: the PR 1 VoiceOver order check and the R4 preview measurement.
- No regressions (PR 1): an unestimated backlog task's timeline ghost keeps its current height through `drawingMinutes` (E6), and backlog → timeline drops still work. Verify: the PR 1 no-regression check.
- TODOS: the review-history TODO says Move to Anytime then Remove works at any hour, even at 23:59; PR 2 notes the Move actions under item 3 and leaves it open for PR 3. Verify: the TODOS diffs with PR 1 and PR 2.
<!-- /autoplan-accepted:eng -->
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

### Phase 2.5: DX review

Baseline edits for the DX amendments (exact replacements against the DX checkpoint):

<!-- autoplan-baseline-edits:dx {"sourceSha256":"131b48f975830c98fd916fa35ce88f7dd037d4d605a440194c7343a8d9a4cb5d","replacements":[{"oldText":"TODO lines.\n","newText":"TODO lines. They come in phase blocks (CEO, then design, then DX). Where a\nlater block's entry says it replaces an earlier one, the later one wins; the\nearlier blocks are kept as they were reviewed. The DX review's taste decision\n(a DEBUG time-of-day launch argument, E19) also waits for the gate.\n\n**Start here (PR 1):** read D1–D5, D12–D14, E2, E3, E6, E8, E12, E15–E17 and\nE19, then Steps 1–5. Step 1's focused test run is the first green.\n\n**Spike results (PR 2):** to fill in before PR 2's code, one row per S-item:\nS-id, platform, pass or fail, and evidence (for S2, the logged order of the\nMac's release events). A failed S-item names the fallback taken and the user's\nanswer.\n"},{"oldText":"- **E4: `Block.makeAnytime() -> Bool` and `Block.schedule(atStartMinute:) -> Bool`**\n  go in `Models/Block.swift`, next to `move` and `resize`.\n","newText":"- **E4: `Block.makeAnytime() -> Bool` and `Block.makeTimed(atStartMinute:) -> Bool`**\n  go in `Models/Block.swift`, next to `move` and `resize`. The pair is named\n  for what it does to the block; \"schedule\" already names `PlanDayView`'s\n  private plan-or-prompt function.\n"},{"oldText":"  - `schedule` requires an open anytime block and a start that fits\n","newText":"  - `makeTimed` requires an open anytime block and a start that fits\n"},{"oldText":"- **E5: `PlanDragItem` carries a todo or a block.** It stores\n  `source: Source`, with `enum Source { case todo(UUID), block(UUID) }`, under\n","newText":"- **E5: `PlanDragItem` carries a task or an anytime block.** It stores\n  `source: Source`, with `enum Source { case task(UUID), anytimeBlock(UUID) }`\n  and `var kind: PlanDragKind`, under\n"},{"oldText":"  UUID for a todo (as now) and `block:<UUID>` for a block. `init(todoID:)` stays\n  and builds `.todo`. `PlanDragItemTests` changes in two places, which compare\n","newText":"  UUID for a task (as now) and `block:<UUID>` for an anytime block.\n  `init(todoID:)` stays and builds `.task`. `PlanDragItemTests` changes in two places, which compare\n"},{"oldText":"  row), which the drag start sets. `PlanDragKind` lives in `Support/PlanDrop.swift`\n","newText":"  row), which the drag start sets, the same case names as `PlanDragItem.Source`\n  (E5). `PlanDragKind` lives in `Support/PlanDrop.swift`\n"},{"oldText":"  `Ghost` also gains `isEstimated: Bool`, false for an unestimated backlog task\n  (its `minutes` stays the 30-minute drawing length), so the strip shows no\n  length for it (D12). (PR 1 adds `kind` with `.task` only and `isEstimated`,\n  PR 2 adds `.anytimeBlock`)\n- **E7: `TimelineDrop.perform` takes the decoded `PlanDragItem`,** not a todo\n  UUID: `(PlanDragItem, Double, Date)`. `PlanDayView` dispatches a todo to\n  `Todo.plan`, as now, and a block to `Block.schedule`. The block is resolved by\n","newText":"  `Ghost.minutes` becomes `Int?`, nil for an unestimated backlog task, with a\n  computed `drawingMinutes` that falls back to\n  `PlanStyle.unknownEstimateGhostMinutes` for the timeline. The strip shows no\n  length while it's nil (D12), and nothing has to tell a guessed 30 from a real\n  one. (PR 1 adds `kind` with `.task` only and the optional `minutes`, PR 2\n  adds `.anytimeBlock`)\n- **E7: `TimelineDrop.perform` takes a `Landing`,** not a todo UUID:\n  `struct Landing { item: PlanDragItem?; minute: Double; day: Date }`, with the\n  minute and the day captured in `performDrop`. A nil `item` means the payload\n  didn't decode: the delegate logs that at `.fault` (the error's domain and\n  code, public, and whether the bytes were bare or `block:`), and the handler\n  runs the same clean-up as an ignored drop (clear `dragged`, restore the\n  drawer). `performDrop` has already returned by then, so without this the\n  drawer would stay down. `PlanDayView` dispatches a todo to\n  `Todo.plan`, as now, and a block to `Block.makeTimed`. The block is resolved by\n"},{"oldText":"- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `isTargeted: TimelineDrop.Ghost?`\n","newText":"- **E8: `AnytimeStrip` takes `blocks`, `emptyHint: String?`, `liftedGhost: TimelineDrop.Ghost?`\n"},{"oldText":"    `hover: TimelineDrop.Ghost?`, `pending: TimelineDrop.Ghost?` (D12, E12) and\n    `perform: @MainActor (PlanDragItem, Date) -> Void`. The date is the day\n    shown, captured in `performDrop` before the payload decodes, as\n    `TimelineDropDelegate` does (`DayTimeline.swift:894-905`). Its delegate,\n","newText":"    `hover: TimelineDrop.Ghost?`, `pending: TimelineDrop.Ghost?` (D12, E12),\n    `accepts: Set<PlanDragKind>` (`[.task]`, E6) and\n    `perform: @MainActor (Landing) -> Void` (E7). The day is the one shown,\n    captured in `performDrop` before the payload decodes, as\n    `TimelineDropDelegate.performDrop` does. Its delegate,\n"},{"oldText":"    targeted state for the tint. `validateDrop` needs a `.task` hover and the\n    private type, and the proposal is `.copy`, never `.move` (plan-tomorrow\n    R13).\n","newText":"    targeted state for the tint. `validateDrop` needs a hover whose kind is in\n    `accepts` and the private type, and the proposal is `.copy`, never `.move`\n    (plan-tomorrow R13). A decode failure logs and cleans up as E7 says.\n"},{"oldText":"    ignores a `.block`, even under a stale `.task` hover.\n","newText":"    ignores an `.anytimeBlock` payload, even under a stale `.task` hover.\n"},{"oldText":"    `schedule: ((Block) -> Int?)?` adds \"Move to Timeline\" and returns the start\n    the block landed on (nil if refused), so the row can announce it (E15).\n","newText":"    `moveToTimeline: ((Block) -> Int?)?` adds \"Move to Timeline\" and returns the\n    start the block landed on (nil if refused or unsaved), so the row can\n    announce it (E15).\n"},{"oldText":"  `isTargeted: TimelineDrop.Ghost?` (PR 2) carries the lifted timeline\n","newText":"  `liftedGhost: TimelineDrop.Ghost?` (PR 2) carries the lifted timeline\n"},{"oldText":"  - Two `DayTimeline` inputs, following `BlockRemoval`'s pattern\n    (`BlockView.swift:75-85`), since the timeline has no `today` or `now` dates:\n    - `anytimeMove: AnytimeMove?`, `{ allows: (Block) -> Bool, perform: (Block) -> Bool }`.\n      The view passes `allows` as `isReschedulable` and `perform` as\n      `BlockEditing.makeAnytime`. Both tabs pass it (E14).\n    - `anytimeTarget: AnytimeTarget?`, `{ onHover: (TimelineDrop.Ghost?) -> Void }`,\n      which passes the hovering block's title and length, and nil when it\n      leaves. Nil means no strip sits above the timeline: the Today tab with an\n      empty strip.\n  - A lift **may go anytime** when both inputs are set, it's a **move** (not a\n    resize) and `anytimeMove.allows(block)` (D8). That's decided once, at\n    `.began` (`DayTimeline.swift:643-660`), and stored in `DragTracker`\n    (`DayTimeline.swift:296-298`), not in `BlockLift`: the tracker outlives the\n","newText":"  - One `DayTimeline` input, following `BlockRemoval`'s pattern, since the\n    timeline has no `today` or `now` dates: `anytimeMove: AnytimeMove?`, with\n    `allows: (Block) -> Bool`, `perform: (Block) -> EditResult` and\n    `onStripHover: ((TimelineDrop.Ghost?) -> Void)?`. The view passes `allows` as\n    `isReschedulable` and `perform` as `BlockEditing.makeAnytime`; both tabs\n    pass it (E14). `onStripHover` passes the hovering block's title and length,\n    and nil when it leaves. A nil `onStripHover` means no strip sits above the\n    timeline (the Today tab with an empty strip), so only the action works.\n  - A lift **may go anytime** when `onStripHover` is set, it's a **move** (not\n    a resize) and `anytimeMove.allows(block)` (D8). That's decided once, in\n    `TimelineContent.handle(_:for:)`'s `.began` case, and stored in\n    `TimelineContent.DragTracker`, not in `BlockLift`: the tracker outlives the\n"},{"oldText":"    `cancel()` clears it.\n","newText":"    `cancel()` clears it. The tracker also holds `overAnytime`, the hysteresis\n    state `isPastTop` takes as `wasOver` (E10). The Mac's `isMacDragging` reset\n    may call `onStripHover(nil)`, but it doesn't clear `overAnytime`, so\n    `onEnded` still reads what was drawn. The next `.began` clears it.\n"},{"oldText":"    the pointer in content coordinates, `contentY(location.y)`\n    (`DayTimeline.swift:697-699`), with `scrollOffset.y` and the timeline's\n","newText":"    the pointer in content coordinates, `TimelineContent.contentY(_:)`, with\n    `scrollOffset.y`, the timeline's\n"},{"oldText":"    the Mac) doesn't count. Then the held ghost fades out and the original\n","newText":"    the Mac) doesn't count, and `tracker.overAnytime` as `wasOver`. Then the\n    held ghost fades out and the original\n"},{"oldText":"    `onHover` fires only when that state changes, not on every sample.\n","newText":"    `onStripHover` fires only when that state changes, not on every sample.\n"},{"oldText":"    `anytimeMove.perform`. A saved one bumps `drops`, so iOS gives the light\n    tap a saved move gives. If `perform` refuses (the block was ticked or\n    removed elsewhere meanwhile), the ghost fades back as on a cancel, nothing\n    is written and there's no tap. Moving back below the edge returns to a normal\n","newText":"    `anytimeMove.perform`. Only `.saved` bumps `drops`, so iOS gives the light\n    tap a saved move gives (E13). If `perform` returns `.unchanged` (the block\n    was ticked or removed elsewhere meanwhile), the ghost fades back as on a\n    cancel, nothing is written and there's no tap. Moving back below the edge returns to a normal\n"},{"oldText":"    gone (`DayTimeline.swift:488-492`, `:783-799`). The two can run in either\n    order. So `onEnded` decides \"past the top\" itself, from the eligibility\n    stored in `DragTracker` and `isPastTop(x:y:offset:width:margin:wasOver:)` with\n    `contentY(value.location.y)`, `value.location.x` and the current scroll\n","newText":"    gone (`TimelineContent`'s `isMacDragging` change handler and\n    `macDrag(for:)`'s `onEnded`). The two can run in either order. So `onEnded`\n    decides \"past the top\" itself, from the eligibility and `overAnytime`\n    stored in `DragTracker` and `isPastTop(x:y:offset:width:margin:wasOver:)`\n    with `contentY(value.location.y)`, `value.location.x` and the current scroll\n"},{"oldText":"  - **Every way a lift ends calls `onHover(nil)`** if it was over Anytime: a\n    release (over Anytime or not), a cancel, `release(unlessAmong:)` when the\n    block leaves mid-drag (`DayTimeline.swift:484-486`), the Mac's\n    `isMacDragging` reset (`:490-492`) and the timeline disappearing\n    (`onDisappear`). Without that, the strip can stay lit.\n","newText":"  - **Every way a lift ends calls `onStripHover(nil)`** if it was over\n    Anytime: a release (over Anytime or not), a cancel, `release(unlessAmong:)`\n    when the block leaves mid-drag (the `movableIDs` change handler), the Mac's\n    `isMacDragging` reset and the timeline disappearing (`onDisappear`).\n    Without that, the strip can stay lit.\n"},{"oldText":"    - **Staying:** `wasOver` is true, and it stays true until `y - offset > 8`\n      (8 pt inside the timeline) or x leaves `0...width`. That hysteresis keeps\n      a finger at the edge from flickering.\n    - `margin` defaults to 0. R2's fallback sets it to half a strip row, and\n","newText":"    - **Staying:** `wasOver` is true, and it stays true until\n      `y - offset > EdgeAutoScroll.leaveInset` (8 pt inside the timeline) or x\n      leaves `0...width`. That hysteresis keeps a finger at the edge from\n      flickering.\n    - `margin` defaults to 0. R2's fallback sets it to\n      `EdgeAutoScroll.anytimeFallbackMargin` (half a strip row), and\n"},{"oldText":"  visible. (PR 2)\n","newText":"  visible, with `.help(\"Doesn't fit before midnight\")` saying why. (PR 2)\n"},{"oldText":"  becomes `placement: .at(Double) | .append | .anytime`, and it gains\n  `origin: .drop | .action`, so a prompt opened by \"Add to …\" announces and one\n  opened by a drop doesn't (E15). Its `minutes` becomes `Int?`, nil until the\n","newText":"  becomes `placement: .at(Double) | .append | .anytime(fromAction: Bool)`, so\n  only real combinations exist: a drop on the timeline (`.at`), \"Add to …\"\n  (`.append`), and a strip drop or \"Add to … (Anytime)\". A prompt opened by an\n  action announces and one opened by a drop doesn't (E15). Its `minutes`\n  becomes `Int?`, nil until the\n"},{"oldText":"  `schedule(_:at:)`, which are animated, saved and logged like `move`. Its\n  `plan` takes `startMinute: Int?`.\n","newText":"  `makeTimed(_:at:)`, which are animated, saved and logged like `move`. Its\n  `plan` takes `startMinute: Int?`.\n  - **Saved means saved.** `commit` and `remove` return\n    `enum EditResult { case unchanged, saved, unsaved }`, not a Bool that's true\n    even when the save failed. `move`, `resize` and `toggle` map it back to their\n    Bool (`!= .unchanged`), so the timeline's existing behaviour doesn't change.\n    The new edits and `plan` hand the result to their callers. Haptics and the\n    plain announcements fire only on `.saved` (E15, E16). On `.unsaved` the\n    change stays in memory, as now, for the next save to retry.\n  - **Log lines that diagnose.** A failed save logs the operation, the block's\n    UUID, its day and the start or length, and `(error as NSError).domain` and\n    `.code`, all `privacy: .public`. It logs no titles.\n"},{"oldText":"  both tabs whether or not `anytimeTarget` is set, so the action stays on the\n  Today tab when its strip is hidden (D3). `BlockContent` offers it where\n","newText":"  both tabs, with `onStripHover` nil while the Today tab's strip is hidden, so\n  the action stays there too (D3). `BlockContent` offers it where\n"},{"oldText":"    from an `.action` drop succeeds, and the sheet's `onDismiss`\n","newText":"    from an action succeeds, and the sheet's `onDismiss`\n"},{"oldText":"    to <start> to <end>\", from the start `schedule` returns.\n  - Nothing is announced when the edit returns false.\n","newText":"    to <start> to <end>\", from the start `moveToTimeline` returns.\n  - The plain announcement needs `.saved` (E13). On `.unsaved` it adds \", not\n    saved yet\" (\"<title> moved to anytime, not saved yet\"); on `.unchanged`\n    nothing is announced.\n  - A failed \"Add to …\" or \"Add to … (Anytime)\" (a save that rolled back, or a\n    task planned meanwhile) announces \"Couldn't add <title>\". The task stays in\n    the backlog, so the same action is the retry.\n"},{"oldText":"  release over Anytime bumps `drops` (E9). An anytime → timed drop on the\n  Today tab gets the same `.sensoryFeedback(.impact(weight: .light))` on a\n  saved `schedule`, from a counter in `TodayView`. (PR 1 for the strip drop,\n","newText":"  release over Anytime bumps `drops` on `.saved` only (E9, E13). An\n  anytime → timed drop on the Today tab gets the same\n  `.sensoryFeedback(.impact(weight: .light))` on a `.saved` `makeTimed`, from a\n  counter in `TodayView`. (PR 1 for the strip drop,\n"},{"oldText":"  - `enum PlanDragKind { case task, anytimeBlock }`, the `Ghost.kind` of E6.\n  - `PlanDrop.route(_ item: PlanDragItem, droppedOn day: Date, shown: Date,\n    backlogIDs: Set<UUID>, anytimeBlockIDs: Set<UUID>, accepts: Set<PlanDragKind>)\n    -> Route`, where `Route` is `.plan(todoID)`, `.schedule(blockID)` or\n    `.ignore`. It ignores a drop for a day that isn't the one shown, a kind the\n    target doesn't take, and an id that names no backlog todo or open anytime\n    block of the shown day.\n","newText":"  - `enum PlanDragKind { case task, anytimeBlock }`, the `Ghost.kind` of E6\n    and `PlanDragItem.Source.kind` of E5.\n  - `PlanDrop.route(_ landing: Landing, shown: Date, backlogIDs: Set<UUID>,\n    anytimeBlockIDs: Set<UUID>, accepts: Set<PlanDragKind>) -> Route`, where\n    `Route` is `.plan(todoID)`, `.placeBlock(blockID)` or `.ignore(Reason)`, and\n    `Reason` is `.undecodable`, `.otherDay`, `.notAccepted` or `.staleID`. It\n    checks the payload's own kind (`item.source.kind`) against `accepts`; the\n    hover only decides which target proposes `.copy`. The handlers log the\n    reason at `.debug`, so a drop that did nothing says why.\n"},{"oldText":"    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)\n","newText":"    has the `.task` path only, and PR 2 adds `.anytimeBlock`. (PR 1, PR 2)\n- **E19: A DEBUG time-of-day launch argument, `-clockTime HH:mm`,** next to\n  `-clockOffsetDays` in `DailyPlannerApp.swift`'s `DayClock(now:)` closure. It\n  sets today's wall-clock time and lets the clock run on from there, and it\n  combines with `-clockOffsetDays`. The time-of-day manual checks name it\n  (18:05 for the evening review, 23:30 and 23:50 for late placement, 08:00 for\n  Remove), so they can be reproduced on demand. *(DX review; taste decision,\n  at the final gate: one file outside the plan's list.)* (PR 1)\n- **E20: The values the device checks may tune have one home each:**\n  `EdgeAutoScroll.leaveInset` (8 pt), `EdgeAutoScroll.anytimeFallbackMargin`\n  (half a strip row), `PlanStyle.landingTintDuration` (about 1 s),\n  `PlanStyle.hintMinimumScale` (0.85) and `PlanStyle.compactStripMaxRows`\n  (2.5, R4's fallback). Call sites read the constant. (PR 1 for the style\n  values, PR 2 for the scroll values)\n"},{"oldText":"Strip row (Plan, Today) ── system drag, kind .anytimeBlock ─┬─► timeline ─► Block.schedule(atStartMinute: s)   PR 2\n","newText":"Strip row (Plan, Today) ── system drag, kind .anytimeBlock ─┬─► timeline ─► Block.makeTimed(atStartMinute: s)   PR 2\n"},{"oldText":"\"Move to Timeline\" ────────────────────────────────────────────────────────► Block.schedule(atStartMinute: a)  PR 2\n","newText":"\"Move to Timeline\" ────────────────────────────────────────────────────────► Block.makeTimed(atStartMinute: a)  PR 2\n"},{"oldText":"- **Nil:** the payload doesn't decode (foreign bytes) → `loadTransferable`\n  fails and `perform` never runs. A stale id (planned or removed meanwhile) →\n","newText":"- **Nil:** the payload doesn't decode (foreign bytes) → `perform` gets a\n  `Landing` with a nil item; the delegate logs at `.fault` and the handler\n  cleans up (E7). A stale id (planned or removed meanwhile) →\n"},{"oldText":"  estimate and rethrows; `BlockEditing` logs it. `makeAnytime` and `schedule`\n","newText":"  estimate and rethrows; `BlockEditing` logs it. `makeAnytime` and `makeTimed`\n"},{"oldText":"  (E9, E14) and, while the strip shows, an `anytimeTarget` (E9). A saved drop\n","newText":"  (E9, E14), whose `onStripHover` is set while the strip shows (E9). A saved drop\n"},{"oldText":"| `Models/Block.swift` | 2 | `makeAnytime()`, `schedule(atStartMinute:)` (E4) |\n| `Support/PlanDragItem.swift` | 2 | Todo or block source and its doc comments (E5) |\n","newText":"| `Models/Block.swift` | 2 | `makeAnytime()`, `makeTimed(atStartMinute:)` (E4) |\n| `Support/PlanDragItem.swift` | 2 | Task or anytime-block source and its doc comments (E5) |\n"},{"oldText":"| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, Plan's open-first order, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `isTargeted` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement and origin (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13); strip-row drags, block drops (E7), `anytimeMove` and `anytimeTarget` (E9, E14) |\n","newText":"| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, Plan's open-first order, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `liftedGhost` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13); strip-row drags, block drops (E7), `anytimeMove` with `onStripHover` (E9, E14) |\n"},{"oldText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start; `makeAnytime`, `schedule` (E13) |\n| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6). PR 2: `perform` takes `PlanDragItem` (E7), `anytimeMove`, `anytimeTarget`, per-lift auto-scroll, the lift past the top edge and the Mac release (E9, E14) |\n","newText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start, `EditResult` and the log lines; `makeAnytime`, `makeTimed` (E13) |\n| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6). PR 2: `perform` takes a `Landing` (E7), `anytimeMove` with `onStripHover`, per-lift auto-scroll, the lift past the top edge and the Mac release (E9, E14) |\n"},{"oldText":"| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` and `anytimeTarget`, drop haptic (E16) |\n| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint and outline |\n","newText":"| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` with `onStripHover`, drop haptic (E16) |\n| `Views/PlanStyle.swift`, `Views/TimelineStyle.swift` | 1 | Empty-hint font, strip tint and outline, the tunable values (E20) |\n| `DailyPlannerApp.swift` | 1 | DEBUG `-clockTime HH:mm` (E19) |\n"},{"oldText":"   existing test that expects today's anytime blocks to be refused.\n","newText":"   existing test that expects today's anytime blocks to be refused. Run\n   `xcodegen generate` right after adding the new files (the project is\n   generated and git-ignored), then the focused run:\n   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests`.\n   Swift Testing filters by suite here; a single test needs its full\n   identifier.\n"},{"oldText":"   `Actions(toggle:open:)` and otherwise doesn't change. Previews: Plan's strip\n","newText":"   `Actions(toggle:open:)` and otherwise doesn't change. D10's open-first\n   order is provisional until the gate. Previews: Plan's strip\n"},{"oldText":"   strip's drop handler (E8), the pending drop's `placement` and `origin`\n","newText":"   strip's drop handler (E8), the pending drop's `placement`\n"},{"oldText":"   the macOS and iOS simulator builds (hostless tests don't compile views),\n   then the PR 1 manual checks.\n","newText":"   then the builds, since hostless tests don't compile views:\n   `xcodebuild build -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`\n   and\n   `xcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO`.\n   Then the PR 1 manual checks.\n"},{"oldText":"7. **Model, tests first:** `makeAnytime`, `schedule` (E4), the fits check (E11),\n","newText":"7. **Model, tests first** (D4 and D8 are provisional until the gate):\n   `makeAnytime`, `makeTimed` (E4), the fits check (E11),\n"},{"oldText":"   `.anytimeBlock` in `Ghost.kind` (E6), `TimelineDrop.perform` with\n   `PlanDragItem`, `PlanDayView`'s dispatch, the strip handler ignoring\n   `.block` (E8), Today's timeline drop (E7) and its haptic (E16).\n9. **Timed → anytime:** `anytimeMove` and `anytimeTarget`, eligibility and\n","newText":"   `.anytimeBlock` in `Ghost.kind` (E6), `TimelineDrop.perform` with a\n   `Landing`, `PlanDayView`'s dispatch, the strip handler ignoring\n   `.anytimeBlock` payloads (E8), Today's timeline drop (E7) and its haptic (E16).\n9. **Timed → anytime:** `anytimeMove` with `onStripHover`, eligibility and\n"},{"oldText":"   `onHover(nil)` exit and the Mac release (E9), the strip's targeted state,\n","newText":"   `onStripHover(nil)` exit and the Mac release (E9), the strip's `liftedGhost` state,\n"},{"oldText":"  shown day gives `.plan`; it gives `.ignore` for a day that isn't the one\n  shown (a decode after midnight), a todo no longer in the backlog, and a\n  target whose `accepts` lacks `.task`.\n","newText":"  shown day gives `.plan`. Each refusal asserts its exact reason, with every\n  other input valid: `.ignore(.otherDay)` for a day that isn't the one shown (a\n  decode after midnight), `.ignore(.staleID)` for a todo no longer in the\n  backlog, `.ignore(.notAccepted)` for a target whose `accepts` lacks `.task`,\n  and `.ignore(.undecodable)` for a nil item.\n"},{"oldText":"  - `schedule(atStartMinute:)` on an open anytime block sets the start and\n","newText":"  - `makeTimed(atStartMinute:)` on an open anytime block sets the start and\n"},{"oldText":"- **`PlanDropTests`:** `route` of a `.block` item for an open anytime block\n  of the shown day gives `.schedule`; it gives `.ignore` for a block of another\n  day, a block that's no longer anytime or open, a strip target (`accepts` is\n  `.task` only), and a `.todo` item on the Today tab (`accepts` is\n  `.anytimeBlock` only).\n","newText":"- **`PlanDropTests`:** `route` of an `.anytimeBlock` item for an open\n  anytime block of the shown day gives `.placeBlock`. It gives\n  `.ignore(.staleID)` for a block of another day or one that's no longer\n  anytime or open, and `.ignore(.notAccepted)` for a strip target (`accepts` is\n  `.task` only) and for a `.task` item on the Today tab (`accepts` is\n  `.anytimeBlock` only), each with its exact reason.\n"},{"oldText":"  - `.block` round-trips through the transfer representation, and so does\n    `.todo`.\n  - A bare UUID decodes as `.todo`, as before.\n","newText":"  - `.anytimeBlock` round-trips through the transfer representation, and so\n    does `.task`; each `source.kind` matches.\n  - A bare UUID decodes as `.task`, as before.\n"},{"oldText":"(macOS 15.7). To get an anytime block onto tomorrow from a fresh store: drop a\ntask on Plan Today's strip, then from 18:00 run the evening review and choose\nTomorrow for it. `-clockOffsetDays` then makes that tomorrow today.\n","newText":"(macOS 15.7). Time-of-day checks use E19's `-clockTime` (with\n`-clockOffsetDays` where a day must pass). To get an anytime block onto\ntomorrow from a fresh store: drop a task on Plan Today's strip, relaunch with\n`-clockTime 18:05`, run the evening review and choose Tomorrow for it.\nRelaunching with `-clockOffsetDays 1` then makes that tomorrow today.\n"},{"oldText":"  day, never on a done row.\n","newText":"  day (try `-clockTime 08:00` and `-clockTime 23:55`), never on a done row.\n- **Failure paths, with the Mac's Console filtered to the app's subsystem:** a\n  drop that does nothing logs its reason at debug level (E17).\n"},{"oldText":"    where dropped. At 23:30 a 2 h strip row is refused (no ghost) and stays\n    anytime, and \"Move to Timeline\" isn't offered for it (D4).\n","newText":"    where dropped. With `-clockTime 23:30` a 2 h strip row is refused (no\n    ghost) and stays anytime, and \"Move to Timeline\" isn't offered for it (D4).\n"},{"oldText":"  - Late in the day, the Mac menu shows \"Move to Timeline\" disabled for a\n    block that can't fit (E11).\n","newText":"  - With `-clockTime 23:50`, the Mac menu shows \"Move to Timeline\" disabled\n    for a block that can't fit, with the \"Doesn't fit before midnight\" help\n    text (E11).\n"},{"oldText":"    range (E9).\n","newText":"    range (E9). So does a release 4 pt inside the edge after hovering above it\n    (`overAnytime` survives the reset).\n"},{"oldText":"  block by id among the day's open anytime blocks, and `schedule` re-checks.\n","newText":"  block by id among the day's open anytime blocks, and `makeTimed` re-checks.\n"}]} -->


**Applicability.** The skill's product-type gate finds no API, CLI, SDK,
platform or docs product here; the phase runs because the scope tool counted
"action" 13 times. The honest reading: the developer is whoever implements
this plan (a coding agent in a worktree, or the owner) and whoever later
maintains the internal Swift APIs it adds. Mode: DX POLISH (override). Product
type: internal library APIs in an app.

**Step 0.**
- **0A: Persona** (from CLAUDE.md, the plan docs and the session setup; P6):

  ```
  TARGET DEVELOPER PERSONA
  ========================
  Who:       a coding agent (or the owner) implementing PR 1 or PR 2 in a fresh worktree
  Context:   starts from this plan doc and the repo; tests are hostless; XcodeGen project
  Tolerance: a long read is fine, but every ambiguity costs a wrong guess or a question
  Expects:   exact commands, named APIs, a checklist that isn't self-contradictory,
             failures that say what went wrong
  ```
- **0B: Empathy narrative.** "I open a 1,000-line plan. The Steps are clear, but
  I have to piece together which decisions matter for PR 1. I add
  `PlanDrop.swift` and the build can't find it, because XcodeGen has to run
  first and step 1 doesn't say so. The test run is the full pregate suite, up
  to 15 minutes, because no focused command is given. The manual checks ask
  for 18:00 and 23:30, and my simulator shows the morning. The accepted list at
  the end tells me 'a lifted block only tints' and, ten lines later, that it
  shows a ghost row. I build the wrong one first."
- **0C: Benchmark** (one WebSearch; no Aside):

  | Tool | Start → result | Time + evidence type | DX choice | Source |
  |------|----------------|----------------------|-----------|--------|
  | SwiftPM `swift test` | edit → green test | ~0.4 s, reported anecdote | hostless package tests | [I made Xcode's tests 60 times faster](https://hn.jakechampion.name/reader/https://justin.searls.co/posts/i-made-xcodes-tests-60-times-faster) |
  | `xcodebuild test` (hosted) | edit → green test | ~25 s, reported anecdote | app-hosted tests | [Tuist on tests](https://tuist.dev/blog/2025/03/25/tests) |
  | `-only-testing` filters | narrow the run | n/a | Swift Testing filters by suite; per-function needs the full id | [Tuist community](https://community.tuist.dev/t/tuist-test-runs-host-less-module-unit-tests-in-the-app-launch-context-xctest-crashes-at-bootstrap/993) |
  | This plan | fresh worktree → first green focused test | ~45–60 min before, ~20 min after [estimated] | hostless tests, a full pregate run | plan Steps, `.gstack/pregate.json` |

  The target is auto-decided as **the current trajectory improved**: about
  20 minutes to the first green focused test [estimated]. The build time
  isn't the plan's to change.
- **0D: Magical moment:** step 1's focused run turns green, then the "Today,
  empty" preview shows the strip and its hint without launching the app.
  Vehicle: the existing previews plus the focused test command (P5).
- **0E: Mode:** DX POLISH.
- **0F: Journey map:**

  ```
  STAGE           | DEVELOPER DOES                         | FRICTION POINTS                        | STATUS
  ----------------|----------------------------------------|----------------------------------------|--------
  1. Discover     | reads the plan's status and Steps      | 1,000 lines; superseded entries        | fixed (Start here, precedence note)
  2. Install      | adds PlanDrop.swift and its tests      | xcodegen needed before the build       | fixed (step 1)
  3. Hello World  | first green test                       | only the full 15-min suite named       | fixed (focused command)
  4. Real Usage   | builds views, previews                 | iOS and macOS build commands unnamed   | fixed (step 5)
  5. Debug        | a drop does nothing, a save fails      | no reason, `<private>` logs, success cues on failure | fixed (E13, E17)
  6. Upgrade      | none (no schema; in-process payload)   | none                                   | ok
  ```
- **0G: Confusion report:**

  ```
  FIRST-TIME DEVELOPER REPORT
  ============================
  Persona: coding agent, PR 1
  CONFUSION LOG:
  T+0:00  Reads Status, jumps to Steps. Which D/E items matter for PR 1? (fixed: Start here)
  T+0:20  Adds Support/PlanDrop.swift; build: "cannot find type" (fixed: xcodegen in step 1)
  T+0:30  Runs the pregate command; waits ~15 min (fixed: focused run)
  T+1:00  Wires "Move to Timeline" to PlanDayView's private schedule() (fixed: makeTimed / moveToTimeline)
  T+1:30  Manual R11 recipe needs 18:00; simulator says 09:12 (fixed: -clockTime)
  T+2:00  Builds "lifted block only tints" from the CEO block (fixed: precedence note)
  ```

**Dual voices.**
- **Claude subagent (DX, independent review):** completed on input
  `5a02c4ff…f8f9`. Overall about 5.5/10. One CAP4 (critical) and four CAP6s
  (high), plus API, docs and escape-hatch findings.
- **Codex says (DX, developer experience challenge):** unavailable. Its usage
  limit hadn't reset yet ("try again at 1:57 AM"), so no Codex call was made.
  This is missing coverage. `[single-model]`

```
DX DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Getting started < 5 min?          No (45–60 min)  N/A  N/A
  2. API/CLI naming guessable?         Partly (schedule ×4)  N/A  N/A
  3. Error messages actionable?        No (CAP4)       N/A  N/A
  4. Docs findable & complete?         Partly (self-contradiction)  N/A  N/A
  5. Upgrade path safe?                Yes             N/A  N/A
  6. Dev environment friction-free?    Partly (clock)  N/A  N/A
Single-voice critical: CAP4 (success cues on a failed save), resolved below.
```

**Pass 1: Getting started, 6 → 8.**
- Added the Start here pointer.
- Step 1 now runs `xcodegen generate` and the focused
  `-only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests`
  run.
- Both build commands are spelled out.
- Added a spike-results table for PR 2.

Not 10 because the plan is still long and the first build still costs minutes.

**Pass 2: API design, 6 → 8.**
- One vocabulary: `PlanDragItem.Source` and `PlanDragKind` share `task` and
  `anytimeBlock`, with `Source.kind`.
- `makeTimed` replaces the overloaded `schedule`, with `moveToTimeline` and
  `Route.placeBlock` to match.
- One `AnytimeMove` input with an optional `onStripHover` (no meaningless
  combination).
- `Ghost.minutes: Int?` with `drawingMinutes`, replacing `isEstimated`.
- `liftedGhost` replaces `isTargeted`.
- `Landing` replaces positional arguments.
- `.anytime(fromAction:)` replaces `placement` × `origin`.
- `AnytimeDrop.accepts` is now in E8.
- Not 10: the Bool returns of `makeAnytime` and `makeTimed` still pool reasons,
  following `move`.

**Pass 3: Errors (agent-ready-v1), 4 → 8.**

```
ERROR PATH MATRIX (agent-ready-v1), after the fixes
Path                               | Class      | what | fix  | recovery | code | context | trace | redaction | channel | Cap
-----------------------------------|------------|------|------|----------|------|---------|-------|-----------|---------|-----
Todo.plan(nil) save failure        | unexpected | pass | N/A* | pass     | N/A* | pass    | pass  | pass      | pass    | —
makeAnytime/makeTimed/remove save  | unexpected | pass | N/A* | pass (.unsaved, retried) | N/A* | pass (log) | pass | pass | pass (.unsaved, no success cue) | —
Drop payload decode failure        | unexpected | pass | N/A* | pass (clean-up) | pass (.undecodable) | pass | pass (.fault) | pass | N/A (async after return) | —
PlanDrop.route ignore              | validation | pass | N/A* | pass     | pass (Reason) | pass | N/A | pass | pass (silent, logged) | —
D4 refusal                         | validation | pass | pass (help text) | N/A | N/A | N/A | N/A | pass | pass | —
* internal Swift API inside an app: no caller-facing fix line; the user-facing
  surface is the announcement ("Couldn't add …", "…, not saved yet").
```

- CAP4 (resolved): a failed save no longer gives the "saved" haptic or a plain
  success announcement (E13 `EditResult`).
- CAP6 (resolved):
  - The log line carries the operation, the block id, the day, the minute and
    the error's domain and code, public.
  - A decode failure logs at `.fault` and cleans up (E7).
  - A failed Add announces "Couldn't add <title>" (E15).
- Not 10: there's no in-app error UI for a failed block save, by design
  (capture-save-error.md keeps block edits log-only).

**Pass 4: Documentation, 5 → 7.**
- **The accepted lists:** a precedence note: a later phase's entry that
  replaces an earlier one wins. Earlier blocks are immutable under /autoplan,
  so they can't be rewritten.
- **Line references:** the stale ones in E9 now name symbols.
- **Provisional decisions:** tagged in the Steps (D10 in step 2; D4 and D8 in
  step 7).
- **Why not higher:** the plan's length and remaining line references (F7 of
  the CEO voice).

**Pass 5: Upgrade path, 8 → 8.** There's no schema change, and the payload
format is visible to this process only, so no build ever reads another's bytes.
Nothing needs a migration or deprecation. No issues found.

**Pass 6: Developer environment, 6 → 8.**
- Focused test runs, named build commands, and `-clockTime` (E19) for
  reproducible time-of-day checks.
- The Console filter for the app's subsystem is in the manual checks.
- Not 10: a full hostless run still goes through `xcodebuild`, not
  `swift test`, which is a project-structure question outside this plan.

**Pass 7: Community, 5 → 5.** This is a personal project. The shared surfaces
are `docs/plans`, `docs/TODOS.md` and GitHub issues, and this plan feeds all
three. No change is warranted.

**Pass 8: DX measurement, 3 → 6.**
- The spike-results table and reproducible manual checks give PR 2's reviewer
  evidence.
- Recording the first-green and build times in the status note measures 0C's
  clock.
- Not higher: nothing is instrumented, which is fine for a personal app.

```
+====================================================================+
|              DX PLAN REVIEW — SCORECARD                             |
+====================================================================+
| Dimension            | Score  | Prior  | Trend  |
|----------------------|--------|--------|--------|
| Getting Started      |  8/10  |  6/10  |  +2 ↑  |
| API/CLI/SDK          |  8/10  |  6/10  |  +2 ↑  |
| Error Messages       |  8/10  |  4/10  |  +4 ↑  |
| Documentation        |  7/10  |  5/10  |  +2 ↑  |
| Upgrade Path         |  8/10  |  8/10  |   =    |
| Dev Environment      |  8/10  |  6/10  |  +2 ↑  |
| Community            |  5/10  |  5/10  |   =    |
| DX Measurement       |  6/10  |  3/10  |  +3 ↑  |
+--------------------------------------------------------------------+
| TTHW                 | ~20 min [est] | ~45–60 min [est] | ↑ |
| Competitive Rank     | Needs Work (bounded by the build, not the plan) |
| Magical Moment       | designed via the focused test run + previews |
| Product Type         | internal library APIs in an app             |
| Mode                 | POLISH                                      |
| Overall DX           |  7/10  |  5/10  |  +2 ↑  |
+====================================================================+
| DX PRINCIPLE COVERAGE                                               |
| Zero Friction      | covered (Start here, xcodegen, focused run)    |
| Learn by Doing     | covered (previews)                             |
| Fight Uncertainty  | covered (EditResult, Route reasons, logs)      |
| Opinionated + Escape Hatches | covered (named constants, margin)    |
| Code in Context    | covered (exact commands)                       |
| Magical Moments    | covered                                        |
| Agents Are Users   | covered (precedence note, symbol references)   |
+====================================================================+
```

```
DX IMPLEMENTATION CHECKLIST
============================
[x] Time to first green < ~20 min (Start here + focused run)
[x] Setup is one command (xcodegen generate) after adding files
[x] First run produces meaningful output (focused PlanTests/PlanDropTests)
[x] Magical moment via the focused run and the "Today, empty" preview
[x] Every new failure path meets the agent-ready contract as it applies (Pass 3)
[x] Internal API naming guessable (makeAnytime/makeTimed, task/anytimeBlock)
[x] Every parameter has a sensible default (margin 0, optional Actions)
[x] Commands are copy-paste complete (step 1, step 5)
[n/a] Upgrade guide (no schema or format migration)
[n/a] TypeScript types, free tier, community channel (personal SwiftUI app)
```

**NOT in scope (DX):**
- Moving the hostless tests to a Swift package for `swift test` speed (a
  project-structure change).
- In-app error UI for failed block saves (capture-save-error.md's decision).
- Purging every line reference (the CEO voice's F7, kept as taste).

**What already exists:**
- `-clockOffsetDays` (the pattern E19 extends).
- `BlockEditing.commit` and its logger.
- `TimelineDropDelegate` (the pattern for the strip's delegate).
- The existing previews.
- `.gstack/pregate.json` (the full verification command).

### Implementation tasks (DX)

- [ ] **T1 (P1, human: ~1h / CC: ~10min)**: BlockEditing: `EditResult`;
  success cues only on `.saved`; diagnostic log lines.
  - Surfaced by: Pass 3 CAP4 and CAP6 context.
  - Files: `Views/BlockEditing.swift`, `Views/PlanDayView.swift`,
    `Views/DayTimeline.swift`, `Views/TodayView.swift`.
  - Verify: the build, plus a failed-save check with a read-only store (code
    review if it can't be simulated).
- [ ] **T2 (P1, human: ~1h / CC: ~10min)**: DayTimeline: `overAnytime` in
  `DragTracker`, surviving the Mac reset.
  - Surfaced by: the native DX voice's API finding (the Mac's `wasOver`).
  - Files: `Views/DayTimeline.swift`.
  - Verify: the PR 2 Mac check, a release 4 pt inside the edge.
- [ ] **T3 (P1, human: ~1h / CC: ~10min)**: PlanDrop: `Route.ignore(Reason)`
  with exact-reason tests; debug-log the reason.
  - Surfaced by: Pass 2 and Pass 3.
  - Files: `Support/PlanDrop.swift`, `DailyPlannerTests/PlanDropTests.swift`.
  - Verify: `PlanDropTests`.
- [ ] **T4 (P1, human: ~30min / CC: ~5min)**: Drop delegates: log decode
  failures at `.fault` and run the clean-up (`Landing.item` nil).
  - Surfaced by: Pass 3 CAP6 trace.
  - Files: `Views/AnytimeStrip.swift`, `Views/DayTimeline.swift`.
  - Verify: code review; PR 1 drawer check.
- [ ] **T5 (P2, human: ~30min / CC: ~5min)**: DailyPlannerApp: DEBUG
  `-clockTime HH:mm` (taste, at the gate).
  - Surfaced by: Pass 1 TTHW.
  - Files: `DailyPlannerApp.swift`.
  - Verify: the R11 recipe with `-clockTime 18:05`.
- [ ] **T6 (P2, human: ~30min / CC: ~5min)**: Naming and the named
  constants: `makeTimed`, `moveToTimeline`, `placeBlock`, `Source` cases,
  `Ghost.minutes: Int?`, `liftedGhost`, `Landing`, the E20 constants.
  - Surfaced by: Pass 2, Pass 6.
  - Files: those in Files.
  - Verify: the build.

<!-- autoplan-accepted:dx -->
- E13 `EditResult` (replaces the CEO and design blocks' "Nothing is announced when the edit returns false" and "a saved release bumps `drops`"): `BlockEditing.commit` and `remove` return `.unchanged`, `.saved` or `.unsaved`; `move`, `resize` and `toggle` keep their Bool (`!= .unchanged`); haptics and plain announcements fire only on `.saved`; `.unsaved` keeps the change in memory and announces "…, not saved yet". Verify: the build and a code-review check of each success cue.
- E13 log lines: a failed save logs the operation, block UUID, day, start or length, and the NSError domain and code, all `privacy: .public`, no titles. Verify: code review.
- E7/E8 `Landing { item: PlanDragItem?, minute, day }` (replaces the CEO block's `perform(PlanDragItem, Date)` and `(PlanDragItem, Double, Date)`): a nil item means the payload didn't decode; the delegate logs at `.fault` and the handler clears `dragged` and restores the drawer. `AnytimeDrop` carries `accepts`. Verify: code review and the PR 1 drawer check.
- E17 `Route` is `.plan`, `.placeBlock` or `.ignore(Reason)` with `.undecodable`, `.otherDay`, `.notAccepted`, `.staleID`; it checks `item.source.kind` against `accepts`; handlers debug-log the reason; `PlanDropTests` asserts each exact reason with every other input valid (replaces the CEO block's `.schedule` and bare `.ignore`). Verify: `PlanDropTests`.
- E9 one input (replaces the design block's `AnytimeTarget.onHover` and `onHover(nil)`): `DayTimeline.anytimeMove: AnytimeMove?` with `allows`, `perform -> EditResult` and `onStripHover: ((TimelineDrop.Ghost?) -> Void)?`; nil `onStripHover` means action only. `TimelineContent.DragTracker` holds `overAnytime`, which the Mac's reset doesn't clear before `onEnded` reads it; the next `.began` clears it. Verify: the PR 2 Mac 4-pt check.
- Naming (replaces the CEO block's `schedule`, `Source { todo, block }`, `Ghost.isEstimated` and `PendingDrop.origin`, and the design block's `isTargeted`): `Block.makeTimed(atStartMinute:)`, `BlockEditing.makeTimed(_:at:)`, `Actions.moveToTimeline`, `Source { task, anytimeBlock }` with `kind`, `Ghost.minutes: Int?` with `drawingMinutes`, `AnytimeStrip.liftedGhost`, `PendingDrop.placement` `.at | .append | .anytime(fromAction:)`. Verify: the build.
- E15: a failed "Add to …" or "Add to … (Anytime)" announces "Couldn't add <title>" at high priority. Verify: the PR 1 VoiceOver checks.
- E11: the disabled Mac "Move to Timeline" carries `.help("Doesn't fit before midnight")`. Verify: the PR 2 late-day check.
- E20: `EdgeAutoScroll.leaveInset`, `EdgeAutoScroll.anytimeFallbackMargin`, `PlanStyle.landingTintDuration`, `PlanStyle.hintMinimumScale`, `PlanStyle.compactStripMaxRows`; call sites read them. Verify: code review.
- Steps: step 1 runs `xcodegen generate` after adding files and the focused `-only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests` run; step 5 names the macOS and iOS simulator build commands; steps 2 and 7 are tagged provisional (D10; D4 and D8); the status note gains Start here, a precedence rule for the accepted blocks, and a spike-results table for PR 2. Verify: the Steps and status text.
- (Taste, provisional until the final gate) E19: DEBUG `-clockTime HH:mm` in `DailyPlannerApp.swift`, combining with `-clockOffsetDays`; the time-of-day manual checks name it. Verify: the R11 recipe and the late-day checks.
<!-- /autoplan-accepted:dx -->

### Phase 3: Eng review

Reviewed input: the eng snapshot of the Implementation section (sha256
`9570aa89…`, 79,343 bytes). Methodology: `plan-eng-review` SKILL.md plus
`sections/review-sections.md`, read through EOF in four ranges (1–600,
601–1200, 1201–1800, 1801–2109 of 2109 lines). Scope gate: the plan target
(/autoplan). Mode: FULL_REVIEW (scope accepted as-is). Prior learning applied:
hostless-tests-skip-views (confidence 9/10, from 2026-11-11): step 5 already
builds both platforms, since hostless tests don't compile views.

Baseline edits for the first eng run (history: superseded by the eng rerun after the gate; kept verbatim with its original source SHA):

````text
<!-- autoplan-baseline-edits:eng {"sourceSha256":"deb80ebebc8aa4001dba04a7a1d3df58190ed37685936241c86fbcea702874a8","replacements":[{"oldText":"TODO lines. They come in phase blocks (CEO, then design, then DX). Where a\n","newText":"TODO lines. They come in phase blocks (CEO, then design, then DX, then eng). Where a\n"},{"oldText":"(a DEBUG time-of-day launch argument, E19) also waits for the gate.\n","newText":"(a DEBUG time-of-day launch argument, E19) also waits for the gate, and so\ndo the eng review's: PR 1 keeps the drag vocabulary (`PlanDragKind`,\n`Ghost.kind`), and anytime → timed keeps the first line at or after now.\n"},{"oldText":"**Start here (PR 1):** read D1–D5, D12–D14, E2, E3, E6, E8, E12, E15–E17 and\nE19, then Steps 1–5. Step 1's focused test run is the first green.\n","newText":"**Start here (PR 1):** read D1–D5, D12–D14, E2, E3, E6–E8, E12, E13, E15–E17,\nE19 and E21, then Steps 1–5. Step 1's focused test run is the first green.\n"},{"oldText":"  order. Plan can't act on done rows, and since Plan never ticks, nothing jumps.\n","newText":"  order, from `Block.anytime(on:from:openFirst: true)` in Models, so a hostless\n  test pins it. Plan can't act on done rows, and since Plan never ticks, nothing jumps.\n"},{"oldText":"  scrolls to the new row (a `ScrollViewReader` keyed by the block id). The row\n","newText":"  scrolls to the new row (`.scrollPosition(id:)` on the strip's one\n  `ScrollView`, E8). The row\n"},{"oldText":"  `allows`'s (`:77-79`), since the strip passes one too. (PR 1)\n","newText":"  `allows`'s (`:77-79`), since the strip passes one too. The anytime branch\n  comes after the check that now is on today (`TimelineGeometry.minuteIfToday`\n  isn't nil): with `clock.today` stale after midnight, yesterday's anytime\n  block stays unremovable, so it still reaches review. (PR 1)\n"},{"oldText":"  minute and the day captured in `performDrop`. A nil `item` means the payload\n","newText":"  minute and the day captured in `performDrop`. `Landing` lives in\n  `Support/PlanDrop.swift` (E17), `nonisolated` and `Sendable` like\n  `PlanDragItem`: it's built in `loadTransferable`'s completion, and the\n  project defaults to MainActor isolation. A nil `item` means the payload\n"},{"oldText":"  The routing itself is `PlanDrop.route` (E17). (PR 2)\n","newText":"  The routing itself is `PlanDrop.route` (E17). (PR 1 for `Landing`, the\n  timeline's `perform` and the decode-failure clean-up, which today leaves the\n  drawer down, `DayTimeline.swift:902`; PR 2 for blocks and the Today tab)\n"},{"oldText":"    `accepts: Set<PlanDragKind>` (`[.task]`, E6) and\n    `perform: @MainActor (Landing) -> Void` (E7). The day is the one shown,\n","newText":"    `accepts: Set<PlanDragKind>` (`[.task]`, E6), `day: Date` (the day shown)\n    and `perform: @MainActor (Landing) -> Void` (E7). The day is\n"},{"oldText":"    `moveToTimeline: ((Block) -> Int?)?` adds \"Move to Timeline\" and returns the\n    start the block landed on (nil if refused or unsaved), so the row can\n    announce it (E15).\n","newText":"    `moveToTimeline: ((Block) -> (start: Int, result: EditResult)?)?` adds\n    \"Move to Timeline\" and returns where the block landed and whether it\n    saved, so the row can announce it (E15). Nil means refused: whether it\n    fits is computed again when the action runs, not only when the menu was\n    drawn, and a refusal announces \"Doesn't fit before midnight\".\n"},{"oldText":"  height.\n","newText":"  height.\n\n  The rows always sit in one `ScrollView` (`.scrollBounceBehavior(.basedOnSize)`,\n  its height capped by the row count), not a `VStack` that becomes a\n  `ScrollView` at the overflow threshold (`AnytimeStrip.swift:65-69`), so a\n  fourth row doesn't swap the container and reset row identity. The landing\n  (D13) uses `.scrollPosition(id:)`. `landingID` and its timer belong to the\n  parent (`PlanDayView`, and `TodayView` in PR 2), passed in as\n  `landing: UUID?`.\n"},{"oldText":"    `onEnded` still reads what was drawn. The next `.began` clears it.\n","newText":"    `onEnded` still reads what was drawn. The next `.began` clears it. The\n    eligibility and `overAnytime` are keyed to the lifted block's id, as\n    `tracker.start` is, so a rebuild for another block doesn't read them. The\n    tracker doesn't redraw the timeline, so the one function that sets\n    `overAnytime` also sets a `@State` copy, which fades the ghost and hides\n    the pill.\n"},{"oldText":"    still holds, checked again on entering that state. Every call site passes\n","newText":"    still holds, checked again on entering that state. `DragPhase.changed`\n    and `.ended` carry the pointer's `CGPoint`, not just its y (iOS's\n    `BlockHoldDrag` and the Mac's `macDrag` both have it), and\n    `TimelineContent` keeps its width in the tracker (`onGeometryChange`).\n    Every call site passes\n"},{"oldText":"    Without that, the strip can stay lit.\n","newText":"    Without that, the strip can stay lit. The call goes in two places: the\n    existing `onChange(of: preview != nil)` handler, which all of them but\n    `onDisappear` pass through, and `onDisappear`. The tracker's\n    `overAnytime` itself survives for `onEnded`.\n"},{"oldText":"    edge still scrolls, at full speed at the edge itself.\n","newText":"    edge still scrolls, at full speed at the edge itself.\n  - `isPaused: Bool`, set while the lift is over Anytime, makes the velocity\n    0 everywhere. Without it, the 8 pt band where the strip stays lit scrolls\n    at about 500–600 pt/s [measured: `EdgeAutoScroll.swift:146`,\n    600 × ((44 − y) / 44)²], so the grid races under a lit strip.\n"},{"oldText":"  of now's minute on today, and nil on later days. That way `PlanDayView`,\n","newText":"  of now's minute on today, read when the block is placed (after any\n  estimate prompt, as `PlanDayView.swift:303-307` does now), and nil on later\n  days. That way `PlanDayView`,\n"},{"oldText":"  delegate then proposes `.forbidden` with no ghost. VoiceOver omits the row's\n","newText":"  delegate then proposes `.forbidden` with no ghost. `perform` computes it\n  again, and a drop that no longer fits (the minute rolled over between hover\n  and drop) is ignored with a debug log line saying so. VoiceOver omits the row's\n"},{"oldText":"  visible, with `.help(\"Doesn't fit before midnight\")` saying why. (PR 2)\n","newText":"  visible, with `.help(\"Doesn't fit before midnight\")` saying why. If macOS\n  doesn't show help on a disabled menu item, the reason goes in the title.\n  (PR 2)\n"},{"oldText":"    change stays in memory, as now, for the next save to retry.\n","newText":"    change stays in memory, as now, for the next save to retry.\n  - `plan` returns the created block's id with its result, for the landing\n    (D13). `BlockRemoval.perform` returns `EditResult` too, on the strip and\n    the timeline, and `BlockContent`'s remove maps it, so Remove can say\n    \", not saved yet\" (E15).\n"},{"oldText":"    and `PlanDragItem.Source.kind` of E5.\n","newText":"    and `PlanDragItem.Source.kind` of E5.\n  - `Landing` (E7). `PlanDragKind`, `Landing`, `PlanDrop`, `Route` and\n    `Reason` are `nonisolated` and `Sendable`.\n"},{"oldText":"    checks the payload's own kind (`item.source.kind`) against `accepts`; the\n","newText":"    compares days by their start of day. It checks the payload's own kind (`item.source.kind`) against `accepts`; the\n"},{"oldText":"  Remove), so they can be reproduced on demand. *(DX review; taste decision,\n","newText":"  Remove), so they can be reproduced on demand. It's not for midnight\n  checks: the shifted midnight posts no `NSCalendarDayChanged`, so those use\n  `-clockOffsetDays` and a relaunch. *(DX review; taste decision,\n"},{"oldText":"  calendar session's `CapacityBar` file stays untouched. (PR 1)\n","newText":"  calendar session's `CapacityBar` file stays untouched. (PR 1)\n- **E21: The review session lets go of removed blocks.** `ReviewSession`\n  keeps strong `Block` references for rows marked done (`watches`,\n  `Review.swift:206`) and reads `outcomeRaw` again after a failed finish.\n  With D5, an anytime block marked done in the evening review can be removed\n  on Plan Today while `PlanView` keeps the session. The session drops\n  `markedDone`, `watches` and draft entries whose ids are no longer among\n  the day's review blocks before it reads them. *(Eng review.)* (PR 1)\n"},{"oldText":"| `Models/Block.swift` | 2 | `makeAnytime()`, `makeTimed(atStartMinute:)` (E4) |\n","newText":"| `Models/Review.swift` | 1 | The review session drops state for removed blocks (E21) |\n| `Models/Block.swift` | 1, 2 | PR 1: `anytime(on:from:openFirst:)` (D10). PR 2: `makeAnytime()`, `makeTimed(atStartMinute:)` (E4) |\n"},{"oldText":"| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPastTop(x:y:offset:width:margin:wasOver:)` (E10) |\n","newText":"| `Support/EdgeAutoScroll.swift` | 2 | `stopsPastTop`, `isPaused`, `isPastTop(x:y:offset:width:margin:wasOver:)` (E10) |\n"},{"oldText":"| `Support/PlanDrop.swift` (new) | 1, 2 | `PlanDragKind`, `PlanDrop.route` (E6, E17) |\n| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, Plan's open-first order, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `liftedGhost` |\n","newText":"| `Support/PlanDrop.swift` (new) | 1, 2 | `PlanDragKind`, `Landing`, `PlanDrop.route` (E6, E7, E17) |\n| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, one `ScrollView` for the rows, the landing scroll and tint (E8, D10–D13); drag source, Move to Timeline, `liftedGhost` |\n"},{"oldText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start, `EditResult` and the log lines; `makeAnytime`, `makeTimed` (E13) |\n| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6). PR 2: `perform` takes a `Landing` (E7), `anytimeMove` with `onStripHover`, per-lift auto-scroll, the lift past the top edge and the Mac release (E9, E14) |\n| `Views/BlockView.swift` | 1, 2 | PR 1: `BlockRemoval`'s and its `allows`'s doc comments (E3). PR 2: \"Move to Anytime\" action and Mac menu item (E14) |\n| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` with `onStripHover`, drop haptic (E16) |\n","newText":"| `Views/BlockEditing.swift` | 1, 2 | `plan` with an optional start, returning the new block's id, `EditResult` and the log lines; `makeAnytime`, `makeTimed` (E13) |\n| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6), `perform` takes a `Landing` (E7). PR 2: `DragPhase` with a point and the timeline's width, `anytimeMove` with `onStripHover`, per-lift auto-scroll paused over Anytime, the lift past the top edge and the Mac release (E9, E10, E14) |\n| `Views/BlockView.swift` | 1, 2 | PR 1: `BlockRemoval`'s and its `allows`'s doc comments (E3), `perform` returning `EditResult` (E13). PR 2: \"Move to Anytime\" action and Mac menu item (E14) |\n| `Views/TodayView.swift` | 2 | Strip-row drags, timeline drop, `anytimeMove` with `onStripHover`, the strip's landing (D13), drop haptic (E16) |\n"},{"oldText":"   (E3), and `Support/PlanDrop.swift` with the `.task` route (E17). Update the\n","newText":"   (E3), `Block.anytime(on:from:openFirst:)` (D10), the review session's\n   clean-up (E21), and `Support/PlanDrop.swift` with `Landing` and the `.task`\n   route (E7, E17). Update the\n"},{"oldText":"   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests`.\n","newText":"   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests -only-testing:DailyPlannerTests/ReviewTests -only-testing:DailyPlannerTests/TodayBlocksTests`.\n"},{"oldText":"   `Actions(toggle:open:)` and otherwise doesn't change. D10's open-first\n","newText":"   `Actions(toggle:open:)` and otherwise doesn't change; its rows now sit in\n   the strip's one `ScrollView` (E8), which looks the same. D10's open-first\n"},{"oldText":"   strip's drop handler (E8), the pending drop's `placement`\n   (E12), \"Add to … (Anytime)\" with the estimate prompt (D6), the Add\n","newText":"   strip's drop handler (E8), the timeline's `perform` with a `Landing` (E7),\n   the pending drop's `placement` (E12), \"Add to … (Anytime)\" with the estimate prompt (D6), the Add\n"},{"oldText":"   `xcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO`.\n","newText":"   `xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`\n   (generic, so it doesn't depend on which simulators are installed).\n"},{"oldText":"6. **Spike (throwaway, not merged)** on the iPhone 17 Pro simulator and the\n   Mac:\n","newText":"6. **Spike (throwaway, not merged)** on an iPhone simulator (iPhone 18 Pro\n   or iPhone 17, iOS 27.2) and the Mac:\n"},{"oldText":"   `EdgeAutoScroll.stopsPastTop` and `isPastTop(x:y:offset:width:margin:wasOver:)`\n   (E10), placement in `BlockDrag` (E11), and `PlanDrop.route`'s\n","newText":"   `EdgeAutoScroll.stopsPastTop`, `isPaused` and\n   `isPastTop(x:y:offset:width:margin:wasOver:)` (E10), placement in `BlockDrag` (E11), and `PlanDrop.route`'s\n"},{"oldText":"   `.anytimeBlock` in `Ghost.kind` (E6), `TimelineDrop.perform` with a\n   `Landing`, `PlanDayView`'s dispatch, the strip handler ignoring\n","newText":"   `.anytimeBlock` in `Ghost.kind` (E6), `PlanDayView`'s block dispatch from\n   the `Landing` (E7), the strip handler ignoring\n"},{"oldText":"   auto-scroll decided at `.began`, the lift past the top edge, every\n   `onStripHover(nil)` exit and the Mac release (E9), the strip's `liftedGhost` state,\n","newText":"   auto-scroll decided at `.began`, `DragPhase` with a point and the\n   timeline's width, the lift past the top edge, auto-scroll paused over\n   Anytime (E10), the `onStripHover(nil)` exits and the Mac release (E9), the strip's `liftedGhost` state,\n"},{"oldText":"    Tomorrow's is, as now.\n","newText":"    Tomorrow's is, as now.\n  - With `now` on the next day and `today` still the old day (a stale clock),\n    today's open anytime block isn't removable (E3).\n  - `plan(startMinute: nil)` for a day before today returns nil.\n"},{"oldText":"  - Update `removeOnTodayTakesOnlyABlockThatHasntStarted`: its anytime case\n    flips to removable.\n","newText":"  - Update `removeOnTodayTakesOnlyABlockThatHasntStarted`: `anytime` moves\n    from the refused loop to the removable assertions, a done anytime block\n    on today joins the refused loop, and the final count drops by one.\n"},{"oldText":"  creation path).\n","newText":"  creation path). `anytime(on:from:openFirst: true)` lists open rows before\n  done ones, each group in backlog order; without it the order is pure\n  backlog order (D10).\n- **`ReviewTests`:** after a block marked done leaves the review's blocks\n  (removed on Plan), the session's `markedDone` and draft no longer hold its\n  id, and a failed finish watches only blocks still there (E21).\n"},{"oldText":"  and `.ignore(.undecodable)` for a nil item.\n","newText":"  and `.ignore(.undecodable)` for a nil item. A `shown` day and a\n  `landing.day` that aren't at midnight still match (E17).\n"},{"oldText":"    60 min). 1380 with 60 min is fine.\n","newText":"    60 min). 1380 with 60 min is fine. A corrupt `plannedMinutes` (0, or\n    huge) follows `BlockLength`'s rule.\n  - `remaining` counts an under-way block made anytime in full (R8).\n"},{"oldText":"  `.anytimeBlock` only), each with its exact reason.\n","newText":"  `.anytimeBlock` only), each with its exact reason. An `.anytimeBlock` id\n  that names only a backlog todo, and a `.task` id that names only an anytime\n  block, each give `.ignore(.staleID)`.\n"},{"oldText":"  - `block:` followed by junk throws, and so does `block:` with nothing after.\n","newText":"  - `block:` followed by junk throws, and so does `block:` with nothing after.\n    So do `BLOCK:<uuid>`, `block: <uuid>` and `block:block:<uuid>`.\n"},{"oldText":"    `fullSpeedAtTheEdgeAndPastIt` still passes).\n","newText":"    `fullSpeedAtTheEdgeAndPastIt` still passes).\n  - With `isPaused`, the velocity is 0 everywhere, including y 0…8 inside the\n    top edge. With `stopsPastTop` and a margin of 22, nothing scrolls between\n    the edge and −22.\n"},{"oldText":"  a block that fits.\n","newText":"  a block that fits, including one that fits exactly\n  (`earliest == 1440 − minutes`).\n"},{"oldText":"On the iPhone 17 Pro and iPad Pro 13\" simulators (iOS 26) and the Mac\n(macOS 15.7). Time-of-day checks use E19's `-clockTime` (with\n","newText":"On the iPhone 18 Pro (or iPhone 17) and iPad Pro 13-inch (M5) simulators\n(iOS 27.2) and the Mac (macOS 26.6; the app targets macOS 15). Time-of-day checks use E19's `-clockTime` (with\n"},{"oldText":"  with Remove from Today (or Tomorrow), with no VoiceOver needed.\n","newText":"  with Remove from Today (or Tomorrow), with no VoiceOver needed.\n- **Review, then Remove (E21):** in the evening review, Mark as Done an\n  anytime row, Skip to Plan, Remove that row on Plan Today, go back to Review\n  and Finish. No crash, and the row is gone from the review.\n"},{"oldText":"    text (E11).\n","newText":"    text (E11), or the reason in the title if the help doesn't show.\n  - Open a row's Mac menu just before the block stops fitting and choose\n    \"Move to Timeline\" just after: it's refused, and \"Doesn't fit before\n    midnight\" is announced (E8).\n"},{"oldText":"    (E10's hysteresis).\n","newText":"    (E10's hysteresis).\n  - Scrolled to mid-day, light the strip, then rest the lift 4 pt inside the\n    edge: the grid doesn't scroll while the strip is lit (E10's pause).\n"},{"oldText":"  - Backlog → timeline drops.\n","newText":"  - Backlog → timeline drops, and an unestimated task's timeline ghost keeps\n    its current height (`drawingMinutes`, E6).\n"},{"oldText":"    and widens `plan`'s signature.\n  - `DayTimeline` in PR 1 changes in two small places: `TodoGhost` becomes\n    internal with an optional length label, and `Ghost` gains `kind`. `TodayView` and `DayTimeline` in PR 2 may also be touched by\n","newText":"    and widens `plan`'s signature. E21 adds a clean-up to `ReviewSession`\n    in `Models/Review.swift`, the review session's file.\n  - `DayTimeline` in PR 1 changes in three small places: `TodoGhost` becomes\n    internal with an optional length label, `Ghost` gains `kind`, and\n    `perform` takes a `Landing`. `TodayView` and `DayTimeline` in PR 2 may also be touched by\n"},{"oldText":"  lists these hunks.\n","newText":"  lists these hunks. After a rebase, check that `CapacityBar` still sets no\n  VoiceOver sort priority of its own (E18).\n"},{"oldText":"  iPhone 17 Pro at default text size in that worst case. The design review's\n","newText":"  iPhone 18 Pro (or iPhone 17) at default text size in that worst case. The design review's\n"},{"oldText":"  (or sent to anytime) and then removed. If review history matters, record the\n  miss on the block independently of where it sits now (plan-today D9).\"\n","newText":"  (or sent to anytime) and then removed. Move to Anytime then Remove works\n  at any hour, even at 23:59 when no later time is left. If review history\n  matters, record the miss on the block independently of where it sits now\n  (plan-today D9).\"\n"}]} -->
````

#### Step 0: Scope Challenge

**What already exists, per sub-problem:**

| Sub-problem | Existing code | Reuse |
| --- | --- | --- |
| Create an anytime block | `Todo.plan` (`DailyPlanner/Models/Plan.swift:31`), takes `startMinute: Int` | Widen to `Int?` (E2) |
| Remove from Plan | `Block.isRemovableFromPlan` / `removeFromPlan` (`Plan.swift:88-113`) | One guard (E3) |
| Strip view | `AnytimeStrip` (`Views/AnytimeStrip.swift`), Today only | Extend with `Actions` (E8) |
| Drop payload | `PlanDragItem` (`Support/PlanDragItem.swift:19`), private UTType | Add a block source (E5) |
| Drop target | `TimelineDrop` + `TimelineDropDelegate` (`Views/DayTimeline.swift:61`, `:863`) | Same pattern for the strip |
| Placement | `BlockDrag.placementBounds` and `PlanDayView.startMinute` | Move into `BlockDrag` (E11) |
| Edge scroll | `EdgeAutoScroll` (`Support/EdgeAutoScroll.swift`) | Add `stopsPastTop`, `isPaused`, `isPastTop` (E10) |
| Lift | `BlockLift`, `TimelineContent.DragTracker`, `macDrag` | Extend (E9) |
| Edits and saves | `BlockEditing` (`Views/BlockEditing.swift`) | `EditResult` (E13) |

**Minimum change:** PR 1 alone closes the stuck block (plan-tomorrow R11) and
TODOS items 1 and 2; PR 2 is item 3. The CEO phase's user challenge (gate PR
2's drags on use) is the only cut on the table, and it waits for the gate.

**Complexity check:** 17 source files [counted from Files], 7 test files
(`PlanDropTests` new), 2 docs; new types: `PlanDragKind`, `Landing`,
`PlanDrop`/`Route`/`Reason`, `AnytimeDrop`, `AnytimeDropDelegate`,
`AnytimeStrip.Actions`, `AnytimeMove`, `EditResult`. That trips the gate (8+
files, 2+ new types).

- Feature cuts: none. /autoplan never reduces scope (P2); the drag cut stays
  the CEO user challenge.
- Structure (`plan-eng-review-structure`, auto-decided → Original
  arrangement). The smaller arrangement folds `AnytimeDrop` into
  `TimelineDrop` (one target type with two delegates). It saves a type but
  mixes the timeline's minute, ghost and placement with a target that has
  none, so a strip change would read timeline fields. The original keeps one
  owner per target.
- Scope record: feature answers: none (P2); structure: A Original arrangement
  (auto-decided); accepted scope: the plan as amended below; pending
  remedies: none.

**Search check:** no new infrastructure or concurrency pattern. The drop and
lift patterns exist in the repo (#36, today-block-drag). The one new
built-in, `.scrollPosition(id:)`, is [Layer 1] (iOS 17, macOS 14; the targets
are iOS 26 and macOS 15, `project.yml:10-11`). No web search was needed.

**TODOS cross-reference:** `docs/TODOS.md:33`, `:34` and `:82` are this
plan's three items. Nothing there blocks it. The Mac's top-edge auto-scroll
during a system drag and Undo stay open, as Not in this slice says.

**Distribution:** no new artifact; the app ships as before.

**Premise table:**

| # | Premise | Receipt | Verdict |
| --- | --- | --- | --- |
| 1 | Today's anytime blocks are refused by Remove | `DailyPlanner/Models/Plan.swift:109` | true |
| 2 | `Todo.plan` can't create an anytime block | `DailyPlanner/Models/Plan.swift:31` | true |
| 3 | `Block.move` doesn't check now | `DailyPlanner/Models/Block.swift:122` | true |
| 4 | A decode failure on the timeline leaves the drawer down | `DailyPlanner/Views/DayTimeline.swift:902` | true |
| 5 | `DragTracker` changes don't redraw the timeline | `DailyPlanner/Views/DayTimeline.swift:324` | true |
| 6 | iOS drag phases carry only y | `DailyPlanner/Views/DayTimeline.swift:915` | true |
| 7 | The strip swaps `VStack` for `ScrollView` at overflow | `DailyPlanner/Views/AnytimeStrip.swift:65` | true |
| 8 | `ReviewSession` holds strong `Block` references | `DailyPlanner/Models/Review.swift:206` | true |
| 9 | Auto-scroll is about 500 pt/s at 4 pt inside the edge | `DailyPlanner/Support/EdgeAutoScroll.swift:146` | true |
| 10 | The project defaults to MainActor isolation | `project.yml:12` | true |
| 11 | `BlockRemoval.perform` returns a Bool | `DailyPlanner/Views/BlockView.swift:84` | true |
| 12 | An "iPhone 17 Pro" simulator is installed | `docs/plans/anytime-blocks.md:739` | false, corrected |
| 13 | The test Mac runs macOS 15.7 | `docs/plans/anytime-blocks.md:884` | false, corrected |
| 14 | `DayClock` refreshes on `NSCalendarDayChanged` | `DailyPlanner/Support/DayClock.swift:46` | true |

- REALITY: premise-table pass 14 premises, 12 true and 2 false and corrected (12, 13), unverified=0 `DailyPlanner/Models/Plan.swift:109`
- REALITY: already-done pass origin/main @ 9d97e15 equals the base; no commit since 2026-11-13 adds anytime work, and Remove still refuses today's anytime blocks `DailyPlanner/Models/Plan.swift:109`
- REALITY: surface-check finding `-destination 'platform=iOS Simulator,name=iPhone 17 Pro'` matches no installed simulator (iOS 27.2 has iPhone 18 Pro and iPhone 17); step 5 now uses `generic/platform=iOS Simulator`; `-only-testing` checked against `xcodebuild -help`, `-clockOffsetDays` exists `docs/plans/anytime-blocks.md:739`
- REALITY: binding-decisions pass no logged branch decisions; D1–D5 are the user's answers and no eng change reverses one `docs/plans/anytime-blocks.md:94`
- REALITY: numbers finding 500–600 pt/s [measured: `DailyPlanner/Support/EdgeAutoScroll.swift:146`], 44 pt zone [measured: `DailyPlanner/Support/EdgeAutoScroll.swift:30`], 900 s pregate timeout [measured: `.gstack/pregate.json:16`], 15 min build [re-measure before gate], ~325 pt of grid [estimated], device and OS versions corrected to iOS 27.2 and macOS 26.6 [measured: simctl, sw_vers] `docs/plans/anytime-blocks.md:884`
- REALITY: deferred-asks pass no linked issue (`gh issue list --search anytime` is empty); all three TODOS items are planned `docs/TODOS.md:33`
- REALITY: pr-count pass no ship-policy, so one PR per wave is the default; E1's two PRs state their queue cost `docs/plans/anytime-blocks.md:238`

`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=0 verdict=complete`

**Scope Challenge findings:** the surface-check and numbers rows (device names
and versions), fixed mechanically. Result: scope accepted as-is.

#### Step 0.5: Dual voices

**Claude SUBAGENT (eng, independent review):** completed; INPUT `eng
9570aa89…` matches the snapshot. 17 findings, none blocking. Medium-High: #1
auto-scroll keeps running under a lit strip. Medium: #2 `overAnytime` never
redraws, #3 `moveToTimeline` hides the unsaved case, #4 the removal guard
needs now-is-today first, #5 the fits state goes stale, #6 `Landing` belongs
in Support (PR 1) and must be `nonisolated`, #7 iOS has no x for `isPastTop`,
#8 open-first order is untested view code, #9 the landing scroll is fragile,
#10 removal can delete blocks the review session holds. Low-Medium: #11 Mac
state not keyed to the block, scattered unlight exits. Low: #12 unlisted
changes (`BlockRemoval.perform`, `AnytimeDrop.day`), #13 day comparison,
#14 `-clockTime` and midnight, #15 `.help` on a disabled item, #16 stale
signatures in the accepted blocks, #17 the D8 × D5 path in the TODO. Plus
missing tests and a performance note.

**Codex (eng, architecture challenge):** unavailable. The CLI refused for the
account's usage limit ("try again at 1:57 AM"; `MODEL_QUOTA_EXHAUSTED`), and no
Codex call ran. Missing Codex coverage.

**Outside voice, user-directed substitute:** at the user's instruction ("run
the review through a sonnet subagent, if codex is not available", relayed by
the starting session), the same prompt Codex would have received went to a
Claude Sonnet subagent (Plan type, read-only). It is a second in-host model,
not an external provider, so it doesn't count as Codex coverage. It reviewed
the eng snapshot, before this phase's amendments.

```
OUTSIDE VOICE (Claude subagent, Sonnet):
════════════════════════════════════════════════════════════
1. High: PlanDrop.route (Support, hostless-tested) takes a Landing that the plan
   defines in the Views layer (E7, E17, Files). project.yml compiles only Models
   and Support into the hostless test target, so PlanDropTests won't compile.
   Recommendation: move Landing (and the route's input vocabulary) into
   Support/PlanDrop.swift and list it in Files.
2. Medium: Step 1's "update the existing test" is under-specified;
   removeOnTodayTakesOnlyABlockThatHasntStarted mixes cases. Recommendation:
   list the exact assertions to change, and test that a done anytime block on
   today stays unremovable.
3. Medium: D5 + D8 make "Move to Anytime, then Remove" a two-tap way for a miss
   to vanish before review; R8 inflates today's planned total. Recommendation:
   keep the gate's taste call but show this cost; if D8 stays, record the miss
   before makeAnytime or removeFromPlan runs on a missed block.
4. Medium: R10 accepted without closing it; anytime → timed can land exactly on
   now, neither removable nor missed. Recommendation: make earliest strictly
   after now's minute for anytime → timed.
5. Medium: earliest is captured at drop time, so a block can land before now
   after a long estimate prompt. Recommendation: recompute earliest from
   clock.currentDate in the prompt's confirm path.
6. Medium: five separately maintained onStripHover(nil) exits will drift.
   Recommendation: one endLift helper; keep S2 as a hard gate with the Move to
   Anytime fallback.
7. Low: Ghost.minutes: Int? and drawingMinutes change timeline code in PR 1.
   Recommendation: check the timeline ghost height doesn't regress; add a
   preview.
8. Low: E18's 24×60+2.5 priority; nothing checks CapacityBar has no priority of
   its own after the calendar merge. Recommendation: add it to R1's rebase notes.
9. Low: PR 1 ships the whole drag vocabulary (Ghost.kind, PlanDragKind,
   Landing) ahead of any user. Recommendation: only the .task plumbing in PR 1;
   Ghost.kind and PlanDragKind in PR 2.
VERDICT: FINDINGS
════════════════════════════════════════════════════════════
```
(The subagent's report, condensed to its findings and recommendations; every
finding and recommendation is kept.)

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude (native)              Sonnet (outside sub)        Consensus
  1. Architecture sound?               Yes, gaps #2 #6 #7           Mostly; Landing layer (1)   CONFIRMED: Landing belongs in Support
  2. Test coverage sufficient?         No (test list)               No (2, 7)                   CONFIRMED: gaps, added
  3. Perf risks + budget/bench named?  Low; scroll band (#1)        not raised                  N/A (single voice)
  4. Security threats covered?         Yes, none new                not raised                  N/A (single voice)
  5. Error paths handled?              No (#3 #4 #10)               Partly (4, 5)               CONFIRMED: gaps; specifics differ
  6. Deployment risk manageable?       Yes (spikes first)           Yes; PR 1 too wide (9)      DISAGREE on PR 1's contents → taste
CONFIRMED = native + outside agree. Codex coverage: N/A (unavailable). The outside column is a Claude Sonnet substitute.
Single-voice critical findings: none (no Critical severity from either voice).
```

**Cross-model dispositions:**
- Both voices, applied: `Landing` in `Support/PlanDrop.swift` (native #6,
  Sonnet 1); one unlight funnel, `onChange(of: preview != nil)` plus
  `onDisappear` (native #11, Sonnet 6).
- Both voices, to the gate: the D8 × D5 cost (native #17, Sonnet 3). The TODO
  now says Move to Anytime then Remove works at any hour. Recording the miss
  on the block (Sonnet) needs a stored field and touches plan-today D9, which
  is the user's rule, so it isn't applied: it's shown with D8's taste item.
- Sonnet only, applied: the exact test flip and a done anytime case (2); a
  timeline ghost-height check under No regressions (7); the `CapacityBar`
  sort-priority check in R1 (8; verified: no priority today, `Views/` sets
  one only in `EventView`, `AnytimeStrip`, `BlockView` and `DayTimeline`).
- Sonnet only, rejected on evidence (5): placement already reads now when the
  block is placed, after the prompt (`PlanDayView.swift:303-307`). E11 now
  says so, so the wrappers keep that.
- Sonnet only, taste at the gate (4): "strictly after now" for anytime →
  timed. Kept as planned (P3): it makes anytime placement differ from backlog
  placement (plan-today D7) for one minute in fifteen, and R10's todo covers
  the family. Shown with R10.
- Disagreement, taste at the gate (9 vs native #6): what PR 1 carries. Kept
  as planned: `Landing` in PR 1 fixes today's stranded drawer at the root, and
  `PlanDragKind` with `Ghost.kind` is a few lines that `route`'s tests pin. If
  the user accepts UC1 (drags gated on use), `Ghost.kind`, `accepts` and
  `.notAccepted` move to PR 2.

#### Section 1: Architecture

```
                       Models (hostless tests)                      Support (hostless tests)
  ┌───────────────────────────────────────────┐   ┌──────────────────────────────────────────────┐
  │ Todo.plan(startMinute: Int?)        E2    │   │ PlanDrop.swift (new)                  E17    │
  │ Block.isRemovableFromPlan           E3    │   │   PlanDragKind · Landing · route → Route     │
  │ Block.anytime(on:from:openFirst:)   D10   │   │ PlanDragItem.Source {task, anytimeBlock} E5  │
  │ Block.makeAnytime / makeTimed       E4    │   │ BlockDrag.placedStart(IfFits)/appended… E11  │
  │ ReviewSession prune                 E21   │   │ EdgeAutoScroll stopsPastTop/isPaused/    E10 │
  └───────────────▲───────────────────────────┘   │   isPastTop(…wasOver:)                       │
                  │                               └───────────────▲──────────────────────────────┘
                  │ BlockEditing (EditResult, logs, E13)          │
  ┌───────────────┴───────────────────────────────────────────────┴──────────────────────────┐
  │ Views                                                                                     │
  │  PlanDayView ──owns── landingID, pendingDrop(.placement), pendingAnnouncement             │
  │     │  ├─► AnytimeStrip(blocks, emptyHint, liftedGhost, landing, Actions)                 │
  │     │  │      └─ AnytimeDropDelegate ──Landing──► PlanDrop.route ──► Todo.plan(nil)        │
  │     │  └─► DayTimeline(drop: TimelineDrop, anytimeMove: AnytimeMove)                      │
  │     │         ├─ TimelineDropDelegate ──Landing──► PlanDrop.route ──► plan / makeTimed     │
  │     │         └─ TimelineContent: DragTracker(overAnytime keyed by id) + @State mirror     │
  │     │              lift past top ─► EdgeAutoScroll.isPastTop ─► onStripHover(ghost?)       │
  │  TodayView (PR 2) ── same strip and timeline, accepts [.anytimeBlock] only                │
  │  ReviewView/PlanView ── ReviewSession (E21) survives a Remove on Plan Today               │
  └───────────────────────────────────────────────────────────────────────────────────────────┘
```

- **Coupling:** `DayTimeline` learns nothing about the strip's geometry: "past
  the top edge" plus one callback. The strip learns nothing about the
  timeline. Routing, placement and the scroll rule live in Support, where
  hostless tests reach them. Good.
- **Data flow and failure:** every drop decodes asynchronously, so the day and
  minute are captured first (E7) and the id is resolved again on the main
  actor (`route`). The one realistic production failure per new path is in
  the failure modes table below.
- **Security:** no network, auth or storage boundary changes. The payload
  stays a private type with `.visibility(.ownProcess)`, and `block:` parsing
  is strict.
- **Distribution:** none.

**Design twice (new module: `Support/PlanDrop.swift`).** Shape A (the plan):
`route(landing, shown, backlogIDs, anytimeBlockIDs, accepts) -> Route`, one
pure function that owns the policy (kind accepted, day shown, id still
valid). Shape B: each handler checks inline (as `handleDrop` does today,
`PlanDayView.swift:268-275`), with a shared `isShownDay` helper. A hides the
three rules and their order behind one call that tests reach; B scatters
them over `PlanDayView`, `TodayView` and the strip's handler, where the next
contributor copies the nearest one. Pick A.

**Red flags on the chosen shape:**
- Split ownership (5): `overAnytime` now has a tracker copy (for the Mac's
  `onEnded`) and a `@State` copy (for drawing). Fix in E9: one function sets
  both.
- Two ways to do one task (6): `Ghost.kind` and `PlanDragItem.Source.kind`
  both carry a kind. The hover's decides which target proposes `.copy`; the
  payload's decides the route (E17). Documented, kept.
- Hand-synced list (8): `accepts` sets per target. Each is one literal at its
  call site, and `route` checks the payload against it, so a mismatch
  refuses rather than misroutes. Kept.
- No shallow module, leakage, temporal split, pass-through or importable
  internals found: the placement wrappers (E11) take `hours` and `earliest`
  and replace `PlanDayView`'s private copy, so they aren't pass-throughs.

Findings, most severe first:
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/DayTimeline.swift:324` — native #2: `DragTracker` doesn't redraw, so `overAnytime` stored only there can't fade the ghost. Dispositions: accepted, mechanical (E9: `@State` mirror set by the same function).
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/DayTimeline.swift:902` — native #6: `Landing` must live in Support, `nonisolated` and `Sendable` (`project.yml:12`), and the timeline's decode failure already strands the drawer. Dispositions: accepted, mechanical (E7, E17: `Landing` and the timeline's `perform` move to PR 1).
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/DayTimeline.swift:915` — native #7: `DragPhase.changed`/`.ended` carry only y, and the timeline's width isn't stored. Dispositions: accepted, mechanical (E9).
- [INFORMATIONAL] (confidence: 7/10) `DailyPlanner/Models/Review.swift:206` — native #10: Remove can delete a block `ReviewSession` still watches. Dispositions: accepted, mechanical (E21, a ReviewTests case and a manual check).
- [INFORMATIONAL] (confidence: 7/10) `DailyPlanner/Views/DayTimeline.swift:783-797` — native #11: the Mac rebuild branch must key the anytime state to the block, and the unlight belongs in `onChange(of: preview != nil)` plus `onDisappear`. Dispositions: accepted, mechanical (E9).

#### Section 2: Code quality

- [INFORMATIONAL] (confidence: 9/10) `docs/plans/anytime-blocks.md` E8 — native #3: `moveToTimeline` returned nil for both refused and unsaved, contradicting E15's ", not saved yet". Dispositions: accepted (E8 returns `(start, result)?`; a refusal announces "Doesn't fit before midnight").
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/BlockView.swift:84` — native #12: `BlockRemoval.perform` returns a Bool, so strip Remove can't say ", not saved yet"; `AnytimeDrop` had no `day`. Dispositions: accepted (E13, E8, Files).
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Views/AnytimeStrip.swift:65` — native #9: the `VStack`/`ScrollView` swap breaks the landing scroll and row identity, and the landing needs the new block's id. Dispositions: accepted (E8: one `ScrollView`, `.scrollPosition(id:)`, `landingID` in the parent; E13: `plan` returns the id).
- [INFORMATIONAL] (confidence: 6/10) Medium confidence, verify this is actually an issue: native #16, the earlier accepted blocks name replaced signatures. Dispositions: rejected: prior blocks are immutable, the status note's precedence rule and the DX block's Naming entry cover it, and the E-sections carry the current names.
- DRY: the placement wrappers replace `PlanDayView.startMinute`'s private copy (E11). No other duplicate found.
- Diagrams: the plan's Data flow diagram still holds; `TimelineDrop.perform with a Landing` moves to PR 1, which the Files table and R1 now say.

#### Section 3: Test review

Framework: Swift Testing through `xcodebuild test` (hostless `DailyPlannerTests`,
Models and Support only; `CLAUDE.md` has no Testing section, `project.yml`
names the target). No LLM or prompt change, so no evals.

```
CODE PATHS                                                   USER FLOWS
[+] Models/Plan.swift                                        [+] Create anytime (PR 1)
  ├── Todo.plan(startMinute: nil)                              ├── [★★★ PLANNED] strip drop → block — PlanTests
  │   ├── [★★★ PLANNED] today, tomorrow, estimate kept/set     ├── [GAP→manual] [→E2E] drag gesture, tint, ghost row
  │   ├── [★★★ PLANNED] lengths 0, −15, 1440, 1441, huge       ├── [GAP→manual] Add … (Anytime) + prompt + announcement
  │   ├── [★★★ PLANNED] duplicate guard, failed save           └── [GAP→manual] unestimated → pending → Cancel
  │   └── [★★ ADDED]    a day before today → nil
  └── isRemovableFromPlan                                    [+] Remove (PR 1)
      ├── [★★★ PLANNED] 08:00, 23:59, done, yesterday          ├── [★★★ PLANNED] removeFromPlan → backlog — PlanTests
      └── [★★★ ADDED]   now on next day, stale today → false   ├── [GAP→manual] iOS long-press menu, Mac menu, VO
[+] Models/Block.swift                                         └── [GAP→manual] [→E2E] review then Remove (E21)
  ├── anytime(on:from:openFirst:)  [★★ ADDED] TodayBlocks    [+] Anytime ↔ timed (PR 2)
  ├── makeAnytime  [★★★ PLANNED] open/done/anytime/moved       ├── [GAP→spike+manual] row drag → timeline (S1, S3)
  └── makeTimed    [★★★ PLANNED] bounds + [★★ ADDED] corrupt   ├── [GAP→spike+manual] lift past top (S2), hysteresis
[+] Models/Review.swift ReviewSession prune [★★ ADDED]         ├── [GAP→manual] Mac release 4 pt inside the edge
[+] Support/PlanDrop.swift route                               ├── [GAP→manual] no scroll under a lit strip
  ├── [★★★ PLANNED] .plan, .placeBlock                         └── [GAP→manual] Move to … actions + announcements
  ├── [★★★ PLANNED] each .ignore reason, exact               [+] Error states
  └── [★★ ADDED]   non-midnight days; kind/id cross-match      ├── [GAP→code review] decode failure → .fault + drawer
[+] Support/PlanDragItem.swift  [★★★ PLANNED] round trips      ├── [GAP→code review] failed save → ", not saved yet"
  └── [★★ ADDED] BLOCK:, "block: ", block:block: throw         └── [GAP→manual] fits went stale → refusal announced
[+] Support/EdgeAutoScroll.swift
  ├── [★★★ PLANNED] isPastTop offsets, margin, hysteresis
  ├── [★★★ PLANNED] stopsPastTop top/bottom
  └── [★★ ADDED]   isPaused → 0; margin band → 0
[+] Support/BlockDrag.swift
  ├── [★★ PLANNED] wrappers pass hours/earliest
  └── [★★★ PLANNED] IfFits nil cases + [★★ ADDED] exact fit
[+] Views (no hostless reach): strip, delegates, lift, announcements, haptics → manual list + previews

COVERAGE (hostless-reachable paths): 22/22 planned or added  |  View paths: manual + previews (hostless can't compile views)
QUALITY: ★★★:14 ★★:8  |  GAPS: view and gesture flows → manual checks and spikes; 2 [→E2E] flows with no UI test target
```

Legend: ★★★ behavior + edge + error | ★★ happy path | [GAP→manual] covered by the manual list, not an automated test | [→E2E] would need a UI test target, which the project doesn't have.

Tests added to the plan (each passes the value bar; cards in the test plan
artifact): PlanTests stale-today and past-day cases; TodayBlocksTests
open-first order, corrupt length, `remaining` after anytime (R8); ReviewTests
prune; PlanDropTests non-midnight days and kind/id cross-match;
PlanDragItemTests strict prefixes; EdgeAutoScrollTests `isPaused` and the
margin band; BlockDragTests exact fit. Manual: review then Remove; no scroll
under a lit strip; stale fits; help on a disabled item.

Regression rule: existing behaviour at risk is the timeline's drop path (PR 1
now changes `perform`), Remove on timed blocks (E3 reorders the guard) and
Today's strip container (one `ScrollView`). Covered by: the existing PlanTests
timed cases (the guard order keeps them), the No regressions manual list
(backlog → timeline drops, foreign text refused) and Today's previews. No
regression without coverage remains.

Tests made obsolete: none (`removeOnTodayTakesOnlyABlockThatHasntStarted` is
updated, not retired).

Test plan artifact:
`~/.gstack/projects/LucaAlv-daily-planner/luca-claude-anytime-blocks-999d3e-eng-review-test-plan-20261114-013044.md`.

Findings:
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Models/Plan.swift:109` — native #4: today's anytime branch must come after the now-is-today check, with a test. Dispositions: accepted (E3, PlanTests).
- [INFORMATIONAL] (confidence: 8/10) `docs/plans/anytime-blocks.md` D10 — native #8: open-first order lived in a view with no test. Dispositions: accepted (`Block.anytime(on:from:openFirst:)`, TodayBlocksTests).
- [INFORMATIONAL] (confidence: 8/10) native test list: the cases above. Dispositions: accepted.

#### Section 4: Performance

- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Support/EdgeAutoScroll.swift:146` — native #1: in the 0–8 pt band where the strip stays lit, auto-scroll runs at about 500–600 pt/s, moving the grid under a hidden ghost. Dispositions: accepted (E10 `isPaused`, a test and a manual check).
- [INFORMATIONAL] (confidence: 7/10) `DailyPlanner/Views/PlanDayView.swift` — each body scans `allBlocks` several times (timeline, committed twice, backlog), and hover changes now re-render it during a drag. Scale: personal, hundreds to a few thousand blocks [estimated]; linear. Budget: a hover change re-renders within one 16 ms frame on the iPhone simulator. Dispositions: no plan change; if a drag over the strip stutters, compute the day's lists once per body.
- [INFORMATIONAL] (confidence: 6/10) Medium confidence, verify this is actually an issue: native #5: the strip isn't in `ticking {}`, so a menu's fits state can go stale. Dispositions: accepted as E8/E11 (recompute when the action runs or the drop performs).

#### Failure modes

| New path | Realistic failure | Test | Handling | User sees | Critical gap |
| --- | --- | --- | --- | --- | --- |
| Strip drop | decode fails (foreign bytes) | code review | `.fault` log, clean-up (E7) | drawer back, nothing planned | no |
| Strip drop | decode after midnight | PlanDropTests `.otherDay` | ignored, debug log | nothing planned | no |
| Add … (Anytime) | save fails | PlanTests failed save | restore and announce "Couldn't add" | announcement | no |
| Remove on strip | save fails | build + code review | in memory, ", not saved yet" | announcement | no |
| Remove on strip | block held by the review session | ReviewTests + manual | E21 prune | nothing | no (was a crash risk) |
| Remove, stale clock | yesterday's anytime block | PlanTests (added) | guard order (E3) | Remove not offered | no |
| Row → timeline | fits went stale between hover and drop | manual | re-check in `perform`, debug log | refused | no |
| Move to Timeline | fits went stale since the menu drew | manual | re-check, announce | "Doesn't fit before midnight" | no |
| Lift past top | auto-scroll under a lit strip | EdgeAutoScrollTests (added) | `isPaused` | grid holds still | no |
| Lift past top | Mac reset before `onEnded` | S2 + manual | `overAnytime` in the tracker, keyed by id | block goes anytime | no |
| Lift past top | strip stays lit after a cancel | manual | unlight in `onChange(of: preview != nil)` + `onDisappear` | strip unlights | no |
| Landing | fourth row swaps the container | previews | one `ScrollView` | row scrolled into view | no |

No failure mode is untested, unhandled and silent at once: 0 critical gaps.

#### NOT in scope

- A UI test target for drag flows: the project has none, and the spikes plus
  the manual list cover the gestures.
- Computing the day's block lists once per body: no measured need yet.
- Folding the earlier phases' replaced signatures into their accepted blocks:
  those blocks are immutable; the precedence rule covers them.
- Everything already under the plan's "Not in this slice".

#### What already exists

The table in Step 0. Reused, not rebuilt: the private drag type and its
delegate pattern, `BlockDrag.placementBounds`, `EdgeAutoScroll`,
`BlockLift`/`DragTracker`, `BlockEditing`, `BlockRemoval`, `TodoGhost`,
`DayClock`'s launch arguments. New: `Support/PlanDrop.swift` (routing, with
no existing equivalent), `AnytimeDrop` and its delegate, `AnytimeMove`.

#### TODOS.md updates

Collected from every phase (eng runs last): the review-history hole (now
saying Move to Anytime then Remove works at any hour, native #17), anytime
length editing and strip reordering, a quick-entry Today toggle, R10's
placement edge, revealing menu-placed blocks, Remove for sighted touch users
on timeline blocks, and R2's threshold note if its fallback ships. Seven
items, all in the plan's Docs list for PR 1. They aren't written to
`docs/TODOS.md` now: the plan isn't approved, and parallel sessions edit
that file; PR 1 writes them.

#### Worktree parallelization

| Step | Modules touched | Depends on |
| --- | --- | --- |
| PR 1 model (step 1) | Models/, Support/, DailyPlannerTests/ | — |
| PR 1 views (steps 2–3) | Views/ | step 1's signatures |
| PR 2 spike (step 6) | Views/ (throwaway) | PR 1 merged |
| PR 2 model (step 7) | Models/, Support/, DailyPlannerTests/ | PR 1 merged |
| PR 2 views (steps 8–9) | Views/ | steps 6 and 7 |

Lane A: step 6 (throwaway spike). Lane B: step 7 (model and tests). Launch A
and B together after PR 1 merges; then steps 8–9. PR 1 is sequential.
Conflict flags: none between A and B (the spike isn't merged).

#### Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 verdict=complete`), 0 unverified premises
- Architecture Review: 5 issues found
- Code Quality Review: 4 issues found (3 accepted, 1 rejected)
- Test Review: diagram produced, 10 gaps identified (all added as tests or manual checks)
- Performance Review: 3 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 7 items, in the plan's Docs list for PR 1
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (taste and the user challenge wait for the final gate)
- Outside voice: Codex unavailable (usage limit); a user-directed Claude Sonnet subagent completed with 9 findings (5 applied, 1 rejected on evidence, 3 to the gate)
- Parallelization: 2 lanes, 2 parallel (PR 2 steps 6 and 7) / 3 sequential
- Lake Score: N/A (no completeness-scored answers; /autoplan auto-decided)

### Implementation tasks (eng)

- [ ] **T1 (P1, human: ~30min / CC: ~5min)**: Plan: today's anytime branch
  after the now-is-today check, with the stale-clock test.
  - Surfaced by: Section 3, native #4 (`Plan.swift:109`).
  - Files: `Models/Plan.swift`, `DailyPlannerTests/PlanTests.swift`.
  - Verify: `PlanTests`.
- [ ] **T2 (P1, human: ~1h / CC: ~10min)**: ReviewSession drops state for
  removed blocks (E21).
  - Surfaced by: Section 1, native #10 (`Review.swift:206`).
  - Files: `Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`.
  - Verify: `ReviewTests`; the review-then-Remove manual check.
- [ ] **T3 (P1, human: ~1h / CC: ~10min)**: `Landing` in
  `Support/PlanDrop.swift`, `nonisolated` and `Sendable`; the timeline's
  `perform` takes it in PR 1 and cleans up on a decode failure.
  - Surfaced by: Section 1, native #6 (`DayTimeline.swift:902`).
  - Files: `Support/PlanDrop.swift`, `Views/DayTimeline.swift`,
    `Views/PlanDayView.swift`.
  - Verify: `PlanDropTests`; the PR 1 drawer check.
- [ ] **T4 (P2, human: ~30min / CC: ~5min)**: Open-first order in Models.
  - Surfaced by: Section 3, native #8.
  - Files: `Models/Block.swift`, `DailyPlannerTests/TodayBlocksTests.swift`.
  - Verify: `TodayBlocksTests`.
- [ ] **T5 (P2, human: ~1h / CC: ~15min)**: One `ScrollView` for the strip,
  `.scrollPosition(id:)`, `landingID` in the parent; `plan` returns the new
  block's id.
  - Surfaced by: Section 2, native #9 (`AnytimeStrip.swift:65`).
  - Files: `Views/AnytimeStrip.swift`, `Views/PlanDayView.swift`,
    `Views/BlockEditing.swift`.
  - Verify: the overflow preview; the PR 1 landing check.
- [ ] **T6 (P2, human: ~30min / CC: ~5min)**: `BlockRemoval.perform` returns
  `EditResult`; `AnytimeDrop.day`.
  - Surfaced by: Section 2, native #12 (`BlockView.swift:84`).
  - Files: `Views/BlockView.swift`, `Views/PlanDayView.swift`,
    `Views/AnytimeStrip.swift`.
  - Verify: the build; Remove's announcement.
- [ ] **T7 (P1, PR 2, human: ~1h / CC: ~10min)**: `EdgeAutoScroll.isPaused`
  while over Anytime.
  - Surfaced by: Section 4, native #1 (`EdgeAutoScroll.swift:146`).
  - Files: `Support/EdgeAutoScroll.swift`, `Views/DayTimeline.swift`,
    `DailyPlannerTests/EdgeAutoScrollTests.swift`.
  - Verify: `EdgeAutoScrollTests`; the no-scroll-under-a-lit-strip check.
- [ ] **T8 (P1, PR 2, human: ~2h / CC: ~20min)**: Lift state: `DragPhase`
  with a point, the timeline's width, `overAnytime` keyed by block id with a
  `@State` mirror, the unlight in `onChange(of: preview != nil)` and
  `onDisappear`.
  - Surfaced by: Section 1, native #2, #7, #11.
  - Files: `Views/DayTimeline.swift`.
  - Verify: S2; the PR 2 lift, cancel and Mac checks.
- [ ] **T9 (P2, PR 2, human: ~1h / CC: ~10min)**: `moveToTimeline` returns
  `(start, result)?`; fits computed again when the action runs and when a
  drop performs; refusal announced or logged.
  - Surfaced by: Section 2 and 4, native #3, #5.
  - Files: `Views/AnytimeStrip.swift`, `Views/PlanDayView.swift`,
    `Views/TodayView.swift`.
  - Verify: the stale-fits manual check.
- [ ] **T10 (P2, human: ~30min / CC: ~5min)**: The added hostless tests:
  route days and cross-matches, strict `block:` prefixes, exact fit, corrupt
  length, `remaining` after anytime.
  - Surfaced by: Section 3, native test list.
  - Files: the test files named in Tests.
  - Verify: `xcodebuild test`.
- [ ] **T11 (P3, human: ~15min / CC: ~2min)**: Plan text: generic iOS build
  destination, installed devices, `-clockTime` not for midnight, the TODO
  wording.
  - Surfaced by: Step 0 surface-check and numbers rows; native #14, #17.
  - Files: `docs/plans/anytime-blocks.md` (done in this review),
    `docs/TODOS.md` (PR 1).
  - Verify: the Steps and Docs text.


The first eng run's accepted block was revised by the rerun after the gate; the current block is under "Phase 3: Eng review, rerun after the gate".

### Final gate, revision 1 (2026-11-14)

The user replied `rec`: every recommendation, so uc1b, d1a–d7a and p1b
(`gstack-gate parse`: valid, nothing pending or unparsed; rows in
`decisions.jsonl`). uc1b changes the user's direction, so under the gate's B2
rule it was applied and Eng ran again:

- PR 2 is now Move to Anytime and Move to Timeline on both tabs, with the
  model (E4), placement (E11), announcements (E15) and the landing (D13).
- The drags are PR 3, deferred until daily use shows they're wanted: strip
  rows as drag sources, the timeline taking their drops, the lift past the
  top edge (E9, E10), the block payload (E5), `.anytimeBlock` routing (E17),
  spikes S1–S4, and R2, R3, R5 and R7.
- D1–D5 stand as answered, and D3's note records the change.

The first eng run's baseline-edit record is kept above in a fenced block
with its original source SHA. This rerun's checkpoint is the plan with uc1
applied.

### Phase 3: Eng review, rerun after the gate

Baseline edits for the eng rerun (exact replacements against the rerun's checkpoint):

<!-- autoplan-baseline-edits:eng {"sourceSha256":"898c3bbb24a8c55a6edb9b86bddaa4ba5ae11038e66daf246c244f24686937a7","replacements":[{"oldText":"**Status (2026-11-13): planned, not built.** The user answered D1–D5 on\n","newText":"**Status (2026-11-14): planned, not built.** The user answered D1–D5 on\n"},{"oldText":"wanted. The taste decisions (D8 back to its first rule, anytime → timed\nrefused when it would start before now, R10 accepted) stay as planned. The plan ends with the\nreview's accepted requirements, after Docs: they're part of the plan, not\nTODO lines. They come in phase blocks (CEO, then design, then DX, then eng). Where a\nlater block's entry says it replaces an earlier one, the later one wins; the\nearlier blocks are kept as they were reviewed. So do E19 (a DEBUG time-of-day\nlaunch argument), PR 1 keeping the drag vocabulary (`PlanDragKind`,\n`Ghost.kind`) and anytime → timed keeping the first line at or after now. The\neng review runs again on this version before the gate is shown again.\n","newText":"wanted. The taste decisions stay as planned: D8 back to its first rule,\nanytime → timed refused when it would start before now, R10 accepted, E19 (a\nDEBUG time-of-day launch argument), PR 1 keeping the drag vocabulary\n(`PlanDragKind`, `Ghost.kind`) and anytime → timed keeping the first line at\nor after now. The eng review then ran again on this version, and its new\ntouch path for Move to Anytime (E23) goes back to the gate.\n\nThe plan ends with the review's accepted requirements, after Docs: they're\npart of the plan, not TODO lines. They come in phase blocks (CEO, then\ndesign, then DX, then eng). Where a later block's entry says it replaces an\nearlier one, the later one wins; the earlier blocks are kept as they were\nreviewed. The eng block's PR-split entry wins over any earlier block that\nputs drag, lift, spike, payload or `.anytimeBlock` work in PR 2 or calls a\ndecision provisional.\n"},{"oldText":"E19 and E21, then Steps 1–5. Step 1's focused test run is the first green.\n","newText":"E19, E21, E22 and E24, then Steps 1–5. Step 1's focused test run is the first green.\n"},{"oldText":"**Spike results (PR 3):** to fill in before PR 2's code, one row per S-item:\n","newText":"**Spike results (PR 3):** to fill in before PR 3's code, one row per S-item:\n"},{"oldText":"  hidden, a timed block on Today becomes anytime through Plan Today or the\n  \"Move to Anytime\" action.\n","newText":"  hidden, a timed block on Today becomes anytime through \"Move to Anytime\":\n  the Mac menu, VoiceOver, or on iPhone and iPad the task detail (E23).\n"},{"oldText":"    platforms, and Mac context menu items. On iPhone and iPad a sighted user\n    has no \"Move to Anytime\" on a timeline block, since its long press is the\n    lift. So while the Today tab's strip is hidden, the way there is Plan\n    Today. A strip row's long-press menu holds \"Move to Timeline\" (E8).\n","newText":"    platforms, and Mac context menu items. On iPhone and iPad a timeline\n    block has no menu, since its long press is the lift, so \"Move to\n    Anytime\" is a button in the task detail the block opens on the Today tab\n    (E23). A strip row's long-press menu holds \"Move to Timeline\" (E8).\n"},{"oldText":"  without any work done. Taste decision, at the final gate.)*\n","newText":"  without any work done. Taste decision, kept at the gate on 2026-11-14.)*\n"},{"oldText":"  plan-today D9 is filed as a todo. Taste decision, at the final gate.)*\n","newText":"  plan-today D9 is filed as a todo. Taste decision, kept at the gate on 2026-11-14.)*\n"},{"oldText":"  open-first order is from the design review; taste decision, at the final\n","newText":"  open-first order is from the design review; taste decision, kept at the\n"},{"oldText":"  `struct Landing { item: PlanDragItem?; minute: Double; day: Date }`, with the\n  minute and the day captured in `performDrop`. `Landing` lives in\n","newText":"  `struct Landing { item: PlanDragItem?; minute: Double?; day: Date }`, with the\n  minute (nil on the strip, which has none) and the day captured in\n  `performDrop`. `Landing` lives in\n"},{"oldText":"  didn't decode: the delegate logs that at `.fault` (the error's domain and\n  code, public, and whether the bytes were bare or `block:`), and the handler\n","newText":"  didn't decode: the delegate logs that at `.error` (the error's domain and\n  code, public; foreign bytes are bad input, not an app bug), and the handler\n"},{"oldText":"  drawer down, `DayTimeline.swift:902`; PR 3 for blocks and the Today tab)\n","newText":"  drawer down, `DayTimeline.swift:902`; PR 3 for blocks and the Today tab).\n  `loadTransferable`'s completion sees only the error, so `PlanDragItem`'s\n  importing closure throws a typed error saying whether the bytes had the\n  `block:` prefix and how long they were, never their content. Both\n  delegates decode through one helper, `PlanDrop.load` (E17), so the capture,\n  decode and clean-up can't drift apart.\n"},{"oldText":"  - In PR 2: `moveToTimeline: ((Block) -> (start: Int, result: EditResult)?)?` adds\n    \"Move to Timeline\" and returns where the block landed and whether it\n    saved, so the row can announce it (E15). Nil means refused: whether it\n    fits is computed again when the action runs, not only when the menu was\n    drawn, and a refusal announces \"Doesn't fit before midnight\".\n","newText":"  - In PR 2: `moveToTimeline: MoveToTimeline?` adds \"Move to Timeline\". It\n    holds `start: (Block) -> Int?`, side-effect free, which says where the\n    block would land (nil when it can't, E11 and E22), and\n    `perform: (Block) -> (start: Int, result: EditResult)?`, which computes\n    the start again, moves the block and returns where it landed and whether\n    it saved, so the row can announce it (E15). Nil from `perform` means\n    refused and announces \"Doesn't fit before midnight\". The strip reads\n    `start` to omit the VoiceOver action or disable the Mac item. On today it\n    sits inside the minute `TimelineView`, on Plan and on the Today tab\n    (which draws it outside, `TodayView.swift:44-55`), so that state follows\n    the clock.\n"},{"oldText":"  The rows always sit in one `ScrollView` (`.scrollBounceBehavior(.basedOnSize)`,\n  its height capped by the row count), not a `VStack` that becomes a\n  `ScrollView` at the overflow threshold (`AnytimeStrip.swift:65-69`), so a\n  fourth row doesn't swap the container and reset row identity. The landing\n  (D13) uses `.scrollPosition(id:)`. `landingID` and its timer belong to the\n  parent (`PlanDayView`, and `TodayView` in PR 2), passed in as\n  `landing: UUID?`.\n","newText":"  The rows always sit in one `ScrollView` (`.scrollBounceBehavior(.basedOnSize)`),\n  not a `VStack` that becomes a `ScrollView` at the overflow threshold\n  (`AnytimeStrip.swift:65-69`), so a fourth row doesn't swap the container\n  and reset row identity. Up to the cap its height is n·h + (n − 1)·gap for n\n  rows, as the `VStack` measures today; the overflow formula applies only\n  past the cap. Rows are identified by `Block.id` (a UUID), never\n  `persistentModelID`, which changes on the first save. The landing (D13)\n  uses `.scrollPosition(id:)` with `.scrollTargetLayout()` on the rows'\n  stack. `landingID` belongs to the parent (`PlanDayView`, and `TodayView` in\n  PR 2) and comes in as `landing: UUID?`. `@Query` delivers a saved insert in\n  a later pass (`PlanView.swift:138-139`), so the strip acts only once\n  `blocks` contains that id (an `onChange` of that, not of `landing`) and\n  starts the tint then. The tint timer and the hover state live in the\n  strip, so neither re-renders `PlanDayView`.\n"},{"oldText":"  nil when the placed start would fall before `earliest` (D4): the drop\n  delegate then proposes `.forbidden` with no ghost. `perform` computes it\n","newText":"  nil when the placed start would fall before `earliest` (D4), and\n  `appendedStartIfFits` also when it would start before the end of the day's\n  last block: `appendedStart` clamps back to fit (`BlockDrag.swift:73-77`,\n  pinned by `noRoomLeftClampsToFit`), so after a block ending at 23:50 a 1 h\n  block would land on top of it. With a Settings range that ends before\n  midnight, the range's end stands in for midnight. In PR 3 the drop\n  delegate proposes `.forbidden` with no ghost. `perform` computes it\n"},{"oldText":"    even when the save failed. `move`, `resize` and `toggle` map it back to their\n    Bool (`!= .unchanged`), so the timeline's existing behaviour doesn't change.\n","newText":"    even when the save failed. `EditResult` lives in `Support`, with\n    `changed: Bool` (`!= .unchanged`), so hostless tests reach it. `move` and\n    `resize` return `changed`, and `toggle` stays `Void`, so the timeline's\n    existing behaviour doesn't change.\n"},{"oldText":"  - `plan` returns the created block's id with its result, for the landing\n    (D13). `BlockRemoval.perform` returns `EditResult` too, on the strip and\n","newText":"  - `plan` returns the created block's id, or nil when the plan failed, for\n    the landing (D13): `Todo.plan` rolls back and rethrows, so a plan is never\n    left unsaved. `BlockRemoval.perform` returns `EditResult` too, on the strip and\n"},{"oldText":"    the prompt, `place` sets `@State pendingAnnouncement: String?` when a plan\n    from an action succeeds, and the sheet's `onDismiss`\n","newText":"    the prompt, `onConfirm` stores it in `@State pendingAnnouncement: String?`\n    when a plan from an action succeeds (E24), and the sheet's `onDismiss`\n"},{"oldText":"    `Reason` are `nonisolated` and `Sendable`.\n","newText":"    `Reason` are `nonisolated` and `Sendable`.\n  - `PlanDrop.load(_ provider: NSItemProvider, minute: Double?, day: Date,\n    perform:)`, the one decode path both delegates use (E7).\n"},{"oldText":"    anytimeBlockIDs: Set<UUID>, accepts: Set<PlanDragKind>) -> Route`, where\n    `Route` is `.plan(todoID)`, `.placeBlock(blockID)` or `.ignore(Reason)`, and\n    `Reason` is `.undecodable`, `.otherDay`, `.notAccepted` or `.staleID`. It\n    compares days by their start of day. It checks the payload's own kind (`item.source.kind`) against `accepts`; the\n    hover only decides which target proposes `.copy`. The handlers log the\n","newText":"    accepts: Set<PlanDragKind>) -> Route`, where `Route` is `.plan(todoID)` or\n    `.ignore(Reason)`, and `Reason` is `.undecodable`, `.otherDay`,\n    `.notAccepted` or `.staleID`. PR 3 adds the `anytimeBlockIDs` parameter\n    and `.placeBlock(blockID)`. It compares days by their start of day. It\n    checks the payload's own kind against `accepts`: in PR 1 the payload is\n    still a todo id (`PlanDragItem.todoID`), so its kind is `.task`, and PR 3\n    reads `item.source.kind`. The hover only decides which target proposes\n    `.copy`. The handlers log the\n"},{"oldText":"  `-clockOffsetDays` and a relaunch. *(DX review; taste decision,\n  at the final gate: one file outside the plan's list.)* (PR 1)\n","newText":"  `-clockOffsetDays` and a relaunch. It works without `-clockOffsetDays` too\n  (the clock is swapped today only when `offsetDays != 0`,\n  `DailyPlannerApp.swift:38`). It shifts by whole minutes and keeps the real\n  seconds, so `TimelineView(.everyMinute)` ticks line up. The parse and the\n  shift live in `Support/DayClock.swift`, with hostless tests. *(DX review; taste decision,\n  kept at the gate: one file outside the plan's list.)* (PR 1)\n"},{"oldText":"  on Plan Today while `PlanView` keeps the session. The session drops\n  `markedDone`, `watches` and draft entries whose ids are no longer among\n  the day's review blocks before it reads them. *(Eng review.)* (PR 1)\n","newText":"  on Plan Today while `PlanView` keeps the session. Every read of a watched\n  block (`watch`, `outcomeChanged` and `finishing`'s re-watch,\n  `Review.swift:229-260`) first checks `block.isDeleted ||\n  block.modelContext == nil`; a deleted block is skipped and its id leaves\n  `markedDone`, `watches`, `unconfirmedMinutes` and the draft's marked-done\n  choice. That needs no new API and covers every path. The hole already\n  exists for timed blocks that start after now; D5 widens it. *(Eng review.)*\n  (PR 1)\n- **E22: One guard for a stale clock.** After midnight, until\n  `DayClock.refresh` runs, `clock.today` is still yesterday. A plan or a move\n  on the shown day that `clock.today` calls today then needs now to be on\n  that day: `TimelineGeometry.clockIsBehind(day:today:now:)`, true when the\n  day is today and `minuteIfToday` is nil. Otherwise it's refused and\n  debug-logged: a strip drop and Add to … (Anytime) (PR 1), a timed drop and\n  Add to … too (PR 1; today a nil minute just drops `earliest`,\n  `PlanDayView.swift:303-307`), and Move to Timeline and Move to Anytime\n  (PR 2). Remove follows the same rule (E3). *(Eng rerun.)*\n- **E23: Move to Anytime for touch, in the task detail.** On iPhone and iPad\n  a timeline block's long press is its lift, so it has no menu, and with the\n  lift in PR 3 a sighted touch user would have no way to make a timed block\n  anytime. The task detail that a Today-tab block opens (`TodayView`'s\n  `open`, `TodoDetailView`) gets a \"Move to Anytime\" button when that block\n  is open and timed (`anytimeMove.allows`). It calls the same\n  `BlockEditing.makeAnytime`, announces as E15 says, and leaves the detail\n  open; the block lands in the strip (D13), which appears if it was hidden.\n  `TodayView` keeps the opened block's id with the todo, and `TodoDetailView`\n  takes an optional `BlockAction` (title and `perform`), so the Backlog's\n  detail doesn't change. Plan doesn't open blocks (D11), so on Plan the touch\n  path is the Today tab. *(Eng rerun, Codex; taste decision at the gate.)*\n  (PR 2)\n- **E24: The announcements' wording and timing are testable.**\n  `PlanAnnouncement.text(origin:kind:result:title:day:)` in `Support` returns\n  E15's text, or nil, for an action or a drop, timed or anytime, and a saved,\n  unsaved, unchanged or failed result. `place` returns its result and sets no\n  announcement; `add` posts directly once the block exists; the prompt's\n  `onConfirm` stores the text and the sheet's `onDismiss` posts it; setting a\n  new `pendingDrop` clears it, so a later cancelled prompt can't post an old\n  one. *(Eng rerun.)* (PR 1)\n"},{"oldText":"  `Landing` with a nil item; the delegate logs at `.fault` and the handler\n","newText":"  `Landing` with a nil item; the delegate logs at `.error` and the handler\n"},{"oldText":"├ timeline ─────────────────┤  a lifted block past its top edge → Anytime (E9)\n","newText":"├ timeline ─────────────────┤  PR 3: a lifted block past its top edge → Anytime (E9)\n"},{"oldText":"background and bottom divider as the all-day row. On iPhone, a strip-row drag\nlowers the drawer like a backlog drag (`lowerDrawer`), so the timeline is\nthere to drop on.\n","newText":"background and bottom divider as the all-day row. In PR 3, on iPhone, a\nstrip-row drag lowers the drawer like a backlog drag (`lowerDrawer`), so the\ntimeline is there to drop on.\n"},{"oldText":"| `Models/Review.swift` | 1 | The review session drops state for removed blocks (E21) |\n","newText":"| `Models/Review.swift` | 1 | The review session skips and drops deleted blocks (E21) |\n"},{"oldText":"| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest`, and the fits check (E11) |\n| `Support/PlanDrop.swift` (new) | 1, 3 | `PlanDragKind`, `Landing`, `PlanDrop.route` (E6, E7, E17) |\n| `Views/AnytimeStrip.swift` | 1, 2 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, one `ScrollView` for the rows, the landing scroll and tint (E8, D10–D13). PR 2: Move to Timeline. PR 3: drag source, `liftedGhost` |\n| `Views/PlanDayView.swift` | 1, 2 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13). PR 2: Move to Timeline, and `anytimeMove` for Move to Anytime (E14). PR 3: strip-row drags, block drops (E7), `onStripHover` (E9) |\n","newText":"| `Support/BlockDrag.swift` | 2 | Placement with `hours` and `earliest`, and the fits check with no back-clamp (E11) |\n| `Support/TimelineGeometry.swift` | 1 | `clockIsBehind(day:today:now:)` (E22) |\n| `Support/EditResult.swift` (new) | 1 | `EditResult` and `changed` (E13) |\n| `Support/PlanAnnouncement.swift` (new) | 1 | The announcement text (E24) |\n| `Support/DayClock.swift` | 1 | `-clockTime` parse and shift (E19) |\n| `Support/PlanDrop.swift` (new) | 1, 3 | `PlanDragKind`, `Landing`, `PlanDrop.load`, `PlanDrop.route` (E6, E7, E17) |\n| `Views/AnytimeStrip.swift` | 1, 2, 3 | `Actions`, `emptyHint`, removal, the drop target and `AnytimeDropDelegate`, hover and pending states, one `ScrollView` for the rows, the landing scroll and tint (E8, D10–D13). PR 2: Move to Timeline. PR 3: drag source, `liftedGhost` |\n| `Views/PlanDayView.swift` | 1, 2, 3 | The strip in both layouts, the strip's drop handler (E8), pending drop's placement (E12), Add to … (Anytime), announcements (E15), `EmptyPlanMessage`'s hint (D14), the capacity bar's VoiceOver order (E18), the landing scroll and tint (D13). PR 2: Move to Timeline, and `anytimeMove` for Move to Anytime (E14). PR 3: strip-row drags, block drops (E7), `onStripHover` (E9) |\n"},{"oldText":"| `Views/DayTimeline.swift` | 1, 2 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6), `perform` takes a `Landing` (E7). PR 2: `anytimeMove` with `allows` and `perform` (E14). PR 3: `DragPhase` with a point and the timeline's width, `onStripHover`, per-lift auto-scroll paused over Anytime, the lift past the top edge and the Mac release (E9, E10) |\n","newText":"| `Views/DayTimeline.swift` | 1, 2, 3 | PR 1: `TodoGhost` internal with an optional length (E8), `Ghost.kind` (E6), `perform` takes a `Landing` (E7). PR 2: `anytimeMove` with `allows` and `perform` (E14). PR 3: `DragPhase` with a point and the timeline's width, `onStripHover`, per-lift auto-scroll paused over Anytime, the lift past the top edge and the Mac release (E9, E10) |\n"},{"oldText":"| `Views/TodayView.swift` | 2, 3 | PR 2: Move to Timeline on strip rows, `anytimeMove` for Move to Anytime, the strip's landing (D13). PR 3: strip-row drags, timeline drop, `onStripHover`, drop haptic (E16) |\n","newText":"| `Views/TodayView.swift` | 2, 3 | PR 2: Move to Timeline on strip rows, `anytimeMove` for Move to Anytime, the strip's landing (D13), the strip inside the minute `TimelineView` (E8), the opened block for the detail's Move to Anytime (E23). PR 3: strip-row drags, timeline drop, `onStripHover`, drop haptic (E16) |\n| `Views/TodoDetailView.swift` | 2 | An optional block action: Move to Anytime (E23) |\n"},{"oldText":"\n1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2),\n","newText":"\nCommit order: first `EditResult` with its log lines (E13) and the review\nsession's guard (E21), then E19, then the feature (steps 1–5), so the\nfeature's diff reads on its own. Each `DailyPlanner/**` commit runs the\npregate build (R9), so that's two extra runs.\n\n1. **Model, tests first:** `Todo.plan` with `startMinute: nil` (E2),\n"},{"oldText":"   clean-up (E21), and `Support/PlanDrop.swift` with `Landing` and the `.task`\n   route (E7, E17). Update the\n","newText":"   clean-up (E21), the stale-clock guard (E22), the announcement text (E24),\n   and `Support/PlanDrop.swift` with `Landing`, `load` and the `.task` route\n   (E7, E17). Update the\n"},{"oldText":"   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests -only-testing:DailyPlannerTests/ReviewTests -only-testing:DailyPlannerTests/TodayBlocksTests`.\n","newText":"   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO -only-testing:DailyPlannerTests/PlanTests -only-testing:DailyPlannerTests/PlanDropTests -only-testing:DailyPlannerTests/ReviewTests -only-testing:DailyPlannerTests/TodayBlocksTests -only-testing:DailyPlannerTests/PlanAnnouncementTests`.\n"},{"oldText":"   (E14), their announcements (E15) and the landing on the strip (D13).\n","newText":"   (E14), \"Move to Anytime\" in the Today tab's task detail for touch\n   (E23), their announcements (E15), the landing on the strip (D13), and the\n   Today tab's strip inside the minute `TimelineView` (E8).\n"},{"oldText":"  - `plan(startMinute: nil)` for a day before today returns nil.\n","newText":"  - `plan(startMinute: nil)` for a day before today returns nil.\n  - With `now` before today (a time-zone change), today's open anytime block\n    isn't removable.\n"},{"oldText":"    on today joins the refused loop, and the final count drops by one.\n","newText":"    on today joins the refused loop, and the final count stays 5 (seven\n    blocks, two removed).\n"},{"oldText":"- **`ReviewTests`:** after a block marked done leaves the review's blocks\n  (removed on Plan), the session's `markedDone` and draft no longer hold its\n  id, and a failed finish watches only blocks still there (E21).\n","newText":"- **`ReviewTests`:** in an in-memory container, mark a block done, then\n  `context.delete` it and save, then call `finishing { throw … }`: nothing\n  reads the deleted block, and its id leaves `markedDone` (E21).\n- **`PlanAnnouncementTests`** (new): one row per origin (action, drop), kind\n  (timed, anytime) and result (saved, unsaved, unchanged, failed), with E15's\n  exact text or nil (E24).\n- **`TimelineTests`:** `clockIsBehind` is true for today when now is the next\n  day or the day before, and false for today at 00:00 and 23:59 and for\n  tomorrow (E22).\n- **`DayClockTests`:** `-clockTime` parses `08:00` and refuses `25:99` and\n  `8`; the shift keeps the real seconds, holds on a DST day, and adds to\n  `-clockOffsetDays` (E19).\n- **`EditResultTests`** (new): `.unsaved` and `.saved` count as changed,\n  `.unchanged` doesn't (E13).\n"},{"oldText":"  (`earliest == 1440 − minutes`).\n","newText":"  (`earliest == 1440 − minutes`). `appendedStartIfFits` returns nil after a\n  block at 23:00–23:50 for a 1 h block (where `appendedStart` clamps back to\n  23:00), and with a Settings range ending at 20:00 for a 1 h block after\n  19:30.\n"},{"oldText":"    (D13).\n","newText":"    (D13). So does the drop that adds a fourth row to a strip of three.\n"},{"oldText":"    midnight\" is announced (E8).\n","newText":"    midnight\" is announced (E8).\n  - With a block at 23:00–23:50, a 1 h strip row isn't offered \"Move to\n    Timeline\" (E11).\n"},{"oldText":"    appears with the block.\n","newText":"    appears with the block.\n  - iPhone and iPad: tap a timed block on the Today tab; its task detail\n    offers \"Move to Anytime\", the block moves, and the detail stays open\n    (E23). The Backlog's task detail has no such button.\n"},{"oldText":"  preview]. If it shows less, Plan's strip caps at 2.5 rows on compact width.\n","newText":"  preview]. If it shows less, Plan's strip caps at 2.5 rows on compact width.\n  Measure with the drawer at peek and at its medium detent (0.45 of the\n  pane, `PlanStyle.swift:39`), where planning with tasks usually rests: there\n  the grid is about 55% of the peek figure.\n"}]} -->

Reviewed input: the rerun snapshot of the Implementation section (sha256
`66b82916…`). Methodology: the same `plan-eng-review` export (sha256
`f69136f1…`), read again through EOF in four ranges (1–600, 601–1200,
1201–1800, 1801–2109 of 2109). Mode: FULL_REVIEW (scope accepted as-is).
origin/main is still 9d97e15. Where the first eng run's findings still hold
and nothing changed, this rerun reuses them; it says so where it does.

#### Step 0: Scope Challenge (rerun)

- **What changed:** PR 2 is smaller (the Move actions only), and PR 3 holds
  the gesture work. The complexity gate still trips (PR 1 alone touches more
  than 8 files and adds `Landing`, `PlanDrop`, `EditResult`,
  `PlanAnnouncement` and `AnytimeDrop`). Feature cuts: none (P2).
  Structure: Original arrangement, auto-decided as in the first run.
- **What already exists:** as in the first run, plus `TodoDetailView`, which
  `TodayView.open` already pushes for a tapped block (`TodayView.swift:93`),
  so the touch path for Move to Anytime (E23) reuses an existing screen.
- **Search check:** `.scrollTargetLayout()` with `.scrollPosition(id:)` is
  [Layer 1] (iOS 17, macOS 14; the targets are iOS 26 and macOS 15). No new
  infrastructure.
- **TODOS cross-reference:** item 3 (`docs/TODOS.md:34`) stays open after
  PR 2; PR 2 notes the non-drag path under it.

**Premise table (rerun):**

| # | Premise | Receipt | Verdict |
| --- | --- | --- | --- |
| 1 | `appendedStart` clamps back so a block fits, onto the last block | `DailyPlannerTests/BlockDragTests.swift:226` | true |
| 2 | `ReviewSession.watch` reads `outcomeRaw` on a held block | `DailyPlanner/Models/Review.swift:244` | true |
| 3 | `-clockOffsetDays` swaps the clock only when it isn't 0 | `DailyPlanner/DailyPlannerApp.swift:38` | true |
| 4 | `@Query` delivers saved changes in a later pass | `DailyPlanner/Views/PlanView.swift:138` | true |
| 5 | The drawer's medium detent is 0.45 of the pane | `DailyPlanner/Views/PlanStyle.swift:39` | true |
| 6 | Today's strip sits outside its minute `TimelineView` | `DailyPlanner/Views/TodayView.swift:44` | true |
| 7 | A timeline block's context menu is Mac-only | `DailyPlanner/Views/BlockView.swift:220` | true |
| 8 | A tapped Today block pushes `TodoDetailView` | `DailyPlanner/Views/TodayView.swift:74` | true |
| 9 | With a stale today, placement drops `earliest` | `DailyPlanner/Views/PlanDayView.swift:305` | true |
| 10 | Today's payload carries only a todo id | `DailyPlanner/Support/PlanDragItem.swift:20` | true |

- REALITY: premise-table pass 10 premises, all true, unverified=0 `DailyPlannerTests/BlockDragTests.swift:226`
- REALITY: already-done pass origin/main is still 9d97e15, the base; no anytime work merged `DailyPlanner/Models/Plan.swift:109`
- REALITY: surface-check pass `-only-testing` takes the new suites by name; `.scrollTargetLayout()` and `.scrollPosition(id:)` exist below the deployment targets; the generic iOS destination needs no installed simulator `project.yml:10`
- REALITY: binding-decisions finding the gate's `rec` binds uc1b and d1a–d7a; uc1b is applied, and d7a stays: PR 1 keeps `PlanDragKind`, `Ghost.kind` and `accepts`, dropping only `.placeBlock` and `anytimeBlockIDs`, which d7 didn't cover `docs/plans/anytime-blocks.md:18`
- REALITY: numbers pass about 55% of the peek grid at the medium detent [estimated from 0.45, `DailyPlanner/Views/PlanStyle.swift:39`], two extra pregate runs for the prep commits [estimated], 15 min build [re-measure before gate] `DailyPlanner/Views/PlanStyle.swift:39`
- REALITY: deferred-asks finding TODOS item 3 (a drag between strip and timeline) is deferred to PR 3 by the user's uc1b; PR 2 ships its non-drag path and leaves it open `docs/TODOS.md:34`
- REALITY: pr-count pass two PRs scheduled plus PR 3 unscheduled; E1 states the queue cost, and the prep commits stay inside PR 1 rather than a third scheduled PR `docs/plans/anytime-blocks.md:251`

`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=0 verdict=complete`

Scope Challenge findings: the binding-decisions and deferred-asks rows,
both recorded, not changed. Scope accepted as-is.

#### Step 0.5: Dual voices (rerun)

**Claude SUBAGENT (eng, independent review):** completed; INPUT `eng
66b82916…` matches the snapshot. No High. Medium: M1 the precedence rule
keeps drags in PR 2 through older blocks; M2 the landing scroll fires before
`@Query` delivers the row; M3 E21's prune has no block list and its test
misses the crash; M4 two announcement paths can leak a stale one; M5 PR 1
carries regression risk beyond the feature. Low: the test count, the decode
log, `Landing.minute`, duplicate delegate logic, `plan`'s result, PR 3
scaffolding in PR 1, stale availability, E19 details, the strip's height
math, D9 with a stale clock, R4 at the drawer's medium detent. Plus missing
tests.

```
CODEX SAYS (eng — architecture challenge):
════════════════════════════════════════════════════════════
1. High — D3, E14, Step 7: PR 2 has no sighted iOS path for timed → anytime.
   "Move to Anytime" remains VoiceOver-only on iPhone/iPad; the context menu is
   Mac-only (BlockView.swift:220). D3's fallback through Plan Today requires
   the lift conversion now deferred to PR 3.
   Recommendation: Add a sighted touch-accessible Move to Anytime action in
   PR 2 and verify it on both tabs, because Plan Today no longer supplies the
   promised fallback.
2. Medium — "Spike results," E17, and the accepted-requirements appendix: the
   PR split remains contradictory. The spike header requires results "before
   PR 2's code"; the final eng appendix assigns block dispatch and Today's drop
   target to PR 2. PR 1's route uses item.source.kind, but Source arrives in
   PR 3; today's payload has only todoID (PlanDragItem.swift:20).
   Recommendation: Add an explicit final override assigning every drag
   requirement to PR 3, correct the spike prerequisite, and specify PR 1
   routing through todoID.
3. Medium — E8/E11: the strip lacks an API for action availability.
   moveToTimeline executes and returns its result; the strip gets no
   eligibility predicate or clock, and Today's strip sits outside its
   minute-updating TimelineView (TodayView.swift:44, :55).
   Recommendation: Supply a side-effect-free, per-block availability query
   sharing the execution placement policy, refreshed each minute.
4. Medium — D4/E11: "append" doesn't guarantee placement after the last block.
   The helper clamps backward (BlockDrag.swift:73, :127; noRoomLeftClampsToFit,
   BlockDragTests.swift:226). With a last block ending at midnight and a 1 h
   anytime block, the wrapper can return 23:00. A shortened Settings range can
   do the same.
   Recommendation: Define and test overflow behavior for the Move action.
5. Medium — E4/E8/E11: action execution doesn't protect against day rollover.
   With a stale clock after midnight, minuteIfToday == nil turns into an
   unrestricted earliest (PlanDayView.swift:305), so yesterday's anytime row
   can become timed on yesterday.
   Recommendation: Revalidate the block's day against the current clock before
   either Move action and add rollover tests.
VERDICT: FINDINGS
OUTSIDE_STATUS: completed provider=codex host=claude (gpt-6-astra)
════════════════════════════════════════════════════════════
```
(Codex's report, line-wrapped; every finding and recommendation kept.)

```
ENG DUAL VOICES — CONSENSUS TABLE (rerun):
  Dimension                           Claude                      Codex                       Consensus
  1. Architecture sound?               Yes; M1 split, M2, M4       Mostly; 2 split, 3 API      CONFIRMED: sound; PR split contradictory
  2. Test coverage sufficient?         No (matrix, E21, E19)       No (4 overflow, 5 rollover) CONFIRMED: gaps, added
  3. Perf risks + budget/bench named?  Fine at 10x                 not raised                  N/A (single voice)
  4. Security threats covered?         Yes, none new               not raised                  N/A (single voice)
  5. Error paths handled?              No (M3, M4, Low 2, Low 10)  No (4, 5)                   CONFIRMED: stale clock on both sides
  6. Deployment risk manageable?       PR 1 too wide (M5)          PR 2 iOS gap (1)            DISAGREE (different risks) → taste
CONFIRMED = native + outside agree. Single-voice critical: Codex 1 (High) — resolved by E23, shown at the gate (d8).
```

**Cross-model dispositions:**
- Both, applied: the PR split (Claude M1, Codex 2) as the eng block's
  override entry, the spike line, and PR 1's route through `todoID`; the
  stale-clock family (Claude Low 10, Codex 5) as one guard, E22; availability
  that follows the clock (Claude Low 7, Codex 3) as `MoveToTimeline.start`
  with the strip inside the minute `TimelineView`.
- Codex only, applied: E23 (touch Move to Anytime in the task detail; taste
  at the gate as d8), and `appendedStartIfFits` refusing a back-clamped start
  (4).
- Claude only, applied: M2 (landing waits for the row, `.scrollTargetLayout()`,
  UUID ids), M3 (E21 guards reads of deleted blocks; real-delete test), M4
  (E24), M5 (prep commits inside PR 1), and Lows 1, 2, 3, 4, 5, 8, 9, 11, the
  part of 6 that d7a didn't cover, and the missing tests.
- Claude Low 6 rest (PR 3 scaffolding in PR 1): kept as the user's d7a.

#### Section 1: Architecture (rerun)

```
  PR 1                                   PR 2                                PR 3 (deferred)
  ────                                   ────                                ───────────────
  Support: PlanDrop{kind,Landing,load,   Models: makeAnytime/makeTimed       Support: PlanDragItem.Source,
    route(.task)}, EditResult,           Support: BlockDrag.*IfFits          EdgeAutoScroll stopsPastTop/
    PlanAnnouncement, clockIsBehind,       (no back-clamp)                     isPaused/isPastTop,
    DayClock(-clockTime)                 Views: AnytimeStrip.MoveToTimeline    route(.anytimeBlock)
  Models: Plan(nil start, E3), Block       {start, perform} inside minute    Views: strip-row drag source,
    (openFirst), Review (E21 guard)        TimelineView; DayTimeline           timeline drop on Today,
  Views: AnytimeStrip(drop, removal,       .anytimeMove{allows, perform};      lift past the top edge,
    landing), PlanDayView, Timeline      TodoDetailView BlockAction (E23)      onStripHover, liftedGhost
    perform(Landing), BlockView remove   TodayView: opened block, strip
    → EditResult                           in TimelineView
```

- The split holds: nothing PR 2 needs sits in PR 3. `anytimeMove` ships in
  PR 2 with `allows` and `perform` only, and `onStripHover` waits.
- E22 puts the stale-clock rule in one Support function, which the plans,
  the moves and Remove all call, so it's fixed once at the root rather than
  per caller.
- Design twice: `PlanDrop` was settled in the first run (one routing
  function beats per-handler checks). The new public surface is
  `MoveToTimeline { start, perform }`. Shape A: a pure `start` and an acting
  `perform`. Shape B: one `perform` that returns nil when refused, with the
  strip guessing availability. A hides the placement policy behind one query
  that both the menu and the action use; B makes the menu stale or
  duplicates the policy. Pick A.
- Red flags: two ways to do one task (6) for the decode path, fixed with
  `PlanDrop.load`; split ownership (5) for `overAnytime`, still one setter
  (PR 3). No others.

Findings:
- [INFORMATIONAL] (confidence: 9/10) `docs/plans/anytime-blocks.md` appendix — Claude M1, Codex 2: earlier blocks keep drags in PR 2 under the precedence rule. Dispositions: accepted (override entry, status note, spike line).
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Support/PlanDragItem.swift:20` — Codex 2: PR 1's route can't read `item.source`. Dispositions: accepted (E17 routes PR 1 through `todoID`).
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Views/PlanDayView.swift:305` — Codex 5, Claude Low 10: a stale today makes placement unrestricted and allows plans and moves on yesterday. Dispositions: accepted (E22).

#### Section 2: Code quality (rerun)

- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Views/PlanDayView.swift:85` — Claude M4: `place` serving both paths can leave a stale `pendingAnnouncement`. Dispositions: accepted (E24).
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Views/DayTimeline.swift:896-904` — Claude Low 4: the strip's delegate would copy the timeline's decode and clean-up. Dispositions: accepted (`PlanDrop.load`).
- [INFORMATIONAL] (confidence: 8/10) Claude Low 2, 3, 5: the decode log can't see bytes; `Landing.minute` must be optional; `plan` never ends unsaved. Dispositions: accepted (E7, E13).
- [INFORMATIONAL] (confidence: 7/10) Claude M5: PR 1 mixes a cross-cutting refactor (`EditResult`) with the feature. Dispositions: accepted as commit order inside PR 1 (P3: a prep PR costs another review and pregate).

#### Section 3: Test review (rerun)

Framework: Swift Testing through `xcodebuild test`, hostless (unchanged). No
LLM scope.

```
CODE PATHS                                                   USER FLOWS
[+] Support/PlanAnnouncement.text  [★★★ ADDED] matrix        [+] Move to Timeline (PR 2)
[+] Support/EditResult.changed     [★★ ADDED]                  ├── [GAP→manual] menu + VoiceOver, both tabs
[+] Support/TimelineGeometry.clockIsBehind [★★★ ADDED]         ├── [GAP→manual] late day: omitted / disabled
[+] Support/DayClock -clockTime    [★★★ ADDED] parse, DST       └── [GAP→manual] after a 23:50 block: not offered
[+] Support/BlockDrag.appendedStartIfFits                    [+] Move to Anytime (PR 2)
  ├── [★★★ PLANNED] 23:30/2 h, 23:50/15 min, exact fit         ├── [GAP→manual] Mac menu + VoiceOver, both tabs
  └── [★★★ ADDED]   after 23:00–23:50; range ending 20:00      ├── [GAP→manual] touch: task detail button (E23)
[+] Models/Review E21 guard        [★★★ ADDED] real delete     └── [GAP→manual] hidden strip appears with the block
[+] Models/Plan isRemovableFromPlan [★★ ADDED] now before today [+] Landing (PR 1, PR 2)
[+] Support/PlanDrop.route (.task, todoID)  [★★★ PLANNED]       └── [GAP→manual] fourth row into a strip of three
[+] PR 3 paths: unchanged from the first run, deferred        [+] Review then Remove (PR 1) [GAP→manual]

COVERAGE (hostless-reachable): all planned or added  |  View flows: manual + previews
GAPS: none untested and unhandled; view flows are manual by design (no UI test target)
```

Tests made obsolete: none. Test plan artifact rewritten for the rerun:
`~/.gstack/projects/LucaAlv-daily-planner/luca-claude-anytime-blocks-999d3e-eng-review-test-plan-20261114-094500.md`.

Findings:
- [INFORMATIONAL] (confidence: 9/10) `DailyPlannerTests/PlanTests.swift:376` — Claude Low 1: the edited test's count stays 5. Dispositions: accepted.
- [INFORMATIONAL] (confidence: 8/10) `DailyPlanner/Models/Review.swift:229-260` — Claude M3: the E21 test must delete a real model and fail `finishing`. Dispositions: accepted.
- [INFORMATIONAL] (confidence: 9/10) `DailyPlannerTests/BlockDragTests.swift:226` — Codex 4: no test pins the Move's overflow. Dispositions: accepted.

#### Section 4: Performance (rerun)

- [INFORMATIONAL] (confidence: 7/10) Claude at 10x: the strip's open-first sort faults each todo; it sits outside `ticking` on Plan, so it doesn't re-run each minute, but the Today tab's strip now moves inside the minute `TimelineView` (E8). Scale: a handful of rows [estimated]. Dispositions: no change; keep the hover and tint state in the strip (E8) so `dropUpdated` doesn't re-render `PlanDayView`.
- No other change from the first run's performance review.

#### Failure modes (rerun additions)

| New path | Realistic failure | Test | Handling | User sees | Critical gap |
| --- | --- | --- | --- | --- | --- |
| Move to Timeline | last block ends 23:50 | BlockDragTests (added) | `appendedStartIfFits` nil | not offered / refused | no |
| Any plan or move | clock stale after midnight | TimelineTests (added) | E22 refuses, debug log | nothing happens | no |
| Move to Anytime (touch) | no menu on iOS | manual (E23) | task detail button | the button | no |
| Landing | row arrives a pass later | preview + manual | act on row present | row scrolled and tinted | no |
| Announcement | stale text after a cancelled prompt | PlanAnnouncementTests | cleared with a new `pendingDrop` | the right text | no |
| Review session | deleted block read | ReviewTests (real delete) | E21 guard | nothing | no |

0 critical gaps.

#### NOT in scope (rerun)

- PR 3's drags: deferred by the user's uc1b until daily use shows they're
  wanted; their spec stays in the plan.
- A frozen-time DEBUG option (Claude Low 8): `-clockTime` with
  `-clockOffsetDays` and a relaunch covers the checks.
- A separate prep PR (Claude M5): commit order inside PR 1 instead.

#### What already exists (rerun)

As in the first run, plus `TodoDetailView` reached from `TodayView.open`
(E23) and `TimelineGeometry.minuteIfToday` as the base of E22's guard.

#### TODOS.md updates (rerun)

No new items. Item 3 stays open with PR 2's note (uc1b). The seven items
from all phases stay in the plan's Docs list for PR 1.

#### Worktree parallelization (rerun)

| Step | Modules touched | Depends on |
| --- | --- | --- |
| PR 1 prep commits | Support/, Views/BlockEditing, Models/Review | — |
| PR 1 model (step 1) | Models/, Support/, DailyPlannerTests/ | prep commits |
| PR 1 views (steps 2–3) | Views/ | step 1 |
| PR 2 model (step 6) | Models/, Support/, DailyPlannerTests/ | PR 1 merged |
| PR 2 actions (step 7) | Views/ | step 6 |

Sequential implementation, no parallelization opportunity: each step needs
the one before, and PR 3 isn't scheduled.

#### Completion summary (rerun)

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 verdict=complete`), 0 unverified premises
- Architecture Review: 3 issues found
- Code Quality Review: 4 issues found
- Test Review: diagram produced, 3 gaps identified (all added)
- Performance Review: 1 issue found (no change)
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 new items
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (d8 is a taste choice at the gate)
- Outside voice: Codex completed (5 findings: 1 High, 4 Medium)
- Parallelization: 0 lanes, sequential
- Lake Score: N/A (auto-decided)

<!-- autoplan-accepted:eng -->
- uc1, accepted at the final gate on 2026-11-14 (the user's `rec`), and the PR split (replaces every earlier block's PR 2 tag on drag, lift, spike, block-payload, `.anytimeBlock` routing, drop-target, drag-preview and lift-haptic items, including "PR 2 Mac 4-pt check", "in PR 2 ignores a `.block`" and "a spike-results table for PR 2"): PR 2 ships Move to Anytime and Move to Timeline on both tabs with the model (E4), placement (E11), announcements (E15) and the landing (D13); the strip ↔ timeline drags, the lift past the top edge (E9, E10), the block payload (E5), `.anytimeBlock` routing (E17), Today's timeline drop, spikes S1–S4 and their spike-results table are PR 3, deferred until daily use shows drags are wanted. Spike results are filled in before PR 3's code. Verify: the Steps, Tests and Manual verification sections split into PR 2 and PR 3.
- Gate outcomes (replace every earlier "provisional until the final gate" tag): D4, D8, D10, R10, F6, E19 and PR 1 keeping `PlanDragKind`, `Ghost.kind` and `accepts` were kept as recommended. Verify: the decision texts.
- E3 guard order: today's open anytime block is removable only while now is on today (`TimelineGeometry.minuteIfToday` isn't nil), checked before the anytime branch, so a stale `clock.today` or a now before today never makes it removable. Verify: the PlanTests stale-clock and time-zone cases.
- E7 and E17 (replaces the CEO and DX blocks' PR 2 timing for `perform` with a `Landing`, and the DX block's `.fault` level): `Landing { item: PlanDragItem?, minute: Double?, day }` lives in `Support/PlanDrop.swift` with `PlanDragKind`, `PlanDrop.load`, `PlanDrop.route`, `Route` and `Reason`, all `nonisolated` and `Sendable`, in PR 1; the strip's landing has no minute. `TimelineDrop.perform` takes a `Landing` in PR 1. Both delegates decode through `PlanDrop.load`; a decode failure logs at `.error` (domain and code) and cleans up, and `PlanDragItem`'s importing closure throws a typed error with the `block:` prefix flag and the byte length, never the content. Verify: `PlanDropTests` build hostless; the PR 1 drawer check.
- E17 in PR 1: `route(_:shown:backlogIDs:accepts:)` returns `.plan` or `.ignore(Reason)`, compares days by start of day, and reads the payload's todo id as kind `.task`; PR 3 adds `anytimeBlockIDs`, `.placeBlock` and `item.source.kind`. Verify: `PlanDropTests` with non-midnight days.
- D10 order source: `Block.anytime(on:from:openFirst:)` in Models gives Plan's open-first order; the Today tab calls it without `openFirst`. Verify: the `TodayBlocksTests` order case.
- E8 Move to Timeline (replaces the CEO block's "from the start `schedule` returns" and the DX naming's `Int?` return): `moveToTimeline: MoveToTimeline?` with a side-effect-free `start: (Block) -> Int?` and `perform: (Block) -> (start: Int, result: EditResult)?`, which computes the start again; nil from `perform` announces "Doesn't fit before midnight" at high priority; the strip reads `start` to omit the VoiceOver action or disable the Mac item, and on today it sits inside the minute `TimelineView` on both tabs. Verify: the PR 2 late-day and stale-menu checks.
- E8: `AnytimeDrop` carries `day: Date`, the day shown. Verify: the build.
- E8 and D13 landing (replaces D13's `ScrollViewReader`): the rows always sit in one `ScrollView` with `.scrollBounceBehavior(.basedOnSize)`, height n·h + (n − 1)·gap up to the cap; rows are identified by `Block.id`; the landing uses `.scrollPosition(id:)` with `.scrollTargetLayout()`; `landingID` belongs to the parent and comes in as `landing: UUID?`; the strip acts once `blocks` contains that id and starts the tint then; the tint timer and hover state live in the strip. `BlockEditing.plan` returns the created block's id, or nil when the plan failed. Verify: the overflow preview, the fourth-row landing check, and Today's strip previews.
- E9 lift state (PR 3; adds to the DX block's E9 entry): `DragPhase.changed` and `.ended` carry a `CGPoint`; `TimelineContent` keeps its width in the tracker; eligibility and `overAnytime` are keyed to the lifted block's id; one function sets the tracker's `overAnytime` and a `@State` copy that draws the ghost fade and hides the pill; `onStripHover(nil)` is called from the `onChange(of: preview != nil)` handler and `onDisappear`. In PR 2, `anytimeMove` carries only `allows` and `perform`. Verify: spike S2 and the PR 3 lift, cancel and Mac checks.
- E10 `isPaused` (PR 3): while a lift is over Anytime the auto-scroll velocity is 0 everywhere, the 0–8 pt band inside the edge included. Verify: the `EdgeAutoScrollTests` `isPaused` case and the PR 3 no-scroll-under-a-lit-strip check.
- E11: `appendedStartIfFits` returns nil when it would start before the end of the day's last block (no back-clamp onto it) as well as before `earliest`; a Settings range ending before midnight stands in for midnight; a drop's `perform` checks the fit again (PR 3), ignoring a drop that no longer fits with a debug log line; `earliest` is read when the block is placed, after any estimate prompt; if macOS shows no help on a disabled menu item, the reason goes in its title. Verify: the `BlockDragTests` overflow cases and the PR 2 late-day checks.
- E13: `EditResult` lives in `Support` with `changed` (`!= .unchanged`); `move` and `resize` return `changed`, and `toggle` stays `Void`; `BlockRemoval.perform` returns `EditResult` on the strip and the timeline, and `BlockContent`'s remove maps it, so Remove says ", not saved yet" on `.unsaved`. Verify: `EditResultTests` and a code-review check.
- E19 (replaces the DX block's E19 entry where they differ): `-clockTime HH:mm` works with or without `-clockOffsetDays`, shifts by whole minutes and keeps the real seconds; the parse and shift live in `Support/DayClock.swift`; it isn't for midnight checks (no `NSCalendarDayChanged` at the shifted midnight), which use `-clockOffsetDays` and a relaunch. Verify: `DayClockTests`.
- E21 (replaces the first eng run's prune entry): every read of a watched block in `ReviewSession` (`watch`, `outcomeChanged`, `finishing`'s re-watch) first checks `block.isDeleted || block.modelContext == nil`; a deleted block is skipped and its id leaves `markedDone`, `watches`, `unconfirmedMinutes` and the draft's marked-done choice. Verify: the `ReviewTests` real-delete case and the review-then-Remove manual check.
- E22: `TimelineGeometry.clockIsBehind(day:today:now:)` (the day is today and `minuteIfToday` is nil) refuses, with a debug log line, a strip drop, Add to … (Anytime), a timed drop and Add to … (PR 1), and Move to Timeline and Move to Anytime (PR 2). Verify: the `TimelineTests` cases.
- (Taste, at the gate as d8) E23: on iPhone and iPad the task detail a Today-tab block opens offers "Move to Anytime" when that block is open and timed (`anytimeMove.allows`); it calls `BlockEditing.makeAnytime`, announces as E15 says, stays open, and the block lands in the strip; `TodayView` keeps the opened block's id and `TodoDetailView` takes an optional `BlockAction`, so the Backlog's detail doesn't change (replaces the design block's "a sighted user reaches anytime from the Today tab through Plan Today"). Verify: the PR 2 touch check.
- E24: `PlanAnnouncement.text(origin:kind:result:title:day:)` in `Support` holds E15's wording; `place` returns its result and sets no announcement; `add` posts directly; the prompt's `onConfirm` stores the text and the sheet's `onDismiss` posts it; a new `pendingDrop` clears it. Verify: `PlanAnnouncementTests`.
- PR 1 commit order: `EditResult` with its log lines (E13) and E21 first, then E19, then the feature, about two extra pregate runs. Verify: the PR's commit list.
- Tests added: PlanTests (stale clock, now before today, a day before today), TodayBlocksTests (open-first order, corrupt length, `remaining` after anytime), ReviewTests (real delete), PlanDropTests (non-midnight days; PR 3 kind and id cross-match), PlanDragItemTests (PR 3: `BLOCK:`, `block: `, `block:block:`), EdgeAutoScrollTests (PR 3: `isPaused`, the margin band), BlockDragTests (exact fit, no back-clamp, a 20:00 range), PlanAnnouncementTests, TimelineTests (`clockIsBehind`), DayClockTests (`-clockTime`), EditResultTests. Verify: the Tests list.
- Tests (Sonnet 2, corrected): `removeOnTodayTakesOnlyABlockThatHasntStarted` moves `anytime` from the refused loop to the removable assertions, adds a done anytime block on today to the refused loop, and its final count stays 5. Verify: `PlanTests`.
- Steps and devices (replaces the DX block's two-suite focused run and its iOS simulator build command): step 1's focused run adds `ReviewTests`, `TodayBlocksTests` and `PlanAnnouncementTests`; step 5's iOS build uses `-destination 'generic/platform=iOS Simulator'`; manual checks run on the iPhone 18 Pro or iPhone 17 and iPad Pro 13-inch (M5) simulators on iOS 27.2 and on the Mac on macOS 26.6. Verify: the Steps and Manual verification text.
- R1: after a rebase, `CapacityBar` still sets no VoiceOver sort priority of its own (E18). R4 is measured at the drawer's peek and at its medium detent. Verify: the PR 1 VoiceOver order check and the R4 preview measurement.
- No regressions (PR 1): an unestimated backlog task's timeline ghost keeps its current height through `drawingMinutes` (E6), and backlog → timeline drops still work. Verify: the PR 1 no-regression check.
- TODOS: the review-history TODO says Move to Anytime then Remove works at any hour, even at 23:59; PR 2 notes the Move actions under item 3 and leaves it open for PR 3. Verify: the TODOS diffs with PR 1 and PR 2.
<!-- /autoplan-accepted:eng -->

### Final gate, revision 2 (2026-11-14)

The user replied `rec`: d8a (keep E23's touch path) and p1a (approve as-is).
`gstack-gate parse`: valid, nothing pending or unparsed; rows in
`decisions.jsonl`. `gstack-owner-brief close`: no rewrites, 0 unresolved. The
status note above was updated to "approved" after the eng close; no other
Implementation text changed. Implementation starts with PR 1's prep commits.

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
| 40 | DX | Run the phase on the implementer's journey (internal APIs) | Mechanical | P6 | The scope tool enabled DX; no public developer surface exists | Exit as not applicable |
| 41 | DX | TTHW target: the current trajectory improved (~20 min) | Mechanical | P5 | Build time isn't the plan's to change | Champion tier |
| 42 | DX | CAP4: `EditResult`; success cues only on `.saved` | Mechanical | P1 | A failure signalled as success | Keep the Bool |
| 43 | DX | CAP6: diagnostic save logs; decode-failure log and clean-up; "Couldn't add" | Mechanical | P1 | Missing context, trace and recovery | Log-only as now |
| 44 | DX | `overAnytime` in `DragTracker` | Mechanical | P5 | Correctness on the Mac's release order | Leave unspecified |
| 45 | DX | `Route.ignore(Reason)` and exact-reason tests | Mechanical | P1 | Tests could pass for the wrong reason | Bare `.ignore` |
| 46 | DX | Naming: makeTimed, moveToTimeline, placeBlock, task/anytimeBlock, liftedGhost, Landing, optional Ghost.minutes, `.anytime(fromAction:)`, one AnytimeMove | Mechanical | P5 | Consistency over cleverness | Keep the overloaded names |
| 47 | DX | E19 DEBUG `-clockTime` | Taste | P1 | Manual checks become reproducible; one file outside the list | Wall-clock-only checks |
| 48 | DX | E20 named tunables; help text on the disabled item; exact commands; Start here; precedence note; provisional tags; symbol references | Mechanical | P5 | Findability and copy-paste completeness | Leave as is |
| 49 | Eng | Complexity gate: keep the original arrangement (no feature cut) | Mechanical | P2, P5 | /autoplan never reduces scope; folding `AnytimeDrop` into `TimelineDrop` mixes two targets' state | Smaller arrangement |
| 50 | Eng | Generic iOS build destination; name installed simulators and real OS versions | Mechanical | P5 | Step 5's "iPhone 17 Pro" matches no installed simulator; macOS 15.7 / iOS 26 were wrong | Keep the names |
| 51 | Eng | Today's anytime Remove only while now is on today (E3), with a test | Mechanical | P1 | A stale clock after midnight would let yesterday's block skip review | Branch before the check |
| 52 | Eng | Review session drops removed blocks (E21) | Mechanical | P1, P2 | D5 widens a crash risk on a deleted SwiftData model; in blast radius | Leave as pre-existing |
| 53 | Eng | `Landing` in Support, `nonisolated`; timeline's `perform` in PR 1 | Mechanical | P2, P5 | Hostless tests need it; fixes today's stranded drawer at the root | Keep it in PR 2's view code |
| 54 | Eng | Open-first order in Models | Mechanical | P1 | Makes D10 testable | View-only sort |
| 55 | Eng | One `ScrollView`, `.scrollPosition(id:)`, `landingID` in the parent, `plan` returns the id | Mechanical | P5 | The container swap breaks the landing and row identity | `ScrollViewReader` over a swapped container |
| 56 | Eng | `BlockRemoval.perform` returns `EditResult`; `AnytimeDrop.day` | Mechanical | P1 | E15's ", not saved yet" needs it | Bool |
| 57 | Eng | Auto-scroll paused over Anytime (`isPaused`) | Mechanical | P1 | ~500–600 pt/s under a lit strip in the hysteresis band | Leave the band scrolling |
| 58 | Eng | Lift state: point phases, width, id-keyed tracker, `@State` mirror, two unlight sites | Mechanical | P5 | The tracker doesn't redraw; iOS has no x; scattered exits | Tracker only |
| 59 | Eng | `moveToTimeline` returns `(start, result)?`; fits computed again at action and drop | Mechanical | P1 | Unsaved vs refused; stale menu state | `Int?` |
| 60 | Eng | Route compares start of day; strict payload tests; exact-fit test | Mechanical | P1 | Tests a regression would break | Leave untested |
| 61 | Eng | `-clockTime` documented as not for midnight checks | Mechanical | P5 | No day-change notification at the shifted midnight | Add a fake midnight |
| 62 | Eng | Leave earlier accepted blocks' replaced names | Mechanical | P5 | Prior blocks are immutable; precedence and Naming cover it | Rewrite them |
| 63 | Eng | Performance: no change, budget stated | Mechanical | P3 | Personal scale; measure if a drag stutters | Compute lists once per body now |
| 64 | Eng | Prior phases' TODOs stay in the plan's Docs list for PR 1 | Mechanical | P6 | Plan not approved; parallel sessions edit `docs/TODOS.md` | Write `docs/TODOS.md` now |
| 65 | Eng | Outside voice through a Claude Sonnet subagent | Mechanical | — | The user's instruction; Codex at its usage limit | Wait for Codex |
| 66 | Eng | Exact test flip with a done anytime case; ghost-height check; `CapacityBar` priority check | Mechanical | P1 | Sonnet 2, 7, 8 | Leave them implicit |
| 67 | Eng | Reject "`earliest` captured at drop" (Sonnet 5); say so in E11 | Mechanical | P5 | The code reads now at placement (`PlanDayView.swift:303-307`) | Recompute in the confirm path |
| 68 | Eng | Keep "first line at or after now" for anytime → timed (Sonnet 4) | Taste | P3 | Same rule as backlog placement; R10's todo covers the family | Strictly after now |
| 69 | Eng | Keep PR 1's drag vocabulary (Sonnet 9 vs native #6) | Taste | P2, P3 | `Landing` fixes the stranded drawer; `PlanDragKind` is small and tested | Move `Ghost.kind` and `PlanDragKind` to PR 2 |
| 70 | Eng | Show D8 × D5's cost at the gate; don't record the miss now | Taste | P3 | Recording needs a stored field and touches plan-today D9 | Record the miss on the block |
| 71 | Gate | uc1 accepted (`rec`): PR 2 is the Move actions, the drags are PR 3 | User Challenge (approved by the user) | — | The user's reply on 2026-11-14 | Keep the drags in PR 2 |
| 72 | Gate | d1–d7 kept as recommended (`rec`) | Taste (approved by the user) | — | The user's reply on 2026-11-14 | The alternatives listed at the gate |
| 73 | Eng rerun | Touch Move to Anytime in the task detail (E23) | Taste | P1 | Codex High: with the lift in PR 3, iPhone and iPad have no touch path | Wait for PR 3 |
| 74 | Eng rerun | One PR-split override for earlier blocks; spike results before PR 3; PR 1 routes through `todoID` | Mechanical | P5 | Both voices: the precedence rule kept drags in PR 2 | Leave the contradictions |
| 75 | Eng rerun | `MoveToTimeline { start, perform }` and the strip inside the minute `TimelineView` | Mechanical | P1, P5 | Codex 3, Claude Low 7 | Recompute only in `perform` |
| 76 | Eng rerun | `appendedStartIfFits` refuses a back-clamped start | Mechanical | P1 | Codex 4 (`noRoomLeftClampsToFit`) | Accept the overlap |
| 77 | Eng rerun | One stale-clock guard for plans, drops and moves (E22) | Mechanical | P1, P2 | Codex 5, Claude Low 10; fixed once at the root | A guard per caller |
| 78 | Eng rerun | Landing waits for the row; `.scrollTargetLayout()`; UUID ids; exact height | Mechanical | P5 | Claude M2, Low 9 | Act on `landing` at once |
| 79 | Eng rerun | E21 guards each read of a deleted block | Mechanical | P5 | Claude M3; no API change | Prune against the review list |
| 80 | Eng rerun | Announcement text in Support; `place` sets none (E24) | Mechanical | P1, P5 | Claude M4 | Leave it in view code |
| 81 | Eng rerun | Prep commits for `EditResult`, E21 and E19 inside PR 1 | Mechanical | P3 | Claude M5; a prep PR costs another review | A separate prep PR |
| 82 | Eng rerun | Lows: test count, `.error` with a typed decode error, optional `Landing.minute`, `PlanDrop.load`, `plan` returns `UUID?`, `EditResult` in Support, E19 details, R4 at medium | Mechanical | P5 | Claude Lows 1–5, 8, 9, 11 | Leave them |
| 83 | Eng rerun | Keep d7a; drop only `.placeBlock` and `anytimeBlockIDs` from PR 1 | Mechanical | — | The user's d7a stands; those two weren't part of it | Reopen d7 |
| 84 | Gate | d8a: keep the touch Move to Anytime in the task detail (`rec`) | Taste (approved by the user) | — | The user's reply on 2026-11-14 | No touch path until PR 3 |
| 85 | Gate | p1a: plan approved as-is (`rec`) | Approval | — | The user's reply on 2026-11-14 | Revise or reject |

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
