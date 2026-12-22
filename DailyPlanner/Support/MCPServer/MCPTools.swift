#if os(macOS)
import Foundation
import MCP

/// The tools agents get, each one call to `PlannerActions`.
struct MCPTools: Sendable {
    nonisolated static let instructions = "Daily Planner"
    let actions: PlannerActions

    func register(on server: Server) async {}
}
#endif
