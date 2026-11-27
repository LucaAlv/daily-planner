# A day runs 24 hours from its day start, and a late night belongs to the evening

Each day on the Timeline and Plan is the 24 hours from the **day start**, set in Settings (06:00 by default), so it runs on past midnight into the next morning. This replaced the timeline's hour range (start and end, 06:00–24:00), whose end stopped at midnight: someone who goes to bed after midnight couldn't plan the last part of their evening. A block after midnight stays on the evening's day, with a `startMinute` of 1440 or more (00:30 is 1470), and is ticked, counted and reviewed with that day. Since the 24-hour days follow on from each other, every moment is on exactly one page.

The Timeline's today follows the same rule (`DayClock.timelineToday`): until the day start, now still belongs to the day before, so at 00:30 the Timeline stays on the evening's day, with the now-line in its late hours. Plan, Review, the morning gate and the reminders keep turning at midnight (`DayClock.today`).

## Considered Options

- **Store a late block on its calendar date** (Wednesday 00:30), and draw the next date's early hours on the evening's page. Rejected: no schema change and `startMinute` stays below 1440, but the block would be reviewed and counted with the next day, and planning that day would show it on a page that starts at 06:00 without it.
- **Let the whole app turn at the day start**, Plan and Review included. Rejected for now: it fits a late night best (at 00:30 the evening session would still review the evening's day), but it moves every day-dependent rule — the morning gate, the standard day, the evening reminder, Recently Completed's window — for one setting.
- **Keep an end hour, allowed past 24.** Rejected: two pages could then show the same hours, and a block placed in them would show on one page and not the other.

## Consequences

- `startMinute` runs up to `TimelineHours.latestMinute` (the end of the day after, for a 23:00 day start), and blocks move, resize and get planned up to there; `BlockDrag`'s bounds keep them within the day drawn. No schema change: the field was already an `Int`.
- Calendar events for a day come from every date its hours touch, counted from the day's midnight like blocks. The all-day row stays the date's own: the next date's all-day events don't show in the night before it.
- A block stored before the change, or under another day start, may fall outside the day's hours: the timeline widens to show it, as it did before for blocks outside the hour range.
- The day start is per device in `UserDefaults`, like the hour range was. The old end hour is read once more, by `WorkingHours.migrate`.
- After midnight with the evening session skipped, the app still opens on Plan's morning catch-up, which reviews the evening's day while its late blocks may still be under way.
- Pulling past either end of a day flows into the next one (`DayFlow`), so the days read on as one timeline while each stays a page.
