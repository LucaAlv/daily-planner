import CoreGraphics
import Testing

/// `BlockTap.zones`: whether a timeline block draws its checkbox, and the
/// leading strip a tap ticks; the rest of the block opens.
@Suite("Block tap zones")
struct BlockTapZonesTests {
    private func zones(
        width: CGFloat, titleMinWidth: CGFloat = 64, hasCheckbox: Bool = true,
        isSelected: Bool = false, opens: Bool = true
    ) -> BlockTap.Zones {
        BlockTap.zones(
            blockWidth: width, titleMinWidth: titleMinWidth, checkboxHitWidth: 44,
            hasCheckbox: hasCheckbox, isSelected: isSelected, opens: opens
        )
    }

    /// A selected block too narrow for its title: the tap opens it, so no
    /// checkbox is drawn and none ticks.
    @Test func aSelectedNarrowBlockOpensInsteadOfTicking() {
        #expect(zones(width: 30, isSelected: true) == BlockTap.Zones(showsCheckbox: false, tickWidth: 0))
    }

    /// Unselected, a block narrower than the checkbox's 44 pt is all checkbox.
    @Test func anUnselectedNarrowBlockTicksAcrossItsWidth() {
        #expect(zones(width: 30) == BlockTap.Zones(showsCheckbox: true, tickWidth: 30))
    }

    /// A wide block has room to open past its checkbox, so selecting it
    /// changes nothing: the leading 44 pt tick, the rest opens.
    @Test func aSelectedWideBlockKeepsItsCheckbox() {
        #expect(zones(width: 200, isSelected: true) == BlockTap.Zones(showsCheckbox: true, tickWidth: 44))
    }

    /// A timeline that opens nothing keeps the checkbox on a selected narrow
    /// block: hiding it would leave a tap doing nothing at all.
    @Test func withoutAnOpenerASelectedNarrowBlockStillTicks() {
        #expect(zones(width: 30, isSelected: true, opens: false) == BlockTap.Zones(showsCheckbox: true, tickWidth: 30))
    }

    /// Plan's timeline has no checkbox on either day: nothing ticks, the
    /// whole block opens, selected or not.
    @Test func withoutACheckboxNothingTicks() {
        #expect(zones(width: 30, hasCheckbox: false) == BlockTap.Zones(showsCheckbox: false, tickWidth: 0))
        #expect(zones(width: 200, hasCheckbox: false, isSelected: true) == BlockTap.Zones(showsCheckbox: false, tickWidth: 0))
    }

    /// Narrow means under the title's minimum width, which grows with
    /// Dynamic Type: at 64 pt a block shows its title; at a scaled 100 pt an
    /// 80 pt block is narrow.
    @Test func narrowFollowsTheTitlesMinimumWidth() {
        #expect(zones(width: 64, isSelected: true).showsCheckbox)
        #expect(!zones(width: 63, isSelected: true).showsCheckbox)
        #expect(!zones(width: 80, titleMinWidth: 100, isSelected: true).showsCheckbox)
    }
}

/// `BlockTap.keepsSelection`: whether the selected block stays selected when
/// the drawn blocks change. Each map is the drawn blocks' reschedulability
/// (open and timed), before and after the change.
@Suite("Block selection lifetime")
struct BlockSelectionTests {
    /// Another block moved, or the grid redrew: the selection stays, open or done.
    @Test func anUnchangedBlockStaysSelected() {
        #expect(BlockTap.keepsSelection("a", was: ["a": true, "b": true], now: ["a": true, "b": false]))
        #expect(BlockTap.keepsSelection("a", was: ["a": false], now: ["a": false]))
    }

    /// Removed, deleted with its task, or scrolled out of the drawn hours.
    @Test func aBlockThatGoesLosesTheSelection() {
        #expect(!BlockTap.keepsSelection("a", was: ["a": true, "b": true], now: ["b": true]))
    }

    /// Ticked (by VoiceOver, or sync from another device) or unticked: the
    /// block now takes a different gesture, so the selection ends. A done
    /// block that a hold selected doesn't lose it just for being done.
    @Test func tickingOrUntickingEndsTheSelection() {
        #expect(!BlockTap.keepsSelection("a", was: ["a": true], now: ["a": false]))
        #expect(!BlockTap.keepsSelection("a", was: ["a": false], now: ["a": true]))
    }
}
