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
