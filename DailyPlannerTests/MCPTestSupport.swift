#if os(macOS)
import Darwin
import Foundation
import Network
import Synchronization
import Testing

/// What the MCP tests share: a free port, a client that sends bytes as given,
/// and a flag to wait for.
nonisolated enum MCPTestSupport {
    /// The next port to try. Each test gets another, below those the system
    /// gives to clients (49152 up): one of those could be taken by a parallel
    /// test's client before the listener has it. Starts anywhere, so two runs
    /// side by side seldom meet.
    private static let nextPort = Mutex(UInt16.random(in: 30_000..<45_000))

    /// A port nothing listens on now.
    static func freePort() throws -> UInt16 {
        for _ in 0..<100 {
            let port = nextPort.withLock { next in
                defer { next += 1 }
                return next
            }
            if isFree(port) { return port }
        }
        throw POSIXError(.EADDRINUSE)
    }

    private static func isFree(_ port: UInt16) -> Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    /// This Mac's IPv4 address on a network, not the loopback one; nil when
    /// it's on none.
    static var networkAddress: IPv4Address? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        for interface in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let interface = interface?.pointee, let address = interface.ifa_addr,
                  address.pointee.sa_family == sa_family_t(AF_INET),
                  interface.ifa_flags & UInt32(IFF_UP) != 0, interface.ifa_flags & UInt32(IFF_LOOPBACK | IFF_POINTOPOINT) == 0
            else { continue }
            let bytes = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            return withUnsafeBytes(of: bytes) { IPv4Address(Data($0)) }
        }
        return nil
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

/// One TCP connection, to 127.0.0.1 unless told, that sends exactly what it's given:
/// `URLSession` would write its own `Host`.
nonisolated struct MCPTestClient: Sendable {
    struct Answer: Equatable {
        var status: Int
        var headers: [String: String]
        var body: String

        var json: Any? { try? JSONSerialization.jsonObject(with: Data(body.utf8)) }
    }

    private let connection: NWConnection

    init(port: UInt16, host: IPv4Address = .loopback) {
        connection = NWConnection(host: .ipv4(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        // Waiting is a refused connection: nothing listens, so give up.
        connection.stateUpdateHandler = { [connection] state in
            if case .waiting = state { connection.cancel() }
        }
        connection.start(queue: DispatchQueue(label: "MCPTestClient"))
    }

    /// Sends one request and closes once it's answered. Nil if the server
    /// closed without an answer.
    static func answer(to request: String, port: UInt16, host: IPv4Address = .loopback) async -> Answer? {
        let client = MCPTestClient(port: port, host: host)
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
