import SwiftData
import SwiftUI

/// Hands `content` the blocks `predicate` matches, kept live like any
/// `@Query`. For a view whose predicate depends on its environment (the day
/// from `DayClock`) or on its own derived state, which an `@Query` declared on
/// that view can't read: a predicate built at init would freeze there. Built
/// in the caller's body instead, it's rebuilt whenever that body runs again,
/// at midnight included.
struct BlockQuery<Content: View>: View {
    @Query private var blocks: [Block]
    private let content: ([Block]) -> Content

    init(_ predicate: Predicate<Block>, @ViewBuilder content: @escaping ([Block]) -> Content) {
        _blocks = Query(filter: predicate)
        self.content = content
    }

    var body: some View { content(blocks) }
}

/// `BlockQuery` for several predicates: hands `content` every block any of
/// them matches, each once, kept live. One nested query per predicate, so a
/// change to the number of predicates rebuilds what `content` draws.
struct BlockQueries<Content: View>: View {
    private let predicates: [Predicate<Block>]
    private let content: ([Block]) -> Content

    init(_ predicates: [Predicate<Block>], @ViewBuilder content: @escaping ([Block]) -> Content) {
        self.predicates = predicates
        self.content = content
    }

    var body: some View {
        Link(rest: predicates[...], found: []) { AnyView(content($0)) }
    }

    /// Queries the first of `rest`, then hands what it and the earlier
    /// queries found to the next link. Type-erased, since it nests itself.
    private struct Link: View {
        let rest: ArraySlice<Predicate<Block>>
        let found: [Block]
        let content: ([Block]) -> AnyView

        var body: AnyView {
            guard let first = rest.first else {
                // Windows don't overlap, but a block can't be counted twice anyway.
                var seen = Set<PersistentIdentifier>()
                return content(found.filter { seen.insert($0.persistentModelID).inserted })
            }
            return AnyView(BlockQuery(first) { blocks in
                Link(rest: rest.dropFirst(), found: found + blocks, content: content)
            })
        }
    }
}
