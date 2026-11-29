import SwiftUI

// The design tokens: the one place for colour, type, spacing, shape and
// motion. DESIGN.md at the repo root mirrors these names and values; change
// both together. The component `*Style` enums (`TimelineStyle`,
// `BacklogStyle`, `PlanStyle`, `ReviewStyle`) build only from these, plus
// component sizes such as hit targets and minimum widths.

// MARK: - Colour

/// The app's colour roles. Everything else is a system semantic colour
/// (`.primary`, `.secondary`, `.background`, `.bar`, separators), so light,
/// dark and Increased Contrast come from the system.
enum Palette {
    /// Indigo. Things you can act on, and upcoming or current blocks; never
    /// decoration. For text, glyphs, outlines and tinted fills: its dark value
    /// is light enough to read on a grouped cell (4.9:1).
    ///
    /// The asset catalog's AccentColor, which the build sets as the global
    /// accent. On the Mac it follows the user's system accent, as Mac apps
    /// do, and is indigo only under Multicolor.
    static let accent = Color.accentColor

    /// A solid accent fill under white text: a selected chip, a confirmed
    /// time, a prominent button. The same as `accent` in light; deeper in
    /// dark, so white text on it holds 4.5:1 (6.2:1 under Increased Contrast).
    static var accentFill: Color {
        #if os(macOS)
        .accentColor
        #else
        Color("AccentFill")
        #endif
    }

    /// Text and glyphs on `accentFill`.
    static let onAccent = Color.white

    /// The now-line and its time pill, as in Calendar.
    static let now = Color.red

    /// Missed blocks and an over-full day: a warning, not an error.
    static let warning = Color.orange

    /// Errors that need the user, such as a failed save.
    static let error = Color.red

    /// A control that isn't open yet, such as Finish while Review's rows
    /// wait: a system grey fill under secondary text, never the accent.
    static let waitingFill = Color.secondary.opacity(0.14)

    /// The tinted background of a quiet control.
    static func accentWash(in colorScheme: ColorScheme) -> Color {
        accent.opacity(colorScheme == .dark ? 0.22 : 0.12)
    }

    /// An unselected chip's background: lighter than `accentWash` in dark,
    /// so its text holds 4.5:1 (decided 2026-11-29).
    static func chipWash(in colorScheme: ColorScheme) -> Color {
        accent.opacity(colorScheme == .dark ? 0.14 : 0.12)
    }

    /// An unselected chip's text. The accent in light (5.0:1 on its wash
    /// over white); in dark, the accent on its own wash is only about
    /// 3.6:1, so it's mixed 30% toward white, whatever accent the Mac uses:
    /// about 5.8:1 over a dark grouped cell and 4.8:1 over an elevated one.
    static func chipText(in colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? accent.mix(with: .white, by: 0.3, in: .device) : accent
    }

    /// The grey over an empty timeline's patch of canvas, so the message
    /// reads as a panel rather than a hole in the grid. Dark needs more:
    /// the same grey on black barely shows.
    static func emptyPatchTint(in colorScheme: ColorScheme) -> Color {
        Color.secondary.opacity(colorScheme == .dark ? 0.14 : 0.07)
    }
}

/// The patch under an empty timeline's message (Today and Plan): opaque, so
/// hour lines don't run through the text, and a shade off the canvas.
struct EmptyTimelinePatch: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel)
        shape.fill(.background)
            .overlay(shape.fill(Palette.emptyPatchTint(in: colorScheme)))
            .allowsHitTesting(false)
    }
}

// MARK: - Block states

/// How a block's state reads on the timeline and in Review. Each state differs
/// by fill and outline weight as well as hue, so they stay apart without
/// colour: current is the strongest fill with an outline, upcoming a tinted
/// fill, missed an outline around no fill, done the faintest fill with a
/// filled check and secondary text.
enum BlockLook {
    /// Dark mode needs about twice the opacity: the same tint on black is
    /// barely visible. Increased Contrast and a lifted block add a little.
    static func fill(
        _ state: BlockState, in colorScheme: ColorScheme, contrast: ColorSchemeContrast = .standard,
        isLifted: Bool = false
    ) -> Color {
        let dark = colorScheme == .dark
        let boost = (contrast == .increased ? (dark ? 0.1 : 0.08) : 0) + (isLifted ? (dark ? 0.08 : 0.06) : 0)
        return switch state {
        case .current: Palette.accent.opacity((dark ? 0.42 : 0.24) + boost)
        case .upcoming: Palette.accent.opacity((dark ? 0.26 : 0.13) + boost)
        // A trace of grey, so a lifted or selected missed block still shows it.
        case .missed: Color.secondary.opacity((dark ? 0.06 : 0.03) + boost)
        case .done: Color.secondary.opacity((dark ? 0.16 : 0.09) + boost)
        }
    }

    /// The leading bar.
    static func bar(_ state: BlockState) -> Color {
        switch state {
        case .upcoming, .current: Palette.accent
        case .missed: Palette.warning
        case .done: .secondary.opacity(0.5)
        }
    }

