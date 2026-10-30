import Foundation
import SwiftData

@Model
final class ChecklistItem {
    var id: UUID = UUID()
    var title: String = ""
    var isDone: Bool = false
    /// Relationships are unordered, so order is kept explicitly.
    var sortIndex: Double = 0
    var todo: Todo?

    init(title: String, sortIndex: Double) {
        self.title = title
        self.sortIndex = sortIndex
    }
}
