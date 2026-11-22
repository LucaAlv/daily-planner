# One evening start, set in Settings, drives Plan and the reminder

The time Plan turns to Tomorrow (18:00 until now) becomes a setting, the **evening start**, any minute from 12:00 to 23:59. It's used whether or not the evening reminder is on, and the reminder fires at it, so one time answers "when does my evening start?". The cost is that today can't be reviewed before it, since a day still under way isn't reviewed: pick when the evening starts, not a late nudge.

## Considered Options

- **The reminder's time replaces 18:00 only while the reminder is on.** Rejected: turning the reminder off would silently move Plan's switch back.
- **Two times, an evening start and a later reminder.** Rejected for now: it allows reviewing at 19:00 with a nudge at 21:00, but it's a second setting, and a later reminder that also stays quiet once the session is done needs a rolling schedule of one-off notifications instead of one repeating request.

## Consequences

- The setting is read from `UserDefaults`, like the hour range, and synced between devices through iCloud's key-value store (`EveningStartSync`, last write wins), since it decides from when today can be reviewed: two devices with different starts would disagree on that. A start from another device applies at the next activation, as one set in Settings does.
- A new start applies when Settings closes (or at the next activation), all at once: which side Plan opens on and whether today is reviewable change together, and a review open behind the iOS sheet isn't pulled away while the time moves.
