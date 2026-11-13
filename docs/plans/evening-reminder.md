# Plan: Evening reminder, and the evening start

Branch: `claude/evening-reminder-804e0b` · Base: `main` @ 9d97e15 (calendar settings, #38)

**Status (2026-11-13): planned, waiting for approval.** D1–D6 are
recommendations put to the user (see "Open questions"). No code has changed.

## Goal

One todo from `docs/TODOS.md` › Settings:

> Evening reminder (off by default): daily notification at a chosen time that
> opens the evening session. Its hour can replace `PlanDay.eveningHour` (18:00)

What `docs/SPEC.md` says now:

- Settings: "**Evening reminder** (off by default): a daily notification at a
  time you choose. It opens the evening session."
- Step 2: "A Today · Tomorrow switch picks the day: Today before 18:00,
  Tomorrow from 18:00, or either by hand. Review covers the unreviewed past
  days, plus today when Tomorrow is chosen from 18:00."
- Tech stack: "**UserNotifications** for the evening reminder."

What #37 left for this slice: `PlanDay.eveningHour = 18` is "a constant until
the evening reminder gives the hour a setting" (plan-today D3), and three
things read it through `PlanDay.standard`:

- `RootView.activate()`: which side the Plan tab opens on (plan-today D3).
- `PlanStep`: whether today is reviewed when P is tomorrow (plan-today D2, as
  changed after the #37 review: only from the evening hour).
- The morning gate, indirectly: it opens Plan, and Plan's side follows the
  standard day (plan-today D6).

### Not in this slice (stay unchecked or become todos)

- **Notification actions** such as Snooze, and a badge with the unreviewed
  count.
- **Offering the reminder from the Plan tab**, for example after the first
  finished evening session. Off by default and only in Settings, it's easy to
  miss. Add later if it is.
- **Time Sensitive delivery.** It needs an entitlement, which needs the Apple
  Developer account (R6).
- **Syncing the setting** (D8).
- **A morning "Skip to Plan" still hides review in the evening.** The skip
  lasts until midnight (`PlanView.skippedReviewOn`). The reminder's tap clears
  it (D3), but opening the app normally at 21:00 still lands on planning with
  "Review (n)". Add a todo: "End a review skip at the evening start".

## Constraints from the repo

- **Tests are hostless.** `DailyPlannerTests` compiles only `Models` and
  `Support`, which stay Foundation-only (`CalendarAccess` is the model:
  Foundation in Support, the framework mapping in `Services`). In a hostless
  bundle `UNUserNotificationCenter.current()` has no app to belong to, so
  nothing in Support may touch it.
- **Settings are per device in `UserDefaults`.** `TimelineHours` and
  `CalendarSelection` both are, with keys defined in Support, read through
  `@AppStorage` so previews can use their own suite.
- **Settings' places:** the Mac's Settings window with General and Calendars
  tabs (⌘,), and on iPhone and iPad a sheet from the gear on Today and Plan.
  `SettingsSheet` inherits `RootView`'s environment; the Mac `Settings` scene
  gets its own `.environment(…)` in `DailyPlannerApp`.
- **Activation:** `RootView.activate()` runs on `scenePhase == .active` and,
  on the Mac, on `NSApplication.didBecomeActiveNotification`, since the Mac's
  scene phase doesn't change on an app switch. `CalendarEventStore` observes
  the Mac notification itself.
- **Window routing exists for ⌘N:** `NewTaskRoute` (Support, generic, tested)
  picks the window, `HostWindow` knows each `RootView`'s window, and
  `NewTaskCommands.newTaskInNextWindow` hands ⌘N to a window it had to open.
- **macOS 15 and iOS 26.** Everything used exists there:
  `UNCalendarNotificationTrigger`, `UNNotificationResponse.targetScene`,
  `UIApplication.openNotificationSettingsURLString` (iOS 15.4), and a
  `DatePicker` with `.hourAndMinute` and a range.
- **The Mac app has no development team.** `project.yml` sets no
  `DEVELOPMENT_TEAM`, so the Mac build is signed to run locally (R1).
- **Swift 6, `MainActor` by default.** `UNUserNotificationCenterDelegate`'s
  methods are called off the main actor (E6).

## Decisions

D1–D6 are open questions, with the recommendation written as the decision.
D7–D10 follow from them.

- **D1: One time, the evening start, serves Plan and the reminder.** The time
  you pick in Settings is when your evening starts:
  - Plan's standard day turns to tomorrow (it was 18:00).
  - Today becomes reviewable when P is tomorrow.
  - With the reminder on, the notification fires.

  It replaces `PlanDay.eveningHour` **whether or not the reminder is on**, and
  defaults to 18:00, so nothing changes until you change it.
  - Cost: today can't be reviewed before that time, because of the #37 rule
    that a day still under way isn't reviewed. Pick when your evening starts,
    not a late nudge.
  - Rejected: the reminder's time replaces 18:00 only while the reminder is
    on. Turning the reminder off would silently move Plan's switch back.
  - Rejected for now: two times, an evening start and a later reminder (no
    earlier than the start). It allows reviewing at 19:00 with a nudge at
    21:00, but it's a second setting, and the reminder would then need to skip
    days already reviewed, which needs the rolling schedule rejected in D5.
    This is the alternative in Q1.

- **D2: Any minute from 12:00 to 23:59, with a time picker.** A `DatePicker`
  with `.hourAndMinute`, limited to that range, stored as minutes after
  midnight. A stored value out of range (corrupt or hand-edited) reads as
  18:00, as `TimelineHours` falls back to its default.
  - Not after midnight: the time is also the instant Plan turns to tomorrow,
    and an evening starting at 00:30 would make Plan open on tomorrow all day.
    plan-today D4 rejected a late-night cutoff for the same reason.
  - Not before noon: an evening start in the morning would fight the morning
    gate. Noon also keeps the picker clear of DST gaps, which fall at night.
  - Rejected: whole hours in a `Picker`, like the Timeline section. It matches
    that section, but 21:30 is an ordinary reminder time.

- **D3: A tap opens the Plan tab on its standard day, review first.**
  - It selects Plan and sets P to the standard day for the moment of the tap,
    even over a side picked by hand. It records that day as applied, so the
    next activation doesn't undo it.
  - It clears today's "Skip to Plan", so review shows first when any day is
    waiting.
  - At reminder time the standard day is tomorrow (D1), so a tap runs the
    evening session as it is now: review today and any skipped days, carry to
    tomorrow, then plan tomorrow.
  - A reminder left in Notification Center and tapped the next morning gets
    that morning's standard day, today: review yesterday, carry to today, plan
    today. That's what the morning gate does. Never "the day after the
    reminder", which by then is the day after tomorrow.
  - It doesn't touch `morningGateDay`. If the gate is due on the same
    activation, both select Plan, in either order.
  - A sheet that's up stays up, and the tab changes behind it (R5).

- **D4: Changing the time takes effect at once.** Everything that reads the
  standard day follows:
  - **Plan's switch.** Each open window re-resolves P as an activation does,
    so P follows only if the standard day changed (plan-today D3). At 19:00,
    moving the start from 18:00 to 21:00 makes the standard day today, and P
    flips from Tomorrow to Today. A side picked by hand that the change doesn't
    affect stays. A review open behind the iOS sheet loses its carry-over
    choices when P flips, as it does at the 18:00 flip now.
  - **Review.** Today is offered from the new time.
  - **The morning gate.** When it fires doesn't change: the first activation
    on a calendar day with a past day unreviewed, which doesn't involve the
    evening. What it opens follows the new time: before the evening start,
    review past days and plan today; after it, the evening session.
  - **The reminder** is rescheduled at the new time.

- **D5: The reminder fires every day. It never skips.** Under D1, today can't
  be reviewed before the reminder fires, so "already reviewed" can't happen.
  A tomorrow that's already planned isn't a finished session either: today
  still needs its review. So:
  - One repeating request (`UNCalendarNotificationTrigger` on hour and minute,
    `repeats: true`), on the device's wall clock: it follows DST and time zone
    changes, and fires whether or not the app is running.
  - Delivered reminders are removed whenever the app becomes active. Once
    you're in the app, a leftover one only invites a stale tap.
  - With the app in front, it still shows as a banner with sound, since Plan
    never flips mid-use. Tapping it opens the session.
  - Rejected: a rolling window of one-off requests (say 14 days), refreshed on
    every activation and finished review, which could skip reviewed or
    planned days. Under D1 there's nothing to skip, and it stops after 14 days
    without a launch. It's what Q1's alternative would need.

- **D6: Permission is asked when you turn the reminder on, never at launch.**
  Alert and sound; no badge, not provisional.

  | State | Reminder toggle | Footer adds | Button |
  | --- | --- | --- | --- |
  | Not asked | Off, enabled. Turning it on shows the system prompt: Allow turns it on; Don't Allow leaves it off, and the state becomes Denied | — | — |
  | Allowed (also provisional, ephemeral) | Your choice | — | — |
  | Denied | Off, disabled | "Notifications are off for Daily Planner. Turn them on in System Settings to get the reminder." | Open System Settings |

  - The choice is kept while notifications are denied. Turn them back on in
    System Settings and the reminder comes back at the next activation, and
    the toggle shows On again.
  - No status row, unlike Calendar Events: there's one thing to allow, and
    the toggle shows it.
  - The time picker always works, since it's also the evening start (D1).
  - Open System Settings goes to the app's notification page on iOS
    (`UIApplication.openNotificationSettingsURLString`) and to Notifications in
    System Settings on the Mac, at the app if the `id=` parameter works (R7).

- **D7: Settings layout.** A section "Evening Session", below Timeline:
  - **Starts**: the time picker, 18:00.
  - **Reminder**: a toggle, off.
  - Footer: "From this time, Plan opens on Tomorrow and reviews today. The
    reminder is a daily notification at this time that opens Plan." When
    notifications are denied, D6's sentence follows, and the button sits in
    the section.

  On the Mac it's in the General tab. On iPhone and iPad it's in the sheet,
  between Timeline and Calendar Events.

- **D8: Per device, like the hour range and the calendar choices.** Stored in
  `UserDefaults`, not synced. Once CloudKit syncs the data, each device keeps
  its own evening start (it only decides which side Plan opens on) and fires
  the reminder only where it's turned on. Turn it on on the device you want
  to be nudged on. Rejected: syncing it, which would ring every device at once.

- **D9: The notification.** Title "Evening Session", body "Review today and
  plan tomorrow.", default sound. No actions.

- **D10: Mac and iOS differences.**
  - **Settings:** the General tab on the Mac, the sheet on iPhone and iPad (D7).
  - **Activation** (re-reading permission, rescheduling, removing delivered
    reminders): from the App's `scenePhase` on iOS, and from the service's own
    `didBecomeActiveNotification` observer on the Mac, as `CalendarEventStore`
    does.
  - **Which window a tap opens in** (E4):
    - iPhone: its one window.
    - iPad: the window of the response's `targetScene`, else the first main
      window.
    - Mac: the key main window; else the frontmost main window, raised (and
      un-minimised); else a new main window. A sheet over the window doesn't
      stop it, unlike ⌘N, which beeps: the tab changes behind the sheet.
  - **Open System Settings** targets differ (D6).
  - **Signing:** the Mac may not get notifications at all until the developer
    account exists (R1).
  - **On both,** the reminder fires with the app closed, and a tap launches it.

### Engineering decisions (not product calls)

- **E1: The rules live in Support, so hostless tests reach them.**
  - New `Support/EveningTime.swift`: `minute` (after midnight), `default`
    (18:00), `range` (12:00…23:59), an init that falls back to the default,
    `isEvening(now:calendar:)`, `hour` and `minuteOfHour` for the trigger, and
    `date(on:calendar:)` and `init(date:calendar:)` for the picker's `Date`
    binding. Also the key: `"eveningStartMinute"`.
  - `PlanDay`: `eveningHour` goes. `standard(now:evening:calendar:)` and
    `resolved(current:lastStandard:now:evening:calendar:)` take an
    `EveningTime` with no default, so no caller keeps 18:00 by accident.
  - `PlanStep(…, evening:)`.
  - New `Support/NotificationAccess.swift`: `notDetermined`, `allowed`,
    `denied`, and what Settings shows for each: whether the toggle is enabled,
    the footer sentence, the button (D6). The service maps
    `UNAuthorizationStatus` onto it.
  - New `Support/EveningReminderRequest.swift`: the identifier and category
    (`"evening-reminder"`), title and body (D9), hour and minute, and
    `wanted(isOn:access:evening:) -> EveningReminderRequest?`: a request only
    when the reminder is on and notifications are allowed. Also the key
    `"eveningReminderOn"`.
  - New `Support/EveningSessionRoute.swift`: which window a tap opens in,
    generic over the window type like `NewTaskRoute`, so it's tested without
    AppKit or UIKit (E4).
- **E2: `Services/EveningReminder.swift`**, app-lifetime and `@Observable`
  like `CalendarEventStore`, and the notification center's delegate.
  - `access: NotificationAccess`, read at launch, on each activation and after
    the prompt.
  - `turnOn() async -> Bool`: prompts when not asked yet, and says whether
    notifications are allowed.
  - `reconcile()`: reads the two keys and adds the wanted request (adding one
    with the same identifier replaces it) or removes the pending one. It runs
    on activation and after every Settings change. It doesn't read the
    pending requests first: re-adding the same repeating request changes
    nothing.
  - Removes delivered reminders on activation (D5).
  - `willPresent` returns banner, list and sound for the reminder (D5).
    `didReceive` routes a reminder tap (E4). Both match on the category, so a
    test push from `simctl` with that category takes the same path.
  - Set as the delegate in `DailyPlannerApp.init`, before launch finishes, so a
    tap that launches the app is delivered.
  - A stub without a notification center, `EveningReminder(fixedAccess:)`, for
    previews, like `CalendarEventStore(fixedEvents:)`.
- **E3: Who stores what.** Settings reads and writes both values through
  `@AppStorage`, so previews keep their own suite, and calls
  `reminder.reconcile()` after each change. The toggle shows
  `isOn && access == .allowed`. Turning it on awaits `turnOn()` and stores
  `true` only if that returns `true`. `RootView` and `PlanView` read the
  evening start through `@AppStorage` too, so a change redraws them (D4).
- **E4: A tap reaches one window, the way ⌘N does.** The service picks the
  window with `EveningSessionRoute` and posts `.openEveningSession` with it as
  the object. Each `RootView` already listens for `.newTask` and acts only
  when its `HostWindow` matches; the new name works the same. If no main
  window exists yet (a tap that launched the app, or the Mac with every window
  closed), it sets `eveningSessionInNextWindow`, and the next `RootView` takes
  it when it appears, as with `newTaskInNextWindow`. On the Mac it also opens a
  window when none is open after launch, sharing `NewTaskCommands`'
  `mainWindows` and `openMainWindow()`. `RootView.openEveningSession()`
  refreshes the clock, then sets the tab, P and the applied standard day
  (D3), so it commutes with `activate()`.
- **E5: Un-skipping review.** `PlanView` gets `eveningSessionRequest: Int`,
  which `RootView` increments on each tap. `onChange` clears
  `skippedReviewOn`. Rejected: lifting `skippedReviewOn` into `RootView`, a
  bigger change to a file the other batches touch.
- **E6: Swift 6.** The delegate methods are `nonisolated` async. They read
  only Sendable values from the response (the category identifier, the target
  scene's identifier) and hop to the main actor with those.
  `UNNotificationResponse` doesn't cross.
- **E7: No `project.yml` change.** Local notifications need no entitlement and
  no usage string on either platform. New files need `xcodegen generate`.

## Design

### Data flow

```
DailyPlannerApp.init ── UNUserNotificationCenter.delegate = EveningReminder
   │
   ├─ activation ─► reminder.refresh(): access, reconcile(), remove delivered
   │
   ├─ Settings › Evening Session
   │     Starts ── @AppStorage eveningStartMinute ──► reconcile()
   │     Reminder ─ turnOn()? ─ @AppStorage eveningReminderOn ──► reconcile()
   │
   ├─ 21:30 ─► system shows "Evening Session"  (app running or not)
   │
   └─ tap ─► didReceive (category "evening-reminder")
               └─ EveningSessionRoute → post .openEveningSession(window)
                    or eveningSessionInNextWindow
                        └─ RootView.openEveningSession()
                             selection = .plan
                             planDay = appliedStandard = PlanDay.standard(now, evening)
                             eveningSessionRequest += 1 ─► PlanView: skippedReviewOn = nil

RootView ── activate() / onChange(evening) ─► PlanDay.resolved(…, evening)
PlanView ── PlanStep(…, evening) ─► today reviewable from the evening start
```

### Files

| File | Change |
| --- | --- |
| `Support/EveningTime.swift` | New (E1) |
| `Support/NotificationAccess.swift` | New: states and what Settings shows (D6) |
| `Support/EveningReminderRequest.swift` | New: the wanted request, identifiers, text (D5, D9) |
| `Support/EveningSessionRoute.swift` | New: which window a tap opens in (D10, E4) |
| `Support/PlanDay.swift` | `eveningHour` → an `evening:` parameter (D1) |
| `Models/PlanStep.swift` | `evening:` parameter |
| `Services/EveningReminder.swift` | New: permission, scheduling, delegate, tap routing (E2, E4) |
| `DailyPlannerApp.swift` | Creates the service, sets the delegate in `init`, refreshes it on activation, puts it in both scenes' environments |
| `Views/SettingsView.swift` | `EveningSettingsSection` in General and in the sheet; previews: default, 21:30 with the reminder on, denied (D7) |
| `Views/RootView.swift` | Reads the evening start; re-resolves P on a change (D4); `.openEveningSession` and the next-window flag (D3, E4) |
| `Views/PlanView.swift` | Passes the evening start to `PlanStep`; `eveningSessionRequest` (E5); previews pass it |
| `Views/NewTaskCommands.swift` | `mainWindows` and `openMainWindow()` become shared, for the Mac tap |
| `DailyPlannerTests/EveningTimeTests.swift`, `NotificationAccessTests.swift`, `EveningReminderRequestTests.swift`, `EveningSessionRouteTests.swift` | New (see Tests) |
| `DailyPlannerTests/PlanDayTests.swift`, `PlanStepTests.swift` | Pass the evening; new cases |
| `docs/SPEC.md`, `docs/TODOS.md` | See "Docs" |

### Local changes in files other batches also touch

- **`Views/PlanView.swift`:** one `@AppStorage`, one argument to `PlanStep`,
  one init parameter and one `onChange`. Preview helpers pass the evening.
- **`Views/RootView.swift`:** one `@AppStorage`, one `onChange`, one
  `onReceive`, the next-window check beside the ⌘N one, and the `evening:`
  argument in `activate()`.
- **`Views/SettingsView.swift`:** one new section and its line in each
  platform's form. The calendar-on-Plan batch may reword the Calendars
  footer; that's a different section.
- **`DailyPlannerApp.swift`:** one `@State`, two lines in `init`, one line in
  the activation handler, one `.environment` per scene.

## Steps

One PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS
test build on any `DailyPlanner/**` change.

1. **Spike, not committed.** On the Mac, a scratch build signed the way the
   app is now requests permission and fires a reminder a minute ahead. On the
   iOS simulator, `xcrun simctl push` with the category reaches `didReceive`
   from a cold launch. If the Mac refuses (R1), stop and ask: ship the Mac
   showing why in Settings, or wait for the developer account.
2. **Support and tests, test first.** `EveningTime`, the `PlanDay` and
   `PlanStep` parameter, `NotificationAccess`, `EveningReminderRequest`,
   `EveningSessionRoute`. `RootView` and `PlanView` pass the stored evening
   start, which reads 18:00 until Settings writes it, so behaviour doesn't
   change. Commit.
3. **The service and the app.** `EveningReminder`, the delegate in `init`,
   activation, environments. Commit.
4. **Settings.** The section, its previews, Open System Settings. Commit.
5. **The tap and live changes.** `.openEveningSession`, the next-window flag,
   shared Mac window helpers, `RootView.openEveningSession()`, the un-skip
   in `PlanView`, re-resolving P on a change. Commit.
6. **Docs.** SPEC, TODOS, and a status note at the top of this plan.
7. **Verify.** `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`,
   the iOS simulator build and tests, then the manual checks below.

## Tests

Hostless, in `DailyPlannerTests`. Date fixtures use a fixed Europe/Berlin
calendar, as `PlanDayTests` does.

- **`EveningTimeTests`** (new):
  - The default is 18:00. 12:00 and 23:59 are kept. 11:59, 24:00, −1 and a
    huge value read as 18:00.
  - 21:30 gives hour 21 and minute 30.
  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:10 is false.
  - `date(on:)` and `init(date:)` round-trip 21:30 on an ordinary day and on
    both DST days of 2026 (29 March, 25 October).
- **`PlanDayTests`:**
  - The existing cases pass with `EveningTime.default`.
  - With 21:30: 21:29 is today, 21:30 tomorrow, 23:59 tomorrow, 00:10 the next
    day today.
  - **A later start flips P back** (D4): P tomorrow applied at 19:00 under
    18:00, re-resolved at 19:00 under 21:00, gives today.
  - **An unaffected hand pick stays:** Today picked at 19:00 under 18:00,
    re-resolved under 18:30, stays today.
  - **An earlier start flips P forward:** P today applied at 17:00 under
    18:00, re-resolved under 16:00, gives tomorrow.
  - **The tap's day** (D3): at the reminder minute the standard day is
    tomorrow; at 08:00 the next morning it's that day.
- **`PlanStepTests`:** with the start at 21:00 and P tomorrow, today isn't
  unreviewed at 20:59 and is at 21:00.
- **`NotificationAccessTests`** (new): each state's toggle, footer and button
  (D6).
- **`EveningReminderRequestTests`** (new):
  - No request when the reminder is off, whatever the access.
  - No request when not asked or denied, even when on.
  - When on and allowed: hour and minute from the evening start, the
    identifier, category, title and body.
  - The trigger components hold only an hour and a minute (no day, no time
    zone), so the request repeats daily on the wall clock.
- **`EveningSessionRouteTests`** (new): a key main window is chosen; a key
  sheet's owner is chosen; with Settings key, the frontmost main window is
  raised; a covered window is still chosen; with none, the next window takes
  it.

Not unit-tested, since there's no host: the notification center calls, the
delegate, and the views. The checks below cover them.

## Manual verification

**iOS simulator (iPhone 17 Pro).** To reset permission, delete the app and
install it again. To get a reminder soon, set Starts a minute or two ahead.

- Settings shows Evening Session: Starts 18:00, Reminder off. Turning
  Reminder on shows the system prompt. Allow leaves it on.
- With a block on today, background the app. The banner arrives at the minute
  with sound. A tap opens Plan on Tomorrow with today's review first.
- After pressing "Skip to Plan" earlier the same day, a tap still shows the
  review.
- With the app in front, the banner shows; a tap switches to Plan.
- With Plan behind the Settings sheet, moving Starts past now flips the
  switch to Today, and moving it back flips it to Tomorrow (D4).
- Cold launch: kill the app, then
  `xcrun simctl push booted de.lucaveh.DailyPlanner reminder.apns` with
  `"category": "evening-reminder"` in `aps`. A tap launches the app on Plan.
- Don't Allow at the prompt: the toggle goes back off and is disabled, and the
  footer and button show. The button opens the app's notification settings.
  Allowing there and coming back shows the toggle On, and the reminder fires
  at the next minute set.
- A delivered reminder disappears from Notification Center when the app is
  opened.

**iPad simulator:** two windows side by side; a tap switches only one.

**Mac:**

- ⌘, › General shows the section. Turning Reminder on prompts (or fails: R1).
- The reminder shows with the app in front, in the background, and quit. A
  click on it while quit launches one window on Plan.
- With every window closed and the app running, a click opens one window on
  Plan.
- With two windows, only one switches. With the Settings window key, the
  front main window comes forward and switches.
- Turning notifications off in System Settings and coming back: the toggle is
  disabled, and Open System Settings lands on Notifications (at the app if
  `id=` works).

## Risks

- **R1: The Mac without a development team.** The Mac build is signed to run
  locally. The notification center may refuse an app without a proper
  signature ("Notifications are not allowed for this application"). The spike
  (step 1) checks this before anything is built on it.
- **R2: A tap that launches the app.** It can arrive before any `RootView`
  exists or before `HostWindow` knows its window. The next-window flag covers
  it. On the Mac, a cold launch must not open a second window: open one only
  when, after launch, none is open. Checked by hand.
- **R3: Tap and activation order.** They can run in either order. Setting the
  applied standard day makes them commute (E4). Checked by hand on both
  platforms.
- **R4: Swift 6 and the delegate** (E6). If the async delegate variants don't
  fit the default isolation, fall back to the completion-handler variants with
  the same Sendable hop.
- **R5: Sheets stay up.** The Settings sheet, a task opened from the Backlog,
  the estimate prompt, or a Mac sheet stays over the window, and the tab
  changes behind it. Accepted: closing them could lose input.
- **R6: Focus and Scheduled Summary** can hold the reminder back. Time
  Sensitive delivery needs the developer account. Accepted for now.
- **R7: Deep links into System Settings.** iOS's notification-settings URL
  should land on the app's page, but the general settings link already lands
  on the Settings root on the iOS 26 simulator (TODOS). The Mac's `id=`
  parameter is undocumented. Fallback: the Notifications pane.
- **R8: Typing a time on the Mac.** The picker's field changes the value per
  field, so P can flip more than once while you type (D4). Harmless; check
  that it doesn't animate oddly.
- **R9: Overlap with the parallel batches.** See "Local changes". The
  `PlanDay` and `PlanStep` signatures change, so another branch that adds a
  call has to pass the evening start. Whoever merges second rebases.
- **R10: The un-skip reaching `PlanView`.** A Plan tab not shown yet starts
  unskipped anyway. One built but not shown should still get the `onChange`;
  check.
- **R11: Two devices** (D8). Once synced, each fires its own reminder if it's
  on. Accepted, since it's per device by design.

## Docs

**`docs/SPEC.md`:**

- Settings: "**Evening session** (default 18:00): when your evening starts.
  From then, Plan opens on Tomorrow and reviews today. An optional daily
  reminder at that time (off by default) opens Plan for the evening session."
- Step 2: "Today before the evening start (Settings, default 18:00), Tomorrow
  from it, or either by hand. Review covers the unreviewed past days, plus
  today when Tomorrow is chosen after the evening start."

**`docs/TODOS.md`:** tick the item, and add "End a review skip at the evening
start" (see "Not in this slice").

## Open questions

Put to the user on 2026-11-13, with a recommendation each. The decisions above
are written as the recommendation.

1. **Is the reminder time also the evening start, even with the reminder off
   (D1)?** Recommended: yes, one "Starts" time, default 18:00. Cost: today
   can't be reviewed before it. Alternative: two times, an evening start and a
   later reminder, plus a schedule that skips days already reviewed.
2. **How precise is the time, and which range (D2)?** Recommended: any
   minute, 12:00–23:59. Alternative: whole hours, like the Timeline pickers.
3. **What does a tap open (D3)?** Recommended: Plan on the standard day for
   the moment of the tap, review first (clearing a Skip), so a stale tap the
   next morning gets the morning flow. Alternative: always tomorrow.
4. **Skip days already reviewed or planned (D5)?** Recommended: no. Under D1
   nothing can be reviewed before it fires. Delivered reminders are cleared
   when the app opens, and it shows as a banner in the foreground too.
5. **Permission (D6)?** Recommended: asked when you turn it on; when denied,
   the toggle is disabled with a footer and Open System Settings, and your
   choice comes back when notifications do.

Also check: per device, not synced (D8), and the text "Evening Session" /
"Review today and plan tomorrow." (D9).
