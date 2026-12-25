#if os(macOS)
import Foundation
import Observation
import os

/// What tells this build's server from the other's. Debug and Release share a
/// bundle ID, and with it their defaults and their keychain, but not their
/// store, and they may run side by side.
nonisolated struct MCPServerBuild: Sendable {
    /// Fixed, since agents keep the address. A variable for tests.
    var port: UInt16
    /// The name Claude Code lists the server under.
    let clientName: String
    let keychainService: String
    let isOnKey: String
    /// Whether the token was ever replaced: agents then have the server under
    /// this name already.
    let tokenReplacedKey: String
    /// Whether the server ever ran, so that Settings showed the token and an
    /// agent may have it.
    let tokenWasShownKey: String
    /// Whether another program had the port since an agent may have the token.
    let portWasTakenKey: String

    init(isDebug: Bool) {
        let suffix = isDebug ? ".debug" : ""
        port = isDebug ? 27462 : 27461
        clientName = isDebug ? "daily-planner-debug" : "daily-planner"
        keychainService = "de.lucaveh.DailyPlanner.mcp" + suffix
        isOnKey = "mcpServerIsOn" + suffix
        tokenReplacedKey = "mcpServerTokenReplaced" + suffix
        tokenWasShownKey = "mcpServerTokenWasShown" + suffix
        portWasTakenKey = "mcpServerPortWasTaken" + suffix
    }

    static var current: MCPServerBuild {
        #if DEBUG
        MCPServerBuild(isDebug: true)
        #else
        MCPServerBuild(isDebug: false)
        #endif
    }

    var address: String { "127.0.0.1:\(port)" }

    /// Adds the server to Claude Code; nil shows dots for the token.
    func addCommand(token: MCPToken?) -> String {
        """
        claude mcp add --transport http --scope user \(clientName) http://\(address)\(MCPRequestGate.path) \
        --header "Authorization: Bearer \(token?.value ?? "••••••••")"
        """
    }

    var removeCommand: String { "claude mcp remove --scope user \(clientName)" }
}

/// The MCP server as Settings turns it on and off. Off until then, and never
/// listening before the store is open.
///
/// Changes run one after another, since the port is free for the next start
/// only once the last run has stopped; `generation` drops the ones overtaken
/// meanwhile.
@Observable
final class MCPServerController {
    enum State: Equatable {
        case off
        case starting
        case running
        /// On, but the store isn't open. Starts once a retry opens it.
        case storeUnavailable
        case portTaken
        case unsigned
        case tokenUnreadable(OSStatus)
        case tokenNotSaved(OSStatus)
        /// The error's domain and code.
        case failed(String)
    }

    private(set) var state: State = .off
    private(set) var isOn: Bool
    /// While a Try Again runs. `state` keeps the failure until it has an
    /// answer.
    private(set) var isRetrying = false
    /// Whether the last Try Again failed as well.
    private(set) var stillFailed = false
    /// Only while running.
    private(set) var token: MCPToken?
    /// Why the last New Token left the old one in place.
    private(set) var replaceFailure: String?
    /// After the port was taken: whatever had it may have been sent the token.
    private(set) var recommendsNewToken = false
    private var tokenWasReplaced: Bool

