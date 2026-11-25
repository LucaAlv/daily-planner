# A goal that isn't finished continues as a new goal, and a task has one goal

A weekly or monthly goal that isn't reached in its period is closed as **continued**, and a new goal of the same title for the next period takes its open tasks. The old goal keeps its finished tasks. A task belongs to at most one goal, the most specific one, and a goal's progress counts its own tasks plus those of every goal under it.

This is the reasoning behind `Block`, one level up: a task's placements are separate blocks so that rescheduling doesn't overwrite what was planned, and a goal's periods are separate goals so that continuing doesn't erase what a week achieved. The app's point is to show progress, and "week 47 got one of three done, week 48 finished it" is that progress.

## Considered Options

- **Move the goal's period forward.** Rejected: one row per goal is simpler, but the first week's result is gone, and looking back at past weeks has nothing to show.
- **A long-lived goal with a record per period.** Rejected: it keeps the history, but every query for "this week's goals" goes through a join, and CloudKit can deliver the goal before its records. A new goal is one more row of a type that already exists; `continuesID` links the chain where history needs it.
- **A task in several goals** (its week's and its month's). Rejected: a many-to-many relationship, double counting to rule out in every sum, and "which goal is this for?" on every task. With one goal and a rollup, a weekly goal takes tasks from the month above it and the month's count still includes them.

## Consequences

- Closing a goal moves its open tasks and open sub-goals, whatever the outcome: a closed goal holds only finished tasks. Achieved and Back send them to the parent, Continue to the new goal, Drop to no goal. Dropping never cancels a task.
- The rule holds later too: a finished task that is opened again leaves its closed goal for the open goal that holds that goal's unfinished work now (`Goal.openWorkEnd`: the continuation, or the parent, followed until one is open), or for no goal.
- A continued goal can't be reopened: the goal that took over is the open one.
- A goal with a finished task or a sub-goal is dropped rather than deleted, as a planned task is cancelled rather than deleted.
- Two devices can each continue the same goal before they sync. The new goal's id is derived from the old one's (`Goal.continuationID`), so both make the same goal, and `SyncRepair` merges the copies: the one made first (`createdAt`) stays and takes every copy's tasks and sub-goals. A close on any copy wins over an open one, and continued over any other close, since the goal that took over holds the work. `createdAt` picks the copy rather than a `copyID` like `Block`'s, since it already differs per copy and a new field would need a schema version of its own; copies made within a second of each other are left alone, since sync may round the time.
- Sync can leave open work on a closed goal: one device closes it while another adds a task or a goal to it. `SyncRepair` moves it where closing would have sent it, followed to an open goal, and it waits, as a task opened again does, where a step may still be on its way, since work moved to the wrong goal can't be told from that goal's own and nothing would correct it: a continued goal without its continuation in the store, a sent-back goal without its parent, an outcome from a newer build. Decided from synced fields alone, so every device comes to the same answer. An achieved goal without a parent leaves no goal: one that hasn't arrived can't be told from none.
- So that waiting ends, a continued goal always has its continuation, in the store or on its way. Deleting a continuation drops the goal before it, or, from the middle of a chain, links the goals on either side. While the goal before it, or that goal's Continue, hasn't arrived, Delete drops the continuation instead, since once it was gone nothing could drop that goal when it came in. Rejected: a time limit (a close made offline weeks ago arrives already past it, and the devices would disagree), and dropping a continuation instead of deleting it (Delete would be gone for a goal continued by mistake).
- `continuesID` is a plain id, not a second relationship from `Goal` to `Goal` beside `parent`.
- A goal's own count restarts when it continues ("0 of 2" in the new week). The parent's count doesn't, since it includes both.
