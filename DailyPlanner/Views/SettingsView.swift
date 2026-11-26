import SwiftUI

#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The app's settings: when the evening session starts, the hour range Timeline
/// and Plan show, the working hours the capacity bar counts, and which
/// calendar events Timeline shows.
///
/// A window of its own on the Mac (Daily Planner › Settings…, ⌘,), with a
/// General and a Calendars tab. On iPhone and iPad it's the Settings tab;
/// there the calendars are a row that pushes their list.
struct SettingsView: View {
    /// Nil in previews without one; the calendar part then doesn't show.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?

    var body: some View {
        #if os(macOS)
        TabView {
            Form {
                EveningSettingsSection()
                WeeklyGoalsSettingsSection()
                TimelineSettingsSection()
                WorkingHoursSettingsSection()
            }
            .formStyle(.grouped)
                .tabItem { Label("General", systemImage: "gearshape") }
            Form {
                if let calendarEvents {
                    CalendarAccessSection(store: calendarEvents, header: "Access")
                    if calendarEvents.access == .granted {
                        CalendarToggleSections(store: calendarEvents)
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Calendars", systemImage: "calendar") }
        }
        .task { calendarEvents?.listCalendars() }
        #else
        Form {
            EveningSettingsSection()
            WeeklyGoalsSettingsSection()
            TimelineSettingsSection()
            WorkingHoursSettingsSection()
            if let calendarEvents {
                CalendarAccessSection(store: calendarEvents, header: "Calendar Events") {
                    if calendarEvents.access == .granted {
                        NavigationLink {
                            Form { CalendarToggleSections(store: calendarEvents) }
                                .formStyle(.grouped)
                                .navigationTitle("Calendars")
                        } label: {
                            LabeledContent("Calendars", value: CalendarList(calendarEvents.calendars).summary(calendarEvents.selection))
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task { calendarEvents?.listCalendars() }
        #endif
    }
}

/// When the evening starts, and the optional reminder at that time on the days
/// you choose. From the start, not before, Plan switches to Tomorrow and
/// reviews today. A new time applies to Plan when Settings closes
/// (`EveningSessionHandling`), so nothing here touches Plan; the reminder
/// moves at once.
///
/// First, because it shapes the app's core habit and the iOS sheet opens at
/// the medium detent, where a section below Timeline's long footer would
/// start below the fold.
private struct EveningSettingsSection: View {
    @AppStorage(EveningTime.key) private var startMinute = EveningTime.defaultMinute
    /// The stored choice, for display. Its one writer is the service
    /// (`setOn(_:)`), which keeps the turn-on, abandon and store rules in one
    /// place.
    @AppStorage(EveningReminderRequest.isOnKey) private var reminderIsOn = false
    /// The reminder's days. Written here, like the start, followed by a
    /// reconcile; no stored value reads as every day.
    @AppStorage(EveningReminderWeekdays.key) private var weekdaysRaw = EveningReminderWeekdays.all.rawValue

    /// Nil in previews without one: the toggle then shows off and disabled.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    @Environment(\.openURL) private var openURL

    /// The start in force: a corrupt stored value reads as the default, so
    /// the picker never shows a time Plan isn't using.
    private var evening: EveningTime {
        EveningTime(minuteOfDay: startMinute)
    }

    /// The picker binds to a `Date`, and only its time of day counts. A fixed
    /// mid-January day, not today, so a range built per render can't straddle
    /// midnight and no DST change falls on it.
    private static let pickerDay = Calendar.current.startOfDay(
        for: Date(timeIntervalSinceReferenceDate: 15 * 86400 + 12 * 3600)
    )

    private var bounds: ClosedRange<Date> {
        let earliest = EveningTime(minuteOfDay: EveningTime.range.lowerBound)
        let latest = EveningTime(minuteOfDay: EveningTime.range.upperBound)
        return earliest.date(on: Self.pickerDay)...latest.date(on: Self.pickerDay)
    }

    private var weekdays: EveningReminderWeekdays {
        EveningReminderWeekdays(rawValue: weekdaysRaw)
    }

    private var status: EveningReminderStatus {
        guard let reminder else {
            return EveningReminderStatus(
                access: .checking, isOn: false, weekdays: weekdays, request: .idle, schedule: .ok, platform: .current
            )
        }
        return EveningReminderStatus(
            access: reminder.access, isOn: reminderIsOn, weekdays: weekdays, request: reminder.request,
            schedule: reminder.schedule, platform: .current
        )
    }

    var body: some View {
        let status = status
        Section {
            // The setter clamps into the range, so a half-typed Mac segment
            // never stores a time outside it (D2).
            DatePicker(
                "Starts",
                selection: Binding(
                    get: { evening.date(on: Self.pickerDay) },
                    set: {
                        startMinute = EveningTime(date: $0).minuteOfDay
                        reminder?.reconcile()
                    }
                ),
                in: bounds,
                displayedComponents: .hourAndMinute
            )
            // Timeline has a "Starts" row too.
            .accessibilityLabel("Evening session starts")

            Toggle(isOn: Binding(get: { status.toggleIsOn }, set: { reminder?.setOn($0) })) {
                VStack(alignment: .leading, spacing: Spacing.half) {
                    // The same words as the accessibility label, so Voice
                    // Control's "Tap Evening reminder" finds it.
                    Text("Evening reminder")
                    if let line = status.line {
                        // Static text, so nothing is announced as time passes.
                        Text(line)
                            .font(TypeScale.footnote)
                            .foregroundStyle(status.lineIsError ? AnyShapeStyle(Palette.error) : AnyShapeStyle(.secondary))
                    }
                }
            }
            .disabled(reminder == nil || !status.toggleIsEnabled)
            .accessibilityLabel("Evening reminder")
            .accessibilityHint(status.hint ?? status.line ?? "")

            // Only while the toggle shows On: the days mean nothing otherwise.
            if status.toggleIsOn {
                ReminderWeekdayPicker(weekdays: weekdays) { weekday, isOn in
                    weekdaysRaw = weekdays.with(weekday, on: isOn).rawValue
                    reminder?.reconcile()
                }
                .disabled(reminder == nil || !status.toggleIsEnabled)
            }

            if status.showsSettingsButton {
                Button("Open System Settings", action: openNotificationSettings)
            }
        } header: {
            Text("Evening Session")
        } footer: {
            Text("From this time, not before, Plan switches to Tomorrow and reviews today. Any time from \(TimelineHours.label(forMinute: EveningTime.range.lowerBound)) to \(TimelineHours.label(forMinute: EveningTime.range.upperBound)); a new time applies when you leave Settings. Focus and notification settings can delay or hide the reminder.")
        }
    }

    /// The app's notification page, falling back to the general one when the
    /// system doesn't take the specific link.
    private func openNotificationSettings() {
        #if os(iOS)
        let url = URL(string: UIApplication.openNotificationSettingsURLString)
        let fallback = URL(string: UIApplication.openSettingsURLString)
        #else
        // `id=` isn't documented: if it's ignored the pane's root opens. The
        // bundle id comes from the bundle, so a scratch build lands on its own page.
        let pane = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        let url = URL(string: Bundle.main.bundleIdentifier.map { "\(pane)?id=\($0)" } ?? pane)
        let fallback = URL(string: pane)
        #endif
        guard let url else { return }
        openURL(url) { accepted in
            if !accepted, let fallback { openURL(fallback) }
        }
    }
}

/// The reminder's days: one round button per weekday, in the locale's order
/// (Monday first in most of Europe, Sunday in the US).
///
/// A chosen day is bold in a tinted circle with a tint ring; the others are a
/// plain thin outline. The letter is always `.primary`, never white on the
/// tint, so it stays readable with any accent (the Mac's Yellow too), and the
/// fill, ring and weight mark the state without relying on the tint's
/// contrast.
private struct ReminderWeekdayPicker: View {
    let weekdays: EveningReminderWeekdays
    let set: (_ weekday: Int, _ isOn: Bool) -> Void

    /// The visible circle: seven fit an iPhone SE row with room between.
    private static let circleSide: CGFloat = 30
    /// The iOS tap target around each circle: 44 pt square, or the button's
    /// equal share of the row where that is narrower (43 pt on an iPhone
    /// SE). The height beyond the circle is taken back out of the layout, so
    /// the row keeps its height and the hit area reaches into its padding.
    private static let hitSide: CGFloat = 44

    private let calendar = Calendar.current
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if os(macOS)
        LabeledContent("Days") { buttons }
        #else
        // No label: seven buttons need the row's whole width at iPhone SE size.
        buttons
        #endif
    }

    private var buttons: some View {
        HStack(spacing: buttonSpacing) {
            ForEach(EveningReminderWeekdays.ordered(firstWeekday: calendar.firstWeekday), id: \.self) { weekday in
                let isOn = weekdays.contains(weekday)
                Button { set(weekday, !isOn) } label: {
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1])
                        .font(TypeScale.footnote.weight(isOn ? .bold : .regular))
                        .foregroundStyle(.primary)
                        .frame(width: Self.circleSide, height: Self.circleSide)
                        .background {
                            if isOn {
                                Circle().fill(Palette.accentWash(in: colorScheme))
                                Circle().strokeBorder(.tint, lineWidth: 2)
                            } else {
                                Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
                            }
                        }
                        #if os(iOS)
                        // At most 44 pt wide, narrower where the row's share
                        // is less, so on an iPad's wide row a tap far from
                        // the circle doesn't count.
                        .frame(maxWidth: Self.hitSide, minHeight: Self.hitSide)
                        .contentShape(Rectangle())
                        #else
                        .contentShape(Circle())
                        #endif
                }
                .buttonStyle(.plain)
                #if os(iOS)
                .padding(.vertical, -(Self.hitSide - Self.circleSide) / 2)
                // Equal cells across the row, each target centred in its own.
                .frame(maxWidth: .infinity)
                #endif
                .accessibilityLabel(calendar.weekdaySymbols[weekday - 1])
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
        // Seven fixed circles: a bigger size wouldn't fit an iPhone SE row.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reminder days")
    }

    /// None on iOS, where the buttons' hit areas meet and the circles keep
    /// their gaps; the Mac's pointer needs only the circles.
    private var buttonSpacing: CGFloat {
        #if os(iOS)
        0
        #else
        Spacing.xs
        #endif
    }
}

extension EveningReminderStatus.Platform {
    static var current: Self {
        #if os(macOS)
        .macOS
        #else
        .iOS
        #endif
    }
}

/// The planning day: the weekday on which the evening session also closes the
/// week and sets the next one's goals, or Off. Off keeps the day, since the
/// goal week still runs from it. Plan takes a change when Settings closes,
/// with the evening start (`PlanActivation`); the Goals tab follows at once.
private struct WeeklyGoalsSettingsSection: View {
    @AppStorage(PlanningDay.key) private var weekday = PlanningDay.default.weekday
    @AppStorage(WeeklyPlanning.offKey) private var isOff = false

    private let calendar = Calendar.current

    /// The picker's tag: a weekday, or 0 for Off.
    private var selection: Binding<Int> {
        Binding {
            isOff ? 0 : PlanningDay(weekday: weekday).weekday
        } set: { new in
            if new == 0 {
                isOff = true
            } else {
                weekday = new
                isOff = false
            }
        }
    }

    var body: some View {
        let planningDay = PlanningDay(weekday: weekday)
        Section {
            Picker("Planning day", selection: selection) {
                Text("Off").tag(0)
                ForEach(EveningReminderWeekdays.ordered(firstWeekday: calendar.firstWeekday), id: \.self) { day in
                    Text(calendar.weekdaySymbols[day - 1]).tag(day)
                }
            }
        } header: {
            Text("Weekly Goals")
        } footer: {
            let first = calendar.weekdaySymbols[planningDay.firstWeekday - 1]
            let last = calendar.weekdaySymbols[planningDay.weekday - 1]
            if isOff {
                Text("The evening session doesn't ask for the week's goals. Set and close them in Goals. The goal week runs from \(first) to \(last).")
            } else {
                Text("On this day the evening session also closes the week and sets the next one's goals. The goal week runs from \(first) to \(last). A new day applies when you leave Settings.")
            }
        }
    }
}

/// The hour range Today and Plan Tomorrow show.
private struct TimelineSettingsSection: View {
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd

    /// The range the timelines use: a corrupt stored pair reads as the
    /// default, so the pickers never show hours the timelines aren't showing.
    private var hours: TimelineHours {
        TimelineHours(start: startHour, end: endHour)
    }

    var body: some View {
        Section {
            // Each lists only hours that keep the pair valid, so no pick
            // can make the timelines fall back to the default.
            Picker("Starts", selection: Binding(get: { hours.start }, set: { save(hours.with(start: $0)) })) {
                ForEach(hours.startChoices, id: \.self) { Text(TimelineHours.label(forHour: $0)).tag($0) }
            }
            Picker("Ends", selection: Binding(get: { hours.end }, set: { save(hours.with(end: $0)) })) {
                ForEach(hours.endChoices, id: \.self) { Text(TimelineHours.endLabel(forHour: $0)).tag($0) }
            }
        } header: {
            Text("Timeline")
        } footer: {
            Text("The hours Timeline and Plan show. A block outside them still shows: the timeline grows to fit it.")
        }
    }

    /// Writes both keys, so a corrupt stored pair heals on the first edit
    /// instead of snapping back to the default. The start goes first: with a
    /// valid stored pair, every pair in between is then valid too.
    private func save(_ new: TimelineHours) {
        startHour = new.start
        endHour = new.end
    }
}

/// The hours Plan's capacity bar counts free time in, apart from the hours
/// the timeline shows. Only the part the timeline shows counts
/// (`WorkingHours.counted(within:)`), which the footer says when it isn't
/// all of them.
private struct WorkingHoursSettingsSection: View {
    @AppStorage(WorkingHours.startKey) private var startHour = WorkingHours.defaultStart
    @AppStorage(WorkingHours.endKey) private var endHour = WorkingHours.defaultEnd
    @AppStorage(TimelineHours.startKey) private var timelineStart = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var timelineEnd = TimelineHours.defaultEnd

    /// The hours the bar uses: a corrupt stored pair reads as the default.
    private var hours: WorkingHours {
        WorkingHours(start: startHour, end: endHour)
    }

    var body: some View {
        Section {
            // Valid pairs only, as Timeline's pickers. The labels repeat
            // Timeline's, so VoiceOver gets ones that say which hours.
            Picker("Starts", selection: Binding(get: { hours.start }, set: { save(hours.with(start: $0)) })) {
                ForEach(hours.startChoices, id: \.self) { Text(TimelineHours.label(forHour: $0)).tag($0) }
            }
            .accessibilityLabel("Working hours start")
            Picker("Ends", selection: Binding(get: { hours.end }, set: { save(hours.with(end: $0)) })) {
                ForEach(hours.endChoices, id: \.self) { Text(TimelineHours.endLabel(forHour: $0)).tag($0) }
            }
            .accessibilityLabel("Working hours end")
        } header: {
            Text("Working Hours")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        let lead = "Plan's capacity bar counts free time in these hours, less calendar events."
        let counted = hours.counted(within: TimelineHours(start: timelineStart, end: timelineEnd))
        if counted.isEmpty {
            return "\(lead) The timeline shows none of them, so no time counts as free."
        }
        guard counted != hours.start * 60..<hours.end * 60 else { return lead }
        let start = TimelineHours.label(forMinute: counted.lowerBound)
        let end = counted.upperBound == 24 * 60 ? "midnight" : TimelineHours.label(forMinute: counted.upperBound)
        return "\(lead) Only \(start) to \(end) counts: the timeline doesn't show the rest."
    }

    /// Writes both keys, start first, as Timeline's section does.
    private func save(_ new: WorkingHours) {
        startHour = new.start
        endHour = new.end
    }
}

/// Calendar access: its status, what can change it, and on iOS the calendars
/// row below (`rows`).
private struct CalendarAccessSection<Rows: View>: View {
    let store: CalendarEventStore
    let header: String
    @ViewBuilder var rows: Rows

    var body: some View {
        Section {
            LabeledContent("Access", value: store.access.status)
            rows
            if let action = store.access.action {
                CalendarAccessButton(store: store, action: action, title: action.title)
            }
        } header: {
            Text(header)
        } footer: {
            if let explanation = store.access.explanation { Text(explanation) }
        }
    }
}

extension CalendarAccessSection where Rows == EmptyView {
    init(store: CalendarEventStore, header: String) {
        self.init(store: store, header: header) { EmptyView() }
    }
}

/// One section per account, with a checkbox (Mac) or toggle (iOS) and the
/// colour for each calendar.
private struct CalendarToggleSections: View {
    let store: CalendarEventStore

    var body: some View {
        let sections = CalendarList(store.calendars).sections
        if sections.isEmpty {
            Section {
                Text("No calendars")
                    .foregroundStyle(.secondary)
            } footer: {
                footer
            }
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.calendars) { calendar in
                    Toggle(isOn: Binding(
                        get: { store.selection.isShown(calendar) },
                        set: { store.setShown($0, for: calendar) }
                    )) {
                        Label {
                            Text(calendar.title)
                        } icon: {
                            Circle()
                                .fill(TimelineStyle.eventBar(calendar.color))
                                .frame(width: 10, height: 10)
                        }
                    }
                    #if os(macOS)
                    .toggleStyle(.checkbox)
                    #endif
                }
            } header: {
                Text(section.accountTitle.isEmpty ? "Untitled Account" : section.accountTitle)
            } footer: {
                if section.id == sections.last?.id { footer }
            }
        }
    }

    private var footer: some View {
        Text("Daily Planner can't see which calendars you've hidden in the Calendar app. Calendars turned off here don't show on Timeline or Plan, and don't count against free time.")
    }
}

#if os(macOS)
/// Posts `.settingsClosed` when the window it sits in closes. The Mac's
/// Settings window is hidden rather than torn down, so `onDisappear` may never
/// fire there; `NSWindow.willCloseNotification` does, for the red button and
/// ⌘W alike.
///
/// Its own type, not `HostWindowReader`, so the Settings window never counts
/// as a main window for ⌘N.
struct SettingsCloseReader: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ReaderView() }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class ReaderView: NSView {
        /// Observed once per window, so Settings reopening doesn't add a second.
        private weak var observed: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window !== observed else { return }
            if let observed { NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: observed) }
            observed = window
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: window
            )
        }

        @objc private func windowWillClose(_ note: Notification) {
            // Ends editing first, so a half-typed time commits to the setting
            // before the main windows read it.
            (note.object as? NSWindow)?.makeFirstResponder(nil)
            // The next turn, so the commit has landed.
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .settingsClosed, object: nil)
            }
        }
    }
}
#endif

