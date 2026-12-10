import Foundation

/// How a timeline takes an open block off its day, for the Mac's context menu,
/// an Anytime row's menu and VoiceOver, and for the Remove button of the
/// detail a tap on a Plan block opens. Plan's is Remove from …, which leaves
/// the task; the Timeline's is Delete Task (`deletingTask`).
struct BlockRemoval {
    /// The menu item and action name, e.g. "Remove from Tomorrow".
    let title: String
    /// Whether this block is offered the removal at all: on today, only one
    /// that hasn't started (`Block.isRemovableFromPlan`).
    var allows: (Block) -> Bool = { _ in true }
    /// `.unchanged` when it couldn't be removed (closed, or not after
    /// today); `.unsaved` when the save failed and the removal stays pending
    /// (see `BlockEditing.remove`).
    let perform: (Block) -> EditResult
    /// What VoiceOver hears, from the title and whether it was a leftover.
    var announcing: (String, Bool) -> String = { announcement(title: $0, leftover: $1) }

    /// The Timeline's Delete Task: the block's whole task goes, with its
    /// other blocks. On any open task, started or missed ones too
    /// (`Todo.delete` then keeps their history); not on a leftover, whose
    /// task is done.
    static func deletingTask(by perform: @escaping (Block) -> EditResult) -> BlockRemoval {
        BlockRemoval(
            title: "Delete Task", allows: { $0.isOpen && $0.todo?.isOpen == true }, perform: perform,
            announcing: { title, _ in "\(title) deleted" }
        )
    }

    /// Under the question the Timeline's task detail asks before Delete Task.
    /// The detail was opened from one block, so it says when the task is
    /// planned on other days, which go too.
    static func deletionMessage(for todo: Todo) -> String {
        let days = Set((todo.blocks ?? []).filter(\.isOpen).map(\.day))
        let timeline = days.count > 1 ? "the timeline on every day it's planned" : "the timeline"
        return "It comes off \(timeline), and its notes and checklist go with it."
    }

    /// Removes `block` with `perform` and returns what VoiceOver hears, nil
    /// when nothing changed. Every Remove path (the block's menu and action,
    /// the strip row's, the Plan detail's button) goes through here, so the
    /// title and the leftover flag are always read before the block is
    /// deleted.
    static func removed(
        _ block: Block, by perform: (Block) -> EditResult,
        announcing: (String, Bool) -> String = { announcement(title: $0, leftover: $1) }
    ) -> String? {
        let done = announcing(block.todo?.title ?? "", block.isLeftover)
        return perform(block).announcement(done)
    }

    /// `removed(_:by:announcing:)` with this removal's own `perform` and words.
    func remove(_ block: Block) -> String? {
        Self.removed(block, by: perform, announcing: announcing)
    }

    /// What VoiceOver hears once a block is gone. Takes the title and
    /// whether it was a leftover, read before removing: the deleted block no
    /// longer has a todo to ask.
    static func announcement(title: String, leftover: Bool) -> String {
        leftover ? "\(title) removed, \(BlockText.Leftover.stays)" : "\(title) removed"
    }

    /// The footer under the Plan detail's actions: a leftover's, while its
    /// Remove is offered, says what Remove leaves alone (review-lifecycle D2).
    static func footnote(for block: Block, removable: Bool) -> String? {
        block.isLeftover && removable ? BlockText.Leftover.footnote : nil
    }
}
