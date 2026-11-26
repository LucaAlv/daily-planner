import Foundation
import SwiftData
import Testing

/// The bounded fetches must keep everything the Swift helpers would keep from
/// all blocks: each test runs a helper on a predicate's fetch and on every
/// block, and expects the same answer. Fetched through the store, so SwiftData
/// has to translate each predicate.
@Suite("Block scope")
struct BlockScopeTests {
    let store: Store

    init() throws { store = try Store() }

    var calendar: Calendar { .localGregorian }

    func fetch(_ predicate: Predicate<Block>) throws -> [Block] {
        try store.fetch(FetchDescriptor(predicate: predicate))
    }

    /// Every block `Block.reviewCandidates`' predicates fetch, as the gate
    /// and Plan put them together.
    func fetchCandidates(before end: CalendarDay, reviews: [DayReview], perPredicate: Int = ReviewWindow.daysPerPredicate) throws -> [Block] {
        try Block.reviewCandidates(before: end, reviews: reviews, perPredicate: perPredicate).flatMap(fetch)
    }

    func titles(_ blocks: [Block]) -> Set<String> {
        Set(blocks.compactMap(\.todo?.title))
    }

    // MARK: One day

    /// The day's own blocks, and nothing from the days either side.
    @Test func onDayKeepsThatDayOnly() throws {
        store.block(store.todo("Previous day"), day: -1)
        store.block(store.todo("Today"), day: 0)
        store.block(store.todo("Next day"), day: 1)
        #expect(titles(try fetch(Block.onDay(store.today))) == ["Today"])
    }

    /// Both end days are in, the days just outside them are not.
    @Test func onDaysIncludesBothEnds() throws {
        for offset in -2...2 { store.block(store.todo("Day \(offset)"), day: offset) }
        let fetched = try fetch(Block.onDays(from: store.day(-1), through: store.day(1)))
        #expect(titles(fetched) == ["Day -1", "Day 0", "Day 1"])
    }

    /// The same set the day helpers keep from all blocks, on every day around
    /// the DST change, for every helper Today and Plan draw from.
    @Test(arguments: -2...2)
    func onDayMatchesTheDayHelpers(offset: Int) throws {
        for dayOffset in -3...3 {
            store.block(store.todo("Timed \(dayOffset)"), day: dayOffset)
            store.block(store.todo("Anytime \(dayOffset)"), day: dayOffset, startMinute: nil)
            store.block(store.todo("Done \(dayOffset)"), day: dayOffset, outcome: .done)
            store.block(store.todo("Moved \(dayOffset)"), day: dayOffset, outcome: .moved)
        }
        let day = store.day(offset)
        let all: [Block] = try store.fetch()
        let scoped = try fetch(Block.onDay(day))
        #expect(Block.timeline(on: day, from: scoped) == Block.timeline(on: day, from: all))
        #expect(Block.anytime(on: day, from: scoped) == Block.anytime(on: day, from: all))
        #expect(Block.committed(on: day, from: scoped) == Block.committed(on: day, from: all))
        #expect(Block.review(on: day, from: scoped) == Block.review(on: day, from: all))
        #expect(titles(scoped) == ["Timed \(offset)", "Anytime \(offset)", "Done \(offset)", "Moved \(offset)"])
    }

