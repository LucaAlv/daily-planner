import Testing

@Suite("Tap window")
struct TapWindowTests {
    @Test func theKeyWindowTakesItWhenItIsAMainWindow() {
        #expect(TapWindow.pick(key: "b", mainWindows: ["a", "b", "c"]) == "b")
    }

    /// Settings is key, which isn't a main window: the front main window.
    @Test func whenSettingsIsKeyTheFrontMainWindowTakesIt() {
        #expect(TapWindow.pick(key: "settings", mainWindows: ["a", "b"]) == "a")
    }

    /// Another app in front, so no key window of ours: the front one,
    /// minimised or not (the list holds both, front to back).
    @Test func withNoKeyWindowTheFrontMainWindowTakesIt() {
        #expect(TapWindow.pick(key: nil, mainWindows: ["minimised", "behind"]) == "minimised")
    }

    @Test func noMainWindowMeansNone() {
        #expect(TapWindow.pick(key: "settings", mainWindows: []) == nil)
        #expect(TapWindow.pick(key: nil, mainWindows: [String]()) == nil)
    }
}