// MARK: - Previews

#if DEBUG
/// Settings over its own defaults, so a preview never edits the real range,
/// with the daily reminder in a fixed state (`reminder` and `reminderOn`).
private struct SettingsPreview: View {
    let defaults: UserDefaults
    let calendarEvents = CalendarEventStore(fixedEvents: SampleEvents.events(now: .now))
    let reminder: EveningReminder

    init(
        hours: TimelineHours = .default, working: WorkingHours = .default, evening: EveningTime = .default,
        access: NotificationAccess = .notDetermined, request: EveningReminderMachine.RequestState = .idle,
        schedule: EveningReminderMachine.ScheduleState = .ok, reminderOn: Bool = false,
        weekdays: EveningReminderWeekdays = .all
    ) {
        defaults = UserDefaults(
            suiteName: "SettingsPreview.\(hours.start)-\(hours.end).\(working.start)-\(working.end).\(evening.minuteOfDay).\(access).\(request).\(schedule).\(reminderOn).\(weekdays.rawValue)"
        )!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
        defaults.set(working.start, forKey: WorkingHours.startKey)
        defaults.set(working.end, forKey: WorkingHours.endKey)
        defaults.set(evening.minuteOfDay, forKey: EveningTime.key)
        defaults.set(reminderOn, forKey: EveningReminderRequest.isOnKey)
        defaults.set(weekdays.rawValue, forKey: EveningReminderWeekdays.key)
        reminder = EveningReminder(fixedAccess: access, request: request, schedule: schedule)
    }

