import Foundation
import SwiftData
import Testing

/// Siri, a shortcut or an agent on a store that may be hours behind: a write
/// asks iCloud for changes and waits for them (`FreshImport`,
/// `StoreSyncRefresher`), but not when that would be for nothing (#171); a
/// read says that its data may be old (#172).
@Suite("Fresh data for Siri and agents")
struct FreshImportTests {
    let planner: PlannerActionsTests
    let fake: PlannerActionsTests.FakeMoment
    /// Settled at launch, as after any launch hours ago. The app's screens
    /// read it.
    let watch: LaunchImportWatch
    let icloud = FakeICloud()
    let refresher: StoreSyncRefresher

    /// Stand-in for iCloud: how it answers when the app asks for an import.
    final class FakeICloud {
        enum Answer { case imports, fails, nothing }

        var answer = Answer.imports
        var account = SyncAccount.available
        /// When the app asked, on the wall clock.
        fileprivate(set) var asked: [Date] = []
        /// How long an import takes.
        static let importSeconds: TimeInterval = 2
        /// The one under way since the last request.
        fileprivate var running: Date?
    }

    init() throws {
        planner = try PlannerActionsTests()
        fake = PlannerActionsTests.FakeMoment(LaunchImport.Moment(date: planner.store.now, instant: .now))
        watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { [fake] in fake.moment })
        refresher = StoreSyncRefresher(account: { [icloud] in icloud.account }, now: { [fake] in fake.moment }) { [icloud, fake] in
            icloud.asked.append(fake.moment.date)
            icloud.running = fake.moment.date
        }
        watch.arm(at: fake.moment)
        importEnds(startedAt: fake.moment.date)
    }

    /// Time passes, and an import under way ends once it has run its time.
    func pass(_ duration: Duration) {
        fake.advance(by: duration)
        guard let started = icloud.running, icloud.answer != .nothing,
              fake.moment.date.timeIntervalSince(started) >= FakeICloud.importSeconds
        else { return }
        icloud.running = nil
        importEnds(startedAt: started, succeeded: icloud.answer == .imports)
    }

    func importEnds(startedAt start: Date, succeeded: Bool = true) {
        watch.importEnded(startedAt: start, endedAt: fake.moment.date)
        refresher.importEnded(startedAt: start, endedAt: fake.moment.date, succeeded: succeeded)
    }

    /// The actions as the app builds them. `whileWaiting` runs on each of a
    /// write's polls.
    func actions(whileWaiting: @escaping () throws -> Void = {}) -> PlannerActions {
        planner.actions(
            isImportHolding: { [watch, refresher] in watch.isHolding || refresher.isHolding },
            sleep: { duration in
                try whileWaiting()
                pass(duration)
            },
            sync: PlannerSync(refresher)
        )
    }

    /// Adds a task and returns how long that waited.
    @discardableResult
    func write(_ title: String = "Call the bank", _ actions: PlannerActions? = nil) async throws -> Duration {
        let before = fake.moment.instant
        _ = try await (actions ?? self.actions()).addTask(title: title, estimateMinutes: nil, notes: nil)
        return before.duration(to: fake.moment.instant)
    }

    func titles() throws -> [String] { try planner.store.fetch(Todo.openDescriptor).map(\.title) }

    /// Three hours in the background, on an iPhone suspended or a Mac hidden:
    /// nothing asked iCloud meanwhile. The write asks, waits for the import
    /// that follows and only then writes.
    @Test func aWriteAfterHoursInTheBackgroundAsksAndWaitsForTheImport() async throws {
        pass(.seconds(3 * 3600))
        let wake = fake.moment.date
        var titlesWhileWaiting: [[String]] = []

        let waited = try await write("Call the bank", actions(whileWaiting: { titlesWhileWaiting.append(try titles()) }))

        #expect(icloud.asked == [wake])
        #expect(waited == .seconds(2))
        #expect(titlesWhileWaiting == Array(repeating: [], count: 8))
        #expect(try titles() == ["Call the bank"])
    }

    // MARK: Fresh data

    /// The store heard from iCloud within the last minute, on its own or for
    /// an earlier write: nothing is asked for, and nothing waits.
    @Test func aWriteOnFreshDataGoesAheadAtOnce() async throws {
        pass(.seconds(3 * 3600))
        importEnds(startedAt: fake.moment.date)
        pass(.seconds(59))

        #expect(try await write() == .zero)
        #expect(icloud.asked.isEmpty)

        pass(.seconds(1))
        #expect(try await write() == .seconds(2))
        #expect(icloud.asked.count == 1)
    }

    /// An agent's twenty changes in a row wait once, not twenty times.
    @Test func aSeriesOfWritesAsksAndWaitsOnce() async throws {
        pass(.seconds(3 * 3600))
        var waits: [Duration] = []

        for number in 1...20 {
            waits.append(try await write("Task \(number)"))
            pass(.seconds(2))
        }

        #expect(waits == [.seconds(2)] + Array(repeating: .zero, count: 19))
        #expect(icloud.asked.count == 1)
        #expect(try titles().count == 20)
    }

    /// Two at once: the second doesn't ask again, but waits for the import
    /// the first asked for.
    @Test func aSecondWriteDuringTheWaitWaitsForTheSameImport() async throws {
        pass(.seconds(3 * 3600))
        refresher.askIfDue()
        pass(.seconds(1))

        #expect(try await write() == .seconds(1))
        #expect(icloud.asked.count == 1)
    }

    // MARK: An import that says nothing new

    /// Offline, an import that starts fails fast: the write goes ahead when
    /// it has, and the ones after it don't wait at all.
    @Test func aFailedImportLetsTheWriteGoAndTheNextOnesDontWait() async throws {
        icloud.answer = .fails
        pass(.seconds(3 * 3600))

        #expect(try await write() == .seconds(2))
        for _ in 1...5 {
            pass(.seconds(10))
            #expect(try await write() == .zero)
        }
        #expect(icloud.asked.count == 1)
    }

    /// iCloud never answers, though the network is there: the write waits
    /// for the cap, and only one a minute does.
    @Test func withoutAnAnswerOneWriteAMinuteWaitsForTheCap() async throws {
        icloud.answer = .nothing
        pass(.seconds(3 * 3600))

        #expect(try await write() == LaunchImport.cap)
        for _ in 1...4 {
            pass(.seconds(12))
            #expect(try await write() == .zero)
        }
        pass(.seconds(12))
        #expect(try await write() == LaunchImport.cap)
        #expect(icloud.asked.count == 2)
    }

    /// With no network at all there's nothing to ask and nothing to wait
    /// for, however long it lasts. Back online, the next write asks.
    @Test func withoutANetworkNoWriteWaits() async throws {
        icloud.answer = .nothing
        refresher.networkChanged(isOffline: true)
        for _ in 1...3 {
            pass(.seconds(3600))
            #expect(try await write() == .zero)
        }
        #expect(icloud.asked.isEmpty)

        icloud.answer = .imports
        refresher.networkChanged(isOffline: false)
        #expect(try await write() == .seconds(2))
    }

    /// The network goes while a write waits: it stops waiting.
    @Test func losingTheNetworkEndsTheWait() async throws {
        icloud.answer = .nothing
        pass(.seconds(3 * 3600))
        var polls = 0
        let actions = actions(whileWaiting: {
            polls += 1
            if polls == 4 { refresher.networkChanged(isOffline: true) }
        })

        #expect(try await write("Call the bank", actions) == .seconds(1))
    }

    /// Without an iCloud account, or with one Screen Time or a profile keeps
    /// from the app, no import comes. A sign-in brings a new answer, and then
    /// it asks.
    @Test(arguments: [SyncAccount.noAccount, .restricted])
    func withoutAnAccountNoWriteWaits(account: SyncAccount) async throws {
        icloud.account = account
        for _ in 1...3 {
            pass(.seconds(3600))
            #expect(try await write() == .zero)
        }
        #expect(icloud.asked.isEmpty)

        icloud.account = .available
        #expect(try await write() == .seconds(2))
    }

    /// Simulators and Debug Mac apps don't sync, so they have no refresher.
    @Test func aBuildThatDoesNotSyncNeverWaits() async throws {
        let actions = planner.actions(sleep: { _ in Issue.record("Waited") }, sync: PlannerSync(nil))
        pass(.seconds(3 * 3600))
        #expect(try await write("Call the bank", actions) == .zero)
    }

    // MARK: Which import counts

    /// One that a push started just before the write is on its way already.
    @Test func anImportAlreadyRunningEndsTheWait() async throws {
        icloud.answer = .nothing
        pass(.seconds(3 * 3600))
        let started = fake.moment.date
        pass(.seconds(1))
        var polls = 0
        let actions = actions(whileWaiting: {
            polls += 1
            if polls == 4 { importEnds(startedAt: started) }
        })

        #expect(try await write("Call the bank", actions) == .seconds(1))
    }

    /// One that was running when the app was suspended may have fetched
    /// before the other device's change: it doesn't end the wait.
    @Test func anImportFromBeforeTheSuspensionDoesNotEndTheWait() async throws {
        let started = fake.moment.date
        pass(.seconds(3 * 3600))
        var polls = 0
        let actions = actions(whileWaiting: {
            polls += 1
            if polls == 2 { importEnds(startedAt: started) }
        })

        #expect(try await write("Call the bank", actions) == .seconds(2))
    }

    /// The same one, ending as the app wakes, before the write: it doesn't
    /// make the data fresh, so the write still asks and waits.
    @Test(arguments: [true, false])
    func anImportFromBeforeTheSuspensionDoesNotMakeTheDataFresh(succeeded: Bool) async throws {
        let started = fake.moment.date
        pass(.seconds(3 * 3600))
        importEnds(startedAt: started, succeeded: succeeded)

        #expect(try await write() == .seconds(2))
        #expect(icloud.asked.count == 1)
    }

    // MARK: The app on screen

    /// The weekly session and Plan's Start go by the launch's hold, which a
    /// write in the background never puts on again.
    @Test func theAppsScreensDontHoldWhileAWriteWaits() async throws {
        pass(.seconds(3 * 3600))
        #expect(watch.isReady(fetchedThrough: 1))
        var polls = 0
        let actions = actions(whileWaiting: {
            polls += 1
            #expect(!watch.isHolding)
            #expect(watch.isReady(fetchedThrough: 1))
        })

        try await write("Call the bank", actions)

        #expect(polls == 8)
    }

    /// In front, the app checks every 20 seconds itself: writes find fresh
    /// data and ask for nothing more. Offline too, when its checks bring
    /// nothing.
    @Test(arguments: [FakeICloud.Answer.imports, .fails, .nothing])
    func inFrontWritesNeitherAskNorWait(answer: FakeICloud.Answer) async throws {
        icloud.answer = answer
        var checks: [Date] = []
        // Its timer looks every five seconds.
        for _ in 0..<24 {
            pass(.seconds(5))
            refresher.tick(presence: .active)
            checks = icloud.asked
            #expect(try await write() == .zero)
            #expect(icloud.asked == checks)
        }
        // Counted from the end of an import, when there is one.
        #expect(checks.count == (answer == .nothing ? 6 : 5))
    }

    /// Back on screen after hours, the app's own check is the one that's
    /// awaited: the write comes before its import has ended.
    @Test func aWriteWaitsForTheChecksTheAppMakesItself() async throws {
        pass(.seconds(3 * 3600))
        refresher.tick(presence: .visible)
        #expect(icloud.asked.count == 1)
        pass(.seconds(1))

        #expect(try await write() == .seconds(1))
        #expect(icloud.asked.count == 1)
    }

    // MARK: Reads

    static let note = " Your other devices' latest changes may not be here yet."

    /// What each read says, and whether its value says the data may be old.
    enum Read: CaseIterable {
        case backlog, dayPlan, goals, weeklyGoals, unreviewedDays

        func callAsFunction(_ actions: PlannerActions) throws -> (says: String, mayBeOutdated: Bool) {
            switch self {
            case .backlog:
                let page = try actions.backlog(limit: nil)
                return (String(localized: page.spokenSummary), page.mayBeOutdated)
            case .dayPlan:
                let plan = try actions.dayPlan(on: nil)
                return (String(localized: plan.spokenSummary), plan.mayBeOutdated)
            case .goals:
                let page = try actions.goals(horizon: nil, includeClosed: true)
                return (String(localized: page.spokenSummary), page.mayBeOutdated)
            case .weeklyGoals:
                let page = try actions.goals(horizon: .week, includeClosed: false)
                return (String(localized: page.spokenSummary), page.mayBeOutdated)
            case .unreviewedDays:
                let days = try actions.unreviewedDays()
                return (String(localized: days.spokenSummary), days.mayBeOutdated)
            }
        }
    }

    /// Something for every read to name.
    func fill() throws {
        let goal = Goal(title: "Ship v1", horizon: .week, periodStart: planner.store.today)
        planner.store.context.insert(goal)
        planner.store.todo("Inbox")
        planner.store.block(planner.store.todo("Missed"), day: -1)
        planner.store.block(planner.store.todo("Planned"), day: 0)
        try planner.store.context.save()
    }

    /// Launched for Siri: the store is read before the first import, and
    /// again after it.
    @Test(arguments: Read.allCases)
    func aReadBeforeTheFirstImportSaysSo(read: Read) throws {
        try fill()
        let launched = StoreSyncRefresher(account: { .available }, now: { fake.moment }, ask: {})
        let actions = planner.actions(sync: PlannerSync(launched))
        let fresh = try read(planner.actions())
        #expect(!fresh.mayBeOutdated)

        let early = try read(actions)
        #expect(early.mayBeOutdated)
        #expect(early.says == fresh.says + Self.note)

        launched.importEnded(startedAt: fake.moment.date, endedAt: fake.moment.date, succeeded: true)
        let after = try read(actions)
        #expect(!after.mayBeOutdated)
        #expect(after.says == fresh.says)
    }

    /// Hours in the background: a read answers at once and says the data may
    /// be old. It has asked iCloud, so asked again a moment later it isn't.
    @Test(arguments: Read.allCases)
    func aReadAfterHoursInTheBackgroundSaysSoAndAsks(read: Read) throws {
        try fill()
        let actions = actions(whileWaiting: { Issue.record("Waited") })
        pass(.seconds(59))
        #expect(try !read(actions).mayBeOutdated)
        #expect(icloud.asked.isEmpty)

        pass(.seconds(3 * 3600))
        let stale = try read(actions)
        #expect(stale.mayBeOutdated)
        #expect(stale.says.hasSuffix(Self.note))
        #expect(try read(actions).mayBeOutdated)
        #expect(icloud.asked.count == 1)

        pass(.seconds(2))
        #expect(try !read(actions).mayBeOutdated)
        #expect(icloud.asked.count == 1)
    }

    /// An import that failed brought nothing.
    @Test func aReadAfterAFailedImportStillSaysSo() throws {
        icloud.answer = .fails
        pass(.seconds(3 * 3600))
        let actions = actions()
        #expect(try Read.backlog(actions).mayBeOutdated)
        pass(.seconds(2))
        #expect(try Read.backlog(actions).mayBeOutdated)
    }

    /// Nothing is missing where nothing can come.
    @Test(arguments: Read.allCases)
    func withoutSyncOrAnAccountAReadNeverSaysSo(read: Read) throws {
        try fill()
        pass(.seconds(3 * 3600))
        #expect(try !read(planner.actions(sync: PlannerSync(nil))).mayBeOutdated)

        for account in [SyncAccount.noAccount, .restricted] {
            icloud.account = account
            let answer = try read(actions())
            #expect(!answer.mayBeOutdated, "\(account)")
            #expect(!answer.says.contains("other devices"), "\(account)")
        }
        #expect(icloud.asked.isEmpty)
    }

    /// The lists Siri and Shortcuts offer to pick from are read often and
    /// say nothing, so they don't ask either.
    @Test func thePickersAskForNothing() throws {
        try fill()
        pass(.seconds(3 * 3600))
        let actions = actions()

        let tasks = try actions.suggestedTasks()
        _ = try actions.tasks(matching: "I")
        _ = try actions.tasks(ids: tasks.map(\.id))
        let goals = try actions.suggestedGoals()
        _ = try actions.goals(matching: "Ship")
        _ = try actions.goals(ids: goals.map(\.id))

        #expect(!tasks.isEmpty && !goals.isEmpty)
        #expect(icloud.asked.isEmpty)
    }
}
