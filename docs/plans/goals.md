# Plan: Goals, and the weekly session

Base: `main` @ 10de78a. Requested 2026-11-21. Replaces the journal extension
(#68, closed as not planned the same day).

**Status (2026-11-21): PR 1 is implemented on `claude/goals-tab`.** Hostless tests pass on macOS (911, 46 of them new). Checked on
the iPhone 17 simulator: the Goals tab over a store made by `main` (its tasks
and blocks were kept), New Goal's sheet, a goal's detail, Continue Next Week,
the goal's name on backlog rows and the Goal menu in a task's detail. Not
checked by hand: the Mac app (it builds), VoiceOver, accessibility text
sizes, and a Release store from `main`, which R3 asks for before merging.

What PR 1 changed against this plan:

- **Goals are closed by hand** from a goal's ⋯ menu, with every outcome, not
  only projects. Without it weekly goals would pile up until PR 3.
- **Reopen Goal** undoes a close picked by mistake, except Continue.
- **No Add to Goal on iOS backlog rows.** iOS rows have no menu, since a long
  press is the reorder. The task's detail and the goal's Add from Backlog do
  it there; the Mac's context menu has it.
- **Add Task in a goal's detail is an inline field,** as the checklist's Add
  Item is, not the Backlog's quick entry.
- **The planning day is read from `UserDefaults`** and is Sunday until PR 3
  adds the setting.
- **`-sampleGoals`** (Debug) fills a store without goals, for the simulator.
- **After review:** a task opened from a goal has the Backlog's actions in
  its detail; a finished task opened again leaves a goal that closed
  meanwhile (`Todo.leaveClosedGoal`, `Goal.openWorkEnd`); period starts are
  time-zone-proof (`PeriodDay`). 919 tests.
- **Found on iPad:** on the iPad mini in portrait the floating tab bar
  doesn't fit five tabs, and Settings sits behind its scroll chevron (R2).

**Status (2026-11-22): PR 2 is implemented on `claude/goals-planning`.**
Hostless tests pass on macOS (929, 10 of them new). Checked on the iPhone 17
simulator: a goal's section in Plan's drawer and in the Timeline's bubble,
the goal's name on rows in Everything Else, and a block with its goal.

What PR 2 changed against this plan:

- **"2 left" counts the goal's open tasks,** those already on a day
  included: what is left to do, not what is left to plan. The rows under the
  heading are the unscheduled ones, so the two can differ.
- **A block names its goal after the time, on the same line,** not on a line
  of its own. Judged in the simulator: it doesn't crowd the block, and it
  shows from 45 minutes up instead of only on blocks tall enough for four
  lines.
- **The bubble keeps listing tasks marked for any day first,** without a
  heading, as before. Its goal sections are those of the shown day's week.
- **An open weekly goal of another week gets no section,** an overdue one
  included: its tasks are in Everything Else with the goal's name. Until
  PR 3 closes weeks, that is where last week's leftovers show.

**Status (2026-11-22): PR 3 is implemented on `claude/goals-weekly-session`.**
Hostless tests pass on macOS (955, 26 of them new). Checked on the iPhone 17
simulator at 20:00 on a Sunday: the intro's headline, Close the Week (chips,
the live result line, Skip), Goals for the Week (continued goals, a
suggestion started with one tap), Back to the closed week, the new goals in
Plan's drawer, no weekly pages after a relaunch, and the Weekly Goals
setting. Not checked by hand: New Goal and Add Task on the week's page (the
simulator takes no typing), Off and another planning day, the morning after,
iPad, the Mac (it builds), VoiceOver.

What PR 3 changed against this plan:

- **Off is its own stored flag** (`WeeklyPlanning`), beside the planning day,
  which Off keeps: the goal week still runs from it.
- **The evening cue also shows when only the week's goals wait,** not just
  while a day waits for review. Otherwise a planning day with nothing planned
  on it would pass without a prompt. Plan's badge still counts days only.
- **Continue always goes into the planned week,** also for a goal two weeks
  old, where `continuationStart(today:)` would pick the week ending today.
- **A chosen outcome can be changed, not cleared:** every goal needs one, so
  a second tap on a chip does nothing.
- **Close the Week saves once,** all goals together; a failed save closes
  none (`WeeklySession.close`, on `Goal.markClosed`).
- **A suggestion's weekly goal takes its parent's title** and no tasks. Add
  from Backlog lists the parent's tasks first.
