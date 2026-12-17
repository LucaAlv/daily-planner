<!-- /autoplan restore point: "/Users/luca/Projects/daily-planner/.claude/worktrees/quick-entry-keyboard-1c7b28/.gstack/tmp/autoplan/claude-review-lifecycle-680036-autoplan-restore-20261113-203159.md" -->
## URGENT, outside this plan

None.

## Implementation plan
# Plan: Review and the block lifecycle

Branch: `claude/review-lifecycle-680036` · Base: `main` @ 9d97e15

**Status (2026-11-14): implemented on this branch.** At the /autoplan gate
the user took every recommendation: Q1–Q4 as recommended below, and both User
Challenges (session versus task; Backlog on a done block) stay as written. D4
and D6–D8 are engineering and design decisions that follow from rules already
decided. Steps 1–6 are done; the tests pass on macOS and on the iPad Pro 13"
simulator (iOS 27.2), which covers R9, and the iOS simulator build succeeds.
Not checked by hand: the manual verification list below, on any device.
Small departures: `shownMinutes` puts a confirmed time first, since the round
trip after an adjust needs it; a task already planned on the target day is
`carry(to:)` with nothing added, as before, so `stays(on:)` covers only days
before the target; the `carry` helper takes no `today:`, because the category
already holds it; and only the new hints say "today" or "tomorrow".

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
  (`Todo.isPlannable`). There's no list of completed tasks. Outside Review,
  only a tick on Today completes a task, and nothing cancels or deletes one.
