import SwiftUI

/// A timeline title that wraps only between words. In a narrow column `Text`
/// hyphenates a word that doesn't fit ("Den-tist"), which reads as a typo at
/// a glance; here such a title keeps to one line and truncates instead
/// ("Denti…"), as Calendar does. Titles whose words all fit wrap as usual.
///
/// Takes its font and colour from the environment, like `Text`.
struct WordWrappedTitle: View {
    let title: String
    /// Lines when every word fits on one.
    let lineLimit: Int

    /// The widest single word at the current font, measured off screen.
    @State private var widestWord: CGFloat = 0
    @State private var width: CGFloat = 0

    private var words: [String] {
        title.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    var body: some View {
        Text(title)
            // Before the first measurement both are 0, so the title wraps.
            .lineLimit(widestWord > width + 0.5 ? 1 : lineLimit)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(alignment: .topLeading) {
                if lineLimit > 1 {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                            Text(word).lineLimit(1).fixedSize()
                        }
                    }
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widestWord = $0 }
                }
            }
    }
}
