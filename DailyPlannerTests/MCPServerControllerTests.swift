#if os(macOS)
import Foundation
import Testing

/// Turning the MCP server on and off (`MCPServerController`): what Settings
/// shows, and when anything listens.
@Suite("MCP server controller", .timeLimit(.minutes(1)))
struct MCPServerControllerTests {
    /// The Keychain's stand-in: tests are unsigned.
    final class MemoryTokenStore: MCPTokenStore {
        var token: MCPToken?
        var readError: MCPTokenStoreError?
        var saveError: MCPTokenStoreError?

        func read() throws(MCPTokenStoreError) -> MCPToken? {
            if let readError { throw readError }
            return token
        }

        func save(_ token: MCPToken) throws(MCPTokenStoreError) {
            if let saveError { throw saveError }
            self.token = token
        }
    }

    let build: MCPServerBuild
    let tokens = MemoryTokenStore()
    let defaults: UserDefaults
    let planner: PlannerActionsTests

    init() throws {
        var build = MCPServerBuild(isDebug: true)
        build.port = try MCPTestSupport.freePort()
        self.build = build
        let suite = "MCPServerControllerTests.\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        planner = try PlannerActionsTests()
    }

    func controller() -> MCPServerController {
        let tools = MCPTools(actions: planner.actions(), clock: planner.clock, settings: { PlannerActionsTests.settings })
        return MCPServerController(build: build, tools: tools, tokens: tokens, defaults: defaults)
    }

    /// The status of a `ping` with `token`; nil when nothing listens.
    func ping(token: MCPToken?) async -> Int? {
        let body = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#
        return await MCPTestClient.answer(to: """
            POST /mcp HTTP/1.1\r
            Host: 127.0.0.1:\(build.port)\r
            Authorization: Bearer \(token?.value ?? "none")\r
            Content-Type: application/json\r
            Accept: application/json, text/event-stream\r
            Content-Length: \(body.utf8.count)\r
            \r
            \(body)
            """, port: build.port)?.status
    }

    @Test func isOffUntilTurnedOn() async {
        let controller = controller()
        controller.storeOpened()
        await controller.waitUntilSettled()
        #expect(!controller.isOn)
        #expect(controller.state == .off)
        #expect(await ping(token: nil) == nil)
        #expect(tokens.token == nil)
    }

    @Test func listensOnceTurnedOnAndStopsOnceTurnedOff() async {
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        #expect(controller.state == .starting)
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(controller.token == tokens.token)
        #expect(await ping(token: tokens.token) == 200)

        controller.setOn(false)
        #expect(controller.state == .off)
        await controller.waitUntilSettled()
        #expect(await ping(token: tokens.token) == nil)
        #expect(controller.token == nil)
    }

    @Test func nothingListensBeforeTheStoreOpens() async {
        let controller = controller()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .storeUnavailable)
        #expect(await ping(token: nil) == nil)
        #expect(tokens.token == nil)

        controller.storeOpened()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(await ping(token: tokens.token) == 200)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    @Test func startsAgainAfterARelaunchWithTheSameToken() async {
        let first = controller()
        first.storeOpened()
        first.setOn(true)
        await first.waitUntilSettled()
        let token = tokens.token
        await first.stopForTests()

        let second = controller()
        #expect(second.isOn)
        second.storeOpened()
        await second.waitUntilSettled()
        #expect(second.state == .running)
        #expect(tokens.token == token)
        #expect(await ping(token: token) == 200)
        second.setOn(false)
        await second.waitUntilSettled()
    }

    @Test func theLastOfSeveralQuickChangesCounts() async {
        let controller = controller()
        controller.storeOpened()
        for isOn in [true, false, true, false, true] { controller.setOn(isOn) }
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(await ping(token: tokens.token) == 200)
        for isOn in [false, true, false] { controller.setOn(isOn) }
        await controller.waitUntilSettled()
        #expect(controller.state == .off)
        #expect(await ping(token: tokens.token) == nil)
    }

    // MARK: Token

