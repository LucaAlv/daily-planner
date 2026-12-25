#if os(macOS)
import Foundation
import Network

/// An answer to one HTTP request, whole: the server streams nothing.
nonisolated struct MCPHTTPResponse: Sendable, Equatable {
    var status: Int
    var headers: [String: String] = [:]
    var body = Data()

    init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    init(_ refusal: MCPRefusal) {
        self.init(status: refusal.status, message: refusal.message)
        // RFC 9110 asks for it with every 401.
        if refusal.status == 401 { headers["WWW-Authenticate"] = "Bearer" }
    }

    init(status: Int, message: String) {
        self.init(status: status, headers: ["Content-Type": "text/plain; charset=utf-8"], body: Data((message + "\n").utf8))
    }

    /// The bytes to send. The connection's own fields win over `headers`.
    var serialized: Data {
        var fields = headers.filter { !["connection", "content-length"].contains($0.key.lowercased()) }
        fields["Connection"] = "close"
        fields["Content-Length"] = String(body.count)
        let lines = fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)\r\n" }.joined()
        return Data("HTTP/1.1 \(status) \(Self.reason(status))\r\n\(lines)\r\n".utf8) + body
    }

    private static func reason(_ status: Int) -> String {
        switch status {
        case 200: "OK"
        case 202: "Accepted"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 403: "Forbidden"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 411: "Length Required"
        case 413: "Content Too Large"
        case 421: "Misdirected Request"
        case 431: "Request Header Fields Too Large"
        case 500: "Internal Server Error"
        default: "Status \(status)"
        }
    }
}

