import Foundation

/// Brings the stored settings up to date at launch, before anything reads
/// them.
enum LaunchSettings {
    /// Returns false, having read and written nothing, when the device is
    /// still locked after a restart (`AppStore.isLockedByDevice`); the app
    /// must quit then. The settings are as unreadable as the store: each
    /// reads as missing, so `WorkingHours.migrate` would save its default
    /// over the hours someone chose, and this process could go on reading
    /// them as missing after the unlock.
    static func migrate(isLocked: Bool, in defaults: UserDefaults) -> Bool {
        guard !isLocked else { return false }
        StoredDay.migrate(in: defaults)
        WorkingHours.migrate(defaults)
        return true
    }
}
