# A goal that isn't finished continues as a new goal, and a task has one goal

A weekly or monthly goal that isn't reached in its period is closed as **continued**, and a new goal of the same title for the next period takes its open tasks. The old goal keeps its finished tasks. A task belongs to at most one goal, the most specific one, and a goal's progress counts its own tasks plus those of every goal under it.

This is the reasoning behind `Block`, one level up: a task's placements are separate blocks so that rescheduling doesn't overwrite what was planned, and a goal's periods are separate goals so that continuing doesn't erase what a week achieved. The app's point is to show progress, and "week 47 got one of three done, week 48 finished it" is that progress.

## Considered Options

- **Move the goal's period forward.** Rejected: one row per goal is simpler, but the first week's result is gone, and looking back at past weeks has nothing to show.
- **A long-lived goal with a record per period.** Rejected: it keeps the history, but every query for "this week's goals" goes through a join, and CloudKit can deliver the goal before its records. A new goal is one more row of a type that already exists; `continuesID` links the chain where history needs it.
- **A task in several goals** (its week's and its month's). Rejected: a many-to-many relationship, double counting to rule out in every sum, and "which goal is this for?" on every task. With one goal and a rollup, a weekly goal takes tasks from the month above it and the month's count still includes them.

## Consequences

- Closing a goal moves its open tasks and open sub-goals, whatever the outcome: a closed goal holds only finished tasks. Achieved and Back send them to the parent, Continue to the new goal, Drop to no goal. Dropping never cancels a task.
- The rule holds later too: a finished task that is opened again leaves its closed goal for the open goal that holds that goal's unfinished work now (`Goal.heir`: the continuation, or the parent, followed until one is open), or for no goal.
- A continued goal can't be reopened: the goal that took over is the open one.
- A goal with a finished task or a sub-goal is dropped rather than deleted, as a planned task is cancelled rather than deleted.
- `continuesID` is a plain id, not a second relationship from `Goal` to `Goal` beside `parent`.
- A goal's own count restarts when it continues ("0 of 2" in the new week). The parent's count doesn't, since it includes both.
