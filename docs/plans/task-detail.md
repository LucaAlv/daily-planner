# Plan: Task detail view and checklist

Branch: `claude/next-backlog-item-54cfbb` · Base: `main` @ 13e4eb0 (evening review shipped in #10)

## Goal

Backlog rows open into a detail view. Two items from `docs/TODOS.md` →
"1. Backlog (capture)", paired as `docs/plans/backlog-estimates.md` planned:

1. Task detail view with notes
2. Checklist in task detail: add, check off and reorder items

The detail view also edits the title and the estimate. The estimates slice
deferred estimate editing here: without it, a task captured without an
estimate could never lose its no-estimate marker.

### Not in this slice (stay unchecked)

- Tap a block on Today to open the task. `TodoDetailView(todo:)` makes no
  backlog assumptions so that item can reuse it; the block tap stays unbound.
- Manual drag-to-reorder of backlog tasks.
- Deleting a task, and renaming checklist items. Neither is in the spec.

## Design

- **Models** (`Todo.swift`, tested hostless in `TodoDetailTests.swift`):
  - `rename(to:)`: trims; a blank title changes nothing and returns false.
  - `setEstimate(minutes:)`: a non-positive value is stored as none, as in
    `capture`. No clamping: `Estimate.range` is a UI limit.
  - `addChecklistItem(title:in:)`: trims, refuses blank, appends after the
    highest `sortIndex`.
  - `moveChecklistItems(fromOffsets:toOffset:)`: `List.onMove` semantics, then
    renumbers 0..<n so tied indices can't leave the order ambiguous. Written by
    hand because `move(fromOffsets:toOffset:)` lives in SwiftUI.
  - `deleteChecklistItems(atOffsets:in:)`.
  - None of them saves; the view saves explicitly and logs failures, like
    `TodayView.toggle`.
- **`EstimateChoice(minutes:)`** shows a stored estimate: a preset when it is
  one, otherwise Custom *unclamped*, so opening a 750m task never rewrites it
  to 720m. Only picker actions write.
- **Views**:
  - `EstimatePicker` moved out of `BacklogView` into its own file and reused.
  - `TodoDetailView` is a `List` (not a `Form`) so `onMove`/`onDelete` work on
    macOS. Sections: title, estimate, checklist, notes.
  - Title and notes are drafts, written on return, focus loss or disappear,
    so nothing saves per keystroke and a blank title reverts.
  - Checklist delete: swipe (`onDelete`) on iOS, context menu on both. The
    spec doesn't list delete; without it a mistyped item could never go.
  - `BacklogView` pushes the view with `NavigationLink(value:)` and
    `navigationDestination(for: Todo.self)`.
  - New log lines use `privacy: .public` for the error (issue #11); the
    capture log line in `BacklogView` gets the same fix.

## Known limits

- Adding several checklist items on iOS refocuses a SwiftUI `TextField` after
  each return, so the keyboard may bounce. Quick entry solved this with a
  `UITextField`; port that only if it's noticed in use.

## Verification

- `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- Manual: open a task from the Backlog; edit title (blank reverts), estimate
  (marker clears in the list), notes; add, tick, reorder and delete checklist
  items on iPhone and Mac; reopen and check everything persisted.