    @Test func anUnsignedBuildCannotKeepAToken() async {
        tokens.saveError = .unsigned
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .unsigned)
        #expect(controller.isOn)
        #expect(!controller.canRetry)
        #expect(controller.line == "This copy isn't signed, so it can't keep a token.")
        #expect(await ping(token: nil) == nil)
    }

    /// A locked keychain is no reason to make a new token: every agent that
    /// has the old one would stop working.
    @Test func aTokenThatCannotBeReadIsNotReplaced() async {
        let old = MCPToken.random()
        tokens.token = old
        tokens.readError = .failed(-25308)
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .tokenUnreadable(-25308))
        #expect(controller.line == "Couldn't read the token (-25308).")
        #expect(controller.canRetry)
        #expect(tokens.token == old)

        tokens.readError = nil
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(await ping(token: old) == 200)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    @Test func aTokenThatCannotBeSavedIsSaid() async {
        tokens.saveError = .failed(-34)
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .tokenNotSaved(-34))
        #expect(controller.line == "Couldn't save the token (-34).")
        #expect(controller.canRetry)
    }

    @Test func aNewTokenReplacesTheOldOneAtOnce() async throws {
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        let old = try #require(tokens.token)
        #expect(controller.command == build.addCommand(token: old))

        controller.replaceToken()
        await controller.waitUntilSettled()
        let new = try #require(tokens.token)
        #expect(new != old)
        #expect(controller.token == new)
        #expect(controller.state == .running)
        #expect(await ping(token: old) == 401)
        #expect(await ping(token: new) == 200)
        // Claude Code refuses to add a name it has.
        let replacing = "claude mcp remove --scope user daily-planner-debug\n" + build.addCommand(token: new)
        #expect(controller.command == replacing)
        // Settings shows the same with the token hidden.
        #expect(controller.shownCommand == replacing.replacing(new.value, with: "••••••••"))
        controller.setOn(false)
        await controller.waitUntilSettled()

        // From then on, after a relaunch too.
        let next = self.controller()
        next.storeOpened()
        next.setOn(true)
        await next.waitUntilSettled()
        #expect(next.command == replacing)
        next.setOn(false)
        await next.waitUntilSettled()
    }

    @Test func aNewTokenThatCannotBeSavedLeavesTheOldOneWorking() async throws {
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        let old = try #require(tokens.token)
        tokens.saveError = .failed(-34)
        controller.replaceToken()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(controller.replaceFailure == "Couldn't save the token (-34).")
        #expect(controller.token == old)
        #expect(controller.command == build.addCommand(token: old))
        #expect(await ping(token: old) == 200)

        tokens.saveError = nil
        controller.replaceToken()
        await controller.waitUntilSettled()
        #expect(controller.replaceFailure == nil)
        #expect(await ping(token: old) == 401)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    // MARK: Port

    @Test func aTakenPortIsSaidAndTriedAgainOnlyWhenAsked() async throws {
        let other = MCPListener(gate: MCPRequestGate(port: build.port, token: .random())) { _, _ in MCPHTTPResponse(status: 200) }
        try await other.start()
        // An earlier run showed the token, so an agent may have it.
        defaults.set(true, forKey: build.tokenWasShownKey)
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .portTaken)
        #expect(controller.line == "Port \(build.port) is in use by another program, or another copy of Daily Planner.")
        #expect(controller.canRetry)
        #expect(controller.isOn)
        #expect(!controller.recommendsNewToken)

        await other.close()
        await other.waitUntilClosed()
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        // The program that had the port may have been sent the token.
        #expect(controller.recommendsNewToken)
        controller.replaceToken()
        await controller.waitUntilSettled()
        #expect(!controller.recommendsNewToken)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    /// A retry leaves the failure on show until it has an answer, so neither
    /// the line nor Try Again blinks, and says so when it fails as well.
    @Test func aRetryThatFailsAgainSaysSo() async throws {
        let other = MCPListener(gate: MCPRequestGate(port: build.port, token: .random())) { _, _ in MCPHTTPResponse(status: 200) }
        try await other.start()
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .portTaken)
        #expect(!controller.stillFailed)

        for _ in 0..<2 {
            controller.retry()
            #expect(controller.state == .portTaken)
            #expect(controller.isRetrying)
            // Gone first the second time, so its return reads as an answer.
            #expect(!controller.stillFailed)
            await controller.waitUntilSettled()
            #expect(controller.state == .portTaken)
            #expect(!controller.isRetrying)
            #expect(controller.stillFailed)
        }

        await other.close()
        await other.waitUntilClosed()
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(!controller.isRetrying)
        #expect(!controller.stillFailed)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    /// A listener that dies while it runs: Settings must not go on saying it's
    /// on, and the port must be free for Try Again.
    @Test func aListenerThatStopsByItselfIsSaidAndTriedAgain() async throws {
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .running)

        await controller.failForTests(.ENETDOWN)
        // It hears of it a moment later. Five seconds at most, or a controller
        // that never does would hang the run.
        for _ in 0..<500 where controller.state == .running { try await Task.sleep(for: .milliseconds(10)) }
        guard case .failed(let code) = controller.state else {
            Issue.record("\(controller.state)")
            return
        }
        #expect(code.hasSuffix(" \(POSIXErrorCode.ENETDOWN.rawValue)"))
        #expect(controller.lineIsError)
        #expect(controller.canRetry)
        #expect(controller.isOn)
        #expect(controller.token == nil)
        await controller.waitUntilSettled()
        #expect(await ping(token: tokens.token) == nil)

        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(await ping(token: tokens.token) == 200)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    /// Turning it off during a retry wins, and leaves nothing of the retry.
    @Test func turningOffDuringARetryEndsIt() async throws {
        tokens.readError = .failed(-25308)
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.stillFailed)

        tokens.readError = nil
        controller.retry()
        controller.setOn(false)
        #expect(controller.state == .off)
        #expect(!controller.isRetrying)
        #expect(!controller.stillFailed)
        await controller.waitUntilSettled()
        #expect(controller.state == .off)
        #expect(await ping(token: tokens.token) == nil)
    }

    /// A token made just now was never copied, so no agent can have sent it.
    @Test func aTakenPortSaysNothingAboutATokenNoAgentHas() async throws {
        let other = MCPListener(gate: MCPRequestGate(port: build.port, token: .random())) { _, _ in MCPHTTPResponse(status: 200) }
        try await other.start()
        let controller = controller()
        controller.storeOpened()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .portTaken)
        // By now there is a stored token, still one nobody has seen.
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .portTaken)

        await other.close()
        await other.waitUntilClosed()
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.state == .running)
        #expect(!controller.recommendsNewToken)
        controller.setOn(false)
        await controller.waitUntilSettled()

        // Once it ran, an agent may have it.
        let last = MCPListener(gate: MCPRequestGate(port: build.port, token: .random())) { _, _ in MCPHTTPResponse(status: 200) }
        try await last.start()
        controller.setOn(true)
        await controller.waitUntilSettled()
        #expect(controller.state == .portTaken)
        await last.close()
        await last.waitUntilClosed()
        controller.retry()
        await controller.waitUntilSettled()
        #expect(controller.recommendsNewToken)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }

    // MARK: Builds

    /// Debug and Release share a bundle ID, and so their defaults and their
    /// keychain, and may run side by side.
    @Test func debugAndReleaseShareNothing() {
        let debug = MCPServerBuild(isDebug: true), release = MCPServerBuild(isDebug: false)
        #expect(release.port == 27461)
        #expect(debug.port == 27462)
        #expect(debug.isOnKey != release.isOnKey)
        #expect(debug.tokenReplacedKey != release.tokenReplacedKey)
        #expect(debug.tokenWasShownKey != release.tokenWasShownKey)
        #expect(debug.portWasTakenKey != release.portWasTakenKey)
        #expect(debug.keychainService != release.keychainService)
        #expect(debug.clientName != release.clientName)
    }

    @Test func theCommandIsWhatClaudeCodeTakes() {
        #expect(MCPServerBuild(isDebug: false).addCommand(token: MCPToken(value: "abc")) == """
            claude mcp add --transport http --scope user daily-planner http://127.0.0.1:27461/mcp \
            --header "Authorization: Bearer abc"
            """)
        #expect(MCPServerBuild(isDebug: true).addCommand(token: nil) == """
            claude mcp add --transport http --scope user daily-planner-debug http://127.0.0.1:27462/mcp \
            --header "Authorization: Bearer ••••••••"
            """)
    }

    @Test func saysNothingWhileOffAndTheAddressWhileOn() async {
        let controller = controller()
        #expect(controller.line == nil)
        controller.setOn(true)
        #expect(controller.line == "Daily Planner can't open your data, so agents can't connect. See the main window.")
        #expect(controller.lineIsError)
        #expect(!controller.canRetry)
        controller.storeOpened()
        #expect(controller.line == nil)
        await controller.waitUntilSettled()
        #expect(controller.line == "On, at 127.0.0.1:\(build.port)")
        #expect(!controller.lineIsError)
        controller.setOn(false)
        await controller.waitUntilSettled()
    }
}
#endif
