import SwiftUI

#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The app's settings: when the evening session starts, the hour range Today
/// and Plan show, and which calendar events Today shows.
///
/// A window of its own on the Mac (Daily Planner › Settings…, ⌘,), with a
/// General and a Calendars tab. On iPhone and iPad it opens as
/// `SettingsSheet` from Today's toolbar, since the tab bar holds only
/// Backlog, Today and Plan; there the calendars are a row that pushes their
/// list, since the sheet opens at the medium detent.
struct SettingsView: View {
    /// Nil in previews without one; the calendar part then doesn't show.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?

    var body: some View {
        #if os(macOS)
        TabView {
            Form {
                EveningSettingsSection()
                TimelineSettingsSection()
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
            TimelineSettingsSection()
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

/// When the evening starts. From then, not before, Plan switches to Tomorrow
/// and reviews today. A new time applies when Settings closes
/// (`EveningSessionHandling`), so nothing here touches Plan.
///
/// First, because it shapes the app's core habit and the iOS sheet opens at
/// the medium detent, where a section below Timeline's long footer would
/// start below the fold.
private struct EveningSettingsSection: View {
    @AppStorage(EveningTime.key) private var startMinute = EveningTime.defaultMinute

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

    var body: some View {
        Section {
            // The setter clamps into the range, so a half-typed Mac segment
            // never stores a time outside it (D2).
            DatePicker(
                "Starts",
                selection: Binding(
                    get: { evening.date(on: Self.pickerDay) },
                    set: { startMinute = EveningTime(date: $0).minuteOfDay }
                ),
                in: bounds,
                displayedComponents: .hourAndMinute
            )
            // Timeline has a "Starts" row too.
            .accessibilityLabel("Evening session starts")
        } header: {
            Text("Evening Session")
        } footer: {
            Text("From this time, not before, Plan switches to Tomorrow and reviews today. Any time from \(TimelineHours.label(forMinute: EveningTime.range.lowerBound)) to \(TimelineHours.label(forMinute: EveningTime.range.upperBound)); a new time applies when you close Settings.")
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
            Text("The hours Today and Plan Tomorrow show, and the hours the capacity bar counts as free. A block outside them still shows: the timeline grows to fit it.")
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

/// Calendar access: its status, what can change it, and on iOS the calendars
/// row below (`rows`).
private struct CalendarAccessSection<Rows: View>: View {
    let store: CalendarEventStore
    let header: String
    @ViewBuilder var rows: Rows

    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            LabeledContent("Access", value: store.access.status)
            rows
            if let action = store.access.action {
                Button(action.title) { perform(action) }
            }
        } header: {
            Text(header)
        } footer: {
            if let explanation = store.access.explanation { Text(explanation) }
        }
    }

    private func perform(_ action: CalendarAccess.Action) {
        switch action {
        case .requestAccess:
            Task { await store.requestAccessIfNeeded() }
        case .openSystemSettings:
            #if os(iOS)
            // The app's own page, with its Calendars row.
            let url = URL(string: UIApplication.openSettingsURLString)
            #else
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
            #endif
            if let url { openURL(url) }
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
        Text("Daily Planner can't see which calendars you've hidden in the Calendar app. Calendars turned off here don't show on Today.")
    }
}

#if os(iOS)
/// `SettingsView` in a sheet with a title and a close button.
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsView()
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        // On the outer stack, so it fires when the sheet goes, not when a
        // pushed page does (the Calendars list).
        .onDisappear { NotificationCenter.default.post(name: .settingsClosed, object: nil) }
    }
}
#else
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
/// Settings over its own defaults, so a preview never edits the real range.
private struct SettingsPreview: View {
    let defaults: UserDefaults
    let calendarEvents = CalendarEventStore(fixedEvents: SampleEvents.events(now: .now))

    init(hours: TimelineHours = .default, evening: EveningTime = .default) {
        defaults = UserDefaults(
            suiteName: "SettingsPreview.\(hours.start)-\(hours.end).\(evening.minuteOfDay)"
        )!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
        defaults.set(evening.minuteOfDay, forKey: EveningTime.key)
    }

    var body: some View {
        #if os(iOS)
        Color.clear.sheet(isPresented: .constant(true)) { SettingsSheet() }
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
        #else
        SettingsView()
            .frame(width: 460)
            .defaultAppStorage(defaults)
            .environment(calendarEvents)
        #endif
    }
}

#Preview("Default") {
    SettingsPreview()
}

#Preview("Workday") {
    SettingsPreview(hours: TimelineHours(start: 9, end: 17))
}

/// A 21:30 evening start at the largest text size: nothing truncates, and
/// the footer wraps. (iPhone SE width: pick that device for the canvas; the
/// sheet takes the device's width.)
#Preview("Evening 21:30, accessibility5") {
    SettingsPreview(evening: EveningTime(minuteOfDay: 21 * 60 + 30))
        .dynamicTypeSize(.accessibility5)
}
#endif
