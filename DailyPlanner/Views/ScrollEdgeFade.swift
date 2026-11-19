import SwiftUI

/// Fades a scroll view's content out at an edge while more lies past it, so a
/// row or chip cut off by the edge reads as "more this way" rather than as a
/// clipping mistake. An edge scrolled all the way stays crisp, so the first
/// and last items never fade once they're reached.
struct ScrollEdgeFade: ViewModifier {
    let axis: Axis
    /// How far the fade reaches into the content.
    let length: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var edges = Edges()

    private struct Edges: Equatable {
        /// More content before the leading or top edge.
        var before = false
        /// More content past the trailing or bottom edge.
        var after = false
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Edges.self) { geometry in
                let offset: CGFloat
                let hidden: CGFloat
                switch axis {
                case .vertical:
                    offset = geometry.contentOffset.y + geometry.contentInsets.top
                    hidden = geometry.contentSize.height - geometry.containerSize.height
                case .horizontal:
                    offset = geometry.contentOffset.x + geometry.contentInsets.leading
                    hidden = geometry.contentSize.width - geometry.containerSize.width
                }
                // Half a point of slack, so rounding doesn't leave a faded edge.
                return Edges(before: offset > 0.5, after: offset < hidden - 0.5)
            } action: { _, new in
                withAnimation(Motion.standard(reduceMotion: reduceMotion)) { edges = new }
            }
            .mask { mask }
    }

    @ViewBuilder
    private var mask: some View {
        switch axis {
        case .vertical:
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: edges.before ? length : 0)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: edges.after ? length : 0)
            }
        case .horizontal:
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: edges.before ? length : 0)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: edges.after ? length : 0)
            }
        }
    }
}

extension View {
    /// See `ScrollEdgeFade`. Apply it to the scroll view itself.
    func scrollEdgeFade(_ axis: Axis = .vertical, length: CGFloat) -> some View {
        modifier(ScrollEdgeFade(axis: axis, length: length))
    }
}
