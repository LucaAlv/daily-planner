# Plan: Review and the block lifecycle

Branch: `claude/review-lifecycle-680036` · Base: `main` @ 9d97e15

**Status (2026-11-13): proposed, waiting on the open questions.** Q1–Q4 under
"Open questions" are product calls for the user. Until they're answered, D1,
D2, D3 and D5 carry the recommended answers. D4 and D6–D8 are engineering
decisions that follow from rules already decided. No code has changed.

## Goal

What happens to a task's blocks when one is done, undone, removed or carried
over was decided one rule at a time (evening-review R4 and R9, plan-tomorrow D15
and D16, plan-today D9 and its review fix). Five open items sit in the gaps
between those rules:

1. Issue #11, "Needs a UX decision": **a done block on a past day can't be
   marked not-done.** Done rows only offer confirm or adjust. "Mark as Not
   Done" appears only on blocks marked done inside the review.
   `DayReview.finish` already handles Tomorrow, Backlog and Drop on done
   blocks; only the UI path is missing.
2. `docs/TODOS.md`, Step 2: "Decide what 'Remove from Today' / 'Remove from
   Tomorrow' does to a completed task's replanned block (the task stays
   completed and leaves every list)".
3. `docs/TODOS.md`, Step 2: "Ticking a task done on Today keeps its open block
   on tomorrow (D16 runs only in review): clean it up on Today, or rely on
   Remove from Tomorrow".
4. `docs/TODOS.md`, Step 2: "D16: make the later-block cleanup independent of
   review row order (a done block sent to Tomorrow plus an open block of the
   same task marked Done)".
5. `docs/TODOS.md`, Step 1: "Catch-up shortcut: send a day's remaining
   not-done blocks to Backlog in one tap, if long catch-up reviews prove
   tedious" (plan-today R5).

### The rules as they stand

- **Completion.** A task is completed once any of its blocks is done
  (`Block.markDone`). Unticking a block reopens the task unless another of its
  blocks is done (`Block.reopen`).
- **Backlog.** Open tasks with no open block today or later
  (`Todo.isPlannable`). There's no list of completed tasks. Nothing outside
  Review can complete, cancel or delete a task.
