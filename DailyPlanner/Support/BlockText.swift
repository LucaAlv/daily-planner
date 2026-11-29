import Foundation

/// The words a block shows and speaks, kept out of the views so they can be
/// tested. A leftover (`Block.isLeftover`) adds its marker after the time.
enum BlockText {
    /// One place for a leftover's words, visible and spoken.
    enum Leftover {
        /// After the time, in the time's style: "14:00 – 15:00 · Task done".
        static let visible = "Task done"
        /// After the state in a VoiceOver label.
        static let spoken = "task already done"
        /// After a removal's announcement.
        static let stays = "task stays done"
        /// The footer under the Plan detail's Remove.
        static let footnote = "The task stays done."
    }

    /// The full layout's time line, split where the goal starts: `lead` is
    /// the time with a leftover's marker, which shows whole or not at all;
    /// `goal` is " · Goal", which truncates first.
    static func timeLine(start: String, end: String, leftover: Bool, goal: String?) -> (lead: String, goal: String?) {
        let time = "\(start) – \(end)"
        return (leftover ? "\(time) · \(Leftover.visible)" : time, goal.map { " · \($0)" })
    }

    /// "Write report, 14:00 to 15:00, upcoming, task already done, goal G".
    static func accessibilityLabel(
        title: String, start: String, end: String, state: BlockState, leftover: Bool, goal: String?
    ) -> String {
        "\(title), \(start) to \(end), \(state.spokenName)"
            + (leftover ? ", \(Leftover.spoken)" : "")
            + (goal.map { ", goal \($0)" } ?? "")
    }

    /// The Mac tooltip: the title, which a narrow block may not show.
    static func help(title: String, leftover: Bool) -> String {
        leftover ? "\(title) · \(Leftover.visible)" : title
    }

    /// A strip row's trailing text: its length, after the marker on a
    /// leftover, so lengths line up in the trailing column.
    static func stripTrailing(minutes: Int, leftover: Bool) -> String {
        let length = Estimate.short(minutes: minutes)
        return leftover ? "\(Leftover.visible) · \(length)" : length
    }

    /// "Title, anytime, 30 minutes", then ", done" or ", task already done".
    static func stripAccessibilityLabel(title: String, minutes: Int, isDone: Bool, leftover: Bool) -> String {
        "\(title), anytime, \(Estimate.spoken(minutes: minutes))"
            + (isDone ? ", done" : "")
            + (leftover ? ", \(Leftover.spoken)" : "")
    }

    /// The second line of a row in Your Plan's list: the time or length,
    /// then the marker on a leftover (the list has no bar to carry it).
    static func listTime(_ time: String, leftover: Bool) -> String {
        leftover ? "\(time) · \(Leftover.visible)" : time
    }
}