- **A goal on the week's page opens its detail,** so it can be renamed,
  given notes or deleted there.
- **A new planning day restarts an open session,** as a new planned day does.
- **On a first use before the evening start** the pages are due for the week
  under way, and from the evening start again for the next one.

**Status (2026-11-22): PR 4 is implemented on `claude/goals-months`.**
Hostless tests pass on macOS (970, 15 of them new). Checked on the iPhone 17
simulator on Sunday 29 November at 20:00 (`-clockOffsetDays 7`): the
intro's "set the month's and week's goals", Close the Week with October's
goal under its own heading after the weeks, Skip continuing it into
December, Goals for the Month, Back from the week's page, and a relaunch
with the month planned and the week not. Not checked by hand: New Goal on
the month's page (no typing), starting a project suggestion, iPad, the Mac,
VoiceOver.

What PR 4 changed against this plan:

- **One page for both periods** (`PeriodGoalsPage`), and `WeeklySession`
  takes a horizon rather than growing a `MonthlySession`. New Goal opens
  with the month fixed, as it does with the week. (Reversed on 2026-11-29:
  see "Choosing the month" below.)
- **The month page shows whenever the week's month has no `PeriodPlan`,**
  not only at its first week, so a missed first week asks with the second.
- **Earlier months close whenever the weekly pages show,** after the weeks,
  oldest first. A week's month is by its fourth day, so planning the last
  week of October (26 Oct to 1 Nov) leaves October open; planning the week
  of 2 November closes it.
- **Continue sends a monthly goal into the planned week's month,** however
  many months it was left open, as weeks do.
- **The result line counts the closing months' goals beside the weeks',**
  one line for the page: a monthly goal's own tasks and its weeks' are
  different tasks, so nothing counts twice.
- **Found on the simulator:** goals saved before `PeriodDay` (PR 1's
  review) read a day early, so a goal for November reads as October's.
  Only stores made by builds from before that fix have them.
- **After review:** Close the Week settles every goal's outcome before
  closing any (`WeeklySession.close`). Closing a month's week moved its open
  tasks out of the month's progress, so an undecided month read as Achieved
  and Skip didn't continue it. 973 tests.

**Status (2026-11-29): choosing the month, on `claude/goal-month-choice-814c28`.**
The month page's New Goal no longer fixes the month. Both editors offer one
month choice, each from its own anchor:

1. **Three months: the anchor and the next two** (`GoalPeriod.monthsOffered`,
   `monthChoices(from:)`). The month page counts from its own month, the
   Goals tab and a goal's detail from the calendar month. Three is the
   fewest that reaches the month after next on every day (on Sunday 29
   November the month page is December's and the Goals tab's "Next Month"
   is December too, so January was out of reach until 1 December). The one
   miss is a late catch-up for a month already past (December's page on
   1 January), where the Goals tab still reaches March. More would outrun
   what a monthly goal is for: a near commitment the month page brings back;
   further off fits a project. No earlier months; weeks stay as they were.
2. **For is one menu over the editor's choices.** Bare month names on the
   month page; "This Month · …", "Next Month · …", then the name in the
   Goals tab. The anchor is chosen when the sheet opens and when the
   horizon changes.
3. **Goals set ahead show on the month page under Coming Up, last,** with
   their month first in the row's caption (now so everywhere a row shows
   its dates).
4. **Suggestions stay on the page's month.**
5. **No `PeriodPlan` for a later month:** its own page lists the goal when
   it comes.
