import CoreData
import Foundation
import SwiftData
import Testing

/// The move from days as `Date`s to `CalendarDay`s (`AppMigrationPlan`,
/// `StoredDay`): a store and the stored settings written by an older build
/// open with the same dates, and nothing else is lost.
@Suite("Day migration")
struct DayMigrationTests {
    func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    /// Local midnight of a date in `calendar`: how older builds stored a block's day.
    func midnight(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// Noon UTC on a date: how older builds stored a goal's period start.
    func noonUTC(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar("UTC").date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func insert(_ models: [any PersistentModel], into context: ModelContext) {
        for model in models { context.insert(model) }
    }

    // MARK: The V1 → V2 fill

    /// A V2 store in memory, both kinds of attribute side by side.
    func v2Context() throws -> (ModelContainer, ModelContext) {
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self), configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return (container, container.mainContext)
    }

    @Test func localMidnightsBecomeTheirDates() throws {
        let berlin = calendar("Europe/Berlin")
        let (container, context) = try v2Context()
        _ = container
        let todo = SchemaV2.Todo()
        todo.preferredDay = midnight(2026, 11, 25, in: berlin)
        let block = SchemaV2.Block()
        block.day = midnight(2026, 11, 24, in: berlin)
        block.movedTo = midnight(2026, 11, 25, in: berlin)
        block.todo = todo
        let review = SchemaV2.DayReview()
        review.day = midnight(2026, 11, 24, in: berlin)
        insert([todo, block, review], into: context)

        try DayNumberMigration.fill(context, calendar: berlin)

        #expect(block.dayNumber == CalendarDay(year: 2026, month: 11, day: 24).number)
        #expect(block.movedToNumber == CalendarDay(year: 2026, month: 11, day: 25).number)
        #expect(review.dayNumber == CalendarDay(year: 2026, month: 11, day: 24).number)
        #expect(todo.preferredDayNumber == CalendarDay(year: 2026, month: 11, day: 25).number)
    }

    /// The app fills with `Calendar.current`, which on a Mac set to the
    /// Buddhist or Japanese calendar isn't Gregorian: the days still come out
    /// as their Gregorian dates in that calendar's zone. Instants near both
    /// ends of the day, in zones at both ends of the clock
    /// (`CalendarDayTests.edgeZones`), so the machine's zone would give
    /// another date.
    @Test(arguments: [Calendar.Identifier.buddhist, .japanese], CalendarDayTests.edgeZones)
    func anyCalendarFillsTheGregorianDates(_ identifier: Calendar.Identifier, zone: String) throws {
        let gregorian = calendar(zone)
        var local = Calendar(identifier: identifier)
        local.timeZone = gregorian.timeZone
        let (container, context) = try v2Context()
        _ = container
        let todo = SchemaV2.Todo()
        todo.preferredDay = gregorian.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 23, minute: 30))
        let block = SchemaV2.Block()
        block.day = gregorian.date(from: DateComponents(year: 2026, month: 11, day: 24, minute: 30))!
        block.movedTo = todo.preferredDay
        block.todo = todo
        let review = SchemaV2.DayReview()
        review.day = gregorian.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 23, minute: 30))!
        insert([todo, block, review], into: context)

        try DayNumberMigration.fill(context, calendar: local)

        #expect(block.dayNumber == CalendarDay(year: 2026, month: 11, day: 24).number)
        #expect(block.movedToNumber == CalendarDay(year: 2026, month: 11, day: 25).number)
        #expect(review.dayNumber == CalendarDay(year: 2026, month: 11, day: 24).number)
        #expect(todo.preferredDayNumber == CalendarDay(year: 2026, month: 11, day: 25).number)
    }

    @Test func emptyOptionalDaysStayEmpty() throws {
        let (container, context) = try v2Context()
        _ = container
        let todo = SchemaV2.Todo()
        let block = SchemaV2.Block()
        block.day = midnight(2026, 11, 24, in: .localGregorian)
        let project = SchemaV2.Goal()
        project.horizonRaw = "project"
        insert([todo, block, project], into: context)

        try DayNumberMigration.fill(context, calendar: .localGregorian)

        #expect(block.movedToNumber == nil)
        #expect(todo.preferredDayNumber == nil)
        #expect(project.periodStartNumber == nil)
    }

    /// Noon UTC is already the next day at UTC+13, so reading a goal's start
    /// in the device's zone there would move every goal a day.
    @Test func goalPeriodsAreReadInUTCWhateverTheZone() throws {
        for zone in ["Pacific/Auckland", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Europe/Berlin"] {
            let (container, context) = try v2Context()
            _ = container
            let goal = SchemaV2.Goal()
            goal.periodStart = noonUTC(2026, 11, 23)
            let plan = SchemaV2.PeriodPlan()
            plan.periodStart = noonUTC(2026, 11, 1)
            insert([goal, plan], into: context)

            try DayNumberMigration.fill(context, calendar: calendar(zone))

            #expect(goal.periodStartNumber == CalendarDay(year: 2026, month: 11, day: 23).number, "\(zone)")
            #expect(plan.periodStartNumber == CalendarDay(year: 2026, month: 11, day: 1).number, "\(zone)")
        }
    }

    /// The accepted risk: a device that moved zones since writing its days
    /// converts them in the new zone. West of where they were written, a
    /// local midnight reads as the evening before.
    @Test func daysWrittenInAnotherZoneConvertInTheCurrentOne() throws {
        let (container, context) = try v2Context()
        _ = container
        let block = SchemaV2.Block()
        block.day = midnight(2026, 11, 24, in: calendar("Europe/Berlin"))
        context.insert(block)

        try DayNumberMigration.fill(context, calendar: calendar("America/New_York"))

        #expect(block.dayNumber == CalendarDay(year: 2026, month: 11, day: 23).number)
    }

    // MARK: A whole store, V1 to the live models

    /// A store file written with the V1 models, unversioned like every store
    /// before the migration plan, then opened as the app opens it.
    // Value (StoreUpgrade step): protects=the app's open sequence, StoreUpgrade then the plan, keeps a V1 store's dates; fails_when=StoreUpgrade misreads a V1 store or its mark breaks the staged migration; why_new=this test opened with the plan alone, which the app never does; seam=none; no_claim=a store file from a real device (written here with the V1 models)
    @Test func aV1StoreOpensWithTheSameDates() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DayMigration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("v1.store")
        let local = Calendar.localGregorian
        let reviewed = midnight(2026, 11, 23, in: local)
        let planned = midnight(2026, 11, 24, in: local)

        do {
            let container = try ModelContainer(
                for: Schema(SchemaV1.models), configurations: ModelConfiguration(url: url)
            )
            let context = container.mainContext
            let parent = SchemaV1.Goal()
            parent.title = "First flight"
            parent.horizonRaw = "month"
            parent.periodStart = noonUTC(2026, 11, 1)
            let goal = SchemaV1.Goal()
            goal.title = "Airframe"
            goal.periodStart = noonUTC(2026, 11, 23)
            goal.parent = parent
            let todo = SchemaV1.Todo()
            todo.title = "Solder the battery"
            todo.preferredDay = planned
            todo.goal = goal
            let item = SchemaV1.ChecklistItem()
            item.title = "Buy flux"
            item.todo = todo
            let done = SchemaV1.Block()
            done.day = reviewed
            done.startMinute = 9 * 60
            done.outcomeRaw = "moved"
            done.movedTo = planned
            done.todo = todo
            let open = SchemaV1.Block()
            open.day = planned
            open.startMinute = 10 * 60
            open.todo = todo
            let review = SchemaV1.DayReview()
            review.day = reviewed
            let plan = SchemaV1.PeriodPlan()
            plan.periodStart = noonUTC(2026, 11, 23)
            insert([parent, goal, todo, item, done, open, review, plan], into: context)
            try context.save()
        }

        // As `DailyPlannerApp` opens it: `StoreUpgrade` first, which leaves a
        // V1 store as it is and only marks it.
        #expect(StoreUpgrade.matchesAVersion(try metadata(url)))
        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        #expect(StoreUpgrade.isVersioned(try metadata(url)))
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        let context = container.mainContext
        let reviewedDay = CalendarDay(year: 2026, month: 11, day: 23)
        let plannedDay = CalendarDay(year: 2026, month: 11, day: 24)

        let todo = try #require(try context.fetch(FetchDescriptor<Todo>()).first)
        #expect(todo.title == "Solder the battery")
        #expect(todo.preferredDay == plannedDay)
        #expect(todo.sortedChecklist.map(\.title) == ["Buy flux"])
        let blocks = (todo.blocks ?? []).sorted { $0.day < $1.day }
        #expect(blocks.map(\.day) == [reviewedDay, plannedDay])
        #expect(blocks.map(\.startMinute) == [9 * 60, 10 * 60])
        #expect(blocks.first?.movedTo == plannedDay)
        #expect(blocks.last?.movedTo == nil)
        #expect(try context.fetch(FetchDescriptor<DayReview>()).map(\.day) == [reviewedDay])
        let goal = try #require(todo.goal)
        #expect(goal.periodStart == CalendarDay(year: 2026, month: 11, day: 23))
        #expect(goal.parent?.periodStart == CalendarDay(year: 2026, month: 11, day: 1))
        #expect(try context.fetch(FetchDescriptor<PeriodPlan>()).map(\.periodStart) == [reviewedDay])
        // Predicates read the new numbers.
        #expect(try context.fetch(FetchDescriptor(predicate: Block.onDay(plannedDay))).count == 1)
    }

    /// A store from before `Block.copyID` (the Mac's stores, or a device
    /// that last ran an older build) matches no version of the plan.
    /// `StoreUpgrade` brings it to V1 first, as builds before the plan did.
    @Test func aStoreOlderThanV1IsBroughtUpFirst() throws {
        let url = try temporaryStore("v0")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let planned = midnight(2026, 11, 24, in: .localGregorian)
        do {
            let container = try ModelContainer(for: Schema(SchemaV0.models), configurations: ModelConfiguration(url: url))
            let todo = SchemaV0.Todo()
            todo.title = "Older"
            let block = SchemaV0.Block()
            block.day = planned
            block.todo = todo
            insert([todo, block], into: container.mainContext)
            try container.mainContext.save()
        }
        #expect(!StoreUpgrade.matchesAVersion(try metadata(url)))

        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )

        let block = try #require(try container.mainContext.fetch(FetchDescriptor<Block>()).first)
        #expect(block.day == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(block.todo?.title == "Older")
        #expect(StoreUpgrade.isVersioned(try metadata(url)))
    }

    /// A store as 0.1.0 left it: no goals or period plans at all, no
    /// `Todo.preferredDay`, no `Block.copyID`. Its days, a moved block's
    /// `movedTo` and its review day survive both steps of the open.
    // Value: protects=a 0.1.0-shaped store (no Goal/PeriodPlan, preferredDay or copyID) opens with its block days, movedTo and review day; fails_when=the pre-V1 open fails on missing entities, or the V1→V2 fill drops or shifts movedTo or a review day; why_new=SchemaV0 lacks only copyID and sets no movedTo or review; seam=none; no_claim=a real device's store file (test models mirror 0.1.0's; written and read in the test machine's zone)
    @Test func aStoreFromTheFirstReleaseOpensWithItsDays() throws {
        let url = try temporaryStore("v0.1")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let reviewed = midnight(2026, 11, 23, in: .localGregorian)
        let planned = midnight(2026, 11, 24, in: .localGregorian)
        do {
            let container = try ModelContainer(
                for: Schema(SchemaFirstRelease.models), configurations: ModelConfiguration(url: url)
            )
            let todo = SchemaFirstRelease.Todo()
            todo.title = "Solder the battery"
            let item = SchemaFirstRelease.ChecklistItem()
            item.title = "Buy flux"
            item.todo = todo
            let moved = SchemaFirstRelease.Block()
            moved.day = reviewed
            moved.startMinute = 9 * 60
            moved.outcomeRaw = "moved"
            moved.movedTo = planned
            moved.todo = todo
            let open = SchemaFirstRelease.Block()
            open.day = planned
            open.todo = todo
            let review = SchemaV1.DayReview()
            review.day = reviewed
            insert([todo, item, moved, open, review], into: container.mainContext)
            try container.mainContext.save()
        }
        let first = try metadata(url)
        #expect(!StoreUpgrade.matchesAVersion(first))
        #expect(!StoreUpgrade.isVersioned(first))

        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        let context = container.mainContext
        let reviewedDay = CalendarDay(year: 2026, month: 11, day: 23)
        let plannedDay = CalendarDay(year: 2026, month: 11, day: 24)

        let todo = try #require(try context.fetch(FetchDescriptor<Todo>()).first)
        #expect(todo.title == "Solder the battery")
        #expect(todo.preferredDay == nil)
        #expect(todo.goal == nil)
        #expect(todo.sortedChecklist.map(\.title) == ["Buy flux"])
        let blocks = (todo.blocks ?? []).sorted { $0.day < $1.day }
        #expect(blocks.map(\.day) == [reviewedDay, plannedDay])
        #expect(blocks.map(\.movedTo) == [plannedDay, nil])
        #expect(blocks.map(\.startMinute) == [9 * 60, nil])
        #expect(blocks.first?.outcomeRaw == "moved")
        #expect(try context.fetch(FetchDescriptor<DayReview>()).map(\.day) == [reviewedDay])
        #expect(try context.fetch(FetchDescriptor<Goal>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<PeriodPlan>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor(predicate: Block.onDay(plannedDay))).count == 1)
        #expect(StoreUpgrade.isVersioned(try metadata(url)))
    }

    /// A store already on the latest version is never opened with the V1
    /// models, which would migrate it backwards and drop its days.
    @Test func aCurrentStoreIsLeftAlone() throws {
        let url = try temporaryStore("v3")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        do {
            let container = try ModelContainer(
                for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
            )
            let todo = Todo(title: "Task")
            container.mainContext.insert(todo)
            container.mainContext.insert(Block(todo: todo, day: day, startMinute: nil, plannedMinutes: 30))
            try container.mainContext.save()
        }
        #expect(StoreUpgrade.matchesAVersion(try metadata(url)))

        // Reopened, as on the next launch.
        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        #expect(try container.mainContext.fetch(FetchDescriptor<Block>()).map(\.day) == [day])
        #expect(StoreUpgrade.isVersioned(try metadata(url)))
    }

    /// A store a later build wrote matches no version either, but it isn't
    /// older: opening it with the V1 models would drop its day numbers. It
    /// carries the mark this build left, so it's refused and left as it was.
    @Test func aStoreFromANewerSchemaIsRefused() throws {
        let url = try temporaryStore("v4")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        do {
            let container = try ModelContainer(
                for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
            )
            let todo = Todo(title: "Task")
            container.mainContext.insert(todo)
            container.mainContext.insert(Block(todo: todo, day: day, startMinute: nil, plannedMinutes: 30))
            try container.mainContext.save()
        }
        // This build's next launch marks it.
        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        // A later build adds a model, as its own unversioned or staged open would.
        do {
            _ = try ModelContainer(for: Schema(SchemaLater.models), configurations: ModelConfiguration(url: url))
        }
        let later = try metadata(url)
        #expect(!StoreUpgrade.matchesAVersion(later))
        #expect(StoreUpgrade.isVersioned(later))

        #expect(throws: StoreUpgrade.Refusal.self) { try StoreUpgrade.bringToV1IfOlder(storeAt: url) }

        // Untouched: still the later schema, with its days.
        let container = try ModelContainer(for: Schema(SchemaLater.models), configurations: ModelConfiguration(url: url))
        #expect(try container.mainContext.fetch(FetchDescriptor<Block>()).map(\.day) == [day])
    }

    // Value: protects=a V2 store left with its dates and default day numbers (a fill
    // interrupted on an earlier launch) still opens in V3 on its dates; fails_when=the fill
    // runs only after V1 → V2, so V2 → V3 drops the dates and keeps the defaults;
    // why_new=every other test starts from V1 or older; seam=none; no_claim=a real crash
    // mid-migration (the interrupted state is written directly)
    @Test func aV2StoreWithUnfilledNumbersOpensOnItsDates() throws {
        let url = try temporaryStore("v2")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let planned = midnight(2026, 11, 24, in: .localGregorian)
        do {
            let container = try ModelContainer(
                for: Schema(versionedSchema: SchemaV2.self), configurations: ModelConfiguration(url: url)
            )
            let todo = SchemaV2.Todo()
            todo.title = "Interrupted"
            let block = SchemaV2.Block()
            block.day = planned
            block.todo = todo
            let plan = SchemaV2.PeriodPlan()
            plan.periodStart = noonUTC(2026, 11, 23)
            insert([todo, block, plan], into: container.mainContext)
            try container.mainContext.save()
            #expect(block.dayNumber == 0)
        }

        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )

        let block = try #require(try container.mainContext.fetch(FetchDescriptor<Block>()).first)
        #expect(block.day == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(block.todo?.title == "Interrupted")
        let plan = try #require(try container.mainContext.fetch(FetchDescriptor<PeriodPlan>()).first)
        #expect(plan.periodStart == CalendarDay(year: 2026, month: 11, day: 23))
    }

    // Value: protects=every task, block and goal written before checklist templates opens
    // unchanged in V4, which adds them; fails_when=V3 isn't kept as its own version (the
    // store then matches none and is refused or can't open); why_new=every other test
    // starts from V2 or older; seam=StoreUpgrade + AppMigrationPlan; no_claim=CloudKit
    @Test func aV3StoreOpensWithItsTasksAndNoTemplates() throws {
        let url = try temporaryStore("v3")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        do {
            let container = try ModelContainer(
                for: Schema(versionedSchema: SchemaV3.self), configurations: ModelConfiguration(url: url)
            )
            let todo = SchemaV3.Todo()
            todo.title = "Pack things"
            let item = SchemaV3.ChecklistItem()
            item.title = "Charger"
            item.todo = todo
            let block = SchemaV3.Block()
            block.dayNumber = CalendarDay(year: 2026, month: 12, day: 18).number
            block.todo = todo
            insert([todo, item, block], into: container.mainContext)
            try container.mainContext.save()
        }

        #expect(StoreUpgrade.matchesAVersion(try metadata(url)))
        try StoreUpgrade.bringToV1IfOlder(storeAt: url)
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        let context = container.mainContext

        let todo = try #require(try context.fetch(FetchDescriptor<Todo>()).first)
        #expect(todo.title == "Pack things")
        #expect(todo.sortedChecklist.map(\.title) == ["Charger"])
        #expect(todo.blocks?.map(\.day) == [CalendarDay(year: 2026, month: 12, day: 18)])
        #expect(try context.fetch(FetchDescriptor<ChecklistTemplate>()).isEmpty)

        // Extended. Value: protects=a template saved in the migrated store is there, with its
        // items in order, on the next launch; fails_when=the V3→V4 stage leaves no usable
        // template table or `items` doesn't come back from the file as it was written;
        // why_new=every template test uses the in-memory store and this one only fetched none;
        // seam=none; no_claim=CloudKit's copy of `items`
        context.insert(ChecklistTemplate(name: "Trip home", items: ["Laundry", "Charger", "Gift for Mum"]))
        try context.save()
        let relaunched = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        let template = try #require(try relaunched.mainContext.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        #expect(template.name == "Trip home")
        #expect(template.items == ["Laundry", "Charger", "Gift for Mum"])
    }

    // Value: protects=a store this build creates is marked on its first launch, so a later
    // build's one-launch store is refused, not opened with the V1 models; fails_when=the
    // no-store branch returns without creating and marking the store; why_new=the mark was
    // only tested on stores that already existed; seam=none; no_claim=a real device's first launch
    @Test func aFreshStoreIsMarkedOnItsFirstLaunch() throws {
        // In a folder that doesn't exist yet, as on a fresh install.
        let root = try temporaryStore("unused").deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "Application Support/fresh.store")
        try StoreUpgrade.bringToV1IfOlder(storeAt: url)

        let created = try metadata(url)
        #expect(StoreUpgrade.isVersioned(created))
        #expect(StoreUpgrade.matchesAVersion(created))
        let container = try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: ModelConfiguration(url: url)
        )
        #expect(try container.mainContext.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    func temporaryStore(_ name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DayMigration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("\(name).store")
    }

    func metadata(_ url: URL) throws -> [String: Any] {
        try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url, options: nil)
    }

    // MARK: Stored settings

    func defaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "DayMigrationTests.\(UUID().uuidString)"))
    }

    @Test func olderStoredDaysMoveToTheirNewKeys() throws {
        let defaults = try defaults()
        let berlin = calendar("Europe/Berlin")
        defaults.set(midnight(2026, 11, 24, in: berlin).timeIntervalSinceReferenceDate, forKey: "morningGateDay")
        defaults.set(midnight(2026, 11, 25, in: berlin).timeIntervalSinceReferenceDate, forKey: "planSessionEndedOn")

        StoredDay.migrate(in: defaults, calendar: berlin)

        #expect(defaults.integer(forKey: StoredDay.morningGateKey) == CalendarDay(year: 2026, month: 11, day: 24).number)
        #expect(defaults.integer(forKey: StoredDay.planSessionEndedKey) == CalendarDay(year: 2026, month: 11, day: 25).number)
        #expect(defaults.object(forKey: "morningGateDay") == nil)
        #expect(defaults.object(forKey: "planSessionEndedOn") == nil)
    }

    @Test func noOlderDayLeavesNoNewKey() throws {
        let defaults = try defaults()
        defaults.set(0.0, forKey: "morningGateDay")

        StoredDay.migrate(in: defaults)

        #expect(defaults.object(forKey: StoredDay.morningGateKey) == nil)
        #expect(defaults.object(forKey: "morningGateDay") == nil)
        #expect(StoredDay.day(StoredDay.none) == nil)
    }

    @Test func aNewerDayIsKept() throws {
        let defaults = try defaults()
        let newer = CalendarDay(year: 2026, month: 11, day: 30)
        defaults.set(StoredDay.number(newer), forKey: StoredDay.morningGateKey)
        defaults.set(midnight(2026, 11, 24, in: .localGregorian).timeIntervalSinceReferenceDate, forKey: "morningGateDay")

        StoredDay.migrate(in: defaults)

        #expect(StoredDay.day(defaults.integer(forKey: StoredDay.morningGateKey)) == newer)
        #expect(defaults.object(forKey: "morningGateDay") == nil)
    }
}

