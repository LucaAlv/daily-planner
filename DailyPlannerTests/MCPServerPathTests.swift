#if os(macOS)
import Foundation
import SwiftData
import Testing

/// The whole way an agent's request goes, over a real socket: the listener,
/// its checks, the SDK, a tool and the store.
@Suite("MCP over a socket", .timeLimit(.minutes(1)))
struct MCPServerPathTests {
    let controllers: MCPServerControllerTests
    var planner: PlannerActionsTests { controllers.planner }
    var port: UInt16 { controllers.build.port }

    init() throws {
        controllers = try MCPServerControllerTests()
    }

    func running(_ actions: PlannerActions? = nil) async throws -> MCPServerController {
        let tools = MCPTools(
            actions: actions ?? planner.actions(), clock: planner.clock, settings: { PlannerActionsTests.settings }
        )
        let controller = MCPServerController(
            build: controllers.build, tools: tools, tokens: controllers.tokens, defaults: controllers.defaults
        )
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        try #require(controller.state == .running)
        return controller
    }

    func stop(_ controller: MCPServerController) async {
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    /// A request as Claude Code sends it.
    func request(
        _ method: String, _ params: String = "{}", http: String = "POST", version: String? = "2025-11-25", extra: String = ""
    ) -> String {
        let body = http == "POST" ? #"{"jsonrpc":"2.0","id":7,"method":"\#(method)","params":\#(params)}"# : ""
        let versionField = version.map { "MCP-Protocol-Version: \($0)\r\n" } ?? ""
        return """
            \(http) /mcp HTTP/1.1\r
            Host: 127.0.0.1:\(port)\r
            Authorization: Bearer \(controllers.tokens.token?.value ?? "none")\r
            Content-Type: application/json\r
            Accept: application/json, text/event-stream\r
            \(versionField)\(extra)Content-Length: \(body.utf8.count)\r
            \r
            \(body)
            """
    }

    func result(_ method: String, _ params: String = "{}", version: String? = "2025-11-25") async throws -> [String: Any] {
        let answer = try #require(await MCPTestClient.answer(to: request(method, params, version: version), port: port))
        #expect(answer.status == 200, "\(answer.body)")
        let message = try #require(answer.json as? [String: Any])
        #expect(message["id"] as? Int == 7)
        return try #require(message["result"] as? [String: Any], "\(answer.body)")
    }

    @Test func anAgentConnectsListsTheToolsAndUsesThem() async throws {
        let controller = try await running()
        let client = #"{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"test","version":"1"}}"#
        let hello = try await result("initialize", client, version: nil)
        #expect((hello["serverInfo"] as? [String: Any])?["name"] as? String == "daily-planner-debug")
        #expect((hello["capabilities"] as? [String: Any])?.keys.sorted() == ["tools"])
        let initialized = request("notifications/initialized").replacing(#""id":7,"#, with: "")
        let length = initialized.components(separatedBy: "\r\n\r\n")[1].utf8.count
        let resized = initialized.replacing(/Content-Length: \d+/, with: "Content-Length: \(length)")
        #expect(await MCPTestClient.answer(to: resized, port: port)?.status == 202)

        let tools = try #require(try await result("tools/list")["tools"] as? [[String: Any]])
        #expect(tools.count == 9)
        #expect(!tools.contains { $0["name"] as? String == "close_goal" })

        let added = try await result("tools/call", #"{"name":"add_task","arguments":{"title":"Größe “messen”","estimate_minutes":20}}"#)
        let task = try #require((added["structuredContent"] as? [String: Any])?["task"] as? [String: Any])
        #expect(task["title"] as? String == "Größe “messen”")
        let id = try #require(task["id"] as? String)
        let backlog = try await result("tools/call", #"{"name":"get_backlog"}"#)
        #expect((backlog["structuredContent"] as? [String: Any])?["total"] as? Int == 1)
        _ = try await result("tools/call", #"{"name":"plan_task","arguments":{"task_id":"\#(id)","start":"2026-03-30T09:00"}}"#)
        #expect(try planner.store.fetch(FetchDescriptor<Block>()).map(\.startMinute) == [540])

        let refused = try await result("tools/call", #"{"name":"plan_task","arguments":{"task_id":"\#(id)"}}"#)
        #expect(refused["isError"] as? Bool == true)
        #expect((refused["structuredContent"] as? [String: Any])?["code"] as? String == "already_planned")
        await stop(controller)
    }

    @Test func aWebPageIsRefusedBeforeAnythingHappens() async throws {
        let controller = try await running()
        let add = #"{"name":"add_task","arguments":{"title":"From a page"}}"#
        for origin in ["https://evil.example", "http://localhost:\(port)", "null"] {
            let answer = await MCPTestClient.answer(to: request("tools/call", add, extra: "Origin: \(origin)\r\n"), port: port)
            #expect(answer?.status == 403)
            #expect(answer?.headers.keys.contains { $0.hasPrefix("access-control") } == false)
        }
        #expect(try planner.store.fetch(FetchDescriptor<Todo>()).isEmpty)
        await stop(controller)
    }

    @Test func onlyPostsAreServed() async throws {
        let controller = try await running()
        #expect(await MCPTestClient.answer(to: request("", http: "GET"), port: port)?.status == 405)
        #expect(await MCPTestClient.answer(to: request("", http: "DELETE"), port: port)?.status == 405)
        await stop(controller)
    }

    // MARK: Writes that wait for iCloud

    /// Actions whose writes wait at the import gate until `released`, or
    /// until they're cancelled, which `cancelled` then says.
    final class Gate {
        var isHolding = true
        let waiting = MCPSignal(), cancelled = MCPSignal()

        func sleep(_: Duration) async throws {
            await waiting.set()
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                await cancelled.set()
                throw error
            }
        }
    }

    /// Sends a write that waits at `gate`, then does `interruption`, and
    /// checks that the write never lands.
    func interrupt(_ interruption: (MCPServerController, MCPTestClient) async -> Void) async throws {
        let gate = Gate()
        let controller = try await running(planner.actions(isImportHolding: { gate.isHolding }, sleep: gate.sleep))
        let client = MCPTestClient(port: port)
        await client.send(request("tools/call", #"{"name":"add_task","arguments":{"title":"Late"}}"#))
        await gate.waiting.wait()
        await interruption(controller, client)
        await gate.cancelled.wait()
        gate.isHolding = false
        client.close()
        // A write after it goes through, so the first had its chance.
        if controller.isOn {
            _ = try await result("tools/call", #"{"name":"add_task","arguments":{"title":"Next"}}"#)
            #expect(try planner.store.fetch(FetchDescriptor<Todo>()).map(\.title) == ["Next"])
        } else {
            await controller.waitUntilSettled()
            #expect(try planner.store.fetch(FetchDescriptor<Todo>()).isEmpty)
        }
        await stop(controller)
    }

    /// Its retry would add the task a second time.
    @Test func aClientThatLeavesTakesItsWriteWithIt() async throws {
        try await interrupt { _, client in client.close() }
    }

    @Test func turningOffStopsAWaitingWrite() async throws {
        try await interrupt { controller, _ in controller.setOn(false) }
    }

    @Test func aNewTokenStopsAWaitingWrite() async throws {
        try await interrupt { controller, _ in controller.replaceToken() }
    }
}
#endif
