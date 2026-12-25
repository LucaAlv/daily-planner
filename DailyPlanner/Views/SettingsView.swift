import SwiftData
import SwiftUI

#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The app's settings: when the evening session starts, the hour range Timeline
/// and Plan show, the working hours the capacity bar counts, which calendar
/// events Timeline shows, the checklist templates, whether iCloud sync works,
/// and on the Mac whether local agents can use the app. A small label says
/// which build this is.
///
/// A window of its own on the Mac (Daily Planner › Settings…, ⌘,), with a
/// General, a Calendars, a Templates, an iCloud and an Agents tab. On iPhone and iPad
/// it's the Settings tab; there the templates and the calendars are rows
/// that push their lists, and iCloud Sync is the last section, with the version
/// label under it. The Mac pins that label to the bottom of General.
struct SettingsView: View {
    /// Nil in previews without one; the calendar part then doesn't show.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    /// Nil in previews without one; iCloud Sync then doesn't show.
    @Environment(SyncStatusMonitor.self) private var syncStatus: SyncStatusMonitor?
    #if os(macOS)
    /// The Mac's Settings open whether or not the store did. Nil in previews.
    @Environment(AppStore.self) private var store: AppStore?
    /// Nil in previews without one; the Agents tab then doesn't show.
    @Environment(MCPServerController.self) private var mcpServer: MCPServerController?
    /// This window's alert for a failed save of a checklist template. On
    /// iPhone and iPad Settings is a tab, under the main window's.
    @State private var saveFailures = SaveFailureHost()
    #endif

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
            // Pinned: at the end of the form it would sit below the fold.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BuildLabelView()
                    .padding(.vertical, Spacing.s)
                    .background(.bar)
                    .overlay(alignment: .top) { Divider() }
            }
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
            Group {
                // The only tab that reads the store.
                if let store {
                    StoreGate(store: store) { NavigationStack { ChecklistTemplatesView() } }
                } else {
                    NavigationStack { ChecklistTemplatesView() }
                }
            }
                .tabItem { Label("Templates", systemImage: "list.bullet.clipboard") }
            // A tab of its own: last in General it would sit below the fold.
            if let syncStatus {
                Form { SyncSettingsSection(status: syncStatus.status(storeIsOpen: store?.failure == nil)) }
                    .formStyle(.grouped)
                    .tabItem { Label("iCloud", systemImage: "icloud") }
            }
            if let mcpServer {
                Form { MCPSettingsSection(server: mcpServer) }
                    .formStyle(.grouped)
                    .tabItem { Label("Agents", systemImage: "terminal") }
            }
        }
        // Outside the tabs: a template name is saved as its tab goes.
        .hostsSaveFailures(saveFailures)
        .task { calendarEvents?.listCalendars() }
        #else
        Form {
            EveningSettingsSection()
            WeeklyGoalsSettingsSection()
            TimelineSettingsSection()
            WorkingHoursSettingsSection()
            ChecklistTemplatesSettingsSection()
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
            if let syncStatus {
                // The Settings tab only shows once the store is open.
                SyncSettingsSection(status: syncStatus.status(storeIsOpen: true))
            }
            Section {} footer: { BuildLabelView() }
        }
        .formStyle(.grouped)
        .task { calendarEvents?.listCalendars() }
        #endif
    }
}

/// Which build this is (`BuildLabel`), selectable so it can go in a bug report.
private struct BuildLabelView: View {
    var body: some View {
        Text(BuildLabel.current.lines().joined(separator: "\n"))
            .font(TypeScale.footnote)
            // The colour, not the style, which would dim a footer's text twice.
            .foregroundStyle(Color.secondary)
            .multilineTextAlignment(.center)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
    }
}

/// The checklist templates, on a page of their own: iOS only; the Mac has a
/// Templates tab.
private struct ChecklistTemplatesSettingsSection: View {
    @Query private var templates: [ChecklistTemplate]

