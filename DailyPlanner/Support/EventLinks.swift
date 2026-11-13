import Foundation

/// Links in an event's notes, so a meeting link in an invitation is one tap or
/// click away.
nonisolated enum EventLinks {
    /// Built once: the details view calls `attributed(_:)` from `body`.
    /// `NSRegularExpression` and its subclasses are immutable and safe to
    /// share between threads, which the compiler can't see.
    nonisolated(unsafe) private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    /// `notes` with every detected link (web addresses, email addresses) as
    /// a `.link` run. Text without one stays plain.
    static func attributed(_ notes: String) -> AttributedString {
        var attributed = AttributedString(notes)
        guard let detector else { return attributed }
        let matches = detector.matches(in: notes, range: NSRange(notes.startIndex..., in: notes))
        for match in matches {
            guard let url = match.url, let range = Range(match.range, in: attributed) else { continue }
            attributed[range].link = url
        }
        return attributed
    }
}
