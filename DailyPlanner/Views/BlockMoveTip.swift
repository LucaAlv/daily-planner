import os
import SwiftUI
import TipKit

/// The one-time hint that timeline blocks move and resize by direct
/// manipulation (design D10 in `docs/plans/today-block-drag.md`). Today
/// shows it at its first missed block (`Block.firstMissed`, `BlockMoveTipLayer`),
/// the block a user most likely wants to move; Plan never shows it.
///
/// Gone for good once it has shown, once its close button is pressed, or once
/// any block is moved or resized, by drag, key or VoiceOver
/// (`BlockEditing.move` / `resize`).
struct BlockMoveTip: Tip {
    /// Whether Today has a missed block right now. Transient: it's re-read
    /// from Today's blocks every time they or the minute change, never stored.
    @Parameter(.transient) static var todayHasMissedBlock: Bool = false

    var title: Text {
        #if os(macOS)
        // A plain click-drag moves a block on the Mac; there's no hold.
        Text("Drag a block to move it")
        #else
        Text("Hold a block to move it")
        #endif
    }

    var message: Text? {
        Text("Drag its bottom edge to change its length.")
    }

    var image: Image? {
        Image(systemName: "arrow.up.and.down")
    }

    var rules: [Rule] {
        #Rule(Self.$todayHasMissedBlock) { $0 == true }
    }

    var options: [any TipOption] {
        // Once, even when it's left without the close button (leaving
        // Today, or quitting): a one-time hint, not a nag.
        Tips.MaxDisplayCount(1)
    }

    /// The user has moved or resized a block, so they know how.
    static func blockRescheduled() {
        BlockMoveTip().invalidate(reason: .actionPerformed)
    }
}

/// The block a timeline anchors `BlockMoveTip` to, from the environment.
/// Only Today sets it, so Plan's timeline never shows the tip.
struct BlockMoveTipAnchor: Equatable {
    var blockID: UUID?
}

extension EnvironmentValues {
    @Entry var blockMoveTipAnchor = BlockMoveTipAnchor()
}

/// `BlockMoveTip` in the timeline's scroll content, across the blocks'
/// width, in free space right under its block or else right above it
/// (`TipPlacement`), so it never covers a block or event and takes their
/// taps. With no room on either side it waits, unshown. (If only its
/// measured height finds no room, it has been laid out once invisibly, which
/// TipKit counts as its one showing.)
///
/// Inline rather than `popoverTip`: on iOS the popover takes the next touch
/// anywhere to close itself, so the hold or tap it invites on its block does
/// nothing (checked with XCUITest on the iOS 27.2 simulator). Inline, the
/// block stays free, and the tip scrolls with it.
struct BlockMoveTipLayer: View {
    /// The anchored block's frame in the timeline's "timeline" space.
    let blockFrame: CGRect
    /// The other blocks' and the events' frames, which the tip stays off.
    let obstacles: [CGRect]
    let contentHeight: CGFloat
    /// Where the blocks' area starts and how wide it is.
    let minX: CGFloat
    let width: CGFloat
    /// A block is lifted: the tip would cover the drag.
    let isLifted: Bool

    /// Today scrolls to now, so an early missed block often starts above
    /// the visible area, a tip placed above it can sit under the bars, and
    /// a fling can pass over both. The tip shows only once, so it waits until
    /// its block and its slot have been in view for `dwell`, rather than
    /// being spent where nobody reads it.
    @State private var isInView = false
    @State private var hasDwelt = false
    /// The tip's height for finding room before it has been laid out: a
    /// little over its default-size height, growing with the text.
    @ScaledMetric(relativeTo: .body) private var estimatedHeight: CGFloat = 112
    /// Its laid-out height. Until it's known the tip draws invisibly, so it
    /// is revealed only where its real height fits and is in view: at large
    /// text sizes it is far taller than the estimate.
    @State private var measuredHeight: CGFloat?

