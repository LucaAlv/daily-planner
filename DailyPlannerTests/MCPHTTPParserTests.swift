#if os(macOS)
import Foundation
import Testing

/// How the MCP server reads HTTP/1.1 (`MCPHTTPParser`): strictly, since
/// anything two readers could read differently is refused.
@Suite("MCP HTTP parser")
struct MCPHTTPParserTests {
    static let request = """
        POST /mcp?x=1 HTTP/1.1\r
        Host: 127.0.0.1:27461\r
        Content-Type:application/json\r
        X-Padded: \t two words \t\r
        Content-Length: 5\r
        \r
        hello
        """

    func parser(_ text: String) -> MCPHTTPParser {
        var parser = MCPHTTPParser()
        parser.append(Data(text.utf8))
        return parser
    }

    /// The status a request is refused with, or nil if it reads as complete.
    func refusal(_ text: String) -> Int? {
        var parser = parser(text)
        do {
            let head = try parser.head()
            #expect(head != nil, "Incomplete head")
            let body = try parser.body()
            #expect(body != nil, "Incomplete body")
            return nil
        } catch {
            return error.status
        }
    }

    @Test func readsAHeadAndItsBody() throws {
        var parser = parser(Self.request)
        let head = try #require(try parser.head())
        #expect(head.method == "POST")
        #expect(head.path == "/mcp")
        #expect(head.values("HOST") == ["127.0.0.1:27461"])
        #expect(head.values("content-type") == ["application/json"])
        #expect(head.values("x-padded") == ["two words"])
        #expect(head.values("Origin") == [])
        #expect(try parser.body() == Data("hello".utf8))
    }

    @Test func readsARequestThatComesByteByByte() throws {
        var parser = MCPHTTPParser()
        let bytes = Array(Self.request.utf8)
        let headEnd = bytes.count - 5
        for (index, byte) in bytes.enumerated() {
            #expect(try (parser.head() != nil) == (index >= headEnd))
            if index >= headEnd { #expect(try parser.body() == nil) }
            parser.append(Data([byte]))
        }
        #expect(try parser.body() == Data("hello".utf8))
    }

    @Test func aRequestWithoutALengthHasNoBody() throws {
        var parser = parser("GET /mcp HTTP/1.1\r\nHost: localhost:27461\r\n\r\n")
        #expect(try parser.head()?.method == "GET")
        #expect(try parser.body() == Data())
    }

    @Test func ignoresWhatFollowsTheBody() throws {
        var parser = parser(Self.request + "GET / HTTP/1.1\r\n\r\n")
        _ = try parser.head()
        #expect(try parser.body() == Data("hello".utf8))
    }

    @Test func keepsRepeatedFieldsApart() throws {
        var parser = parser("GET /mcp HTTP/1.1\r\nHost: a\r\nhost: b\r\n\r\n")
        #expect(try parser.head()?.values("Host") == ["a", "b"])
    }

    @Test(arguments: [("100-continue", true), ("100-Continue", true), ("other", false)])
    func saysWhenTheClientWaitsForAContinue(value: String, waits: Bool) throws {
        var parser = parser("POST /mcp HTTP/1.1\r\nExpect: \(value)\r\nContent-Length: 1\r\n\r\n")
        #expect(try parser.head()?.expectsContinue == waits)
    }

    @Test(arguments: [
        // Lengths.
        "POST /mcp HTTP/1.1\r\nContent-Length: 5\r\nContent-Length: 5\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length: 5, 5\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length: +5\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length: -5\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length: 0x5\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length: ٥\r\n\r\nhello",
        "POST /mcp HTTP/1.1\r\nContent-Length:\r\n\r\nhello",
        // Fields.
        "GET /mcp HTTP/1.1\r\nHost: a\r\n folded\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHost: a\r\n\tfolded\r\n\r\n",
        "GET /mcp HTTP/1.1\r\n Host: a\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHost : a\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHost\r\n\r\n",
        "GET /mcp HTTP/1.1\r\n: a\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHo\u{e9}st: a\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHost: a\u{0}b\r\n\r\n",
        "GET /mcp HTTP/1.1\r\nHost: a\rb\r\n\r\n",
        // Line ends: refused at once, though no blank line ever comes.
        "GET /mcp HTTP/1.1\nHost: a\n\n",
        "GET /mcp HTTP/1.1\r\nHost: a\n\r\n",
        // Request lines.
        "GET http://127.0.0.1:27461/mcp HTTP/1.1\r\n\r\n",
        "OPTIONS * HTTP/1.1\r\n\r\n",
        "GET /mcp HTTP/1.0\r\n\r\n",
        "GET /mcp HTTP/2\r\n\r\n",
        "GET /mcp\r\n\r\n",
        "GET  /mcp HTTP/1.1\r\n\r\n",
        "GET /mcp HTTP/1.1 \r\n\r\n",
        " GET /mcp HTTP/1.1\r\n\r\n",
        "G(T /mcp HTTP/1.1\r\n\r\n",
        "\r\nGET /mcp HTTP/1.1\r\n\r\n",
    ])
    func refusesWhatTwoReadersCouldReadDifferently(text: String) {
        #expect(refusal(text) == 400)
    }

    @Test(arguments: ["chunked", "identity", "gzip, chunked"])
    func refusesAnyTransferEncoding(encoding: String) {
        #expect(refusal("POST /mcp HTTP/1.1\r\nTransfer-Encoding: \(encoding)\r\n\r\n0\r\n\r\n") == 411)
        #expect(refusal("POST /mcp HTTP/1.1\r\nTransfer-Encoding: \(encoding)\r\nContent-Length: 5\r\n\r\nhello") == 411)
    }

    @Test func refusesAHeadOverSixteenKilobytes() throws {
        let start = "GET /mcp HTTP/1.1\r\nX: ", end = "\r\n\r\n"
        let room = 16 * 1024 - start.utf8.count - end.utf8.count
        #expect(refusal(start + String(repeating: "a", count: room) + end) == nil)
        #expect(refusal(start + String(repeating: "a", count: room + 1) + end) == 431)
        // Before its end comes, too.
        var unfinished = parser(start + String(repeating: "a", count: 16 * 1024))
        #expect(throws: MCPHTTPParser.Failure.headTooLarge) { try unfinished.head() }
    }

    @Test(arguments: ["1048577", "99999999999999999999999999"])
    func refusesABodyOverAMegabyteBeforeItComes(length: String) throws {
        var parser = parser("POST /mcp HTTP/1.1\r\nContent-Length: \(length)\r\n\r\n")
        #expect(try parser.head() != nil)
        #expect(throws: MCPHTTPParser.Failure.bodyTooLarge) { try parser.body() }
    }

    @Test func takesABodyOfAMegabyte() throws {
        var parser = parser("POST /mcp HTTP/1.1\r\nContent-Length: 1048576\r\n\r\n")
        _ = try parser.head()
        parser.append(Data(repeating: 0x20, count: 1_048_576))
        #expect(try parser.body()?.count == 1_048_576)
    }
}
#endif
