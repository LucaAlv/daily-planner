import SwiftUI

/// The task details open in a sheet that the evening session's opening
/// closes, Recently Completed, so the sheet writes their title and notes
/// drafts before it closes (#220). The Mac then takes a pushed detail down
/// without `onDisappear`, and a detail that watched the session itself could
/// lose the race with the sheet closing.
final class SheetDrafts {
    private var commits: [UUID: () -> Void] = [:]

    /// A detail appeared: `commit` writes its drafts. Again for the same
    /// detail replaces the first.
    func add(_ detail: UUID, commit: @escaping () -> Void) {
        commits[detail] = commit
    }

    /// The detail closed, and wrote its drafts itself.
    func remove(_ detail: UUID) {
        commits[detail] = nil
    }

    /// The sheet is about to close: every detail still open writes.
    func commitAll() {
        for commit in commits.values { commit() }
    }
}

extension EnvironmentValues {
    /// Set only inside a sheet that the session's opening closes. Other task
    /// details keep their drafts as it opens: they stay open, and writing
    /// could put an untouched copy over what another window just saved.
    @Entry var sheetDrafts: SheetDrafts?
}
