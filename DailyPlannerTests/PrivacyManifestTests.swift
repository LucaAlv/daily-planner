import Foundation
import Testing

/// The privacy manifests App Store Connect checks at upload. A malformed
/// plist or a missing required-reason entry would only show up as a rejected
/// build, so these read the files from the repository.
// Value: protects=each target's PrivacyInfo.xcprivacy parses and declares the
// required-reason APIs the code calls, with no tracking; fails_when=the XML
// breaks, an entry or reason code is dropped, or tracking is turned on;
// why_new=nothing read the manifests before; seam=none; no_claim=that the
// lists are complete for code added later (a new API still needs an entry)
@Suite("Privacy manifests")
struct PrivacyManifestTests {
    #if os(macOS) || targetEnvironment(simulator)
    private func manifest(_ path: String) throws -> [String: Any] {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: path)
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        return try #require(plist as? [String: Any])
    }

    /// API category to its declared reason codes.
    private func reasons(_ manifest: [String: Any]) throws -> [String: [String]] {
        let entries = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        var reasons: [String: [String]] = [:]
        for entry in entries {
            let type = try #require(entry["NSPrivacyAccessedAPIType"] as? String)
            reasons[type] = try #require(entry["NSPrivacyAccessedAPITypeReasons"] as? [String])
        }
        return reasons
    }

    /// UserDefaults holds the app's own settings; `EveningReminder` times
    /// snooze and presence with `ProcessInfo.systemUptime`.
    @Test func theAppDeclaresItsRequiredReasonAPIs() throws {
        let app = try manifest("DailyPlanner/PrivacyInfo.xcprivacy")
        #expect(app["NSPrivacyTracking"] as? Bool == false)
        #expect((app["NSPrivacyTrackingDomains"] as? [String])?.isEmpty == true)
        #expect((app["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        #expect(try reasons(app) == [
            "NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"],
            "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1"],
        ])
    }

    /// The widget extension calls no required-reason API today.
    @Test func theWidgetExtensionDeclaresNone() throws {
        let widgets = try manifest("DailyPlannerWidgets/PrivacyInfo.xcprivacy")
        #expect(widgets["NSPrivacyTracking"] as? Bool == false)
        #expect(try reasons(widgets).isEmpty)
    }
    #endif
}
