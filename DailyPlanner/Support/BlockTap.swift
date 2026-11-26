import CoreGraphics

/// Where a tap on a timeline block lands, and how long a touch selection
/// lasts. A block too narrow for its title is mostly checkbox, so a tap on it
/// would only ever tick; once a hold has selected it, it draws its title in
/// place of the checkbox and a tap opens it instead, as on every wider block's
/// title. The look and the hit area come from one rule, so they can't disagree.
nonisolated enum BlockTap {
    struct Zones: Equatable {
        var showsCheckbox: Bool
        /// The leading strip a tap ticks, full height; the rest of the block
        /// opens. 0 when nothing ticks.
        var tickWidth: CGFloat
    }

    /// - Parameters:
    ///   - titleMinWidth: the narrowest a block shows its title at, scaled
    ///     with Dynamic Type; narrower blocks are narrow.
    ///   - checkboxHitWidth: the checkbox's hit width (`TimelineStyle`).
    ///   - hasCheckbox: the timeline ticks blocks (Today, not Plan).
    ///   - isSelected: the touch selection (never on the Mac).
    ///   - opens: the timeline opens a tapped block. Without it, a selected
    ///     narrow block keeps its checkbox rather than take a dead tap.
    static func zones(
        blockWidth: CGFloat, titleMinWidth: CGFloat, checkboxHitWidth: CGFloat,
        hasCheckbox: Bool, isSelected: Bool, opens: Bool
    ) -> Zones {
        if !hasCheckbox || (isSelected && opens && blockWidth < titleMinWidth) {
            return Zones(showsCheckbox: false, tickWidth: 0)
        }
        return Zones(showsCheckbox: true, tickWidth: min(checkboxHitWidth, blockWidth))
    }

    /// Whether the selected block `id` stays selected when the drawn blocks
    /// change, given each drawn block's reschedulability (open and timed)
    /// before and after. It ends when the block goes, or is ticked or
    /// unticked: a done block a hold selected keeps it, but a block that
    /// changes state mid-selection would otherwise keep a grabber it can't
    /// use, or lose one it needs.
    static func keepsSelection<ID: Hashable>(_ id: ID, was: [ID: Bool], now: [ID: Bool]) -> Bool {
        guard let reschedulable = now[id] else { return false }
        return was[id] == reschedulable
    }
}