    let build: MCPServerBuild
    @ObservationIgnored private let tools: MCPTools
    @ObservationIgnored private let tokens: any MCPTokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var storeIsOpen = false
    @ObservationIgnored private var run: MCPServerRun?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    private nonisolated static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "MCPServer")

    init(
        build: MCPServerBuild = .current, tools: MCPTools, tokens: (any MCPTokenStore)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.build = build
        self.tools = tools
        self.tokens = tokens ?? MCPKeychainTokenStore(service: build.keychainService)
        self.defaults = defaults
        isOn = defaults.bool(forKey: build.isOnKey)
        tokenWasReplaced = defaults.bool(forKey: build.tokenReplacedKey)
        if isOn { state = .storeUnavailable }
    }

    /// Call once the store is open (`AppStore.whenOpen`).
    func storeOpened() {
        storeIsOpen = true
        update()
    }

    func setOn(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        self.isOn = isOn
        defaults.set(isOn, forKey: build.isOnKey)
        update()
    }

    /// Tries to start again after a failure.
    func retry() {
        guard canRetry, !isRetrying else { return }
        update(isRetry: true)
    }

    /// Makes a new token and asks for it from now on, cancelling what the old
    /// one let in. The listener stays up. If it can't be saved, the old one
    /// goes on working.
    func replaceToken() {
        guard state == .running, let run else { return }
        let new = MCPToken.random()
        do {
            try tokens.save(new)
        } catch {
            log("Saving a new token failed", error)
            replaceFailure = switch error {
            case .unsigned: State.unsignedLine
            case .failed(let status): State.notSavedLine(status)
            }
            return
        }
        token = new
        replaceFailure = nil
        tokenWasReplaced = true
        defaults.set(true, forKey: build.tokenReplacedKey)
        recommendsNewToken = false
        defaults.removeObject(forKey: build.portWasTakenKey)
        enqueue { [build] in await run.replaceGate(MCPRequestGate(port: build.port, token: new)) }
    }

    /// What Copy Command copies.
    var command: String? { token.map(command) }
    /// The same with dots for the token.
    var shownCommand: String { command(token: nil) }

    /// Claude Code refuses to add a name it has, so once the token was
    /// replaced, the old entry goes first.
    private func command(token: MCPToken?) -> String {
        let add = build.addCommand(token: token)
        return tokenWasReplaced ? "\(build.removeCommand)\n\(add)" : add
    }

    // MARK: Runs

    private func update(isRetry: Bool = false) {
        generation += 1
        let generation = generation
        replaceFailure = nil
        token = nil
        isRetrying = isRetry
        stillFailed = false
        if !isRetry { state = !isOn ? .off : storeIsOpen ? .starting : .storeUnavailable }
        enqueue { [weak self] in await self?.apply(generation) }
    }

    /// Runs `body` after everything asked for before it.
    private func enqueue(_ body: @escaping () async -> Void) {
        let previous = work
        work = Task {
            await previous?.value
            await body()
        }
    }

    private func apply(_ generation: Int) async {
        if let run {
            self.run = nil
            await run.stop()
            Self.logger.info("Stopped")
        }
        // A taken port answers within milliseconds: the disabled button and
        // the line's going show first, so a second failure reads as an answer.
        if isRetrying { try? await Task.sleep(for: .milliseconds(150)) }
        guard generation == self.generation, state == .starting || isRetrying else { return }
        guard let token = existingOrNewToken() else { return }
        let run = await MCPServerRun(build: build, token: token, tools: tools) { [weak self] failure in
            Task { @MainActor in self?.stopped(failure, generation) }
        }
        do {
            try await run.start()
        } catch {
            log("Starting failed", error)
            guard generation == self.generation else { return }
            fail(error)
            return
        }
        // Kept even if overtaken: the next change stops it.
        self.run = run
        guard generation == self.generation else { return }
        Self.logger.info("Listening on port \(self.build.port, privacy: .public)")
        self.token = token
        defaults.set(true, forKey: build.tokenWasShownKey)
        recommendsNewToken = defaults.bool(forKey: build.portWasTakenKey)
        isRetrying = false
        state = .running
    }

    /// Nil after a failure, which `state` then says. A new one is made only
    /// when there is none: not when the keychain couldn't say.
    private func existingOrNewToken() -> MCPToken? {
        do {
            if let token = try tokens.read() { return token }
        } catch {
            log("Reading the token failed", error)
            let failure: State = switch error {
            case .unsigned: .unsigned
            case .failed(let status): .tokenUnreadable(status)
            }
            showFailure(failure)
            return nil
        }
        let token = MCPToken.random()
        do {
            try tokens.save(token)
            return token
        } catch {
            log("Saving the token failed", error)
            let failure: State = switch error {
            case .unsigned: .unsigned
            case .failed(let status): .tokenNotSaved(status)
            }
            showFailure(failure)
            return nil
        }
    }

    /// The listener stopped by itself.
    private func stopped(_ failure: MCPListener.Failure, _ generation: Int) {
        guard generation == self.generation else { return }
        log("Listening failed", failure)
        self.generation += 1
        token = nil
        fail(failure)
        enqueue { [weak self] in
            guard let self, let run = self.run else { return }
            self.run = nil
            await run.stop()
        }
    }

    private func fail(_ failure: MCPListener.Failure) {
        switch failure {
        case .portTaken:
            if defaults.bool(forKey: build.tokenWasShownKey) { defaults.set(true, forKey: build.portWasTakenKey) }
            showFailure(.portTaken)
        case .failed(let code):
            showFailure(.failed(code))
        }
    }

    /// Also the answer to a retry, if one runs.
    private func showFailure(_ failure: State) {
        state = failure
        guard isRetrying else { return }
        isRetrying = false
        stillFailed = true
    }

    /// Never a header, a body or the token: these errors hold codes only.
    private func log(_ what: String, _ error: some Error) {
        Self.logger.error("\(what, privacy: .public): \(String(describing: error), privacy: .public)")
    }

    /// Waits until every change so far has taken effect. For tests.
    func waitUntilSettled() async {
        while let current = work {
            await current.value
            if work == current { return }
        }
    }

    /// Makes the running listener stop by itself. For tests.
    func failForTests(_ code: POSIXErrorCode) async {
        await waitUntilSettled()
        await run?.failForTests(code)
    }

    /// Ends the run as quitting the app does, leaving it turned on. For tests.
    func stopForTests() async {
        await waitUntilSettled()
        await run?.stop()
        run = nil
    }
}

// MARK: - Words

extension MCPServerController {
    var line: String? { state.line(for: build) }
    var lineIsError: Bool { state.isError }
    var canRetry: Bool { state.canRetry }
}

extension MCPServerController.State {
    /// Beside Try Again once that failed too; the line says why.
    static let stillFailedLine = "Still couldn't start."

    /// The line under the toggle; nil while there's nothing to say.
    func line(for build: MCPServerBuild) -> String? {
        switch self {
        case .off, .starting: nil
        case .running: "On, at \(build.address)"
        case .storeUnavailable: "Daily Planner can't open your data, so agents can't connect. See the main window."
        case .portTaken: "Port \(build.port) is in use by another program, or another copy of Daily Planner."
        case .unsigned: Self.unsignedLine
        case .tokenUnreadable(let status): "Couldn't read the token (\(status))."
        case .tokenNotSaved(let status): Self.notSavedLine(status)
        case .failed(let code): "Couldn't start (\(code))."
        }
    }

    var isError: Bool {
        switch self {
        case .off, .starting, .running: false
        case .storeUnavailable, .portTaken, .unsigned, .tokenUnreadable, .tokenNotSaved, .failed: true
        }
    }

    /// Whether Try Again shows. The main window retries the store, and an
    /// unsigned copy stays unsigned.
    var canRetry: Bool {
        switch self {
        case .portTaken, .tokenUnreadable, .tokenNotSaved, .failed: true
        case .off, .starting, .running, .storeUnavailable, .unsigned: false
        }
    }

    fileprivate static let unsignedLine = "This copy isn't signed, so it can't keep a token."
    fileprivate static func notSavedLine(_ status: OSStatus) -> String { "Couldn't save the token (\(status))." }
}
#endif
