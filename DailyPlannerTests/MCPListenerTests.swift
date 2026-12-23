#if os(macOS)
import Foundation
import Testing

/// The MCP server's socket (`MCPListener`): one request a connection, on
/// 127.0.0.1, and a port that frees up at once.
@Suite("MCP listener", .timeLimit(.minutes(1)))
struct MCPListenerTests {
    let port: UInt16
    let token = MCPToken.random()

    init() throws {
        port = try MCPTestSupport.freePort()
    }

    var gate: MCPRequestGate { MCPRequestGate(port: port, token: token) }

    func listener(
        limits: MCPListener.Limits = .init(),
        handler: @escaping MCPListener.Handler = { head, body in
            MCPHTTPResponse(status: 200, headers: ["Content-Type": "text/plain"], body: Data("\(head.method) ".utf8) + body)
        }
    ) -> MCPListener {
        MCPListener(gate: gate, limits: limits, handler: handler)
    }

    func request(_ body: String = "hello", token: MCPToken? = nil, extra: String = "") -> String {
        """
        POST /mcp HTTP/1.1\r
        Host: 127.0.0.1:\(port)\r
        Authorization: Bearer \((token ?? self.token).value)\r
        \(extra)Content-Length: \(body.utf8.count)\r
        \r
        \(body)
        """
    }

    func stop(_ listener: MCPListener) async {
        await listener.close()
        await listener.waitUntilClosed()
    }

    @Test func answersARequest() async throws {
        let listener = listener()
        try await listener.start()
        let answer = await MCPTestClient.answer(to: request(), port: port)
        #expect(answer?.status == 200)
        #expect(answer?.body == "POST hello")
        #expect(answer?.headers["content-type"] == "text/plain")
        #expect(answer?.headers["connection"] == "close")
        #expect(answer?.headers["access-control-allow-origin"] == nil)
        await stop(listener)
    }

    @Test func refusesWithoutReadingTheBodyOrCallingTheHandler() async throws {
        let listener = listener { _, _ in
            Issue.record("A refused request reached the handler")
            return MCPHTTPResponse(status: 200)
        }
        try await listener.start()
        // The body never comes.
        let head = "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nOrigin: https://evil.example\r\nContent-Length: 500\r\n\r\n"
        #expect(await MCPTestClient.answer(to: head, port: port)?.status == 403)
        let unauthorized = await MCPTestClient.answer(to: request(token: MCPToken(value: "wrong")), port: port)
        #expect(unauthorized?.status == 401)
        #expect(unauthorized?.headers["www-authenticate"] == "Bearer")
        #expect(await MCPTestClient.answer(to: "nonsense\r\n\r\n", port: port)?.status == 400)
        await stop(listener)
    }

    @Test func tellsAWaitingClientToContinue() async throws {
        let listener = listener()
        try await listener.start()
        let client = MCPTestClient(port: port)
        let whole = request(extra: "Expect: 100-continue\r\n")
        await client.send(String(whole.dropLast(5)))
        #expect(await client.answer()?.status == 100)
        await client.send("hello")
        #expect(await client.answer()?.body == "POST hello")
        client.close()
        await stop(listener)
    }

    @Test func startsAgainAtOnceAfterItServedRequests() async throws {
        for _ in 0..<5 {
            let listener = listener()
            try await listener.start()
            #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 200)
            await stop(listener)
        }
    }

    @Test func startsAgainAtOnceAfterItCutARequestOff() async throws {
        let started = MCPSignal()
        let first = listener { _, _ in
            await started.set()
            try? await Task.sleep(for: .seconds(30))
            return MCPHTTPResponse(status: 200)
        }
        try await first.start()
        let client = MCPTestClient(port: port)
        await client.send(request())
        await started.wait()
        await stop(first)
        #expect(await client.receive() == nil)

        let second = listener()
        try await second.start()
        #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 200)
        await stop(second)
        client.close()
    }

    @Test func aSecondOneFindsThePortTaken() async throws {
        let first = listener()
        try await first.start()
        let second = listener()
        await #expect(throws: MCPListener.Failure.portTaken) { try await second.start() }
        await stop(second)
        // The first goes on.
        #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 200)
        await stop(first)
    }

    @Test func aClientThatLeavesCancelsItsRequest() async throws {
        let started = MCPSignal(), cancelled = MCPSignal()
        let listener = listener { _, _ in
            await started.set()
            do {
                try await Task.sleep(for: .seconds(30))
                Issue.record("The request ran on")
            } catch {
                await cancelled.set()
            }
            return MCPHTTPResponse(status: 200)
        }
        try await listener.start()
        let client = MCPTestClient(port: port)
        await client.send(request())
        await started.wait()
        client.close()
        await cancelled.wait()
        await stop(listener)
    }

    @Test func aNewTokenCutsOpenConnectionsOffAndRefusesTheOldOne() async throws {
        let started = MCPSignal(), cancelled = MCPSignal()
        let listener = listener { _, body in
            guard body == Data("wait".utf8) else { return MCPHTTPResponse(status: 200) }
            await started.set()
            do { try await Task.sleep(for: .seconds(30)) } catch { await cancelled.set() }
            return MCPHTTPResponse(status: 200)
        }
        try await listener.start()
        let client = MCPTestClient(port: port)
        await client.send(request("wait"))
        await started.wait()

        let new = MCPToken.random()
        await listener.replaceGate(MCPRequestGate(port: port, token: new))
        await cancelled.wait()
        #expect(await client.receive() == nil)
        #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 401)
        #expect(await MCPTestClient.answer(to: request(token: new), port: port)?.status == 200)
        client.close()
        await stop(listener)
    }

    @Test func dropsAClientThatTakesTooLongToSend() async throws {
        let listener = listener(limits: .init(requestTime: .milliseconds(200)))
        try await listener.start()
        let client = MCPTestClient(port: port)
        await client.send(String(request().dropLast(2)))
        #expect(await client.receive() == nil)
        client.close()
        await stop(listener)
    }

    /// Its slot would be gone for good.
    @Test func dropsAClientThatStaysAfterItsAnswer() async throws {
        let listener = listener(limits: .init(connections: 1, closeTime: .milliseconds(100)))
        try await listener.start()
        let first = MCPTestClient(port: port)
        await first.send(request())
        #expect(await first.answer()?.status == 200)
        // The end of input: the server hung up.
        #expect(await first.receive() == nil)
        #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 200)
        first.close()
        await stop(listener)
    }

    /// Nobody else on the network gets as far as the token check.
    @Test(.enabled(if: MCPTestSupport.networkAddress != nil, "This Mac has no network address"))
    func answersOnlyOnThisMac() async throws {
        let address = try #require(MCPTestSupport.networkAddress)
        let listener = listener()
        try await listener.start()
        #expect(await MCPTestClient.answer(to: request(), port: port, host: address) == nil)
        #expect(await MCPTestClient.answer(to: request(), port: port)?.status == 200)
        await stop(listener)
    }

    @Test func dropsConnectionsOverItsLimit() async throws {
        let started = MCPSignal()
        let listener = listener(limits: .init(connections: 1)) { _, _ in
            await started.set()
            try? await Task.sleep(for: .seconds(30))
            return MCPHTTPResponse(status: 200)
        }
        try await listener.start()
        let first = MCPTestClient(port: port)
        await first.send(request())
        await started.wait()
        #expect(await MCPTestClient.answer(to: request(), port: port) == nil)
        first.close()
        await stop(listener)
    }
}
#endif