    var body: some View {
        Section {
            NavigationLink {
                ChecklistTemplatesView()
            } label: {
                LabeledContent("Checklist Templates", value: templates.isEmpty ? "None" : "\(templates.count)")
            }
        }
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
                access: .checking, isOn: false, weekdays: weekdays, request: .idle, schedule: .ok, delivery: .normal,
                platform: .current
            )
        }
        return EveningReminderStatus(
            access: reminder.access, isOn: reminderIsOn, weekdays: weekdays, request: reminder.request,
            schedule: reminder.schedule, delivery: reminder.delivery, platform: .current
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
        openURL(url, fallback: fallback)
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

/// The day start: each day on Timeline and Plan runs the 24 hours from it,
/// into the next morning.
private struct TimelineSettingsSection: View {
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart

    /// The day the timelines use: a corrupt stored start reads as the
    /// default, so the picker never shows an hour the timelines aren't using.
    private var hours: TimelineHours { .day(startingAt: startHour) }

    var body: some View {
        Section {
            Picker("Day Starts", selection: Binding(get: { hours.start }, set: { startHour = $0 })) {
                ForEach(TimelineHours.dayStartChoices, id: \.self) { Text(TimelineHours.label(forHour: $0)).tag($0) }
            }
        } header: {
            Text("Timeline")
        } footer: {
            Text("Each day on Timeline and Plan runs 24 hours from this time, until \(TimelineHours.label(forHour: hours.start)) the next morning, so a late night stays on the evening's day. A block outside it still shows: the timeline grows to fit it.")
        }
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
        let counted = hours.counted(within: .day(startingAt: timelineStart))
        if counted.isEmpty {
            return "\(lead) The timeline shows none of them, so no time counts as free."
        }
        guard counted.count != (hours.end - hours.start) * 60 else { return lead }
        let start = TimelineHours.label(forMinute: counted.lowerBound)
        let end = counted.upperBound % (24 * 60) == 0 ? "midnight" : TimelineHours.label(forMinute: counted.upperBound)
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

/// Whether iCloud sync works (`SyncStatus`): the state, what it means for
/// the person's data and what to do, and in the footer what signing out of
/// iCloud does to this device's data. All of it static text, so nothing is
/// announced or animated when the status changes; every red state is named in
/// words too.
private struct SyncSettingsSection: View {
    let status: SyncStatus
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.half) {
                // The value in the system's value style: a tint would read
                // as something to tap.
                LabeledContent("Status", value: status.value)
                if let explanation = status.explanation {
                    Text(explanation)
                        .font(TypeScale.footnote)
                        .foregroundStyle(status.isError ? AnyShapeStyle(Palette.error) : AnyShapeStyle(.secondary))
                }
            }
            // One element with an explicit value, so VoiceOver reads the
            // status and its line under a label that says which status.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("iCloud sync status")
            .accessibilityValue([status.value, status.explanation].compactMap(\.self).joined(separator: ". "))

            if status.showsSettingsButton {
                Button("Open System Settings", action: openAppleAccountSettings)
                    .accessibilityHint("Opens Apple Account settings")
            }

            // A row of its own, not part of the Status one: its own
            // separator, VoiceOver element and wrapping. Only when iCloud's
            // key-value store can't take the settings it carries.
            if let note = status.settingsNote {
                VStack(alignment: .leading, spacing: Spacing.half) {
                    LabeledContent("Evening & Weekly", value: note.value)
                    Text(note.explanation)
                        .font(TypeScale.footnote)
                        .foregroundStyle(Palette.error)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Evening and weekly settings sync status")
                .accessibilityValue("\(note.value). \(note.explanation)")
            }
        } header: {
            Text("iCloud Sync")
        } footer: {
            if !status.footer.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    ForEach(status.footer, id: \.self) { Text($0) }
                }
            }
        }
    }

    /// The Apple Account pane. Its id isn't documented; System Settings opens
    /// on any `x-apple.systempreferences:` link, an unknown pane included.
    private func openAppleAccountSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings") else { return }
        openURL(url)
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
    let syncStatus: SyncStatusMonitor

    init(
        hours: TimelineHours = .default, working: WorkingHours = .default, evening: EveningTime = .default,
        access: NotificationAccess = .notDetermined, request: EveningReminderMachine.RequestState = .idle,
        schedule: EveningReminderMachine.ScheduleState = .ok, delivery: NotificationDelivery = .normal,
        reminderOn: Bool = false, weekdays: EveningReminderWeekdays = .all, sync: SyncState = .preview(events: [(.import, nil)])
    ) {
        defaults = UserDefaults(
            suiteName: "SettingsPreview.\(hours.start).\(working.start)-\(working.end).\(evening.minuteOfDay).\(access).\(request).\(schedule).\(delivery.isVisible)\(delivery.isSummarized).\(reminderOn).\(weekdays.rawValue)"
        )!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(working.start, forKey: WorkingHours.startKey)
        defaults.set(working.end, forKey: WorkingHours.endKey)
        defaults.set(evening.minuteOfDay, forKey: EveningTime.key)
        defaults.set(reminderOn, forKey: EveningReminderRequest.isOnKey)
        defaults.set(weekdays.rawValue, forKey: EveningReminderWeekdays.key)
        reminder = EveningReminder(fixedAccess: access, request: request, schedule: schedule, delivery: delivery)
        syncStatus = SyncStatusMonitor(fixed: sync)
    }

    var body: some View {
        #if os(iOS)
        NavigationStack { SettingsView().navigationTitle("Settings") }
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
            .environment(reminder)
            .environment(syncStatus)
        #else
        SettingsView()
            .frame(width: 460)
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
            .environment(reminder)
            .environment(syncStatus)
        #endif
    }
}

