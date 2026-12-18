import os
import SwiftData

/// New Template's Create: a blank name makes nothing; a taken one opens that
/// template; a new one is inserted and saved. A failed save still opens the
/// new template, under the window's alert (`SaveFailureHost`). Kept out of
/// the view so tests can drive it.
enum NewTemplate {
    /// The template to open, or nil for a blank name.
    static func create(
        named name: String, among templates: [ChecklistTemplate], in context: ModelContext,
        failures: SaveFailureHost, logger: Logger
    ) -> ChecklistTemplate? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        if let existing = ChecklistTemplate.named(name, among: templates) { return existing }
        let template = ChecklistTemplate(name: name)
        context.insert(template)
        failures.save(context, logger: logger, "new template")
        return template
    }
}
