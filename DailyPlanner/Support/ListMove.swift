import Foundation

// `nonisolated`: the models call this from outside the main actor, which the
// target's default isolation would otherwise forbid.
nonisolated extension Array {
    /// The array after a `List.onMove` of `source` to `destination`, where
    /// `destination` counts positions before removal. Not named `move`: that
    /// would clash with SwiftUI's `MutableCollection.move(fromOffsets:toOffset:)`
    /// in views. Offsets must be in range; callers guard that.
    func reordered(fromOffsets source: IndexSet, toOffset destination: Int) -> [Element] {
        var items = self
        let moving = source.map { items[$0] }
        for offset in source.reversed() { items.remove(at: offset) }
        let insertion = destination - source.count(in: 0..<destination)
        items.insert(contentsOf: moving, at: insertion)
        return items
    }
}
