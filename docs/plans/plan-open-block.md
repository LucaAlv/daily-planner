# Plan: Open a task from Plan's blocks, with Remove in its detail

Branch: `claude/plan-open-block-93fb46` · Base: `claude/plan-remove-touch` (Open in the Mac's block menu, the empty-day hint during a drag)

## Goal

`docs/TODOS.md` › "Remove from Today or Tomorrow for sighted touch users on Plan's
timeline blocks". On iPhone and iPad Remove is a VoiceOver action only, because a
long press lifts the block (review-lifecycle R5), and Plan's blocks can't be opened
(anytime-blocks D11), so a Remove button had nowhere to live.

**Owner decision, 2026-11-18: D11 is reversed.** A tap on a Plan block or strip row
opens its task, as on Today, and that detail carries Remove. Plan's checkboxes stay
as they are (none), and so does everything a hold or a long press does.

### Not in this slice

- A checkbox on Plan, or a tick from the detail: Plan is still for planning (R10).
- Opening a block under 64 pt wide by touch. A tap past the checkbox is all it gets,
  and Plan has none on either day, so there they do open (line 50 stays unticked).
- Mac and iPad pointer extras beyond what Today's detail already has.

## Design decisions

- **D1: Both day sides pass the opener.** `PlanDayView` gives `DayTimeline` an
  `onOpen` and `AnytimeStrip.Actions` an `open`, today and tomorrow alike. The tap
  that clears the touch selection still runs first, so a tap on a selected block
  opens it and clears the selection, as on Today. The hold, the grabber and the
  strip's long-press menu are untouched. Return opens a focused block on the Mac,
  as on Today.
- **D2: A push, not a sheet.** The proposal was a sheet with its own stack and a Done
  button. `RootView` already puts Plan in a `NavigationStack`, exactly like Today, so a
  `navigationDestination(item:)` on `PlanDayView` is the same few lines and the same
  screen as Today's. It can't collide with the estimate prompt, which is a sheet on
  the same view: a push covers the backlog and the timeline, so no drop can start while
  it's open, and a sheet would have left the prompt and the detail queuing for one
  presentation slot. The iPhone drawer is covered too. Opened state is the tapped
  `Block`, so the detail can ask it live.
- **D3: The detail closes when its reason goes.** `PlanDayView` sets the opened block
  to nil when: `day` changes (the Today · Tomorrow switch, the standard day flipping
  at the evening start), `clock.today` changes (a tomorrow that's now today keeps its
  `day`, but not what Remove means), the block leaves the day's blocks (removed, task
  deleted, carried), or an evening-reminder tap arrives (`reminder?.tapCount`, as
  `SettingsSheet` does). Review taking over removes `PlanDayView`, which should pop
  the push with it, but it doesn't: the stack keeps the detail. Found on the
  simulator (evening start passing under an open detail), fixed with a
  `PlanDetailGate` that `PlanView` bumps when Review shows and the detail
  closes itself on.
- **D4: Remove, titled as the menu item.** "Remove from Today" or "Remove from
  Tomorrow" (the existing `BlockRemoval.title`), destructive, offered while the block is
  open and `removal.allows` it. The detail redraws every minute on today (`ticking`),
  so a block that starts while it's open loses the action. The tap re-checks `allows`
  first: if the rule has refused the block meanwhile, the detail stays. VoiceOver
  hears that it can't be removed; a sighted user sees the row go with the next
  minute's redraw. Otherwise it closes the detail and calls the same `removal.perform` as the
  menu and VoiceOver, with "<title> removed" and the unsaved note via
  `EditResult.announcement`, posted with `announceEdit` since the pop moves focus.
- **D4b: No open mid-drag.** `DayTimeline` refuses a tap while a block is lifted;
  the strip's rows call `PlanDayView.open` directly, so it checks `isBlockLifted`
  (set in `blockDragChanged`) too. Today's strip is left alone. A timeline that
  goes away mid-lift (Plan rebuilds it when the day flips between today and
  tomorrow, or the layout changes) now reports the end of the lift from
  `onDisappear`, so the flag can't stick.
- **D5: `TodoDetailView` takes a list of block actions.** `BlockAction` gains a `role`,
  and `blockAction` becomes `blockActions: [BlockAction]`, one section as now. Today
  passes zero or one, so its detail is unchanged.
- **D6: Move to Anytime and Move to Timeline come along.** Plan's detail offers
  "Move to Anytime" for an open timed block and "Move to Timeline" for an open strip
  row (when it fits), through `editing.makeAnytime` and `makeTimed`, with the
  announcements the strip row and the menu use. The detail stays open, and the
  actions follow the block's new kind.
- **D7: Nothing else differs from Today's detail.** `showsBacklogActions` stays false,
  so a planned task has no Mark as Complete or Delete Task. Title, estimate,
  checklist and notes are the same.
- **D8: Doc comments follow the new rule.** `DayTimeline.onOpen`, `onToggle` and
  `removal`, `AnytimeStrip.Actions`, `BlockRemoval` and `PlanDayView`'s header.

## Files

| File | Change |
| --- | --- |
| `Views/PlanDayView.swift` | Opened block, `onOpen`/`open`, the destination, live actions, closing (D3), `PlanDetailGate` |
| `Views/PlanView.swift` | Bumps the gate when Review takes over (D3) |
| `Views/TodoDetailView.swift` | `BlockAction.role`, `blockActions` (D5) |
| `Views/TodayView.swift` | Passes `[action]` |
| `Views/DayTimeline.swift`, `AnytimeStrip.swift`, `BlockView.swift` | Doc comments only (D8) |
| `docs/TODOS.md`, `docs/SPEC.md` | Tick, and Step 2's tap-to-open sentence |

No model change: `Block.isRemovableFromPlan` is another branch's.

## Hand checks (iOS simulator, iPhone 17)

- Plan › Tomorrow: tap a block, the detail opens; Remove closes it, the block is gone
  and the task is in the backlog drawer. Tap a strip row: it opens.
- Hold a block: it lifts and moves; the grabber resizes. A tap on a selected block
  opens it and clears the selection.
- Plan › Today: a block that has started shows no Remove, and one that starts while
  the detail is open loses it. Today's Move to Anytime is unchanged.
- Drop a task with no estimate with a detail open and just after closing one: the
  estimate prompt still appears.
- Once at accessibility Dynamic Type, once in dark mode.
