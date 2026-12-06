import Foundation
import SwiftData

// The store's schema versions and how a store moves between them
// (`docs/plans/time-zone-days.md` D2, ADR 0003).
//
// V1 is the schema every store had before days became `CalendarDay`s: days as
// `Date`s. V2 adds the day numbers beside them. V3, the live models, drops the
// `Date`s, and its custom stage first fills the numbers in from them while
// both are there. Each store converts itself
// once, when it's first opened by a build with this plan, before any view
// reads it.
//
// The V1 and V2 classes copy only what the store sees: stored attributes and
// relationships, with the same names, types and options as the models that
// wrote them. Never edit V1: if it stops matching those models, SwiftData
// can't find a store's version and the container fails to open. Entity names
// come from the class names, so the nested `SchemaV1.Block` is the store's
// `Block`. V3 is frozen the same way.

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self] }

    static var stages: [MigrationStage] { [v1ToV2, v2ToV3, v3ToV4] }

    /// Adds the day numbers beside the dates, at their defaults.
    static let v1ToV2 = MigrationStage.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)

    /// Fills the numbers from the dates on the V2 store, then drops the dates.
    /// The fill runs before the drop, not after V1 → V2: a crash or throw
    /// in it leaves a V2 store with its dates, which the next launch fills
    /// again (the fill gives the same numbers every time), where filling
    /// after V1 → V2 would leave numbers at their defaults for this stage to
    /// make permanent.
    static let v2ToV3 = MigrationStage.custom(
        fromVersion: SchemaV2.self,
        toVersion: SchemaV3.self,
        willMigrate: { context in
            try DayNumberMigration.fill(context, calendar: .current)
        },
        didMigrate: nil
    )

    /// Adds checklist templates, with none in them.
    static let v3ToV4 = MigrationStage.lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self)
}

/// V1 → V2's work: each day number from the `Date` beside it.
nonisolated enum DayNumberMigration {
    /// `calendar` is the zone local-midnight days were most likely written
    /// in: the device's own (`.current`). Goal periods were written at noon
    /// UTC (the old `PeriodDay`), so they're read in UTC whatever `calendar`
    /// says: noon UTC is already the next day at UTC+13. Optional days stay
    /// nil when their `Date` is nil.
    static func fill(_ context: ModelContext, calendar: Calendar) throws {
        func local(_ date: Date) -> Int { CalendarDay(date, calendar: calendar).number }
        func utc(_ date: Date) -> Int { CalendarDay(date, calendar: utcCalendar).number }

        for block in try context.fetch(FetchDescriptor<SchemaV2.Block>()) {
            block.dayNumber = local(block.day)
            block.movedToNumber = block.movedTo.map(local)
        }
        for review in try context.fetch(FetchDescriptor<SchemaV2.DayReview>()) {
            review.dayNumber = local(review.day)
        }
        for todo in try context.fetch(FetchDescriptor<SchemaV2.Todo>()) {
            todo.preferredDayNumber = todo.preferredDay.map(local)
        }
        for goal in try context.fetch(FetchDescriptor<SchemaV2.Goal>()) {
            goal.periodStartNumber = goal.periodStart.map(utc)
        }
        for plan in try context.fetch(FetchDescriptor<SchemaV2.PeriodPlan>()) {
            plan.periodStartNumber = utc(plan.periodStart)
        }
        try context.save()
    }

    static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}

// MARK: - V4: the live models

enum SchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, DayReview.self, Goal.self, PeriodPlan.self, ChecklistTemplate.self]
    }
}

// MARK: - V3: days as numbers, before checklist templates

enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, DayReview.self, Goal.self, PeriodPlan.self]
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
        var preferredDayNumber: Int?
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
        var dayNumber: Int = 0
        var startMinute: Int?
        var plannedMinutes: Int = 30
        var outcomeRaw: String?
        var actualMinutes: Int?
        var completedAt: Date?
        var movedToNumber: Int?
        var copyID: UUID = UUID()
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class DayReview {
        var dayNumber: Int = 0
        var reviewedAt: Date = Date.now
        init() {}
    }

    @Model nonisolated final class Goal {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var horizonRaw: String = "week"
        var periodStartNumber: Int?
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

    @Model nonisolated final class PeriodPlan {
        var horizonRaw: String = "week"
        var periodStartNumber: Int = 0
        var plannedAt: Date = Date.now
        init() {}
    }
}

// MARK: - V2: day numbers beside the dates

enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, DayReview.self, Goal.self, PeriodPlan.self]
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
        var preferredDayNumber: Int?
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
        var dayNumber: Int = 0
        var startMinute: Int?
        var plannedMinutes: Int = 30
        var outcomeRaw: String?
        var actualMinutes: Int?
        var completedAt: Date?
        var movedTo: Date?
        var movedToNumber: Int?
        var copyID: UUID = UUID()
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class DayReview {
        var day: Date = Date.distantPast
        var dayNumber: Int = 0
        var reviewedAt: Date = Date.now
        init() {}
    }

    @Model nonisolated final class Goal {
        var id: UUID = UUID()
        var title: String = ""
        var notes: String = ""
        var horizonRaw: String = "week"
        var periodStart: Date?
        var periodStartNumber: Int?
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

    @Model nonisolated final class PeriodPlan {
        var horizonRaw: String = "week"
        var periodStart: Date = Date.distantPast
        var periodStartNumber: Int = 0
        var plannedAt: Date = Date.now
        init() {}
    }
}

// MARK: - V1: days as dates (0.1.0 and every store before this plan)

enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Todo.self, ChecklistItem.self, Block.self, DayReview.self, Goal.self, PeriodPlan.self]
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
        var copyID: UUID = UUID()
        var todo: Todo?
        init() {}
    }

    @Model nonisolated final class DayReview {
        var day: Date = Date.distantPast
        var reviewedAt: Date = Date.now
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

    @Model nonisolated final class PeriodPlan {
        var horizonRaw: String = "week"
        var periodStart: Date = Date.distantPast
        var plannedAt: Date = Date.now
        init() {}
    }
}
