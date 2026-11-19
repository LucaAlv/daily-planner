import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Runs a calendar access action: the system prompt while access isn't
/// determined, or the page in System Settings where access can be turned on.
/// Settings, Today's empty day and Plan's capacity bar all ask through it, so
/// the prompt only ever follows a tap on a button that says what it's for.
struct CalendarAccessButton: View {
    let store: CalendarEventStore
    let action: CalendarAccess.Action
    let title: String

    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(title, action: perform)
    }

    private func perform() {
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
