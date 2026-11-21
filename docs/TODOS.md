# Daily Planner: TODOs (v1)

One item per feature in [SPEC.md](SPEC.md). Tick items off as they ship.

## Foundation

- [x] SwiftData models: `Todo`, `ChecklistItem`, `Block`, `DayReview` (CloudKit-safe rules)
- [x] Local-only `ModelContainer` (`cloudKitDatabase: .none`)
- [x] Navigation shell: tab bar on iPhone, sidebar on iPad/Mac (Backlog · Today · Plan)
- [x] Derived state: backlog query (open tasks with no open block on today or later)
- [x] Derived state: unreviewed days (past days, plus today in the evening session, with blocks but no `DayReview`)
- [x] Views refresh derived state at midnight and on foreground (Backlog, Today, evening session)
- [x] Remove the `-seedToday` debug seed, its anytime samples included, once Plan Tomorrow can create blocks. The event samples and `-seedEvents` stay, as `Support/SampleEvents.swift`: previews use them and nothing else can show events on a simulator
- [x] Unify the 15-minute grid: block drag snapping and the estimate stepper share `TimeGrid.step`
- [x] Create DESIGN.md and fold the `TimelineStyle`, `BacklogStyle`, `PlanStyle` and `ReviewStyle` values into tokens: Phase 2 of the design pass (`docs/plans/design-pass.md`). Tokens live in `Views/Tokens.swift`; the indigo accent is in `AccentColor` and `AccentFill`. Checked on iPhone and iPad simulators in light, dark and Increased Contrast; the Mac was built and tested but not looked at
- [x] Timeline layout, Phase 3 of the design pass: Today's compact header (inline title on iPhone, one all-day line with "+2", Anytime overflow fade) and the title overlap; iPad Plan's centred switch and backlog pane with header and quick entry; checkboxes on Plan's Today; event details sized to content; narrow titles truncate instead of hyphenating. Checked on iPhone and iPad simulators in light and dark with 0, 3 and 5 all-day events, at AX1, and on the Mac
- [x] Debug builds on the Mac use their own data folder (`de.lucaveh.DailyPlanner.debug`, store and Tips together), so development runs and launch arguments never touch the real store or tips. Settings, the morning-gate day (UserDefaults) and scheduled reminders are still shared with Release, because both builds use one bundle ID; not separated yet. A Debug run from Xcode now opens a separate, empty store; daily use on the Mac is a Release build. Release and iOS paths are unchanged

## 1. Backlog (capture)

- [x] Always-visible quick-entry field: type a title, press return, task is saved
- [x] Duration buttons when adding a task: 15m · 30m · 1h · 2h · custom
- [x] Task detail view with notes
- [x] Checklist in task detail: add, check off and reorder items
- [x] Manual drag-to-reorder of backlog tasks (`backlogSortIndex`)
- [x] Subtle marker on tasks without an estimate
- [x] Show an inline message when saving a captured task fails (currently silent, logged only)
- [x] Tab in the quick-entry field steps the estimate through 15m · 30m · 1h · 2h · Custom and back to none (⇧Tab backwards). The caret stays in the field, so return saves with the chosen estimate; ↑/↓ step Custom by 15 minutes. Hardware keyboard only (`docs/plans/quick-entry-keyboard.md`)
- [ ] A "Today" toggle in quick entry that captures straight onto today's Anytime strip, if planning anytime work from the Plan tab proves slow
- [x] Complete and delete a task from the backlog and the task detail: swipes on backlog rows (no full swipe), the Mac's context menu, and Mark as Complete / Delete Task in the detail, which asks before deleting. Complete closes the task without a block; a missed, unreviewed block stays for its review. Delete removes a never-planned task with its checklist, and cancels one with blocks as Drop does, so finished reviews keep their history (`Todo.complete`, `Todo.delete`)

## 2. Timeline (was Today)

Redesign in `docs/plans/timeline-redesign.md`, one PR per piece:

