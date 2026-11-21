# Daily Planner

A personal day planner built around one habit: review today and plan tomorrow, every evening. This file is the glossary; the product is in `docs/SPEC.md`.

## Language

**Timeline**:
The tab that shows one day at a time, today by default, and pages between days. Was called Today.
_Avoid_: Today (for the tab; today is the day), day view

**Evening session**:
The evening walkthrough: review today and any unreviewed past days, carrying what's left to tomorrow, then plan tomorrow.
_Avoid_: Evening review (that's only its first step), nightly routine

**Evening start**:
The time of day, set in Settings, from which it's the evening: Plan's standard day is tomorrow and today can be reviewed. Any minute from 12:00 to 23:59, 18:00 by default.
_Avoid_: Evening hour, cutoff, reminder time (the optional reminder fires at it, but it exists without one)

**Standard day**:
The day the Plan tab plans by default: today before the evening start, tomorrow from it. A side picked by hand survives until the standard day changes.
_Avoid_: Default day, planned day (that's the day actually shown, which may differ from the standard one)
