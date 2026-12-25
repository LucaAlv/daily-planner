import os
import SwiftData
import SwiftUI

/// What a return in quick entry does, shared by the Backlog, Plan's backlog
/// pane and Add Task on a goal: captures the draft into the backlog, or keeps
/// it on a failed save. Kept out of the views so tests can drive it.
enum QuickCapture {
    /// Returns the captured todo, if any, and whether the field keeps focus.
    /// `goal` is the one Add Task adds to. Without `announcesFailure` a failed
    /// save only shows its line.
    static func submit(
        _ entry: inout QuickEntryState, goal: Goal? = nil, announcesFailure: Bool = true, in context: ModelContext,
        animation: Animation?, logger: Logger
    ) -> (captured: Todo?, keepsFocus: Bool) {
        let outcome: QuickEntryState.Outcome
        var captured: Todo?
        do {
            // Animated, so the new row lands in place instead of popping in.
            captured = try withAnimation(animation) {
                try Todo.capture(title: entry.title, estimateMinutes: entry.choice.minutes, goal: goal, in: context)
            }
            outcome = captured == nil ? .blank : .captured
        } catch {
            // `finish` keeps the draft and the estimate so nothing typed is lost.
            logger.error("Saving captured todo failed: \(error.localizedDescription, privacy: .public)")
            if announcesFailure { announceSaveFailure() }
            outcome = .failed
        }
        // Doesn't touch focus: only picker actions do (see `QuickEntryField`).
        let keepsFocus = withAnimation(animation) { entry.finish(outcome) }
        return (captured, keepsFocus)
    }

    /// Posted here rather than from an `onChange` of `saveFailed`: a second
    /// failure in a row doesn't change the flag, so nothing would fire. High
    /// priority, so the focus changes around a return don't cut it off.
    private static func announceSaveFailure() {
        var message = AttributedString(QuickEntryState.saveFailedMessage)
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
    }
}