    var body: some View {
        #if os(iOS)
        NavigationStack { SettingsView().navigationTitle("Settings") }
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
            .environment(reminder)
        #else
        SettingsView()
            .frame(width: 460)
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
            .environment(reminder)
        #endif
    }
}

#Preview("Default") {
    SettingsPreview()
}

#Preview("Workday") {
    SettingsPreview(hours: TimelineHours(start: 9, end: 17))
}

#Preview("Working hours past the timeline") {
    SettingsPreview(hours: TimelineHours(start: 10, end: 16))
}

#Preview("Working hours off the timeline") {
    SettingsPreview(hours: TimelineHours(start: 19, end: 24))
}

// The daily reminder, one preview per row of the status table. "Asking" reads
// as the platform it runs on: no line on iOS, the banner hint on the Mac.

/// The first moment after launch: the stored choice, disabled.
#Preview("Reminder, checking") {
    SettingsPreview(access: .checking, reminderOn: true)
}

#Preview("Reminder, not asked") {
    SettingsPreview(access: .notDetermined)
}

#Preview("Reminder, asking") {
    SettingsPreview(access: .notDetermined, request: .requesting)
}

#Preview("Reminder, allowed, on") {
    SettingsPreview(access: .granted, reminderOn: true)
}

/// Weekdays only (Monday to Friday).
#Preview("Reminder, allowed, weekdays") {
    SettingsPreview(access: .granted, reminderOn: true, weekdays: EveningReminderWeekdays(2...6))
}