6. **The month page names its month in its copy** ("No goals for December
   yet…").
7. **A later month says where the goal goes:** a footer while it's picked,
   and after Add a scroll to the row and "Added to January 2027".
8. **Part of offers only goals that fit the chosen period** in both editors
   (`Goal.parentCandidates(for:period:…)`, the rule suggestions already
   used); a goal's detail keeps its own goal offered.

Found on the simulator: the reveal after Add read Coming Up from the
sheet's `onDismiss` closure, which held the list from before the save, so
it never scrolled. `onDismiss` now only flags the reveal and `onChange`
runs it. At accessibility sizes a goal row kept "Ja…" of its month beside
the count, so the count now goes under the caption there.

**Status (2026-11-22): PR 5 is implemented on `claude/goals-looking-back`.**
Hostless tests pass on macOS (981, 8 of them new). Checked on the iPhone 17
simulator with `-sampleGoals`, which now brings a history: Earlier, a
week's page, Continues and Continued in, and a project's Weeks. Not checked
by hand: iPad, the Mac (it builds), VoiceOver, accessibility text
sizes.

What PR 5 changed against this plan:

- **Earlier lists periods, not goals.** A row per past week or month with
  its result line, opening a page with that period's goals. Inline goals
  would make the tab grow by a few rows every week; the result lines alone
  already read as the history.
- **A period is in Earlier once a goal of it is closed.** Its page and
  result line count its open goals too (as not achieved); while all its
  goals are open they wait under Still Open only.
- **A month comes before a week that ends with it,** so a month heads its
  last week when reading back.
- **Closed projects get a section of their own,** Closed Projects, the
  latest closed first. Before this PR they left the tab altogether.
- **The link goes both ways:** Continued in on the old goal, Continues on
  the new one, each with the other's dates.
- **A project's Weeks counts its weekly goals at any depth,** under its
  months too, and its Goals section drops its closed weeks, which Weeks
  lists. A closed goal with no goals under it shows no empty Goals heading.
- **`goalDestinations()`** gives the Goals tab and Plan one set of
  destinations (goal, task, period).

## Why

The app plans one day at a time. Nothing says what the days are for, so a
week can be fully scheduled and still not move anything that matters. Goals
add the level above the day: a week's goals are set once, tasks are attached
to them, and every evening's planning pulls from them first. The owner's aim
is to get more done in a structured way and to see the progress in the app.

Three parts, and each must exist for the feature to work:

- **Goals** hold tasks and show progress. They live in a new Goals tab.
- **The weekly session** sets them. It is the evening session on one chosen
  weekday, with extra pages.
- **Planning reads them.** The planning page's backlog lists each of the
  week's goals with its unscheduled tasks, right after "For Tomorrow".

## Decisions (2026-11-21, with the user)

- **D1 A goal is a time-boxed project.** One type covers weekly goals, monthly
  goals and projects, so there is no separate Projects feature. Areas and
  tags stay out of scope.
- **D2 Three horizons:** week, month, and project (open-ended, no period).
  Quarter and year can be added later without a model change.
- **D3 Goals nest.** A weekly goal can belong to a monthly goal or a project,
  and a monthly goal to a project.
- **D4 A goal that isn't finished makes a new goal for the next period,** which
  takes the open tasks. The old goal keeps its outcome and its done tasks, so
  past weeks stay intact. This is the reasoning behind `Block`, one level up.
- **D5 On iPhone, goals get a fifth tab:** Backlog · Goals · Timeline · Plan ·
  Settings. Grouping the Backlog by goal was rejected: the Backlog only holds
  unscheduled tasks, so a goal's section would empty as progress is made.
- **D6 The weekly session is part of the evening session,** not a second
  ritual. It uses the evening start, the reminder and the morning catch-up
  as they are.
- **D7 Progress is part of the first version:** done-of-total on every goal,
  rolled up through its sub-goals, a result line when a week closes, and past
  periods kept to look back on.
- **D8 One PR per piece,** in the order below, each tried in the simulator.

## Proposed defaults (mine, not yet confirmed)

Change any of these before the PR that builds it starts.

- **P1 A task has one goal,** the most specific one. A parent's progress
  counts its own tasks plus those of every goal under it.
- **P2 Progress counts tasks,** not estimated minutes. Cancelled tasks don't
  count either way.
- **P3 The wording is "Continue", not "Carry over".** `CONTEXT.md` retires
  "carried over" for tasks, and the code still uses `carry…` for Review's
  Tomorrow choice. A goal's outcomes are **Achieved**, **Continue**, **Back
  to [parent]** and **Drop**.
- **P4 A closed goal holds only finished tasks.** Whatever the outcome, its
  open tasks move: to the new goal (Continue), to the parent (Back to
  [parent], and Achieved when there is one), or to no goal (Drop, and
  Achieved without a parent). Drop never cancels a task.
- **P5 The planning day defaults to Sunday,** set in Settings, with Off. The
  **goal week** starts the day after it (Monday to Sunday by default).
- **P6 A week belongs to the month that holds most of its days** (its fourth
  day). The weekly session that plans a month's first such week also sets
  that month's goals.
- **P7 Session order on the planning day:** Intro → Review → Close the week →
  Goals for the month (when due) → Goals for the week → Plan tomorrow → Your
  plan. Review comes first so forgotten ticks count before goals close;
  goals come before planning so the new goals are in the drawer.
- **P8 Every weekly page can be skipped,** and a skip counts as done for that
  week, so the pages don't return the next evening.
- **P9 Delete removes a goal with no finished tasks and no sub-goals.** Any
  other goal is dropped instead, as `Todo.delete` does for a planned task.

## Data model

Additive, and within the CloudKit rules in `docs/SPEC.md`.

```
Goal
  id: UUID
  title: String = ""
  notes: String = ""
  horizonRaw: String = "week"       // week | month | project
  periodStart: Date?                // first day of its week or month; nil for a project
  sortIndex: Double = 0
  createdAt: Date
  outcomeRaw: String?               // nil (open) | achieved | continued | returned | dropped
  closedAt: Date?
  continuesID: UUID?                // the goal this one continues (D4)
  parent: Goal?                     // nullify
  children: [Goal]?                 // inverse of parent
  todos: [Todo]?                    // nullify

Todo
  goal: Goal?                       // new, optional

PeriodPlan                          // "this week (or month) had its session"
  horizonRaw: String = "week"
  periodStart: Date
  plannedAt: Date
```

- `continuesID` is a plain id, not a relationship. A second self-reference
  beside `parent` is the kind of thing SwiftData gets wrong; history only
  needs to read it.
- `PeriodPlan` mirrors `DayReview`: a row per planned week or month, in the
  store so it syncs later. A setting in `UserDefaults` would not.
- `periodStart` is a date, not an instant (`PeriodDay`: noon UTC on the day,
  read back as that date's start in the current time zone), and a goal's
  period is the week or month that holds it, never an equal date. So a time
  zone, locale or planning-day change can't orphan a goal. (Review of PR 1:
  a noon-of-local-midnight anchor still failed 14 hours west.)

## PR 1: goals, the Goals tab, and attaching tasks

After this PR goals can be made and used by hand. No session yet.

**Model and logic** (`Models/Goal.swift`, `Support/GoalPeriod.swift`)

- `Goal`, `PeriodPlan` and `Todo.goal`. One shared list of model types
  replaces the `Schema([...])` and `ModelContainer(for: ...)` lists repeated
  in the app, previews and tests.
- `GoalPeriod`: the goal week and month for a day, given the planning day;
  the previous and next period; P6's month-of-week rule. Pure.
- `Goal.progress`: done and total over the goal and everything under it
  (P1, P2). Pure, over fetched goals and tasks.
- `Goal.close(_:)` for each outcome (P4), `Goal.delete` (P9), and
  `Todo.setGoal`.

**Goals tab** (`Views/GoalsView.swift`, `GoalDetailView.swift`,
`GoalEditor.swift`)

- `RootView.Section.goals`, between Backlog and Timeline, symbol `target`. On
  iPad and the Mac it is a sidebar item from the same declaration.
  `-openTab goals` for Debug.
- The list: **This Week**, **This Month**, **Projects**. A row has the title,
  its parent's name as a caption, "1 of 3" and a thin progress bar in
  `CapacityBar`'s language. Empty: `ContentUnavailableView` with New Goal.
- **New Goal** (toolbar `plus`): title, horizon, parent. The parent menu
  offers open goals of a longer horizon.
- **Goal detail:** title, notes, parent, progress. Sub-goals for a month or
  project. Tasks under **Open** (each with where it stands: "Tue 14:00",
  "Anytime Tue", "Backlog") and **Done**. Quick entry at the bottom captures
  a task straight into the goal. **Add from Backlog** opens a multi-select
  list. A ⋯ menu closes a project by hand (Achieved, Drop) and deletes.

**Attaching a task elsewhere**

- `TodoDetailView`: a **Goal** row with a menu of open goals, grouped by
  horizon, and None.
- Backlog rows: **Add to Goal** in the Mac's context menu. The row's
  secondary line shows the goal's name.
- Quick entry and hold-to-create stay goal-free, so capture stays instant.

**Tests:** period math across DST, a locale's first weekday and a planning
day other than Sunday; progress rollup three levels deep; every outcome's
effect on open tasks; delete versus drop.

**Check by hand:** a copy of the Mac's Release store from `main` opens and
keeps its data (the first migration that adds a model). Five tabs on the
smallest iPhone and at AX sizes; iPad's floating bar in Split View.

**Docs:** `SPEC.md` (concepts, a Goals screen, device layout, data model,
"Projects" leaves Out of scope), `CONTEXT.md` (Goal, Horizon, Project, Goal
week, Planning day, Continue), `DESIGN.md` (goal row, progress bar),
`TODOS.md`, an ADR for D4 with P1.

## PR 2: goals in planning

- `Todo.planningSections` grows a middle part: after the marked tasks, one
  section per open goal of the planned day's week that has backlog tasks, in
  the goals' order, then Everything Else. A header reads "Build the drone ·
  2 left".
- `PlanBacklogList` draws them, so Plan's drawer, the iPad and Mac pane and
  the Timeline's bubble all get them from one change.
- Tasks of a monthly goal or project that no weekly goal has taken stay in
  Everything Else, with the goal's name on the row.
- **Timeline blocks** show the goal's name under the title when the block is
  tall enough for the full layout. To judge in the simulator: if it crowds
  the block, it stays in the task's detail only.

**Tests:** section order and membership; a task marked for tomorrow that
also has a goal appears once, under For Tomorrow; a goal whose tasks are all
scheduled has no section.

## PR 3: the weekly session

**When it's due.** The weekly pages show when the planned day's goal week
has no `PeriodPlan`. On the planning day's evening that is the week starting
tomorrow. After a missed one it is still true the next morning and every
session after, until the pages are finished or skipped (P8).

**Settings:** a **Weekly Goals** section with the planning day (a weekday
picker, P5) and Off. Per device (since synced, both of them:
`SettingsSync`), applied when Settings closes, together with the evening
start (`PlanActivation`).

**Pages.** `PlanView.Page` gains `closeGoals` and `weekGoals`. A pure
`SessionPages` decides which pages a session has and their order (P7), and
Back and Next walk that list. It replaces the hand-written `back(step:)`
switch.

1. **Close the week** (`closeGoals`): every open weekly goal from a week
   before the planned one, oldest week first. It opens with the result line
   ("2 of 3 goals achieved · 11 tasks done"). Each goal gets Achieved,
   Continue or Back to [parent], with Drop in the ⋯ menu. A goal whose tasks
   are all done starts on Achieved. Next waits for every goal; Skip continues
   the rest. Left out when nothing is open.
2. **Goals for the week** (`weekGoals`): the continued goals, already made,
   then New Goal. Under **Suggestions**, each open monthly goal and project
   with open tasks and no goal this week: one tap starts a weekly goal under
   it. A goal's card takes tasks through Add from Backlog (its parent's
   tasks first) and an inline new task. Next is always available and writes
   the week's `PeriodPlan`.

