import SwiftUI

/// Esc (and ⌘. on iPad) with no Cancel button on screen: an invisible,
/// zero-size button holding the cancel shortcut, hidden from VoiceOver and
/// out of keyboard focus (Tab and Full Keyboard Access never land on it),
/// whose own escape gesture dismisses. For a prompt without Cancel, where
/// the system may not dismiss on Esc.
struct CancelShortcut: View {
    let action: () -> Void

    var body: some View {
        Button("Cancel", action: action)
            .keyboardShortcut(.cancelAction)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
            .focusable(false)
    }
}
