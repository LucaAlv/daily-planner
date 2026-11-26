# Plan: Settings › timeline hour range

Branch: `claude/parallel-todo-work-32c20c` · Base: `main` @ c88dcbc (Plan Tomorrow drag shipped in #25)

## Goal

A Settings screen where you choose the hours Today and Plan Tomorrow show. From
`docs/TODOS.md` › "Settings":

- Timeline hour range (UI must only write valid pairs: start 0–23, end 1–24,
  end > start; `TimelineHours` falls back to 6–24 as a safety net)

A narrower range makes two parked problems reachable, so this slice handles them too:

- "Drop flow: define what happens when a task is longer than the visible hour
  range" (`docs/TODOS.md` › Plan tomorrow), which said it was out of reach
  "until Settings can narrow the range".
- R9 in `docs/plans/today-block-drag.md`: the grid jumps when a drop shrinks
  the range. D11 accepted that because "no UI creates such a block yet.
  Revisit with the Settings screen." This slice covers part of it (D4) and
  leaves the rest as a TODO.
- A range that ends before the evening leaves now outside it. Past blocks
  must still look missed, and opening Today must show the right end of the
  day (D5).

Built in parallel with the review day summary (`worktree-review-day-summary`),
so it stays out of that branch's files: `Review.swift`, `ReviewView.swift`,
`PlanView.swift`, `Block.swift` and their tests. It does touch `DayTimeline.swift`,
but only in `TimelineScroller`, far from that branch's one hunk there
(`TimelineDrop.perform`).

### Not in this slice (stay unchecked)

- Evening reminder and the calendar settings. Each adds its own section to
  `SettingsView` later.
- Settings from the Plan tab on iPhone. `PlanView` owns that toolbar and is
  on the day-summary branch. Today is the tab the range belongs to. (TODO
  added.)
- R9 when the removed hours are on screen (see D4). (TODO added.)
- Settings sync. The range stays per device in `UserDefaults`, as
  `TimelineHours` already says.

*Since then the capacity bar no longer counts this range: it counts the
working hours, within it (`docs/plans/capacity-hours.md`).*

## Decisions

- **D1: Where Settings lives.** On the Mac it's a `Settings` scene, so it's
  under Daily Planner › Settings… (⌘,), the platform's place for it. On iPhone
  and iPad it's a gear button on Today's leading toolbar edge that opens a
  sheet. SPEC fixes the tabs as Backlog · Today · Plan, so Settings isn't a
  fourth tab. The leading edge keeps the gear apart from the timeline's Now
  button, which comes and goes on the trailing edge.
- **D2: Controls.** There are two pickers, Starts and Ends, under a Timeline
  section. Each lists only hours that keep the pair valid
  (`TimelineHours.startChoices`/`endChoices`), so no choice can make the
  timelines fall back to 6–24. `with(start:)` and `with(end:)` clamp, and the
  view always writes both keys. A corrupt stored pair shows as the default it
  falls back to, and the first edit heals it instead of snapping back. The
  start is written first, so every pair in between is valid too.
- **D3: A task longer than the range never runs past midnight.** A task
  longer than the range still starts at the range's start, and the timeline
  widens to fit it. If it would then run past midnight, `Todo.plan` refused
  it, and the drop, Add to Tomorrow or estimate prompt silently created
  nothing (for example, a 6h task on 20:00–24:00). Now `BlockDrag.placedStart`
  and `appendedStart` move such a block earlier so it ends at midnight (18:00
  in that example), and the timeline widens to show it. Tasks that fit are
  unchanged. Moves are unchanged too: the drawn range always fits the blocks
  already on it. While the task hovers, and while its estimate prompt waits,
  its time pill sits on the first line and shows the real start. Its ghost is
  clipped to the range until the drop widens it.
- **D4: Keep the time at the top when the start hour changes (R9, option B).**
  `TimelineScroller` follows the scroll offset in a plain class, so following
  it doesn't redraw every scroll frame. When `hours.start` changes on the same
  day, the view scrolls by the hours gained or lost, without animation. The
  content skips animation for that change (`.transaction(value: hours.start)`),
  otherwise the reflow would slide past and settle back. Two cases are
  covered:
  - a drop that shrinks the widened range (the only block before the Settings
    start moved later);
  - a Settings change while the timeline shows: live on the Mac, behind the
    sheet on iPhone.

  A day change still aims at now, through the same `onChange`, so the two
  can't race. `disablesAnimations` also stops the ghosts' and the time pill's
  own `.animation(_:value:)` for that update.

  Limits, which the code comment states:
  - A view at the top stays at the top when the start moves earlier, so the
    added hours show. That covers a D3 task placed above the range, and a
    Settings change made while the view is at the top.
  - A shrink can't scroll above the top. When the removed hours are on
    screen, as they are when the early block was just dragged, the grid
    would still move up by the part of them that was visible. Since then
    (R9's follow-up), `DayTimeline` takes the Settings range too, so it
    tells block changes from Settings changes: after a block change it
    keeps drawing the hours it can't scroll by (`TimelineHold`) until they
    scroll out of sight or the view goes away. A Settings change still
    moves the grid, so ⌘, applies live.
- **D5: Now outside the range.** Before, `TimelineScroller` passed the now
  minute to the content only when it fell inside the hours. Once the range
  ended at 17:00, the evening turned past open blocks back into "upcoming",
  for VoiceOver too. Now the content gets the real now for block states, and
  a separate `nowLineMinute` for the line and the gutter labels. When now is
  past the range's end, opening Today scrolls to the end of the day instead of
  to the first block. Before the start, it still shows the first block or the
  top, which is also the nearer edge. There's no Now button when there's no
  line to scroll to.
- **D6: Short ranges.**
  - Plan Tomorrow's timeline fills at least the visible height, so a drop
    below the last line lands in the last slot instead of being refused. Its
    empty-state message used to sit over that dead area.
  - The Ends picker reads "Midnight" for 24 (`TimelineHours.endLabel`). The
    grid's gutter keeps "0:00", because its position gives that label
    context.

## Files

| File | Change |
| --- | --- |
| `Views/SettingsView.swift` | New: `SettingsView` (Form), iOS `SettingsSheet`, previews on their own defaults |
| `DailyPlannerApp.swift` | macOS `Settings` scene |
| `Views/TodayView.swift` | iOS gear toolbar item and sheet |
| `Support/TimelineHours.swift` | `startChoices`, `endChoices`, `with(start:)`, `with(end:)` |
| `Support/BlockDrag.swift` | `endingByMidnight` for new blocks (D3) |
| `Views/DayTimeline.swift` | `TimelineScroller`: offset tracking, `Anchor` onChange, `keepTopTime` (D4), end-of-day scroll (D5). `TimelineContent`: `nowLineMinute` (D5), `pillPosition` (D3), drop-target min height (D6) |
| `DailyPlannerTests/TimelineTests.swift`, `BlockDragTests.swift` | Choices, clamping, midnight placement |

## Verification

- Hostless tests: the choices and clamping in `TimelineHoursTests`, and
  midnight placement in `BlockDragPlaceTests`/`BlockDragAppendTests`.
- iOS simulator:
  - Open the gear sheet, change the range, and check that Today and Plan
    Tomorrow follow and that the capacity bar's free time changes.
  - With a range ending at 17:00, open Today in the evening. Past open
    blocks look missed, and the view shows the end of the day.
  - Drop a 6h task on 20:00–24:00 and check that it lands at 18:00.
- Mac: Settings opens with ⌘, and Today follows live while the window is open.
