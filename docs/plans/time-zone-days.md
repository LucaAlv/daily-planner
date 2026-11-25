# Plan: Days that don't move with the time zone

Base: `main` @ d7217b5 · Status: **approved 2026-11-22; built on `time-zone-days`**

## Goal

The `docs/TODOS.md` → Sync item "Store days time-zone independently (before
the CloudKit switch)". Most stored days are local-midnight instants today, so
they change day when the time zone does:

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

| Where | Field | Meaning | Stored as |
| --- | --- | --- | --- |
| `Block` | `day` | the date it's planned on | local midnight |
| `Block` | `movedTo` (optional) | the date Tomorrow sent it to | local midnight |
| `DayReview` | `day` | the reviewed date | local midnight |
| `Todo` | `preferredDay` (optional) | the date the questionnaire marked it for | local midnight |
| `Goal` | `periodStart` (optional; nil for a project) | first date of the goal's week or month | **UTC noon** (`PeriodDay.stored`) |
| `PeriodPlan` | `periodStart` | first date of the planned week or month | **UTC noon** (`PeriodDay.stored`) |
| UserDefaults | `morningGateDay` (`RootView`) | the day the morning gate last fired | instant, as a `Double` |

Goal periods are already zone-independent: `PeriodDay` (`Support/GoalPeriod.swift`)
stores the Gregorian date at noon UTC and reads it back as that date's start
wherever the device is. `CalendarDay` (D1) is the same idea made a type, and
replaces `PeriodDay`.

About 120 reads of `.day` and 100 `startOfDay` calls in `DailyPlanner/`
compare or convert these; every one is a place where an instant and a date
can be mixed by mistake.

## Design

### D1: A `CalendarDay` type, stored as an `Int`

`nonisolated struct CalendarDay: Hashable, Comparable, Sendable` holding a
day number: days since 2001-01-01 in the proleptic Gregorian calendar,
computed in UTC so it never depends on a zone.

- `init(_ date: Date, calendar: Calendar = .current)`: the date `date` falls
  on in `calendar`'s **time zone**. It takes only the zone from `calendar`
  and reads year, month and day with a Gregorian calendar, as
  `PeriodDay.stored` does today; reading them from `calendar` itself would put
  a device set to the Japanese or Buddhist calendar years off. The one way in
  from an instant.
- `start(in calendar: Calendar = .current) -> Date`: its local midnight, for
  EventKit (`DayEvents.interval(of:)`) and date formatting. The one way out.
- `adding(days:)`, `distance(to:)`, `weekday`, `year`/`month`/`day`: pure
  arithmetic on the number, so no DST trap (never `+ 86400` again).
  `year`/`month`/`day` are Gregorian, for logic only; display goes through
  `start(in:)` and a formatter, so the user's calendar still shows.
- Models store `Int` attributes (`dayNumber`, `movedToNumber`, …) behind
  computed `CalendarDay` properties. Predicates use the stored `Int`s, which
  SwiftData handles well; `onDays(from:through:)` becomes `n >= a && n <= b`.
- `PeriodDay` goes; its callers use `CalendarDay`.

Considered:
- **Keep `Date`, store UTC noon for every day, as `PeriodDay` does.** No new
  type and range predicates stay, but every `Calendar.current.startOfDay(for:
  block.day)` in a zone far from UTC silently reads the wrong day. Nothing
  makes the compiler find the ~220 sites. Rejected for that; goals got away
  with it because their few sites were written for it.
- **`yyyymmdd` integers.** Readable in a store dump, but `+ 1 day` needs a
  calendar again. A day number does arithmetic and still prints readably
  through `CalendarDay.description`.
- **A Codable struct attribute.** Predicates into composite attributes are
  the least proven part of SwiftData, and this app's queries depend on day
  ranges. Rejected unless a spike shows they work on macOS 15.

### D2: Migration in the schema, before the switch

Two schema steps, so each store converts itself exactly once, with no flag
and no "not migrated" marker:

1. **V1 → V2, custom stage.** V1 is today's models exactly (rebuilt from the
   `v0.1.0` tag, a Release todo; tag first). V2 keeps the old `Date`
   attributes and adds the `Int` ones. `didMigrate` fills each `Int` from its
   `Date`:
   - local-midnight fields (`Block.day`, `Block.movedTo`, `DayReview.day`,
     `Todo.preferredDay`) with `CalendarDay(date, calendar: .current)`, the
     zone the device most likely wrote them in;
   - UTC-noon fields (`Goal.periodStart`, `PeriodPlan.periodStart`) through
     the **UTC** calendar, never the device's zone: noon UTC is already the
     next day at UTC+13 or +14 (New Zealand in summer, Kiribati), so the
     device's zone would move every goal there a day;
   - optional fields stay nil when the `Date` is nil. nil already means
     "none" for them, so a default couldn't also mean "not migrated"; doing
     the conversion inside the stage removes the need for one.
2. **V2 → V3, lightweight.** Drops the old `Date` attributes.

Changed while building: the fill moved to the start of V2 → V3. V1 → V2 is
lightweight and only adds the `Int` attributes; V2 → V3 is the custom stage,
whose `willMigrate` fills them (`DayNumberMigration.fill`, the same rules as
above) before the `Date` attributes are dropped. Filled in V1 → V2's
`didMigrate`, a crash or throw would have left a V2 store with every number at
its default, which V2 → V3 would then make permanent; now it leaves a V2 store
with its dates, and the next launch fills it again. V1 was rebuilt from `main`
at d7217b5, since the `v0.1.0` tag didn't exist yet.

