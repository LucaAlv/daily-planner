import Foundation

/// How a timeline takes an open block off its day, for the Mac's context menu
/// and VoiceOver, and for the Remove button of the detail a tap on a Plan
/// block opens. Only Plan passes one; Today has none.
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

    /// Removes `block` with `perform` and returns what VoiceOver hears, nil
    /// when nothing changed. Every Remove path (the block's menu and action,
    /// the strip row's, the Plan detail's button) goes through here, so the
    /// title and the leftover flag are always read before the block is
    /// deleted.
    static func removed(_ block: Block, by perform: (Block) -> EditResult) -> String? {
        let done = announcement(title: block.todo?.title ?? "", leftover: block.isLeftover)
        return perform(block).announcement(done)
    }

    /// `removed(_:by:)` with this removal's own `perform`.
    func remove(_ block: Block) -> String? {
        Self.removed(block, by: perform)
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