/// The MCP server's socket: HTTP/1.1 on 127.0.0.1, one request a connection.
///
/// Each request is read by `MCPHTTPParser` and checked by the gate before its
/// body is. While the handler runs, the connection keeps reading: a client
/// that leaves cancels its request, or its retry would do a write twice.
///
/// Used once: `start`, then `close` and `waitUntilClosed`. The port is free
/// for the next listener after that, because the client closes an answered
/// connection first and the server resets the others: neither leaves the port
/// waiting. So address reuse stays off, and a second copy of the app finds
/// the port taken.
///
/// Runs on the queue Network calls back on.
actor MCPListener {
    typealias Handler = @Sendable (MCPRequestHead, Data) async -> MCPHTTPResponse

    enum Failure: Error, Equatable {
        case portTaken
        /// The error's domain and code.
        case failed(String)

        init(_ error: any Error) {
            if case .posix(.EADDRINUSE) = error as? NWError {
                self = .portTaken
            } else {
                let error = error as NSError
                self = .failed("\(error.domain) \(error.code)")
            }
        }
    }

    struct Limits: Sendable {
        var connections = 32
        /// How long a client has to send its request, or to take its answer.
        var requestTime: Duration = .seconds(10)
        /// How long a client has to close once it has its answer.
        var closeTime: Duration = .seconds(1)
    }

    private struct Connection {
        let socket: NWConnection
        var task: Task<Void, Never>?
    }

    private let queue = DispatchSerialQueue(label: "de.lucaveh.DailyPlanner.MCPListener")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Nil once closed.
    private var gate: MCPRequestGate?
    private let port: UInt16
    private let limits: Limits
    private let handler: Handler
    /// Called if it stops listening by itself after it started.
    private let onFailure: @Sendable (Failure) -> Void

    private var listener: NWListener?
    private var starting: CheckedContinuation<Failure?, Never>?
    private var connections: [ObjectIdentifier: Connection] = [:]
    private var closing: [CheckedContinuation<Void, Never>] = []

    init(
        gate: MCPRequestGate, limits: Limits = Limits(), onFailure: @escaping @Sendable (Failure) -> Void = { _ in },
        handler: @escaping Handler
    ) {
        self.gate = gate
        port = gate.port
        self.limits = limits
        self.onFailure = onFailure
        self.handler = handler
    }

    /// Returns once it's listening.
    func start() async throws(Failure) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .init(integerLiteral: port))
        let listener: NWListener
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw Failure(error)
        }
        listener.stateUpdateHandler = { [weak self] state in self?.assumeIsolated { $0.listenerChanged(to: state) } }
        listener.newConnectionHandler = { [weak self] socket in
            guard let self else { return socket.forceCancel() }
            self.assumeIsolated { $0.accept(socket) }
        }
        self.listener = listener
        let failure = await withCheckedContinuation { continuation in
            starting = continuation
            listener.start(queue: queue)
        }
        if let failure { throw failure }
    }

    /// Lets nothing more in, and cancels what runs.
    func close() {
        gate = nil
        cancelConnections()
        listener?.cancel()
    }

    /// Waits after `close` until every socket is gone.
    func waitUntilClosed() async {
        guard !isClosed else { return }
        await withCheckedContinuation { closing.append($0) }
    }

    /// Fails as Network reports it when a running listener stops by itself,
    /// which nothing outside can bring about. For tests.
    func failForTests(_ code: POSIXErrorCode) {
        listenerChanged(to: .failed(.posix(code)))
    }

    /// Checks requests with another gate from now on, and cancels those the
    /// old one let in.
    func replaceGate(_ gate: MCPRequestGate) {
        guard self.gate != nil else { return }
        self.gate = gate
        cancelConnections()
    }

    private func cancelConnections() {
        for connection in connections.values {
            connection.task?.cancel()
            connection.socket.forceCancel()
        }
    }

    private var isClosed: Bool { listener == nil && connections.isEmpty }

    private func resumeIfClosed() {
        guard isClosed else { return }
        closing.forEach { $0.resume() }
        closing = []
    }

    // MARK: Listener

    private func listenerChanged(to state: NWListener.State) {
        switch state {
        case .ready: started(nil)
        // Waiting would let it start later, unseen, once the port is free.
        case .waiting(let error), .failed(let error):
            let failure = Failure(error)
            if starting != nil { started(failure) } else if gate != nil { onFailure(failure) }
            close()
        case .cancelled:
            listener = nil
            started(.failed("cancelled"))
            resumeIfClosed()
        case .setup: break
        @unknown default: break
        }
    }

    private func started(_ failure: Failure?) {
        starting?.resume(returning: failure)
        starting = nil
    }

    // MARK: Connections

    private func accept(_ socket: NWConnection) {
        guard gate != nil, connections.count < limits.connections else { return socket.forceCancel() }
        let id = ObjectIdentifier(socket)
        connections[id] = Connection(socket: socket)
        socket.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed: socket.forceCancel()
            case .cancelled:
                socket.stateUpdateHandler = nil
                self?.assumeIsolated {
                    $0.connections[id] = nil
                    $0.resumeIfClosed()
                }
            default: break
            }
        }
        socket.start(queue: queue)
        connections[id]?.task = Task { await serve(socket) }
    }

    private func serve(_ socket: NWConnection) async {
        defer { socket.forceCancel() }
        var parser = MCPHTTPParser()
        let refusal: MCPHTTPResponse?
        do {
            refusal = try await within(limits.requestTime, socket) { () async throws(Unread) in
                try await read(socket, into: &parser)
            }
        } catch {
            return
        }
        // From here on, reading only tells when the client has left.
        let left = Task { while await receive(socket) != nil {} }
        let response: MCPHTTPResponse
        if let refusal {
            response = refusal
        } else {
            guard let head = try? parser.head(), let body = try? parser.body() else { return }
            let request = Task { await handler(head, body) }
            let watch = Task {
                await left.value
                request.cancel()
            }
            response = await withTaskCancellationHandler { await request.value } onCancel: { request.cancel() }
            watch.cancel()
        }
        guard !Task.isCancelled else { return }
        await within(limits.requestTime, socket) { await send(response.serialized, on: socket) }
        await within(limits.closeTime, socket) { await left.value }
    }

    /// The client left before its request was whole.
    private struct Unread: Error {}

    /// Reads until `parser` holds a whole request the gate lets in (nil), or
    /// one to refuse with the answer returned.
    private func read(_ socket: NWConnection, into parser: inout MCPHTTPParser) async throws(Unread) -> MCPHTTPResponse? {
        do {
            while try parser.head() == nil { parser.append(try await next(socket)) }
            guard let gate, let head = try parser.head() else { throw Unread() }
            if let refusal = gate.refusal(of: head) { return MCPHTTPResponse(refusal) }
            if head.expectsContinue, try parser.body() == nil {
                await send(Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), on: socket)
            }
            while try parser.body() == nil { parser.append(try await next(socket)) }
            return nil
        } catch let failure as MCPHTTPParser.Failure {
            return MCPHTTPResponse(status: failure.status, message: "The request couldn't be read.")
        } catch {
            throw Unread()
        }
    }

    private func next(_ socket: NWConnection) async throws(Unread) -> Data {
        guard let data = await receive(socket) else { throw Unread() }
        return data
    }

    /// Runs `body`, cutting the connection off if it takes longer.
    private func within<T, E>(_ time: Duration, _ socket: NWConnection, _ body: () async throws(E) -> T) async throws(E) -> T {
        let limit = Task {
            try await Task.sleep(for: time)
            socket.forceCancel()
        }
        defer { limit.cancel() }
        return try await body()
    }

    /// The next bytes; nil at the end of input or after an error, which a
    /// cancelled connection is too.
    private func receive(_ socket: NWConnection) async -> Data? {
        await withCheckedContinuation { continuation in
            socket.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, _, _ in
                continuation.resume(returning: data?.isEmpty == false ? data : nil)
            }
        }
    }

    private func send(_ data: Data, on socket: NWConnection) async {
        await withCheckedContinuation { continuation in
            socket.send(content: data, completion: .contentProcessed { _ in continuation.resume() })
        }
    }
}
#endif
