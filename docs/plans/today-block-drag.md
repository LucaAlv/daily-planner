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
views. It snaps to the shared `TimeGrid.step` (`Support/TimeGrid.swift`), the
grid estimates also step along, rather than keeping its own constant:

```swift
static let minimumMinutes = TimeGrid.step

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

---

# Eng review (/gstack-plan-eng-review, 2026-10-31)

Target: `docs/plans/today-block-drag.md` (this file; the plan above is the original, unchanged). Report file: this file.

## Scope Challenge

### Premise table

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | Tests compile only Models and Support | `project.yml` DailyPlannerTests sources `DailyPlannerTests`, `DailyPlanner/Models`, `DailyPlanner/Support` | true |
| P2 | Fill and content are separate layers; the fill has no hit testing | `Views/DayTimeline.swift:174-180` `BlockFill(...)` … `.allowsHitTesting(false)`; `:187-193` `BlockContent(...)` | true |
| P3 | `TimelineView(.everyMinute)` wraps `DayTimeline` | `Views/TodayView.swift:21` `TimelineView(.everyMinute) { _ in` | true |
| P4 | The hour range is re-derived from the blocks on every body pass | `Views/TodayView.swift:20` `.widened(toFit: blocks.compactMap(\.minuteSpan))` | true |
| P5 | `.pointerStyle(.frameResize(position:))` is macOS 15+, iOS unavailable | MacOSX26.2 SDK SwiftUI swiftinterface: `@available(macOS 15.0, visionOS 2.0, *)` `@available(iOS, unavailable)` on `func pointerStyle` | true |
| P6 | `@State` below `TimelineView` survives a minute tick | `Views/DayTimeline.swift:48-52` (`position`, `scrolledDay` already live there and persist across ticks; scroll-to-now runs once per day) | true (relied on by shipped code) |
| P7 | The checkbox is a `Button` over the leading 44 pt, full height | `Views/BlockView.swift:125-132`, `Views/TimelineStyle.swift:37` | true |
| P8 | Nothing creates off-grid starts today | `Support/DebugSeed.swift:34` `anchor = … / 15 * 15`, sample offsets are multiples of 15; previews start on the grid (`TodayView.swift:118-182`) | true |
| P9 | A moved block re-sorts by start | `Models/Block.swift:107` `.sorted { ($0.startMinute ?? 0, …` | true |
| P10 | "a cancelled gesture is handled by a reset in the gesture's end/cancel path" (plan, Drag state) | SwiftUI `Gesture` has `onEnded`/`onChanged`/`updating` only; `onEnded` doesn't fire on cancel, only `@GestureState` resets | false (finding S1) |
| P11 | The transient drag state can sit in `TimelineContent` and still disable scrolling | `ScrollView` is in `TimelineScroller` (`Views/DayTimeline.swift:86`), a parent of `TimelineContent` | needs an upward channel (finding S2) |

unverified=0

### Reality rows

- premise-table: finding, 11 premises, 1 false (P10 → S1), 1 needs a mechanism (P11 → S2), unverified=0. `Views/DayTimeline.swift:86`
- already-done: pass. `git fetch origin main`; tip 6b2b28a. `git log origin/main --grep drag --grep resize` hits only a748b20, whose body mentions drag in a comment (`Views/DayTimeline.swift:202-203`), no gesture code. `Views/BlockView.swift:1-152` has no gesture.
- surface-check: pass. APIs checked: `pointerStyle` (P5); the rest are iOS 13–17 / macOS 10.15–14 APIs below the targets. Commands: `xcodegen generate`, `xcodebuild test … CODE_SIGNING_ALLOWED=NO` (learning `macos-test-needs-unsigned`). `project.yml:7-10`
- binding-decisions: pass. `gstack-decision-search --scope branch` returned nothing. The previous slice's approved decisions this plan must keep: explicit save after writes (prior R2), GeometryReader block layer (prior R7), true heights (design D14), widened range (design D6), `nonisolated` Support types (learning). The plan keeps all five. `docs/plans/today-timeline-blocks.md:690-706`
- numbers: pass. 60 pt/hour [measured: `Support/TimelineGeometry.swift:12`]; 15-minute block = 15 pt at default size [derived]; 44 pt checkbox [measured: `Views/TimelineStyle.swift:37`]; 0.3 s long press, 3 pt Mac minimum distance, 10 pt resize zone [estimated, design review].
- deferred-asks: pass, no linked issue (`gh issue list` failed under the sandbox with a TLS error; the previous review found none). Deferred TODO items are under "Not in this slice".
- pr-count: pass, one PR (no `.gstack/ship-policy.json`).

REALITY: premise-table finding 11 premises, P10 false, P11 needs mechanism, unverified=0 Views/DayTimeline.swift:86
REALITY: already-done pass no drag code on origin/main 6b2b28a Views/BlockView.swift:1
REALITY: surface-check pass pointerStyle macOS 15 verified in SDK project.yml:7
REALITY: binding-decisions pass prior R2/R7/D6/D14 kept docs/plans/today-timeline-blocks.md:690
REALITY: numbers pass 60pt/h measured, rest estimated Support/TimelineGeometry.swift:12
REALITY: deferred-asks pass no linked issue docs/plans/today-block-drag.md:16
REALITY: pr-count pass one PR docs/plans/today-block-drag.md:1

### Search check

Aside not checked separately; WebSearch used (results already cited in the plan's own "Search check").
- [Layer 1] Long-press then drag, with `scrollDisabled` set once the hold is recognised, is the reported working pattern for draggable items in a `ScrollView` (Apple forums 767722, 760035).
- [Layer 1] iOS 18 made content gestures block scrolling more often; iOS 26 betas changed simultaneous-gesture behaviour again (794212); simulator and device differ (760035). The plan's D6 spike-then-fallback addresses this.
- [Layer 1] `UIGestureRecognizerRepresentable` (iOS 18) with `UILongPressGestureRecognizer` is the UIKit-native way to coexist with a scroll view's pan; UIKit calendar views (JZCalendarWeekView) use a long press to move events.

### Complexity

11 files (BlockDrag, TimelineGeometry, Block, DayTimeline, BlockView, TimelineStyle, TodayView, BlockDragTests, TodayBlocksTests, TimelineTests, TODOS.md), 2 new types (`BlockDrag`, `DragPreview`). Gate tripped (8+ files and 2 new types).

### Scope record

feature answers: none proposed (no cuts; both TODOs are the slice, the rest is already deferred); structure: A Original arrangement (D2, plan-tune auto-decide 2026-10-31); accepted scope: the plan as written, 11 files, 2 new types; pending remedies: R1–R6 below.
D1 (office-hours offer): B skip, plan-tune auto-decide.

### Findings

1. S1 [P1] (confidence: 9/10) plan "Drag state": "`@State` rather than `@GestureState` … a cancelled gesture is handled by a reset in the gesture's end/cancel path." SwiftUI gestures expose `onChanged`, `onEnded` and `updating`; `onEnded` never fires on cancellation (an interrupted touch, a system alert, the scroll view taking the touch), so a `@State` preview would stay stuck on screen with a lifted block and scrolling disabled. Reviewer: Claude (eng review). **Correction, no behaviour change:** keep the preview in `@GestureState` (it resets on end *and* cancel), and in `onEnded` recompute the snapped result from the gesture's final value (`DragGesture.Value.translation`) through the same `BlockDrag` functions, then call `onMove`/`onResize`. Because `.updating($preview)` must be in the view that owns the `@GestureState`, the gestures are attached in `TimelineContent`'s `ForEach` (on `BlockContent` and on a resize-handle overlay placed from the same frame), not inside `BlockContent`. `BlockContent` stays presentational and takes the preview times and an `isLifted` flag as inputs.
2. S2 [P2] (confidence: 8/10) `Views/DayTimeline.swift:86` `ScrollView(.vertical) {` lives in `TimelineScroller`, while the plan puts drag state in `TimelineContent`. Reviewer: Claude (eng review). **Necessary implementation of the planned behaviour, no question:** `TimelineContent` takes `@Binding var isDragging: Bool`, set from `.onChange(of: preview != nil)`; `TimelineScroller` owns `@State isDragging` and applies `.scrollDisabled(isDragging)`. The "Now" toolbar button and scroll-to-now are unaffected.

Dispositions (Scope Challenge): S1 accepted as a correction (mechanism only); S2 accepted as necessary implementation. Scope Challenge result: scope accepted as-is.

## Decision ledger

### R1: Snap to the grid or snap the delta (plan D1)
Finding: S3, P2, confidence 8/10, plan "Snapping and clamping" + D1, reviewer Claude (eng review)
Plan baseline: original proposal (grid: round the new start or end to the nearest 15-minute line).
Runtime evidence: no off-grid starts exist today (P8, `Support/DebugSeed.swift:34`).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 snap rule | proposal: grid | grid: new start/end rounded to nearest 15-minute line; accessibility steps go to the next line strictly before/after | delta: translation rounded to a multiple of 15 and added, so 9:10 stays off-grid (9:25, 9:40) |
| R2–R6 | pending | pending | pending |

Question D3:
D3 — When you drag a block, should it snap to the 15-minute lines, or move in 15-minute steps from where it was?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: Say a block starts at 9:10. Grid snapping lands it on 9:15 or 9:30, lined up with the hour grid, like Calendar. Delta snapping moves it to 9:25 or 9:40, keeping its odd offset forever. Today nothing creates off-grid blocks, so the two only differ for future imports or edits.
Stakes if we pick wrong: odd times that never line up with the grid, or a block jumping a few minutes on a tiny drag.
Recommendation: A because the spec says "snaps to 15 minutes" and grid alignment is what Calendar users expect.
Completeness: A=9/10, B=8/10
Pros / cons:
A) Snap to the grid (recommended)
  ✅ Dropped blocks line up with the hour lines, which reads cleanly in the overlap columns
  ✅ Matches the spec wording and Calendar's day view, so there's nothing new to learn
  ❌ An off-grid block jumps to the nearest line on its first drag, even a small one
B) Snap the delta
  ✅ A block keeps its exact minutes offset, so a deliberate 9:10 stays a :10 time
  ❌ Off-grid times persist forever and never line up with other blocks or the grid
Net: grid alignment versus preserving odd offsets that don't exist yet.
Header: Snap rule
Options:
A) Snap to the grid (recommended)
BlockDrag rounds the new start (move) or end (resize) to the nearest 15-minute line; accessibility steps go to the next line strictly before/after. Tested with an off-grid 9:10 start. Effort included in plan.
B) Snap the delta
BlockDrag rounds the translation to a multiple of 15 minutes and adds it, so off-grid times keep their offset. Tested with 9:10. Effort human ~15min / CC ~2min.

State: approved
Actual answer: A) Snap to the grid (recommended). D3 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: BlockDrag rounds the new start (move) or end (resize) to the nearest 15-minute line; accessibility steps go to the next line strictly before/after; tested with an off-grid 9:10 start.
History: none

### R2: Which blocks can be moved and resized (plan D2)
Finding: S4, P2, confidence 8/10, plan "Model" `isReschedulable` + D2, reviewer Claude (eng review)
Plan baseline: original proposal (open blocks: upcoming, current, missed; done locked).
Runtime evidence: `Views/BlockView.swift:4-23` `BlockState` has upcoming/current/missed/done; `Models/Block.swift:44` `isOpen` checks the raw outcome; reviewed outcomes never reach the timeline (`Models/Block.swift:101-107`).
Comparison grid:

| Choice | Current | A | B | C |
| --- | --- | --- | --- | --- |
| R1 snap rule | approved: grid (D3) | grid | grid | grid |
| R2 draggable blocks | proposal: open | open (upcoming, current, missed) draggable; done locked; tests both ways | upcoming only; current and missed locked | all shown blocks including done |
| R3–R6 | pending | pending | pending | pending |

Question D4:
D4 — Which blocks on Today can be dragged: all open ones, only upcoming ones, or done ones too?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: The most common reason to drag is "I missed this at 10, do it at 3 instead", which is a missed block. Done blocks record what happened, so moving them rewrites history the evening review reads. Locking only upcoming blocks would be safest for stats but blocks that main use case.
Stakes if we pick wrong: either you can't push a missed task to later, or the record of a finished day gets edited by accident.
Recommendation: A because moving missed blocks is the main use, and done blocks are the record.
Completeness: A=9/10, B=6/10, C=7/10
Pros / cons:
A) Open blocks, done locked (recommended)
  ✅ Missed and current blocks can be pushed later, which is the everyday rescheduling move
  ✅ Done blocks keep their slot, so the day's record stays as it happened for the review
  ❌ To fix a done block's time you'd untick it first, then drag, then tick again
B) Upcoming only
  ✅ The past part of the day can never be edited by a stray drag, keeping stats pristine
  ❌ A missed block can't be moved later, which is the main reason to drag on Today at all
C) Everything, including done
  ✅ One rule for all blocks, so nothing feels mysteriously stuck on the timeline
  ❌ A stray drag on a done block silently rewrites the record the evening review reads
Net: everyday rescheduling with a protected record versus maximum safety or maximum freedom.
Header: Draggable
Options:
A) Open blocks, done locked (recommended)
`Block.isReschedulable` = open and timed; upcoming, current and missed get gestures and accessibility actions; done blocks get none. `move`/`resize` return false for a done block. Tested both ways. Effort included in plan.
B) Upcoming only
`isReschedulable(nowMinute:)` = open, timed and start after now; current and missed blocks get no gestures. Tested. Effort human ~20min / CC ~3min.
C) Everything, including done
Done blocks are draggable too; `move`/`resize` accept any timed block shown on Today. Tested. Effort human ~10min / CC ~2min.

State: approved
Actual answer: A) Open blocks, done locked (recommended). D4 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `Block.isReschedulable` = open and timed; upcoming, current and missed get gestures and accessibility actions; done blocks get none; `move`/`resize` return false for a done block; tested both ways.
History: none

### R3: Resizing and the planned-vs-actual record (plan D3)
Finding: S5, P2, confidence 8/10, plan "Model" + D3, reviewer Claude (eng review)
Plan baseline: original proposal (resize writes `plannedMinutes` on any reschedulable block; `Todo.estimateMinutes` untouched; accuracy basis decided in the Review slice).
Runtime evidence: `Models/Block.swift:22` `var plannedMinutes: Int = 30`; SPEC data model `plannedMinutes: Int = 30 // copied from the estimate, adjustable`; SPEC Day summary "estimate accuracy for the day"; no Review code exists yet (`Views/PlaceholderViews.swift`).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 snap rule | approved: grid (D3) | grid | grid |
| R2 draggable blocks | approved: open, done locked (D4) | open, done locked | open, done locked |
| R3 resize on started blocks | proposal: allowed | allowed on every open block; writes `plannedMinutes` only, never `estimateMinutes`; TODO under Review: "decide whether estimate accuracy compares actual time with `Todo.estimateMinutes` or `Block.plannedMinutes` (Today resizes change the latter)" | resize allowed only before the block starts (upcoming); current and missed can still move but not resize |
| R4–R6 | pending | pending | pending |

Question D5:
D5 — Can you resize a block that has already started or been missed?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: Resizing changes the block's planned length. The evening review compares planned with actual time to judge your estimates. If you stretch a running block because it's taking longer, the day will look like you estimated perfectly. The task's own estimate is never touched either way, so Review can still compare against it.
Stakes if we pick wrong: estimate stats that look better than reality, or a block you can't lengthen when your day changes.
Recommendation: A because the spec calls planned time "adjustable", and the honest number (the task's estimate) survives for Review to use.
Completeness: A=9/10, B=7/10
Pros / cons:
A) Allow, decide stats in Review (recommended)
  ✅ Every open block resizes the same way, so there's no hidden rule about when the edge stops working
  ✅ `Todo.estimateMinutes` is never written, so Review can still measure against the original guess
  ❌ Review must pick its accuracy basis knowingly; until then `plannedMinutes` can be inflated
B) Only before the block starts
  ✅ Planned time freezes once a block starts, so planned-vs-actual can't be gamed by stretching
  ❌ A missed block can be moved but not resized, which feels arbitrary when replanning the afternoon
Net: one consistent edit rule now versus freezing the plan the moment a block starts.
Header: Resize rule
Options:
A) Allow, decide stats in Review (recommended)
Resize works on every reschedulable block and writes `plannedMinutes` only (tested: `estimateMinutes` unchanged). Add a TODO under Review: decide whether estimate accuracy uses `Todo.estimateMinutes` or `Block.plannedMinutes`. Effort included in plan.
B) Only before the block starts
Resize handle and resize actions only on upcoming blocks; current and missed keep move only. `canResize(nowMinute:)` tested. Effort human ~30min / CC ~4min.

State: approved
Actual answer: A) Allow, decide stats in Review (recommended). D5 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Resize works on every reschedulable block and writes `plannedMinutes` only (tested: `estimateMinutes` unchanged); add a TODO under Review: decide whether estimate accuracy uses `Todo.estimateMinutes` or `Block.plannedMinutes`.
History: none