#Preview("Reminder, allowed, no days") {
    SettingsPreview(access: .granted, reminderOn: true, weekdays: .none)
}

#Preview("Reminder, allowed, off") {
    SettingsPreview(access: .granted)
}

#Preview("Reminder, denied, on") {
    SettingsPreview(access: .denied, reminderOn: true)
}

#Preview("Reminder, denied, off") {
    SettingsPreview(access: .denied)
}

/// The unsigned Mac build: no button, since System Settings wouldn't help.
#Preview("Reminder, not allowed for this build") {
    SettingsPreview(access: .denied, request: .turnOnFailed(.notAllowedForBuild))
}

#Preview("Reminder, turning on failed") {
    SettingsPreview(access: .notDetermined, request: .turnOnFailed(.other(domain: "UNErrorDomain", code: 3)))
}

#Preview("Reminder, scheduling failed") {
    SettingsPreview(
        access: .granted, schedule: .scheduleFailed(domain: "UNErrorDomain", code: 1), reminderOn: true
    )
}

/// A 21:30 evening start at the largest text size, with the longest status
/// line: nothing truncates, the footer wraps, and the button stays reachable.
/// (iPhone SE width: pick that device for the canvas; the sheet takes the
/// device's width.)
#Preview("Evening 21:30, accessibility5") {
    SettingsPreview(
        evening: EveningTime(minuteOfDay: 21 * 60 + 30), access: .granted,
        schedule: .scheduleFailed(domain: "UNErrorDomain", code: 1), reminderOn: true
    )
    .dynamicTypeSize(.accessibility5)
}

#Preview("Evening 21:30, denied, accessibility5") {
    SettingsPreview(evening: EveningTime(minuteOfDay: 21 * 60 + 30), access: .denied, reminderOn: true)
        .dynamicTypeSize(.accessibility5)
}
#endif
