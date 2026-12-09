import Dispatch
import Foundation
import SwiftUI
import Testing

/// `OpenURLAction.fallbackCompletion`: the completion handed to
/// `openURL(_:completion:)`. On the Mac, SwiftUI calls it on LaunchServices'
/// queue, not the main thread; a main-actor closure there traps.
@Suite("Open URL fallback")
@MainActor
struct OpenURLFallbackTests {
    private let fallback = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!

    /// Called off the main thread with `false`, it opens the fallback, on
    /// the main actor.
    @Test func aRefusedLinkOpensTheFallbackFromABackgroundQueue() async {
        let opened = await withCheckedContinuation { (done: CheckedContinuation<URL, Never>) in
            let completion = OpenURLAction.fallbackCompletion(fallback) { url in
                MainActor.assertIsolated()
                done.resume(returning: url)
            }
            DispatchQueue(label: "com.apple.launchservices.open-queue").async { completion(false) }
        }
        #expect(opened == fallback)
    }

    /// An accepted link opens nothing else.
    @Test func anAcceptedLinkOpensNoFallback() async {
        let opens = OpenCount()
        let completion = OpenURLAction.fallbackCompletion(fallback) { _ in opens.value += 1 }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue(label: "open-queue").async {
                completion(true)
                done.resume()
            }
        }
        // Let any hop the completion started reach the main actor first.
        await Task.yield()
        #expect(opens.value == 0)
    }
}

@MainActor
private final class OpenCount {
    var value = 0
}