### R4: Touch gesture mechanism (plan D6)
Finding: S6, P1, confidence 7/10, plan "Gestures" + D6, reviewer Claude (eng review)
Plan baseline: original proposal (SwiftUI `LongPressGesture(0.3).sequenced(before: DragGesture(minimumDistance: 0))` + `scrollDisabled`; UIKit recognizer as fallback; no ordering stated).
Runtime evidence: unknown on iOS 26. Forum reports: content gestures blocking scroll on iOS 18 (760035, 811434), iOS 26 beta changes (794212), simulator ≠ device (760035). `project.yml:7` `IPHONEOS_DEPLOYMENT_TARGET: "26.0"`.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 snap rule | approved: grid (D3) | grid | grid |
| R2 draggable blocks | approved: open, done locked (D4) | open, done locked | open, done locked |
| R3 resize rule | approved: allowed, stats in Review (D5) | allowed | allowed |
| R4 touch mechanism | proposal: SwiftUI first, fallback unordered | SwiftUI sequenced long-press → drag with `@GestureState` (S1); built and checked **first** as task T1 (a spike on the iOS 26 simulator via long-press-then-drag and a plain swipe over a block) before the visuals; if the swipe no longer scrolls or the drag never starts, switch to a `UILongPressGestureRecognizer` via `UIGestureRecognizerRepresentable` that maps `.began/.changed/.ended/.cancelled` onto the same preview and commit path | `UIGestureRecognizerRepresentable` + `UILongPressGestureRecognizer` on iOS from the start (explicit `.cancelled` handling, `@State` preview cleared on cancel); SwiftUI `DragGesture` on Mac |
| R5–R6 | pending | pending | pending |

Question D6:
D6 — On iPhone and iPad, should dragging use SwiftUI's own gestures (checked first, with a UIKit fallback), or UIKit's long-press recognizer from the start?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: Blocks sit inside a scrolling timeline, and a drag on a block must not stop the timeline from scrolling. SwiftUI's long-press-then-drag is simple and works the same on Mac, but forum reports say it broke scrolling in some iOS 18 and iOS 26 builds. UIKit's long-press recognizer is what Calendar-style apps use and plays well with scrolling, but it's more code and iOS-only. Option A builds the SwiftUI version first and tests exactly that risk before anything else depends on it.
Stakes if we pick wrong: a timeline that won't scroll when your finger starts on a block, found only after the visuals are built.
Recommendation: A because the spike is cheap and settles the risk first, and SwiftUI keeps one gesture path for iOS and Mac.
Completeness: A=9/10, B=8/10
Pros / cons:
A) SwiftUI first, spike it (recommended)
  ✅ One gesture code path for iOS and Mac, with automatic reset on cancel through @GestureState
  ✅ The scroll risk is tested on the simulator in the first task, before visuals depend on it
  ❌ If the spike fails, part of T1 is redone with the UIKit recognizer (about 30 minutes)
B) UIKit recognizer from the start
  ✅ Uses the recognizer UIKit calendars rely on, so coexistence with scrolling is the known path
  ❌ Two gesture implementations (UIKit on iOS, SwiftUI on Mac) and manual cancel handling to keep in sync
Net: one simple path with an early check versus the known-safe path with twice the gesture code.
Header: Touch gesture
Options:
A) SwiftUI first, spike it (recommended)
SwiftUI sequenced long-press → drag with @GestureState, built as task T1 and checked on the iOS 26 simulator (long-press-then-drag moves; a plain swipe over a block scrolls) before visuals. On failure, switch iOS to UILongPressGestureRecognizer via UIGestureRecognizerRepresentable feeding the same preview/commit path. Effort human ~2h / CC ~15min (+~30min CC on fallback).
B) UIKit recognizer from the start
UIGestureRecognizerRepresentable + UILongPressGestureRecognizer on iOS with explicit .cancelled handling; SwiftUI DragGesture on Mac; both feed the same preview/commit path. Effort human ~4h / CC ~30min.

State: approved
Actual answer: A) SwiftUI first, spike it (recommended). D6 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: SwiftUI sequenced long-press → drag with @GestureState, built as task T1 and checked on the iOS 26 simulator (long-press-then-drag moves; a plain swipe over a block scrolls) before visuals; on failure, iOS switches to UILongPressGestureRecognizer via UIGestureRecognizerRepresentable feeding the same preview/commit path.
History: none