**Wording.** `EveningWords` gets the planning-day headline: "Let's review
today, set the week's goals and plan tomorrow." The Timeline's evening cue
says the same in short.

**Tests:** when the pages are due (planning-day evening, the morning after,
mid-week first use, Off); `SessionPages` for every combination; applying
outcomes, including two missed weeks; a skip writes the `PeriodPlan`.

**Docs:** `SPEC.md` § 3, `CONTEXT.md` (Weekly session, with "Standard day"
checked against it), `DESIGN.md` (the two pages), `CHANGELOG.md`.

## PR 4: months

- `Page.monthGoals`, between the two weekly pages, when the planned week's
  month has no `PeriodPlan` (P6).
- Close the week also lists the open monthly goals of earlier months, under
  their own heading: Achieved, Continue (into the new month), Back to
  [project], Drop.
- The month page works as the week page does, with projects as suggestions.

**Tests:** which week sets a month's goals, at each kind of month boundary;
a monthly goal continued with weekly goals still open under it.

## PR 5: looking back

- **Earlier** at the foot of the Goals tab: closed goals by period, newest
  first, each week with its result line. A continued goal links to the one
  that followed it.
- A project's detail lists the weeks that worked on it.

## Risks

- **R1 Session length.** The planning day has six pages, seven at a month
  boundary. Each weekly page is skippable (P8); if it still drags, the
  fallback is a separate weekly session started from Plan's intro.
- **R2 Five tabs** fill the iPhone's tab bar. A sixth destination would mean
  moving Settings behind a toolbar button.
- **R3 The first model migration.** `preferredDay` only added an attribute.
  PR 1's hand check covers it, and it must pass before PR 1 merges.
- **R4 Goals that are never closed.** With the weekly session off, weekly
  goals stay open for good. PR 1's list should then show an overdue goal
  under its own week, not under This Week.

## Open questions for later

- Quarter and year horizons.
- Progress weighted by estimates, if task counts mislead in practice.
- Dragging a task onto a goal on iPad and the Mac.
- A goal chip in quick entry, if attaching afterwards proves slow.
- A notification of its own for the planning day.
