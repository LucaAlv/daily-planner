# Daily Planner: Spec (v1)

A personal day planner for Mac, iPad and iPhone. It combines the fast capture
of Things 3 with the time-based day view of Apple Calendar, and it is built
around one habit: **review today and plan tomorrow, every evening.**

## Principles

- **Capture must be instant.** Adding a task never requires a date, time or
  duration.
- **Blocks stay put.** A scheduled block never moves on its own. If a task runs
  over, the blocks after it stay where they are. Overlaps are intentional and
  give the day slack: finish early and start the next block, or take longer
  without replanning everything.
- **Learn from every day.** The app keeps a record of what was planned versus
  what actually happened, so estimates get better over time.
- **Stay lean.** Add features only when they are missed in daily use.

## Core concepts

| Concept | Meaning |
| --- | --- |
| **Task** | Something to do. It has a title, optional notes, an optional checklist and an optional duration estimate. |
| **Checklist template** | A named list of checklist items (a packing list for the trip home, say) that can be added to any task's checklist in one go. Adding copies the items. |
| **Backlog** | All open tasks with no upcoming block. This is the brain dump. |
| **Block** | One placement of a task on a specific day: a start time and a planned duration, or "anytime" (no time). A task can have several blocks over its life (for example: planned Tuesday, missed, planned again Wednesday). |
| **Goal** | An outcome to reach, holding the tasks that get it there. It has a horizon: a week, a month, or a project with no end date. Goals nest: a weekly goal can be part of a monthly goal or a project, a monthly goal part of a project. A task belongs to at most one goal. |
| **Review** | The evening walkthrough of a finished day. Each block gets an outcome; a done block's planned time counts as its actual time. |

## Screens

### 1. Backlog (capture)
- A quick-entry field that is always visible. Type a title, press return, and
  the task is saved.
- Optional duration buttons when adding a task: **15m · 30m · 1h · 2h · custom**.
- Tasks open into a detail view with notes and a **checklist** (checkable items
  that can be reordered). The checklist's **Templates** menu adds a
  template's items to it (unticked, after the items already there, skipping
  any it already has) or saves it as a template; a name already taken, in any
  case, replaces that template's items. Its **Goal** row attaches the task to an open goal;
  a row in the backlog shows its goal's name under the title. On the Mac a
  row's context menu has Add to Goal too.
