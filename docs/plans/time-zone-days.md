# Plan: Days that don't move with the time zone

Base: `main` @ 40bb713 · Status: **draft, for review before any code**

## Goal

The `docs/TODOS.md` → Sync item "Store days time-zone independently (before
the CloudKit switch)". Every stored day is a local-midnight instant today, so
it changes day when the time zone does:

- A block planned for Tuesday in Berlin (stored as Mon 23:00 UTC) shows on
  Monday after a flight to New York, and its day's review moves with it.
- Once two devices sync, a device in another zone (or one whose zone setting
  is wrong) shows every planned day one day off.

A day in this app is a **calendar date** ("Tuesday 24 Nov"), not an instant:
it should read the same in every zone. It has to change before the switch,
because now each device's store is its own and can be migrated alone; after
the switch an old build and a new one would disagree on every synced day.

### Not in this slice

- Instants stay instants: `createdAt`, `completedAt`, `cancelledAt`,
  `reviewedAt`, `plannedAt`, `closedAt`. Grouping them into days (Recently
  Completed, a goal's history) keeps using the current zone.
- Timed blocks keep `startMinute` as a wall-clock minute of their date, so a
  9:00 block stays at 9:00 in the new zone. That's the floating-time choice
  most planners make; calendar events (real instants) shift against it.

## Stored days today

| Model | Field | Meaning |
| --- | --- | --- |
| `Block` | `day` | the date it's planned on |
| `Block` | `movedTo` | the date Tomorrow sent it to |
| `DayReview` | `day` | the reviewed date |
| `Todo` | `preferredDay` | the date the questionnaire marked it for |
| `Goal` | `periodStart` | first date of the goal's week or month (`PeriodDay.stored`) |
| `PeriodPlan` | `periodStart` | first date of the planned week or month |

About 120 reads of `.day` and 100 `startOfDay` calls in `DailyPlanner/`
compare or convert these; every one is a place where an instant and a date
can be mixed by mistake.

## Design

### D1: A `CalendarDay` type, stored as an `Int` (recommended)

`nonisolated struct CalendarDay: Hashable, Comparable, Sendable` holding a
day number: days since 2001-01-01 in the proleptic Gregorian calendar,
computed in UTC so it never depends on a zone.

- `init(_ date: Date, calendar: Calendar = .current)`: the date `date` falls
  on in `calendar`'s zone. The one way in from an instant.
- `start(in calendar: Calendar = .current) -> Date`: its local midnight, for
  EventKit (`DayEvents.interval(of:)`) and date formatting. The one way out.
- `adding(days:)`, `distance(to:)`, `weekday`, `year`/`month`/`day`: pure
  arithmetic on the number, so no DST trap (never `+ 86400` again).
- Models store `Int` attributes (`dayNumber`, `movedToNumber`, …) behind
  computed `CalendarDay` properties. Predicates compare `Int`s, which SwiftData
  handles well; `onDays(from:through:)` becomes `n >= a && n <= b`.

Considered:
- **Keep `Date`, store UTC midnight.** No schema change and range predicates
  stay, but every `Calendar.current.startOfDay(for: block.day)` west of UTC
  silently reads the day before. Nothing makes the compiler find the ~220
  sites. Rejected for that.
- **`yyyymmdd` integers.** Readable in a store dump, but `+ 1 day` needs a
  calendar again. A day number does arithmetic and still prints readably
  through `CalendarDay.description`.
- **A Codable struct attribute.** Predicates into composite attributes are
  the least proven part of SwiftData, and this app's queries depend on day
  ranges. Rejected unless a spike shows they work on macOS 15.

### D2: Migration on each device, before the switch

New `Int` attributes are additive, so SwiftData's lightweight migration adds
them (default `Int.min`, "not migrated"). A one-time pass at launch fills each
from its old `Date` with `Calendar.current`, the zone the device most likely
wrote it in, saves, and records `daysMigrated` in `UserDefaults`. Rows synced
later always carry the number.

Then the old `Date` attributes go in the same release (Open question 2):
nothing has synced, so no CloudKit schema has them yet. Removing them is the
schema's last non-additive change before production, which needs a
`VersionedSchema` V1 → V2 with a custom stage: tag `v0.1.0` first (already a
Release todo).

### D3: `DayClock.today` becomes a `CalendarDay`

`today`, `tomorrow`, Plan's planned day, the morning gate and the evening
session's target are all `CalendarDay`. `DayClock.refresh()` also runs on
`NSSystemTimeZoneDidChange` (it already does) and now compares day *and*
zone, which fixes the TODO's second half: today's date can stay the same
across a zone change while past days' grouping depended on the zone. With
dates stored as dates, that grouping no longer depends on the zone at all.

### D4: Goal periods

`PeriodDay.stored` and `GoalPeriod` compute week and month starts as
`CalendarDay`s from the planning day; month starts become `day == 1`
arithmetic. The goal week's start weekday is still per device (see Risks).

### D5: Order of work (one PR, several commits)

1. `CalendarDay` with tests (DST days, the 2001 epoch, leap years, a zone
   east and west of UTC, `start(in:)` round trips).
2. Models: `Block`, `DayReview`, `Todo.preferredDay`, `Goal`, `PeriodPlan`;
   predicates in `BlockScope`, review and planning code. The compiler lists
   the sites.
3. Migration pass and its tests (a store written in one zone, read in another).
4. Views and `DayClock`.
5. `docs/SPEC.md` § Data model, `CONTEXT.md` (Calendar day), ADR 0003 for D1.

## Risks

- **Size.** It touches most model files and many views; the diff will be
  large but mechanical after step 1. Tests: every suite that builds days with
  `store.day(offset)` needs the helper to return a `CalendarDay`.
- **Migrating in the wrong zone.** A device that moved zones since writing
  its data migrates with today's zone, putting those days one off, once. Only
  possible for a traveller; accepted.
- **The planning day** (`PlanningDay`, the goal week's start) is per device
  like the evening start was. Two devices with different planning days would
  file the same week's goals under different `periodStart`s. It should sync
  through the same key-value store as the evening start (`EveningStartSync`
  generalised to a list of keys) before the switch; new Sync todo.

## Open questions

1. D1: day number (recommended) or `yyyymmdd`?
2. D2: drop the old `Date` attributes in this release (recommended, needs the
   V1/V2 schema), or keep them unused until a later cleanup?

## Verification

- `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
  and the same on an iOS simulator with `TZ` set east and west of UTC.
- Manual: with blocks on several days, change the Mac's time zone across the
  date line; Today, Plan, review and goals show the same dates as before.
- Migration: copy a real store (the Backup todo), run the new build on the
  copy, compare each day before and after.
