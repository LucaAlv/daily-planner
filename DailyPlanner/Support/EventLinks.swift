import Foundation

/// Which of an event's links open with a tap or click: its URL field and the
/// links detected in its notes, so a meeting link in an invitation is one tap
/// away. Both come from whoever sent the invitation, so only web and email
/// links open; anything else stays text.
nonisolated enum EventLinks {
    /// Built once: the details view calls `attributed(_:)` from `body`.
    /// `NSRegularExpression` and its subclasses are immutable and safe to
    /// share between threads, which the compiler can't see.
    nonisolated(unsafe) private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    /// Schemes an event's link may open with a tap: web pages and email.
    private static let openableSchemes: Set<String> = ["http", "https", "mailto"]

    /// Whether the details view opens `url` with a tap. Another scheme
    /// (`tel:`, `file:`, an app's own) or none shows as text instead.
    /// Schemes are case-insensitive.
    static func isOpenable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return openableSchemes.contains(scheme)
    }

    /// `notes` with every detected link that `isOpenable` allows (web
    /// addresses, email addresses) as a `.link` run. Other detected links
    /// (`zoommtg://`, `ftp://`, `tel:`) and text without one stay plain.
    static func attributed(_ notes: String) -> AttributedString {
        var attributed = AttributedString(notes)
        guard let detector else { return attributed }
        let matches = detector.matches(in: notes, range: NSRange(notes.startIndex..., in: notes))
        for match in matches {
            guard let url = match.url, isOpenable(url),
                  let range = Range(match.range, in: attributed) else { continue }
            attributed[range].link = url
        }
        return attributed
    }
}
