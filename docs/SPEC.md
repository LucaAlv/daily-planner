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
| **Backlog** | All open tasks with no upcoming block. This is the brain dump. |
| **Block** | One placement of a task on a specific day: a start time and a planned duration, or "anytime" (no time). A task can have several blocks over its life (for example: planned Tuesday, missed, planned again Wednesday). |
| **Review** | The evening walkthrough of a finished day. Each block gets an outcome, and done blocks get an actual duration. |

## Screens

### 1. Backlog (capture)
- A quick-entry field that is always visible. Type a title, press return, and
  the task is saved.
- Optional duration buttons when adding a task: **15m · 30m · 1h · 2h · custom**.
- Tasks open into a detail view with notes and a **checklist** (checkable items
  that can be reordered).
- Manual drag-to-reorder. Tasks without an estimate show a subtle marker.
- **Complete** or **delete** a task from the backlog (swipe, a full swipe to
  delete at once, the Mac's context menu) or its detail view. Complete closes it without a block. Delete removes
  a task that was never planned; one with blocks is cancelled instead, as
  Review's Drop does, so past days keep their history.
- **Recently Completed** lists the tasks completed in the last 14 days, from
  a button that shows only when there are some. **Reopen** puts a task
  back: a block ticked by mistake opens again, and its day returns to
  Review for an outcome.

### 2. Timeline
- One day at a time, today by default, like Calendar's day view. **Swipe**
  left for the next day and right for the day before, or tap the small ‹ ›
  beside the title (⌘← and ⌘→ on the Mac). The title reads Today, Tomorrow,
  Yesterday or the weekday, with the date under it; a **Today** button
  appears on any other day and jumps back. A lifted block never turns the page.
- A vertical timeline with the hour range set in Settings (default 06:00–24:00).
- A **red now-line** on today that moves with the current time. The view
  scrolls to it when opened; another day scrolls to its first block.
- Today and past days have checkboxes, so a forgotten tick can still be
  made; later days have none. Blocks move and resize on every day.
- **Hold on empty space** (today or later) to make a task right there, as in
  Calendar: a dashed New Task appears on the grid line under the finger and
  follows it while it drags. Letting go asks for a title and a length
  (15m · 30m · 1h · 2h · custom, 30m to start); Add saves the task with its
  block, never through the backlog. On the Mac, double-click empty space.
  VoiceOver has a New Task action, which places it after the day's last block.
- **Backlog bubble:** a tray button at the top right grows a glass bubble out
  of itself, about a third of the screen tall, over the all-day row and the
  Anytime strip. Drag a task out of it and the bubble gets out of the way: an
  empty Anytime strip appears to drop on, and the grid takes it at a time, as
  on Plan (with the estimate prompt for a task without one). Tap outside or
  the button to close it. Rows keep Add to … and Add to … (Anytime) for
  VoiceOver and the Mac's menu. Drops land on today and later days.
- **Anytime strip** above the timeline, for tasks committed to today without a
  specific time. Move to Timeline gives a block a time, and Move to Anytime
  takes it away; so does dragging a block up off the top of the timeline onto
  the strip, while the strip shows.
- Block height matches planned duration. **Overlapping blocks sit side by side**
  in columns, the way Calendar lays out overlapping events. They never cover
  each other.
- Interactions:
  - tick a block's checkbox to mark it done
  - drag a block to move it (snaps to 15 minutes)
  - drag a block's bottom edge to change its length. On touch, a block stays
    selected after a hold, like an event in Calendar, and a grabber on its
    bottom edge changes its length, however short the block
  - tap a block to open the task and its checklist
  - tap a calendar event to see its details (read-only)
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

### 3. Review + Plan Tomorrow (the evening session)
One flow, two steps.

**Step 1: Review.** Covers *every unreviewed past day plus today*, so skipped
evenings don't get lost. If the evening session was skipped, the first time the
app opens on a new day it shows the Plan tab: review the unreviewed days, then
plan today, before going to Today. The evening reminder opens review again,
even after **Skip to Plan**.
- **Done blocks:** confirm the actual time with one tap. Buttons default to the
  planned duration, with −/+ adjustments (15m · 30m · 1h · 2h · custom).
  A block ticked by mistake can be marked not done; it then gets an outcome
  like the others. Done in review on the block that finishes a task removes
  its blocks planned after today; a block already on today stays.
- **Not-done blocks:** pick an outcome for each: **Tomorrow** (goes onto the
  plan of the day being planned; it reads **Today** when that's today),
  **Backlog** (back to the brain dump) or **Drop** (the task is cancelled).
  Tomorrow on a block whose task is already planned on a later day keeps that
  plan instead of adding a second block; when the carry targets today and the
  task is planned tomorrow, tomorrow's block moves to today.
- **Day summary:**
  - planned time versus actual time
  - blocks done versus planned
  - estimate accuracy for the day ("took 1.3× the planned time"; compared with `Block.plannedMinutes`)
  - a running 14-day average of that accuracy figure

**Step 2: Plan tomorrow (or today).**
- A Today · Tomorrow switch picks the day: Today before the evening start
  (Settings, default 18:00), Tomorrow from it, or either by hand. Review covers
  the unreviewed past days, plus today when Tomorrow is chosen from the evening
  start (a day still under way isn't reviewed).
- Two panes. The backlog sits on the left on Mac and iPad, with its own quick
  entry below it; on iPhone it's a pull-up drawer floating over the timeline.
  The chosen day's timeline fills the rest.
- The timeline shows the day's calendar events, read-only; tap one for its
  details. Events shown as Free are drawn lighter, with a dashed outline. On
  today the capacity bar counts from now. A task can be dropped before now
  too, to record something done but never planned; Add to Today places after
  now.
- Drag a task from the backlog onto the timeline. If it has no estimate, the app
  asks for one on drop.
- An Anytime strip sits above the timeline, also when empty: drag a task onto
  it to commit it to the day without a time. Open blocks can be removed from
  the plan: on today, timed blocks that haven't started and anytime blocks.
- Tap a block or an Anytime row to open its task, as on Today. Its detail has
  Remove from Today/Tomorrow, which takes the block off the plan.
- On today, blocks and Anytime rows have Today's checkboxes. Tomorrow's have
  none: ticking a block ahead would complete its task early.
- **Capacity bar:** "6h 30m planned · 9h free". Free time is the visible hour
  range minus calendar events: timed events in the timeline count unless shown
  as Free, events in the all-day row don't, and overlapping events count once.
  Without calendar access the bar says events aren't counted, with Show
  Calendar (the system prompt) before access was asked for and Open Settings
  after it was turned down.
- Add to Today / Add to Tomorrow starts after the day's last block, and past
  any busy calendar event it would land on. VoiceOver hears where the task
  went.

### Settings
On the Mac in the Settings window (⌘,); on iPhone and iPad in the Settings
tab. A new evening start applies when you leave it.

- **Evening session** (default 18:00): when your evening starts. From then,
  Plan opens on Tomorrow and reviews today. An optional reminder at that time
  (off by default; every day, or the weekdays you choose) opens the evening
  session.
- Timeline hour range.
- Calendar events: access, and which calendars show.

## Device layout

| | iPhone | iPad / Mac |
| --- | --- | --- |
| Navigation | Tab bar: Backlog · Timeline · Plan · Settings | Sidebar: Backlog · Timeline · Plan (· Settings on iPad) |
| Plan view | Timeline with the backlog in a pull-up drawer | Backlog and timeline side by side |
| Input | Touch drag & drop | Drag & drop, keyboard shortcuts (⌘N new task, return to save) |

## Data model

SwiftData, local-only in v0.1.0 and planned to sync through CloudKit's private
database. CloudKit imposes these rules from day one:
- every attribute is optional or has a default
- no `@Attribute(.unique)`
- every relationship is optional
- no `.deny` delete rules
- explicit `sortIndex` fields for ordering, because relationships are unordered

After the schema ships to production, changes can only *add* fields.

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
  checklist: [ChecklistItem]?         // cascade delete
  blocks: [Block]?                    // cascade delete

ChecklistItem
  id: UUID
  title: String = ""
  isDone: Bool = false
  sortIndex: Double = 0
  todo: Todo?

Block                                 // one placement of a task on a day
  id: UUID
  day: Date                           // start of the calendar day
  startMinute: Int?                   // minutes after midnight; nil = anytime
  plannedMinutes: Int = 30            // copied from the estimate, adjustable
  outcome: String?                    // nil (open) | done | moved | backlog | dropped
  actualMinutes: Int?                 // entered in review; cleared when a done block is unticked
  completedAt: Date?
  todo: Todo?

DayReview
  day: Date
  reviewedAt: Date
```

**Why Block is a separate entity:** if a task's schedule were stored as fields
on the task, rescheduling it during review would overwrite what had been
planned. With separate blocks, the old block keeps its outcome (`moved`) and a
new block is created for tomorrow. Every past day stays intact for the
statistics.

**Why actual time is entered by hand:** blocks overlap by design, so a
completion timestamp can't tell how long a task took. A one-tap confirmation in
review is the cheapest way to get a reliable number.

Derived state:
- **Backlog** = open tasks (not completed, not cancelled) with no open block on
  today or later.
- **Unreviewed days** = past days (and today, during the evening session) that
  have blocks and either no `DayReview` or a block that is still undecided (open,
  or done without an actual time), so a block added after a review gets reviewed
  too.

## Tech stack

- **SwiftUI** multiplatform app with one target for iOS, iPadOS and macOS.
- **SwiftData** for storage. In v0.1.0 the store is local-only and nothing
  syncs; CloudKit private-database sync is planned. There is no server and no
  account system.
- **EventKit** (read-only) for calendar events.
- **UserNotifications** for the evening reminder.
- **TipKit** for the one-time hint on moving and resizing blocks.
- The Mac app is unsandboxed. Its store is
  `~/Library/Application Support/de.lucaveh.DailyPlanner/DailyPlanner.store`;
  Debug builds use `de.lucaveh.DailyPlanner.debug` in the same place.
- Deployment targets:
  - **macOS 15**: the Mac runs 15.7, so APIs that need macOS 26 are off-limits
    unless the Mac is upgraded.
  - **iOS/iPadOS 26**.
- The Apple Developer account is coming. Until then the SwiftData store is
  local-only (`cloudKitDatabase: .none`); afterwards switch to `.automatic`
  and add the iCloud/CloudKit entitlements.
- The Xcode project is generated with **XcodeGen** from `project.yml`.
  `DailyPlanner.xcodeproj` is git-ignored. Run `xcodegen generate` after
  cloning or after adding files.

## Out of scope for v1

Projects/areas, tags, deadlines, repeating tasks, importing from Things,
widgets, Live Activities, a global Quick Entry hotkey on Mac, a dedicated
statistics screen. Projects/areas come first if they turn out to be missed.
