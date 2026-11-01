import Foundation

/// Estimate presets, limits and formatting, shared by quick entry, Review and
/// (later) the capacity bar.
nonisolated enum Estimate {
    static let presets = [15, 30, 60, 120]
    /// Custom starts here when no preset is selected: the first value no preset covers.
    static let customDefault = 45
    static let step = 15
    /// A UI limit for the custom stepper; the model stores any positive estimate.
    static let range = 15...720

    /// "15m", "1h", "1h 30m". Fixed English rather than a locale-dependent
    /// format style, so it matches the button labels.
    static func short(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        return switch (hours, rest) {
        case (0, _): "\(rest)m"
        case (_, 0): "\(hours)h"
        default: "\(hours)h \(rest)m"
        }
    }

    /// "15 minutes", "1 hour 30 minutes", for VoiceOver.
    static func spoken(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        let parts = [
            hours > 0 ? "\(hours) \(hours == 1 ? "hour" : "hours")" : nil,
            rest > 0 || hours == 0 ? "\(rest) \(rest == 1 ? "minute" : "minutes")" : nil,
        ]
        return parts.compactMap(\.self).joined(separator: " ")
    }
}

/// What quick entry will stamp on the next captured todo: nothing, a preset,
/// or a custom value from the stepper.
nonisolated enum EstimateChoice: Equatable, Sendable {
    case none
    case preset(Int)
    case custom(Int)

    /// The choice that shows a stored estimate: a preset when it is one,
    /// otherwise Custom with the value as stored, not clamped to
    /// `Estimate.range`, so showing an estimate never changes it.
    init(minutes: Int?) {
        switch minutes {
        case let minutes? where Estimate.presets.contains(minutes): self = .preset(minutes)
        case let minutes? where minutes > 0: self = .custom(minutes)
        default: self = .none
        }
    }

    var minutes: Int? {
        switch self {
        case .none: nil
        case .preset(let minutes), .custom(let minutes): minutes
        }
    }

    /// The stepper's value; nil unless Custom is selected.
    var customMinutes: Int? {
        if case .custom(let minutes) = self { minutes } else { nil }
    }

    /// Selects the preset, or clears it when it's already selected.
    func tapping(preset: Int) -> EstimateChoice {
        self == .preset(preset) ? .none : .preset(preset)
    }

    /// Turns Custom on, starting from the selected preset so the stepper
    /// fine-tunes it, or off when it's already on.
    func tappingCustom() -> EstimateChoice {
        switch self {
        case .none: .custom(Estimate.customDefault)
        case .preset(let minutes): .custom(minutes)
        case .custom: .none
        }
    }

    /// The stepper's write path. Clamped to `Estimate.range`; changes nothing
    /// unless Custom is selected.
    func settingCustom(_ minutes: Int) -> EstimateChoice {
        guard case .custom = self else { return self }
        return .custom(min(max(minutes, Estimate.range.lowerBound), Estimate.range.upperBound))
    }
}