- Manual drag-to-reorder. Tasks without an estimate show a subtle marker.
- **Complete** or **delete** a task from the backlog (swipe, a full swipe to
  delete at once, the Mac's context menu) or its detail view. Complete closes it without a block. Delete removes
  a task that was never planned; one with blocks is cancelled instead, as
  Review's Drop does, so past days keep their history.
- **Recently Completed** lists the tasks completed in the last 14 days, from
  a button that shows only when there are some. **Reopen** puts a task
  back: a block ticked by mistake opens again, and its day returns to
  Review for an outcome.
- **Add Task** from Shortcuts or Siri ("Add a task in Daily Planner"; Siri
  asks for the title, and again for a blank one) adds a task to the end of the
  backlog, with an optional estimate and notes, without opening the app. It
  waits first for the store's first iCloud import after launch, 10 seconds at
  most, and on iPhone and iPad needs the device unlocked, since it can name a
  goal. **Get Backlog** in Shortcuts returns the backlog as planning lists it,
  marked tasks first, with an optional limit; Siri says how many tasks there
  are and names up to five. On iPhone and iPad it needs the device unlocked.
- **Get Day Plan** in Shortcuts and Siri ("What's on my plan in Daily
  Planner") returns a day's blocks, the Timeline's today by default (at 00:30
  still the evening's day, whose working hours are over), and says them with
  the free time left, as Plan's capacity bar counts it. Calendar events count
  only when calendar access is already allowed; otherwise it says they
  weren't counted. It never asks for access.
- **Plan Task** in Shortcuts and Siri ("Plan *task* in Daily Planner")
  plans a backlog task on a day (the standard day
  by default), at a time or anytime, for a given length or its estimate. With
  neither, it asks how long, and never makes up an estimate. It refuses a
  past day (except, between midnight and the day start, for a time still
  ahead tonight, which goes on the evening's day), a time outside the day's
  24 hours or already past today, a block running past the day's end, a task
  that's done or cancelled, and one already planned (naming the day), which
  after midnight includes one whose block tonight hasn't ended. Like Add
  Task, it waits first for the store's first iCloud import after launch, 10
  seconds at most, and decides the standard day after that wait, since the
  evening start syncs too.
  Both need the device unlocked on iPhone and iPad.
- **Complete Task** in Shortcuts and Siri ("Complete *task* in Daily
  Planner", or "Tick off *task*…") ticks a task off as the app does: one
  planned on the Timeline's today (at 00:30 still the evening's day) has its
  block marked done, and a backlog task is completed. One planned on a later
  day is refused, naming the day, since later days have no checkbox; so is
  one already done or cancelled. It asks for no confirmation: a tick is undone
  in the app. It waits for the first iCloud import as Add Task does, and needs
  the device unlocked on iPhone and iPad. Siri knows the names of the open
  tasks, today's planned ones first, then the backlog, then later days', and
  learns new ones after each save and each change iCloud brings in.

### 2. Timeline
- One day at a time, today by default, like Calendar's day view. **Swipe**
  left for the next day and right for the day before, or tap the small ‹ ›
  beside the title (⌘← and ⌘→ on the Mac). The title reads Today, Tomorrow,
  Yesterday or the weekday, with the date under it; a **Today** button
  appears on any other day and jumps back. A lifted block never turns the page.
- A vertical timeline of the day's 24 hours from the **day start** set in
  Settings (default 06:00 to 06:00 the next morning), so a late night stays
  on the evening's day: a block at 00:30 is planned, ticked and reviewed
  with the day before. Midnight gets a firmer line with the next weekday.
- Today on the Timeline is the day whose hours hold now: from midnight to the
  day start it's still the day before, with the now-line in its late hours.
  Plan, Review and the reminders turn at midnight as before.
- A **red now-line** on today that moves with the current time. The view
  scrolls to it when opened; another day scrolls to its first block.
- **Pull past either end** of the day and let go to flow into the day before
  or after (the dynamic timeline flow): a hint says "Pull for Tomorrow", then
  "Release for Tomorrow", and the new day slides in from that end, at its top
  (or, going back, its bottom).
- Today and past days have checkboxes, so a forgotten tick can still be
  made; later days have none. Blocks move and resize on every day.
- **Hold on empty space** (today or later) to make a task right there, as in
  Calendar: a dashed New Task appears on the grid line under the finger.
  Letting go in place asks for a title and a length
  (15m · 30m · 1h · 2h · custom, 30m to start); Add saves the task with its
  block, never through the backlog. Dragging on after the hold (10 pt or
  more) sizes the task instead: the held quarter hour anchors it and the
  finger stretches it up or down, and letting go asks only for the title.
  On the Mac, double-click empty space for the first, or drag on it for the
  second. On today, a new task that has already started gets a Done toggle,
  on by default when it ends by the coming quarter hour: on, it saves as a
  done block with its range as the actual time, so it isn't missed and needs
  no review. Plan's planning page has no Done toggle. VoiceOver has a New Task action,
  which places it after the day's last block. On the Timeline's today, while
  some of the day lies before now, a **Log Work Done** action (VoiceOver,
  Switch Control, Full Keyboard Access) opens the sheet on the 30 minutes
  ending at the coming quarter hour, with Time and Length steppers in place of
  the chips and no Done toggle; Log saves it as a done block, as the toggle
  does. Time moves the range 15 minutes at a time (an hour with its actions)
  and says when it overlaps a block or busy event; Length moves its end;
  neither goes past the coming quarter hour. What a new task did is announced
  once its sheet has closed.
- **Backlog bubble:** a tray button at the top right grows a glass bubble out
  of itself, about a third of the screen tall, over the all-day row and the
  Anytime strip. Drag a task out of it and the bubble gets out of the way: an
  empty Anytime strip appears to drop on, and the grid takes it at a time, as
  on Plan (with the estimate prompt for a task without one). Tap outside or
  the button to close it. Rows keep Add to … and Add to … (Anytime) for
  VoiceOver and the Mac's menu. Drops land on today and later days. On the
  Mac a task can be dropped in another window too, on that window's day: every
  window whose day can take it shows its strip until the drag ends, and an
  open bubble there closes.
- **Anytime strip** above the timeline, for tasks committed to today without a
  specific time. Move to Timeline gives a block a time, and Move to Anytime
  takes it away. Drags do both: drag an open row onto the grid to give it a
  time, and drag a block up off the top of the timeline onto the strip to take
  it away. Once a lifted block starts moving on the Timeline tab, an empty
  strip appears to drop on, and the grid holds still under it; it takes the
  block only after the finger moves up onto it from the lowest point it
  reached, so a strip that slides in under a still finger takes nothing,
  while a lift that went down into the grid can come back up onto it. The
  strip lights while it has the block, and letting go drops it there exactly
  then. It keeps the block until the finger is 8 pt back inside the timeline,
  so a finger resting at the edge doesn't flicker between the two, and the
  grid doesn't scroll meanwhile. On iPhone and iPad entering the strip gives
  one light tick, and leaving it none. A pointer beside the timeline, over the
  backlog pane on iPad or the Mac, is never over the strip, however high. A row
  dropped above the
  now-line on today lands on the first grid line at or after now; one that can't
  fit before the day ends is refused and stays anytime. On the Mac a row can
  also be dropped in another window that shows another day: on its grid the
  block moves to that day at that time, on its strip to that day, still
  anytime. It keeps its length. It's refused on a past day, on a day the task
  already has an open block, and once its own day has passed (the review has
  it then). Past its capped rows
  (three and a half; two and a half on a compact width or at the largest text
  sizes) a chevron under the
  "Anytime" label expands the strip to show every row, up to 3/5 of the
  page's height, scrolling past that; the chevron collapses it again. Where
  the capped rows are too short to hold the chevron under the label (a
  compact width at the largest text sizes, one and a half rows), there's no
  chevron and the strip scrolls.
- Block height matches planned duration. **Overlapping blocks sit side by side**
  in columns, the way Calendar lays out overlapping events. They never cover
  each other.
- Interactions:
  - tick a block's checkbox to mark it done
  - drag a block to move it (snaps to 15 minutes)
  - drag a block's bottom edge to change its length. On touch, a block stays
    selected after a hold, like an event in Calendar, and a grabber on its
    bottom edge changes its length, however short the block
  - tap a block to open the task and its checklist. A block too narrow for
    its title (under 64 pt at the default text size) is mostly checkbox, so on
    touch a hold selects it first, done or not (a done block doesn't lift), and
    then a tap anywhere on it opens it; while selected it shows its title in
    place of the checkbox. On the Mac its context menu has Open
  - delete an open task: **Delete Task** at the bottom of the task a tap
    opens, which asks first, or in a block's context menu on the Mac, an
    Anytime row's menu (a long press on touch) and as a VoiceOver action,
    which don't ask and can be undone (shake, ⌘Z). The whole task goes, with
    its blocks on other days. While none of them has started it's deleted
    for good; once one has started or was missed, it's cancelled and that
    block, if still open, is dropped, as Review's Drop does, so its day's
    review still shows it. Blocks that haven't started are deleted either
    way, so no later review counts them. Until the day start, the night
    belongs to the day before: at 00:30 its 1:00 block and its Anytime ones
    haven't started.
    A done task has no Delete Task: untick it first
  - tap a calendar event to see its details (read-only)
  - every one of these changes, and a new, planned or removed task, can be
    undone (see [Undo](#undo))
- Past blocks that aren't done get a muted, highlighted style.
- **Calendar events** from Apple Calendar appear as read-only, greyed blocks.
  The app never asks for calendar access on its own: the system prompt
  follows a tap on Show Calendar (Today's empty day, Plan's capacity bar) or
  Allow Access in Settings.
- **Empty day:** until anything has been planned, today's empty timeline shows
  the rhythm in three steps (capture any time, plan in the evening, work from
  Today) with Add a Task, which opens the Backlog's quick entry. After that it
  is a short line pointing at the evening's planning. Other days show an
  empty grid.

### 3. Plan: the evening session
A short questionnaire with Back and Next: four pages, and two or three more while
the weekly session is due (below). It plans the
**standard day**: tomorrow from the evening start (Settings, default 18:00),
today before it. If the evening session was skipped, the first time the app
opens on a new day it shows the Plan tab, which then reviews the missed day and
plans today. The evening reminder opens it too, and so does **Open Evening
Session** from Shortcuts (an automation too), Siri or the Action button, the
same way a tap on the reminder does: "Evening Session" is in the Shortcuts app
with no setup, on iPhone, iPad and the Mac. On iPhone and iPad the **Evening
Session** control, in Control Center, on the Lock Screen or on the Action
button, opens it the same way too.

1. **Intro:** "Let's review today and plan tomorrow." After a missed evening:
   "Let's review yesterday and plan today." With nothing to review: "Let's plan
   tomorrow." Start goes on. After Done it says the day is planned, with Plan
   Again.
2. **Review:** every unreviewed past day, plus today in the evening, oldest
   first, in one list with a heading per day and a line such as "5 of 7
   done". Each task gets one of:
   - **the circle:** done (a forgotten tick). A block ticked on the Timeline
     starts ticked; tap again to say it wasn't.
   - **Tomorrow** (**Today** in the morning): back to the backlog, marked for
     the planned day, which lists it first.
   - **Backlog:** back to the brain dump.
   - **Drop** (in the row's ⋯ menu): the task is cancelled.
   - A **leftover** (an open block of a task that's already done) reads
     "· Task done" after its time and offers **Tomorrow** · **Drop**, with no
     Backlog. Its Tomorrow plans a block on the planned day, and its Drop ends
     only that session: the task stays done, and the closed row reads
     "Dropped · Task done".
   When more than one day waits, a past day with two or more tasks without one
   that can go to the backlog ends with **All to Backlog**, which chooses
   Backlog for those and leaves the other choices; tonight's review has none.
   Each can still change until Next.
   Next waits until every task has one. **Skip** sends every task without one
   to the backlog, or drops a leftover's session, and goes on. There's no actual-time step: a done block's
   planned time counts as its actual time (kept in `actualMinutes`, so the
   14-day accuracy figure still works). Done on the block that finishes a task
   removes its blocks planned after today.
3. **Plan:** the planned day's timeline, as on the Timeline tab, with a
   capacity bar ("6h 30m planned · 9h free") and the Anytime strip, which
   always shows here. The backlog is a drawer that opens at medium height on
   iPhone and a pane beside the day, with its own quick entry, on iPad and the
   Mac. Tasks marked in Review come first, under "For Tomorrow". Then each
   open goal of the planned day's goal week that has tasks in the backlog,
   in the goals' order, under the goal's name and its open tasks ("Build the
   drone · 2 left", which counts the ones already on a day too), then
   Everything Else. A marked task is listed once, as marked. A task of a
   monthly goal, a project or another week's goal stays in Everything Else,
   with the goal's name under its title. Drag a task
   onto the timeline or the strip (an estimate is asked for when it has
   none; on the Mac, another window's day takes it too, as from the
   Timeline's bubble), hold on empty space to make a new one, and tap a block
   to open its task, whose detail can remove it from the plan.
   - Free time is the working hours set in Settings (09:00–18:00 by
     default), as far as the timeline's hours show them, minus calendar
     events: timed events count unless shown as Free, all-day events don't,
     and overlapping events count once. A timed block counts only its minutes
     inside those hours, so an evening block doesn't use up working time;
     anytime blocks count in full. On today it counts from now; past the
     working hours the bar says they're over instead of showing free time,
     and nothing turns orange. Without calendar access the bar says events
     aren't counted, with Show Calendar or Open Settings. The Your plan
     summary counts the same way.
   - Add to Tomorrow (VoiceOver, the Mac's menu) starts after the day's last
     block, past any busy event, and is announced.
4. **Your plan:** a Timeline · List switch, then a large card with the day's
   timeline or its blocks listed with their times. The expand button at the
   card's top right grows it to nearly the whole page. **Done** ends the
   session.

**The weekly session** is part of the evening session, on the planning day
(Settings, Sunday by default). Its pages come between Review and Plan while
the planned day's goal week hasn't been planned: on the planning day's
evening that's the week starting tomorrow. After a missed one they stay in
every session, the next morning's included, until they're finished or
skipped. The intro then reads "Let's review today, set the week's goals and
plan tomorrow." A week counts towards the month holding most of its days
(its fourth): the week of Monday 30 November is December's. While that
month's goals aren't set, Goals for the Month comes before the week's, and
the intro reads "…set the month's and week's goals…".

The weekly session counts as due only once the store has heard from iCloud,
so a week planned on another device isn't offered again: after launch, and
on iPhone and iPad after a return from the background, it waits until an
import started since then ends (a failed one included), or 10 seconds at
most (`LaunchImport`). While a week is due on this device meanwhile, Start
waits and reads "Checking iCloud…". A session already past its intro keeps
its pages. A build that doesn't sync never waits, and neither does a device
without an iCloud account.

- **Close the Week:** every goal left open from a week before the planned
  one, oldest week first, then every monthly goal left open from a month
  before the planned week's, each period under its own heading, all under
  how it went ("2 of 3 goals achieved · 11 tasks done"). Each gets
  **Achieved**, **Continue** (a new goal in the planned week, or its month,
  takes the open tasks and open sub-goals) or **Back to "…"** (its parent, when it
  has one); **Drop** is in the row's ⋯ menu. A goal whose tasks are all done
  starts on Achieved. Next waits until every goal has an outcome; **Skip**
  continues the ones without. Left out when no goal is open. The goals close
  in one save.
- **Goals for the Week:** the planned week's goals (the continued ones, and
  any made for it ahead), each with its open tasks, Add Task and Add from
  Backlog, and its row opening the goal. Then **New Goal**, and under
  **Suggestions** each open monthly goal and project that has open tasks of
  its own and no goal this week: a tap starts a weekly goal under it, with
  its title. **Next** is always available, with or without goals, and marks
  the week as planned (`PeriodPlan`), so the pages don't return.
- **Goals for the Month:** the same page for the planned week's month, with
  the month as the bar's subtitle and the open projects that have open
  tasks and no goal this month as suggestions. Its New Goal offers the
  month and the next two; goals set for a later month show under **Coming
  Up** at the end of the page, and on that month's own page when it comes.
  Its Next marks the month as planned, so the page doesn't return with the
  month's later weeks.

A task marked for a day stops being marked once it gets a block on or after
that day, and once the day has passed. The Timeline's backlog bubble lists
marked tasks first too, then the goals of the shown day's goal week as
planning does.

A timeline block names its task's goal after its time ("14:00 – 16:00 ·
Flight-ready airframe") where it shows the time at all: 44 pt tall and
120 pt wide or more.

### 4. Goals
The level above the day: what the week, the month and the longer projects are
for. Second in the navigation, after the Backlog.

- **The list:** This Week, This Month and Projects, each goal with its tasks
  done out of all ("1 of 3") over a thin progress bar, and the goal it's part
  of under its title. A goal's progress counts its own tasks and those of
  every goal under it, so a month shows its weeks' work. Cancelled tasks
  don't count. A goal closed this week or month stays in its section, with
  how it ended. Goals left open past their week or month come first, under
  Still Open; goals for a period still to come sit under Coming Up, soonest first.
- **Earlier** (the foot of the list): each past week and month in which a
  goal was closed, newest first, a month before the week that ends with it,
  with how it went ("1 of 2 goals achieved · 2 tasks done"). A goal still
  open counts as not achieved. A period opens a page with its goals. Closed
  projects follow, the latest closed first, under Closed Projects.
- **New Goal** (the + button): a title, the horizon (Week · Month · Project),
  this or the next week, or this month or one of the next two, and the goal
  it's part of. Only a goal of a longer horizon can be chosen, and Part of
  offers a weekly goal no month that starts after its week, except the goal
  whose detail New Goal was opened from.
- **A goal's detail:** title, progress and dates, Part of, the goals under it
  (a month's or project's, with New Goal), its open tasks with where each
  stands ("Tomorrow, 14:00", "Backlog"), its done tasks, and notes. Add Task
  captures a task straight into the goal; Add from Backlog ticks existing
  ones in, the parent goal's tasks first. A swipe (the Mac's context menu)
  removes a task from the goal. A task opened from here has the Backlog's
  actions in its detail, while they apply: Mark as Complete and Delete Task
  for one still in the backlog, Reopen Task for a done one.
  A continued goal links to the goal that continued it (Continued in, with
  its dates), and that one back to it (Continues). A project lists the
  Weeks that worked on it: each week with a weekly goal under it, at any
  depth, newest first, with those goals' titles and the tasks done; a week
  opens its page. The project's Goals leave out its closed weeks, which
  Weeks lists.
- **Closing a goal** (the ⋯ menu). A closed goal holds only finished tasks, so
  its open tasks, and the open goals under it, move:
  - **Mark as Achieved:** to the goal it's part of, or to no goal.
  - **Continue Next Week** (or Month): a new goal of the same title for the
    next period takes them, and the old one keeps what it achieved. A goal
    left open past its period continues in the current one. Not for projects.
  - **Back to "…":** to the goal it's part of.
  - **Drop Goal:** to no goal. The tasks stay open: dropping a goal never
    cancels a task.
  A finished task opened again later (Reopen Task, an unticked block, an
  undone Complete or Delete) follows the same trail: it leaves the closed goal for the
  one that holds its unfinished work now, or for no goal. So does open work
  that sync leaves on a closed goal (closed on one device while another added
  a task or a goal to it): `SyncRepair` moves it along the trail. Either
  waits on the closed goal while the goal that continues it hasn't arrived.
  A goal closed on one device and continued on another counts as continued
  while the goal that continues it exists (`Goal.effectiveOutcome`).
  Reopen Goal undoes a close picked by mistake, except Continue. Delete Goal
  shows only while nothing was achieved under it (no finished task, no goal
  under it); such a goal's tasks stay, without a goal. When the deleted goal
  continued another, that one reads as Dropped from then on, and can be
  reopened; if the deleted goal was itself continued, the goals before and
  after it are linked instead. While the goal it continues hasn't come in from
  sync as continued yet, Delete drops it instead.
- **Deleted meanwhile:** a goal, task or block deleted while its detail is
  open (in another window, by another device or by `SyncRepair`) closes the
  detail, without writing what was being edited. A detail under another
  screen closes when it's back in front. A task typed into a goal that's gone
  is kept, without a goal.
- **The goal week** runs from the day after the planning day through the
  planning day: Monday to Sunday while the planning day is Sunday, the
  default. On that day the evening session closes the week's goals and sets
  the next one's, and while the week's month has no goals set (normally at
  its first week) the month's too (§ 3, the
  weekly session). With the weekly session off,
  goals are made and closed here by hand.
- **From Shortcuts and Siri**, without opening the app (on iPhone and iPad
  with the device unlocked). Each write waits first for the store's first
  iCloud import after launch, 10 seconds at most.
  - **Get Goals** returns the open goals in the list's order (this week's,
    this month's, projects, Coming Up, then Still Open), of one horizon if
    asked, and the closed ones last, latest first, if asked; Siri says five at
    most with their progress. **Get Weekly Goals** does the same for the
    open weekly goals, this week's first; it's what "How are my goals in Daily Planner" runs.
  - **Get Unreviewed Days** returns the days the evening review still has to
    see, today among them from the evening start. The review stays in the app.
  - **Set Task Goal** puts an open task under an open goal, or under none.
  - **Create Goal** makes a goal for a week or month New Goal offers, or a
    project, under a longer goal that fits as New Goal's Part of does. With no
    period given it's the week or month holding today, or from the evening
    start the one holding tomorrow, so on the planning-day evening the week
    being planned. It
    doesn't plan that week: the weekly session still runs and lists the goal
    on Goals for the Week as one made for it ahead.
  - **Close Goal** closes a goal as the ⋯ menu does, after asking with where
    its open tasks go ("Close “Ship v1” as achieved? Its 2 open tasks move to
    “Q4 launch”."); Continue goes where the menu's does. If the goal changed
    meanwhile (sync), it says so and closes nothing.
  - **Add Task** and **Get Backlog** take an optional goal: the new task
    joins it, and the backlog lists only that goal's own tasks. A closed goal
    is refused everywhere a goal is taken, since its finished tasks are its
    record.

### Settings
On the Mac in the Settings window (⌘,); on iPhone and iPad in the Settings
tab. A new evening start applies when you leave it.

- **Evening session** (default 18:00): when your evening starts. From then,
  Plan plans tomorrow and reviews today. The start syncs to your other
  devices through iCloud; the reminder stays per device. An optional reminder at that time
  (off by default; every day, or the weekdays you choose) opens the evening
  session. The reminder offers Remind Me in 30 Minutes, which brings it back
  half an hour later (and can be chosen again); opening the session cancels
  it, and turning the reminder off stops it. The reminder and its snooze are
  Time Sensitive: Scheduled Summary doesn't hold them, and a Focus that
  allows Time Sensitive notifications lets them through, even on days the
  session is already done. Turning off Time Sensitive for the app in system
  Settings puts the reminder back at the normal level. While it's on with
  days chosen, the line under the toggle says when notification settings will
  keep it from showing ("Won't show", naming the places that are off) or
  delay it ("May come late" while Scheduled Summary is on and the app's Time
  Sensitive notifications are off), with Open System Settings; a Focus can't
  be read ahead of time, so the footer covers it.
  Plan offers the reminder once on each device, in a tip under Plan Again the
  first time the finished session's screen shows ("Tomorrow is planned."), to
  someone who has never set it there and whose notifications aren't off;
  Turn On asks for permission as the Settings toggle does.
- **Weekly Goals:** the planning day (Sunday by default), on which the
  evening session also closes the week and sets the next one's goals, or
  Off. The goal week runs from the day after it. The day, or Off, syncs to
  your other devices through iCloud, as the evening start does; Plan takes a
  new day when you leave Settings, and one from another device at the next
  activation.
- **Day start** (default 06:00): each day on Timeline and Plan runs the 24
  hours from it, into the next morning. Per device. Replaced the start and
  end of the old hour range (06:00–24:00 by default).
- **Working hours** (default 09:00–18:00): the hours the capacity bar counts
  free time in, within the day's 24 hours (the next morning's on a day that
  starts after work ends); the footer says when only part counts. Per
  device, like the day start. On first launch with this setting,
  a timeline range changed from the default is copied in, so the bar keeps
  counting the same hours.
- **Checklist Templates** (a row with their count that opens the list on
  iPhone and iPad, a Templates tab on the Mac): the templates by name, each
  with its number of items. New Template asks for a name (a taken one opens
  that template); a template opens to rename it, add, retype, reorder and
  delete its items, or delete it. A swipe (the Mac's context menu) deletes
  one too. Checklists already made from a template stay as they are.
  While the store can't be opened (§ Tech stack), the Mac's Templates tab
  says so in place of the list; the other tabs keep working.
- Calendar events: access, and which calendars show.
- **Version label** (under iCloud Sync on iPhone and iPad, pinned to the
  bottom of General on the Mac): the version, the commit it was built from and
  whether there were uncommitted changes, the branch unless it's main, and the
  build time.
- **iCloud Sync** (last on iPhone and iPad, its own iCloud tab on the Mac):
  whether sync works, what that means for your data, and how to fix it
  (§ Tech stack). When the fix is in the Apple Account settings (iCloud off,
  storage full, a sign-in), the Mac shows Open System Settings and iPhone and
  iPad name the path in the Settings app. Once iCloud reports a signed-in
  account, the footer says that signing out of iCloud removes the synced
  data from the device. If iCloud's key-value store, which carries the evening
  start and the planning day, reports it has no room, an Evening & Weekly row
  under Status reads Not Syncing and says those two settings are saved on this
  device; it stays until the next launch or until the store reports an account
  change. The iCloud Off, Restricted and Sign-In Needed lines name the evening
  start and the planning day as staying on the device. While the store
  can't be opened, Status reads Not Syncing and says sync starts again once
  the app can open your data.
- **Agents** (a Mac tab; off by default, per device): Allow local agents lets
  Claude Code and other MCP clients on this Mac read the plan, the backlog and
  goals, and add, plan and complete tasks, set a task's goal and create goals,
  while the app is open. They don't ask in the app first, and they can't close
  a goal or delete anything. While it's on, the tab shows the address and the
  Claude Code command with the token hidden, with Copy Command, Copy Token and
  New Token…, which asks first, since connected agents stop working. The line
  under the toggle says when agents can't connect: the store isn't open, the
  port is in use, this copy isn't signed, or the token couldn't be read or
  saved, with Try Again where that can help. A try that fails too says "Still
  couldn't start." beside the button, and VoiceOver announces it. The server
  answers only on this Mac, only with the token, and never a web page
  ([ai-integration.md](ai-integration.md), Phase 2).

### Undo

Shake on iPhone and iPad, or ⌘Z and the Edit menu on the Mac, takes back the
last change made in that window; Redo (⇧⌘Z) makes it again. The result is
saved like any change.

- **What can be undone:** on a day (Timeline, Plan and Your plan), ticking and
  unticking a block, moving it, changing its length, Move to Anytime, Move to
  Timeline, moving it to another day, planning a task, Remove, and a task made
  or logged right there. In the Backlog, on the Timeline and in a task's
  detail, Mark as Complete and Delete.
- **What can't:** the evening review's Finish, what sync repairs or brings in
  from another device, and what Siri, Shortcuts or an agent did. ⌘Z after one
  of them is about your own last change. Reopening a task, its title, notes,
  estimate, checklist and goal, the backlog's order and changes to goals can't
  be undone yet.
- **Newer changes win.** Undo does nothing when the block or task was deleted
  or changed since, in another window or on another device, or its day has been
  reviewed since. It never gives a task two open plans on one day, and never
  opens a block on a day reviewed since. Undoing a Delete brings the task back
  without such a block.
- Undoing a new task takes it away only while it's just as it was made.
- Only the change itself is taken back: a task renamed since keeps its name,
  and an estimate that planning filled in is cleared only if it's still that.
- The history belongs to its window and is gone once the app quits.

## Device layout

| | iPhone | iPad / Mac |
| --- | --- | --- |
| Navigation | Tab bar: Backlog · Goals · Timeline · Plan · Settings | Sidebar: Backlog · Goals · Timeline · Plan (· Settings on iPad) |
| Plan's planning page | Timeline with the backlog in a drawer | Backlog and timeline side by side |
| Input | Touch drag & drop | Drag & drop, keyboard shortcuts (⌘N new task, return to save) |

## Data model

SwiftData, synced through CloudKit's private database (§ Tech stack). CloudKit
imposes these rules (`StoreSyncTests`):
- every attribute is optional or has a default
- no `@Attribute(.unique)`
- every relationship is optional
- no `.deny` delete rules
- explicit `sortIndex` fields for ordering, because relationships are unordered

After the schema ships to production, changes can only *add* fields.

Days are calendar dates, the same in every time zone: a `CalendarDay`
stored as an `Int` day number (days since 2001-01-01, Gregorian), shown
below as `CalendarDay`. Instants (`Date`) are read in the device's zone. A
store from before goes through `AppMigrationPlan` when it's opened (see
`docs/adr/0003-days-as-calendar-dates.md`).

```
Todo                                  // not "Task": clashes with Swift concurrency
  id: UUID
  title: String = ""
  notes: String = ""
  estimateMinutes: Int?               // nil = not estimated yet
  backlogSortIndex: Double = 0
  createdAt: Date
  completedAt: Date?                  // set when any block is marked done
  cancelledAt: Date?                  // "Drop" in review
  preferredDay: CalendarDay?          // Review's Tomorrow: listed first when planning that day
  goal: Goal?                         // the one goal it works towards
  checklist: [ChecklistItem]?         // cascade delete
  blocks: [Block]?                    // cascade delete

ChecklistItem
  id: UUID
  title: String = ""
  isDone: Bool = false
  sortIndex: Double = 0
  todo: Todo?

ChecklistTemplate                     // copied onto a task's checklist, never linked to it
  id: UUID
  name: String = ""                   // unique, ignoring case and surrounding spaces; one made
                                      // on each of two devices merge after sync (SyncRepair):
                                      // the oldest stays and gets the items only the others had;
                                      // copies made within a second go by id. Known limit: an
                                      // offline edit to a copy that goes is lost when the
                                      // deletion syncs in, and its open editor closes
  items: [String] = []                // titles in order, unique ignoring case; one synced
                                      // field, so the same template edited on two devices
                                      // before they sync keeps one device's list (last write wins)
  createdAt: Date                     // never changed: picks the template that stays (SyncRepair)

Block                                 // one placement of a task on a day
  id: UUID
  day: CalendarDay                    // the day it's planned on
  startMinute: Int?                   // minutes after the day's midnight, 1440+ the night after; nil = anytime
  plannedMinutes: Int = 30            // copied from the estimate, adjustable
  outcome: String?                    // nil (open) | done | moved | backlog | dropped
  actualMinutes: Int?                 // the planned time, set in review or when the Timeline logs a new task as done (its Done toggle, Log Work Done) (older reviews: entered by hand); cleared when a done block is unticked
  completedAt: Date?
  movedTo: CalendarDay?               // where Tomorrow sent it
  copyID: UUID                        // tells apart sync's copies of one id; the smallest also picks which of two devices' plans of one task on one day stays (SyncRepair)
  todo: Todo?

DayReview
  day: CalendarDay
  reviewedAt: Date
```

```
Goal
  id: UUID
  title: String = ""
  notes: String = ""
  horizonRaw: String = "week"         // week | month | project
  periodStart: CalendarDay?           // first day of its week or month; nil for a project
  sortIndex: Double = 0
  createdAt: Date                     // never changed: picks the copy that stays (SyncRepair)
  outcomeRaw: String?                 // nil (open) | achieved | continued | returned | dropped
  closedAt: Date?
  continuesID: UUID?                  // the goal this one continues
  parent: Goal?                       // nullify
  children: [Goal]?                   // inverse of parent
  todos: [Todo]?                      // nullify

PeriodPlan                            // a week or month whose goals were set (or skipped)
  horizonRaw: String = "week"
  periodStart: CalendarDay
  plannedAt: Date
```

**Why a continued goal is a new goal:** the same reasoning as for Block, one
level up. Moving a goal's dates forward would erase what its first week
achieved. See `docs/adr/0002-continued-goals.md`.

A goal's period is the week or month holding its `periodStart`, not a date compared for equality, so a changed planning
day doesn't orphan it either. The weekly session writes a `PeriodPlan` for
each week and month it planned, as Plan writes `DayReview`.

**Why Block is a separate entity:** if a task's schedule were stored as fields
on the task, rescheduling it during review would overwrite what had been
planned. With separate blocks, the old block keeps its outcome (`moved`, with
`movedTo`) while the task goes back to the backlog marked for the planned day
(`Todo.preferredDay`), or, for a leftover or a task already planned on a later
day, gets a block on the planned day. Every past day stays intact for the
statistics.

**Why actual time isn't asked for any more:** blocks overlap by design, so a
completion timestamp can't tell how long a task took, and a confirmation per
block made the evening review long. Review now records the planned time as the
actual time; older reviews keep the times entered then. A statistics screen
would need a better source.

Derived state:
- **Backlog** = open tasks (not completed, not cancelled) with no open block on
  today or later. Two devices that plan one task before syncing can still give
  it two open blocks: `SyncRepair` keeps one when they're on the same day, and
  the review settles plans on different days.
- **Unreviewed days** = past days (and today, during the evening session) that
  have blocks and either no `DayReview` or a block that is still undecided (open,
  or done without an actual time), so a block added after a review gets reviewed
  too.

## Tech stack

- **SwiftUI** multiplatform app with one target for iOS, iPadOS and macOS.
- **SwiftData** for storage, synced through CloudKit's private database
  (container `iCloud.de.lucaveh.DailyPlanner`); the evening start and the
  weekly planning day sync through iCloud's key-value store. There is no other
  server on the internet and no account system; the Mac app can run one for
  agents on the same Mac (§ Settings, Agents). `StoreSync` decides which builds sync: never a
  simulator or a Debug Mac app, whose sample data would reach the owner's
  devices, and never a build without the entitlement, where CloudKit traps. A
  Debug iPhone or iPad app syncs. Without an iCloud account the store stays on
  the device. CloudKit's silent pushes can come minutes late, so while the app
  is in front it asks for changes itself every 20 seconds, and every minute
  while a Mac window is visible behind another app; a Mac with nothing on screen
  (every window closed or minimized, or none showing) doesn't check, even with
  the app in front (`StoreSyncRefresh`), except when Siri, a shortcut or an
  agent reads or changes something (`FreshImport`). There is no refresh
  button. Settings shows whether sync works (`SyncStatus`): no iCloud account,
  iCloud restricted, an account that couldn't be read, iCloud storage full, a
  sign-in to confirm, a failed setup, import or export with its error code,
  offline, iCloud busy, and On once an event has succeeded; a quota violation
  of iCloud's key-value store adds an Evening & Weekly row. Signing out of
  iCloud removes the synced data from the device (Core Data's purge), which
  the section's footer says.
- **EventKit** (read-only) for calendar events.
- **UserNotifications** for the evening reminder.
- **App Intents** for Open Evening Session, Add Task, Get Day Plan, Plan
  Task, Complete Task and Get Weekly Goals, the App Shortcuts that Shortcuts, Siri and the
  Action button run, and Get Backlog, Get Goals, Get Unreviewed Days, Set Task Goal,
  Create Goal and Close Goal, in Shortcuts (app target only; the task, plan
  and goal intents go through
  `PlannerActions`, see `docs/ai-integration.md`), and for the Backlog and
  Evening Session controls, whose intents build in the widget extension too
  and only pass the screen to open to the app (`ScreenRequest`).
- **TipKit** for one-time hints: moving and resizing blocks, and the offer of
  the evening reminder.
- The Mac app is unsandboxed. Its store is
  `~/Library/Application Support/de.lucaveh.DailyPlanner/DailyPlanner.store`;
  Debug builds use `de.lucaveh.DailyPlanner.debug` in the same place.
- A store that can't be opened doesn't stop the app (`AppStore`). The main
  window says so in place of everything else (`StoreFailureView`), with Try
  Again and the error's code, and never offers to reset or delete anything;
  the file stays as it is. A store written by a newer version asks for an
  update instead, and isn't tried again. Otherwise the app also tries again
  each time it comes to the front, and once the store opens it goes on as
  after a normal launch. While the app runs, a try never makes an empty store
  where the file has gone missing since an earlier one, so a backup can be
  moved back; a later launch that finds no file starts afresh, as a first
  install does. Until the store opens, App Intents that need it answer "Daily
  Planner couldn't open your data. Open the app, then try again.", and on the
  Mac ⌘N beeps, or opens a window on the error screen when none is open. An iPhone or iPad that starts the
  app in the background before the first unlock after a restart can't read the
  store or the settings yet: the app quits before it touches either, and the
  next launch opens as usual.
- Deployment targets:
  - **macOS 15**: the Mac runs 15.7, so APIs that need macOS 26 are off-limits
    unless the Mac is upgraded.
  - **iOS/iPadOS 26**.
- Signed with the paid Apple Developer team (`DEVELOPMENT_TEAM` in
  `project.yml`). Development-signed builds use CloudKit's Development environment,
  TestFlight and App Store builds Production, whose schema is deployed from
  Development by hand and can only grow after that.
- Each target has the privacy manifest App Store Connect checks at upload.
  `DailyPlanner/PrivacyInfo.xcprivacy` declares no tracking and no collected
  data, and two required-reason APIs: UserDefaults for the app's own settings
  (CA92.1) and the system uptime that times the evening reminder (35F9.1).
  `DailyPlannerWidgets/PrivacyInfo.xcprivacy` declares none. Code that starts
  calling another such API needs an entry in its target's manifest
  (`PrivacyManifestTests` reads both).
- The Xcode project is generated with **XcodeGen** from `project.yml`.
  `DailyPlanner.xcodeproj` is git-ignored. Run `xcodegen generate` after
  cloning or after adding files.

## Out of scope for v1

Areas, tags, deadlines, repeating tasks, importing from Things, widgets, Live
Activities, a global Quick Entry hotkey on Mac, a dedicated statistics screen.
Projects are goals with no end date (§ 4), not a feature of their own.
