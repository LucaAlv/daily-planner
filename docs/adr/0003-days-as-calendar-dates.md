# A day is a calendar date, stored as a day number

Every day the app stores (a block's day, a review's day, a task's preferred day, a goal's period start) is a calendar date, not an instant: a `CalendarDay`, kept in the store as an `Int` day number (days since 1 January 2001, Gregorian). Before this, days were local midnights, which move to another date when the device's time zone changes. A block planned for Tuesday in Berlin showed on Monday in New York, and once CloudKit syncs, a device in another zone would show every day one off. The change landed before the CloudKit switch, while each store could still be converted on its own device.

`CalendarDay` comes in from an instant only through `init(_:calendar:)`, which reads the date in that calendar's time zone (always in the Gregorian calendar, so a device set to the Japanese calendar gets the same day), and goes out only through `start(in:)`, the local midnight for EventKit and formatting. Everything in between is arithmetic on the number, so a DST change can't shift a day. Timed blocks keep `startMinute` as a wall-clock minute of their date.

## Considered Options

- **Keep `Date`, store noon UTC on the date** (what goal periods did, through `PeriodDay`). No schema change and range predicates stay, but nothing makes the compiler find the ~220 places that compare a stored day with a local midnight, and any one of them reads the wrong day far enough from UTC.
- **`yyyymmdd` integers.** Readable in a store dump, but adding a day needs a calendar again.
- **A Codable struct attribute.** Predicates into composite attributes are the least proven part of SwiftData, and the app's fetches depend on day ranges.

## Consequences

- The store has a migration plan (`AppMigrationPlan`): V1 is the schema every store had before, V2 adds the day numbers beside the dates, and the step to V3 first fills them in from the dates (local midnights in the device's zone, goal periods in UTC), then drops the dates. Filling there, not right after V1 → V2, means a conversion cut short leaves a V2 store that still has its dates, and the next launch fills it again. V1 must never change, or older stores can't be opened. The `Date` attributes are gone before CloudKit could add them to its production schema, where fields can't be removed.
- A store older than V1 (both Mac stores were: one from before `Block.copyID`, one from before goals) matches no version, and a staged migration refuses it. `StoreUpgrade` first opens such a store with the V1 models, unversioned, which is the lightweight migration every build before did, then the plan runs. A store that already matches a version is never opened that way, which would migrate it backwards. Nor is a store from a newer schema, which matches no version either: every store a build with the plan opens is marked in its metadata (`StoreUpgrade.versionedKey`), so a marked store that matches no version is refused and left as it was, and the app stops at launch instead of dropping its days.
- Goal months are Gregorian months on every device, so their labels name the Gregorian month too, whatever the user's calendar.
- A device that moved zones since writing its days converted them in the new zone, one day off, once.
- Days kept in UserDefaults (the morning gate's, the ended session's) are day numbers too (`StoredDay`), moved from their older keys at launch.
- The calendar events cache stays keyed by the day's local midnight: a zone change moves a day's event window, so it must miss.
