#if DEBUG
import Foundation
import SwiftData

/// The DEBUG `-sampleTemplates` launch argument's data: two checklist
/// templates, for checking a task's Templates menu and Settings' list on a
/// simulator without typing them in.
enum SampleTemplates {
    static let launchArgument = "-sampleTemplates"

    /// Inserts and saves the samples into a store without templates.
    static func insert(into context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<ChecklistTemplate>()) == 0 else { return }
        context.insert(ChecklistTemplate(name: "Trip home", items: [
            "Charger", "Laptop", "Laundry", "Toothbrush", "Gift for Mum", "Train ticket", "Keys to the flat",
        ]))
        context.insert(ChecklistTemplate(name: "Gym bag", items: ["Towel", "Shoes", "Water bottle"]))
        try context.save()
    }
}
#endif