#Preview("Default") {
    SettingsPreview()
}

#Preview("Day starting at noon") {
    SettingsPreview(hours: .day(startingAt: 12))
}

#Preview("Working hours the next morning") {
    SettingsPreview(hours: .day(startingAt: 19))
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

#Preview("Reminder, allowed, hidden") {
    SettingsPreview(
        access: .granted, delivery: NotificationDelivery(isVisible: false, isSummarized: false), reminderOn: true
    )
}

#Preview("Reminder, allowed, summarised") {
    SettingsPreview(
        access: .granted, delivery: NotificationDelivery(isVisible: true, isSummarized: true), reminderOn: true
    )
}

#Preview("Reminder, hidden, accessibility5") {
    SettingsPreview(
        access: .granted, delivery: NotificationDelivery(isVisible: false, isSummarized: false), reminderOn: true
    )
    .dynamicTypeSize(.accessibility5)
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
// iCloud Sync, one section per row of the status table, alone in a Form: it's
// last on iOS, so in full Settings it would be off screen. Each preview shows
// the platform it runs on (the iOS path in the line, or the Mac's button).

extension SyncState {
    /// A state reached the way the monitor reaches it: the account's answer,
    /// then these finished events in order.
    static func preview(
        _ account: SyncAccount = .available, events: [(SyncEventKind, SyncProblem?)] = [],
        keyValueStoreReasons: [Int?] = []
    ) -> SyncState {
        var state = SyncState()
        if account != .checking { state.accountRead(account, generation: state.beginCheck()) }
        for (kind, problem) in events { state.record(kind, error: problem) }
        for reason in keyValueStoreReasons { state.keyValueStoreChanged(reason: reason) }
        return state
    }

