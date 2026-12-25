# Changelog

## 0.1.0 (unreleased)

The first release. Everything you plan syncs between your devices through
your own iCloud, as do the evening start and the weekly planning day. There is
no other server and no account to make. While the app is in front, it checks
for changes from your other devices every 20 seconds, and every minute while a
Mac window is on screen behind another app. With nothing on screen it checks
only when Siri, a shortcut or an agent uses your tasks. You never need a
refresh button.

### Backlog
- Quick entry with duration buttons (15m, 30m, 1h, 2h, custom); Tab steps the estimate on a hardware keyboard.
- Tasks as cards with a circle to tick one off (tap again within a moment to take it back), and a count and estimated total under the title. On iPhone and iPad, quick entry is a floating glass card with a send button.
- Task detail with notes and a checklist you can reorder; drag to reorder the backlog.
- Checklist templates: a task's Templates menu adds a saved list, such as everything to pack for the trip home, to its checklist in one tap, skipping items it already has, or saves the checklist as a template. Templates sync between your devices and can be renamed, deleted and have their items edited and reordered in Settings (a Templates tab on the Mac).
- Complete or delete a task from the list or its detail, and undo either (shake, or ⌘Z on the Mac) or redo it. A full swipe deletes at once, and a swiped card keeps its rounded shape.
- Pulling down on the list dismisses the keyboard gradually, with quick entry riding on top of it.
- Recently Completed: reopen a task completed in the last 14 days; a block ticked by mistake goes back into its day's review.
- Add a task from Siri or Shortcuts without opening the app. Say "Add a task in Daily Planner" and Siri asks for the title; the Add Task action also takes an estimate and notes. Get Backlog in Shortcuts returns your backlog, tasks marked for a day first.

### Timeline (was Today)
- Any day, not only today: swipe between days as in Calendar, or tap the ‹ › beside the title; a Today button jumps back.
- Settings is a tab of its own on iPhone and iPad, instead of a button on Today and Plan.
- Hold on empty space to make a task right there, with a title and a length; double-click on the Mac.
- Hold and drag on empty space (just drag on the Mac) to make a task that fills the range you drag, up or down; it then asks only for a title. A range that has already started gets a Done toggle, on by default once it has ended, which logs it as done with that range as its actual time ("cleaned my room 9:30–10:00"), so it isn't missed and doesn't come back in the evening review.
- Log work you've already done without dragging, for VoiceOver, Switch Control and the keyboard. On today's timeline, the Log Work Done action opens the new task on the 30 minutes up to the coming quarter hour. Time moves it 15 minutes or an hour at a time and says when it overlaps something already on the day; Length sets its end. Neither goes past the coming quarter hour. Log saves it as done, as a drag does. VoiceOver now reads what a new task did once its sheet has closed, so the sheet closing no longer cuts it off.
- A backlog bubble from the tray button at the top right: drag a task out of it onto the day or the Anytime strip.
- Timeline with a now-line, blocks sized to their length, and overlaps side by side.
- Tick, move, resize and open blocks; keyboard moves and resizes; auto-scroll at the edges; a Calendar-style grabber for short blocks on touch.
- Delete a task right from the Timeline: Delete Task in the task's detail (it asks first), in a block's menu on the Mac, in an Anytime row's menu or as a VoiceOver action. The task goes from every day it's planned. If none of its time has started yet it's deleted; if it has, it's cancelled, so that day's review still shows it. Undo brings it back with its blocks and its goal (shake, or ⌘Z on the Mac).
- Undo and redo what you do to a day, on the Timeline and in Plan: ticks, moves, new lengths, Move to Anytime and back, a move to another day, planning a task, Remove, and tasks you made or logged there. Shake, or ⌘Z and ⇧⌘Z on the Mac, where the Edit menu names what comes back. Undo leaves anything changed since alone, such as a block moved on another device or a day you've reviewed.
- Anytime strip, Move to Anytime / Move to Timeline, and a one-time hint on moving blocks. A block dragged up off the top of the timeline onto the strip becomes an anytime task.
- Apple Calendar events as read-only blocks.
- Every day runs 24 hours from the day start in Settings (6:00 to 6:00 by default), so you can plan past midnight; until the day start the Timeline stays on the evening's day, now-line included.
- Pull past the end of a day to flow into the next one, or past the top into the day before.

### Evening session (Plan)
- Plan is a short questionnaire with Back and Next: an intro ("Let's review today and plan tomorrow"), the review, planning, and your plan for tomorrow. After a missed evening it reviews yesterday and plans today.
- Review every unreviewed day in one list, with "5 of 7 done" per day: tick a forgotten task, send it to Tomorrow or the Backlog, or Drop it from its menu. Skip sends what's left to the backlog. No actual-time step: a done block's planned time counts.
- When more than one day waits for review, All to Backlog, under each past day, chooses Backlog for every task of that day you haven't decided. You see the result and can still change any of it before Next, and tonight's tasks aren't touched.
- A session left over from a task you already finished reads "· Task done" in the review and offers Tomorrow or Drop. Drop (and Skip) ends only that session: the task stays done and stays in Recently Completed.
- Tomorrow sends a task back to the backlog marked for tomorrow: planning lists it first, under For Tomorrow, and so does the Timeline's backlog bubble.
- Plan the day on the Timeline's own day view, with the capacity bar, the Anytime strip, hold to make a task, and the backlog as a drawer on iPhone and a pane on iPad and the Mac.
- Your plan: the day as a timeline or a list on a large card that expands to nearly full screen. Done ends the session.
- A morning gate opens Plan on the first launch of a day after a skipped evening.
- A capacity bar that counts calendar events; on today a task can be dropped in the past, to record something already done.
- A tap opens a block's task; its detail removes the block from the plan or moves it to Anytime.
- An evening cue on Timeline from the evening start, and a badge on Plan while days wait for review.
- Open the evening session from Shortcuts, Siri or the Action button: "Evening Session" is in the Shortcuts app with no setup, on iPhone, iPad and the Mac, and works in automations too. It does exactly what tapping the evening reminder does.
- Open the evening session from Control Center, the Lock Screen or the Action button on iPhone and iPad with the "Evening Session" control, which sits next to the Backlog one. It opens the same screen as the reminder and the shortcut.