    private var tipHeight: CGFloat { measuredHeight ?? estimatedHeight }

    private static let tip = BlockMoveTip()
    private static let gap: CGFloat = 4
    private static let dwell: Duration = .seconds(1)

    var body: some View {
        let placement = TipPlacement.free(
            anchor: blockFrame.minY...blockFrame.maxY, height: tipHeight, gap: Self.gap,
            obstacles: obstacles.map { $0.minY...$0.maxY }, contentHeight: contentHeight
        )
        // The block and the tip's slot, which must be in view together.
        let probe = placement.map { blockFrame.union(slot($0)) } ?? blockFrame
        ZStack(alignment: .topLeading) {
            // Placed by padding, not an offset, which would leave the frame
            // the visibility check reads at the content's top.
            Color.clear
                .frame(width: probe.width, height: probe.height)
                .onScrollVisibilityChange(threshold: 0.9) { isInView = $0 }
                .padding(.leading, probe.minX)
                .padding(.top, probe.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Kept once laid out, and hidden rather than removed: TipKit counts
            // each appearance of the view as a showing.
            if hasDwelt || measuredHeight != nil, let placement {
                let isRevealed = hasDwelt && measuredHeight != nil && !isLifted
                tipView(placement)
                    .opacity(isRevealed ? 1 : 0)
                    .allowsHitTesting(isRevealed)
                    .accessibilityHidden(!isRevealed)
                    .padding(.leading, minX)
                    .animation(.default, value: isRevealed)
            }
        }
        .task(id: isInView) {
            hasDwelt = false
            guard isInView else { return }
            try? await Task.sleep(for: Self.dwell)
            if !Task.isCancelled { hasDwelt = true }
        }
    }

    /// Where the tip goes, at its measured (or else estimated) height.
    private func slot(_ placement: TipPlacement) -> CGRect {
        switch placement {
        case .below(let top): CGRect(x: minX, y: top, width: width, height: tipHeight)
        case .above(let bottom): CGRect(x: minX, y: bottom - tipHeight, width: width, height: tipHeight)
        }
    }

    /// Laid out by frame and padding, so above its block the tip's bottom
    /// sits on the gap from its first frame, whatever its measured height.
    @ViewBuilder
    private func tipView(_ placement: TipPlacement) -> some View {
        switch placement {
        case .below(let top):
            measuredTip(arrowEdge: .top)
                .padding(.top, top)
        case .above(let bottom):
            measuredTip(arrowEdge: .bottom)
                .frame(height: bottom, alignment: .bottom)
        }
    }

    private func measuredTip(arrowEdge: Edge) -> some View {
        TipView(Self.tip, arrowEdge: arrowEdge)
            // The arrows are decoration (the Earned Accent Rule).
            .tipImageStyle(.secondary)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measuredHeight = $0 }
    }
}

/// TipKit's datastore, set up once at launch.
enum TipsSetup {
    /// `-resetTips` clears shown and closed tips; `-showAllTips` shows every
    /// tip whatever its rules (DEBUG builds only).
    static let resetArgument = "-resetTips"
    static let showAllArgument = "-showAllTips"

    static func configure(datastoreDirectory: URL?) {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        // Both must run before `configure`.
        if arguments.contains(resetArgument) {
            do { try Tips.resetDatastore() } catch { print("Resetting tips failed: \(error)") }
        }
        if arguments.contains(showAllArgument) { Tips.showAllTipsForTesting() }
        #endif
        let location: Tips.ConfigurationOption.DatastoreLocation = datastoreDirectory.map { .url($0) } ?? .applicationDefault
        do {
            if let datastoreDirectory {
                try FileManager.default.createDirectory(at: datastoreDirectory, withIntermediateDirectories: true)
            }
            try Tips.configure([.datastoreLocation(location)])
        } catch {
            // Tips are a nicety: the app works the same without them.
            let error = error as NSError
            Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Tips").error(
                "Configuring tips failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)"
            )
        }
    }
}
