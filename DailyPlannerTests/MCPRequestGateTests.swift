#if os(macOS)
import Foundation
import Testing

/// What the MCP server refuses before it reads a request's body
/// (`MCPRequestGate`): foreign hosts, every web page, and wrong tokens.
@Suite("MCP request gate")
struct MCPRequestGateTests {
    static let port: UInt16 = 27461
    static let token = MCPToken(value: "correct-token")
    static let gate = MCPRequestGate(port: port, token: token)

    /// A request the gate lets through, unless `fields` replaces it.
    func head(
        method: String = "POST", path: String = "/mcp",
        _ fields: [(String, String)] = [("Host", "127.0.0.1:27461"), ("Authorization", "Bearer correct-token")]
    ) -> MCPRequestHead {
        MCPRequestHead(method: method, path: path, fields: fields.map { .init(name: $0.0, value: $0.1) })
    }

    @Test(arguments: ["127.0.0.1:27461", "localhost:27461", "LocalHost:27461"])
    func letsTheServersOwnHostsThrough(host: String) {
        #expect(Self.gate.refusal(of: head([("Host", host), ("Authorization", "Bearer correct-token")])) == nil)
    }

    @Test(arguments: [
        "evil.example", "evil.example:27461", "127.0.0.1", "localhost", "127.0.0.1:27462", "localhost:80",
        "127.0.0.1:27461.evil.example", "[::1]:27461", "0.0.0.0:27461", "127.0.0.1:027461", "",
    ])
    func refusesAnyOtherHost(host: String) {
        let refusal = Self.gate.refusal(of: head([("Host", host), ("Authorization", "Bearer correct-token")]))
        #expect(refusal?.status == 421)
    }

    @Test func refusesAMissingHost() {
        #expect(Self.gate.refusal(of: head([("Authorization", "Bearer correct-token")]))?.status == 400)
    }

    @Test func refusesARepeatedHost() {
        let refusal = Self.gate.refusal(of: head([
            ("Host", "127.0.0.1:27461"), ("host", "127.0.0.1:27461"), ("Authorization", "Bearer correct-token"),
        ]))
        #expect(refusal?.status == 400)
    }

    /// A browser sends `Origin` with every cross-site POST; no agent does. A
    /// page served from this Mac is refused as any other.
    @Test(arguments: [
        "https://evil.example", "null", "", "http://localhost:27461", "http://127.0.0.1:27461", "http://localhost:3000",
    ])
    func refusesEveryOrigin(origin: String) {
        let refusal = Self.gate.refusal(of: head([
            ("Host", "127.0.0.1:27461"), ("origin", origin), ("Authorization", "Bearer correct-token"),
        ]))
        #expect(refusal?.status == 403)
    }

    @Test func refusesACorsPreflight() {
        let refusal = Self.gate.refusal(of: head(method: "OPTIONS", [
            ("Host", "127.0.0.1:27461"), ("Origin", "https://evil.example"),
            ("Access-Control-Request-Method", "POST"), ("Access-Control-Request-Headers", "authorization"),
        ]))
        #expect(refusal?.status == 403)
    }

    @Test(arguments: ["/", "/mcp/", "/MCP", "/%6dcp", "/.well-known/oauth-protected-resource", "/mcp2"])
    func knowsOnePathOnly(path: String) {
        #expect(Self.gate.refusal(of: head(path: path))?.status == 404)
    }

    @Test func refusesARequestWithoutAToken() {
        #expect(Self.gate.refusal(of: head([("Host", "127.0.0.1:27461")]))?.status == 401)
    }

    @Test(arguments: [
        "Bearer wrong-token", "Bearer correct-toke", "Bearer correct-tokens", "Bearer Correct-Token", "Bearer ",
        "Bearer", "correct-token", "Basic correct-token", "", "Bearer correct-token, Bearer correct-token",
    ])
    func refusesAWrongToken(authorization: String) {
        let refusal = Self.gate.refusal(of: head([("Host", "127.0.0.1:27461"), ("Authorization", authorization)]))
        #expect(refusal?.status == 401)
    }

    @Test func readsTheSchemeInAnyCase() {
        let refusal = Self.gate.refusal(of: head([("Host", "127.0.0.1:27461"), ("authorization", "bearer correct-token")]))
        #expect(refusal == nil)
    }

    @Test func refusesARepeatedAuthorization() {
        let refusal = Self.gate.refusal(of: head([
            ("Host", "127.0.0.1:27461"), ("Authorization", "Bearer correct-token"),
            ("Authorization", "Bearer correct-token"),
        ]))
        #expect(refusal?.status == 400)
    }

    @Test func checksInOrderHostThenOriginThenPathThenToken() {
        #expect(Self.gate.refusal(of: head(path: "/other", [("Host", "evil.example"), ("Origin", "null")]))?.status == 421)
        #expect(Self.gate.refusal(of: head(path: "/other", [("Host", "localhost:27461"), ("Origin", "null")]))?.status == 403)
        #expect(Self.gate.refusal(of: head(path: "/other", [("Host", "localhost:27461")]))?.status == 404)
    }

    @Test func aNewTokenReplacesTheOldOne() {
        let old = MCPToken.random(), new = MCPToken.random()
        let gate = MCPRequestGate(port: Self.port, token: new)
        #expect(gate.refusal(of: head([("Host", "127.0.0.1:27461"), ("Authorization", "Bearer \(old.value)")]))?.status == 401)
        #expect(gate.refusal(of: head([("Host", "127.0.0.1:27461"), ("Authorization", "Bearer \(new.value)")])) == nil)
    }
}

@Suite("MCP token")
struct MCPTokenTests {
    @Test func isThirtyTwoRandomBytesInBase64URL() throws {
        let token = MCPToken.random()
        // 32 bytes are 43 base64 characters without the padding.
        #expect(token.value.count == 43)
        #expect(token.value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        #expect(MCPToken.random().value != token.value)
    }

    @Test func neverPrintsItself() {
        let token = MCPToken(value: "very-secret")
        let gate = MCPRequestGate(port: 1, token: token)
        var dumped = ""
        dump(gate, to: &dumped)
        for text in ["\(token)", String(reflecting: token), String(describing: gate), dumped] {
            #expect(!text.contains("very-secret"))
        }
    }
}
#endif
