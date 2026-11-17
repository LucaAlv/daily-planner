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
}
