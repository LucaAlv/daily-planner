# Plan: Calendar settings and opening an event

Branch: `claude/calendar-settings-01f003` · Base: `main` @ 6cb0337 (todos for Tab through estimate chips and planning today)

## Goal

Two items from `docs/TODOS.md`:

- Settings: "Calendar events: access status with a button to open System
  Settings, and which calendars show (EventKit can't read Calendar.app's
  visibility ticks, so Today shows calendars hidden there, and birthday
  calendars stay hidden until this exists)"
- 2. Today (timeline): "Open a calendar event read-only (iOS
  `EKEventViewController`; the Mac has no `EventKitUI`, so a tap does nothing
  for now)"

What SPEC says today:

- Today: "**Calendar events** from Apple Calendar appear as read-only, greyed
  blocks."
- Settings: "On the Mac in the Settings window (⌘,); on iPhone and iPad from a
  button on Today." The list names the hour range and the evening reminder,
  not calendars.
- Tech stack: "**EventKit** (read-only) for calendar events."
- Plan tomorrow: "Free time is the visible hour range minus calendar events."

This slice adds two SPEC lines: under Settings, "Calendar events: access, and
which calendars show"; under Today's interactions, "tap a calendar event to see
its details (read-only)".

Built in parallel with two other batches, each in its own worktree:

- "Quick entry from the keyboard" owns `BacklogView.swift`,
  `EstimatePicker.swift`, `QuickEntryState.swift` and `PlanDragItem.swift`.
- "Plan today + the morning gate" owns `PlanView.swift`,
  `PlanTomorrowView.swift`, `RootView.swift`, `ReviewView.swift`,
  `Review.swift`, `Plan.swift` and `DayClock.swift`.

This slice owns `SettingsView.swift`, `CalendarEventStore.swift`,
`CalendarEvent.swift`, `SampleEvents.swift` and `EventView.swift`. Outside
them it makes small, local changes: `DayTimeline.swift` (one property threaded
through three structs, D5), `TodayView.swift` (one argument) and
`DailyPlannerApp.swift` (the Mac Settings scene gets the store, D8).

### Not in this slice (stay unchecked)

- Calendar events on Plan Tomorrow. It waits for the Plan-today batch, which
  is reshaping the Plan view. See "How this feeds Plan Tomorrow".
- Syncing the calendar choices between devices (D1).
- A per-calendar "counts as busy" option.
- Opening an event in Calendar.app. The Mac has no public way to do it, and
  iOS's `calshow:` only opens a date and isn't documented.
- Editing or creating events.

## Constraints from the repo

- **Tests are hostless.** `DailyPlannerTests` compiles only
  `DailyPlanner/Models` and `DailyPlanner/Support`. The selection rules, the
  access states and the list grouping go in Support, Foundation-only like
  `CalendarEvent` (no `import EventKit`). `CalendarEventStore` maps EventKit
  types onto them.
- **macOS 15 and iOS 26.** Everything used exists there:
  `.popover(isPresented:attachmentAnchor:arrowEdge:content:)`,
  `presentationCompactAdaptation(_:)` (iOS 16.4, macOS 13.3), a `TabView` in
  a `Settings` scene, and `openURL`. `EventKitUI` is iOS-only.
- **`CalendarEventStore` is app-lifetime.** `events(on:)` is synchronous and
  caches one day, so views call it from `body`. `revision` goes up when the
  cached events change.
- **The Mac Settings scene has no store.** `DailyPlannerApp` puts
  `.environment(calendarEvents)` only on the `WindowGroup`.
- **The usage string promises** "It never changes your calendars." (R2)
- **`-seedEvents`** replaces the store with `CalendarEventStore(fixedEvents:)`:
  access granted, no `EKEventStore`. It's the only way to see events on a
  simulator without adding them by hand in its Calendar app.

## Decisions

D1–D4 were open questions, answered on 2026-11-13; see "Answered questions"
at the end.

- **D1: Calendar choices are stored per device, in `UserDefaults`, keyed by
  `EKCalendar.calendarIdentifier`.** Not in SwiftData and not in
  iCloud key-value storage. The identifier comes from each device's calendar
  database, so a synced list wouldn't match on another device. Apple's docs
  warn that "a full sync with the calendar will lose this identifier". Each
  device can also have different accounts. `TimelineHours` is per device too,
  and the CloudKit switch and the schema stay untouched.
  - Cost: you choose calendars on each device.
  - Cost: an account that's removed and added again, or fully resynced, comes
    back with new identifiers, so its calendars show again by the default rule
    (D2).
  - Later, if that's missed: sync choices keyed by account title plus calendar
    title.
