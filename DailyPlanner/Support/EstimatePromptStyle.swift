/// How the estimate prompt is shown for a task waiting on its estimate
/// (plan-tomorrow D14): a popover pointing at the drop on the Mac and a
/// regular-width iPad, else a sheet. Chosen when the drop happens and kept
/// with it, so a size-class change mid-prompt doesn't switch it.
nonisolated enum EstimatePromptStyle: Equatable, Sendable {
    case sheet
    case popover

    /// The device the prompt shows on.
    nonisolated enum Host: Equatable, Sendable {
        case mac
        case pad(regularWidth: Bool)
        case phone
    }

    /// What asked for the estimate.
    nonisolated enum Origin: Equatable, Sendable {
        /// A drag dropped on the timeline's grid.
        case grid
        /// A drag dropped on the Anytime strip.
        case strip
        /// Add to … or Add to … (Anytime), from the Mac's menu or VoiceOver:
        /// nothing on screen to point at, and the add's announcement waits
        /// for the sheet's dismissal.
        case action
    }

    /// A popover only for a drag drop on the Mac or a regular-width iPad.
    static func resolve(host: Host, origin: Origin) -> Self {
        switch (host, origin) {
        case (_, .action), (.phone, _), (.pad(regularWidth: false), _): .sheet
        case (.mac, _), (.pad(regularWidth: true), _): .popover
        }
    }

    /// Whether a waiting drop of this style can stay. A sheet is modal, so
    /// its page can't change under it, and it keeps the midnight rule. A
    /// popover hangs off its page: once the page isn't in front or shows
    /// another day, there's nothing to point at, and the drop is cancelled
    /// (eng review R1, R2).
    static func keepsWaiting(style: Self, isShown: Bool, dropDay: CalendarDay, pageDay: CalendarDay) -> Bool {
        switch style {
        case .sheet: true
        case .popover: isShown && dropDay == pageDay
        }
    }

    /// Whether a page going away (a tab switch, Plan's layout swap) cancels
    /// a waiting drop of this style. A popover goes with its page. A sheet
    /// doesn't: the app switches tabs itself (the morning gate, ⌘N, the Lock
    /// Screen's backlog button), and a sheet, Add to … among them, ends only
    /// by its own dismissal, which announces an add.
    var endsWithItsPage: Bool { self == .popover }

    /// Whether a prompt in this style makes its window the Mac's key one. A
    /// popover answers a drop, which another window's drag can make: that
    /// window keeps the keyboard, and Esc would never reach this one. A sheet
    /// opens in the window that asked for it, which has the keyboard.
    var takesKeyboard: Bool { self == .popover }

    /// Whether a new prompt can open at once over the drop waiting in this
    /// style (Add to … while a popover drop waits). Not over a popover: it's
    /// cancelled first and the new prompt opens a moment later, once it has
    /// closed. Swapped at once, Plan would hear the new prompt open and then
    /// the popover's close, and a sheet would present over a closing popover.
    static func opensAtOnce(replacing waiting: Self?) -> Bool {
        waiting != .popover
    }

    /// Whether the day's blocks and events take clicks while a drop waits
    /// in this style. Not under a popover: on the Mac the click that
    /// dismisses it also lands where it's made, and one click mustn't both
    /// cancel the drop and tick a block or open a task (decided
    /// 2026-11-29). A sheet is modal anyway.
    static func dayTakesClicks(whileWaiting style: Self?) -> Bool {
        style != .popover
    }
}