### Goals
- A Goals tab, second in the tab bar and the sidebar: set goals for the week, the month or a whole project, and see each one's tasks done out of all on a progress bar.
- Goals nest: a weekly goal can be part of a monthly goal or a project, and a month's progress includes its weeks'.
- The weekly session: on the planning day (Sunday, or the day set in Settings, or Off) the evening session also closes the week and sets the next one's goals. Close the Week asks how each open goal ended (Achieved, Continue, Back to its parent, or Drop) under "2 of 3 goals achieved · 11 tasks done"; Goals for the Week shows the continued goals, takes new ones and suggests the monthly goals and projects with open tasks. After a missed planning day the pages stay in every session until they're done or skipped.
- Months in the weekly session: the first week that counts towards a month (the one holding most of its days) also sets the month's goals on Goals for the Month, which suggests your projects with open tasks. Close the Week then closes the earlier months' goals too, and a month that continues takes its weeks' open goals with it.
- Set a goal for a later month: New Goal offers the month and the next two, on Goals for the Month and in the Goals tab. Goals set ahead wait under Coming Up at the end of the month's page and come back with their month.
- Attach a task from its detail (the Goal row), or from the goal: Add Task captures into it, Add from Backlog ticks existing tasks in. A backlog task shows its goal under the title.
- Close a goal from its ⋯ menu: Mark as Achieved, Continue Next Week (a new goal takes the open tasks, the old one keeps what it achieved), Back to the goal it's part of, or Drop. Dropping a goal never cancels its tasks.
- Planning reads the week's goals: the backlog on Plan and the Timeline's bubble list each goal of the week with its unscheduled tasks ("Build the drone · 2 left"), after For Tomorrow and before Everything Else.
- A block on the timeline names its task's goal after the time.
- Looking back: Earlier, at the foot of the Goals tab, lists past weeks and months newest first, each with how it went ("1 of 2 goals achieved · 2 tasks done"), and opens a page with that period's goals. Closed projects follow. A continued goal links to the goal that continued it and back, and a project's detail lists the weeks that worked on it.

### First run
- Today's empty timeline shows how the app works (capture any time, plan in the evening, work from Today) until anything is planned, with Add a Task.
- Calendar access is asked for from a Show Calendar button on Today or Plan, not on launch; after a refusal Plan offers Open Settings.
- Empty states that say what goes there: a first-use Backlog, a cleared Backlog, and Plan's backlog with nothing to plan.

### Design
- An indigo accent in place of system blue, with deeper fills under white text in dark mode and Increased Contrast variants.
- One set of design tokens (colour, type scale, spacing, radius, motion) behind every screen, recorded in `DESIGN.md`.
- Block states read without colour: current is outlined, missed is an empty outlined box, done is faint with a filled check.
- Estimate chips are tinted capsules, so they read as buttons; a captured task lands in the list with a short animation.
- Today's header is compact on iPhone: an inline title with the date under it, all-day events on one line with "+2" to show the rest, and a fade where the Anytime strip is cut off. The Settings button no longer covers the title on first launch.
- On iPad, Plan's backlog pane has a header and its own quick entry.
- When Plan plans today, after a missed evening, its blocks and Anytime rows can be ticked, as on the Timeline.
- An event's details open at the height of what they show, and narrow event and block titles truncate instead of hyphenating.
- Motion is shorter and settles without overshoot; Reduce Motion cross-fades.
- On iPad, Today's title and date stay above the grid, also on an empty day.
- Review's Skip and the Backlog's Completed are words rather than symbols.
- At accessibility text sizes a backlog task's estimate goes under its title.
- Plan's empty timeline message no longer has hour lines running through it, and Delete swipes are red again.

### Settings
- Timeline hour range, evening start, and an optional evening reminder with its weekdays.
- The evening start and the weekly planning day (or Off) are the same on all your devices, through iCloud; the reminder stays per device.
- The evening reminder's line says when your notification settings will keep it from showing ("Won't show", naming the places that are off) or delay it ("May come late" while Scheduled Summary holds it and Time Sensitive notifications are off for the app), with Open System Settings to change them. The reminder and its snooze are Time Sensitive, so Scheduled Summary doesn't hold them back by default, and neither does a Focus that allows Time Sensitive notifications.
- Calendar access status and which calendars show.
- iCloud Sync says whether sync works: On, iCloud Off, iCloud Storage Full, Sign-In Needed, Not Syncing with the error's code, Waiting for Network, and what each means for your data and how to fix it. It also says that signing out of iCloud removes the synced data from the device. On the Mac it's a tab of its own.
- If iCloud's storage for the evening start and the planning day runs out of room, iCloud Sync adds an Evening & Weekly row saying those two settings aren't syncing and are saved on this device. Its iCloud Off, Restricted and Sign-In Needed lines now name them too.
- A small label at the end of Settings (at the bottom of General on the Mac) says which build you're running: the version, the commit, the branch unless it's main, and when it was built.
