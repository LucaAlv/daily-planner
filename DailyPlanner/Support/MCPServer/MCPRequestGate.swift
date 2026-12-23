#if os(macOS)
import Foundation

/// Why a request is turned away, as the HTTP status and a line for whoever
/// is setting a client up.
nonisolated struct MCPRefusal: Sendable, Equatable {
    var status: Int
    var message: String
}

/// Checks a request's head before its body is read. The Mac app isn't
/// sandboxed, so this doesn't stand against the user's own programs, which
/// can read the store anyway; it stops web pages and other user accounts.
///
/// - A page can point its own domain at 127.0.0.1 (DNS rebinding), and its
///   requests then carry that domain as the `Host`.
/// - A browser sends `Origin` with every POST a page makes, and with the
///   preflight before it. No agent sends one, so any value is refused, this
///   Mac's own pages included.
nonisolated struct MCPRequestGate: Sendable {
    static let path = "/mcp"

    let port: UInt16
    let token: MCPToken

    /// Nil when the request may go on.
    func refusal(of head: MCPRequestHead) -> MCPRefusal? {
        let hosts = head.values("Host")
        guard hosts.count == 1, let host = hosts.first?.lowercased() else {
            return MCPRefusal(status: 400, message: "Send one Host header.")
        }
        guard host == "127.0.0.1:\(port)" || host == "localhost:\(port)" else {
            return MCPRefusal(status: 421, message: "This server answers only at 127.0.0.1:\(port).")
        }
        guard head.values("Origin").isEmpty else {
            return MCPRefusal(status: 403, message: "Requests from web pages are refused.")
        }
        guard head.path == Self.path else {
            return MCPRefusal(status: 404, message: "The only path is \(Self.path).")
        }
        let authorizations = head.values("Authorization")
        guard authorizations.count <= 1 else {
            return MCPRefusal(status: 400, message: "Send one Authorization header.")
        }
        guard let candidate = authorizations.first.flatMap(Self.bearerToken), token.matches(candidate) else {
            return MCPRefusal(status: 401, message: "Send the token from Daily Planner's Settings: Authorization: Bearer <token>.")
        }
        return nil
    }

    private static func bearerToken(_ authorization: String) -> String? {
        let parts = authorization.split(separator: " ", maxSplits: 1)
        guard parts.count == 2, parts[0].lowercased() == "bearer" else { return nil }
        return String(parts[1])
    }
}
#endif
