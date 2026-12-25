import Foundation
import Testing

/// The version label in Settings (`BuildLabel`), which tells two builds with
/// the same version number apart.
@Suite("Build label")
struct BuildLabelTests {
    /// 25 December 2026, 14:03 UTC.
    let built = Date(timeIntervalSince1970: 1_798_207_380)

    func lines(_ stamp: BuildStamp?) -> [String] {
        BuildLabel(version: "0.1.0", stamp: stamp)
            .lines(locale: Locale(identifier: "en_GB"), timeZone: .gmt)
    }

    @Test func aBuildFromMainNamesItsCommitAndTime() {
        let stamp = BuildStamp(commit: "1b6ed7c", branch: "main", hasUncommittedChanges: false, built: built)
        #expect(lines(stamp) == ["Version 0.1.0 (1b6ed7c)", "Built 25 Dec 2026 at 14:03"])
    }

    @Test func aBuildFromAnotherBranchNamesTheBranch() {
        let stamp = BuildStamp(commit: "4b04dcd", branch: "claude/catch-up-127", hasUncommittedChanges: false, built: built)
        #expect(lines(stamp) == ["Version 0.1.0 (4b04dcd)", "Branch claude/catch-up-127", "Built 25 Dec 2026 at 14:03"])
    }

    @Test func uncommittedChangesShowNextToTheCommit() {
        let stamp = BuildStamp(commit: "1b6ed7c", branch: "main", hasUncommittedChanges: true, built: built)
        #expect(lines(stamp).first == "Version 0.1.0 (1b6ed7c + uncommitted changes)")
    }

    @Test func aBuildOutsideGitShowsTheVersionAndTime() {
        let stamp = BuildStamp(commit: nil, branch: nil, hasUncommittedChanges: false, built: built)
        #expect(lines(stamp) == ["Version 0.1.0", "Built 25 Dec 2026 at 14:03"])
    }

    @Test func aBuildWithoutAStampShowsTheVersion() {
        #expect(lines(nil) == ["Version 0.1.0"])
    }
}