### R5: Auto-scroll at the viewport edge (plan D8)
Finding: S7, P2, confidence 8/10, plan D8, reviewer Claude (eng review)
Plan baseline: original proposal (out of this slice; TODO).
Runtime evidence: content height 18 h × 60 pt = 1080 pt at default size [derived: `Support/TimelineHours.swift` default 6–24, `Support/TimelineGeometry.swift:12`]; an iPhone viewport shows roughly 600–700 pt [estimated], so a morning-to-evening move doesn't fit in one drag. `scrollDisabled` (S2) holds the scroll still during a drag.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1–R4 | approved (D3–D6) | unchanged | unchanged |
| R5 edge auto-scroll | proposal: out | out of this slice; long moves take two drags; TODO under "2. Today": "Auto-scroll the timeline while dragging a block near the top or bottom edge" | in: while dragging within 44 pt of the visible top/bottom, a timer scrolls `ScrollPosition` ~ 1 pt/frame scaled by depth, and the preview's minute is recomputed from finger position + scroll offset |
| R6 | pending | pending | pending |

Question D7:
D7 — Should the timeline scroll by itself when you drag a block to the top or bottom edge?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: The whole day is taller than the screen. Without auto-scroll, moving a 9:00 block to 18:00 means dropping it near the bottom, scrolling, and dragging again. Auto-scroll is what Calendar does, but it means mixing a timer, the scroll position and the finger position, which is the fiddliest part of drag on iOS.
Stakes if we pick wrong: long moves feel clunky for now, or this slice doubles in risk for a less common move.
Recommendation: A because most moves on Today are a few hours, and the TODO keeps the long move visible.
Completeness: A=7/10, B=10/10
Pros / cons:
A) Later, add a TODO (recommended)
  ✅ Keeps this slice to the core gesture, which already carries the scroll-conflict risk
  ✅ Two short drags still get any block anywhere, so nothing is impossible, just slower
  ❌ Long moves across the day need a drop, a scroll and a second drag until the TODO ships
B) Build it now
  ✅ One continuous drag reaches any time of day, matching Calendar exactly
  ❌ Adds a timer-driven scroll loop that interacts with scrollDisabled and the preview math
Net: a smaller, safer slice versus a smoother long move.
Header: Edge scroll
Options:
A) Later, add a TODO (recommended)
No auto-scroll in this slice. Add under "2. Today": "Auto-scroll the timeline while dragging a block near the top or bottom edge". Effort none.
B) Build it now
While dragging within 44 pt of the visible top/bottom, a timer scrolls ScrollPosition proportional to depth and the preview minute is recomputed from finger location plus scroll offset. Manual test on simulator and Mac. Effort human ~4h / CC ~30min.

State: approved
Actual answer: A) Later, add a TODO (recommended). D7 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: No auto-scroll in this slice; add under "2. Today": "Auto-scroll the timeline while dragging a block near the top or bottom edge".
History: none

### R6: Undo for a mis-drag (plan D9)
Finding: S8, P3, confidence 8/10, plan D9, reviewer Claude (eng review)
Plan baseline: original proposal (out of this slice; dragging back is the undo; TODO for app-wide undo).
Runtime evidence: `DailyPlannerApp.swift` builds `ModelContainer(for: schema, configurations: config)` with no undo manager; ticking has no undo today (`Views/TodayView.swift:38-53`).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1–R5 | approved (D3–D7) | unchanged | unchanged |
| R6 undo | proposal: out | out; dragging back undoes a move; TODO under "Device & input": "App-wide undo (⌘Z, shake) through ModelContext.undoManager for ticks, moves and resizes" | in: `container.mainContext.undoManager = UndoManager()` (or the window's), commits grouped per drop, ⌘Z on Mac and shake on iOS undo moves, resizes and ticks |

Question D8:
D8 — Should a mis-drag be undoable with ⌘Z (and shake on iPhone) in this slice?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: If you drop a block in the wrong place, you can drag it back, since nothing else changes. Proper undo would also cover ticks, and it means wiring SwiftData's undo manager app-wide, which touches the app setup, not just Today. It's a cross-cutting feature better done once for every edit.
Stakes if we pick wrong: a mis-drop costs one more drag, or a cross-cutting change slips into a gesture PR.
Recommendation: A because a move is reversible by hand, and undo deserves one app-wide pass.
Completeness: A=7/10, B=9/10
Pros / cons:
A) Later, add a TODO (recommended)
  ✅ Keeps the app's container setup unchanged in a PR that's about gestures on Today
  ✅ Every mis-drag is reversible by dragging back, since moves never touch other blocks
  ❌ No ⌘Z on Mac for a while, which Mac users reach for out of habit after a mistake
B) Wire undo now
  ✅ ⌘Z and shake work right away for drags, resizes and ticks, matching platform habits
  ❌ Touches app-level setup and grouping for every edit, widening a gesture slice into app plumbing
Net: a focused slice versus platform undo a bit sooner.
Header: Undo
Options:
A) Later, add a TODO (recommended)
No undo manager in this slice. Add under "Device & input": "App-wide undo (⌘Z, shake) through ModelContext.undoManager for ticks, moves and resizes". Effort none.
B) Wire undo now
Give the main context an UndoManager, group each drop/tick as one undo step, and check ⌘Z on Mac and shake on iOS. Effort human ~2h / CC ~15min.

State: approved
Actual answer: A) Later, add a TODO (recommended). D8 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: No undo manager in this slice; add under "Device & input": "App-wide undo (⌘Z, shake) through ModelContext.undoManager for ticks, moves and resizes".
History: none

## Section 1: Architecture

1. A1 [P2] (confidence: 9/10) plan "Data flow" diagram and "Drag state" text still show `@State dragPreview` and gestures inside `BlockContent`, which S1/S2 changed. Reviewer: Claude (eng review). **Doc correction, no question:** the amended plan below carries the corrected diagram.
2. A2 [P2] (confidence: 7/10) plan "Drag state": "If the dragged block disappears from `blocks` mid-drag (midnight, sync), the preview is dropped and nothing is written." The `onEnded` closure captures the `Block` from the `ForEach`; if sync deletes it mid-drag, reading or writing its properties touches a deleted SwiftData model. Reviewer: Claude (eng review). **Necessary implementation of the planned behaviour, no question:** `onEnded` first checks `blocks.contains { $0 === block }` (identity, no property access) and `block.isReschedulable`, then commits; otherwise it does nothing (the `@GestureState` preview resets by itself).

Realistic failure per new path: drag → drop → save throws: logged, the move stays in memory (same as ticking, prior R2); visible on screen, lost on relaunch. Covered by the shared `commit` path.

No security surface: local store, no network, no new permissions.

Dispositions (Section 1): A1 accepted (doc correction); A2 accepted (necessary implementation).

## Section 2: Code quality

1. C1 [P3] (confidence: 7/10) plan "Model": `move(toStartMinute:)` / `resize(toMinutes:)` "returns false (and changes nothing) when it's unchanged or the block isn't reschedulable." The day-bounds rule (no crossing midnight, at least one minute) lives only in `BlockDrag`, so any other caller (the future Plan Tomorrow drop, a bug in the accessibility path) could write a block that ends past 24:00. Reviewer: Claude (eng review). Choice R7 below.
2. Shared `commit` in `TodayView` for toggle, move and resize: three proposed callers in one file (`Views/TodayView.swift:38-53` existing `toggle` + two planned), same save-and-log contract, ~10 lines saved and one save path to keep right. Accepted as planned; no extraction beyond that file.

### R7: Day-bounds guard in the model
Finding: C1, P3, confidence 7/10, plan "Model", reviewer Claude (eng review)
Plan baseline: original proposal (model rejects unchanged or non-reschedulable; bounds only in `BlockDrag`).
Runtime evidence: `Models/Block.swift:51-53` `endMinute` already clamps duration to ≥ 1 for drawing; no write-side bound exists today (no writer exists).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1–R6 | approved (D3–D8) | unchanged | unchanged |
| R7 model guard | proposal: none | `move` rejects a start outside `0...(1440 - max(plannedMinutes, 1))`; `resize` rejects minutes `< 1` or an end past 1440; both return false and change nothing; tested | no guard in the model; `BlockDrag` is the only producer of values |

Question D9:
D9 — Should the Block model itself refuse a move or resize that would cross midnight?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: The drag math already keeps blocks inside the day. But Plan Tomorrow will soon write blocks too, and the model is the last line of defence. A two-line check in the model means no caller can ever save a block that ends at 25:00.
Stakes if we pick wrong: a future caller writes a block past midnight that the timeline clips and the review miscounts.
Recommendation: A because it's a tiny guard at the one place every writer goes through.
Completeness: A=10/10, B=8/10
Pros / cons:
A) Guard in the model (recommended)
  ✅ Every future writer (Plan Tomorrow, review, accessibility) inherits the no-midnight rule for free
  ✅ Two short checks with two test rows, so the cost is minutes and the rule is explicit
  ❌ The bounds rule exists in two places (BlockDrag clamps, the model rejects), which must agree
B) BlockDrag only
  ✅ One place holds the bounds logic, so there's nothing to keep in sync
  ❌ Nothing stops a later caller from writing an out-of-day block straight into the model
Net: a cheap invariant at the data layer versus one source of truth for now.
Header: Model guard
Options:
A) Guard in the model (recommended)
`move` rejects starts outside 0...(1440 - max(plannedMinutes, 1)); `resize` rejects minutes < 1 or an end past 1440; both return false and change nothing. Two TodayBlocksTests rows. Effort human ~15min / CC ~2min.
B) BlockDrag only
No model-side bounds; BlockDrag stays the only clamp. Effort none.

State: approved
Actual answer: A) Guard in the model (recommended). D9 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `move` rejects starts outside 0...(1440 - max(plannedMinutes, 1)); `resize` rejects minutes < 1 or an end past 1440; both return false and change nothing; two TodayBlocksTests rows.
History: none

Dispositions (Section 2): C1 accepted (R7, D9); shared `commit` accepted as planned.

## Section 3: Test review

Framework: Swift Testing (`import Testing`, `@Test`, `#expect`) in the hostless `DailyPlannerTests` target (`DailyPlannerTests/TimelineTests.swift:1-3`, `project.yml`). No CLAUDE.md testing section; command from the learning `macos-test-needs-unsigned`.