- **D16** (plan-tomorrow T3, extended by plan-today's review fix). In
  `DayReview.finish`, a Done that ticks an open block of a task that was still
  open (so this tick is what finishes it) deletes the task's open blocks after
  today, plus any block this finish carried. Nothing is deleted in three cases:
  - Done on a block that was already done.
  - Done on a task another block had already finished.
  - Backlog.

  In each of those, the later block is deliberate replanning.
- **Remove from Today / Tomorrow** (plan-tomorrow D15, plan-today D9). It
  deletes an open block that's after today, or on today and not started yet
  (`Block.removeFromPlan`). An open task then returns to the backlog by
  derivation. **It's offered only in the Mac's context menu and as a VoiceOver
  action.** On iPhone and iPad a long press lifts the block, so there's no
  visible Remove.
- **An open block of a completed task is allowed on purpose**
  (`Block.committed`). Review's Tomorrow on one block of a task that another
  block completed plans more work on a task done once.
- **Review rows.** Done rows offer the time button and the adjust menu. The ⋯
  menu with Mark as Not Done appears only on open blocks moved into Done with
  Mark as Done (`ReviewSession.markedDone`). `finish` already gives a done
  block Tomorrow, Backlog or Drop: `close` unticks it first. The tests are
  `tomorrowOnADoneBlockMovesItAndPlansTheTargetDay`,
  `backlogOnADoneBlockKeepsCompletionFromAnotherDoneBlock` and
  `dropOnADoneBlockCancelsTheTodoAndUndoesItsCompletion`.

### How the items connect

- **Item 4 can't happen today.** A done block gets a not-done choice only
  through the UI that item 1 adds, so item 1 makes item 4 reachable. Item 4
  lands first.
- **Items 2 and 3 are about the same state:** a completed task with an open
  block still ahead. Item 3 decides how often it arises, and item 2 decides
  how it ends.
- **Item 1 and item 5** both change the review's rows.

### Not in this slice

- **Correcting a day whose review is complete.** A block ticked by mistake on
  such a day still can't be marked not done, because the day no longer shows in
  Review. Item 1 covers the days under review: unreviewed past days, and today
  in the evening. A todo is proposed under "Docs".
- **A visible Remove from Today/Tomorrow on iPhone and iPad** (R5). It's in
  scope only if Q3 is answered "Leave it". Otherwise it becomes a todo.
- **Issue #11's CloudKit items.** The store is local-only.
- **App-wide undo.** It's its own todo.
- **The catch-up shortcut**, unless Q4 says to build it (D5).

## Decisions

### Product decisions (recommended answers to Q1–Q4)

- **D1 (item 1, Q1): Every done row offers Mark as Not Done.**
  - It goes in a ⋯ menu after the time button and the adjust menu, as marked
    rows already have.
  - It moves the row to Not done with no outcome chosen, the mirror of Mark as
    Done, and clears a confirmed time (a re-review's prefill).
  - The row's ⋯ then offers Mark as Done, which puts it back in Done,
    unconfirmed.
  - Nothing is written until Finish. There, `close` unticks the block and gives
    it the outcome, as it already does.
  - Today's done blocks get it too, during the evening review. That keeps one
    rule for every done row, and the alternative (unticking on Today) means
    leaving the review.
  - VoiceOver: the done row's actions gain "Mark as Not Done".
  - Rejected:
    - Past days only. Today's blocks can be unticked on Today, but then one
      kind of row follows two rules.
    - Tomorrow · Backlog · Drop straight in the done row's ⋯. It saves a tap,
      but the row jumps to Not done with an outcome already picked, and its
      menu reads differently from the not-done row's.

- **D2 (item 2, Q2): Removing a completed task's block leaves the task
  completed.**
  - Remove from Today/Tomorrow deletes the block, as for an open task. The task
    stays completed and so stays out of every list.
  - The block was a leftover session of a finished task. Without it, the task
    is in D16's end state: finished, with nothing planned.
  - No code change: a test pins the behaviour, and `removeFromPlan`'s doc
    comment says so.
  - Rejected:
    - Reopening the task, so it returns to the backlog. Nothing outside Review
      can complete or delete a backlog task, so a task meant to be done would
      sit there until it's planned, missed and dropped.
    - Two actions on a completed task's block: Remove (it stays done) and Back
      to Backlog (it reopens). That's a second item for a rare case, on a menu
      only the Mac and VoiceOver have.

- **D3 (item 3, Q3): When a tick on Today finishes a task, Today asks about its
  later blocks.**
  - **When it asks.** The tick finishes the task (it was open before, the same
    test as D16), and the task has other blocks that Remove from Today/Tomorrow
    would take off.
  - **The dialog.** A confirmation dialog: "Write the report is also planned
    for Thursday", with **Remove from Thursday** and **Keep**.
  - **Remove** deletes those blocks through `removeFromPlan`. The task stays
    completed (D2).
  - **Keep** changes nothing.
  - **A tick on a task another block had already finished asks nothing.** As
    in D16, its later block is deliberate replanning.
  - **Why not delete on the tick, as D16 does in review?** A tick on Today is
    one tap and often a stray one: R10 took tomorrow's checkboxes away for that
    reason. An untick couldn't bring the deleted blocks back. Review is a
    deliberate step, so D16 stays automatic there.
  - **Why not rely on Remove from Tomorrow?** iPhone and iPad have no visible
    Remove. The block would stay on tomorrow, count in its capacity, show on
    Today the next day and come back in that night's review.
  - Rejected: an action on the ticked row in tonight's review (the row already
    reads "Also planned Thu"). It wouldn't interrupt, but it needs more draft
    state, the block stays put until the review, and it never goes if the
    review is skipped.

- **D5 (item 5, Q4): No catch-up shortcut yet.**
  - **Why wait.** The todo's own condition is that long catch-up reviews prove
    tedious. The morning gate, which makes catch-ups common, shipped today
    (#37), so there's no evidence yet. Each not-done row is already a single
    tap on a segmented control.
  - **The risk.** A bulk button invites sending everything to the backlog
    unread, which is what the review is there to prevent.
  - **Keep the todo, reworded with this design,** so it's about an hour's work
    when it's wanted:
    - "All to Backlog" in the Not done section's header. It shows only on past
      days (a catch-up, not tonight's review), and only when two or more rows
      have no outcome.
    - It sets Backlog on the not-done rows that have no outcome. Rows with a
      choice keep it.
    - It changes the draft only, so every row can still be changed until
      Finish.
    - VoiceOver gets the same action. The model side is one draft method, with
      no model change.

### Engineering decisions

- **D4 (item 4): D16 follows the review's end state, not the row order.**
  `finish` reads every choice first, then applies them in two passes:
  1. The not-done choices: Tomorrow and Backlog. Drops are collected, as now.
  2. The Done choices.

  So a done block sent to Tomorrow is unticked before any Done row runs. A
  Done that ticks another block of the same task sees the task open and
  finishes it, whichever row comes first.
  - **That's the answer the existing test already gives for two open blocks**
    (`doneAndTomorrowOnOneTodoLeaveNothingAfterToday`). The task is done, so the
    block Tomorrow carried is deleted. The task's completion date also becomes
    this tick's, not the date of the tick the review just undid.
  - **What happens today in the other order.** The Done row sees the task
    completed by the block that isn't unticked yet, so it finishes nothing. The
    carried block stays, and `completedAt` keeps the date of a tick the review
    undid.
  - **Unchanged:**
    - A task already finished by a block that stays done (on another day, or
      a confirmed row) isn't finished by this review, so nothing is deleted.
    - Drops still run last.
  - **Rejected: judging by the state before the review** (the task was
    completed, so delete nothing). It would leave a done task with a block its
    own Done row says isn't needed, and contradict the two-open-blocks test.

- **D6: Not-done marks live in `ReviewDraft`, tied to the tick they were made
  against.**
  - `ReviewDraft` gets `notDoneMarks: [UUID: Basis]`, set only for a done,
    unlocked block, as `.done(completedAt:)`.
  - A mark applies while the block is still done with that `completedAt`:
    - **Untick on Today.** The block is open, so it's in Not done anyway, and
      a choice made against the done block no longer applies.
    - **Re-tick.** The block gets a new `completedAt`, so the mark no longer
      applies and the row is back in Done.
  - **No observation watch, unlike `ReviewSession.markedDone`.** An open block
    has no tick time to compare against; a done block does.
  - **`countsAsDone` reads the marks itself,** so `DaySummary` and its tests
    keep their signature.
  - **`ReviewSession.toggleMark(_:)` replaces `toggleMarkedDone(_:)` at the
    call site.** On a done block it toggles the not-done mark; on an open block,
    Mark as Done. Either way it clears the choice and the unconfirmed time, as
    now.

- **D7: D3's "later blocks" are the blocks Remove would take off.**
  - It's a model function in `Models/Plan.swift`, next to `removeFromPlan`:
    `Block.leftBehindByTick(today:now:)`. The name gets settled while
    implementing.
  - It returns nothing unless this block and its task are both open, so a
    tick here would finish the task.
  - Otherwise it returns the task's other open blocks that
    `isRemovableFromPlan(today:now:)` allows: any day after today, or today and
    not started.
  - Today calls it before the tick, so it's a plain function that hostless
    tests reach. `BlockEditing` doesn't change.

- **D8: How the dialog names the blocks.**
  - By the earliest block's day: "later today", "tomorrow", a weekday within a
    week, else the date.
  - With blocks on more than one day: "Thursday and 1 more day".
  - At Remove, `removeFromPlan` checks each block again: one that started or
    closed in the meantime is skipped. If the task is open again by then (a
    sync), nothing is removed.

## Design

### `DayReview.finish` (D4)

```
let decided = Block.review(on: start, from: blocks).compactMap { block in
    draft.choice(for: block).map { (block, $0) }   // every choice read before any change
}
for (block, choice) in decided where choice isn't .done   // Tomorrow, Backlog; Drop collected
for (block, choice) in decided where choice is .done      // tick; finished if the task is open now
drops (unchanged), then the D16 cleanup (unchanged)
```

The doc comment adds that the Done pass runs after the not-done pass, so D16,
like Drop, doesn't depend on the order of the rows.

### Review rows (D1, D6)

| Row | Trailing | ⋯ menu |
| --- | --- | --- |
| Done (ticked, or marked done) | time button, ± menu, ⋯ | Mark as Not Done |
| Not done (open, or a done block marked not done) | ⋯, outcome picker below | Mark as Done |
| Already decided | caption | none |

The glyph, the bar and "Later today" follow the section, as now. A done block
marked not done is never "Later today", which needs an open block.
`ReviewRow.Model.isMarkedDone` goes: every done row has the menu. At
accessibility sizes the done controls already move under the title, so a third
control fits, as it does on marked rows today.

### Today's tick (D3, D7, D8)

```
TodayView onToggle(block)            (timeline and Anytime strip)
  ├─ later = block.leftBehindByTick(today:, now:)     // before the tick
  ├─ editing.toggle(block, at: now)
  └─ later non-empty → cleanup = (title, later) → .confirmationDialog
        Remove from Thursday → editing.remove(each, today:, now:)
        Keep                 → nothing
```

## Files

| File | Change |
| --- | --- |
| `Models/Review.swift` | `finish` in two passes (D4); not-done marks in `ReviewDraft`, `ReviewSession.toggleMark` (D6) |
| `Models/Plan.swift` | `Block.leftBehindByTick(today:now:)` (D7), and `removeFromPlan`'s comment on a completed task (D2). Nothing else: the anytime batch may also edit this file |
| `Views/ReviewView.swift` | ⋯ on every done row, the VoiceOver action, `isMarkedDone` removed (D1); a preview with a ticked block marked not done |
| `Views/TodayView.swift` | the confirmation dialog (D3, D8) |
| `DailyPlannerTests/ReviewTests.swift`, `PlanTests.swift`, `DaySummaryTests.swift` | See Tests |
| `docs/SPEC.md`, `docs/TODOS.md`, issue #11 | See Docs |

`DaySummary.swift`, `BlockEditing.swift`, `BlockView.swift`, `AnytimeStrip.swift`
and `PlanDayView.swift` don't change.

## Steps

One PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS test
build on every `DailyPlanner/**` commit.

1. **D4.** Write the order tests first and watch the `doneFirst: false` case
   fail. Then split `finish` into two passes. Commit.
2. **D6.** Not-done marks in `ReviewDraft`, plus `toggleMark`, with tests.
   Commit.
3. **D1.** `ReviewView` rows, the VoiceOver action, and a preview: "Yesterday,
   ticked by mistake", a done block marked not done with Backlog chosen.
   Commit.
4. **D7, D8, D3.** `leftBehindByTick` with tests, then Today's dialog. Commit.
5. **D2.** The pinning test and the comment. It can ride along with step 4.
6. **Docs** (see Docs). Tick issue #11's item once the PR is open.
7. **Verify.** Run
   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   then the iOS simulator build, then the manual checks below.

## Tests

Hostless, in `DailyPlannerTests`, with the existing `Store` helpers. "Ticked"
means `doneBlock(_:day:)`. A not-done choice on a ticked block is made against
its done state, as the new UI does.

- **`ReviewTests`, D4:**
  - `@Test(arguments: [true, false])`: a ticked block gets Tomorrow and an open
    block of the same task gets Done, in both row orders. Afterwards there's no
    open block after today, the ticked block is moved, the other is done, and
    `completedAt` is `now`.
  - The same with a third block of the task ticked two days earlier. In both
    orders the carried block stays and `completedAt` stays that day.
  - A confirmed done row and an open block given Done, in both orders. Nothing
    is deleted, since the task was finished before the review.
  - The existing D16 tests pass unchanged: `doneAndTomorrowOnOneTodoLeaveNothingAfterToday`,
    `doneOnAnAlreadyDoneBlockKeepsALaterBlock`,
    `doneOnAnOpenBlockOfACompletedTodoKeepsALaterBlock`,
    `doneRemovesABlockJustCarriedToToday`,
    `failedFinishRestoresLaterBlocksDeletedByDone`.
- **`ReviewTests`, D6:**
  - Marking a ticked block not done: `countsAsDone` is false, `choice` is nil
    (a prefilled confirmed time is cleared), and `isComplete` is false until an
    outcome is chosen. A Backlog choice then applies, and Finish unticks the
    block and closes it as backlog.
  - Toggling the mark back: the block counts as done, with no choice.
  - An untick on Today ends the mark's effect: the row is open, and a choice
    made while marked no longer applies. A re-tick (new `completedAt`) puts the
    row back in Done.
  - A mark on an open or a locked block does nothing.
  - `ReviewSession.toggleMark` on an open block still marks it done, and the
    existing mark tests (`unmarkedBlockKeepsItsChoiceAcrossATick`,
    `failedFinishKeepsMarksForTheRetry`) pass.
- **`DaySummaryTests`:** a ticked block marked not done doesn't count as done.
  The planned count and minutes are unchanged, and after Backlog it's still not
  done.
- **`PlanTests`:**
  - D2: `removeFromPlan` on a completed task's later block deletes the block.
    The task keeps `completedAt` and isn't in `Todo.backlog`.
  - D7: `leftBehindByTick` on an open block of an open task returns the task's
    open blocks after today and its not-started blocks on today. It leaves out
    the block itself, started or missed blocks on today, past days and closed
    blocks.
  - D7: it returns nothing for a done block (an untick) and for a block of a
    task that's already completed or cancelled.

## Manual verification

On the iPhone 17 Pro and iPad simulators (iOS 26) and on the Mac. Use
`-clockOffsetDays` (plan-today E5) to make a day "yesterday".

- **Mark as Not Done (D1):**
  - Tick a block, relaunch with `-clockOffsetDays 1` and review yesterday. ⋯ →
    Mark as Not Done moves the row to Not done, and the summary's Done count
    drops by one.
  - Pick Backlog and Finish. The task is back in the Backlog.
  - Mark as Done instead brings the row back to Done, unconfirmed.
  - On a re-review, a confirmed row marked not done loses its time.
  - VoiceOver offers "Mark as Not Done" on done rows.
  - At accessibility sizes the three done controls wrap under the title.
- **Today's tick (D3):**
  - Give a task a block today and one tomorrow: plan it on Plan Today while an
    unreviewed past block of it exists, then carry that block to tomorrow in
    the evening review.
  - Tick today's block. The dialog names Tomorrow. Remove takes tomorrow's block
    off Plan, and the capacity bar drops. Keep leaves it.
  - Ticking a task with no later block shows no dialog.
  - Ticking from the Anytime strip behaves the same.
  - VoiceOver focus comes back to the block after the dialog.
  - Check on iPhone, iPad and the Mac.
- **Row order (D4):** it's covered by the tests. By hand: a task with a ticked
  09:00 block and an open 15:00 block. Mark 09:00 not done → Tomorrow, mark
  15:00 done, Finish. Nothing for the task is on tomorrow. Then repeat with the
  times swapped.

## Risks

- **R1: The dialog right after a tick (D3).** On iPhone the dialog, the done
  haptic and the tick animation all happen at once. A multi-session task also
  asks each time its first session is ticked. Check it on the simulator. If it
  grates, the fallback is Q3's review option.
- **R2: Overlap with the parallel batches.** The anytime batch may add
  functions to `Models/Plan.swift` and touch `TodayView`'s Anytime strip wiring.
  This batch adds one function at the end of `Plan.swift`'s `Block` extension
  and one dialog in `TodayView`. Whoever merges second rebases; the hunks are
  small.
- **R3: D4 changes which date `Todo.completedAt` keeps in one row order.** Only
  `Todo.isOpen` and the review hint's `completedAt != nil` read it, and the
  hint takes its day from the blocks, so nothing on screen changes.
- **R4: D1 lets a review undo a confirmed time on a past day,** which changes
  that day's figures and the 14-day accuracy. That's intended, since it's a
  correction, and the summary shows it before Finish.
- **R5: There's no visible Remove on iPhone and iPad.** D2 only matters where
  Remove exists (the Mac and VoiceOver). D3 is the touch path for item 3's
  case. A leftover block of a completed task from Review's Tomorrow, which is
  deliberate, can still only be removed on the Mac. This becomes a todo.

## Docs

**`docs/SPEC.md`:**

- **§ 3 Done blocks:** add "A block ticked by mistake can be marked not done;
  it then gets an outcome like the others."
- **§ 2 Interactions:** add "Ticking the block that finishes a task asks whether
  to remove the task's blocks planned later."

**`docs/TODOS.md`:**

- Tick items 2, 3 and 4.
- Reword item 5 with D5's design, and keep it open.
- Add "Remove from Today/Tomorrow by touch on iPhone and iPad: today it's
  only in the Mac context menu and VoiceOver (a long press lifts the block)"
  (R5).
- Add "Correct a block ticked by mistake on a day whose review is finished
  (the day no longer shows in Review)".

**Issue #11:** tick "A done block on a past day can't be marked not-done", with
a comment that links the PR.

## Open questions

Each one is for the user. The first option is the recommendation, and the
decision above assumes it.

- **Q1 (item 1 → D1): Where can a done row be marked not done?**
  - **Every done row**, via ⋯ → Mark as Not Done. *(Recommended)*
  - Past days' done rows only.
  - The three outcomes straight in the done row's ⋯ menu.
- **Q2 (item 2 → D2): Remove from Today/Tomorrow on a completed task's block
  does what to the task?**
  - **The task stays done:** the block is deleted, and the task leaves every
    list. *(Recommended)*
  - Back to Backlog: the task is reopened.
  - Offer both as separate actions.
- **Q3 (item 3 → D3): A tick on Today finishes a task that's planned again
  later. What happens to the later blocks?**
  - **Ask on the tick:** "Also planned for Thursday", with Remove or Keep.
    *(Recommended)*
  - Remove them on the tick (D16 on Today). An untick won't bring them back.
  - Offer the removal on that row in tonight's review.
  - Leave them, and make Remove visible on iPhone and iPad.
- **Q4 (item 5 → D5): Build the catch-up shortcut now?**
  - **Not yet.** Keep the todo with D5's design, and revisit once the morning
    gate has been used for a while. *(Recommended)*
  - Build it in this PR: "All to Backlog" on past days' Not done sections.
