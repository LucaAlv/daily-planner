import Foundation

/// What a build was made from. `scripts/stamp-build` writes it into the app
/// as it's built.
struct BuildStamp: Decodable, Equatable {
    /// The short hash. Nil when the source wasn't a git checkout.
    var commit: String?
    /// Nil when no branch was checked out, only a commit.
    var branch: String?
    var hasUncommittedChanges: Bool
    var built: Date
}

/// The version label at the end of Settings. The version number stays the same
/// from build to build, so the label also says what the build was made from.
struct BuildLabel {
    let version: String
    let stamp: BuildStamp?

    /// The branch is left out for main, which most builds come from.
    func lines(locale: Locale = .current, timeZone: TimeZone = .current) -> [String] {
        guard let stamp else { return ["Version \(version)"] }
        var lines = ["Version \(version)"]
        if let commit = stamp.commit {
            lines[0] += " (\(commit)\(stamp.hasUncommittedChanges ? " + uncommitted changes" : ""))"
        }
        if let branch = stamp.branch, branch != "main" {
            lines.append("Branch \(branch)")
        }
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone)
        lines.append("Built \(stamp.built.formatted(style))")
        return lines
    }
}

extension BuildLabel {
    /// The running app's label.
    static let current = BuildLabel(bundle: .main)

    init(bundle: Bundle) {
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        stamp = bundle.url(forResource: "BuildStamp", withExtension: "plist")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? PropertyListDecoder().decode(BuildStamp.self, from: $0) }
    }
}