    /// Built from `DayClock.today`, as Today's query is: after midnight the
    /// rebuilt predicate fetches the new day, and yesterday's blocks drop out.
    @Test func onDayFollowsTheClockOverMidnight() throws {
        final class FakeNow { var date: Date; init(_ date: Date) { self.date = date } }
        // 23:59 the day before the DST change.
        let now = FakeNow(calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 23, minute: 59))!)
        let clock = DayClock(now: { [now] in now.date }, notificationCenter: NotificationCenter())
        store.block(store.todo("Saturday"), day: -1)
        store.block(store.todo("Sunday"), day: 0)
        #expect(titles(try fetch(Block.onDay(clock.today))) == ["Saturday"])

        now.date = now.date.addingTimeInterval(2 * 60)
        clock.refresh()
        #expect(titles(try fetch(Block.onDay(clock.today))) == ["Sunday"])
        #expect(titles(try fetch(Block.onDay(clock.tomorrow))).isEmpty)
    }

    // MARK: Review window

    @Test(arguments: [0, -1, 1])
    func reviewWindowMatchesTheReviewAndItsAccuracy(reviewedOffset: Int) throws {
        // Confirmed done blocks from just outside the window to just past the
        // reviewed day, so both edges are tested.
        for daysBack in -1...EstimateAccuracy.windowDays {
            let offset = reviewedOffset - daysBack
            store.block(store.todo("Done \(offset)"), day: offset, outcome: .done, actualMinutes: 40 + daysBack)
            store.block(store.todo("Open \(offset)"), day: offset)
        }
        let reviewed = store.day(reviewedOffset)
        let all: [Block] = try store.fetch()
        let window = try fetch(Block.reviewWindow(endingOn: reviewed))

        #expect(Block.review(on: reviewed, from: window) == Block.review(on: reviewed, from: all))
        let days = EstimateAccuracy.windowDays
        let scoped = EstimateAccuracy.earlierSample(endingOn: reviewed, days: days, history: window)
        #expect(scoped == EstimateAccuracy.earlierSample(endingOn: reviewed, days: days, history: all))
        #expect(scoped.earliestDaysBack == days - 1)
        // The window and nothing else: the reviewed day and the 13 before it.
        #expect(window.count == 2 * days)
        #expect(!titles(window).contains("Done \(reviewedOffset - days)"))
        #expect(!titles(window).contains("Done \(reviewedOffset + 1)"))
    }

    // MARK: Unreviewed days

    /// History of every kind, against the reviews it has.
    func makeHistory() {
        // Reviewed days whose blocks are all decided: the bulk of history.
        for offset in -12 ... -8 {
            store.block(store.todo("Settled done \(offset)"), day: offset, outcome: .done, actualMinutes: 30)
            store.block(store.todo("Settled moved \(offset)"), day: offset, outcome: .moved)
            store.review(day: offset)
        }
        // Reviewed, then a block added.
        store.block(store.todo("Settled -7"), day: -7, outcome: .dropped)
        store.block(store.todo("Added later"), day: -7)
        store.review(day: -7)
        // Reviewed, then ticked on Today again: done without a confirmed time.
        store.block(store.todo("Reticked"), day: -6, outcome: .done)
        store.review(day: -6)
        // Never reviewed, every block closed elsewhere (another day's Drop).
        store.block(store.todo("Closed by a drop"), day: -5, outcome: .dropped)
        // Duplicate reviews (CloudKit has no unique constraint).
        store.block(store.todo("Twice reviewed"), day: -3, outcome: .done, actualMinutes: 20)
        store.review(day: -3)
        store.review(day: -3)
        // Unreviewed with an open block; a block without a todo.
        store.block(store.todo("Missed"), day: -2)
        store.block(store.todo("Orphan"), day: -1).todo = nil
        // Today and tomorrow, still open.
        store.block(store.todo("Today"), day: 0)
        store.block(store.todo("Tomorrow"), day: 1)
    }

    /// Windows of one, two and three review days split the six reviews
    /// across several predicates; the default puts them in one.
    @Test(arguments: [false, true], [1, 2, 3, ReviewWindow.daysPerPredicate])
    func reviewCandidatesFindTheSameUnreviewedDays(includingToday: Bool, perPredicate: Int) throws {
        makeHistory()
        let today = store.today
        let end = includingToday ? today.next : today
        let reviews: [DayReview] = try store.fetch()
        let all: [Block] = try store.fetch()
        let candidates = try fetchCandidates(before: end, reviews: reviews, perPredicate: perPredicate)

        let expected = DayReview.unreviewedDays(blocks: all, reviews: reviews, today: today, includingToday: includingToday)
        #expect(
            DayReview.unreviewedDays(blocks: candidates, reviews: reviews, today: today, includingToday: includingToday)
                == expected
        )
        #expect(expected == [-7, -6, -5, -2].map(store.day) + (includingToday ? [today] : []))
    }

    /// Settled history isn't fetched, nor anything from `end` on.
    @Test func reviewCandidatesLeaveSettledHistoryOut() throws {
        makeHistory()
        let reviews: [DayReview] = try store.fetch()
        let end = store.today.next
        let candidates = try fetchCandidates(before: end, reviews: reviews)
        let fetched = titles(candidates)
        #expect(!fetched.contains { $0.hasPrefix("Settled") })
        #expect(!fetched.contains("Twice reviewed"))
        #expect(!fetched.contains("Tomorrow"))
        #expect(fetched == ["Added later", "Reticked", "Closed by a drop", "Missed", "Today"])
    }

    /// No reviews at all: every block before `end` is a candidate.
    @Test func reviewCandidatesWithoutReviewsKeepEveryEarlierBlock() throws {
        store.block(store.todo("Done"), day: -2, outcome: .done, actualMinutes: 30)
        store.block(store.todo("Moved"), day: -1, outcome: .moved)
        store.block(store.todo("Today"), day: 0, outcome: .done, actualMinutes: 30)
        let candidates = try fetchCandidates(before: store.today, reviews: [])
        #expect(titles(candidates) == ["Done", "Moved"])
    }

    /// The morning gate fetches the candidates before today: same answer as
    /// over every block.
    @Test func gateIsDueTheSameOverCandidates() throws {
        makeHistory()
        let today = store.today
        let reviews: [DayReview] = try store.fetch()
        let all: [Block] = try store.fetch()
        let candidates = try fetchCandidates(before: today, reviews: reviews)
        #expect(DayReview.gateIsDue(blocks: candidates, reviews: reviews, today: today, lastGateDay: nil))
        #expect(DayReview.gateIsDue(blocks: all, reviews: reviews, today: today, lastGateDay: nil))
    }

    /// Everything reviewed and decided: no candidates, and no gate.
    @Test func gateIsNotDueWhenHistoryIsSettled() throws {
        for offset in -3 ... -1 {
            store.block(store.todo("Settled \(offset)"), day: offset, outcome: .done, actualMinutes: 30)
            store.review(day: offset)
        }
        store.block(store.todo("Today"), day: 0)
        let today = store.today
        let reviews: [DayReview] = try store.fetch()
        let candidates = try fetchCandidates(before: today, reviews: reviews)
        #expect(candidates.isEmpty)
        #expect(!DayReview.gateIsDue(blocks: candidates, reviews: reviews, today: today, lastGateDay: nil))
    }

    // MARK: Review windows

    @Test func windowsRunBackToBackAndHoldAtMostTheirShareOfReviewDays() throws {
        let days = (-9 ... -1).map(store.day)
        let end = store.today
        // Shuffled, duplicated, and with days from `end` on, which are dropped.
        let input = days.shuffled() + [days[3], end, store.day(2)]
        let windows = ReviewWindow.windows(before: end, reviewedDays: input, perPredicate: 4)
        #expect(windows.map(\.reviewedDays) == [Array(days[0 ..< 4]), Array(days[4 ..< 8]), [days[8]]])
        // The first window has no start: it reaches back to the distant past.
        #expect(try #require(windows.first).start == nil)
        #expect(windows.last?.end == end)
        #expect(zip(windows, windows.dropFirst()).allSatisfy { $0.end == $1.start && $1.start == $1.reviewedDays[0] })
        #expect(windows.allSatisfy { window in
            window.reviewedDays.allSatisfy { day in (window.start ?? day) <= day && day < window.end }
        })
    }

    @Test func noReviewsMakeOneWindowOverEverythingBeforeTheEnd() {
        let end = store.today
        #expect(ReviewWindow.windows(before: end, reviewedDays: []) == [
            ReviewWindow(start: nil, end: end, reviewedDays: []),
        ])
    }

    /// Three years and more of daily reviews take three default windows, so
    /// no statement binds more than 500 review days. A day deep in history
    /// without a review is still found, and settled days aren't fetched.
    @Test func longHistorySplitsIntoBoundedWindowsWithTheSameAnswer() throws {
        let historyDays = 1200
        for offset in -historyDays ... -1 where offset != -1000 {
            store.block(store.todo("Day \(offset)"), day: offset, outcome: .done, actualMinutes: 30)
            store.review(day: offset)
        }
        store.block(store.todo("Closed by a drop"), day: -1000, outcome: .dropped)
        store.block(store.todo("Today"), day: 0)
        let today = store.today
        let reviews: [DayReview] = try store.fetch()
        #expect(ReviewWindow.windows(before: today, reviewedDays: reviews.map(\.day)).count == 3)

        let fetched = try fetchCandidates(before: today, reviews: reviews)
        #expect(titles(fetched) == ["Closed by a drop"])
        let all: [Block] = try store.fetch()
        let expected = DayReview.unreviewedDays(blocks: all, reviews: reviews, today: today, includingToday: false)
        #expect(DayReview.unreviewedDays(blocks: fetched, reviews: reviews, today: today, includingToday: false) == expected)
        #expect(expected == [store.day(-1000)])
    }
}
