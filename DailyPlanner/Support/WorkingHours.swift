import Foundation

/// The hours the capacity bar counts free time in, in wall-clock hours,
/// apart from the hours the timeline shows (`TimelineHours`).
///
/// Stored per device in `UserDefaults` under `startKey`/`endKey`, like
/// `TimelineHours`, and edited in Settings. Not synced: it changes what the
/// bar reads, not how synced data is read (ADR 0001).
nonisolated struct WorkingHours: Equatable, Sendable {
    static let startKey = "capacityStartHour"
    static let endKey = "capacityEndHour"
    static let defaultStart = 9
    static let defaultEnd = 18
    static let `default` = WorkingHours(start: defaultStart, end: defaultEnd)

    /// First working hour, 0...23.
    let start: Int
    /// The hour work ends, 1...24, always greater than `start`.
    let end: Int

    /// Falls back to the default pair as a whole when the pair is invalid,
    /// as `TimelineHours` does.
    init(start: Int, end: Int) {
        if (0...23).contains(start), (1...24).contains(end), end > start {
            self.start = start
            self.end = end
        } else {
            self.start = Self.defaultStart
            self.end = Self.defaultEnd
        }
    }

    /// The starts Settings offers: every hour before `end`.
    var startChoices: ClosedRange<Int> { 0...(end - 1) }
    /// The ends Settings offers: every hour after `start`, up to 24 (midnight).
    var endChoices: ClosedRange<Int> { (start + 1)...24 }

    /// These hours with a new start, clamped to `startChoices`, so the result
    /// is the pair asked for and never the fallback default.
    func with(start: Int) -> WorkingHours {
        WorkingHours(start: min(max(start, startChoices.lowerBound), startChoices.upperBound), end: end)
    }

    /// These hours with a new end, clamped to `endChoices`.
    func with(end: Int) -> WorkingHours {
        WorkingHours(start: start, end: min(max(end, endChoices.lowerBound), endChoices.upperBound))
    }

    /// The wall-clock minutes free time counts in: these hours, within the
    /// hours the timeline shows (pass the Settings day, unwidened), since
    /// no block can be placed outside them. Empty when the two don't meet.
    ///
    /// The day runs on into the next morning, so these hours can fall there
    /// too (a day starting at 19:00 works 9–18 tomorrow). One range counts:
    /// today's or the next morning's, whichever is longer, today's on a tie.
    func counted(within visible: TimelineHours) -> Range<Int> {
        let today = overlap(start * 60..<end * 60, visible)
        let nextMorning = overlap((start + 24) * 60..<(end + 24) * 60, visible)
        return nextMorning.count > today.count ? nextMorning : today
    }

    private func overlap(_ hours: Range<Int>, _ visible: TimelineHours) -> Range<Int> {
        let lower = max(hours.lowerBound, visible.startMinute)
        // Never below `lower`: a backwards range traps.
        return lower..<max(lower, min(hours.upperBound, visible.endMinute))
    }

    /// Stores the working hours once, at launch, when they aren't stored
    /// yet: a copy of the timeline range if it was changed from the default
    /// (before these existed, narrowing it was the way to make the capacity
    /// bar count working hours), otherwise the default. Writing the default
    /// too is what makes this run once, so a timeline changed later isn't
    /// copied.
    static func migrate(_ defaults: UserDefaults) {
        guard defaults.object(forKey: startKey) == nil || defaults.object(forKey: endKey) == nil else { return }
        // The range as builds before the 24-hour day stored it: an end hour
        // too, 6–24 by default. An invalid pair read as that default.
        let start = defaults.object(forKey: TimelineHours.startKey) as? Int ?? 6
        let end = defaults.object(forKey: TimelineHours.legacyEndKey) as? Int ?? 24
        let isCustom = (0...23).contains(start) && (1...24).contains(end) && end > start && (start, end) != (6, 24)
        let hours = isCustom ? WorkingHours(start: start, end: end) : .default
        defaults.set(hours.start, forKey: startKey)
        defaults.set(hours.end, forKey: endKey)
    }
}
