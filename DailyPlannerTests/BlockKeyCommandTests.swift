import Foundation
import Testing

/// 06:00–24:00, the default timeline.
private let day = 360..<1440

struct BlockKeyCommandMappingTests {
    @Test func optionArrowsMove() {
        #expect(BlockKeyCommand(key: .up, modifiers: .option) == .move(by: -1))
        #expect(BlockKeyCommand(key: .down, modifiers: .option) == .move(by: 1))
    }

    @Test func optionShiftArrowsResize() {
        #expect(BlockKeyCommand(key: .up, modifiers: [.option, .shift]) == .resize(by: -1))
        #expect(BlockKeyCommand(key: .down, modifiers: [.option, .shift]) == .resize(by: 1))
    }

    @Test func plainReturnOpens() {
        #expect(BlockKeyCommand(key: .return, modifiers: []) == .open)
    }

    @Test(arguments: [
        BlockKeyCommand.Modifiers(),    // a plain arrow moves focus or scrolls
        [.shift],
        [.command],
        [.control],
        [.option, .command],            // ⌘ and ⌃ stay the system's
        [.option, .control],
        [.option, .shift, .command],
    ])
    func otherArrowCombinationsAreLeftAlone(modifiers: BlockKeyCommand.Modifiers) {
        #expect(BlockKeyCommand(key: .up, modifiers: modifiers) == nil)
        #expect(BlockKeyCommand(key: .down, modifiers: modifiers) == nil)
    }

    @Test(arguments: [BlockKeyCommand.Modifiers.option, .shift, .command, .control])
    func modifiedReturnIsLeftAlone(modifiers: BlockKeyCommand.Modifiers) {
        #expect(BlockKeyCommand(key: .return, modifiers: modifiers) == nil)
    }
}

struct BlockKeyCommandChangeTests {
    @Test func movesOneGridStep() {
        #expect(BlockKeyCommand.move(by: -1).change(start: 540, minutes: 60, bounds: day) == .move(to: 525))
        #expect(BlockKeyCommand.move(by: 1).change(start: 540, minutes: 60, bounds: day) == .move(to: 555))
    }

    @Test func offGridStartLandsOnTheNextLine() {
        // 9:10 → 9:15 or 9:00, as a drag to that slot lands on the grid.
        #expect(BlockKeyCommand.move(by: 1).change(start: 550, minutes: 30, bounds: day) == .move(to: 555))
        #expect(BlockKeyCommand.move(by: -1).change(start: 550, minutes: 30, bounds: day) == .move(to: 540))
    }

    @Test func resizesOneGridStep() {
        #expect(BlockKeyCommand.resize(by: 1).change(start: 540, minutes: 60, bounds: day) == .resize(to: 75))
        #expect(BlockKeyCommand.resize(by: -1).change(start: 540, minutes: 60, bounds: day) == .resize(to: 45))
    }

    @Test func nothingAtTheRangeStart() {
        #expect(BlockKeyCommand.move(by: -1).change(start: 360, minutes: 60, bounds: day) == nil)
    }

    @Test func nothingWhenTheEndIsAtMidnight() {
        #expect(BlockKeyCommand.move(by: 1).change(start: 1380, minutes: 60, bounds: day) == nil)
        #expect(BlockKeyCommand.resize(by: 1).change(start: 1380, minutes: 60, bounds: day) == nil)
    }

    @Test func nothingAtTheRangeEndBeforeMidnight() {
        let evening = 360..<1320  // ends 22:00
        #expect(BlockKeyCommand.move(by: 1).change(start: 1260, minutes: 60, bounds: evening) == nil)
        #expect(BlockKeyCommand.resize(by: 1).change(start: 1260, minutes: 60, bounds: evening) == nil)
    }

    @Test func nothingAtTheShortestLength() {
        #expect(BlockKeyCommand.resize(by: -1).change(start: 540, minutes: 15, bounds: day) == nil)
    }

    @Test func openChangesNothing() {
        #expect(BlockKeyCommand.open.change(start: 540, minutes: 60, bounds: day) == nil)
    }
}

struct BlockKeyCommandAnnouncementTests {
    @Test func moveReadsTheNewTimes() {
        let message = BlockKeyCommand.Change.move(to: 555).announcement(start: 540, minutes: 60)
        #expect(message == "Moved to \(TimelineHours.label(forMinute: 555)) to \(TimelineHours.label(forMinute: 615))")
    }

    @Test func resizeReadsTheNewEnd() {
        let message = BlockKeyCommand.Change.resize(to: 75).announcement(start: 540, minutes: 60)
        #expect(message == "Ends at \(TimelineHours.label(forMinute: 615))")
    }

    @Test func readsTheSameBeforeAndAfterTheSave() {
        // A drop is read after the save, a single press with the times before it.
        #expect(BlockKeyCommand.Change.move(to: 555).announcement(start: 540, minutes: 60)
            == BlockKeyCommand.Change.move(to: 555).announcement(start: 555, minutes: 60))
        #expect(BlockKeyCommand.Change.resize(to: 75).announcement(start: 540, minutes: 60)
            == BlockKeyCommand.Change.resize(to: 75).announcement(start: 540, minutes: 75))
    }
}

/// A 400 pt view over 1000 pt of content, scrolled to 200.
struct BlockKeyCommandScrollTests {
    func offset(revealing span: ClosedRange<CGFloat>, from offset: CGFloat = 200) -> CGFloat? {
        BlockKeyCommand.scrollOffset(revealing: span, from: offset, visibleHeight: 400, maxOffset: 600, margin: 24)
    }

    @Test func inViewStays() {
        #expect(offset(revealing: 300...400) == nil)
        #expect(offset(revealing: 224...576) == nil)  // margins exactly fit
    }

    @Test func belowTheViewScrollsDownToItsEndAndMargin() {
        #expect(offset(revealing: 560...620) == 244)
    }

    @Test func aboveTheViewScrollsUpToItsStartAndMargin() {
        #expect(offset(revealing: 180...240) == 156)
    }

    @Test func aSpanTallerThanTheViewShowsItsTop() {
        #expect(offset(revealing: 400...900) == 400)
        #expect(offset(revealing: 100...700) == 100)
    }

    @Test func marginsShrinkToFitAnAlmostFullSpan() {
        // 380 pt leaves 10 pt each side.
        #expect(offset(revealing: 500...880) == 490)
    }

    @Test func clampsToTheContent() {
        #expect(offset(revealing: 10...60) == 0)
        #expect(offset(revealing: 950...1000) == 600)
        #expect(offset(revealing: 950...1000, from: 600) == nil)  // already at the end
    }

    @Test func noViewNoScroll() {
        #expect(BlockKeyCommand.scrollOffset(revealing: 0...10, from: 0, visibleHeight: 0, maxOffset: 0, margin: 24) == nil)
    }
}
