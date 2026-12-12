/// New Template opens its editor even when the create failed to save, and the
/// editor tells the user once. Its `.task` runs again whenever the editor
/// reappears (a Settings tab switch on the Mac), by when a later save may have
/// saved the template, so the opening failure must not be reported again.
/// Kept out of the view so tests can drive it.
struct OpeningSaveFailure: Equatable {
    private var reported = false

    /// Shows `alert` for the failure the editor opened with, the first time only.
    mutating func report(opensWithFailure: Bool, into alert: inout SaveFailureAlert) {
        guard opensWithFailure, !reported else { return }
        reported = true
        alert.report()
    }
}
