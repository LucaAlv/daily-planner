import SwiftUI

/// The app's settings: for now, the hour range Today and Plan Tomorrow show.
///
/// A window of its own on the Mac (Daily Planner › Settings…, ⌘,). On iPhone
/// and iPad it opens as `SettingsSheet` from Today's toolbar, since the tab bar
/// holds only Backlog, Today and Plan.
struct SettingsView: View {
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd

    /// The range the timelines use: a corrupt stored pair reads as the
    /// default, so the pickers never show hours the timelines aren't showing.
    private var hours: TimelineHours {
        TimelineHours(start: startHour, end: endHour)
    }

    var body: some View {
        Form {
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
        .formStyle(.grouped)
    }

    /// Writes both keys, so a corrupt stored pair heals on the first edit
    /// instead of snapping back to the default. The start goes first: with a
    /// valid stored pair, every pair in between is then valid too.
    private func save(_ new: TimelineHours) {
        startHour = new.start
        endHour = new.end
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

    init(hours: TimelineHours = .default) {
        defaults = UserDefaults(suiteName: "SettingsPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        #if os(iOS)
        Color.clear.sheet(isPresented: .constant(true)) { SettingsSheet() }
            .defaultAppStorage(defaults)
        #else
        SettingsView()
            .frame(width: 420)
            .defaultAppStorage(defaults)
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
