import os
import SwiftData

/// New Template's Create: a blank name makes nothing; a taken one opens that
/// template; a new one is inserted and saved. A failed save still opens the
/// new template, whose editor shows the alert (`OpeningSaveFailure`), so the
/// list's own alert stays down. Kept out of the view so tests can drive it.
struct NewTemplate: Equatable {
    /// Whether the editor `create` last opened opens with a failed save.
    private(set) var opensWithSaveFailure = false

    /// The template to open, or nil for a blank name.
    mutating func create(
        named name: String, among templates: [ChecklistTemplate], in context: ModelContext,
        failures: inout SaveFailureAlert, logger: Logger
    ) -> ChecklistTemplate? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let existing = ChecklistTemplate.named(name, among: templates) {
            opensWithSaveFailure = false
            return existing
        }
        let template = ChecklistTemplate(name: name)
        context.insert(template)
        do {
            try context.save()
            failures.succeeded()
            opensWithSaveFailure = false
        } catch {
            logger.error("Saving new template failed: \(error.localizedDescription, privacy: .public)")
            opensWithSaveFailure = true
        }
        return template
    }
}
