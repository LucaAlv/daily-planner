import Foundation
import SwiftData
import Testing

@Suite("Hold to create")
struct HoldCreateTests {
    let hours = TimelineHours(start: 6, end: 24)

    @Test("A hold starts the block on the grid line at or above the finger")
    func startsAboveFinger() {
        #expect(HoldCreate.start(atMinute: 14 * 60 + 14.9, hours: hours) == 14 * 60)
        #expect(HoldCreate.start(atMinute: 14 * 60 + 15, hours: hours) == 14 * 60 + 15)
        #expect(HoldCreate.start(atMinute: 14 * 60 + 29, hours: hours) == 14 * 60 + 15)
    }

    @Test("A hold near the edges keeps the whole block in the range")
    func clampsToRange() {
        #expect(HoldCreate.start(atMinute: 23 * 60 + 50, hours: hours) == 23 * 60 + 30)
        #expect(HoldCreate.start(atMinute: 5 * 60, hours: hours) == 6 * 60)
        #expect(HoldCreate.start(atMinute: .nan, hours: hours) == 6 * 60)
    }

    @Test("A drag keeps the block where the finger took it, on the grid")
    func dragFollowsFinger() {
        // Held at 14:10, so the start sat 10 minutes above the finger.
        #expect(HoldCreate.start(draggedTo: 15 * 60 + 12, grab: 10, hours: hours) == 15 * 60)
        #expect(HoldCreate.start(draggedTo: 15 * 60 + 20, grab: 10, hours: hours) == 15 * 60 + 15)
        #expect(HoldCreate.start(draggedTo: 24 * 60 + 60, grab: 10, hours: hours) == 23 * 60 + 30)
    }
}

@Suite("Create planned")
struct CreatePlannedTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.day(0) }
    var tomorrow: CalendarDay { store.day(1) }

    @Test("Saves a task with its estimate and a block at the slot, never in the backlog")
    func createsTaskAndBlock() throws {
        let block = try Todo.createPlanned(
            title: "  Call the bank ", on: tomorrow, startMinute: 14 * 60, minutes: 45, today: today, in: store.context
        )
        let created = try #require(block)
        #expect(created.todo?.title == "Call the bank")
        #expect(created.todo?.estimateMinutes == 45)
        #expect(created.startMinute == 14 * 60)
        #expect(created.plannedMinutes == 45)
        #expect(created.day == tomorrow)
        let backlog = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
        #expect(backlog.isEmpty)
    }

    @Test("A block cut short at the day's end keeps the picked length as its estimate")
    func keepsPickedEstimate() throws {
        let block = try Todo.createPlanned(
            title: "Late", on: today, startMinute: 29 * 60, minutes: 60, estimateMinutes: 120, today: today,
            in: store.context
        )
        let created = try #require(block)
        #expect(created.plannedMinutes == 60)
        #expect(created.todo?.estimateMinutes == 120)
    }

    @Test("A task can be made in the night after midnight, on the evening's day")
    func createsPastMidnight() throws {
        let block = try Todo.createPlanned(
            title: "Film", on: today, startMinute: 24 * 60 + 30, minutes: 90, today: today, in: store.context
        )
        #expect(try #require(block).startMinute == 24 * 60 + 30)
    }

    @Test("Goes last in backlog order, after the open tasks")
    func sortsLast() throws {
        let existing = store.todo("Existing")
        existing.backlogSortIndex = 4
        let block = try Todo.createPlanned(
            title: "New", on: today, startMinute: 9 * 60, minutes: 30, today: today, in: store.context
        )
        #expect(block?.todo?.backlogSortIndex == 5)
    }

    @Test("Writes nothing for an empty title, a past day, no length or past midnight")
    func refuses() throws {
        let yesterday = store.day(-1)
        let cases: [(String, CalendarDay, Int, Int)] = [
            ("   ", today, 9 * 60, 30),
            ("Past", yesterday, 9 * 60, 30),
            ("No length", today, 9 * 60, 0),
            ("Too late", today, 47 * 60 + 45, 30),
        ]
        for (title, day, start, minutes) in cases {
            let block = try Todo.createPlanned(
                title: title, on: day, startMinute: start, minutes: minutes, today: today, in: store.context
            )
            #expect(block == nil, "\(title)")
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }
}
