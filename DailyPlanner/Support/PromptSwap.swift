/// A new estimate prompt (Add to …, or a drop) asked for while a popover
/// drop waits. The popover is cancelled and the new prompt waits for it to
/// close (`EstimatePromptStyle.opensAtOnce`), then comes due. Swapped at
/// once, Plan would hear the new prompt open and then the popover's close,
/// and a sheet would present over a closing popover.
///
/// At most one prompt waits: a newer one takes its place, as a new prompt
/// never posts an earlier one's announcement either.
nonisolated struct PromptSwap<Request> {
    /// Whether a prompt opens now or waits, with the ticket to redeem.
    enum Ask: Equatable {
        case now
        case later(Int)

        var ticket: Int? {
            if case .later(let ticket) = self { ticket } else { nil }
        }
    }

    private var queued: (ticket: Int, request: Request)?
    private var lastTicket = 0

    /// Asks for a prompt over the drop waiting in `waiting`'s style. It
    /// opens now unless a popover waits, or another prompt is still waiting
    /// for one to close; then it waits in that one's place.
    mutating func ask(_ request: Request, over waiting: EstimatePromptStyle?) -> Ask {
        guard queued != nil || !EstimatePromptStyle.opensAtOnce(replacing: waiting) else { return .now }
        lastTicket += 1
        queued = (lastTicket, request)
        return .later(lastTicket)
    }

    /// The wait for `ticket` is over: its request, to open now, or nil
    /// when a newer one took its place.
    mutating func due(_ ticket: Int) -> Request? {
        guard let queued, queued.ticket == ticket else { return nil }
        self.queued = nil
        return queued.request
    }

    /// A prompt opened: it's the newest, so nothing waiting opens after it.
    mutating func opened() {
        queued = nil
    }

    /// The page left the front or went away: the waiting request, which
    /// won't open now, so an add can say it didn't happen.
    mutating func cancel() -> Request? {
        defer { queued = nil }
        return queued?.request
    }
}

/// What a prompt that waited (`PromptSwap`) does once it comes due: the
/// task and the day are read again, since they may have changed meanwhile.
nonisolated enum DuePrompt: Equatable, Sendable {
    /// Ask for the estimate.
    case ask
    /// The task got an estimate while it waited: plan it with that, as it
    /// would have been planned at once.
    case place(minutes: Int)
    /// It can't land: the task left the backlog, or the day went past at
    /// midnight. An add says it didn't happen.
    case cancel(stillInBacklog: Bool)

    static func resolve(day: CalendarDay, today: CalendarDay, inBacklog: Bool, estimateMinutes: Int?) -> Self {
        guard inBacklog else { return .cancel(stillInBacklog: false) }
        guard day >= today else { return .cancel(stillInBacklog: true) }
        if let estimateMinutes { return .place(minutes: estimateMinutes) }
        return .ask
    }
}
