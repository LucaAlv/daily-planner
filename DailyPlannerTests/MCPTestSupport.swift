#if os(macOS)
import Darwin
import Foundation
import Network
import Testing

/// What the MCP tests share: a free port, a client that sends bytes as given,
/// and a flag to wait for.
nonisolated enum MCPTestSupport {
    /// A port nothing listens on now.
    static func freePort() throws -> UInt16 {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let status = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 ? getsockname(descriptor, $0, &length) : -1
            }
        }
        try #require(status == 0)
        return UInt16(bigEndian: address.sin_port)
    }
}

/// Set once, waited for by the tests rather than slept for.
actor MCPSignal {
    private var isSet = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func set() {
        isSet = true
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func wait() async {
        if !isSet { await withCheckedContinuation { waiting.append($0) } }
    }
}

/// One TCP connection to 127.0.0.1 that sends exactly what it's given:
/// `URLSession` would write its own `Host`.
nonisolated struct MCPTestClient: Sendable {
    struct Answer: Equatable {
        var status: Int
        var headers: [String: String]
        var body: String

        var json: Any? { try? JSONSerialization.jsonObject(with: Data(body.utf8)) }
    }

    private let connection: NWConnection

    init(port: UInt16) {
        connection = NWConnection(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        // Waiting is a refused connection: nothing listens, so give up.
        connection.stateUpdateHandler = { [connection] state in
            if case .waiting = state { connection.cancel() }
        }
        connection.start(queue: DispatchQueue(label: "MCPTestClient"))
    }

    /// Sends one request and closes once it's answered. Nil if the server
    /// closed without an answer.
    static func answer(to request: String, port: UInt16) async -> Answer? {
        let client = MCPTestClient(port: port)
        defer { client.close() }
        await client.send(request)
        return await client.answer()
    }

    func send(_ text: String) async {
        await withCheckedContinuation { continuation in
            connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in continuation.resume() })
        }
    }

    func close() {
        connection.cancel()
    }

    /// The next answer, read to its `Content-Length`; nil at the end of input.
    func answer() async -> Answer? {
        var received = Data()
        while true {
            if let answer = Self.parse(received) { return answer }
            guard let next = await receive() else { return nil }
            received.append(next)
        }
    }

    func receive() async -> Data? {
        await withCheckedContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, _, _ in
                continuation.resume(returning: data?.isEmpty == false ? data : nil)
            }
        }
    }

    private static func parse(_ data: Data) -> Answer? {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let lines = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            headers[parts[0].lowercased()] = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        }
        let status = Int(lines[0].split(separator: " ")[1]) ?? 0
        let body = data[end.upperBound...]
        let length = status == 100 ? 0 : Int(headers["content-length"] ?? "0") ?? 0
        guard body.count >= length else { return nil }
        return Answer(status: status, headers: headers, body: String(decoding: body.prefix(length), as: UTF8.self))
    }
}
#endif
