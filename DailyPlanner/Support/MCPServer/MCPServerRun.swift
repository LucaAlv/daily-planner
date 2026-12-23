#if os(macOS)
import Foundation
import MCP

/// The server from one start to its stop: the socket, the SDK's transport and
/// its server. The next start makes new ones.
nonisolated struct MCPServerRun: Sendable {
    private let listener: MCPListener
    private let transport: StatelessHTTPServerTransport
    private let server: Server

    /// `onFailure` is called if it stops listening by itself.
    init(
        build: MCPServerBuild, token: MCPToken, tools: MCPTools,
        onFailure: @escaping @Sendable (MCPListener.Failure) -> Void
    ) async {
        // The gate has checked `Host`, `Origin` and the token: the SDK's
        // `OriginValidator` lets a request without a `Host` and this Mac's
        // own pages through.
        let transport = StatelessHTTPServerTransport(validators: [
            AcceptHeaderValidator(mode: .requiresJSON), ContentTypeValidator(), ProtocolVersionValidator(),
        ])
        self.transport = transport
        server = Server(
            name: build.clientName,
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
            instructions: MCPTools.instructions,
            capabilities: .init(tools: .init(listChanged: false)),
            // The tools never change, so nothing needs a stream kept open.
            configuration: .init(maximumSubscriptionStreams: 0)
        )
        await tools.register(on: server)
        listener = MCPListener(gate: MCPRequestGate(port: build.port, token: token), onFailure: onFailure) { head, body in
            // Keeps App Nap from stretching the waits of a write.
            let activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Answering an agent"
            )
            defer { ProcessInfo.processInfo.endActivity(activity) }
            return MCPHTTPResponse(await transport.handleRequest(HTTPRequest(
                method: head.method, headerFields: head.fields.map { ($0.name, $0.value) }, body: body, path: head.path
            )))
        }
    }

    func start() async throws(MCPListener.Failure) {
        do {
            try await server.start(transport: transport)
        } catch {
            throw MCPListener.Failure(error)
        }
        do {
            try await listener.start()
        } catch {
            await stop()
            throw error
        }
    }

    /// Lets nothing more in, cancels the writes still waiting, and returns
    /// once the port is free.
    func stop() async {
        await listener.close()
        await server.stop()
        await listener.waitUntilClosed()
    }

    /// See `MCPListener.failForTests`.
    func failForTests(_ code: POSIXErrorCode) async {
        await listener.failForTests(code)
    }

    /// Requests need `gate`'s token from now on; those let in before are
    /// cancelled.
    func replaceGate(_ gate: MCPRequestGate) async {
        await listener.replaceGate(gate)
    }
}

nonisolated private extension MCPHTTPResponse {
    init(_ response: HTTPResponse) {
        switch response.body {
        case .empty: self.init(status: response.statusCode, headers: response.headers)
        case .data(let data): self.init(status: response.statusCode, headers: response.headers, body: data)
        // Only a tool that reports progress or an open subscription streams.
        case .stream: self.init(status: 500, message: "The server doesn't stream.")
        }
    }
}
#endif
