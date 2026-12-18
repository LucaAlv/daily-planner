import Testing

@Suite("NewTaskRoute")
@MainActor
struct NewTaskRouteTests {
    /// Windows by name; a sheet or popover window names its owner.
    private func route(
        key: String?, main: [String], covered: Set<String> = [], owners: [String: String] = [:],
        canAddTasks: Bool = true, failureShown: Bool = false
    ) -> NewTaskRoute<String> {
        .resolve(
            canAddTasks: canAddTasks, failureShown: failureShown, key: key, mainWindows: main,
            isCovered: covered.contains, owner: { owners[$0] }
        )
    }

    @Test func actsInTheKeyMainWindow() {
        #expect(route(key: "B", main: ["B", "A"]) == .act("B"))
    }

    @Test func actsOnlyInTheKeyWindowEvenWhenAnotherIsInFront() {
        // `mainWindows` is front to back; the key window wins regardless.
        #expect(route(key: "A", main: ["B", "A"]) == .act("A"))
    }

    @Test func blockedWhileASheetOrPopoverOverAMainWindowIsKey() {
        #expect(route(key: "sheet", main: ["A"], covered: ["A"], owners: ["sheet": "A"]) == .blocked)
        #expect(route(key: "popover", main: ["A"], owners: ["popover": "A"]) == .blocked)
    }

    @Test func blockedWhenTheKeyMainWindowIsCovered() {
        // iOS: a sheet or alert is presented over the key window.
        #expect(route(key: "A", main: ["A"], covered: ["A"]) == .blocked)
    }

    @Test func raisesTheFrontmostMainWindowWhenSettingsIsKey() {
        #expect(route(key: "Settings", main: ["B", "A"]) == .raise("B"))
    }

    @Test func raisesTheFrontmostUncoveredMainWindow() {
        #expect(route(key: "Settings", main: ["B", "A"], covered: ["B"]) == .raise("A"))
        #expect(route(key: nil, main: ["A"]) == .raise("A"))
    }

    @Test func blockedWhenEveryMainWindowIsCovered() {
        #expect(route(key: "Settings", main: ["A"], covered: ["A"]) == .blocked)
    }

    @Test func noWindowWhenNoneIsOpen() {
        #expect(route(key: "Settings", main: []) == .noWindow)
        #expect(route(key: nil, main: []) == .noWindow)
    }

    /// The error screen isn't in a main window as far as `mainWindows` knows,
    /// so without `failureShown` each ⌘N would open one more.
    @Test func blockedWhileTheStoreIsNotOpenAndAWindowSaysWhy() {
        #expect(route(key: "Error", main: [], canAddTasks: false, failureShown: true) == .blocked)
        #expect(route(key: nil, main: [], canAddTasks: false, failureShown: true) == .blocked)
        #expect(route(key: "Settings", main: [], canAddTasks: false, failureShown: true) == .blocked)
    }

    /// As a Dock click would, so something says why there's no new task.
    @Test func opensAWindowWhenTheStoreIsNotOpenAndNoneSaysWhy() {
        #expect(route(key: nil, main: [], canAddTasks: false) == .openWindow)
        #expect(route(key: "Settings", main: [], canAddTasks: false) == .openWindow)
    }
}
