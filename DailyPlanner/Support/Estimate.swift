import Foundation

/// Estimate presets, limits and formatting, shared by quick entry, Review and
/// (later) the capacity bar.
nonisolated enum Estimate {
    static let presets = [15, 30, 60, 120]
    /// Custom starts here when no preset is selected: the first value no preset covers.
    static let customDefault = 45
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

/// A hardware key quick entry turns into an estimate change.
nonisolated enum EstimateKey: Sendable {
    case tab, backTab, up, down
}

extension EstimateChoice {
    /// The Tab cycle: none, the presets, Custom, then back to none.
    private enum Stop: Equatable {
        case none, preset(Int), custom
    }

    private static let stops: [Stop] = [.none] + Estimate.presets.map(Stop.preset) + [.custom]

    /// Where this choice sits in the Tab cycle. A preset outside
    /// `Estimate.presets` can't come from quick entry; it steps like none.
    private var stop: Stop {
        switch self {
        case .none: .none
        case .preset(let minutes): Estimate.presets.contains(minutes) ? .preset(minutes) : .none
        case .custom: .custom
        }
    }

    private init(_ stop: Stop) {
        switch stop {
        case .none: self = .none
        case .preset(let minutes): self = .preset(minutes)
        // Always the default, from either direction: passing a preset on the
        // way here with Tab is incidental, unlike a click (`tappingCustom`).
        case .custom: self = .custom(Estimate.customDefault)
        }
    }

    /// Tab: none → 15m → 30m → 1h → 2h → Custom (45m) → none; ⇧Tab backwards.
    /// ↑/↓: step Custom by `TimeGrid.step`, clamped to `Estimate.range`. Nil
    /// when the key isn't an estimate key in this state (↑/↓ without Custom),
    /// so the field keeps it.
    func pressing(_ key: EstimateKey) -> EstimateChoice? {
        let stops = Self.stops
        switch key {
        case .tab, .backTab:
            let index = stops.firstIndex(of: stop) ?? 0
            let offset = key == .tab ? 1 : stops.count - 1
            return EstimateChoice(stops[(index + offset) % stops.count])
        case .up, .down:
            guard let minutes = customMinutes else { return nil }
            return settingCustom(minutes + (key == .up ? TimeGrid.step : -TimeGrid.step))
        }
    }

    /// "Estimate 30 minutes", "Custom estimate 45 minutes", "No estimate".
    var spoken: String {
        switch self {
        case .none: "No estimate"
        case .preset(let minutes): "Estimate \(Estimate.spoken(minutes: minutes))"
        case .custom(let minutes): "Custom estimate \(Estimate.spoken(minutes: minutes))"
        }
    }
}
