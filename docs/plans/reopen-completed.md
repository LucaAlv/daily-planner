# Plan: Reopen a recently completed task

Branch: `claude/reopen-completed-task-fa89f3` · Base: `main` @ 3764e98

## Goal

`docs/TODOS.md` → "3. Review": correct a block ticked by mistake on a day whose
review is finished. Today a completed task can't be reached once its day is
reviewed: there's no list of completed tasks, Today shows only today, and
Review offers only unreviewed or undecided days. The same holds for a task
closed with the Backlog's Complete. The owner approved the shape: a short list
of recently completed tasks on the Backlog tab, with Reopen.

### Not in this slice

- Cancelled (dropped or deleted) tasks. Reopen is the inverse of completing.
- A general archive, search or statistics of completed tasks.
- Bringing back blocks a review Done deleted when it finished the task (D16
  in `review-lifecycle.md`). Reopen can't know what they were.
- The session-versus-task question (TODOS, Review). Reopen keeps today's
  rule: a task is completed once any of its blocks is done.

## Design decisions

- **E1: `Todo.reopen(today:in:)` reopens every done block, then the task.**
  Each done block goes through `Block.reopen()` (outcome, tick time and actual
  time cleared), then `completedAt` is cleared, which also covers a task
  completed without a block. All blocks, because `Block.reopen` keeps the task
  completed while another block is done: a leftover done block would make a
  later untick or review leave the task completed (R6, R7 there). Blocks with
  other outcomes (moved, backlog) and open blocks are left alone. Refuses
  (returns nil, changes nothing) unless the task is completed and not
  cancelled (`isReopenable`).
  The trade-off: a session that really was done loses its confirmed time
  too, since only done blocks carry one. Reopen returns those times (all
  but the latest tick's) and the line names them, so the user can enter
  them again in the day's re-review.
- **E2: A reopened block on a past day returns its day to Review by the
  existing rule.** It's open, so `Block.isUndecided`, so
  `DayReview.unreviewedDays` lists the day again, and `Block.reviewCandidates`
  already fetches every open block before its end. No change to either. In
  Review the block sits under Not done and gets Tomorrow, Backlog or Drop (or
  Mark as Done, if the tick was right after all), as SPEC already says of a
  block ticked by mistake. Finishing the day again touches its existing
  `DayReview` (no second row), and the summary and the 14-day accuracy are
  derived from blocks, so the reopened block simply stops counting as done
  and its old actual time leaves the average.
  - Rejected: closing the past block straight as Backlog. One tap and the day
    stays reviewed, but it decides an outcome outside Review, a second path
    that could also pick wrongly (the block may deserve Tomorrow).
- **E3: A reopened block on today is open on Today again**, as an untick
  there leaves it. If tonight's review already ran, today is undecided again
  and the evening session offers it, as after any untick.
- **E4: Saves, and fails as `Todo.complete` does:** the error is rethrown with
  the change pending in memory, never `rollback()`, which would discard other
  pending edits in the shared context. The UI logs it, as for Complete.
- **E5: Where the task went is returned and said.** `reopen` returns a
  `Todo.Reopening`: the past days now back in Review, and the first day from
  today on with an open block afterwards (nil: the backlog). `ReopenNote`
  (Support, strings only, tested like `PlanAnnouncement`) turns it into one
  line, e.g. "Call the bank is back in the backlog. Monday is back in Review,
  on the Plan tab." The line shows in the UI and VoiceOver hears it.
- **E6: The list: last completed in the last 14 days, newest first.** By
  the task's latest completion (`Todo.latestCompletion`): its newest done
  block's tick, or `completedAt` for a task completed without a block. Not
  `completedAt` alone, which `markDone` keeps at the first completion, so a
  leftover block ticked by mistake weeks later wouldn't list the task. The
  window starts at the start of the day 13 days before today
  (`EstimateAccuracy.windowDays`, today included). Two bounded fetches,
  tasks with `completedAt` and done blocks with a tick in the window, are
  united by task (`recentlyCompleted(todos:doneBlocks:today:)`), cancelled
  ones left out. The window is the bound, as `BlockScope` bounds block
  fetches by day. Views build the queries from `today` in their init, so
  they follow midnight like `BlockQuery`.
- **E7: UI: a toolbar button on the Backlog that presents the list in a
  sheet.** Out of the way of capture, the same on iPhone, iPad and Mac.
  Hidden when the list would be empty: a modifier on the Backlog
  (`RecentlyCompletedEntry`) holds the same two queries. A sheet with its own `NavigationStack`, because the
  Backlog's stack path is typed `[Todo]` (`RootView`) and ⌘N clears it.
  - Rejected: a collapsed section under the backlog rows. It fights the empty
    state overlay and the reorder, and grows the list quick entry sits under.
  - Rows: title, and when it was completed (time for today, else the date),
    which goes under the title at accessibility text sizes.
    Reopen is a leading swipe (no full swipe, like the Backlog's, so VoiceOver
    lists it as an action) and the Mac's context menu. A row opens the task
    detail, which shows "Reopen Task" where "Mark as Complete" is for a
    backlog task. After Reopen, the list (or the detail) shows E5's line
    until it closes, and VoiceOver hears it at high priority.

## Files

- `Models/Todo.swift`: `isReopenable`, `Reopening`, `reopen(today:in:)`,
  `latestCompletion`, `isRecentlyCompleted(today:)`,
  `recentlyCompletedStart(today:)`, `recentlyCompletedDescriptor(today:)`,
  `recentlyDoneBlocksDescriptor(today:)`, `recentlyCompleted(todos:doneBlocks:today:)`.
- `Support/ReopenNote.swift` (new): the line.
- `Views/RecentlyCompletedView.swift` (new): the sheet's list, and
  `RecentlyCompletedEntry`, the Backlog's button and sheet.
- `Views/BacklogView.swift`: applies `RecentlyCompletedEntry`.
- `Views/TodoDetailView.swift`: Reopen Task in the backlog actions section.
- `Views/BacklogStyle.swift`: the sheet's minimum size on the Mac.
- Docs: `docs/TODOS.md` (the item), `docs/SPEC.md` (Screens, Backlog).

## Tests (hostless, `ReopenCompletedTests.swift`)

- One done block on a reviewed past day: block open, no actual time, task
  open and in the backlog, the day back in `unreviewedDays`; Reopening names
  the day.
- One done block on today: open on Today, no review day, planned today.
- Completed from the backlog with no block: back in the backlog.
- Two done blocks: both reopened, task open, the other one's confirmed time
  reported as cleared (and the latest tick's not).
- A later block deleted by D16: not brought back; moved and backlog blocks
  keep their outcome.
- An open later block (`Block.committed`): Reopening names its day.
- Refuses an open task and a cancelled one.
- Failed save: change pending, another todo's unsaved tick survives.
- Re-finishing: the reopened row has no choice; Backlog finishes onto the
  same `DayReview`; Done ticks it again, completes the task, and D16 deletes
  its later block.
- The list: window edge (13 days back in, 14 out), cancelled and open out,
  newest first; a task first completed 16 days back and ticked again two
  days ago is listed by that tick; a task found by both fetches once.
- `ReopenNote`: backlog, today, a later day, one and two review days, one
  and two cleared times, a cleared time on today.
- Not covered: Plan's per-day review sessions (`ReviewSessions` is private
  to `PlanView`, outside the hostless bundle).

## Hand checks (iPhone 17e simulator, debug launch arguments)

On the build after the second review round (aec1734):
- A 14-row list (`-sampleBlocks 13`'s 13 done tasks and today's ticked
  "buy stamps"): a row far down reopened; the line
  shows in the bar below the list, in view.
- The last remaining row reopened: the empty state and the bar together.
- Accessibility text size (AX3): rows stack; a row reopened after
  scrolling; the line is the list's first section and scrolls into view.
- Tonight's review at 19:00 with unsaved choices (a confirmed time,
  Backlog, Drop); a task done on an already-reviewed past day reopened; that
  day shown first; finished; tonight's review back with all three choices.
- The evening reminder (`-eveningReminderTest`) tapped with the sheet open:
  the sheet closes and Plan shows.

On earlier builds of this branch:
- Complete from the task detail, reopen from the list: back in the backlog.
- Tick a block, move the clock a day on (`-clockOffsetDays 1`), finish that
  day's review, reopen from the detail: back in the backlog, the day in
  Review with the block under Not done; finished again.
- The button hidden when the list is empty; dark mode.

Not checked by hand: the Mac (context menu, Esc, the sheet's size), iPad,
VoiceOver, AX5 on an iPhone SE width, and dark mode or the detail's Reopen
Task on the latest build.