Found while building: a staged migration refuses a store that matches none
of its versions, and both Mac stores were older than V1 (the Debug one
before `Block.copyID`, the Release one before goals). `StoreUpgrade` first
opens such a store with the V1 models, unversioned, as every earlier build
did, then the plan runs. Checked on copies of both stores: same counts and
days before and after; without the step the container fails to load.
A store from a newer schema matches no version either, so every store a build
with the plan opens is marked in its metadata (`StoreUpgrade.versionedKey`; a
new store on its first launch). A marked store that matches no version is
refused (`StoreUpgrade.Refusal`) and left as it was, never opened with the V1
models, which would drop its day numbers.

They go in this release: nothing has synced, so no CloudKit schema has them
yet, while a field that reaches CloudKit's production schema can never be
removed. Kept unused, they'd sit on every record for good.

Why not a launch pass with a `daysMigrated` flag in UserDefaults: it can't
read a `Date` that V2 already dropped, and on the Mac Debug and Release share
UserDefaults but not the store, so whichever build ran first would leave the
other store unconverted.

`morningGateDay` isn't in the store: it becomes a stored day number in
UserDefaults (a new key; the old `Double` is read once if present, then
removed). It's per device and not synced. Building it found a second one,
`planSessionEndedOn` (the planned day whose session ended with Done), which
moves the same way (`StoredDay`).

### D3: `DayClock.today` becomes a `CalendarDay`

`today`, `tomorrow`, Plan's planned day, the morning gate and the evening
session's target are all `CalendarDay`. `DayClock.refresh()` also runs on
`NSSystemTimeZoneDidChange` (it already does) and now compares day *and*
zone, which fixes the TODO's second half: today's date can stay the same
across a zone change while past days' grouping depended on the zone. With
dates stored as dates, that grouping no longer depends on the zone at all.
The clock also publishes the zone it read `today` in (`DayClock.timeZone`),
assigned only when it changes: Recently Completed turns a day into an instant
for its 14-day window, so it builds the window in that zone and rebuilds it
when the zone changes on the same date.

### D4: Goal periods

`GoalPeriod` computes week and month starts as `CalendarDay`s from the
planning day; month starts become `day == 1` arithmetic. `Goal.period`
still finds the period holding the stored date, so a planning day changed
since doesn't orphan the goal. The goal week's start weekday is still per
device until its Sync todo lands (see Risks).

### D5: Order of work (one PR, several commits)

1. `CalendarDay` with tests (DST days, the 2001 epoch, leap years, zones
   east and west of UTC including UTC+13/+14 and UTC−11, a Japanese and a
   Buddhist `Calendar.current`, `start(in:)` round trips).
2. `VersionedSchema` V1, V2, V3 and the migration plan; migration tests (a
   store written in one zone, opened in another; a goal written in UTC+13;
   nil optionals stay nil).
3. Models: `Block`, `DayReview`, `Todo.preferredDay`, `Goal`, `PeriodPlan`;
   predicates in `BlockScope`, review and planning code, `SyncRepair`'s
   carry-day matching. Remove `PeriodDay`. The compiler lists the sites.
4. Views, `DayClock` and the morning gate's day.
5. `docs/SPEC.md` § Data model, `CONTEXT.md` (Calendar day), ADR 0003 for D1
   and D2.

## Risks

- **Size.** It touches most model files and many views; the diff will be
  large but mechanical after step 1. Tests: every suite that builds days with
  `store.day(offset)` needs the helper to return a `CalendarDay`.
- **Migrating in the wrong zone.** A device that moved zones since writing
  its local-midnight days migrates them with today's zone, putting those days
  one off, once. Only possible for a traveller; accepted. Goal periods don't
  have this risk: they're read in UTC.
- **V1 must match the store exactly.** If the rebuilt V1 differs from the
  models that wrote the store, SwiftData won't find the source version and
  the container fails to open. Test step 2 on a copy of a real store (the
  Backup todo) before shipping.
- **The planning day** (`PlanningDay`, the goal week's start) is per device
  like the evening start was. Two devices with different planning days would
  file the same week's goals under different `periodStart`s. It has its own
  Sync todo (sync it through `EveningStartSync`, generalised to a list of
  keys) before the switch. Done: `SettingsSync`.

## Decided

1. D1: a day number, not `yyyymmdd`: arithmetic without a calendar is the
   point of the type.
2. D2: drop the old `Date` attributes in this release, through the V1 → V2 →
   V3 steps above, since CloudKit can't remove a field once it's in the
   production schema.

## Verification

- `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
  and the same on an iOS simulator. Zone cases live in the tests through
  injected `Calendar`s with fixed zones, not a `TZ` environment variable.
- Manual: with blocks on several days and goals for this week and month,
  change the Mac's time zone across the date line (to Pacific/Auckland and to
  Pacific/Pago_Pago); Today, Plan, review and goals show the same dates as
  before.
- Migration: copy a real store (the Backup todo), run the new build on the
  copy, compare each day and each goal period before and after. Then open the
  Debug and the Release store on the Mac, in either order; both convert.