- [x] PR 1: the Today tab becomes Timeline and shows any day: swipe between days (a horizontal paging scroll view that a lifted block locks), ‹ › beside the title, a Today button off today, ⌘←/⌘→/⌘T on the Mac. Settings becomes a tab on iPhone and iPad; leaving it applies a new evening start. Checked on the iPhone 17e simulator (iOS 27.2): swipe, chevrons, Today, the Settings tab, and a held block not turning the page. Not checked yet: iPad, the Mac, VoiceOver. Past days draw open blocks as upcoming, not missed: `DayTimeline` only knows "missed" from today's now
- [ ] PR 2: hold on empty timeline space to create a task there
- [ ] PR 3: backlog bubble on Timeline, dismissed by dragging a task out of it
- [ ] PR 4: the evening questionnaire on Plan

- [x] Vertical timeline with the hour range from Settings (default 06:00–24:00)
- [x] Red now-line that moves with the current time; scroll to it on open
- [x] Anytime strip above the timeline
- [x] A way to create anytime blocks: drop a backlog task on Plan's Anytime strip (today or tomorrow), which always shows, or use a backlog row's "Add to Today (Anytime)" / "Add to Tomorrow (Anytime)" (VoiceOver action, Mac context menu). Review's Tomorrow still carries one forward (`docs/plans/anytime-blocks.md` D1, D2)
- [ ] Anytime blocks as the day's list: change an anytime block's length without giving it a time, and reorder the strip apart from the backlog, if daily use leans on the strip
- [ ] Drag a block between the Anytime strip and the timeline (anytime ↔ timed; shares the drop-on-grid target with Plan Tomorrow's backlog drag). Its non-drag path has shipped: "Move to Anytime" on open timed blocks (VoiceOver, Mac menu, and the task detail on both tabs for touch) and "Move to Timeline" on open strip rows, on both tabs. The drag waits until daily use shows it's wanted (`docs/plans/anytime-blocks.md` uc1, PR 3)
- [x] Scope block fetches: Today and the planned day on Plan fetch their own day only (`Block.onDay`, rebuilt when `DayClock.today` changes), a review fetches its day and the 13 before it for the accuracy figure, and the unreviewed-days check (Plan and the morning gate, plan-today R4) fetches only blocks that can make a day unreviewed: undecided ones and ones on a day without a review (`Block.reviewCandidates`, split into windows of at most 500 review days per predicate). All reviews are still fetched, one small row per reviewed day (issue #11). Today's open task detail closes at midnight, since its block is yesterday's
- [x] iOS: the large title is no longer a blur while Today's inset (all-day row or Anytime strip) shows: the inset is a sibling above the timeline, as `CapacityBar` is on Plan Tomorrow. A mask on the scroll view doesn't work, because it cuts the title too. The title stays large while the inset shows, on purpose, at a cost of about 70 pt of grid
- [x] Block height matches planned duration
- [x] Overlapping blocks laid out side by side in columns
- [x] Tick a block's checkbox to mark it done
- [x] Drag a block to move it (snaps to 15 minutes)
- [x] Drag a block's bottom edge to change its length
- [x] R9: keep the grid still when a drop or removal shrinks the range widened around an early block while the removed hours are on screen. `keepTopTime` can't scroll above the top, so the timeline keeps drawing the hours it can't scroll by (`TimelineHold`) and lets them go once they're wholly out of sight and scrolling stops, or while the view is away (a tab switch, a pushed detail). Only a block change that moves the start later is held: a wider range, a new end, a Settings change (so ⌘, stays live) and a new day draw at once. Nothing moves or drops into held hours: drags, key and VoiceOver steps and backlog drops stop at the caller's range start. Checked on the iOS simulator; not yet on the Mac
- [x] Auto-scroll the timeline while dragging a block near the top or bottom edge. Not checked yet: the Mac's bottom edge, a resize near an edge, and a physical iPhone
- [x] One-time TipKit hint: "Hold a block to move it. Drag its bottom edge to change its length." anchored to the first missed block (the Mac says "Drag a block to move it"). An inline `TipView` in free space under the block, or above it, never over another block or event (`TipPlacement`), rather than a popover, which on iOS swallowed the hold or tap it invites. It waits until the block and its slot have been in view for a second, and is gone once shown, closed, or after any move or resize; not shown with VoiceOver or Switch Control on. Debug: `-resetTips`, `-showAllTips`. Not checked yet: the Mac, iPad, and VoiceOver actually hiding it
- [x] Calendar-style selection handles for resizing short blocks on touch: a block a hold lifts stays selected after it's let go, moved or not, with an accent outline and a grabber on its bottom edge. The grabber's 44 pt target reaches past the edge and at most half the block's height inside, so a short block's top half still ticks, opens and moves (`ResizeHandle`). A drag on the grabber resizes at once, without the hold; a tap on it does nothing. Any other tap on the timeline clears the selection (empty grid, an event, a block, which still ticks or opens), and so does the block leaving the movable blocks; a scroll keeps it. The 12 pt zone on blocks 30 pt and taller still resizes in one hold, and the resize ghost shares the grabber, now an accent capsule centred on the edge. Touch only: the Mac's pointer zones reach short blocks. Checked on the iOS simulator, Today and Plan's tomorrow; not yet on a physical iPhone or iPad
- [x] Tap a block to open the task and its checklist
- [ ] Open narrow blocks by touch or pointer: a block under 64 pt wide is mostly checkbox and only VoiceOver can open it. Touch now has a selected block (the selection handles above), which a fix could build on. The Mac's context menu now has Open, for the pointer, and touch still can't open a block under 64 pt wide (not checked yet on the Mac). On Plan, which has no checkbox on either day, a tap now opens narrow blocks too (plan-open-block)
- [x] Muted, highlighted style for past blocks that aren't done
- [x] Apple Calendar events as read-only, greyed blocks (EventKit)
- [x] Open a calendar event read-only: a SwiftUI popover on both platforms, a sheet on iPhone. Not `EKEventViewController`: on the iOS 26 simulator it offers Delete Event and changeable Calendar and Alert pickers even with `allowsEditing = false`, against the usage string (`docs/plans/calendar-settings.md`)

## 3. Review + Plan Tomorrow (evening session)

### Step 1: Review

- [x] Review covers every unreviewed past day plus today
- [x] Morning gate: on first launch after a skipped evening, review unreviewed days before showing Today
- [x] Done blocks: confirm actual time with one tap (defaults to planned, −/+ 15m · 30m · 1h · 2h · custom)
- [x] Not-done blocks: outcome picker (Tomorrow · Backlog · Drop)
- [x] Day summary: planned vs. actual time
- [x] Day summary: blocks done vs. planned
- [x] Day summary: estimate accuracy for the day ("took 1.3× the planned time")
- [x] Decide whether estimate accuracy compares actual time with `Todo.estimateMinutes` or `Block.plannedMinutes`: `Block.plannedMinutes`, so a resize before doing a block counts as replanning (D1 in `docs/plans/review-day-summary.md`)
- [x] Day summary: running 14-day average of estimate accuracy
- [x] Save a `DayReview` when a day's review is finished
- [x] Decide how blocks added to a day after its review get reviewed
- [x] Morning gate: decide Tomorrow's target day for reviews finished after midnight (the evening session passes `today + 1`)
- [ ] Catch-up shortcut, once long catch-up reviews prove tedious: "All to Backlog" in the Not done section's header, on past days only (a catch-up, not tonight's review) and only when two or more rows have no outcome; once shown it stays until Finish, so the header doesn't jump. It sets Backlog on the not-done rows with no outcome and keeps the others' choices, in the draft only, so every row can still change before Finish; VoiceOver gets the same action. One draft method, no model change, about an hour [estimated] (review-lifecycle D5). Revisit two weeks after the morning gate shipped (#37, 2026-11-13), or sooner when a catch-up of three or more days, or ten or more not-done rows, feels like a chore. The risk is sending everything to the backlog unread, which the review is there to prevent. The morning gate makes catch-ups more frequent, and a block carried to today keeps its start, so it can come back missed in tonight's review (plan-today R5)
- [x] Mac: the Finish bar in a very narrow window could truncate its label ("Finish Wednesday"), since a macOS button doesn't wrap the way iOS's does at large text sizes. The Mac button now takes its full width (`.fixedSize()`), so it never truncates; iOS still wraps. Builds for both, not checked in the running Mac app yet
- [ ] After Finish, decided Not done rows move to "Already decided" while the finished day slides out (the summary stays right). Freeze the rows too, if it shows
- [x] Correct a block ticked by mistake on a day whose review is finished: the Backlog's Recently Completed (tasks completed in the last 14 days, shown only when there are some) reopens a task by swipe, the Mac's context menu or Reopen Task in its detail. Its done blocks open again, so a past day goes back to Review, where the block gets an outcome like any missed block; the task returns to the backlog (or stays on the day it's planned), and the list says where it went. Blocks a review Done deleted (D16) don't come back, and cancelled tasks aren't listed (`docs/plans/reopen-completed.md`). Checked by hand on the iPhone simulator on the latest build: reopening from a long list and the last row, an accessibility text size, a reopened older day finished while tonight's review kept its unsaved choices, and the evening reminder closing the list. Not checked by hand: the Mac (context menu, Esc), iPad, VoiceOver, and dark mode and the detail's Reopen Task on the latest build (both checked on an earlier one)
- [ ] Decide whether ticking a block finishes the task or only the session. Lunatask and Akiflow separate the two; review-lifecycle's item 2, R6 and R7's silent Backlog come from joining them
- [ ] Record effort on blocks that weren't finished: a block carried to Tomorrow loses its actual time, so a task worked in several sessions leaves most of its effort out of the accuracy figures (review-lifecycle review)

### Step 2: Plan tomorrow

- [x] Two-pane layout: backlog left on Mac/iPad, pull-up drawer on iPhone; tomorrow's timeline fills the rest
- [x] Plan today, not only tomorrow: the Plan tab is fixed to `clock.tomorrow`, so a day that wasn't planned the evening before can't be planned that morning. Candidates: a Today · Tomorrow switch on Plan, or the backlog as a drop source on Today. Decide whether a drop may land before the now-line, and how it fits the morning gate (review unreviewed days first?)
- [x] Drag a task from the backlog onto the timeline to create a block
- [x] Ask for an estimate on drop when the task has none
- [x] Capacity bar: "6h 30m planned · 9h free" (free = visible hour range minus calendar events)
- [ ] Capacity bar: show the 14-day accuracy factor next to it ("≈8h at your recent pace"), using `EstimateAccuracy` from the review day summary (`docs/plans/review-day-summary.md`, E1). Applies to both days; on today it scales the remaining planned time. Wait until confirms left at the planned default (which read 1.0×) are understood, so the factor doesn't just echo the plan
- [x] Calendar events on Plan Tomorrow: Plan Today already shows today's events, read-only (plan-today D11). Left: show tomorrow's (`CalendarEventStore` caches one day, so widen that), and pass busy spans to both days' capacity bars. Busy rule: timed events count unless "Show As: Free"; all-day events fill the range only when explicitly busy, tentative or unavailable. Checked on the iOS 26 simulator and a Mac with real calendars: subscribed calendars report "not supported" (`.unknown`), so holidays don't count, but all-day events on calDAV calendars report busy, so one fills the whole bar: decide whether the rule should keep that. All-day events end at 23:59:59
- [ ] Capacity hours apart from the timeline's visible hours: the bar would count free time within working hours of their own (say 09:00–18:00) while the timeline keeps the wider Settings range, so the default 18h range stops reading "15h free" on a day with 3h of meetings. Changes Settings, `DayCapacity`'s range and SPEC's "visible hour range" (plan-calendar-events R8)
- [ ] If missed in daily use: "Show As" in the event details, so a counted event can be told from a free one without Calendar.app
- [ ] If missed in daily use: a per-calendar "counts as busy" option, if subscribed calendars' timed events (reported "not supported", counted as busy) take free time you don't want counted (plan-calendar-events R2; `CalendarEvent.calendarID` makes it possible)
- [ ] If missed in daily use: a marker on blocks that overlap a busy event; the bar can't see that one sits on a meeting (plan-calendar-events D4)
- [ ] If missed in daily use: event hit targets and keyboard focus, on Today and Plan
- [ ] If missed in daily use: scroll to the task after Add to … on iPhone
- [ ] If seen: coalesce `EKEventStoreChanged` bursts with a short trailing debounce, if one Calendar.app edit logs more than one refetch round or a sync burst shows as a hitch (plan-calendar-events E2); an off-main EventKit query if a round takes over 33 ms
- [x] Hide Plan's empty-day hint while a backlog drag hovers the timeline: `TimelineDrop.onHover` reports the hover that draws the drop ghost, so the hint goes when the ghost shows and returns when the drag leaves, the drop is refused, or the timeline goes away; after a drop it returns only once `handleDrop` has run, so it doesn't flash back while the payload loads. Checked on the iPhone 18 Pro simulator: the hint hides while a backlog drag's ghost is over the timeline, is back after a drag released off the timeline (over the header) with nothing planned, and is gone after a drop. Not checked: whether the hint flashes for a frame after a drop (screenshots lag by a second), a drag cancelled while still over the timeline (the hint may stay hidden if no exit is reported), the Mac and the iPad
- [x] Limit the event details' link to http, https and mailto: `EventDetails` opened any scheme an event's URL had through `Link`. Now `EventLinks.isOpenable` checks the scheme, case-insensitively; any other scheme (or none) shows as selectable secondary text. Links detected in the notes follow the same rule
- [x] Drop flow: define what happens when a task is longer than the visible hour range: it starts at the range start and the timeline widens to fit it; if it would then run past midnight, it starts early enough to end at midnight (D3 in `docs/plans/settings-hour-range.md`). Before, `Todo.plan` refused a block past midnight, so the drop, Add to Tomorrow or estimate prompt created nothing
- [x] Show the planned day's anytime blocks on Plan, with Remove: Plan's Anytime strip, on today and tomorrow, with Remove from Today/Tomorrow on open rows (a long-press menu on iOS). Today's anytime blocks can be removed until the day ends, since they aren't missed before (anytime-blocks D5)
- [x] A placed block can start at once: on now's grid line (at 14:15:30 it lands at 14:15), or, for a backlog task late in the day, when it's kept before midnight (2 h at 23:30 lands at 22:00). Remove now counts a block that starts at now's minute as not started, so it can be removed at once; a block that started earlier is still refused. Placement is unchanged (plan-today D7). The late-day case (2 h at 23:30 lands at 22:00, already past) stays refused by design (plan-today D9, anytime-blocks R10). Not checked in the running app yet
- [ ] Misses can leave Review: a missed block can be moved to a later time (or sent to anytime) and then removed. Move to Anytime then Remove works at any hour, even at 23:59 when no later time is left. If review history matters, record the miss on the block independently of where it sits now (plan-today D9)
- [x] Reveal a block placed by a menu action ("Add to …", "Move to Timeline") when it lands outside the visible part of the timeline: sighted Mac users got no feedback otherwise (VoiceOver users get an announcement). The timeline scrolls just enough to show it, with the margin a key step keeps, on Today and Plan wherever the actions exist; with Reduce Motion it jumps instead of gliding. A drop isn't revealed, since it lands where it was dropped. On iPhone, Plan's drawer can still cover the block (the iPhone item above). Checked on the iOS simulator with Plan's strip menu; not yet on the Mac, with VoiceOver's Add to …, or with Reduce Motion
- [ ] Auto-scroll during a backlog drag: on iOS the system does it, including above the iPhone drawer; the Mac scrolls at the bottom edge but not the top (spike S6)
- [x] iPhone: the backlog drawer drops to its peek height while a timeline block is dragged, so the block and the bottom auto-scroll zone don't hide under it
- [ ] Open the estimate prompt as a popover at the drop slot on Mac and iPad, not a sheet (needs an anchor from `DayTimeline`, plan D14)
- [x] A backlog row dragged onto a text field (quick entry, task detail) no longer inserts the task's raw UUID: rows drag as a private declared type that only the timeline accepts (plan R13, D8 in `docs/plans/quick-entry-keyboard.md`)
- [ ] Drag a backlog row between two Mac windows: refused for now, because the target window didn't start the drag (`hover` is nil there). Foreign text is turned away by type, so `hover` is the only thing refusing the second window
- [x] Decide what "Remove from Today" / "Remove from Tomorrow" does to a completed task's replanned block: the block is deleted and the task stays completed, in no list (review-lifecycle D2)
- [x] Ticking a task done on Today keeps its open block on tomorrow (D16 runs only in review): neither cleaned up on Today nor left to Remove. Review's Tomorrow, the only source, no longer gives an open task a second open block from today on, so a tick can't leave one behind (review-lifecycle D3, D7). Pairs made before that build stay until Remove or their day's review
- [x] D16: make the later-block cleanup independent of review row order (a done block sent to Tomorrow plus an open block of the same task marked Done): Finish applies the not-done choices before the Done ones (review-lifecycle D4)
- [x] Remove from Today or Tomorrow for sighted touch users on Plan's timeline blocks and strip rows (iPhone and iPad): a tap on a Plan block or strip row now opens its task, as on Today (the owner reversed anytime-blocks D11 on 2026-11-18; plan-open-block), and that detail has Remove from Today/Tomorrow, destructive, shown only while the block can still be removed (on today, until it starts; re-checked when tapped), with the Mac menu's announcement. It also offers Move to Anytime for a timed block and Move to Timeline for a strip row. It closes by itself when the shown day or the clock's day changes, the block goes, the evening reminder is tapped, or Review takes over the tab (a `PlanDetailGate`, since the stack kept the detail when `PlanDayView` was replaced). Holds, the grabber and the strip's long-press menu are unchanged, and Today's detail is the same. A push on Plan's stack, not a sheet. Checked on the iOS simulator (iPhone 17): tomorrow's Remove returns the task to the drawer, a started block on today has none, a tap on a selected block opens it and clears the selection, a hold still lifts, the estimate prompt appears after a detail was opened, dark mode and accessibility text size, and the detail closing when the evening start passes with Tomorrow's detail open (a test reminder at 17:59 on the app clock; the detail had stayed open before the gate); not yet checked across midnight, with a reminder tap open, a strip row tapped with a second finger during a lift, a refused Remove, VoiceOver, the Mac, iPad or a physical device
- [ ] Show an open block of a completed task differently on Plan, so a leftover reads as one (from Review's Tomorrow on a done task, or a review Done that keeps today's block); its Remove item could then read "Remove (task stays done)" (review-lifecycle review)
- [ ] Tomorrow's title goes blank once the timeline scrolls, and the large title draws under the capacity bar on overscroll: Plan now uses the inline title on iPhone with the Today · Tomorrow switch in the bar (plan-today D13). Check on a device while scrolling and overscrolling, then tick
- [x] Narrow blocks on tomorrow (no checkbox) show a clipped title instead of drawing blank
- [x] Show the "Review (n)" count on iOS (the toolbar showed only the icon)
- [x] Design pass, evening session (Phase 3 of `docs/plans/design-pass.md`): an evening cue on Today from the evening start and a badge on Plan while days wait; the step titled "Review" with the day under it; the circle as Review's done toggle; outcome chips on not-done rows with All to Tomorrow; "Tasks took 1.2× the planned time"; tomorrow's shape after the last Finish, handing into Plan; cross-fades instead of the push. Review stays a list (decided 2026-11-19). On iPad, where the floating tab bar hides the bar title, Review and tomorrow's shape show their title at the top of the list. Checked on iPhone and iPad simulators in light, dark and at accessibility text sizes, and on the Mac (Today's cue, the sidebar badge, Review); not checked: VoiceOver, Increased Contrast, the shape step on the Mac, a physical device

## Settings

- [x] Timeline hour range: a Settings window on the Mac (⌘,), a gear on Today on iPhone and iPad; the pickers offer only valid pairs (`docs/plans/settings-hour-range.md`)
- [x] Open Settings from the Plan tab on iPhone and iPad (the capacity bar's free time comes from the range)
- [x] Evening start: a Settings time (default 18:00, any minute 12:00–23:59) replaces `PlanDay.eveningHour`; Plan turns to Tomorrow and reviews today from it, and a new time applies when Settings closes (`docs/plans/evening-reminder.md`, PR 1; `docs/adr/0001-evening-start.md`)
- [x] Evening reminder (off by default): daily notification at the evening start that opens the evening session (`docs/plans/evening-reminder.md`, PR 2). Not checked on a Mac: the permission prompt, delivery and the tap's window rules (see "Spike results" there)
- [ ] Offer the evening reminder from the Plan tab, for example once after the first finished evening session: off by default and only in Settings, it's easy to miss (`docs/plans/evening-reminder.md`)
- [ ] A Snooze action on the evening reminder: a second, one-off request after a snooze length to choose (`docs/plans/evening-reminder.md`)
- [x] Choose the evening reminder's weekdays: up to seven repeating requests, one per weekday, so it stays quiet on days it doesn't apply (`docs/plans/evening-reminder.md`)
- [ ] An "Open Evening Session" App Intent, shared by Shortcuts automations, Siri, the Action button and the reminder's tap
- [ ] Evening reminder: tell the user when Focus, Scheduled Summary or notification styles that are all off will hide it (`scheduledDeliverySetting`, the per-style settings); Time Sensitive delivery once the developer account exists
- [ ] End a morning "Skip to Plan" at the evening start once Plan is on Tomorrow, if daily use shows a morning skip hiding the evening review (`docs/plans/evening-reminder.md`, was D11)
- [x] Calendar events: access status with a button to open System Settings, and which calendars show, per device; birthday calendars off until turned on (`docs/plans/calendar-settings.md`)
- [ ] "Open System Settings" on the iOS 26 simulator lands on the Settings app's root, not Daily Planner's page; check on a device

## Device & input

- [x] Keyboard shortcuts on Mac/iPad: ⌘N new task, return to save. Not checked yet: the iPad's hold-⌘ shortcut list (the simulator wouldn't show it) and a physical keyboard
- [ ] App-wide undo (⌘Z, shake) through `ModelContext.undoManager` for ticks, moves, resizes, Remove, plan drops and Backlog Complete/Delete, not review Finish. Deferred past 0.1.0: a tick toggles and a move can be dragged back. Pitfall: `DailyPlannerApp` attaches the container as an instance (`.modelContainer(container)`), which has no `isUndoEnabled`, so the undo manager must be set on the main context by hand
- [ ] Re-check block drag versus scrolling, and dragging a task out of Plan Tomorrow's drawer (it passed on the simulator), on a physical iPhone
- [x] ⌥↑/⌥↓ move and ⌥⇧↑/⌥⇧↓ resize the focused block via `.onKeyPress`, using `BlockDrag.stepped*`; return opens its task (`BlockKeyCommand`). Blocks that move or open take focus, on Today and Plan; on the Mac only through Tab with Keyboard Navigation on, so clicks leave no ring. A held key moves the drag ghost and saves once on key up; the timeline scrolls to keep the block in view. Not checked yet: the keys, focus and ring in the running Mac app, and an iPad with a hardware keyboard

## Sync

- [ ] Store days time-zone independently (before the CloudKit switch): `Block.day`/`DayReview.day` are local-midnight instants that shift a day when the time zone changes. Also: `DayClock` only redraws views when the start of today moves, so switching between zones that agree today but differed in the past can leave past-day grouping stale until the next redraw. `DayEvents.interval(of:)` is the one place calendar events turn a day into instants
- [x] Backlog reorder: midpoint insertion before CloudKit, one record write per move; when neighbours are tied or out of `Double` precision, only the rows around the gap are respaced (see `docs/plans/backlog-reorder.md`)
- [x] Clamp block lengths before the CloudKit switch: `DayCapacity`'s planned sum, block end minutes and drags count each length as one minute to a day (`BlockLength`) and add without trapping, so a corrupt synced `plannedMinutes` can't crash the Plan or Today tab
- [ ] Decide how Finish treats a stored actual time outside today's range before the CloudKit switch: it writes the clamped value back (issue #11's repair), so an older build re-reviewing a day would cut down a time a newer build allows. Writing back only times the user changed keeps both builds' values
- [ ] Sync the evening start before the CloudKit switch: it decides from when today can be reviewed, so devices must agree; the reminder toggle stays per device (`docs/plans/evening-reminder.md` D8)
- [ ] Switch to CloudKit (`.automatic`) and add iCloud/CloudKit entitlements once the Apple Developer account exists

## Release 0.1.0

- [x] Design pass, release blocker: all four phases of `docs/plans/design-pass.md`. Phase 4 (2026-11-19) polished the whole path on iPhone, iPad and Mac (light, dark, accessibility sizes) and re-ran the critique: 24/40 → 31 → **33/40**, no P1 or P2 left. Left as P3: undo has no on-screen affordance (shake or ⌘Z), Review's footer is tall at accessibility sizes, iPad Plan's short date format. Not checked: tomorrow's shape after Finish, Increased Contrast, undo invoked in the running app, a physical device
- [ ] App icon: replace the placeholder with real artwork (1024 px for iOS, 512 and 1024 px for the Mac slots in `Assets.xcassets/AppIcon.appiconset`). The placeholder is generated: white timeline bars and a red now-line on blue; the Mac versions carry their own rounded shape and shadow. Not looked at in a Dock yet
- [ ] Signing: set a Personal Team in Xcode for device builds, and do not commit a team ID. Free provisioning expires after 7 days on iOS: run again from Xcode to re-sign in place, and never delete the app, since it holds the only copy of the data
- [ ] Backup before the first install: quit the app and copy the Mac store folder (the `.store` file with its `-wal` and `-shm` files); confirm a device backup exists
- [ ] Tag the release commit `v0.1.0`, so a `VersionedSchema` V1 can be rebuilt exactly from it when the first non-additive model change comes. Until then SwiftData's automatic lightweight migration covers additive changes
- [ ] Mac app checks (Release build): first launch creates the store and a relaunch keeps the data; the calendar prompt, events greyed, Settings status and Open System Settings; the evening reminder's permission, delivery and the tap opening the evening session (also with no window open); ⌘N and ⌘,; block drag and resize near the edges auto-scroll; R9 keeps the grid still; Add to Today / Move to Timeline reveals an off-screen block; Tab to a block, then ⌥↑/⌥↓, ⌥⇧↑/⌥⇧↓ and return, with the focus ring only from the keyboard; the block hint shows once, with the Mac wording; the Finish bar in a narrow window; Recently Completed (the context menu's Reopen, Esc, the sheet's size); Plan's task detail (a click and the menu's Open, Remove and the moves in it)
- [ ] Physical iPhone checks: hold-to-lift versus scrolling; dragging a task out of Plan's drawer; edge auto-scroll; short block select and grabber resize; Plan's inline title while scrolling and overscrolling Tomorrow; Open System Settings lands on the app's page; the calendar prompt and reminder delivery; day rollover and the morning gate after a skipped evening; a tap on a Plan block opens its task, and Remove there
- [ ] iPad with a hardware keyboard: the hold-⌘ list shows ⌘N; Tab/⇧Tab and ↑/↓ in quick entry; block keys and focus; the hint; the selection grabber; all four orientations; Recently Completed and Plan's task detail in both layouts
- [ ] VoiceOver (Mac and iPhone): the hint stays hidden; row and block actions (Add to …, Move to Anytime/Timeline, Remove, move and resize steps) work and announce; Reduce Motion jumps instead of gliding; narrow blocks open; large Dynamic Type on the Finish bar and quick entry; Reopen as a row action, and its line being read; opening a Plan block and the refused Remove's announcement
- [ ] The two late additions together, on the release build (each was checked only on its own branch): with a task's detail open on Plan and tonight's review part way through, reopen a task done on an already-reviewed day, then go to Review. The detail closes, the older day is reviewed first, and tonight's choices are still there afterwards. Also: Plan's detail across midnight, and a second finger on an Anytime row while a block is lifted

## After 0.1.0

- [ ] Show an error screen instead of `fatalError` when the `ModelContainer` can't be created. Never offer reset or delete: today the app crash-loops but keeps the store
- [ ] Add `PrivacyInfo.xcprivacy` (UserDefaults, reason CA92.1) before any App Store or TestFlight distribution
- [ ] Turn on App Sandbox for the Mac before Mac App Store distribution
- [ ] Tell the user when Complete, Delete, reorder or a checklist edit fails to save; today only quick entry and review Finish do, the others log
- [ ] CI that runs the macOS test guard from `.gstack/pregate.json`
- [ ] A String Catalog, if the app is ever localised
- [ ] Evening reminder weekday buttons are 30 pt circles, under the 44 pt touch target
- [ ] A Debug-only bundle ID, so Debug and Release stop sharing UserDefaults (settings, the morning-gate day) and scheduled reminders on the Mac; today only the store and tips are separate. It makes a Debug build a second app on a device, with its own data and its own calendar permission
- [ ] Two compiler warnings left: `PlanBacklogList.swift:34` (the drag closure captures a `Todo`, which isn't `Sendable`) and `PlanTests.swift:244` (an unused `#require` result)
- [ ] Cosmetic: on an empty day an hour gridline runs through the hint text ("Drag a backlog task here…"), on Today and Plan
