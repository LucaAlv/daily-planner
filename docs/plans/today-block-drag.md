# Plan: Move and resize blocks on the Today timeline

Branch: `claude/today-todos-planning-f32d7e` · Base: `main` @ 6b2b28a (blocks and now-line shipped in #5)

## Goal

Today shows the day's blocks and lets you tick them off, but a block can't
change once it's planned. This slice makes the timeline editable by direct
manipulation. Two items from `docs/TODOS.md` → "2. Today (timeline)":

1. Drag a block to move it (snaps to 15 minutes)
2. Drag a block's bottom edge to change its length

They ship together because they share one gesture system, one transient
drag-state model, one snapping helper and one commit path.

### Not in this slice (stay unchecked)

- Anytime strip. Dragging between the strip and the timeline comes with it.
- Tap a block to open the task: there's no task detail view yet (Backlog §1).
  This slice must leave a plain tap on the block body **unbound** so that item
  can claim it later.
- Apple Calendar events (EventKit): own slice.
- Dragging a block to another day: no multi-day view exists.
- Creating a block by dragging on empty grid: that's Plan Tomorrow's job
  (backlog → timeline).

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `DailyPlanner/Models` and `DailyPlanner/Support`. The snapping and clamping
  math goes in Support so it can be tested; views are covered by previews and
  manual checks.
- **Deployment targets: iOS 26, macOS 15.** Every API below is checked against
  macOS 15 (table under "APIs").
- **Wall-clock minutes only** (`TimelineGeometry` header). Drag deltas convert
  points → minutes with the same scaled `pointsPerHour` the drawing uses.
- **Blocks stay put** (SPEC principle): a block never moves on its own, but the
  user may move it. **Overlaps are intentional**, so a drop never pushes other
  blocks aside and never refuses a slot because it's taken.
- **Two drawing layers** (`DayTimeline.swift:174-193`): `BlockFill` (no hit
  testing, under the now-line) and `BlockContent` (on top, interactive) are
  separate `ForEach`es over the same `placements`. A drag must move both.
- **`TimelineView(.everyMinute)` wraps `DayTimeline`** (`TodayView.swift:21`).
  Drag state must survive a minute tick mid-drag.
- **The hour range is derived from the blocks** (`TodayView.swift:20`,
  `widened(toFit:)`). Writing to SwiftData mid-drag would re-fire `@Query`,
  re-widen the range and shift the geometry under the finger.
- **Every write is saved explicitly**, with a logged failure (eng R2 of the
  previous slice, `TodayView.toggle`).
- No schema change: the drag edits `Block.startMinute` and
  `Block.plannedMinutes`, which already exist.

## Design

### Data flow

```
             ┌─────────────── gesture (BlockContent) ───────────────┐
             │ translation.height (pt)                              │
             ▼                                                      │
TimelineGeometry.minutes(forHeight:) ─► BlockDrag.move / .resize    │
             (Double minutes)           (snap to 15, clamp)         │
                                              │                     │
                                              ▼                     │
                     @State dragPreview: DragPreview?  (TimelineContent)
                     { blockID, kind, startMinute, minutes }
                                              │
                ┌─────────────────────────────┴──────────────┐
                ▼                                            ▼
     placements(width:) uses preview span           onEnded: onMove / onResize
     for the dragged block (fill + content)                  │
                                                             ▼
                                           TodayView: block.move(to:) / resize(to:)
                                                      modelContext.save()  (logged)
```

Nothing is written to SwiftData until the finger lifts. One write, one save.

### Snapping and clamping (`Support/BlockDrag.swift`, new)

A `nonisolated enum BlockDrag` with pure `Int` functions, so tests need no
views:

```swift
static let snapMinutes = 15
static let minimumMinutes = 15

/// New start for a move: start + delta, rounded to the nearest 15-minute
/// grid line, clamped so the whole block stays inside `bounds`.
static func movedStart(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int

/// New duration for a resize: the end (start + minutes + delta) rounded to the
/// nearest grid line, at least `minimumMinutes` after start, at most bounds.upperBound.
static func resizedMinutes(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int

/// One accessibility step: the next grid line strictly earlier / later.
static func steppedStart(start: Int, minutes: Int, by direction: Int, bounds: Range<Int>) -> Int
static func steppedMinutes(start: Int, minutes: Int, by direction: Int, bounds: Range<Int>) -> Int
```

- **Grid, not delta** (see D1): a block at 9:10 dragged a little lands on 9:15,
  not 9:25. That matches the hour lines and Calendar.
- `bounds` is the timeline's drawn hour range (`hours.startMinute..<hours.endMinute`),
  never more than `0..<1440`, so a block can't be dropped where it isn't drawn
  and never crosses midnight. A block longer than the range starts at its
  lower bound.
- A resize from an off-grid start keeps `end ≥ start + 15`, even if that end is
  off-grid.

`TimelineGeometry` gains the inverse of `height(forMinutes:)`:
`func minutes(forHeight: CGFloat) -> Double`.

### Model (`Models/Block.swift`)

```swift
/// Open, timed blocks can be moved and resized; done blocks keep their slot (D2).
var isReschedulable: Bool { isOpen && !isAnytime }

/// Sets the start; returns false (and changes nothing) when it's unchanged
/// or the block isn't reschedulable.
@discardableResult func move(toStartMinute: Int) -> Bool
@discardableResult func resize(toMinutes: Int) -> Bool
```

Resizing writes `plannedMinutes` only. `Todo.estimateMinutes` is never touched:
the estimate is what the user guessed, and estimate-accuracy stats in Review
read it (see D3).

### Drag state (`Views/DayTimeline.swift`)

- `TimelineContent` owns `@State private var dragPreview: DragPreview?`
  (`blockID`, `kind: .move | .resize`, `startMinute`, `minutes`). `@State`
  rather than `@GestureState`: the drop needs the last value in `onEnded`, and
  a cancelled gesture is handled by a reset in the gesture's end/cancel path.
  `TimelineContent`'s identity is stable under `TimelineView`, so a minute
  tick keeps the state.
- `placements(width:)` computes columns from the **stored** spans, then
  replaces the dragged block's y and height with the preview span. Other blocks
  don't reflow during the drag; columns are recomputed once on drop (D5).
- On end: if the preview differs from the stored values, call
  `onMove(block, start)` or `onResize(block, minutes)`; clear the preview in
  the same transaction, animated with `TimelineStyle.dropAnimation`.
- If the dragged block disappears from `blocks` mid-drag (midnight, sync),
  the preview is dropped and nothing is written.
- `.scrollDisabled(dragPreview != nil)` on the `ScrollView` (passed up via a
  binding or preference) so the timeline doesn't scroll under the finger.

`DayTimeline` gains `onMove: (Block, Int) -> Void` and
`onResize: (Block, Int) -> Void` beside `onToggle`, both defaulting to no-ops,
so Plan Tomorrow can reuse the timeline.

### Gestures (`Views/BlockView.swift`)

Three targets compete on one block:

| Zone | Where | iOS / iPadOS (touch) | macOS |
| --- | --- | --- | --- |
| Checkbox | leading 44 pt, full height (exists) | tap toggles | click toggles |
| Resize | bottom edge zone (D4) | long-press, then drag | drag; cursor `.frameResize(position: .bottom)` |
| Move | the rest of the block | long-press, then drag | drag (min distance 3 pt) |
| Body tap | anywhere but the checkbox | unbound (future tap-to-open) | unbound |

- **Touch: long-press then drag**, like Calendar. A plain swipe over a block
  must still scroll the timeline. Implementation (D6): SwiftUI
  `LongPressGesture(minimumDuration: 0.3).sequenced(before: DragGesture(minimumDistance: 0))`
  plus `scrollDisabled` while active; fall back to a `UILongPressGestureRecognizer`
  via `UIGestureRecognizerRepresentable` (iOS 18+) if the SwiftUI composition
  blocks scrolling on iOS 26 (forum reports below).
- **Mac:** plain `DragGesture(minimumDistance: 3)`; there's no scroll conflict
  with a wheel or trackpad.
- Only blocks with `isReschedulable` get the move/resize gestures. Done blocks
  ignore them (D2).

### Feedback while dragging

Values go in `TimelineStyle`; the design review settles them (D7).

- **Lift:** the dragged block draws above the others with a shadow and a
  slightly stronger fill; Reduce Motion: no scale, shadow only.
- **Position:** the block jumps in 15-minute steps (it shows the snapped
  preview, not the raw finger position), so what you see is what drops.
- **Time:** the block's time range shows the preview times live; for a block
  too short for the time line, a pill in the gutter shows the preview start
  (move) or end (resize), styled like the now pill but in accent.
- **Haptics (iOS):** `.sensoryFeedback(.impact(weight: .medium))` on lift,
  `.selection` on each 15-minute step, none on drop.
- **Drop:** columns re-lay out with `TimelineStyle.dropAnimation`
  (`.snappy(duration: 0.2)`; Reduce Motion: cross-fade).

### Accessibility

VoiceOver and Switch Control can't drag. Reschedulable blocks get four named
actions next to "Mark done":

- "Move 15 minutes earlier" / "Move 15 minutes later"
- "Make 15 minutes longer" / "Make 15 minutes shorter"

They use `BlockDrag.steppedStart` / `steppedMinutes`, so they snap to the grid
and respect the bounds, and they're omitted when the step would change nothing.
After an action the block's label (with its new times) is announced again.

### Save path (`Views/TodayView.swift`)

```swift
private func move(_ block: Block, to start: Int)    { commit("move") { block.move(toStartMinute: start) } }
private func resize(_ block: Block, to minutes: Int) { commit("resize") { block.resize(toMinutes: minutes) } }
```

`commit` animates the change, saves, and logs a failure, and `toggle` moves
onto it so the three writes share one path.

### Files

| File | Change |
| --- | --- |
| `Support/BlockDrag.swift` (new) | Snap/clamp math for move, resize and accessibility steps. |
| `Support/TimelineGeometry.swift` | `minutes(forHeight:)`. |
| `Models/Block.swift` | `isReschedulable`, `move(toStartMinute:)`, `resize(toMinutes:)`. |
| `Views/DayTimeline.swift` | `DragPreview` state, preview placement, `scrollDisabled`, `onMove`/`onResize` threading, gutter time pill. |
| `Views/BlockView.swift` | Move and resize gestures per platform, resize zone, pointer style, lifted look, haptics, accessibility actions. |
| `Views/TimelineStyle.swift` | Lift, resize-zone, drop-animation and pill values. |
| `Views/TodayView.swift` | `move`/`resize` handlers on a shared `commit` with `toggle`; a "Drag" preview. |
| `DailyPlannerTests/BlockDragTests.swift` (new) | Snap/clamp cases. |
| `DailyPlannerTests/TodayBlocksTests.swift` | `move`/`resize`/`isReschedulable`. |
| `DailyPlannerTests/TimelineTests.swift` | `minutes(forHeight:)`. |
| `docs/TODOS.md` | Tick the two items; add any deferred follow-ups the reviews approve. |

Run `xcodegen generate` after adding files.

### APIs and availability

| API | Min OS | Note |
| --- | --- | --- |
| `DragGesture`, `LongPressGesture`, `.sequenced(before:)` | iOS 13 / macOS 10.15 | |
| `.scrollDisabled(_:)` | iOS 16 / macOS 13 | |
| `.sensoryFeedback(_:trigger:)` | iOS 17 / macOS 14 | iOS only here, like the tick haptic |
| `.pointerStyle(_:)`, `PointerStyle.frameResize(position:directions:)` | macOS 15, iOS unavailable | checked in the MacOSX26.2 SDK swiftinterface: `@available(macOS 15.0, visionOS 2.0, *)`, `@available(iOS, unavailable)`; needs `#if os(macOS)` |
| `UIGestureRecognizerRepresentable` (fallback only) | iOS 18 | iOS only |
| `.accessibilityAction(named:_:)` | iOS 13 / macOS 10.15 | |

### Search check

- Gestures on scroll content can block scrolling. Reports got worse on iOS 18
  and changed again in the iOS 26 betas, and results differ between the
  simulator and devices
  ([760035](https://developer.apple.com/forums/thread/760035),
  [811434](https://developer.apple.com/forums/thread/811434),
  [794212](https://developer.apple.com/forums/thread/794212)).
- Long-press then drag with `scrollDisabled` set once the hold is recognised is
  the pattern reported to work; the sequenced drag reports no location until
  movement starts
  ([767722](https://developer.apple.com/forums/thread/767722)). Translation is
  all this plan needs, so that limit doesn't bite.
- A `UIGestureRecognizerRepresentable` with a delegate that lets the scroll
  view's pan coexist is the reported iOS 18+ workaround (760035, page 2).
- UIKit calendar week views (JZCalendarWeekView) use a long press to move
  events, which is the same interaction model.

## Open decisions (for the reviews)

- **D1. Snap to the grid or snap the delta?** Proposal: grid (round the new
  start or end to the nearest 15-minute line). Alternative: keep the block's
  offset (9:10 → 9:25). Nothing creates off-grid blocks yet, so this only
  matters for future imports or edits.
- **D2. Which blocks can be moved and resized?** Proposal: open blocks
  (upcoming, current, missed); done blocks are locked because their slot is
  the record. Moving a missed block to later today is the main use case.
  Alternatives: upcoming only, or everything including done.
- **D3. Resizing changes `plannedMinutes`, which Review's "planned vs actual"
  reads.** Stretching a current block that ran over makes the day look
  accurate. Proposal: allow it (SPEC: planned is "adjustable"), never touch
  `Todo.estimateMinutes`, and decide in the Review slice whether accuracy uses
  the estimate or the planned time. Alternative: forbid resizing once a block
  has started.
- **D4. Resize zone on short blocks.** A 15-minute block is 15 pt tall.
  Proposal: the bottom `min(10 pt, height / 3)` is the resize zone, inside the
  block; the rest moves. Alternative: Calendar-style selection on touch (a
  long-press lifts the block and shows a grab handle with a 44 pt target that
  can extend past the edge), at the cost of a selection state.
- **D5. Live reflow.** Proposal: other blocks stay put during the drag and
  columns re-lay out on drop. Alternative: reflow live as the dragged block
  crosses others.
- **D6. Touch gesture implementation.** Proposal: SwiftUI sequenced long-press
  then drag first, verified on the iOS 26 simulator, with the UIKit recognizer
  as a planned fallback. Alternative: go straight to
  `UIGestureRecognizerRepresentable`.
- **D7. Lift and time feedback values** (shadow, fill, pill): design review.
- **D8. Auto-scroll at the viewport edge while dragging.** Proposal: out of this
  slice; a long move takes two drags. Add a TODO. Alternative: build it now.
- **D9. Undo for a mis-drag** (⌘Z on Mac, shake on iPhone). Proposal: out of
  this slice (ticking has no undo either); dragging back is the undo. Add a
  TODO for app-wide undo through `ModelContext.undoManager`.

## Tests

`BlockDragTests`
- move: small delta stays put; 7 min rounds down, 8 min rounds up; negative delta
- move: clamps at the range start and at `end ≤ bounds.upperBound`; a block
  longer than the range starts at the lower bound
- move: off-grid start 9:10 + 3 min → 9:15 (D1)
- resize: snaps the end; never below 15 minutes; clamps at the range end
- resize: off-grid start 9:10 shrunk all the way → 15 minutes (end 9:25)
- steps: earlier/later go to the next grid line strictly before/after; no-op at
  the bounds; lengthen/shorten likewise
- bounds never exceed `0..<1440`

`TodayBlocksTests`
- `isReschedulable`: open timed yes; done, anytime, moved/backlog/dropped no
- `move`/`resize` change the block and return true; unchanged values or a done
  block return false and change nothing
- `resize` leaves `todo.estimateMinutes` untouched
- a moved block stays in `Block.timeline(on:from:)` in its new order

`TimelineTests`
- `minutes(forHeight:)` inverts `height(forMinutes:)` at 60 and at a scaled
  `pointsPerHour`

## Verification

- `xcodegen generate`, then `xcodebuild test` on macOS with
  `CODE_SIGNING_ALLOWED=NO` and on an iOS simulator.
- Previews: a new "Drag" preview in `TodayView` with a short, a long, a missed
  and a done block, to try the gestures in the canvas.
- Running app with `-seedToday`:
  - iOS 26 simulator: long-press then drag moves and resizes; a plain swipe
    over a block still scrolls; a tap on the checkbox still ticks; the
    timeline doesn't scroll during a drag; a minute tick mid-drag doesn't
    reset it.
  - Mac: drag moves; the bottom edge shows the resize cursor and resizes; a
    click on the checkbox still ticks.
  - VoiceOver: the four actions appear and announce new times.
  - Relaunch: the moved and resized blocks persist.

## Done when

- Both TODOs are ticked in `docs/TODOS.md`, with follow-ups for anything the
  reviews defer.
- Tests above pass on macOS and iOS.
- Manual checks above pass on the iOS simulator and the Mac.