```
CODE PATHS                                              USER FLOWS
[+] Support/BlockDrag.swift (new)                       [+] Move a block (iOS: hold, drag; Mac: drag)
  ├── movedStart                                          ├── [GAP→manual] lift, 15-min steps, drop, persists
  │   ├── [PLANNED ★★★] round to grid, ±delta             ├── [GAP→manual] plain swipe over a block scrolls (R4 spike)
  │   ├── [PLANNED ★★★] clamp at range start/end          ├── [GAP→manual] gesture cancelled → preview resets (S1)
  │   ├── [PLANNED ★★★] block longer than range           └── [GAP→manual] minute tick mid-drag keeps the drag
  │   └── [PLANNED ★★★] off-grid 9:10 (R1)               [+] Resize a block
  ├── resizedMinutes                                      ├── [GAP→manual] bottom zone resizes, body moves
  │   ├── [PLANNED ★★★] snap end, min 15, clamp end       └── [GAP→manual] Mac resize cursor on the edge
  │   ├── [PLANNED ★★★] off-grid start shrinks to 15     [+] Checkbox still ticks (regression)
  │   └── [ADD] from a 0-minute block → 15                 └── [GAP→manual] tap/click on checkbox ticks, no drag
  └── steppedStart / steppedMinutes                      [+] VoiceOver
      └── [PLANNED ★★★] next line strictly before/after;   └── [GAP→manual] four actions, new times announced
          no-op at bounds                                 [+] Error states
[+] Support/TimelineGeometry.minutes(forHeight:)            └── save throws → logged, kept in memory (no UI; as tick)
  └── [PLANNED ★★] inverse at 60 and scaled pt/h
[+] Models/Block.swift
  ├── isReschedulable  [PLANNED ★★★] open timed / done / anytime / reviewed
  ├── move             [PLANNED ★★★] changes + true; unchanged/done → false
  │                    [ADD R7] start past 1440 - minutes → false, unchanged
  └── resize           [PLANNED ★★★] changes + true; estimateMinutes untouched (R3)
                       [ADD R7] minutes < 1 or end past 1440 → false
[+] Views (TimelineContent gestures, BlockContent, TodayView.commit)
  └── hostless target can't compile Views → previews + manual checks below

COVERAGE (unit-testable paths): 13/13 planned or added  |  User flows: 0/9 automated, 9 manual
QUALITY: ★★★ planned for all Support/Model paths  |  GAPS: 9 manual-only (views)
```

Additions (required proof of approved behaviour, no question):
- `BlockDragTests`: row "resize from a 0-minute block gives 15". Value: protects=minimum duration applies to corrupt blocks; fails_when=the min-15 clamp uses the old duration instead of the start; why_new=no planned row starts below 15; seam=none; no_claim=view gesture wiring.
- `TodayBlocksTests`: R7 rows (move past day end, resize < 1 / past 1440 return false and leave the block unchanged). Value: protects=no block is saved across midnight; fails_when=the model guard is removed; why_new=BlockDrag tests don't exercise the model; seam=none; no_claim=callers other than Today.
- Verification gains: "cancel a drag mid-way (pull down Control Center / Notification Center on the simulator) → block returns, timeline scrolls again" (S1); "tap the checkbox of a reschedulable block → ticks, no lift" (regression on `Views/BlockView.swift:125-132`).

REGRESSION RULE: ticking is existing behaviour at risk (the checkbox `Button` now sits inside a view with move gestures). Contract carried from the previous slice's approved tick behaviour (prior R4/D7: tap toggles; done haptic on iOS; focus stays): preserved unchanged; covered by the manual checkbox check above, since views are outside the hostless target. No intended change.

Tests made obsolete by this plan: none.

Dispositions (Section 3): additions accepted as required proof of R1, R3, R7 and S1.

## Section 4: Performance

No issues found. During a drag, `@GestureState` changes re-evaluate only `TimelineContent`: `placements(width:)` re-runs `BlockLayout.columns` (sort + one pass, O(n log n)) over today's blocks, n ≈ 5–20 [estimated], per gesture update. `Block.timeline` and `widened(toFit:)` in `TodayView` don't re-run because nothing is written until drop. One SwiftData save per drop.

## Outside voice

Codex: unavailable (the sandbox blocked its app-server init: "failed to initialize in-process app-server client: Operation not permitted"). Native fallback: Claude Plan subagent (opus), completed in 294 s within the five-minute timer. Source: in-host.

Findings and dispositions (checked against the code where they cite it):

| # | Sev | Finding | Evidence checked | Disposition |
| --- | --- | --- | --- | --- |
| O-H1 | High | Spike go/no-go judged on the simulator only; touch slop and contact size differ on a device | plan Search check cites 760035 (sim ≠ device) | choice R8 |
| O-H2 | High | The UIKit fallback can't drive `@GestureState` | `UIGestureRecognizerRepresentable` updates state from its action handler, not a SwiftUI `Gesture` | **correction:** render from `gesturePreview ?? recognizerPreview`; `gesturePreview` is `@GestureState` (SwiftUI path), `recognizerPreview` is `@State` set by the recognizer and reset on `.ended/.cancelled/.failed`. Both feed the same commit function |
| O-H3 | High | Touch resize target (plan D4) undecided; bottom zone overlaps the checkbox corner | `Views/BlockView.swift:125-132` checkbox full height over the leading 44 pt | routed to /plan-design-review (plan D4 was left for it); design must also set the checkbox-vs-resize priority in the bottom-leading corner |
| O-M1 | Med | Block body isn't hittable | `Views/BlockView.swift:100-124` no background or `contentShape`; `Views/DayTimeline.swift:179` fill `.allowsHitTesting(false)` | **correction:** `.contentShape(TimelineStyle.shape)` on `BlockContent`; part of the R4 spike so the swipe-scrolls check covers it |
| O-M2 | Med | Drag coordinate space unspecified; `.offset` moves the gesture's own frame on each snap | `Views/DayTimeline.swift:187-193` content is offset; `:202-204` named "timeline" space exists for this | **correction:** `DragGesture(minimumDistance:coordinateSpace: .named("timeline"))` |
| O-M3 | Med | Lifted block can't draw above other blocks' text with two layers | `Views/DayTimeline.swift:174-193` | **correction:** while dragging, the dragged block's fill is hidden and its `BlockContent` stays in the `ForEach` at opacity 0 (keeps the gesture alive); a combined fill + content "ghost" at the preview frame is the last child of the ZStack |
| O-M4 | Med | On drop the range can shrink and shift the grid under the scroll offset; bounds depend on other blocks | `Views/TodayView.swift:20`, `Support/TimelineHours.swift:51-59` | choice R9 (scroll jump); bounds = drawn range stays as planned and is documented as intended until a Settings UI exists |
| O-M5 | Med | `scrollDisabled` may engage after the scroll pan claims the touch | plan S2 via `.onChange` | **correction:** the preview is set when the long press is recognised (`.second(true, nil)`, zero delta); lift haptic fires at the same moment |
| O-M6 | Med | Plan Tomorrow / anytime strip need cross-container drag that this mechanism can't do | `Support/DebugSeed.swift:34`, TODOS "Remove the -seedToday…" | acknowledged: in-timeline move/resize uses gestures; cross-container drags (backlog → timeline, strip ↔ timeline) will use system drag and drop in their own slices. `onMove`/`onResize` are the shared commit API, not a shared mechanism. No change here |
| O-L1 | Low | A long press without movement can rewrite an off-grid or out-of-range block | R1 grid rule | **correction:** zero translation commits nothing; BlockDragTests rows for 9:10 + 0 and a clamped block + 0 |
| O-L2 | Low | `Placement.minutes` is the clipped span | `Views/DayTimeline.swift:161,236-238` | **correction:** BlockDrag always gets `block.startMinute`/`block.plannedMinutes` |
| O-L3 | Low | Preview keyed by UUID, which CloudKit can duplicate | `Views/DayTimeline.swift:219-220` | **correction:** key by `ObjectIdentifier(block)` |
| O-L4 | Low | `.disabled` would disable the checkbox; `if` would change identity on tick | `Views/BlockView.swift:125-137` | **correction:** `.gesture(g, including: block.isReschedulable ? .all : .subviews)` |
| O-L5 | Low | Drop animation text still describes `@State`; save on no-op | plan "Drag state" | **correction:** `@GestureState(resetTransaction: Transaction(animation: TimelineStyle.dropAnimation))`; `commit` skips the save when `move`/`resize` returns false |
| O-L6 | Low | Model comment contradicts in-day moves | `Models/Block.swift:4-5` "Rescheduling creates a new block instead of editing the old one" | **correction:** scope the comment to moving to another day (review); moving within the day edits the block |

Cross-model tension: the outside voice agrees with S1 (gesture state must reset on cancel) and A2 (identity checks). It disagrees with the R4 verification depth (H1) and adds hit-testing, coordinate-space and layering gaps (M1–M3) that the eng review missed.

### R8: Where the gesture spike is verified (O-H1)
Finding: O-H1, High, confidence 7/10, R4 accepted scope, reviewer Claude subagent (outside voice)
Plan baseline: R4 approved (D6): spike "checked on the iOS 26 simulator".
Runtime evidence: forum 760035 reports a tap-then-drag sequence blocking scroll on a device but not in the simulator; the simulator drives touches from the mouse. Device install needs signing; memory `macos-tests-unsigned` notes no paid dev team yet, but free personal-team provisioning can install on the user's own device [unverified here].
Comparison grid:

| Choice | Current | A | B | C |
| --- | --- | --- | --- | --- |
| R4 mechanism | approved: SwiftUI first, spike, UIKit fallback (D6) | unchanged | unchanged | unchanged |
| R8 spike verification | simulator only | simulator first; the go/no-go also requires a physical iPhone run (free provisioning), done by the user since I can't drive a device | simulator only; add a TODO to re-check on a device once the Developer account exists | Policy: investigate first, bounded to checking whether free provisioning builds and installs here (≤ 15 min); verification depth stays pending |

Question D10:
D10 — Should the drag-versus-scroll spike also be checked on a real iPhone before it counts as passed?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: The riskiest part of this slice is whether a finger on a block still scrolls the timeline. The simulator fakes touches with the mouse, so it can't reproduce a finger's tiny wobble, which is exactly what decides a long press against a scroll. Forum reports show cases that pass on the simulator and fail on a phone. A device run needs you to install a build with free provisioning; I can't drive a real phone.
Stakes if we pick wrong: the drag ships, then turns out to block scrolling on your actual phone.
Recommendation: A because the device is the only place the spike's question has a real answer.
Completeness: A=10/10, B=7/10, C=8/10
Pros / cons:
A) Simulator + your iPhone (recommended)
  ✅ The go/no-go uses real fingers, so the scroll-versus-drag answer holds on the phone you use
  ✅ Free personal-team provisioning is enough; no paid Developer account is needed
  ❌ Needs you to build to your phone once mid-implementation, and that step isn't automated
B) Simulator only, TODO for device
  ✅ Fully automated: I can run and judge the spike myself with the simulator tools
  ❌ A pass can be a false pass, found only when you first use the app on your phone
C) Check provisioning first
  ✅ Confirms in ≤ 15 minutes that a device build actually works here before committing to it
  ❌ Defers the decision; the verification depth stays open until you answer again
Net: a trustworthy gate with one manual step versus a fully automated but possibly misleading one.
Header: Spike check
Options:
A) Simulator + your iPhone (recommended)
The R4 spike passes only when long-press-then-drag moves and a plain swipe over a block scrolls on both the iOS 26 simulator and your iPhone (free provisioning; you run the device step). Effort human ~15min / CC ~5min.
B) Simulator only, TODO for device
Spike judged on the simulator; add under "Device & input": "Re-check block drag versus scrolling on a physical iPhone". Effort none now.
C) Check provisioning first
Spend ≤ 15 min checking that a free-provisioning device build installs from this machine; R8 stays pending until then. Effort human ~15min / CC ~5min.

