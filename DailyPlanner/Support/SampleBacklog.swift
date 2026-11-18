#if DEBUG
import Foundation
import SwiftData

/// The DEBUG `-sampleBacklog N` launch argument's data, for checking the
/// Backlog's rhythm on a simulator without typing tasks in: `N` tasks, one-
/// and two-line titles, estimates from none to 10h 45m.
enum SampleBacklog {
    static let launchArgument = "-sampleBacklog"

    private static let titles: [(String, Int?)] = [
        ("Call the bank about the standing order", 30),
        ("Renew passport", nil),
        ("Fix the bike light", 15),
        ("Read chapter 4", 60),
        ("Sort out the insurance paperwork for the flat before the deadline", 645),
        ("Buy a birthday present for Sam", nil),
        ("Draft the quarterly report outline", 120),
        ("Book the dentist", 15),
        ("Plan the weekend trip", 45),
        ("Clean out the garage", 180),
    ]

    /// Inserts and saves `count` tasks into a store without any.
    static func insert(count: Int, into context: ModelContext) throws {
        guard count > 0, try context.fetchCount(FetchDescriptor<Todo>()) == 0 else { return }
        for index in 0..<count {
            let (title, estimate) = titles[index % titles.count]
            let suffix = index < titles.count ? "" : " (\(index / titles.count + 1))"
            context.insert(Todo(title: title + suffix, estimateMinutes: estimate, backlogSortIndex: Double(index)))
        }
        try context.save()
    }
}
#endif
