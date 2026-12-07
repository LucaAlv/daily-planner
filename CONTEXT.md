# Daily Planner

A personal day planner built around one habit: review today and plan tomorrow, every evening. This file is the glossary; the product is in `docs/SPEC.md`.

## Language

**Day**:
A calendar date, such as Tuesday 24 November, the same in every time zone: the day a block is planned on, the day a review covers, the first day of a goal's week. Stored as a `CalendarDay`. Instants (when a task was completed, when a review was finished) are times, not days, and are read in the device's zone.
_Avoid_: Start of day, midnight (those are instants, and change with the zone)

**Timeline**:
The tab that shows one day at a time, today by default, and pages between days. Was called Today. Its today is the day whose 24 hours hold now (see **Day start**), so at 00:30 it still shows the evening's day. Pulling past either end of a day flows into the day before or after.
_Avoid_: Today (for the tab; today is the day), day view

**Day start**:
The hour, set in Settings, at which each day on the Timeline and Plan begins: 06:00 by default. A day runs the 24 hours from it, into the next morning, so a block at 00:30 belongs to the evening before (its `startMinute` is 1470). Per device. Plan, Review and the reminders still turn at midnight.
_Avoid_: Hour range, visible hours (there's no end to set; a day is always 24 hours), cutoff

**Evening session**:
The Plan tab's questionnaire: an intro, a review of today and any unreviewed past days, planning the standard day, then a look at the finished plan. After a missed evening it runs the next morning, reviewing yesterday and planning today. While the weekly session is due it has two or three more pages.
_Avoid_: Evening review (that's only its second page), nightly routine

**Evening start**:
The time of day, set in Settings, from which it's the evening: the standard day is tomorrow and today can be reviewed. Any minute from 12:00 to 23:59, 18:00 by default. The same on every device (synced through iCloud).
_Avoid_: Evening hour, cutoff, reminder time (the optional reminder fires at it, but it exists without one)

**Working hours**:
The hours of the day, set in Settings, in which the capacity bar counts free time: 09:00–18:00 by default, within the day's 24 hours from the **day start** (the next morning's, on a day that starts after work ends). Per device.
_Avoid_: Capacity hours, office hours, visible hours

**Standard day**:
The day the evening session plans: today before the evening start, tomorrow from it. It's applied when the app becomes active, when the evening session is opened from the reminder, the Open Evening Session shortcut or the Evening Session control, and when Settings closes, so it never changes under an open session; a new one starts the session over.
_Avoid_: Default day, planned day

**Marked for tomorrow**:
A task Review sent back to the backlog for the planned day (`Todo.preferredDay`): planning that day lists it first, under "For Tomorrow" ("For Today" in the morning). It stops counting once the task gets a block on or after that day, or the day passes.
_Avoid_: Carried over (that's the old Tomorrow, which planned a block straight away), pinned

**Effort**:
Time recorded on a block that wasn't finished: Worked on It in the evening review keeps the block's planned length when it goes to Tomorrow or the backlog. It counts toward estimate accuracy once the task is finished, on its last done block, as actual time only.
_Avoid_: Actual time (that's a done block's), progress, time spent

**Checklist template**:
A named list of checklist items, such as Trip home, that a task's Templates menu adds to its checklist in one go, unticked and skipping items the checklist already has. The items are copied: changing or deleting the template later leaves those checklists as they were. Made from a task's checklist (Save as Template) or in Settings, where they are changed and deleted. Synced through iCloud, like tasks, but its items as one list: edited on two devices before they sync, it keeps one device's list and the other's edits are lost. Two made with one name, one on each device, become one after sync: the older, with the items only the newer had added at the end. The newer is deleted, so what a third device changes in it before that deletion reaches it is lost, and an open editor for it closes.
_Avoid_: Preset, checklist (alone; that's a task's own list), linked list

**Goal**:
An outcome to reach, holding the tasks that get it there, with a horizon. Goals nest under goals of a longer horizon. A task has at most one goal, the most specific.
_Avoid_: Objective, target, milestone

**Horizon**:
How far a goal looks: a week, a month, or a project.
_Avoid_: Scope, timeframe, level

**Project**:
A goal with no end date. Not a separate kind of thing: weekly and monthly goals can be part of one.
_Avoid_: Area (an area never ends and isn't a goal), epic

**Planning day**:
The weekday on which the week's goals are set, Sunday by default. The weekly session can be turned off; the planning day stays, since the goal week runs from it. Both are the same on every device (synced through iCloud).
_Avoid_: Weekly day, review day

**Weekly session**:
The evening session's extra pages, Close the Week, Goals for the Month and Goals for the Week, between Review and Plan. Due while the goal week of the standard day hasn't been planned: from the planning day's evening, when that's the week starting tomorrow, until the pages are finished or skipped. Goals for the Month shows only while the week's month hasn't been planned either: a week counts towards the month holding its fourth day.
_Avoid_: Weekly review (it's part of the evening session, not a second ritual), week planning

**Goal week**:
The seven days from the day after the planning day through the planning day: Monday to Sunday by default. It follows the planning day, not the locale's first weekday.
_Avoid_: Calendar week, week (alone, where the two could differ)

**Continue**:
Closing a goal that wasn't finished by making a new goal for the next week or month, which takes its open tasks. The old goal keeps its finished ones.
_Avoid_: Carry over (retired with the old Tomorrow), roll over, extend