    /// The outline and its width; nil draws none.
    static func outline(_ state: BlockState, contrast: ColorSchemeContrast = .standard) -> (style: AnyShapeStyle, width: CGFloat)? {
        let increased = contrast == .increased
        return switch state {
        case .current: (AnyShapeStyle(Palette.accent), increased ? 2 : 1.5)
        case .missed: (AnyShapeStyle(.secondary.opacity(increased ? 0.8 : 0.45)), increased ? 1.5 : 1)
        case .upcoming, .done: nil
        }
    }

    /// The checkbox glyph's colour: the accent while there's something to do.
    static func checkbox(_ state: BlockState) -> AnyShapeStyle {
        state == .done ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.accent)
    }
}

// MARK: - Type

/// The type scale: SF Pro through Dynamic Type text styles only, so every role
/// scales with the user's text size. Every time and duration uses tabular
/// numerals (`.monospacedDigit()`), so figures line up and don't jiggle as
/// they change.
enum TypeScale {
    // Text
    /// A screen's title in its content, where the bar can't show it (Review
    /// and tomorrow's shape on iPad): the system large title.
    static let largeTitle = Font.largeTitle.bold()
    /// Sheet and pane headings: an event's title, the estimate prompt, the
    /// drawer's header.
    static let heading = Font.headline
    /// Rows and body copy.
    static let body = Font.body
    /// A block's or Anytime row's title.
    static let blockTitle = Font.subheadline.weight(.medium)
    /// A short (under 30 minutes) or narrow block's title.
    static let blockTitleCompact = Font.caption2.weight(.medium)
    /// Secondary lines next to body: an event's time, an empty state's title.
    static let subhead = Font.subheadline
    /// Hints, notes and errors under a control.
    static let footnote = Font.footnote
    /// Small labels: "All-day", "Anytime", Review's hints, the backlog marker.
    static let label = Font.caption
    /// A labelled control's text, such as a chip.
    static let control = Font.subheadline.weight(.medium).monospacedDigit()

    // Numbers (tabular)
    /// A block's time range.
    static let blockTime = Font.caption2.monospacedDigit()
    /// The hour labels and Review's time ranges.
    static let time = Font.caption.monospacedDigit()
    /// The now-line's pill.
    static let nowTime = Font.caption2.weight(.semibold).monospacedDigit()
    /// A backlog estimate, a summary value.
    static let duration = Font.body.monospacedDigit()
    /// The one emphasised figure on a screen (Review's accuracy).
    static let durationEmphasis = Font.body.weight(.semibold).monospacedDigit()
    /// The capacity bar's label.
    static let durationCallout = Font.subheadline.monospacedDigit()
    /// Counts and digests in a footer.
    static let durationFootnote = Font.footnote.monospacedDigit()
    /// An actual time being edited.
    static let durationLarge = Font.title2.monospacedDigit()

    // Glyphs
    static let checkbox = Font.body
    static let checkboxCompact = Font.footnote
    /// A backlog row's circle, a step over its title as in Things.
    static let checkboxLarge = Font.title3
    /// A filled symbol that is a button on its own, such as quick entry's send.
    static let glyphLarge = Font.title
}

// MARK: - Spacing

/// One unit, 4 pt, tied to the timeline: a 15-minute slot is 4 units
/// (16 pt) and an hour 16 units (64 pt) at the default text size. Paddings and
/// gaps are multiples of the unit; only the dense insides of timeline blocks
/// use the half step.
enum Spacing {
    static let unit: CGFloat = 4
    /// 2: inside a block, between columns and stacked all-day rows.
    static let half = unit / 2
    /// 4
    static let xs = unit
    /// 8
    static let s = unit * 2
    /// 12
    static let m = unit * 3
    /// 16: the standard margin.
    static let l = unit * 4
    /// 24
    static let xl = unit * 6

    /// One 15-minute slot on the timeline.
    static let quarterHour = unit * 4
    /// One hour on the timeline, before Dynamic Type scales it.
    static let hour = quarterHour * 4
}

// MARK: - Shape

enum Radius {
    /// Timeline blocks and events: small, so short blocks keep their corners.
    static let block: CGFloat = 5
    /// Grouped panels and the drag preview.
    static let panel: CGFloat = 12
    /// Quick entry's glass card, close to iOS 26's grouped rows above it;
    /// the iPhone's backlog drawer and a backlog row's own fill match it.
    static let card: CGFloat = 26
}

// MARK: - Motion

/// Short and settled: critically damped springs with no overshoot, and a plain
/// cross-fade under Reduce Motion.
enum Motion {
    /// A 15-minute step of a drag.
    static let step = Animation.smooth(duration: 0.12)
    /// Lifts and the shadow settling in.
    static let lift = Animation.smooth(duration: 0.15)
    /// The default: a tick, a drop, a chip, a row landing.
    static let standard = Animation.smooth(duration: 0.2)
    /// Larger moves: the drawer, the next day in Review.
    static let settle = Animation.smooth(duration: 0.3)
    /// Reduce Motion's replacement for all of the above, and fades back.
    static let fade = Animation.easeInOut(duration: 0.2)
    /// Something fading out of the way.
    static let fadeOut = Animation.easeOut(duration: 0.15)
    /// A tint fading after a landing.
    static let linger = Animation.easeOut(duration: 0.4)

    static func standard(reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : standard
    }

    static func settle(reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : settle
    }
}
