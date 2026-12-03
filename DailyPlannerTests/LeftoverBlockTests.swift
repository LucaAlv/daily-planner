import Foundation
import SwiftData
import Testing

/// A leftover is an open block whose task is already completed (Review's
/// Tomorrow on a done task, or a review Done that keeps today's block). It
/// keeps its time state and is marked beside it (`Block.isLeftover`), so
/// ordinary blocks must draw and read exactly as before.
@Suite("Leftover block")
struct LeftoverBlockTests {
    let store: Store

    init() throws { store = try Store() }

    // MARK: Ordinary blocks (pinned before the leftover marker)

    /// An open block of an open task, 10:00–11:00, at each moment.
    @Test(arguments: [
        (9 * 60, BlockState.upcoming),
        (10 * 60, .current),
        (10 * 60 + 59, .current),
        (11 * 60, .missed),
        (15 * 60, .missed),
    ] as [(Int, BlockState)])
    func anOpenBlockFollowsTheClock(nowMinute: Int, expected: BlockState) {
        let block = store.block(store.todo(), day: 0, startMinute: 10 * 60, plannedMinutes: 60)
        #expect(BlockState(block: block, nowMinute: nowMinute) == expected)
    }

    /// Not today (Plan's tomorrow): never current or missed.
    @Test func anOpenBlockIsUpcomingWithoutNow() {
        let block = store.block(store.todo(), day: 1, startMinute: 10 * 60, plannedMinutes: 60)
        #expect(BlockState(block: block, nowMinute: nil) == .upcoming)
    }

    /// A done block is done at any moment, whether its task counts as
    /// completed or not (a synced block can arrive before the task's date).
    @Test(arguments: [true, false])
    func aDoneBlockIsDone(taskCompleted: Bool) {
        let todo = store.todo()
        if taskCompleted { todo.completedAt = store.now }
        let block = store.block(todo, day: 0, startMinute: 10 * 60, plannedMinutes: 60, outcome: .done)
        #expect(BlockState(block: block, nowMinute: 10 * 60 + 30) == .done)
        #expect(BlockState(block: block, nowMinute: nil) == .done)
    }

