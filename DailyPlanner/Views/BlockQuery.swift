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
