# Daily Planner

A personal day planner built around one habit: review today and plan tomorrow, every evening. This file is the glossary; the product is in `docs/SPEC.md`.

## Language

**Timeline**:
The tab that shows one day at a time, today by default, and pages between days. Was called Today.
_Avoid_: Today (for the tab; today is the day), day view

**Evening session**:
The Plan tab's questionnaire: an intro, a review of today and any unreviewed past days, planning the standard day, then a look at the finished plan. After a missed evening it runs the next morning, reviewing yesterday and planning today.
_Avoid_: Evening review (that's only its second page), nightly routine

**Evening start**:
The time of day, set in Settings, from which it's the evening: the standard day is tomorrow and today can be reviewed. Any minute from 12:00 to 23:59, 18:00 by default.
_Avoid_: Evening hour, cutoff, reminder time (the optional reminder fires at it, but it exists without one)

**Standard day**:
The day the evening session plans: today before the evening start, tomorrow from it. It's applied when the app becomes active, when the evening reminder is tapped and when Settings closes, so it never changes under an open session; a new one starts the session over.
_Avoid_: Default day, planned day

**Marked for tomorrow**:
A task Review sent back to the backlog for the planned day (`Todo.preferredDay`): planning that day lists it first, under "For Tomorrow" ("For Today" in the morning). It stops counting once the task gets a block on or after that day, or the day passes.
_Avoid_: Carried over (that's the old Tomorrow, which planned a block straight away), pinned
