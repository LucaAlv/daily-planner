#if os(macOS)
import AppKit
import SwiftUI

/// Settings' Agents tab: lets Claude Code and other agents on this Mac use
/// the app (`MCPServerController`), and gives them what they need to connect.
struct MCPSettingsSection: View {
    let server: MCPServerController

    var body: some View {
        MCPSettingsContent(
            build: server.build, isOn: server.isOn, state: server.state, isRetrying: server.isRetrying,
            stillFailed: server.stillFailed, command: server.shownCommand,
            recommendsNewToken: server.recommendsNewToken, replaceFailure: server.replaceFailure,
            setOn: server.setOn, retry: server.retry, replaceToken: server.replaceToken,
            copyCommand: { Self.copy(server.command) }, copyToken: { Self.copy(server.token?.value) }
        )
    }

    /// Copies a secret: kept off the owner's other devices, and marked so
    /// that clipboard managers leave it out of their history.
    private static func copy(_ secret: String?) {
        guard let secret else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setString(secret, forType: .string)
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        pasteboard.writeObjects([item])
    }
}

/// The tab's sections, from values, so previews show every state without a
/// server.
private struct MCPSettingsContent: View {
    let build: MCPServerBuild
    let isOn: Bool
    let state: MCPServerController.State
    var isRetrying = false
    var stillFailed = false
    /// With the token hidden.
    let command: String
    let recommendsNewToken: Bool
    let replaceFailure: String?
    var setOn: (Bool) -> Void = { _ in }
    var retry: () -> Void = {}
    var replaceToken: () -> Void = {}
    var copyCommand: () -> Void = {}
    var copyToken: () -> Void = {}

    @State private var confirmsReplacing = false

    var body: some View {
        let line = state.line(for: build)
        Section {
            Toggle(isOn: Binding(get: { isOn }, set: { setOn($0) })) {
                VStack(alignment: .leading, spacing: Spacing.half) {
                    // The same words as the accessibility label, for Voice
                    // Control.
                    Text("Allow local agents")
                    if let line {
                        Text(line)
                            .font(TypeScale.footnote)
                            .foregroundStyle(state.isError ? AnyShapeStyle(Palette.error) : AnyShapeStyle(.secondary))
                    }
                }
            }
            .accessibilityLabel("Allow local agents")
            .accessibilityHint(line ?? "")

            if state.canRetry {
                // Beside the button, so the row keeps its height.
                HStack(spacing: Spacing.s) {
                    Button("Try Again", action: retry).disabled(isRetrying)
                    if stillFailed {
                        Text(MCPServerController.State.stillFailedLine)
                            .font(TypeScale.footnote)
                            .foregroundStyle(Palette.error)
                    }
                }
                .onChange(of: stillFailed) {
                    if stillFailed { announceEdit(MCPServerController.State.stillFailedLine) }
                }
            }
        } footer: {
            Text("Claude Code and other agents on this Mac can read and change your tasks and goals while Daily Planner is open. They don't ask here first.")
        }

        if state == .running {
            Section {
                LabeledContent("Address") {
                    Text(verbatim: "http://\(build.address)\(MCPRequestGate.path)").textSelection(.enabled)
                }
                VStack(alignment: .leading, spacing: Spacing.s) {
                    // Code, so monospaced. Not selectable: copied by hand it
                    // would have dots for the token.
                    Text(verbatim: command)
                        .font(TypeScale.footnote.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Claude Code command, token hidden")
                    HStack(spacing: Spacing.s) {
                        MCPCopyButton(title: "Copy Command", action: copyCommand)
                        MCPCopyButton(title: "Copy Token", action: copyToken)
                        Spacer()
                        Button("New Token…") { confirmsReplacing = true }
                    }
                    if let replaceFailure {
                        Text(replaceFailure)
                            .font(TypeScale.footnote)
                            .foregroundStyle(Palette.error)
                    }
                    if recommendsNewToken {
                        Text("Another program had this port and may have been sent the token. Make a new one to be safe.")
                            .font(TypeScale.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Connect an Agent")
            } footer: {
                Text("Paste the command into Terminal to add Daily Planner to Claude Code. Other agents need the address and the token.")
            }
            .confirmationDialog("Replace the token?", isPresented: $confirmsReplacing, titleVisibility: .visible) {
                Button("Replace Token", action: replaceToken)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Connected agents stop working until you add them again.")
            }
        }
    }
}

/// Says "Copied" in its own place for a moment, and to VoiceOver.
private struct MCPCopyButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    @State private var copies = 0
    @State private var showsCopied = false

    var body: some View {
        Button {
            action()
            copies += 1
            AccessibilityNotification.Announcement("Copied").post()
        } label: {
            // The title keeps the button's width.
            Text(title)
                .opacity(showsCopied ? 0 : 1)
                .overlay { if showsCopied { Text("Copied") } }
        }
        .accessibilityLabel(title)
        .task(id: copies) {
            guard copies > 0 else { return }
            showsCopied = true
            // Cancelled by the next copy, which keeps it showing.
            guard (try? await Task.sleep(for: .seconds(1.5))) != nil else { return }
            showsCopied = false
        }
    }
}

// MARK: - Previews

private struct MCPSettingsPreview: View {
    var state: MCPServerController.State
    var isRetrying = false
    var stillFailed = false
    var replaced = false
    var recommendsNewToken = false
    var replaceFailure: String?

    var body: some View {
        let build = MCPServerBuild(isDebug: false)
        let add = build.addCommand(token: nil)
        Form {
            MCPSettingsContent(
                build: build, isOn: state != .off, state: state, isRetrying: isRetrying, stillFailed: stillFailed,
                command: replaced ? "\(build.removeCommand)\n\(add)" : add,
                recommendsNewToken: recommendsNewToken, replaceFailure: replaceFailure
            )
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }
}

#Preview("Off") { MCPSettingsPreview(state: .off) }
#Preview("Running") { MCPSettingsPreview(state: .running) }
#Preview("Running, new token advised") { MCPSettingsPreview(state: .running, recommendsNewToken: true) }
#Preview("Running, token replaced, next save failed") {
    MCPSettingsPreview(state: .running, replaced: true, replaceFailure: "Couldn't save the token (-34).")
}
#Preview("Store failed") { MCPSettingsPreview(state: .storeUnavailable) }
#Preview("Port taken") { MCPSettingsPreview(state: .portTaken) }
#Preview("Port taken, trying again") { MCPSettingsPreview(state: .portTaken, isRetrying: true) }
#Preview("Port taken, still") { MCPSettingsPreview(state: .portTaken, stillFailed: true) }
#Preview("Unsigned") { MCPSettingsPreview(state: .unsigned) }
#Preview("Keychain error") { MCPSettingsPreview(state: .tokenUnreadable(-25308)) }
#endif