    /// Every row of the table, in its order.
    static let previewRows: [(name: String, syncs: Bool, state: SyncState)] = [
        ("1 Off", false, .preview()),
        ("2 Checking, account", true, .preview(.checking)),
        ("3 iCloud Off", true, .preview(.noAccount)),
        ("4 Restricted", true, .preview(.restricted)),
        ("5 Sign-In Needed, account", true, .preview(.temporarilyUnavailable)),
        ("6 Couldn't Check", true, .preview(.couldNotDetermine)),
        ("7 Storage Full", true, .preview(events: [(.setup, nil), (.export, .storageFull)])),
        ("8 Sign-In Needed, event", true, .preview(events: [(.setup, nil), (.import, .notAuthenticated)])),
        ("9a Setup failed", true, .preview(events: [(.setup, .other(domain: NSCocoaErrorDomain, code: 134_400))])),
        ("9 Not Syncing", true, .preview(events: [(.setup, nil), (.import, .other(domain: "CKErrorDomain", code: 15))])),
        ("9 Not Syncing, storage hint", true, .preview(events: [(.setup, nil), (.export, .unexplained)])),
        ("10 Waiting for Network", true, .preview(events: [(.export, .offline)])),
        ("10b iCloud Busy", true, .preview(events: [(.import, .busy)])),
        ("11 On", true, .preview(events: [(.import, nil)])),
        ("12 Settings Not Syncing", true, .preview(
            events: [(.setup, nil), (.import, nil)], keyValueStoreReasons: [NSUbiquitousKeyValueStoreQuotaViolationChange]
        )),
        ("12b Storage Full + Settings Not Syncing", true, .preview(
            events: [(.setup, nil), (.export, .storageFull)], keyValueStoreReasons: [NSUbiquitousKeyValueStoreQuotaViolationChange]
        )),
        ("2b Checking, nothing worked yet", true, .preview()),
    ]
}

private struct SyncSectionPreview: View {
    let rows: [(name: String, syncs: Bool, state: SyncState)]

    var body: some View {
        Form {
            ForEach(rows.indices, id: \.self) { index in
                SyncSettingsSection(status: SyncStatus(syncs: rows[index].syncs, state: rows[index].state, platform: .current))
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        .frame(width: 460)
        #endif
    }

    init(_ names: String...) {
        rows = SyncState.previewRows.filter { names.isEmpty || names.contains($0.name) }
    }
}

// The table in four parts, each fitting an iPhone screen. Dark, Increased
// Contrast and text sizes come from the canvas's variants.

#Preview("Sync, rows 1–5") {
    SyncSectionPreview("1 Off", "2 Checking, account", "3 iCloud Off", "4 Restricted", "5 Sign-In Needed, account")
}

#Preview("Sync, rows 6–9a") {
    SyncSectionPreview("6 Couldn't Check", "7 Storage Full", "8 Sign-In Needed, event", "9a Setup failed")
}

#Preview("Sync, rows 9–10") {
    SyncSectionPreview("9 Not Syncing", "9 Not Syncing, storage hint", "10 Waiting for Network")
}

#Preview("Sync, rows 10b–2b") {
    SyncSectionPreview("10b iCloud Busy", "11 On", "2b Checking, nothing worked yet")
}

#Preview("Sync, rows 12–12b, settings") {
    SyncSectionPreview("12 Settings Not Syncing", "12b Storage Full + Settings Not Syncing")
}

/// In place: last on iOS, its own tab on the Mac.
#Preview("Sync, in Settings, storage full") {
    SettingsPreview(sync: .preview(events: [(.setup, nil), (.export, .storageFull)]))
}

/// The longest line (iOS: with the path) at the largest text size: nothing
/// truncates. (iPhone SE width: pick that device for the canvas.)
#Preview("Sync, storage hint, accessibility5") {
    SyncSectionPreview("9 Not Syncing, storage hint")
        .dynamicTypeSize(.accessibility5)
}

#Preview("Sync, storage full, accessibility5") {
    SyncSectionPreview("7 Storage Full")
        .dynamicTypeSize(.accessibility5)
}

#Preview("Sync, settings quota, accessibility5") {
    SyncSectionPreview("12b Storage Full + Settings Not Syncing")
        .dynamicTypeSize(.accessibility5)
}
#endif
