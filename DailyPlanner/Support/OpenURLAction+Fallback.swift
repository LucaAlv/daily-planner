import SwiftUI

extension OpenURLAction {
    /// Opens `url`, or `fallback` when the system doesn't take `url`.
    func callAsFunction(_ url: URL, fallback: URL?) {
        self(url, completion: Self.fallbackCompletion(fallback) { self($0) })
    }

    /// The completion for `openURL(_:completion:)` that opens `fallback`
    /// when the link wasn't accepted.
    ///
    /// On the Mac, SwiftUI calls the completion on LaunchServices' queue,
    /// not the main thread. A closure written inline in a view is main-actor
    /// isolated, and Swift's isolation check traps there, so this one is
    /// nonisolated and hops to the main actor to open the fallback.
    nonisolated static func fallbackCompletion(
        _ fallback: URL?, open: @escaping @MainActor @Sendable (URL) -> Void
    ) -> @Sendable (_ accepted: Bool) -> Void {
        { accepted in
            guard !accepted, let fallback else { return }
            Task { @MainActor in open(fallback) }
        }
    }
}
