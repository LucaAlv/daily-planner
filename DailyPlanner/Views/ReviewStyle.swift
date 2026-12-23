import SwiftUI

/// The evening session's component values: review rows, their controls, and
/// the cross-fade between pages. Built from the tokens in `Tokens.swift`.
enum ReviewStyle {
    // MARK: Rows

    static let doneGlyph = "checkmark.circle.fill"
    static let notDoneGlyph = "circle"
    static let movedGlyph = "arrow.turn.up.right"
    static let backlogGlyph = "tray"
    static let droppedGlyph = "xmark.circle"
    /// An outcome this build doesn't know, e.g. synced from a newer version.
    static let unknownGlyph = "questionmark.circle"

    /// Glyphs differ in width (the tray is wider than a circle), so they sit
    /// in a fixed column and the titles line up; the row scales it.
    static let glyphWidth: CGFloat = 24
    /// Between the glyph, the text and the trailing menu.
    static let rowSpacing = Spacing.m
    /// Between the title, the time and the chips.
    static let lineSpacing = Spacing.xs
    static let timeFont = TypeScale.time
    /// Added around the checkbox for its hit area (24 + 2 × 10 = 44 pt),
    /// then taken back out of the layout, so the row doesn't grow.
    static let checkboxSlop: CGFloat = 10
    /// Between the outcome chips.
    static let outcomeSpacing = Spacing.s
    /// "5 of 7 done · 2 left" beside each day's heading.
    static let digestFont = TypeScale.durationFootnote
    /// All to Backlog, under a past day's rows.
    static let allToBacklogFont = TypeScale.footnote
    static let allToBacklogHeight: CGFloat = 44

    // MARK: Controls

    /// The ⋯ menu's tap target.
    static let menuSize: CGFloat = 44
    static let menuFont = Font.title3

    // MARK: Motion

    /// The next page and back. A cross-fade, always: a push slid two screens
    /// with different backgrounds over each other.
    static func dayAnimation(reduceMotion: Bool) -> Animation {
        Motion.settle(reduceMotion: reduceMotion)
    }

    static let dayTransition = AnyTransition.opacity

    /// A chosen chip and a tick move like a tick on the Timeline.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}
