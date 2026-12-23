import Testing

@Suite("Estimate prompt style")
struct EstimatePromptStyleTests {
    typealias Host = EstimatePromptStyle.Host
    typealias Origin = EstimatePromptStyle.Origin

    /// Every host and origin, with the prompt each gets (plan-tomorrow D14):
    /// a popover only for a drag drop on the Mac or a regular-width iPad.
    nonisolated static let routes: [(Host, Origin, EstimatePromptStyle)] = [
        (.mac, .grid, .popover),
        (.mac, .strip, .popover),
        (.mac, .action, .sheet),
        (.pad(regularWidth: true), .grid, .popover),
        (.pad(regularWidth: true), .strip, .popover),
        (.pad(regularWidth: true), .action, .sheet),
        (.pad(regularWidth: false), .grid, .sheet),
        (.pad(regularWidth: false), .strip, .sheet),
        (.pad(regularWidth: false), .action, .sheet),
        (.phone, .grid, .sheet),
        (.phone, .strip, .sheet),
        (.phone, .action, .sheet),
    ]

    @Test(arguments: routes)
    func aDragDropOnAMacOrRegularIPadGetsAPopover(host: Host, origin: Origin, expected: EstimatePromptStyle) {
        #expect(EstimatePromptStyle.resolve(host: host, origin: origin) == expected)
    }

    nonisolated static let day = CalendarDay(year: 2026, month: 11, day: 28)

    /// Shown or not, on the drop's day or the next: a sheet always waits, as
    /// it's modal and keeps the 23:59 rule; a popover only while its page
    /// is shown on the drop's day (eng review R1, R2).
    nonisolated static let waits: [(EstimatePromptStyle, Bool, CalendarDay, Bool)] = [
        (.sheet, true, day, true),
        (.sheet, false, day, true),
        (.sheet, true, day.next, true),
        (.sheet, false, day.next, true),
        (.popover, true, day, true),
        (.popover, false, day, false),
        (.popover, true, day.next, false),
        (.popover, false, day.next, false),
    ]

    @Test(arguments: waits)
    func aPopoverWaitsOnlyWhileItsPageShowsTheDropsDay(
        style: EstimatePromptStyle, isShown: Bool, pageDay: CalendarDay, expected: Bool
    ) {
        #expect(EstimatePromptStyle.keepsWaiting(style: style, isShown: isShown, dropDay: Self.day, pageDay: pageDay) == expected)
    }

    /// A page going away (a tab switch, Plan's layout swap) takes a popover
    /// with it, so its drop is cancelled. A sheet's drop waits: the app
    /// switches tabs itself (the morning gate, ⌘N, the Lock Screen's backlog
    /// button), and a sheet, Add to … among them, ends only by its own
    /// dismissal.
    @Test(arguments: [(EstimatePromptStyle.sheet, false), (.popover, true)])
    func aPageGoingAwayCancelsOnlyAPopoverDrop(style: EstimatePromptStyle, expected: Bool) {
        #expect(style.endsWithItsPage == expected)
    }

    /// A drop can come from another Mac window, which keeps the keyboard, so
    /// Esc would never reach a popover opened here (#234). An add's sheet
    /// opens in the window it was asked from, which has the keyboard already.
    @Test(arguments: [(EstimatePromptStyle.sheet, false), (.popover, true)])
    func onlyAPopoverTakesTheKeyboardForItsWindow(style: EstimatePromptStyle, expected: Bool) {
        #expect(style.takesKeyboard == expected)
    }

    /// A new prompt (Add to … while a popover drop waits) never takes a
    /// popover's place at once: the popover closes first, and the new one
    /// opens a moment later, so Plan never hears "closed" after "opened"
    /// and a sheet never presents over a closing popover. Nothing waiting,
    /// or a sheet, opens at once.
    @Test(arguments: [(EstimatePromptStyle?.none, true), (.sheet, true), (.popover, false)])
    func aNewPromptWaitsForAPopoverToClose(waiting: EstimatePromptStyle?, expected: Bool) {
        #expect(EstimatePromptStyle.opensAtOnce(replacing: waiting) == expected)
    }

    /// On the Mac the click that dismisses a popover also lands where it's
    /// made, so while a popover drop waits, the day's blocks and events take
    /// no clicks: one dismissing click never ticks a block or opens a task
    /// (decided 2026-11-29). A sheet is modal, and nothing waiting changes
    /// nothing.
    @Test(arguments: [(EstimatePromptStyle?.none, true), (.sheet, true), (.popover, false)])
    func aWaitingPopoverKeepsClicksOffTheDay(waiting: EstimatePromptStyle?, expected: Bool) {
        #expect(EstimatePromptStyle.dayTakesClicks(whileWaiting: waiting) == expected)
    }
}
