import Foundation
import os
import SwiftData
import SwiftUI
import Testing

/// A block edit whose save fails, on the Timeline and on Plan: it stays, and
/// the window's alert says it isn't saved (#219). Failures use `FaultyStore`.
@Suite("Block editing")
struct BlockEditingTests {
    let host = SaveFailureHost()
    /// Read once, so a test that runs across midnight keeps its day.
    let now = Date.now
    var today: CalendarDay { CalendarDay(now) }
    var tomorrow: CalendarDay { today.adding(days: 1) }

    /// As a screen makes one, reporting to the window's alert.
    func editing(_ context: ModelContext, undoManager: UndoManager? = nil) -> BlockEditing {
        BlockEditing(
            context: context, undoManager: undoManager, failures: host,
            logger: Logger(subsystem: "de.lucaveh.DailyPlanner", category: "BlockEditingTests"),
            tickAnimation: .default, dropAnimation: .default
        )
    }

    /// A store with one task planned for tomorrow, at 10:00 or anytime.
    func store(startMinute: Int? = 600) throws -> FaultyStore {
        let day = tomorrow
        return try FaultyStore {
            let todo = Todo(title: "Write the proposal", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: day, startMinute: startMinute, plannedMinutes: 30))
        }
    }

    func block(in store: FaultyStore) throws -> Block {
        try #require(try store.fetch(FetchDescriptor<Block>()).first)
    }

    enum Edit: CaseIterable {
        case tick, move, resize, toAnytime, toTimeline, toAnotherDay

        var startsAnytime: Bool { self == .toTimeline || self == .toAnotherDay }

        func make(_ block: Block, with editing: BlockEditing, now: Date) {
            let today = CalendarDay(now)
            switch self {
            case .tick: editing.toggle(block, at: now)
            case .move: #expect(editing.move(block, to: 660))
            case .resize: #expect(editing.resize(block, to: 60))
            case .toAnytime: #expect(editing.makeAnytime(block) == .unsaved)
            case .toTimeline: #expect(editing.makeTimed(block, at: 660) == .unsaved)
            case .toAnotherDay:
                #expect(editing.moveAnytime(block, to: today.adding(days: 2), at: nil, today: today, now: now) == .unsaved)
            }
        }

        func isMade(on block: Block, now: Date) -> Bool {
            switch self {
            case .tick: block.outcome == .done
            case .move, .toTimeline: block.startMinute == 660
            case .resize: block.plannedMinutes == 60
            case .toAnytime: block.isAnytime
            case .toAnotherDay: block.day == CalendarDay(now).adding(days: 2)
            }
        }
    }

    @Test(arguments: Edit.allCases)
    func anEditThatFailsToSaveStaysAndShowsTheWindowsAlert(_ edit: Edit) throws {
        let store = try store(startMinute: edit.startsAnytime ? nil : 600)
        defer { store.remove() }
        let block = try block(in: store)
        try store.refuseSaves()

        edit.make(block, with: editing(store.context), now: now)

        #expect(host.isPresented)
        #expect(edit.isMade(on: block, now: now))
        #expect(store.context.hasChanges)
    }

    /// Plan's Remove from …, which also closes the task's detail when it was
    /// tapped there. VoiceOver still hears which task it was.
    @Test func aRemoveThatFailsToSaveStaysAndShowsTheWindowsAlert() throws {
        let store = try store()
        defer { store.remove() }
        let block = try block(in: store)
        try store.refuseSaves()

        let heard = BlockRemoval.removed(block) { editing(store.context).remove($0, today: today, now: now) }

        #expect(host.isPresented)
        #expect(heard == "Write the proposal removed, not saved yet")
        #expect(block.isDeleted)
    }

    /// A failing store fails every save: one alert says so, and VoiceOver
    /// still hears that the second edit isn't saved either.
    @Test func aSecondFailedEditShowsNoSecondAlert() throws {
        let store = try store()
        defer { store.remove() }
        let block = try block(in: store)
        let editing = editing(store.context)
        try store.refuseSaves()
        #expect(editing.move(block, to: 660))
        #expect(host.isPresented)
        host.isPresented = false

        let result = editing.makeAnytime(block)

        #expect(!host.isPresented)
        #expect(result.announcement("Write the proposal moved to anytime")
            == "Write the proposal moved to anytime, not saved yet")
    }

    /// The next good save takes the failed edits along, and says nothing.
    @Test func aGoodEditSavesTheFailedOnesAndSaysNothing() throws {
        let store = try store()
        defer { store.remove() }
        let block = try block(in: store)
        let editing = editing(store.context)
        try store.refuseSaves()
        #expect(editing.resize(block, to: 60))
        host.isPresented = false
        try store.acceptSaves()

        #expect(editing.move(block, to: 660))

        #expect(!host.isPresented)
        #expect(!store.context.hasChanges)
        let saved = try #require(try ModelContext(store.container).fetch(FetchDescriptor<Block>()).first)
        #expect(saved.plannedMinutes == 60)
        #expect(saved.startMinute == 660)
    }

    enum Good: CaseIterable { case move, remove }

    /// The store works again, so the next failure is news.
    @Test(arguments: Good.allCases)
    func aGoodEditLetsTheNextFailureShow(_ edit: Good) throws {
        let store = try store()
        defer { store.remove() }
        let block = try block(in: store)
        host.report()
        host.isPresented = false

        switch edit {
        case .move: #expect(editing(store.context).move(block, to: 660))
        case .remove: #expect(editing(store.context).remove(block, today: today, now: now) == .saved)
        }
        #expect(!host.isPresented)
        host.report()

        #expect(host.isPresented)
    }

    /// Nothing changed, so nothing was saved: that says nothing, neither that
    /// it failed nor that the store works again.
    @Test func aRefusedEditSaysNothing() throws {
        let store = try store()
        defer { store.remove() }
        let block = try block(in: store)
        block.markDone(at: now)
        try store.context.save()
        try store.refuseSaves()
        let editing = editing(store.context)

        #expect(!editing.move(block, to: 660))
        #expect(editing.remove(block, today: today, now: now) == .unchanged)
        #expect(!host.isPresented)

        host.report()
        host.isPresented = false
        #expect(!editing.move(block, to: 660))
        #expect(editing.remove(block, today: today, now: now) == .unchanged)
        host.report()
        #expect(!host.isPresented)
    }
}
