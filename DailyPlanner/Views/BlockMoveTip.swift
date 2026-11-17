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

/// `BlockMoveTip` in the timeline's scroll content, right under its block
/// (above it when there's no room below), across the blocks' width.
///
/// Inline rather than `popoverTip`: on iOS the popover takes the next touch
/// anywhere to close itself, so the hold or tap it invites on its block does
/// nothing (checked with XCUITest on the iOS 27.2 simulator). Inline, the
/// block stays free, and the tip scrolls with it.
struct BlockMoveTipLayer: View {
    /// The anchored block's frame in the timeline's "timeline" space.
    let blockFrame: CGRect
    let contentHeight: CGFloat
    /// Where the blocks' area starts and how wide it is.
    let minX: CGFloat
    let width: CGFloat
    /// A block is lifted: the tip would cover the drag.
    let isLifted: Bool

    /// Today scrolls to now, so an early missed block often starts above
    /// the visible area. The tip waits until the block is mostly in view, so
    /// it isn't spent (it shows once) where nobody sees it.
    @State private var isBlockVisible = false
    /// For placing the tip above its block.
    @State private var tipHeight: CGFloat = 0

    private static let tip = BlockMoveTip()
    /// Room the tip needs below its block, a little over its height at
    /// large text; with less, it goes above.
    private static let roomBelow: CGFloat = 160
    private static let gap: CGFloat = 4

    var body: some View {
        let below = blockFrame.maxY + Self.roomBelow <= contentHeight
        ZStack(alignment: .topLeading) {
            // Placed by padding, not an offset, which would leave the frame
            // the visibility check reads at the content's top.
            Color.clear
                .frame(width: blockFrame.width, height: blockFrame.height)
                .onScrollVisibilityChange(threshold: 0.5) { isBlockVisible = $0 }
                .padding(.leading, blockFrame.minX)
                .padding(.top, blockFrame.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if isBlockVisible, !isLifted {
                TipView(Self.tip, arrowEdge: below ? .top : .bottom)
                    .frame(width: width)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tipHeight = $0 }
                    .offset(x: minX, y: below ? blockFrame.maxY + Self.gap : blockFrame.minY - Self.gap - tipHeight)
                    .transition(.opacity)
            }
        }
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
