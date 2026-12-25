<!-- /autoplan restore point: "/Users/luca/Projects/daily-planner/.claude/worktrees/plan-today-morning-gate-3b22dc/.gstack/tmp/autoplan/claude-evening-reminder-804e0b-autoplan-restore-20261113-203158.md" -->
## Implementation plan
# Plan: Evening reminder, and the evening start

Branch: `claude/evening-reminder-804e0b` · Base: `main` @ 9d97e15 (calendar settings, #38)

**Status (2026-11-14): reviewed by /autoplan; questions answered as
recommended, two PRs (see "Open questions" and Steps).** PR 1, the evening
start, and PR 2, the reminder, are implemented (PR 2 stacked on PR 1; see
"Spike results" for what the Mac showed). Differences from the plan as
written: `RootView` keeps one `plan: PlanActivation` state (P, the applied
standard day, `appliedEvening` and `sessionOpenedAt`) instead of separate
`@State`s, and `EveningSessionHandling` takes it as a binding; the injected
Mac safety net returns a `MainWindowOutcome` (`present`, `notYet`, `opened`,
`failed`) rather than a Bool, so "no window attached yet" and "a window
exists" aren't mistaken for a failed open. PR 1's checks ran on the iPhone 18 Pro simulator (the plan names an
iPhone 17 Pro, which isn't installed here) and, for the Mac Settings window
closing, on a scratch-bundle build driven through accessibility (the red
button and File ▸ Close, which ⌘W runs, both apply the start). Not checked by
hand: typing into the Mac Starts field (D2's clamping), iPad, iPhone SE width.

**Follow-up (2026-12-24): calls off the main thread.** On an iOS 27.2
simulator whose notification service never started, opening Plan froze the
app for good: removing the pending snooze waits for the service's answer, and
it was done on the main thread. By the framework's code in 27.2 it holds the
framework's own queue meanwhile, and an add, removing delivered reminders and
setting the categories (at launch) wait for that queue; reading the settings,
reading what's pending and asking for permission don't. All that can wait, and
the read of what's pending, now go through `NotificationLine` (Support, tested
with an in-memory service): one serial queue, so they reach the service in the
order the app made them, and a removal still waiting when a snooze is set runs
before its add. A cancel decided on older news (`afterAdd` for an earlier
snooze, a reconcile's list) leaves a snooze set since then alone.

Checked 2026-12-24 on an iPhone 18 Pro simulator (iOS 27.2) in that state:
the build before this froze on the tap on Plan; with it Plan opens, the
session starts, and leaving the app and coming back works, while the removal
still waits.

Checked 2026-12-25 on the same simulator, whose service answered after a new
boot: turning the reminder on schedules the seven weekday requests; a snooze
comes back on time; Plan opened before a snooze is due removes it from the
system's pending requests (8 to 7); a reminder due while Plan is up is
suppressed; a tap on the banner opens Plan; turning the reminder off with a
snooze pending removes all eight. With the service made silent (the
simulator's SpringBoard, which runs it, paused with `kill -STOP`), Plan opens
and the main thread is idle while the removal waits on the line's queue; it
goes through once SpringBoard runs again. **Not checked by hand:** a snooze
set while an earlier removal still waits (unit tests only), iPad, and the Mac
app.

**Follow-up (2026-11-28): Snooze.** Every reminder (the weekday ones, the
DEBUG test one and the snooze itself) offers one action, "Remind Me in 30
Minutes" (`clock` icon, a background action: no `.foreground`). Choosing it
adds one one-off request, `evening-reminder-snooze`, 30 minutes later with
the reminders' text and category; snoozing that one again replaces it. Two
product calls: the length is a fixed 30 minutes (no setting, nothing stored),
and Plan coming to the front cancels it (`planIsFrontmost(true, …)` removes
it with the delivered reminders), so opening the session by any route, and
finishing it, does. Only Plan coming up counts, not every presence update
while it's up (a second window on Plan, a key-window change), so an add in
flight survives those; Plan coming up while the add is in flight cancels it.
The rule is the pure `EveningReminderPlanPresence`.
The add ignores `access` (you just acted on a delivered reminder; at a
background launch the first read isn't in) but checks the stored toggle
before and after: a delivered reminder can outlive turning the reminder off,
and snoozing it then logs `reminder.snooze skipped off` and adds nothing. A
reconcile owns the snooze for removal only (`EveningReminderRequest
.keepsSnooze`): it keeps a pending one while the reminder is on and allowed,
and removes it when off or not allowed; it never adds one. The tap's routing
is the pure `EveningReminderResponse`. Choosing Snooze shows nothing; a
failed add is only logged. DEBUG: `-eveningReminderSnoozeSeconds N`, or a
persisted `defaults write … eveningReminderSnoozeSeconds -int N` (which
survives the system's background relaunch), makes it N seconds. Mac: the
same category and action as iOS, an engineering default. A Mac has no
background-only launch, so with the app quit the action launches it and a
window opens, on Plan if the morning gate is due. That window isn't you
opening the session: when the snooze is chosen within 15 s of launch
(`launchGrace`), Plan coming up in that time neither cancels it nor counts
for the add in flight. A Mac launched by hand, or Plan coming up after the
grace, cancels as usual.

Checked 2026-11-28 on a throwaway iPhone 18 Pro simulator (iOS 27.2), with
`-eveningReminderTest` and a 20–30 s DEBUG length: the action shows with
the clock icon (swipe left ▸ View; long-press doesn't expand a notification
on the simulator); choosing it logs `reminder.snooze scheduled in 20 s` and
opens nothing; the snooze returns and its tap opens Plan; with Plan opened
before it was due, nothing returned (a first try, where the Plan tap wasn't
confirmed on screen, did see one return); turning the reminder off logs
`evening-reminder-snooze` among the removed; Snooze chosen while off logs
`skipped off`; from a killed app the system's background launch logs
`scheduled in 20 s` (from the persisted default) and the returned reminder's
tap opens the session from a cold start. A freshly created simulator failed
every add with `UNErrorDomain` 2003 (the unchanged base too) until it was
rebooted. **Not checked: the Mac**, neither with the app running nor the
quit-app path (gate due and not due; the 15 s grace is a guess at how long
the launch window takes, unmeasured), nor whether its Options menu shows the
icon: it needs a signed build with notifications allowed, driven through the
Mac's Notification Center.

**Follow-up (2026-11-26): offered from Plan.** The "Offering the reminder
from the Plan tab" item below is done. The ended intro ("Tomorrow is
planned.") shows a TipKit tip under Plan Again, once per device
(`EveningReminderTip`, `Tips.MaxDisplayCount(1)`), to someone who never set
the reminder there (the on/off key never stored), while notifications aren't
denied, no request is up and some weekday is chosen
(`EveningReminderOffer.isDue`). Turn On calls `setOn(true)`, so it goes
through the same permission flow and Settings shows the result; one line then
says what happened (`EveningReminderOffer.outcome`, reusing Settings' wording
where it fits Plan) and is announced. The ✕ declines it for good.

**Follow-up (2026-11-17): weekdays.** The reminder now fires on the weekdays
you choose (all seven by default, so nothing changes for an existing user):
one repeating request per chosen weekday (`UNCalendarNotificationTrigger` on
weekday, hour and minute) under `evening-reminder-weekday-<1…7>` (Calendar
weekday numbers, Sunday = 1), replacing the single `evening-reminder`
request. The days are stored per device next to the toggle
(`eveningReminderWeekdays`, a bitmask; no value means every day) and shown
under the toggle while it's On, as seven round buttons in the locale's
first-weekday order. Every reconcile removes a pending `evening-reminder`
(the upgrade from the single-request build) and any weekday request not
chosen; the remove/add/keep decision is the pure `EveningReminderPlan`.
Turning every day off keeps the toggle On (it stays the stored choice, as
under a denial) and schedules nothing; the status line says "No days
chosen, so none is scheduled." Some days chosen reads "Scheduled on the days
chosen below.", all seven still "Scheduled daily.". The toggle's visible
label is now "Evening reminder", the same as its accessibility label. Each
pass tries every day's add; a failed one removes only that day's request
(`EveningReminderPlan.outcome(failed:)`), keeps the others, and sets
`scheduleFailed`, whose line now reads "Couldn't set the reminder on one or
more days, so it may not come on those. …". Where D5, D6, D7 and E1–E2 below say "daily" or "the daily
identifier", read "on each chosen weekday" and "the weekday identifiers".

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

- **An app badge with the unreviewed count.** It needs the badge permission
  and upkeep, for a nudge the reminder already gives.
- **Offering the reminder from the Plan tab**, for example after the first
  finished evening session. Off by default and only in Settings, it's easy to
  miss. Add later if it is (todo added).
- **A Snooze action** on the notification (todo added). It needs a second,
  one-off request and a snooze length, which is a product call. Shipped
  later; see "Follow-up: Snooze" at the top.
- **Time Sensitive delivery.** It needs an entitlement (R6). The paid team
  exists now; left open on 2026-12-06. Shipped later (2026-12-08, #135): the
  `com.apple.developer.usernotifications.time-sensitive` entitlement,
  `interruptionLevel = .timeSensitive` on the weekday, snooze and test
  requests, weekday requests pending at the old level replaced on the next
  reconcile, and `NotificationDelivery` reading `timeSensitiveSetting`.
- **Syncing the setting** (D8).
- **Notification text that counts what's waiting** ("2 days to review"). A
  repeating request's text is fixed when it's scheduled, so it would go stale
  on days the app isn't opened.
- **A morning "Skip to Plan" ending at the evening start** (was D11; todo
  added). A skip still lasts the rest of the day (in memory, as now); only
  the reminder's tap clears it (E5).
- **Choosing weekdays** for the reminder (todo added): up to seven
  repeating requests, one per weekday. Shipped later; see "Follow-up:
  weekdays" at the top.
- **An "Open Evening Session" App Intent** shared by Shortcuts, Siri and the
  notification (todo added).
- **A hint about Focus and Scheduled Summary**, which can hold the reminder
  back in the evening (R6), and an "allowed but silenced" state for a user
  who turned every notification style off. Shipped later (2026-12-06) as
  Settings' status line, for Scheduled Summary and all styles off; Focus
  stays in the footer, since no notification setting says whether a Focus
  will silence the app at the evening start.

## Constraints from the repo

- **Tests are hostless.** `DailyPlannerTests` compiles only `Models` and
  `Support`, which stay Foundation-only (`CalendarAccess` is the model:
  Foundation in Support, the framework mapping in `Services`), except that
  since #135 `Support/EveningReminderNotification.swift` imports
  UserNotifications to build the requests, so the hostless tests reach them.
  In a hostless bundle `UNUserNotificationCenter.current()` has no app to
  belong to, so nothing in Support may touch it.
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
- **The morning gate picks a window without routing:** a shared
  `@AppStorage("morningGateDay")` (`RootView.swift:27`) lets the first window
  that activates take it (`openPlanIfGateIsDue`, `RootView.swift:93-106`).
  The tap reuses that idea on iOS (E4). On the Mac, ⌘N picks its window from
  `NSApp.keyWindow` and the private `NewTaskCommands.mainWindows` (visible or
  minimised main windows, front to back, since a closed window lingers in
  `HostWindow.windows`), and the private `NewTaskCommands.openMainWindow()`
  opens a main window the way the system does.
- **A Mac launch activates `RootView` twice:** `onChange(of: scenePhase,
  initial: true)` and `didBecomeActiveNotification` both call `activate()`
  (`RootView.swift:50-59`). Anything taken in `activate()` must be one-shot.
- **macOS 15 and iOS 26.** Everything used exists there:
  `UNCalendarNotificationTrigger` and a `DatePicker` with `.hourAndMinute` and
  a range on both; `UNTimeIntervalNotificationTrigger` (E8) on both;
  `UIApplication.openNotificationSettingsURLString` (iOS 15.4) and
  `UNAuthorizationStatus.ephemeral` on iOS only, behind `#if os(iOS)`.
- **The Mac app has no development team.** `project.yml` sets no
  `DEVELOPMENT_TEAM`, so the Mac build is signed to run locally (R1).
- **Swift 6, `MainActor` by default.** `UNUserNotificationCenterDelegate`'s
  methods are called off the main actor (E6).

## Decisions

D1–D3, D5 and D6 are open questions, with the recommendation written as the
decision (D1 and D5 are one question, Q1). D4 and D7–D10 follow from them.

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
    21:00, but it's a second setting; and if the later reminder should also
    stay quiet once the session is done, that needs the rolling schedule
    rejected in D5 (two times with unconditional daily delivery don't).
    This is the alternative in Q1.

- **D2: Any minute from 12:00 to 23:59, with a time picker.** A `DatePicker`
  with `.hourAndMinute`, limited to that range, stored as minutes after
  midnight. The picker's setter (`EveningTime.init(date:calendar:)`) clamps
  into 12:00…23:59 and never stores a value outside it, so a half-typed
  Mac segment ("2" on the way to "21", or a 12-hour AM/PM segment) can't
  snap the start to 18:00 and reschedule it there. A stored value out of
  range (corrupt or hand-edited) reads as 18:00, as `TimelineHours` falls
  back to its default.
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
  - It clears any "Skip to Plan" made before the tap, so review shows first
    when any day is waiting (E5).
  - At reminder time the standard day is tomorrow (D1), so a tap runs the
    evening session as it is now: review today and any skipped days, carry to
    tomorrow, then plan tomorrow.
  - A reminder left in Notification Center and tapped the next morning gets
    that morning's standard day, today: review yesterday, carry to today, plan
    today. That's what the morning gate does. Never "the day after the
    reminder", which by then is the day after tomorrow.
  - It doesn't touch `morningGateDay`. If the gate is due on the same
    activation, both select Plan, in either order.
  - When the tap moves P (Today picked by hand, tapped at 21:30), an open
    review loses its carry-over choices, as it does when P flips at the
    evening start now (`PlanView`'s `onChange` on the clamped day). Accepted:
    those choices named a different target day.
  - The Settings sheet closes itself; a sheet holding input stays up, and the
    tab changes behind it (R5, E4).

- **D4: Changing the time applies when you close Settings (or at the next
  activation), all at once.** Only the reminder moves right away:
  - **The reminder** is rescheduled at the new time as soon as you change it.
  - **Plan** (both which side it opens on and whether today is reviewable)
    uses the applied evening start: `RootView` keeps `appliedEvening`, set
    in `activate()` and when Settings closes, and passes it to `PlanView` and
    `PlanStep`. Settings closing is a `.settingsClosed` notification, which
    every `RootView` receives, as ⌘N's `.newTask` is. On iOS it's posted
    from `onDisappear` on the `SettingsSheet`'s outer `NavigationStack` (an
    `onDisappear` inside a pushed page would fire on navigation). On the
    Mac the Settings window is hidden rather than torn down when it closes,
    so `onDisappear` may never fire there: a small reader view in the
    `Settings` scene's content finds its window (its own type, not
    `HostWindowReader`, so the Settings window never counts as a main
    window for ⌘N or the tap), observes `NSWindow.willCloseNotification`
    for that window once (deduplicated when Settings reopens), calls
    `window.makeFirstResponder(nil)` so a half-typed time commits, and
    posts on the next main-queue turn. It calls
    `applyEveningStart()`, which copies the stored start and runs
    `PlanDay.resolved`, never `activate()` (that would run the morning gate
    and use up `openedForNewTask`). It does nothing when the stored start
    equals `appliedEvening`, so opening Settings at 17:55 and closing it
    at 18:05 without a change doesn't flip P mid-use. `RootView` reads the stored start from
    `UserDefaults` when it applies it, not through `@AppStorage`, so typing
    a time on the Mac redraws neither `RootView` nor Plan per segment. So a
    review open behind the iOS sheet isn't pulled away when you move the
    time, and P and review eligibility never disagree. Before the first
    activation `appliedEvening` is nil and reads the stored start.
  - When it's applied, P follows by the normal rule (plan-today D3: only if
    the standard day changed). Closing the Mac Settings window isn't an
    activation, which is why Settings closing applies it too.
  - **The morning gate.** When it fires doesn't change: the first activation
    on a calendar day with a past day unreviewed, which doesn't involve the
    evening. What it opens follows the applied start: before it, review past
    days and plan today; after it, the evening session.

- **D5: The reminder fires every day. It never skips.** Daily delivery is
  its own policy, not a consequence of D1: the reminder fires even on days
  the session is already done. Under D1 that's rare, since today can't be
  reviewed before the start, but it happens: you review after an 18:00
  start and then move Starts to 21:30, or Focus delays delivery past your
  review. Accepted: the tap then lands on a finished session, and the
  reminder is removed once Plan is shown. A tomorrow that's already
  planned isn't a finished session either: today still needs its review.
  So:
  - One repeating request (`UNCalendarNotificationTrigger` on hour and minute,
    `repeats: true`), on the device's wall clock: it follows DST and time zone
    changes, and fires whether or not the app is running. Moving the start
    later after it fired (21:00 fired, moved to 21:30 at 21:15) fires again
    that evening. Accepted.
  - **Removing delivered reminders:** when Plan is selected in a frontmost
    window (iOS: its scene is active; Mac: the window is key or main and
    not minimised), the session has been entered, so delivered reminders
    are removed. A window left on Plan in the background, or minimised,
    doesn't count. Before today's start, any delivered reminder is from an earlier
    evening, and Plan's morning flow answers what it asked for, so there's
    no time gate (yesterday's cue doesn't sit in Notification Center all
    morning after the gate opened Plan). `RootView` checks on a tab change
    and on activation. Opening the app to capture a task in the Backlog
    leaves the cue in Notification Center. Tapping it removes it anyway.
  - **In the foreground:** if Plan is already selected in a frontmost window,
    the reminder isn't shown (`willPresent` returns no options) and is
    removed; otherwise it shows as a banner in the list, without sound,
    since you're already in the app. Tapping it opens the session.
  - **A suppressed reminder still marks the start.** `DayClock.currentDate`
    isn't observed, so Plan left open on Tomorrow across the start would
    keep today out of review until some unrelated redraw, with the banner
    suppressed too. So a suppressed arrival bumps the service's observable
    `arrivals` count, which `PlanView` reads; Plan redraws and recomputes
    `PlanStep` at once. P doesn't change (a hand-picked side stays, and a
    skip keeps its rule): with P on Tomorrow, today's review shows; with P
    on Today, nothing changes. With the reminder off there's no such event,
    and review eligibility follows on the next redraw, as since #37.
  - Rejected: a rolling window of one-off requests (say 14 days), refreshed on
    every activation and finished review, which could skip reviewed or
    planned days. Under D1 there's nothing to skip, and it stops after 14 days
    without a launch. It's what Q1's alternative would need.

- **D6: Permission is asked when you turn the reminder on, never at launch.**
  Alert and sound; no badge, not provisional. The toggle shows your stored
  choice, except while asking (On), and before permission was asked or after
  turning on failed (Off). Live status sits in a second line under it (D7):

  | State | Daily reminder toggle | Status line under it | Button |
  | --- | --- | --- | --- |
  | Not read yet (the first moment after launch) | Your stored choice, disabled | — | — |
  | Not asked | Off, enabled. Turning it on asks (next row) | — | — |
  | Asking (the prompt is up) | iOS: On, disabled (the system alert is modal). Mac: On, enabled; turning it off abandons the ask | iOS: none. Mac: "Allow notifications in the alert at the top right of the screen. Don't see it? Look in Notification Center." | — |
  | Allowed, on | On | "Scheduled daily." | — |
  | Allowed, off | Off | — | — |
  | Denied | Your stored choice, enabled; turning it on doesn't ask (the system won't) | On: "Blocked by notification settings. Turn them on to get the reminder." Off: "Notifications are off for Daily Planner." | Open System Settings |
  | Turning on failed, not allowed for this build (`UNError.notificationsNotAllowed`, R1) | Off | "Couldn't turn on the reminder: macOS doesn't allow notifications for this build." | — |
  | Turning on failed, other error | Off | "Couldn't turn on the reminder (error <domain> <code>). Try again, or check notification settings." | Open System Settings |
  | Scheduling failed (`add(_:)` threw) | On | "Couldn't set the reminder, so none is scheduled. Turn it off and on to try again; Daily Planner also tries next time it opens." | — |

  - Don't Allow at the prompt leaves the toggle Off and shows Denied.
  - Your choice survives a denial, visibly: the toggle stays On with the
    "Blocked" line, and you can turn it off there. When notifications come
    back, an On reminder is scheduled at the next activation.
  - The time picker always works, since it's also the evening start (D1).
  - Open System Settings goes to the app's notification page on iOS
    (`UIApplication.openNotificationSettingsURLString`) and on the Mac to
    `x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=de.lucaveh.DailyPlanner`,
    which falls back to the Notifications pane if `id=` is ignored (R7). The
    `id=` comes from `Bundle.main.bundleIdentifier`, not a literal, so
    scratch bundle ids (H3 of the DX review) land on their own page.
    `openURL(url) { accepted in }` falls back, when not accepted, to
    `UIApplication.openSettingsURLString` on iOS and the Notifications pane
    root on the Mac. The button keeps the existing Calendar wording ("Open
    System Settings") on both platforms, so the two sections read alike.

- **D7: Settings layout.** A section "Evening Session", **first** in the
  iOS sheet and in the Mac General tab: it shapes the app's core habit, and
  the sheet opens at the medium detent, where a section below Timeline's
  long footer would start below the fold.

  ```
  EVENING SESSION
  Starts                                   [ 21:30 ]
  Daily reminder                              [ ●  ]
    Scheduled daily.                    (status line)
  [Open System Settings]                (denied only)
  From this time, not before, Plan switches to Tomorrow and reviews today.
  Any time from 12:00 to 23:59; a new time applies when you close Settings.
  Focus and notification settings can delay or hide the reminder.
  ```

  - **Starts**: the time picker, 18:00, in the locale's time format
    (`.compact` on iOS, `.stepperField` on the Mac, the platform defaults in a
    grouped `Form`). VoiceOver reads it as "Evening session starts", since
    Timeline also has a "Starts" row.
  - **Daily reminder**: a toggle, off. VoiceOver reads it as "Evening
    reminder"; when it's disabled, its hint gives the reason ("Checking
    notification settings" or "Waiting for your answer to the notification
    prompt").
  - **Status line**: the D6 status as secondary text in the toggle's row
    (a `VStack` label), red for the two failures, secondary colour
    otherwise. Static text, so nothing is announced as time passes.
  - **Footer**: one fixed explanation, the consequence first ("not
    before"), the range and when a change applies, and that delivery isn't
    guaranteed. The range's times use the locale's format
    (`TimelineHours.label(forMinute:)`, so "12:00 PM to 11:59 PM" in
    en_US), as the picker does.
  - Rejected: a "Next reminder: today at 21:30" line with a per-minute
    `TimelineView` (CEO-X3). It repeated the time shown one row above and
    implied a delivery the app can't confirm; "Scheduled daily." says what
    the app controls.

- **D8: Per device for now, like the hour range and the calendar choices.**
  Stored in `UserDefaults`, not synced, since nothing syncs yet.
  - The reminder toggle stays per device for good: turn it on where you want
    to be nudged. Syncing it would ring every device at once.
  - The evening start is more than a display default: it decides which side
    Plan opens on **and** from when today can be reviewed. Once CloudKit
    syncs the data, two devices with different starts would disagree on the
    second. So it should sync before the CloudKit switch (todo added under
    Sync); until then one device is all there is.

- **D9: The notification.** Title "Evening Session", body "Time to look back
  on the day and plan ahead.", default sound. No actions. The body stays true
  wherever the tap lands: an older unreviewed day first, planning when today
  had no blocks, or the morning flow after a stale tap.

- **D10: Mac and iOS differences.**
  - **Settings:** the General tab on the Mac, the sheet on iPhone and iPad (D7).
  - **Activation** (re-reading permission, rescheduling): from the App's
    `scenePhase` on iOS, and from the service's own
    `didBecomeActiveNotification` observer on the Mac, as `CalendarEventStore`
    does.
  - **Which window a tap opens in** (E4):
    - iPhone: its one window.
    - iPad with several windows: the first window whose own scene is active
      takes it, the way the morning gate picks one; a window in the
      background never does. Which foreground window switches is arbitrary,
      as for the gate.
    - Mac: one rule wherever the tap is taken (activation, app already
      active, a window appearing): the key main window, else the frontmost
      visible or minimised main window, raised. So clicking the banner
      while another app is in front switches the front window, not
      whichever window's observer runs first.
    - Mac with no visible main window, once a main window has attached since
      launch: one opens and takes it. Before that (a tap that launched the
      app) none opens: SwiftUI opens or restores the launch window, which
      takes the tap when it attaches.
    - The iOS Settings sheet closes; a sheet holding input stays and the tab
      changes behind it (R5).
  - **Open System Settings** targets differ (D6).
  - **Signing:** the Mac may not get notifications at all until the developer
    account exists (R1).
  - **On both,** the reminder fires with the app closed, and a tap launches it.

- **D11: Deferred.** Ending a morning "Skip to Plan" at the evening start
  was in this plan through the spec review; both CEO voices recommended
  leaving the skip as it is (`PlanView.skippedReviewOn` is in-memory state
  that already ends with the window or process) until daily use shows the
  need, so it's a todo. Only the reminder's tap clears a skip (D3, E5).

### Engineering decisions (not product calls)

- **E1: The rules live in Support, so hostless tests reach them.**
  - New `Support/EveningTime.swift`: `minuteOfDay` (minutes after midnight,
    as the repo's `startMinute` counts), `default`
    (18:00), `range` (12:00…23:59), an init that falls back to the default,
    `isEvening(now:calendar:)` (from the hour and minute components, never
    elapsed seconds since midnight, which is an hour off on DST days),
    `hour` and `minute` for the trigger, and
    `date(on:calendar:)` and `init(date:calendar:)` for the picker's `Date`
    binding. Also the key: `"eveningStartMinute"`.
  - `PlanDay`: `eveningHour` goes. `standard(now:evening:calendar:)` and
    `resolved(current:lastStandard:now:evening:calendar:)` take an
    `EveningTime` with no default, so no caller keeps 18:00 by accident.
  - `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)` (`skippedReviewOn:`
    is renamed `skippedAt:`, in `PlanView.init` too, since it now holds an
    instant): the evening start
    for whether today is reviewed, and the skip's instant and the last
    reminder tap: a skip counts when it's on today and not before that tap
    (E5). Otherwise a skip lasts the day, as now.
  - New `Support/NotificationAccess.swift`: `checking` (not read yet),
    `notDetermined`, `granted` (as `CalendarAccess.granted`), `denied`. The
    service maps
    `UNAuthorizationStatus` onto it: `.authorized` and `.provisional` (both
    platforms) as `granted`, `.ephemeral` as `granted` behind `#if os(iOS)`,
    unknown future cases as `denied`, as `CalendarAccess` does.
  - New `Support/EveningReminderMachine.swift`: the service's state
    transitions as a pure reducer, so the hostless tests reach the
    bug-prone part (reopens DX decision 51 for the new risks below).
    State: `access`, `request` and `schedule` (E2: two independent states,
    so a scheduling outcome never clears an asking or failed request and a
    status read never clears a scheduling failure), the request generation
    (bumped only by an abandon), the latest status read started and the
    one a request's completion invalidates, and whether a reconcile pass is
    in flight and whether another is wanted. Events in:
    `turnOnTapped(access:)`, `turnOffTapped`,
    `requestFinished(generation:, result:)`, `readStarted(id:)`,
    `statusRead(id:, access:)`,
    `reconcileWanted`, `reconcileFinished(error:)`. Effects out: `request`,
    `store(isOn:)`, `reconcile`, `log(…)`. The service runs the effects
    against the notification center and feeds the results back;
    `reconcile` reads the two keys and `wanted(…)` when it runs, and
    `checking` short-circuits in the reducer. Ordering rules: a
    `statusRead(.granted)` while `requesting` (current generation) counts
    as the grant: it stores On, wants a reconcile and goes `idle`, and the
    later `requestFinished` for that generation does nothing (on iOS the
    alert's dismissal reactivates the app, and that status read can land
    before the request's completion); a `statusRead(.denied)` while
    `requesting` goes `idle` without storing. A status read is ignored
    unless it's the latest one started and started after the last request
    finished, so an older `denied` landing after a newer grant (the first
    read and an activation's read overlap) can't undo the opt-in.
    Reconcile passes are strictly
    serial, so a pass's outcome is ignored when another pass is wanted;
    the rerun decides.
  - New `Support/PlanActivation.swift`: what `RootView` does to its Plan
    state, as a pure function of the current values (`planDay`,
    `appliedStandard`, `appliedEvening`, `sessionOpenedAt`), the stored
    start and `now`, for each event: `activate`, `settingsClosed`,
    `tap`. It returns the new values. Whether the morning gate fires stays
    in `RootView`, since it fetches from the model context. `RootView`
    assigns what it returns, so a forgotten assignment can't hide in one of
    three entry points.
  - New `Support/TapWindow.swift`: the Mac tap's window rule as
    `TapWindow.pick(key:mainWindows:) -> Window?`, generic over
    `Window: Equatable` like `NewTaskRoute`: the key window if it's a main
    window, else the first of `mainWindows` (front to back, visible or
    minimised), else nil.
  - New `Support/EveningReminderStatus.swift`: D6's table as a pure function
    of `access`, `isOn`, `request`, `schedule` and the platform: the toggle's value and
    whether it's enabled, its VoiceOver hint, the status line and whether
    it's an error, and whether the Open System Settings button shows. When
    several apply, the first wins: checking, then asking, then turning on
    failed, then denied, then scheduling failed, then granted.
  - New `Support/EveningReminderRequest.swift`: the daily identifier
    (`"evening-reminder"`), the E8 test identifier
    (`"evening-reminder-test"`), the shared category (`"evening-reminder"`),
    title and body (D9), hour and minute, and
    `wanted(isOn:access:evening:) -> EveningReminderRequest?`: a request only
    when the reminder is on and access is `granted`. Also the key
    `"eveningReminderOn"`.
- **E2: `Services/EveningReminder.swift`**, app-lifetime and `@Observable`
  like `CalendarEventStore`. The notification center's delegate is a small
  `nonisolated final class …: NSObject, UNUserNotificationCenterDelegate` in
  the same file that forwards to it (`UNUserNotificationCenterDelegate` is an
  `NSObjectProtocol`; `nonisolated` keeps the project's MainActor default off
  the conformance, as the Support types do).
  - `access: NotificationAccess`, `.checking` until the first read, which
    `init` starts in a `Task`, as `CalendarEventStore` reads its access at
    `init` (the App's `onChange(of: scenePhase)` has no `initial: true`, so
    activation alone wouldn't cover launch).
  - `refresh()`: read the settings into `access`, then `reconcile()`. It runs
    at the end of the first read and on each activation. It never moves
    `granted` back to `notDetermined`, since a status read can lag right
    after Allow (the repo's `CalendarEventStore.requestAccessIfNeeded` guards
    the same way).
  - `removeDelivered()`: removes delivered reminders (both identifiers);
    `EveningSessionHandling` calls it when Plan is selected in a frontmost
    window (D5, no time gate).
  - `planWindows: Set<ObjectIdentifier>`, `@ObservationIgnored`: the
    `RootView`s where Plan is selected and the window is frontmost, keyed
    on `ObjectIdentifier(host)` (one `HostWindow` per `RootView`, so the
    key exists before the window does and is never reused while the view
    lives). Frontmost: on iOS the `RootView`'s own `scenePhase` is
    `.active` (an iPad scene in the background leaves the set); on the Mac
    `host.window` is key or main and not minimised (`didBecomeKey` /
    `didResignKey` / `didMiniaturize` for that window). `RootView` inserts
    it whenever Plan is selected while frontmost, on a selection change, on
    every activation and when its window becomes key (the set is emptied
    when the app resigns active, so an app switch with Plan still selected
    must put it back), and removes it on another tab, when it stops being
    frontmost and on `onDisappear`. No time gate: Plan opened at 21:00 with
    a 21:30 start still suppresses the banner. `willPresent` suppresses only while the set isn't empty, so one
    window can't leave a stale "Plan is up" behind.
  - Two observable enums, because permission requests and scheduling run
    independently (an unanswered Mac prompt can sit while you edit Starts
    and a reconcile runs): `request`: `idle`, `requesting`,
    `turnOnFailed(TurnOnFailure)` (`.notAllowedForBuild` for
    `UNError.notificationsNotAllowed`, else `.other(domain:code:)`); and
    `schedule`: `ok`, `scheduleFailed(domain:code:)`. Only the request
    events change `request`, and only reconcile outcomes change `schedule`.
    Their transitions are `EveningReminderMachine`'s (E1). `refresh()`
    returns `turnOnFailed(.other)` and `requesting` to `idle` once it reads a
    determined status (granted or denied), so a stale red line or a stuck
    "Asking" clears itself. `.notAllowedForBuild` stays until a relaunch or
    a successful request: an unsigned Mac build may read `denied`, and
    "Notifications are off" with Open System Settings wouldn't help there.
    A Mac prompt left unanswered stays `notDetermined`, so `requesting`
    stays too, with the toggle enabled; turning the toggle off is the way
    out (`abandonRequest()`).
  - `sessionOpens` (was `tapCount`): goes up on every open of the evening
    session, a reminder tap or the Open Evening Session intent; the
    Backlog's Recently Completed sheet dismisses itself when it changes (E4).
    It reads the service's `session: EveningSessionRequest`.
  - `turnOn() async -> TurnOnResult` (`.granted`, `.denied`, `.failed`):
    prompts when not asked yet and sets `access` from the result, trusting
    `granted` as `CalendarEventStore` does. Each request gets a generation.
    While the prompt is up, `request` is `requesting`; a second toggle On
    during the same request waits for it instead of asking twice (as
    `CalendarEventStore.isRequesting` does). After a grant, the service
    itself stores `eveningReminderOn = true`, and only while that request's
    generation is still current. If `requestAuthorization` throws, it logs
    the error's domain, code, the bundle id and the OS version (not just
    `localizedDescription`), re-reads `access`, and sets `request` to
    `turnOnFailed`. The spike records what the Mac returns.
  - `abandonRequest()`: turning the toggle off while `requesting` (the Mac,
    where the prompt is a banner) sets `request` to `idle` and bumps the
    generation. When the abandoned request's answer arrives, it only
    updates `access`; it never writes `eveningReminderOn`, so a late Allow
    can't turn the reminder back on over your Off. A `turnOn()` after an
    abandon starts a fresh request rather than joining the old one.
  - `reconcile()`: reads the two keys and adds the wanted request under the
    daily identifier (adding one with the same identifier replaces it) or
    removes the pending daily one. It never touches the test identifier. It
    does nothing while `access` is `.checking`, so a Settings change in the
    first moment after launch can't remove a valid request. It runs after the
    first read, on activation and after every Settings change. It reads the
    pending requests first and skips an identical add, so an activation in
    the trigger's second can't race delivery and "Scheduled daily." means a
    request is really pending. Calls are serialized: one pass in flight at a time, and a call
    during it marks one more pass wanted, which reads the keys afresh when
    the first finishes. The Mac's `.stepperField` writes once per typed
    segment, and an iOS launch runs the first read and the first activation
    together, so without this an older `add` failing after a newer one
    succeeded would remove the valid request and show a false error. A
    pass's outcome is ignored when another pass is wanted. If
    `add(_:)` throws, it removes the pending daily request too,
    so the state is known ("none scheduled"), logs domain and code, and sets
    `schedule` to `scheduleFailed`, which Settings shows as the status line
    ("Couldn't set the reminder, so none is scheduled. Turn it off and on to
    try again; Daily Planner also tries next time it opens."). The next
    successful `reconcile()` returns `schedule` to `ok`. No failure is silent.
  - Logging: a `Logger` (subsystem `de.lucaveh.DailyPlanner`, category
    "Reminder"), at `.notice` with `privacy: .public` (times and identifiers,
    nothing secret), as `CalendarEventStore` logs, so the lines are kept and
    readable later. Stable prefixes for `log show --predicate`:
    `reminder.reconcile added 21:30` / `removed` / `skipped checking`,
    `reminder.tap received`, `reminder.tap taken by window …`,
    `reminder.suppressed plan up`, and at `.error`: `reminder.request failed
    domain=… code=…`, `reminder.add failed domain=… code=…`,
    `reminder.tap dropped reason=resign-active|no-window windows=N`. A
    corrupt stored start logs `reminder.start corrupt, using 18:00` once.
    The unified log rotates, so a bug report days later can be traced.
  - `willPresent` returns no options while `planWindows` isn't empty (and
    removes the reminder), else banner and list without sound (D5).
    `didReceive` sets the pending tap (E4) when the action is the default
    one (`UNNotificationDefaultActionIdentifier`). Both match on the
    category, so the E8 test request and a test push from `simctl` with
    that category take the same path.
  - Set as the delegate in `DailyPlannerApp.init`, before launch finishes, so a
    tap that launches the app is delivered. The center holds its delegate
    weakly, so the service keeps a strong reference to its forwarder, and the
    forwarder assigned is that one. The App declares
    `@State private var reminder: EveningReminder` with **no default value**
    (a default would build a second instance whose `init` task and Mac
    observer would run too, as `calendarEvents`' default plus DEBUG
    overwrite does now, `DailyPlannerApp.swift:8, :42`). `init` uses a
    local: `let service = EveningReminder()`, sets the delegate to
    `service.forwarder`, then `_reminder = State(initialValue: service)`;
    it never reads `reminder` inside `init`.
  - `pendingEveningSession: Bool` (read-only, from `session.isPending`):
    set by every open of the session, a reminder tap or the intent (E4), taken
    once (`takePendingEveningSession() -> Bool` clears it) by the `RootView`
    that E4's rule picks, and cleared (and logged as dropped) when the app
    resigns active, so a tap nobody took never pulls you to Plan hours
    later. The service observes the app-level
    `willResignActiveNotification` (`UIApplication` / `NSApplication`)
    itself, not a scene's phase: on iPad one scene going inactive mustn't
    drop a tap the other window should take.
  - The Mac safety net (E4) needs a window, which is a view concern, so the
    App injects it: `openMainWindowIfNone: () -> Bool`, set in `init` to
    `NewTaskCommands.openMainWindowIfNone()`. The service never imports
    views or touches `HostWindow`, as `CalendarEventStore` doesn't.
  - A stub without a notification center, `EveningReminder(fixedAccess:
    request:schedule:)`, for previews, like `CalendarEventStore(fixedEvents:)`. The
    Settings section itself renders from an `EveningReminderStatus` value,
    so each D6 preview builds the status directly.
- **E3: Who stores what.** Settings reads and writes the evening start
  through `@AppStorage`, so previews keep their own suite, and calls
  `reminder.reconcile()` after each change. The reminder switch has one
  writer, the service: Settings reads `eveningReminderOn` through
  `@AppStorage` for display and calls `reminder.setOn(_:)` to change it,
  so the turn-on, abandon and store rules live in one place (E2) and an
  agent editing Settings can't store On beside the service. The toggle
  shows the status's toggle value. `setOn(true)` when not asked yet runs
  `turnOn()` and stores `true` after a current grant; when granted or
  denied it stores `true` at once (denied shows the Blocked line; the
  system won't prompt again). `setOn(false)` abandons a pending request,
  then stores `false`. Without the service (previews), the toggle is
  disabled. `RootView` reads the stored evening start
  from `UserDefaults` when it applies it (activation, Settings closing, a
  tap) and copies it into `appliedEvening`; `PlanView` gets
  `appliedEvening` from `RootView` (D4).
  `SettingsView` and `RootView` read the service as an optional environment
  value, as `SettingsView` reads `calendarEvents`, so existing previews that
  don't provide it (`RootView`'s, Today's and Plan's) keep compiling and
  running; without it, the section shows the picker and a disabled toggle.
- **E4: A tap opens the session the way the morning gate does.** There's no
  window routing. `didReceive` sets the service's `pendingEveningSession`;
  a `RootView` takes it (clearing it) and calls `openEveningSession()`:
  - in `activate()`: a tap that launches the app or brings it forward is an
    activation;
  - in `onChange(of: reminder.pendingEveningSession)` when the app is
    already active (a banner clicked while in front);
  - in `onAppear`, for a window that appears after the tap;
  - on the Mac, when its `HostWindowReader` attaches to a window and when
    that window becomes key (`NSWindow.didBecomeKeyNotification` for
    `host.window`): a tap that launched the app can land before any
    `HostWindowReader` has a window, after the last `activate()`, so none
    of the first three fires again. The reader's view becomes a small
    subclass that reports `viewDidMoveToWindow` (`didMoveToWindow` on iOS)
    to its `HostWindow`, which also records that a main window has
    attached since launch. A tap still waiting logs
    `reminder.tap waiting reason=no-attached-window`.

  Which `RootView` takes it at those places:
  - **iOS:** the first that checks while its own `scenePhase` is
    `.active`, as the morning gate's shared `morningGateDay` makes one
    window take the gate. A retained iPad scene in the background never
    takes it. With several foreground iPad windows, which one switches is
    arbitrary, as for the gate.
  - **Mac:** one rule at all of them, `TapWindow.pick(key: NSApp.keyWindow,
    mainWindows: NewTaskCommands.mainWindows)` (visible or minimised main
    windows, front to back, now shared); only
    the `RootView` whose `host.window` is that window takes the flag. When
    it wasn't key, it's raised (`makeKeyAndOrderFront`, un-minimised). Every
    window hears `didBecomeActiveNotification`, so without the rule the
    first observer, usually the oldest window, would take it.

  The flag lives on the service, on both platforms.
  - **Mac with no visible main window:** only once a main window has
    attached since launch (`HostWindow.hasAttachedSinceLaunch`, explicit
    window readiness rather than the order of `didBecomeActive` and
    `didReceive`, which doesn't say whether a notification launched the
    process): if the flag is still set one main-queue turn after the tap
    and `NewTaskCommands.mainWindows` is empty (closed windows linger
    in `HostWindow.windows`, so that list alone isn't enough; the Settings
    window doesn't count), the service calls its injected
    `openMainWindowIfNone()`; the new window takes the flag in `onAppear`.
    If that returns false, the flag is cleared and `reminder.tap dropped
    reason=no-window` is logged. Before any main window has attached (a
    tap that launched the app) it never opens a window: SwiftUI opens or
    restores the launch window, and the tap is taken when its reader
    attaches, so counting windows then could open a second.
    The spike logs the order of `didFinishLaunching`, `didBecomeActive` and
    `didReceive`. `NewTaskCommands` shares `mainWindows` and
    `openMainWindow()` (as `openMainWindowIfNone()`, which returns false
    without opening when a main window exists).
  - **iOS sheets:** the Settings sheet holds no unsaved input, so it
    dismisses itself on a tap (it watches `tapCount`), and the Plan tab is
    visible at once. On iPad every window's sheet closes, also in a window
    that didn't take the tap. Accepted. Sheets that hold input (a task's detail, the estimate
    prompt) stay up (R5).
  - `RootView.openEveningSession()` refreshes the clock, selects Plan and
    assigns what `PlanActivation`'s `tap` event returns: P, the applied
    standard day, `appliedEvening` and `sessionOpenedAt` (D3, D4, E5), so it
    commutes with `activate()` and `applyEveningStart()`, which go through
    the same function.
- **E4a: `RootView` stays small.** The tap's take points, the Mac window
  rule, `planWindows` bookkeeping, `removeDelivered()` and `.settingsClosed`
  live in one view modifier, `Views/EveningSessionHandling.swift`
  (`.eveningSessionHandling(selection:planDay:appliedStandard:appliedEvening:sessionOpenedAt:host:)`),
  so `RootView`, which the parallel batches also touch (R9), gains one
  line. Its body reads only `reminder?.pendingEveningSession` from the
  service, never `request`, `schedule` or `access`, so a Settings change doesn't redraw
  the TabView.
- **E5: Un-skipping review is pure.** `RootView` keeps
  `sessionOpenedAt: Date?`, set to `clock.currentDate` by each tap, and passes
  it to `PlanView`, which passes it to `PlanStep`. A skip made before it
  doesn't count; one made after it does. No `onChange`, so nothing depends on
  a hidden tab receiving an update, and the hostless tests cover it.
  Rejected: an `onChange` on a counter (fragile for a `PlanView` not on
  screen), and lifting `skippedAt` into `RootView` (a bigger change to a file
  the other batches touch).
- **E6: Swift 6.** The forwarder is a `nonisolated` class, so its delegate
  methods are too. It uses the completion-handler forms, not the async
  ones: the async `didReceive` has finished off the main thread where the
  system expects the main thread, and with the project's approachable
  concurrency settings its executor isn't the one this plan would assume.
  Each method reads only the category and action identifiers (`String`s),
  then `Task { @MainActor in … }` calls the service and then the handler:
  `didReceive` calls `service.openSession(from: .reminder)` (was
  `receivedTap()`) then `completionHandler()`;
  `willPresent` calls `completionHandler(service.presentationOptions())`,
  which reads `planWindows` and returns `UNNotificationPresentationOptions`
  (Sendable). Nothing reads `targetScene`, so no main-actor value crosses
  (R4). If the SDK doesn't import the completion handlers as `@Sendable`,
  capturing them in the task is a sending error, and
  `UNNotificationSettings` isn't Sendable across isolation: the file uses
  `@preconcurrency import UserNotifications` and maps settings to
  `NotificationAccess` inside a `@Sendable` callback, as
  `CalendarEventStore.requestAccessIfNeeded` does, before reaching for the
  async forms. The spike runs an iOS cold-launch tap through this variant. Forum
  reports conflict (the async forms running on the global executor, the
  completion-handler forms hitting a dispatch-queue assertion under Swift
  6), so if the spike asserts, switch to the async forms with
  `await MainActor.run` and record why in "Spike results".
- **E7: No `project.yml` change.** Local notifications need no entitlement and
  no usage string on either platform (Time Sensitive delivery, added later,
  needs one: see "Not in this slice"). New files need `xcodegen generate`.
- **E8: A DEBUG launch argument, `-eveningReminderTest N`,** schedules one
  extra, one-off reminder N seconds after launch, under its own identifier
  (`"evening-reminder-test"`) with the daily one's category and text, so it
  never replaces the daily request and `reconcile()` never removes it.
  Delivery and taps can be checked without moving the evening start.
  It's the only way to test a tap that launches the Mac app, since `simctl
  push` is simulator-only. It sits beside `-clockOffsetDays` and
  `-seedEvents` in `DailyPlannerApp`. It schedules only when N > 0 (a
  `UNTimeIntervalNotificationTrigger` raises for intervals of 0 or less, as
  `offsetDays != 0` guards the clock argument) and only after the first
  read shows access `granted`; otherwise it logs why and does nothing:
  `reminder.test skipped: N=<n> must be > 0` or `reminder.test skipped:
  notifications <access>; turn on Daily reminder first`. On success it logs
  `reminder.test scheduled in N s`.
  - `-eveningReminderReset` (DEBUG) removes pending and delivered requests
    for both identifiers at launch, since reinstalling doesn't reset a Mac.
  - `-clockOffsetMinutes M` (DEBUG) shifts `DayClock` by minutes, beside the
    existing days offset, so the evening path (D1, D3, D5, E5) can be
    checked in the morning: the system fires E8 on real time, and the app
    reads the shifted time when the tap lands. Both offsets go into one
    `DayClock`, built when either isn't zero (today a clock is built only
    for a day offset, `DailyPlannerApp.swift:37-40`).
  - Zero-code overrides work through the argument domain, e.g.
    `-eveningStartMinute 1290 -eveningReminderOn YES`; while they're set,
    edits in Settings seem not to stick.

## Design

### Data flow

```
DailyPlannerApp.init ── UNUserNotificationCenter.delegate = forwarder
   │                    (EveningReminder.init starts the first settings read)
   │
   ├─ activation ─► reminder.refresh(): access, reconcile()
   │
   ├─ Settings › Evening Session
   │     Starts ── @AppStorage eveningStartMinute ──► reconcile()
   │     Reminder ─ turnOn() ─ (service stores On after a current grant)
   │                ─ off while asking: abandonRequest() ──► reconcile()
   │     Settings closes ─► post .settingsClosed ─► every RootView
   │
   ├─ 21:30 ─► system shows "Evening Session"  (app running or not)
   │
   └─ tap ─► didReceive (category "evening-reminder")
               └─ reminder.pendingEveningSession = true
                    taken (EveningSessionHandling) in activate(), onChange
                    (app already active), onAppear, and on the Mac when the
                    reader attaches or the window becomes key: on iOS the
                    first foreground scene; on the Mac TapWindow.pick (key
                    main window, else the front one, raised); after a main
                    window has attached, none visible: openMainWindowIfNone();
                    the iOS Settings sheet closes
                        └─ RootView.openEveningSession()
                             selection = .plan
                             PlanActivation(.tap): planDay = appliedStandard
                               = PlanDay.standard(now, stored start),
                             appliedEvening = stored start,
                             sessionOpenedAt = now ─► PlanView ─► PlanStep

RootView ── activate() or Settings closed (.settingsClosed notification)
             ─► PlanActivation: appliedEvening = stored start (UserDefaults)
                PlanDay.resolved(…, appliedEvening)
         ── Plan selected in a frontmost window (no time gate)
                       ─► reminder.removeDelivered(), planWindows.insert(host)
reminder suppressed (Plan frontmost) ─► arrivals += 1 ─► PlanView redraws
PlanView ── PlanStep(…, appliedEvening, skippedAt, sessionOpenedAt)
              ─► today reviewable from the evening start; a skip made
                 before the last tap doesn't count
```

### Files

| File | Change |
| --- | --- |
| `Support/EveningTime.swift` | New (E1) |
| `Support/NotificationAccess.swift` | New: the permission states (E1) |
| `Support/EveningReminderStatus.swift` | New: D6's table as a pure function (E1) |
| `Support/EveningReminderRequest.swift` | New: the wanted request, identifiers, text (D5, D9) |
| `Support/EveningReminderMachine.swift` | New: the service's request, status-read and reconcile transitions as a pure reducer (E1, E2) |
| `Support/PlanActivation.swift` | New: `RootView`'s Plan state for activation, Settings closing and a tap, as a pure function (E1, E4) |
| `Support/TapWindow.swift` | New: the Mac tap's window rule, generic and tested (E1, E4) |
| `Views/EveningSessionHandling.swift` | New: the view modifier holding the tap, `planWindows` and `.settingsClosed` handling (E4a) |
| `Support/PlanDay.swift` | `eveningHour` → an `evening:` parameter (D1) |
| `Models/PlanStep.swift` | `evening:`, `skippedAt:` and `sessionOpenedAt:` parameters (D1, E5); `isEvening` (`PlanStep.swift:34`) reads the evening start |
| `Services/EveningReminder.swift` | New: permission, scheduling, the delegate forwarder, the pending tap, the Mac no-window safety net (E2, E4) |
| `DailyPlannerApp.swift` | Creates the service from a local in `init`, sets the delegate and the injected `openMainWindowIfNone`, refreshes it on activation, puts it in both scenes' environments, posts `.settingsClosed` when the Mac Settings window closes (`NSWindow.willCloseNotification` through a reader view in the `Settings` content); the DEBUG arguments (E8: `-eveningReminderTest`, `-eveningReminderReset`, `-clockOffsetMinutes`, combined with `-clockOffsetDays` in one `DayClock`) |
| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` (matching import lines only, including `@preconcurrency import` and `import struct …`, so a doc comment naming the center doesn't trip it). Since #135 it bans the word `UNUserNotificationCenter` there instead, so Support can import the framework to build requests |
| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; turning the toggle off while asking abandons the request; `SettingsSheet` dismisses itself on a tap and posts `.settingsClosed` from its outer `NavigationStack`'s `onDisappear`; previews for every D6 row: checking, not asked, asking (iOS and Mac), granted on and off, denied on and off, both turning-on failures, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |
| `Views/RootView.swift` | `appliedEvening` (optional) and `sessionOpenedAt` assigned from `PlanActivation` in `activate()`; the stored start read from `UserDefaults` when applied; one `.eveningSessionHandling(…)` line, which holds `applyEveningStart()`, `openEveningSession()`, the tap's take points, `planWindows` and `removeDelivered()` (E4a); the optional service, read only for `pendingEveningSession` (D3, D4, D5, E4, E5) |
| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; reads the service's `arrivals` (optional) so a suppressed reminder redraws it (D5, PR 2); the preview helper (`PlanView.swift:248-254`, its `hour:` and `PlanDay.standard(now:)`) passes the evening |
| `Views/HostWindow.swift` | The reader's view reports attaching to a window; `HostWindow` records the first attachment since launch (E4) |
| `Views/NewTaskCommands.swift` | `mainWindows` becomes shared (the tap's Mac window rule and the safety net), and `openMainWindowIfNone()` wraps `openMainWindow()` for the injected safety net |
| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift`, `EveningReminderMachineTests.swift`, `PlanActivationTests.swift`, `TapWindowTests.swift` | New (see Tests) |
| `DailyPlannerTests/PlanDayTests.swift`, `PlanStepTests.swift` | Pass the evening; new cases |
| `docs/SPEC.md`, `docs/TODOS.md` | See "Docs" |

**By PR.** PR 1: `Support/EveningTime.swift`, `Support/PlanActivation.swift`
(`activate`, `settingsClosed`), `Support/PlanDay.swift`,
`Models/PlanStep.swift` (`evening:`, `skippedAt:`), `Views/RootView.swift`
(`appliedEvening`, `applyEveningStart()`, `.settingsClosed`),
`Views/PlanView.swift`, `Views/SettingsView.swift` (the section with the
Starts row), `DailyPlannerApp.swift` (the Mac Settings window's close
reader, `-clockOffsetMinutes`), `EveningTimeTests`, `PlanDayTests`, `PlanStepTests`,
`PlanActivationTests`, SPEC Step 2 and part of Settings, the ADR and
`CONTEXT.md`. PR 2: every other row above, plus `sessionOpenedAt:`, the
`tap` event and their tests.

### Local changes in files other batches also touch

- **`Views/PlanView.swift`:** two init parameters (`evening`,
  `sessionOpenedAt`), three arguments to `PlanStep`, and "Skip to Plan"
  storing `clock.currentDate` instead of `clock.today`. Preview helpers pass
  the evening.
- **`Views/RootView.swift`:** two `@State`s (`appliedEvening`,
  `sessionOpenedAt`), `activate()` assigning `PlanActivation`'s result
  instead of calling `PlanDay` directly, and one `.eveningSessionHandling(…)`
  line; the tap, `planWindows` and `.settingsClosed` handling live in the
  new `EveningSessionHandling.swift` (E4a).
- **`Views/SettingsView.swift`:** one new section and its line in each
  platform's form. The calendar-on-Plan batch may reword the Calendars
  footer; that's a different section.
- **`DailyPlannerApp.swift`:** one `@State`, a few lines in `init` (the
  local service, the delegate, the injected window opener, the combined
  clock offsets), one line in the activation handler, one `.environment`
  per scene, and the Settings window's close reader in the `Settings`
  scene.

### One entry point: the reminder's tap and the Open Evening Session intent

Added after this plan shipped (`docs/TODOS.md`, "An \"Open Evening Session\"
App Intent"). `OpenEveningSessionIntent` (`DailyPlanner/Shortcuts/`, app
target only, with the `DailyPlannerShortcuts` App Shortcuts provider) runs
from Shortcuts, Siri and the Action button, on iPhone, iPad and the Mac. It
and the reminder's tap both call `EveningReminder.openSession(from:)`
(`.reminder` or `.intent`); a notification response can't run an App
Intent, so the tap doesn't go through the intent itself. `openSession` opens
the service's `EveningSessionRequest` (a pure struct in `Support/`: `opens`,
`isPending`, `take()`, `drop()`, tested hostless), so everything after it is
the tap's path unchanged: Recently Completed closes, the window E4 picks
takes it (the Mac's safety net included), resign-active drops it, and
`PlanActivation` applies `.tap` (P on the standard day, `sessionOpenedAt`
stamped, so a finished session starts over at its intro). Plan coming to
the front cancels a pending snooze, as for a tap. The intent reaches the
service through `@Dependency`, registered with `AppDependencyManager` at the
end of `EveningReminder`'s production `init`.

The Evening Session control (`OpenEveningSessionControl`, iOS: Control
Center, the Lock Screen and the Action button) reaches the same call. Its
intent, `OpenEveningSessionControlIntent`, has to compile in the widget
extension, which has no `EveningReminder`, so it only records
`ScreenRequest.shared.open(.eveningSession)` in the app's process; `RootView`
takes that and calls `openSession(from: .control)`. One no `RootView` passed
on before the app left the front (a cold launch sent back before it became
active) is dropped at the same departures as an untaken open
(`ScreenRequest.appLeft()`, logged `source=control unforwarded`); a Backlog
request still waits for the next activation.

The `reminder.tap received/taken/waiting/dropped` log lines keep their
prefix for every source; `received` adds `source=reminder`,
`source=intent` or `source=control`.

## Steps

**Two PRs** (UC2, answered 2026-11-14). PR 1, the evening start, carries
no notification code and none of R1's Mac signing risk, so it can ship
whatever the spike finds. PR 2, the reminder, builds on it. Batch the view
edits in each, since `.gstack/pregate.json` runs the macOS test build on
any `DailyPlanner/**` change.

0. **Gate:** answered 2026-11-14: Q1 start bell (UC1 a), Q2 any minute
   12:00–23:59, Q3 the standard day with review first, Q4 as D6, UC2 two
   PRs, every taste choice as recommended.

**PR 1: the evening start** (D1, D2, D4, the Starts row of D7, E1's
`EveningTime` and `PlanActivation`):

1. **Support and tests, test first.** `EveningTime`; the `PlanDay`
   `evening:` parameter; `PlanStep`'s `evening:` and `skippedAt:` (the
   rename; `sessionOpenedAt:` comes in PR 2); `PlanActivation` with the
   `activate` and `settingsClosed` events. `RootView` assigns
   `PlanActivation`'s result in `activate()` and `applyEveningStart()`
   (on `.settingsClosed`), reading the stored start from `UserDefaults`;
   `PlanView` passes `appliedEvening` and the skip's instant. PR 1 puts
   `.settingsClosed` and `applyEveningStart()` in `EveningSessionHandling`
   (E4a) from the start. The DEBUG
   `-clockOffsetMinutes` argument (E8) lands here, combined with
   `-clockOffsetDays` in one `DayClock`, so PR 1's evening checks can run
   in the morning. Tests:
   `EveningTimeTests`, `PlanDayTests`, the `PlanStepTests` evening and
   skip cases, and `PlanActivationTests` (the #37 regression contract,
   activation and Settings closing in either order, an unchanged start
   keeping a hand pick, nil `appliedEvening`). Done when the macOS tests
   pass. Commit.
2. **The Starts row.** An "Evening Session" section first in the iOS sheet
   and the Mac General tab with the Starts picker only, and the footer's
   first two sentences ("From this time, not before, Plan switches to
   Tomorrow and reviews today. Any time from 12:00 to 23:59; a new time
   applies when you close Settings."). `.settingsClosed` from the sheet's
   outer `NavigationStack` and the Mac Settings window's
   `willCloseNotification` reader. Previews: 18:00, 21:30 at
   accessibility5 and iPhone SE width. Done when the previews render and
   the macOS and iOS builds pass, and closing Settings (sheet; Mac red
   button and ⌘W) after moving Starts applies it. Commit.
3. **Docs for PR 1.** SPEC Step 2 and the Settings bullet's evening-start
   sentence, the ADR for D1 in `docs/adr/` and its terms in `CONTEXT.md`
   (with `/domain-modeling`, per `docs/agents/domain.md`). The todo stays
   unticked until PR 2. Verify (`xcodegen generate && xcodebuild test
   -scheme DailyPlanner -destination 'platform=macOS'
   CODE_SIGNING_ALLOWED=NO`, `xcodebuild build` for macOS and an iOS
   simulator) and the PR 1 manual checks (Starts, Settings closing, Plan
   switching at 21:29/21:30, a hand pick surviving). Open PR 1.

**PR 2: the reminder** (D3, D5, D6, the rest of D7, D8–D10, E1–E8),
branched from PR 1 or from `main` once PR 1 is merged:

4. **Spike, not committed, under a throwaway bundle id** (`xcodebuild …
   PRODUCT_BUNDLE_IDENTIFIER=de.lucaveh.DailyPlanner.spike`), because a
   Mac's notification permission can't be reset from the command line and
   the first prompt can only be seen once per bundle id. It can run while
   PR 1 is in review. On the Mac, the scratch build, signed the way the
   app is now (`codesign -dv` shows which), requests permission and fires
   a reminder a minute ahead. Record: what `requestAuthorization` returns
   or throws (domain, code); what closing the prompt banner without
   answering does to the pending call; the order of `didFinishLaunching`,
   `didBecomeActive` and `didReceive` on a cold launch from a click, and
   when the launch window becomes visible. On the iOS simulator, `xcrun
   simctl push` with the category (notifications allowed first) reaches
   `didReceive` from a cold launch through the completion-handler
   delegate (E6). On both, log which thread the delegate is called on.
   Three outcomes, each with its action:
   - **Throws:** stop and ask (R1): ship the Mac showing D6's
     not-allowed line, try a free personal team, or wait for the developer
     account.
   - **Granted and delivered:** go on.
   - **Granted but nothing delivered:** stop and ask too; shipping would
     make "Scheduled daily." a false success on the Mac.

   Write the results into a "Spike results" section of this plan before
   step 5.
5. **Support and tests, test first.** `NotificationAccess`, `TapWindow`,
   `EveningReminderStatus`, `EveningReminderRequest`,
   `EveningReminderMachine`, `PlanStep`'s `sessionOpenedAt:` and
   `PlanActivation`'s `tap` event, with their tests. Add a pregate guard
   to `.gstack/pregate.json` that fails when `DailyPlanner/Support` or
   `DailyPlanner/Models` imports `UserNotifications`
   (`! grep -rlE '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import([[:space:]]+(struct|class|enum|protocol|func|var|let|typealias))?[[:space:]]+UserNotifications' DailyPlanner/Support DailyPlanner/Models`,
   which also catches `@preconcurrency import` and `import struct …`),
   so a slip shows as a clear message, not a crash in the test bundle.
   (Since #135 the guard is `! grep -rlw UNUserNotificationCenter
   DailyPlanner/Support DailyPlanner/Models`: Support may import the
   framework, but the center stays in `Services`.)
   Done when the macOS tests pass. Commit.
6. **The service and the app.** `EveningReminder` and its forwarder, the
   delegate in `init`, activation, environments, the DEBUG arguments (E8).
   Done when launching with `-eveningReminderTest 10` logs `reminder.test
   scheduled in 10 s` (or the skip reason) and the banner arrives. Commit.
7. **Settings.** The Daily reminder row, its status line and the footer's
   last sentence, the sheet's self-dismissal on a tap, every D6 preview,
   Open System Settings with its fallback. Done when every preview renders
   and the macOS and iOS builds pass. Commit.
8. **The tap.** The pending tap in `EveningSessionHandling` (E4a), `openEveningSession()` and
   `sessionOpenedAt`, E4's Mac window rule and the safety net with the
   shared `mainWindows` and `openMainWindowIfNone()`, `planWindows`,
   removing delivered reminders when Plan is shown. Done when an E8 tap
   lands on Plan from the background and from a cold launch, and on the
   Mac in the front window with another app in front. Commit.
9. **Docs for PR 2.** SPEC's reminder sentences (Settings and Step 1),
   tick the todo, and a status note at the top of this plan. R12's
   rollback note goes in the PR description.
10. **Verify.** The test and build commands from step 3, then the manual
    checks below. Open PR 2.

## Tests

Hostless, in `DailyPlannerTests`. The pure date tests (`EveningTimeTests`,
`PlanDayTests`) use a fixed Europe/Berlin calendar, as `PlanDayTests` does,
and hold the DST cases. The new `PlanStep` cases are built like the existing
ones, in `Calendar.current` from `store.day(0)` with the `at(_:)` helper
(extended to take minutes), because `DayReview.unreviewedDays` and
`Block.day` use `Calendar.current`; a Berlin calendar there would only pass
on a Berlin-zoned machine.

- **`EveningTimeTests`** (new):
  - The default is 18:00. 12:00 and 23:59 are kept. 11:59, 24:00, −1 and a
    huge value read as 18:00.
  - 21:30 gives hour 21 and minute 30.
  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:00 and
    00:10 are false. The same 21:29/21:30 pair holds on 29 March and
    25 October 2026 (DST days), which an elapsed-seconds implementation
    would get wrong.
  - `init(date:)` clamps: 02:30 gives 12:00 and 23:59 stays, never 18:00.
  - `date(on:)` and `init(date:)` round-trip 21:30 on an ordinary day and on
    both DST days of 2026 (29 March, 25 October).
- **`PlanDayTests`:**
  - The existing cases pass with `EveningTime.default`.
  - With 21:30: 21:29 is today, 21:30 tomorrow, 23:59 tomorrow, 00:10 the next
    day today; 21:29 and 21:30 also on both 2026 DST days.
  - **A later start, next activation** (D4): P tomorrow applied at 19:00
    under 18:00, resolved at the next activation (19:05) under 21:00, gives
    today.
  - **An unaffected hand pick stays:** Today picked at 19:00 under 18:00,
    resolved under 18:30, stays today.
  - **An earlier start:** P today applied at 17:00 under 18:00, resolved
    under 16:00, gives tomorrow.
  - **The tap's day** (D3): at the reminder minute the standard day is
    tomorrow; at 08:00 the next morning it's that day.
  - **The tap and an activation commute** (R3): after a tap sets P and the
    applied standard day to the standard day, `resolved` at an activation a
    minute later returns the same day; and a tap after an activation sets
    the same day `resolved` gave.
- **`PlanStepTests`:**
  - With the start at 21:00 and P tomorrow, today isn't unreviewed at 20:59
    and is at 21:00.
  - **Skips (unchanged rule):** a skip at 08:00 still hides review at 21:30;
    yesterday's skip never counts; no skip never hides review.
  - **E5:** a skip at 21:10 with `sessionOpenedAt` 21:30 doesn't hide review;
    a skip at 21:40 after that tap does; a morning skip with a tap at 21:30
    doesn't; a skip at the same instant as the tap does ("not before");
    a tap at 23:50 and a skip at 00:10 the next day does (the skip is on
    the new today and after the tap; the `step(planDay:hour:)` helper
    gains a `today:` offset, since it hard-codes `startOfDay(0)`).
- **`EveningReminderMachineTests`** (new; the transitions E2 describes):
  - Turn on when not asked: `requesting` and a `request` effect; a grant
    for the current generation stores On and wants a reconcile; a denial
    leaves Off.
  - Turn on when granted: `store(isOn: true)` and a reconcile, no
    `request`; when denied: `store(isOn: true)`, no `request`; while
    `checking`: ignored. Turn off while idle: `store(isOn: false)` and a
    reconcile.
  - **The iOS race:** turn on → `statusRead(.granted)` →
    `requestFinished(gen, .granted)` stores On exactly once; the same order
    with denied stores nothing; `requestFinished(.granted)` →
    `statusRead(.granted)` stores no second time.
  - `requestFinished(.failed(.notAllowedForBuild))` and `.failed(.other)`
    give their own `turnOnFailed` cases.
  - **Independent states:** during an unanswered prompt, a Starts edit's
    reconcile (success or failure) and an activation's `notDetermined`
    read leave `request` at `requesting`; a request failure leaves
    `schedule` as it was.
  - **Stale reads:** two reads started, the newer finishing `granted`
    first and the older `denied` after it: access stays `granted` and
    nothing is removed; a read started before a request finished is
    ignored after it.
  - **Abandon then grant** (the Mac): turning off while `requesting` goes
    `idle`; the late grant updates access and never emits
    `store(isOn: true)`.
  - **Unanswered prompt:** a status read of `notDetermined` keeps
    `requesting`; turning off clears it; a new turn-on starts a new
    generation and a new `request`.
  - A second turn-on during the same request emits no second `request`.
  - A determined status clears `requesting` and `turnOnFailed(.other)`,
    not `.notAllowedForBuild`; a successful request clears that.
  - **Serialized reconcile:** a reconcile wanted while one is in flight
    runs once more after it; a pass failing while another is wanted
    neither removes the request nor sets `scheduleFailed`; the last pass
    failing does both; the next success returns `schedule` to `ok`.
  - Nothing is added or removed while access is `checking`.
- **`PlanActivationTests`** (new; `RootView`'s three entry points):
  - **Regression (#37's `activate()`):** with the default 18:00 start and
    no tap, `activate` gives the P and applied standard day that
    `RootView.activate()` gives now (`RootView.swift:80-88`): the first
    activation takes the standard day; a hand pick survives an activation
    whose standard day didn't change; a changed standard day replaces it;
    P stays on today or tomorrow.
  - Activation, Settings closing and a tap in every order give the same
    P, applied standard day and applied evening for the same `now` and
    stored start.
  - A tap sets `sessionOpenedAt` and moves P off a hand-picked Today;
    activation and Settings closing never touch `sessionOpenedAt`.
  - Settings closing with a new start applies it; with the same start it
    changes nothing (a hand pick survives), also when the evening start
    passed while Settings was open (opened 17:55, closed 18:05).
  - Before the first activation, a nil `appliedEvening` reads the stored
    start.
- **`TapWindowTests`** (new): the key window is a main window → it; the
  key window is Settings (not a main window) → the front main window; only
  minimised windows → the front one; none → nil.
- **Not hostless-testable, checked by hand:** running the reducer's
  effects against the notification center, the window observers, and the
  log lines (manual checks). The transitions themselves are tested through
  `EveningReminderMachine` and `PlanActivation`.
- **`EveningReminderStatusTests`** (new): every row of D6 for both stored
  values: checking (stored value, disabled, hint "Checking notification
  settings"); not asked (Off, enabled); asking (On; disabled with no line
  on iOS, enabled with the Mac line on the Mac); granted on ("Scheduled
  daily.") and off (no line); denied on (On, enabled, the Blocked line,
  button) and off (Off, "Notifications are off for Daily Planner.",
  button); turning on failed, not allowed for this build and other
  error (Off, each line; the other-error row has the button); scheduling
  failed (On, its line). Precedence: checking beats everything, then
  asking; turning on failed beats denied; denied beats scheduling failed; scheduling failed
  beats "Scheduled daily.".
- **`EveningReminderRequestTests`** (new):
  - No request when the reminder is off, whatever the access.
  - No request when unknown, not asked or denied, even when on.
  - The daily and test identifiers differ, and both share the category.
  - When on and allowed: hour and minute from the evening start, the
    identifier, category, title and body.
  - The trigger components hold only an hour and a minute (no day, no time
    zone), so the request repeats daily on the wall clock.

Not unit-tested, since there's no host: the notification center calls, the
delegate, and the views. The checks below cover them.

## Manual verification

**PR 1's checks** are the ones about Starts: Settings opens with Evening
Session first and Starts at 18:00; moving Starts with the sheet in front
doesn't change Plan until the sheet closes; closing the Mac Settings
window (red button, ⌘W) applies it; Plan opens on Today at 21:29 and on
Tomorrow with today's review at 21:30 for a 21:30 start (use
`-clockOffsetMinutes`); a hand-picked side survives an activation; the
layout at iPhone SE width and accessibility5. Every other check is PR 2's.

**Commands** (copy-paste):

```bash
xcodegen generate
xcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
xcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -eveningReminderTest 10
xcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -eveningReminderTest 10 -clockOffsetMinutes 600
xcrun simctl push booted de.lucaveh.DailyPlanner reminder.apns
xcrun simctl spawn booted log stream --predicate 'subsystem == "de.lucaveh.DailyPlanner" AND category == "Reminder"'
log stream --predicate 'subsystem == "de.lucaveh.DailyPlanner" AND category == "Reminder"'
```

`reminder.apns`:

```json
{"aps":{"alert":{"title":"Evening Session","body":"Time to look back on the day and plan ahead."},"sound":"default","category":"evening-reminder"}}
```

On the Mac, quit any running scratch instance first (`open -n` starts a
second one, and two delegates compete for the tap). Build with a scratch
bundle id so permission and defaults don't touch the real app (`xcodebuild build -scheme DailyPlanner -destination
'platform=macOS' PRODUCT_BUNDLE_IDENTIFIER=de.lucaveh.DailyPlanner.check`)
and launch the built app with `open -n <path to the .app> --args
-eveningReminderTest 30`.

**iOS simulator (iPhone 17 Pro).** To reset permission, delete the app and
install it again. To get a reminder soon, use `-eveningReminderTest N` (E8),
with `-clockOffsetMinutes` in the morning so the tap runs the evening path,
or set Starts a minute or two ahead.

- Settings opens with Evening Session first: Starts 18:00, Daily reminder
  off. Turning it on shows the system prompt, with the toggle On and
  disabled behind it. Allow leaves it on with "Scheduled daily.".
- With the Settings sheet open, a tap closes the sheet and shows Plan.
- With a block on today, background the app. The banner arrives at the minute
  with sound. A tap opens Plan on Tomorrow with today's review first.
- After pressing "Skip to Plan" in the evening, a tap still shows the review
  (E5).
- Launching with `-eveningReminderTest 10`, then backgrounding the app: the
  test reminder arrives after 10 seconds, and a tap opens the session (E8).
- With the app in front on Today, the banner shows without sound; a tap
  switches to Plan. With Plan already up, no banner shows.
- Cold launch: with notifications allowed (`simctl push` delivers only to
  an app that may show notifications), kill the app, then
  `xcrun simctl push booted de.lucaveh.DailyPlanner reminder.apns` with
  `"category": "evening-reminder"` in `aps`. A tap launches the app on Plan.
- With Today picked by hand in the evening, a tap moves Plan to Tomorrow
  with today's review first (D3).
- Don't Allow at the prompt: the toggle goes back Off, with the button.
  Turning it on then shows the Blocked line without a prompt; the button
  opens the app's notification settings. Allowing there and coming back
  shows "Scheduled daily.".
- On, then notifications denied in the Settings app: the toggle stays On
  with the Blocked line, and can be turned off there. Allowed again with it
  On: the reminder fires (D6's kept choice).
- With the Settings sheet in front, moving Starts doesn't change Plan
  behind it; closing the sheet applies it, P and review together (D4). On
  the Mac, closing the Settings window does the same.
- VoiceOver: "Evening session starts", "Evening reminder" with its status
  line, and the disabled hint while asking. The status line isn't announced
  by itself.
- Layout: iPhone SE width and accessibility5 text in the denied and failed
  states; nothing truncated, the button reachable at the medium detent.
- A delivered reminder stays in Notification Center after opening the
  Backlog, and disappears once Plan is shown (D5), also the next morning.
- Tapping Daily reminder twice quickly on a fresh install shows one prompt.
- Console, filtered to category "Reminder", shows the reconcile outcome on
  each activation and the tap being taken.

**iPad simulator:** two windows side by side; a tap switches only one.
With one window in the background (Stage Manager or App Switcher) and one
in front, a tap switches the front one, and a background window left on
Plan doesn't suppress the banner.

- With the reminder on and Plan open on Tomorrow (picked by hand) across
  the start, the banner is suppressed and today's review appears at the
  start without leaving the window (D5); on Today, nothing changes.

**Mac** (scratch bundle id, see Commands: notification permission, pending
requests and defaults are per bundle id, so `CFFIXED_USER_HOME` alone
doesn't isolate them. The store's folder is a fixed path, so the cold-launch
check below opens the real store: it only reads unless you finish a review;
back it up first or run that check last):

- ⌘, › General shows Evening Session first. Turning Daily reminder on shows
  the Mac's prompt at the top right, with the toggle On and still enabled
  and "Allow notifications in the alert at the top right of the screen.
  Don't see it? Look in Notification Center." (or "Couldn't turn on the
  reminder…" if R1 bites). Allow shows "Scheduled daily.".
- With the Settings window key (set Starts a minute ahead, or use E8), a
  click on the banner brings the front main window forward on Plan; with
  only Settings open, a main window opens on Plan.
- The 460-point Settings window shows the denied and failed states without
  truncation; Tab moves through Starts, Daily reminder and the button.
- The reminder shows with the app in front, in the background, and quit. A
  click on it while quit launches one window on Plan: launch with
  `-eveningReminderTest 30`, quit within the 30 seconds, then click (E8).
- With every window closed and the app running, a click opens one window on
  Plan.
- With the prompt banner closed unanswered, the asking line stays (the
  request is still pending) and the toggle can be turned off, which clears
  it (E2).
- Console shows `reminder.tap dropped …` when a tap finds no window to
  open, and `reminder.suppressed plan up` with Plan in front.
- With two windows and the app in front, the key window switches.
- With two windows and another app in front, clicking the banner switches
  the front window and leaves the one behind as it was (E4's Mac rule).
- With the prompt banner unanswered, turning the toggle off clears the
  asking line; allowing afterwards in Notification Center doesn't turn the
  reminder back on.
- Closing the Settings window (red button and ⌘W) right after typing a new
  Starts time, without leaving the field, applies it to the main window at
  once (D4).
- Typing "2130" into the Starts field, in a 24-hour and a 12-hour locale,
  ends at 21:30 without passing through 18:00 (D2's clamping). If the
  picker's `in:` range rejects partial input on the Mac, drop `in:` there
  and rely on the clamping setter.
- With two windows, one left on Plan and minimised and the other on
  Today in front, the reminder shows as a banner (no suppression), and a
  Backlog visit leaves it in Notification Center.
- Cold launch from a banner click (E8 with 30 s, quit, click): the launch
  window takes the tap even when it attaches late; Console shows
  `reminder.tap taken` (or `waiting` before it).
- Turning notifications off in System Settings and coming back: the toggle
  stays On with the Blocked line, and Open System Settings lands on
  Notifications (at the app if `id=` works).

## Spike results

Step 4, run 2026-11-14 on macOS 26 (Darwin 25.6) and the iPhone 18 Pro
simulator, from a scratch copy of the project (nothing committed).

**Mac: `requestAuthorization` throws for a scratch bundle id, and not for the
real one.** Each build asked at launch and logged the outcome:

| Build | Bundle id | Signing | Result |
| --- | --- | --- | --- |
| `xcodebuild … CODE_SIGNING_ALLOWED=NO` | `de.lucaveh.DailyPlanner.spike` | ad hoc, linker-signed | Throws at once, no prompt: `UNError` code 1 (`notificationsNotAllowed`; the log redacts the domain), `add(_:)` throws the same, status stays not determined |
| Manual signing with the Apple Development identity (team `ML653KKUT4`, hardened runtime, no provisioning profile: the same as the Xcode build in DerivedData) | `….spike` | team | Throws the same |
| Same signing | `de.lucaveh.DailyPlanner` | team | Doesn't throw: the call stays pending, which is the prompt waiting for an answer |

What follows:

- **R1 doesn't block the Mac for builds signed the way the author's Xcode
  signs them**, since the real bundle id gets as far as the prompt. D6's "not
  allowed for this build" row is the real outcome for unsigned command-line
  builds (`CODE_SIGNING_ALLOWED=NO`) and for any scratch bundle id.
- **The Mac checks in "Manual verification" can't use a scratch bundle id**:
  it throws before any prompt, so the permission, the pending request and the
  delivery can only be checked with the real id and Xcode's signing. That
  uses up the one-time prompt for the real app; `-eveningReminderReset`
  doesn't reset it. (The scratch id still works for the Settings and window
  checks that don't need notifications.)
- **Not run:** the Allow click on the Mac prompt, so "granted but nothing
  delivered", what closing the prompt banner does to the pending call, the
  order of `didFinishLaunching`, `didBecomeActive` and `didReceive` on a cold
  launch from a click, and the delegate thread on the Mac are still open. The
  scratch app launched from the terminal wasn't activated (no
  `didBecomeActive`, no key window), so that order isn't recorded either.

**iOS simulator:**

- With notifications allowed, `requestAuthorization` returns `true` and the
  status reads authorized; `add(_:)` succeeds and the request is pending.
- **The alert's dismissal reactivates the app about 0.4 s after the request
  returns** (`didBecomeActive` logged after the completion), so the status
  read that activation starts lands after it here; the reducer handles either
  order.
- The reminder is delivered with the app in the background, and shows on the
  lock screen.
- **E6:** `Task { @MainActor in completionHandler(…) }` is a Swift 6 sending
  error even with `@preconcurrency import UserNotifications`: the completion
  handlers aren't imported as `@Sendable`. A `nonisolated(unsafe)` local copy
  of the handler compiles and is what `EveningReminderDelegate` uses.
- **Not run in the spike:** the delegate's calling thread and the cold-launch
  tap (the simulator tool couldn't tap a banner in time). The shipped service
  logs `main=` with `reminder.tap received`; it reads `main=true` there,
  because the forwarder hops to the main actor first, so the thread the
  system calls on is still unrecorded.

**With the shipped code on the simulator** (E8's `-eveningReminderTest`
and `simctl push`): Settings shows the toggle and "Scheduled daily." after
Allow, with the toggle On and disabled behind the prompt; a reminder tapped in
the foreground opens Plan on Tomorrow (clock moved to 18:30 with
`-clockOffsetMinutes`) and logs `reminder.tap taken by window scene`; the same
tap with the Settings sheet open closes the sheet; a reminder arriving with
Plan in front is suppressed (`reminder.suppressed plan up`). A cold-launch tap
was not got through.

## Risks

- **R1: The Mac without a development team.** The Mac build is signed to run
  locally. The notification center may refuse an app without a proper
  signature ("Notifications are not allowed for this application"); reports
  on ad-hoc signing are mixed. The spike (step 4) checks this before anything
  is built on it. If it fails, a free personal team (an Apple ID in Xcode, no
  paid account) may be enough; that's a `project.yml` change for you to
  approve.
- **R2: A tap that launches the app.** It can arrive before any `RootView`
  exists. The pending flag, taken in `activate()`, `onChange`,
  `onAppear` and (Mac) when the reader attaches or the window becomes
  key, covers it. On the Mac, a cold launch must not open a second
  window: the safety net runs only once a main window has attached since
  launch, and a launching tap is taken when the launch window's reader
  attaches (E4). Checked by hand.
- **R3: Tap and activation order.** They can run in either order. Setting the
  applied standard day makes them commute (E4); `PlanActivationTests`
  check every order, and the wiring is checked by hand on both platforms.
- **R4: Swift 6 and the delegate** (E6). The `nonisolated` forwarder reads
  only the category and action identifiers, so nothing main-actor crosses. The spike confirms the
  calling thread.
- **R5: Sheets with input stay up.** A task opened from the Backlog, the
  estimate prompt, or a Mac sheet stays over the window, and the tab changes
  behind it. Accepted: closing them could lose input. The Settings sheet,
  which holds none, closes itself (E4).
- **R6: Focus and Scheduled Summary** can hold the reminder back, and a user
  can turn every notification style off. Since 2026-12-06 Settings' status
  line says so while the reminder is on, from `UNNotificationSettings`
  (`NotificationDelivery`): "Won't show: …" names the places that are off
  (iOS: Lock Screen, Notification Center and Banners; the Mac: the alert
  style and its two switches), "May come late: Scheduled Summary holds it
  until your next summary." while Time Sensitive is off for the app, both
  with Open System Settings, in secondary
  (not an error). A place that's on counts as shown whatever `alertSetting`
  reads, so "won't show" is never said while the reminder still lands
  somewhere; banners off with a place on isn't warned. Focus can't be read
  ahead of time (`INFocusStatusCenter` only says whether one is on now), so
  the footer's general sentence covers it. Since 2026-12-08 (#135) the
  weekday reminders, the snooze and the DEBUG test reminder are Time
  Sensitive, so Scheduled Summary doesn't hold them and a Focus that allows
  Time Sensitive notifications lets them through. The trade-off: it then
  gets through on every chosen weekday, also when the session is already
  done. Turning off Time Sensitive for the app in system Settings puts it
  back at the normal level, and the "May come late" line back.
- **R7: Deep links into System Settings.** iOS's notification-settings URL
  should land on the app's page, but the general settings link already lands
  on the Settings root on the iOS 26 simulator (TODOS). The Mac's `id=`
  parameter is undocumented. Fallback: the Notifications pane.
- **R8: Which window switches** with several iPad windows is arbitrary, as
  for the morning gate (E4). Accepted. On the Mac the key-or-front rule
  decides.
- **R9: Overlap with the parallel batches.** See "Local changes". The
  `PlanDay` and `PlanStep` signatures change in PR 1, so another branch
  that adds a call has to pass the evening start. Whoever merges second
  rebases; PR 1 is small, so it should go first.
- **R10: The un-skip reaching `PlanView`.** Gone with E5: `sessionOpenedAt`
  is a value `PlanStep` reads, not an `onChange` a hidden tab might miss.
- **R11: Two devices** (D8). Once synced, each fires its own reminder if it's
  on (by design), and the evening start should sync first (todo).
- **R12: Rolling back leaves the reminder firing.** The repeating request
  lives in the system, not the app, so reverting this PR keeps it firing
  with nothing to turn it off but System Settings. Rollback: turn Reminder
  off before installing the reverted build, or keep one line in the revert
  that removes the `"evening-reminder"` request at launch.
- **R13: Settings closing on the Mac.** The Settings window is hidden, not
  torn down, so `onDisappear` isn't reliable there; the plan uses
  `NSWindow.willCloseNotification` for that window, which the spike
  confirms (D4). If it fails, a new start applies at the next app switch.
- **R14: Concurrent permission and scheduling calls.** The Mac prompt can
  be abandoned and answered later, and `reconcile()` can be called several
  times a second. Separate `request` and `schedule` states, request
  generations, status-read ids and serial reconcile passes keep a late
  answer, a stale read or a stale failure from overwriting newer state
  (E1, E2); the reducer's tests cover the orders.
## Docs

**`docs/SPEC.md`:**

- Settings: replace the Evening reminder bullet with "**Evening session**
  (default 18:00): when your evening starts. From then, Plan opens on
  Tomorrow and reviews today. An optional daily reminder at that time (off by
  default) opens the evening session."
- Step 2, first bullet: "A Today · Tomorrow switch picks the day: Today
  before the evening start (Settings, default 18:00), Tomorrow from it, or
  either by hand. Review covers the unreviewed past days, plus today when
  Tomorrow is chosen from the evening start (a day still under way isn't
  reviewed)."
- Step 1, after its first paragraph: "The evening reminder opens review
  again, even after **Skip to Plan**."

**`docs/TODOS.md`:** tick the item in PR 2. The follow-ups in "Not in this slice"
(offering the reminder from Plan, a Snooze action, a skip that ends at the
evening start, weekday selection, an App Intent, a Focus hint, syncing the
evening start) are added during this review.

**`docs/adr/0001-evening-start.md`** and **`CONTEXT.md`** (PR 1): the D1
decision, and the terms "evening start", "standard day" and "evening
session".

PR 1 writes SPEC's Step 2 bullet and the Settings bullet's first two
sentences ("**Evening session** (default 18:00): when your evening starts.
From then, Plan opens on Tomorrow and reviews today."); PR 2 adds the
reminder sentence and the Step 1 sentence.

## Open questions

Put to the user on 2026-11-13, with a recommendation each, and answered on
2026-11-14 at the /autoplan gate: all four as recommended (Q1: start bell,
so UC1 keeps one time), plus UC2: two PRs. The decisions above are the
answers.

1. **Is the reminder a start bell or a backstop (D1 and D5 together)?**
   Recommended: a start bell. One "Starts" time, default 18:00, is both
   when Plan turns to Tomorrow and today becomes reviewable and when the
   reminder fires, every day; it's used even with the reminder off. Cost:
   today can't be reviewed before it, so a late time can't double as a
   backstop. Alternative, a backstop: two times, an evening start and a
   later reminder that fires only if the session isn't done (a rolling
   schedule of one-off requests, which can also skip weekdays).
2. **How precise is the time, and which range (D2)?** Recommended: any
   minute, 12:00–23:59. Alternative: whole hours, like the Timeline pickers.
3. **What does a tap open (D3)?** Recommended: Plan on the standard day for
   the moment of the tap, review first (clearing a Skip), so a stale tap the
   next morning gets the morning flow. Alternative: always tomorrow.
4. **Permission (D6)?** Recommended: asked when you turn it on, with the
   toggle On while the prompt is up (disabled on iOS, where the alert is
   modal; enabled on the Mac, where it's a banner); when denied, the toggle
   keeps your choice (you can still turn it off) with a "Blocked" line and
   Open System Settings, and an On reminder comes back when notifications
   do.

Also check: per device for now, with the evening start to sync before
CloudKit (D8), and the text "Evening Session" / "Time to look back on the
day and plan ahead." (D9).

The bullets that follow are the review's log of accepted requirements,
oldest first. Later bullets replace earlier ones, and where any bullet
conflicts with the plan above, the plan above is what to build.
**Superseded, do not build:** a `NewTaskRoute` change or `EveningSessionRoute`;
iOS `targetScene` routing; `.openEveningSession` posts; `isSameSession` or an
instant on the pending tap; a `TimelineView` in `PlanView`; D11's skip
rules; a `silenced` state; `nextFire` and the "Next reminder" line;
`NotificationAccessTests` (the tests are `EveningReminderStatusTests`);
`settingsClosedCount` (Settings closing is a `.settingsClosed` post);
`@Environment(\.appearsActive)` for the Mac tap (E4's key-or-front rule);
the async delegate methods with `await MainActor.run` (E6 uses the
completion-handler forms); removing delivered reminders only after the
evening start (D5 has no time gate); the Mac safety net after a tap that
launched the app; "the next activation clears the asking line".


<!-- autoplan-accepted:ceo -->
- D11: "Skip to Plan" pressed before the evening start hides review only until the evening start; pressed after it, until midnight. `PlanView` stores the skip's instant; `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)` decides. Tests: skip at 08:00 hides review at 20:59 and not at 21:00 (start 21:00); skip at 21:10 hides at 23:59; yesterday's skip never counts; no skip never hides. Manual: morning skip, then Plan after the start shows review.
- On the Mac the reminder tap reuses `NewTaskRoute.resolve` with `actsBehindCovers: true` (covered key main window → `.act`, key sheet → `.act` on its owner, Settings key → `.raise` the front uncovered main window, else the front one, none → `.noWindow`); existing ⌘N cases keep `.blocked`. On iOS the tap goes to the `targetScene`'s HostWindow, else the first. Tests in `NewTaskRouteTests` (including front covered, next uncovered raised). No `EveningSessionRoute` type.
- E8: DEBUG-only `-eveningReminderTest N` schedules one extra one-off reminder N seconds after launch under its own identifier `"evening-reminder-test"`, with the daily category and text; `reconcile()` never touches it; delivered-removal removes both identifiers; needs notifications allowed. Test: the identifiers differ and share the category. Manual: iOS tap after 10 s; Mac quit within 30 s, click launches one window on Plan.
- D7: with the reminder on and allowed, the footer ends "Next reminder: today at <time>" or "tomorrow at <time>" from `EveningTime.nextFire(after:calendar:)` on `Date.now` (not `DayClock`), in a `TimelineView(.everyMinute)`, time formatted `.formatted(date: .omitted, time: .shortened)`. Tests: 21:29 → today 21:30; 21:30 and 23:00 → tomorrow 21:30; 28 March 2026 22:00 (Berlin) → 29 March 21:30.
- TODOS gains "Offer the evening reminder from the Plan tab" and "A Snooze action on the evening reminder".
- (Spec review round 1) E5: `RootView.sessionOpenedAt` is set by each tap and passed through `PlanView` to `PlanStep`, which ignores a skip made before it; no `onChange`. Tests: skip 21:10 with tap 21:30 doesn't hide; skip 21:40 after it does; a next-morning tap clears yesterday's evening skip.
- (Spec review round 1) A tap with no window to post to sets `EveningReminder.pendingEveningSession` on both platforms; `RootView` takes it in `onAppear` and in `activate()`. On the Mac before `didFinishLaunching` it only sets the flag; after it, one main-queue turn later, it opens a main window only if none exists. Manual: iOS cold-launch push lands on Plan; Mac quit and no-window cases open exactly one window.
- (Spec review round 1) `NotificationAccess.unknown` before the first read: toggle shows the stored choice, disabled; `reconcile()` does nothing. Test in `NotificationAccessTests` and `EveningReminderRequestTests` (unknown → no request).
- (Spec review round 1) `EveningTime.isEvening` uses hour/minute components; tests on both 2026 DST days (21:29 false, 21:30 true) and `PlanDay.standard` with 21:30 on those days.
- (Spec review round 1) D11 judges the skip against the current evening start; test: skip 19:00 under a 21:00 start hides at 20:59, not at 21:00. "Skipped" previews pass `now` as the skip.
- (Spec review round 1) The center's delegate is the instance stored via `_reminder = State(initialValue:)`.
- (Spec review round 1) The Docs section carries final SPEC sentences for Settings, Step 1 (Skip to Plan) and Step 2, keeping "(a day still under way isn't reviewed)".
- (Spec review round 2) `pendingEveningSession` holds the tap's instant; `RootView` also takes it in `onChange(of:)`; it's dropped without acting once `PlanDay.isSameSession(tap, now, evening:)` is false. Tests: `isSameSession` cases (21:30/23:59, 21:30/00:10 next day, 21:30/08:00 next morning same; 21:30/21:30 next evening different).
- (Spec review round 2) `NotificationAccess.silenced` (authorized, with alert, lock screen and Notification Center settings all disabled): stored choice shown, enabled, no next-reminder line, footer "Daily Planner's notifications are set not to show. Choose a style in System Settings to see the reminder." and Open System Settings; the request is still scheduled. `.ephemeral` mapped behind `#if os(iOS)`, unknown future statuses as `denied`. `shownValue(isOn:)` replaces E3's toggle formula. Tests in `NotificationAccessTests` and `EveningReminderRequestTests`. Manual: silenced footer on iOS and Mac.
- (Spec review round 2) `SettingsView` and `RootView` read `EveningReminder` as an optional environment value; existing previews keep compiling.
- (Spec review round 2) D3 states that a tap moving P clears an open review's carry-over choices (accepted).
- (Spec review round 2) `PlanView` wraps its step in `TimelineView(.explicit([next evening start]))`, so a morning skip ends and today joins review at that minute without other redraws (R13 accepts the mid-use swap). Manual: Plan open across the start with Tomorrow by hand and a skip (iOS), and the Mac in front all evening.
- (Spec review round 2) `EveningReminder.init` starts the first settings read in a `Task`; `refresh()` = read settings, `reconcile()`, remove delivered; runs after the first read and on each activation.
- (Spec review round 2) Mac route handling: `.act` posts; `.raise` un-minimises, `makeKeyAndOrderFront`, posts; `.noWindow` per the flag rule; `.blocked` treated as `.noWindow`. `NewTaskRoute`'s doc comment names both callers. iPad: `targetScene`'s window, else a `.foregroundActive` one, else the first.
- (Spec review round 2) New `PlanStep` cases are built in `Calendar.current` from `store.day(0)` (`at(_:)` extended to minutes); DST cases live in `EveningTimeTests` and `PlanDayTests` with the Berlin calendar.
- (Spec review round 2) Mac with no window: a running app (launched and active before the tap) calls `openMainWindow()` at once and clears the flag if that fails; a tap that launched the app only sets the flag; after the first `didBecomeActive`, one main-queue turn later, a window opens only if the flag is still set and no app window is visible (`NSApp.windows`).
- (Spec review round 2) The center's delegate is a small `NSObject` forwarder held strongly by the service.
- (Spec review round 3, replaces the round-2 `TimelineView` bullet and the D11 rule in the first bullet) No `TimelineView` in `PlanView`. A skip counts when it's on today and either on the same side of the current evening start as now or P is today; so a morning skip stops hiding review once it's the evening and P is Tomorrow, and holds while P stays Today. P never flips mid-use. Tests: skip 08:00 hides review at 21:30 with P today, not with P tomorrow. Manual: app left open on Today across the start keeps planning; backgrounding and returning shows review on Tomorrow; Tomorrow by hand plus a morning skip shows review on the next redraw. SPEC Step 1 sentence as in Docs.
- (Spec review round 3) `turnOn()` sets `access` from the request's result (trusting `granted`), re-reads per-style settings, returns true for `allowed` and `silenced`; on a throw it logs (Logger category "Reminder"), re-reads `access`, returns false. `refresh()` never moves `allowed`/`silenced` back to `notDetermined`. The spike records the Mac's result.
- (Spec review round 3) `NewTaskRouteTests` add `key: nil, main: [B, A], covered: [B]` → `.raise(A)` and both covered → `.raise(B)` under `actsBehindCovers: true`.
- (Spec review round 3) E8 schedules only when N > 0.
- (Spec review round 3) Manual check after Don't Allow then allowing in System Settings: toggle Off and enabled, turning on schedules without a prompt; separate check On → denied → allowed shows On and fires.
- (Spec review round 3) `wanted` gives a request for `allowed` and `silenced`; D7's footer names the silenced sentence too; iOS routing is `targetScene`, else `.foregroundActive`, else first (replaces "else the first" in the second bullet).
- (Spec review round 3) The pending tap's instant and the staleness check both use `Date.now` (real time).
- (Spec review round 3) The App declares `@State private var reminder: EveningReminder` without a default and sets `_reminder` once in `init`.
- (Spec review round 3, replaces the round-2 Mac no-window bullet) One rule: always set the flag; once the app is active and one main-queue turn later, if the flag is still set and no app window is visible (`NSApp.windows`), call `openMainWindow()`, clearing the flag if it returns false. The spike logs the order of `didFinishLaunching`, `didBecomeActive` and `didReceive` on a Mac cold launch.
- (Spec review round 3) The forwarder is `nonisolated final class …: NSObject, UNUserNotificationCenterDelegate`.
- (CEO voices, replaces every D11 bullet above and the round-3 skip rule) D11 is deferred to TODOS: a skip lasts the day as now, and a skip counts unless it was made before the last reminder tap (`sessionOpenedAt`). Tests: a morning skip still hides review at 21:30; a skip at 21:10 with a tap at 21:30 doesn't; a skip at 21:40 after it does. No D11 manual checks; SPEC Step 1 gains only "The evening reminder opens review again, even after Skip to Plan."
- (CEO voices, replaces every window-routing bullet above: `NewTaskRoute` reuse, iOS `targetScene`/foreground routing, `.openEveningSession`, `isSameSession`, the instant on the pending tap) The tap only sets `pendingEveningSession: Bool`; `RootView` takes it in `activate()` (first window to activate), in `onChange` when the app is already active (on the Mac only the window with `appearsActive`), and in `onAppear`. The Mac safety net stays: once active plus one main-queue turn, flag still set and no visible app window → `openMainWindow()`, clearing the flag if it fails. No `NewTaskRoute` change or tests. Manual: iOS tap from background and cold launch; iPad two windows, one switches; Mac quit, no window, and two windows (key switches).
- (CEO voices) D8: the reminder toggle stays per device; the evening start must sync before the CloudKit switch (TODO in Sync), since it decides from when today can be reviewed.
- (CEO voices, taste; replaces the silenced bullets) No `silenced` state: `NotificationAccess` is `unknown`, `notDetermined`, `allowed`, `denied`; `wanted` requests only for `allowed`; the Focus/silenced hint is a TODO.
- (CEO voices, taste; replaces "removes delivered reminders on activation") Delivered reminders (both identifiers) are removed when Plan is shown after the evening start; opening the Backlog leaves them. Manual: cue survives a Backlog visit, goes once Plan is shown.
- (CEO voices, taste; replaces D4's live re-resolve) A new start time moves P only at the next activation; reconcile reschedules at once; review eligibility follows on the next redraw. Tests: `resolved` under the new start at the next activation. Manual: moving Starts behind the sheet doesn't flip the switch; returning from background applies it.
- (CEO voices) Q1 asks D1 and D5 together (start bell vs backstop). Docs step adds `docs/adr/0001-evening-start.md` and `CONTEXT.md` terms. TODOS gain weekday selection, an App Intent, the Focus/silenced hint, the deferred skip rule, and syncing the evening start.
- (CEO Section 2) `reconcile()` sets `scheduleFailed` when `add(_:)` throws (logged); Settings shows "Couldn't set the reminder. Daily Planner tries again next time it opens." instead of the next-reminder line; the next successful reconcile clears it. Manual check only (no host).
- (CEO Section 4) `turnOn()` has an `isRequesting` guard so a second toggle during the prompt doesn't ask twice. Manual: two quick taps on a fresh install show one prompt.
- (CEO Section 4/6) `PlanDayTests` add "the tap and an activation commute": after a tap sets P and the applied standard day, `resolved` a minute later returns the same day, and a tap after an activation sets the day `resolved` gave.
- (CEO Section 8) A `Logger` category "Reminder" records reconcile outcomes, taps, who took the pending tap, and errors (debug level except errors). Manual: Console shows them.
- (CEO Section 9) R12: rolling back leaves the system-held repeating request firing; rollback turns Reminder off first or keeps a one-line removal of `"evening-reminder"` at launch in the revert.
<!-- /autoplan-accepted:ceo -->

<!-- autoplan-accepted:design -->
- The CEO accepted log above is history: where a bullet conflicts with the Implementation plan, the plan wins; a note says so above the bullets.
- D4 (replaces the CEO-voices D4 bullet): `RootView.appliedEvening`, set in `activate()` and by a tap, feeds `PlanView`/`PlanStep` and `PlanDay.resolved`; only the reminder reschedules at once. Manual: moving Starts behind the sheet changes nothing in Plan until backgrounding and returning, then P and review change together.
- D5: delivered reminders are removed when Plan is selected in an active window after the evening start (checked on tab change, activation, and a foreground arrival); `willPresent` returns no options while `planIsShown`, else banner and list without sound.
- D6 (replaces the earlier D6 table, the silenced and next-reminder bullets): `EveningReminderStatus` maps access, isOn, isRequesting, turnOnFailed, scheduleFailed and platform to the toggle value and enabled state, hint, status line (error or not) and button, per D6's table: unknown → stored, disabled; not asked → Off; asking → On, disabled, Mac line "Allow notifications in the alert at the top right of the screen."; allowed on → "Scheduled daily."; denied → stored, enabled, when on "Blocked by notification settings. Turn them on to get the reminder." + button; turning on failed → Off, "Couldn't turn on the reminder: notifications aren't allowed for this build."; scheduling failed → On, "Couldn't set the reminder. Daily Planner tries again next time it opens.". Turning on while denied stores On without a prompt. Tests: `EveningReminderStatusTests`, every row for both stored values, failure over success. Previews for every row.
- D7 (replaces the CEO-X3 next-reminder line and its `nextFire` tests): Evening Session first in the sheet and the General tab; rows "Starts" (VoiceOver "Evening session starts") and "Daily reminder" (VoiceOver "Evening reminder", disabled hints) with the status line as secondary text (red for failures); one footer: "From this time, not before, Plan switches to Tomorrow and reviews today. Any time from 12:00 to 23:59; a new time applies the next time you open the app. Focus and notification settings can delay or hide the reminder." No `nextFire`, no per-minute `TimelineView`.
- D9: body "Time to look back on the day and plan ahead."
- E4 additions: on the Mac with no main window appearing active, the front main window takes the tap and is raised; the safety net counts main windows (`HostWindow.windows`) one turn after activation; the iOS `SettingsSheet` dismisses itself on `tapCount` changes; `pendingEveningSession` clears when the app resigns active. Manual: Mac with Settings key and with only Settings open; iOS with the sheet open.
- Manual layout and accessibility checks: iPhone SE width and accessibility5 in denied and failed states; the 460-point Mac window; VoiceOver labels and hints; Mac Tab order.
<!-- /autoplan-accepted:design -->

<!-- autoplan-accepted:dx -->
- Naming: `NotificationAccess` cases `checking`, `notDetermined`, `granted`, `denied`; `EveningTime.minuteOfDay`, `hour`, `minute`; `PlanStep`/`PlanView` `skippedReviewOn:` renamed `skippedAt:`.
- `EveningReminder.phase` enum (`idle`, `requesting`, `turnOnFailed(.notAllowedForBuild | .other(domain:code:))`, `scheduleFailed(domain:code:)`); `turnOn()` returns `.granted/.denied/.failed`; `refresh()` returns `requesting`/`turnOnFailed` to `idle` on a determined status. `EveningReminderStatus` takes `access`, `isOn`, `phase`, platform; precedence asking > turning-on failed > denied > scheduling failed > granted; Mac asking keeps the toggle enabled. Tests in `EveningReminderStatusTests` for every row, the two turn-on failure lines, denied off ("Notifications are off for Daily Planner.") and the precedence pairs.
- A failed `add` also removes the pending daily request; the line reads "Couldn't set the reminder, so none is scheduled. Turn it off and on to try again; Daily Planner also tries next time it opens."
- Logging at `.notice` with `privacy: .public` and stable prefixes (`reminder.reconcile …`, `reminder.tap received/taken/dropped`, `reminder.suppressed plan up`, `reminder.request failed domain= code=`, `reminder.add failed …`, `reminder.test scheduled/skipped …`, `reminder.start corrupt, using 18:00`); errors at `.error` with domain, code, bundle id, OS version.
- `planWindows: Set<ObjectIdentifier>` replaces `planIsShown`, maintained on tab change, `onDisappear` and resign-active; `willPresent` (async, `await MainActor.run`) suppresses only while non-empty.
- D4: the evening start also applies when Settings closes (`settingsClosedCount` from the sheet's and the Mac window's `onDisappear`); footer "a new time applies when you close Settings". Manual: closing the sheet or the Mac window applies it.
- E8: schedules only when N > 0 and access is granted, else logs the skip reason; DEBUG `-eveningReminderReset` and `-clockOffsetMinutes M`. Open System Settings uses `Bundle.main.bundleIdentifier` and falls back when `openURL` isn't accepted.
- Steps: step 0 gates on Q1–Q4, UC1, UC2; the spike runs under a throwaway bundle id with three outcomes (throws / granted and delivered / granted but not delivered) and writes a "Spike results" section; per-step done-checks; a pregate guard against `UserNotifications` in Support/Models.
- Manual verification gains a Commands section (iOS build, `simctl launch` with E8 and the minutes offset, `simctl push` with the inline `reminder.apns`, log streams, Mac scratch-bundle build and `open -n`), Mac checks under a scratch bundle id with the real-store exposure stated, and checks for the abandoned Mac prompt, dropped taps and suppression logs.
- A "Superseded, do not build" list sits above the accepted-requirements log.
<!-- /autoplan-accepted:dx -->

<!-- autoplan-accepted:eng -->
- Constraints: the gate's key at `RootView.swift:27`, `openPlanIfGateIsDue` at `:93-106`; ⌘N uses `NSApp.keyWindow` and the private `mainWindows` filter; a Mac launch calls `activate()` twice, so anything taken there is one-shot.
- D4: Settings closing posts `.settingsClosed` (iOS: `onDisappear` on `SettingsSheet`'s outer `NavigationStack`; Mac: `NSWindow.willCloseNotification` for the Settings window through a reader view); every `RootView` calls `applyEveningStart()`, never `activate()`; `RootView` reads the start from `UserDefaults` when applying (no `@AppStorage`); `appliedEvening` is optional and reads the stored start before the first activation. Manual: Mac red button and ⌘W apply the start.
- D5: delivered reminders are removed whenever Plan is selected in an active window, with no evening-start gate. Manual: the cue goes once Plan is shown, also the next morning.
- D10/E4 (replaces the `appearsActive` rule): on the Mac one rule at `activate()`, `onChange` and `onAppear`: the key main window, else the first of `NewTaskCommands.mainWindows`, raised; only that `RootView` takes the flag. iOS: the first to check. The safety net runs only for an app already running (first `didBecomeActive` before `didReceive`), checks the shared `mainWindows`, and calls an injected `openMainWindowIfNone()`; a launching tap never opens a window. Manual: two Mac windows with another app in front, the front one switches.
- E1: `NotificationAccess` maps `.authorized` and `.provisional` (and iOS `.ephemeral`) to `granted`. New `Support/EveningReminderMachine.swift` (phase, request and reconcile generations; events in, effects out) and `Support/PlanActivation.swift` (activate, settingsClosed, tap → planDay, appliedStandard, appliedEvening, sessionOpenedAt).
- E2: `turnOn()` requests carry a generation; the service stores `eveningReminderOn = true` only for a current grant; `abandonRequest()` (toggle off while asking) goes `idle`, bumps the generation, and a late answer only updates access; a new turn-on after an abandon starts a fresh request; an unanswered Mac prompt keeps `requesting`; `refresh()` clears `turnOnFailed(.other)` but keeps `.notAllowedForBuild` until relaunch or success. `reconcile()` passes are serialized with one rerun flag; only the latest pass sets `phase` or removes. `planWindows` is `@ObservationIgnored`, keyed on `ObjectIdentifier(host)`, inserted on every activation and selection change while Plan is selected, no time gate. The pending tap clears on app-level `willResignActiveNotification`. `didReceive` acts only on the default action. `init` uses a local `let service`. The service owns all writes of `eveningReminderOn` (`setOn(_:)`).
- E6: completion-handler delegate methods with `Task { @MainActor in … }`; the spike runs an iOS cold-launch tap through them; if it asserts, the async forms with `await MainActor.run`, recorded in Spike results.
- E8: `-clockOffsetMinutes` and `-clockOffsetDays` build one `DayClock` when either isn't zero.
- Steps: the spike also checks the Mac Settings window's `willClose` and the iOS cold-launch tap through the chosen delegate variant; step 2 adds the two reducers; the pregate guard greps `^import UserNotifications`.
- Tests: `EveningTimeTests` add 00:00; `PlanStepTests` add a skip at the tap's instant (counts) and a tap at 23:50 with a skip at 00:10 the next day (counts); new `EveningReminderMachineTests` (grant, deny, abandon then late grant, unanswered prompt, second turn-on, status clearing, serialized reconcile with a stale failure, nothing while checking) and `PlanActivationTests` (the #37 regression contract, every order commutes, a tap sets `sessionOpenedAt` and moves P off a hand pick, Settings closing with an unchanged start keeps a hand pick, nil `appliedEvening`).
- Manual: cold-launch `simctl push` needs notifications allowed; a tap moves P off a hand-picked Today; an unanswered Mac prompt keeps the asking line until the toggle is turned off, and a later Allow doesn't turn the reminder on.
- Risks: R2 (no safety net after a launching tap), R13 (Mac Settings close detection), R14 (concurrent permission and scheduling calls).
- (Run 2, UC2) Two PRs: PR 1 the evening start (`EveningTime`, `PlanDay`/`PlanStep` evening and `skippedAt`, `PlanActivation` activate/settingsClosed, `RootView`/`PlanView`, the Starts row, `.settingsClosed` and the Mac close reader, `-clockOffsetMinutes`, SPEC Step 2 and part of Settings, ADR, CONTEXT); PR 2 the reminder (spike first, then the rest). Q1–Q4 recorded as answered. Manual: PR 1's checks are the Starts ones.
- (Run 2) `request` (`idle`, `requesting`, `turnOnFailed`) and `schedule` (`ok`, `scheduleFailed`) replace `phase`; only their own events change them. Status reads carry ids and are ignored unless latest and started after the last request finished. A granted read while requesting counts as the grant, once. Reconcile passes are strictly serial (an outcome is ignored when another pass is wanted; no reconcile generation); effects `request`, `store(isOn:)`, `reconcile`, `log`; `checking` first in the status precedence. Tests: the common turn-on/off paths, the iOS race orders, independent states during an unanswered prompt, stale reads, failure kinds.
- (Run 2) Mac tap: taken also when the reader attaches to a window and when the window becomes key; `TapWindow.pick` (Support, tested: key main, Settings key → front, minimised only, none) decides; the safety net waits for `HostWindow.hasAttachedSinceLaunch`; `reminder.tap waiting` logged. iOS: only a scene whose own phase is active takes the tap. `planWindows` counts frontmost windows only (scene active; key or main and not minimised), also for `removeDelivered()`.
- (Run 2) Mac Settings close: own reader type, observer deduplicated, `makeFirstResponder(nil)`, post next turn; `settingsClosed` is a no-op when the start equals `appliedEvening` (test: opened 17:55, closed 18:05, unchanged). The picker setter clamps into 12:00–23:59 (test: 02:30 → 12:00). Manual: ⌘W mid-typing; typing "2130" in 24- and 12-hour locales.
- (Run 2) D5: daily delivery is its own policy (repeat cases accepted); a suppressed arrival bumps `arrivals`, which `PlanView` reads to recompute without moving P. Manual: Plan on Tomorrow across the start shows review without a banner. `reconcile()` reads pending requests and skips an identical add. Footer times in the locale's format. `EveningSessionHandling` modifier holds the tap, `planWindows` and `.settingsClosed`. E6 names `@preconcurrency import` and `@Sendable` mapping. Pregate regex catches `@preconcurrency import`. `PlanStepTests` helper gains a `today:` offset.
<!-- /autoplan-accepted:eng -->
## Review record

<!-- autoplan-baseline-edits:ceo {"sourceSha256":"622b0fa053e11a845d9c21444e07802201c05b54d37cfd90a2e391e6bc5153f4","replacements":[{"oldText":"**Status (2026-11-13): planned, waiting for approval.** D1–D6 are\nrecommendations put to the user (see \"Open questions\"). No code has changed.\n","newText":"**Status (2026-11-13): planned, waiting for approval.** D1–D3, D5 and D6\nare recommendations put to the user (see \"Open questions\"). No code has\nchanged.\n"},{"oldText":"- **Notification actions** such as Snooze, and a badge with the unreviewed\n  count.\n","newText":"- **An app badge with the unreviewed count.** It needs the badge permission\n  and upkeep, for a nudge the reminder already gives.\n"},{"oldText":"  on days the app isn't opened.\n","newText":"  on days the app isn't opened.\n- **A morning \"Skip to Plan\" ending at the evening start** (was D11; todo\n  added). A skip still lasts the rest of the day (in memory, as now); only\n  the reminder's tap clears it (E5).\n- **Choosing weekdays** for the reminder (todo added): up to seven\n  repeating requests, one per weekday.\n- **An \"Open Evening Session\" App Intent** shared by Shortcuts, Siri and the\n  notification (todo added).\n- **A hint about Focus and Scheduled Summary**, which can hold the reminder\n  back in the evening (R6), and an \"allowed but silenced\" state for a user\n  who turned every notification style off.\n"},{"oldText":"- **Window routing exists for ⌘N:** `NewTaskRoute` (Support, generic, tested)\n  picks the window, `HostWindow` knows each `RootView`'s window, and\n  `NewTaskCommands.newTaskInNextWindow` hands ⌘N to a window it had to open.\n","newText":"- **The morning gate picks a window without routing:** a shared\n  `@AppStorage(\"morningGateDay\")` lets the first window that activates take\n  it (`RootView.swift:96-106`). The tap reuses that idea (E4).\n  `NewTaskCommands.openMainWindow()` opens a main window the way the system\n  does.\n"},{"oldText":"  `UNCalendarNotificationTrigger`, `UNNotificationResponse.targetScene`,\n  `UIApplication.openNotificationSettingsURLString` (iOS 15.4), and a\n  `DatePicker` with `.hourAndMinute` and a range.\n","newText":"  `UNCalendarNotificationTrigger` and a `DatePicker` with `.hourAndMinute` and\n  a range on both; `UNTimeIntervalNotificationTrigger` (E8) on both;\n  `UIApplication.openNotificationSettingsURLString` (iOS 15.4) and\n  `UNAuthorizationStatus.ephemeral` on iOS only, behind `#if os(iOS)`.\n"},{"oldText":"D1–D6 are open questions, with the recommendation written as the decision.\nD7–D10 follow from them.\n","newText":"D1–D3, D5 and D6 are open questions, with the recommendation written as the\ndecision (D1 and D5 are one question, Q1). D4 and D7–D10 follow from them.\n"},{"oldText":"  - It clears a \"Skip to Plan\" made the same evening (D11), so review shows\n    first when any day is waiting.\n","newText":"  - It clears any \"Skip to Plan\" made before the tap, so review shows first\n    when any day is waiting (E5).\n"},{"oldText":"    activation, both select Plan, in either order.\n","newText":"    activation, both select Plan, in either order.\n  - When the tap moves P (Today picked by hand, tapped at 21:30), an open\n    review loses its carry-over choices, as it does when P flips at the\n    evening start now (`PlanView`'s `onChange` on the clamped day). Accepted:\n    those choices named a different target day.\n"},{"oldText":"- **D4: Changing the time takes effect at once.** Everything that reads the\n  standard day follows:\n  - **Plan's switch.** Each open window re-resolves P as an activation does,\n    so P follows only if the standard day changed (plan-today D3). At 19:00,\n    moving the start from 18:00 to 21:00 makes the standard day today, and P\n    flips from Tomorrow to Today. A side picked by hand that the change doesn't\n    affect stays. A review open behind the iOS sheet loses its carry-over\n    choices when P flips, as it does at the 18:00 flip now.\n  - **Review.** Today is offered from the new time.\n","newText":"- **D4: Changing the time.** Everything that reads the standard day follows,\n  but P doesn't move behind your back:\n  - **Plan's switch.** P follows the new start at the next activation, by the\n    normal rule (plan-today D3: only if the standard day changed). It isn't\n    re-resolved while Settings is open, so a review behind the iOS sheet keeps\n    its carry-over choices, and typing a time on the Mac doesn't flip P.\n  - **Review.** Today is offered from the new time, on the next redraw.\n"},{"oldText":"  - **The reminder** is rescheduled at the new time.\n","newText":"  - **The reminder** is rescheduled at the new time, at once.\n"},{"oldText":"  - Delivered reminders are removed whenever the app becomes active. Once\n    you're in the app, a leftover one only invites a stale tap.\n  - With the app in front, it still shows as a banner with sound, since Plan\n","newText":"  - Delivered reminders are removed when Plan is shown after the evening\n    start (the session has been entered), not on any activation: opening the\n    app to capture a task in the Backlog leaves the cue in Notification\n    Center. Tapping it removes it anyway.\n  - With the app in front, it still shows as a banner with sound, since P\n"},{"oldText":"  | --- | --- | --- | --- |\n","newText":"  | --- | --- | --- | --- |\n  | Not read yet (the first moment after launch) | Your stored choice, disabled | — | — |\n"},{"oldText":"  | Allowed (also provisional, ephemeral) | Your choice | — | — |\n","newText":"  | Allowed (also provisional; ephemeral on iOS only) | Your choice | Next reminder (D7) | — |\n"},{"oldText":"    (`UIApplication.openNotificationSettingsURLString`) and to Notifications in\n    System Settings on the Mac, at the app if the `id=` parameter works (R7).\n","newText":"    (`UIApplication.openNotificationSettingsURLString`) and on the Mac to\n    `x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=de.lucaveh.DailyPlanner`,\n    which falls back to the Notifications pane if `id=` is ignored (R7).\n"},{"oldText":"  - **Starts**: the time picker, 18:00.\n","newText":"  - **Starts**: the time picker, 18:00, in the locale's time format.\n    VoiceOver reads it as \"Evening session starts\", since Timeline also has a\n    \"Starts\" row.\n"},{"oldText":"    fires: \"Next reminder: today at 21:30\" or \"tomorrow at 21:30\". It confirms\n    the reminder is set without waiting for it.\n","newText":"    fires: \"Next reminder: today at 21:30\" or \"tomorrow at 21:30\", the time in\n    the locale's format (`.formatted(date: .omitted, time: .shortened)`). It\n    confirms the reminder is set without waiting for it. It's computed from\n    `Date.now`, not `DayClock` (the reminder fires on real time, and\n    `-clockOffsetDays` mustn't shift the line; the Mac Settings scene has no\n    clock either), inside a `TimelineView(.everyMinute)`, so it turns from\n    \"today\" to \"tomorrow\" while Settings is open. If scheduling failed, the\n    footer says so instead (E2's `scheduleFailed`).\n"},{"oldText":"- **D8: Per device, like the hour range and the calendar choices.** Stored in\n  `UserDefaults`, not synced. Once CloudKit syncs the data, each device keeps\n  its own evening start (it only decides which side Plan opens on) and fires\n  the reminder only where it's turned on. Turn it on on the device you want\n  to be nudged on. Rejected: syncing it, which would ring every device at once.\n","newText":"- **D8: Per device for now, like the hour range and the calendar choices.**\n  Stored in `UserDefaults`, not synced, since nothing syncs yet.\n  - The reminder toggle stays per device for good: turn it on where you want\n    to be nudged. Syncing it would ring every device at once.\n  - The evening start is more than a display default: it decides which side\n    Plan opens on **and** from when today can be reviewed. Once CloudKit\n    syncs the data, two devices with different starts would disagree on the\n    second. So it should sync before the CloudKit switch (todo added under\n    Sync); until then one device is all there is.\n"},{"oldText":"  - **Activation** (re-reading permission, rescheduling, removing delivered\n    reminders): from the App's `scenePhase` on iOS, and from the service's own\n","newText":"  - **Activation** (re-reading permission, rescheduling): from the App's\n    `scenePhase` on iOS, and from the service's own\n"},{"oldText":"  - **Which window a tap opens in** (E4):\n","newText":"  - **Which window a tap opens in** (E4), the way the morning gate picks one:\n"},{"oldText":"    - iPad: the window of the response's `targetScene`, else the first main\n      window.\n    - Mac: the key main window; else the frontmost main window, raised (and\n      un-minimised); else a new main window. A sheet over the window doesn't\n      stop it, unlike ⌘N, which beeps: the tab changes behind the sheet.\n","newText":"    - iPad and Mac with several windows: the window that activates first\n      takes it; if the app was already active (a banner clicked while in\n      front), the window that appears active (key on the Mac) takes it. With\n      several windows, which one switches is otherwise arbitrary, as for the\n      morning gate.\n    - Mac with no visible window: one opens and takes it.\n    - A sheet over the window doesn't stop it: the tab changes behind it.\n"},{"oldText":"- **D11: A review skip ends at the evening start.** Today \"Skip to Plan\" lasts\n  until midnight (`PlanView.skippedReviewOn` holds the day). So a skip pressed\n  at 08:00, to plan today before reviewing yesterday, still hides review at\n  21:00, and the evening session opens on planning with \"Review (n)\".\n  - A skip now lasts until the evening start when pressed before it, and until\n    midnight when pressed after it. The evening session always opens on\n    review, with or without the reminder.\n  - `PlanView` stores the instant of the skip, not the day. `PlanStep` decides:\n    a skip counts only when it's on today and on the same side of the evening\n    start as now.\n  - The reminder's tap still clears an evening skip (D3).\n","newText":"- **D11: Deferred.** Ending a morning \"Skip to Plan\" at the evening start\n  was in this plan through the spec review; both CEO voices recommended\n  leaving the skip as it is (`PlanView.skippedReviewOn` is in-memory state\n  that already ends with the window or process) until daily use shows the\n  need, so it's a todo. Only the reminder's tap clears a skip (D3, E5).\n"},{"oldText":"    `isEvening(now:calendar:)`, `hour` and `minuteOfHour` for the trigger, and\n","newText":"    `isEvening(now:calendar:)` (from the hour and minute components, never\n    elapsed seconds since midnight, which is an hour off on DST days),\n    `hour` and `minuteOfHour` for the trigger, and\n"},{"oldText":"  - `PlanStep(…, evening:, skippedAt:)`: the evening start for whether today\n    is reviewed, and the skip's instant for D11.\n","newText":"  - `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)`: the evening start\n    for whether today is reviewed, and the skip's instant and the last\n    reminder tap: a skip counts when it's on today and not before that tap\n    (E5). Otherwise a skip lasts the day, as now.\n"},{"oldText":"  - New `Support/NotificationAccess.swift`: `notDetermined`, `allowed`,\n    `denied`, and what Settings shows for each: whether the toggle is enabled,\n    the footer sentence, the button (D6). The service maps\n    `UNAuthorizationStatus` onto it.\n  - New `Support/EveningReminderRequest.swift`: the identifier and category\n    (`\"evening-reminder\"`), title and body (D9), hour and minute, and\n","newText":"  - New `Support/NotificationAccess.swift`: `unknown` (not read yet),\n    `notDetermined`, `allowed`, `denied`, and what Settings shows for each\n    (D6): `shownValue(isOn:)` (`unknown` and `allowed` show the stored\n    choice; `notDetermined` and `denied` show off), whether the toggle is\n    enabled, whether the next-reminder line shows, the footer sentence and\n    the button. The service maps `UNAuthorizationStatus` onto it\n    (`.ephemeral` behind `#if os(iOS)`, unknown future cases as `denied`, as\n    `CalendarAccess` does).\n  - New `Support/EveningReminderRequest.swift`: the daily identifier\n    (`\"evening-reminder\"`), the E8 test identifier\n    (`\"evening-reminder-test\"`), the shared category (`\"evening-reminder\"`),\n    title and body (D9), hour and minute, and\n"},{"oldText":"    when the reminder is on and notifications are allowed. Also the key\n","newText":"    when the reminder is on and access is `allowed`. Also the key\n"},{"oldText":"  - Which window a tap opens in reuses `NewTaskRoute` (E4), not a new type.\n","newText":""},{"oldText":"  like `CalendarEventStore`, and the notification center's delegate.\n  - `access: NotificationAccess`, read at launch, on each activation and after\n    the prompt.\n  - `turnOn() async -> Bool`: prompts when not asked yet, and says whether\n    notifications are allowed.\n  - `reconcile()`: reads the two keys and adds the wanted request (adding one\n    with the same identifier replaces it) or removes the pending one. It runs\n    on activation and after every Settings change. It doesn't read the\n    pending requests first: re-adding the same repeating request changes\n    nothing.\n  - Removes delivered reminders on activation (D5).\n","newText":"  like `CalendarEventStore`. The notification center's delegate is a small\n  `nonisolated final class …: NSObject, UNUserNotificationCenterDelegate` in\n  the same file that forwards to it (`UNUserNotificationCenterDelegate` is an\n  `NSObjectProtocol`; `nonisolated` keeps the project's MainActor default off\n  the conformance, as the Support types do).\n  - `access: NotificationAccess`, `.unknown` until the first read, which\n    `init` starts in a `Task`, as `CalendarEventStore` reads its access at\n    `init` (the App's `onChange(of: scenePhase)` has no `initial: true`, so\n    activation alone wouldn't cover launch).\n  - `refresh()`: read the settings into `access`, then `reconcile()`. It runs\n    at the end of the first read and on each activation. It never moves\n    `allowed` back to `notDetermined`, since a status read can lag right\n    after Allow (the repo's `CalendarEventStore.requestAccessIfNeeded` guards\n    the same way).\n  - `removeDelivered()`: removes delivered reminders (both identifiers);\n    `RootView` calls it when Plan is shown after the evening start (D5).\n  - `turnOn() async -> Bool`: prompts when not asked yet and sets `access`\n    from the result, trusting `granted` as `CalendarEventStore` does. It\n    returns true for `allowed`. An `isRequesting` guard, as\n    `CalendarEventStore` has, makes a second toggle while the prompt is up\n    wait for the first instead of asking twice. If `requestAuthorization` or `add(_:)` throws (R1's \"not\n    allowed for this application\"), it logs the error (a `Logger` category\n    \"Reminder\", as `CalendarEventStore` has \"Calendar\"), re-reads `access`\n    and returns false, so the toggle stays off and D6's row for the state it\n    reads shows. The spike records which row that is on the Mac.\n  - `reconcile()`: reads the two keys and adds the wanted request under the\n    daily identifier (adding one with the same identifier replaces it) or\n    removes the pending daily one. It never touches the test identifier. It\n    does nothing while `access` is `.unknown`, so a Settings change in the\n    first moment after launch can't remove a valid request. It runs after the\n    first read, on activation and after every Settings change. It doesn't read\n    the pending requests first: re-adding the same repeating request changes\n    nothing. If `add(_:)` throws, it logs the error and sets\n    `scheduleFailed`, which Settings shows instead of the next-reminder line\n    (\"Couldn't set the reminder. Daily Planner tries again next time it\n    opens.\"); the next successful `reconcile()` clears it. No failure is\n    silent.\n  - Logging: a `Logger` (subsystem `de.lucaveh.DailyPlanner`, category\n    \"Reminder\") records each `reconcile()` outcome (added at hh:mm, removed,\n    skipped while unknown), each tap received, who took the pending tap, and\n    every error, at debug level except errors. A bug report weeks later can\n    be traced from Console.\n"},{"oldText":"    `didReceive` routes a reminder tap (E4). Both match on the category, so a\n    test push from `simctl` with that category takes the same path.\n","newText":"    `didReceive` sets the pending tap (E4). Both match on the category, so the\n    E8 test request and a test push from `simctl` with that category take the\n    same path.\n"},{"oldText":"    tap that launches the app is delivered.\n","newText":"    tap that launches the app is delivered. The center holds its delegate\n    weakly, so the service keeps a strong reference to its forwarder, and the\n    forwarder assigned is that one. The App declares\n    `@State private var reminder: EveningReminder` with **no default value**\n    and sets `_reminder = State(initialValue:)` once in `init`; a default\n    would build a second instance whose `init` task and Mac observer would\n    run too.\n  - `pendingEveningSession: Bool`: set by every reminder tap (E4), taken\n    once (`takePendingEveningSession() -> Bool` clears it) by the first\n    `RootView` that can act on it.\n"},{"oldText":"  `isOn && access == .allowed`. Turning it on awaits `turnOn()` and stores\n","newText":"  `access.shownValue(isOn:)`. Turning it on awaits `turnOn()` and stores\n"},{"oldText":"- **E4: A tap reaches one window, the way ⌘N does.** The service picks the\n  window with `NewTaskRoute.resolve`, given a new `actsBehindCovers: Bool =\n  false` parameter: with `true`, a covered key window gives `.act` and a\n  covered front window `.raise`, where ⌘N gets `.blocked`. One tested rule\n  for both instead of a near-copy. It posts `.openEveningSession` with the\n  window as the object. Each `RootView` already listens for `.newTask` and acts only\n  when its `HostWindow` matches; the new name works the same. If no main\n  window exists yet (a tap that launched the app, or the Mac with every window\n  closed), it sets `eveningSessionInNextWindow`, and the next `RootView` takes\n  it when it appears, as with `newTaskInNextWindow`. On the Mac it also opens a\n  window when none is open after launch, sharing `NewTaskCommands`'\n  `mainWindows` and `openMainWindow()`. `RootView.openEveningSession()`\n  refreshes the clock, then sets the tab, P and the applied standard day\n  (D3), so it commutes with `activate()`.\n- **E5: Un-skipping review.** `PlanView` gets `eveningSessionRequest: Int`,\n  which `RootView` increments on each tap. `onChange` clears\n  `skippedReviewOn`. Rejected: lifting `skippedReviewOn` into `RootView`, a\n  bigger change to a file the other batches touch.\n- **E6: Swift 6.** The delegate methods are `nonisolated` async. They read\n  only Sendable values from the response (the category identifier, the target\n  scene's identifier) and hop to the main actor with those.\n  `UNNotificationResponse` doesn't cross.\n","newText":"  `SettingsView` and `RootView` read the service as an optional environment\n  value, as `SettingsView` reads `calendarEvents`, so existing previews that\n  don't provide it (`RootView`'s, Today's and Plan's) keep compiling and\n  running; without it, the section shows the picker and a disabled toggle.\n- **E4: A tap opens the session the way the morning gate does.** There's no\n  window routing. `didReceive` sets the service's `pendingEveningSession`;\n  a `RootView` takes it (clearing it) and calls `openEveningSession()`:\n  - in `activate()`: a tap that launches the app or brings it forward is an\n    activation, and the first window to activate takes it, as the morning\n    gate's shared `morningGateDay` makes one window take the gate;\n  - in `onChange(of: reminder.pendingEveningSession)` when the app is\n    already active (a banner clicked while in front): on the Mac only the\n    window that appears active (`@Environment(\\.appearsActive)`, as ⌘N's\n    key-window check learned) takes it; on iOS any;\n  - in `onAppear`, for a window that appears after the tap.\n\n  The flag lives on the service, on both platforms. With several windows,\n  which one switches is arbitrary unless one is key, as for the gate.\n  - **Mac with no visible window:** once the app is active and one\n    main-queue turn later, if the flag is still set and no window of the app\n    is visible (`NSApp.windows`, not `HostWindow`, which counts only attached\n    readers), the service calls `openMainWindow()`; the new window takes the\n    flag in `onAppear`. If that returns false, the flag is cleared. A launch\n    window that SwiftUI opens or restores is visible by then, so a cold\n    launch never gets a second window (the spike logs the order of\n    `didFinishLaunching`, `didBecomeActive` and `didReceive`). Shares\n    `NewTaskCommands`' `openMainWindow()`.\n  - `RootView.openEveningSession()` refreshes the clock, then sets the tab, P,\n    the applied standard day and `sessionOpenedAt` (D3, E5), so it commutes\n    with `activate()`.\n- **E5: Un-skipping review is pure.** `RootView` keeps\n  `sessionOpenedAt: Date?`, set to `clock.currentDate` by each tap, and passes\n  it to `PlanView`, which passes it to `PlanStep`. A skip made before it\n  doesn't count; one made after it does. No `onChange`, so nothing depends on\n  a hidden tab receiving an update, and the hostless tests cover it.\n  Rejected: an `onChange` on a counter (fragile for a `PlanView` not on\n  screen), and lifting `skippedAt` into `RootView` (a bigger change to a file\n  the other batches touch).\n- **E6: Swift 6.** The forwarder is a `nonisolated` class, so its delegate\n  methods are too. They read only the category identifier, a `String`, and\n  hop to the main actor with it. Nothing reads `targetScene`, so no\n  main-actor value crosses (R4).\n"},{"oldText":"  extra, one-off reminder N seconds after launch, with the same category and\n  text, so delivery and taps can be checked without moving the evening start.\n","newText":"  extra, one-off reminder N seconds after launch, under its own identifier\n  (`\"evening-reminder-test\"`) with the daily one's category and text, so it\n  never replaces the daily request and `reconcile()` never removes it.\n  Delivery and taps can be checked without moving the evening start.\n"},{"oldText":"  `-seedEvents` in `DailyPlannerApp`, and needs notifications allowed.\n","newText":"  `-seedEvents` in `DailyPlannerApp`, schedules only when N > 0 (a\n  `UNTimeIntervalNotificationTrigger` raises for intervals of 0 or less, as\n  `offsetDays != 0` guards the clock argument), and needs notifications\n  allowed.\n"},{"oldText":"DailyPlannerApp.init ── UNUserNotificationCenter.delegate = EveningReminder\n","newText":"DailyPlannerApp.init ── UNUserNotificationCenter.delegate = forwarder\n   │                    (EveningReminder.init starts the first settings read)\n"},{"oldText":"   ├─ activation ─► reminder.refresh(): access, reconcile(), remove delivered\n","newText":"   ├─ activation ─► reminder.refresh(): access, reconcile()\n"},{"oldText":"               └─ NewTaskRoute.resolve(actsBehindCovers: true)\n                    → post .openEveningSession(window)\n                    or eveningSessionInNextWindow\n","newText":"               └─ reminder.pendingEveningSession = true\n                    taken by RootView in activate() (first window to\n                    activate), onChange (app already active: the window that\n                    appears active), or onAppear; Mac with no visible\n                    window: openMainWindow()\n"},{"oldText":"                             eveningSessionRequest += 1 ─► PlanView: skippedAt = nil\n","newText":"                             sessionOpenedAt = now ─► PlanView ─► PlanStep\n"},{"oldText":"RootView ── activate() / onChange(evening) ─► PlanDay.resolved(…, evening)\nPlanView ── PlanStep(…, evening, skippedAt) ─► today reviewable from the evening\n                                               start; a morning skip ends there\n","newText":"RootView ── activate() ─► PlanDay.resolved(…, evening)\n         ── Plan shown after the evening start ─► reminder.removeDelivered()\nPlanView ── PlanStep(…, evening, skippedAt, sessionOpenedAt)\n              ─► today reviewable from the evening start; a skip made\n                 before the last tap doesn't count\n"},{"oldText":"| `Support/NewTaskRoute.swift` | `actsBehindCovers:` parameter for the tap (E4) |\n","newText":""},{"oldText":"| `Models/PlanStep.swift` | `evening:` and `skippedAt:` parameters (D1, D11) |\n| `Services/EveningReminder.swift` | New: permission, scheduling, delegate, tap routing (E2, E4) |\n","newText":"| `Models/PlanStep.swift` | `evening:`, `skippedAt:` and `sessionOpenedAt:` parameters (D1, E5) |\n| `Services/EveningReminder.swift` | New: permission, scheduling, the delegate forwarder, the pending tap, the Mac no-window safety net (E2, E4) |\n"},{"oldText":"| `Views/SettingsView.swift` | `EveningSettingsSection` in General and in the sheet; previews: default, 21:30 with the reminder on, denied (D7) |\n| `Views/RootView.swift` | Reads the evening start; re-resolves P on a change (D4); `.openEveningSession` and the next-window flag (D3, E4) |\n| `Views/PlanView.swift` | Passes the evening start to `PlanStep`; stores the skip's instant (D11); `eveningSessionRequest` (E5); previews pass both |\n| `Views/NewTaskCommands.swift` | `mainWindows` and `openMainWindow()` become shared, for the Mac tap |\n","newText":"| `Views/SettingsView.swift` | `EveningSettingsSection` in General and in the sheet, reading the service as optional; previews: default, 21:30 with the reminder on, denied (D7) |\n| `Views/RootView.swift` | Reads the evening start and the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`; `openEveningSession()`, `sessionOpenedAt`; removes delivered reminders when Plan is shown after the start (D3, D5, E4, E5) |\n| `Views/PlanView.swift` | Passes the evening start, `skippedAt` and `sessionOpenedAt` (E5) to `PlanStep`; previews pass the evening |\n| `Views/NewTaskCommands.swift` | `openMainWindow()` becomes shared, for the Mac safety net |\n"},{"oldText":"| `DailyPlannerTests/PlanDayTests.swift`, `PlanStepTests.swift`, `NewTaskRouteTests.swift` | Pass the evening; new cases |\n","newText":"| `DailyPlannerTests/PlanDayTests.swift`, `PlanStepTests.swift` | Pass the evening; new cases |\n"},{"oldText":"- **`Views/PlanView.swift`:** one `@AppStorage`, two arguments to `PlanStep`,\n  one init parameter, one `onChange`, and \"Skip to Plan\" storing\n  `clock.currentDate` instead of `clock.today`. Preview helpers pass the\n  evening.\n- **`Views/RootView.swift`:** one `@AppStorage`, one `onChange`, one\n  `onReceive`, the next-window check beside the ⌘N one, and the `evening:`\n  argument in `activate()`.\n","newText":"- **`Views/PlanView.swift`:** one `@AppStorage`, three arguments to\n  `PlanStep`, one init parameter (`sessionOpenedAt`), and \"Skip to Plan\"\n  storing `clock.currentDate` instead of `clock.today`. Preview helpers pass\n  the evening.\n- **`Views/RootView.swift`:** one `@AppStorage`, one optional environment\n  value, one `@State` (`sessionOpenedAt`), one `onChange` (pending tap), the\n  pending-tap check in `onAppear` (outside the Mac-only block) and in\n  `activate()`, the `evening:` argument in `activate()`, and one\n  `removeDelivered()` call when Plan is shown after the evening start.\n"},{"oldText":"One PR. Batch the view edits, since `.gstack/pregate.json` runs the macOS\ntest build on any `DailyPlanner/**` change.\n","newText":"One PR as planned; splitting it is a challenge for you at the gate (UC2:\nthe evening start first, the reminder second). Batch the view edits, since\n`.gstack/pregate.json` runs the macOS test build on any `DailyPlanner/**`\nchange.\n"},{"oldText":"   app is now requests permission and fires a reminder a minute ahead. On the\n   iOS simulator, `xcrun simctl push` with the category reaches `didReceive`\n   from a cold launch. If the Mac refuses (R1), stop and ask: ship the Mac\n   showing why in Settings, or wait for the developer account.\n","newText":"   app is now requests permission and fires a reminder a minute ahead;\n   record what `requestAuthorization` returns or throws (E2). On the iOS\n   simulator, `xcrun simctl push` with the category reaches `didReceive`\n   from a cold launch. On both, log which thread the delegate is called on\n   (E6). On a Mac cold launch from a click, log the order of\n   `didFinishLaunching`, `didBecomeActive` and `didReceive`, and when the\n   launch window becomes visible (E4). If the Mac refuses (R1), stop and\n   ask: ship the Mac showing why in Settings, try a free personal team, or\n   wait for the developer account.\n"},{"oldText":"   `PlanStep` parameters (evening start and the D11 skip),\n   `NotificationAccess`, `EveningReminderRequest`, `NewTaskRoute`'s\n   `actsBehindCovers`. `RootView` and `PlanView` pass the stored evening\n   start, which reads 18:00 until Settings writes it, and the skip's instant.\n   Commit.\n3. **The service and the app.** `EveningReminder`, the delegate in `init`,\n   activation, environments, the E8 argument. Commit.\n","newText":"   `PlanStep` parameters, `NotificationAccess`, `EveningReminderRequest`.\n   `RootView` and `PlanView` pass the stored evening start, which reads\n   18:00 until Settings writes it, and the skip's instant. Commit.\n3. **The service and the app.** `EveningReminder` and its forwarder, the\n   delegate in `init`, activation, environments, the E8 argument. Commit.\n"},{"oldText":"5. **The tap and live changes.** `.openEveningSession`, the next-window flag,\n   shared Mac window helpers, `RootView.openEveningSession()`, the un-skip\n   in `PlanView`, re-resolving P on a change. Commit.\n6. **Docs.** SPEC, TODOS, and a status note at the top of this plan.\n","newText":"5. **The tap.** The pending tap in `RootView`, `openEveningSession()` and\n   `sessionOpenedAt`, the Mac safety net with the shared `openMainWindow()`,\n   removing delivered reminders when Plan is shown. Commit.\n6. **Docs.** SPEC, TODOS, an ADR for the evening start (D1) in `docs/adr/`\n   and its terms in `CONTEXT.md` (both named in `CLAUDE.md`, neither exists\n   yet), and a status note at the top of this plan.\n"},{"oldText":"   the iOS simulator build and tests, then the manual checks below.\n","newText":"   `xcodebuild build` for macOS and an iOS simulator (the hostless tests\n   don't compile views or previews), then the manual checks below.\n"},{"oldText":"Hostless, in `DailyPlannerTests`. Date fixtures use a fixed Europe/Berlin\ncalendar, as `PlanDayTests` does.\n","newText":"Hostless, in `DailyPlannerTests`. The pure date tests (`EveningTimeTests`,\n`PlanDayTests`) use a fixed Europe/Berlin calendar, as `PlanDayTests` does,\nand hold the DST cases. The new `PlanStep` cases are built like the existing\nones, in `Calendar.current` from `store.day(0)` with the `at(_:)` helper\n(extended to take minutes), because `DayReview.unreviewedDays` and\n`Block.day` use `Calendar.current`; a Berlin calendar there would only pass\non a Berlin-zoned machine.\n"},{"oldText":"  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:10 is false.\n","newText":"  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:10 is false.\n    The same 21:29/21:30 pair holds on 29 March and 25 October 2026 (DST\n    days), which an elapsed-seconds implementation would get wrong.\n"},{"oldText":"    day today.\n  - **A later start flips P back** (D4): P tomorrow applied at 19:00 under\n    18:00, re-resolved at 19:00 under 21:00, gives today.\n","newText":"    day today; 21:29 and 21:30 also on both 2026 DST days.\n  - **A later start, next activation** (D4): P tomorrow applied at 19:00\n    under 18:00, resolved at the next activation (19:05) under 21:00, gives\n    today.\n"},{"oldText":"    re-resolved under 18:30, stays today.\n  - **An earlier start flips P forward:** P today applied at 17:00 under\n    18:00, re-resolved under 16:00, gives tomorrow.\n","newText":"    resolved under 18:30, stays today.\n  - **An earlier start:** P today applied at 17:00 under 18:00, resolved\n    under 16:00, gives tomorrow.\n"},{"oldText":"    tomorrow; at 08:00 the next morning it's that day.\n","newText":"    tomorrow; at 08:00 the next morning it's that day.\n  - **The tap and an activation commute** (R3): after a tap sets P and the\n    applied standard day to the standard day, `resolved` at an activation a\n    minute later returns the same day; and a tap after an activation sets\n    the same day `resolved` gave.\n"},{"oldText":"  - **D11:** a skip at 08:00 hides review at 20:59 and doesn't at 21:00; a\n    skip at 21:10 hides review at 23:59; yesterday's skip never counts; no\n    skip never hides review.\n- **`NotificationAccessTests`** (new): each state's toggle, footer and button\n  (D6).\n","newText":"  - **Skips (unchanged rule):** a skip at 08:00 still hides review at 21:30;\n    yesterday's skip never counts; no skip never hides review.\n  - **E5:** a skip at 21:10 with `sessionOpenedAt` 21:30 doesn't hide review;\n    a skip at 21:40 after that tap does; a morning skip with a tap at 21:30\n    doesn't.\n- **Not hostless-testable, checked by hand:** the `isRequesting` guard, the\n  `scheduleFailed` line and the log lines (manual checks).\n- **`NotificationAccessTests`** (new): each state's `shownValue(isOn:)` for\n  both stored values, enabled flag, next-reminder flag, footer and button\n  (D6): `unknown` shows the stored choice, disabled, no footer; `allowed`\n  shows the stored choice with the next-reminder line; `notDetermined` and\n  `denied` show off, and `denied` has its footer and button.\n"},{"oldText":"  - No request when not asked or denied, even when on.\n","newText":"  - No request when unknown, not asked or denied, even when on.\n  - The daily and test identifiers differ, and both share the category.\n"},{"oldText":"- **`NewTaskRouteTests`** (new cases for `actsBehindCovers: true`): a covered\n  key main window gives `.act`; a key sheet gives `.act` on its owner; with\n  Settings key and every main window covered, the front one gives `.raise`;\n  with none, `.noWindow`. The existing ⌘N cases still give `.blocked`.\n","newText":""},{"oldText":"install it again. To get a reminder soon, set Starts a minute or two ahead.\n","newText":"install it again. To get a reminder soon, use `-eveningReminderTest N` (E8)\nor set Starts a minute or two ahead.\n"},{"oldText":"  Reminder on shows the system prompt. Allow leaves it on.\n","newText":"  Reminder on shows the system prompt. Allow leaves it on, with the next\n  reminder in the footer.\n"},{"oldText":"- After pressing \"Skip to Plan\" in the morning, opening Plan after the evening\n  start shows the review (D11). After pressing it in the evening, a tap still\n  shows the review (D3).\n","newText":"- After pressing \"Skip to Plan\" in the evening, a tap still shows the review\n  (E5).\n"},{"oldText":"- With Plan behind the Settings sheet, moving Starts past now flips the\n  switch to Today, and moving it back flips it to Tomorrow (D4).\n","newText":"- With Plan behind the Settings sheet, moving Starts doesn't flip the switch;\n  backgrounding and returning applies it (D4).\n"},{"oldText":"  Allowing there and coming back shows the toggle On, and the reminder fires\n  at the next minute set.\n- A delivered reminder disappears from Notification Center when the app is\n  opened.\n","newText":"  Allowing there and coming back shows the toggle Off and enabled; turning it\n  on schedules without a prompt.\n- On, then notifications denied in the Settings app, then allowed again:\n  back in the app, the toggle shows On and the reminder fires (D6's kept\n  choice).\n- A delivered reminder stays in Notification Center after opening the\n  Backlog, and disappears once Plan is shown after the evening start (D5).\n- Tapping Reminder twice quickly on a fresh install shows one prompt.\n- Console, filtered to category \"Reminder\", shows the reconcile outcome on\n  each activation and the tap being taken.\n"},{"oldText":"**Mac:**\n","newText":"**Mac** (launch with `CFFIXED_USER_HOME=<scratch>` so the real store and\ndefaults stay untouched):\n"},{"oldText":"- With two windows, only one switches. With the Settings window key, the\n  front main window comes forward and switches.\n","newText":"- With two windows and the app in front, the key window switches.\n"},{"oldText":"  exists or before `HostWindow` knows its window. The next-window flag covers\n  it. On the Mac, a cold launch must not open a second window: open one only\n  when, after launch, none is open. Checked by hand.\n","newText":"  exists. The pending flag, taken in `activate()`, `onChange` and\n  `onAppear`, covers it. On the Mac, a cold launch must not open a second\n  window: the safety net opens one only when no window of the app is\n  visible (E4). Checked by hand.\n"},{"oldText":"- **R4: Swift 6 and the delegate** (E6). If the async delegate variants don't\n  fit the default isolation, fall back to the completion-handler variants with\n  the same Sendable hop.\n","newText":"- **R4: Swift 6 and the delegate** (E6). The `nonisolated` forwarder reads\n  only the category, so nothing main-actor crosses. The spike confirms the\n  calling thread.\n"},{"oldText":"- **R6: Focus and Scheduled Summary** can hold the reminder back. Time\n  Sensitive delivery needs the developer account. Accepted for now.\n","newText":"- **R6: Focus and Scheduled Summary** can hold the reminder back, and a user\n  can turn every notification style off. Time Sensitive delivery needs the\n  developer account. Accepted for now (a hint is a todo).\n"},{"oldText":"- **R8: Typing a time on the Mac.** The picker's field changes the value per\n  field, so P can flip more than once while you type (D4). Harmless; check\n  that it doesn't animate oddly.\n","newText":"- **R8: Which window switches** with several windows is arbitrary unless one\n  is key, as for the morning gate (E4). Accepted.\n"},{"oldText":"- **R10: The un-skip reaching `PlanView`.** A Plan tab not shown yet starts\n  unskipped anyway. One built but not shown should still get the `onChange`;\n  check.\n- **R12: D11 changes an existing behaviour.** A morning skip used to last\n  until midnight. The review-lifecycle batch may also touch \"Skip to Plan\";\n  whoever merges second keeps both.\n","newText":"- **R10: The un-skip reaching `PlanView`.** Gone with E5: `sessionOpenedAt`\n  is a value `PlanStep` reads, not an `onChange` a hidden tab might miss.\n"},{"oldText":"  on. Accepted, since it's per device by design.\n","newText":"  on (by design), and the evening start should sync first (todo).\n- **R12: Rolling back leaves the reminder firing.** The repeating request\n  lives in the system, not the app, so reverting this PR keeps it firing\n  with nothing to turn it off but System Settings. Rollback: turn Reminder\n  off before installing the reverted build, or keep one line in the revert\n  that removes the `\"evening-reminder\"` request at launch.\n"},{"oldText":"- Settings: \"**Evening session** (default 18:00): when your evening starts.\n  From then, Plan opens on Tomorrow and reviews today. An optional daily\n  reminder at that time (off by default) opens Plan for the evening session.\"\n- Step 2: \"Today before the evening start (Settings, default 18:00), Tomorrow\n  from it, or either by hand. Review covers the unreviewed past days, plus\n  today when Tomorrow is chosen after the evening start.\"\n","newText":"- Settings: replace the Evening reminder bullet with \"**Evening session**\n  (default 18:00): when your evening starts. From then, Plan opens on\n  Tomorrow and reviews today. An optional daily reminder at that time (off by\n  default) opens the evening session.\"\n- Step 2, first bullet: \"A Today · Tomorrow switch picks the day: Today\n  before the evening start (Settings, default 18:00), Tomorrow from it, or\n  either by hand. Review covers the unreviewed past days, plus today when\n  Tomorrow is chosen from the evening start (a day still under way isn't\n  reviewed).\"\n- Step 1, after its first paragraph: \"The evening reminder opens review\n  again, even after **Skip to Plan**.\"\n"},{"oldText":"- Step 1: \"Skip to Plan\" lasts until the evening start when pressed before\n  it, else until midnight.\n","newText":"**`docs/TODOS.md`:** tick the item. The follow-ups in \"Not in this slice\"\n(offering the reminder from Plan, a Snooze action, a skip that ends at the\nevening start, weekday selection, an App Intent, a Focus hint, syncing the\nevening start) are added during this review.\n"},{"oldText":"**`docs/TODOS.md`:** tick the item. The two follow-ups in \"Not in this slice\"\n(offering the reminder from Plan, a Snooze action) are added to the Settings\nsection during this review.\n","newText":"**`docs/adr/0001-evening-start.md`** and **`CONTEXT.md`**: the D1 decision,\nand the terms \"evening start\", \"standard day\" and \"evening session\".\n"},{"oldText":"1. **Is the reminder time also the evening start, even with the reminder off\n   (D1)?** Recommended: yes, one \"Starts\" time, default 18:00. Cost: today\n   can't be reviewed before it. Alternative: two times, an evening start and a\n   later reminder, plus a schedule that skips days already reviewed.\n","newText":"1. **Is the reminder a start bell or a backstop (D1 and D5 together)?**\n   Recommended: a start bell. One \"Starts\" time, default 18:00, is both\n   when Plan turns to Tomorrow and today becomes reviewable and when the\n   reminder fires, every day; it's used even with the reminder off. Cost:\n   today can't be reviewed before it, so a late time can't double as a\n   backstop. Alternative, a backstop: two times, an evening start and a\n   later reminder that fires only if the session isn't done (a rolling\n   schedule of one-off requests, which can also skip weekdays).\n"},{"oldText":"4. **Skip days already reviewed or planned (D5)?** Recommended: no. Under D1\n   nothing can be reviewed before it fires. Delivered reminders are cleared\n   when the app opens, and it shows as a banner in the foreground too.\n5. **Permission (D6)?** Recommended: asked when you turn it on; when denied,\n","newText":"4. **Permission (D6)?** Recommended: asked when you turn it on; when denied,\n"},{"oldText":"Also check: per device, not synced (D8), the text \"Evening Session\" /\n\"Review today and plan tomorrow.\" (D9), and D11, which shortens a morning\n\"Skip to Plan\" to the evening start.\n","newText":"Also check: per device for now, with the evening start to sync before\nCloudKit (D8), and the text \"Evening Session\" / \"Review today and plan\ntomorrow.\" (D9).\n"}]} -->




### CEO phase, Step 0 (autoplan, 2026-11-13)

**System audit.** Base `main` @ 9d97e15, branch adds only this plan
(`bf9a37c`). No stashes. No TODO/FIXME markers in Swift sources. Most-touched
files in 30 days: `DayTimeline.swift` (15), `TodayView.swift` (13),
`BacklogView.swift` (11), `DailyPlannerApp.swift` (10); this plan touches
`DailyPlannerApp.swift`, `PlanView.swift` (5) and `RootView.swift`. Three
sibling batches are in flight (anytime blocks, review-lifecycle, calendar
events on Plan); none has a branch with notification code
(`git grep UNUserNotification|EveningReminder` over all refs: no hits).
Related TODOS: "Open System Settings lands on the Settings root on the iOS 26
simulator" (R7), "Scope Today's block fetch" (not touched).

**Prior learnings applied:** `hostless-tests-skip-views` (confidence 9/10,
2026-11-11): the verify step builds the app for macOS and iOS, not only the
tests. `mac-app-scratch-store` (8/10, 2026-11-12): Mac checks launch with
`CFFIXED_USER_HOME=<scratch>` so the real store and defaults stay untouched.

**Taste calibration.** Good references: `Support/CalendarAccess.swift` (a
Foundation-only state with its Settings text, mapped in `Services`),
`Services/CalendarEventStore.swift` (app-lifetime service, Mac activation
observer, preview stub), `Support/NewTaskRoute.swift` (window choice tested
without AppKit). To avoid: growing `RootView` into a god view; it already owns
tab selection, P, the gate and ⌘N, so the tap handler stays one method.

**Landscape** (WebSearch; Aside not installed). [Layer 1] Planner apps such as
Sunsama and Morgen build around a morning plan and an evening shutdown with a
fixed daily prompt. [Layer 2] Notification-fatigue write-ups say fixed,
predictable pings get tuned out, especially when they fire after the task is
done or can be dismissed without acting. [Layer 3] Here the reminder fires at
the moment the session becomes available (D1), so it can't arrive after the
work is done; the fatigue risk is the daily ping on days with nothing to
review, which D5 accepts. Mac ad-hoc signing and notification permission:
reports are mixed (R1). Sources:
<https://www.asianefficiency.com/task-management/best-daily-planner-apps-ai/>,
<https://morgen.so/blog-posts/online-digital-planner>,
<https://akiflow.com/blog/daily-reminder-habits-without-fatigue>,
<https://dev.to/khim_duy_b89ce9b451c6130/i-built-a-hydration-reminder-app-heres-what-i-learned-about-making-notifications-that-dont-get-3fma>,
<https://mirror.b10c.me/bitcoin-core-gui/112/>,
<https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/57381422/pyobjc-notifications-are-not-allowed-for-this-application>.

**0A. Premise challenge.** The real problem: the evening session is the app's
core habit (SPEC: "review today and plan tomorrow, every evening"), and today
nothing prompts it. The morning gate (#37) catches a missed evening the next
day, so the do-nothing cost is a review done late, with fuzzier actual times
and a day planned in the morning. The plan solves that directly.

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | The evening hour is a constant today | `Support/PlanDay.swift:14` | verified |
| P2 | Today is reviewed only from the evening hour when P is tomorrow | `Models/PlanStep.swift:34-36` | verified |
| P3 | So a reminder at the evening start can't fire after today's review (D5) | follows from P2 | verified |
| P4 | `standard` compares whole hours, so minutes need new code | `Support/PlanDay.swift:19` | verified |
| P5 | "Skip to Plan" lasts the whole day | `Views/PlanView.swift:50` (comment above it) | verified |
| P6 | The Mac activates on `didBecomeActiveNotification`, not scene phase | `Views/RootView.swift:57` | verified |
| P7 | ⌘N's window routing is reusable | `Support/NewTaskRoute.swift:22`, `Views/RootView.swift:63-70` | verified |
| P8 | Settings values are per device in `UserDefaults` | `Support/TimelineHours.swift:5,12` | verified |
| P9 | The Mac Settings scene needs its own environment | `DailyPlannerApp.swift:68-71` | verified |
| P10 | No development team, hardened runtime on | `project.yml:42-43` (no `DEVELOPMENT_TEAM`) | verified |
| P11 | Local notifications need no entitlement | Apple docs, not in repo | unverified |
| P12 | A repeating hour/minute trigger follows DST and time zones | Apple docs, not in repo | unverified |
| P13 | Ad-hoc signed Mac apps may be refused notification permission | forum reports, mixed | unverified (spike, step 1) |

unverified=3

**0B. Existing code leverage.**

| Sub-problem | Existing code | Plan |
| --- | --- | --- |
| Evening boundary | `PlanDay.standard/resolved` | Extend with an `evening:` parameter |
| Today reviewable | `PlanStep` | Extend |
| Permission states and Settings text | `CalendarAccess` pattern | New `NotificationAccess`, same shape |
| App-lifetime service | `CalendarEventStore` | New `EveningReminder`, same shape |
| Open System Settings | `CalendarAccessSection.perform` (`SettingsView.swift:124-131`) | Same `openURL` pattern |
| Window for a tap | `NewTaskRoute`, `HostWindow`, `newTaskInNextWindow` | **Reuse `NewTaskRoute`** with `actsBehindCovers` (was a new near-copy, `EveningSessionRoute`) |
| Per-device setting | `TimelineHours` keys + `@AppStorage` | Same |
| Activation hook | `RootView.activate()`, App `scenePhase` | Same |

REALITY: premise-table pass 13 premises, unverified=3 (P11-P13; P13 has the step-1 spike) DailyPlanner/Support/PlanDay.swift:14
REALITY: already-done pass no notification or evening-start code on origin/main or any branch DailyPlanner/Support/PlanDay.swift:14
REALITY: surface-check pass `xcrun simctl push <device> [<bundle id>] <json>` matches `simctl help push`; xcodebuild/xcodegen match .gstack/pregate.json .gstack/pregate.json:18
REALITY: binding-decisions pass gstack-decision-search returned no branch decisions; the plan has no Binding decisions section docs/plans/evening-reminder.md:1
REALITY: numbers pass 18:00 [measured: DailyPlanner/Support/PlanDay.swift:14]; 12:00–23:59 and 14-day window [estimated: decisions] DailyPlanner/Support/PlanDay.swift:14
REALITY: deferred-asks pass no linked issue (todo from docs/TODOS.md) docs/TODOS.md:99
REALITY: pr-count pass no .gstack/ship-policy.json; one PR (default) docs/plans/evening-reminder.md:1

**0C. Dream state.**

```
  CURRENT STATE                THIS PLAN                       12-MONTH IDEAL
  Evening fixed at 18:00;  --> One evening start per       --> The app notices when your
  nothing prompts the          device; a daily reminder        evening session is due and
  session; a skipped           that opens the session;         what it holds, prompts once,
  evening is caught next       a morning skip no longer        and gets you from the
  morning by the gate          hides the evening review        notification to "planned" in
                                                               under two minutes
```

The plan moves toward the ideal: the prompt and the one-tap entry exist. Left
for later: a prompt that knows what's waiting, and offering it at the right
moment (todo added).

**0D.** No approach choice was required: D1–D6 are open questions for the
final gate, with their recommendations written as the decisions.

**0E. Mode:** SELECTIVE EXPANSION (fixed by /autoplan). Handoff line: "Auto-decided
review mode → SELECTIVE EXPANSION (your preference). Change with /plan-tune.
Approved decisions: none."

**0F/0G. HOLD checks.** Complexity: 12 source files and 4 new types, over the
8-file line. Fewer moving parts: dropping `EveningSessionRoute` for
`NewTaskRoute` removes one type and one test file. The rest map one-to-one to
an existing pattern. Deferring current scope: none (each piece is small and
needed for the stated behaviour); iPad `targetScene` matching kept (a few
lines). Invariants kept: 18:00 default, the plan-today D3 rule, the gate.

**10x:** a reminder that knows what's waiting and fires only when there's a
session to run, then lands you in it. **Delight scan** and dispositions:

| # | Candidate | Effort | Decision | Reason |
| --- | --- | --- | --- | --- |
| X1 | A morning skip ends at the evening start (D11) | S | ACCEPTED | In blast radius (`PlanStep`, `PlanView`), under a day; closes a gap the plan itself found (P2) |
| X2 | DEBUG `-eveningReminderTest N` (E8) | S | ACCEPTED | Only way to test a Mac cold-launch tap; one file (P1, P2) |
| X3 | "Next reminder: …" in the footer (D7) | S | ACCEPTED | Shows the reminder is set; one pure function, one line (P2) |
| X4 | Offer the reminder from Plan | M | DEFERRED (TODOS) | Touches `ReviewView`, outside the blast radius (P3) |
| X5 | Snooze action | S | DEFERRED (TODOS) | Needs a snooze length, a product call (P3); taste |
| X6 | Text that counts what's waiting | M | SKIPPED | Stale with a repeating request; contradicts D5 (P5) |
| X7 | App badge with the unreviewed count | M | SKIPPED | New permission and upkeep for a nudge the reminder already gives (P5) |

**0H. CEO plan and spec review.** CEO summary saved at
`~/.gstack/projects/LucaAlv-daily-planner/ceo-plans/2026-11-13-evening-reminder.md`.
Spec review loop: 3 launches (the cap). Round 1: 7/10, 20 issues. Round 2:
8/10, 15 issues. Round 3: 8/10, 14 issues, all applied and checked against
the plan text (issues verified: 14 of 14); spec not re-verified after them.
Metrics appended to `analytics/spec-review.jsonl` (iterations 3, found 49,
fixed 31, remaining 14, score 8). The substantive changes: E8's own
identifier; a cross-platform pending tap; DST tests; `PlanStep` tests in
`Calendar.current`; the "silenced" state; a single Mac no-window rule;
`turnOn()` setting `access`; D11 as a P-based rule (round 2's `TimelineView`
dropped in round 3, since it moved the step without moving P); D11 as Q6.
Document approval: auto-decided A (approve these documents, continue to 0I).

**0I. Temporal interrogation.**

```
  HOUR 1 (foundations):  EveningTime minutes vs hours in PlanDay; which callers
                         pass the evening (RootView, PlanView, previews, tests)
  HOUR 2-3 (core logic): UN delegate isolation under Swift 6 (R4); reconcile on
                         activation; D11 skip comparison across the start
  HOUR 4-5 (integration):tap before RootView exists (R2); Mac with no window;
                         activation/tap order (R3); Settings scene environment
  HOUR 6+ (polish/tests):Mac signing (R1, front-loaded in step 1); deep links (R7);
                         previews for denied and 21:30
```

Effort: human ~2 days / CC ~1.5 h. Feasibility blocker: R1, settled by the
step-1 spike before other work.

**Decision ledger (CEO Step 0).**

| ID and owner | Contract and evidence | Current | Proposed | Status | Exact approval and scope |
| --- | --- | --- | --- | --- | --- |
| CEO-0B-route (Step 0B) | Tap window choice; `NewTaskRoute.swift:22` | New `EveningSessionRoute` | Reuse `NewTaskRoute` + `actsBehindCovers` | approved | /autoplan auto-decision, P4 DRY |
| CEO-X1 (0G) | D11 skip ends at the evening start | not in plan | in plan | approved | /autoplan auto-decision, P2 |
| CEO-X2 (0G) | E8 DEBUG argument | not in plan | in plan | approved | /autoplan auto-decision, P1/P2 |
| CEO-X3 (0G) | D7 next-reminder line | not in plan | in plan | approved | /autoplan auto-decision, P2 |
| CEO-X4 (0G) | Offer from Plan | not in plan | TODOS | deferred | /autoplan auto-decision, P3 |
| CEO-X5 (0G) | Snooze | not in plan | TODOS | deferred | /autoplan auto-decision, P3 (taste) |
| CEO-X6 (0G) | Counting text | not in plan | — | declined | /autoplan auto-decision, P5 |
| CEO-X7 (0G) | Badge | not in plan | — | declined | /autoplan auto-decision, P5 |

<!-- autoplan-accepted:ceo -->
- D11: "Skip to Plan" pressed before the evening start hides review only until the evening start; pressed after it, until midnight. `PlanView` stores the skip's instant; `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)` decides. Tests: skip at 08:00 hides review at 20:59 and not at 21:00 (start 21:00); skip at 21:10 hides at 23:59; yesterday's skip never counts; no skip never hides. Manual: morning skip, then Plan after the start shows review.
- On the Mac the reminder tap reuses `NewTaskRoute.resolve` with `actsBehindCovers: true` (covered key main window → `.act`, key sheet → `.act` on its owner, Settings key → `.raise` the front uncovered main window, else the front one, none → `.noWindow`); existing ⌘N cases keep `.blocked`. On iOS the tap goes to the `targetScene`'s HostWindow, else the first. Tests in `NewTaskRouteTests` (including front covered, next uncovered raised). No `EveningSessionRoute` type.
- E8: DEBUG-only `-eveningReminderTest N` schedules one extra one-off reminder N seconds after launch under its own identifier `"evening-reminder-test"`, with the daily category and text; `reconcile()` never touches it; delivered-removal removes both identifiers; needs notifications allowed. Test: the identifiers differ and share the category. Manual: iOS tap after 10 s; Mac quit within 30 s, click launches one window on Plan.
- D7: with the reminder on and allowed, the footer ends "Next reminder: today at <time>" or "tomorrow at <time>" from `EveningTime.nextFire(after:calendar:)` on `Date.now` (not `DayClock`), in a `TimelineView(.everyMinute)`, time formatted `.formatted(date: .omitted, time: .shortened)`. Tests: 21:29 → today 21:30; 21:30 and 23:00 → tomorrow 21:30; 28 March 2026 22:00 (Berlin) → 29 March 21:30.
- TODOS gains "Offer the evening reminder from the Plan tab" and "A Snooze action on the evening reminder".
- (Spec review round 1) E5: `RootView.sessionOpenedAt` is set by each tap and passed through `PlanView` to `PlanStep`, which ignores a skip made before it; no `onChange`. Tests: skip 21:10 with tap 21:30 doesn't hide; skip 21:40 after it does; a next-morning tap clears yesterday's evening skip.
- (Spec review round 1) A tap with no window to post to sets `EveningReminder.pendingEveningSession` on both platforms; `RootView` takes it in `onAppear` and in `activate()`. On the Mac before `didFinishLaunching` it only sets the flag; after it, one main-queue turn later, it opens a main window only if none exists. Manual: iOS cold-launch push lands on Plan; Mac quit and no-window cases open exactly one window.
- (Spec review round 1) `NotificationAccess.unknown` before the first read: toggle shows the stored choice, disabled; `reconcile()` does nothing. Test in `NotificationAccessTests` and `EveningReminderRequestTests` (unknown → no request).
- (Spec review round 1) `EveningTime.isEvening` uses hour/minute components; tests on both 2026 DST days (21:29 false, 21:30 true) and `PlanDay.standard` with 21:30 on those days.
- (Spec review round 1) D11 judges the skip against the current evening start; test: skip 19:00 under a 21:00 start hides at 20:59, not at 21:00. "Skipped" previews pass `now` as the skip.
- (Spec review round 1) The center's delegate is the instance stored via `_reminder = State(initialValue:)`.
- (Spec review round 1) The Docs section carries final SPEC sentences for Settings, Step 1 (Skip to Plan) and Step 2, keeping "(a day still under way isn't reviewed)".
- (Spec review round 2) `pendingEveningSession` holds the tap's instant; `RootView` also takes it in `onChange(of:)`; it's dropped without acting once `PlanDay.isSameSession(tap, now, evening:)` is false. Tests: `isSameSession` cases (21:30/23:59, 21:30/00:10 next day, 21:30/08:00 next morning same; 21:30/21:30 next evening different).
- (Spec review round 2) `NotificationAccess.silenced` (authorized, with alert, lock screen and Notification Center settings all disabled): stored choice shown, enabled, no next-reminder line, footer "Daily Planner's notifications are set not to show. Choose a style in System Settings to see the reminder." and Open System Settings; the request is still scheduled. `.ephemeral` mapped behind `#if os(iOS)`, unknown future statuses as `denied`. `shownValue(isOn:)` replaces E3's toggle formula. Tests in `NotificationAccessTests` and `EveningReminderRequestTests`. Manual: silenced footer on iOS and Mac.
- (Spec review round 2) `SettingsView` and `RootView` read `EveningReminder` as an optional environment value; existing previews keep compiling.
- (Spec review round 2) D3 states that a tap moving P clears an open review's carry-over choices (accepted).
- (Spec review round 2) `PlanView` wraps its step in `TimelineView(.explicit([next evening start]))`, so a morning skip ends and today joins review at that minute without other redraws (R13 accepts the mid-use swap). Manual: Plan open across the start with Tomorrow by hand and a skip (iOS), and the Mac in front all evening.
- (Spec review round 2) `EveningReminder.init` starts the first settings read in a `Task`; `refresh()` = read settings, `reconcile()`, remove delivered; runs after the first read and on each activation.
- (Spec review round 2) Mac route handling: `.act` posts; `.raise` un-minimises, `makeKeyAndOrderFront`, posts; `.noWindow` per the flag rule; `.blocked` treated as `.noWindow`. `NewTaskRoute`'s doc comment names both callers. iPad: `targetScene`'s window, else a `.foregroundActive` one, else the first.
- (Spec review round 2) New `PlanStep` cases are built in `Calendar.current` from `store.day(0)` (`at(_:)` extended to minutes); DST cases live in `EveningTimeTests` and `PlanDayTests` with the Berlin calendar.
- (Spec review round 2) Mac with no window: a running app (launched and active before the tap) calls `openMainWindow()` at once and clears the flag if that fails; a tap that launched the app only sets the flag; after the first `didBecomeActive`, one main-queue turn later, a window opens only if the flag is still set and no app window is visible (`NSApp.windows`).
- (Spec review round 2) The center's delegate is a small `NSObject` forwarder held strongly by the service.
- (Spec review round 3, replaces the round-2 `TimelineView` bullet and the D11 rule in the first bullet) No `TimelineView` in `PlanView`. A skip counts when it's on today and either on the same side of the current evening start as now or P is today; so a morning skip stops hiding review once it's the evening and P is Tomorrow, and holds while P stays Today. P never flips mid-use. Tests: skip 08:00 hides review at 21:30 with P today, not with P tomorrow. Manual: app left open on Today across the start keeps planning; backgrounding and returning shows review on Tomorrow; Tomorrow by hand plus a morning skip shows review on the next redraw. SPEC Step 1 sentence as in Docs.
- (Spec review round 3) `turnOn()` sets `access` from the request's result (trusting `granted`), re-reads per-style settings, returns true for `allowed` and `silenced`; on a throw it logs (Logger category "Reminder"), re-reads `access`, returns false. `refresh()` never moves `allowed`/`silenced` back to `notDetermined`. The spike records the Mac's result.
- (Spec review round 3) `NewTaskRouteTests` add `key: nil, main: [B, A], covered: [B]` → `.raise(A)` and both covered → `.raise(B)` under `actsBehindCovers: true`.
- (Spec review round 3) E8 schedules only when N > 0.
- (Spec review round 3) Manual check after Don't Allow then allowing in System Settings: toggle Off and enabled, turning on schedules without a prompt; separate check On → denied → allowed shows On and fires.
- (Spec review round 3) `wanted` gives a request for `allowed` and `silenced`; D7's footer names the silenced sentence too; iOS routing is `targetScene`, else `.foregroundActive`, else first (replaces "else the first" in the second bullet).
- (Spec review round 3) The pending tap's instant and the staleness check both use `Date.now` (real time).
- (Spec review round 3) The App declares `@State private var reminder: EveningReminder` without a default and sets `_reminder` once in `init`.
- (Spec review round 3, replaces the round-2 Mac no-window bullet) One rule: always set the flag; once the app is active and one main-queue turn later, if the flag is still set and no app window is visible (`NSApp.windows`), call `openMainWindow()`, clearing the flag if it returns false. The spike logs the order of `didFinishLaunching`, `didBecomeActive` and `didReceive` on a Mac cold launch.
- (Spec review round 3) The forwarder is `nonisolated final class …: NSObject, UNUserNotificationCenterDelegate`.
- (CEO voices, replaces every D11 bullet above and the round-3 skip rule) D11 is deferred to TODOS: a skip lasts the day as now, and a skip counts unless it was made before the last reminder tap (`sessionOpenedAt`). Tests: a morning skip still hides review at 21:30; a skip at 21:10 with a tap at 21:30 doesn't; a skip at 21:40 after it does. No D11 manual checks; SPEC Step 1 gains only "The evening reminder opens review again, even after Skip to Plan."
- (CEO voices, replaces every window-routing bullet above: `NewTaskRoute` reuse, iOS `targetScene`/foreground routing, `.openEveningSession`, `isSameSession`, the instant on the pending tap) The tap only sets `pendingEveningSession: Bool`; `RootView` takes it in `activate()` (first window to activate), in `onChange` when the app is already active (on the Mac only the window with `appearsActive`), and in `onAppear`. The Mac safety net stays: once active plus one main-queue turn, flag still set and no visible app window → `openMainWindow()`, clearing the flag if it fails. No `NewTaskRoute` change or tests. Manual: iOS tap from background and cold launch; iPad two windows, one switches; Mac quit, no window, and two windows (key switches).
- (CEO voices) D8: the reminder toggle stays per device; the evening start must sync before the CloudKit switch (TODO in Sync), since it decides from when today can be reviewed.
- (CEO voices, taste; replaces the silenced bullets) No `silenced` state: `NotificationAccess` is `unknown`, `notDetermined`, `allowed`, `denied`; `wanted` requests only for `allowed`; the Focus/silenced hint is a TODO.
- (CEO voices, taste; replaces "removes delivered reminders on activation") Delivered reminders (both identifiers) are removed when Plan is shown after the evening start; opening the Backlog leaves them. Manual: cue survives a Backlog visit, goes once Plan is shown.
- (CEO voices, taste; replaces D4's live re-resolve) A new start time moves P only at the next activation; reconcile reschedules at once; review eligibility follows on the next redraw. Tests: `resolved` under the new start at the next activation. Manual: moving Starts behind the sheet doesn't flip the switch; returning from background applies it.
- (CEO voices) Q1 asks D1 and D5 together (start bell vs backstop). Docs step adds `docs/adr/0001-evening-start.md` and `CONTEXT.md` terms. TODOS gain weekday selection, an App Intent, the Focus/silenced hint, the deferred skip rule, and syncing the evening start.
- (CEO Section 2) `reconcile()` sets `scheduleFailed` when `add(_:)` throws (logged); Settings shows "Couldn't set the reminder. Daily Planner tries again next time it opens." instead of the next-reminder line; the next successful reconcile clears it. Manual check only (no host).
- (CEO Section 4) `turnOn()` has an `isRequesting` guard so a second toggle during the prompt doesn't ask twice. Manual: two quick taps on a fresh install show one prompt.
- (CEO Section 4/6) `PlanDayTests` add "the tap and an activation commute": after a tap sets P and the applied standard day, `resolved` a minute later returns the same day, and a tap after an activation sets the day `resolved` gave.
- (CEO Section 8) A `Logger` category "Reminder" records reconcile outcomes, taps, who took the pending tap, and errors (debug level except errors). Manual: Console shows them.
- (CEO Section 9) R12: rolling back leaves the system-held repeating request firing; rollback turns Reminder off first or keeps a one-line removal of `"evening-reminder"` at launch in the revert.
<!-- /autoplan-accepted:ceo -->

### CEO phase, dual voices

**Claude CEO voice** (subagent, `INPUT: ceo 6c26db2c…`, matches the snapshot;
completed). Verdict: right problem, plan too big. High: H1 the tap gets a
second window router when the morning gate shows a simpler way; H2 D1 and D5
justify each other, so Q1 and Q4 are one question (start bell or backstop);
H3 one PR mixes a low-risk evening start with an unproven notification
subsystem, split it. Medium: M1 D11's premise is overstated (the skip is
in-memory state), defer it; M2 D8 says the start "only decides which side
Plan opens on" but it also decides review eligibility; M3 check
`DayReview.reviewedAt` before deciding; M4 fatigue, no weekday choice; M5
Focus and Scheduled Summary unhandled. Low: L1 D1 deserves an ADR, and
`CONTEXT.md`/`docs/adr/` don't exist. Kept: D2, D3, D6, D7, D9, E8, the
spike.

**Codex CEO voice** (`codex exec`, model gpt-6-astra, outside_status
completed). High: forgetting is assumed to be the bottleneck (run a trial
first); D1 makes behaviour serve the notification, separate reminder timing
from review eligibility; app activation is mistaken for session progress
(removing delivered reminders on any activation); D4 and D11 spend trust,
apply changes at session boundaries and keep drafts. Medium: D8 confuses
delivery preference with the meaning of a day; no evidence-based stopping
rule, stage semantic changes separately. VERDICT: FINDINGS.

```
CEO DUAL VOICES — CONSENSUS TABLE:
  Dimension                             Claude  Codex  Consensus
  1. Premises valid?                     partly  no     CONFIRMED (D1/D5 circular, D8 wrong)
  2. Right problem to solve?             yes     unsure DISAGREE (Codex: forgetting unproven)
  3. Scope calibration correct?          no      no     CONFIRMED (too big; stage it)
  4. Alternatives sufficiently explored? no      no     CONFIRMED (gate routing, split, decouple)
  5. Competitive/market risks covered?   low     low    CONFIRMED (real risk: habit/maintenance)
  6. 6-month trajectory sound?           no      no     CONFIRMED (sync semantics, trust, mixed PR)
```

Dispositions:
- **Applied (both voices, against my own auto-decisions):** D11 deferred to a
  todo; the tap routed like the morning gate (no `NewTaskRoute` change, no
  `targetScene`, no `isSameSession`); D8 corrected with a Sync todo; Q1 and
  Q4 merged into one question.
- **Applied (single voice, taste):** no `silenced` state (Claude);
  delivered reminders removed when Plan is shown after the start, not on any
  activation (Codex); a new start time moves P only at the next activation
  (Codex); ADR and `CONTEXT.md` in the Docs step (Claude).
- **Deferred to TODOS:** weekday selection, an App Intent, a Focus/silenced
  hint.
- **User Challenges for the final gate (both voices, change your direction):**
  UC1 decouple the reminder time from review eligibility (two times: a
  backstop) instead of D1's one start bell, which the todo suggested ("its
  hour can replace `PlanDay.eveningHour`"); UC2 split the work into two PRs
  (evening start first, reminder second).
- **Not applied, noted for the gate:** Codex's "trial an external reminder
  first" and Claude's "look at `DayReview.reviewedAt` first" (an evidence
  check before building; the todo is in SPEC v1).

### CEO phase, review sections (SELECTIVE EXPANSION, implementation-ready)

**Current scope.** Mode SELECTIVE EXPANSION (fixed by /autoplan). Accepted:
CEO-0B-route (later replaced by gate-style routing), CEO-X2 (E8), CEO-X3
(next-reminder line). Accepted then deferred by the voices: CEO-X1 (D11).
Deferred: CEO-X4, CEO-X5 and the voices' three todos. Declined: CEO-X6,
CEO-X7, `silenced`. Pending for you: Q1–Q4, UC1, UC2.

**Section 1: Architecture.**

```
                ┌──────────── DailyPlannerApp ─────────────┐
                │ @State clock, calendarEvents, reminder   │
                │ init: center.delegate = reminder.forwarder│
                └──┬───────────────┬────────────────────┬──┘
     environment   │               │ activation         │ Settings scene
                   ▼               ▼                    ▼
   RootView ◄── pendingEveningSession ── EveningReminder ──► SettingsView
   │ activate(): resolved(evening)        │  (@Observable)     EveningSettingsSection
   │ openEveningSession()                 │  access, scheduleFailed
   │ removeDelivered() on Plan            │  refresh/reconcile/turnOn
   ▼                                      │  forwarder (nonisolated NSObject)
   PlanView ── PlanStep(evening,          ▼
               skippedAt, sessionOpenedAt) UNUserNotificationCenter (system)
                                           repeating "evening-reminder"
   Support (hostless-tested): EveningTime · PlanDay · NotificationAccess ·
                              EveningReminderRequest
```

Data flow, four paths for the tap: happy (tap → flag → `activate()` takes it
→ Plan on the standard day, review first); nil (no window yet → flag waits
for `onAppear`, or the Mac safety net opens one); empty (reminder off or not
allowed → `wanted` is nil → no request, nothing fires); error
(`requestAuthorization`/`add` throws → logged, `turnOn` false or
`scheduleFailed` shown). State machine for `access`:
`unknown → {notDetermined, allowed, denied}`, `notDetermined → {allowed,
denied}` by the prompt, `allowed ↔ denied` by System Settings; `allowed →
notDetermined` is prevented by `refresh()`'s no-downgrade rule. Pending flag:
`false → true` (tap) `→ false` (taken, or cleared when `openMainWindow`
fails). Coupling added: views read `EveningTime` from `@AppStorage`; the
service reads the same keys; one service, no new cross-module cycle.
Scaling: one request per device; nothing grows. Single point of failure:
the delegate reference (strong-ref rule, E2). Security architecture: no new
surface (local only). Rollback: R12. Findings: the routing (resolved by the
voices). No new artifact without a consumer: the next-reminder line and
`scheduleFailed` are user-facing.

**Section 2: Error & Rescue Map.**

```
  CODEPATH                          | WHAT CAN GO WRONG                     | ERROR
  ----------------------------------|---------------------------------------|---------------------------
  EveningReminder.turnOn            | not allowed for this app (unsigned)   | UNError.notificationsNotAllowed
                                    | prompt answered Don't Allow           | granted == false (no error)
  EveningReminder.reconcile → add   | request rejected                      | Error thrown by add(_:)
  EveningReminder.refresh           | settings read lags after Allow        | (none; stale status)
  forwarder.didReceive              | unknown category                      | (none)
  Mac safety net → openMainWindow   | no window can open                    | returns false
  EveningTime(minute:)              | corrupt stored value                  | (none; out of range)
  DatePicker ↔ EveningTime          | DST gap at the chosen time            | (none; range 12:00–23:59)

  ERROR                     | RESCUED? | RESCUE ACTION                         | USER SEES
  --------------------------|----------|---------------------------------------|---------------------------
  notificationsNotAllowed   | Y        | log, re-read access, return false     | toggle off, D6 row
  granted == false          | Y        | access = denied                       | toggle off, denied footer
  add(_:) throws            | Y        | log, scheduleFailed = true, retry next| "Couldn't set the reminder…"
  stale status after Allow  | Y        | never downgrade allowed               | toggle stays on
  unknown category          | Y        | ignore                                | nothing (not ours)
  openMainWindow false      | Y        | log, clear flag                       | nothing happens (rare) ← WARNING
  corrupt minute            | Y        | read as 18:00                         | Starts shows 18:00
```

Finding fixed here: `add(_:)` failure was silent; now `scheduleFailed`.

**Section 3: Security & Threat Model.** No new attack surface: local
notifications only, no network, no new data store, no PII in the
notification text, the deep links are constants, and the only input is a
bounded time picker whose stored value falls back to 18:00. No issues found.

**Section 4: Data Flow & Interaction Edge Cases.**

```
  Settings time: picker Date ─► EveningTime(date:) ─► @AppStorage minute ─► reconcile()
     shadow: out of range → default; DST → range avoids it; corrupt → default
  Tap: didReceive(category) ─► flag ─► RootView takes ─► openEveningSession()
     shadow: no window → onAppear / Mac safety net; two taps → second re-opens (harmless)
```

Async ordering (invariant: after a tap, P = standard(tap time) and Plan is
selected). Order A, `activate()` then take: `resolved` runs, then the tap
sets P and `appliedStandard` to the standard day. Order B, take (onChange)
then `activate()`: `resolved(current: P, lastStandard: standard)` returns P
unchanged. Mechanism: `openEveningSession()` writes `appliedStandard`.
Regression proof: the new "tap and activation commute" `PlanDay` test.

| Interaction | Edge case | Handled? | How |
| --- | --- | --- | --- |
| Reminder toggle | double tap during the prompt | **was no** | `isRequesting` guard (added) |
| Reminder toggle | Don't Allow | yes | toggle off, denied row |
| Starts picker | change behind the iOS sheet | yes | P moves at next activation (D4) |
| Tap | Settings sheet open | yes | tab changes behind it (R5) |
| Tap | stale, next morning | yes | standard day for then (D3) |
| Tap | app quit (Mac) | yes | launch window takes the flag |
| Tap | two windows | yes | first to activate / key window (R8) |
| Daily + E8 test both delivered | two taps | yes | each opens the session; harmless |

**Section 5: Code Quality.** New code follows existing patterns
(`CalendarAccess` → `NotificationAccess`, `CalendarEventStore` →
`EveningReminder`, `TimelineHours` keys → `EveningTime`). Two places hold
the settings (views via `@AppStorage`, the service via `UserDefaults`), by
design for previews (E3). No method branches more than five times as
specified. Over-engineering removed by the voices (window router, D11,
`silenced`). Finding: the re-entrancy guard (Section 4). No other issues.

**Section 6: Test Review.**

```
  NEW THING                         | TYPE   | TEST (plan)                          | GAP
  ----------------------------------|--------|--------------------------------------|------
  EveningTime (range, DST, nextFire)| unit   | EveningTimeTests                     | —
  PlanDay with evening              | unit   | PlanDayTests incl. DST, D4           | —
  tap/activation commute            | unit   | PlanDayTests (added this section)    | —
  PlanStep evening + E5             | unit   | PlanStepTests (Calendar.current)     | —
  NotificationAccess states         | unit   | NotificationAccessTests              | —
  wanted request / identifiers      | unit   | EveningReminderRequestTests          | —
  service: turnOn, reconcile, guard | manual | spike + manual checks                | no host
  delegate, pending tap, safety net | manual | simctl push, E8, Mac checks          | no host
  Settings section, previews        | build  | xcodebuild build macOS + iOS         | —
```

Assertion check: each unit test names an exact value (21:29 false, 21:30
true; a request with hour 21 minute 30; `.raise`-free since routing is
gone). no_claim: the unit tests don't prove delivery or taps (no host;
manual checks and the spike cover them). The 2am-Friday test: the Mac spike
(R1). The hostile test: tap during the prompt (guard). Flakiness: date tests
use fixed dates; `PlanStep` cases use `Store.now` (29 March 2026, a DST day
in the EU), so the helper sets hours by components, not seconds.

**Section 7: Performance.** One `getNotificationSettings` and at most one
`add`/`remove` per activation and per Settings change; one pure `PlanStep`
input more per redraw. Nothing grows with data. No issues found.

**Section 8: Observability.** Finding: nothing recorded what the reminder
did. Added: the "Reminder" `Logger` (reconcile outcomes, taps, who took the
tap, errors). For a single-user app, Console is the dashboard; the
next-reminder line is the user's own check that it's set.

**Section 9: Deployment & Rollout.** No migration: two new `UserDefaults`
keys, no SwiftData change. The feature ships off by default, which is its
flag. Finding: rollback leaves the system-held request firing (R12, added).
Post-deploy check: the manual list, first on the simulator, then the Mac
spike result.

**Section 10: Long-Term Trajectory.** Reversibility 4/5: the code reverts
cleanly, the scheduled request needs R12's step. Debt: the E8 DEBUG argument
(small, documented), the evening start's sync before CloudKit (todo), the
deferred skip rule (todo). Path dependency: D1 couples the reminder and the
review boundary; the ADR records why, and UC1 is the place to undo it.
Platform potential: the service and forwarder can carry other notifications
later (an App Intent todo).

**Section 11: Design & UX.**

```
  Settings ─► Evening Session section
     ├─ Starts [18:00]   (always enabled)
     ├─ Reminder [off]   ── on ─► prompt ─► Allow ─► on + "Next reminder: today at 21:30"
     │                                 └─► Don't Allow ─► off, disabled, denied footer + button
     └─ footer: explanation (+ next reminder | denied | couldn't set)
  21:30 banner ─► tap ─► Plan (Tomorrow) ─► Review today ─► Finish ─► plan tomorrow
```

| Feature | Loading | Empty | Error | Success | Partial |
| --- | --- | --- | --- | --- | --- |
| Reminder toggle | `unknown`: stored choice, disabled | off | denied / couldn't set | on + next reminder | allowed but styles off: not detected (todo) |
| Tap | — | nothing to review: straight to planning | no window: safety net | review first | sheet up: behind it |

The section uses standard `Form` controls like the Timeline section, so it
reads as part of Settings, not a new pattern. DESIGN.md doesn't exist yet
(todo). Accessibility: VoiceOver label for the second "Starts", Dynamic Type
through `Form`. Phase 2 (design review) runs next.

**NOT in scope.** Deferred (todos): offering the reminder from Plan,
Snooze, weekday selection, an App Intent, a Focus/silenced hint, the skip
that ends at the evening start (D11), syncing the evening start. Rejected:
text that counts what's waiting, an app badge, Time Sensitive delivery (needs
the developer account).

**What already exists.** `PlanDay`/`PlanStep` (extended), the morning gate's
first-window rule (reused for the tap), `CalendarAccess` and
`CalendarEventStore` patterns (copied for access and the service),
`TimelineHours` key pattern (copied), `NewTaskCommands.openMainWindow()`
(shared), `RootView.activate()` (extended), the `-clockOffsetDays` and
`-seedEvents` DEBUG arguments (pattern for E8).

**Error & Rescue Registry:** the Section 2 tables (7 rows, 0 critical gaps,
1 warning).

**Failure Modes Registry.**

```
  CODEPATH              | FAILURE MODE              | RESCUED? | TEST?  | USER SEES?            | LOGGED?
  ----------------------|---------------------------|----------|--------|-----------------------|--------
  turnOn                | not allowed (unsigned Mac)| Y        | manual | toggle off, D6 row    | Y
  reconcile/add         | add throws                | Y        | manual | "Couldn't set…"       | Y
  refresh               | stale status after Allow  | Y        | manual | toggle stays on       | N
  tap at launch         | no RootView yet           | Y        | manual | Plan after launch     | Y
  tap, Mac, no window   | openMainWindow fails      | Y        | manual | nothing (rare)        | Y
  delivery              | Focus / summary holds it  | N        | N      | late or no banner     | N  ← accepted (R6, todo)
  rollback              | request keeps firing      | Y (R12)  | N      | banner, app ignores   | N
```

The Focus row is RESCUED=N, TEST=N, but the user sees a late or missing
banner rather than a silent wrong state, and it's an OS behaviour: accepted
risk with a todo, not a critical gap. Critical gaps: 0.

**Dream state delta.** After this plan, the evening session has a start, a
bell and a one-tap entry on each device. Still between here and the
12-month ideal: knowing what's waiting (text, skipping empty days), choosing
weekdays, a synced evening start, and a backstop if UC1 goes that way.

**Stale diagram audit.** The plan's data-flow diagram matches the decisions
after the voices; no ASCII diagrams exist in the source files touched.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~1h / CC: ~10min)** — EveningReminder — Add the `scheduleFailed` state and its footer line
  - Surfaced by: Section 2 — `add(_:)` failure was silent
  - Files: DailyPlanner/Services/EveningReminder.swift, DailyPlanner/Views/SettingsView.swift
  - Verify: manual (force an `add` failure in a DEBUG build; footer shows the line)
- [ ] **T2 (P1, human: ~30min / CC: ~5min)** — EveningReminder — Guard `turnOn()` against re-entry
  - Surfaced by: Section 4 — double tap during the prompt
  - Files: DailyPlanner/Services/EveningReminder.swift
  - Verify: manual (two quick taps on a fresh install, one prompt)
- [ ] **T3 (P1, human: ~30min / CC: ~5min)** — PlanDay — Test that a tap and an activation commute
  - Surfaced by: Section 4 async ordering
  - Files: DailyPlannerTests/PlanDayTests.swift
  - Verify: xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
- [ ] **T4 (P2, human: ~30min / CC: ~5min)** — EveningReminder — "Reminder" logger
  - Surfaced by: Section 8
  - Files: DailyPlanner/Services/EveningReminder.swift
  - Verify: manual (Console filtered to the category)
- [ ] **T5 (P2, human: ~15min / CC: ~3min)** — Docs — Note R12's rollback step in the PR description
  - Surfaced by: Section 9
  - Files: docs/plans/evening-reminder.md (already), PR body
  - Verify: PR body names the rollback step

_No new tasks from Sections 3, 5, 7, 10, 11 beyond the plan's own steps._

```
  +====================================================================+
  |            MEGA PLAN REVIEW — COMPLETION SUMMARY                   |
  +====================================================================+
  | Mode selected        | SELECTIVE EXPANSION                         |
  | System Audit         | clean base; 3 sibling batches; no prior code|
  | Step 0               | 3 small expansions; spec loop 3 rounds      |
  | Section 1  (Arch)    | 1 issue (routing; resolved by voices)       |
  | Section 2  (Errors)  | 7 error paths mapped, 1 GAP (fixed)         |
  | Section 3  (Security)| 0 issues found, 0 High severity             |
  | Section 4  (Data/UX) | 8 edge cases mapped, 1 unhandled (fixed)    |
  | Section 5  (Quality) | 1 issue found (same as Section 4)           |
  | Section 6  (Tests)   | Diagram produced, 1 gap (fixed)             |
  | Section 7  (Perf)    | 0 issues found                              |
  | Section 8  (Observ)  | 1 gap found (fixed)                         |
  | Section 9  (Deploy)  | 1 risk flagged (R12)                        |
  | Section 10 (Future)  | Reversibility: 4/5, debt items: 3           |
  | Section 11 (Design)  | 1 issue (partial state undetected; todo)    |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (10 items)                          |
  | What already exists  | written                                     |
  | Dream state delta    | written                                     |
  | Error/rescue registry| 7 rows, 0 CRITICAL GAPS                     |
  | Failure modes        | 7 total, 0 CRITICAL GAPS                    |
  | TODOS.md updates     | 7 items proposed (all added)                |
  | Scope proposals      | 7 proposed, 3 accepted (EXP + SEL)          |
  | CEO plan             | written                                     |
  | Outside voice        | codex completed                             |
  | Lake Score           | N/A (no coverage-scored questions)          |
  | Diagrams produced    | 4 (architecture, data flow, state, user flow)|
  | Stale diagrams found | 0                                           |
  | Unresolved decisions | 6 (Q1–Q4, UC1, UC2: for the final gate)     |
  | Reality rows         | 7/7 rows (PLAN_REALITY), 3 unverified       |
  +====================================================================+
```

### Design phase (autoplan, 2026-11-13)

**Step 0.** Initial design completeness 6/10: the Settings section, its
states and copy were specified, but not the hierarchy, the asking and
failure states, the Mac's non-modal prompt, or layout at the medium detent.
A 10 here: every D6 state shown as the user sees it, the consequence of the
time choice where it's chosen, every tap ending somewhere visible, and
VoiceOver/keyboard behaviour stated. DESIGN.md: none (todo exists); the
review uses the Timeline section's `Form` pattern and the Calendar section's
"Open System Settings" wording as the reference. Focus: all 7 passes
(auto-decided, P1). Mockups: not generated; /autoplan's design checklist
puts the dual voices at Step 0.5, and a native grouped `Form` row is fixed
by the platform.

**Claude SUBAGENT (design — independent review)** (`INPUT: design 76ec8bed…`,
matches the snapshot; completed). High: H1 a Mac tap with Settings key or
only Settings open does nothing (the CEO simplification dropped that case),
and the iOS sheet hides the result; H2 the Mac prompt isn't modal and the
toggle snaps back while it waits; H3 a `turnOn()` failure can be silent;
H4 the appended accepted-requirements log contradicts the body; H5 the time
choice's consequence ("not before") isn't stated where it's chosen. Medium:
M1 live status buried at the end of the footer, and "Next reminder" repeats
the time; M2 the notification text isn't true for every tap; M3 two-stage
effect of a time change, Mac picker writes per segment, range not stated;
M4 the section sits below the fold in the sheet; M5 banner and sound while
Plan is up, removal trigger undefined; M6 an untaken tap fires hours later;
M7 a tap can erase review choices; M8 missing previews; M9 accessibility.

**CODEX SAYS (design — UX challenge)** (gpt-6-astra, completed). High: a
time change still dismantles a review behind Settings (apply both at the
next activation); a tap can produce no visible result (dismiss non-editing
Settings, open a main window when none can present Plan); the denied toggle
misrepresents the preference (bind to the stored choice, allow turning it
off, show "Blocked" separately). Medium: the consequence is hidden in the
footer (label and place it at the time picker); asynchronous states are
flags, not presentations; "Next reminder" promises delivery; foreground
reminders interrupt a session under way; responsive layout unverified
(medium detent, 460-point Mac window, accessibility sizes); accessibility is
one label, not a standard. VERDICT: FINDINGS.

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD (classifier: OPERATE / app UI):
  Check                                    Claude  Codex  Consensus
  1. Brand unmistakable in first screen?   N/A     N/A    N/A (a Settings section)
  2. One strong visual anchor?             N/A     N/A    N/A
  3. Scannable by headlines only?          yes     yes    CONFIRMED (header + row labels)
  4. Each section has one job?             partly  partly CONFIRMED gap → fixed (status in row, one footer)
  5. Cards actually necessary?             none    none   CONFIRMED (no cards)
  6. Motion improves hierarchy?            N/A     N/A    N/A (none)
  7. Premium without decorative shadows?   yes     yes    CONFIRMED (native Form)
  Hard rejections triggered:               none    none   CONFIRMED
```

Cross-phase themes: both design voices, like the CEO voices, flag the D1
coupling (H5; Codex's hierarchy finding); it stays UC1 for the gate, now
with the design wording.

**Pass 1, Information Architecture: 5 → 8.** First: Evening Session at the
top of the sheet and the General tab (was below Timeline; M4). Second: the
two controls, with live status as a line in the toggle's row (M1, Codex).
Third: one fixed footer, consequence first ("not before"; H5, Codex) plus
the range and when a change applies (M3). Diagram in D7. Not 10: whether the
coupling itself is right is Q1/UC1.

**Pass 2, Interaction State Coverage: 4 → 9.**

```
  FEATURE          | LOADING            | EMPTY (off)  | ERROR                         | SUCCESS            | PARTIAL
  -----------------|--------------------|--------------|-------------------------------|--------------------|------------------------
  Daily reminder   | unknown: stored,   | Off, no line | turn-on failed / schedule     | "Scheduled daily." | denied while on:
  toggle           | disabled; asking:  |              | failed: red line              |                    | "Blocked…" + button
                   | On, disabled (+Mac |              |                               |                    |
                   | line)              |              |                               |                    |
  Tap              | —                  | no session to| no main window: one opens     | Plan, review first | editing sheet up:
                   |                    | run: planning|                               |                    | tab changes behind it
```

Added: the Asking and Turning-on-failed rows (H2, H3, Codex), the denied
toggle bound to your choice (Codex), previews for every row (M8), and
`EveningReminderStatus` with a test per row. Not 10: whether a silenced
system style is detected (todo).

**Pass 3, User Journey: 5 → 8.**

```
  STEP | USER DOES                         | USER FEELS        | PLAN SPECIFIES?
  -----|-----------------------------------|-------------------|------------------------------
  1    | Opens Settings                    | oriented          | Evening Session first (D7)
  2    | Picks 21:30                       | knows the cost    | footer "not before" (D7)
  3    | Turns on Daily reminder           | asked, not lost   | Asking row, Mac line (D6)
  4    | 21:30, banner                     | nudged            | D5, D9 text true for any tap
  5    | Taps (Settings open or not)       | lands in review   | sheet closes; Mac front window (E4)
  6    | Reviews, plans, done              | finished          | delivered cue removed (D5)
  7    | Already in Plan at 21:30          | undisturbed       | no banner while Plan is up (D5)
```

Fixed: dead taps (H1, Codex), the stale-tap expiry (M6), interruption while
in Plan (M5, Codex), two-stage time changes (M3, Codex: both apply at the
next activation). Rejected M7 (keeping P when a review has carry-over
choices): D3 accepted that loss as the cost of the tap opening the evening
session; reopening it adds coupling between `RootView` and the review draft.
Not 10: Q1.

**Pass 4, AI Slop Risk: 8 → 9.** OPERATE surface; a native grouped `Form`
with platform pickers, no cards, no decoration, utility copy. Fixed: the
notification body is now true for every tap (M2: "Time to look back on the
day and plan ahead."). No hard rejections.

**Pass 5, Design System Alignment: 4 → 6.** No DESIGN.md. The section reuses
the Timeline section's structure and the Calendar section's button wording,
system secondary text for status and system red for failures. Not higher:
there's no token vocabulary to cite until DESIGN.md exists (todo:
`/design-consultation`).

**Pass 6, Responsive & Accessibility: 3 → 8.** Per platform: compact picker
in the iOS sheet, stepper field in the 460-point Mac window; the section is
first so it's above the fold at the medium detent. Accessibility: VoiceOver
labels ("Evening session starts", "Evening reminder"), the status line read
with the toggle, hints for the disabled toggle, no announcement as time
passes (static text), Tab order on the Mac (Starts, Daily reminder, button),
44-point targets from the native controls. Manual checks at iPhone SE width
and accessibility5, and in the 460-point window in the denied and failed
states. Not 10: VoiceOver focus after a tap is left to the tab change (not
specified further).

**Pass 7, Unresolved Design Decisions.**

```
  DECISION NEEDED                              | IF DEFERRED, WHAT HAPPENS
  ---------------------------------------------|---------------------------------------------
  Q1 start bell vs backstop (UC1)              | a late reminder time blocks an early review
  Let Tomorrow picked by hand include today    | (design H5 idea; changes #37's D2) stays as is;
    in review                                  |   noted under UC1 for you
  Section first vs after Timeline (taste)      | first, as applied
  "Daily reminder" label, notification body    | as applied; D9 is listed under "Also check"
    text (taste)                               |
  Drop "Next reminder" line (taste)            | dropped for "Scheduled daily."
```

Resolved here: 9 (dead taps, asking state, turn-on failure line, log note,
footer consequence, status line, time change at activation, foreground
suppression, accessibility). Deferred: 0 new todos (DESIGN.md and the
silenced hint already are).

**NOT in scope (design).** A DESIGN.md (todo, `/design-consultation`); a
silenced-style hint (todo); VoiceOver focus placement after a tap; keeping P
when a review has carry-over choices (rejected, M7).

**What already exists (design).** The Timeline section's `Form` rows and
footer, the Calendar section's access row and "Open System Settings" button
and its `openURL` handling, `SettingsSheet` at the medium detent, the
duplicate-label pattern ("Starts") resolved with an accessibility label.

<!-- autoplan-baseline-edits:design {"sourceSha256":"7dd2d134ffb544600195bfe10f6ba1e3c083c6fefd37d42d359f11b6834e6fc3","replacements":[{"oldText":"  - A sheet that's up stays up, and the tab changes behind it (R5).\n","newText":"  - The Settings sheet closes itself; a sheet holding input stays up, and the\n    tab changes behind it (R5, E4).\n"},{"oldText":"- **D4: Changing the time.** Everything that reads the standard day follows,\n  but P doesn't move behind your back:\n  - **Plan's switch.** P follows the new start at the next activation, by the\n    normal rule (plan-today D3: only if the standard day changed). It isn't\n    re-resolved while Settings is open, so a review behind the iOS sheet keeps\n    its carry-over choices, and typing a time on the Mac doesn't flip P.\n  - **Review.** Today is offered from the new time, on the next redraw.\n","newText":"- **D4: Changing the time applies at the next activation, all at once.**\n  Only the reminder moves right away:\n  - **The reminder** is rescheduled at the new time as soon as you change it.\n  - **Plan** (both which side it opens on and whether today is reviewable)\n    uses the evening start that was in effect at the last activation:\n    `RootView` keeps `appliedEvening`, set in `activate()`, and passes it to\n    `PlanView` and `PlanStep`. So a review open behind the iOS sheet isn't\n    pulled away when you move the time, typing a time on the Mac doesn't\n    redraw Plan per segment, and P and review eligibility never disagree.\n  - At that next activation P follows by the normal rule (plan-today D3:\n    only if the standard day changed).\n"},{"oldText":"    evening. What it opens follows the new time: before the evening start,\n    review past days and plan today; after it, the evening session.\n  - **The reminder** is rescheduled at the new time, at once.\n","newText":"    evening. What it opens follows the applied start: before it, review past\n    days and plan today; after it, the evening session.\n"},{"oldText":"  - Delivered reminders are removed when Plan is shown after the evening\n    start (the session has been entered), not on any activation: opening the\n","newText":"  - **Removing delivered reminders:** when Plan is selected in an active\n    window after the evening start, the session has been entered, so\n    delivered reminders are removed. `RootView` checks on a tab change, on\n    activation and when a reminder arrives in the foreground. Opening the\n"},{"oldText":"  - With the app in front, it still shows as a banner with sound, since P\n    never flips mid-use. Tapping it opens the session.\n","newText":"  - **In the foreground:** if Plan is already selected in an active window,\n    the reminder isn't shown (`willPresent` returns no options) and is\n    removed; otherwise it shows as a banner in the list, without sound,\n    since you're already in the app. Tapping it opens the session.\n"},{"oldText":"  Alert and sound; no badge, not provisional.\n","newText":"  Alert and sound; no badge, not provisional. The toggle shows your stored\n  choice, except while asking (On), and before permission was asked or after\n  turning on failed (Off). Live status sits in a second line under it (D7):\n"},{"oldText":"  | State | Reminder toggle | Footer adds | Button |\n","newText":"  | State | Daily reminder toggle | Status line under it | Button |\n"},{"oldText":"  | Not asked | Off, enabled. Turning it on shows the system prompt: Allow turns it on; Don't Allow leaves it off, and the state becomes Denied | — | — |\n  | Allowed (also provisional; ephemeral on iOS only) | Your choice | Next reminder (D7) | — |\n  | Denied | Off, disabled | \"Notifications are off for Daily Planner. Turn them on in System Settings to get the reminder.\" | Open System Settings |\n","newText":"  | Not asked | Off, enabled. Turning it on asks (next row) | — | — |\n  | Asking (the prompt is up) | On, disabled | iOS: none (the alert is in front). Mac: \"Allow notifications in the alert at the top right of the screen.\" | — |\n  | Allowed, on | On | \"Scheduled daily.\" | — |\n  | Allowed, off | Off | — | — |\n  | Denied | Your stored choice, enabled; turning it on doesn't ask (the system won't) | When on: \"Blocked by notification settings. Turn them on to get the reminder.\" | Open System Settings |\n  | Turning on failed (`requestAuthorization` threw, R1) | Off | \"Couldn't turn on the reminder: notifications aren't allowed for this build.\" | — |\n  | Scheduling failed (`add(_:)` threw) | On | \"Couldn't set the reminder. Daily Planner tries again next time it opens.\" | — |\n"},{"oldText":"  - The choice is kept while notifications are denied. Turn them back on in\n    System Settings and the reminder comes back at the next activation, and\n    the toggle shows On again.\n  - No status row, unlike Calendar Events: there's one thing to allow, and\n    the toggle shows it.\n","newText":"  - Don't Allow at the prompt leaves the toggle Off and shows Denied.\n  - Your choice survives a denial, visibly: the toggle stays On with the\n    \"Blocked\" line, and you can turn it off there. When notifications come\n    back, an On reminder is scheduled at the next activation.\n"},{"oldText":"    which falls back to the Notifications pane if `id=` is ignored (R7).\n","newText":"    which falls back to the Notifications pane if `id=` is ignored (R7). The\n    button keeps the existing Calendar wording (\"Open System Settings\") on\n    both platforms, so the two sections read alike.\n"},{"oldText":"- **D7: Settings layout.** A section \"Evening Session\", below Timeline:\n  - **Starts**: the time picker, 18:00, in the locale's time format.\n    VoiceOver reads it as \"Evening session starts\", since Timeline also has a\n    \"Starts\" row.\n  - **Reminder**: a toggle, off.\n  - Footer: \"From this time, Plan opens on Tomorrow and reviews today. The\n    reminder is a daily notification at this time that opens Plan.\" When\n    notifications are denied, D6's sentence follows, and the button sits in\n    the section.\n  - With the reminder on and allowed, the footer ends with when it next\n    fires: \"Next reminder: today at 21:30\" or \"tomorrow at 21:30\", the time in\n    the locale's format (`.formatted(date: .omitted, time: .shortened)`). It\n    confirms the reminder is set without waiting for it. It's computed from\n    `Date.now`, not `DayClock` (the reminder fires on real time, and\n    `-clockOffsetDays` mustn't shift the line; the Mac Settings scene has no\n    clock either), inside a `TimelineView(.everyMinute)`, so it turns from\n    \"today\" to \"tomorrow\" while Settings is open. If scheduling failed, the\n    footer says so instead (E2's `scheduleFailed`).\n","newText":"- **D7: Settings layout.** A section \"Evening Session\", **first** in the\n  iOS sheet and in the Mac General tab: it shapes the app's core habit, and\n  the sheet opens at the medium detent, where a section below Timeline's\n  long footer would start below the fold.\n"},{"oldText":"  On the Mac it's in the General tab. On iPhone and iPad it's in the sheet,\n  between Timeline and Calendar Events.\n","newText":"  ```\n  EVENING SESSION\n  Starts                                   [ 21:30 ]\n  Daily reminder                              [ ●  ]\n    Scheduled daily.                    (status line)\n  [Open System Settings]                (denied only)\n  From this time, not before, Plan switches to Tomorrow and reviews today.\n  Any time from 12:00 to 23:59; a new time applies the next time you open\n  the app. Focus and notification settings can delay or hide the reminder.\n  ```\n\n  - **Starts**: the time picker, 18:00, in the locale's time format\n    (`.compact` on iOS, `.stepperField` on the Mac, the platform defaults in a\n    grouped `Form`). VoiceOver reads it as \"Evening session starts\", since\n    Timeline also has a \"Starts\" row.\n  - **Daily reminder**: a toggle, off. VoiceOver reads it as \"Evening\n    reminder\"; when it's disabled, its hint gives the reason (\"Checking\n    notification settings\" or \"Waiting for your answer to the notification\n    prompt\").\n  - **Status line**: the D6 status as secondary text in the toggle's row\n    (a `VStack` label), red for the two failures, secondary colour\n    otherwise. Static text, so nothing is announced as time passes.\n  - **Footer**: one fixed explanation, the consequence first (\"not\n    before\"), the range and when a change applies, and that delivery isn't\n    guaranteed.\n  - Rejected: a \"Next reminder: today at 21:30\" line with a per-minute\n    `TimelineView` (CEO-X3). It repeated the time shown one row above and\n    implied a delivery the app can't confirm; \"Scheduled daily.\" says what\n    the app controls.\n"},{"oldText":"- **D9: The notification.** Title \"Evening Session\", body \"Review today and\n  plan tomorrow.\", default sound. No actions.\n","newText":"- **D9: The notification.** Title \"Evening Session\", body \"Time to look back\n  on the day and plan ahead.\", default sound. No actions. The body stays true\n  wherever the tap lands: an older unreviewed day first, planning when today\n  had no blocks, or the morning flow after a stale tap.\n"},{"oldText":"      front), the window that appears active (key on the Mac) takes it. With\n      several windows, which one switches is otherwise arbitrary, as for the\n      morning gate.\n    - Mac with no visible window: one opens and takes it.\n    - A sheet over the window doesn't stop it: the tab changes behind it.\n","newText":"      front), the window that appears active (key on the Mac) takes it, or,\n      on the Mac with the Settings window key, the front main window, raised.\n      With several windows, which one switches is otherwise arbitrary, as for\n      the morning gate.\n    - Mac with no visible main window: one opens and takes it.\n    - The iOS Settings sheet closes; a sheet holding input stays and the tab\n      changes behind it (R5).\n"},{"oldText":"  - `EveningTime.nextFire(after:calendar:)`: the next date the reminder fires,\n    for the footer (D7).\n","newText":""},{"oldText":"    `notDetermined`, `allowed`, `denied`, and what Settings shows for each\n    (D6): `shownValue(isOn:)` (`unknown` and `allowed` show the stored\n    choice; `notDetermined` and `denied` show off), whether the toggle is\n    enabled, whether the next-reminder line shows, the footer sentence and\n    the button. The service maps `UNAuthorizationStatus` onto it\n    (`.ephemeral` behind `#if os(iOS)`, unknown future cases as `denied`, as\n    `CalendarAccess` does).\n","newText":"    `notDetermined`, `allowed`, `denied`. The service maps\n    `UNAuthorizationStatus` onto it (`.ephemeral` behind `#if os(iOS)`,\n    unknown future cases as `denied`, as `CalendarAccess` does).\n  - New `Support/EveningReminderStatus.swift`: D6's table as a pure function\n    of `access`, `isOn`, `isRequesting`, `turnOnFailed`, `scheduleFailed`\n    and the platform: the toggle's value and whether it's enabled, its\n    VoiceOver hint, the status line and whether it's an error, and whether\n    the Open System Settings button shows.\n"},{"oldText":"    `RootView` calls it when Plan is shown after the evening start (D5).\n","newText":"    `RootView` calls it when Plan is selected in an active window after the\n    evening start, and sets `planIsShown`, which `willPresent` reads to\n    suppress a reminder while Plan is on screen (D5).\n  - `isRequesting` and `turnOnFailed` are observable, for D6's Asking and\n    Turning-on-failed rows; `turnOnFailed` clears on the next successful\n    `turnOn()`.\n  - `tapCount`: goes up on every reminder tap; the iOS `SettingsSheet`\n    dismisses itself when it changes (E4).\n"},{"oldText":"    `scheduleFailed`, which Settings shows instead of the next-reminder line\n    (\"Couldn't set the reminder. Daily Planner tries again next time it\n    opens.\"); the next successful `reconcile()` clears it. No failure is\n    silent.\n","newText":"    `scheduleFailed`, which Settings shows as the status line (\"Couldn't set\n    the reminder. Daily Planner tries again next time it opens.\"); the next\n    successful `reconcile()` clears it. No failure is silent.\n"},{"oldText":"  - `willPresent` returns banner, list and sound for the reminder (D5).\n","newText":"  - `willPresent` returns no options while `planIsShown` (and removes the\n    reminder), else banner and list without sound (D5).\n"},{"oldText":"    `RootView` that can act on it.\n","newText":"    `RootView` that can act on it, and cleared when the app resigns active,\n    so a tap nobody took never pulls you to Plan hours later.\n"},{"oldText":"  `access.shownValue(isOn:)`. Turning it on awaits `turnOn()` and stores\n  `true` only if that returns `true`. `RootView` and `PlanView` read the\n  evening start through `@AppStorage` too, so a change redraws them (D4).\n","newText":"  the status's toggle value. Turning it on when not asked yet awaits\n  `turnOn()` and stores `true` only if that returns `true`; when allowed or\n  denied it stores `true` at once (denied shows the Blocked line; the system\n  won't prompt again). Turning it off stores `false`. `RootView` reads the stored evening start\n  through `@AppStorage` and copies it into `appliedEvening` at each\n  activation; `PlanView` gets `appliedEvening` from `RootView` (D4).\n"},{"oldText":"    already active (a banner clicked while in front): on the Mac only the\n    window that appears active (`@Environment(\\.appearsActive)`, as ⌘N's\n    key-window check learned) takes it; on iOS any;\n","newText":"    already active (a banner clicked while in front): on the Mac the window\n    that appears active (`@Environment(\\.appearsActive)`, as ⌘N's key-window\n    check learned) takes it; if no main window appears active (the Settings\n    window is key), the frontmost main window takes it and is raised\n    (`makeKeyAndOrderFront`, un-minimised); on iOS any;\n"},{"oldText":"  - **Mac with no visible window:** once the app is active and one\n    main-queue turn later, if the flag is still set and no window of the app\n    is visible (`NSApp.windows`, not `HostWindow`, which counts only attached\n    readers), the service calls `openMainWindow()`; the new window takes the\n    flag in `onAppear`. If that returns false, the flag is cleared. A launch\n","newText":"  - **Mac with no visible main window:** once the app is active and one\n    main-queue turn later (by then a launch or restored window's\n    `HostWindowReader` has attached), if the flag is still set and no main\n    window is visible or minimised (`HostWindow.windows`; the Settings window\n    doesn't count), the service calls `openMainWindow()`; the new window\n    takes the flag in `onAppear`. If that returns false, the flag is cleared. A launch\n"},{"oldText":"    `NewTaskCommands`' `openMainWindow()`.\n","newText":"    `NewTaskCommands`' `openMainWindow()`.\n  - **iOS sheets:** the Settings sheet holds no unsaved input, so it\n    dismisses itself on a tap (it watches `tapCount`), and the Plan tab is\n    visible at once. Sheets that hold input (a task's detail, the estimate\n    prompt) stay up (R5).\n"},{"oldText":"    the applied standard day and `sessionOpenedAt` (D3, E5), so it commutes\n    with `activate()`.\n","newText":"    the applied standard day, `appliedEvening` and `sessionOpenedAt` (D3, D4,\n    E5), so it commutes with `activate()`.\n"},{"oldText":"                    appears active), or onAppear; Mac with no visible\n                    window: openMainWindow()\n","newText":"                    appears active, or the front main window when Settings\n                    is key), or onAppear; Mac with no visible main window:\n                    openMainWindow(); the iOS Settings sheet closes\n"},{"oldText":"RootView ── activate() ─► PlanDay.resolved(…, evening)\n         ── Plan shown after the evening start ─► reminder.removeDelivered()\nPlanView ── PlanStep(…, evening, skippedAt, sessionOpenedAt)\n","newText":"RootView ── activate() ─► appliedEvening = stored start\n                         PlanDay.resolved(…, appliedEvening)\n         ── Plan selected in an active window after the start\n                       ─► reminder.removeDelivered(), planIsShown = true\nPlanView ── PlanStep(…, appliedEvening, skippedAt, sessionOpenedAt)\n"},{"oldText":"| `Support/NotificationAccess.swift` | New: states and what Settings shows (D6) |\n","newText":"| `Support/NotificationAccess.swift` | New: the permission states (E1) |\n| `Support/EveningReminderStatus.swift` | New: D6's table as a pure function (E1) |\n"},{"oldText":"| `Views/SettingsView.swift` | `EveningSettingsSection` in General and in the sheet, reading the service as optional; previews: default, 21:30 with the reminder on, denied (D7) |\n| `Views/RootView.swift` | Reads the evening start and the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`; `openEveningSession()`, `sessionOpenedAt`; removes delivered reminders when Plan is shown after the start (D3, D5, E4, E5) |\n| `Views/PlanView.swift` | Passes the evening start, `skippedAt` and `sessionOpenedAt` (E5) to `PlanStep`; previews pass the evening |\n","newText":"| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; `SettingsSheet` dismisses itself on a tap; previews for every D6 row: unknown, not asked, asking (iOS and Mac), allowed on and off, denied on, turning on failed, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |\n| `Views/RootView.swift` | `appliedEvening` set in `activate()`; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`, the front main window when none is key on the Mac; `openEveningSession()`, `sessionOpenedAt`; `removeDelivered()` and `planIsShown` when Plan is selected after the start (D3, D4, D5, E4, E5) |\n| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; previews pass the evening |\n"},{"oldText":"| `DailyPlannerTests/EveningTimeTests.swift`, `NotificationAccessTests.swift`, `EveningReminderRequestTests.swift` | New (see Tests) |\n","newText":"| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift` | New (see Tests) |\n"},{"oldText":"- **`Views/PlanView.swift`:** one `@AppStorage`, three arguments to\n  `PlanStep`, one init parameter (`sessionOpenedAt`), and \"Skip to Plan\"\n","newText":"- **`Views/PlanView.swift`:** two init parameters (`evening`,\n  `sessionOpenedAt`), three arguments to `PlanStep`, and \"Skip to Plan\"\n"},{"oldText":"  value, one `@State` (`sessionOpenedAt`), one `onChange` (pending tap), the\n  pending-tap check in `onAppear` (outside the Mac-only block) and in\n  `activate()`, the `evening:` argument in `activate()`, and one\n  `removeDelivered()` call when Plan is shown after the evening start.\n","newText":"  value, two `@State`s (`appliedEvening`, `sessionOpenedAt`), one `onChange`\n  (pending tap), one `onChange` of the selection, the pending-tap check in\n  `onAppear` (outside the Mac-only block) and in `activate()`, and the\n  `evening:` argument in `activate()`.\n"},{"oldText":"   `PlanStep` parameters, `NotificationAccess`, `EveningReminderRequest`.\n","newText":"   `PlanStep` parameters, `NotificationAccess`, `EveningReminderStatus`,\n   `EveningReminderRequest`.\n"},{"oldText":"4. **Settings.** The section, the next-reminder line, its previews, Open\n   System Settings. Commit.\n","newText":"4. **Settings.** The section first in both places, the status line, the\n   sheet's self-dismissal, every D6 preview, Open System Settings. Commit.\n"},{"oldText":"  - `nextFire(after:)`: at 21:29 it's today at 21:30; at 21:30 and at 23:00\n    it's tomorrow at 21:30; on 28 March 2026 at 22:00 it's 29 March at 21:30\n    (a 23-hour day).\n","newText":""},{"oldText":"  `scheduleFailed` line and the log lines (manual checks).\n- **`NotificationAccessTests`** (new): each state's `shownValue(isOn:)` for\n  both stored values, enabled flag, next-reminder flag, footer and button\n  (D6): `unknown` shows the stored choice, disabled, no footer; `allowed`\n  shows the stored choice with the next-reminder line; `notDetermined` and\n  `denied` show off, and `denied` has its footer and button.\n","newText":"  service setting the failure flags, and the log lines (manual checks).\n- **`EveningReminderStatusTests`** (new): every row of D6 for both stored\n  values: unknown (stored value, disabled, hint \"Checking notification\n  settings\"); not asked (Off, enabled); asking (On, disabled, the Mac line\n  on the Mac and none on iOS); allowed on (\"Scheduled daily.\") and off (no\n  line); denied on (On, enabled, the Blocked line, button) and off (Off, no\n  line, button); turning on failed (Off, its error line); scheduling failed\n  (On, its error line); a failure line wins over \"Scheduled daily.\".\n"},{"oldText":"- Settings shows Evening Session: Starts 18:00, Reminder off. Turning\n  Reminder on shows the system prompt. Allow leaves it on, with the next\n  reminder in the footer.\n","newText":"- Settings opens with Evening Session first: Starts 18:00, Daily reminder\n  off. Turning it on shows the system prompt, with the toggle On and\n  disabled behind it. Allow leaves it on with \"Scheduled daily.\".\n- With the Settings sheet open, a tap closes the sheet and shows Plan.\n"},{"oldText":"- With the app in front, the banner shows; a tap switches to Plan.\n- With Plan behind the Settings sheet, moving Starts doesn't flip the switch;\n  backgrounding and returning applies it (D4).\n","newText":"- With the app in front on Today, the banner shows without sound; a tap\n  switches to Plan. With Plan already up, no banner shows.\n"},{"oldText":"- Don't Allow at the prompt: the toggle goes back off and is disabled, and the\n  footer and button show. The button opens the app's notification settings.\n  Allowing there and coming back shows the toggle Off and enabled; turning it\n  on schedules without a prompt.\n- On, then notifications denied in the Settings app, then allowed again:\n  back in the app, the toggle shows On and the reminder fires (D6's kept\n  choice).\n","newText":"- Don't Allow at the prompt: the toggle goes back Off, with the button.\n  Turning it on then shows the Blocked line without a prompt; the button\n  opens the app's notification settings. Allowing there and coming back\n  shows \"Scheduled daily.\".\n- On, then notifications denied in the Settings app: the toggle stays On\n  with the Blocked line, and can be turned off there. Allowed again with it\n  On: the reminder fires (D6's kept choice).\n- With the Settings sheet in front, moving Starts doesn't change Plan\n  behind it; backgrounding and returning applies it, P and review together\n  (D4).\n- VoiceOver: \"Evening session starts\", \"Evening reminder\" with its status\n  line, and the disabled hint while asking. The status line isn't announced\n  by itself.\n- Layout: iPhone SE width and accessibility5 text in the denied and failed\n  states; nothing truncated, the button reachable at the medium detent.\n"},{"oldText":"- Tapping Reminder twice quickly on a fresh install shows one prompt.\n","newText":"- Tapping Daily reminder twice quickly on a fresh install shows one prompt.\n"},{"oldText":"- ⌘, › General shows the section. Turning Reminder on prompts (or fails: R1).\n  The footer shows the next reminder.\n","newText":"- ⌘, › General shows Evening Session first. Turning Daily reminder on shows\n  the Mac's prompt at the top right, with the toggle On and disabled and\n  \"Allow notifications in the alert at the top right of the screen.\" (or\n  \"Couldn't turn on the reminder…\" if R1 bites). Allow shows \"Scheduled\n  daily.\".\n- With the Settings window key (set Starts a minute ahead, or use E8), a\n  click on the banner brings the front main window forward on Plan; with\n  only Settings open, a main window opens on Plan.\n- The 460-point Settings window shows the denied and failed states without\n  truncation; Tab moves through Starts, Daily reminder and the button.\n"},{"oldText":"- Turning notifications off in System Settings and coming back: the toggle is\n  disabled, and Open System Settings lands on Notifications (at the app if\n  `id=` works).\n","newText":"- Turning notifications off in System Settings and coming back: the toggle\n  stays On with the Blocked line, and Open System Settings lands on\n  Notifications (at the app if `id=` works).\n"},{"oldText":"  window: the safety net opens one only when no window of the app is\n  visible (E4). Checked by hand.\n","newText":"  window: the safety net opens one only when no main window is visible or\n  minimised one turn after activation, by when a launch window's reader has\n  attached (E4). Checked by hand.\n"},{"oldText":"- **R5: Sheets stay up.** The Settings sheet, a task opened from the Backlog,\n  the estimate prompt, or a Mac sheet stays over the window, and the tab\n  changes behind it. Accepted: closing them could lose input.\n","newText":"- **R5: Sheets with input stay up.** A task opened from the Backlog, the\n  estimate prompt, or a Mac sheet stays over the window, and the tab changes\n  behind it. Accepted: closing them could lose input. The Settings sheet,\n  which holds none, closes itself (E4).\n"},{"oldText":"4. **Permission (D6)?** Recommended: asked when you turn it on; when denied,\n   the toggle is disabled with a footer and Open System Settings, and your\n   choice comes back when notifications do.\n","newText":"4. **Permission (D6)?** Recommended: asked when you turn it on, with the\n   toggle On and disabled while the prompt is up; when denied, the toggle\n   keeps your choice (you can still turn it off) with a \"Blocked\" line and\n   Open System Settings, and an On reminder comes back when notifications\n   do.\n"},{"oldText":"CloudKit (D8), and the text \"Evening Session\" / \"Review today and plan\ntomorrow.\" (D9).\n","newText":"CloudKit (D8), and the text \"Evening Session\" / \"Time to look back on the\nday and plan ahead.\" (D9).\n\nThe bullets that follow are the review's log of accepted requirements,\noldest first. Later bullets replace earlier ones, and where any bullet\nconflicts with the plan above, the plan above is what to build.\n"}]} -->

<!-- autoplan-accepted:design -->
- The CEO accepted log above is history: where a bullet conflicts with the Implementation plan, the plan wins; a note says so above the bullets.
- D4 (replaces the CEO-voices D4 bullet): `RootView.appliedEvening`, set in `activate()` and by a tap, feeds `PlanView`/`PlanStep` and `PlanDay.resolved`; only the reminder reschedules at once. Manual: moving Starts behind the sheet changes nothing in Plan until backgrounding and returning, then P and review change together.
- D5: delivered reminders are removed when Plan is selected in an active window after the evening start (checked on tab change, activation, and a foreground arrival); `willPresent` returns no options while `planIsShown`, else banner and list without sound.
- D6 (replaces the earlier D6 table, the silenced and next-reminder bullets): `EveningReminderStatus` maps access, isOn, isRequesting, turnOnFailed, scheduleFailed and platform to the toggle value and enabled state, hint, status line (error or not) and button, per D6's table: unknown → stored, disabled; not asked → Off; asking → On, disabled, Mac line "Allow notifications in the alert at the top right of the screen."; allowed on → "Scheduled daily."; denied → stored, enabled, when on "Blocked by notification settings. Turn them on to get the reminder." + button; turning on failed → Off, "Couldn't turn on the reminder: notifications aren't allowed for this build."; scheduling failed → On, "Couldn't set the reminder. Daily Planner tries again next time it opens.". Turning on while denied stores On without a prompt. Tests: `EveningReminderStatusTests`, every row for both stored values, failure over success. Previews for every row.
- D7 (replaces the CEO-X3 next-reminder line and its `nextFire` tests): Evening Session first in the sheet and the General tab; rows "Starts" (VoiceOver "Evening session starts") and "Daily reminder" (VoiceOver "Evening reminder", disabled hints) with the status line as secondary text (red for failures); one footer: "From this time, not before, Plan switches to Tomorrow and reviews today. Any time from 12:00 to 23:59; a new time applies the next time you open the app. Focus and notification settings can delay or hide the reminder." No `nextFire`, no per-minute `TimelineView`.
- D9: body "Time to look back on the day and plan ahead."
- E4 additions: on the Mac with no main window appearing active, the front main window takes the tap and is raised; the safety net counts main windows (`HostWindow.windows`) one turn after activation; the iOS `SettingsSheet` dismisses itself on `tapCount` changes; `pendingEveningSession` clears when the app resigns active. Manual: Mac with Settings key and with only Settings open; iOS with the sheet open.
- Manual layout and accessibility checks: iPhone SE width and accessibility5 in denied and failed states; the 460-point Mac window; VoiceOver labels and hints; Mac Tab order.
<!-- /autoplan-accepted:design -->

### DX phase (autoplan, 2026-11-13) [subagent-only]

**Product type.** No public API, CLI or SDK: the developer-facing surface is
the build-and-verify loop for this feature (DEBUG launch arguments,
`simctl push`, the build/test commands, the "Reminder" log, previews, the
spike) and the plan as the implementer's guide. Classified as a CLI-style
developer workflow (the term matcher fired on "flag" and "argument").
Mode: DX POLISH (fixed by /autoplan).

```
TARGET DEVELOPER PERSONA
========================
Who:       the app's one developer, or an AI coding agent implementing the plan
Context:   building and checking the evening reminder on the iOS simulator and the Mac
Tolerance: a few minutes per check; won't wait until 21:30 or hand-edit defaults
Expects:   copy-paste commands, a way to fire a reminder now, logs that say what happened
```

**Empathy narrative.** I check out the branch and run `xcodegen generate`
and the build. I want to see a reminder land on Plan. The plan says to set
Starts a minute ahead, but it's 10:00 and Starts can't go before 12:00; the
DEBUG argument fires a test reminder, but I don't know the launch command,
and on a fresh install it does nothing until I've allowed notifications,
with no word why. On the Mac I'm told the first permission prompt can't be
reproduced once I've answered it, and `CFFIXED_USER_HOME` turns out not to
isolate notification state. When the tap does nothing, I open Console and
the debug lines aren't there. (Predicted from the plan before the fixes
below; the code doesn't exist yet.)

**Competitive benchmark** (WebSearch done in the CEO phase; developer tools
are reference knowledge, not measured):

| Tool | Start → result | Time + evidence | DX choice | Source |
| --- | --- | --- | --- | --- |
| `xcrun simctl push` | payload file → banner on the simulator | ~1 min, observed (`simctl help push`) | JSON file, bundle id | `simctl help push` output |
| A DEBUG "fire now" argument (this plan, E8) | launch → banner after N s → tap | ~2–3 min incl. build, estimated | launch argument, beside `-clockOffsetDays` | plan E8 |
| Waiting for a real time | set the time → wait | 2+ min per try, before noon impossible | none | plan D2 |

TTHW (zero to "a tap opens the evening session"): before the fixes about
8 steps, 5–10 min on iOS, blocked or unbounded on the Mac. Target:
Competitive (2–5 min), auto-decided (P5): build, launch with
`-eveningReminderTest 10` (plus `-clockOffsetMinutes` in the morning), tap.
Magical moment: the copy-paste launch line fires a banner in 10 seconds and
the tap lands on today's review. Vehicle: existing DEBUG-argument pattern
(lowest effort, P5).

**Claude SUBAGENT (DX — independent review)** (`INPUT: dx 9b31d381…`,
matches the snapshot; completed). Scores before fixes: getting started 5,
API ergonomics 7, errors 5 (capped at 6), docs 6, escape hatches 5. CAP6:
the turn-on failure blamed every throw on the build; no retry, precedence or
clearing for that state; errors logged without domain and code; a failed
reschedule left the old request in an unknown state; debug-level log lines
aren't kept and values are redacted; dropped taps leave no trace; a stale
"Plan is up" flag silently swallows the reminder; E8 usage errors are
silent. High: the Mac "Asking" state can stick; the spike has no "granted
but not delivered" branch; Mac permission is one-shot per bundle id;
`CFFIXED_USER_HOME` doesn't isolate notification state; the appended log
contradicts the plan. Medium: copy-paste commands missing, the preview stub
can't show most rows, no time-of-day override, naming drift (`allowed` vs
`granted`, `unknown`, `minute`), state spread over flags, denied-off shows a
button without a reason, Open System Settings has no failure path, the
footer is wrong on the Mac, steps lack done-checks, service transitions
aren't testable hostlessly, no guard for the hostless constraint, E6
incomplete for `willPresent`.

**CODEX SAYS (DX):** unavailable. Codex hit its usage limit ("You've hit
your usage limit … try again at Nov 14th, 2026 1:57 AM"); no review ran, so
this is missing coverage, not a pass. No more Codex calls this run.

```
DX DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Getting started < 5 min?          no      N/A    N/A (outside unavailable)
  2. API/CLI naming guessable?         partly  N/A    N/A
  3. Error messages actionable?        no      N/A    N/A
  4. Docs findable & complete?         partly  N/A    N/A
  5. Upgrade path safe?                yes     N/A    N/A
  6. Dev environment friction-free?    no      N/A    N/A
```

No single-voice critical (no CAP4 finding).

**Journey map (after fixes).**

```
STAGE           | DEVELOPER DOES                              | FRICTION POINTS                         | STATUS
----------------|---------------------------------------------|-----------------------------------------|-------
1. Discover     | reads the plan, Steps 0–7                   | superseded log bullets; no done-checks  | fixed (superseded list, done-checks)
2. Install      | xcodegen generate; xcodebuild build         | iOS build command missing               | fixed (Commands)
3. Hello World  | launch with -eveningReminderTest 10, tap    | no launch command; silent skip; morning | fixed (Commands, skip logs, -clockOffsetMinutes)
4. Real Usage   | Settings: Starts, Daily reminder            | Mac asking can stick; denied-off unclear| fixed (enabled while asking on Mac, lines)
5. Debug        | log stream on category "Reminder"           | debug lines dropped, values redacted    | fixed (.notice, .public, stable prefixes)
6. Upgrade      | revert / rollback                           | system-held request outlives a revert   | ok (R12, -eveningReminderReset)
```

```
FIRST-TIME DEVELOPER REPORT (after fixes)
Persona: the app's developer / an agent
T+0:00  xcodegen generate; builds for the iOS simulator (Commands).
T+1:30  Launches with -eveningReminderTest 10 -clockOffsetMinutes 600 at 10:00.
T+1:40  Log: "reminder.test skipped: notifications notDetermined; turn on Daily reminder first".
T+2:00  Turns on Daily reminder in Settings, allows; relaunches with the same line.
T+2:20  Banner arrives; tap lands on Plan, Tomorrow, review first. Done.
```

**Pass 1, Getting Started: 5 → 8.** Exact commands, the `reminder.apns`
payload, the E8 skip logs and a minutes offset bring the iOS loop to three
steps. Not higher: the Mac still depends on R1's spike.

**Pass 2, API/CLI design: 7 → 8.** Names aligned with the repo
(`granted` as `CalendarAccess`, `checking`, `minuteOfDay`, `skippedAt`),
state as one `phase` enum, `turnOn()` returning a result. DEBUG arguments
follow `-clockOffsetDays`'s style.

**Pass 3, Error messages (agent-ready-v1): 5 → 8.**

```
ERROR PATH MATRIX (agent-ready-v1)
Path                          | Class      | what | fix  | recovery | code | context | trace | redaction | channel | Cap
Turn on, not allowed for build| expected   | pass | pass | pass     | log  | log     | N/A   | pass      | pass    | —
Turn on, other error          | unexpected | pass | pass | pass     | pass | log     | log   | pass      | pass    | —
Schedule failed               | unexpected | pass | pass | pass     | log  | log     | log   | pass      | pass    | —
E8 usage (N≤0, not granted)   | usage      | pass | pass | N/A      | N/A  | N/A     | N/A   | pass      | log     | —
Tap dropped (unexpected)      | unexpected | pass | N/A  | pass     | N/A  | log     | log   | pass      | log     | —
```

All eight CAP6 findings fixed in E2, E8 and D6. Not higher: the Settings
lines carry no doc anchor (a personal app has no doc site; the log line is
the code).

**Pass 4, Documentation: 6 → 8.** Commands section, the superseded list,
done-checks per step, the spike's results section. Not higher: the
accepted-requirements log still sits in the plan (a review mechanism).

**Pass 5, Upgrade path: 7 → 8.** No migration (two new defaults keys),
off by default, R12's rollback step, `-eveningReminderReset`. The evening
start's sync is a todo before CloudKit.

**Pass 6, Dev environment: 5 → 8.** Scratch bundle ids for the spike and
Mac checks (permission is one-shot per bundle id; `CFFIXED_USER_HOME` alone
doesn't isolate it), the real-store exposure stated, a pregate guard for the
hostless constraint, previews built from `EveningReminderStatus`. Not higher:
the service's transitions stay manual-only (taste: no reducer).

**Pass 7, Community: N/A → N/A.** A personal app with one developer; no
community or ecosystem to plan for. No issues.

**Pass 8, DX measurement: 3 → 6.** The TTHW clock is the E8 loop, timed by
hand; the done-checks per step make "reality vs plan" checkable by
`/devex-review` later. No telemetry (not wanted in a personal app).

```
+====================================================================+
|              DX PLAN REVIEW — SCORECARD                             |
+====================================================================+
| Dimension            | Score  | Prior  | Trend  |
|----------------------|--------|--------|--------|
| Getting Started      |  8/10  |  5/10  |  ↑     |
| API/CLI/SDK          |  8/10  |  7/10  |  ↑     |
| Error Messages       |  8/10  |  5/10  |  ↑     |
| Documentation        |  8/10  |  6/10  |  ↑     |
| Upgrade Path         |  8/10  |  7/10  |  ↑     |
| Dev Environment      |  8/10  |  5/10  |  ↑     |
| Community            |  N/A   |  N/A   |  —     |
| DX Measurement       |  6/10  |  3/10  |  ↑     |
+--------------------------------------------------------------------+
| TTHW                 | ~3 min | 5–10 min | ↑    |
| Competitive Rank     | Competitive                                  |
| Magical Moment       | designed via the E8 launch line              |
| Product Type         | developer workflow (DEBUG args, CLI checks)  |
| Mode                 | POLISH                                       |
| Overall DX           |  7/10  |  5/10  |  ↑     |
+====================================================================+
| DX PRINCIPLE COVERAGE                                               |
| Zero Friction      | covered (E8 + commands)                        |
| Learn by Doing     | covered (copy-paste commands, payload)         |
| Fight Uncertainty  | covered (skip and drop logs, status lines)     |
| Opinionated + Escape Hatches | covered (defaults; DEBUG overrides)  |
| Code in Context    | covered (real launch lines)                    |
| Magical Moments    | covered (banner in 10 s)                       |
| Agents Are Users   | covered (stable log prefixes, non-interactive) |
+====================================================================+
```

```
DX IMPLEMENTATION CHECKLIST
============================
[ ] Time to hello world < 5 min (E8 loop: build, launch line, tap)
[ ] Installation is one command (xcodegen generate + xcodebuild build)
[ ] First run produces meaningful output (reminder.test scheduled / skipped reason)
[ ] Magical moment delivered via the -eveningReminderTest launch line
[ ] Every error message meets the agent-ready error contract (Pass 3 matrix)
[ ] DEBUG argument names follow -clockOffsetDays
[ ] Every parameter has a sensible default (18:00, off)
[ ] Docs have copy-paste commands that actually work (Commands section)
[ ] Upgrade path documented (R12 rollback, -eveningReminderReset)
[ ] Pregate guard for the hostless constraint
[ ] Spike results written into the plan before step 2
```

**NOT in scope (DX).** A Support reducer with an injected authorizer to test
the service hostlessly (taste); telemetry for TTHW; a doc site or error-code
anchors.

**What already exists (DX).** The `-clockOffsetDays` and `-seedEvents`
argument pattern, `CalendarEventStore`'s `.notice`/`.public` logging,
`.gstack/pregate.json`'s guard format, `simctl push`.

<!-- autoplan-baseline-edits:dx {"sourceSha256":"e9e1479e162d562b3bd6e87ab72a2f749ff6ba84e6027d9530f282784d8c0e10","replacements":[{"oldText":"- **D4: Changing the time applies at the next activation, all at once.**\n  Only the reminder moves right away:\n","newText":"- **D4: Changing the time applies when you close Settings (or at the next\n  activation), all at once.** Only the reminder moves right away:\n"},{"oldText":"    uses the evening start that was in effect at the last activation:\n    `RootView` keeps `appliedEvening`, set in `activate()`, and passes it to\n    `PlanView` and `PlanStep`. So a review open behind the iOS sheet isn't\n","newText":"    uses the applied evening start: `RootView` keeps `appliedEvening`, set\n    in `activate()` and when Settings closes (the iOS sheet's and the Mac\n    window's `onDisappear` bump the service's `settingsClosedCount`, which\n    `RootView` watches), and passes it to `PlanView` and `PlanStep`. So a review open behind the iOS sheet isn't\n"},{"oldText":"  - At that next activation P follows by the normal rule (plan-today D3:\n    only if the standard day changed).\n","newText":"  - When it's applied, P follows by the normal rule (plan-today D3: only if\n    the standard day changed). Closing the Mac Settings window isn't an\n    activation, which is why Settings closing applies it too.\n"},{"oldText":"  | Asking (the prompt is up) | On, disabled | iOS: none (the alert is in front). Mac: \"Allow notifications in the alert at the top right of the screen.\" | — |\n","newText":"  | Asking (the prompt is up) | iOS: On, disabled (the system alert is modal). Mac: On, enabled; turning it off abandons the ask | iOS: none. Mac: \"Allow notifications in the alert at the top right of the screen. Don't see it? Look in Notification Center.\" | — |\n"},{"oldText":"  | Denied | Your stored choice, enabled; turning it on doesn't ask (the system won't) | When on: \"Blocked by notification settings. Turn them on to get the reminder.\" | Open System Settings |\n  | Turning on failed (`requestAuthorization` threw, R1) | Off | \"Couldn't turn on the reminder: notifications aren't allowed for this build.\" | — |\n  | Scheduling failed (`add(_:)` threw) | On | \"Couldn't set the reminder. Daily Planner tries again next time it opens.\" | — |\n","newText":"  | Denied | Your stored choice, enabled; turning it on doesn't ask (the system won't) | On: \"Blocked by notification settings. Turn them on to get the reminder.\" Off: \"Notifications are off for Daily Planner.\" | Open System Settings |\n  | Turning on failed, not allowed for this build (`UNError.notificationsNotAllowed`, R1) | Off | \"Couldn't turn on the reminder: macOS doesn't allow notifications for this build.\" | — |\n  | Turning on failed, other error | Off | \"Couldn't turn on the reminder (error <domain> <code>). Try again, or check notification settings.\" | Open System Settings |\n  | Scheduling failed (`add(_:)` threw) | On | \"Couldn't set the reminder, so none is scheduled. Turn it off and on to try again; Daily Planner also tries next time it opens.\" | — |\n"},{"oldText":"    button keeps the existing Calendar wording (\"Open System Settings\") on\n    both platforms, so the two sections read alike.\n","newText":"    `id=` comes from `Bundle.main.bundleIdentifier`, not a literal, so\n    scratch bundle ids (H3 of the DX review) land on their own page.\n    `openURL(url) { accepted in }` falls back, when not accepted, to\n    `UIApplication.openSettingsURLString` on iOS and the Notifications pane\n    root on the Mac. The button keeps the existing Calendar wording (\"Open\n    System Settings\") on both platforms, so the two sections read alike.\n"},{"oldText":"  Any time from 12:00 to 23:59; a new time applies the next time you open\n  the app. Focus and notification settings can delay or hide the reminder.\n","newText":"  Any time from 12:00 to 23:59; a new time applies when you close Settings.\n  Focus and notification settings can delay or hide the reminder.\n"},{"oldText":"  - New `Support/EveningTime.swift`: `minute` (after midnight), `default`\n","newText":"  - New `Support/EveningTime.swift`: `minuteOfDay` (minutes after midnight,\n    as the repo's `startMinute` counts), `default`\n"},{"oldText":"    `hour` and `minuteOfHour` for the trigger, and\n","newText":"    `hour` and `minute` for the trigger, and\n"},{"oldText":"  - `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)`: the evening start\n","newText":"  - `PlanStep(…, evening:, skippedAt:, sessionOpenedAt:)` (`skippedReviewOn:`\n    is renamed `skippedAt:`, in `PlanView.init` too, since it now holds an\n    instant): the evening start\n"},{"oldText":"  - New `Support/NotificationAccess.swift`: `unknown` (not read yet),\n    `notDetermined`, `allowed`, `denied`. The service maps\n","newText":"  - New `Support/NotificationAccess.swift`: `checking` (not read yet),\n    `notDetermined`, `granted` (as `CalendarAccess.granted`), `denied`. The\n    service maps\n"},{"oldText":"    of `access`, `isOn`, `isRequesting`, `turnOnFailed`, `scheduleFailed`\n    and the platform: the toggle's value and whether it's enabled, its\n    VoiceOver hint, the status line and whether it's an error, and whether\n    the Open System Settings button shows.\n","newText":"    of `access`, `isOn`, `phase` and the platform: the toggle's value and\n    whether it's enabled, its VoiceOver hint, the status line and whether\n    it's an error, and whether the Open System Settings button shows. When\n    several apply, the first wins: asking, then turning on failed, then\n    denied, then scheduling failed, then granted.\n"},{"oldText":"    when the reminder is on and access is `allowed`. Also the key\n","newText":"    when the reminder is on and access is `granted`. Also the key\n"},{"oldText":"  - `access: NotificationAccess`, `.unknown` until the first read, which\n","newText":"  - `access: NotificationAccess`, `.checking` until the first read, which\n"},{"oldText":"    `allowed` back to `notDetermined`, since a status read can lag right\n","newText":"    `granted` back to `notDetermined`, since a status read can lag right\n"},{"oldText":"    evening start, and sets `planIsShown`, which `willPresent` reads to\n    suppress a reminder while Plan is on screen (D5).\n  - `isRequesting` and `turnOnFailed` are observable, for D6's Asking and\n    Turning-on-failed rows; `turnOnFailed` clears on the next successful\n    `turnOn()`.\n","newText":"    evening start.\n  - `planWindows: Set<ObjectIdentifier>`: the windows where Plan is selected\n    and the window is active. `RootView` inserts its window on selecting Plan\n    while active and removes it on another tab, on `onDisappear` and when\n    the app resigns active. `willPresent` suppresses only while the set isn't\n    empty, so one window can't leave a stale \"Plan is up\" behind.\n  - `phase`: one observable enum instead of separate flags: `idle`,\n    `requesting`, `turnOnFailed(TurnOnFailure)` (`.notAllowedForBuild` for\n    `UNError.notificationsNotAllowed`, else `.other(domain:code:)`), and\n    `scheduleFailed(domain:code:)`. `refresh()` returns `turnOnFailed` and\n    `requesting` to `idle` once it reads a determined status (granted or\n    denied), so a stale red line or a stuck \"Asking\" clears itself.\n"},{"oldText":"  - `turnOn() async -> Bool`: prompts when not asked yet and sets `access`\n    from the result, trusting `granted` as `CalendarEventStore` does. It\n    returns true for `allowed`. An `isRequesting` guard, as\n    `CalendarEventStore` has, makes a second toggle while the prompt is up\n    wait for the first instead of asking twice. If `requestAuthorization` or `add(_:)` throws (R1's \"not\n    allowed for this application\"), it logs the error (a `Logger` category\n    \"Reminder\", as `CalendarEventStore` has \"Calendar\"), re-reads `access`\n    and returns false, so the toggle stays off and D6's row for the state it\n    reads shows. The spike records which row that is on the Mac.\n","newText":"  - `turnOn() async -> TurnOnResult` (`.granted`, `.denied`, `.failed`):\n    prompts when not asked yet and sets `access` from the result, trusting\n    `granted` as `CalendarEventStore` does. While the prompt is up, `phase`\n    is `requesting`; a second toggle waits for the first instead of asking\n    twice (as `CalendarEventStore.isRequesting` does). If\n    `requestAuthorization` throws, it logs the error's domain, code, the\n    bundle id and the OS version (not just `localizedDescription`), re-reads\n    `access`, and sets `phase` to `turnOnFailed`. The spike records what the\n    Mac returns.\n"},{"oldText":"    does nothing while `access` is `.unknown`, so a Settings change in the\n","newText":"    does nothing while `access` is `.checking`, so a Settings change in the\n"},{"oldText":"    nothing. If `add(_:)` throws, it logs the error and sets\n    `scheduleFailed`, which Settings shows as the status line (\"Couldn't set\n    the reminder. Daily Planner tries again next time it opens.\"); the next\n    successful `reconcile()` clears it. No failure is silent.\n","newText":"    nothing. If `add(_:)` throws, it removes the pending daily request too,\n    so the state is known (\"none scheduled\"), logs domain and code, and sets\n    `phase` to `scheduleFailed`, which Settings shows as the status line\n    (\"Couldn't set the reminder, so none is scheduled. Turn it off and on to\n    try again; Daily Planner also tries next time it opens.\"). The next\n    successful `reconcile()` returns `phase` to `idle`. No failure is silent.\n"},{"oldText":"    \"Reminder\") records each `reconcile()` outcome (added at hh:mm, removed,\n    skipped while unknown), each tap received, who took the pending tap, and\n    every error, at debug level except errors. A bug report weeks later can\n    be traced from Console.\n  - `willPresent` returns no options while `planIsShown` (and removes the\n    reminder), else banner and list without sound (D5).\n","newText":"    \"Reminder\"), at `.notice` with `privacy: .public` (times and identifiers,\n    nothing secret), as `CalendarEventStore` logs, so the lines are kept and\n    readable later. Stable prefixes for `log show --predicate`:\n    `reminder.reconcile added 21:30` / `removed` / `skipped checking`,\n    `reminder.tap received`, `reminder.tap taken by window …`,\n    `reminder.suppressed plan up`, and at `.error`: `reminder.request failed\n    domain=… code=…`, `reminder.add failed domain=… code=…`,\n    `reminder.tap dropped reason=resign-active|no-window windows=N`. A\n    corrupt stored start logs `reminder.start corrupt, using 18:00` once.\n    The unified log rotates, so a bug report days later can be traced.\n  - `willPresent` returns no options while `planWindows` isn't empty (and\n    removes the reminder), else banner and list without sound (D5).\n"},{"oldText":"    `RootView` that can act on it, and cleared when the app resigns active,\n    so a tap nobody took never pulls you to Plan hours later.\n  - A stub without a notification center, `EveningReminder(fixedAccess:)`, for\n    previews, like `CalendarEventStore(fixedEvents:)`.\n","newText":"    `RootView` that can act on it, and cleared (and logged as dropped) when\n    the app resigns active, so a tap nobody took never pulls you to Plan\n    hours later.\n  - A stub without a notification center, `EveningReminder(fixedAccess:\n    phase:)`, for previews, like `CalendarEventStore(fixedEvents:)`. The\n    Settings section itself renders from an `EveningReminderStatus` value,\n    so each D6 preview builds the status directly.\n"},{"oldText":"  `turnOn()` and stores `true` only if that returns `true`; when allowed or\n","newText":"  `turnOn()` and stores `true` only if that returns `.granted`; when granted or\n"},{"oldText":"  methods are too. They read only the category identifier, a `String`, and\n  hop to the main actor with it. Nothing reads `targetScene`, so no\n  main-actor value crosses (R4).\n","newText":"  methods are too, in their async forms. They read only the category\n  identifier, a `String`, and hop to the main actor with it: `didReceive`\n  with `await MainActor.run { service.receivedTap() }`, and `willPresent`\n  with `await MainActor.run { service.presentationOptions() }`, which reads\n  `planWindows` and returns `UNNotificationPresentationOptions` (Sendable).\n  Nothing reads `targetScene`, so no main-actor value crosses (R4).\n"},{"oldText":"  `-seedEvents` in `DailyPlannerApp`, schedules only when N > 0 (a\n","newText":"  `-seedEvents` in `DailyPlannerApp`. It schedules only when N > 0 (a\n"},{"oldText":"  `offsetDays != 0` guards the clock argument), and needs notifications\n  allowed.\n","newText":"  `offsetDays != 0` guards the clock argument) and only after the first\n  read shows access `granted`; otherwise it logs why and does nothing:\n  `reminder.test skipped: N=<n> must be > 0` or `reminder.test skipped:\n  notifications <access>; turn on Daily reminder first`. On success it logs\n  `reminder.test scheduled in N s`.\n  - `-eveningReminderReset` (DEBUG) removes pending and delivered requests\n    for both identifiers at launch, since reinstalling doesn't reset a Mac.\n  - `-clockOffsetMinutes M` (DEBUG) shifts `DayClock` by minutes, beside the\n    existing days offset, so the evening path (D1, D3, D5, E5) can be\n    checked in the morning: the system fires E8 on real time, and the app\n    reads the shifted time when the tap lands.\n  - Zero-code overrides work through the argument domain, e.g.\n    `-eveningStartMinute 1290 -eveningReminderOn YES`; while they're set,\n    edits in Settings seem not to stick.\n"},{"oldText":"RootView ── activate() ─► appliedEvening = stored start\n                         PlanDay.resolved(…, appliedEvening)\n","newText":"RootView ── activate() or Settings closed (settingsClosedCount)\n             ─► appliedEvening = stored start\n                PlanDay.resolved(…, appliedEvening)\n"},{"oldText":"                       ─► reminder.removeDelivered(), planIsShown = true\n","newText":"                       ─► reminder.removeDelivered(), planWindows.insert(window)\n"},{"oldText":"| `DailyPlannerApp.swift` | Creates the service, sets the delegate in `init`, refreshes it on activation, puts it in both scenes' environments; the E8 argument |\n| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; `SettingsSheet` dismisses itself on a tap; previews for every D6 row: unknown, not asked, asking (iOS and Mac), allowed on and off, denied on, turning on failed, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |\n| `Views/RootView.swift` | `appliedEvening` set in `activate()`; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`, the front main window when none is key on the Mac; `openEveningSession()`, `sessionOpenedAt`; `removeDelivered()` and `planIsShown` when Plan is selected after the start (D3, D4, D5, E4, E5) |\n","newText":"| `DailyPlannerApp.swift` | Creates the service, sets the delegate in `init`, refreshes it on activation, puts it in both scenes' environments; the DEBUG arguments (E8: `-eveningReminderTest`, `-eveningReminderReset`, `-clockOffsetMinutes`) |\n| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` |\n| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; `SettingsSheet` dismisses itself on a tap; previews for every D6 row: checking, not asked, asking (iOS and Mac), granted on and off, denied on and off, both turning-on failures, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |\n| `Views/RootView.swift` | `appliedEvening` set in `activate()`; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`, the front main window when none is key on the Mac; `openEveningSession()`, `sessionOpenedAt`; `removeDelivered()` and `planWindows` when Plan is selected after the start; `appliedEvening` also when Settings closes (D3, D4, D5, E4, E5) |\n"},{"oldText":"1. **Spike, not committed.** On the Mac, a scratch build signed the way the\n   app is now requests permission and fires a reminder a minute ahead;\n   record what `requestAuthorization` returns or throws (E2). On the iOS\n   simulator, `xcrun simctl push` with the category reaches `didReceive`\n   from a cold launch. On both, log which thread the delegate is called on\n   (E6). On a Mac cold launch from a click, log the order of\n   `didFinishLaunching`, `didBecomeActive` and `didReceive`, and when the\n   launch window becomes visible (E4). If the Mac refuses (R1), stop and\n   ask: ship the Mac showing why in Settings, try a free personal team, or\n   wait for the developer account.\n","newText":"0. **Gate:** start only after you've answered Q1–Q4 (and UC1, UC2). If Q1\n   is \"backstop\", D1 and D5 change and this plan is revised first.\n1. **Spike, not committed, under a throwaway bundle id** (`xcodebuild …\n   PRODUCT_BUNDLE_IDENTIFIER=de.lucaveh.DailyPlanner.spike`), because a\n   Mac's notification permission can't be reset from the command line and\n   the first prompt can only be seen once per bundle id. On the Mac, the\n   scratch build, signed the way the app is now (`codesign -dv` shows\n   which), requests permission and fires a reminder a minute ahead. Record:\n   what `requestAuthorization` returns or throws (domain, code); what\n   closing the prompt banner without answering does to the pending call;\n   the order of `didFinishLaunching`, `didBecomeActive` and `didReceive` on\n   a cold launch from a click, and when the launch window becomes visible.\n   On the iOS simulator, `xcrun simctl push` with the category reaches\n   `didReceive` from a cold launch. On both, log which thread the delegate\n   is called on (E6). Three outcomes, each with its action:\n   - **Throws:** stop and ask (R1): ship the Mac showing D6's\n     not-allowed line, try a free personal team, or wait for the developer\n     account.\n   - **Granted and delivered:** go on.\n   - **Granted but nothing delivered:** stop and ask too; shipping would\n     make \"Scheduled daily.\" a false success on the Mac.\n\n   Write the results into a \"Spike results\" section of this plan before\n   step 2.\n"},{"oldText":"   `EveningReminderRequest`.\n   `RootView` and `PlanView` pass the stored evening start, which reads\n   18:00 until Settings writes it, and the skip's instant. Commit.\n","newText":"   `EveningReminderRequest`. `RootView` and `PlanView` pass the stored\n   evening start, which reads 18:00 until Settings writes it, and the\n   skip's instant. Add a pregate guard to `.gstack/pregate.json` that fails\n   when `DailyPlanner/Support` or `DailyPlanner/Models` imports\n   `UserNotifications` (`! grep -rlE 'import UserNotifications|UNUserNotificationCenter' DailyPlanner/Support DailyPlanner/Models`),\n   so a slip shows as a clear message, not a crash in the test bundle.\n   Done when the macOS tests pass. Commit.\n"},{"oldText":"   delegate in `init`, activation, environments, the E8 argument. Commit.\n","newText":"   delegate in `init`, activation, environments, the DEBUG arguments (E8).\n   Done when launching with `-eveningReminderTest 10` logs `reminder.test\n   scheduled in 10 s` (or the skip reason) and the banner arrives. Commit.\n"},{"oldText":"   sheet's self-dismissal, every D6 preview, Open System Settings. Commit.\n","newText":"   sheet's self-dismissal, applying the start when Settings closes, every\n   D6 preview, Open System Settings with its fallback. Done when every\n   preview renders and the macOS and iOS builds pass. Commit.\n"},{"oldText":"   removing delivered reminders when Plan is shown. Commit.\n","newText":"   `planWindows`, removing delivered reminders when Plan is shown. Done when\n   an E8 tap lands on Plan from the background and from a cold launch.\n   Commit.\n"},{"oldText":"   yet), and a status note at the top of this plan.\n","newText":"   yet; write them with `/domain-modeling` so they follow\n   `docs/agents/domain.md`), and a status note at the top of this plan.\n"},{"oldText":"- **Not hostless-testable, checked by hand:** the `isRequesting` guard, the\n  service setting the failure flags, and the log lines (manual checks).\n","newText":"- **Not hostless-testable, checked by hand:** the request guard, the\n  service moving `phase`, and the log lines (manual checks). A Support\n  reducer with an injected authorizer would make them testable; not done\n  here (taste: the status mapping already is).\n"},{"oldText":"  values: unknown (stored value, disabled, hint \"Checking notification\n  settings\"); not asked (Off, enabled); asking (On, disabled, the Mac line\n  on the Mac and none on iOS); allowed on (\"Scheduled daily.\") and off (no\n  line); denied on (On, enabled, the Blocked line, button) and off (Off, no\n  line, button); turning on failed (Off, its error line); scheduling failed\n  (On, its error line); a failure line wins over \"Scheduled daily.\".\n","newText":"  values: checking (stored value, disabled, hint \"Checking notification\n  settings\"); not asked (Off, enabled); asking (On; disabled with no line\n  on iOS, enabled with the Mac line on the Mac); granted on (\"Scheduled\n  daily.\") and off (no line); denied on (On, enabled, the Blocked line,\n  button) and off (Off, \"Notifications are off for Daily Planner.\",\n  button); turning on failed, not allowed for this build and other\n  error (Off, each line; the other-error row has the button); scheduling\n  failed (On, its line). Precedence: asking beats everything; turning on\n  failed beats denied; denied beats scheduling failed; scheduling failed\n  beats \"Scheduled daily.\".\n"},{"oldText":"## Manual verification\n\n","newText":"## Manual verification\n\n**Commands** (copy-paste):\n\n```bash\nxcodegen generate\nxcodebuild build -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 17 Pro'\nxcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -eveningReminderTest 10\nxcrun simctl launch --terminate-running-process booted de.lucaveh.DailyPlanner -eveningReminderTest 10 -clockOffsetMinutes 600\nxcrun simctl push booted de.lucaveh.DailyPlanner reminder.apns\nxcrun simctl spawn booted log stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Reminder\"'\nlog stream --predicate 'subsystem == \"de.lucaveh.DailyPlanner\" AND category == \"Reminder\"'\n```\n\n`reminder.apns`:\n\n```json\n{\"aps\":{\"alert\":{\"title\":\"Evening Session\",\"body\":\"Time to look back on the day and plan ahead.\"},\"sound\":\"default\",\"category\":\"evening-reminder\"}}\n```\n\nOn the Mac, build with a scratch bundle id so permission and defaults don't\ntouch the real app (`xcodebuild build -scheme DailyPlanner -destination\n'platform=macOS' PRODUCT_BUNDLE_IDENTIFIER=de.lucaveh.DailyPlanner.check`)\nand launch the built app with `open -n <path to the .app> --args\n-eveningReminderTest 30`.\n\n"},{"oldText":"install it again. To get a reminder soon, use `-eveningReminderTest N` (E8)\n","newText":"install it again. To get a reminder soon, use `-eveningReminderTest N` (E8),\nwith `-clockOffsetMinutes` in the morning so the tap runs the evening path,\n"},{"oldText":"  behind it; backgrounding and returning applies it, P and review together\n  (D4).\n","newText":"  behind it; closing the sheet applies it, P and review together (D4). On\n  the Mac, closing the Settings window does the same.\n"},{"oldText":"**Mac** (launch with `CFFIXED_USER_HOME=<scratch>` so the real store and\ndefaults stay untouched):\n","newText":"**Mac** (scratch bundle id, see Commands: notification permission, pending\nrequests and defaults are per bundle id, so `CFFIXED_USER_HOME` alone\ndoesn't isolate them. The store's folder is a fixed path, so the cold-launch\ncheck below opens the real store: it only reads unless you finish a review;\nback it up first or run that check last):\n"},{"oldText":"  the Mac's prompt at the top right, with the toggle On and disabled and\n  \"Allow notifications in the alert at the top right of the screen.\" (or\n  \"Couldn't turn on the reminder…\" if R1 bites). Allow shows \"Scheduled\n  daily.\".\n","newText":"  the Mac's prompt at the top right, with the toggle On and still enabled\n  and \"Allow notifications in the alert at the top right of the screen.\n  Don't see it? Look in Notification Center.\" (or \"Couldn't turn on the\n  reminder…\" if R1 bites). Allow shows \"Scheduled daily.\".\n"},{"oldText":"  Plan.\n","newText":"  Plan.\n- With the prompt banner closed unanswered, the toggle can be turned off,\n  and the next activation clears the asking line (E2).\n- Console shows `reminder.tap dropped …` when a tap finds no window to\n  open, and `reminder.suppressed plan up` with Plan in front.\n"},{"oldText":"   toggle On and disabled while the prompt is up; when denied, the toggle\n","newText":"   toggle On while the prompt is up (disabled on iOS, where the alert is\n   modal; enabled on the Mac, where it's a banner); when denied, the toggle\n"},{"oldText":"conflicts with the plan above, the plan above is what to build.\n","newText":"conflicts with the plan above, the plan above is what to build.\n**Superseded, do not build:** a `NewTaskRoute` change or `EveningSessionRoute`;\niOS `targetScene` routing; `.openEveningSession` posts; `isSameSession` or an\ninstant on the pending tap; a `TimelineView` in `PlanView`; D11's skip\nrules; a `silenced` state; `nextFire` and the \"Next reminder\" line;\n`NotificationAccessTests` (the tests are `EveningReminderStatusTests`).\n"}]} -->

<!-- autoplan-accepted:dx -->
- Naming: `NotificationAccess` cases `checking`, `notDetermined`, `granted`, `denied`; `EveningTime.minuteOfDay`, `hour`, `minute`; `PlanStep`/`PlanView` `skippedReviewOn:` renamed `skippedAt:`.
- `EveningReminder.phase` enum (`idle`, `requesting`, `turnOnFailed(.notAllowedForBuild | .other(domain:code:))`, `scheduleFailed(domain:code:)`); `turnOn()` returns `.granted/.denied/.failed`; `refresh()` returns `requesting`/`turnOnFailed` to `idle` on a determined status. `EveningReminderStatus` takes `access`, `isOn`, `phase`, platform; precedence asking > turning-on failed > denied > scheduling failed > granted; Mac asking keeps the toggle enabled. Tests in `EveningReminderStatusTests` for every row, the two turn-on failure lines, denied off ("Notifications are off for Daily Planner.") and the precedence pairs.
- A failed `add` also removes the pending daily request; the line reads "Couldn't set the reminder, so none is scheduled. Turn it off and on to try again; Daily Planner also tries next time it opens."
- Logging at `.notice` with `privacy: .public` and stable prefixes (`reminder.reconcile …`, `reminder.tap received/taken/dropped`, `reminder.suppressed plan up`, `reminder.request failed domain= code=`, `reminder.add failed …`, `reminder.test scheduled/skipped …`, `reminder.start corrupt, using 18:00`); errors at `.error` with domain, code, bundle id, OS version.
- `planWindows: Set<ObjectIdentifier>` replaces `planIsShown`, maintained on tab change, `onDisappear` and resign-active; `willPresent` (async, `await MainActor.run`) suppresses only while non-empty.
- D4: the evening start also applies when Settings closes (`settingsClosedCount` from the sheet's and the Mac window's `onDisappear`); footer "a new time applies when you close Settings". Manual: closing the sheet or the Mac window applies it.
- E8: schedules only when N > 0 and access is granted, else logs the skip reason; DEBUG `-eveningReminderReset` and `-clockOffsetMinutes M`. Open System Settings uses `Bundle.main.bundleIdentifier` and falls back when `openURL` isn't accepted.
- Steps: step 0 gates on Q1–Q4, UC1, UC2; the spike runs under a throwaway bundle id with three outcomes (throws / granted and delivered / granted but not delivered) and writes a "Spike results" section; per-step done-checks; a pregate guard against `UserNotifications` in Support/Models.
- Manual verification gains a Commands section (iOS build, `simctl launch` with E8 and the minutes offset, `simctl push` with the inline `reminder.apns`, log streams, Mac scratch-bundle build and `open -n`), Mac checks under a scratch bundle id with the real-store exposure stated, and checks for the abandoned Mac prompt, dropped taps and suppression logs.
- A "Superseded, do not build" list sits above the accepted-requirements log.
<!-- /autoplan-accepted:dx -->

### Eng phase (autoplan, 2026-11-14) [subagent-only]

Scope gate: autoplan named target (reviewing `docs/plans/evening-reminder.md`).
Report file: this plan. Methodology read in full (2109 lines, ranges
1–600, 601–1200, 1201–1800, 1801–2109). Design doc: none; CEO plan:
`~/.gstack/projects/LucaAlv-daily-planner/ceo-plans/2026-11-13-evening-reminder.md`.
Prior learnings: none applied. Retrospective: `git log` on the named files
shows #37 (`a3af993`) and #38 (`9d97e15`), no reverts.

#### Step 0: Scope Challenge

**What already solves each sub-problem.**

| Sub-problem | Existing code | Plan's use |
| --- | --- | --- |
| Standard day and its resolution | `PlanDay.standard/resolved/clamped` (`PlanDay.swift:17-42`) | Parameterised by `evening:` (D1) |
| Today's review eligibility | `PlanStep.init` (`PlanStep.swift:27-40`) | `evening:`, `skippedAt:`, `sessionOpenedAt:` |
| Window picked without routing | `morningGateDay` (`RootView.swift:27, 93-106`) | iOS tap rule (E4) |
| Mac key/front main window | `NSApp.keyWindow` + private `NewTaskCommands.mainWindows` (`NewTaskCommands.swift:38-42, 77-79`) | Now shared: Mac tap rule and safety net (E4) |
| Opening a main window | private `NewTaskCommands.openMainWindow()` (`:86-91`) | Shared as `openMainWindowIfNone()` (E4) |
| Foundation-only access state | `CalendarAccess` (`CalendarAccess.swift:8`) + mapping in Services (`CalendarEventStore.swift:10-22`) | `NotificationAccess` (E1) |
| Grant trusted over a lagging status read | `CalendarEventStore.requestAccessIfNeeded/refresh` (`:165-200`) | `turnOn()`/`refresh()` (E2) |
| App-lifetime service with a Mac activation observer | `CalendarEventStore` (`:75-100`) | `EveningReminder` (E2) |
| Per-device setting with keys in Support | `TimelineHours` (`TimelineHours.swift:12-16`) | `EveningTime` key (E1) |
| Posting to every window's `RootView` | `.newTask` (`NewTaskCommands.swift:6-9`, `RootView.swift:63-65`) | `.settingsClosed` (D4) |
| DEBUG launch arguments | `-clockOffsetDays`, `-seedEvents` (`DailyPlannerApp.swift:34-44`) | E8 |

**Minimum change.** The evening start alone (EveningTime, PlanDay,
PlanStep, the picker, `appliedEvening`) meets "its hour can replace
`PlanDay.eveningHour`"; the reminder meets the rest of the todo. Nothing in
the plan is deferrable without dropping part of the todo, beyond what CEO
already deferred. The PR split (UC2) stays at the gate.

**Complexity check** [estimated from the Files table]: 7 new source files
(6 Support, 1 Service), 8 changed (`PlanDay`, `PlanStep`, the App,
`SettingsView`, `RootView`, `PlanView`, `NewTaskCommands`,
`.gstack/pregate.json`), 5 new and 2 changed test files, 4 docs. New
classes: `EveningReminder` and its forwarder. The gate trips (8+ files,
2+ classes).

- **B. Feature cuts:** none asked (autoplan override: never reduce scope,
  P2). The split is UC2.
- **B. Structure** (`plan-eng-review-structure`, auto-decided, P5): the
  original arrangement. A smaller one (folding `EveningReminderStatus`,
  `EveningReminderRequest` and `EveningReminderMachine` into one Support
  file) saves two files but mixes the view mapping with the transitions,
  and each is tested on its own. Scope record: feature answers: none
  (autoplan, never reduce); structure: A, original arrangement
  (auto-decided P5); accepted scope: the plan as amended; pending
  remedies: none.

**Search check.** Aside not installed (NEEDS_ASIDE); host WebSearch used.
- `UNUserNotificationCenterDelegate` under Swift 6 **[Layer 2,
  scrutinized]**: forum reports conflict, with the async `didReceive`
  running on the global executor ("Call must be on main thread") and the
  completion-handler forms hitting a dispatch-queue assertion
  ([forums 735651](https://developer.apple.com/forums/thread/735651),
  [forums 796278](https://developer.apple.com/forums/thread/796278),
  [forums 762217](https://developer.apple.com/forums/thread/762217)). E6
  picks the completion-handler forms with a `@MainActor` task and makes
  the spike decide, with the async forms as the recorded fallback.
- Mac `Settings` scene closing **[Layer 1]**: the window is hidden, not
  torn down, so `onDisappear` may not fire
  ([forums 757411](https://developer.apple.com/forums/thread/757411),
  [forums 705142](https://developer.apple.com/forums/thread/705142)). D4
  uses `NSWindow.willCloseNotification` for that window.

**TODOS cross-reference.** Nothing in `docs/TODOS.md` blocks this plan.
Every deferral from CEO, Design and DX is already a todo (seven added
under Settings and Sync). Eng adds none.

**Distribution.** No new artifact; the app's build and signing are
unchanged except R1 (Mac notifications without a team), which the spike
checks.

**Reality rows.**

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | `eveningHour` is the constant 18 | `PlanDay.swift:14` | true |
| P2 | Three readers go through `PlanDay.standard` | `RootView.swift:83-86`, `PlanStep.swift:34`, gate `RootView.swift:87` | true |
| P3 | Tests compile only Models and Support, no host | `project.yml:53-59` | true |
| P4 | `CalendarAccess` is Foundation-only, mapped in Services | `CalendarAccess.swift:6-8`, `CalendarEventStore.swift:10-22` | true |
| P5 | Setting keys live in Support | `TimelineHours.swift:12-13` | true |
| P6 | The Mac Settings scene gets its own environment, 460 points wide | `DailyPlannerApp.swift:68-72` | true |
| P7 | `activate()` runs on scene phase and Mac `didBecomeActive` | `RootView.swift:50-59` | true (twice on a Mac launch) |
| P8 | The gate's shared key lets one window take it | `RootView.swift:27, 93-106` | true (plan cited 96-106; corrected) |
| P9 | ⌘N's key-window check uses `appearsActive` | `NewTaskCommands.swift:38-42, 63` | **false**: `NSApp.keyWindow` / `isKeyWindow`; corrected |
| P10 | `HostWindow.windows` lists visible main windows | `HostWindow.swift:29-31`, `NewTaskCommands.swift:75-79` | **false**: closed windows linger; the filter is `mainWindows`; corrected |
| P11 | `openMainWindow()` opens a window like the system | `NewTaskCommands.swift:81-91` | true (private; now shared) |
| P12 | No development team | `project.yml:42` (`CODE_SIGN_STYLE: Automatic`, no `DEVELOPMENT_TEAM`) | true |
| P13 | Swift 6, MainActor default, approachable concurrency | `project.yml:7, 12-13` | true |
| P14 | A default `@State` plus DEBUG overwrite builds two instances | `DailyPlannerApp.swift:8, 42` | true |
| P15 | A clock is built only for a day offset | `DailyPlannerApp.swift:37-40` | true; E8 combines both offsets |
| P16 | A status read can lag after Allow; never downgrade | `CalendarEventStore.swift:165-200` | true |
| P17 | `PlanView` clears carry choices when the clamped day changes | `PlanView.swift:140` | true |
| P18 | "Skip to Plan" stores `clock.today` | `PlanView.swift:129` | true |
| P19 | The Settings sheet opens at the medium detent | `SettingsView.swift:205` | true |
| P20 | `DayReview` uses `Calendar.current` | `DayReview.swift:13, 27` | true |
| P21 | `simctl push` reaches a cold-launched app's delegate | `xcrun simctl help push` (remote app pushes only) | unverified (needs notifications allowed; spike) |
| P22 | Mac notifications work without a team | none | unverified (R1, spike) |
| P23 | `onDisappear` fires when the Mac Settings window closes | forums 757411 | **false** per reports; D4 uses `willClose` |

unverified=2

REALITY: premise-table finding 23 premises, 3 false (corrected in the plan), unverified=2 `DailyPlanner/Views/NewTaskCommands.swift:38`
REALITY: already-done pass `git fetch origin main`; `git log origin/main --since=2026-11-13` on the named files shows only #37 and #38 (the base); `--grep` for eveningHour/EveningReminder/UserNotifications: no hits `DailyPlanner/Support/PlanDay.swift:14`
REALITY: surface-check finding `simctl launch --terminate-running-process` and `simctl push <device> <bundle> <json>` match `--help`; push needs notifications allowed (added to the manual check); `PRODUCT_BUNDLE_IDENTIFIER=` and `open -n --args` are standard `project.yml:62`
REALITY: binding-decisions pass `gstack-decision-search --scope branch --recent 50` returned nothing; the plan's binding decisions are D1–D10 and the CEO/Design/DX accepted blocks; eng reopens only DX #51 (no reducer), with new risk evidence `DailyPlanner/Services/CalendarEventStore.swift:165`
REALITY: numbers pass 18:00 = 1080, 21:30 = 1290 [measured: arithmetic]; 12:00–23:59 = 720…1439; 460 points [measured: `DailyPlanner/DailyPlannerApp.swift:70`]; file counts [estimated: Files table]; DX TTHW 8 → 5 min [estimated] `DailyPlanner/DailyPlannerApp.swift:70`
REALITY: deferred-asks pass no linked issue (`gh issue list --search 'evening reminder'` empty); the todo's two asks (daily notification opening the session; its hour replacing `eveningHour`) are both in scope `docs/TODOS.md:1`
REALITY: pr-count pass no `.gstack/ship-policy.json`, default one PR; the plan ships one PR, and the split into two (UC2) is put to the user at the gate with its cost: one more review and merge, and R9's rebase surface stays smaller `docs/plans/evening-reminder.md:1`

**C. Scope Challenge findings.**

1. [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/NewTaskCommands.swift:38-42` — E4 cited `appearsActive` as ⌘N's precedent; ⌘N uses `NSApp.keyWindow`. Factual correction, applied.
2. [CRITICAL] (confidence: 8/10) `DailyPlanner/Views/NewTaskCommands.swift:75-79` — "A closed window can linger in `orderedWindows`, so it's skipped": the safety net checked `HostWindow.windows`, which keeps closed windows, so it could never open one. Accepted: share `mainWindows`.
3. [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Views/RootView.swift:50-59` — two `activate()` calls per Mac launch; anything taken there must be one-shot. Noted in the constraints.
4. [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/DailyPlannerApp.swift:37-40` — `if offsetDays != 0 { _clock = … }`: E8's minutes offset must share that clock. Accepted.
5. [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/Models/PlanStep.swift:34`, `DailyPlanner/Views/PlanView.swift:248-254` — `let isEvening = PlanDay.standard(now: now, calendar: calendar) > today` and the preview helper's `PlanDay.standard(now:)` need the evening start. Accepted (Files table).

Result: scope accepted as-is.

#### Step 0.5: Dual voices

**Codex (eng — architecture challenge): unavailable.** "You've hit your
usage limit … try again at 1:57 AM" (`MODEL_QUOTA_EXHAUSTED`); no Codex
call was made. Outside coverage is missing for this phase.

**Claude subagent (eng — independent review): completed**, INPUT `eng
4514c8b2…26dd9` matches the snapshot. 1 high, 7 medium, 11 low findings,
summarised with dispositions in the sections below.

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude  Codex  Consensus
  1. Architecture sound?               yes*    N/A    N/A
  2. Test coverage sufficient?         no      N/A    N/A
  3. Perf risks + budget/bench named?  yes     N/A    N/A
  4. Security threats covered?         yes     N/A    N/A
  5. Error paths handled?              no      N/A    N/A
  6. Deployment risk manageable?       yes**   N/A    N/A
CONFIRMED = native + outside agree; primary cannot replace outside. DISAGREE → taste.
Missing/disabled voice = N/A, never CONFIRMED. Flag any single-voice critical finding.
*  shape sound; the permission/scheduling state machine and window glue were not.
** if split (M7, which supports UC2).
```

Single-voice findings flagged: H1 (abandoned Mac prompt) and M1
(reconcile race) are high-impact and single-voice; both are applied.

#### Section 1: Architecture

```
                        DailyPlannerApp (init, scenes)
          ┌──────────────────┼──────────────────────────────┐
          ▼                  ▼                              ▼
   DayClock (Support)   EveningReminder (Services, NEW) ◀── UNUserNotificationCenter
   [-clockOffsetDays     │  forwarder (nonisolated, NEW)        (delegate, add/remove)
    + Minutes]           │  runs effects of ──▶ EveningReminderMachine (Support, NEW)
                         │  wanted request ──▶ EveningReminderRequest (Support, NEW)
                         │  status ─────────▶ EveningReminderStatus (Support, NEW)
                         │  access ─────────▶ NotificationAccess (Support, NEW)
                         │  openMainWindowIfNone (injected) ──▶ NewTaskCommands.mainWindows
                         ▼                                      / openMainWindow (shared)
   SettingsView ── EveningSettingsSection (NEW) ── setOn / reconcile / status
        │  posts .settingsClosed (iOS sheet onDisappear; Mac willClose reader)
        ▼
   RootView ── PlanActivation (Support, NEW) ── PlanDay (evening:) ── EveningTime (Support, NEW)
        │  pending tap (E4 rule), planWindows, removeDelivered
        ▼
   PlanView ── PlanStep (Models, evening:, skippedAt:, sessionOpenedAt:)
```

Coupling: Support stays Foundation-only (pregate guard); the service
touches no views (the window opener is injected); `RootView` reads the
service optionally; `PlanView` only gets values. Scaling: one repeating
request and one `add` per activation; no bottleneck. Security: no new
input surface (fixed text, no remote push entitlement, bundle-id URL,
validated stored values); keep task titles out of `.public` logs (they
never enter this path).

**Design twice.** Shape A (the plan): an app-lifetime service owns
permission, scheduling and the pending tap, with its transitions in a pure
reducer, and each `RootView` decides "am I the one?" under one rule.
Shape B: a central picker, like ⌘N's `NewTaskRoute.resolve`, picks the
window and posts `.openEveningSession` to it, with no flag on the service.
B is deeper for the Mac (one decision point) but needs an iOS router
(`targetScene`), which the CEO voices removed as more machinery than the
gate's model. Pick A, with the Mac rule computed in one shared function so
the decision isn't scattered; depth comes from the reducer (many states,
one `send(event)` surface).

Red flags:
1. Shallow module: none.
2. Information leakage: none; the identifiers, keys and text live once in
   Support.
3. Temporal decomposition: none.
4. Pass-through: none.
5. **Split ownership:** `eveningReminderOn` had two writers (Settings and
   the service after a grant). Fix: the service is the only writer
   (`setOn(_:)`); Settings reads it for display (E3). Applied.
6. **Two ways to do one task:** three entry points assigning Plan state
   (`activate`, Settings closing, the tap). Fix: all go through
   `PlanActivation` (E1). Applied.
7. Importable internals: none new.
8. Hand-synced list: none; the visible-window filter is shared rather than
   copied (Step 0 finding 2).

Production failure per new path: see the failure modes registry below.

Findings:
- [CRITICAL] (confidence: 8/10) E2 — H1, Mac abandon can't work and an unanswered prompt hangs `turnOn()`: plan text "a second toggle waits for the first instead of asking twice" with "refresh() returns … requesting to idle once it reads a determined status". Accepted: generations, `abandonRequest()`, the service stores On only for a current grant (E2, E3).
- [INFORMATIONAL] (confidence: 8/10) E2 — M1, overlapping `reconcile()` passes can delete a valid request: "If `add(_:)` throws, it removes the pending daily request too". Accepted: serialized passes, latest outcome wins.
- [INFORMATIONAL] (confidence: 8/10) E4 — M4, `activate()` on the Mac lets the first observer take the tap: every window hears `didBecomeActiveNotification` (`RootView.swift:57-59`). Accepted: one key-or-front rule at all three entry points.
- [INFORMATIONAL] (confidence: 7/10) E4 — M6, the cold-launch safety net relies on one main-queue turn. Accepted: never for a tap that launched the app.
- [INFORMATIONAL] (confidence: 8/10) D4 — M3, `onDisappear` inside a tab or pushed page fires on navigation; the Mac Settings window hides rather than closes. Accepted: `.settingsClosed` from the sheet's outer stack and a Mac `willClose` reader; `applyEveningStart()` separate from `activate()`.
- [INFORMATIONAL] (confidence: 7/10) E2 — L7, the service would call view code (`HostWindow`, `NewTaskCommands`). Accepted: injected `openMainWindowIfNone`.
- [INFORMATIONAL] (confidence: 7/10) E2 — L9, pending tap cleared on a scene's phase would drop an iPad tap. Accepted: app-level `willResignActiveNotification`.
- [INFORMATIONAL] (confidence: 7/10) E6 — L3, the delegate variant. Accepted: completion-handler forms, spike decides, async as the recorded fallback.
- [INFORMATIONAL] (confidence: 7/10) Split ownership of `eveningReminderOn` (red flag 5). Accepted.

Dispositions: all accepted (auto-decided, P1/P5), none pending.

#### Section 2: Code quality

Shared code: `NewTaskCommands.mainWindows` and `openMainWindow()` (existing,
`NewTaskCommands.swift:77-91`) gain two callers each (the tap's Mac rule,
the safety net) by changing `private` to internal plus a 4-line
`openMainWindowIfNone()`. Lines removed 0, added ~6, against ~10 that a
copy would add [estimated]; blast radius: ⌘N and the tap share one filter,
covered by the existing `NewTaskRouteTests` for the route and manual
checks for the windows. No other extraction proposed.

Findings:
- [INFORMATIONAL] (confidence: 9/10) `DailyPlanner/DailyPlannerApp.swift:8, 42` — L5, `init` must use a local service, never read the `@State` it's initialising. Accepted (E2).
- [INFORMATIONAL] (confidence: 8/10) E1/Step 2 — L6, the pregate grep would match a doc comment naming `UNUserNotificationCenter`. Accepted: `^import UserNotifications`.
- [INFORMATIONAL] (confidence: 7/10) D4 — L8, `@AppStorage` in `RootView` redraws it per typed segment, contrary to D4's claim. Accepted: read `UserDefaults` when applying.
- [INFORMATIONAL] (confidence: 8/10) D4 — L10, `appliedEvening` before the first activation. Accepted: optional, reads the stored start.
- [INFORMATIONAL] (confidence: 8/10) E1 — L4, `.provisional` must map to `granted`. Accepted.
- [INFORMATIONAL] (confidence: 7/10) D6/E2 — L2, `notAllowedForBuild` cleared by a `denied` read. Accepted: kept until relaunch or success.
- [INFORMATIONAL] (confidence: 7/10) D5 — L1, the evening-start gate on removing delivered reminders leaves yesterday's cue all morning. Accepted: no time gate.
- [INFORMATIONAL] (confidence: 7/10) E2 — M2, `planWindows` membership after an app switch and its key. Accepted: insert on every activation, key `ObjectIdentifier(host)`, `@ObservationIgnored`, no time gate.

ASCII diagrams in touched files: the plan's data-flow diagram was updated;
`CalendarEventStore`'s state diagram is the model for one in
`EveningReminder` (its phase transitions).

Dispositions: all accepted, none pending.

#### Section 3: Test review

Framework: Swift Testing (`import Testing`, `@Suite`;
`DailyPlannerTests/PlanDayTests.swift:1-4`), hostless (`project.yml:53-59`).
Test step 1 read `PlanDay.swift`, `PlanStep.swift`, `RootView.swift`,
`PlanView.swift`, `DailyPlannerApp.swift`, `NewTaskCommands.swift`,
`HostWindow.swift` and `PlanDayTests.swift`.

```
CODE PATHS                                              USER FLOWS
[+] Support/EveningTime                                 [+] Settings › Evening Session
  ├── init fallback (range, corrupt)  [★★★ PLANNED]       ├── [★★ PLANNED] status per D6 row (StatusTests)
  ├── isEvening (DST, 00:00)          [★★★ PLANNED]       ├── [MANUAL] picker range, locale, a11y
  └── date(on:)/init(date:)           [★★★ PLANNED]       └── [MANUAL] Open System Settings + fallback
[+] Support/PlanDay (evening:)                          [+] Permission
  ├── standard / resolved             [★★★ PLANNED]       ├── [★★★ PLANNED] ask, deny, grant (MachineTests)
  └── tap/activation commute          [★★★ PLANNED]       ├── [★★★ PLANNED] Mac abandon then late grant
[+] Models/PlanStep                                       ├── [★★★ PLANNED] unanswered prompt, new generation
  ├── today reviewable from start     [★★★ PLANNED]       └── [MANUAL] two quick taps, one prompt
  └── skip vs sessionOpenedAt (E5)    [★★★ PLANNED]     [+] Scheduling
[+] Support/EveningReminderStatus                         ├── [★★★ PLANNED] serialized reconcile, stale failure
  └── every D6 row + precedence       [★★★ PLANNED]       └── [MANUAL] banner at the minute
[+] Support/EveningReminderRequest                      [+] The tap
  └── wanted / identifiers / trigger  [★★★ PLANNED]       ├── [★★★ PLANNED] PlanActivation orders (ActivationTests)
[+] Support/EveningReminderMachine                        ├── [→E2E MANUAL] iOS background, cold launch, sheet
  └── transitions + effects           [★★★ PLANNED]       ├── [→E2E MANUAL] Mac front window, no window, quit
[+] Support/PlanActivation                                ├── [→E2E MANUAL] iPad two windows
  └── activate/settingsClosed/tap     [★★★ PLANNED]       └── [MANUAL] Plan up: no banner; foreground no sound
[+] Services/EveningReminder (effects, delegate)        [+] Settings closing applies the start
  └── [MANUAL] no host                                    └── [MANUAL] iOS sheet; Mac red button and ⌘W
[+] Views (Settings, RootView glue)                     [+] Delivered reminders
  └── [MANUAL] previews + checks                          └── [MANUAL] survive Backlog, go with Plan

LLM integration: none.
COVERAGE (planned): code paths 9/11 unit-testable paths with ★★★ planned (82%),
  2 manual (service effects, view glue) | user flows 7/18 unit, 11 manual
QUALITY: ★★★ planned for every unit path | GAPS: 0 untested; 11 manual-only (E2E-class)
```

Regression rule: the `PlanDay`/`PlanStep` signature change and moving
`RootView.activate()`'s assignments into `PlanActivation` put #37's
behaviour at risk. **[CRITICAL] regression contract** (auto-approved,
P1): the existing `PlanDayTests` and `PlanStepTests` cases pass unchanged
with `EveningTime.default`, and `PlanActivationTests` pins `activate`
against today's `RootView.activate()` (`RootView.swift:80-88`): first
activation takes the standard day; a hand pick survives an unchanged
standard day; a changed one replaces it; P stays on today or tomorrow.
Intentional change: the 18:00 constant becomes the stored start.

Test value cards (new suites):
- EveningReminderMachineTests — Value: protects=a late or abandoned grant never stores On; a stale add failure never removes a valid request; fails_when=generation or serialization checks are dropped; why_new=no existing coverage of permission state; seam=none; no_claim=real notification center behaviour (effects not run; reducer only)
- PlanActivationTests — Value: protects=activation, Settings close and tap commute and keep #37's activation behaviour; fails_when=an entry point forgets appliedEvening/sessionOpenedAt or the hand-pick rule changes; why_new=PlanDayTests cover resolved, not RootView's sequencing; seam=none; no_claim=RootView wiring that calls it (manual)
- Existing suites extended (EveningTime, PlanDay, PlanStep, Status, Request) keep the cards in the Tests section above.

Tests made obsolete: none (`PlanDayTests` and `PlanStepTests` are extended,
not replaced). Test plan artifact:
`~/.gstack/projects/LucaAlv-daily-planner/luca-claude-evening-reminder-804e0b-eng-review-test-plan-20261114-*.md`.

Findings:
- [INFORMATIONAL] (confidence: 8/10) Tests — M5, the transitions behind D6 and `RootView`'s sequencing had no tests (plan: "A Support reducer … not done here"). Accepted: `EveningReminderMachine`, `PlanActivation` and their tests (reopens DX #51, taste).
- [INFORMATIONAL] (confidence: 8/10) Tests — L11, missing cases (00:00, skip at the tap's instant, 23:50/00:10, P moved off a hand pick). Accepted.
- [CRITICAL] (confidence: 8/10) Regression — #37's `activate()` behaviour moves into `PlanActivation`. Accepted: regression contract above.

Dispositions: all accepted.

#### Section 4: Performance

No hot path. Per activation: one status read and one `add` over XPC
(every app switch on the Mac), serialized; per Plan selection one
`removeDeliveredNotifications`. `planWindows` holds at most one entry per
window. Removing `@AppStorage` from `RootView` stops a redraw per typed
segment on the Mac (L8). No database access added; `PlanStep` is
unchanged in cost. Scale: [estimated] a handful of calls per hour; no
budget or bench needed. No findings.

#### Failure modes registry

| Path | Realistic failure | Covered by | User sees | Critical gap |
| --- | --- | --- | --- | --- |
| Turning on (iOS) | `requestAuthorization` throws | E2 log + `turnOnFailed` | red line | no |
| Turning on (Mac) | prompt unanswered | `requesting` + abandon (MachineTests) | asking line, toggle can turn off | no |
| Turning on (Mac) | not allowed for this build (R1) | `.notAllowedForBuild` kept | red line | no |
| Late grant after abandon | stores On over Off | generation check (MachineTests) | nothing (correct) | no |
| Scheduling | `add` throws | remove + `scheduleFailed` | red line | no |
| Scheduling | overlapping passes | serialized (MachineTests) | nothing (correct) | no |
| Denied later in Settings | reminder stops | `refresh()` on activation | Blocked line | no |
| Tap, iOS cold launch | delegate not called | delegate set in `init`; spike | lands on Plan | no |
| Tap, Mac, other app in front | wrong window switches | key-or-front rule | front window on Plan | no |
| Tap, Mac, no window | nothing opens | safety net + `tap dropped` log | one window on Plan | no |
| Tap, Mac cold launch | two windows | no safety net after a launching tap | one window | no |
| Tap nobody takes | pulls to Plan hours later | cleared on app resign + log | nothing | no |
| Settings closing (Mac) | not detected | `willClose` reader; next app switch | start applies late | no |
| Delegate thread | main-thread assertion | spike picks the variant | crash in spike, not shipped | no |
| Rollback | request keeps firing | R12 | stray reminders | no (documented) |

Critical gaps: 0.

#### NOT in scope (eng)

- A central pick-then-post router for the tap (Shape B); the CEO voices
  chose the gate's model.
- Hosted tests of the service's effects against a real notification
  center; the reducer covers the transitions.
- Everything deferred by CEO, Design and DX (already todos).

#### What already exists

See the Step 0 table: `PlanDay`, `PlanStep`, the morning gate's shared key,
⌘N's window helpers (now shared), `CalendarAccess`/`CalendarEventStore`'s
access patterns, `TimelineHours`' keys, the `.newTask` post, the DEBUG
argument pattern.

#### Worktree parallelization

| Step | Modules touched | Depends on |
| --- | --- | --- |
| Spike | throwaway build (no commit) | — |
| Support rules and tests | Support/, Models/, DailyPlannerTests/ | — |
| Service and App | Services/, DailyPlannerApp | Support |
| Settings | Views/ (Settings) | Service |
| The tap | Views/ (RootView, PlanView, NewTaskCommands) | Service, Support |
| Docs | docs/ | all |

Lane A: Support → Service → Settings → Tap (shared Views/ and the App,
sequential). Lane B: the spike, alongside Support. Execution: launch A
and B; Support must not pass step 2's gate before the spike's outcome is
known (step 1 can stop the plan). Conflict flags: Views/ is shared by
Settings and the tap; keep them sequential. 1 lane parallel, the rest
sequential.

#### Implementation Tasks (eng)

- [ ] **E-T1 (P1, human: ~3h / CC: ~20min)** — Support — `EveningReminderMachine` with generations, abandon and serialized reconcile, and its tests
  - Surfaced by: Section 1 — H1, M1; Section 3 — M5
  - Files: DailyPlanner/Support/EveningReminderMachine.swift, DailyPlannerTests/EveningReminderMachineTests.swift
  - Verify: `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **E-T2 (P1, human: ~2h / CC: ~15min)** — Support — `PlanActivation` and its tests, with the #37 regression contract
  - Surfaced by: Section 1 red flag 6; Section 3 regression rule
  - Files: DailyPlanner/Support/PlanActivation.swift, DailyPlannerTests/PlanActivationTests.swift, DailyPlanner/Views/RootView.swift
  - Verify: the macOS test command above
- [ ] **E-T3 (P1, human: ~2h / CC: ~15min)** — Views — the Mac tap rule and the safety net through shared `mainWindows` and an injected `openMainWindowIfNone`, never after a launching tap
  - Surfaced by: Step 0 finding 2; Section 1 — M4, M6, L7
  - Files: DailyPlanner/Views/NewTaskCommands.swift, DailyPlanner/Views/RootView.swift, DailyPlanner/Services/EveningReminder.swift, DailyPlanner/DailyPlannerApp.swift
  - Verify: manual Mac checks (two windows with another app in front; no window; quit)
- [ ] **E-T4 (P2, human: ~1h / CC: ~10min)** — Views — `.settingsClosed` from the sheet's outer stack and a Mac `willClose` reader; `applyEveningStart()`
  - Surfaced by: Section 1 — M3; search check
  - Files: DailyPlanner/Views/SettingsView.swift, DailyPlanner/DailyPlannerApp.swift, DailyPlanner/Views/RootView.swift
  - Verify: manual (iOS sheet close; Mac red button and ⌘W)
- [ ] **E-T5 (P2, human: ~1h / CC: ~10min)** — Service — completion-handler delegate, default action check, app-level resign clearing, `.provisional`, `notAllowedForBuild` kept, single writer `setOn(_:)`
  - Surfaced by: Section 1 — L3, L9; Section 2 — L2, L4; red flag 5
  - Files: DailyPlanner/Services/EveningReminder.swift, DailyPlanner/Views/SettingsView.swift
  - Verify: spike (iOS cold-launch tap) and manual checks
- [ ] **E-T6 (P2, human: ~30min / CC: ~5min)** — App/Views — local service in `init`, combined clock offsets, `RootView` reads `UserDefaults`, optional `appliedEvening`, `planWindows` keyed on `host`, no time gate on removal, pregate `^import`
  - Surfaced by: Section 2 — L1, L5, L6, L8, L10, M2; Step 0 finding 4
  - Files: DailyPlanner/DailyPlannerApp.swift, DailyPlanner/Views/RootView.swift, .gstack/pregate.json
  - Verify: macOS and iOS builds; manual delivered-reminder check

#### Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=3 verdict=complete`); premises P21 and P22 unverified, both for the spike
- Architecture Review: 9 issues found
- Code Quality Review: 8 issues found
- Test Review: diagram produced, 3 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 items proposed (all prior deferrals already added)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (UC1 and UC2 wait at the gate)
- Outside voice: codex, unavailable (usage limit until 01:57)
- Parallelization: 2 lanes, 1 parallel / 5 sequential
- Lake Score: N/A (auto-decided, no answers scored)

#### Suppressed findings (appendix)

- (confidence: 4/10) The iOS simulator may not deliver `simctl push` to an
  app that never registered for remote notifications; reports say it does
  since Xcode 11.4. Kept as P21, checked by the spike.

### Eng phase, run 2 (after the gate's UC2 answer, 2026-11-14)

The gate's `rec` reply (gate_rev 1) took every recommendation; UC2's
two-PR split changed the plan, so Eng reran on the amended plan (B2).
Steps now ship PR 1 (the evening start) and PR 2 (the reminder); Q1–Q4
are recorded as answered. Methodology unchanged and read in full this
session; fresh snapshot `aae80426…bd9b`.

#### Step 0 (rerun)

Scope: the split moves no feature in or out; it reorders the Steps and
assigns files to PRs (PR 1: `EveningTime`, `PlanActivation` without the
tap, `PlanDay`, `PlanStep` without `sessionOpenedAt:`, `RootView`,
`PlanView`, the Starts row, the Mac Settings close reader,
`-clockOffsetMinutes`, ADR and CONTEXT). One dependency found and fixed:
PR 1's evening checks need `-clockOffsetMinutes`, which E8 had placed in
the reminder work, so it moved to PR 1 step 1. Complexity: PR 1 is 4 new
files and 6 changed; PR 2 the rest; total now 9 new source files (adds
`TapWindow`, `EveningSessionHandling`). Structure stays the original
arrangement (auto-decided, P5); scope accepted as-is.

REALITY: premise-table pass rerun premises unchanged from run 1 (23, 3 corrected, unverified=2); the split adds none `DailyPlanner/Views/RootView.swift:80`
REALITY: already-done pass `origin/main` unchanged since run 1 (9d97e15); no evening-start or reminder code on main `DailyPlanner/Support/PlanDay.swift:14`
REALITY: surface-check pass no new commands; the pregate regex now matches `@preconcurrency import` `DailyPlanner/Services/CalendarEventStore.swift:1`
REALITY: binding-decisions pass the gate's answers (uc1a, uc2b, q2a–q4a, d1a–d11a) bind; run 2 reopens none of them `docs/plans/evening-reminder.md:1`
REALITY: numbers pass PR 1: 4 new and 6 changed source files [estimated: Files by PR]; nine new source files in all [estimated] `DailyPlanner/DailyPlannerApp.swift:37`
REALITY: deferred-asks pass no linked issue; both asks of the todo ship (PR 1 the hour, PR 2 the reminder) `docs/TODOS.md:1`
REALITY: pr-count finding the plan moves from one PR to two per UC2; the cost is one more review and merge, and the todo stays unticked until PR 2; PR 1 should merge first to shrink R9 `docs/plans/evening-reminder.md:1`

#### Step 0.5: Dual voices (rerun)

**Claude subagent (eng — independent review): completed**, INPUT `eng
aae80426…bd9b` matches the snapshot. 13 findings (F1–F13; the most severe
MEDIUM-HIGH).

CODEX SAYS (eng — architecture challenge):
```
1. High — Cold-launch taps can remain pending indefinitely (E4, R2).
   The Mac consumer requires `host.window`, but HostWindow.swift:26 reads it on demand without observation or an attachment callback. If activation, `onAppear`, and the pending-flag change occur before attachment, nothing retries afterward. The plan explicitly acknowledges late attachment but disables its safety net for cold launches. Also, "first activation happened before `didReceive`" identifies callback order, not reliably whether a notification launched the process.
   Recommendation: Retry consumption on actual window attachment and use explicit window readiness for recovery because three early lifecycle callbacks do not guarantee a usable window. Test delayed attachment and both activation/delegate orders.

2. High — An invisible iPad scene can consume a tap, and inactive windows can suppress reminders (E2, E4).
   "First window to check" does not restrict consumption to a foreground scene. An inactive, retained `RootView` observing the shared flag can win while another scene is visible. Separately, `planWindows` removes entries on tab changes, disappearance, or app resignation—but not scene deactivation. Backgrounding one iPad scene while another remains active can therefore leave a stale Plan entry. The existing RootView.swift:50 only handles transitions into active.
   Recommendation: Require foreground eligibility when consuming taps, and unregister Plan windows whenever their scene becomes inactive because app-level activity does not describe each window's visibility. Add a test with one retained background scene and one foreground scene.

3. High — Permission and scheduling transitions can overwrite each other (E1–E3).
   The single `phase` combines two independently running operations. For example: start the Mac permission request, then edit Starts while the prompt remains unanswered. That edit reconciles; with `notDetermined` access, reconciliation removes the request. E2 says a successful reconciliation returns `phase` to `idle`, potentially clearing `requesting` despite the outstanding prompt. The same blanket transition conflicts with preserving `.notAllowedForBuild`. Conversely, a scheduling failure can replace permission state.
   Recommendation: Track permission-request state and scheduling outcome independently, or explicitly restrict which phase each completion may clear, because serialization of scheduling does not serialize permission requests. Test time edits and activation refreshes during an unanswered prompt.

4. High — Permission reads have no stale-result protection (E1, E2).
   Request and reconciliation generations do not cover asynchronous settings reads: `statusRead(access:)` carries no generation. Initialization and activation can launch overlapping reads. An older denied result can arrive after a newer grant, replace `access`, and trigger removal of the reminder. Protecting only `granted → notDetermined` does not cover this. The cited precedent differs: CalendarEventStore.refresh() reads authorization synchronously.
   Recommendation: Serialize or version permission reads and invalidate pre-request reads after authorization completes because stale access can undo a correctly completed opt-in. Test reverse completion order using controllable fake effects; those tests do not require a notification-center host.

5. Medium — Suppression can hide the evening transition without making review available onscreen (D5).
   Choose Tomorrow before Starts and leave Plan open. At Starts, the notification is suppressed, but there is no specified observable event that recomputes `PlanStep`. DayClock.currentDate is explicitly unobserved, and same-day `refresh()` deliberately does not invalidate views. Today's review can remain absent until an unrelated redraw. Pure boundary tests will pass while this user flow fails.
   Recommendation: Define an observable boundary update and a noninterrupting indication that review is available because suppressing the banner should not also suppress discovery of the session. Preserve the accepted hand-picked day and skip behavior, and test an untouched foreground window across Starts.

6. Medium — The justification linking one time to "never skip" is false under supported changes (D1, D5).
   Review today after an 18:00 start, then move Starts to 21:30. Today is already reviewed when the newly scheduled reminder fires. Delayed delivery also permits review before presentation. Daily delivery remains a valid accepted product choice, but one shared time does not establish that completed sessions cannot receive reminders. Likewise, separate start and reminder times do not inherently require a rolling schedule; that follows only from additionally requiring suppression after completion.
   Recommendation: State unconditional daily delivery as an independent policy and document these repeat-reminder cases because the current rationale hides a real tradeoff and incorrectly couples future scheduling architecture to the number of settings.

VERDICT: FINDINGS
```
(OUTSIDE_STATUS: completed provider=codex host=claude; model gpt-6-astra.)

```
ENG DUAL VOICES — CONSENSUS TABLE (run 2):
  Dimension                           Claude  Codex  Consensus
  1. Architecture sound?               yes     no     DISAGREE (state model; fixed, gate taste)
  2. Test coverage sufficient?         no      no     CONFIRMED (gaps; added)
  3. Perf risks + budget/bench named?  yes     —      N/A
  4. Security threats covered?         yes     —      N/A
  5. Error paths handled?              no      no     CONFIRMED (timing gaps; fixed)
  6. Deployment risk manageable?       yes     —      N/A
CONFIRMED = native + outside agree; primary cannot replace outside. DISAGREE → taste.
Missing/disabled voice = N/A, never CONFIRMED. Flag any single-voice critical finding.
```

Cross-model: Codex 1 = Claude F2 (cold-launch tap left pending), and
Codex 2 overlaps Claude F5 (background windows counted as Plan up): both
CONFIRMED. Codex 3 (one `phase` for two operations), 4 (stale status
reads), 5 (suppression hides the start) and 6 (D5's rationale) are
Codex-only; Claude F1, F3, F4 and F6–F13 are Claude-only. No user
challenge: neither voice recommends changing a direction you set (Codex 6
keeps daily delivery and fixes its rationale).

#### Section 1: Architecture (rerun)

```
  Support (pure, tested)                   Views / Services
  ─────────────────────                    ────────────────
  EveningTime ─┬─ PlanDay ── PlanStep ◀── PlanView ◀─ arrivals (PR 2)
               └─ PlanActivation ◀─────── EveningSessionHandling (modifier on RootView)
  TapWindow ◀──────────────────────────────┘   │  .settingsClosed ◀ SettingsSheet / Mac close reader
  EveningReminderMachine ◀── EveningReminder (service) ◀── forwarder ◀── UNUserNotificationCenter
  EveningReminderStatus  ◀── SettingsView                 │  openMainWindowIfNone (injected)
  EveningReminderRequest ◀── EveningReminder              ▼
  NotificationAccess                                NewTaskCommands.mainWindows / HostWindow (attach)
  PR 1 = top two rows + .settingsClosed; PR 2 = the rest.
```

Findings (most severe first), all accepted and applied (auto-decided):
- [INFORMATIONAL] (confidence: 8/10) E2/E1 — Codex 3, one `phase` for two independent operations: "E2 says a successful reconciliation returns `phase` to `idle`". Applied: `request` and `schedule` are separate states; only their own events change them.
- [INFORMATIONAL] (confidence: 8/10) E1 — Codex 4, overlapping status reads: `statusRead(access:)` had no ordering. Applied: reads carry ids; a read older than the latest, or started before a request finished, is ignored.
- [INFORMATIONAL] (confidence: 8/10) E1 — Claude F1, iOS grant racing a status read. Applied: a granted read while requesting counts as the grant, once.
- [INFORMATIONAL] (confidence: 8/10) E4 — Codex 1 / Claude F2, a launching tap left pending (`HostWindow.swift:26`, `var window: PlatformWindow? { view?.window }`, read on demand). Applied: take on reader attachment and on becoming key; the safety net waits for explicit window readiness (`hasAttachedSinceLaunch`).
- [INFORMATIONAL] (confidence: 7/10) E2/E4 — Codex 2 / Claude F5, background windows counted as Plan up, and an iPad background scene taking a tap. Applied: frontmost only (scene active on iOS; key or main and not minimised on the Mac), for both suppression and taking the tap.
- [INFORMATIONAL] (confidence: 7/10) D4 — Claude F3, Mac close reading the old start. Applied: `makeFirstResponder(nil)`, post next turn, own reader type.
- [INFORMATIONAL] (confidence: 7/10) E4a — Claude F13, `RootView` becoming a coordinator. Applied: `EveningSessionHandling` modifier (taste).
- [INFORMATIONAL] (confidence: 6/10) E6 — Claude F11, Swift 6 sending errors. Medium confidence, verify at build: `@preconcurrency import` and `@Sendable` mapping named before the async fallback.

Design twice: the split doesn't change the shape; run 1's pick stands.
Red flag 1 (shallow module) checked for `TapWindow`: small, but it hides
the rule behind one call and makes it testable, as `NewTaskRoute` does.

#### Section 2: Code quality (rerun)

- [INFORMATIONAL] (confidence: 8/10) D2/E1 — Claude F4, an out-of-range picker write snapping to 18:00. Applied: the setter clamps; 18:00 only for corrupt storage.
- [INFORMATIONAL] (confidence: 8/10) D4 — Claude F6, an unchanged start re-resolving P on close. Applied: no-op when the start equals `appliedEvening`.
- [INFORMATIONAL] (confidence: 7/10) E1 — Claude F7, two serialization mechanisms and a vague effect list. Applied: serial passes only; `store(isOn:)` and `reconcile` effects; `checking` first in precedence.
- [INFORMATIONAL] (confidence: 7/10) Step 5 — Claude F10, the pregate regex missing `@preconcurrency import`. Applied.
- [INFORMATIONAL] (confidence: 7/10) D5/D1 — Codex 6, the rationale for never skipping. Applied: daily delivery stated as its own policy, with the repeat cases.
- [INFORMATIONAL] (confidence: 6/10) Claude F12, assorted: double fire after moving the start later (accepted), reading pending requests before adding (applied), the footer's locale format (applied), every iPad sheet closing (accepted), `open -n` second instance (manual note). Cosmetic: R1's step number fixed; risks reordered.

#### Section 3: Test review (rerun)

Coverage diagram, changed rows only (run 1's diagram stands otherwise):

```
CODE PATHS                                              USER FLOWS
[+] EveningTime.init(date:) clamp      [★★★ PLANNED]    [+] Mac cold-launch tap, late window [MANUAL →E2E]
[+] Machine: granted read while asking [★★★ PLANNED]    [+] iPad background scene, tap      [MANUAL →E2E]
[+] Machine: stale reads by id         [★★★ PLANNED]    [+] Plan on Tomorrow across the start,
[+] Machine: request vs schedule       [★★★ PLANNED]        reminder suppressed            [MANUAL]
[+] Machine: common paths (F8)         [★★★ PLANNED]    [+] ⌘W mid-typing applies the start [MANUAL]
[+] PlanActivation: unchanged start    [★★★ PLANNED]    [+] Typing "2130" in 24/12-hour     [MANUAL]
[+] TapWindow.pick (4 cases)           [★★★ PLANNED]    [+] Minimised Plan window, banner   [MANUAL]
[+] PlanStep 23:50/00:10 (helper)      [★★★ PLANNED]
COVERAGE (planned): every new unit path ★★★; 6 new manual flows | GAPS: 0 untested
```

Value cards for the new suites:
- TapWindowTests — Value: protects=the Mac tap picks the key main window, else the front one; fails_when=the rule picks the oldest or the Settings window; why_new=the rule was manual-only; seam=none; no_claim=AppKit key/main state (manual)
- EveningReminderMachineTests (added cases) — Value: protects=a grant stores On once whatever the read/completion order, and stale reads never undo it; fails_when=generation or read-id checks are dropped, or request and schedule share state again; why_new=run 1 lacked these orders; seam=none; no_claim=notification center timing (reducer only)

Regression contract unchanged (run 1). Test plan artifact updated.

#### Section 4: Performance (rerun)

One `pendingNotificationRequests()` read now precedes each add (one more
XPC call per activation); `arrivals` redraws Plan once per evening, only
when suppressed. No hot path; no findings.

#### Failure modes registry (rows added in run 2)

| Path | Realistic failure | Covered by | User sees | Critical gap |
| --- | --- | --- | --- | --- |
| iOS Allow | status read lands before completion | granted read counts (MachineTests) | On, no flicker | no |
| Overlapping reads | old `denied` after a grant | read ids (MachineTests) | stays On | no |
| Unanswered Mac prompt + Starts edit | reconcile clears asking | separate `request`/`schedule` | asking line stays | no |
| Mac launching tap, late window | tap stays pending | attach and key take points | lands on Plan | no |
| iPad background scene | takes the tap or suppresses | frontmost-only rule | front window switches | no |
| Plan up across the start | review stays hidden, banner suppressed | `arrivals` redraw | review appears | no |
| ⌘W mid-typing | old start applied | `makeFirstResponder(nil)` + next turn | new start applied | no |

Critical gaps: 0.

#### Completion summary (run 2)

- Step 0: Scope Challenge — scope accepted as-is (split reorders, cuts nothing)
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY` line below), premises unchanged
- Architecture Review: 8 issues found
- Code Quality Review: 6 issues found
- Test Review: diagram produced, 8 gaps identified (all planned)
- Performance Review: 0 issues found
- NOT in scope: unchanged from run 1
- What already exists: unchanged from run 1
- TODOS.md updates: 0 items proposed
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: codex, completed (6 findings)
- Parallelization: PR 1 then PR 2; the spike can run during PR 1's review
- Lake Score: N/A (auto-decided)

#### History: eng run 1 baseline edits (moved verbatim for the UC2 rerun, 2026-11-14)

```text
<!-- autoplan-baseline-edits:eng {"sourceSha256":"e27f11460036db45a172164d11cf69b990ce362749d2a1c3f8b4584c858f9c24","replacements":[{"oldText":"  `@AppStorage(\"morningGateDay\")` lets the first window that activates take\n  it (`RootView.swift:96-106`). The tap reuses that idea (E4).\n  `NewTaskCommands.openMainWindow()` opens a main window the way the system\n  does.\n","newText":"  `@AppStorage(\"morningGateDay\")` (`RootView.swift:27`) lets the first window\n  that activates take it (`openPlanIfGateIsDue`, `RootView.swift:93-106`).\n  The tap reuses that idea on iOS (E4). On the Mac, ⌘N picks its window from\n  `NSApp.keyWindow` and the private `NewTaskCommands.mainWindows` (visible or\n  minimised main windows, front to back, since a closed window lingers in\n  `HostWindow.windows`), and the private `NewTaskCommands.openMainWindow()`\n  opens a main window the way the system does.\n- **A Mac launch activates `RootView` twice:** `onChange(of: scenePhase,\n  initial: true)` and `didBecomeActiveNotification` both call `activate()`\n  (`RootView.swift:50-59`). Anything taken in `activate()` must be one-shot.\n"},{"oldText":"    in `activate()` and when Settings closes (the iOS sheet's and the Mac\n    window's `onDisappear` bump the service's `settingsClosedCount`, which\n    `RootView` watches), and passes it to `PlanView` and `PlanStep`. So a review open behind the iOS sheet isn't\n    pulled away when you move the time, typing a time on the Mac doesn't\n    redraw Plan per segment, and P and review eligibility never disagree.\n","newText":"    in `activate()` and when Settings closes, and passes it to `PlanView` and\n    `PlanStep`. Settings closing is a `.settingsClosed` notification, which\n    every `RootView` receives, as ⌘N's `.newTask` is. On iOS it's posted\n    from `onDisappear` on the `SettingsSheet`'s outer `NavigationStack` (an\n    `onDisappear` inside a pushed page would fire on navigation). On the\n    Mac the Settings window is hidden rather than torn down when it closes,\n    so `onDisappear` may never fire there: a small reader view in the\n    `Settings` scene's content (like `HostWindowReader`) finds its window,\n    and `NSWindow.willCloseNotification` for that window posts it. It calls\n    `applyEveningStart()`, which copies the stored start and runs\n    `PlanDay.resolved`, never `activate()` (that would run the morning gate\n    and use up `openedForNewTask`). `RootView` reads the stored start from\n    `UserDefaults` when it applies it, not through `@AppStorage`, so typing\n    a time on the Mac redraws neither `RootView` nor Plan per segment. So a\n    review open behind the iOS sheet isn't pulled away when you move the\n    time, and P and review eligibility never disagree. Before the first\n    activation `appliedEvening` is nil and reads the stored start.\n"},{"oldText":"    window after the evening start, the session has been entered, so\n    delivered reminders are removed. `RootView` checks on a tab change, on\n    activation and when a reminder arrives in the foreground. Opening the\n    app to capture a task in the Backlog leaves the cue in Notification\n    Center. Tapping it removes it anyway.\n","newText":"    window, the session has been entered, so delivered reminders are\n    removed. Before today's start, any delivered reminder is from an earlier\n    evening, and Plan's morning flow answers what it asked for, so there's\n    no time gate (yesterday's cue doesn't sit in Notification Center all\n    morning after the gate opened Plan). `RootView` checks on a tab change\n    and on activation. Opening the app to capture a task in the Backlog\n    leaves the cue in Notification Center. Tapping it removes it anyway.\n"},{"oldText":"  - **Which window a tap opens in** (E4), the way the morning gate picks one:\n","newText":"  - **Which window a tap opens in** (E4):\n"},{"oldText":"    - iPad and Mac with several windows: the window that activates first\n      takes it; if the app was already active (a banner clicked while in\n      front), the window that appears active (key on the Mac) takes it, or,\n      on the Mac with the Settings window key, the front main window, raised.\n      With several windows, which one switches is otherwise arbitrary, as for\n      the morning gate.\n    - Mac with no visible main window: one opens and takes it.\n","newText":"    - iPad with several windows: the window that activates first takes it,\n      the way the morning gate picks one; if the app was already active, any\n      window. Which one switches is arbitrary, as for the gate.\n    - Mac: one rule wherever the tap is taken (activation, app already\n      active, a window appearing): the key main window, else the frontmost\n      visible or minimised main window, raised. So clicking the banner\n      while another app is in front switches the front window, not\n      whichever window's observer runs first.\n    - Mac with no visible main window, app already running: one opens and\n      takes it. A tap that launched the app never opens one (SwiftUI opens\n      or restores the launch window).\n"},{"oldText":"    `UNAuthorizationStatus` onto it (`.ephemeral` behind `#if os(iOS)`,\n    unknown future cases as `denied`, as `CalendarAccess` does).\n","newText":"    `UNAuthorizationStatus` onto it: `.authorized` and `.provisional` (both\n    platforms) as `granted`, `.ephemeral` as `granted` behind `#if os(iOS)`,\n    unknown future cases as `denied`, as `CalendarAccess` does.\n  - New `Support/EveningReminderMachine.swift`: the service's state\n    transitions as a pure reducer, so the hostless tests reach the\n    bug-prone part (reopens DX decision 51 for the new risks below).\n    State: `phase`, the request generation, the reconcile generation and\n    whether a reconcile is in flight or wanted again. Events in:\n    `turnOnTapped(access:)`, `turnOffTapped`, `requestFinished(generation:,\n    result:)`, `statusRead(access:)`, `reconcileWanted`,\n    `reconcileFinished(generation:, error:)`. Effects out: `request`,\n    `storeOn`, `add`, `remove`, `log(…)`. The service runs the effects\n    against the notification center and feeds the results back.\n  - New `Support/PlanActivation.swift`: what `RootView` does to its Plan\n    state, as a pure function of the current values (`planDay`,\n    `appliedStandard`, `appliedEvening`, `sessionOpenedAt`), the stored\n    start and `now`, for each event: `activate`, `settingsClosed`,\n    `tap`. It returns the new values. Whether the morning gate fires stays\n    in `RootView`, since it fetches from the model context. `RootView`\n    assigns what it returns, so a forgotten assignment can't hide in one of\n    three entry points.\n"},{"oldText":"    `RootView` calls it when Plan is selected in an active window after the\n    evening start.\n  - `planWindows: Set<ObjectIdentifier>`: the windows where Plan is selected\n    and the window is active. `RootView` inserts its window on selecting Plan\n    while active and removes it on another tab, on `onDisappear` and when\n    the app resigns active. `willPresent` suppresses only while the set isn't\n    empty, so one window can't leave a stale \"Plan is up\" behind.\n","newText":"    `RootView` calls it when Plan is selected in an active window (D5, no\n    time gate).\n  - `planWindows: Set<ObjectIdentifier>`, `@ObservationIgnored`: the\n    `RootView`s where Plan is selected and the window is active, keyed on\n    `ObjectIdentifier(host)` (one `HostWindow` per `RootView`, so the key\n    exists before the window does and is never reused while the view\n    lives). `RootView` inserts it whenever Plan is selected while active, on\n    a selection change and on every activation (the set is emptied when the\n    app resigns active, so an app switch with Plan still selected must put\n    it back), and removes it on another tab and on `onDisappear`. No time\n    gate: Plan opened at 21:00 with a 21:30 start still suppresses the\n    banner. `willPresent` suppresses only while the set isn't empty, so one\n    window can't leave a stale \"Plan is up\" behind.\n"},{"oldText":"    `scheduleFailed(domain:code:)`. `refresh()` returns `turnOnFailed` and\n    `requesting` to `idle` once it reads a determined status (granted or\n    denied), so a stale red line or a stuck \"Asking\" clears itself.\n","newText":"    `scheduleFailed(domain:code:)`. Its transitions are\n    `EveningReminderMachine`'s (E1). `refresh()` returns\n    `turnOnFailed(.other)` and `requesting` to `idle` once it reads a\n    determined status (granted or denied), so a stale red line or a stuck\n    \"Asking\" clears itself. `.notAllowedForBuild` stays until a relaunch or\n    a successful request: an unsigned Mac build may read `denied`, and\n    \"Notifications are off\" with Open System Settings wouldn't help there.\n    A Mac prompt left unanswered stays `notDetermined`, so `requesting`\n    stays too, with the toggle enabled; turning the toggle off is the way\n    out (`abandonRequest()`).\n"},{"oldText":"    `granted` as `CalendarEventStore` does. While the prompt is up, `phase`\n    is `requesting`; a second toggle waits for the first instead of asking\n    twice (as `CalendarEventStore.isRequesting` does). If\n    `requestAuthorization` throws, it logs the error's domain, code, the\n    bundle id and the OS version (not just `localizedDescription`), re-reads\n    `access`, and sets `phase` to `turnOnFailed`. The spike records what the\n    Mac returns.\n","newText":"    `granted` as `CalendarEventStore` does. Each request gets a generation.\n    While the prompt is up, `phase` is `requesting`; a second toggle On\n    during the same request waits for it instead of asking twice (as\n    `CalendarEventStore.isRequesting` does). After a grant, the service\n    itself stores `eveningReminderOn = true`, and only while that request's\n    generation is still current. If `requestAuthorization` throws, it logs\n    the error's domain, code, the bundle id and the OS version (not just\n    `localizedDescription`), re-reads `access`, and sets `phase` to\n    `turnOnFailed`. The spike records what the Mac returns.\n  - `abandonRequest()`: turning the toggle off while `requesting` (the Mac,\n    where the prompt is a banner) sets `phase` to `idle` and bumps the\n    generation. When the abandoned request's answer arrives, it only\n    updates `access`; it never writes `eveningReminderOn`, so a late Allow\n    can't turn the reminder back on over your Off. A `turnOn()` after an\n    abandon starts a fresh request rather than joining the old one.\n"},{"oldText":"    nothing. If `add(_:)` throws, it removes the pending daily request too,\n","newText":"    nothing. Calls are serialized: one pass in flight at a time, and a call\n    during it marks one more pass wanted, which reads the keys afresh when\n    the first finishes. The Mac's `.stepperField` writes once per typed\n    segment, and an iOS launch runs the first read and the first activation\n    together, so without this an older `add` failing after a newer one\n    succeeded would remove the valid request and show a false error. Only\n    the latest pass's outcome may set `phase` or remove the request. If\n    `add(_:)` throws, it removes the pending daily request too,\n"},{"oldText":"    `didReceive` sets the pending tap (E4). Both match on the category, so the\n    E8 test request and a test push from `simctl` with that category take the\n    same path.\n","newText":"    `didReceive` sets the pending tap (E4) when the action is the default\n    one (`UNNotificationDefaultActionIdentifier`). Both match on the\n    category, so the E8 test request and a test push from `simctl` with\n    that category take the same path.\n"},{"oldText":"    and sets `_reminder = State(initialValue:)` once in `init`; a default\n    would build a second instance whose `init` task and Mac observer would\n    run too.\n","newText":"    (a default would build a second instance whose `init` task and Mac\n    observer would run too, as `calendarEvents`' default plus DEBUG\n    overwrite does now, `DailyPlannerApp.swift:8, :42`). `init` uses a\n    local: `let service = EveningReminder()`, sets the delegate to\n    `service.forwarder`, then `_reminder = State(initialValue: service)`;\n    it never reads `reminder` inside `init`.\n"},{"oldText":"    once (`takePendingEveningSession() -> Bool` clears it) by the first\n    `RootView` that can act on it, and cleared (and logged as dropped) when\n    the app resigns active, so a tap nobody took never pulls you to Plan\n    hours later.\n","newText":"    once (`takePendingEveningSession() -> Bool` clears it) by the `RootView`\n    that E4's rule picks, and cleared (and logged as dropped) when the app\n    resigns active, so a tap nobody took never pulls you to Plan hours\n    later. The service observes the app-level\n    `willResignActiveNotification` (`UIApplication` / `NSApplication`)\n    itself, not a scene's phase: on iPad one scene going inactive mustn't\n    drop a tap the other window should take.\n  - The Mac safety net (E4) needs a window, which is a view concern, so the\n    App injects it: `openMainWindowIfNone: () -> Bool`, set in `init` to\n    `NewTaskCommands.openMainWindowIfNone()`. The service never imports\n    views or touches `HostWindow`, as `CalendarEventStore` doesn't.\n"},{"oldText":"- **E3: Who stores what.** Settings reads and writes both values through\n  `@AppStorage`, so previews keep their own suite, and calls\n  `reminder.reconcile()` after each change. The toggle shows\n  the status's toggle value. Turning it on when not asked yet awaits\n  `turnOn()` and stores `true` only if that returns `.granted`; when granted or\n  denied it stores `true` at once (denied shows the Blocked line; the system\n  won't prompt again). Turning it off stores `false`. `RootView` reads the stored evening start\n  through `@AppStorage` and copies it into `appliedEvening` at each\n  activation; `PlanView` gets `appliedEvening` from `RootView` (D4).\n","newText":"- **E3: Who stores what.** Settings reads and writes the evening start\n  through `@AppStorage`, so previews keep their own suite, and calls\n  `reminder.reconcile()` after each change. The reminder switch has one\n  writer, the service: Settings reads `eveningReminderOn` through\n  `@AppStorage` for display and calls `reminder.setOn(_:)` to change it,\n  so the turn-on, abandon and store rules live in one place (E2) and an\n  agent editing Settings can't store On beside the service. The toggle\n  shows the status's toggle value. `setOn(true)` when not asked yet runs\n  `turnOn()` and stores `true` after a current grant; when granted or\n  denied it stores `true` at once (denied shows the Blocked line; the\n  system won't prompt again). `setOn(false)` abandons a pending request,\n  then stores `false`. Without the service (previews), the toggle is\n  disabled. `RootView` reads the stored evening start\n  from `UserDefaults` when it applies it (activation, Settings closing, a\n  tap) and copies it into `appliedEvening`; `PlanView` gets\n  `appliedEvening` from `RootView` (D4).\n"},{"oldText":"    activation, and the first window to activate takes it, as the morning\n    gate's shared `morningGateDay` makes one window take the gate;\n","newText":"    activation;\n"},{"oldText":"    already active (a banner clicked while in front): on the Mac the window\n    that appears active (`@Environment(\\.appearsActive)`, as ⌘N's key-window\n    check learned) takes it; if no main window appears active (the Settings\n    window is key), the frontmost main window takes it and is raised\n    (`makeKeyAndOrderFront`, un-minimised); on iOS any;\n","newText":"    already active (a banner clicked while in front);\n"},{"oldText":"  The flag lives on the service, on both platforms. With several windows,\n  which one switches is arbitrary unless one is key, as for the gate.\n  - **Mac with no visible main window:** once the app is active and one\n    main-queue turn later (by then a launch or restored window's\n    `HostWindowReader` has attached), if the flag is still set and no main\n    window is visible or minimised (`HostWindow.windows`; the Settings window\n    doesn't count), the service calls `openMainWindow()`; the new window\n    takes the flag in `onAppear`. If that returns false, the flag is cleared. A launch\n    window that SwiftUI opens or restores is visible by then, so a cold\n    launch never gets a second window (the spike logs the order of\n    `didFinishLaunching`, `didBecomeActive` and `didReceive`). Shares\n    `NewTaskCommands`' `openMainWindow()`.\n","newText":"  Which `RootView` takes it at those three places:\n  - **iOS:** the first that checks, as the morning gate's shared\n    `morningGateDay` makes one window take the gate. With several iPad\n    windows, which one switches is arbitrary, as for the gate.\n  - **Mac:** one rule at all three: the tap's window is `NSApp.keyWindow`\n    if it's a main window, else the first of `NewTaskCommands.mainWindows`\n    (visible or minimised main windows, front to back, now shared); only\n    the `RootView` whose `host.window` is that window takes the flag. When\n    it wasn't key, it's raised (`makeKeyAndOrderFront`, un-minimised). Every\n    window hears `didBecomeActiveNotification`, so without the rule the\n    first observer, usually the oldest window, would take it.\n\n  The flag lives on the service, on both platforms.\n  - **Mac with no visible main window:** only for an app that was already\n    running (the service's first `didBecomeActive` came before\n    `didReceive`): if the flag is still set one main-queue turn after the\n    tap and `NewTaskCommands.mainWindows` is empty (closed windows linger\n    in `HostWindow.windows`, so that list alone isn't enough; the Settings\n    window doesn't count), the service calls its injected\n    `openMainWindowIfNone()`; the new window takes the flag in `onAppear`.\n    If that returns false, the flag is cleared and `reminder.tap dropped\n    reason=no-window` is logged. A tap that launched the app (`didReceive`\n    before the first `didBecomeActive`) never opens a window: SwiftUI opens\n    or restores the launch window, whose `HostWindowReader` may not have\n    attached one turn later, so counting windows then could open a second.\n    The spike logs the order of `didFinishLaunching`, `didBecomeActive` and\n    `didReceive`. `NewTaskCommands` shares `mainWindows` and\n    `openMainWindow()` (as `openMainWindowIfNone()`, which returns false\n    without opening when a main window exists).\n"},{"oldText":"  - `RootView.openEveningSession()` refreshes the clock, then sets the tab, P,\n    the applied standard day, `appliedEvening` and `sessionOpenedAt` (D3, D4,\n    E5), so it commutes with `activate()`.\n","newText":"  - `RootView.openEveningSession()` refreshes the clock, selects Plan and\n    assigns what `PlanActivation`'s `tap` event returns: P, the applied\n    standard day, `appliedEvening` and `sessionOpenedAt` (D3, D4, E5), so it\n    commutes with `activate()` and `applyEveningStart()`, which go through\n    the same function.\n"},{"oldText":"  methods are too, in their async forms. They read only the category\n  identifier, a `String`, and hop to the main actor with it: `didReceive`\n  with `await MainActor.run { service.receivedTap() }`, and `willPresent`\n  with `await MainActor.run { service.presentationOptions() }`, which reads\n  `planWindows` and returns `UNNotificationPresentationOptions` (Sendable).\n  Nothing reads `targetScene`, so no main-actor value crosses (R4).\n","newText":"  methods are too. It uses the completion-handler forms, not the async\n  ones: the async `didReceive` has finished off the main thread where the\n  system expects the main thread, and with the project's approachable\n  concurrency settings its executor isn't the one this plan would assume.\n  Each method reads only the category and action identifiers (`String`s),\n  then `Task { @MainActor in … }` calls the service and then the handler:\n  `didReceive` calls `service.receivedTap()` then `completionHandler()`;\n  `willPresent` calls `completionHandler(service.presentationOptions())`,\n  which reads `planWindows` and returns `UNNotificationPresentationOptions`\n  (Sendable). Nothing reads `targetScene`, so no main-actor value crosses\n  (R4). The spike runs an iOS cold-launch tap through this variant. Forum\n  reports conflict (the async forms running on the global executor, the\n  completion-handler forms hitting a dispatch-queue assertion under Swift\n  6), so if the spike asserts, switch to the async forms with\n  `await MainActor.run` and record why in \"Spike results\".\n"},{"oldText":"    reads the shifted time when the tap lands.\n","newText":"    reads the shifted time when the tap lands. Both offsets go into one\n    `DayClock`, built when either isn't zero (today a clock is built only\n    for a day offset, `DailyPlannerApp.swift:37-40`).\n"},{"oldText":"   │     Reminder ─ turnOn()? ─ @AppStorage eveningReminderOn ──► reconcile()\n","newText":"   │     Reminder ─ turnOn() ─ (service stores On after a current grant)\n   │                ─ off while asking: abandonRequest() ──► reconcile()\n   │     Settings closes ─► post .settingsClosed ─► every RootView\n"},{"oldText":"                    taken by RootView in activate() (first window to\n                    activate), onChange (app already active: the window that\n                    appears active, or the front main window when Settings\n                    is key), or onAppear; Mac with no visible main window:\n                    openMainWindow(); the iOS Settings sheet closes\n","newText":"                    taken by RootView in activate(), onChange (app\n                    already active) or onAppear: on iOS the first to check;\n                    on the Mac only the key main window, else the front\n                    visible or minimised one (raised); Mac app already\n                    running with no main window: openMainWindowIfNone();\n                    the iOS Settings sheet closes\n"},{"oldText":"                             planDay = appliedStandard = PlanDay.standard(now, evening)\n","newText":"                             PlanActivation(.tap): planDay = appliedStandard\n                               = PlanDay.standard(now, stored start),\n                             appliedEvening = stored start,\n"},{"oldText":"RootView ── activate() or Settings closed (settingsClosedCount)\n             ─► appliedEvening = stored start\n","newText":"RootView ── activate() or Settings closed (.settingsClosed notification)\n             ─► PlanActivation: appliedEvening = stored start (UserDefaults)\n"},{"oldText":"         ── Plan selected in an active window after the start\n                       ─► reminder.removeDelivered(), planWindows.insert(window)\n","newText":"         ── Plan selected in an active window (no time gate)\n                       ─► reminder.removeDelivered(), planWindows.insert(host)\n"},{"oldText":"| `Support/EveningReminderRequest.swift` | New: the wanted request, identifiers, text (D5, D9) |\n","newText":"| `Support/EveningReminderRequest.swift` | New: the wanted request, identifiers, text (D5, D9) |\n| `Support/EveningReminderMachine.swift` | New: the service's phase, request and reconcile transitions as a pure reducer (E1, E2) |\n| `Support/PlanActivation.swift` | New: `RootView`'s Plan state for activation, Settings closing and a tap, as a pure function (E1, E4) |\n"},{"oldText":"| `Models/PlanStep.swift` | `evening:`, `skippedAt:` and `sessionOpenedAt:` parameters (D1, E5) |\n","newText":"| `Models/PlanStep.swift` | `evening:`, `skippedAt:` and `sessionOpenedAt:` parameters (D1, E5); `isEvening` (`PlanStep.swift:34`) reads the evening start |\n"},{"oldText":"| `DailyPlannerApp.swift` | Creates the service, sets the delegate in `init`, refreshes it on activation, puts it in both scenes' environments; the DEBUG arguments (E8: `-eveningReminderTest`, `-eveningReminderReset`, `-clockOffsetMinutes`) |\n| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` |\n| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; `SettingsSheet` dismisses itself on a tap; previews for every D6 row: checking, not asked, asking (iOS and Mac), granted on and off, denied on and off, both turning-on failures, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |\n| `Views/RootView.swift` | `appliedEvening` set in `activate()`; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear`, the front main window when none is key on the Mac; `openEveningSession()`, `sessionOpenedAt`; `removeDelivered()` and `planWindows` when Plan is selected after the start; `appliedEvening` also when Settings closes (D3, D4, D5, E4, E5) |\n| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; previews pass the evening |\n| `Views/NewTaskCommands.swift` | `openMainWindow()` becomes shared, for the Mac safety net |\n| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift` | New (see Tests) |\n","newText":"| `DailyPlannerApp.swift` | Creates the service from a local in `init`, sets the delegate and the injected `openMainWindowIfNone`, refreshes it on activation, puts it in both scenes' environments, posts `.settingsClosed` when the Mac Settings window closes (`NSWindow.willCloseNotification` through a reader view in the `Settings` content); the DEBUG arguments (E8: `-eveningReminderTest`, `-eveningReminderReset`, `-clockOffsetMinutes`, combined with `-clockOffsetDays` in one `DayClock`) |\n| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` (`^import UserNotifications`, so a doc comment naming the center doesn't trip it) |\n| `Views/SettingsView.swift` | `EveningSettingsSection` first in General and in the sheet, reading the service as optional; turning the toggle off while asking abandons the request; `SettingsSheet` dismisses itself on a tap and posts `.settingsClosed` from its outer `NavigationStack`'s `onDisappear`; previews for every D6 row: checking, not asked, asking (iOS and Mac), granted on and off, denied on and off, both turning-on failures, scheduling failed, plus 21:30 at accessibility5 and iPhone SE width (D6, D7) |\n| `Views/RootView.swift` | `appliedEvening` (optional) and `sessionOpenedAt` assigned from `PlanActivation` in `activate()`, `applyEveningStart()` (on `.settingsClosed`) and `openEveningSession()`; the stored start read from `UserDefaults` when applied; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear` under E4's rule (on the Mac only the key main window, else the front one); `removeDelivered()` and `planWindows` (keyed on `host`) whenever Plan is selected in an active window, on selection change and activation (D3, D4, D5, E4, E5) |\n| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; the preview helper (`PlanView.swift:248-254`, its `hour:` and `PlanDay.standard(now:)`) passes the evening |\n| `Views/NewTaskCommands.swift` | `mainWindows` becomes shared (the tap's Mac window rule and the safety net), and `openMainWindowIfNone()` wraps `openMainWindow()` for the injected safety net |\n| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift`, `EveningReminderMachineTests.swift`, `PlanActivationTests.swift` | New (see Tests) |\n"},{"oldText":"- **`Views/RootView.swift`:** one `@AppStorage`, one optional environment\n  value, two `@State`s (`appliedEvening`, `sessionOpenedAt`), one `onChange`\n  (pending tap), one `onChange` of the selection, the pending-tap check in\n  `onAppear` (outside the Mac-only block) and in `activate()`, and the\n  `evening:` argument in `activate()`.\n","newText":"- **`Views/RootView.swift`:** one optional environment value, two\n  `@State`s (`appliedEvening`, `sessionOpenedAt`), one `onChange` (pending\n  tap), one `onChange` of the selection, one `onReceive`\n  (`.settingsClosed`), the pending-tap check in `onAppear` (outside the\n  Mac-only block) and in `activate()`, and `activate()` assigning\n  `PlanActivation`'s result instead of calling `PlanDay` directly.\n"},{"oldText":"- **`DailyPlannerApp.swift`:** one `@State`, two lines in `init`, one line in\n  the activation handler, one `.environment` per scene.\n","newText":"- **`DailyPlannerApp.swift`:** one `@State`, a few lines in `init` (the\n  local service, the delegate, the injected window opener, the combined\n  clock offsets), one line in the activation handler, one `.environment`\n  per scene, and the Settings window's close reader in the `Settings`\n  scene.\n"},{"oldText":"   On the iOS simulator, `xcrun simctl push` with the category reaches\n   `didReceive` from a cold launch. On both, log which thread the delegate\n   is called on (E6). Three outcomes, each with its action:\n","newText":"   Also on the Mac: that `NSWindow.willCloseNotification` for the Settings\n   window fires on the red button and ⌘W (D4). On the\n   iOS simulator, `xcrun simctl push` with the category (notifications\n   allowed first) reaches `didReceive` from a cold launch through the\n   completion-handler delegate (E6). On both, log which thread the\n   delegate is called on. Three outcomes, each with its action:\n"},{"oldText":"   `EveningReminderRequest`. `RootView` and `PlanView` pass the stored\n   evening start, which reads 18:00 until Settings writes it, and the\n   skip's instant. Add a pregate guard to `.gstack/pregate.json` that fails\n   when `DailyPlanner/Support` or `DailyPlanner/Models` imports\n   `UserNotifications` (`! grep -rlE 'import UserNotifications|UNUserNotificationCenter' DailyPlanner/Support DailyPlanner/Models`),\n","newText":"   `EveningReminderRequest`, `EveningReminderMachine`, `PlanActivation`.\n   `RootView` assigns `PlanActivation`'s result in `activate()` and\n   `PlanView` passes the stored evening start, which reads 18:00 until\n   Settings writes it, and the skip's instant. Add a pregate guard to\n   `.gstack/pregate.json` that fails when `DailyPlanner/Support` or\n   `DailyPlanner/Models` imports `UserNotifications`\n   (`! grep -rlE '^import UserNotifications' DailyPlanner/Support DailyPlanner/Models`),\n"},{"oldText":"   `sessionOpenedAt`, the Mac safety net with the shared `openMainWindow()`,\n   `planWindows`, removing delivered reminders when Plan is shown. Done when\n   an E8 tap lands on Plan from the background and from a cold launch.\n","newText":"   `sessionOpenedAt`, E4's Mac window rule and the safety net with the\n   shared `mainWindows` and `openMainWindowIfNone()`, `planWindows`,\n   removing delivered reminders when Plan is shown. Done when an E8 tap\n   lands on Plan from the background and from a cold launch, and on the\n   Mac in the front window with another app in front.\n"},{"oldText":"  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:10 is false.\n","newText":"  - `isEvening`: 21:29 is false, 21:30 is true, 23:59 is true, 00:00 and\n    00:10 are false.\n"},{"oldText":"    doesn't.\n- **Not hostless-testable, checked by hand:** the request guard, the\n  service moving `phase`, and the log lines (manual checks). A Support\n  reducer with an injected authorizer would make them testable; not done\n  here (taste: the status mapping already is).\n","newText":"    doesn't; a skip at the same instant as the tap does (\"not before\");\n    a tap at 23:50 and a skip at 00:10 the next day does (the skip is on\n    the new today and after the tap).\n- **`EveningReminderMachineTests`** (new; the transitions E2 describes):\n  - Turn on when not asked: `requesting` and a `request` effect; a grant\n    for the current generation stores On and wants a reconcile; a denial\n    leaves Off.\n  - **Abandon then grant** (the Mac): turning off while `requesting` goes\n    `idle`; the late grant updates access and never emits `storeOn`.\n  - **Unanswered prompt:** a status read of `notDetermined` keeps\n    `requesting`; turning off clears it; a new turn-on starts a new\n    generation and a new `request`.\n  - A second turn-on during the same request emits no second `request`.\n  - A determined status clears `requesting` and `turnOnFailed(.other)`,\n    not `.notAllowedForBuild`; a successful request clears that.\n  - **Serialized reconcile:** a reconcile wanted while one is in flight\n    runs once more after it; a failure from an older pass after a newer\n    success neither removes the request nor sets `scheduleFailed`; the\n    latest pass failing does both; the next success returns `idle`.\n  - Nothing is added or removed while access is `checking`.\n- **`PlanActivationTests`** (new; `RootView`'s three entry points):\n  - **Regression (#37's `activate()`):** with the default 18:00 start and\n    no tap, `activate` gives the P and applied standard day that\n    `RootView.activate()` gives now (`RootView.swift:80-88`): the first\n    activation takes the standard day; a hand pick survives an activation\n    whose standard day didn't change; a changed standard day replaces it;\n    P stays on today or tomorrow.\n  - Activation, Settings closing and a tap in every order give the same\n    P, applied standard day and applied evening for the same `now` and\n    stored start.\n  - A tap sets `sessionOpenedAt` and moves P off a hand-picked Today;\n    activation and Settings closing never touch `sessionOpenedAt`.\n  - Settings closing with a new start applies it; with the same start it\n    changes nothing (a hand pick survives).\n  - Before the first activation, a nil `appliedEvening` reads the stored\n    start.\n- **Not hostless-testable, checked by hand:** running the reducer's\n  effects against the notification center, the window rule, and the log\n  lines (manual checks). The transitions themselves are tested through\n  `EveningReminderMachine` and `PlanActivation`.\n"},{"oldText":"- Cold launch: kill the app, then\n","newText":"- Cold launch: with notifications allowed (`simctl push` delivers only to\n  an app that may show notifications), kill the app, then\n"},{"oldText":"  `\"category\": \"evening-reminder\"` in `aps`. A tap launches the app on Plan.\n","newText":"  `\"category\": \"evening-reminder\"` in `aps`. A tap launches the app on Plan.\n- With Today picked by hand in the evening, a tap moves Plan to Tomorrow\n  with today's review first (D3).\n"},{"oldText":"  Backlog, and disappears once Plan is shown after the evening start (D5).\n","newText":"  Backlog, and disappears once Plan is shown (D5), also the next morning.\n"},{"oldText":"- With the prompt banner closed unanswered, the toggle can be turned off,\n  and the next activation clears the asking line (E2).\n","newText":"- With the prompt banner closed unanswered, the asking line stays (the\n  request is still pending) and the toggle can be turned off, which clears\n  it (E2).\n"},{"oldText":"- With two windows and the app in front, the key window switches.\n","newText":"- With two windows and the app in front, the key window switches.\n- With two windows and another app in front, clicking the banner switches\n  the front window and leaves the one behind as it was (E4's Mac rule).\n- With the prompt banner unanswered, turning the toggle off clears the\n  asking line; allowing afterwards in Notification Center doesn't turn the\n  reminder back on.\n- Closing the Settings window (red button and ⌘W) after moving Starts\n  applies it to the main window at once (D4).\n"},{"oldText":"  window: the safety net opens one only when no main window is visible or\n  minimised one turn after activation, by when a launch window's reader has\n  attached (E4). Checked by hand.\n","newText":"  window: the safety net runs only for an app that was already running,\n  never for a tap that launched it, since a launch window's reader may not\n  have attached one turn later (E4). Checked by hand.\n"},{"oldText":"  applied standard day makes them commute (E4). Checked by hand on both\n  platforms.\n","newText":"  applied standard day makes them commute (E4); `PlanActivationTests`\n  check every order, and the wiring is checked by hand on both platforms.\n"},{"oldText":"- **R8: Which window switches** with several windows is arbitrary unless one\n  is key, as for the morning gate (E4). Accepted.\n","newText":"- **R8: Which window switches** with several iPad windows is arbitrary, as\n  for the morning gate (E4). Accepted. On the Mac the key-or-front rule\n  decides.\n"},{"oldText":"  on (by design), and the evening start should sync first (todo).\n","newText":"  on (by design), and the evening start should sync first (todo).\n- **R13: Settings closing on the Mac.** The Settings window is hidden, not\n  torn down, so `onDisappear` isn't reliable there; the plan uses\n  `NSWindow.willCloseNotification` for that window, which the spike\n  confirms (D4). If it fails, a new start applies at the next app switch.\n- **R14: Concurrent permission and scheduling calls.** The Mac prompt can\n  be abandoned and answered later, and `reconcile()` can be called several\n  times a second. Request generations and serialized reconcile passes keep\n  a late answer or a stale failure from overwriting newer state (E2); the\n  reducer's tests cover the orders.\n"},{"oldText":"`NotificationAccessTests` (the tests are `EveningReminderStatusTests`).\n","newText":"`NotificationAccessTests` (the tests are `EveningReminderStatusTests`);\n`settingsClosedCount` (Settings closing is a `.settingsClosed` post);\n`@Environment(\\.appearsActive)` for the Mac tap (E4's key-or-front rule);\nthe async delegate methods with `await MainActor.run` (E6 uses the\ncompletion-handler forms); removing delivered reminders only after the\nevening start (D5 has no time gate); the Mac safety net after a tap that\nlaunched the app; \"the next activation clears the asking line\".\n"}]} -->
```

<!-- autoplan-baseline-edits:eng {"sourceSha256":"c6c03312ade28518494524f3d956399d48ccf6b12de007fdb3e4f5dd9001b297","replacements":[{"oldText":"    21:00, but it's a second setting, and the reminder would then need to skip\n    days already reviewed, which needs the rolling schedule rejected in D5.\n","newText":"    21:00, but it's a second setting; and if the later reminder should also\n    stay quiet once the session is done, that needs the rolling schedule\n    rejected in D5 (two times with unconditional daily delivery don't).\n"},{"oldText":"  midnight. A stored value out of range (corrupt or hand-edited) reads as\n  18:00, as `TimelineHours` falls back to its default.\n","newText":"  midnight. The picker's setter (`EveningTime.init(date:calendar:)`) clamps\n  into 12:00…23:59 and never stores a value outside it, so a half-typed\n  Mac segment (\"2\" on the way to \"21\", or a 12-hour AM/PM segment) can't\n  snap the start to 18:00 and reschedule it there. A stored value out of\n  range (corrupt or hand-edited) reads as 18:00, as `TimelineHours` falls\n  back to its default.\n"},{"oldText":"    `Settings` scene's content (like `HostWindowReader`) finds its window,\n    and `NSWindow.willCloseNotification` for that window posts it. It calls\n","newText":"    `Settings` scene's content finds its window (its own type, not\n    `HostWindowReader`, so the Settings window never counts as a main\n    window for ⌘N or the tap), observes `NSWindow.willCloseNotification`\n    for that window once (deduplicated when Settings reopens), calls\n    `window.makeFirstResponder(nil)` so a half-typed time commits, and\n    posts on the next main-queue turn. It calls\n"},{"oldText":"    and use up `openedForNewTask`). `RootView` reads the stored start from\n","newText":"    and use up `openedForNewTask`). It does nothing when the stored start\n    equals `appliedEvening`, so opening Settings at 17:55 and closing it\n    at 18:05 without a change doesn't flip P mid-use. `RootView` reads the stored start from\n"},{"oldText":"- **D5: The reminder fires every day. It never skips.** Under D1, today can't\n  be reviewed before the reminder fires, so \"already reviewed\" can't happen.\n  A tomorrow that's already planned isn't a finished session either: today\n  still needs its review. So:\n","newText":"- **D5: The reminder fires every day. It never skips.** Daily delivery is\n  its own policy, not a consequence of D1: the reminder fires even on days\n  the session is already done. Under D1 that's rare, since today can't be\n  reviewed before the start, but it happens: you review after an 18:00\n  start and then move Starts to 21:30, or Focus delays delivery past your\n  review. Accepted: the tap then lands on a finished session, and the\n  reminder is removed once Plan is shown. A tomorrow that's already\n  planned isn't a finished session either: today still needs its review.\n  So:\n"},{"oldText":"    changes, and fires whether or not the app is running.\n  - **Removing delivered reminders:** when Plan is selected in an active\n    window, the session has been entered, so delivered reminders are\n    removed. Before today's start, any delivered reminder is from an earlier\n","newText":"    changes, and fires whether or not the app is running. Moving the start\n    later after it fired (21:00 fired, moved to 21:30 at 21:15) fires again\n    that evening. Accepted.\n  - **Removing delivered reminders:** when Plan is selected in a frontmost\n    window (iOS: its scene is active; Mac: the window is key or main and\n    not minimised), the session has been entered, so delivered reminders\n    are removed. A window left on Plan in the background, or minimised,\n    doesn't count. Before today's start, any delivered reminder is from an earlier\n"},{"oldText":"  - **In the foreground:** if Plan is already selected in an active window,\n","newText":"  - **In the foreground:** if Plan is already selected in a frontmost window,\n"},{"oldText":"    since you're already in the app. Tapping it opens the session.\n","newText":"    since you're already in the app. Tapping it opens the session.\n  - **A suppressed reminder still marks the start.** `DayClock.currentDate`\n    isn't observed, so Plan left open on Tomorrow across the start would\n    keep today out of review until some unrelated redraw, with the banner\n    suppressed too. So a suppressed arrival bumps the service's observable\n    `arrivals` count, which `PlanView` reads; Plan redraws and recomputes\n    `PlanStep` at once. P doesn't change (a hand-picked side stays, and a\n    skip keeps its rule): with P on Tomorrow, today's review shows; with P\n    on Today, nothing changes. With the reminder off there's no such event,\n    and review eligibility follows on the next redraw, as since #37.\n"},{"oldText":"    guaranteed.\n","newText":"    guaranteed. The range's times use the locale's format\n    (`TimelineHours.label(forMinute:)`, so \"12:00 PM to 11:59 PM\" in\n    en_US), as the picker does.\n"},{"oldText":"    - iPad with several windows: the window that activates first takes it,\n      the way the morning gate picks one; if the app was already active, any\n      window. Which one switches is arbitrary, as for the gate.\n","newText":"    - iPad with several windows: the first window whose own scene is active\n      takes it, the way the morning gate picks one; a window in the\n      background never does. Which foreground window switches is arbitrary,\n      as for the gate.\n"},{"oldText":"    - Mac with no visible main window, app already running: one opens and\n      takes it. A tap that launched the app never opens one (SwiftUI opens\n      or restores the launch window).\n","newText":"    - Mac with no visible main window, once a main window has attached since\n      launch: one opens and takes it. Before that (a tap that launched the\n      app) none opens: SwiftUI opens or restores the launch window, which\n      takes the tap when it attaches.\n"},{"oldText":"    State: `phase`, the request generation, the reconcile generation and\n    whether a reconcile is in flight or wanted again. Events in:\n    `turnOnTapped(access:)`, `turnOffTapped`, `requestFinished(generation:,\n    result:)`, `statusRead(access:)`, `reconcileWanted`,\n    `reconcileFinished(generation:, error:)`. Effects out: `request`,\n    `storeOn`, `add`, `remove`, `log(…)`. The service runs the effects\n    against the notification center and feeds the results back.\n","newText":"    State: `access`, `request` and `schedule` (E2: two independent states,\n    so a scheduling outcome never clears an asking or failed request and a\n    status read never clears a scheduling failure), the request generation\n    (bumped only by an abandon), the latest status read started and the\n    one a request's completion invalidates, and whether a reconcile pass is\n    in flight and whether another is wanted. Events in:\n    `turnOnTapped(access:)`, `turnOffTapped`,\n    `requestFinished(generation:, result:)`, `readStarted(id:)`,\n    `statusRead(id:, access:)`,\n    `reconcileWanted`, `reconcileFinished(error:)`. Effects out: `request`,\n    `store(isOn:)`, `reconcile`, `log(…)`. The service runs the effects\n    against the notification center and feeds the results back;\n    `reconcile` reads the two keys and `wanted(…)` when it runs, and\n    `checking` short-circuits in the reducer. Ordering rules: a\n    `statusRead(.granted)` while `requesting` (current generation) counts\n    as the grant: it stores On, wants a reconcile and goes `idle`, and the\n    later `requestFinished` for that generation does nothing (on iOS the\n    alert's dismissal reactivates the app, and that status read can land\n    before the request's completion); a `statusRead(.denied)` while\n    `requesting` goes `idle` without storing. A status read is ignored\n    unless it's the latest one started and started after the last request\n    finished, so an older `denied` landing after a newer grant (the first\n    read and an activation's read overlap) can't undo the opt-in.\n    Reconcile passes are strictly\n    serial, so a pass's outcome is ignored when another pass is wanted;\n    the rerun decides.\n"},{"oldText":"    three entry points.\n","newText":"    three entry points.\n  - New `Support/TapWindow.swift`: the Mac tap's window rule as\n    `TapWindow.pick(key:mainWindows:) -> Window?`, generic over\n    `Window: Equatable` like `NewTaskRoute`: the key window if it's a main\n    window, else the first of `mainWindows` (front to back, visible or\n    minimised), else nil.\n"},{"oldText":"    of `access`, `isOn`, `phase` and the platform: the toggle's value and\n","newText":"    of `access`, `isOn`, `request`, `schedule` and the platform: the toggle's value and\n"},{"oldText":"    several apply, the first wins: asking, then turning on failed, then\n    denied, then scheduling failed, then granted.\n","newText":"    several apply, the first wins: checking, then asking, then turning on\n    failed, then denied, then scheduling failed, then granted.\n"},{"oldText":"    `RootView` calls it when Plan is selected in an active window (D5, no\n    time gate).\n","newText":"    `EveningSessionHandling` calls it when Plan is selected in a frontmost\n    window (D5, no time gate).\n"},{"oldText":"    `RootView`s where Plan is selected and the window is active, keyed on\n    `ObjectIdentifier(host)` (one `HostWindow` per `RootView`, so the key\n    exists before the window does and is never reused while the view\n    lives). `RootView` inserts it whenever Plan is selected while active, on\n    a selection change and on every activation (the set is emptied when the\n    app resigns active, so an app switch with Plan still selected must put\n    it back), and removes it on another tab and on `onDisappear`. No time\n    gate: Plan opened at 21:00 with a 21:30 start still suppresses the\n    banner. `willPresent` suppresses only while the set isn't empty, so one\n","newText":"    `RootView`s where Plan is selected and the window is frontmost, keyed\n    on `ObjectIdentifier(host)` (one `HostWindow` per `RootView`, so the\n    key exists before the window does and is never reused while the view\n    lives). Frontmost: on iOS the `RootView`'s own `scenePhase` is\n    `.active` (an iPad scene in the background leaves the set); on the Mac\n    `host.window` is key or main and not minimised (`didBecomeKey` /\n    `didResignKey` / `didMiniaturize` for that window). `RootView` inserts\n    it whenever Plan is selected while frontmost, on a selection change, on\n    every activation and when its window becomes key (the set is emptied\n    when the app resigns active, so an app switch with Plan still selected\n    must put it back), and removes it on another tab, when it stops being\n    frontmost and on `onDisappear`. No time gate: Plan opened at 21:00 with\n    a 21:30 start still suppresses the banner. `willPresent` suppresses only while the set isn't empty, so one\n"},{"oldText":"  - `phase`: one observable enum instead of separate flags: `idle`,\n    `requesting`, `turnOnFailed(TurnOnFailure)` (`.notAllowedForBuild` for\n    `UNError.notificationsNotAllowed`, else `.other(domain:code:)`), and\n    `scheduleFailed(domain:code:)`. Its transitions are\n    `EveningReminderMachine`'s (E1). `refresh()` returns\n    `turnOnFailed(.other)` and `requesting` to `idle` once it reads a\n","newText":"  - Two observable enums, because permission requests and scheduling run\n    independently (an unanswered Mac prompt can sit while you edit Starts\n    and a reconcile runs): `request`: `idle`, `requesting`,\n    `turnOnFailed(TurnOnFailure)` (`.notAllowedForBuild` for\n    `UNError.notificationsNotAllowed`, else `.other(domain:code:)`); and\n    `schedule`: `ok`, `scheduleFailed(domain:code:)`. Only the request\n    events change `request`, and only reconcile outcomes change `schedule`.\n    Their transitions are `EveningReminderMachine`'s (E1). `refresh()`\n    returns `turnOnFailed(.other)` and `requesting` to `idle` once it reads a\n"},{"oldText":"    While the prompt is up, `phase` is `requesting`; a second toggle On\n","newText":"    While the prompt is up, `request` is `requesting`; a second toggle On\n"},{"oldText":"    `localizedDescription`), re-reads `access`, and sets `phase` to\n","newText":"    `localizedDescription`), re-reads `access`, and sets `request` to\n"},{"oldText":"    where the prompt is a banner) sets `phase` to `idle` and bumps the\n","newText":"    where the prompt is a banner) sets `request` to `idle` and bumps the\n"},{"oldText":"    first read, on activation and after every Settings change. It doesn't read\n    the pending requests first: re-adding the same repeating request changes\n    nothing. Calls are serialized: one pass in flight at a time, and a call\n","newText":"    first read, on activation and after every Settings change. It reads the\n    pending requests first and skips an identical add, so an activation in\n    the trigger's second can't race delivery and \"Scheduled daily.\" means a\n    request is really pending. Calls are serialized: one pass in flight at a time, and a call\n"},{"oldText":"    succeeded would remove the valid request and show a false error. Only\n    the latest pass's outcome may set `phase` or remove the request. If\n","newText":"    succeeded would remove the valid request and show a false error. A\n    pass's outcome is ignored when another pass is wanted. If\n"},{"oldText":"    `phase` to `scheduleFailed`, which Settings shows as the status line\n","newText":"    `schedule` to `scheduleFailed`, which Settings shows as the status line\n"},{"oldText":"    successful `reconcile()` returns `phase` to `idle`. No failure is silent.\n","newText":"    successful `reconcile()` returns `schedule` to `ok`. No failure is silent.\n"},{"oldText":"    phase:)`, for previews, like `CalendarEventStore(fixedEvents:)`. The\n","newText":"    request:schedule:)`, for previews, like `CalendarEventStore(fixedEvents:)`. The\n"},{"oldText":"  - in `onAppear`, for a window that appears after the tap.\n","newText":"  - in `onAppear`, for a window that appears after the tap;\n  - on the Mac, when its `HostWindowReader` attaches to a window and when\n    that window becomes key (`NSWindow.didBecomeKeyNotification` for\n    `host.window`): a tap that launched the app can land before any\n    `HostWindowReader` has a window, after the last `activate()`, so none\n    of the first three fires again. The reader's view becomes a small\n    subclass that reports `viewDidMoveToWindow` (`didMoveToWindow` on iOS)\n    to its `HostWindow`, which also records that a main window has\n    attached since launch. A tap still waiting logs\n    `reminder.tap waiting reason=no-attached-window`.\n"},{"oldText":"  Which `RootView` takes it at those three places:\n  - **iOS:** the first that checks, as the morning gate's shared\n    `morningGateDay` makes one window take the gate. With several iPad\n    windows, which one switches is arbitrary, as for the gate.\n  - **Mac:** one rule at all three: the tap's window is `NSApp.keyWindow`\n    if it's a main window, else the first of `NewTaskCommands.mainWindows`\n    (visible or minimised main windows, front to back, now shared); only\n","newText":"  Which `RootView` takes it at those places:\n  - **iOS:** the first that checks while its own `scenePhase` is\n    `.active`, as the morning gate's shared `morningGateDay` makes one\n    window take the gate. A retained iPad scene in the background never\n    takes it. With several foreground iPad windows, which one switches is\n    arbitrary, as for the gate.\n  - **Mac:** one rule at all of them, `TapWindow.pick(key: NSApp.keyWindow,\n    mainWindows: NewTaskCommands.mainWindows)` (visible or minimised main\n    windows, front to back, now shared); only\n"},{"oldText":"  - **Mac with no visible main window:** only for an app that was already\n    running (the service's first `didBecomeActive` came before\n    `didReceive`): if the flag is still set one main-queue turn after the\n    tap and `NewTaskCommands.mainWindows` is empty (closed windows linger\n","newText":"  - **Mac with no visible main window:** only once a main window has\n    attached since launch (`HostWindow.hasAttachedSinceLaunch`, explicit\n    window readiness rather than the order of `didBecomeActive` and\n    `didReceive`, which doesn't say whether a notification launched the\n    process): if the flag is still set one main-queue turn after the tap\n    and `NewTaskCommands.mainWindows` is empty (closed windows linger\n"},{"oldText":"    reason=no-window` is logged. A tap that launched the app (`didReceive`\n    before the first `didBecomeActive`) never opens a window: SwiftUI opens\n    or restores the launch window, whose `HostWindowReader` may not have\n    attached one turn later, so counting windows then could open a second.\n","newText":"    reason=no-window` is logged. Before any main window has attached (a\n    tap that launched the app) it never opens a window: SwiftUI opens or\n    restores the launch window, and the tap is taken when its reader\n    attaches, so counting windows then could open a second.\n"},{"oldText":"    visible at once. Sheets that hold input (a task's detail, the estimate\n","newText":"    visible at once. On iPad every window's sheet closes, also in a window\n    that didn't take the tap. Accepted. Sheets that hold input (a task's detail, the estimate\n"},{"oldText":"    the same function.\n","newText":"    the same function.\n- **E4a: `RootView` stays small.** The tap's take points, the Mac window\n  rule, `planWindows` bookkeeping, `removeDelivered()` and `.settingsClosed`\n  live in one view modifier, `Views/EveningSessionHandling.swift`\n  (`.eveningSessionHandling(selection:planDay:appliedStandard:appliedEvening:sessionOpenedAt:host:)`),\n  so `RootView`, which the parallel batches also touch (R9), gains one\n  line. Its body reads only `reminder?.pendingEveningSession` from the\n  service, never `request`, `schedule` or `access`, so a Settings change doesn't redraw\n  the TabView.\n"},{"oldText":"  (R4). The spike runs an iOS cold-launch tap through this variant. Forum\n","newText":"  (R4). If the SDK doesn't import the completion handlers as `@Sendable`,\n  capturing them in the task is a sending error, and\n  `UNNotificationSettings` isn't Sendable across isolation: the file uses\n  `@preconcurrency import UserNotifications` and maps settings to\n  `NotificationAccess` inside a `@Sendable` callback, as\n  `CalendarEventStore.requestAccessIfNeeded` does, before reaching for the\n  async forms. The spike runs an iOS cold-launch tap through this variant. Forum\n"},{"oldText":"                    taken by RootView in activate(), onChange (app\n                    already active) or onAppear: on iOS the first to check;\n                    on the Mac only the key main window, else the front\n                    visible or minimised one (raised); Mac app already\n                    running with no main window: openMainWindowIfNone();\n","newText":"                    taken (EveningSessionHandling) in activate(), onChange\n                    (app already active), onAppear, and on the Mac when the\n                    reader attaches or the window becomes key: on iOS the\n                    first foreground scene; on the Mac TapWindow.pick (key\n                    main window, else the front one, raised); after a main\n                    window has attached, none visible: openMainWindowIfNone();\n"},{"oldText":"         ── Plan selected in an active window (no time gate)\n                       ─► reminder.removeDelivered(), planWindows.insert(host)\n","newText":"         ── Plan selected in a frontmost window (no time gate)\n                       ─► reminder.removeDelivered(), planWindows.insert(host)\nreminder suppressed (Plan frontmost) ─► arrivals += 1 ─► PlanView redraws\n"},{"oldText":"| `Support/EveningReminderMachine.swift` | New: the service's phase, request and reconcile transitions as a pure reducer (E1, E2) |\n| `Support/PlanActivation.swift` | New: `RootView`'s Plan state for activation, Settings closing and a tap, as a pure function (E1, E4) |\n","newText":"| `Support/EveningReminderMachine.swift` | New: the service's request, status-read and reconcile transitions as a pure reducer (E1, E2) |\n| `Support/PlanActivation.swift` | New: `RootView`'s Plan state for activation, Settings closing and a tap, as a pure function (E1, E4) |\n| `Support/TapWindow.swift` | New: the Mac tap's window rule, generic and tested (E1, E4) |\n| `Views/EveningSessionHandling.swift` | New: the view modifier holding the tap, `planWindows` and `.settingsClosed` handling (E4a) |\n"},{"oldText":"| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` (`^import UserNotifications`, so a doc comment naming the center doesn't trip it) |\n","newText":"| `.gstack/pregate.json` | A guard that Support and Models don't import `UserNotifications` (matching import lines only, including `@preconcurrency import` and `import struct …`, so a doc comment naming the center doesn't trip it) |\n"},{"oldText":"| `Views/RootView.swift` | `appliedEvening` (optional) and `sessionOpenedAt` assigned from `PlanActivation` in `activate()`, `applyEveningStart()` (on `.settingsClosed`) and `openEveningSession()`; the stored start read from `UserDefaults` when applied; the optional service; takes the pending tap in `activate()`, `onChange` and `onAppear` under E4's rule (on the Mac only the key main window, else the front one); `removeDelivered()` and `planWindows` (keyed on `host`) whenever Plan is selected in an active window, on selection change and activation (D3, D4, D5, E4, E5) |\n| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; the preview helper (`PlanView.swift:248-254`, its `hour:` and `PlanDay.standard(now:)`) passes the evening |\n","newText":"| `Views/RootView.swift` | `appliedEvening` (optional) and `sessionOpenedAt` assigned from `PlanActivation` in `activate()`; the stored start read from `UserDefaults` when applied; one `.eveningSessionHandling(…)` line, which holds `applyEveningStart()`, `openEveningSession()`, the tap's take points, `planWindows` and `removeDelivered()` (E4a); the optional service, read only for `pendingEveningSession` (D3, D4, D5, E4, E5) |\n| `Views/PlanView.swift` | Takes `appliedEvening` and `sessionOpenedAt` from `RootView` and passes them with `skippedAt` to `PlanStep`; reads the service's `arrivals` (optional) so a suppressed reminder redraws it (D5, PR 2); the preview helper (`PlanView.swift:248-254`, its `hour:` and `PlanDay.standard(now:)`) passes the evening |\n| `Views/HostWindow.swift` | The reader's view reports attaching to a window; `HostWindow` records the first attachment since launch (E4) |\n"},{"oldText":"| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift`, `EveningReminderMachineTests.swift`, `PlanActivationTests.swift` | New (see Tests) |\n","newText":"| `DailyPlannerTests/EveningTimeTests.swift`, `EveningReminderStatusTests.swift`, `EveningReminderRequestTests.swift`, `EveningReminderMachineTests.swift`, `PlanActivationTests.swift`, `TapWindowTests.swift` | New (see Tests) |\n"},{"oldText":"- **`Views/RootView.swift`:** one optional environment value, two\n  `@State`s (`appliedEvening`, `sessionOpenedAt`), one `onChange` (pending\n  tap), one `onChange` of the selection, one `onReceive`\n  (`.settingsClosed`), the pending-tap check in `onAppear` (outside the\n  Mac-only block) and in `activate()`, and `activate()` assigning\n  `PlanActivation`'s result instead of calling `PlanDay` directly.\n","newText":"- **`Views/RootView.swift`:** two `@State`s (`appliedEvening`,\n  `sessionOpenedAt`), `activate()` assigning `PlanActivation`'s result\n  instead of calling `PlanDay` directly, and one `.eveningSessionHandling(…)`\n  line; the tap, `planWindows` and `.settingsClosed` handling live in the\n  new `EveningSessionHandling.swift` (E4a).\n"},{"oldText":"   `PlanView` passes `appliedEvening` and the skip's instant. The DEBUG\n","newText":"   `PlanView` passes `appliedEvening` and the skip's instant. PR 1 puts\n   `.settingsClosed` and `applyEveningStart()` in `EveningSessionHandling`\n   (E4a) from the start. The DEBUG\n"},{"oldText":"5. **Support and tests, test first.** `NotificationAccess`,\n","newText":"5. **Support and tests, test first.** `NotificationAccess`, `TapWindow`,\n"},{"oldText":"   (`! grep -rlE '^import UserNotifications' DailyPlanner/Support DailyPlanner/Models`),\n","newText":"   (`! grep -rlE '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import([[:space:]]+(struct|class|enum|protocol|func|var|let|typealias))?[[:space:]]+UserNotifications' DailyPlanner/Support DailyPlanner/Models`,\n   which also catches `@preconcurrency import` and `import struct …`),\n"},{"oldText":"8. **The tap.** The pending tap in `RootView`, `openEveningSession()` and\n","newText":"8. **The tap.** The pending tap in `EveningSessionHandling` (E4a), `openEveningSession()` and\n"},{"oldText":"    00:10 are false.\n    The same 21:29/21:30 pair holds on 29 March and 25 October 2026 (DST\n    days), which an elapsed-seconds implementation would get wrong.\n","newText":"    00:10 are false. The same 21:29/21:30 pair holds on 29 March and\n    25 October 2026 (DST days), which an elapsed-seconds implementation\n    would get wrong.\n  - `init(date:)` clamps: 02:30 gives 12:00 and 23:59 stays, never 18:00.\n"},{"oldText":"    the new today and after the tap).\n","newText":"    the new today and after the tap; the `step(planDay:hour:)` helper\n    gains a `today:` offset, since it hard-codes `startOfDay(0)`).\n"},{"oldText":"    leaves Off.\n","newText":"    leaves Off.\n  - Turn on when granted: `store(isOn: true)` and a reconcile, no\n    `request`; when denied: `store(isOn: true)`, no `request`; while\n    `checking`: ignored. Turn off while idle: `store(isOn: false)` and a\n    reconcile.\n  - **The iOS race:** turn on → `statusRead(.granted)` →\n    `requestFinished(gen, .granted)` stores On exactly once; the same order\n    with denied stores nothing; `requestFinished(.granted)` →\n    `statusRead(.granted)` stores no second time.\n  - `requestFinished(.failed(.notAllowedForBuild))` and `.failed(.other)`\n    give their own `turnOnFailed` cases.\n  - **Independent states:** during an unanswered prompt, a Starts edit's\n    reconcile (success or failure) and an activation's `notDetermined`\n    read leave `request` at `requesting`; a request failure leaves\n    `schedule` as it was.\n  - **Stale reads:** two reads started, the newer finishing `granted`\n    first and the older `denied` after it: access stays `granted` and\n    nothing is removed; a read started before a request finished is\n    ignored after it.\n"},{"oldText":"    `idle`; the late grant updates access and never emits `storeOn`.\n","newText":"    `idle`; the late grant updates access and never emits\n    `store(isOn: true)`.\n"},{"oldText":"    runs once more after it; a failure from an older pass after a newer\n    success neither removes the request nor sets `scheduleFailed`; the\n    latest pass failing does both; the next success returns `idle`.\n","newText":"    runs once more after it; a pass failing while another is wanted\n    neither removes the request nor sets `scheduleFailed`; the last pass\n    failing does both; the next success returns `schedule` to `ok`.\n"},{"oldText":"    changes nothing (a hand pick survives).\n","newText":"    changes nothing (a hand pick survives), also when the evening start\n    passed while Settings was open (opened 17:55, closed 18:05).\n"},{"oldText":"    start.\n","newText":"    start.\n- **`TapWindowTests`** (new): the key window is a main window → it; the\n  key window is Settings (not a main window) → the front main window; only\n  minimised windows → the front one; none → nil.\n"},{"oldText":"  effects against the notification center, the window rule, and the log\n  lines (manual checks). The transitions themselves are tested through\n","newText":"  effects against the notification center, the window observers, and the\n  log lines (manual checks). The transitions themselves are tested through\n"},{"oldText":"  failed (On, its line). Precedence: asking beats everything; turning on\n  failed beats denied; denied beats scheduling failed; scheduling failed\n","newText":"  failed (On, its line). Precedence: checking beats everything, then\n  asking; turning on failed beats denied; denied beats scheduling failed; scheduling failed\n"},{"oldText":"On the Mac, build with a scratch bundle id so permission and defaults don't\ntouch the real app (`xcodebuild build -scheme DailyPlanner -destination\n","newText":"On the Mac, quit any running scratch instance first (`open -n` starts a\nsecond one, and two delegates compete for the tap). Build with a scratch\nbundle id so permission and defaults don't touch the real app (`xcodebuild build -scheme DailyPlanner -destination\n"},{"oldText":"**iPad simulator:** two windows side by side; a tap switches only one.\n","newText":"**iPad simulator:** two windows side by side; a tap switches only one.\nWith one window in the background (Stage Manager or App Switcher) and one\nin front, a tap switches the front one, and a background window left on\nPlan doesn't suppress the banner.\n\n- With the reminder on and Plan open on Tomorrow (picked by hand) across\n  the start, the banner is suppressed and today's review appears at the\n  start without leaving the window (D5); on Today, nothing changes.\n"},{"oldText":"- Closing the Settings window (red button and ⌘W) after moving Starts\n  applies it to the main window at once (D4).\n","newText":"- Closing the Settings window (red button and ⌘W) right after typing a new\n  Starts time, without leaving the field, applies it to the main window at\n  once (D4).\n- Typing \"2130\" into the Starts field, in a 24-hour and a 12-hour locale,\n  ends at 21:30 without passing through 18:00 (D2's clamping). If the\n  picker's `in:` range rejects partial input on the Mac, drop `in:` there\n  and rely on the clamping setter.\n- With two windows, one left on Plan and minimised and the other on\n  Today in front, the reminder shows as a banner (no suppression), and a\n  Backlog visit leaves it in Notification Center.\n- Cold launch from a banner click (E8 with 30 s, quit, click): the launch\n  window takes the tap even when it attaches late; Console shows\n  `reminder.tap taken` (or `waiting` before it).\n"},{"oldText":"  on ad-hoc signing are mixed. The spike (step 1) checks this before anything\n","newText":"  on ad-hoc signing are mixed. The spike (step 4) checks this before anything\n"},{"oldText":"  exists. The pending flag, taken in `activate()`, `onChange` and\n  `onAppear`, covers it. On the Mac, a cold launch must not open a second\n  window: the safety net runs only for an app that was already running,\n  never for a tap that launched it, since a launch window's reader may not\n  have attached one turn later (E4). Checked by hand.\n","newText":"  exists. The pending flag, taken in `activate()`, `onChange`,\n  `onAppear` and (Mac) when the reader attaches or the window becomes\n  key, covers it. On the Mac, a cold launch must not open a second\n  window: the safety net runs only once a main window has attached since\n  launch, and a launching tap is taken when the launch window's reader\n  attaches (E4). Checked by hand.\n"},{"oldText":"  only the category, so nothing main-actor crosses. The spike confirms the\n","newText":"  only the category and action identifiers, so nothing main-actor crosses. The spike confirms the\n"},{"oldText":"  on (by design), and the evening start should sync first (todo).\n","newText":"  on (by design), and the evening start should sync first (todo).\n- **R12: Rolling back leaves the reminder firing.** The repeating request\n  lives in the system, not the app, so reverting this PR keeps it firing\n  with nothing to turn it off but System Settings. Rollback: turn Reminder\n  off before installing the reverted build, or keep one line in the revert\n  that removes the `\"evening-reminder\"` request at launch.\n"},{"oldText":"  times a second. Request generations and serialized reconcile passes keep\n  a late answer or a stale failure from overwriting newer state (E2); the\n  reducer's tests cover the orders.\n- **R12: Rolling back leaves the reminder firing.** The repeating request\n  lives in the system, not the app, so reverting this PR keeps it firing\n  with nothing to turn it off but System Settings. Rollback: turn Reminder\n  off before installing the reverted build, or keep one line in the revert\n  that removes the `\"evening-reminder\"` request at launch.\n\n","newText":"  times a second. Separate `request` and `schedule` states, request\n  generations, status-read ids and serial reconcile passes keep a late\n  answer, a stale read or a stale failure from overwriting newer state\n  (E1, E2); the reducer's tests cover the orders.\n"}]} -->

<!-- autoplan-accepted:eng -->
- Constraints: the gate's key at `RootView.swift:27`, `openPlanIfGateIsDue` at `:93-106`; ⌘N uses `NSApp.keyWindow` and the private `mainWindows` filter; a Mac launch calls `activate()` twice, so anything taken there is one-shot.
- D4: Settings closing posts `.settingsClosed` (iOS: `onDisappear` on `SettingsSheet`'s outer `NavigationStack`; Mac: `NSWindow.willCloseNotification` for the Settings window through a reader view); every `RootView` calls `applyEveningStart()`, never `activate()`; `RootView` reads the start from `UserDefaults` when applying (no `@AppStorage`); `appliedEvening` is optional and reads the stored start before the first activation. Manual: Mac red button and ⌘W apply the start.
- D5: delivered reminders are removed whenever Plan is selected in an active window, with no evening-start gate. Manual: the cue goes once Plan is shown, also the next morning.
- D10/E4 (replaces the `appearsActive` rule): on the Mac one rule at `activate()`, `onChange` and `onAppear`: the key main window, else the first of `NewTaskCommands.mainWindows`, raised; only that `RootView` takes the flag. iOS: the first to check. The safety net runs only for an app already running (first `didBecomeActive` before `didReceive`), checks the shared `mainWindows`, and calls an injected `openMainWindowIfNone()`; a launching tap never opens a window. Manual: two Mac windows with another app in front, the front one switches.
- E1: `NotificationAccess` maps `.authorized` and `.provisional` (and iOS `.ephemeral`) to `granted`. New `Support/EveningReminderMachine.swift` (phase, request and reconcile generations; events in, effects out) and `Support/PlanActivation.swift` (activate, settingsClosed, tap → planDay, appliedStandard, appliedEvening, sessionOpenedAt).
- E2: `turnOn()` requests carry a generation; the service stores `eveningReminderOn = true` only for a current grant; `abandonRequest()` (toggle off while asking) goes `idle`, bumps the generation, and a late answer only updates access; a new turn-on after an abandon starts a fresh request; an unanswered Mac prompt keeps `requesting`; `refresh()` clears `turnOnFailed(.other)` but keeps `.notAllowedForBuild` until relaunch or success. `reconcile()` passes are serialized with one rerun flag; only the latest pass sets `phase` or removes. `planWindows` is `@ObservationIgnored`, keyed on `ObjectIdentifier(host)`, inserted on every activation and selection change while Plan is selected, no time gate. The pending tap clears on app-level `willResignActiveNotification`. `didReceive` acts only on the default action. `init` uses a local `let service`. The service owns all writes of `eveningReminderOn` (`setOn(_:)`).
- E6: completion-handler delegate methods with `Task { @MainActor in … }`; the spike runs an iOS cold-launch tap through them; if it asserts, the async forms with `await MainActor.run`, recorded in Spike results.
- E8: `-clockOffsetMinutes` and `-clockOffsetDays` build one `DayClock` when either isn't zero.
- Steps: the spike also checks the Mac Settings window's `willClose` and the iOS cold-launch tap through the chosen delegate variant; step 2 adds the two reducers; the pregate guard greps `^import UserNotifications`.
- Tests: `EveningTimeTests` add 00:00; `PlanStepTests` add a skip at the tap's instant (counts) and a tap at 23:50 with a skip at 00:10 the next day (counts); new `EveningReminderMachineTests` (grant, deny, abandon then late grant, unanswered prompt, second turn-on, status clearing, serialized reconcile with a stale failure, nothing while checking) and `PlanActivationTests` (the #37 regression contract, every order commutes, a tap sets `sessionOpenedAt` and moves P off a hand pick, Settings closing with an unchanged start keeps a hand pick, nil `appliedEvening`).
- Manual: cold-launch `simctl push` needs notifications allowed; a tap moves P off a hand-picked Today; an unanswered Mac prompt keeps the asking line until the toggle is turned off, and a later Allow doesn't turn the reminder on.
- Risks: R2 (no safety net after a launching tap), R13 (Mac Settings close detection), R14 (concurrent permission and scheduling calls).
- (Run 2, UC2) Two PRs: PR 1 the evening start (`EveningTime`, `PlanDay`/`PlanStep` evening and `skippedAt`, `PlanActivation` activate/settingsClosed, `RootView`/`PlanView`, the Starts row, `.settingsClosed` and the Mac close reader, `-clockOffsetMinutes`, SPEC Step 2 and part of Settings, ADR, CONTEXT); PR 2 the reminder (spike first, then the rest). Q1–Q4 recorded as answered. Manual: PR 1's checks are the Starts ones.
- (Run 2) `request` (`idle`, `requesting`, `turnOnFailed`) and `schedule` (`ok`, `scheduleFailed`) replace `phase`; only their own events change them. Status reads carry ids and are ignored unless latest and started after the last request finished. A granted read while requesting counts as the grant, once. Reconcile passes are strictly serial (an outcome is ignored when another pass is wanted; no reconcile generation); effects `request`, `store(isOn:)`, `reconcile`, `log`; `checking` first in the status precedence. Tests: the common turn-on/off paths, the iOS race orders, independent states during an unanswered prompt, stale reads, failure kinds.
- (Run 2) Mac tap: taken also when the reader attaches to a window and when the window becomes key; `TapWindow.pick` (Support, tested: key main, Settings key → front, minimised only, none) decides; the safety net waits for `HostWindow.hasAttachedSinceLaunch`; `reminder.tap waiting` logged. iOS: only a scene whose own phase is active takes the tap. `planWindows` counts frontmost windows only (scene active; key or main and not minimised), also for `removeDelivered()`.
- (Run 2) Mac Settings close: own reader type, observer deduplicated, `makeFirstResponder(nil)`, post next turn; `settingsClosed` is a no-op when the start equals `appliedEvening` (test: opened 17:55, closed 18:05, unchanged). The picker setter clamps into 12:00–23:59 (test: 02:30 → 12:00). Manual: ⌘W mid-typing; typing "2130" in 24- and 12-hour locales.
- (Run 2) D5: daily delivery is its own policy (repeat cases accepted); a suppressed arrival bumps `arrivals`, which `PlanView` reads to recompute without moving P. Manual: Plan on Tomorrow across the start shows review without a banner. `reconcile()` reads pending requests and skips an identical add. Footer times in the locale's format. `EveningSessionHandling` modifier holds the tap, `planWindows` and `.settingsClosed`. E6 names `@preconcurrency import` and `@Sendable` mapping. Pregate regex catches `@preconcurrency import`. `PlanStepTests` helper gains a `today:` offset.
<!-- /autoplan-accepted:eng -->

<!-- AUTONOMOUS DECISION LOG -->
## Decision Audit Trail

| # | Phase | Decision | Classification | Principle | Rationale | Rejected |
|---|-------|----------|----------------|-----------|-----------|----------|
| 1 | Intake | Skip /office-hours | Mechanical | P6 | Plan already lists alternatives and open questions | Run /office-hours |
| 2 | CEO 0B | Reuse `NewTaskRoute` for the tap | Mechanical | P4 | Same rule, one tested type | New `EveningSessionRoute` |
| 3 | CEO 0G | Accept D11 (skip ends at evening start) | Taste | P2 | In blast radius, closes a found gap; changes an existing behaviour | Leave as todo |
| 4 | CEO 0G | Accept E8 DEBUG argument | Mechanical | P1 | Only way to test a Mac cold-launch tap | Wait a minute per check |
| 5 | CEO 0G | Accept next-reminder footer line | Mechanical | P2 | One pure function, confirms scheduling | No line |
| 6 | CEO 0G | Defer offer-from-Plan | Mechanical | P3 | Outside blast radius (`ReviewView`) | Build now |
| 7 | CEO 0G | Defer Snooze | Taste | P3 | Needs a snooze-length product call | Build now |
| 8 | CEO 0G | Skip counting text and badge | Mechanical | P5 | Stale text / extra permission | Build |
| 9 | CEO 0H | Apply spec-review rounds 1–3 fixes (49 issues) | Mechanical | P1 | Correctness and clarity gaps with concrete fixes | Leave for implementation |
| 10 | CEO 0H | Approve scope documents, continue to 0I | Mechanical | P6 | Spec loop at cap, fixes verified 14/14 | Revise again |
| 11 | CEO voices | Defer D11 to TODOS | Mechanical | P5 | Both voices; changes shipped behaviour without daily-use evidence | Keep D11 |
| 12 | CEO voices | Route the tap like the morning gate | Mechanical | P3/P5 | Both voices; removes NewTaskRoute change, targetScene, isSameSession | Window router |
| 13 | CEO voices | Correct D8, add Sync todo | Mechanical | P1 | Both voices; the start decides review eligibility | Per device forever |
| 14 | CEO voices | Merge Q1 and Q4 | Mechanical | P5 | Both voices; D1 and D5 justify each other | Two questions |
| 15 | CEO voices | Cut the silenced state | Taste | P5 | Claude voice; one user who turned styles off; todo | Keep silenced |
| 16 | CEO voices | Remove delivered reminders when Plan is shown in the evening | Taste | P1 | Codex voice; a Backlog visit shouldn't erase the cue | On any activation |
| 17 | CEO voices | New start moves P at the next activation | Taste | P5 | Codex voice; keeps drafts behind the sheet | Live re-resolve |
| 18 | CEO voices | Defer weekdays, App Intent, Focus hint | Mechanical | P3 | Outside blast radius | Build now |
| 19 | CEO voices | UC1 decouple reminder from review boundary | User Challenge | — | Both voices; contradicts the todo's suggestion | (gate) |
| 20 | CEO voices | UC2 split into two PRs | User Challenge | — | Both voices; structure change | (gate) |
| 21 | CEO S2 | `scheduleFailed` footer line | Mechanical | P1 | Zero silent failures | Log only |
| 22 | CEO S4 | `isRequesting` guard on turnOn | Mechanical | P4 | Reuses CalendarEventStore's pattern | No guard |
| 23 | CEO S4/S6 | Test tap/activation commute | Mechanical | P1 | Async ordering proof | Reasoning only |
| 24 | CEO S8 | "Reminder" Logger | Mechanical | P1 | Debuggability | No logs |
| 25 | CEO S9 | R12 rollback note | Mechanical | P1 | System-held request outlives a revert | Nothing |
| 26 | Design 0 | Focus on all 7 passes; no mockups | Mechanical | P1/P5 | Native Form row; autoplan's Step 0.5 is dual voices | Generate mockups |
| 27 | Design P3 | Every tap ends somewhere visible (Mac front window, sheet closes) | Mechanical | P1 | Both voices | Accept dead taps |
| 28 | Design P1 | Time change applies at the next activation, P and review together | Mechanical | P5 | Both voices | Two-stage effect |
| 29 | Design P2 | Asking and turn-on-failed states | Mechanical | P1 | Both voices; no failure silent | Toggle snaps back silently |
| 30 | Design P1 | Footer states "not before" and the range; status in the toggle row | Mechanical | P5 | Both voices | Status at footer end |
| 31 | Design P3 | No banner while Plan is up; no sound in foreground | Mechanical | P1 | Both voices | Banner and sound |
| 32 | Design P6 | Accessibility labels, hints, layout checks | Mechanical | P1 | Both voices | Native defaults only |
| 33 | Design P2 | Denied toggle bound to your choice, can be turned off | Taste | P5 | Codex voice; intent vs permission | Off and disabled |
| 34 | Design P1 | Drop "Next reminder" for "Scheduled daily." | Taste | P5 | Both voices question it (repeats time, overpromises) | Keep CEO-X3 line |
| 35 | Design P1 | Evening Session first in Settings | Taste | P1 | Claude voice; above the fold at the medium detent | After Timeline |
| 36 | Design P4 | Notification body true for every tap | Taste | P5 | Claude voice | "Review today and plan tomorrow." |
| 37 | Design P3 | Pending tap clears on resign active | Mechanical | P1 | Claude voice; no surprise jump hours later | No expiry |
| 38 | Design P2 | Previews for every D6 state | Mechanical | P1 | Claude voice | Three previews |
| 39 | Design P3 | Reject keeping P when a review has choices (M7) | Taste | P5 | D3 accepted the loss; avoids coupling | Keep P |
| 40 | Design H4 | Note that the plan beats the accepted log | Mechanical | P5 | Superseded bullets would mislead | Leave as is |
| 41 | DX 0 | Persona: the developer / an agent; target Competitive; vehicle E8 | Mechanical | P5/P6 | Lowest-effort vehicle, existing pattern | Champion target |
| 42 | DX P3 | Fix all eight CAP6 error paths | Mechanical | P1 | Agent-ready contract | Leave capped |
| 43 | DX P4 | Mac asking keeps the toggle enabled | Mechanical | P1 | Banner prompt can be left unanswered (new evidence) | Disabled while asking |
| 44 | DX P6 | Spike and Mac checks under scratch bundle ids | Mechanical | P1 | Permission is one-shot per bundle id | Real bundle id |
| 45 | DX P1 | Copy-paste Commands section and payload | Mechanical | P1 | Learn by doing | Prose only |
| 46 | DX P1 | DEBUG -clockOffsetMinutes and -eveningReminderReset | Mechanical | P2 | Evening path testable in the morning; Mac reset | None |
| 47 | DX P2 | Naming aligned with the repo | Mechanical | P5 | Consistency wins | Keep names |
| 48 | DX P2 | `phase` enum and result-typed turnOn | Mechanical | P5 | One state source | Bools |
| 49 | DX P4 | Apply the start when Settings closes | Mechanical | P1 | Mac closing Settings isn't an activation | Next activation only |
| 50 | DX P6 | Pregate guard for the hostless constraint | Mechanical | P1 | Clear failure instead of a test crash | None |
| 51 | DX P6 | No Support reducer for the service | Taste | P5 | Status mapping is already tested | Reducer with injected authorizer |
| 52 | DX P4 | Superseded list above the accepted log | Mechanical | P5 | Implementer clarity | Delete log (tool mechanism) |
| 53 | Eng 0 | Structure: original arrangement | Mechanical | P5 | Each Support type tested on its own | Fold three types into one file |
| 54 | Eng 0 | Share `mainWindows` with the safety net | Mechanical | P4 | Closed windows linger in `HostWindow.windows` | Count `HostWindow.windows` |
| 55 | Eng 0 | Correct the ⌘N precedent (`keyWindow`, not `appearsActive`) | Mechanical | P5 | Factual | Keep the citation |
| 56 | Eng S1 | Request generations and `abandonRequest()` (H1) | Mechanical | P1 | A late Allow overwrote Off; an unanswered prompt hung | Join the first request |
| 57 | Eng S1 | Serialize `reconcile()` (M1) | Mechanical | P1 | A stale failure deleted a valid request | Concurrent passes |
| 58 | Eng S1 | Mac key-or-front rule at all tap entry points (M4) | Mechanical | P1 | First observer took it, often the window behind | Rule only in onChange |
| 59 | Eng S1 | No safety net after a launching tap (M6) | Mechanical | P5 | One-turn timing could open a second window | Count windows after launch |
| 60 | Eng S1 | `.settingsClosed` post; Mac `willClose` reader (M3) | Mechanical | P5 | `onDisappear` fires on navigation; Mac Settings hides | `settingsClosedCount` via onDisappear |
| 61 | Eng S1 | Inject the window opener into the service (L7) | Mechanical | P5 | Service stays free of view code | Service calls NewTaskCommands |
| 62 | Eng S1 | Completion-handler delegate, spike decides (L3) | Taste | P5 | Forum reports conflict | Async forms |
| 63 | Eng S1 | Service is the only writer of `eveningReminderOn` | Mechanical | P5 | Split ownership red flag | Settings and service both write |
| 64 | Eng S2 | Remove delivered reminders with no time gate (L1) | Taste | P5 | Yesterday's cue sat all morning | Only after the start (CEO #16) |
| 65 | Eng S2 | `planWindows` on every activation, keyed on host (M2) | Mechanical | P1 | Lost after an app switch | Insert on selection only |
| 66 | Eng S2 | Small fixes: L2, L4, L5, L6, L8, L9, L10, offsets | Mechanical | P1 | Concrete defects | Leave |
| 67 | Eng S3 | `EveningReminderMachine` and `PlanActivation` reducers (M5) | Taste | P1 | Reopens DX #51: H1/M1 live in untested transitions | No reducer |
| 68 | Eng S3 | #37 regression contract in `PlanActivationTests` | Mechanical | P1 | `activate()` moves into a new function | Rely on PlanDayTests |
| 69 | Eng S3 | L11 test cases | Mechanical | P1 | Boundary cases | Skip |
| 70 | Eng voices | Codex unavailable (usage limit) | Mechanical | P6 | Missing coverage recorded, not blocking | Wait an hour |
| 71 | Eng voices | M7 split supports UC2 | User Challenge | — | Native eng agrees with both CEO voices | (gate) |
| 72 | Gate | `rec`: every recommendation, UC2 two PRs | User Challenge | — | User's answer (gate_rev 1) | as-is |
| 73 | Eng run 2 | Move `-clockOffsetMinutes` into PR 1 | Mechanical | P1 | PR 1's checks need it | Leave in PR 2 |
| 74 | Eng run 2 | Separate `request` and `schedule` states (Codex 3) | Taste | P5 | Two independent operations; Claude didn't flag it | One `phase` |
| 75 | Eng run 2 | Read ids for status reads (Codex 4) | Mechanical | P1 | Stale denied undid a grant | Unordered reads |
| 76 | Eng run 2 | Granted read while asking counts as the grant (F1) | Mechanical | P1 | iOS race left Allow Off | Wait for completion |
| 77 | Eng run 2 | Take the tap on attach/key; readiness for the safety net (F2, Codex 1) | Mechanical | P1 | Both voices | Callback order |
| 78 | Eng run 2 | Frontmost-only windows (F5, Codex 2) | Mechanical | P1 | Both voices | App-active |
| 79 | Eng run 2 | Mac close: first responder, next turn (F3) | Mechanical | P1 | Last edit lost on ⌘W | Read at willClose |
| 80 | Eng run 2 | Clamp picker writes (F4) | Mechanical | P1 | Snap to 18:00 | Fallback only |
| 81 | Eng run 2 | Unchanged start is a no-op on close (F6) | Mechanical | P5 | P flipped mid-use | Always resolve |
| 82 | Eng run 2 | Serial reconcile only, clearer effects (F7) | Mechanical | P5 | Two mechanisms | Keep both |
| 83 | Eng run 2 | `TapWindow` in Support with tests (F9) | Mechanical | P1 | Rule was manual-only | Inline rule |
| 84 | Eng run 2 | `arrivals` redraw for a suppressed reminder (Codex 5) | Taste | P1 | Review hidden at the start | Leave to next redraw |
| 85 | Eng run 2 | D5 rationale as its own policy (Codex 6) | Mechanical | P5 | Rationale was false | Keep wording |
| 86 | Eng run 2 | `EveningSessionHandling` modifier (F13) | Taste | P5 | Keeps RootView small for R9 | All in RootView |
| 87 | Eng run 2 | Assorted F8, F10–F12 | Mechanical | P1 | Concrete gaps | Leave |
