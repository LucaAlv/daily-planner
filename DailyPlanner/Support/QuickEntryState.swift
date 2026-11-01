/// The quick-entry draft and whether its last save failed: the rules for what
/// a return clears, kept out of the view so they can be tested.
nonisolated struct QuickEntryState: Equatable, Sendable {
    static let saveFailedMessage = "Couldn't save this task. Try again."

    /// How a return ended.
    enum Outcome: Sendable {
        case blank, captured, failed
    }

    var title = "" {
        // The message describes unsaved text, so it goes with the text. Edits
        // that leave something typed keep it: the text is still unsaved.
        didSet { if title.isEmpty { saveFailed = false } }
    }
    /// The estimate the next captured todo gets.
    var choice = EstimateChoice.none
    private(set) var saveFailed = false

    init(title: String = "", choice: EstimateChoice = .none) {
        self.title = title
        self.choice = choice
    }

    /// Applies the result of a return. Returns whether the field keeps focus.
    ///
    /// The estimate goes with the title on a capture or a blank return, so it
    /// can't land on some later, unrelated task. A failure keeps both, so
    /// nothing typed is lost and return retries.
    mutating func finish(_ outcome: Outcome) -> Bool {
        switch outcome {
        case .blank:
            clear()
            // Return on a blank field is the way out of brain-dump mode.
            return false
        case .captured:
            clear()
            return true
        case .failed:
            saveFailed = true
            return true
        }
    }

    private mutating func clear() {
        title = ""
        choice = .none
        saveFailed = false
    }
}