    @Test func spokenNames() {
        #expect([BlockState.current, .upcoming, .missed, .done].map(\.spokenName)
            == ["current", "upcoming", "missed", "done"])
    }

    // MARK: Which blocks are leftovers

    @Test func anOpenBlockOfACompletedTaskIsALeftover() {
        let todo = store.todo()
        todo.completedAt = store.now
        #expect(store.block(todo, day: 1).isLeftover)
    }

    @Test func anOpenBlockOfAnOpenTaskIsNot() {
        #expect(!store.block(store.todo(), day: 1).isLeftover)
    }

    /// Ticked, it's an ordinary done block.
    @Test func aDoneBlockOfACompletedTaskIsNot() {
        let todo = store.todo()
        todo.completedAt = store.now
        #expect(!store.block(todo, day: 0, outcome: .done).isLeftover)
    }

    /// A cancelled task isn't done, even with a completion date.
    @Test func anOpenBlockOfACancelledTaskIsNot() {
        let todo = store.todo()
        todo.completedAt = store.now
        todo.cancelledAt = store.now
        #expect(!store.block(todo, day: 1).isLeftover)
    }

    /// Read live: ticking one block makes the task's other open block a
    /// leftover, and unticking it makes that block ordinary again.
    @Test func followsTheTasksOtherBlock() {
        let todo = store.todo()
        let today = store.block(todo, day: 0)
        let tomorrow = store.block(todo, day: 1)
        today.markDone(at: store.now)
        #expect(tomorrow.isLeftover)
        today.reopen()
        #expect(!tomorrow.isLeftover)
    }

    /// CloudKit can deliver a block before its todo.
    @Test func aBlockWithoutATodoIsNot() {
        let block = Block(todo: store.todo(), day: store.today, startMinute: nil, plannedMinutes: 30)
        block.todo = nil
        store.context.insert(block)
        #expect(!block.isLeftover)
    }

    /// The marker sits beside the time state: a leftover still draws as
    /// upcoming, current or missed.
    @Test(arguments: [
        (9 * 60 as Int?, BlockState.upcoming),
        (10 * 60 + 30, .current),
        (12 * 60, .missed),
        (nil, .upcoming),
    ] as [(Int?, BlockState)])
    func aLeftoverKeepsItsTimeState(nowMinute: Int?, expected: BlockState) {
        let todo = store.todo()
        todo.completedAt = store.now
        let block = store.block(todo, day: 0, startMinute: 10 * 60, plannedMinutes: 60)
        #expect(block.isLeftover)
        #expect(BlockState(block: block, nowMinute: nowMinute) == expected)
    }

    // MARK: Words

    @Test func timeLine() {
        #expect(BlockText.timeLine(start: "14:00", end: "15:00", leftover: false, goal: nil) == ("14:00 – 15:00", nil))
        #expect(BlockText.timeLine(start: "14:00", end: "15:00", leftover: false, goal: "Health") == ("14:00 – 15:00", " · Health"))
        #expect(BlockText.timeLine(start: "14:00", end: "15:00", leftover: true, goal: nil) == ("14:00 – 15:00 · Task done", nil))
        #expect(BlockText.timeLine(start: "14:00", end: "15:00", leftover: true, goal: "Health") == ("14:00 – 15:00 · Task done", " · Health"))
    }

    @Test func accessibilityLabel() {
        #expect(BlockText.accessibilityLabel(
            title: "Write report", start: "14:00", end: "15:00", state: .upcoming, leftover: false, goal: nil
        ) == "Write report, 14:00 to 15:00, upcoming")
        #expect(BlockText.accessibilityLabel(
            title: "Write report", start: "14:00", end: "15:00", state: .missed, leftover: false, goal: "G"
        ) == "Write report, 14:00 to 15:00, missed, goal G")
        #expect(BlockText.accessibilityLabel(
            title: "Write report", start: "14:00", end: "15:00", state: .upcoming, leftover: true, goal: nil
        ) == "Write report, 14:00 to 15:00, upcoming, task already done")
        #expect(BlockText.accessibilityLabel(
            title: "Write report", start: "14:00", end: "15:00", state: .current, leftover: true, goal: "G"
        ) == "Write report, 14:00 to 15:00, current, task already done, goal G")
    }

    /// The Mac tooltip.
    @Test func help() {
        #expect(BlockText.help(title: "Run", leftover: false) == "Run")
        #expect(BlockText.help(title: "Run", leftover: true) == "Run · Task done")
    }

    @Test func stripTrailing() {
        #expect(BlockText.stripTrailing(minutes: 30, leftover: false) == "30m")
        #expect(BlockText.stripTrailing(minutes: 90, leftover: true) == "Task done · 1h 30m")
    }

    @Test func stripAccessibilityLabel() {
        #expect(BlockText.stripAccessibilityLabel(title: "Run", minutes: 30, isDone: false, leftover: false)
            == "Run, anytime, 30 minutes")
        #expect(BlockText.stripAccessibilityLabel(title: "Run", minutes: 30, isDone: true, leftover: false)
            == "Run, anytime, 30 minutes, done")
        #expect(BlockText.stripAccessibilityLabel(title: "Run", minutes: 30, isDone: false, leftover: true)
            == "Run, anytime, 30 minutes, task already done")
    }

    /// Your Plan's list rows, under the title.
    @Test func listTime() {
        #expect(BlockText.listTime("9:00 – 10:30", leftover: false) == "9:00 – 10:30")
        #expect(BlockText.listTime("30m", leftover: true) == "30m · Task done")
    }

    // MARK: Evening review rows

    /// The review row's time line: ordinary rows as before, a leftover's
    /// marker before Worked on It.
    @Test func reviewTimeLine() {
        #expect(BlockText.reviewTimeLine("9:00 – 9:30", leftover: false, worked: false) == "9:00 – 9:30")
        #expect(BlockText.reviewTimeLine("9:00 – 9:30", leftover: false, worked: true) == "9:00 – 9:30 · Worked on it")
        #expect(BlockText.reviewTimeLine("9:00 – 9:30", leftover: true, worked: false) == "9:00 – 9:30 · Task done")
        #expect(BlockText.reviewTimeLine("9:00 – 9:30", leftover: true, worked: true)
            == "9:00 – 9:30 · Task done · Worked on it")
        #expect(BlockText.reviewTimeLine("Anytime", leftover: true, worked: false) == "Anytime · Task done")
    }

    /// Plan's order: the state, then the leftover, then Worked on It. A nil
    /// time is a locked row.
    @Test func reviewAccessibilityLabel() {
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: "9:00 – 9:30", state: "Not done", leftover: false, worked: false
        ) == "Title, 9:00 – 9:30, Not done")
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: "9:00 – 9:30", state: "Not done", leftover: true, worked: false
        ) == "Title, 9:00 – 9:30, Not done, task already done")
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: "9:00 – 9:30", state: "Tomorrow", leftover: false, worked: true
        ) == "Title, 9:00 – 9:30, Tomorrow, worked on it")
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: "9:00 – 9:30", state: "Tomorrow", leftover: true, worked: true
        ) == "Title, 9:00 – 9:30, Tomorrow, task already done, worked on it")
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: nil, state: "Dropped", leftover: true, worked: false
        ) == "Title, Dropped, task already done")
        #expect(BlockText.reviewAccessibilityLabel(
            title: "Title", time: nil, state: "Moved", leftover: false, worked: true
        ) == "Title, Moved, worked on it")
    }

    @Test func reviewLockedLine() {
        #expect(BlockText.reviewLockedLine("Dropped", leftover: false, worked: false) == "Dropped")
        #expect(BlockText.reviewLockedLine("Dropped", leftover: true, worked: false) == "Dropped · Task done")
        #expect(BlockText.reviewLockedLine("Moved", leftover: false, worked: true) == "Moved · Worked on it")
    }

    /// A review's session-only Drop leaves the task done; a task's own Drop
    /// cancels it.
    @Test func droppedLeftover() {
        let done = store.todo()
        done.completedAt = store.now
        #expect(store.block(done, day: 0, outcome: .dropped).isDroppedLeftover)
        #expect(!store.block(done, day: 0).isDroppedLeftover)
        #expect(!store.block(done, day: 0, outcome: .moved).isDroppedLeftover)

        let cancelled = store.todo()
        cancelled.completedAt = store.now
        cancelled.cancelledAt = store.now
        #expect(!store.block(cancelled, day: 0, outcome: .dropped).isDroppedLeftover)
        #expect(!store.block(store.todo(), day: 0, outcome: .dropped).isDroppedLeftover)
    }

    // MARK: Remove

    @Test func removalAnnouncement() {
        #expect(BlockRemoval.announcement(title: "Run", leftover: false) == "Run removed")
        #expect(BlockRemoval.announcement(title: "Run", leftover: true) == "Run removed, task stays done")
    }

    /// The detail's footer under Remove: only a leftover's, and only while
    /// Remove is offered.
    @Test func removalFootnote() {
        let ordinary = store.block(store.todo(), day: 1)
        let done = store.todo()
        done.completedAt = store.now
        let leftover = store.block(done, day: 1)
        #expect(BlockRemoval.footnote(for: ordinary, removable: true) == nil)
        #expect(BlockRemoval.footnote(for: leftover, removable: false) == nil)
        #expect(BlockRemoval.footnote(for: leftover, removable: true) == "The task stays done.")
    }

    /// Every Remove path speaks through `BlockRemoval.removed(_:by:)`, which
    /// reads the title and the leftover flag before the removal deletes the
    /// block (a deleted block has no todo to ask).
    @Test func removalAnnouncesALeftoverAfterDeletingIt() throws {
        let todo = store.todo("Run")
        todo.completedAt = store.now
        let block = store.block(todo, day: 1)
        let message = BlockRemoval.removed(block) {
            (try? $0.removeFromPlan(today: store.today, now: store.now, in: store.context)) == true ? .saved : .unchanged
        }
        #expect(message == "Run removed, task stays done")
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    @Test func removalAnnouncesAnOrdinaryBlock() {
        let block = store.block(store.todo("Run"), day: 1)
        #expect(BlockRemoval.removed(block) { _ in .saved } == "Run removed")
        #expect(BlockRemoval.removed(block) { _ in .unsaved } == "Run removed, not saved yet")
        #expect(BlockRemoval.removed(block) { _ in .unchanged } == nil)
    }
}