- **D2: Calendars show by default, except birthday calendars.**
  Only explicit choices are stored, as `[calendarID: Bool]`. A calendar with no
  choice follows the default rule: shown, unless it's a birthday calendar.
  - New calendars and subscribed calendars (holidays) show. Holidays report
    `.notSupported` availability, so they won't count as busy on Plan Tomorrow
    either (PR #22's facts).
  - This is exactly today's behaviour, so the update changes nothing until
    you touch Settings.
  - A toggle stores its value even when it equals the default, so a later
    change of default never flips a calendar you chose.
  - Choices for calendars that no longer exist are kept. They take a few
    bytes, and an account switched off and on again keeps its choices if its
    identifiers survive.
- **D3: Each access state gets its own status and action.**

  | Access | Status row | Footer | Action |
  | --- | --- | --- | --- |
  | `.granted` | Full Access | the calendar list follows | Open System Settings |
  | `.notDetermined` | Not Asked | "Today shows your events once you allow access." | Allow Access… (the system prompt) |
  | `.unavailable(.denied)` | Off | "Today shows no calendar events. Turn on Full Access in System Settings." | Open System Settings |
  | `.unavailable(.writeOnly)` | Add Events Only | "Daily Planner needs Full Access to read your events." | Open System Settings |
  | `.unavailable(.restricted)` | Restricted | "Screen Time or a device profile blocks calendar access." | none |

  - Not Asked prompts in the app, because System Settings can't grant access
    before the app asks: the Mac doesn't even list the app under Privacy ›
    Calendars until then. Today already asks on appear, so this state is rare.
  - "Add Events Only" is the only limited state calendars have. EventKit
    calls it `.writeOnly`.
  - Restricted has no button: the user can't change it there.
  - The button opens `UIApplication.openSettingsURLString` on iOS (the app's
    page, with its Calendars row), and
    `x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars`
    on the Mac.
  - The calendar list shows only with full access.
  - Picking up a change: on iOS, revoking access in Settings ends the app, and
    a grant arrives through the existing `refresh()` on `scenePhase == .active`.
    On the Mac, `scenePhase` doesn't change when you switch apps, so the store
    also refreshes on `NSApplication.didBecomeActiveNotification` (R4).
- **D4: Tapping an event opens it read-only.**
  - **iOS:** `EKEventViewController` with `allowsEditing = false` and
    `allowsCalendarPreview = false`, in its own `UINavigationController`. It's
    a popover anchored to the event on iPad (like Calendar's day view) and a
    sheet on iPhone, through the popover's compact adaptation. It isn't pushed
    onto Today's stack, unlike a block's task: the controller pushes its own
    screens (the invitee list) onto its navigation controller, and that mustn't
    be SwiftUI's.
  - **Mac:** a small read-only SwiftUI popover anchored to the event, about
    300 pt wide: title, when ("Today, 13:30 – 14:30", "All day", or a date
    range for multi-day events), the calendar with its colour dot, location,
    URL as a link, and notes. Notes are selectable, with links detected, so a
    meeting link in an invitation is one click. Notes scroll past a maximum
    height. The tooltip stays.
  - **iOS fallback:** the same SwiftUI view shows when there's no `EKEvent` to
    hand to the controller: with `-seedEvents`, in previews, or for an event
    deleted between drawing and the tap.
  - **All-day rows** open the same way.
  - **VoiceOver:** events get the button trait, and activating one opens it.
    Before this, they offered no actions.
- **D5: The tap lives in the event views.** `EventContent` and
  `AllDayEventView` own their popover state, so the popover anchors to the
  event, and Today's body changes by one argument.
  - `DayTimeline` gets `var opensEvents = false`, threaded through
    `TimelineScroller` and `TimelineContent` to `EventContent`. Today passes
    `true`.
  - Plan Tomorrow passes nothing, so its events stay untappable until that
    todo decides.
  - On iOS, an event that can't open keeps `.allowsHitTesting(false)`. One
    that can gets a tap gesture, like a block's open tap, and a swipe that
    starts on it still scrolls (R8).
  - An event that disappears (deleted, moved to another time, midnight)
    takes its popover with it, because the view goes away.
- **D6: The store hands out the `EKEvent` for a `CalendarEvent`.** It keeps
  the cached day's `EKEvent`s keyed by `CalendarEvent.id`, and replaces them
  on every fetch. That includes fetches whose values compare equal, so details
  the timeline doesn't map, such as attendee replies, stay fresh.
  `ekEvent(for:)` calls `refresh()` on the event and returns nil if it was
  deleted. Not `event(withIdentifier:)`, which returns the first occurrence of
  a recurring event, not today's.
- **D7: `CalendarEvent` gains `calendarID`, `location`, `url` and `notes`.**
  - `calendarID` lets the preview stub and `-seedEvents` filter by the
    selection. Plan Tomorrow can use it later.
  - The other three feed the Mac popover and the iOS fallback, which then
    need no EventKit.
  - Equality includes them, so an edited location redraws Today. That's cheap
    for one day's events.
- **D8: Settings layout.**
  - **Mac:** the Settings window gets two tabs, the platform's pattern once
    there's more than one pane. General has the Timeline section, and later
    the evening reminder. Calendars has the access row and the list, grouped
    by account, with a checkbox and the colour for each calendar.
  - **iPhone and iPad:** the sheet's form gets a "Calendar Events" section:
    the access row and, with full access, a "Calendars" row ("9 of 11 shown")
    that pushes the list, grouped by account, with a toggle for each calendar.
    The sheet opens at the medium detent, which is too short for a long list
    inline.
  - **Footer:** "Daily Planner can't see which calendars you've hidden in the
    Calendar app. Calendars turned off here don't show on Today."
  - **Order:** accounts by title, then calendars by title. Calendar.app's own
    order isn't exposed.
  - `DailyPlannerApp` adds `.environment(calendarEvents)` to the `Settings`
    scene. The iOS sheets from Today and Plan inherit the environment, so
    `PlanView` doesn't change.
- **D9: The store owns the calendar list and the selection.**
  - `calendars: [CalendarInfo]` is observable. It loads on a grant, on
    `EKEventStoreChanged` (a calendar added in Calendar.app shows up in the
    list) and on `refresh()`.
  - `setShown(_:for:)` writes `UserDefaults`, clears the event cache and bumps
    `revision`, so Today redraws at once: live beside the Mac Settings window,
    behind the iOS sheet.
  - `fetch` filters `calendars(for: .event)` through the selection.
    Birthday filtering moves out of `fetch` into the default rule. The guard
    against an empty calendar list stays, since EventKit may read an empty
    list as "all": with every calendar off, Today shows none.
  - The stub (`fixedEvents:`) gets sample calendars and filters its events by
    the same selection, over its own `UserDefaults` suite, so `-seedEvents`
    and previews exercise the whole Settings flow.

## How this feeds "Calendar events on Plan Tomorrow"

That todo waits for the Plan-today batch. This slice prepares it without
touching Plan:

- Calendars turned off are filtered inside `events(on:)`, so Plan Tomorrow's
  events and busy spans leave them out for free, and the capacity bar's free
  time follows Settings.
- A selection change clears the whole event cache, so widening the cache
  beyond one day (part of that todo) needs nothing more here.
- `DayTimeline.opensEvents` lets Plan Tomorrow opt in to event taps.
- `CalendarEvent.calendarID` makes a per-calendar "counts as busy" setting
  possible, if the all-day calDAV problem in that todo needs one. It isn't
  built here.
- When that todo ships, the Settings footer adds "or count against free time
  on Plan Tomorrow".

## Files

| File | Change |
| --- | --- |
| `Support/CalendarSelection.swift` | New: `CalendarInfo` (id, title, colour, account title, kind: birthday, subscription, other), `CalendarSelection` (choices, `isShown`, `setShown`, `shown(_:)`, stored-dictionary round trip), `CalendarList` (account sections, shown count) |
| `Support/CalendarAccess.swift` | New: `CalendarAccess` moved out of the store, plus its Settings status and action (D3). `init(EKAuthorizationStatus)` stays in the store as an extension |
| `Support/CalendarEvent.swift` | `calendarID`, `location`, `url`, `notes` (D7); `allDayDays(calendar:)` for the popover's date range, handling both all-day end conventions |
| `Support/EventLinks.swift` | New: notes to an `AttributedString` with detected links (`NSDataDetector`) |
| `Services/CalendarEventStore.swift` | Selection in `UserDefaults`, `calendars`, the filtered fetch, the `EKEvent` map and `ekEvent(for:)`, `setShown`, the Mac activation refresh, stub calendars |
| `Support/SampleEvents.swift` | Calendar ids and kinds, a Birthdays sample calendar with one birthday, and a location, link and notes on "Design review" |
| `Views/SettingsView.swift` | Mac tabs; the Calendar Events section, `CalendarAccessRow` and `CalendarListView` |
| `Views/EventDetails.swift` | New: `EventDetailsView` (SwiftUI, both platforms) and, on iOS, `EventKitEventView` (`UIViewControllerRepresentable` over `EKEventViewController`) |
| `Views/EventView.swift` | Taps, popovers and accessibility on `EventContent` and `AllDayEventView` |
| `Views/DayTimeline.swift` | `opensEvents`, threaded to `EventContent` (D5) |
| `Views/TodayView.swift` | Passes `opensEvents: true` |
| `DailyPlannerApp.swift` | `.environment(calendarEvents)` on the Mac `Settings` scene |
| `DailyPlannerTests/CalendarSelectionTests.swift` | New: selection, list and access tests |
| `DailyPlannerTests/CalendarEventTests.swift` | All-day day ranges, links in notes |
| `docs/SPEC.md`, `docs/TODOS.md` | The two SPEC lines; tick both todos; add follow-ups found in checks |

New files need `xcodegen generate`.

## Steps

One commit per step.

1. **Support, test first.** Move `CalendarAccess` and add its Settings
   status. Add `CalendarInfo`, `CalendarSelection` and `CalendarList`, the
   `CalendarEvent` fields, `allDayDays` and `EventLinks`, with their tests.
2. **Store.** The selection and its `UserDefaults` key, `calendars`, the
   filtered fetch, the `EKEvent` map, the Mac activation refresh, and stub
   calendars. Update `SampleEvents`.
3. **Settings.** The access row, the calendar list, Mac tabs, and the store
   in the Mac `Settings` scene.
4. **Opening events.** `EventDetailsView`, the iOS controller wrapper, taps
   and popovers in `EventView`, `opensEvents` in `DayTimeline`, Today's
   argument. Previews: the Mac popover, the iOS fallback, a long-notes event.
5. **Docs and checks.** SPEC, TODOS, then the checks below.

## Risks

- **R1: Popover anchoring under `.offset`.** `TimelineContent` places event
  content with `.offset`. The popover is attached inside `EventContent`,
  below the offset, so it should anchor to the drawn frame. If it anchors to
  the timeline's top instead, attach one popover to `TimelineContent`'s
  `ZStack` with `attachmentAnchor: .rect(.rect(placement.frame))`.
- **R2: Answering invitations.** `EKEventViewController` likely shows Accept,
  Maybe and Decline for an invitation even with `allowsEditing = false`. An
  answer writes to the calendar, against the usage string ("It never changes
  your calendars"). It can't be hidden. Check with a real invitation. If the
  buttons show, the usage string needs rewording ("…It changes them only when
  you answer an invitation."), which is your call then.
- **R3: The Done button.** `EKEventViewController` should show Done as the
  root of a modally presented navigation controller. On iPhone, if it
  doesn't, add a close button. In the iPad popover a tap outside closes it.
- **R4: The Mac picking up a grant.** `scenePhase` isn't expected to change
  on an app switch, hence the activation observer. A grant made in System
  Settings while the app runs isn't checked yet: PR #21 checked only the
  in-app prompt.
- **R5: Identifier churn.** See D1.
- **R6: Popover size on iPad.** The wrapped controller has no intrinsic size.
  Give it an ideal frame (about 375 × 560) and check.
- **R7: Tap versus scroll on iOS.** Events lose `.allowsHitTesting(false)`.
  Check that a swipe starting on an event still scrolls, as it does on blocks.
- **R8: Merging `DayTimeline.swift`.** The Plan-today batch may change it.
  This slice adds one property in three structs and one argument at each
  call site, far from drop handling, so expect a small rebase.

## Tests

Hostless, in `DailyPlannerTests`:

- **Selection** (`CalendarSelectionTests`):
  - Calendars with no choice show: calDAV, local, Exchange and subscribed.
  - A birthday calendar with no choice is hidden.
  - Hiding a calendar sticks. Showing it again stores `true`, not "no choice".
  - Showing a birthday calendar sticks.
  - A new calendar follows the default rule while others have choices.
  - `shown(_:)` keeps order and drops hidden calendars. With all hidden, it's
    empty.
  - Choices survive a round trip through the stored dictionary.
  - A corrupt stored value (not a dictionary, or values that aren't `Bool`)
    falls back to defaults for those entries.
  - Choices for calendars that no longer exist are kept.
- **List:** grouped by account, accounts by title, calendars by title within
  each; the shown count; an empty list.
- **Access:** status and action for each of the five states (D3).
- **Events** (`CalendarEventTests`):
  - `allDayDays` is one day for a one-day all-day event ending at the next
    midnight and for one ending at 23:59:59, and three for a three-day event.
  - Links: a URL in notes becomes a link run; text without one stays plain.

Not unit-tested, since there's no host: the EventKit mapping, the
`UserDefaults` wiring and the views. The checks below cover them.

## Verification

**iOS simulator (iPhone 17 Pro) with `-seedEvents`:**

- The Settings sheet says Full Access, and Calendars says "3 of 4 shown"
  with Birthdays off.
- Turning Birthdays on shows "Sam's birthday" in Today's all-day row behind
  the sheet. Turning Work off removes its events from the lane. A relaunch
  keeps both choices.
- A tap on a timed event opens the SwiftUI fallback in a sheet; so does a tap
  on an all-day row.
- A swipe starting on an event scrolls the timeline.
- VoiceOver reads an event as a button, and a double tap opens it.

**iOS simulator with real EventKit** (no `-seedEvents`; add a timed, an
all-day and a recurring event in the simulator's Calendar app, and a contact
with a birthday):

- A tap opens `EKEventViewController` in a sheet: no Edit button, and Done
  closes it. Today's occurrence of the recurring event shows today's date.
- Deleting the event in Calendar while its sheet is open closes the sheet.
- The Birthdays calendar is off until turned on.
- Access states:
  - `xcrun simctl privacy booted revoke calendar de.lucaveh.DailyPlanner`,
    then relaunch: Settings says Off, and its button opens the Settings app on
    Daily Planner.
  - Granting there and returning shows the list without a relaunch.
  - Choosing Add Events Only in the Settings app shows Add Events Only.
  - `xcrun simctl privacy booted reset calendar de.lucaveh.DailyPlanner`:
    Not Asked, and Allow Access… prompts.
- iPad simulator: the popover points at the event and is a sensible size. In
  a compact-width window it becomes a sheet.

**Mac:**

- With `-seedEvents`: ⌘, shows General and Calendars tabs. Toggles change
  Today live. Clicking an event opens the popover beside it with title,
  time, calendar, location, link and notes. Esc closes it. The link opens the
  browser.
- With real calendars:
  - The list matches Calendar.app's accounts.
  - Turning a calendar off removes it from Today.
  - Birthdays are off until turned on.
  - A calendar added in Calendar.app appears in the list, turned on, without
    a relaunch.
  - An invitation's popover shows its notes with a clickable meeting link.
- Access:
  - `tccutil reset Calendar de.lucaveh.DailyPlanner`, then relaunch: Not
    Asked, and Allow Access… prompts.
  - Denying shows Off. Open System Settings lands on Privacy › Calendars.
  - Turning access on there and switching back shows the list without a
    relaunch (R4).

**Physical iPhone, if one is available:** open an invitation and note whether
it offers Accept, Maybe and Decline (R2).

## Done when

- Both todos are ticked and SPEC has the two lines.
- `xcodebuild test` passes on macOS and on an iOS simulator.
- The checks above are done, or the PR lists what wasn't verified.

## Changed during implementation

- **D4 on iOS:** the SwiftUI details view, not `EKEventViewController`.
  On the iOS 26 simulator the controller showed Delete Event and changeable
  Calendar and Alert pickers even with `allowsEditing = false`, worse than
  R2 expected. Asked on 2026-11-13; the answer was the read-only view
  everywhere. D6 (the store's `EKEvent` map) went with it. Attendee lists
  and invitation replies aren't shown.

## Answered questions

Asked on 2026-11-13, before implementation. Each went with the
recommendation, and the decisions above say so.

1. **Where the choices are stored, and whether they survive the CloudKit
   switch (D1):** per device, in `UserDefaults`, keyed by calendar identifier.
   They don't sync, and the CloudKit switch doesn't touch them.
2. **The default for new, birthday and subscribed calendars (D2):** everything
   shows except birthday calendars, which is today's behaviour. Holidays show.
3. **The access-denied and limited states (D3):** a status and a fitting
   action per state. Not Asked prompts in the app; Off and Add Events Only
   open System Settings; Restricted explains, with no button.
4. **A click on an event on the Mac (D4):** a small read-only popover with
   title, time, calendar, location, URL and notes with clickable links. It's
   also iOS's fallback when there's no `EKEvent`.
