import SwiftUI

#if os(iOS)
import UIKit
#endif

/// The app's settings: the hour range Today and Plan Tomorrow show, and which
/// calendar events Today shows.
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
            Form { TimelineSettingsSection() }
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
    }
}
#endif

// MARK: - Previews

#if DEBUG
/// Settings over its own defaults, so a preview never edits the real range.
private struct SettingsPreview: View {
    let defaults: UserDefaults
    let calendarEvents = CalendarEventStore(fixedEvents: SampleEvents.events(now: .now))

    init(hours: TimelineHours = .default) {
        defaults = UserDefaults(suiteName: "SettingsPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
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
#endif
