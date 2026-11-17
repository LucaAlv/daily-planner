import Foundation
import Testing

@Suite("Event links")
struct EventLinksTests {
    @Test(arguments: [
        "http://example.com",
        "https://meet.example.com/abc",
        "HTTPS://EXAMPLE.COM/Path",
        "Http://example.com",
        "mailto:someone@example.com",
        "MAILTO:someone@example.com",
    ])
    func webAndEmailOpen(_ string: String) throws {
        let url = try #require(URL(string: string))
        #expect(EventLinks.isOpenable(url))
    }

    @Test(arguments: [
        "tel:+491234567",
        "file:///etc/passwd",
        "javascript:alert(1)",
        "zoommtg://zoom.us/join?confno=123",
        "x-apple-reminderkit://REMCDReminder/1",
        "ftp://example.com/file",
        "sms:+491234567",
        "example.com/meeting",
        "//example.com/meeting",
    ])
    func otherSchemesDoNotOpen(_ string: String) throws {
        let url = try #require(URL(string: string))
        #expect(!EventLinks.isOpenable(url))
    }

    // MARK: Links in notes

    @Test(arguments: ["zoommtg://zoom.us/join?confno=123", "ftp://example.com/file"])
    func notesOnlyLinkOpenableSchemes(_ other: String) throws {
        let text = "Join at https://meet.example.com/abc or \(other) today"
        // The detector finds both, so the filter is what drops the second.
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let detected = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
        #expect(detected.map(\.absoluteString) == ["https://meet.example.com/abc", other])

        let notes = EventLinks.attributed(text)
        let links = notes.runs.compactMap { run in run.link.map { (String(notes[run.range].characters), $0) } }
        #expect(links.count == 1)
        #expect(links.first?.0 == "https://meet.example.com/abc")
        #expect(links.first?.1 == URL(string: "https://meet.example.com/abc"))
        #expect(String(notes.characters) == text)
    }
}