State: approved
Actual answer: B) Simulator only, TODO for device. D10 answered by the user on 2026-10-31.
Accepted scope: Spike judged on the iOS 26 simulator; add under "Device & input": "Re-check block drag versus scrolling on a physical iPhone".
History: none

### R9: Grid jump when the hour range shrinks on drop (O-M4)
Finding: O-M4, Medium, confidence 7/10, `Views/TodayView.swift:20`, reviewer Claude subagent (outside voice)
Plan baseline: original proposal (no handling; bounds = drawn range).
Runtime evidence: `Support/TimelineHours.swift:51-59` widens the range to fit blocks; with the default 6–24 and no Settings UI (`Support/TimelineHours.swift:15-16`), a shrink only happens when the last block before 6:00 is moved to 6:00 or later [derived]. The scroll offset stays fixed while the content above it loses ≥ 60 pt.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1–R8 | approved (D3–D10) | unchanged | unchanged |
| R9 range shrink on drop | unhandled | accept: rare (only blocks before the Settings start), documented in `DayTimeline`; no code | compensate: `TimelineScroller` watches `hours.start` and shifts `ScrollPosition` by Δstart × pointsPerHour in the same transaction, so the dropped block stays under the finger; manual check with a 5:00 block |

Question D11:
D11 — When a drop shrinks the timeline's hour range, should the scroll position compensate so the grid doesn't jump?
Project/branch/task: claude/today-todos-planning-f32d7e, drag to move and resize blocks on Today.
ELI10: The timeline grows to show any block outside your normal hours. If you drag the only 5:00 block to 7:00, the 5–6 hour disappears on drop and everything shifts up an hour under your finger. With the default 6–24 range this only happens for blocks before 6:00, and there's no Settings screen yet to change the range.
Stakes if we pick wrong: a one-time visual jump in a rare case, or extra scroll code to maintain.
Recommendation: A because the case needs a block before 6:00, which nothing creates yet, and the fix touches the fiddly scroll code.
Completeness: A=7/10, B=10/10
Pros / cons:
A) Accept, document it (recommended)
  ✅ No new scroll logic in a slice that already changes how scrolling and dragging interact
  ✅ Only reachable with a block before the Settings start, which no UI can create today
  ❌ In that rare case the grid jumps by an hour or more after the drop, which looks broken
B) Compensate the scroll
  ✅ The dropped block stays put on screen even when the range shrinks, in every case
  ❌ Adds a scroll-offset adjustment tied to range changes that must stay in sync with the drawing
Net: leave a rare jump versus more scroll bookkeeping.
Header: Range shrink
Options:
A) Accept, document it (recommended)
No code; a comment in TimelineScroller notes that a drop can shrink the widened range and jump the grid, revisited with the Settings UI. Effort none.
B) Compensate the scroll
TimelineScroller watches hours.start and shifts ScrollPosition by Δstart × pointsPerHour in the same transaction; manual check with a 5:00 block moved to 7:00. Effort human ~1h / CC ~10min.

State: approved
Actual answer: A) Accept, document it (recommended). D11 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: No code; a comment in TimelineScroller notes that a drop can shrink the widened range and jump the grid, revisited with the Settings UI.
History: none

### TODOS.md proposals

Each comes from an approved ledger answer, so no separate TODO question was asked:
- R3/D5 → under "3. Review" Day summary: "Decide whether estimate accuracy compares actual time with `Todo.estimateMinutes` or `Block.plannedMinutes` (Today resizes change the latter)".
- R5/D7 → under "2. Today": "Auto-scroll the timeline while dragging a block near the top or bottom edge".
- R6/D8 → under "Device & input": "App-wide undo (⌘Z, shake) through ModelContext.undoManager for ticks, moves and resizes".
- R8/D10 → under "Device & input": "Re-check block drag versus scrolling on a physical iPhone".

Approval readiness: PASS. Checked R1 (D3 auto), R2 (D4 auto), R3 (D5 auto), R4 (D6 auto), R5 (D7 auto), R6 (D8 auto), R7 (D9 auto), R8 (D10 user), R9 (D11 auto). Corrections S1, S2, A1, A2, O-H2, O-M1–M3, O-M5, O-L1–L6 are mechanisms or proofs of approved behaviour (no new behaviour). Plan D4 (resize zone, plus the checkbox corner from O-H3), D5 (live reflow) and D7 (lift/pill values) are left to /plan-design-review.

## Amended plan (what to implement)

The plan above plus these approved changes:

1. **Snapping:** grid rule (R1). Zero translation commits nothing (O-L1). BlockDrag always gets `block.startMinute`/`block.plannedMinutes`, never the clipped placement span (O-L2).
2. **Who can drag:** open timed blocks; done blocks are locked (R2). Gestures are gated with `.gesture(g, including: block.isReschedulable ? .all : .subviews)`, so the checkbox keeps working on done blocks (O-L4).
3. **Resize:** allowed on every reschedulable block; writes `plannedMinutes` only (R3).
4. **Model guard:** `move` rejects starts outside `0...(1440 - max(plannedMinutes, 1))`; `resize` rejects minutes < 1 or an end past 1440 (R7). The `Block` header comment is scoped to moving to another day (O-L6).
5. **Gesture state:**
   - The preview is a `@GestureState` keyed by `ObjectIdentifier(block)` (S1, O-L3), with `resetTransaction` set to `TimelineStyle.dropAnimation` (O-L5). It is set when the long press is recognised, at zero delta, which also triggers the lift haptic (O-M5).
   - `onEnded` recomputes the result from the final translation. It commits only if the block is still in `blocks` (by identity) and still reschedulable (A2). `commit` skips the save when `move`/`resize` returns false (O-L5).
