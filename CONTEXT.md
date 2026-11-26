# Daily Planner

A personal day planner built around one habit: review today and plan tomorrow, every evening. This file is the glossary; the product is in `docs/SPEC.md`.

## Language

**Day**:
A calendar date, such as Tuesday 24 November, the same in every time zone: the day a block is planned on, the day a review covers, the first day of a goal's week. Stored as a `CalendarDay`. Instants (when a task was completed, when a review was finished) are times, not days, and are read in the device's zone.
_Avoid_: Start of day, midnight (those are instants, and change with the zone)

**Timeline**:
The tab that shows one day at a time, today by default, and pages between days. Was called Today.
_Avoid_: Today (for the tab; today is the day), day view

**Evening session**:
The Plan tab's questionnaire: an intro, a review of today and any unreviewed past days, planning the standard day, then a look at the finished plan. After a missed evening it runs the next morning, reviewing yesterday and planning today. While the weekly session is due it has two or three more pages.
_Avoid_: Evening review (that's only its second page), nightly routine

**Evening start**:
The time of day, set in Settings, from which it's the evening: the standard day is tomorrow and today can be reviewed. Any minute from 12:00 to 23:59, 18:00 by default. The same on every device (synced through iCloud).
_Avoid_: Evening hour, cutoff, reminder time (the optional reminder fires at it, but it exists without one)

**Working hours**:
The hours of the day, set in Settings, in which the capacity bar counts free time: 09:00–18:00 by default, and only as far as the timeline's hours show them. Apart from the timeline's hour range, which can be wider. Per device.
_Avoid_: Capacity hours, office hours, visible hours (those are the timeline's)

**Standard day**:
The day the evening session plans: today before the evening start, tomorrow from it. It's applied when the app becomes active, when the evening reminder is tapped and when Settings closes, so it never changes under an open session; a new one starts the session over.
_Avoid_: Default day, planned day

**Marked for tomorrow**:
A task Review sent back to the backlog for the planned day (`Todo.preferredDay`): planning that day lists it first, under "For Tomorrow" ("For Today" in the morning). It stops counting once the task gets a block on or after that day, or the day passes.
_Avoid_: Carried over (that's the old Tomorrow, which planned a block straight away), pinned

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
