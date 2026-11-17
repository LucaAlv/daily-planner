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

    /// Schemes an event's URL may open with a tap: web pages and email.
    private static let openableSchemes: Set<String> = ["http", "https", "mailto"]

    /// Whether the details view opens `url` with a tap. An event's URL comes
    /// from whoever sent the invitation, so another scheme (`tel:`, `file:`,
    /// an app's own) or none shows as text instead. Schemes are
    /// case-insensitive.
    static func isOpenable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return openableSchemes.contains(scheme)
    }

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