6. **Gesture attachment:** gestures are attached in `TimelineContent`'s `ForEach` (S1). `DragGesture` uses `coordinateSpace: .named("timeline")` (O-M2). `BlockContent` gets `.contentShape(TimelineStyle.shape)` (O-M1).
7. **Scroll lock:** `TimelineContent` binds `isDragging` up to `TimelineScroller`, which applies `.scrollDisabled(isDragging)` (S2).
8. **Drawing while dragging:** the dragged block's fill is hidden and its content goes to opacity 0, staying in the `ForEach` so its gesture keeps running. A combined fill-plus-content ghost at the preview frame is drawn last in the ZStack (O-M3).
9. **Touch mechanism:** SwiftUI first, spiked first as T1 on the iOS 26 simulator (R4, R8). If the spike fails, the iOS fallback recognizer writes a `@State recognizerPreview`, reset on `.ended/.cancelled/.failed`. Views render `gesturePreview ?? recognizerPreview`, and both feed the same commit (O-H2). (As built, each platform reads only its own preview through a computed `preview`; see T1's ship review.)
10. **Range shrink on drop:** accepted and documented with a comment in `TimelineScroller` (R9).
11. **TODOS.md:** tick the two items and add the four TODOs above.

Corrected data flow:

```
 BlockContent (in TimelineContent's ForEach; contentShape; gesture masked by isReschedulable)
   │ iOS: LongPress(0.3) ─► recognised: preview = (id, kind, start, minutes) at zero delta ─► lift haptic
   │      .sequenced(DragGesture(coordinateSpace: .named("timeline")))
   │ Mac: DragGesture(minimumDistance: 3, coordinateSpace: .named("timeline"))
   ▼ .updating($gesturePreview)                       (fallback: UIKit recognizer ─► @State recognizerPreview)
 translation.height ─► TimelineGeometry.minutes(forHeight:) ─► BlockDrag.movedStart / resizedMinutes (grid, clamp)
   │                                                     │
   ▼                                                     ▼
 preview = gesturePreview ?? recognizerPreview      onEnded(final value):
   ├─► isDragging binding ─► TimelineScroller           zero translation → nothing
   │     .scrollDisabled(isDragging)                    block still in blocks (===) && isReschedulable?
   ├─► placements: stored columns; dragged block           └─► onMove / onResize ─► TodayView.commit
   │     fill hidden, content opacity 0                          block.move/resize (model guard R7)
   └─► ghost (fill + content) at preview frame, last             └─ true → withAnimation + save (logged)
       in ZStack; gutter pill if too short for times              false → no save
 cancel (any cause) ─► @GestureState resets with dropAnimation, scroll re-enabled
```

Files (11): as in "Files", with gesture wiring in `Views/DayTimeline.swift` rather than `Views/BlockView.swift`; `BlockView.swift` gains `contentShape`, preview-time inputs and the accessibility actions.

## NOT in scope

- Edge auto-scroll while dragging: R5, a TODO; two drags reach any time.
- Undo (⌘Z, shake): R6, a TODO, app-wide.
- Device verification of the spike: R8, a TODO.
- Scroll compensation when the range shrinks on drop: R9, documented.
- Cross-container drag (backlog → timeline, strip ↔ timeline): system drag and drop in the Plan Tomorrow and Anytime slices (O-M6).
- Anytime strip, tap-to-open, EventKit, cross-day moves: listed under "Not in this slice".

## What already exists

- `TimelineGeometry.height(forMinutes:)` / `y(forMinute:)`: reused; `minutes(forHeight:)` is their inverse. `Support/TimelineGeometry.swift:28-30`
- The named "timeline" coordinate space, kept for drag locations: reused (O-M2). `Views/DayTimeline.swift:202-204`
- `BlockLayout.columns`: reused unchanged for stored placements. `Support/BlockLayout.swift`
- The `TodayView.toggle` save-and-log path: becomes the shared `commit`. `Views/TodayView.swift:38-53`
- The `-seedToday` debug seed: the manual verification path. `Support/DebugSeed.swift`
- `.sensoryFeedback` pattern for iOS haptics: reused for lift and snap. `Views/BlockView.swift:142-151`

## Failure modes

| Path | Realistic failure | Test | Handling | User sees |
| --- | --- | --- | --- | --- |
| Long-press inside ScrollView | swipe over a block no longer scrolls (iOS 26) | R4 spike on simulator; device TODO (R8) | UIKit fallback (O-H2) | scrolls normally |
| Drag cancelled (alert, Control Center) | preview stuck, scroll disabled | manual cancel check | `@GestureState` reset (S1) | block returns, scroll works |
| Block deleted by sync mid-drag | write to a deleted model | none (rare; no sync yet) | identity check before commit (A2) | block vanishes, nothing written |
| Drop → save throws | move lost on relaunch | none (view) | logged, kept in memory | moved now, silently lost after relaunch |
| Drop shrinks range | grid jumps ≥ 60 pt | none | documented (R9) | a jump in a case no UI reaches |
| Out-of-day write by another caller | block past 24:00 | R7 model rows | model guard | nothing written |

Critical gaps: 0. The save failure is silent but handled with a log, on a local-only store (same as ticking, prior R2).

## Worktree parallelization strategy

| Step | Modules touched | Depends on |
| --- | --- | --- |
| T1 gesture spike | Views/ | — |
| T2 snapping math + tests | Support/, DailyPlannerTests/ | — |
| T3 model + tests | Models/, DailyPlannerTests/ | — |
| T4 drag visuals, commit, accessibility | Views/ | T1, T2, T3, design review |
| T5 TODOS.md | docs/ | — |

- Lane A: T2 → T3 (they share DailyPlannerTests/).
- Lane B: T1 (Views/ only).
- Launch A and B, merge both, then T4 and T5.
- Conflict flags: T1 and T4 both edit `Views/DayTimeline.swift` and `Views/BlockView.swift`, so they run sequentially. The whole change is about 500 lines, so one sequential session is also fine.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [x] **T1 (P1, human: ~2h / CC: ~15min)** — Views — Spike the long-press/drag gesture inside the timeline ScrollView
  - Surfaced by: R4 (D6), R8 (D10), S1, S2, O-M1, O-M2, O-M5, O-L4
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift
  - Verify: iOS 26 simulator with `-seedToday`: long-press-then-drag lifts and moves a block; a plain swipe starting on a block scrolls; the checkbox still ticks; cancelling mid-drag resets. Mac: a drag moves a block. On failure, switch iOS to the UIKit recognizer (O-H2).
  - **Spike verdict (2026-10-31, iOS 26 simulator): fallback needed and applied.** The SwiftUI `LongPressGesture(0.3).sequenced(before: DragGesture)` lifted and moved blocks, but a swipe starting on an open block never scrolled the timeline (a swipe on a done block, whose gesture is masked, did). iOS now uses `BlockHoldDrag`, a `UILongPressGestureRecognizer` via `UIGestureRecognizerRepresentable`, writing `@State recognizerPreview`; the Mac keeps `DragGesture(minimumDistance: 3)` in `@GestureState gesturePreview`; each platform reads only its own preview, through a computed `preview` (the ship review below dropped the original `gesturePreview ?? recognizerPreview`). On iOS, done blocks are gated with the recognizer's `isEnabled` rather than `including:`.
  - Also needed: SwiftUI's checkbox `Button` beat the parent recognizer outright (a hold on the checkbox ticked and never lifted). `BlockHoldDrag`'s delegate makes recognizers on its own view (SwiftUI's, the Button's among them) wait for the hold to fail (`shouldBeRequiredToFailBy`); the scroll view's pan is on another view and unaffected.
  - Passed on the simulator: hold-then-drag lifts and moves in 15-minute steps with the grid locked; fast and slow swipes starting on a block scroll; release resets (nothing written); a drag held across a minute tick stays lifted; cancel (proxy: Settings brought forward mid-drag, recognizer reports `.cancelled`) resets the block and scrolling works again; done blocks don't lift. T1 snaps the translation (delta), not the grid; T2 brings grid snapping.
  - Status: every iOS check passed. Mac: builds and tests pass, but the drag and checkbox click weren't driven (no computer use in that session). Ticked at the user's call without the Mac hand check; recheck the Mac drag and checkbox click during T4's manual verification.
  - Code review follow-up: A2 assumed the preview "resets by itself", which holds only for the Mac's `@GestureState`. If a block leaves `blocks` mid-drag, its recognizer goes with it and may never report `.cancelled`, leaving `recognizerPreview` set and the timeline unscrollable. `TimelineContent` now clears `recognizerPreview` when its block leaves `blocks`. Builds for iOS and macOS; not driven on the simulator. T4's commit path still needs A2's identity check.
  - Ship review (/ship, 2026-10-31): each platform now keeps only its own preview (`recognizerPreview` on iOS, `gesturePreview` on the Mac, both read as `preview`), and the leave-`blocks` cleanup is iOS-only. One block lifts at a time on iOS: `updateRecognizerPreview` turns down a hold that begins while another block is lifted, and `BlockHoldDrag`'s coordinator (`isLifting`) keeps a turned-down recognizer silent until it ends, so a second finger can't take over or clear the lift. The 15-minute step is `TimelineContent.snapMinutes` until T2. Re-driven on an iOS 26 simulator: hold-then-drag lifts by whole hours, swipes starting on open and done blocks scroll, a quick checkbox tap ticks, and hold-and-release on the checkbox doesn't tick. A two-finger hold wasn't driven.
- [x] **T2 (P1, human: ~2h / CC: ~10min)** — Support — `BlockDrag` grid snapping, clamping and accessibility steps; `TimelineGeometry.minutes(forHeight:)`
  - Surfaced by: R1 (D3), O-L1, O-L2, Section 3 additions
  - Files: DailyPlanner/Support/BlockDrag.swift, DailyPlanner/Support/TimelineGeometry.swift, DailyPlannerTests/BlockDragTests.swift, DailyPlannerTests/TimelineTests.swift
  - Replace T1's interim `TimelineContent.snapMinutes` and `snappedMinutes(forHeight:pointsPerHour:)` in DayTimeline.swift with `BlockDrag`, so the step lives in one place.
  - Verify: `xcodegen generate`, then `xcodebuild test -scheme DailyPlanner -destination platform=macOS CODE_SIGNING_ALLOWED=NO`
  - Status (2026-11-01): built as planned. `DragPreview` now carries the snapped `startMinute` instead of a delta, so the drag already lands on grid lines and stops at the drawn hour range; both platforms go through `TimelineContent.movedStart`, which passes `block.startMinute`/`plannedMinutes` and `geometry.hours` as the bounds. `BlockDrag` snaps with `TimeGrid` (#13) and has no step constant of its own. macOS tests pass (140); the iOS Simulator build succeeds. The drag wasn't driven on the simulator or the Mac.
  - Decisions made while building: a move clamped at the range end sits flush with it, even when that start is off the grid (a 50-minute block stops at 23:10). The range end wins over the 15-minute minimum (a block at 23:50 stays 10 minutes long). An accessibility step never moves against its direction: on a block clipped at midnight, "later" and "longer" do nothing, so the view can omit them. A duration below one minute counts as one when clamping a move, to match R7's `max(plannedMinutes, 1)`.
  - Carried to T4: O-L1's zero-delta rule is exact (`deltaMinutes == 0`). The simulator's mouse releases at exactly 0 pt, but a finger rarely does, so under the grid rule an off-grid block that's held and released with a little jitter would snap and be written, against design D14. T4's commit needs a movement threshold (for example, no commit unless the translation passed a few points) before calling `move`/`resize`.
- [x] **T3 (P1, human: ~1h / CC: ~10min)** — Models — `isReschedulable`, `move`, `resize` with the day-bounds guard; scope the header comment
  - Surfaced by: R2 (D4), R3 (D5), R7 (D9), O-L6
  - Files: DailyPlanner/Models/Block.swift, DailyPlannerTests/TodayBlocksTests.swift
  - Verify: the same test command; R7 rows leave the block unchanged; `estimateMinutes` untouched
  - Status (2026-11-01): built as planned. `Block.isReschedulable`, `move(toStartMinute:)` and `resize(toMinutes:)` sit next to `markDone`/`reopen`, and the header comment now limits "creates a new block" to rescheduling to another day. R7's guard is written as `start >= 0 && start + max(plannedMinutes, 1) <= 1440` instead of building the `0...(1440 - …)` range, which would trap on a corrupt block longer than the day; such a block can't be moved. `DayTimeline`'s private `isMovable` (the same rule) is replaced by `isReschedulable`. Nothing calls `move`/`resize` yet; T4's commit does. macOS tests pass (152); the iOS Simulator build succeeds.
- [x] **T4 (P1, human: ~4h / CC: ~30min)** — Views — Preview rendering (ghost layer), `resetTransaction`, shared `commit`, resize zone, Mac pointer style, haptics, accessibility actions, gutter pill, R9 comment
  - Surfaced by: O-M3, O-L5, A2, R9 (D11), plan "Feedback while dragging" and "Accessibility", plus the design review's resize zone, reflow and visual values
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift, DailyPlanner/Views/TimelineStyle.swift, DailyPlanner/Views/TodayView.swift
  - Verify: the manual checks in "Verification" plus the test plan artifact's edge cases; relaunch persists moves and resizes
  - Mac recheck carried from T1 (ship review, red team): a drag that starts on the checkbox column moves the block, a drag on a block narrower than `titleMinWidth` (all checkbox `Button`) moves it, and a click on the checkbox still ticks. The Mac's `DragGesture` has no equivalent of the iOS delegate, so the child `Button` may win; if it does, try `.simultaneousGesture` on macOS and recheck the click.
  - Carried from the T1 ship review: `BlockHoldDrag` reports one `nil` for ended, cancelled and failed, so the commit can't tell a drop from a cancel or see the final translation. Report them apart (for example began / moved / ended(translation) / cancelled) and commit only on the lifting recognizer's ended. Also, since one block lifts at a time, a `recognizerPreview` left set by a recognizer that vanished without reporting its end (its block still in `blocks` but no longer placed, e.g. outside the hour range) turns every other hold down and keeps scrolling off; clear the slot when its block leaves the placed, movable set, not just `blocks`.
  - Carried from the second T1 ship review (2026-11-01): skip equal preview writes (`if recognizerPreview != new`, and the same on the Mac's `.updating`), since every touch sample now re-runs `TimelineContent.body` although the snapped step changes only every 15 minutes. Name the 0.3 s hold and the Mac's 3 pt drag threshold in `TimelineStyle`. The lift rules (one block at a time, reset on end, cancel and removal) are untested because they live in the view; pull them into Support with tests when the commit path lands. The Mac drag and checkbox click were again not driven.
  - Status (2026-11-01): built. Ticked once the user reported the Mac and VoiceOver checks done (see "Mac and VoiceOver" below).
    - Lift rules moved to Support as `BlockLift` (tested): one block at a time, a drop only on change, release when the block leaves the placed movable set, and a 3 pt movement threshold before the preview leaves the stored times. The threshold closes T2's carried jitter case (D14). `BlockLift.Kind.at` picks move or resize from the press point.
    - `BlockHoldDrag` reports began / changed / ended / cancelled. Both platforms feed one `@State lift`; the Mac's `@GestureState isMacDragging` only clears it on cancel, and `onEnded` rebuilds the drop with `BlockLift.drop` if the clear ran first, so the order of the two doesn't matter. Equal preview writes are skipped. The 0.3 s hold and the Mac's 3 pt threshold are named in `TimelineStyle`.
    - Drawing as in the design spec (D3–D9, D11, D12). The dropped block skips animation through a per-view `.transaction` keyed on `droppedID`, so only the neighbours' reflow animates. `TodayView.commit` serves tick, move and resize; tick keeps its animation and Reduce Motion choice.
    - Passed on the iPhone 17 Pro simulator (iOS 26.2) with `-seedToday`: hold-then-drag moves in 15-minute steps and drops; the bottom zone resizes; the ghost shows the faded origin, live state colour, shadow and accent pill (move: start edge; resize: end edge with the grabber); a missed block dropped where it is still past stays grey; with the drop and ghost animations slowed to 2 s, no frame shows the dropped block at its origin while the neighbours slide to their new columns; a hold released in place changes nothing; a quick checkbox tap ticks; a swipe starting on a block scrolls; moves, resizes and ticks survive a relaunch.
    - Mac and VoiceOver: computer use wasn't available in this session, so the user ran them by hand and reported them done: drag with the grab pointer, the bottom-edge resize pointer and resize, a checkbox click that ticks, the T1 carry-overs (a drag from the checkbox column and on a block narrower than `titleMinWidth`), and VoiceOver's actions in order with announcements.
    - Not checked: Haptics can't be felt on the simulator. A cancel mid-drag (Control Center) and Reduce Motion weren't re-driven. The off-grid jitter case is covered by `BlockLiftTests` only, since the simulator releases at exactly 0 pt.
    - Also not checked: accessibility1 text size for the ghost, and a minute tick mid-drag (T1 checked it on the old preview state; T4 replaced that state model). Dark mode passed: the ghost's stroke, shadow and grabber show on black.
    - Open observation: one resize, started right after switching the simulator to dark mode, wasn't saved (the ghost faded back as on a cancel). Repeating the same gesture three times saved every time. Likely the appearance change interrupting the recognizer; recheck if it shows up again.
    - Ship fix: `droppedID` (which keeps the dropped block from animating) is cleared at the start of every other write through the timeline (tick and the VoiceOver steps), so a later tick on a dropped block animates again. Clearing it on a timer could race the drop's render.
- [x] **T5 (P2, human: ~10min / CC: ~2min)** — Docs — Tick the two TODOs and add the four approved TODOs
  - Surfaced by: R3, R5, R6, R8
  - Files: docs/TODOS.md
  - Verify: diff shows two items ticked and four added
  - Done (2026-11-01): the four TODOs went in with T4's docs commit; the two drag items are ticked after the user's Mac and VoiceOver checks.

Effort ratios assumed: features ~30x, tests ~50x, spike/research ~8x.

### Unresolved decisions

None from the eng review. Routed to /plan-design-review, which runs next: plan D4 (resize zone on short blocks, plus the checkbox corner priority from O-H3), plan D5 (live reflow), plan D7 (lift/pill values).

### Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY: phase=eng rows=7/7 missing=none unverified=0 verdict=complete`), 0 unverified premises
- Architecture Review: 2 issues found (A1, A2)
- Code Quality Review: 1 issue found (C1 → R7)
- Test Review: diagram produced, 2 gaps identified (unit rows added); 9 view flows covered by manual checks
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 4 items, all from approved ledger answers
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (3 plan decisions routed to the design review)
- Outside voice: codex unavailable (sandbox blocked app-server init); native Claude subagent fallback completed, 15 findings (3 High, 6 Medium, 6 Low): 12 corrections, 2 choices (R8, R9), 1 routed to design (O-H3), 1 acknowledged (O-M6)
- Parallelization: 2 lanes, 2 parallel / 3 sequential
- Lake Score: 1/9 (D9 only picked a 10/10 option; D3–D8, D10, D11 picked a 7–9/10 option)

---

# Design review (/plan-design-review, 2026-10-31)

Target: `docs/plans/today-block-drag.md` (the original plan plus the eng "Amended plan"). Build from the eng **Amended plan** plus the **Design spec (approved)** below. Where they disagree, the design spec wins for visuals and feedback, and the eng amendments win for mechanism. Design questions are numbered D1–D17 here, separately from the eng D1–D11; the summary says "design D…" for them.

System audit: there is no DESIGN.md, deliberately (TODOS: create it once Backlog and Plan have UI). `Views/TimelineStyle.swift` and the previous slice's approved design spec (`docs/plans/today-timeline-blocks.md`, design D1–D17) serve as the design system. UI scope: Today timeline drag interactions on iPhone, iPad and Mac. Mockups: the designer binary is installed, but generation failed with "No OpenAI API key found", so this review is text-only (run `$D setup` to enable mockups).

Step 0: initial impression 5/10. The interaction model and zones were named, but the visual and touch decisions were open (plan D4, D5, D7). Focus: all 7 passes (design D1, auto). Outside voices: yes (design D2, auto). Codex was not run because the sandbox blocked its app-server earlier this session. A Claude design subagent (opus) completed with 2 Critical, 5 High and 11 Medium findings, all folded into the passes below.

## Design spec (approved, what to implement)

All values live in `Views/TimelineStyle.swift` (prior design D13).

| Element | Spec | Decision |
| --- | --- | --- |
| Time readout | During every drag, an accent `Capsule` sits in the gutter: `nowLabelFont`, white text, padding h4 v1, trailing-aligned, centred on the moving edge (start for a move, end for a resize). Hour labels within 10 min fade to 0 (`nowLabelClearance`). Near now, the drag pill draws on top and the now pill fades to 0. The ghost's own time row, when its layout shows one, shows the full preview range. White-on-accent contrast is accepted at parity with the now pill | D3 |
| Origin during a move | The original `BlockFill` stays at opacity 0.35 with no content. During a resize the block doesn't detach, so there is no origin placeholder | D4, D12 |
| Drop | The dropped block renders at its new frame from the first frame: its own change is committed with `disablesAnimations`. Only the other blocks' column reflow animates, with `dropAnimation` (`.snappy(duration: 0.2)`). The ghost shadow fades out over 0.15 s | D5 |
| Cancel / no-op drop | The ghost cross-fades out and the origin fades back in over 0.2 s. No fly-back | D5 |
| Pressed (before the 0.3 s hold) | No visual change | D6 |
| Stepping | Each 15-minute snap animates with `.snappy(duration: 0.12)`; under Reduce Motion it jumps | D6 |
| Clamped (range bound, 15-minute minimum) | The ghost stops. No rubber-banding | D6 |
| Done blocks | No lift and no resize. On Mac, the arrow cursor only | D6 |
| Ghost state colour | `BlockState` is computed from the preview span against `nowMinute`. A missed block dragged past now draws as upcoming (current if it spans now); fill and bar follow. It changes only at 15-minute snaps | D8 |
| Neighbours | They stay in their stored columns during the drag. The ghost keeps its stored column x and width, and an opaque ghost may cover a neighbour. Columns re-lay out on drop. The ghost's content may switch layout mid-resize (compact ↔ full) | D9 |
| Lift look | No scale on any platform. Shadow, light: `.black.opacity(0.16)`, radius 6, y 2. Shadow, dark: `.black.opacity(0.45)`, radius 6, y 2, plus a 0.5 pt stroke `.white.opacity(0.12)`. Fill: the target-state fill (D8) plus 0.06 opacity (light) / 0.08 (dark), keeping the opaque `.background` base. The shadow fades in with `.snappy(duration: 0.15)` when the hold is recognised; instant under Reduce Motion. The ghost draws above the now-line (last in the ZStack) | D11 |
| Mode cue | Move: the whole ghost lifts and the faded origin shows. Resize: same shadow, no origin, plus a 24×3 pt `Capsule` grabber in `.secondary`, centred 3 pt above the bottom edge | D12 |
| Resize target | Touch: the bottom 12 pt, only on blocks ≥ 30 pt tall (scaled height). Shorter blocks move only and resize through the accessibility actions. Mac: the bottom `min(6 pt, height / 3)`. Both exclude the leading 44 pt checkbox column. Zone sizes are fixed points (no Dynamic Type scaling) | D13 |
| Checkbox vs hold | A tap or click in the checkbox column toggles done. A long-press anywhere on a reschedulable block, checkbox column included, lifts it. Hold-and-release without movement never toggles and writes nothing | D14 |
| Haptics (iOS only) | Lift: `.impact(weight: .medium)` on recognition. Each step: `.selection`. Arriving at a bound: `.impact(flexibility: .rigid, intensity: 0.5)`, once. Drop: `.impact(weight: .light)`, only when `commit` returns true. Nothing on a cancel or no-op drop | D7 |
| VoiceOver | After each action, post `AccessibilityNotification.Announcement`: "Moved to <start> to <end>" (move) or "Ends at <end>" (resize), in locale short time. Action order: Mark done, Move 15 minutes earlier, Move 15 minutes later, Make 15 minutes longer, Make 15 minutes shorter. Actions that would change nothing are omitted. Focus stays on the block even though its sort priority changes | D15 |
| Mac pointer | Body at rest: arrow. While moving: `.grabActive`. Over the resize zone and while resizing: `.frameResize(position: .bottom)`. Checkbox column and done blocks: arrow. `#if os(macOS)`; `grabActive` verified in the MacOSX26.2 SDK (same `PointerStyle` extension as `frameResize`, macOS 15) | D16 |

### Screen structure during a move (iPhone)

```
┌ Today ─────────────────────────── ┐
│ 13:00 ─────────────────────────── │
│       ▌○ Write weekly review  (missed)
│ 14:00 ░░░░░░░░░░░░░░░░░░░░░░░░░░░ │  faded origin (0.35, no text)        D4
│ (14:10)━━━━━━━━━━━━━━━━━━━━━━━━━━ │  now pill fades if the drag pill is near
│ 15:00 ─────────────────────────── │
│ (15:15)╔══════════════════════╗   │  accent drag pill on the moving edge   D3
│       ║▌○ Draft proposal      ║   │  ghost: shadow, upcoming colour        D8, D11
│ 16:00 ║  15:15 – 16:15        ║▌○ Groceries (stays put, partly covered) D9
│       ╚══════════════════════╝   │
└────────────────────────────────── ┘
Hierarchy: ghost > drag pill > faded origin > grid, neighbours, now-line
```

### Interaction states

| Feature | Idle | Pressed (< 0.3 s) | Lifted / dragging | Clamped | Drop | Cancel | Not draggable |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Move | block as today | no change | ghost + drag pill + faded origin, 0.12 s steps, selection haptic | stops, rigid tap once | lands in place, neighbours reflow, light tap if saved | ghost fades, origin returns | done: nothing happens |
| Resize | grabber hidden | no change | ghost + grabber + pill at the end edge, no origin | stops at 15 min / range end | same as move | same as move | done or < 30 pt tall (touch): no resize zone |
| Checkbox | as today | as today | n/a (a hold lifts instead, D14) | n/a | n/a | n/a | done: toggles back as today |
| VoiceOver | five actions | n/a | n/a | the action is omitted | announcement | n/a | done: Mark not done only |
| Save failure | n/a | n/a | n/a | n/a | logged, change kept in memory (eng R2, prior slice) | n/a | n/a |

### Journey storyboard

| Step | User does | User feels | Plan specifies |
| --- | --- | --- | --- |
| 1 | Opens Today and sees a missed block | aware, not scolded | missed style (prior D10) |
| 2 | Holds the block | "it picked up" | quiet press (D6), lift shadow and haptic (D11, D7) |
| 3 | Drags down | in control, precise | 0.12 s steps with ticks (D6, D7); drag pill shows the start (D3); faded origin (D4) |
| 4 | Crosses the now-line | "it's back on the plan" | ghost turns upcoming blue (D8) |
| 5 | Hits the end of the day | clear limit | stops, one rigid tap (D6, D7) |
| 6 | Lets go | done, trusted | lands in place, neighbours settle, light tap (D5, D7) |
| 7 | Changes their mind mid-drag | safe | release without moving or cancel: nothing saved, origin returns (D5, D14) |

5 seconds: the lift and the drag pill. 5 minutes: drops are exact, and cancels and no-ops are harmless. Long term: the timeline never lies about times (no scale, D11; land in place, D5).

## Design decision log

| # | Pass | Question | Answer | How |
| --- | --- | --- | --- | --- |
| D1 | Step 0 | Focus areas | All 7 passes | auto-decided |
| D2 | Step 0 | Outside design voices | Yes (Claude subagent; Codex blocked by sandbox) | auto-decided |
| D3 | 1 IA | Time readout | Gutter pill on every drag | auto-decided |
| D4 | 1 IA | Origin during move | Faded original fill 0.35 | auto-decided |
| D5 | 2 States | Drop / cancel handoff | Land in place, fade on cancel | auto-decided |
| D6 | 2 States | Pressed, step, clamp, done | Quiet state table | auto-decided |
| D7 | 2 States | Haptic map | Full map | auto-decided |
| D8 | 2 States | Ghost state colour | Live state colour | auto-decided |
| D9 | 2 States | Live reflow (plan D5) | No live reflow | auto-decided |
| D10 | 3 Journey | Long-press discoverability | Convention now, TipKit TODO | auto-decided |
| D11 | 4 Slop | Lift values (plan D7) | Spec'd lift, no scale | auto-decided |
| D12 | 4 Slop | Move vs resize cue | Grabber when resizing | auto-decided |
| D13 | 6 A11y | Touch resize target (plan D4, eng O-H3) | 12 pt zone on 30 pt+ blocks; handles TODO | auto-decided |
| D14 | 6 A11y | Checkbox vs hold | Hold lifts everywhere | auto-decided |
| D15 | 6 A11y | VoiceOver feedback | Announce each change | auto-decided |
| D16 | 6 A11y | Mac pointer | Arrow, grab while moving, resize at edge | auto-decided |
| D17 | 6 A11y | Keyboard move/resize | TODO for later | auto-decided |

All "auto-decided" answers came from the plan-tune adjudicator, which the user delegated to. Each picked the recommended option.

## Design outside voices

`CLAUDE SUBAGENT (design completeness)`, single-model (Codex not run: the sandbox blocked its app-server init earlier this session). Findings and how they landed:
- C1 drop handoff → D5.
- C2 touch resize target → D13.
- H1 time readout → D3.
- H2 checkbox vs hold → D14.
- H3 ghost state → D8.
- H4 lift values → D11.
- H5 mode cue → D12.
- M1 origin → D4.
- M2–M4 step, clamp, press, done → D6.
- M5 drop haptic → D7.
- M6 Mac pointer → D16.
- M7 VoiceOver → D15.
- M8 keyboard → D17.
- M9 discoverability → D10.
- M10 reflow → D9.
- M11 Dynamic Type → folded into D13 (fixed-point zones; the 30 pt threshold uses the scaled height).

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD:
  Check                                    Claude        Codex   Consensus
  1. Product purpose unmistakable?          YES           —       single-model
  2. One strong visual anchor?              NOT SPEC'D → YES after D3, D11
  3. Scannable?                             YES           —       single-model
  4. Each element has one job?              YES           —       single-model
  5. Cards/containers necessary?            YES           —       single-model
  6. Motion improves hierarchy?             NOT SPEC'D → YES after D5, D6
  7. Premium without decorative shadows?    YES (one functional shadow, D11)
  Hard rejections triggered:                none
```

## NOT in scope (design)

- Calendar-style selection handles for finger-resizing 15-minute blocks: D13 TODO.
- One-time TipKit hint for long-press: D10 TODO.
- Keyboard move and resize (⌥↑/⌥↓, ⌥⇧↑/⌥⇧↓): D17 TODO.
- iPad trackpad pointer styles (`pointerStyle` is unavailable on iOS). iPad trackpad users use the touch path (long-click and drag).
- Edge auto-scroll and undo: eng R5/R6 TODOs.
- Mockups: the designer had no OpenAI key. Run `/plan-design-review` again after `$D setup` if visuals are wanted before building.

## What already exists (design)

- The now pill (`NowLine`, `TimelineStyle.nowLabelFont`, `nowLabelClearance`): reused for the drag pill and its label fading. `Views/DayTimeline.swift:245-269`
- `BlockState` and `TimelineStyle.fill`/`bar`: reused for the ghost's live state. `Views/BlockView.swift:4-33`, `Views/TimelineStyle.swift:49-65`
- `BlockFill`'s opaque `.background` base: kept so the ghost covers what it passes over. `Views/BlockView.swift:39-57`
- `doneFeedback` / `.sensoryFeedback` pattern: extended for the haptic map. `Views/BlockView.swift:142-151`
- `tickAnimation` / `reducedTickAnimation`: the model for `dropAnimation` and the Reduce Motion variants. `Views/TimelineStyle.swift:77-79`
- The 44 pt `checkboxHitWidth`: the resize zone excludes it. `Views/TimelineStyle.swift:37`

## TODOS.md updates (design)

These come from approved answers, so no separate TODO question was asked:
- D10 → under "2. Today": "One-time TipKit hint: 'Hold a block to move it. Drag its bottom edge to change its length.' anchored to the first missed block".
- D13 → under "2. Today": "Calendar-style selection handles (44 pt grabber that can extend past the edge) for resizing short blocks on touch".
- D17 → under "Device & input": "⌥↑/⌥↓ move and ⌥⇧↑/⌥⇧↓ resize the focused block via .onKeyPress, using BlockDrag.stepped*".

## Design implementation tasks

These extend the eng tasks; T1 and T4 there gain the specs below.

- [x] **DT1 (P1, human: ~1h / CC: ~10min)** — Views — Add the T1 spike checks for the checkbox rules
  - Surfaced by: D14
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift
  - Verify: simulator: a hold on the checkbox column of a narrow block lifts it; hold-and-release without moving doesn't tick; a quick tap still ticks
  - Passed on the iOS 26 simulator ("Call the bank", the narrow column) once `BlockHoldDrag`'s delegate made the checkbox `Button` wait for the hold to fail (see T1). Without it, a hold on the checkbox ticked and never lifted.
- [x] **DT2 (P1, human: ~3h / CC: ~20min)** — Views — Ghost, drag pill, faded origin, grabber, lift values, live state colour
  - Surfaced by: D3, D4, D8, D11, D12
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift, DailyPlanner/Views/TimelineStyle.swift
  - Verify: the "Drag" preview in light, dark and accessibility1; a missed block turns blue past now; no scale
- [x] **DT3 (P1, human: ~2h / CC: ~15min)** — Views — Drop, cancel and step motion, plus the haptic map
  - Surfaced by: D5, D6, D7, D9
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/TodayView.swift, DailyPlanner/Views/TimelineStyle.swift
  - Verify: drop a block 3 h away; no frame shows it at its origin; cancel fades back; a no-op drop gives no haptic; Reduce Motion jumps
- [x] **DT4 (P1, human: ~1h / CC: ~10min)** — Views — Resize zones per platform, checkbox-column exclusion, Mac pointer styles
  - Surfaced by: D13, D16
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift
  - Verify: touch: no resize on a 15-minute block, a 12 pt zone on a 30-minute block; Mac: resize cursor at the edge, `grabActive` while moving, arrow on the checkbox
- [x] **DT5 (P1, human: ~1h / CC: ~10min)** — Views — VoiceOver actions in order, with announcements
  - Surfaced by: D15
  - Files: DailyPlanner/Views/BlockView.swift, DailyPlanner/Views/TodayView.swift
  - Verify: VoiceOver on the simulator: the five actions in order, the new time spoken after each, focus stays
- [x] **DT6 (P2, human: ~10min / CC: ~2min)** — Docs — Add the three design TODOs
  - Surfaced by: D10, D13, D17
  - Files: docs/TODOS.md
  - Verify: the diff shows the three items
  - Done (2026-11-01) with T4's docs commit.

Effort ratios assumed: features ~30x.

## Design Review Completion Summary

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md (deferred by TODO); TimelineStyle + prior spec; UI scope: Today drag |
  | Step 0               | 5/10 initial; all 7 passes                  |
  | Pass 1  (Info Arch)  | 4/10 → 9/10 after fixes                    |
  | Pass 2  (States)     | 3/10 → 9/10 after fixes                    |
  | Pass 3  (Journey)    | 5/10 → 8/10 after fixes                    |
  | Pass 4  (AI Slop)    | 7/10 → 9/10 after fixes                    |
  | Pass 5  (Design Sys) | 6/10 → 8/10 after fixes                    |
  | Pass 6  (Responsive) | 4/10 → 8/10 after fixes                    |
  | Pass 7  (Decisions)  | 15 resolved, 0 deferred                     |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (6 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 3 items proposed (from approved answers)    |
  | Approved Mockups     | 0 generated (no OpenAI key), 0 approved     |
  | Decisions made       | 15 added to plan (D3–D17)                   |
  | Decisions deferred   | 0                                           |
  | Overall design score | 3/10 → 8/10                                 |
  +====================================================================+
```

Plan is design-complete (every rated pass 8+). What keeps passes below 10: no mockups (Pass 4), no DESIGN.md (Pass 5), and the deferred short-block finger resize, keyboard shortcuts (Pass 6) and discoverability hint (Pass 3). All are tracked as TODOs.

### Unresolved Decisions

None.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | eng outside voice (codex → native Claude subagent); design outside voice (Claude subagent) | Independent 2nd opinion | 2 | codex unavailable (sandbox) both times; native fallbacks completed | eng: 15 findings (3 High); design: 18 findings (2 Critical, 5 High) |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open (PLAN) | 5 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 1 | clean (FULL) | score: 3/10 → 8/10, 15 decisions |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, eng plan-review phase: unavailable (sandbox blocked app-server init). Codex, design phase: not run, same cause. Both native Claude subagents completed (source in-host). Neither counts as outside coverage.
- **VERDICT:** DESIGN CLEARED. Eng review is ISSUES OPEN: 5 mapped issues and no open decisions, so it's ready to implement against T1–T5 and DT1–DT6. eng review required
NO UNRESOLVED DECISIONS