- **D16** (plan-tomorrow T3, extended by plan-today's review fix). In
  `DayReview.finish`, a Done that ticks an open block of a task that was still
  open (so this tick is what finishes it) deletes the task's open blocks after
  today, plus any block this finish carried. Nothing is deleted in three cases:
  - Done on a block that was already done.
  - Done on a task another block had already finished.
  - Backlog.

  In each of those, the later block is deliberate replanning. A block already
  planned on today also stays (`doneKeepsABlockAlreadyPlannedToday`): D16 looks
  only after today.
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
  how it ends. It also arises on purpose from Review's Tomorrow on a task
  another block finished, and from a review Done that keeps a block already
  planned on today.
- **Item 1 and item 5** both change the review's rows.

### Not in this slice

- **Correcting a day whose review is complete.** A block ticked by mistake on
  such a day still can't be marked not done, because the day no longer shows in
  Review. Item 1 covers the days under review: unreviewed past days, and today
  in the evening. A todo is proposed under "Docs".
- **A visible Remove from Today/Tomorrow on iPhone and iPad** (R5). It becomes
  a todo; item 3 no longer depends on it (D3). If Q3 is answered "Leave it",
  this plan goes back for re-planning with a touch design.
- **Issue #11's CloudKit items.** The store is local-only.
- **App-wide undo.** It's its own todo.
- **The catch-up shortcut**, unless Q4 says to build it (D5).

## Decisions

### Product decisions (recommended answers to Q1–Q4)

- **D1 (item 1, Q1): Every done row offers Mark as Not Done.**
  - It goes at the end of the done row's ± (adjust) menu, below a divider, so
    every done row keeps its two controls. Rows marked done lose their ⋯ for
    the same reason; not-done rows keep ⋯ with Mark as Done.
  - It moves the row to Not done with no outcome chosen, the mirror of Mark as
    Done, and clears a confirmed time (a re-review's prefill).
  - The row's ⋯ then offers Mark as Done, which puts it back in Done,
    unconfirmed.
  - Nothing is written until Finish. There, `close` unticks the block and gives
    it the outcome, as it already does.
  - If another block of the task is still done, the task stays completed after
    Finish (`Block.reopen`): Backlog then puts it in no list, and Tomorrow plans
    more work on a done task, as `tomorrowOnACompletedTodoKeepsItCompleted`
    already pins. D8 makes the row say so before Finish ("Still done <day>"),
    and the decided caption then reads "Not done", not "In Backlog".
  - Today's done blocks get it too, during the evening review. That keeps one
    rule for every done row, and the alternative (unticking on Today) means
    leaving the review.
  - VoiceOver: the done row's actions gain "Mark as Not Done". After either
    toggle, VoiceOver announces "Moved to Not done" or "Moved to Done" at
    high priority, as `BacklogView.announceSaveFailure` does, and focus stays
    on the moved row (`AccessibilityFocusState` keyed by block id). Focus is
    set on the next run loop, after the row has moved section, since the row
    changes section and would otherwise lose focus.
  - A round trip keeps the time: the mark stores the minutes the row showed
    (D6), and Mark as Done shows them again, unconfirmed.
  - The decided caption for a block closed as backlog whose task is still
    completed reads "Not done" instead of "In Backlog" (`decidedText`).
  - The row's layout, states and journey are under Design, "Review rows".
  - Rejected:
    - Past days only. Today's blocks can be unticked on Today, but then one
      kind of row follows two rules.
    - Tomorrow · Backlog · Drop straight in the done row's ⋯. It saves a tap,
      but the row jumps to Not done with an outcome already picked, and its
      menu reads differently from the not-done row's.
    - A Mac context menu on review rows: a second path, against CEO-11's one
      path per platform.
    - A "Was done 14:20" hint on marked rows: more text on the busiest row.
    - A ⋯ on every done row: a third control that, on iPhone, would make
      nearly every done row stack (eng M5).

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

- **D3 (item 3, Q3): Prevent the state at its only source, Review's carry.**
  - `Todo.plan` already refuses a task with an open block today or later.
    Review's Tomorrow is the one path that adds a second: `finish` checks for
    an open block on the target day only. So a task planned on Plan Today while
    an older block was still unreviewed gets a second block on tomorrow when the
    evening review carries that older block. A tick on today's block then
    finishes the task and leaves tomorrow's behind. That's item 3.
  - **The rule.** An open block of the task on a later day than the reviewed
    one, and today or later, counts as already planned (D7). Blocks on the
    reviewed day never count: Finish closes or ticks every one of them. When
    the existing block is before the target (today, when the target is
    tomorrow), the carried block closes as moved with `movedTo` that day and
    nothing is added. Before Finish, the row's hint says so ("Stays planned
    <day>", D8).
  - **"Today" on a task already planned tomorrow** moves tomorrow's block to
    today, keeping its start and length (D7). Nothing is deleted and no pair
    is made, and the user's latest choice wins. Without it a touch user could
    never put the task on today: `Todo.plan` refuses it, iPhone and iPad have
    no Remove, and blocks don't move between days on Plan.
  - **Result.** An open task never has more than one open block from today on,
    so a tick on Today can't leave one behind and Today needs no prompt. Item
    3's todo gets its answer: neither clean up on Today nor rely on Remove from
    Tomorrow. Pairs made before this build stay until Remove or that day's
    review closes them (R8).
  - Rejected:
    - An alert on Today's tick ("Also planned for tomorrow", Remove or Keep),
      the plan's earlier recommendation. It needed a model query, ID
      snapshots, a fetch at Remove, an announcement and a keyboard invariant,
      put a modal on the app's most frequent action, and defaulted to keeping
      the leftover, which touch users then couldn't remove. Both CEO voices
      rejected it.
    - Removing the later blocks on the tick (Lunatask does): an untick couldn't
      bring them back.
    - Relying on Remove from Tomorrow: iPhone and iPad have no visible Remove.
    - An action on the ticked row in tonight's review: more draft state, and
      the block stays until the review.

- **D5 (item 5, Q4): No catch-up shortcut yet.**
  - **Why wait.** The todo's own condition is that long catch-up reviews prove
    tedious. The morning gate, which makes catch-ups common, shipped today
    (#37), so there's no evidence yet. Each not-done row is already one
    tap on a segmented control (a menu, so two taps, at accessibility sizes).
  - **The risk.** A bulk button invites sending everything to the backlog
    unread, which is what the review is there to prevent.
  - **Keep the todo, reworded with this design,** so it's about an hour's work
    [estimated] when it's wanted:
    - "All to Backlog" in the Not done section's header. It shows only on past
      days (a catch-up, not tonight's review), and only when two or more rows
      have no outcome. Once shown it stays until Finish, so the header doesn't
      jump as outcomes are picked.
    - It sets Backlog on the not-done rows that have no outcome. Rows with a
      choice keep it.
    - It changes the draft only, so every row can still be changed until
      Finish.
    - VoiceOver gets the same action. The model side is one draft method, with
      no model change.
  - **Revisit** after two weeks of the morning gate, or sooner when a catch-up
    of three or more days, or ten or more not-done rows, feels like a chore. The opposite view, from
    the CEO review's outside voice: an optional bulk reset may make returning
    after a lapse easier, and a three-day absence is the test of it.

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
  - **"This review finishes the task" is computed once,** per task, in the
    up-front snapshot: some open block of the task counts as done in this
    draft and no block will stay done after the not-done pass. Both D16's
    cleanup and D8's `wontCarry` use that one value, so the hint and the
    cleanup can't disagree on odd data (a cancelled task with open blocks, or
    `completedAt` set with no done block).
  - **A failed save refreshes the models before rethrowing.** After
    `context.rollback()`, `finish` runs the same sequence
    `failedFinishRestoresLaterBlocksDeletedByDone` uses: fetch blocks,
    `processPendingChanges()`, fetch blocks, fetch todos, each with `try?` so
    a failed fetch can't replace the save error. Blocks and tasks then read
    their stored values at once (outcome, `completedAt`, `cancelledAt`, a moved
    block's day). Otherwise Try Again could see a reopened done block as
    closed, skip it as locked, and save the day as reviewed while the store
    still has it done: a correction lost for good, reported as success.
    `ReviewSession.finishing`'s comment about stale reads goes.
  - **The rollback takes back only Finish's own changes** (2026-12-17, #163).
    Other screens keep a change whose save failed pending in the same context.
    `finish` saves those before it changes anything; if that fails, it
    rethrows with nothing changed and they stay pending. A task that Finish
    moved off a closed goal is put back on it before the rollback, which alone
    leaves the task in the new goal's `todos`. None of Finish's own changes
    may stay pending after it fails, since the next Finish would save them.
  - **Rejected: judging by the state before the review** (the task was
    completed, so delete nothing). It would leave a done task with a block its
    own Done row says isn't needed, and contradict the two-open-blocks test.

- **D6: Not-done marks live in `ReviewDraft`, tied to the tick they were made
  against.**
  - `ReviewDraft` gets `markedNotDone: [UUID: (basis: Basis, minutes: Int)]`,
    set only for a done, unlocked block: the basis is `.done(completedAt:)`, and
    `minutes` is the time the row showed when it was marked.
  - A mark applies while the block is still done with that `completedAt`:
    - **Untick on Today.** The block is open, so it's in Not done anyway, and
      a choice made against the done block no longer applies.
    - **Re-tick.** The block gets a new `completedAt`, so the mark no longer
      applies and the row is back in Done.
  - **No observation watch, unlike `ReviewSession.markedDone`.** An open block
    has no tick time to compare against; a done block does.
  - **`countsAsDone` reads the marks itself,** so `DaySummary` and its tests
    keep their signature.
  - **API.**
    - `ReviewDraft.toggleNotDoneMark(for:minutes:) -> NotDoneToggle`
      (`@discardableResult`), with `enum NotDoneToggle { case marked,
      unmarked(minutes: Int), refused }`: it removes a mark that applies and
      returns its minutes, or adds a fresh mark (replacing any stale entry), or
      refuses an open or locked block and changes nothing.
    - `ReviewSession.shownMinutes(for:)` holds the rule the row uses today
      (unconfirmed minutes, else the stored actual time, else the planned
      length, clamped), so the view and the session agree on "the row's
      minutes".
    - `ReviewSession.toggleMarkedDone(_:)` is renamed `toggleMark(_:)`. It always
      clears the block's choice, and decides by the row's section
      (`countsAsDone`), not the block's state:
      - a row in Done that's an open block: ends Mark as Done and clears its
        minutes, as now;
      - a row in Done that's a done block: marks it not done with
        `shownMinutes(for:)` and clears `unconfirmedMinutes[id]`;
      - a row in Not done that's an open block: Mark as Done, as now;
      - a row in Not done that's a done block: removes the mark and puts its
        minutes in `unconfirmedMinutes`; a done block with a not-done choice
        and no mark (which `setChoice` allows) just loses the choice, so it's
        back in Done.
    - Both mark stores are explained in `ReviewSession`'s doc comment: Mark as
      Done is a watched set on the session (an open block has no tick time);
      Mark as Not Done lives on the draft, tied to the tick.
    - Existing tests move to the new names; the rename sites are listed in
      step 2.

- **D7: The carry guard in `finish`.**
  - In the Tomorrow case, `alreadyPlanned` becomes: the task has another open
    block (read through `todo.blocks`) on a day after the reviewed day and on
    or after today, where today is the start of `now`. The whole reviewed day
    is left out: Finish closes or ticks each of its blocks, so none of them is
    still planned afterwards.
  - The up-front snapshot gives each Tomorrow row its category from
    `carryOutcome` (D8), which drives the hint. The write itself is decided
    from the live `todo.blocks` when the row runs, so a second Tomorrow row of
    the same task finds the block the first one created:
    - `carry(to:)`: insert a block on the target with the reviewed block's
      start and length, unless an open block is already on the target;
      `movedTo` is the target.
    - `moves(from:)`: the task's open block after the target (the morning
      case) gets `day = target` and keeps its own start and length; `movedTo`
      is the target. `target` is always a start of day.
    - `stays(on:)`: no insert; `movedTo` is that day.
    - `wontCarry`: no insert; `movedTo` is the target, so the caption reads
      "Moved" once D16 has left nothing there (today's insert-then-delete end
      state, without the churn).
  - The helper is `carry(_:todo:outcome:target:today:carried:in:)`, with
    `carried` as `inout [Block]` for D16.
  - Moving an open future block's day is the one exception to "a block's day
    never changes": it has no history yet. `Block`'s doc comment says so.
  - The Tomorrow case moves into that helper, so `finish` reads as the list of
    passes in the Design section.
  - `Models/Review.swift` changes, plus `Block`'s doc comment. `Todo.plan` and
    `isPlannable` already hold the rule for planning, so after this the rule
    holds for every way the app creates a block (outside previews, only
    `Plan.swift` and `Review.swift` create blocks).

- **D8: What a review row says before Finish.**
  - One model function, `ReviewDraft.carryOutcome(for:from:markedDone:target:today:)
    -> CarryOutcome` in `Models/Review.swift`, with
    `nonisolated enum CarryOutcome: Equatable, Sendable { case carry(to: Date),
    moves(from: Date), stays(on: Date), wontCarry }` (`nonisolated` because the
    target's default isolation is the main actor and `ReviewDraft` isn't).
    Precedence: `wontCarry`, then `stays`, then `moves`, then `carry`.
    `wontCarry` is D4's "this review finishes the task": another block of the
    task is open and counts as done in this draft (`countsAsDone(_:markedDone:)
    && isOpen`, so a row marked done counts before its time is confirmed), and
    `stillDoneDay` is nil. The row calls it with the session's `markedDone`;
    `finish` passes `[]`, which is safe because `isComplete` guarantees every
    block a choice by then (its doc comment says so).
  - When the carry segment is selected, the hint line reads "Stays planned
    <day>" (D7), "Moves from tomorrow" (the morning case) or "Won't carry:
    done in this review" (D4's precedence, now visible). `<day>` is "today",
    "tomorrow", else the weekday, as the hint format already does. Every hint
    is part of the row's accessibility label.
  - `ReviewDraft.stillDoneDay(for:from:markedDone:) -> Date?` gives the day of
    another block of the task that will still be done after Finish: the
    reviewed day's blocks by `countsAsDone(_:markedDone:)` (so a second marked
    block counts as not done), other days' by their stored outcome. On a
    marked row it shows as "Still done <day>", ahead of "Also planned".
  - `from:` is the reviewed day's blocks, exactly what the app passes
    (`Block.review(on:from:)`, `PlanView.swift:79`); other days come from
    `todo.blocks`, as `alreadyPlanned` and `hint(for:)` do today. `in:` stays for
    the `ModelContext`.
  - Both functions are hostless-testable. The hint stays one line; these
    replace it only on the rows named.

## Design

### `DayReview.finish` (D4)

```
save what's already pending; on failure: rethrow, nothing changed   // #163
let decided = Block.review(on: start, from: blocks).compactMap { block in
    draft.choice(for: block).map { (block, $0) }   // every choice read before any change
}
let finishes = tasks this draft finishes (D4; shared with wontCarry)
let category = carryOutcome(…) per Tomorrow row (D8)
for (block, choice) in decided where choice isn't .done   // Tomorrow via carry(…), Backlog; Drop collected
for (block, choice) in decided where choice is .done      // tick, actual time
drops (unchanged), then the D16 cleanup for the tasks in `finishes`
save; on failure: put goals back, rollback, refetch blocks and todos (try?), rethrow
```

The doc comment adds that the Done pass runs after the not-done pass, so D16,
like Drop, doesn't depend on the order of the rows.

### Review rows (D1, D6)

| Row | Trailing | Mark item |
| --- | --- | --- |
| Done (ticked, or marked done) | time button, ± menu | Mark as Not Done, last in the ± menu |
| Not done (open, or a done block marked not done) | ⋯, outcome picker below | Mark as Done |
| Already decided | caption | none |

The glyph and the bar follow the section, as now; a done block marked not done
looks like an open block in Not done (empty circle, outcome picker), on
purpose, as marked-done rows mirror done ones. "Later today" and the upcoming
bar come from the block's start time on a marked row too, so a block ticked
early but scheduled later today isn't drawn as missed.
`ReviewRow.Model.isMarkedDone` goes: every done row has the menu.

**Width.** Done rows keep their two controls (time button and ±), so their
width doesn't change; the accessibility-size layout stays as it is. Estimate for a
third control: on an iPhone inset-grouped row (about 300 pt
after the glyph), a time range of 70–120 pt plus about 175 pt of controls
leaves the title almost nothing [estimated], which is why Mark as Not Done
lives in the ± menu.

| Row state | What the user sees |
| --- | --- |
| Done, unconfirmed | tinted time capsule, ± (ends with Mark as Not Done) |
| Done, confirmed | filled capsule with a tick, ± |
| Marked not done, no outcome | empty circle, picker with nothing selected, ⋯ (Mark as Done); "N left" counts it |
| Marked not done, Tomorrow selected | as above, hint "Stays planned <day>", "Moves from tomorrow" or "Won't carry: done in this review" when D8 applies |
| Marked not done, task still done elsewhere | hint "Still done <day>" |
| Mark undone by an untick or re-tick on Today | the row returns to Not done (open) or Done; any choice made on it asks again; "N left" shows it (accepted, no extra message) |
| Every done row marked | the Done section disappears, as empty sections already do |
| Save fails at Finish | the existing alert; marks and choices kept |

**Journey: the mistaken tick.**

| Step | User does | User feels | Plan specifies |
| --- | --- | --- | --- |
| 1 | Sees a row in Done that didn't happen | "that's wrong" | the ± menu on every done row |
| 2 | ± → Mark as Not Done | relief, it moved | animation, announcement, focus stays on the row |
| 3 | Picks Backlog or Tomorrow | in control | hint says where it will end up (D8) |
| 4 | Finish | trust: the day reads right | summary counts drop before Finish |

### Review's carry (D3, D7)

```
finish, a Tomorrow row (pass 1 of D4)
  ├─ close(block, as: .moved)
  ├─ category = carryOutcome(…) from the up-front snapshot (drives the hint)
  ├─ write, from live todo.blocks:
  │    ├─ carry(to: target) → insert on target, unless one is already there
  │    ├─ moves(from: day)  → that block's day = target, own start and length
  │    ├─ stays(on: day)    → movedTo = day; no insert
  │    └─ wontCarry         → movedTo = target; no insert
  └─ the Done pass, Drops and D16 then run as in D4
```

## Files

| File | Change |
| --- | --- |
| `Models/Review.swift` | `finish` in two passes, the refresh after a failed save (D4) and the carry (D7); `CarryOutcome`, `carryOutcome` and `stillDoneDay` (D8); `markedNotDone` and `toggleMark` (D6); doc comments of `ReviewSession`, `markedDone`, `countsAsDone`, `finishing` and `Block.movedDay` |
| `Models/Block.swift` | the type's doc comment: an open future block's day can move to an earlier day through the carry (D7) |
| `Models/Plan.swift` | `removeFromPlan`'s doc comment on a completed task (D2). Nothing else: the anytime batch may also edit this file |
| `Views/ReviewView.swift` | Mark as Not Done at the end of the done row's ± menu, the D8 hints in the hint line and the accessibility label, the "Not done" caption, focus and announcements, the VoiceOver action, `isMarkedDone` removed, the `toggleMark` call (D1, D6); previews |
| `DailyPlannerTests/ReviewTests.swift`, `PlanTests.swift`, `DaySummaryTests.swift` | See Tests |
| `docs/SPEC.md`, `docs/TODOS.md`, issue #11 | See Docs |

`DaySummary.swift`, `TodayView.swift`, `BlockEditing.swift`, `BlockView.swift`,
`AnytimeStrip.swift` and `PlanDayView.swift` don't change.

## Steps

One PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS test
build on every `DailyPlanner/**` commit.

1. **D4.** Write the order tests first and watch the case where the Done row
   comes first fail (`doneFirst: true`, the existing test's convention). Then
   split `finish` into two passes, add the snapshot's "finishes the task"
   value and the refresh after a failed save. D2's pinning test and comment
   ride along. Commit.
2. **D6.** `markedNotDone` in `ReviewDraft`, `NotDoneToggle`, `shownMinutes`,
   plus `toggleMark`, with tests. The rename touches the definition and doc
   comment in `Review.swift`, the call site at `ReviewView.swift:200`, and the
   four call sites in `ReviewTests.swift`; change them all in this commit so
   it builds under the pregate. Commit.
3. **D8 model.** `CarryOutcome`, `carryOutcome` and `stillDoneDay`, with tests
   (they need D6's marks). Commit.
4. **D7.** Write the carry tests first and watch them fail, then the guard and
   the `carry` helper on top of D8. Commit.
5. **D1 view.** `ReviewView`: the ± menu item, the hints, the caption, focus
   and announcements, and previews: "Yesterday, ticked by mistake" (a done
   block marked not done with Backlog chosen), a long title with 12-hour
   times, and a day whose done rows are all marked. Commit.
6. **Docs** (see Docs). Tick issue #11's item once the PR is open.
7. **Verify.** Run
   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   then the iOS simulator build, then the test suite once on the iOS
   simulator (the rollback refresh relies on observed SwiftData behaviour),
   then the manual checks below.

## Tests

Hostless, in `DailyPlannerTests`, with the existing `Store` helpers. "Ticked"
means `doneBlock(_:day:)`. A not-done choice on a ticked block is made against
its done state, as the new UI does.

- **`ReviewTests`, D4:**
  - `@Test(arguments: [true, false])`: a ticked block gets Tomorrow and an open
    block of the same task gets Done, in both row orders. Afterwards there's no
    open block after today, the ticked block is moved, the other is done, and
    `completedAt` is `now`.
  - The same with a third block of the task ticked two days earlier, and ticked
    first in the fixture (`reopen` doesn't recompute `completedAt`). In both
    orders the carried block stays and `completedAt` stays that day.
  - A confirmed done row and an open block given Done, in both orders, with an
    open block of the task on tomorrow. Tomorrow's block stays, since the task
    was finished before the review.
  - The existing D16 tests pass unchanged: `doneAndTomorrowOnOneTodoLeaveNothingAfterToday`,
    `doneOnAnAlreadyDoneBlockKeepsALaterBlock`,
    `doneOnAnOpenBlockOfACompletedTodoKeepsALaterBlock`,
    `doneRemovesABlockJustCarriedToToday`,
    `failedFinishRestoresLaterBlocksDeletedByDone`.
- **`ReviewTests`, D4 (failed save):** with `ReadOnlyStore` (every save fails),
  a done block marked not done with Backlog chosen, one failed `finish`, and
  no refetch in the test: the block reads `.done` with its `completedAt`
  unchanged, `todo.completedAt` is restored, the mark and the Backlog choice
  still apply, and `isComplete` is true.
- **`ReviewTests`, D7:**
  - The evening review (target tomorrow) of a past block whose task is planned
    today: no block is added on tomorrow; the old block is moved with
    `movedTo` today, and `movedDay` returns today. Ticking today's block then
    leaves no open block after today (item 3 can't arise).
  - The morning review (target today) of a past block whose task is planned
    tomorrow: tomorrow's block moves to today with its start and length; no
    block is left on tomorrow and none is added; `movedTo` is today.
  - The evening review of today's own open block with nothing later: it's
    carried to tomorrow as now (the guard leaves the block itself out).
  - A completed task that already has an open block on tomorrow: Tomorrow on
    another of its blocks adds no second block.
  - The reviewed day doesn't count (H1): a done block marked not done gets
    Tomorrow while a sibling open block on the same day gets Backlog → a block
    is carried to tomorrow (no `stays`); with the sibling also on Tomorrow,
    one block lands on tomorrow and both read "Moved to <tomorrow>".
  - The same-day collision, in both row orders: block B (ticked, marked not
    done, Tomorrow) and block A (open on today, same task, Done) in the
    evening review of today: `wontCarry`; nothing is added on tomorrow; A is
    done; the task is completed.
  - The morning case with a Drop on another block of the same task: the Drop
    wins, as `dropWinsOverTomorrowForTheSameTodo` already pins.
  - The morning case with a failed save (`ReadOnlyStore`): tomorrow's block is
    back on tomorrow after the refresh.
  - Agreement: for each D7 fixture, `finish`'s result matches the
    `carryOutcome` computed before it.
  - The existing carry tests pass unchanged:
    `tomorrowCreatesNoSecondBlockOnTheTargetDay`,
    `tomorrowWithTodayAsTheTargetCreatesNoDuplicate`,
    `tomorrowIgnoresAClosedBlockAlreadyOnTheTargetDay`,
    `tomorrowOnACompletedTodoKeepsItCompleted`,
    `dropClosesABlockJustCarriedToToday`.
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
  - A round trip: adjust a done row to 45m, Mark as Not Done, Mark as Done;
    the row shows 45m unconfirmed.
  - A stale mark: mark, untick, re-tick, then mark again, and the block is
    marked (one toggle, not two).
  - Stale minutes: mark a row showing 45m, untick and re-tick on Today; the
    done row shows the block's actual or planned minutes, not 45m.
  - Toggling by section: a done block with a not-done choice and no mark sits
    in Not done; `toggleMark` clears the choice and the row is in Done.
  - `toggleNotDoneMark` returns `.refused` for an open and for a locked block.
  - One tap: mark, choose Backlog, then `toggleMark`; the row is in Done,
    unconfirmed, after that single call.
  - `clearCarryChoices` on a ticked block marked not done with Tomorrow chosen:
    the row stays in Not done with no outcome (the mark survives), not in Done.
  - A failed Finish with a block marked not done: the D4 failed-save test
    above covers it, with no refetch in the test.
  - `ReviewSession.toggleMark` on an open block still marks it done, and the
    existing mark tests (`markedDoneEndsWhenTickedOnToday`,
    `unmarkedBlockKeepsItsChoiceAcrossATick`,
    `failedFinishKeepsMarksForTheRetry`) pass under the new name.
- **`DaySummaryTests`:** a ticked block marked not done doesn't count as done.
  The planned count and minutes are unchanged, and after Backlog it's still not
  done.
- **`ReviewTests`, D8:**
  - `carryOutcome`: `carry(to:)` when nothing is planned; `moves(from:)` when
    the only open block is after the target (the morning case); `stays(on:)` when the
    task is planned on today and the target is tomorrow; `wontCarry` when
    another block of the task has an applying Done choice and no other block
    stays done, and it wins over `stays`; a multi-day catch-up whose other open
    block is on a past day gives `carry(to:)` (the guard ignores past days).
  - `stillDoneDay`: another done block on this day counts unless it's marked
    not done in the draft; a done block on another day counts; nil when no
    other block is done.
  - Day-only input (H2): `carryOutcome`, `stillDoneDay` and `finish` give the
    same results when passed `Block.review(on:)` output, as the app does, as
    when passed every block.
  - `wontCarry` with a sibling marked done but not yet confirmed.
- **`PlanTests`, D2:** `removeFromPlan` on a completed task's later block
  deletes the block. The task keeps `completedAt` and isn't in `Todo.backlog`.

## Manual verification

On the iPhone 17 Pro and iPad simulators (iOS 26) and on the Mac. Use
`-clockOffsetDays` (plan-today E5) to make a day "yesterday". It's DEBUG-only,
and relaunching without it restores the real date.

```bash
xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

```bash
xcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -clockOffsetDays 1
```

On the Mac, add `-clockOffsetDays 1` to the scheme's launch arguments. The iPad
check uses the iPad Pro 13" simulator.

- **Mark as Not Done (D1):**
  - Tick a block, relaunch with `-clockOffsetDays 1` and review yesterday. ± →
    Mark as Not Done moves the row to Not done, and the summary's Done count
    drops by one.
  - Pick Backlog and Finish. The task is back in the Backlog, unless another of
    its blocks is still done or it has an open block today or later.
  - Mark as Done instead brings the row back to Done, unconfirmed.
  - On a re-review, a confirmed row marked not done loses its time.
  - VoiceOver offers "Mark as Not Done" on done rows.
  - At accessibility sizes the two done controls wrap under the title, as now.
  - The ± menu ends with Mark as Not Done below a divider, on iPhone, iPad and
    the Mac.
  - Adjust a time, Mark as Not Done, Mark as Done: the adjusted time is back.
  - With VoiceOver: after either toggle, "Moved to …" is announced and focus
    is on the moved row.
  - Tonight, mark a block ticked early but scheduled later today as not done:
    it reads "Later today" with the upcoming bar, not missed.
- **Review's carry (D3, D7):**
  - Plan a task on Plan Today while an older block of it is still unreviewed.
    In the evening, with the Plan tab on Tomorrow, review the older day: its
    row reads "Also planned <today>". Choose Tomorrow and Finish.
  - Nothing is added on tomorrow, and a re-review shows "Moved to <today>".
  - Tick today's block on Today: nothing is left on tomorrow, and no prompt
    appears.
  - Before Finish, with Tomorrow selected on that row, the hint reads "Stays
    planned today".
  - In a multi-day catch-up where the task's other open block is on an earlier
    unreviewed day, Tomorrow shows no "Stays planned" hint and does carry.
  - In the morning, with the Plan tab on Today, review the older day of a task
    already planned tomorrow and choose Today: the hint reads "Moves from
    tomorrow", and after Finish tomorrow's block is on today.
- **Row order (D4):** covered by the tests in both orders. No by-hand check:
  a ticked and an open block of one task on one day needs a contrived setup
  (tick on Today, then carry a past block onto today).

## Risks

- **R1: The guard changes what Tomorrow does in one case (D3, D7).** The user
  picks Tomorrow in the evening and the task stays on today, where it's already
  planned. D8's "Stays planned today" hint shows it before Finish and "Moved to
  <day>" after. The morning case ("Today" with tomorrow's block) moves that
  block instead, so no choice leaves a touch user stuck.
- **R2: Overlap with the parallel batches.** The anytime batch may add
  functions to `Models/Plan.swift` and touch `TodayView`. This batch adds
  only a doc comment to `Plan.swift` and leaves `TodayView` alone. If the
  anytime batch adds a new way to create blocks, it has to keep the rule that
  an open task has one open block from today on (`isPlannable`), or item 3
  comes back.
- **R3: D4 changes which date `Todo.completedAt` keeps in one row order.** Only
  `Todo.isOpen` and the review hint's `completedAt != nil` read it, and the
  hint takes its day from the blocks, so nothing on screen changes.
- **R4: D1 lets a review undo a confirmed time on a past day,** which changes
  that day's figures and the 14-day accuracy. That's intended, since it's a
  correction, and the summary shows it before Finish.
- **R5: There's no visible Remove on iPhone and iPad.** D2 governs the Plan
  tab's Remove (the Mac and VoiceOver). A leftover of a completed task from
  Review's Tomorrow, which is deliberate, can still only be removed on the
  Mac. This becomes a todo.
- **R6: D4 fixes one day's Finish, not a catch-up across days.** The gate
  finishes days oldest first. A Done on an older day, judged while a later
  day's tick still completes the task, finishes nothing; if that later tick is
  then marked not done, the task keeps its later block and an older
  `completedAt`. Accepted: it takes a mistaken tick plus a carry in a
  multi-day catch-up, and the block shows on Plan. The session-versus-task
  todo covers the real fix.
- **R7: D1's Backlog can leave a task in no list without a signal.** When
  another block of the task is still done, Finish keeps it completed (D1), and
  the task leaves every list. D8 says so before Finish ("Still done <day>")
  and the caption reads "Not done" after. Accepted for now; the session-versus-task
  todo names it.
- **R8: Pairs made before this build stay.** A task already planned today and
  tomorrow keeps both until Remove (Mac, VoiceOver) or that day's review closes
  one. Rare, and the cost is one extra block on Plan.
- **R9: The rollback refresh relies on observed SwiftData behaviour,** and so
  does putting a goal back before the rollback (D4). The pregate runs the tests
  on macOS only, so step 7 runs them once on the iOS simulator too.

## Docs

**`docs/SPEC.md` § 3:**

- **Done blocks:** add "A block ticked by mistake can be marked not done; it
  then gets an outcome like the others." and "Done in review on the block that
  finishes a task removes its blocks planned after today; a block already on
  today stays."
- **Not-done blocks:** add "Tomorrow on a block whose task is already planned
  on a later day keeps that plan instead of adding a second block; when the
  carry targets today and the task is planned tomorrow, tomorrow's block
  moves to today."

**`docs/TODOS.md`:**

- Tick items 2, 3 and 4 (item 3 is answered by D3 and D7).
- Reword item 5 with D5's design, its trigger and revisit note, and keep it
  open.
- The review added six todos to `TODOS.md` on 2026-11-14 (touch Remove, a
  finished day's correction, a leftover style on Plan, session versus task,
  backlog Complete/Delete, effort on unfinished blocks); the implementation
  leaves them open.

**Issue #11:** tick "A done block on a past day can't be marked not-done", with
a comment that links the PR.

## Open questions

Answered on 2026-11-14 at the /autoplan gate: the user took the first option
(the recommendation) in each, so the decisions above stand.

- **Q1 (item 1 → D1): Where can a done row be marked not done?**
  - **Every done row**, via the ± menu → Mark as Not Done. *(Recommended)*
  - Past days' done rows only.
  - The three outcomes straight in the done row's ⋯ menu.
- **Q2 (item 2 → D2): Remove from Today/Tomorrow on a completed task's block
  does what to the task?**
  - **The task stays done:** the block is deleted, and the task leaves every
    list. *(Recommended)*
  - Back to Backlog: the task is reopened.
  - Offer both as separate actions.
- **Q3 (item 3 → D3): A tick on Today finishes a task that's planned again
  later. What should happen?**
  - **Prevent it:** Review's carry never gives an open task a second block from
    today on, so the case can't arise. *(Recommended; changed in the CEO
    review)*
  - Ask on the tick: an alert with Remove or Keep (the earlier recommendation).
  - Remove the later blocks on the tick. An untick won't bring them back.
  - Leave them, and make Remove visible on iPhone and iPad.
- **Q4 (item 5 → D5): Build the catch-up shortcut now?**
  - **Not yet.** Keep the todo with D5's design, and revisit after two weeks of
    the morning gate. *(Recommended)*
  - Build it in this PR: "All to Backlog" on past days' Not done sections.

## CEO review: accepted

<!-- autoplan-accepted:ceo -->
- Source of truth: the decisions, design, tests and docs above. This list records what the CEO review
  accepted, by /autoplan auto-decision; Q1-Q4 stay surfaced at the final gate as taste decisions, and
  two User Challenges (session versus task; Backlog on a done block) wait for the user there.
- D1 Mark as Not Done on every done row; D2 a completed task stays done when its block is removed;
  D3 and D7 the carry guard (an open task keeps at most one open block from today on) instead of an
  alert on Today; D4 two-pass finish; D5 no catch-up shortcut in this PR, todo reworded with a revisit.
- The spec-review amendments that still apply after the guard (CEO-13 to CEO-38, minus those about
  the dropped alert): D1's completed-task outcome and softer hint claim, D6's API with the stale-mark
  rule, the TDD red step, the test edits, R6, R7, the default-size row check, step 3's call-site rename.
- From the review sections: the Tomorrow case moves into a private carry helper (CEO-47), and D7's
  tests include a completed task that already has an open block on tomorrow (CEO-48).
- Docs: SPEC states D16's rule and the carry rule; TODOS.md gains the touch-Remove, finished-day,
  leftover-style, session-versus-task, backlog Complete/Delete and unfinished-effort todos.
<!-- /autoplan-accepted:ceo -->

<!-- autoplan-accepted:design -->
- Source of truth: D1 and D8, Design "Review rows", and the tests and manual checks above. This list
  records what the design review accepted by /autoplan auto-decision (DES-1 to DES-11).
- The done row is width-aware: inline when it fits, else title first with the time range and controls
  below, at any size or width (DES-1).
- D8: carryOutcome and stillDoneDay drive the hints "Stays planned <day>", "Won't carry: done in this
  review" and "Still done <day>", shared with finish's carry (DES-2, DES-3, DES-5).
- The decided caption reads "Not done" for a backlog block whose task stays completed (DES-3).
- After a toggle, VoiceOver announces the move and focus stays on the moved row (DES-4).
- A Mark as Not Done round trip restores the minutes, unconfirmed (DES-6).
- A marked row looks like an open block; "Later today" comes from its start time (DES-7).
- The row state table, the journey, the empty and partial states, the D5 todo's trigger and steady
  header button, and the leftover todo's Remove label note (DES-8 to DES-11).
<!-- /autoplan-accepted:design -->

<!-- autoplan-accepted:dx -->
- Source of truth: D4, D6, D7, D8, Files, Steps, Tests and Manual verification above. This list records
  what the DX review accepted by /autoplan auto-decision (DX-1 to DX-11).
- A failed save refreshes the rolled-back models before rethrowing, with a retry test on the same objects
  (DX-1, the CAP4 fix).
- Not-done marks store the row's minutes; unmarking moves them to unconfirmedMinutes; stale minutes and
  section-based toggling are tested (DX-2, DX-8); toggleNotDoneMark returns Bool (DX-9).
- CarryOutcome with its precedence and per-case writes, computed in the up-front snapshot, plus the
  same-day collision test in both orders (DX-3).
- The morning case moves tomorrow's block to today instead of staying (DX-4; reverses DES-13).
- Block arrays take from:, markedDone is passed explicitly, the draft store is markedNotDone (DX-5 to DX-7).
- Copy-paste manual commands and the full rename and doc-comment lists (DX-10, DX-11).
<!-- /autoplan-accepted:dx -->

<!-- autoplan-accepted:eng -->
- Source of truth: D1, D3, D4, D6, D7, D8, Design, Files, Steps, Tests, Manual verification, Risks and Docs
  above. This list records what the eng review accepted by /autoplan auto-decision (ENG-1 to ENG-12).
- The carry ignores every block on the reviewed day, with the two H1 tests (ENG-1).
- "This review finishes the task" is computed once in the snapshot and shared by D16 and wontCarry;
  wontCarry counts a marked-done sibling (ENG-2).
- The snapshot decides the carry's category; the write follows the live todo.blocks; moves(from:)
  keeps the moved block's own start and length on a start-of-day target (ENG-3, ENG-9).
- The rollback refresh covers blocks and tasks with try?, and its test asserts the restored state after
  one failed finish; the morning move has a failed-save test; the suite runs once on iOS (ENG-4).
- Mark as Not Done sits at the end of the done row's ± menu; rows keep two controls (ENG-5).
- toggleMark always clears the choice, uses ReviewSession.shownMinutes, clears unconfirmedMinutes when
  marking, and toggleNotDoneMark returns NotDoneToggle (ENG-6).
- Steps run D4, D6, D8 model, D7, D1 view; D2 rides with step 1 (ENG-7).
- Cross-day lookups go through todo.blocks; from: is the reviewed day only; day-only input tests (ENG-8).
- CarryOutcome is nonisolated; hints are in the accessibility label; VoiceOver focus moves on the next
  run loop with a high-priority announcement; the carry helper signature (ENG-10, ENG-11); the six
  deferred todos are written to TODOS.md (ENG-12).
- Replaces earlier accepted items: DX-9's Bool return becomes NotDoneToggle (ENG-6); DES-1's width-aware
  row and CEO-45's ⋯ give way to the ± menu item, so done rows keep two controls (ENG-5); the D8 test for
  the morning case expects moves(from:), not carry(to:) (ENG-9).
<!-- /autoplan-accepted:eng -->
## Review record

/autoplan run `claude-review-lifecycle-680036-20261113-203159`, 2026-11-13.
Restore point: `.gstack/tmp/autoplan/claude-review-lifecycle-680036-autoplan-restore-20261113-203159.md`.
Scope from init: UI yes (`Views/ReviewView.swift`, `Views/TodayView.swift`, 87
UI-term matches); DX yes by the term threshold (5 matches of "action", threshold
2). Codex preflight: `CODEX_MODE: ready`.

### Phase 1: CEO review (SELECTIVE EXPANSION)

#### Pre-review system audit

- Base `main` @ 9d97e15; this branch adds only this plan (1ccaf6a). No stashes.
- Recently touched (30 days): `docs/TODOS.md` 26 commits, `DayTimeline.swift` 15,
  `TodayView.swift` 13, `ReviewView.swift` 5, `ReviewTests.swift` 6. Today's view
  churns most, which is where D3 lands.
- In-flight branches in sibling worktrees: `claude/anytime-blocks-999d3e`,
  `claude/evening-reminder-804e0b`, `claude/plan-calendar-events-ecf9c7`. None has
  commits touching `Review.swift`, `Plan.swift`, `ReviewView.swift` or
  `TodayView.swift` yet (`git log --all --since=2026-11-13`). The anytime batch
  may add to `Plan.swift` and the Anytime strip wiring (plan R2).
- TODO/FIXME markers in touched code: none in `Review.swift`, `Plan.swift`,
  `ReviewView.swift` or `TodayView.swift`.
- Retrospective: the review area has had three rounds of fixes on the same
  seams: #10's ship review spawned issue #11 (markedDone never cleared, a stale
  confirmed time across untick and re-tick, "Moved to" using the wrong block),
  fixed in #29; plan-today's review fix extended D16 to carried blocks. Each was
  a draft-versus-store state mismatch. D6 adds one more piece of draft state,
  so it gets the same basis treatment the fixes converged on.
- Taste calibration. Good references: `ReviewDraft`'s `Basis` (a choice is tied
  to the block state it was made against, `Review.swift:91-143`) and
  `Block.removeFromPlan` (failure semantics spelled out, `Plan.swift:78-99`).
  To avoid: `ReviewView.swift` at 692 lines with row model, row view, menus,
  VoiceOver and the time editor in one file; D1 adds to it, so keep the change
  inside `ReviewRow` and the session, not new view-level state.
- Brain context: no product, goals, decisions or profile digests (cold).
- Prior learnings applied: `hostless-tests-skip-views` (confidence 9/10, from
  2026-11-11): the test command doesn't compile Views, so D1 and D3 need the
  macOS and iOS builds too. The plan's step 7 already runs the iOS build; the
  macOS build is covered by `xcodebuild test` building the app target.

#### Landscape check

Aside not installed (`NEEDS_ASIDE`); used WebSearch, two queries, results
treated as untrusted.
- [Layer 1] Carry-over at day end is the norm: Sunsama's shutdown ritual,
  Timebox Daily, TimeFinder and Finalist all roll unfinished tasks forward,
  several without "overdue" shaming.
- [Layer 2] Lunatask documents the closest case to item 3: completing a task
  marks past blocks done and **deletes** its later blocks
  (lunatask.app/docs/features/tasks/scheduling/time-blocking). Akiflow users ask
  for a "partial complete" that prompts a reschedule
  (product.akiflow.com, "Plan a task multiple times").
- [Layer 3] Both point at the same seam: those apps separate **finishing the
  task** from **finishing a session**. This app doesn't: any done block
  completes the task (`Block.markDone`, `Block.swift:96-100`). Items 2 and 3
  exist because a session tick doubles as a task completion. The plan keeps that
  model and patches its two edges; the deeper fix is a task-level "finished"
  act. Logged as a eureka and proposed as a TODO (CEO-10), not as scope.

#### 0A. Premise challenge

The real problem: a task's blocks can end in states the user didn't mean (a
leftover block counted on tomorrow, a mistaken tick feeding the accuracy
stats with no way back, a result that depends on row order). Target: every
lifecycle edge either does what the user said or asks. Cost of doing nothing:
mis-ticked blocks permanently skew the 14-day accuracy the capacity bar will
use; leftovers inflate tomorrow's planned time; the order bug becomes reachable
the moment anyone adds item 1's UI.

| # | Premise | Claim | Receipt | Verdict |
|---|---|---|---|---|
| P1 | Any done block completes the task | `markDone` sets `todo.completedAt` when nil | `Block.swift:96-100` | true; challenged as the root cause of items 2-3 (CEO-10) |
| P2 | Item 4 is unreachable today | done rows offer no not-done path; a not-done choice needs a done basis | `ReviewView.swift:460-469`, `Review.swift:96-104` | true |
| P3 | Remove is Mac and VoiceOver only | `contextMenu` under `#if os(macOS)`; VoiceOver action | `BlockView.swift:211-228` | true |
| P4 | `finish` already handles outcomes on done blocks | `close` reopens a done block first | `Review.swift:391-396`; tests at `ReviewTests.swift:555,578,588` | true |
| P5 | Nothing outside Review completes, cancels or deletes a task | no delete or complete in Backlog or detail views | `TodoDetailView.swift:52-60` (checklist only); `BacklogView.swift` has no `onDelete` | true |
| P6 | `Todo.completedAt` is only read for nil-ness | readers | `Todo.swift:32,51`, `ReviewView.swift:178` | true |
| P7 | The morning gate shipped today | merge commit | a3af993 (#37), `plan-today.md:5` | true |
| P8 | D16 depends on row order | `todo.isOpen` read per row inside the loop | `Review.swift:318-325` | true |
| P9 | A Today tick is often a stray one | no data; R10 is a design precedent, not a measurement | `plan-tomorrow.md:879-885` | unverified |
| P10 | A not-done row is one tap | segmented picker at normal sizes, a menu (two taps) at accessibility sizes | `ReviewView.swift:534-549` | partly true; plan wording corrected in CEO-12 |

unverified=1.

#### 0B. Existing code leverage

| Sub-problem | Reuse | Rebuild? |
|---|---|---|
| D1 Mark as Not Done row action | `ReviewRow.moreMenu` and `.toggleDone` (`ReviewView.swift:509-521,193-201`) | no |
| D4 order-independent D16 | `finish` loop, `close`, the D16 cleanup (`Review.swift:302-389`) | restructure only |
| D6 not-done marks | `ReviewDraft.Basis` (`Review.swift:92-105`) | no |
| D7 later blocks | `Block.isRemovableFromPlan` (`Plan.swift:103-113`) | no |
| D3 Remove action | `BlockEditing.remove` (`BlockEditing.swift:48-61`) | no |
| D2 completed-task removal | `Block.removeFromPlan` as is | no code |
| D5 catch-up (deferred) | `ReviewDraft.setChoice` | no code now |

Reality rows:

REALITY: premise-table finding 10 premises with receipts, unverified=1 (P9, stray-tick frequency) docs/plans/plan-tomorrow.md:879
REALITY: already-done pass git fetch origin main; no commit since 2026-11-13 touches Review.swift, Plan.swift, ReviewView.swift or TodayView.swift, and --grep for the new symbols finds only #10's original "Mark as Not Done" DailyPlanner/Models/Review.swift:302
REALITY: surface-check pass -clockOffsetDays exists, xcodegen and xcodebuild are on PATH, and step 7's command matches the pregate guard DailyPlanner/DailyPlannerApp.swift:35
REALITY: binding-decisions pass gstack-decision-search --scope branch is empty and the plan has no Binding decisions section; plan-tomorrow D15/D16 and plan-today D9 are retained docs/plans/plan-tomorrow.md:1431
REALITY: numbers finding the plan's numbers are design constants or untagged estimates ("about an hour's work" in D5); tagged [estimated] in CEO-12 docs/plans/review-lifecycle.md:164
REALITY: deferred-asks pass issue #11's five "Before switching to CloudKit" items are left out because the store is local-only; listed under Not in this slice docs/plans/review-lifecycle.md:89
REALITY: pr-count pass no .gstack/ship-policy.json, so the default of one PR applies and the plan's Steps say one PR docs/plans/review-lifecycle.md:297

#### 0C. Dream state

```
  CURRENT STATE                   THIS PLAN                        12-MONTH IDEAL
  A tick completes the task;  --> Every lifecycle edge does   -->  Sessions and tasks are
  mistaken ticks on past          what the user said or asks:      separate: a tick ends a
  days are permanent; a           corrections in review,           session, "finished" ends
  finished task's later           a dialog on Today, one           a task; any day can be
  block lingers; D16 depends      order-free D16. Model            corrected; undo covers
  on row order.                   unchanged.                       ticks and removals; sync
                                                                    is idempotent (CloudKit).
```

The plan moves toward the ideal on corrections and predictability. It doesn't
move on the session/task split (CEO-10) or undo, and D3's dialog is the kind of
patch the split would retire.

#### 0D. Approach

One approach row (CEO-1). A) The plan as written. B) Smallest: D1 and D4 only,
leave item 3 open. C) Larger: split session done from task done. A covers all
five items within the files already in play; B leaves an explicit todo open
(P1 completeness); C is a model change across `Block`, `Todo`, Backlog
derivation and stats, outside the blast radius (P2/P3: defer). Auto-decided A.

#### 0E. Mode

SELECTIVE EXPANSION, fixed by /autoplan's override. Handoff line:
"Mode: SELECTIVE EXPANSION; approved decisions: none."

#### 0F/0G. HOLD checks, 10x, delight scan, cherry-picks

- Complexity check: 9 files (4 app, 3 tests, 2 docs), 0 new types. Over the
  8-file line only by the two docs; nothing to cut.
- Minimum changes: D2 and D5 need no code. Every other decision maps to an item
  the user listed.
- 10x: make "what happens to a task's blocks" one rule the user can predict,
  stated in SPEC: a tick or Done that finishes a task clears what's planned after
  it (automatically in review, asked on Today), and any review row can be
  corrected before Finish. The plan already reaches this; the 10x version is
  CEO-10's session/task split.
- Platform potential: `leftBehindByTick` is the first "consequences of a tick"
  query; app-wide undo (TODO) could reuse it to restore what Remove deleted.
- Delight scan (candidates, each decided individually):
  1. VoiceOver announcement "Removed from Thursday" after the dialog's Remove
     (Today has no `BlockContent.remove` path to announce it). In
     `TodayView.swift`, minutes. CEO-6.
  2. A distinct style on Plan for an open block of a completed task, so a
     leftover is visible as such. `BlockView`/`TimelineStyle`, outside the plan's
     files. CEO-7.
  3. Visible Remove on iPhone and iPad (touch). Already a planned TODO (R5).
     CEO-8.
  4. Correct a block on a day whose review is finished. Already a planned TODO.
     CEO-9.
  5. Swipe "Not Done" on iOS review rows. A second path to D1 that the Mac
     lacks; the ⋯ menu stays the one path (P5). CEO-11.
  6. Session/task split (Layer 3). CEO-10.
  7. Catch-up shortcut. The user's Q4 (CEO-5).

#### Decision ledger (CEO)

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| CEO-1 (Step 0D) | Approach for the five items | plan as written | A plan / B D1+D4 only / C session split | approved | /autoplan auto-decision, P1+P3; A |
| CEO-2 (Q1, D1) | Where a done row is marked not done | every done row via ⋯ | past days only; outcomes in ⋯ | approved (taste) | /autoplan auto-decision, recommended option; surfaced at the final gate |
| CEO-3 (Q2, D2) | Remove on a completed task's block | task stays done | reopen; offer both | approved (taste) | /autoplan auto-decision, recommended option; final gate |
| CEO-4 (Q3, D3) | Today tick that finishes a task with later blocks | ask (dialog) | delete on tick (Lunatask); review action; leave | approved (taste) | /autoplan auto-decision, recommended option; final gate |
| CEO-5 (Q4, D5) | Catch-up shortcut now | not yet | build now | approved (taste) | /autoplan auto-decision, recommended option; final gate |
| CEO-6 (0G #1) | VoiceOver announcement after the dialog's Remove | none | announce "Removed from <day>" | approved | /autoplan auto-decision, P2 (in `TodayView.swift`, < 1 h) |
| CEO-7 (0G #2) | Leftover style on Plan | none | distinct style for a completed task's open block | deferred | /autoplan auto-decision, P3 (outside blast radius) → TODOS.md |
| CEO-8 (0G #3) | Visible Remove on touch | Mac + VoiceOver | touch path | deferred | already a planned TODO (Docs); P3 |
| CEO-9 (0G #4) | Correct a finished day | not possible | re-review entry point | deferred | already a planned TODO (Docs); P3 |
| CEO-10 (0G #6) | Session done vs task done | one tick does both | task-level "finished" | deferred | /autoplan auto-decision, P3 → TODOS.md; outside voice may raise it |
| CEO-11 (0G #5) | Swipe Not Done on iOS review rows | ⋯ only | add swipe | declined | /autoplan auto-decision, P5 (one path on every platform) |
| CEO-12 (0A P10, numbers) | Plan wording: "single tap" and the untagged estimate | as written | say "one tap, two at accessibility sizes"; tag "[estimated]" | approved | /autoplan auto-decision, mechanical (factual correction) |

#### 0I. Temporal interrogation

```
  HOUR 1 (foundations):  ReviewDraft's Basis and how choice(for:) expires; finish's
                         loop; the ReviewTests helpers (doneBlock, draft, finish).
  HOUR 2-3 (core logic): D4: read every choice before mutating, or a pass-1 close
                         changes a later row's basis. D6: toggling a done block's
                         mark must also clear a prefilled confirmed choice and
                         unconfirmedMinutes. D7: exclude the ticked block itself.
  HOUR 4-5 (integration): TodayView has two onToggle sites (timeline, Anytime strip);
                         the dialog state lives once at TodayView level. On iPad a
                         confirmationDialog is a popover anchored on the view it's
                         attached to. Each Views commit triggers the 15-minute
                         pregate build, so batch.
  HOUR 6+ (polish/tests): no #Preview can show a confirmationDialog; the dialog is
                         checked on simulators. VoiceOver focus after the dialog.
```

Effort: human ~1.5 days / CC ~1.5 h [estimated]. No feasibility blockers.

#### Spec review loop

Review 1 (general-purpose subagent, both inputs read in full): **6/10, FAIL**,
21 issues across all five dimensions. Claims it confirmed in code: the ten
cited tests exist, the `finish` loop is order-dependent as D4 says,
`removeFromPlan` never touches the todo, Today is the only tick path, and
`DaySummary` already routes through `countsAsDone`. Each issue was resolved by
/autoplan auto-decision (mechanical unless marked taste) and applied as baseline
edits:

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| CEO-13 (spec 2.6) | "Nothing outside Review can complete a task" contradicts Today's tick (`Block.swift:96-100`) | as written | "only a tick on Today completes a task" | approved | auto-decision, mechanical |
| CEO-14 (spec 1.1) | D1 Backlog on a row whose task another done block keeps completed (`Block.swift:110-112`) | unstated; manual check says "back in the Backlog" | state the outcome, conditional manual check | approved | auto-decision, mechanical |
| CEO-15 (spec 1.5, 5.2) | D3 presentation: confirmation dialog hides its title on iOS and needs an iPad anchor | confirmation dialog | alert, Remove destructive, Keep cancel | approved (taste) | auto-decision, P5; the design phase may revisit |
| CEO-16 (spec 1.2, 2.4, 2.7, 3.1, 3.2, 4.1, 5.1, 5.3) | D8: unreachable day wording, `[Block]` across the alert, no sync exists, announcement edge cases and wording | Thursday examples, models held, "(a sync)" | tomorrow-first copy with the hint formatter as fallback, persistent IDs fetched again, removed-only announcement matching "<title> removed", high priority | approved | auto-decision, mechanical (P5) |
| CEO-17 (spec 3.3) | D6 API unnamed; `toggleMarkedDone` callers in tests | unnamed | `toggleNotDoneMark(for:)`, `isMarkedNotDone(_:)`, rename to `toggleMark(_:)` | approved | auto-decision, mechanical |
| CEO-18 (spec 2.1) | TDD red step names the passing case (`ReviewTests.swift:657-666` convention) | `doneFirst: false` | `doneFirst: true` | approved | auto-decision, mechanical |
| CEO-19 (spec 1.4, 3.4) | Test gaps: failed Finish with a mark, anytime on today, D4 third test proves nothing, fixture order | missing | four test edits | approved | auto-decision, mechanical |
| CEO-20 (spec 1.3) | Multi-day catch-up can still leave a later block | unstated | R6, accepted risk; folded into the session/task todo | approved | auto-decision, P6 (flag, don't block) |
| CEO-21 (spec 2.2, 2.3, 2.5) | CEO additions only in the appendix; touch-Remove todo unconditional; 10x line overstates | appendix only | merged into D8, Design, Files, Steps, Manual checks, Docs; conditional todo; summary says "done or not-done row" | approved | auto-decision, mechanical |

Review 2 (fresh subagent, both inputs in full): **7/10, FAIL**, 15 issues. It
confirmed D4's red step, R3, D8's "only tomorrow in practice" (at most one open
block a day from today on), the D5 tap counts and the alert and high-priority
announcement precedents (`ReviewView.swift:85`, `BacklogView.swift:123-126`).

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| CEO-22 (spec2 1.1, 5.1) | D8's checks at Remove live in a view and have no test; fetching by persistent ID can fault | logic in `TodayView`, models held | `Block.leftovers(ofTask:blockIDs:today:now:in:)` in `Plan.swift`, `id` UUIDs fetched by predicate, four tests, a Mac second-window check | approved | auto-decision, P1+P5 |
| CEO-23 (spec2 1.2, 2.4) | A review Done keeps a block already on today (`ReviewTests.swift:427`); D7's set is wider than D16's | unstated | state both as deliberate; CEO 10x says "after today" | approved | auto-decision, mechanical |
| CEO-24 (spec2 2.1, 5.2) | An alert can't be dismissed by tapping outside; Return on the Mac undefined | "tapping outside keeps" | Keep is cancel and default: Esc and Return keep | approved | auto-decision, mechanical |
| CEO-25 (spec2 1.4) | The "Done Mon" hint reads the store and prefers "Also planned" (`ReviewView.swift:172-182`) | D1 says the hint tells the user | soften D1 and the manual check; hint unchanged | approved | auto-decision, P5 (no hint change in scope) |
| CEO-26 (spec2 2.3, 4.2) | Touch Remove conditional in the plan, unconditional in the summary, with no design | in scope under "Leave it" | "Leave it" sends the plan back for re-planning; summary matches | approved | auto-decision, P3 |
| CEO-27 (spec2 3.1, 3.2, 4.1) | D8 leans on the private `ReviewRow.hintText`; no copy for today or several days | hint formatter, "any other day" path | "tomorrow", "later today", plain date; several days announce "<title> removed" | approved | auto-decision, P5 |
| CEO-28 (spec2 1.3) | A toggle after an untick and re-tick could only clear a stale entry | unstated | toggle reads `isMarkedNotDone`; fresh mark replaces stale; test | approved | auto-decision, mechanical |
| CEO-29 (spec2 3.3, 1.4 minor) | D7's name "settled later"; a test missing from the rename list | open name | `leftBehindByTick(today:now:) -> [Block]`; add `markedDoneEndsWhenTickedOnToday` | approved | auto-decision, mechanical |
| CEO-30 (spec2 2.2, 3.4, 3.5) | Q3 still says Thursday; manual D3 setup misses the Plan tab's day; the appended block restates the body | as written | Q3 says tomorrow; setup names Tomorrow; the block points to the body as source of truth | approved | auto-decision, mechanical |

Review 3 (fresh subagent, both inputs in full, plus SPEC, TODOS, pregate and
issue #11): **8/10, FAIL**, 16 issues; Scope PASS. This was the third and last
launch, so the fixes below were verified by hand against the amended text
instead of a fourth review (see "Spec loop outcome").

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| CEO-31 (spec3 1.1, 2.2) | SPEC never states D16's half of the rule; three wordings of what a tick clears | §2 line only, "planned later" | §2 "still to come (after today, or later today)"; §3 "removes its blocks planned after today; a block already on today stays"; summary matches | approved | auto-decision, mechanical |
| CEO-32 (spec3 1.2) | Every done row now carries three trailing controls at default size (`ReviewView.swift:366-371`) | accessibility check only | default-size iPhone check, long title, 12-hour times | approved | auto-decision, mechanical |
| CEO-33 (spec3 1.3) | D4 by-hand check has no reachable setup | by-hand steps | tests only, with the reason | approved | auto-decision, P5 |
| CEO-34 (spec3 1.4, 1.5) | Silent "no list" after Backlog; `clearCarryChoices` with a mark untested | none | R7, named in the session/task todo; one D6 test | approved | auto-decision, mechanical |
| CEO-35 (spec3 2.3, 2.5) | R5 says D2 matters only on Mac/VoiceOver; singular copy while Remove can take several | as written | R5 covers the alert's Remove; plural message for several blocks | approved | auto-decision, mechanical |
| CEO-36 (spec3 3.1, 3.2) | Alert state lacks title and day label; `leftovers` error path unowned (Plan.swift has no logger) | IDs only, non-throwing | snapshot (ids, title, day label); `leftovers` throws, Today logs | approved | auto-decision, mechanical |
| CEO-37 (spec3 5.1, 5.2) | Step 2 renames `toggleMarkedDone` but `ReviewView.swift:200` still calls it, so the pregate build fails; Keep as cancel plus default is unproven | step 2 model-only; no invariant | rename the call site in step 2; invariant "Return never triggers Remove" with a fallback and a Mac check | approved | auto-decision, mechanical (P1: a destructive key path) |
| CEO-38 (spec3 2.1, 2.4, 2.6, 3.3) | Summary says "persistent IDs", "actually removed", "four test edits"; obligations read like a fifth question | as written | summary wording aligned and the four edits named; "CEO review: accepted" heading | approved | auto-decision, mechanical |

#### Spec loop outcome

Three launches (the cap). Scores 6, 7, 8 out of 10. Issues: 21 + 15 + 16 = 52
reported, 52 fixed in the plan or summary, 0 remaining unresolved. Review 3's
16 fixes were checked by hand against the amended input: issues verified 16 of
16 (13 in the plan readback, 3 in the CEO summary). Not re-reviewed by a fourth
reviewer. Metrics written to `analytics/spec-review.jsonl`: iterations 3, found
52, fixed 36 (confirmed by a later reviewer), remaining 16 (review 3's, fixed by
the parent but not reviewer-confirmed), score 8.

0H document approval: auto-decided **A) Approve these documents and continue to
0I** (both the plan and the CEO summary carry the exact decisions; P6). This
approves these document versions only. 0I ran above.

#### Dual voices (Step 0.5)

Bound input: `autoplan-ceo-U8rBD5/ceo-implementation.md`, sha256 `e3d235e3…`.

**Claude CEO subagent** (native, read `native-prompt.md` 1–576, returned
`INPUT: ceo e3d235e3…`, matching the snapshot). Eight findings:
1. HIGH: item 3 is a symptom; Review's carry checks only the target day, the
   one path that gives an open task two open blocks from today on. Widen the
   guard and D3/D7/D8 (alert, IDs, announcement, invariant, R1) all go.
2. HIGH: the plan names its root cause (session vs task) and defers it; decide
   the rule now.
3. HIGH: nothing outside Review can complete or delete a backlog task; a typo
   can only leave by being planned, missed and dropped. Add a todo above D3.
4. MEDIUM: three of five items come from code review, not daily use; split the
   PR and rank backlog Complete/Delete, touch Remove and the evening reminder.
5. MEDIUM: if D3 stays, Keep as the default keeps the wrong state.
6. MEDIUM: D1 exposes Backlog that hides a task; make Backlog reopen it.
7. MEDIUM: a third control on every done row; compare a tappable glyph.
8. MEDIUM: Q3 lacks the guard option; the accepted list must follow.

**Codex CEO voice** (`codex exec`, model gpt-6-astra, `OUTSIDE_STATUS:
completed`, `VERDICT: FINDINGS`). Seven findings, six High:
1. Decide whether blocks are sessions or whole-task completion before building
   cleanup (`Block.swift:94`).
2. D4 lets an inferred completion delete an explicit Tomorrow choice; resolve
   at the task level and show the resulting schedule before Finish.
3. Backlog can silently hide work while correction expires; make Backlog
   reopen visibly or explain, and add a history/reopen route.
4. D3's alert defaults to Keep, but touch users can't remove the block later;
   ship touch removal before or with D3.
5. D5 protects the ritual before its value is shown; test a three-day absence
   with an optional bulk reset.
6. Unfinished blocks lose their actual time, so the accuracy signal leaves out
   multi-session effort.
7. The scope optimizes internal consistency; separate the order fix from the
   behavioural expansion and trial it in daily use.

```
CEO DUAL VOICES — CONSENSUS TABLE:
  Dimension                             Claude   Codex   Consensus
  1. Premises valid?                    partly   no      CONFIRMED concern (item 3's source; tick = task)
  2. Right problem to solve?            partly   partly  CONFIRMED concern (code-review gaps over daily-use gaps)
  3. Scope calibration correct?         no       no      CONFIRMED (D3's alert is a third of the build)
  4. Alternatives sufficiently explored? no      no      CONFIRMED (guard; touch Remove; bulk reset; glyph tap)
  5. Competitive/market risks covered?  no       no      CONFIRMED (trust erodes through prompts and hidden states)
  6. 6-month trajectory sound?          no       no      CONFIRMED (the deferred session/task call)
CONFIRMED = completed subagent + outside.
```

Disagreements: Codex #2 (D4's deletion of an explicit carry) and #5 (catch-up
now) have no Claude counterpart; Claude #7 (glyph tap) has no Codex
counterpart. Each is a taste decision below.

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| CEO-39 (Claude 1, Codex 4) | Q3/D3: the alert treats a symptom; the carry (`Review.swift:332-341`) is the only source | alert on Today's tick | carry guard (D3, D7); Today unchanged | approved (taste) | auto-decision, P1+P5; both voices reject the alert; surfaced at the final gate |
| CEO-40 (follows CEO-39) | Alert-only work: CEO-6 announcement, CEO-15/16/22/24/27/36 and CEO-37's invariant | in plan | dropped as moot | approved | auto-decision, mechanical |
| CEO-41 (Claude 3, Codex 3) | Backlog has no Complete or Delete (`TodoDetailView.swift:52-60`, no `onDelete` in `BacklogView`) | none | TODO, ranked in the gate's deferred list | deferred | auto-decision, P3 (outside blast radius) |
| CEO-42 (Codex 6) | Unfinished blocks lose actual time (`Review.swift:391-396`) | none | TODO | deferred | auto-decision, P3 |
| CEO-43 (Codex 5) | Catch-up shortcut now | D5 not yet | test a bulk reset | approved (taste) | auto-decision: keep D5, add a two-week revisit and record the hypothesis |
| CEO-44 (Codex 2) | D4 deletes a block the user carried when another row's Done finishes the task | D4 as written | warn before Finish | approved (taste) | auto-decision: keep D4 (matches the settled `doneAndTomorrowOnOneTodoLeaveNothingAfterToday`); surfaced at the gate |
| CEO-45 (Claude 7) | D1's control: ⋯ vs tapping the glyph | ⋯ | tappable glyph | approved (taste) | auto-decision: keep ⋯ (one pattern with marked rows); the design phase rechecks |
| CEO-46 (Claude 4, Codex 7) | Split the order fix from the behaviour change | one PR | split | approved (taste) | auto-decision: one PR (P6); with the alert gone the plan is D1, D2, D4, D6, D7 only |
| CEO-47 (Section 1 A1, Section 5) | `finish` branches past five times with the guard and two passes | inline | private static `carry(_:todo:target:today:in:)` | approved | auto-decision, P5 (in blast radius, minutes) |
| CEO-48 (Section 6) | The guard has no test for a completed task with a later open block | missing | one D7 test | approved | auto-decision, P1 |

**User Challenges (never auto-decided; queued for the final gate):**
- **UC-1 (Claude 2, Codex 1): decide session-done versus task-done now.**
  The plan keeps "any done block completes the task" (SPEC data model,
  `Block.swift:94-100`) and defers the question as a TODO. Both voices say to
  decide it before building more lifecycle rules. With the guard, the plan no
  longer builds Today-side cleanup, so what's left (D1, D4, D6) doesn't depend
  on the answer; the cost of deferring is R6 and R7.
- **UC-2 (Claude 6, Codex 3): Backlog on a done block should mean the
  backlog.** Today, Backlog on a block whose task another done block keeps
  completed leaves the task in no list (pinned by
  `backlogOnADoneBlockKeepsCompletionFromAnotherDoneBlock`; R7). Both voices
  say to reopen the task (or say what will happen). That reverses a settled,
  tested behaviour, so the user decides; the plan keeps it until then.

#### Review sections (on the amended plan: D1, D2, D4, D5, D6, D7)

**Current scope.** Mode SELECTIVE EXPANSION (/autoplan override). Accepted:
CEO-1 (approach A), CEO-2/3/5 (Q1, Q2, Q4 recommended), CEO-39 (Q3 → carry
guard), CEO-12 to CEO-38 where they still apply, CEO-43 to CEO-46. Deferred to
TODOS: CEO-7, -8, -9, -10, -41, -42. Declined: CEO-11. Dropped as moot:
CEO-6 and the alert-only fixes (CEO-40). Pending at the gate: UC-1, UC-2.

**Section 1: Architecture.** Three components change: `DayReview.finish` (two
passes plus the carry guard), `ReviewDraft`/`ReviewSession` (not-done marks),
and `ReviewRow` (the ⋯ menu). No new types, files or dependencies; `TodayView`,
`Plan.swift` code and the timeline stay as they are.

```
  ReviewView ──► ReviewRow (⋯ Mark as Not Done / Done)
      │                 │ .toggleDone
      ▼                 ▼
  ReviewSession.toggleMark ──► ReviewDraft.toggleNotDoneMark / markedDone
      │                              │ countsAsDone, choice(for:)
      ▼                              ▼
  DayReview.finish(day, blocks, draft, targetDay, now)
      ├─ read all choices (snapshot)
      ├─ pass 1: Tomorrow (carry guard D7) / Backlog / collect Drop
      ├─ pass 2: Done (tick; finished if the task is open now)
      ├─ Drops (cancel task, close its open blocks)
      ├─ D16 (delete open blocks after today of finished tasks)
      └─ save, or rollback and rethrow
```

Data flow, four paths, for Finish with a not-done mark: happy (a marked done
block with Backlog is unticked and closed as backlog); nil (the block has no
todo, CloudKit-style: `guard let todo` skips it, as now); empty (no choices:
nothing written, the day's `DayReview` is still touched, as now); error (save
fails: rollback, the draft and marks survive, the alert offers Try Again, as
now). State machine of a review row:

```
  open ──Mark as Done──► marked done ──tick on Today──► done (mark ends)
   ▲                         │Mark as Not Done
   └─────────────────────────┘
  done ──Mark as Not Done──► marked not done ──Mark as Done──► done
   │                            │ untick on Today → open (mark inert)
   │                            │ re-tick → done (new completedAt, mark inert)
   └──(locked outcomes: moved/backlog/dropped: no transitions in review)
```

Impossible transitions and their guards: a mark on a locked block (`Basis`
returns nil, so `toggleNotDoneMark` is a no-op); a not-done mark on an open
block (no-op); a stale mark applying after a re-tick (`completedAt` basis).
Coupling: the guard reads `todo.blocks`, already read by the existing
`alreadyPlanned`; no new coupling. Scale: a task has a handful of blocks, a day
a few dozen; nothing grows with use. Security and rollback: no new surface; a
revert of the PR restores the old behaviour with no data change, since marks
are in memory and the guard writes the same fields as before.
Finding A1 (WARNING): `finish` grows a guard and a second pass on top of
drops and D16. Auto-decided (CEO-47, P5): extract the Tomorrow case into a
private static `carry(_:todo:target:today:in:)` so `finish` reads as the
pass list in the diagram. In blast radius, minutes of work.

**Section 2: Error & Rescue map.**

```
  METHOD/CODEPATH                 | WHAT CAN GO WRONG                     | CLASS
  --------------------------------|---------------------------------------|----------------
  DayReview.finish                | existing-review fetch fails           | SwiftData fetch error
                                  | save fails                            | SwiftData save error
                                  | block without todo                    | (data) skipped
  carry guard (D7)                | todo.blocks faulted / empty           | (data) treated as none
  ReviewDraft.toggleNotDoneMark   | block locked or open                  | (state) no-op
  ReviewSession.toggleMark        | watch fires after a failed Finish     | (state) existing re-watch
  ReviewView ⋯ menu               | none beyond the above                 | —

  CLASS                 | RESCUED? | RESCUE ACTION                         | USER SEES
  ----------------------|----------|---------------------------------------|---------------------------
  fetch error (finish)  | Y        | throw before any change               | "Couldn't save this review" alert
  save error (finish)   | Y        | rollback, rethrow, draft kept, logged | alert with Try Again
  block without todo    | Y        | skipped, day stays unreviewed         | the row doesn't show (as now)
  locked/open no-op     | Y        | nothing changes                       | the row doesn't move
```

No gaps: every new path is pure or reuses `finish`'s existing rescue, which is
logged with `privacy: .public` (issue #11 fix) and tested by
`failedFinishRestoresLaterBlocksDeletedByDone` plus the new failed-Finish-with-
mark test.

**Section 3: Security & threat model.** No new input, endpoint, permission,
secret or dependency. Data stays in the local SwiftData store; review choices
are in memory until Finish. Threat: none new (likelihood Low, impact Low). The
one destructive path, D16's deletion, is unchanged in kind; D4 makes it
deterministic.

**Section 4: Data flow and interaction edge cases.**

```
  ⋯ tap ─► toggleMark ─► draft (mark, choice nil) ─► row moves ─► outcome ─► Finish ─► store
            │ locked/open: no-op   │ stale entry: replaced   │ Today tick: basis expires
```

| Interaction | Edge case | Handled? | How |
|---|---|---|---|
| Mark as Not Done | double tap | yes | a toggle: two taps return to Done |
| Mark as Not Done | block ticked or unticked on Today meanwhile | yes | `completedAt` basis (D6) |
| Mark as Not Done | P flips at 18:00 with Tomorrow chosen | yes | `clearCarryChoices` keeps the mark (D6 test) |
| Finish | double click | yes | existing: the button is disabled while rows wait, and a second Finish of a reviewed day only touches `reviewedAt` |
| Finish | save fails | yes | rollback, marks kept (test) |
| Tomorrow (carry) | task already planned today or later | yes | D7 guard, `movedTo` the existing day |
| Tomorrow (carry) | another row of the same task Drops | yes | Drops run last and close every open block (existing test) |
| Tomorrow (carry) | the existing later block is deleted by D16 | yes | `movedDay` returns nil, the row reads "Moved" (existing rule) |
| Today tick | task has a pair from before this build | partly | R8: the leftover stays until Remove or review |

Async ordering: none new. `finish` runs on the main actor in one call; the
only cross-time interaction is a Today tick between draft choices and Finish,
which the basis already covers.

**Section 5: Code quality.** New code fits existing patterns (the basis enum,
draft-level state, `finish`'s pass structure). Naming: `toggleMark`,
`toggleNotDoneMark`, `isMarkedNotDone` say what they do. Duplication: none; the
guard reuses the `alreadyPlanned` shape. Complexity: `finish` would branch past
five times without A1's extraction (CEO-47 covers it). `ReviewView.swift` stays
at about 690 lines; D1 removes `isMarkedDone` and adds one menu call, net
neutral.

**Section 6: Tests.**

```
  NEW CODEPATH                     TYPE   HAPPY                         FAILURE / EDGE
  finish two passes (D4)           unit   both row orders               third block earlier; confirmed row; save fails
  carry guard (D7)                 unit   planned today → no new block  planned tomorrow (target today); own block;
                                                                       completed task with a later block (CEO-48)
  toggleNotDoneMark (D6)           unit   mark → not done               locked/open no-op; stale; clearCarryChoices;
                                                                       failed Finish keeps the mark
  countsAsDone via summary (D6)    unit   marked block not counted      after Backlog
  removeFromPlan comment (D2)      unit   completed task stays out      —
  ReviewRow ⋯ (D1)                 manual default and accessibility sizes, VoiceOver
```

Gap found (CEO-48, auto-decided, P1): the guard has no test for a completed
task that already has a later open block (Review's Tomorrow on another of its
blocks must not add a second). Added to D7's tests. The 2am-Friday test is the
D4 pair in both orders; the hostile one is mark, untick, re-tick, mark; the
chaos one is a failed save with marks pending. No time-dependent flakiness:
fixtures use `store.now` and day offsets. Pyramid: all unit plus manual UI
checks, matching the repo (hostless tests; views checked by hand and by the
macOS and iOS builds, per the learning applied above).

**Section 7: Performance.** The guard scans one task's blocks per Tomorrow
row; `finish` already does the same scan. No new fetches, queries or caches.
The only fetch (`DayReview` by day) is unchanged.

**Section 8: Observability.** Local app, no telemetry. `finish` failures are
logged (category "Review"); the clamp repair is logged. The guard changes no
error path, so it needs no log; its effect is visible in the row ("Moved to
<day>"). Debuggability three weeks later: the store keeps `movedTo` and the
outcome on each block, enough to reconstruct a carry.

**Section 9: Deployment and rollout.** No schema change: marks are in memory;
the guard writes the existing `outcome` and `movedTo`. One PR, no flag. Old and
new code never share a store at once (local-only). Rollback: revert the PR; no
data to undo. Post-merge check: the manual list above on one simulator and the
Mac.

**Section 10: Long-term trajectory.** Reversibility 4/5: the guard changes a
user-visible behaviour (R1) but writes no new data. Debt: R6 and R7 stay as
accepted states pending UC-1 and UC-2; six todos are added, two of them
(backlog Complete/Delete, touch Remove) larger than this plan. Path
dependency: the guard makes "one open block from today on" a rule every new
block-creating feature must keep (R2 tells the anytime batch). A new engineer
reads the rule in D7's doc comment and in SPEC. Retrospective on cherry-picks:
the one accepted expansion (the announcement) turned out to belong to the
dropped alert; nothing rejected was load-bearing.

**Section 11: Design and UX.** UI scope: the review row's ⋯ menu (D1). Item 3
now has no UI.

```
  Review day ─► Done section: row [time ✓] [±] [⋯] ─⋯─► "Mark as Not Done"
                   │                                       │
                   │                                       ▼
                   │                      Not done section: row + Tomorrow·Backlog·Drop [⋯ Mark as Done]
                   ▼                                       │ choose
              Finish (enabled when every row decided) ◄────┘
```

| Feature | Loading | Empty | Error | Success | Partial |
|---|---|---|---|---|---|
| Mark as Not Done | n/a (local) | no done rows: no menu | save fails: alert, choices kept | row moves, summary updates | some rows undecided: "N left" |

Accessibility: the action is in the row's VoiceOver actions; the menu is a
44 pt target (`ReviewStyle.menuSize`). Risk of clutter at the default size is
the manual check added in review 3. CEO-45 keeps ⋯ over a tappable glyph; the
design phase rechecks it. Recommend: the design phase (next in this run)
reviews the row.

#### What already exists

| Sub-problem | Existing code | Reused? |
|---|---|---|
| Not-done choices on done blocks | `finish`'s `close` (`Review.swift:391-396`) | yes |
| Choice tied to block state | `ReviewDraft.Basis` | yes, for marks |
| Row menu | `ReviewRow.moreMenu` | yes, on every done row |
| Duplicate guard on carry | `alreadyPlanned` (`Review.swift:332-341`) | widened (D7) |
| One open block from today on | `Todo.isPlannable` | the rule D7 extends to the carry |
| Remove on a completed task's block | `Block.removeFromPlan` | unchanged (D2) |

#### NOT in scope

Deferred (TODOS.md at implementation, plan "Docs"): touch Remove (CEO-8),
correcting a finished day (CEO-9), leftover style on Plan (CEO-7), session
versus task (CEO-10, and UC-1), backlog Complete/Delete (CEO-41), effort on
unfinished blocks (CEO-42), the catch-up shortcut (D5, revisit in two weeks).
Rejected: swipe Not Done on iOS rows (CEO-11, one path per platform); the
Today alert (CEO-39). Out of slice: issue #11's CloudKit items, app-wide undo.

#### Dream state delta

The plan now closes all five items with the model unchanged and one new
invariant (one open block from today on). Left between it and the 12-month
ideal: the session/task split (UC-1), retrieval of completed or hidden tasks
(UC-2, CEO-41), corrections after Finish (CEO-9), touch Remove (CEO-8) and
undo.

#### Failure Modes Registry

```
  CODEPATH              | FAILURE MODE                         | RESCUED? | TEST? | USER SEES?            | LOGGED?
  ----------------------|--------------------------------------|----------|-------|-----------------------|--------
  finish (save)         | save fails mid-review                | Y        | Y     | alert, choices kept   | Y
  finish (D4)           | row order changes D16's result       | Y (D4)   | Y     | same result any order | n/a
  carry guard (D7)      | explicit Tomorrow kept on today      | Y (R1)   | Y     | "Moved to <day>"      | n/a
  toggleNotDoneMark     | stale mark after untick and re-tick  | Y        | Y     | row moves on 1st tap  | n/a
  Backlog on done block | task left in no list (R7)            | N (UC-2) | Y*    | Silent                | N
  multi-day catch-up    | later block survives a mistaken tick | N (R6)   | N     | block on Plan         | N
```

\* pinned by `backlogOnADoneBlockKeepsCompletionFromAnotherDoneBlock` as
current behaviour. The R7 row is RESCUED=N and USER SEES=Silent but has a
test, so it isn't a CRITICAL GAP by the registry's rule; it is UC-2. The R6
row is visible on Plan. Critical gaps: 0.

#### Stale diagram audit

The files this plan touches (`Review.swift`, `ReviewView.swift`) have no ASCII
diagrams; `finish`'s doc comment describes Drop's ordering and D16 in prose and
gains D4's pass order and D7's guard (Design section). None stale.

#### Implementation Tasks

Synthesized from this review's findings. Each task derives from a specific
finding above.

- [ ] **T1 (P1, human: ~2h / CC: ~15min)** — Review — two-pass `finish` (D4)
  - Surfaced by: item 4; Step 0 P8 (`Review.swift:318-325`)
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: the D4 tests, `doneFirst: true` red first
- [ ] **T2 (P1, human: ~2h / CC: ~15min)** — Review — carry guard and `carry` helper (D7, CEO-39, CEO-47, CEO-48)
  - Surfaced by: dual voices (Claude 1, Codex 4); Section 1 A1; Section 6
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: the D7 tests, including the completed-task case
- [ ] **T3 (P1, human: ~3h / CC: ~20min)** — Review — not-done marks and `toggleMark` (D6)
  - Surfaced by: item 1; spec reviews (CEO-17, CEO-28, CEO-34, CEO-37)
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlanner/Views/ReviewView.swift` (call site), `DailyPlannerTests/ReviewTests.swift`, `DailyPlannerTests/DaySummaryTests.swift`
  - Verify: the D6 and DaySummary tests; the pregate build
- [ ] **T4 (P1, human: ~2h / CC: ~15min)** — ReviewView — ⋯ Mark as Not Done on every done row (D1)
  - Surfaced by: issue #11; Section 11
  - Files: `DailyPlanner/Views/ReviewView.swift`
  - Verify: the manual D1 checks; macOS and iOS builds
- [ ] **T5 (P2, human: ~30min / CC: ~5min)** — Plan — pin D2 with a test and a comment
  - Surfaced by: item 2
  - Files: `DailyPlanner/Models/Plan.swift`, `DailyPlannerTests/PlanTests.swift`
  - Verify: the D2 test
- [ ] **T6 (P2, human: ~1h / CC: ~10min)** — Docs — SPEC, TODOS (six new todos), issue #11
  - Surfaced by: Docs; CEO-7 to CEO-10, CEO-41, CEO-42
  - Files: `docs/SPEC.md`, `docs/TODOS.md`
  - Verify: read-through; issue #11 item ticked after the PR opens

Effort ratios assumed: features ~30x, tests ~50x, docs ~10x.

#### Completion Summary (CEO)

```
  +====================================================================+
  |            MEGA PLAN REVIEW — COMPLETION SUMMARY                   |
  +====================================================================+
  | Mode selected        | SELECTIVE EXPANSION                         |
  | System Audit         | review seams fixed 3x before; D3 lands in   |
  |                      | the most-churned view; no in-flight overlap |
  | Step 0               | approach A; Q1/Q2/Q4 as recommended; Q3 →   |
  |                      | carry guard after the dual voices           |
  | Section 1  (Arch)    | 1 issue found (A1, extract carry)           |
  | Section 2  (Errors)  | 6 error paths mapped, 0 GAPS                |
  | Section 3  (Security)| 0 issues found, 0 High severity             |
  | Section 4  (Data/UX) | 9 edge cases mapped, 1 partly handled (R8)  |
  | Section 5  (Quality) | 1 issue found (same as A1)                  |
  | Section 6  (Tests)   | Diagram produced, 1 gap (CEO-48)            |
  | Section 7  (Perf)    | 0 issues found                              |
  | Section 8  (Observ)  | 0 gaps found                                |
  | Section 9  (Deploy)  | 0 risks flagged                             |
  | Section 10 (Future)  | Reversibility: 4/5, debt items: 2 (R6, R7)  |
  | Section 11 (Design)  | 1 issue (CEO-45, taste, to design phase)    |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (9 items)                           |
  | What already exists  | written                                     |
  | Dream state delta    | written                                     |
  | Error/rescue registry| 6 rows, 0 CRITICAL GAPS                     |
  | Failure modes        | 6 total, 0 CRITICAL GAPS                    |
  | TODOS.md updates     | 6 items proposed (written at implementation)|
  | Scope proposals      | 7 proposed, 1 accepted (later moot)         |
  | CEO plan             | written (ceo-plans/2026-11-13-review-…)     |
  | Outside voice        | codex completed (7 findings)                |
  | Lake Score           | N/A (no coverage-scored questions)          |
  | Diagrams produced    | 6 (architecture, state machine, data flow,  |
  |                      | error map, carry flow, user flow)           |
  | Stale diagrams found | 0                                           |
  | Unresolved decisions | 2 (UC-1, UC-2, at the final gate)           |
  | Reality rows         | 7/7 rows (PLAN_REALITY complete), 1 unverif.|
  +====================================================================+
```

Approval readiness: PASS. Checked rows CEO-1 to CEO-48 against their
/autoplan auto-decision references above (taste rows marked); UC-1 and UC-2
stay pending and are not in accepted work.

<!-- AUTONOMOUS DECISION LOG -->
## Decision Audit Trail

| # | Phase | Decision | Classification | Principle | Rationale | Rejected |
|---|-------|----------|----------------|-----------|-----------|----------|
| 1 | Pre | Skip /office-hours | Mechanical | P6 | plan already states premises and alternatives (plan-tune adjudicator) | run /office-hours |
| 2 | CEO | Approach: the plan as written (CEO-1) | Mechanical | P1+P3 | covers all five items in files already in play | D1+D4 only; session split now |
| 3 | CEO | Q1: Mark as Not Done on every done row (CEO-2) | Taste | P5 | one rule per row kind | past days only; outcomes in ⋯ |
| 4 | CEO | Q2: completed task stays done on Remove (CEO-3) | Taste | P3 | nothing outside Review can complete a backlog task | reopen; both actions |
| 5 | CEO | Q4: no catch-up shortcut yet, revisit in two weeks (CEO-5, CEO-43) | Taste | P6 | no evidence yet; Codex disagrees | build now |
| 6 | CEO | Defer leftover style, touch Remove, finished-day fix, session split (CEO-7 to -10) | Mechanical | P3 | outside blast radius | add to scope |
| 7 | CEO | Decline swipe Not Done (CEO-11) | Mechanical | P5 | one path on every platform | add swipe |
| 8 | CEO | Factual corrections in D5 (CEO-12) | Mechanical | P5 | one tap, two at accessibility sizes | as written |
| 9 | CEO | Spec review 1 fixes (CEO-13 to -21) | Mechanical | P1+P5 | 21 issues, all in scope | leave open |
| 10 | CEO | Spec review 2 fixes (CEO-22 to -30) | Mechanical | P1+P5 | 15 issues | leave open |
| 11 | CEO | Spec review 3 fixes (CEO-31 to -38) | Mechanical | P1+P5 | 16 issues, verified 16 of 16 by hand | fourth review (cap) |
| 12 | CEO | Q3: carry guard instead of the Today alert (CEO-39) | Taste | P1+P5 | both voices reject the alert; guard removes the state | alert; delete on tick |
| 13 | CEO | Drop the alert-only work (CEO-40) | Mechanical | P4 | moot after CEO-39 | keep |
| 14 | CEO | Defer backlog Complete/Delete and unfinished effort (CEO-41, -42) | Mechanical | P3 | outside blast radius | add to scope |
| 15 | CEO | Keep D4's deletion of an explicit carry (CEO-44) | Taste | P6 | matches the settled two-open-blocks test; Codex disagrees | warn before Finish |
| 16 | CEO | Keep ⋯ over a tappable glyph (CEO-45) | Taste | P5 | one pattern with marked rows | glyph tap |
| 17 | CEO | One PR (CEO-46) | Taste | P6 | plan is small after CEO-39 | split |
| 18 | CEO | Extract the carry helper (CEO-47) | Mechanical | P5 | `finish` complexity | inline |
| 19 | CEO | Guard test for a completed task (CEO-48) | Mechanical | P1 | untested branch | none |

#### Accepted obligations (CEO)

<!-- autoplan-baseline-edits:ceo {"sourceSha256":"7a889c4ce9a7d4b637216b89a32bc155e9f825a51dc235aa8e7569eb57efe558","replacements":[{"oldText":"D2, D3 and D5 carry the recommended answers. D4 and D6–D8 are engineering\ndecisions that follow from rules already decided.","newText":"D2, D3 and D5 carry the recommended answers (D3 changed in the CEO review).\nD4, D6 and D7 are engineering decisions that follow from rules already decided."},{"oldText":"(`Todo.isPlannable`). There's no list of completed tasks. Nothing outside\n  Review can complete, cancel or delete a task.","newText":"(`Todo.isPlannable`). There's no list of completed tasks. Outside Review,\n  only a tick on Today completes a task, and nothing cancels or deletes one."},{"oldText":"  In each of those, the later block is deliberate replanning.\n","newText":"  In each of those, the later block is deliberate replanning. A block already\n  planned on today also stays (`doneKeepsABlockAlreadyPlannedToday`): D16 looks\n  only after today.\n"},{"oldText":"- **Items 2 and 3 are about the same state:** a completed task with an open\n  block still ahead. Item 3 decides how often it arises, and item 2 decides\n  how it ends.","newText":"- **Items 2 and 3 are about the same state:** a completed task with an open\n  block still ahead. Item 3 decides how often it arises, and item 2 decides\n  how it ends. It also arises on purpose from Review's Tomorrow on a task\n  another block finished, and from a review Done that keeps a block already\n  planned on today."},{"oldText":"- **A visible Remove from Today/Tomorrow on iPhone and iPad** (R5). It's in\n  scope only if Q3 is answered \"Leave it\". Otherwise it becomes a todo.","newText":"- **A visible Remove from Today/Tomorrow on iPhone and iPad** (R5). It becomes\n  a todo; item 3 no longer depends on it (D3). If Q3 is answered \"Leave it\",\n  this plan goes back for re-planning with a touch design."},{"oldText":"  - Nothing is written until Finish. There, `close` unticks the block and gives\n    it the outcome, as it already does.\n","newText":"  - Nothing is written until Finish. There, `close` unticks the block and gives\n    it the outcome, as it already does.\n  - If another block of the task is still done, the task stays completed after\n    Finish (`Block.reopen`): Backlog then puts it in no list, and Tomorrow plans\n    more work on a done task, as `tomorrowOnACompletedTodoKeepsItCompleted`\n    already pins. The row's hint often shows this (\"Done Mon\"), but it reads\n    the store, not the draft, and prefers \"Also planned\", so it isn't a\n    guarantee; this plan doesn't change the hint.\n"},{"oldText":"- **D3 (item 3, Q3): When a tick on Today finishes a task, Today asks about its\n  later blocks.**\n  - **When it asks.** The tick finishes the task (it was open before, the same\n    test as D16), and the task has other blocks that Remove from Today/Tomorrow\n    would take off.\n  - **The dialog.** A confirmation dialog: \"Write the report is also planned\n    for Thursday\", with **Remove from Thursday** and **Keep**.\n  - **Remove** deletes those blocks through `removeFromPlan`. The task stays\n    completed (D2).\n  - **Keep** changes nothing.\n  - **A tick on a task another block had already finished asks nothing.** As\n    in D16, its later block is deliberate replanning.\n  - **Why not delete on the tick, as D16 does in review?** A tick on Today is\n    one tap and often a stray one: R10 took tomorrow's checkboxes away for that\n    reason. An untick couldn't bring the deleted blocks back. Review is a\n    deliberate step, so D16 stays automatic there.\n  - **Why not rely on Remove from Tomorrow?** iPhone and iPad have no visible\n    Remove. The block would stay on tomorrow, count in its capacity, show on\n    Today the next day and come back in that night's review.\n  - Rejected: an action on the ticked row in tonight's review (the row already\n    reads \"Also planned Thu\"). It wouldn't interrupt, but it needs more draft\n    state, the block stays put until the review, and it never goes if the\n    review is skipped.\n\n","newText":"- **D3 (item 3, Q3): Prevent the state at its only source, Review's carry.**\n  - `Todo.plan` already refuses a task with an open block today or later.\n    Review's Tomorrow is the one path that adds a second: `finish` checks for\n    an open block on the target day only. So a task planned on Plan Today while\n    an older block was still unreviewed gets a second block on tomorrow when the\n    evening review carries that older block. A tick on today's block then\n    finishes the task and leaves tomorrow's behind. That's item 3.\n  - **The rule.** An open block of the task already planned today or later\n    counts as the carry's target. The carried block closes as moved, with\n    `movedTo` set to the earliest such block's day, and no block is added, so\n    \"Moved to <day>\" points at the plan that's already there. The row's\n    existing hint (\"Also planned <day>\") shows this before Finish.\n  - **\"Today\" on a task already planned tomorrow** keeps tomorrow's block: the\n    carry doesn't pull it forward, since deleting a block someone planned, from\n    inside Review, is what D16 avoids. The hint shows it.\n  - **Result.** An open task never has more than one open block from today on,\n    so a tick on Today can't leave one behind and Today needs no prompt. Item\n    3's todo gets its answer: neither clean up on Today nor rely on Remove from\n    Tomorrow. Pairs made before this build stay until Remove or that day's\n    review closes them (R8).\n  - Rejected:\n    - An alert on Today's tick (\"Also planned for tomorrow\", Remove or Keep),\n      the plan's earlier recommendation. It needed a model query, ID\n      snapshots, a fetch at Remove, an announcement and a keyboard invariant,\n      put a modal on the app's most frequent action, and defaulted to keeping\n      the leftover, which touch users then couldn't remove. Both CEO voices\n      rejected it.\n    - Removing the later blocks on the tick (Lunatask does): an untick couldn't\n      bring them back.\n    - Relying on Remove from Tomorrow: iPhone and iPad have no visible Remove.\n    - An action on the ticked row in tonight's review: more draft state, and\n      the block stays until the review.\n\n"},{"oldText":"Each not-done row is already a single\n    tap on a segmented control.","newText":"Each not-done row is already one\n    tap on a segmented control (a menu, so two taps, at accessibility sizes)."},{"oldText":"so it's about an hour's work\n    when it's wanted:","newText":"so it's about an hour's work\n    [estimated] when it's wanted:"},{"oldText":"    - VoiceOver gets the same action. The model side is one draft method, with\n      no model change.\n","newText":"    - VoiceOver gets the same action. The model side is one draft method, with\n      no model change.\n  - **Revisit** after two weeks of the morning gate. The opposite view, from\n    the CEO review's outside voice: an optional bulk reset may make returning\n    after a lapse easier, and a three-day absence is the test of it.\n"},{"oldText":"  - **`ReviewSession.toggleMark(_:)` replaces `toggleMarkedDone(_:)` at the\n    call site.** On a done block it toggles the not-done mark; on an open block,\n    Mark as Done. Either way it clears the choice and the unconfirmed time, as\n    now.","newText":"  - **API.** `ReviewDraft.toggleNotDoneMark(for:)` reads `isMarkedNotDone(_:)`:\n    when a mark applies it's removed; otherwise a fresh mark replaces any stale\n    entry (one left by an untick and re-tick). It's a no-op on an open or\n    locked block. Both live on the draft, so a draft built without a session\n    (`DaySummaryTests`) can mark blocks. `ReviewSession.toggleMarkedDone(_:)` is\n    renamed `toggleMark(_:)`: on a done block it toggles the not-done mark, on\n    an open block Mark as Done. Either way it clears the choice and the\n    unconfirmed time, as now. Existing tests move to the new name."},{"oldText":"- **D7: D3's \"later blocks\" are the blocks Remove would take off.**\n  - It's a model function in `Models/Plan.swift`, next to `removeFromPlan`:\n    `Block.leftBehindByTick(today:now:)`. The name gets settled while\n    implementing.\n  - It returns nothing unless this block and its task are both open, so a\n    tick here would finish the task.\n  - Otherwise it returns the task's other open blocks that\n    `isRemovableFromPlan(today:now:)` allows: any day after today, or today and\n    not started.\n  - Today calls it before the tick, so it's a plain function that hostless\n    tests reach. `BlockEditing` doesn't change.\n\n- **D8: How the dialog names the blocks.**\n  - By the earliest block's day: \"later today\", \"tomorrow\", a weekday within a\n    week, else the date.\n  - With blocks on more than one day: \"Thursday and 1 more day\".\n  - At Remove, `removeFromPlan` checks each block again: one that started or\n    closed in the meantime is skipped. If the task is open again by then (a\n    sync), nothing is removed.\n\n","newText":"- **D7: The carry guard in `finish`.**\n  - In the Tomorrow case, `alreadyPlanned` becomes: the task has another open\n    block (`!== block`) whose day is today or later, where today is the start\n    of `now`. The block itself is left out, because the evening review of\n    today carries today's own open block.\n  - `movedTo` is the earliest such block's day when one exists, else the\n    target, where the new block goes.\n  - Within one Finish, a second Tomorrow row of the same task finds the block\n    the first row created, as now.\n  - The Tomorrow case moves into a private static\n    `carry(_:todo:target:today:in:)`, so `finish` reads as the list of passes\n    in the Design section.\n  - Only `Models/Review.swift` changes. `Todo.plan` and `isPlannable`\n    already hold the rule for planning, so after this the rule holds for every\n    way the app creates a block.\n\n"},{"oldText":"### Today's tick (D3, D7, D8)\n\n```\nTodayView onToggle(block)            (timeline and Anytime strip)\n  ├─ later = block.leftBehindByTick(today:, now:)     // before the tick\n  ├─ editing.toggle(block, at: now)\n  └─ later non-empty → cleanup = (title, later) → .confirmationDialog\n        Remove from Thursday → editing.remove(each, today:, now:)\n        Keep                 → nothing\n```\n\n","newText":"### Review's carry (D3, D7)\n\n```\nfinish, a Tomorrow row (pass 1 of D4)\n  ├─ close(block, as: .moved)\n  ├─ existing = the task's other open blocks on today or later\n  │    ├─ some → movedTo = earliest existing day; no new block\n  │    └─ none → movedTo = target; insert Block(target, same start and length)\n  └─ the Done pass, Drops and D16 then run as in D4\n```\n\n"},{"oldText":"## Files\n\n| File | Change |\n| --- | --- |\n| `Models/Review.swift` | `finish` in two passes (D4); not-done marks in `ReviewDraft`, `ReviewSession.toggleMark` (D6) |\n| `Models/Plan.swift` | `Block.leftBehindByTick(today:now:)` (D7), and `removeFromPlan`'s comment on a completed task (D2). Nothing else: the anytime batch may also edit this file |\n| `Views/ReviewView.swift` | ⋯ on every done row, the VoiceOver action, `isMarkedDone` removed (D1); a preview with a ticked block marked not done |\n| `Views/TodayView.swift` | the confirmation dialog (D3, D8) |\n| `DailyPlannerTests/ReviewTests.swift`, `PlanTests.swift`, `DaySummaryTests.swift` | See Tests |\n| `docs/SPEC.md`, `docs/TODOS.md`, issue #11 | See Docs |\n\n`DaySummary.swift`, `BlockEditing.swift`, `BlockView.swift`, `AnytimeStrip.swift`\nand `PlanDayView.swift` don't change.\n\n","newText":"## Files\n\n| File | Change |\n| --- | --- |\n| `Models/Review.swift` | `finish` in two passes (D4) and the carry guard (D7); not-done marks in `ReviewDraft`, `ReviewSession.toggleMark` (D6) |\n| `Models/Plan.swift` | `removeFromPlan`'s doc comment on a completed task (D2). Nothing else: the anytime batch may also edit this file |\n| `Views/ReviewView.swift` | ⋯ on every done row, the VoiceOver action, `isMarkedDone` removed, the `toggleMark` call (D1, D6); a preview with a ticked block marked not done |\n| `DailyPlannerTests/ReviewTests.swift`, `PlanTests.swift`, `DaySummaryTests.swift` | See Tests |\n| `docs/SPEC.md`, `docs/TODOS.md`, issue #11 | See Docs |\n\n`DaySummary.swift`, `TodayView.swift`, `BlockEditing.swift`, `BlockView.swift`,\n`AnytimeStrip.swift` and `PlanDayView.swift` don't change.\n\n"},{"oldText":"## Steps\n\nOne PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS test\nbuild on every `DailyPlanner/**` commit.\n\n1. **D4.** Write the order tests first and watch the `doneFirst: false` case\n   fail. Then split `finish` into two passes. Commit.\n2. **D6.** Not-done marks in `ReviewDraft`, plus `toggleMark`, with tests.\n   Commit.\n3. **D1.** `ReviewView` rows, the VoiceOver action, and a preview: \"Yesterday,\n   ticked by mistake\", a done block marked not done with Backlog chosen.\n   Commit.\n4. **D7, D8, D3.** `leftBehindByTick` with tests, then Today's dialog. Commit.\n5. **D2.** The pinning test and the comment. It can ride along with step 4.\n6. **Docs** (see Docs). Tick issue #11's item once the PR is open.\n7. **Verify.** Run\n   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,\n   then the iOS simulator build, then the manual checks below.\n\n","newText":"## Steps\n\nOne PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS test\nbuild on every `DailyPlanner/**` commit.\n\n1. **D4.** Write the order tests first and watch the case where the Done row\n   comes first fail (`doneFirst: true`, the existing test's convention). Then\n   split `finish` into two passes. Commit.\n2. **D7.** Write the carry-guard tests first and watch them fail, then widen\n   the guard. Commit.\n3. **D6.** Not-done marks in `ReviewDraft`, plus `toggleMark`, with tests, and\n   the one-line rename at its call site (`ReviewView.swift:200`), so this\n   commit builds under the pregate. Commit.\n4. **D1.** `ReviewView` rows, the VoiceOver action, and a preview: \"Yesterday,\n   ticked by mistake\", a done block marked not done with Backlog chosen.\n   Commit.\n5. **D2.** The pinning test and the comment. It can ride along with step 2.\n6. **Docs** (see Docs). Tick issue #11's item once the PR is open.\n7. **Verify.** Run\n   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,\n   then the iOS simulator build, then the manual checks below.\n\n"},{"oldText":"## Tests\n\nHostless, in `DailyPlannerTests`, with the existing `Store` helpers. \"Ticked\"\nmeans `doneBlock(_:day:)`. A not-done choice on a ticked block is made against\nits done state, as the new UI does.\n\n- **`ReviewTests`, D4:**\n  - `@Test(arguments: [true, false])`: a ticked block gets Tomorrow and an open\n    block of the same task gets Done, in both row orders. Afterwards there's no\n    open block after today, the ticked block is moved, the other is done, and\n    `completedAt` is `now`.\n  - The same with a third block of the task ticked two days earlier. In both\n    orders the carried block stays and `completedAt` stays that day.\n  - A confirmed done row and an open block given Done, in both orders. Nothing\n    is deleted, since the task was finished before the review.\n  - The existing D16 tests pass unchanged: `doneAndTomorrowOnOneTodoLeaveNothingAfterToday`,\n    `doneOnAnAlreadyDoneBlockKeepsALaterBlock`,\n    `doneOnAnOpenBlockOfACompletedTodoKeepsALaterBlock`,\n    `doneRemovesABlockJustCarriedToToday`,\n    `failedFinishRestoresLaterBlocksDeletedByDone`.\n- **`ReviewTests`, D6:**\n  - Marking a ticked block not done: `countsAsDone` is false, `choice` is nil\n    (a prefilled confirmed time is cleared), and `isComplete` is false until an\n    outcome is chosen. A Backlog choice then applies, and Finish unticks the\n    block and closes it as backlog.\n  - Toggling the mark back: the block counts as done, with no choice.\n  - An untick on Today ends the mark's effect: the row is open, and a choice\n    made while marked no longer applies. A re-tick (new `completedAt`) puts the\n    row back in Done.\n  - A mark on an open or a locked block does nothing.\n  - `ReviewSession.toggleMark` on an open block still marks it done, and the\n    existing mark tests (`unmarkedBlockKeepsItsChoiceAcrossATick`,\n    `failedFinishKeepsMarksForTheRetry`) pass.\n- **`DaySummaryTests`:** a ticked block marked not done doesn't count as done.\n  The planned count and minutes are unchanged, and after Backlog it's still not\n  done.\n- **`PlanTests`:**\n  - D2: `removeFromPlan` on a completed task's later block deletes the block.\n    The task keeps `completedAt` and isn't in `Todo.backlog`.\n  - D7: `leftBehindByTick` on an open block of an open task returns the task's\n    open blocks after today and its not-started blocks on today. It leaves out\n    the block itself, started or missed blocks on today, past days and closed\n    blocks.\n  - D7: it returns nothing for a done block (an untick) and for a block of a\n    task that's already completed or cancelled.\n\n","newText":"## Tests\n\nHostless, in `DailyPlannerTests`, with the existing `Store` helpers. \"Ticked\"\nmeans `doneBlock(_:day:)`. A not-done choice on a ticked block is made against\nits done state, as the new UI does.\n\n- **`ReviewTests`, D4:**\n  - `@Test(arguments: [true, false])`: a ticked block gets Tomorrow and an open\n    block of the same task gets Done, in both row orders. Afterwards there's no\n    open block after today, the ticked block is moved, the other is done, and\n    `completedAt` is `now`.\n  - The same with a third block of the task ticked two days earlier, and ticked\n    first in the fixture (`reopen` doesn't recompute `completedAt`). In both\n    orders the carried block stays and `completedAt` stays that day.\n  - A confirmed done row and an open block given Done, in both orders, with an\n    open block of the task on tomorrow. Tomorrow's block stays, since the task\n    was finished before the review.\n  - The existing D16 tests pass unchanged: `doneAndTomorrowOnOneTodoLeaveNothingAfterToday`,\n    `doneOnAnAlreadyDoneBlockKeepsALaterBlock`,\n    `doneOnAnOpenBlockOfACompletedTodoKeepsALaterBlock`,\n    `doneRemovesABlockJustCarriedToToday`,\n    `failedFinishRestoresLaterBlocksDeletedByDone`.\n- **`ReviewTests`, D7:**\n  - The evening review (target tomorrow) of a past block whose task is planned\n    today: no block is added on tomorrow; the old block is moved with\n    `movedTo` today, and `movedDay` returns today. Ticking today's block then\n    leaves no open block after today (item 3 can't arise).\n  - The morning review (target today) of a past block whose task is planned\n    tomorrow: no block is added on today; `movedTo` is tomorrow.\n  - The evening review of today's own open block with nothing later: it's\n    carried to tomorrow as now (the guard leaves the block itself out).\n  - A completed task that already has an open block on tomorrow: Tomorrow on\n    another of its blocks adds no second block.\n  - The existing carry tests pass unchanged:\n    `tomorrowCreatesNoSecondBlockOnTheTargetDay`,\n    `tomorrowWithTodayAsTheTargetCreatesNoDuplicate`,\n    `tomorrowIgnoresAClosedBlockAlreadyOnTheTargetDay`,\n    `tomorrowOnACompletedTodoKeepsItCompleted`,\n    `dropClosesABlockJustCarriedToToday`.\n- **`ReviewTests`, D6:**\n  - Marking a ticked block not done: `countsAsDone` is false, `choice` is nil\n    (a prefilled confirmed time is cleared), and `isComplete` is false until an\n    outcome is chosen. A Backlog choice then applies, and Finish unticks the\n    block and closes it as backlog.\n  - Toggling the mark back: the block counts as done, with no choice.\n  - An untick on Today ends the mark's effect: the row is open, and a choice\n    made while marked no longer applies. A re-tick (new `completedAt`) puts the\n    row back in Done.\n  - A mark on an open or a locked block does nothing.\n  - A stale mark: mark, untick, re-tick, then mark again, and the block is\n    marked (one toggle, not two).\n  - `clearCarryChoices` on a ticked block marked not done with Tomorrow chosen:\n    the row stays in Not done with no outcome (the mark survives), not in Done.\n  - A failed Finish with a block marked not done (modelled on\n    `failedFinishKeepsMarksForTheRetry`): after the rollback and refetch the\n    block is done with the same `completedAt`, so the mark and its Backlog\n    choice still apply for the retry.\n  - `ReviewSession.toggleMark` on an open block still marks it done, and the\n    existing mark tests (`markedDoneEndsWhenTickedOnToday`,\n    `unmarkedBlockKeepsItsChoiceAcrossATick`,\n    `failedFinishKeepsMarksForTheRetry`) pass under the new name.\n- **`DaySummaryTests`:** a ticked block marked not done doesn't count as done.\n  The planned count and minutes are unchanged, and after Backlog it's still not\n  done.\n- **`PlanTests`, D2:** `removeFromPlan` on a completed task's later block\n  deletes the block. The task keeps `completedAt` and isn't in `Todo.backlog`.\n\n"},{"oldText":"## Manual verification\n\nOn the iPhone 17 Pro and iPad simulators (iOS 26) and on the Mac. Use\n`-clockOffsetDays` (plan-today E5) to make a day \"yesterday\".\n\n- **Mark as Not Done (D1):**\n  - Tick a block, relaunch with `-clockOffsetDays 1` and review yesterday. ⋯ →\n    Mark as Not Done moves the row to Not done, and the summary's Done count\n    drops by one.\n  - Pick Backlog and Finish. The task is back in the Backlog.\n  - Mark as Done instead brings the row back to Done, unconfirmed.\n  - On a re-review, a confirmed row marked not done loses its time.\n  - VoiceOver offers \"Mark as Not Done\" on done rows.\n  - At accessibility sizes the three done controls wrap under the title.\n- **Today's tick (D3):**\n  - Give a task a block today and one tomorrow: plan it on Plan Today while an\n    unreviewed past block of it exists, then carry that block to tomorrow in\n    the evening review.\n  - Tick today's block. The dialog names Tomorrow. Remove takes tomorrow's block\n    off Plan, and the capacity bar drops. Keep leaves it.\n  - Ticking a task with no later block shows no dialog.\n  - Ticking from the Anytime strip behaves the same.\n  - VoiceOver focus comes back to the block after the dialog.\n  - Check on iPhone, iPad and the Mac.\n- **Row order (D4):** it's covered by the tests. By hand: a task with a ticked\n  09:00 block and an open 15:00 block. Mark 09:00 not done → Tomorrow, mark\n  15:00 done, Finish. Nothing for the task is on tomorrow. Then repeat with the\n  times swapped.\n\n","newText":"## Manual verification\n\nOn the iPhone 17 Pro and iPad simulators (iOS 26) and on the Mac. Use\n`-clockOffsetDays` (plan-today E5) to make a day \"yesterday\".\n\n- **Mark as Not Done (D1):**\n  - Tick a block, relaunch with `-clockOffsetDays 1` and review yesterday. ⋯ →\n    Mark as Not Done moves the row to Not done, and the summary's Done count\n    drops by one.\n  - Pick Backlog and Finish. The task is back in the Backlog, unless another of\n    its blocks is still done or it has an open block today or later.\n  - Mark as Done instead brings the row back to Done, unconfirmed.\n  - On a re-review, a confirmed row marked not done loses its time.\n  - VoiceOver offers \"Mark as Not Done\" on done rows.\n  - At accessibility sizes the three done controls wrap under the title.\n  - At the default size on iPhone, a done row with a long title and 12-hour\n    times still fits the time button, ± and ⋯ beside the title without\n    clipping them (every done row now carries all three).\n- **Review's carry (D3, D7):**\n  - Plan a task on Plan Today while an older block of it is still unreviewed.\n    In the evening, with the Plan tab on Tomorrow, review the older day: its\n    row reads \"Also planned <today>\". Choose Tomorrow and Finish.\n  - Nothing is added on tomorrow, and a re-review shows \"Moved to <today>\".\n  - Tick today's block on Today: nothing is left on tomorrow, and no prompt\n    appears.\n- **Row order (D4):** covered by the tests in both orders. No by-hand check:\n  a ticked and an open block of one task on one day needs a contrived setup\n  (tick on Today, then carry a past block onto today).\n\n"},{"oldText":"## Risks\n\n- **R1: The dialog right after a tick (D3).** On iPhone the dialog, the done\n  haptic and the tick animation all happen at once. A multi-session task also\n  asks each time its first session is ticked. Check it on the simulator. If it\n  grates, the fallback is Q3's review option.\n- **R2: Overlap with the parallel batches.** The anytime batch may add\n  functions to `Models/Plan.swift` and touch `TodayView`'s Anytime strip wiring.\n  This batch adds one function at the end of `Plan.swift`'s `Block` extension\n  and one dialog in `TodayView`. Whoever merges second rebases; the hunks are\n  small.\n- **R3: D4 changes which date `Todo.completedAt` keeps in one row order.** Only\n  `Todo.isOpen` and the review hint's `completedAt != nil` read it, and the\n  hint takes its day from the blocks, so nothing on screen changes.\n- **R4: D1 lets a review undo a confirmed time on a past day,** which changes\n  that day's figures and the 14-day accuracy. That's intended, since it's a\n  correction, and the summary shows it before Finish.\n- **R5: There's no visible Remove on iPhone and iPad.** D2 only matters where\n  Remove exists (the Mac and VoiceOver). D3 is the touch path for item 3's\n  case. A leftover block of a completed task from Review's Tomorrow, which is\n  deliberate, can still only be removed on the Mac. This becomes a todo.\n\n","newText":"## Risks\n\n- **R1: The guard changes what Tomorrow does in one case (D3, D7).** The user\n  picks Tomorrow and the task stays on the day it's already planned. The row's\n  \"Also planned\" hint shows it before Finish and \"Moved to <day>\" after. If it\n  confuses in use, the alternative is to pull the existing block forward to\n  the target.\n- **R2: Overlap with the parallel batches.** The anytime batch may add\n  functions to `Models/Plan.swift` and touch `TodayView`. This batch adds\n  only a doc comment to `Plan.swift` and leaves `TodayView` alone. If the\n  anytime batch adds a new way to create blocks, it has to keep the rule that\n  an open task has one open block from today on (`isPlannable`), or item 3\n  comes back.\n- **R3: D4 changes which date `Todo.completedAt` keeps in one row order.** Only\n  `Todo.isOpen` and the review hint's `completedAt != nil` read it, and the\n  hint takes its day from the blocks, so nothing on screen changes.\n- **R4: D1 lets a review undo a confirmed time on a past day,** which changes\n  that day's figures and the 14-day accuracy. That's intended, since it's a\n  correction, and the summary shows it before Finish.\n- **R5: There's no visible Remove on iPhone and iPad.** D2 governs the Plan\n  tab's Remove (the Mac and VoiceOver). A leftover of a completed task from\n  Review's Tomorrow, which is deliberate, can still only be removed on the\n  Mac. This becomes a todo.\n- **R6: D4 fixes one day's Finish, not a catch-up across days.** The gate\n  finishes days oldest first. A Done on an older day, judged while a later\n  day's tick still completes the task, finishes nothing; if that later tick is\n  then marked not done, the task keeps its later block and an older\n  `completedAt`. Accepted: it takes a mistaken tick plus a carry in a\n  multi-day catch-up, and the block shows on Plan. The session-versus-task\n  todo covers the real fix.\n- **R7: D1's Backlog can leave a task in no list without a signal.** When\n  another block of the task is still done, Finish keeps it completed (D1), and\n  nothing at or after Finish says so. Accepted for now; the session-versus-task\n  todo names it.\n- **R8: Pairs made before this build stay.** A task already planned today and\n  tomorrow keeps both until Remove (Mac, VoiceOver) or that day's review closes\n  one. Rare, and the cost is one extra block on Plan.\n\n"},{"oldText":"## Docs\n\n**`docs/SPEC.md`:**\n\n- **§ 3 Done blocks:** add \"A block ticked by mistake can be marked not done;\n  it then gets an outcome like the others.\"\n- **§ 2 Interactions:** add \"Ticking the block that finishes a task asks whether\n  to remove the task's blocks planned later.\"\n\n**`docs/TODOS.md`:**\n\n- Tick items 2, 3 and 4.\n- Reword item 5 with D5's design, and keep it open.\n- Add \"Remove from Today/Tomorrow by touch on iPhone and iPad: today it's\n  only in the Mac context menu and VoiceOver (a long press lifts the block)\"\n  (R5).\n- Add \"Correct a block ticked by mistake on a day whose review is finished\n  (the day no longer shows in Review)\".\n\n**Issue #11:** tick \"A done block on a past day can't be marked not-done\", with\na comment that links the PR.\n\n","newText":"## Docs\n\n**`docs/SPEC.md` § 3:**\n\n- **Done blocks:** add \"A block ticked by mistake can be marked not done; it\n  then gets an outcome like the others.\" and \"Done in review on the block that\n  finishes a task removes its blocks planned after today; a block already on\n  today stays.\"\n- **Not-done blocks:** add \"Tomorrow on a block whose task is already planned\n  today or later keeps that plan instead of adding a second block.\"\n\n**`docs/TODOS.md`:**\n\n- Tick items 2, 3 and 4 (item 3 is answered by D3 and D7).\n- Reword item 5 with D5's design and its revisit note, and keep it open.\n- Add \"Remove from Today/Tomorrow by touch on iPhone and iPad: today it's\n  only in the Mac context menu and VoiceOver (a long press lifts the block)\"\n  (R5).\n- Add \"Correct a block ticked by mistake on a day whose review is finished\n  (the day no longer shows in Review)\".\n- Add \"Show an open block of a completed task differently on Plan, so a\n  leftover reads as one (from Review's Tomorrow on a done task, or a review\n  Done that keeps today's block)\".\n- Add \"Decide whether ticking a block should finish the task, or only the\n  session. Lunatask and Akiflow separate the two; this plan's item 2, R6 and\n  R7's silent Backlog come from joining them\".\n- Add \"Complete and delete a task from the backlog and the task detail: today\n  only Review's Drop removes a task, so a typo or a duplicate has to be\n  planned, missed and dropped\".\n- Add \"Record effort on blocks that weren't finished: a block carried to\n  Tomorrow loses its actual time, so a task worked in several sessions leaves\n  most of its effort out of the accuracy figures\".\n\n**Issue #11:** tick \"A done block on a past day can't be marked not-done\", with\na comment that links the PR.\n\n"},{"oldText":"## Open questions\n\nEach one is for the user. The first option is the recommendation, and the\ndecision above assumes it.\n\n- **Q1 (item 1 → D1): Where can a done row be marked not done?**\n  - **Every done row**, via ⋯ → Mark as Not Done. *(Recommended)*\n  - Past days' done rows only.\n  - The three outcomes straight in the done row's ⋯ menu.\n- **Q2 (item 2 → D2): Remove from Today/Tomorrow on a completed task's block\n  does what to the task?**\n  - **The task stays done:** the block is deleted, and the task leaves every\n    list. *(Recommended)*\n  - Back to Backlog: the task is reopened.\n  - Offer both as separate actions.\n- **Q3 (item 3 → D3): A tick on Today finishes a task that's planned again\n  later. What happens to the later blocks?**\n  - **Ask on the tick:** \"Also planned for Thursday\", with Remove or Keep.\n    *(Recommended)*\n  - Remove them on the tick (D16 on Today). An untick won't bring them back.\n  - Offer the removal on that row in tonight's review.\n  - Leave them, and make Remove visible on iPhone and iPad.\n- **Q4 (item 5 → D5): Build the catch-up shortcut now?**\n  - **Not yet.** Keep the todo with D5's design, and revisit once the morning\n    gate has been used for a while. *(Recommended)*\n  - Build it in this PR: \"All to Backlog\" on past days' Not done sections.\n","newText":"## Open questions\n\nEach one is for the user. The first option is the recommendation, and the\ndecision above assumes it.\n\n- **Q1 (item 1 → D1): Where can a done row be marked not done?**\n  - **Every done row**, via ⋯ → Mark as Not Done. *(Recommended)*\n  - Past days' done rows only.\n  - The three outcomes straight in the done row's ⋯ menu.\n- **Q2 (item 2 → D2): Remove from Today/Tomorrow on a completed task's block\n  does what to the task?**\n  - **The task stays done:** the block is deleted, and the task leaves every\n    list. *(Recommended)*\n  - Back to Backlog: the task is reopened.\n  - Offer both as separate actions.\n- **Q3 (item 3 → D3): A tick on Today finishes a task that's planned again\n  later. What should happen?**\n  - **Prevent it:** Review's carry never gives an open task a second block from\n    today on, so the case can't arise. *(Recommended; changed in the CEO\n    review)*\n  - Ask on the tick: an alert with Remove or Keep (the earlier recommendation).\n  - Remove the later blocks on the tick. An untick won't bring them back.\n  - Leave them, and make Remove visible on iPhone and iPad.\n- **Q4 (item 5 → D5): Build the catch-up shortcut now?**\n  - **Not yet.** Keep the todo with D5's design, and revisit after two weeks of\n    the morning gate. *(Recommended)*\n  - Build it in this PR: \"All to Backlog\" on past days' Not done sections.\n\n## CEO review: accepted\n"}]} -->

Baseline edits above: CEO-12 (D5 wording, [estimated] tag) and, after spec review 1,
CEO-13 to CEO-30 (see the ledger rows under "Spec review loop").

<!-- autoplan-accepted:ceo -->
- Source of truth: the decisions, design, tests and docs above. This list records what the CEO review
  accepted, by /autoplan auto-decision; Q1-Q4 stay surfaced at the final gate as taste decisions, and
  two User Challenges (session versus task; Backlog on a done block) wait for the user there.
- D1 Mark as Not Done on every done row; D2 a completed task stays done when its block is removed;
  D3 and D7 the carry guard (an open task keeps at most one open block from today on) instead of an
  alert on Today; D4 two-pass finish; D5 no catch-up shortcut in this PR, todo reworded with a revisit.
- The spec-review amendments that still apply after the guard (CEO-13 to CEO-38, minus those about
  the dropped alert): D1's completed-task outcome and softer hint claim, D6's API with the stale-mark
  rule, the TDD red step, the test edits, R6, R7, the default-size row check, step 3's call-site rename.
- From the review sections: the Tomorrow case moves into a private carry helper (CEO-47), and D7's
  tests include a completed task that already has an open block on tomorrow (CEO-48).
- Docs: SPEC states D16's rule and the carry rule; TODOS.md gains the touch-Remove, finished-day,
  leftover-style, session-versus-task, backlog Complete/Delete and unfinished-effort todos.
<!-- /autoplan-accepted:ceo -->

### Phase 2: Design review

Methodology: `plan-design-review` read 3/3 ranges (1–1576). Scope gate skipped
(autoplan: the plan is the target). Bound input `autoplan-design-TMLCt9`, sha256
`d370b1ce…`.

**Audit.** UI scope after the CEO phase: the review rows (D1) and their hints;
Today and Plan have no change. No DESIGN.md (an open TODO asks for
/design-consultation); the visual constants live in `ReviewStyle.swift`
(glyphs, 44 pt `menuSize`, `ActualTimeButtonStyle`). No prior design review on
this branch (`gstack-review-read`: none). Earlier review rounds (#10, #29) fixed
draft-versus-store mismatches in these rows. Learning applied:
`hostless-tests-skip-views` (views need the builds and manual checks).

**Step 0.** Initial rating 6/10: the controls, menu items and VoiceOver
actions are named, but what each row says about its outcome, what happens at
narrow widths, and where focus goes when a row moves are left open. A 10 names
the row's layout at every width, each row state's text, and the focus path.
DESIGN.md: absent; universal principles plus `ReviewStyle`. Existing leverage:
`ReviewRow.moreMenu`, `menuLabel`, `keepsTrailingInline` (the stacked layout
already used at accessibility sizes), `ReviewStyle.choiceAnimation`, the row's
accessibility actions. Focus areas: all seven (auto-decided, P1).

**Mockups.** `DESIGN_READY`, but the first generation failed before any image:
"No image API key found (OpenAI or Gemini)". Fix: `export GEMINI_API_KEY=<key>`
or `$D setup --provider gemini`. Treated as `DESIGN_NOT_AVAILABLE`; text-only.

**CLAUDE SUBAGENT (design — independent review)**, `INPUT: design d370b1ce…`
(matches the snapshot), nine findings: (1 HIGH) three trailing controls leave
the title about 0 pt at default size on iPhone with 12-hour times [estimated
arithmetic]; choose the fallback now. (2 HIGH) the guard can make
"Tomorrow"/"Today" quietly do something else, and the "Also planned" hint uses a
different rule (after the reviewed day) from the guard (today or later); share
one destination function and show "Stays planned <day>". (3 HIGH) Backlog on a
done block whose task stays done later shows "In Backlog", which is false;
draft-aware "Still done <day>" and a "Not done" caption. (4) a round trip loses
an adjusted time. (5) a marked row's look and its "Later today" bar are
unspecified. (6) VoiceOver focus when a row changes section. (7) D2's Remove
item means two things on the Mac. (8) D5's todo needs a trigger and a steady
button. (9) partial and empty states to write down.

**CODEX SAYS (design — UX challenge)** (gpt-6-astra, `OUTSIDE_STATUS:
completed`), seven findings: (1 High) "Not done"/"Backlog" have no reliable
task-level meaning; resolve session versus task first. (2 High) the guard makes
the carry label misleading; show the real destination, e.g. "Keep existing
plan". (3 High) D4 silently overrides a Tomorrow that still looks valid; show
"Won't be carried" before Finish. (4 Medium) the layout protects controls before
task identity; width-aware stacking for narrow windows, Split View and larger
standard text. (5 Medium) no focus contract when a row moves. (6 Medium) newly
incomplete rows are counted but not explained; make "N left" jump to the next
row. (7 Low) no contrast check for the white-on-tint confirmed capsule.

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD (APP UI / OPERATE):
  Check                                    Claude   Codex    Consensus
  1. Brand unmistakable in first screen?   n/a      n/a      N/A (row change in an existing list)
  2. One strong visual anchor?             —        —        NOT SPEC'D (unchanged screen)
  3. Scannable by headlines only?          yes      —        NOT SPEC'D by Codex
  4. Each section has one job?             no       no       CONFIRMED failure (Not done/Backlog meanings)
  5. Cards actually necessary?             none     none     CONFIRMED (native List, no cards)
  6. Motion improves hierarchy?            —        —        NOT SPEC'D (existing choiceAnimation)
  7. Premium without decorative shadows?   n/a      n/a      N/A
  Hard rejections triggered:               none     none     CONFIRMED none
```

Overlaps (both voices): row crowding (C1/X4), the carry label (C2/X2), Backlog
meaning (C3/X1), focus on move (C6/X5). Single-voice: C4, C5, C7, C8, C9; X3,
X6, X7.

**Pass 1: Information architecture, 6 → 8.** What a done row shows first is the
title; at narrow widths the plan let controls win. DES-1 makes the title win
(stacked fallback). DES-2/DES-5 put the outcome's real effect on the hint line.
Left below 10: the hint is one line, so only the most important message shows.

**Pass 2: Interaction states, 5 → 8.** Added the row state table (Design,
"Review rows"): unconfirmed, confirmed, marked, carry selected, still done,
undone by Today, all marked (empty Done section), save failure. No loading
state (local, synchronous). Left: "N left" doesn't point at the row (DES-12,
declined).

**Pass 3: Journey, 6 → 8.** Storyboard added for the mistaken tick. The
catch-up journey's trust break (a "Today" that isn't honoured) is now named on
the row (DES-2); whether to pull the block forward stays a taste call (DES-13).
Correction after Finish remains a dead end (CEO-9 todo).

**Pass 4: AI slop risk, 8 → 8.** Native `List` (`.insetGrouped`/`.inset`),
system segmented control, SF Symbols, no cards, gradients or decoration; the
plan adds one standard menu. No hard rejections; litmus 4 is the meaning issue
handled in Passes 1–3.

**Pass 5: Design system alignment, 5 → 6.** No DESIGN.md; the plan reuses
`ReviewStyle` (glyphs, `menuSize`, `menuFont`, `hintFont`). New strings follow
the hint vocabulary ("Also planned", "Done"). Left: the DESIGN.md gap is an
existing TODO, outside this plan.

**Pass 6: Responsive and accessibility, 5 → 8.** Width-aware row (DES-1);
manual checks on a narrow Mac window, iPad Split View and the largest standard
text; VoiceOver announcement and focus (DES-4); 44 pt targets already in
`ReviewStyle.menuSize`. Left: contrast of the existing confirmed capsule
(white on tint) is unmeasured; it predates this plan (DES-14, deferred).

**Pass 7: Unresolved design decisions.**

```
  DECISION NEEDED                                    | IF DEFERRED, WHAT HAPPENS
  ---------------------------------------------------|---------------------------------------------
  Morning gate: pull a tomorrow block to "Today"?    | the task stays tomorrow; the hint says so (DES-13, taste)
  Carry label: hint vs relabelled segment            | hint "Stays planned <day>" ships (DES-2, taste)
  Mac context menu on review rows                    | ⋯ only on the Mac (DES-1 note, taste)
  "N left" jumps to the next undecided row           | user scans the list as now (DES-12)
  Contrast of the confirmed capsule                  | unmeasured, as today (DES-14)
```

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| DES-1 (C1, X4) | Done row width (`ReviewView.swift:366-371`, `keepsTrailingInline`) | inline unless accessibility size | `ViewThatFits`: inline, else stacked | approved | auto-decision, P5 structural; Mac context menu declined (taste, CEO-11) |
| DES-2 (C2, X2) | The guard vs the carry label and hint | "Also planned" hint | `carryOutcome`; hint "Stays planned <day>" | approved (taste) | auto-decision, P5; Codex's relabelled segment is the alternative |
| DES-3 (C3, X1) | "In Backlog" for a task that stays completed (`decidedText`) | "In Backlog" | "Not done" caption; "Still done <day>" hint from the draft | approved | auto-decision, P5; the reopen question stays UC-2 |
| DES-4 (C6, X5) | Focus when a row changes section | unspecified | announce + `AccessibilityFocusState` | approved | auto-decision, P1 (a11y principle 7) |
| DES-5 (X3) | D4 overrides a visible Tomorrow choice | silent | hint "Won't carry: done in this review" via `carryOutcome` | approved | auto-decision, P5; resolves CEO-44's visibility half |
| DES-6 (C4) | Round trip loses an adjusted time | cleared | keep in `unconfirmedMinutes` | approved | auto-decision, P1 |
| DES-7 (C5) | Marked row look and bar | unspecified | open-block look; "Later today" from start time | approved | auto-decision, P5 |
| DES-8 (C9) | Partial and empty states | unspecified | state table entries, all-marked preview | approved | auto-decision, mechanical |
| DES-9 (C8) | D5 todo trigger, steady header button | "two weeks" | named trigger; button stays until Finish | approved | auto-decision, mechanical |
| DES-10 (C7) | D2's Remove item reads the same for a done task | as is | note in the leftover-style todo | deferred | auto-decision, P3 (outside the plan's files) |
| DES-11 (Pass 3) | Journey storyboard | none | added | approved | auto-decision, mechanical |
| DES-12 (X6) | "N left" navigation | count only | jump to next row | declined | auto-decision, P3/P5: rows already show their pending state; not introduced by this plan |
| DES-13 (C2 step 3) | Morning gate pulls the block forward | stays | move to target | approved (taste) | auto-decision: keep D3's rule (P6), surfaced at the gate |
| DES-14 (X7) | Contrast of `ActualTimeButtonStyle` | unmeasured | checks in light, dark, increased contrast | deferred | auto-decision, P3: existing style, unchanged here |

Decision Audit Trail rows for this phase: 20 DES-1 width-aware row (Mechanical,
P5); 21 DES-2 carry hint (Taste, P5); 22 DES-3 honest caption and hint
(Mechanical, P5); 23 DES-4 focus (Mechanical, P1); 24 DES-5 "won't carry" hint
(Mechanical, P5); 25 DES-6 round trip (Mechanical, P1); 26 DES-7 marked look
(Mechanical, P5); 27 DES-8/9/11 states, todo, journey (Mechanical); 28 DES-10
and DES-14 deferred (Mechanical, P3); 29 DES-12 declined (Taste, P3); 30 DES-13
keep "stays" (Taste, P6); 31 skip the variant board (Mechanical: no image key).

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope = review rows        |
  | Step 0               | 6/10 initial; all seven passes              |
  | Pass 1  (Info Arch)  | 6/10 → 8/10 after fixes                     |
  | Pass 2  (States)     | 5/10 → 8/10 after fixes                     |
  | Pass 3  (Journey)    | 6/10 → 8/10 after fixes                     |
  | Pass 4  (AI Slop)    | 8/10 → 8/10 after fixes                     |
  | Pass 5  (Design Sys) | 5/10 → 6/10 after fixes                     |
  | Pass 6  (Responsive) | 5/10 → 8/10 after fixes                     |
  | Pass 7  (Decisions)  | 2 resolved by taste default, 3 deferred     |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (4 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 0 new (DES-10 folds into the leftover todo) |
  | Approved Mockups     | 0 generated (no image key), 0 approved      |
  | Decisions made       | 11 added to plan                            |
  | Decisions deferred   | 3 (DES-10, DES-12 declined, DES-14)         |
  | Overall design score | 5/10 → 6/10 (Pass 5 floor: no DESIGN.md)    |
  +====================================================================+
```

NOT in scope (design): DESIGN.md (existing TODO), contrast of the existing
capsule (DES-14), "N left" navigation (DES-12), a touch Remove (CEO-8). What
already exists: `ReviewStyle` tokens, `moreMenu`, the stacked accessibility
layout, `choiceAnimation`, row accessibility actions, the hint format.

Implementation tasks (design): folded into T3 (D6 round trip) and T4 (D1 row:
width, hints, caption, focus, previews), plus T7 below.

- [ ] **T7 (P1, human: ~2h / CC: ~15min)** — Review — `carryOutcome` and `stillDoneDay` (D8)
  - Surfaced by: design DES-2, DES-3, DES-5
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: the D8 tests; the manual multi-day catch-up check

#### Accepted obligations (design)

<!-- autoplan-baseline-edits:design {"sourceSha256":"53baae9277d6ea3bccb33ff058ab836dff25a9bb6ffe896ee0d67652613d457b","replacements":[{"oldText":"\"Moved to <day>\" points at the plan that's already there. The row's\n    existing hint (\"Also planned <day>\") shows this before Finish.","newText":"\"Moved to <day>\" points at the plan that's already there. Before Finish,\n    the row's hint says so (\"Stays planned <day>\", D8)."},{"oldText":"picks Tomorrow and the task stays on the day it's already planned. The row's\n  \"Also planned\" hint shows it before Finish and \"Moved to <day>\" after.","newText":"picks Tomorrow and the task stays on the day it's already planned. D8's\n  \"Stays planned <day>\" hint shows it before Finish and \"Moved to <day>\" after."},{"oldText":"D4, D6 and D7 are engineering decisions that follow from rules already decided.","newText":"D4 and D6–D8 are engineering and design decisions that follow from rules already decided."},{"oldText":"already pins. The row's hint often shows this (\"Done Mon\"), but it reads\n    the store, not the draft, and prefers \"Also planned\", so it isn't a\n    guarantee; this plan doesn't change the hint.","newText":"already pins. D8 makes the row say so before Finish (\"Still done <day>\"),\n    and the decided caption then reads \"Not done\", not \"In Backlog\"."},{"oldText":"  - VoiceOver: the done row's actions gain \"Mark as Not Done\".\n","newText":"  - VoiceOver: the done row's actions gain \"Mark as Not Done\". After either\n    toggle, VoiceOver announces \"Moved to Not done\" or \"Moved to Done\" and\n    focus stays on the moved row (`AccessibilityFocusState` keyed by block id),\n    since the row changes section and would otherwise lose focus.\n  - A round trip keeps the time: Mark as Not Done moves the row's minutes\n    (confirmed or not) into `unconfirmedMinutes`, so Mark as Done shows them\n    again, unconfirmed.\n  - The decided caption for a block closed as backlog whose task is still\n    completed reads \"Not done\" instead of \"In Backlog\" (`decidedText`).\n  - The row's layout, states and journey are under Design, \"Review rows\".\n"},{"oldText":"      menu reads differently from the not-done row's.\n","newText":"      menu reads differently from the not-done row's.\n    - A Mac context menu on review rows: a second path, against CEO-11's one\n      path per platform.\n    - A \"Was done 14:20\" hint on marked rows: more text on the busiest row.\n"},{"oldText":"    way the app creates a block.\n","newText":"    way the app creates a block.\n\n- **D8: What a review row says before Finish.**\n  - One model function, `ReviewDraft.carryOutcome(for:in:target:today:)` in\n    `Models/Review.swift`, gives what a Tomorrow choice will do: carry to the\n    target, stay on the day the task is already planned (D7), or not carry\n    because another row's Done in this draft finishes the task (D16 after D4).\n    `carry` in `finish` and the row both use it, so what the row says is what\n    Finish does.\n  - When the carry segment is selected, the hint line reads \"Stays planned\n    <day>\" (D7) or \"Won't carry: done in this review\" (D4's precedence, now\n    visible). `<day>` is \"today\", \"tomorrow\", else the weekday, as the hint\n    format already does.\n  - `ReviewDraft.stillDoneDay(for:in:)` gives the day of another block of the\n    task that will still be done after Finish: this day's blocks by\n    `countsAsDone` (so a second marked block counts as not done), other days'\n    by their stored outcome. On a marked row it shows as \"Still done <day>\",\n    ahead of \"Also planned\".\n  - Both functions take the day's blocks and the draft, so hostless tests reach\n    them. The hint stays one line; these replace it only on the rows named.\n"},{"oldText":"The glyph, the bar and \"Later today\" follow the section, as now. A done block\nmarked not done is never \"Later today\", which needs an open block.\n`ReviewRow.Model.isMarkedDone` goes: every done row has the menu. At\naccessibility sizes the done controls already move under the title, so a third\ncontrol fits, as it does on marked rows today.\n\n","newText":"The glyph and the bar follow the section, as now; a done block marked not done\nlooks like an open block in Not done (empty circle, outcome picker), on\npurpose, as marked-done rows mirror done ones. \"Later today\" and the upcoming\nbar come from the block's start time on a marked row too, so a block ticked\nearly but scheduled later today isn't drawn as missed.\n`ReviewRow.Model.isMarkedDone` goes: every done row has the menu.\n\n**Width.** The done row's inline layout (title, time range, time button, ±, ⋯)\nis tried first in a `ViewThatFits(in: .horizontal)`; when it doesn't fit, the\nrow uses the layout accessibility sizes already use (title first, time range\nand controls on the line below). The task's title wins over keeping the\ncontrols inline, at any text size, window width or device.\n\n| Row state | What the user sees |\n| --- | --- |\n| Done, unconfirmed | tinted time capsule, ±, ⋯ (Mark as Not Done) |\n| Done, confirmed | filled capsule with a tick, ±, ⋯ |\n| Marked not done, no outcome | empty circle, picker with nothing selected, ⋯ (Mark as Done); \"N left\" counts it |\n| Marked not done, Tomorrow selected | as above, hint \"Stays planned <day>\" or \"Won't carry: done in this review\" when D8 applies |\n| Marked not done, task still done elsewhere | hint \"Still done <day>\" |\n| Mark undone by an untick or re-tick on Today | the row returns to Not done (open) or Done; any choice made on it asks again; \"N left\" shows it (accepted, no extra message) |\n| Every done row marked | the Done section disappears, as empty sections already do |\n| Save fails at Finish | the existing alert; marks and choices kept |\n\n**Journey: the mistaken tick.**\n\n| Step | User does | User feels | Plan specifies |\n| --- | --- | --- | --- |\n| 1 | Sees a row in Done that didn't happen | \"that's wrong\" | ⋯ on every done row |\n| 2 | ⋯ → Mark as Not Done | relief, it moved | animation, announcement, focus stays on the row |\n| 3 | Picks Backlog or Tomorrow | in control | hint says where it will end up (D8) |\n| 4 | Finish | trust: the day reads right | summary counts drop before Finish |\n\n"},{"oldText":"| `Models/Review.swift` | `finish` in two passes (D4) and the carry guard (D7)","newText":"| `Models/Review.swift` | `finish` in two passes (D4) and the carry guard (D7); `carryOutcome` and `stillDoneDay` (D8)"},{"oldText":"| `Views/ReviewView.swift` | ⋯ on every done row","newText":"| `Views/ReviewView.swift` | the width-aware done row, the D8 hints, the \"Not done\" caption, focus and announcements, ⋯ on every done row"},{"oldText":"4. **D1.** `ReviewView` rows, the VoiceOver action, and a preview: \"Yesterday,\n   ticked by mistake\", a done block marked not done with Backlog chosen.\n   Commit.\n","newText":"4. **D8 model, then D1.** `carryOutcome` and `stillDoneDay` with tests, then\n   `ReviewView`: the width-aware row, the menu, the hints, the caption, focus\n   and announcements, and previews: \"Yesterday, ticked by mistake\" (a done\n   block marked not done with Backlog chosen), a long title with 12-hour times,\n   and a day whose done rows are all marked. Commit.\n"},{"oldText":"  - A mark on an open or a locked block does nothing.\n","newText":"  - A mark on an open or a locked block does nothing.\n  - A round trip: adjust a done row to 45m, Mark as Not Done, Mark as Done;\n    the row shows 45m unconfirmed.\n"},{"oldText":"- **`PlanTests`, D2:**","newText":"- **`ReviewTests`, D8:**\n  - `carryOutcome`: the target when nothing is planned; \"stays\" with the day\n    when the task is planned today or later (matching D7's tests); \"won't\n    carry\" when another block of the task has a Done choice that finishes it;\n    a multi-day catch-up where the task's other open block is on a past day\n    gives the target (the guard ignores it).\n  - `stillDoneDay`: another done block on this day counts unless it's marked\n    not done in the draft; a done block on another day counts; nil when no\n    other block is done.\n- **`PlanTests`, D2:**"},{"oldText":"    clipping them (every done row now carries all three).\n","newText":"    clipping them (every done row now carries all three); when it can't, the\n    row stacks (title first) instead of squeezing the title.\n  - The same row in a narrow Mac window, in iPad Split View, and at the\n    largest standard (non-accessibility) text size.\n  - Adjust a time, Mark as Not Done, Mark as Done: the adjusted time is back.\n  - With VoiceOver: after either toggle, \"Moved to …\" is announced and focus\n    is on the moved row.\n  - Tonight, mark a block ticked early but scheduled later today as not done:\n    it reads \"Later today\" with the upcoming bar, not missed.\n"},{"oldText":"  - Tick today's block on Today: nothing is left on tomorrow, and no prompt\n    appears.\n","newText":"  - Tick today's block on Today: nothing is left on tomorrow, and no prompt\n    appears.\n  - Before Finish, with Tomorrow selected on that row, the hint reads \"Stays\n    planned today\".\n  - In a multi-day catch-up where the task's other open block is on an earlier\n    unreviewed day, Tomorrow shows no \"Stays planned\" hint and does carry.\n"},{"oldText":"      have no outcome.\n","newText":"      have no outcome. Once shown it stays until Finish, so the header doesn't\n      jump as outcomes are picked.\n"},{"oldText":"  - **Revisit** after two weeks of the morning gate.","newText":"  - **Revisit** after two weeks of the morning gate, or sooner when a catch-up\n    of three or more days, or ten or more not-done rows, feels like a chore."},{"oldText":"- Reword item 5 with D5's design and its revisit note, and keep it open.","newText":"- Reword item 5 with D5's design, its trigger and revisit note, and keep it\n  open."},{"oldText":"  Done that keeps today's block)\".","newText":"  Done that keeps today's block); its Remove item could then read \"Remove\n  (task stays done)\"\"."},{"oldText":"  nothing at or after Finish says so. Accepted for now; the session-versus-task","newText":"  the task leaves every list. D8 says so before Finish (\"Still done <day>\")\n  and the caption reads \"Not done\" after. Accepted for now; the session-versus-task"}]} -->

<!-- autoplan-accepted:design -->
- Source of truth: D1 and D8, Design "Review rows", and the tests and manual checks above. This list
  records what the design review accepted by /autoplan auto-decision (DES-1 to DES-11).
- The done row is width-aware: inline when it fits, else title first with the time range and controls
  below, at any size or width (DES-1).
- D8: carryOutcome and stillDoneDay drive the hints "Stays planned <day>", "Won't carry: done in this
  review" and "Still done <day>", shared with finish's carry (DES-2, DES-3, DES-5).
- The decided caption reads "Not done" for a backlog block whose task stays completed (DES-3).
- After a toggle, VoiceOver announces the move and focus stays on the moved row (DES-4).
- A Mark as Not Done round trip restores the minutes, unconfirmed (DES-6).
- A marked row looks like an open block; "Later today" comes from its start time (DES-7).
- The row state table, the journey, the empty and partial states, the D5 todo's trigger and steady
  header button, and the leftover todo's Remove label note (DES-8 to DES-11).
<!-- /autoplan-accepted:design -->

### Phase 2.5: DX review (DX POLISH)

Methodology: `plan-devex-review` read 4/4 ranges (1–1870). Bound input
`autoplan-dx-VE2arO`, sha256 `745a5d02…`.

**Applicability.** The app has no external developer surface; DX was enabled
by Phase 0's term threshold ("action" ×5), which no label can negate. Applied
honestly to the plan's real developer surface: the agent or developer who
implements and verifies it. Product type (auto-decided, P6): an internal model
API (`ReviewDraft`, `ReviewSession`, `DayReview.finish`) plus its test helpers,
build commands and the DEBUG `-clockOffsetDays` argument. Mode: DX POLISH
(autoplan override).

```
TARGET DEVELOPER PERSONA
========================
Who:       an AI coding agent (Claude Code session) implementing this plan in a worktree
Context:   picks up docs/plans/review-lifecycle.md after approval; CLAUDE.md is agent-oriented
Tolerance: follows the plan literally; can't ask mid-step; pays for every 15-minute pregate build
Expects:   exact names, exact commands, tests that name the failure, no contradictions
```

**Empathy narrative (predicted from the plan and code, not observed).** I open
the plan and find seven steps, each with a commit. Step 1 tells me which test
case should fail first and why, so I trust the red step. Step 3 says to rename
`toggleMarkedDone`, but only names one call site; the pregate fails on the
test target and I lose fifteen minutes. D6 says the toggle clears the
unconfirmed time while D1 says it keeps it; I pick one and the round-trip test
tells me I picked wrong. D8 names `carryOutcome` but not what it returns or
which case wins when two apply, so I invent an enum. For the manual checks I
search for how to pass `-clockOffsetDays` on the simulator. Once I have green
tests, the moment that convinces me is the row reading "Stays planned today"
in the simulator, the same answer the test asserted.

**Competitive benchmark.** No external peer has the same start and endpoint
(a fresh worktree to a green hostless test run of this repo), so times aren't
compared. DX choices compared instead: Swift Testing's parameterized cases
(used here for both row orders) and the repo's own earlier plans, which put
copy-paste commands in manual checks (`docs/plans/task-detail.md:63`).

**TTHW.** Clock: a fresh worktree to the first green `xcodebuild test` run.
Steps: 2 commands (`xcodegen generate && xcodebuild test …`), copy-pasteable
from Step 7 and the pregate guard. Time: build-bound, up to the pregate's
900 s timeout [measured: `.gstack/pregate.json` `timeout_s`; the actual run
time is not measured, re-measure before relying on it]. Target, auto-decided
(P6): keep the current trajectory (the build time isn't in this plan's scope);
reduce the implementer's attention to the two commands plus the manual
launch commands. Magical moment: the simulator row reading the same outcome the
test asserted ("Stays planned today"); vehicle: the existing simulator flow
with `-clockOffsetDays` (DX POLISH, no new capability).

```
STAGE           | DEVELOPER DOES                                 | FRICTION POINTS                         | STATUS
----------------|------------------------------------------------|-----------------------------------------|--------
1. Discover     | reads Goal, rules, D1–D8                       | none                                    | ok
2. Install      | xcodegen generate                              | none                                    | ok
3. Hello World  | xcodebuild test (Step 7's command)             | build time (900 s pregate cap)          | ok (deferred: build speed)
4. Real Usage   | Steps 1–6 with tests first                     | rename sites; D6/D1 minutes; CarryOutcome | fixed (DX-2, DX-3, DX-11)
5. Debug        | a failed Finish save, then Try Again           | stale read loses a correction (CAP4)    | fixed (DX-1)
6. Upgrade      | an existing store and an older build           | no schema change; marks are in memory    | ok
```

```
FIRST-TIME DEVELOPER REPORT (predicted)
Persona: AI coding agent
T+0:00  Reads Steps; step 1's red case is named. Writes the D4 tests.
T+0:20  Step 3: renames toggleMarkedDone at ReviewView.swift:200; the test target
        still calls the old name (4 sites) → pregate build fails.   → fixed (DX-11)
T+0:40  D6 vs D1 on minutes; round-trip test fails.                 → fixed (DX-2)
T+1:00  D8: invents a CarryOutcome; the same-day A/B case reads "Stays" but A
        gets ticked.                                                → fixed (DX-3)
T+1:30  Manual checks: hunts for the simctl launch syntax.           → fixed (DX-10)
```

**CLAUDE SUBAGENT (DX — independent review)**, `INPUT: dx 745a5d02…` (matches):
scores getting started 7, API 5, errors 4 (CAP4), docs 7, escape hatches 5.
(1 Critical, CAP4) a failed save followed by Try Again before a refetch can
save the day while a marked done block is still done; (2 High) D6's toggle
contract contradicts D1's round trip, and `unconfirmedMinutes` isn't tied to
a tick; (3 High) `carryOutcome` lacks a type, precedence and per-case writes,
and the same-day A/B case gives the wrong hint; (4 High) the guard strands a
task on tomorrow for touch users in the morning case; (5–12 Medium) `in:` label
clash, `markedDone` missing from the D8 functions, two asymmetric mark stores,
toggle by block state instead of section, a silent no-op, manual checks without
commands, stale doc comments and incomplete rename sites, and the design list
under the CEO heading.

**CODEX SAYS (DX — developer experience challenge):** unavailable. The run
failed before any review with the provider's message "You've hit your usage
limit … try again at Nov 14th, 2026 1:57 AM" (`OUTSIDE_STATUS` not completed;
`REASON: execution_failed`). Fix: wait for the reset or add credits. Per the
preflight rules there are no more Codex calls this run.

```
DX DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Getting started < 5 min?          7/10    N/A    N/A (outside unavailable)
  2. API/CLI naming guessable?         5/10    N/A    N/A
  3. Error messages actionable?        4/10    N/A    N/A (single-voice CAP4, flagged)
  4. Docs findable & complete?         7/10    N/A    N/A
  5. Upgrade path safe?                ok      N/A    N/A
  6. Dev environment friction-free?    —       N/A    N/A
```

**Pass 1: Getting started, 7 → 8.** Two copy-paste commands to green; the
manual half lacked commands (DX-10 adds the iOS build and `simctl` launch
lines, the Mac scheme argument, the iPad model, and the DEBUG-only note).

**Pass 2: API design, 5 → 8.** DX-3 types `CarryOutcome` and its precedence;
DX-5 aligns labels with `from:`; DX-6 passes `markedDone`; DX-7 names the draft
store `markedNotDone` and explains the two stores; DX-8 toggles by section;
DX-9 returns `Bool`. Residual: two mark stores remain (one watched, one tied to
a tick) by necessity.

**Pass 3: Errors (agent-ready), 4 → 7.**

```
ERROR PATH MATRIX (agent-ready-v1)
Path                                   | Class      | what | fix | recovery | code | context | trace | redaction | channel | Cap
Finish save fails (existing)           | unexpected | pass | pass| pass     | N/A* | pass    | pass  | pass      | pass    | —
Try Again with a marked block (new)    | unexpected | pass | pass| pass**   | N/A* | pass    | pass  | pass      | pass    | — (was CAP4)
Finish incomplete (existing)           | validation | pass | pass| N/A      | N/A* | N/A     | N/A   | pass      | pass    | —
toggleNotDoneMark on open/locked (new) | usage      | pass | N/A | N/A      | N/A* | N/A     | N/A   | pass      | pass*** | —
```

\* End-user alerts in a local app carry no stable error codes; N/A with that
reason. \*\* DX-1: the rollback refresh makes the retry reconcile first.
\*\*\* returns `false`, the codebase's convention. Residual: the os_log line
uses `localizedDescription`, which drops the error domain and code (existing,
not introduced here; noted, not fixed).

**Pass 4: Docs, 7 → 8.** SPEC and TODOS text is given verbatim; DX-11 lists
every doc comment D6 and D7 make stale. Residual (DX-12, declined): the design
list sits right after the CEO list because the snapshot tool appends accepted
blocks back to back; its first bullet names its source.

**Pass 5: Upgrade path, 8 → 8.** No schema change (marks are in memory; the
carry writes the existing `outcome`, `movedTo` and, for DX-4, `day` of an open
future block). Local-only store, so no mixed-build sync. No issues.

**Pass 6: Dev environment, 6 → 7.** Hostless tests reach every new function;
views need the builds (learning `hostless-tests-skip-views`). Residual: the
pregate's build time (up to 900 s per commit), out of scope.

**Pass 7: Community, N/A → N/A.** A private single-user app; no community
surface. Evaluated: no issues.

**Pass 8: DX measurement, 5 → 6.** The plan's tests and manual checks measure
the implementer's endpoint. Residual: the first green run isn't timed; noted as
"re-measure before relying on it" above; no new telemetry (out of scope).

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
|---|---|---|---|---|---|
| DX-1 (C1, CAP4) | Rolled-back blocks read stale (`Review.swift:225-228`); Try Again can save a reviewed day | no refresh | refresh after rollback; retry test | approved | auto-decision, P1 |
| DX-2 (C2) | D6 clears minutes, D1 keeps them; minutes not tied to a tick | contradictory | minutes in the mark entry; stale-minutes test | approved | auto-decision, mechanical |
| DX-3 (C3) | `carryOutcome` untyped; A/B same-day hint wrong | unspecified | `CarryOutcome` enum, precedence, per-case writes, snapshot; A/B test | approved | auto-decision, P1+P5 |
| DX-4 (C4) | Morning case strands a task on tomorrow for touch users | stays tomorrow | move tomorrow's block to today | approved | auto-decision, P1; reverses DES-13 (taste) with new evidence; surfaced at the gate |
| DX-5 (C5) | `in:` means blocks and context | `in:` | `from:` for block arrays | approved | auto-decision, P5 |
| DX-6 (C6) | D8 functions need `markedDone` (`Review.swift:175`) | missing | explicit parameter | approved | auto-decision, mechanical |
| DX-7 (C7) | Two mark stores, inconsistent names | `notDoneMarks` | `markedNotDone`; doc comment explains the split | approved | auto-decision, P5 |
| DX-8 (C8) | Toggle by block state misfires on a done block with a not-done choice | block state | row section; test | approved | auto-decision, mechanical |
| DX-9 (C9) | Silent no-op | `Void` | `@discardableResult -> Bool` | approved | auto-decision, P5 |
| DX-10 (C10) | Manual checks lack commands | none | iOS build, `simctl` launch, Mac scheme, iPad model | approved | auto-decision, mechanical |
| DX-11 (C11) | Stale doc comments; incomplete rename sites | one site | all sites and comments listed | approved | auto-decision, mechanical |
| DX-12 (C12) | Design list under the CEO heading | as is | separate heading | declined | tool constraint: accepted blocks are appended back to back |

Decision Audit Trail rows for this phase: 32 DX POLISH mode (Mechanical,
override); 33 persona = implementing agent (Mechanical, P6); 34 TTHW target =
current trajectory (Taste, P6); 35 DX-1 (Mechanical, P1); 36 DX-2/6/8/9/10/11
(Mechanical); 37 DX-3 (Mechanical, P1+P5); 38 DX-4 pull forward (Taste, P1);
39 DX-5/7 naming (Mechanical, P5); 40 DX-12 declined (Mechanical).

```
+====================================================================+
|              DX PLAN REVIEW — SCORECARD                             |
+====================================================================+
| Dimension            | Score  | Prior  | Trend  |
|----------------------|--------|--------|--------|
| Getting Started      | 8/10   | 7/10   | ↑      |
| API/CLI/SDK          | 8/10   | 5/10   | ↑      |
| Error Messages       | 7/10   | 4/10   | ↑      |
| Documentation        | 8/10   | 7/10   | ↑      |
| Upgrade Path         | 8/10   | 8/10   | =      |
| Dev Environment      | 7/10   | 6/10   | ↑      |
| Community            | N/A    | N/A    | —      |
| DX Measurement       | 6/10   | 5/10   | ↑      |
+--------------------------------------------------------------------+
| TTHW                 | 2 cmds, build-bound (≤900 s cap, unmeasured)   |
| Competitive Rank     | not comparable (no equivalent peer clock)      |
| Magical Moment       | designed via the simulator + -clockOffsetDays  |
| Product Type         | internal model API + implementation plan       |
| Mode                 | POLISH                                         |
| Overall DX           | 6/10   | 4/10   | ↑ (lowest scored pass)  |
+====================================================================+
| DX PRINCIPLE COVERAGE                                               |
| Zero Friction      | covered (2 commands; manual commands added)    |
| Learn by Doing     | covered (tests first, red step named)          |
| Fight Uncertainty  | covered (CarryOutcome, rename sites, CAP4 fix) |
| Opinionated + Escape Hatches | covered (DX-4 removes a dead end)    |
| Code in Context    | covered (Store helpers, existing conventions)  |
| Magical Moments    | covered (row text equals the test's outcome)   |
| Agents Are Users   | covered (exact names, Bool results)            |
+====================================================================+
```

```
DX IMPLEMENTATION CHECKLIST
[x] First green run is two copy-paste commands (build-bound)
[x] The magical moment is reachable with the documented launch commands
[x] Every error path the plan touches meets the contract, or N/A with reason
[x] New API names follow from:/in:, Bool-for-no-op conventions
[x] Manual checks have copy-paste commands
[x] No schema change; no upgrade steps
[ ] Build time measured (deferred: out of scope)
[ ] os_log keeps the error domain and code (existing, noted)
```

NOT in scope (DX): build speed, telemetry, a richer os_log line, a separate
heading between accepted blocks (tool constraint). What already exists: the
`Store` test helpers, `doneBlock`, Swift Testing arguments, the pregate guard,
`-clockOffsetDays`, `removeFromPlan`'s Bool convention.

Implementation tasks (DX): folded into T1 (DX-1 refresh and retry test), T2
(DX-3/4 carry), T3 (DX-2/7/8/9/11), T7 (DX-3/5/6), T6 (DX-10 commands in the
plan's manual checks are already written).

#### Accepted obligations (DX)

<!-- autoplan-baseline-edits:dx {"sourceSha256":"e22ad4e4708d62e77fccd9e414c71d93b1e14af150293b0e1cdd3bb54f6d8836","replacements":[{"oldText":"  - **\"Today\" on a task already planned tomorrow** keeps tomorrow's block: the\n    carry doesn't pull it forward, since deleting a block someone planned, from\n    inside Review, is what D16 avoids. The hint shows it.\n","newText":"  - **\"Today\" on a task already planned tomorrow** moves tomorrow's block to\n    today, keeping its start and length (D7). Nothing is deleted and no pair\n    is made, and the user's latest choice wins. Without it a touch user could\n    never put the task on today: `Todo.plan` refuses it, iPhone and iPad have\n    no Remove, and blocks don't move between days on Plan.\n"},{"oldText":"    - Drops still run last.\n","newText":"    - Drops still run last.\n  - **A failed save refreshes the models before rethrowing.** After\n    `context.rollback()`, `finish` fetches the blocks and calls\n    `processPendingChanges()` (what the tests already do), so a done block\n    that `close` reopened reads done again at once. Otherwise Try Again could\n    see it as closed, skip it as locked, and save the day as reviewed while the\n    store still has it done: a correction lost for good, reported as success.\n    `ReviewSession.finishing`'s comment about stale reads goes.\n"},{"oldText":"  - `ReviewDraft` gets `notDoneMarks: [UUID: Basis]`, set only for a done,\n    unlocked block, as `.done(completedAt:)`.\n","newText":"  - `ReviewDraft` gets `markedNotDone: [UUID: (basis: Basis, minutes: Int)]`,\n    set only for a done, unlocked block: the basis is `.done(completedAt:)`, and\n    `minutes` is the time the row showed when it was marked.\n"},{"oldText":"  - **API.** `ReviewDraft.toggleNotDoneMark(for:)` reads `isMarkedNotDone(_:)`:\n    when a mark applies it's removed; otherwise a fresh mark replaces any stale\n    entry (one left by an untick and re-tick). It's a no-op on an open or\n    locked block. Both live on the draft, so a draft built without a session\n    (`DaySummaryTests`) can mark blocks. `ReviewSession.toggleMarkedDone(_:)` is\n    renamed `toggleMark(_:)`: on a done block it toggles the not-done mark, on\n    an open block Mark as Done. Either way it clears the choice and the\n    unconfirmed time, as now. Existing tests move to the new name.\n\n","newText":"  - **API.**\n    - `ReviewDraft.toggleNotDoneMark(for:minutes:) -> Bool` (`@discardableResult`,\n      as `removeFromPlan` reports) reads `isMarkedNotDone(_:)`: when a mark\n      applies it's removed and its minutes returned to the caller; otherwise a\n      fresh mark replaces any stale entry. It returns false and changes nothing\n      for an open or locked block.\n    - `ReviewSession.toggleMarkedDone(_:)` is renamed `toggleMark(_:)` and\n      decides by the row's section (`countsAsDone`), not the block's state:\n      - a row in Done that's an open block: Mark as Not Done ends Mark as Done,\n        clearing the choice and minutes, as now;\n      - a row in Done that's a done block: marks it not done, storing the row's\n        minutes in the mark and clearing the choice;\n      - a row in Not done that's an open block: Mark as Done, as now;\n      - a row in Not done that's a done block: removes the mark and moves its\n        minutes into `unconfirmedMinutes`; a done block with a not-done choice\n        and no mark (which `setChoice` allows) has the choice cleared, so it's\n        back in Done.\n    - Both mark stores are explained in `ReviewSession`'s doc comment: Mark as\n      Done is a watched set on the session (an open block has no tick time);\n      Mark as Not Done lives on the draft, tied to the tick.\n    - Existing tests move to the new names; the rename sites are listed in\n      step 3.\n\n"},{"oldText":"  - `movedTo` is the earliest such block's day when one exists, else the\n    target, where the new block goes.\n","newText":"  - What it writes follows `carryOutcome` (D8), computed from the up-front\n    snapshot before pass 1:\n    - `carry(to: target)`: no other open block from today on → insert a block\n      on the target; an open block after the target (the morning case) → move\n      that block's `day` to the target, keeping its start and length; an open\n      block on the target → nothing to add. `movedTo` is the target.\n    - `stays(on: day)`: an open block before the target (on today, when the\n      target is tomorrow) → no insert; `movedTo` is that day.\n    - `wontCarry`: another row's Done in this draft finishes the task → no\n      insert; `movedTo` is the target, so the caption reads \"Moved\" once D16 has\n      left nothing there (the same end state as today's insert-then-delete).\n  - Moving an open future block's day is the one exception to \"a block's day\n    never changes\": it has no history yet. `Block`'s doc comment says so.\n"},{"oldText":"  - One model function, `ReviewDraft.carryOutcome(for:in:target:today:)` in\n    `Models/Review.swift`, gives what a Tomorrow choice will do: carry to the\n    target, stay on the day the task is already planned (D7), or not carry\n    because another row's Done in this draft finishes the task (D16 after D4).\n    `carry` in `finish` and the row both use it, so what the row says is what\n    Finish does.\n","newText":"  - One model function, `ReviewDraft.carryOutcome(for:from:markedDone:target:today:)\n    -> CarryOutcome` in `Models/Review.swift`, with\n    `enum CarryOutcome: Equatable { case carry(to: Date), stays(on: Date), wontCarry }`.\n    Precedence: `wontCarry` over `stays` over `carry`. `wontCarry` means another\n    block of the task is open with an applying `.done` choice and\n    `stillDoneDay` is nil (this review finishes the task). `finish` computes it\n    for every Tomorrow row in the up-front snapshot, before any change, and the\n    row calls the same function, so what the row says is what Finish does.\n"},{"oldText":"  - `ReviewDraft.stillDoneDay(for:in:)` gives the day of another block of the\n    task that will still be done after Finish: this day's blocks by\n    `countsAsDone` (so a second marked block counts as not done), other days'\n    by their stored outcome. On a marked row it shows as \"Still done <day>\",\n    ahead of \"Also planned\".\n  - Both functions take the day's blocks and the draft, so hostless tests reach\n    them. The hint stays one line; these replace it only on the rows named.\n\n","newText":"  - `ReviewDraft.stillDoneDay(for:from:markedDone:) -> Date?` gives the day of\n    another block of the task that will still be done after Finish: this day's\n    blocks by `countsAsDone(_:markedDone:)` (so a second marked block counts as\n    not done), other days' by their stored outcome. On a marked row it shows\n    as \"Still done <day>\", ahead of \"Also planned\".\n  - Block arrays take `from:`, as `Block.review(on:from:)` and\n    `committed(on:from:)` do; `in:` stays for the `ModelContext`.\n  - Both functions are hostless-testable. The hint stays one line; these\n    replace it only on the rows named.\n\n"},{"oldText":"  ├─ existing = the task's other open blocks on today or later\n  │    ├─ some → movedTo = earliest existing day; no new block\n  │    └─ none → movedTo = target; insert Block(target, same start and length)\n","newText":"  ├─ outcome = carryOutcome(…) from the up-front snapshot\n  │    ├─ carry(to: target) → insert on target, or move a later block's day to target\n  │    ├─ stays(on: day)    → movedTo = day; no insert\n  │    └─ wontCarry         → movedTo = target; no insert\n"},{"oldText":"| `Models/Review.swift` | `finish` in two passes (D4) and the carry guard (D7); `carryOutcome` and `stillDoneDay` (D8); not-done marks in `ReviewDraft`, `ReviewSession.toggleMark` (D6) |\n","newText":"| `Models/Review.swift` | `finish` in two passes, the refresh after a failed save (D4) and the carry (D7); `CarryOutcome`, `carryOutcome` and `stillDoneDay` (D8); `markedNotDone` and `toggleMark` (D6); doc comments of `ReviewSession`, `markedDone`, `countsAsDone`, `finishing` and `Block.movedDay` |\n| `Models/Block.swift` | the type's doc comment: an open future block's day can move to an earlier day through the carry (D7) |\n"},{"oldText":"3. **D6.** Not-done marks in `ReviewDraft`, plus `toggleMark`, with tests, and\n   the one-line rename at its call site (`ReviewView.swift:200`), so this\n   commit builds under the pregate. Commit.\n","newText":"3. **D6.** `markedNotDone` in `ReviewDraft`, plus `toggleMark`, with tests.\n   The rename touches the definition and doc comment in `Review.swift`, the\n   call site at `ReviewView.swift:200`, and the four call sites in\n   `ReviewTests.swift`; change them all in this commit so it builds under the\n   pregate. Commit.\n"},{"oldText":"- **`ReviewTests`, D7:**\n","newText":"- **`ReviewTests`, D4 (continued):**\n  - The same-day collision, in both row orders: block B (ticked, marked not\n    done, Tomorrow) and block A (open on today, same task, Done) in the\n    evening review of today. `carryOutcome` is `wontCarry`; nothing is added\n    on tomorrow; A is done; the task is completed.\n  - A failed Finish with a done block marked not done and Backlog chosen, then\n    `finish` again on the same objects without an external refetch: the retry\n    applies the mark, and no `DayReview` is ever saved while the block is still\n    done in the store.\n- **`ReviewTests`, D7:**\n"},{"oldText":"  - The morning review (target today) of a past block whose task is planned\n    tomorrow: no block is added on today; `movedTo` is tomorrow.\n","newText":"  - The morning review (target today) of a past block whose task is planned\n    tomorrow: tomorrow's block moves to today with its start and length; no\n    block is left on tomorrow and none is added; `movedTo` is today.\n"},{"oldText":"  - A stale mark: mark, untick, re-tick, then mark again, and the block is\n    marked (one toggle, not two).\n","newText":"  - A stale mark: mark, untick, re-tick, then mark again, and the block is\n    marked (one toggle, not two).\n  - Stale minutes: mark a row showing 45m, untick and re-tick on Today; the\n    done row shows the block's actual or planned minutes, not 45m.\n  - Toggling by section: a done block with a not-done choice and no mark sits\n    in Not done; `toggleMark` clears the choice and the row is in Done.\n  - `toggleNotDoneMark` returns false for an open and for a locked block.\n"},{"oldText":"  - `carryOutcome`: the target when nothing is planned; \"stays\" with the day\n    when the task is planned today or later (matching D7's tests); \"won't\n    carry\" when another block of the task has a Done choice that finishes it;\n    a multi-day catch-up where the task's other open block is on a past day\n    gives the target (the guard ignores it).\n","newText":"  - `carryOutcome`: `carry(to:)` when nothing is planned, and when the only\n    open block is after the target (the morning case); `stays(on:)` when the\n    task is planned on today and the target is tomorrow; `wontCarry` when\n    another block of the task has an applying Done choice and no other block\n    stays done, and it wins over `stays`; a multi-day catch-up whose other open\n    block is on a past day gives `carry(to:)` (the guard ignores past days).\n"},{"oldText":"`-clockOffsetDays` (plan-today E5) to make a day \"yesterday\".\n","newText":"`-clockOffsetDays` (plan-today E5) to make a day \"yesterday\". It's DEBUG-only,\nand relaunching without it restores the real date.\n\n```bash\nxcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO\n```\n\n```bash\nxcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -clockOffsetDays 1\n```\n\nOn the Mac, add `-clockOffsetDays 1` to the scheme's launch arguments. The iPad\ncheck uses the iPad Pro 13\" simulator.\n"},{"oldText":"    unreviewed day, Tomorrow shows no \"Stays planned\" hint and does carry.\n","newText":"    unreviewed day, Tomorrow shows no \"Stays planned\" hint and does carry.\n  - In the morning, with the Plan tab on Today, review the older day of a task\n    already planned tomorrow and choose Today: tomorrow's block moves to today.\n"},{"oldText":"- **R1: The guard changes what Tomorrow does in one case (D3, D7).** The user\n  picks Tomorrow and the task stays on the day it's already planned. D8's\n  \"Stays planned <day>\" hint shows it before Finish and \"Moved to <day>\" after. If it\n  confuses in use, the alternative is to pull the existing block forward to\n  the target.\n","newText":"- **R1: The guard changes what Tomorrow does in one case (D3, D7).** The user\n  picks Tomorrow in the evening and the task stays on today, where it's already\n  planned. D8's \"Stays planned today\" hint shows it before Finish and \"Moved to\n  <day>\" after. The morning case (\"Today\" with tomorrow's block) moves that\n  block instead, so no choice leaves a touch user stuck.\n"}]} -->

<!-- autoplan-accepted:dx -->
- Source of truth: D4, D6, D7, D8, Files, Steps, Tests and Manual verification above. This list records
  what the DX review accepted by /autoplan auto-decision (DX-1 to DX-11).
- A failed save refreshes the rolled-back models before rethrowing, with a retry test on the same objects
  (DX-1, the CAP4 fix).
- Not-done marks store the row's minutes; unmarking moves them to unconfirmedMinutes; stale minutes and
  section-based toggling are tested (DX-2, DX-8); toggleNotDoneMark returns Bool (DX-9).
- CarryOutcome with its precedence and per-case writes, computed in the up-front snapshot, plus the
  same-day collision test in both orders (DX-3).
- The morning case moves tomorrow's block to today instead of staying (DX-4; reverses DES-13).
- Block arrays take from:, markedDone is passed explicitly, the draft store is markedNotDone (DX-5 to DX-7).
- Copy-paste manual commands and the full rename and doc-comment lists (DX-10, DX-11).
<!-- /autoplan-accepted:dx -->

### Phase 3: Eng review (FULL REVIEW)

Methodology: `plan-eng-review` read in full (lines 1–2109). Bound input
`autoplan-eng-WD8aRW`, sha256 `dda91cf2…`, the plan as amended through the
CEO, design and DX phases.

Voices: the native Claude subagent completed (its INPUT matched the snapshot
hash) with 14 findings, two High. The Codex outside voice is **unavailable**:
both attempts stopped on the usage quota ("try again at 1:57 AM"), so nothing
in this phase is outside-confirmed.

#### Step 0: Scope challenge

**A. What already solves each sub-problem.**

| Sub-problem | Existing code | Reuse or new |
| --- | --- | --- |
| Rows run in review order, one pass | `DayReview.finish`, `Review.swift:302` (loop at `:318`) | reuse; split into two passes (D4) |
| Unticking a done block at Finish | `close(_:as:)`, `Review.swift:391`; `Block.reopen` | reuse unchanged |
| Already planned on the target | `alreadyPlanned`, `Review.swift:332` | widen to "a later day than the reviewed one, and today or later" (D7) |
| Later blocks after a finishing tick | D16 cleanup, `Review.swift:363` | reuse; its "finishes the task" test moves to the snapshot (M2) |
| Mark as Done | `ReviewSession.toggleMarkedDone`, `Review.swift:214` | rename to `toggleMark`, extend by section (D6) |
| Row hints | `ReviewView.hint(for:)`, `ReviewView.swift:172` | extend with the D8 hints |
| Model refresh after rollback | the test pattern at `ReviewTests.swift:694` (fetch, `processPendingChanges`, fetch) | reuse in `finish` [Layer 1] |
| Failing store | `ReadOnlyStore`, `DerivedStateTests.swift:59` | reuse for the failed-save tests |
| Announcements | `BacklogView.announceSaveFailure` | reuse its high-priority pattern |

**Minimum change.** All five items stay. Item 5 (catch-up) is already
deferred with a trigger; item 2 is a doc comment and a pinning test; item 3 is
answered by the carry guard rather than new UI. Nothing else can be cut without
dropping an item.

**Complexity check.** Proposed changed files: `Models/Review.swift`,
`Models/Block.swift`, `Models/Plan.swift` (comment only), `Views/ReviewView.swift`,
`ReviewTests.swift`, `PlanTests.swift`, `DaySummaryTests.swift`, `docs/SPEC.md`,
`docs/TODOS.md`: 9 files [measured: the plan's Files table]. New types:
`CarryOutcome` and `NotDoneToggle`, two value enums, no new class or service.
The gate trips (8+ files).

**Search check.** No new architectural pattern, infrastructure or concurrency
approach. The rollback refresh copies the repo's own test sequence [Layer 1];
because it relies on observed SwiftData behaviour rather than documented
behaviour, R9 runs the suite once on the iOS simulator. No web search needed.

**TODOS cross-reference.** Three Plan todos are this plan's items 2, 3 and 4
and get ticked at implementation; the catch-up todo is reworded. The review
added six todos (see "TODOS.md updates" below). Nothing in `TODOS.md` blocks
the plan.

**Completeness and distribution.** Full tests for each new branch are in the
plan (see Section 3). No new artifact, target or install channel.

**Premise table.**

| # | Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- | --- |
| 1 | Order | `finish` handles rows in one pass in review order | `DailyPlanner/Models/Review.swift:318` | true |
| 2 | Carry check | `alreadyPlanned` looks only at the target day | `DailyPlanner/Models/Review.swift:332` | true |
| 3 | D16 | open blocks after today go when this review's tick finishes the task | `DailyPlanner/Models/Review.swift:363` | true |
| 4 | Rollback | a failed save rolls back and rethrows, with no refresh | `DailyPlanner/Models/Review.swift:383` | true |
| 5 | App input | the app passes only the reviewed day's blocks | `DailyPlanner/Views/PlanView.swift:79` | true |
| 6 | Rename sites | one view call and four test calls of `toggleMarkedDone` | `DailyPlanner/Views/ReviewView.swift:200`, `DailyPlannerTests/ReviewTests.swift:264` | true |
| 7 | Block creation | outside DEBUG samples only `Plan.swift` and `Review.swift` create blocks | `DailyPlanner/Models/Plan.swift:42` | true |
| 8 | Remove | Remove from Today/Tomorrow is a Mac context-menu item | `DailyPlanner/Views/BlockView.swift:223` | true |
| 9 | Clock | `-clockOffsetDays` shifts the clock in DEBUG | `DailyPlanner/DailyPlannerApp.swift:35` | true |
| 10 | Refresh pattern | tests already refresh after a failed finish | `DailyPlannerTests/ReviewTests.swift:694` | true |

unverified=0.

```
REALITY: premise-table pass 10 premises checked against code, unverified=0 DailyPlanner/Models/Review.swift:318
REALITY: already-done pass git log origin/main since 2026-11-10 on Review, Block, ReviewView and ReviewTests ends at a3af993, inside the base; no carry or Not Done commit 9d97e15
REALITY: surface-check pass the build command matches the pregate guard, and -clockOffsetDays is read by the app .gstack/pregate.json:14
REALITY: binding-decisions pass gstack-decision-search returned no branch decisions; the plan's settled answers (Q1-Q4 recommendations, the two-open-blocks test) are kept 1ccaf6a
REALITY: numbers pass row widths are [estimated] and labelled so; nine files and four test call sites were counted [measured: grep]; the pregate limit is read from config DailyPlannerTests/ReviewTests.swift:264
REALITY: deferred-asks pass issue #11's open items left out are the CloudKit and query-bound ones (out of scope by the task); the plan covers its first item DailyPlanner/Views/ReviewView.swift:200
REALITY: pr-count pass no ship policy, so one PR per wave; the plan is one PR (taste item at the gate) 1ccaf6a
REALITY: transaction-semantics finding finish's rollback left models stale; fixed by the refresh after rollback (ENG-4) and a test that asserts restored state DailyPlanner/Models/Review.swift:383
```

**Issue #11's open items not in this plan.** A synced confirmed time
overwritten by a draft's prefill; two devices each carrying a block; a block
delivered after Drop; duplicate block UUIDs (all CloudKit, out of scope by the
task); PlanView's unbounded block query (a separate performance todo).

**B. Complexity gate (auto-decided).** Structure question
`plan-eng-review-structure`, asked normally in interactive runs and decided by
the recommendation here.

- **Original arrangement (recommended):** 9 files, two new enums; the model
  logic in `Review.swift`, the row in `ReviewView.swift`.
- **Smaller arrangement:** fold `NotDoneToggle` into a `Bool` and
  `CarryOutcome` into two `Date?` helpers. That saves no files and loses the
  `moves`/`stays` distinction the hints and tests need, so it doesn't keep the
  approved contracts.
- Pending remedies not decided here: none.

Scope record: feature answers: none (no cuts proposed); structure: A, original
arrangement (ENG-0); accepted scope: D1–D8 as amended through the DX phase;
pending remedies: none.

**C. Findings** (native subagent; confidence is the reviewer's, checked
against code here).

1. **H1, High, confident.** The carry guard counted sibling blocks on the
   reviewed day: in tonight's review, a missed block sent to Tomorrow with a
   sibling on today sent to Backlog read "Stays planned today", and Finish then
   closed the sibling, leaving the task with no plan. Accepted (ENG-1).
2. **H2, High, confident.** Tests pass `finish` every block, the app passes the
   reviewed day's only (`PlanView.swift:79`), so cross-day logic reading `from:`
   would pass every test and fail in the app. Accepted (ENG-8).
3. **M1, Medium.** D7 said both "decided from the snapshot" and "live". Two
   Tomorrow rows of one task would both insert. Accepted (ENG-3).
4. **M2, Medium.** "This review finishes the task" was defined twice (D16's
   `todo.isOpen` at the tick, D8's `wontCarry`), and could disagree on odd data.
   Accepted (ENG-2).
5. **M3, Medium.** Steps were in the wrong order: D7 used D8's function, D8
   needed D6's marks. Accepted (ENG-7).
6. **M4, Medium.** The refresh after a failed save didn't cover tasks, could
   replace the save error, and its test refetched, so it couldn't prove
   anything. Accepted (ENG-4).
7. **M5, Medium, estimate.** A third control on the done row leaves an iPhone
   title almost no room. Accepted with a different remedy: Mark as Not Done
   goes at the end of the ± menu (ENG-5, taste).
8. **M6, Medium.** `toggleMark`'s contract had gaps: whether it clears the
   choice, where "the row's minutes" come from, what the toggle returns, and a
   D1/D6 contradiction on the round trip. Accepted (ENG-6).
9. **L1, Low.** The morning-case move wasn't shown before Finish. Accepted
   (ENG-9).
10. **L2, Low.** VoiceOver sequencing unspecified. Accepted (ENG-10).
11. **L3, Low.** `CarryOutcome` must be `nonisolated` under the main-actor
    default. Accepted (ENG-10).
12. **L4, Low, optional.** `Block.reopen` doesn't recompute
    `todo.completedAt`. Declined (ENG-13): R3 says nothing on screen reads it,
    and the change touches every reopen path.
13. **L5, Low.** The carry helper's signature lacked the outcome and the
    `carried` array. Accepted (ENG-11).
14. **L6, Low.** One PR mixes model and view work. Declined, taste (ENG-14).

Scope Challenge result: scope accepted as-is.

#### Dual voices (Step 0.5)

**Claude SUBAGENT (eng, independent review).** Completed. Verdict: findings.
It read the plan and `Review.swift`, `ReviewView.swift`, `PlanView.swift`,
`ReviewTests.swift` and `project.yml`, and reported the 14 findings above. Its
two High findings are both cases where the plan's tests would pass and the app
would misbehave (H1 on the reviewed day, H2 on the app's input).

**Codex SAYS (eng, architecture challenge).** Unavailable: the CLI stopped on
its usage quota both times. Missing coverage, not a pass.

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Architecture sound?               no*     N/A    N/A (*H1, H2 fixed)
  2. Test coverage sufficient?         no*     N/A    N/A (*M4, H2 tests added)
  3. Perf risks + budget/bench named?  yes     N/A    N/A
  4. Security threats covered?         yes     N/A    N/A
  5. Error paths handled?              no*     N/A    N/A (*M4 fixed)
  6. Deployment risk manageable?       yes     N/A    N/A
CONFIRMED = native + outside agree; primary cannot replace outside. DISAGREE → taste.
Missing/disabled voice = N/A, never CONFIRMED. Flag any single-voice critical finding.
```

No Critical finding. The two High findings are single-voice and are fixed in
the plan.

#### Section 1: Architecture

```
ReviewView (row, hints, ± menu, focus)              Views/
   │ toggleMark(_:)      shownMinutes(for:)
   ▼
ReviewSession (@Observable, per reviewed day)       Models/Review.swift
   │ markedDone: Set<UUID>   unconfirmedMinutes
   │ draft ──────────────────────────────┐
   ▼                                     ▼
ReviewDraft (value)                      carryOutcome(for:from:markedDone:target:today:)
   choices: [UUID: ReviewChoice]           → CarryOutcome { carry, moves, stays, wontCarry }  NEW
   markedNotDone: [UUID: (basis, min)] NEW  stillDoneDay(for:from:markedDone:) → Date?      NEW
   toggleNotDoneMark → NotDoneToggle   NEW
   │
   ▼  draft + the reviewed day's blocks (PlanView.swift:79)
DayReview.finish                                    Models/Review.swift
   ├─ snapshot: per row category; per task "finishes the task"   NEW
   ├─ pass 1: not-done rows (Tomorrow → carry helper, Backlog)   CHANGED
   │     carry(_:todo:outcome:target:today:carried:in:)          NEW
   │       reads live todo.blocks (other days)
   ├─ pass 2: Done rows (tick, actual time)                      CHANGED
   ├─ drops, then D16 cleanup (uses the snapshot value)          CHANGED
   └─ save │ fail → rollback → refetch blocks + todos → rethrow  CHANGED
   ▼
Block / Todo (SwiftData)   Block.day may move earlier (moves) ; Block.reopen
```

Coupling: the view gains no model logic; every rule it shows comes from
`ReviewDraft` functions that `finish` also uses, which is the point of D8.
`carryOutcome` reads other days through `todo.blocks`, the same relationship
`alreadyPlanned` and `hint(for:)` read today, so the function doesn't depend
on what the caller passes. Scaling: per review, rows × blocks per task, small.
Security: local-only store (`cloudKitDatabase: .none`), no new input, network
or permission surface. Findings: H1, H2, M1, L1, L5, all accepted (see C).

#### Section 2: Code quality

- **DRY:** one "finishes the task" value for D16 and `wontCarry` (M2,
  accepted); `shownMinutes(for:)` moves the row's minutes rule into the session
  so the view and `toggleMark` can't drift (M6, accepted).
- **Naming:** `toggleMarkedDone` → `toggleMark`, since it now handles both
  directions; `NotDoneToggle` names its three results.
- **Isolation:** `nonisolated enum CarryOutcome` (L3, accepted), matching
  `ReviewDraft` and `ReviewChoice`.
- **Complexity:** `finish` grows; the carry helper takes the Tomorrow case out
  of it (CEO-47) with a complete signature (L5, accepted).
- **Stale text fixed:** D3's rule, D7's "only Review.swift", the SPEC wording for
  the morning case and the Files row for `ReviewView`.

#### Section 3: Test review

Codepaths and branches this plan adds, and what covers each (all planned, none
exist yet):

```
NEW CODEPATH                                         TEST (ReviewTests unless noted)        STATUS
finish, two passes
  Done row first, then the carry row (same task)     order test, doneFirst: true/false      planned (red first)
  snapshot "finishes the task"                        wontCarry + D16 agreement fixtures     planned
  failed save → refresh blocks + todos               ReadOnlyStore, no refetch in test      planned (M4)
  morning move + failed save                          ReadOnlyStore                          planned (M4)
carry helper
  carry(to:) inserts / skips when target has one      existing two-rows test + H1 tests      planned
  moves(from:) keeps start/length, start-of-day       morning case test                      planned (L1)
  stays(on:) no insert, movedTo = day                 already planned later test             planned
  wontCarry no insert, movedTo = target               same-day collision, both orders        planned
  reviewed day ignored (H1)                           sibling Backlog; both siblings Tomorrow planned
  Drop wins over the move                             morning + Drop                         planned
markedNotDone / toggleNotDoneMark
  marked / unmarked(minutes:) / refused               toggle tests (open, locked)            planned
  stale entry replaced                                re-tick test                           planned
toggleMark (by section)
  4 branches + choice cleared each time               one test per branch; one-tap test      planned (M6)
carryOutcome / stillDoneDay
  precedence wontCarry > stays > moves > carry        table test                             planned
  day-only input equals all-block input (H2)          Block.review(on:) fixtures             planned
  marked-done sibling counts before confirm           wontCarry test                         planned
D2 Remove on a completed task                         PlanTests pinning test                 planned
DaySummary with marked rows                           DaySummaryTests                        planned
View: ± item, hints, caption, focus                   previews + manual checks               manual
```

Gaps found and decided: the failed-save test couldn't prove the refresh (M4,
test rewritten to assert restored state without refetching); app-shaped input
was untested (H2, day-only fixtures added); the morning move had no failure
test (M4, added); the one-tap round trip was untested (M6, added). The view
layer has no unit tests in this repo (hostless tests cover Models and Support
only), so the view is covered by previews and the manual checklist; deferred
as the repo's convention (P3). No LLM or prompt changes, so no evals.

Test plan artifact:
`~/.gstack/projects/LucaAlv-daily-planner/luca-claude-review-lifecycle-680036-eng-review-test-plan-20261114-010437.md`.

#### Section 4: Performance

`finish` runs once per Finish over the reviewed day's blocks (typically under
30 rows [estimated]) and, per row, the task's blocks through `todo.blocks`;
the refresh after rollback runs only on a failed save. `ReviewView` evaluates
`carryOutcome` and `stillDoneDay` per visible Tomorrow or marked row on each
render: rows × blocks per task, small and in memory, with no fetch inside the
loop. Not a hot path, so no budget or bench is needed. No issues found.

#### NOT in scope

- Recomputing `todo.completedAt` in `Block.reopen` (L4): nothing on screen
  reads it (R3), and it touches every reopen path.
- Splitting into a model PR and a view PR (L6): taste, kept as one PR.
- Codex's eng challenge: unavailable on quota; rerun `/plan-eng-review` with
  Codex later if wanted.
- Everything the CEO, design and DX phases deferred, now in `TODOS.md`.

#### What already exists

The two-pass `finish` reuses `close`, `Block.reopen`, D16's cleanup and the
DayReview upsert unchanged; the refresh reuses the repo's own test sequence;
the failed-save tests reuse `ReadOnlyStore`; announcements reuse
`BacklogView`'s pattern; `Todo.plan` and `isPlannable` already hold the
one-open-block rule for planning, which D7 now extends to Review's carry. New
code: two enums, two `ReviewDraft` functions, one carry helper, one
`ReviewSession` helper.

#### Failure modes registry

| Path | Realistic failure | Test | Handling | User sees | Critical gap |
| --- | --- | --- | --- | --- | --- |
| Two-pass finish | carry inserts before Done finishes the task | order test, both orders | snapshot | correct result | no |
| Carry, reviewed day | a sibling on the reviewed day counts as planned (H1) | two H1 tests | rule excludes the day | correct result | no |
| Carry, live write | two Tomorrow rows insert twice | existing test | live check | correct result | no |
| Morning move | Drop on another block runs after the move | morning + Drop | Drop pass after | Drop wins | no |
| Failed save | Try Again reads stale models and saves a lost correction | ReadOnlyStore test | refresh after rollback | save-failure alert, retry is honest | no |
| Refresh fetch fails | a failed fetch replaces the save error | covered by `try?` | `try?` | the save error | no |
| Hint vs Finish | the row's hint and the write disagree | agreement test | shared functions | consistent | no |
| Mark toggle | a mark on an open or locked block | refused test | `.refused` | nothing changes | no |
| iOS rollback | SwiftData behaves differently on iOS | one iOS simulator run (R9) | refresh | alert | no |

Critical gaps: 0.

#### Worktree parallelization

Sequential implementation, no parallelization opportunity: every step touches
`Models/Review.swift` or depends on one that does, and the view step needs the
model API.

#### Implementation Tasks

- [ ] **T13 (P1, human: ~2h / CC: ~15min)** — Review model — Exclude the reviewed day from the carry guard
  - Surfaced by: Scope challenge — H1
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: the two H1 tests pass
- [ ] **T14 (P1, human: ~2h / CC: ~15min)** — Review model — Read other days through `todo.blocks`; add day-only fixtures
  - Surfaced by: Scope challenge — H2
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: day-only and all-block fixtures agree
- [ ] **T15 (P1, human: ~3h / CC: ~20min)** — Review model — Refresh blocks and tasks after rollback; honest failed-save tests
  - Surfaced by: Section 3 — M4
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: ReadOnlyStore tests pass without refetching; suite passes once on the iOS simulator
- [ ] **T16 (P2, human: ~2h / CC: ~15min)** — Review model — One "finishes the task" value; snapshot category with a live write; `moves(from:)`
  - Surfaced by: Section 1 — M1, M2, L1, L5
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: collision, morning and agreement tests pass
- [ ] **T17 (P2, human: ~2h / CC: ~15min)** — Review session — `toggleMark` contract, `shownMinutes`, `NotDoneToggle`
  - Surfaced by: Section 2 — M6
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: the four branch tests and the one-tap test pass
- [ ] **T18 (P2, human: ~1h / CC: ~10min)** — Review row — Mark as Not Done at the end of the ± menu; VoiceOver sequencing
  - Surfaced by: Section 1 — M5, L2
  - Files: `DailyPlanner/Views/ReviewView.swift`
  - Verify: previews and the manual checks on iPhone, iPad and Mac

Effort assumes features at about 30× and tests at about 50× the CC time.

#### Completion Summary (eng)

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 8/8 applicable rows emitted (`PLAN_REALITY: phase=eng rows=8/8 missing=none unverified=0 verdict=complete`), 0 unverified premises
- Architecture Review: 5 issues found (H1, H2, M1, L1, L5)
- Code Quality Review: 3 issues found (M2, M6, L3)
- Test Review: diagram produced, 4 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 6 items written (auto-decided)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (two taste items go to the gate)
- Outside voice: codex, unavailable (usage quota)
- Parallelization: 1 lane, 0 parallel / 1 sequential
- Lake Score: 12/12 = answers picking the complete option / answers scored for completeness

#### Decision ledger (eng)

| Row | Decision | Before | Proposed | State | Basis |
| --- | --- | --- | --- | --- | --- |
| ENG-0 (gate) | Structure | — | original arrangement | approved | auto-decision, P5: the smaller one drops contracts |
| ENG-1 (H1) | Carry guard on the reviewed day | counts | excluded | approved | auto-decision, P1 |
| ENG-2 (M2) | "Finishes the task" | two definitions | one, in the snapshot | approved | auto-decision, P4 |
| ENG-3 (M1) | Snapshot vs live | contradictory | category from snapshot, write live | approved | auto-decision, P5 |
| ENG-4 (M4) | Refresh after rollback | blocks only | blocks and tasks, `try?`, honest test, iOS run | approved | auto-decision, P1 |
| ENG-5 (M5) | Mark as Not Done placement | ⋯ on every done row | end of the ± menu | approved (taste) | auto-decision, P5; surfaced at the gate |
| ENG-6 (M6) | `toggleMark` contract | gaps | specified | approved | auto-decision, P5 |
| ENG-7 (M3) | Step order | D7 before D8 | D4, D6, D8 model, D7, D1 view | approved | auto-decision, mechanical |
| ENG-8 (H2) | Cross-day lookups | `from:` | `todo.blocks` | approved | auto-decision, P1 |
| ENG-9 (L1) | Morning-case hint | none | `moves(from:)`, "Moves from tomorrow" | approved | auto-decision, P5 |
| ENG-10 (L2, L3) | VoiceOver sequencing; isolation | unspecified | next run loop, high priority, hints in label; `nonisolated` | approved | auto-decision, mechanical |
| ENG-11 (L5) | Carry helper signature | partial | outcome and `carried` inout | approved | auto-decision, mechanical |
| ENG-12 | Deferred todos | in the plan | written to `TODOS.md` | approved | autoplan rule |
| ENG-13 (L4) | Recompute `completedAt` on reopen | no | yes | declined | auto-decision, P3: nothing reads it (R3) |
| ENG-14 (L6) | PR split | one | two | declined (taste) | auto-decision, P6; surfaced at the gate |

Decision Audit Trail rows for this phase: 41 ENG-0 original arrangement
(Mechanical, P5); 42 ENG-1 reviewed day excluded (Mechanical, P1); 43 ENG-8
cross-day via `todo.blocks` (Mechanical, P1); 44 ENG-2/3 one definition, live
write (Mechanical, P4+P5); 45 ENG-4 refresh (Mechanical, P1); 46 ENG-5 ± menu
(Taste, P5); 47 ENG-6/7 contract and order (Mechanical, P5); 48 ENG-9/10/11
(Mechanical); 49 ENG-12 todos (Mechanical); 50 ENG-13 declined (Mechanical,
P3); 51 ENG-14 one PR (Taste, P6).

#### TODOS.md updates

Written on 2026-11-14 from every phase's deferrals: touch Remove (R5), a
finished day's correction, a leftover style on Plan, session versus task,
backlog Complete/Delete, effort on unfinished blocks.

#### Accepted obligations (eng)

<!-- autoplan-baseline-edits:eng {"sourceSha256":"203f09dd8339e72bcbac42ef6479cae83e1adc5b1ff14bb73feac880bf0107e9","replacements":[{"oldText":"  - It goes in a ⋯ menu after the time button and the adjust menu, as marked\n    rows already have.\n","newText":"  - It goes at the end of the done row's ± (adjust) menu, below a divider, so\n    every done row keeps its two controls. Rows marked done lose their ⋯ for\n    the same reason; not-done rows keep ⋯ with Mark as Done.\n"},{"oldText":"  - A round trip keeps the time: Mark as Not Done moves the row's minutes\n    (confirmed or not) into `unconfirmedMinutes`, so Mark as Done shows them\n    again, unconfirmed.\n","newText":"  - A round trip keeps the time: the mark stores the minutes the row showed\n    (D6), and Mark as Done shows them again, unconfirmed.\n"},{"oldText":"    - A \"Was done 14:20\" hint on marked rows: more text on the busiest row.\n","newText":"    - A \"Was done 14:20\" hint on marked rows: more text on the busiest row.\n    - A ⋯ on every done row: a third control that, on iPhone, would make\n      nearly every done row stack (eng M5).\n"},{"oldText":"    toggle, VoiceOver announces \"Moved to Not done\" or \"Moved to Done\" and\n    focus stays on the moved row (`AccessibilityFocusState` keyed by block id),\n    since the row changes section and would otherwise lose focus.\n","newText":"    toggle, VoiceOver announces \"Moved to Not done\" or \"Moved to Done\" at\n    high priority, as `BacklogView.announceSaveFailure` does, and focus stays\n    on the moved row (`AccessibilityFocusState` keyed by block id). Focus is\n    set on the next run loop, after the row has moved section, since the row\n    changes section and would otherwise lose focus.\n"},{"oldText":"  - **The rule.** An open block of the task already planned today or later\n    counts as the carry's target. The carried block closes as moved, with\n    `movedTo` set to the earliest such block's day, and no block is added, so\n    \"Moved to <day>\" points at the plan that's already there. Before Finish,\n    the row's hint says so (\"Stays planned <day>\", D8).\n","newText":"  - **The rule.** An open block of the task on a later day than the reviewed\n    one, and today or later, counts as already planned (D7). Blocks on the\n    reviewed day never count: Finish closes or ticks every one of them. When\n    the existing block is before the target (today, when the target is\n    tomorrow), the carried block closes as moved with `movedTo` that day and\n    nothing is added. Before Finish, the row's hint says so (\"Stays planned\n    <day>\", D8).\n"},{"oldText":"    - Drops still run last.\n","newText":"    - Drops still run last.\n  - **\"This review finishes the task\" is computed once,** per task, in the\n    up-front snapshot: some open block of the task counts as done in this\n    draft and no block will stay done after the not-done pass. Both D16's\n    cleanup and D8's `wontCarry` use that one value, so the hint and the\n    cleanup can't disagree on odd data (a cancelled task with open blocks, or\n    `completedAt` set with no done block).\n"},{"oldText":"  - **A failed save refreshes the models before rethrowing.** After\n    `context.rollback()`, `finish` fetches the blocks and calls\n    `processPendingChanges()` (what the tests already do), so a done block\n    that `close` reopened reads done again at once. Otherwise Try Again could\n    see it as closed, skip it as locked, and save the day as reviewed while the\n    store still has it done: a correction lost for good, reported as success.\n    `ReviewSession.finishing`'s comment about stale reads goes.\n","newText":"  - **A failed save refreshes the models before rethrowing.** After\n    `context.rollback()`, `finish` runs the same sequence\n    `failedFinishRestoresLaterBlocksDeletedByDone` uses: fetch blocks,\n    `processPendingChanges()`, fetch blocks, fetch todos, each with `try?` so\n    a failed fetch can't replace the save error. Blocks and tasks then read\n    their stored values at once (outcome, `completedAt`, `cancelledAt`, a moved\n    block's day). Otherwise Try Again could see a reopened done block as\n    closed, skip it as locked, and save the day as reviewed while the store\n    still has it done: a correction lost for good, reported as success.\n    `ReviewSession.finishing`'s comment about stale reads goes.\n"},{"oldText":"  - **API.**\n    - `ReviewDraft.toggleNotDoneMark(for:minutes:) -> Bool` (`@discardableResult`,\n      as `removeFromPlan` reports) reads `isMarkedNotDone(_:)`: when a mark\n      applies it's removed and its minutes returned to the caller; otherwise a\n      fresh mark replaces any stale entry. It returns false and changes nothing\n      for an open or locked block.\n    - `ReviewSession.toggleMarkedDone(_:)` is renamed `toggleMark(_:)` and\n      decides by the row's section (`countsAsDone`), not the block's state:\n      - a row in Done that's an open block: Mark as Not Done ends Mark as Done,\n        clearing the choice and minutes, as now;\n      - a row in Done that's a done block: marks it not done, storing the row's\n        minutes in the mark and clearing the choice;\n      - a row in Not done that's an open block: Mark as Done, as now;\n      - a row in Not done that's a done block: removes the mark and moves its\n        minutes into `unconfirmedMinutes`; a done block with a not-done choice\n        and no mark (which `setChoice` allows) has the choice cleared, so it's\n        back in Done.\n    - Both mark stores are explained in `ReviewSession`'s doc comment: Mark as\n      Done is a watched set on the session (an open block has no tick time);\n      Mark as Not Done lives on the draft, tied to the tick.\n    - Existing tests move to the new names; the rename sites are listed in\n      step 3.\n\n","newText":"  - **API.**\n    - `ReviewDraft.toggleNotDoneMark(for:minutes:) -> NotDoneToggle`\n      (`@discardableResult`), with `enum NotDoneToggle { case marked,\n      unmarked(minutes: Int), refused }`: it removes a mark that applies and\n      returns its minutes, or adds a fresh mark (replacing any stale entry), or\n      refuses an open or locked block and changes nothing.\n    - `ReviewSession.shownMinutes(for:)` holds the rule the row uses today\n      (unconfirmed minutes, else the stored actual time, else the planned\n      length, clamped), so the view and the session agree on \"the row's\n      minutes\".\n    - `ReviewSession.toggleMarkedDone(_:)` is renamed `toggleMark(_:)`. It always\n      clears the block's choice, and decides by the row's section\n      (`countsAsDone`), not the block's state:\n      - a row in Done that's an open block: ends Mark as Done and clears its\n        minutes, as now;\n      - a row in Done that's a done block: marks it not done with\n        `shownMinutes(for:)` and clears `unconfirmedMinutes[id]`;\n      - a row in Not done that's an open block: Mark as Done, as now;\n      - a row in Not done that's a done block: removes the mark and puts its\n        minutes in `unconfirmedMinutes`; a done block with a not-done choice\n        and no mark (which `setChoice` allows) just loses the choice, so it's\n        back in Done.\n    - Both mark stores are explained in `ReviewSession`'s doc comment: Mark as\n      Done is a watched set on the session (an open block has no tick time);\n      Mark as Not Done lives on the draft, tied to the tick.\n    - Existing tests move to the new names; the rename sites are listed in\n      step 2.\n\n"},{"oldText":"  - In the Tomorrow case, `alreadyPlanned` becomes: the task has another open\n    block (`!== block`) whose day is today or later, where today is the start\n    of `now`. The block itself is left out, because the evening review of\n    today carries today's own open block.\n","newText":"  - In the Tomorrow case, `alreadyPlanned` becomes: the task has another open\n    block (read through `todo.blocks`) on a day after the reviewed day and on\n    or after today, where today is the start of `now`. The whole reviewed day\n    is left out: Finish closes or ticks each of its blocks, so none of them is\n    still planned afterwards.\n"},{"oldText":"  - What it writes follows `carryOutcome` (D8), computed from the up-front\n    snapshot before pass 1:\n    - `carry(to: target)`: no other open block from today on → insert a block\n      on the target; an open block after the target (the morning case) → move\n      that block's `day` to the target, keeping its start and length; an open\n      block on the target → nothing to add. `movedTo` is the target.\n    - `stays(on: day)`: an open block before the target (on today, when the\n      target is tomorrow) → no insert; `movedTo` is that day.\n    - `wontCarry`: another row's Done in this draft finishes the task → no\n      insert; `movedTo` is the target, so the caption reads \"Moved\" once D16 has\n      left nothing there (the same end state as today's insert-then-delete).\n","newText":"  - The up-front snapshot gives each Tomorrow row its category from\n    `carryOutcome` (D8), which drives the hint. The write itself is decided\n    from the live `todo.blocks` when the row runs, so a second Tomorrow row of\n    the same task finds the block the first one created:\n    - `carry(to:)`: insert a block on the target with the reviewed block's\n      start and length, unless an open block is already on the target;\n      `movedTo` is the target.\n    - `moves(from:)`: the task's open block after the target (the morning\n      case) gets `day = target` and keeps its own start and length; `movedTo`\n      is the target. `target` is always a start of day.\n    - `stays(on:)`: no insert; `movedTo` is that day.\n    - `wontCarry`: no insert; `movedTo` is the target, so the caption reads\n      \"Moved\" once D16 has left nothing there (today's insert-then-delete end\n      state, without the churn).\n  - The helper is `carry(_:todo:outcome:target:today:carried:in:)`, with\n    `carried` as `inout [Block]` for D16.\n"},{"oldText":"  - Only `Models/Review.swift` changes. `Todo.plan` and `isPlannable`\n    already hold the rule for planning, so after this the rule holds for every\n    way the app creates a block.\n\n","newText":"  - `Models/Review.swift` changes, plus `Block`'s doc comment. `Todo.plan` and\n    `isPlannable` already hold the rule for planning, so after this the rule\n    holds for every way the app creates a block (outside previews, only\n    `Plan.swift` and `Review.swift` create blocks).\n\n"},{"oldText":"  - One model function, `ReviewDraft.carryOutcome(for:from:markedDone:target:today:)\n    -> CarryOutcome` in `Models/Review.swift`, with\n    `enum CarryOutcome: Equatable { case carry(to: Date), stays(on: Date), wontCarry }`.\n    Precedence: `wontCarry` over `stays` over `carry`. `wontCarry` means another\n    block of the task is open with an applying `.done` choice and\n    `stillDoneDay` is nil (this review finishes the task). `finish` computes it\n    for every Tomorrow row in the up-front snapshot, before any change, and the\n    row calls the same function, so what the row says is what Finish does.\n","newText":"  - One model function, `ReviewDraft.carryOutcome(for:from:markedDone:target:today:)\n    -> CarryOutcome` in `Models/Review.swift`, with\n    `nonisolated enum CarryOutcome: Equatable, Sendable { case carry(to: Date),\n    moves(from: Date), stays(on: Date), wontCarry }` (`nonisolated` because the\n    target's default isolation is the main actor and `ReviewDraft` isn't).\n    Precedence: `wontCarry`, then `stays`, then `moves`, then `carry`.\n    `wontCarry` is D4's \"this review finishes the task\": another block of the\n    task is open and counts as done in this draft (`countsAsDone(_:markedDone:)\n    && isOpen`, so a row marked done counts before its time is confirmed), and\n    `stillDoneDay` is nil. The row calls it with the session's `markedDone`;\n    `finish` passes `[]`, which is safe because `isComplete` guarantees every\n    block a choice by then (its doc comment says so).\n"},{"oldText":"  - When the carry segment is selected, the hint line reads \"Stays planned\n    <day>\" (D7) or \"Won't carry: done in this review\" (D4's precedence, now\n    visible). `<day>` is \"today\", \"tomorrow\", else the weekday, as the hint\n    format already does.\n","newText":"  - When the carry segment is selected, the hint line reads \"Stays planned\n    <day>\" (D7), \"Moves from tomorrow\" (the morning case) or \"Won't carry:\n    done in this review\" (D4's precedence, now visible). `<day>` is \"today\",\n    \"tomorrow\", else the weekday, as the hint format already does. Every hint\n    is part of the row's accessibility label.\n"},{"oldText":"  - `ReviewDraft.stillDoneDay(for:from:markedDone:) -> Date?` gives the day of\n    another block of the task that will still be done after Finish: this day's\n    blocks by `countsAsDone(_:markedDone:)` (so a second marked block counts as\n    not done), other days' by their stored outcome. On a marked row it shows\n    as \"Still done <day>\", ahead of \"Also planned\".\n  - Block arrays take `from:`, as `Block.review(on:from:)` and\n    `committed(on:from:)` do; `in:` stays for the `ModelContext`.\n","newText":"  - `ReviewDraft.stillDoneDay(for:from:markedDone:) -> Date?` gives the day of\n    another block of the task that will still be done after Finish: the\n    reviewed day's blocks by `countsAsDone(_:markedDone:)` (so a second marked\n    block counts as not done), other days' by their stored outcome. On a\n    marked row it shows as \"Still done <day>\", ahead of \"Also planned\".\n  - `from:` is the reviewed day's blocks, exactly what the app passes\n    (`Block.review(on:from:)`, `PlanView.swift:79`); other days come from\n    `todo.blocks`, as `alreadyPlanned` and `hint(for:)` do today. `in:` stays for\n    the `ModelContext`.\n"},{"oldText":"| Done (ticked, or marked done) | time button, ± menu, ⋯ | Mark as Not Done |","newText":"| Done (ticked, or marked done) | time button, ± menu | Mark as Not Done, last in the ± menu |"},{"oldText":"**Width.** The done row's inline layout (title, time range, time button, ±, ⋯)\nis tried first in a `ViewThatFits(in: .horizontal)`; when it doesn't fit, the\nrow uses the layout accessibility sizes already use (title first, time range\nand controls on the line below). The task's title wins over keeping the\ncontrols inline, at any text size, window width or device.\n\n","newText":"**Width.** Done rows keep their two controls (time button and ±), so their\nwidth doesn't change; the accessibility-size layout stays as it is. Estimate for a\nthird control: on an iPhone inset-grouped row (about 300 pt\nafter the glyph), a time range of 70–120 pt plus about 175 pt of controls\nleaves the title almost nothing [estimated], which is why Mark as Not Done\nlives in the ± menu.\n\n"},{"oldText":"| Done, unconfirmed | tinted time capsule, ±, ⋯ (Mark as Not Done) |","newText":"| Done, unconfirmed | tinted time capsule, ± (ends with Mark as Not Done) |"},{"oldText":"| Done, confirmed | filled capsule with a tick, ±, ⋯ |","newText":"| Done, confirmed | filled capsule with a tick, ± |"},{"oldText":"| 1 | Sees a row in Done that didn't happen | \"that's wrong\" | ⋯ on every done row |\n| 2 | ⋯ → Mark as Not Done | relief, it moved | animation, announcement, focus stays on the row |\n","newText":"| 1 | Sees a row in Done that didn't happen | \"that's wrong\" | the ± menu on every done row |\n| 2 | ± → Mark as Not Done | relief, it moved | animation, announcement, focus stays on the row |\n"},{"oldText":"  ├─ outcome = carryOutcome(…) from the up-front snapshot\n  │    ├─ carry(to: target) → insert on target, or move a later block's day to target\n  │    ├─ stays(on: day)    → movedTo = day; no insert\n  │    └─ wontCarry         → movedTo = target; no insert\n","newText":"  ├─ category = carryOutcome(…) from the up-front snapshot (drives the hint)\n  ├─ write, from live todo.blocks:\n  │    ├─ carry(to: target) → insert on target, unless one is already there\n  │    ├─ moves(from: day)  → that block's day = target, own start and length\n  │    ├─ stays(on: day)    → movedTo = day; no insert\n  │    └─ wontCarry         → movedTo = target; no insert\n"},{"oldText":"| `Views/ReviewView.swift` | the width-aware done row, the D8 hints, the \"Not done\" caption, focus and announcements, ⋯ on every done row, the VoiceOver action, `isMarkedDone` removed, the `toggleMark` call (D1, D6); a preview with a ticked block marked not done |\n","newText":"| `Views/ReviewView.swift` | Mark as Not Done at the end of the done row's ± menu, the D8 hints in the hint line and the accessibility label, the \"Not done\" caption, focus and announcements, the VoiceOver action, `isMarkedDone` removed, the `toggleMark` call (D1, D6); previews |\n"},{"oldText":"1. **D4.** Write the order tests first and watch the case where the Done row\n   comes first fail (`doneFirst: true`, the existing test's convention). Then\n   split `finish` into two passes. Commit.\n2. **D7.** Write the carry-guard tests first and watch them fail, then widen\n   the guard. Commit.\n3. **D6.** `markedNotDone` in `ReviewDraft`, plus `toggleMark`, with tests.\n   The rename touches the definition and doc comment in `Review.swift`, the\n   call site at `ReviewView.swift:200`, and the four call sites in\n   `ReviewTests.swift`; change them all in this commit so it builds under the\n   pregate. Commit.\n4. **D8 model, then D1.** `carryOutcome` and `stillDoneDay` with tests, then\n   `ReviewView`: the width-aware row, the menu, the hints, the caption, focus\n   and announcements, and previews: \"Yesterday, ticked by mistake\" (a done\n   block marked not done with Backlog chosen), a long title with 12-hour times,\n   and a day whose done rows are all marked. Commit.\n5. **D2.** The pinning test and the comment. It can ride along with step 2.\n6. **Docs** (see Docs). Tick issue #11's item once the PR is open.\n7. **Verify.** Run\n   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,\n   then the iOS simulator build, then the manual checks below.\n\n","newText":"1. **D4.** Write the order tests first and watch the case where the Done row\n   comes first fail (`doneFirst: true`, the existing test's convention). Then\n   split `finish` into two passes, add the snapshot's \"finishes the task\"\n   value and the refresh after a failed save. D2's pinning test and comment\n   ride along. Commit.\n2. **D6.** `markedNotDone` in `ReviewDraft`, `NotDoneToggle`, `shownMinutes`,\n   plus `toggleMark`, with tests. The rename touches the definition and doc\n   comment in `Review.swift`, the call site at `ReviewView.swift:200`, and the\n   four call sites in `ReviewTests.swift`; change them all in this commit so\n   it builds under the pregate. Commit.\n3. **D8 model.** `CarryOutcome`, `carryOutcome` and `stillDoneDay`, with tests\n   (they need D6's marks). Commit.\n4. **D7.** Write the carry tests first and watch them fail, then the guard and\n   the `carry` helper on top of D8. Commit.\n5. **D1 view.** `ReviewView`: the ± menu item, the hints, the caption, focus\n   and announcements, and previews: \"Yesterday, ticked by mistake\" (a done\n   block marked not done with Backlog chosen), a long title with 12-hour\n   times, and a day whose done rows are all marked. Commit.\n6. **Docs** (see Docs). Tick issue #11's item once the PR is open.\n7. **Verify.** Run\n   `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,\n   then the iOS simulator build, then the test suite once on the iOS\n   simulator (the rollback refresh relies on observed SwiftData behaviour),\n   then the manual checks below.\n\n"},{"oldText":"- **`ReviewTests`, D4 (continued):**\n  - The same-day collision, in both row orders: block B (ticked, marked not\n    done, Tomorrow) and block A (open on today, same task, Done) in the\n    evening review of today. `carryOutcome` is `wontCarry`; nothing is added\n    on tomorrow; A is done; the task is completed.\n  - A failed Finish with a done block marked not done and Backlog chosen, then\n    `finish` again on the same objects without an external refetch: the retry\n    applies the mark, and no `DayReview` is ever saved while the block is still\n    done in the store.\n","newText":"- **`ReviewTests`, D4 (failed save):** with `ReadOnlyStore` (every save fails),\n  a done block marked not done with Backlog chosen, one failed `finish`, and\n  no refetch in the test: the block reads `.done` with its `completedAt`\n  unchanged, `todo.completedAt` is restored, the mark and the Backlog choice\n  still apply, and `isComplete` is true.\n"},{"oldText":"    another of its blocks adds no second block.\n","newText":"    another of its blocks adds no second block.\n  - The reviewed day doesn't count (H1): a done block marked not done gets\n    Tomorrow while a sibling open block on the same day gets Backlog → a block\n    is carried to tomorrow (no `stays`); with the sibling also on Tomorrow,\n    one block lands on tomorrow and both read \"Moved to <tomorrow>\".\n  - The same-day collision, in both row orders: block B (ticked, marked not\n    done, Tomorrow) and block A (open on today, same task, Done) in the\n    evening review of today: `wontCarry`; nothing is added on tomorrow; A is\n    done; the task is completed.\n  - The morning case with a Drop on another block of the same task: the Drop\n    wins, as `dropWinsOverTomorrowForTheSameTodo` already pins.\n  - The morning case with a failed save (`ReadOnlyStore`): tomorrow's block is\n    back on tomorrow after the refresh.\n  - Agreement: for each D7 fixture, `finish`'s result matches the\n    `carryOutcome` computed before it.\n"},{"oldText":"  - `toggleNotDoneMark` returns false for an open and for a locked block.\n","newText":"  - `toggleNotDoneMark` returns `.refused` for an open and for a locked block.\n  - One tap: mark, choose Backlog, then `toggleMark`; the row is in Done,\n    unconfirmed, after that single call.\n"},{"oldText":"    other block is done.\n","newText":"    other block is done.\n  - Day-only input (H2): `carryOutcome`, `stillDoneDay` and `finish` give the\n    same results when passed `Block.review(on:)` output, as the app does, as\n    when passed every block.\n  - `wontCarry` with a sibling marked done but not yet confirmed.\n"},{"oldText":"yesterday. ⋯ →\n","newText":"yesterday. ± →\n"},{"oldText":"  - At accessibility sizes the three done controls wrap under the title.\n  - At the default size on iPhone, a done row with a long title and 12-hour\n    times still fits the time button, ± and ⋯ beside the title without\n    clipping them (every done row now carries all three); when it can't, the\n    row stacks (title first) instead of squeezing the title.\n  - The same row in a narrow Mac window, in iPad Split View, and at the\n    largest standard (non-accessibility) text size.\n","newText":"  - At accessibility sizes the two done controls wrap under the title, as now.\n  - The ± menu ends with Mark as Not Done below a divider, on iPhone, iPad and\n    the Mac.\n"},{"oldText":"    already planned tomorrow and choose Today: tomorrow's block moves to today.\n","newText":"    already planned tomorrow and choose Today: the hint reads \"Moves from\n    tomorrow\", and after Finish tomorrow's block is on today.\n"},{"oldText":"- **R8: Pairs made before this build stay.** A task already planned today and\n  tomorrow keeps both until Remove (Mac, VoiceOver) or that day's review closes\n  one. Rare, and the cost is one extra block on Plan.\n\n","newText":"- **R8: Pairs made before this build stay.** A task already planned today and\n  tomorrow keeps both until Remove (Mac, VoiceOver) or that day's review closes\n  one. Rare, and the cost is one extra block on Plan.\n- **R9: The rollback refresh relies on observed SwiftData behaviour.** The\n  pregate runs the tests on macOS only, so step 7 runs them once on the iOS\n  simulator too.\n\n"},{"oldText":"- **Not-done blocks:** add \"Tomorrow on a block whose task is already planned\n  today or later keeps that plan instead of adding a second block.\"\n\n","newText":"- **Not-done blocks:** add \"Tomorrow on a block whose task is already planned\n  on a later day keeps that plan instead of adding a second block; when the\n  carry targets today and the task is planned tomorrow, tomorrow's block\n  moves to today.\"\n\n"},{"oldText":"- Add \"Remove from Today/Tomorrow by touch on iPhone and iPad: today it's\n  only in the Mac context menu and VoiceOver (a long press lifts the block)\"\n  (R5).\n- Add \"Correct a block ticked by mistake on a day whose review is finished\n  (the day no longer shows in Review)\".\n- Add \"Show an open block of a completed task differently on Plan, so a\n  leftover reads as one (from Review's Tomorrow on a done task, or a review\n  Done that keeps today's block); its Remove item could then read \"Remove\n  (task stays done)\"\".\n- Add \"Decide whether ticking a block should finish the task, or only the\n  session. Lunatask and Akiflow separate the two; this plan's item 2, R6 and\n  R7's silent Backlog come from joining them\".\n- Add \"Complete and delete a task from the backlog and the task detail: today\n  only Review's Drop removes a task, so a typo or a duplicate has to be\n  planned, missed and dropped\".\n- Add \"Record effort on blocks that weren't finished: a block carried to\n  Tomorrow loses its actual time, so a task worked in several sessions leaves\n  most of its effort out of the accuracy figures\".\n\n","newText":"- The review added six todos to `TODOS.md` on 2026-11-14 (touch Remove, a\n  finished day's correction, a leftover style on Plan, session versus task,\n  backlog Complete/Delete, effort on unfinished blocks); the implementation\n  leaves them open.\n\n"},{"oldText":"  - **Every done row**, via ⋯ → Mark as Not Done.","newText":"  - **Every done row**, via the ± menu → Mark as Not Done."},{"oldText":"  - Within one Finish, a second Tomorrow row of the same task finds the block\n    the first row created, as now.\n  - The Tomorrow case moves into a private static\n    `carry(_:todo:target:today:in:)`, so `finish` reads as the list of passes\n    in the Design section.\n","newText":"  - The Tomorrow case moves into that helper, so `finish` reads as the list of\n    passes in the Design section.\n"},{"oldText":"let decided = Block.review(on: start, from: blocks).compactMap { block in\n    draft.choice(for: block).map { (block, $0) }   // every choice read before any change\n}\nfor (block, choice) in decided where choice isn't .done   // Tomorrow, Backlog; Drop collected\nfor (block, choice) in decided where choice is .done      // tick; finished if the task is open now\ndrops (unchanged), then the D16 cleanup (unchanged)\n","newText":"let decided = Block.review(on: start, from: blocks).compactMap { block in\n    draft.choice(for: block).map { (block, $0) }   // every choice read before any change\n}\nlet finishes = tasks this draft finishes (D4; shared with wontCarry)\nlet category = carryOutcome(…) per Tomorrow row (D8)\nfor (block, choice) in decided where choice isn't .done   // Tomorrow via carry(…), Backlog; Drop collected\nfor (block, choice) in decided where choice is .done      // tick, actual time\ndrops (unchanged), then the D16 cleanup for the tasks in `finishes`\nsave; on failure: rollback, refetch blocks and todos (try?), rethrow\n"},{"oldText":"| Row | Trailing | ⋯ menu |","newText":"| Row | Trailing | Mark item |"},{"oldText":"| Marked not done, Tomorrow selected | as above, hint \"Stays planned <day>\" or \"Won't carry: done in this review\" when D8 applies |","newText":"| Marked not done, Tomorrow selected | as above, hint \"Stays planned <day>\", \"Moves from tomorrow\" or \"Won't carry: done in this review\" when D8 applies |"},{"oldText":"  - A failed Finish with a block marked not done (modelled on\n    `failedFinishKeepsMarksForTheRetry`): after the rollback and refetch the\n    block is done with the same `completedAt`, so the mark and its Backlog\n    choice still apply for the retry.\n","newText":"  - A failed Finish with a block marked not done: the D4 failed-save test\n    above covers it, with no refetch in the test.\n"},{"oldText":"  - `carryOutcome`: `carry(to:)` when nothing is planned, and when the only\n    open block is after the target (the morning case); `stays(on:)` when the","newText":"  - `carryOutcome`: `carry(to:)` when nothing is planned; `moves(from:)` when\n    the only open block is after the target (the morning case); `stays(on:)` when the"}]} -->

<!-- autoplan-accepted:eng -->
- Source of truth: D1, D3, D4, D6, D7, D8, Design, Files, Steps, Tests, Manual verification, Risks and Docs
  above. This list records what the eng review accepted by /autoplan auto-decision (ENG-1 to ENG-12).
- The carry ignores every block on the reviewed day, with the two H1 tests (ENG-1).
- "This review finishes the task" is computed once in the snapshot and shared by D16 and wontCarry;
  wontCarry counts a marked-done sibling (ENG-2).
- The snapshot decides the carry's category; the write follows the live todo.blocks; moves(from:)
  keeps the moved block's own start and length on a start-of-day target (ENG-3, ENG-9).
- The rollback refresh covers blocks and tasks with try?, and its test asserts the restored state after
  one failed finish; the morning move has a failed-save test; the suite runs once on iOS (ENG-4).
- Mark as Not Done sits at the end of the done row's ± menu; rows keep two controls (ENG-5).
- toggleMark always clears the choice, uses ReviewSession.shownMinutes, clears unconfirmedMinutes when
  marking, and toggleNotDoneMark returns NotDoneToggle (ENG-6).
- Steps run D4, D6, D8 model, D7, D1 view; D2 rides with step 1 (ENG-7).
- Cross-day lookups go through todo.blocks; from: is the reviewed day only; day-only input tests (ENG-8).
- CarryOutcome is nonisolated; hints are in the accessibility label; VoiceOver focus moves on the next
  run loop with a high-priority announcement; the carry helper signature (ENG-10, ENG-11); the six
  deferred todos are written to TODOS.md (ENG-12).
- Replaces earlier accepted items: DX-9's Bool return becomes NotDoneToggle (ENG-6); DES-1's width-aware
  row and CEO-45's ⋯ give way to the ± menu item, so done rows keep two controls (ENG-5); the D8 test for
  the morning case expects moves(from:), not carry(to:) (ENG-9).
<!-- /autoplan-accepted:eng -->