/// A store from before `Block.copyID`: `SchemaV1` without it. Its
/// relationships need their own copies of the classes that hold them.
enum SchemaV0: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(0, 9, 0) }
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, SchemaV1.DayReview.self, Goal.self, SchemaV1.PeriodPlan.self]
    }

    @Model nonisolated final class Todo {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var estimateMinutes: Int?
        var backlogSortIndex: Double = 0
        var createdAt: Date = Date.now
        var completedAt: Date?
        var cancelledAt: Date?
        var preferredDay: Date?
        var goal: Goal?
        @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.todo)
        var checklist: [ChecklistItem]? = []
        @Relationship(deleteRule: .cascade, inverse: \Block.todo)
        var blocks: [Block]? = []
        init() {}
    }

    @Model nonisolated final class ChecklistItem {
        var id: UUID = UUID()
        var title: String = ""
        var isDone: Bool = false
        var sortIndex: Double = 0
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class Block {
        var id: UUID = UUID()
        var day: Date = Date.distantPast
        var startMinute: Int?
        var plannedMinutes: Int = 30
        var outcomeRaw: String?
        var actualMinutes: Int?
        var completedAt: Date?
        var movedTo: Date?
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class Goal {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var horizonRaw: String = "week"
        var periodStart: Date?
        var sortIndex: Double = 0
        var createdAt: Date = Date.now
        var outcomeRaw: String?
        var closedAt: Date?
        var continuesID: UUID?
        var parent: Goal?
        @Relationship(deleteRule: .nullify, inverse: \Goal.parent)
        var children: [Goal]? = []
        @Relationship(deleteRule: .nullify, inverse: \Todo.goal)
        var todos: [Todo]? = []
        init() {}
    }
}

/// The store 0.1.0 wrote: `Todo`, `ChecklistItem`, `Block` and `DayReview`
/// only, before goals, `Todo.preferredDay` and `Block.copyID`. Its
/// relationships need their own copies of the classes that hold them.
enum SchemaFirstRelease {
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, SchemaV1.DayReview.self]
    }

    @Model nonisolated final class Todo {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var estimateMinutes: Int?
        var backlogSortIndex: Double = 0
        var createdAt: Date = Date.now
        var completedAt: Date?
        var cancelledAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.todo)
        var checklist: [ChecklistItem]? = []
        @Relationship(deleteRule: .cascade, inverse: \Block.todo)
        var blocks: [Block]? = []
        init() {}
    }

    @Model nonisolated final class ChecklistItem {
        var id: UUID = UUID()
        var title: String = ""
        var isDone: Bool = false
        var sortIndex: Double = 0
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class Block {
        var id: UUID = UUID()
        var day: Date = Date.distantPast
        var startMinute: Int?
        var plannedMinutes: Int = 30
        var outcomeRaw: String?
        var actualMinutes: Int?
        var completedAt: Date?
        var movedTo: Date?
        var todo: Todo?
        init() {}
    }
}

/// A schema a later build might have: the live models and one more.
enum SchemaLater {
    static var models: [any PersistentModel.Type] { AppSchema.models + [Note.self] }

    @Model nonisolated final class Note {
        var text: String = ""
        init() {}
    }
}
