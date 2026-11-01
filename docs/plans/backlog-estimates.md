# Plan: Estimate buttons and the no-estimate marker

> **Implement from "## Final spec (build from this)" near the end of this file.** Everything else is the original plan and review history.

Branch: `claude/backlog-todos-planning-2ebe19` · Base: `main` @ dde7276 (quick entry shipped in #6)

TODOs (docs/TODOS.md, "1. Backlog (capture)"):
> Duration buttons when adding a task: 15m · 30m · 1h · 2h · custom
> Subtle marker on tasks without an estimate

Spec (docs/SPEC.md, "1. Backlog (capture)"): "Optional duration buttons when
adding a task: **15m · 30m · 1h · 2h · custom**." and "Tasks without an
estimate show a subtle marker." Principle: "Capture must be instant. Adding a
task never requires a date, time or duration."

## Goal

While capturing, the user can optionally tap one of 15m · 30m · 1h · 2h ·
Custom before pressing return; the new `Todo` gets that **estimate**
(`estimateMinutes`). Without a tap, capture works exactly as today and the todo
has no estimate. Every backlog row now shows its estimate on the trailing edge
("30m", "1h 30m"), or a subtle marker when it has none.

Why these two together: the marker only means something once rows show an
estimate, and the buttons are what create one. Task detail + checklist are the
next slice (they pair the same way); drag-to-reorder after that.

A task captured without an estimate keeps its marker until it gets one through
the task detail view (next slice) or the Plan Tomorrow "estimate on drop"
prompt. Nothing in this slice edits an existing todo's estimate.

## Vocabulary

The buttons set the Todo's **estimate** (`estimateMinutes`). A Block's
**planned** duration (`plannedMinutes`) is a different thing (copied from the
estimate later, adjustable per block). The spec says "duration buttons"; code,
tests, accessibility labels and copy say **estimate** so the two don't blur.

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `DailyPlanner/Models` and `DailyPlanner/Support`. Formatting, presets and the
  capture change go there; views are covered by previews and manual checks.
- **One target, macOS 15 + iOS 26.** No iOS-26-only styling (glass button
  styles etc.) without an `#available` guard. Everything below exists on
  macOS 15 / iOS 18 or older.
- **iOS quick entry is a `UITextField` wrapper** (`KeyboardKeepingTextField`)
  that keeps the keyboard up by returning false from `textFieldShouldReturn`.
  It can resign but has no way to become first responder from SwiftUI. Anything
  that takes the keyboard down mid-capture breaks the brain-dump flow, and we
  can't bring it back. This drives decision 4.

## Decisions

1. **Scope:** estimate buttons in quick entry + estimate/marker on backlog
   rows. No editing of existing todos' estimates (detail view slice).

2. **Button row position: always visible, directly above the text field**, in
   the same `.bar` inset (`QuickEntryField` becomes a `VStack` of the row and
   the field). Always visible, not only while a draft exists, so the inset
   doesn't change height under the user's thumb on the first keystroke and the
   option is discoverable. *(Open for design review: show only while editing.)*

3. **Selection semantics: single-select, optional, per task.**
   - Tap a preset: selects it. Tap the selected preset again: clears it (back
     to "no estimate").
   - **Successful capture:** the todo gets the selected estimate, then the
     selection clears. Each task in a brain dump gets its own estimate; a
     sticky selection would silently stamp "1h" on ten tasks.
   - **Blank return** (exit brain-dump mode): selection is kept (nothing was
     captured, so nothing to reset).
   - **Failed save:** draft *and* selection are kept. "Nothing typed is lost"
     covers the estimate too.

4. **Custom: an inline stepper, no popover.** Tapping **Custom** selects it at
   45m (the first value no preset covers) and the chip turns into an inline
   control `[ − 45m + ]` in the same row: −/+ step by 15 minutes (matches the
   timeline's 15-minute snap), range 15m … 12h. Tapping the value deselects
   (like tapping a selected preset) and the chip goes back to "Custom";
   tapping a preset switches to that preset. If the stepper lands on a preset value (30m,
   1h, 2h), it stays a custom value (no jumping highlight).
   Why inline: a popover/sheet on iPhone would almost certainly take the
   keyboard down, and the `UITextField` wrapper can't take it back. Inline
   presents nothing, so focus is never at risk, and it behaves the same on Mac.
   *Fallback if design review prefers a popover:* give
   `KeyboardKeepingTextField` a focus request (a `refocus` counter binding that
   `updateUIView` turns into `becomeFirstResponder()`), bump it on popover
   dismiss, and verify on the simulator with the software keyboard shown.

5. **Buttons never take focus.** The row uses plain SwiftUI `Button`s
   (`.buttonStyle(.bordered)`, `.controlSize(.small)`, selected = `.borderedProminent`
   look via `.tint`). On iOS a `Button` doesn't become first responder, so the
   field keeps the keyboard. On macOS, `.focusable(false)` on the buttons so a
   click doesn't pull focus out of the field. Both are manual checks.

6. **Row overflow:** the row is an `HStack` inside
   `ViewThatFits(in: .horizontal)` with a horizontal `ScrollView` fallback, so
   accessibility text sizes and the expanded custom stepper never clip or wrap
   on a 375 pt iPhone.

7. **Formatting: one short format, hand-rolled, in Support.**
   `EstimateFormat.short(minutes:)` → `"15m"`, `"45m"`, `"1h"`, `"1h 30m"`,
   `"12h 30m"`. Fixed English like the spec's labels, not
   `Duration.UnitsFormatStyle` (locale-dependent output, e.g. German "Min.",
   would not match the button labels). `EstimateFormat.spoken(minutes:)` →
   `"30 minutes"`, `"1 hour 30 minutes"` for VoiceOver (inflected via
   `^[…](inflect: true)` or plain pluralisation; plain is enough for English).
   Written for later callers too: Review's custom step and the capacity bar
   ("6h 30m planned · 9h free").

8. **Presets and limits live with the formatter** (`Support/Estimate.swift`):
   `presets = [15, 30, 60, 120]`, `customDefault = 45`, `step = 15`,
   `range = 15...720`. Review's actual-time buttons will reuse them.

9. **Model: `Todo.capture(title:estimateMinutes:in:)`** with
   `estimateMinutes: Int? = nil`, so existing callers and tests don't change.
   Non-positive values are stored as nil (defensive; the UI can't produce
   them). No clamping to `range` in the model: the range is a UI limit, and a
   later importer or detail view may legitimately go past 12h.

10. **Row: `BacklogRow`** replaces `Text($0.title)`: title (leading, up to two
    lines) + trailing estimate in `.secondary`, `.monospacedDigit()`, or the
    marker when nil.
    - **Marker:** SF Symbol `circle.dashed` in `.tertiary`, same trailing slot
      and font size as the estimate text, so rows line up and the marker reads
      as "empty slot", not as a warning. *(Open for design review.)*
    - **VoiceOver:** one element per row, label "Call the bank, 30 minutes"
      or "Call the bank, no estimate".
    - The marker is not tappable (nothing to open yet).

11. **Accessibility of the button row:** each preset is a toggle-like button
    with `.accessibilityAddTraits(.isSelected)` when selected and label
    "Estimate 15 minutes"; the custom stepper exposes
    `.accessibilityAdjustableAction` (increment/decrement by 15) with value
    "45 minutes". The row is grouped with label "Estimate".

12. **Style values** for the row (spacing, chip font) go in a small
    `BacklogStyle` enum next to `TimelineStyle`, for the same reason: one
    place until DESIGN.md exists. Only if there are more than two or three
    values; otherwise inline.

## Changes

### 1. `DailyPlanner/Support/Estimate.swift` (new)

```swift
/// Estimate presets, limits and formatting, shared by quick entry and (later)
/// Review and the capacity bar.
enum Estimate {
    static let presets = [15, 30, 60, 120]
    static let customDefault = 45
    static let step = 15
    static let range = 15...720

    /// "15m", "1h", "1h 30m". Fixed English to match the button labels.
    static func short(minutes: Int) -> String
    /// "15 minutes", "1 hour 30 minutes", for VoiceOver.
    static func spoken(minutes: Int) -> String
    /// Clamped step for the custom stepper.
    static func stepped(_ minutes: Int, by steps: Int) -> Int
}
```

### 2. `DailyPlanner/Models/Todo.swift`

`capture(title:estimateMinutes: Int? = nil, in:)`; `estimateMinutes.flatMap { $0 > 0 ? $0 : nil }`
passed to `Todo.init`. Doc comment updated.

### 3. `DailyPlanner/Views/BacklogView.swift`

```
BacklogView                 owns: @State draft, @State estimate: Int?,
│                                 @State isCustom: Bool, scrollTarget
├── List(backlog) { BacklogRow(todo:) }            (new, private)
└── .safeAreaInset(.bottom)
    └── QuickEntryField(text:, estimate:, isCustom:, onReturn:)
        └── VStack
            ├── EstimatePicker(estimate:, isCustom:)   (new, private)
            │     ViewThatFits { HStack(chips) ; ScrollView(.horizontal) { HStack(chips) } }
            │     chips: 15m 30m 1h 2h  +  Custom | [ − 45m + ]
            └── field (unchanged: KeyboardKeepingTextField on iOS, TextField on macOS)
```

`submitDraft()`:

```
Todo.capture(title: draft, estimateMinutes: estimate, in:)
  ├── nil (blank)  ──> draft = "", keep estimate, return false (end editing)
  ├── todo         ──> draft = "", estimate = nil, isCustom = false,
  │                    scrollTarget = todo.id, return true
  └── throws       ──> keep draft and estimate, log, return true
```

Previews: add an "Estimates" preview with mixed estimated / unestimated
todos (the existing `BacklogPreview` gains an optional estimate per title).

### 4. Regenerate the project

`xcodegen generate` (new file under `DailyPlanner/Support`).

### 5. Tests

`DailyPlannerTests/EstimateTests.swift` (new):
- `short`: 15 → "15m", 45 → "45m", 60 → "1h", 90 → "1h 30m", 120 → "2h",
  750 → "12h 30m"; 0 → "0m" (defined, never shown by the UI)
- `spoken`: 15 → "15 minutes", 60 → "1 hour", 61 → "1 hour 1 minute",
  150 → "2 hours 30 minutes"
- `stepped`: 45 +1 → 60, 15 −1 → 15 (clamped), 720 +1 → 720 (clamped)
- presets are inside `range` and multiples of `step`; `customDefault` is not
  a preset

`DailyPlannerTests/CaptureTests.swift`:
- capture with `estimateMinutes: 30` stores 30 and is saved
  (`!store.context.hasChanges`, fetched back with 30)
- `estimateMinutes: 0` and `-15` store nil
- existing "captured todo is unestimated" test stays as the nil-default case

### 6. `docs/TODOS.md`

Tick both items when they ship.

## Out of scope

- Editing an existing todo's estimate (task detail view, next slice).
- Keyboard shortcuts for the presets on Mac/iPad (e.g. ⌘1–⌘4). Fits under
  "Device & input" with ⌘N; add a TODO there if missed.
- Estimate prompt on drop (Plan Tomorrow).
- Reusing the picker for Review's actual time (−/+ around the planned value is
  a different control; only the presets/formatting are shared now).
- Sorting or filtering the backlog by estimate.

## Verification

- Unit tests (hostless):
  `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
  (baseline at dde7276 must pass first; new Estimate + Capture tests pass).
- Manual, iPhone simulator, **software keyboard shown** (I/O > Keyboard >
  Toggle Software Keyboard, ⌘K):
  - focus the field, tap 30m: keyboard stays up, 30m highlighted
  - type, return: task appears last with "30m", selection cleared, keyboard up
  - tap Custom: inline stepper at 45m, keyboard stays up; + twice → 1h 15m;
    capture → row shows "1h 15m"
  - tap the selected preset again: deselects
  - capture without a selection: row shows the dashed-circle marker
  - Dynamic Type at AX sizes: row scrolls horizontally, nothing clipped
  - VoiceOver: row reads "title, 30 minutes" / "title, no estimate"; selected
    preset reads as selected; custom stepper adjustable by swipe up/down
- Manual, Mac:
  - click a preset while typing: focus stays in the field, typing continues
  - same capture/clear/custom checks as iPhone
- Relaunch: estimates persist.

---

# Eng review (/plan-eng-review, 2026-10-31)

Target: this plan (`docs/plans/backlog-estimates.md`), branch
`claude/backlog-todos-planning-2ebe19` at dde7276. Report file: this file.
The plan text above is the original, unchanged; approved amendments are listed
under "Amended plan" at the end of this review.

## Scope Challenge

- **What already exists:** `Todo.init(title:estimateMinutes:backlogSortIndex:)`
  (Todo.swift:26); `QuickEntryField`, kept separate "so the duration buttons can
  sit next to it later" (BacklogView.swift:65); the `Store` test helper
  (DerivedStateTests.swift:7). No duration formatter exists anywhere. The sibling
  branch `claude/today-todos-planning-f32d7e` plans `BlockDrag.snapMinutes = 15`
  (its docs/plans/today-block-drag.md:86) but no formatter.
- **Minimum change:** buttons + row marker + capture parameter. No cut proposed:
  the marker needs rows that show estimates, and the buttons are the only source
  of estimates.
- **Complexity:** 6-7 files, 3-4 new types (Estimate, BacklogRow,
  EstimatePicker, optional BacklogStyle). Gate tripped (2+ new types).
- **Search check** (Aside not installed; WebSearch):
  - No definitive source that a SwiftUI `Button` tap keeps a `UITextField` first
    responder ([HWS](https://www.hackingwithswift.com/quick-start/swiftui/how-to-dismiss-the-keyboard-for-a-textfield),
    [Sentry](https://sentry.io/answers/dismiss-keyboard-swiftui)). [Layer 1, unverified]
  - On macOS `.focusable(false)` on a Button removes the focus ring; it is not a
    documented way to keep focus in a TextField; `focusable(false)` behaves as if
    the modifier were absent ([Apple forums 775992](https://developer.apple.com/forums/thread/775992),
    [SwiftUI Lab](https://swiftui-lab.com/?p=1718)). [Layer 1]
- **TODOS cross-reference:** nothing blocks this. "Keyboard shortcuts on Mac/iPad"
  (docs/TODOS.md:68) stays separate.
- **Prior learnings applied:** hostless-test-sources (9/10), macos-test-needs-unsigned
  (9/10), default-mainactor-isolation (9/10: `Estimate` is a caseless enum of static
  pure functions; fine under MainActor default since only views and tests call it).

Premise table:

| premise | claim | receipt | verdict |
|---|---|---|---|
| P1 | tests compile only Models + Support | project.yml:44-45 | true |
| P2 | iOS field can't become first responder from SwiftUI | BacklogView.swift:115-118 (updateUIView only syncs text), :141 (only resigns) | true |
| P3 | `Todo.init` already takes `estimateMinutes` | Todo.swift:26 | true |
| P4 | capture currently stores no estimate | Todo.swift:81 `Todo(title: title, backlogSortIndex: sortIndex)` | true |
| P5 | macOS field focus is a SwiftUI `@FocusState` the view owns | BacklogView.swift:82 | true |
| P6 | tapping a SwiftUI Button keeps the iOS `UITextField` first responder | search inconclusive | unverified |
| P7 | `.focusable(false)` keeps focus in the macOS field when a button is clicked | forum/SwiftUI Lab: it only affects the focus ring | false (likely) |
| P8 | timeline snaps to 15 minutes | docs/SPEC.md:50 | true |
| P9 | `xcodebuild test ... CODE_SIGNING_ALLOWED=NO` works | probe: 76 tests in 11 suites passed at dde7276 (needed sandbox off for xcodegen's temp file) | true |
| P10 | no estimate work on main yet | `git fetch origin main`: origin/main = dde7276 | true |

REALITY: premise-table finding unverified=1, P7 likely false BacklogView.swift:82
REALITY: already-done pass origin/main at dde7276 has no estimate code Todo.swift:81
REALITY: surface-check pass xcodebuild test command verified (76/11 passed) project.yml:11
REALITY: binding-decisions pass no recorded branch decisions; plan follows SPEC docs/SPEC.md:33
REALITY: numbers pass presets/range are design values [estimated]; baseline 76 tests [measured: xcodebuild run] docs/plans/backlog-estimates.md
REALITY: deferred-asks pass no linked issue; both TODO items covered docs/TODOS.md:19
REALITY: pr-count pass one PR (default, no .gstack/ship-policy.json) project.yml:1

Scope record: feature answers: none proposed (no cuts); structure: B, Smaller
arrangement (D2, auto-decided by plan-tune adjudicator); accepted scope: the plan as
written minus `BacklogStyle` (decision 12 dropped; 2-3 style values stay inline in
BacklogView.swift), 6 files, 3 new types; pending remedies: A1.

Scope Challenge findings:

1. A1 [P2] (confidence: 6/10) docs/plans/backlog-estimates.md decision 5 /
   BacklogView.swift:82 — The plan relies on `.focusable(false)` to keep the macOS
   field focused when a chip is clicked; that modifier only suppresses the focus
   ring. On iOS, whether a Button tap keeps the `UITextField` first responder is
   unverified, and the wrapper has no way to re-take focus (BacklogView.swift:115-118, :141).
   Reviewer: Claude (search check).

## Decision ledger

### A1: Focus stays in the quick-entry field after any estimate tap
Finding: A1, P2, confidence 6/10, decision 5 + BacklogView.swift:82/:115-141, Claude
Plan baseline: original proposal, decision 5: plain Buttons; `.focusable(false)` on macOS; manual checks on both platforms. No approval yet.
Runtime evidence: macOS field uses `@FocusState` owned by `QuickEntryField` (BacklogView.swift:82), so explicit refocus is possible there. iOS wrapper only resigns (BacklogView.swift:141); no refocus path exists. Whether a Button tap resigns it: unknown.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| A1 focus contract | decision 5, unverified mechanism | After any chip/stepper tap the field keeps focus (iOS keyboard stays up) | same goal, best effort |
| A1 macOS mechanism | `.focusable(false)` | Chip/stepper actions run inside `QuickEntryField` and always end with `isFocused = true` (tapping an estimate means a title comes next, so this also focuses an unfocused field); `.focusable(false)` kept only to hide the focus ring | `.focusable(false)` only |
| A1 iOS mechanism | plain Button, nothing else | plain Button; if the simulator check shows a tap resigns the field, add a `focusRequest` counter to `KeyboardKeepingTextField` that `updateUIView` turns into `becomeFirstResponder()`, bumped by chip actions | plain Button only |
| A1 verification | manual checks listed | same manual checks, now pass/fail against the contract | same manual checks |
| D2 structure | Smaller (approved, D2) | Smaller | Smaller |

Question D3:
D3 — How should the quick-entry field keep focus when an estimate button is tapped?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: You type a task, then tap "30m" before pressing return. If that tap pulls focus out of the text field, the keyboard drops on iPhone and typing stops on Mac, and the quick brain dump turns into tap, tap, tap. The plan relies on `.focusable(false)` on Mac, but that only hides the focus ring. On iPhone it's unknown whether a tap keeps the keyboard up, and the custom text field can't take focus back yet.
Stakes if we pick wrong: Every estimate tap makes you click back into the field (Mac) or brings the keyboard back up (iPhone). That's the exact friction the quick-entry slice was built to remove.
Recommendation: A because it sets the behavior as a contract and gives each platform a mechanism that is known to work, for a few lines of code.
Completeness: A=9/10, B=6/10
Pros / cons:
A) Explicit focus contract (recommended)
  ✅ Mac: setting `isFocused = true` after the action uses the field's own @FocusState, which is the documented way to move focus
  ✅ iPhone: a written fallback (a becomeFirstResponder trigger) ready to use if the simulator shows the keyboard dropping
  ❌ A few extra lines, and the picker has to sit inside QuickEntryField so it can reach the focus state
B) Keep the plan as written
  ✅ The smallest diff, with no focus plumbing in the picker or the iOS wrapper
  ✅ Might turn out fine if neither platform actually moves focus on a button tap
  ❌ On Mac it rests on a modifier that doesn't do what the plan says, so a failure only shows up during manual testing
Net: a few lines now versus finding focus bugs by hand later, in the one flow this app is built around.
Header: Focus
Options:
A) Explicit focus contract (recommended)
After any chip or stepper tap the field keeps focus. macOS: the picker lives in QuickEntryField and each action ends with isFocused = true (always: an estimate tap means a title comes next). iOS: plain Buttons; if the simulator shows a tap resigns the field, add a focusRequest counter to KeyboardKeepingTextField (updateUIView calls becomeFirstResponder). Effort: human ~1h / CC ~5 min.
B) Keep the plan as written
Plain Buttons with .focusable(false) on macOS and nothing else; rely on the manual checks to find out. Effort: none.

State: approved
Actual answer: A) Explicit focus contract (D3, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: After any chip or stepper tap the quick-entry field has focus (iOS keyboard stays up). macOS: EstimatePicker is placed inside QuickEntryField; every picker action ends with `isFocused = true`; `.focusable(false)` stays only to hide the focus ring. iOS: plain Buttons; if the simulator check (software keyboard shown) shows a tap resigns the field, add a `focusRequest` counter to KeyboardKeepingTextField that updateUIView turns into becomeFirstResponder(), bumped by every picker action. Manual checks in Verification are pass/fail against this contract.
History: payload revised before asking: "if the field was focused" changed to "always" (click may already have moved focus by action time).

Scope Challenge result: scope accepted as-is (D2 smaller arrangement keeps every feature).
Dispositions: A1 accepted (D3).

## Section 1: Architecture

No issues found. Pure logic in Support (`Estimate`), capture rule in Models,
views thin. No schema change: `estimateMinutes` exists (Todo.swift:13) and stays
optional, CloudKit-safe. Save failure path keeps draft and estimate (decision 3).

## Section 2: Code quality

1. CQ1 [P2] (confidence: 8/10) plan Changes §3, "owns: @State draft, @State
   estimate: Int?, @State isCustom: Bool" — two states encode one choice
   (`isCustom == true` with `estimate == nil` is representable), and the decision
   3/4 rules (tap-again clears, custom stays custom at a preset value, step clamp)
   would live in the view, unreachable by the hostless tests (project.yml:44-45).
   Reviewer: Claude.
2. Correction (no behavior change): `Estimate.spoken` uses plain hand-rolled
   English pluralisation ("1 hour", "2 hours", "1 minute"), not `inflect`.

### CQ1: One selection value type, tested in Support
Finding: CQ1, P2, confidence 8/10, plan Changes §3, Claude
Plan baseline: original proposal: `@State estimate: Int?` + `@State isCustom: Bool` in BacklogView; rules implemented in the view. No approval.
Runtime evidence: none (proposed code). Hostless target compiles only Models + Support (project.yml:44-45), so view logic has no unit tests.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| CQ1 state shape | two @State vars | one `@State choice: EstimateChoice` | two @State vars |
| CQ1 rule location | view | `EstimateChoice` in Support/Estimate.swift: `case none, preset(Int), custom(Int)`; `minutes: Int?`; `tapping(preset:)`, `tappingCustom()`, `stepped(by:)` (replaces `Estimate.stepped`) | view |
| CQ1 tests | none for the rules | EstimateTests rows: tap preset selects; tap same preset clears; tap other preset switches; Custom from none/preset → custom(45); tap custom value clears; step +/− by 15 stays custom at 60; clamp at 15 and 720 | none |
| A1 focus contract | approved (D3) | unchanged | unchanged |
| D2 structure | Smaller (approved, D2) | Smaller; `EstimateChoice` sits in the existing Estimate.swift (no new file) | Smaller |

Question D4:
D4 — Should the estimate selection be one small tested value type instead of two view variables?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: The picker remembers two things: which estimate is picked and whether "Custom" is open. Two separate variables can contradict each other, for example "Custom is open but nothing is picked". The rules (tap again to clear, step by 15, stop at 15m and 12h) would then live in the view, where this project's tests can't reach them. One small enum in Support makes the impossible states impossible and lets the rules be tested.
Stakes if we pick wrong: A toggle or clamp bug could stamp the wrong estimate on a task, or leave the chips showing one thing while capture saves another, and no test would catch it.
Recommendation: A because it makes bad states unrepresentable and puts every picker rule under a unit test, at a cost of about 30 lines.
Completeness: A=9/10, B=5/10
Pros / cons:
A) EstimateChoice value type (recommended)
  ✅ Only valid states exist: none, a preset, or a custom value, with no stray flag to fall out of sync
  ✅ Every rule from decisions 3 and 4 gets a row in EstimateTests, run by the hostless target
  ❌ Adds one more small type to Estimate.swift, plus about 30 lines of code and tests
B) Two @State variables as planned
  ✅ Slightly less code, and every rule sits right next to the buttons it controls
  ✅ Nothing new to learn: plain SwiftUI state and an if/else in the button actions
  ❌ The rules go untested and invalid combinations are possible, so bugs only show up when someone taps through by hand
Net: about 30 lines for testable, contradiction-free picker state.
Header: Selection
Options:
A) EstimateChoice value type (recommended)
One @State choice: EstimateChoice (none / preset / custom) in Support/Estimate.swift with tapping(preset:), tappingCustom(), stepped(by:) and minutes; replaces Estimate.stepped; table rows in EstimateTests cover select, clear, switch, custom start at 45, custom stays custom at 60, clamps at 15/720. Effort: human ~1h / CC ~5 min.
B) Two @State variables as planned
Keep @State estimate: Int? and @State isCustom: Bool in BacklogView with the rules in button actions; Estimate.stepped stays; no tests for the toggle rules. Effort: none.

State: approved
Actual answer: A) EstimateChoice value type (D4, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: BacklogView holds one `@State choice: EstimateChoice` (replaces `estimate` + `isCustom`). `EstimateChoice` lives in Support/Estimate.swift: `case none, preset(Int), custom(Int)`, `minutes: Int?`, `tapping(preset:)`, `tappingCustom()`, `stepped(by:)`; `Estimate.stepped` is dropped. EstimateTests gains table rows: tap preset selects; tap same preset clears; tap other preset switches; Custom from none or a preset gives custom(45); tapping the custom value clears; stepping keeps custom at 60; clamps at 15 and 720. submitDraft: success sets `choice = .none`; blank and failed save keep it.
History: none

Dispositions: CQ1 accepted (D4); correction recorded.

## Section 3: Tests

Framework: Swift Testing (`import Testing`, CaptureTests.swift:3), hostless macOS run.

```
CODE PATHS                                              USER FLOWS
[+] Support/Estimate.swift                              [+] Capture with estimate
  ├── short(minutes:)                                     ├── [manual] tap 30m, type, return → row "30m", chips clear
  │   ├── [PLANNED ★★★] m only 15/45, h only 60/120,      ├── [manual] Custom → 45m, +2 → 1h 15m, capture
  │   │   both 90/750, zero 0                              ├── [manual] tap selected preset → deselects
  │   └── [PLANNED ★★] h + odd minutes 61 → "1h 1m"        ├── [manual] blank return keeps chips, ends editing
  ├── spoken(minutes:)                                     └── [manual] failed save keeps draft + chips (not forceable)
  │   └── [PLANNED ★★★] 15, 60, 61, 150 (sing./plural)   [+] Focus contract (A1/D3)
  ├── presets/range/step invariants [PLANNED ★★]          ├── [manual] iOS: chip tap with software keyboard up
  └── EstimateChoice (CQ1/D4)                              └── [manual] Mac: click chip mid-typing, keep typing
      ├── tapping(preset:) select/clear/switch [PLANNED ★★★] [+] Backlog row
      ├── tappingCustom() from none/preset → 45 [PLANNED]  ├── [manual] estimate "1h 30m" vs dashed marker
      ├── tapping custom value clears [PLANNED]            ├── [manual] VoiceOver "title, 30 minutes"/"no estimate"
      └── stepped(by:) 60 stays custom, clamp 15/720       └── [manual] AX text size: row scrolls, no clip
          [PLANNED ★★★]
[+] Models/Todo.swift capture(title:estimateMinutes:in:)
  ├── [★★★ TESTED] blank → nil (CaptureTests.swift:16)
  ├── [★★★ TESTED] nil default unestimated (CaptureTests.swift:28)  ← regression guard for existing callers
  ├── [PLANNED ★★] estimate 30 stored + saved
  └── [PLANNED ★★] 0 / -15 → nil
[+] Views (BacklogRow, EstimatePicker, submitDraft) — not in hostless target; previews + manual

COVERAGE (unit-testable paths): 13/13 planned or tested | view paths: manual only (hostless target)
GAPS: 1 refinement (61 → "1h 1m" row, required proof for the formatter contract)
```

Regression: changing `capture`'s signature puts the "no estimate by default"
behavior at risk; CaptureTests.swift:28 already asserts `estimateMinutes == nil`
for a plain capture, so the regression contract is covered by an existing test.

Value cards (planned tests):
- Value: protects=short() format "Xh Ym" for all callers (buttons, rows, capacity bar); fails_when=hour/minute split or zero-part omission breaks; why_new=no formatter exists; seam=none; no_claim=localisation (fixed English by decision 7)
- Value: protects=EstimateChoice rules of decisions 3-4; fails_when=tap-again stops clearing, custom snaps to preset, clamp drifts; why_new=rules are new; seam=none; no_claim=focus or layout behavior (manual)
- Value: protects=capture stores a positive estimate and saves; fails_when=parameter dropped or not passed to init; why_new=capture ignores estimates today (Todo.swift:81); seam=none; no_claim=view passes the choice (manual)
- Value: protects=non-positive estimate stored as nil; fails_when=guard removed; why_new=new rule (decision 9); seam=none; no_claim=none beyond protects

Tests made obsolete by this plan: none.

Findings: 1 test refinement (add `61 → "1h 1m"` row to the short() table), accepted as required proof of the approved formatter contract; no question needed.
Dispositions: refinement accepted (required proof).

## Section 4: Performance

No issues found. Row adds one optional-Int read per visible row; `Todo.backlog(from:today:)`
recompute per body pass is unchanged from today. Scale: personal backlog, tens to low hundreds of rows [estimated].

## Outside Voice

Codex: `codex exec` failed in the sandbox ("failed to initialize in-process
app-server client: Operation not permitted"), so outside coverage is unavailable.
Native fallback: Claude Plan subagent (in-host), completed in 202 s (limit 300 s).

OUTSIDE VOICE (Claude subagent), condensed, 14 findings (3 High, 5 Medium, 6 Low):
1. High: approved decisions not folded into the plan body; "Amended plan" missing.
2. High: iOS contract "field has focus after any tap" fails when the field starts unfocused; fallback only covers resign-on-tap.
3. High: macOS `isFocused = true` after a click may select the whole draft; next keystroke replaces the title.
4. Medium: `focusRequest` must act only on counter change and be deferred out of `updateUIView`.
5. Medium: Custom expanding can flip `ViewThatFits` mid-tap; row height at AX sizes unbounded.
6. Medium: hand-rolled −/+ duplicates SwiftUI `Stepper` (clamp, autorepeat, adjustable a11y).
7. Medium: `.controlSize(.small)` chips ~28 pt above the keyboard; no 44 pt hit area.
8. Medium: kept selection after blank return can go stale.
9. Low: `.tint` does not give a `.borderedProminent` look.
10. Low: `.focusable(false)` may drop chips from Full Keyboard Access loop.
11. Low: `stepped(by:)` on none/preset undefined; `.none` vs Optional.none; Custom from a preset resets to 45.
12. Low: tap-value-to-clear is undiscoverable; needs an explicit a11y action.
13. Low: horizontal ScrollView may dismiss keyboard; set `.scrollDismissesKeyboard(.never)`.
14. Low: picker setting focus couples it to the field; report via closure instead.

Cross-model tension (dispositions):
- Required work for approved behavior (no question): #1 (Amended plan written in Required outputs), #4, #11a (`stepped(by:)` is a no-op on `.none`/`.preset`, plus a test row), #13, #14 (picker exposes `onChange`; QuickEntryField performs the refocus; same D3 behavior).
- Notes, no change: #8 (selection is visible in the always-on row; accepted trade-off of keeping it on blank return), #11b (`choice` is never optional, so no `Optional.none` clash).
- Handed to /plan-design-review (visual/interaction design, next step requested by the user): #5, #7, #9, #11c, #12. Pending there.
- Decisions below: #2 → A1-iOS (D5), #3 + #10 → A1-macOS (D6), #6 → OV6 (D7).

### A1-iOS: Focus contract when the field starts unfocused (reopened from A1)
Finding: OV#2, High, confidence 8/10, BacklogView.swift:115-119/:141, outside voice (Claude subagent)
Plan baseline: A1 approved (D3): contract "after any chip/stepper tap the field has focus"; iOS focusRequest only if the simulator shows a tap resigns the field.
Runtime evidence: iOS wrapper has no focus path (BacklogView.swift:115-119 syncs text, :141 only resigns). A Button tap cannot raise the keyboard for an unfocused UITextField: certain, since nothing calls becomeFirstResponder.
Reason for reopening: concrete new risk; the approved contract is unreachable on iOS when the field starts unfocused.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| A1-iOS unfocused tap | contract says focus; mechanism missing | chip/stepper tap focuses the field and raises the keyboard: `focusRequest` built up front and bumped by every picker action | chip/stepper tap only selects; keyboard stays down; contract narrowed on iOS to "a focused field stays focused" |
| A1-iOS focused tap | conditional fallback | covered by the same unconditional `focusRequest` (no-op if already first responder) | conditional fallback as in D3 |
| focusRequest impl | unspecified | acts only when the counter changes; `becomeFirstResponder()` deferred via `DispatchQueue.main.async` | same, only if the fallback is needed |
| Verification | focused-start only | add "field unfocused, keyboard down, tap 30m → keyboard rises, 30m selected" | add "field unfocused, tap 30m → keyboard stays down, 30m selected" |
| A1 macOS | approved D3, pending D6 | unchanged | unchanged |
| CQ1 | approved D4 | unchanged | unchanged |

Question D5:
D5 — On iPhone, what should tapping an estimate do when the text field isn't focused?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: Say the keyboard is down and you tap "30m" first. The approved rule says the field ends up focused, but the iPhone text field has no way to take focus from code, so that rule can't come true yet. Either we build the small "focus now" trigger up front so the tap also brings the keyboard up, or we narrow the rule on iPhone so the tap only picks the estimate.
Stakes if we pick wrong: With A, a stray chip tap pops the keyboard. With B, you tap the chip and then also have to tap the field before typing. And the plan's iPhone check is pass/fail against a rule that can't hold.
Recommendation: A because picking an estimate means a title comes next, and it gives iPhone the same behavior as Mac with one small trigger that is needed anyway.
Completeness: A=9/10, B=7/10
Pros / cons:
A) Tap focuses the field (recommended)
  ✅ Same behavior as Mac: pick an estimate, then type right away without a second tap on the field
  ✅ One mechanism covers both cases: an unconditional focusRequest also repairs any resign-on-tap
  ❌ A stray chip tap while you're scrolling raises the keyboard, and the iOS wrapper gains a focus trigger
B) Tap only selects on iPhone
  ✅ No keyboard surprises: a chip tap never brings the keyboard up by itself
  ✅ No focus trigger in the iOS wrapper unless the simulator shows a resign-on-tap
  ❌ Mac and iPhone behave differently, and a chip-first capture on iPhone needs an extra tap on the field
Net: one small trigger for consistent "pick then type" on both platforms.
Header: iOS focus
Options:
A) Tap focuses the field (recommended)
Build focusRequest into KeyboardKeepingTextField now (acts only on counter change, becomeFirstResponder deferred to the next main-queue turn); every picker action bumps it, so a chip/stepper tap focuses the field and raises the keyboard whether or not it was focused. Verification adds the unfocused-start check. Effort: human ~1h / CC ~5 min.
B) Tap only selects on iPhone
Narrow the iOS contract to "a focused field stays focused"; an unfocused tap just selects. focusRequest is added only if the simulator shows a tap resigns a focused field. Verification adds an unfocused-start check expecting no keyboard. Effort: none up front.

State: approved
Actual answer: A) Tap focuses the field (D5, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: KeyboardKeepingTextField gains a `focusRequest: Int` input built now; the coordinator remembers the last value it handled and, only when the value changes, calls becomeFirstResponder() deferred via DispatchQueue.main.async. Every picker action (through the picker's onChange closure, handled in QuickEntryField) bumps it, so a chip/stepper tap focuses the field and raises the keyboard whether or not it was focused. Verification adds: field unfocused, keyboard down, tap 30m: keyboard rises, 30m selected.
History: A1 approved D3 with the conditional iOS fallback; reopened for OV#2.

### A1-macOS: Refocus must not select the typed draft (reopened from A1)
Finding: OV#3, High, confidence 6/10 (AppKit field editor selects all on becoming first responder; unverified for this SwiftUI field), BacklogView.swift:82-90, outside voice (Claude subagent)
Plan baseline: A1 approved (D3): every picker action ends with `isFocused = true` (always).
Runtime evidence: macOS field is a SwiftUI `TextField` with `@FocusState` (BacklogView.swift:82-90). Whether a chip click moves focus, and whether refocus selects all: unknown. `TextField(_:text:selection:)` with `TextSelection` exists from macOS 15 / iOS 18 [Layer 1, API availability from memory, verify at implementation].
Reason for reopening: concrete new risk; "always refocus" could select the draft so the next keystroke replaces the title.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| A1-macOS refocus | always `isFocused = true` (D3) | only when `isFocused == false`; when it does refocus, set the field's `TextSelection` to an insertion point at the end of the draft | always `isFocused = true` (D3) |
| Verification | "focus stays, typing continues" | add: type "Call the", click 30m, type " bank" → title "Call the bank"; also with the field unfocused: click 30m, type → text lands in the empty field | same added check; fix only if it fails |
| A1-macOS `.focusable(false)` | kept for focus ring (D3) | unchanged here (asked in D7) | unchanged here (asked in D7) |
| A1-iOS | approved D5 | unchanged | unchanged |
| CQ1 | approved D4 | unchanged | unchanged |

Question D6:
D6 — On Mac, how should the field take focus back after a chip click so the typed title survives?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: On Mac, when a text field gets focus back, it often selects all of its text. If you've typed "Call the", click "30m", and the field selects "Call the", your next letter replaces it. Option A only refocuses when focus was actually lost, and then puts the cursor at the end. Option B keeps "always refocus" and relies on a manual check to find out.
Stakes if we pick wrong: You lose the half-typed title on the first keystroke after clicking an estimate. It's silent data loss in the one flow this app is built around.
Recommendation: A because it closes the data-loss path by design, using the macOS 15 text-selection binding, for a few lines.
Completeness: A=9/10, B=6/10
Pros / cons:
A) Guarded refocus, caret at end (recommended)
  ✅ The typed draft can't be selected and overwritten: the cursor is explicitly placed after the last character
  ✅ When the click didn't steal focus, nothing changes, so there's no flicker and no selection change
  ❌ The macOS field gains a TextSelection binding and a little state, which needs a quick API check against macOS 15
B) Keep always-refocus (D3)
  ✅ The simplest code, one line per action, as already approved
  ✅ The added manual check still catches the problem before shipping
  ❌ If AppKit selects all on refocus, the fix gets designed during implementation under time pressure, not here
Net: a few lines now to make losing a half-typed title impossible.
Header: Mac refocus
Options:
A) Guarded refocus, caret at end (recommended)
Picker actions refocus only when isFocused is false; on refocus the field's TextSelection is set to an insertion point at the end of the draft (TextField text+selection init, macOS 15). Verification adds "Call the" + click 30m + " bank" → "Call the bank", and the unfocused-start click. Effort: human ~1h / CC ~5 min.
B) Keep always-refocus (D3)
Every picker action sets isFocused = true as approved; add the same two manual checks and fix only if they fail. Effort: none up front.

State: approved
Actual answer: A) Guarded refocus, caret at end (D6, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: macOS QuickEntryField handles the picker's onChange: if `isFocused == false`, set `isFocused = true` and set the field's `TextSelection` (TextField text+selection init, macOS 15; verify availability at implementation) to an insertion point at the end of the draft; if already focused, change nothing. Verification adds: type "Call the", click 30m, type " bank" gives "Call the bank"; and with the field unfocused, click 30m then type: text lands in the field.
History: A1 approved D3 (always refocus); reopened for OV#3.

### OV10: `.focusable(false)` on the macOS chips
Finding: OV#10, Low, confidence 5/10 (effect on Full Keyboard Access unverified), plan decision 5, outside voice (Claude subagent)
Plan baseline: D3: `.focusable(false)` kept only to hide the focus ring.
Runtime evidence: unknown whether it removes chips from the Full Keyboard Access tab loop; search says the modifier targets focusability and its ring. D6 now carries the focus contract without it.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| OV10 `.focusable(false)` | kept (D3) | removed; chips keep default focusability, so Tab / Full Keyboard Access can reach and press them | kept (D3) |
| Verification | none for keyboard access | add: Mac with Full Keyboard Access on, Tab from the field reaches the chips, Space selects, focus returns to the field (D6) | none |
| A1-macOS refocus | approved D6 | unchanged | unchanged |

Question D7:
D7 — Drop `.focusable(false)` from the Mac estimate chips?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: The plan added `.focusable(false)` to stop the chips from grabbing focus. The guarded refocus from D6 handles that job now, so the modifier only hides the focus ring. It may also hide the chips from people who use the keyboard instead of a mouse (Full Keyboard Access). Estimate shortcuts are out of scope, so those people would have no way to set an estimate.
Stakes if we pick wrong: Keeping it may lock keyboard-only Mac users out of estimates. Dropping it shows a focus ring on a chip when someone tabs to it, which is the normal Mac behavior.
Recommendation: A because D6 already guarantees the focus contract, and default focusability keeps the chips reachable from the keyboard.
Completeness: A=9/10, B=6/10
Pros / cons:
A) Drop it (recommended)
  ✅ Keyboard-only and Full Keyboard Access users can tab to a chip and press Space to set an estimate
  ✅ One less modifier whose real effect is unverified; the D6 refocus does the focus work explicitly
  ❌ Tabbing onto a chip shows the standard focus ring, a small visual cost the design review may want to style
B) Keep it (D3)
  ✅ No focus ring ever appears on the chips, so the row looks the same in every input mode
  ✅ Nothing changes from the approved D3 text
  ❌ May remove the chips from the keyboard loop entirely, so keyboard-only users can't set an estimate
Net: keep the chips keyboard-reachable now that D6 handles focus.
Header: Focusable
Options:
A) Drop it (recommended)
Remove .focusable(false); chips keep default focusability. Verification adds: Full Keyboard Access on, Tab from the field reaches the chips, Space selects, focus returns to the field. Effort: human ~10 min / CC ~1 min.
B) Keep it (D3)
Keep .focusable(false) on the chips to hide the focus ring; no keyboard-access check. Effort: none.

State: approved
Actual answer: A) Drop it (D7, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: No `.focusable(false)` on the chips; default focusability. Verification adds: Mac with Full Keyboard Access on, Tab from the field reaches the chips, Space selects, focus returns to the field (D6 refocus).
History: D3 kept it for the focus ring.

### OV6: Custom value control: SwiftUI Stepper vs hand-rolled −/+
Finding: OV#6, Medium, confidence 7/10, plan decision 4 + decision 11, outside voice (Claude subagent)
Plan baseline: decision 4: Custom chip turns into a hand-rolled `[ − 45m + ]` (two Buttons + value label), manual `.accessibilityAdjustableAction`; CQ1 (D4) puts the step/clamp rules in `EstimateChoice.stepped(by:)`.
Runtime evidence: `Stepper(value:in:step:)` exists on iOS and macOS (pre-15) with clamping, press-and-hold autorepeat and adjustable VoiceOver [Layer 1, from memory]. Its iOS look is a −/+ segmented pair; on macOS it is small up/down arrows beside a label. Getting from 45m to 12h by tapping takes 45 taps.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| OV6 control | hand-rolled − value + | `Stepper` with label = value text, bound through a `Binding<Int>` that reads `choice` and writes `.custom(n)` via `EstimateChoice`; `in: Estimate.range, step: Estimate.step` | hand-rolled as planned |
| Autorepeat | none | built-in press-and-hold | none |
| VoiceOver | manual adjustable action | Stepper's built-in adjustable behavior | manual `.accessibilityAdjustableAction` |
| Clear affordance | tap value clears | separate small clear (×) control, or tapping the Custom label (design review picks the look) | tap value clears |
| Mac look | − value + buttons | system up/down arrows + label | − value + buttons, same on both |
| EstimateChoice tests (D4) | approved | unchanged; `stepped(by:)` still the tested rule behind the binding | unchanged |
| Focus (D5/D6) | approved | Stepper changes go through the same onChange → refocus | unchanged |

Question D8:
D8 — Should the custom estimate use SwiftUI's built-in Stepper instead of hand-made − and + buttons?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: When you pick "Custom", you adjust the time with − and +. SwiftUI already has a control for exactly this, Stepper. It stops at the limits, repeats while you hold it, and works with VoiceOver out of the box. Hand-made buttons need all of that written and tested again, and without hold-to-repeat, going from 45m to 12h takes 45 taps.
Stakes if we pick wrong: Hand-made means more code and weaker accessibility. Stepper means the Mac shows small system arrows instead of matching − and + buttons, and clearing a custom value needs its own small control.
Recommendation: A because the reuse ladder puts the native control first, and hold-to-repeat plus VoiceOver come for free.
Completeness: A=9/10, B=7/10
Pros / cons:
A) SwiftUI Stepper (recommended)
  ✅ Clamping, press-and-hold autorepeat and VoiceOver adjust all come built in, with less custom code to test
  ✅ EstimateChoice still owns the rules, since the Stepper binds through it, so the D4 tests stay meaningful
  ❌ It looks different on Mac (small arrows) and iPhone (−/+ pair), and "clear custom" needs its own small control
B) Hand-rolled − and + as planned
  ✅ Identical, fully controllable look on both platforms, matching the chip styling exactly
  ✅ Tapping the value to clear stays in the same control, with no extra element
  ❌ No autorepeat, and VoiceOver adjust has to be written and tested by hand, so more code for a worse result
Net: native control with free autorepeat and accessibility vs a custom look.
Header: Stepper
Options:
A) SwiftUI Stepper (recommended)
Custom shows Stepper(value: binding through EstimateChoice, in: Estimate.range, step: Estimate.step) with the value as its label; clearing custom gets its own small control whose look the design review decides; manual .accessibilityAdjustableAction dropped. Effort: human ~30 min / CC ~3 min.
B) Hand-rolled − and + as planned
Keep decision 4's [ − 45m + ] buttons, tap-the-value-to-clear, and the manual .accessibilityAdjustableAction (decision 11). Effort: as planned.

State: approved
Actual answer: A) SwiftUI Stepper (D8, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: In custom mode the picker shows `Stepper(value:in:step:)` with the value text (`Estimate.short`) as its label, bound through a `Binding<Int>` that reads the custom minutes from `choice` and writes via `EstimateChoice` (rules and clamp stay in `stepped(by:)`/range, tested per D4); `in: Estimate.range`, `step: Estimate.step`. Clearing custom gets its own small control (look decided in the design review); tap-the-value-to-clear and the manual `.accessibilityAdjustableAction` are dropped. Stepper changes go through the same onChange path, so D5/D6 refocus applies.
History: none

Outside Voice dispositions: #1, #4, #11a, #13, #14 accepted as required work;
#2 accepted (D5); #3 accepted (D6); #10 accepted (D7); #6 accepted (D8);
#8, #11b noted, no change; #5, #7, #9, #11c, #12 pending in /plan-design-review.

## Final planning decisions

### TODO1: Unify the 15-minute grid constant across branches
Finding: Scope Challenge note; sibling branch `claude/today-todos-planning-f32d7e` plans `BlockDrag.snapMinutes = 15` (its docs/plans/today-block-drag.md:86); this plan adds `Estimate.step = 15`. Claude.
Plan baseline: not in the plan.
Runtime evidence: neither constant exists on main yet (origin/main = dde7276).
What: once both branches are on main, make the timeline snap and the estimate step one constant (or have one reference the other).
Why: estimates feed block lengths (`plannedMinutes` is copied from the estimate); if one grid changes alone, new blocks land off-grid.
Pros: one source of truth for "the 15-minute grid"; a one-line change after the second merge.
Cons: a cross-module reference (Support → Support, fine) and a merge-order dependency.
Context: both values are 15 today, so nothing breaks now; whoever merges second does it.
Depends on / blocked by: both branches merged.
Comparison grid:

| Choice | Current | A | B | C |
|---|---|---|---|---|
| TODO1 | not tracked | add to docs/TODOS.md under Foundation | skip | build now (not possible: other branch unmerged) |

Question D9:
D9 — Add a TODO to unify the 15-minute grid constant once both branches land?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, estimate buttons + no-estimate marker.
ELI10: The Today drag branch is adding its own "snap to 15 minutes" constant, and this branch adds "estimates step by 15 minutes". They mean the same grid. Both are 15 today, so nothing breaks now. If one changes and the other doesn't, new blocks could land off the grid. A one-line TODO reminds whoever merges second to point one at the other.
Stakes if we pick wrong: Skipping risks a subtle off-grid drift months from now. Adding costs one line in TODOS.md.
Recommendation: A because it's one line that prevents a silent mismatch, and it can't be built now because the other branch isn't merged.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Add to TODOS.md (recommended)
  ✅ Whoever merges second sees the reminder and does the one-line change right then
  ✅ Costs one checklist line under Foundation in docs/TODOS.md, which is cheap to delete later
  ❌ One more open item on the list until both branches have landed
B) Skip
  ✅ Keeps TODOS.md focused on the spec's features, with no housekeeping items
  ✅ Both values are 15 today, so there's no current bug
  ❌ The duplication is easy to forget, and a later change to one grid would silently miss the other
C) Build it now in this PR
  ✅ It would be done once and for all, with no follow-up needed
  ✅ No TODO line needed
  ❌ Not possible yet, because BlockDrag lives on an unmerged branch, so this would mean cross-branch coupling
Net: one line now saves a silent drift later.
Header: Grid TODO
Options:
A) Add to TODOS.md (recommended)
Add under Foundation: "Unify the 15-minute grid: `BlockDrag.snapMinutes` and `Estimate.step` once both are on main". Effort: human ~1 min / CC ~1 min.
B) Skip
Don't track it. Effort: none.
C) Build it now in this PR
Reference BlockDrag from this branch (blocked: not on main). Effort: blocked.

State: approved
Actual answer: A) Add to TODOS.md (D9, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: docs/TODOS.md Foundation gains "Unify the 15-minute grid once both are on main: `BlockDrag.snapMinutes` (block drag) and `Estimate.step` (estimate buttons) are the same grid". Written.
History: none

Approval readiness: PASS. Checked D2 (structure, Smaller), A1/D3, CQ1/D4,
A1-iOS/D5, A1-macOS/D6, OV10/D7, OV6/D8, TODO1/D9; each cites its actual
answer (plan-tune adjudicator auto-decisions, 2026-10-31). Outside-voice items
#5, #7, #9, #11c, #12 remain pending for /plan-design-review.

## Amended plan (what to implement)

> **Superseded by "Final spec" at the end of this file.** Kept as review history.

Build from this section. Where the original plan above disagrees, this wins.
Design-review items still open are marked (design).

**Files (6):** `Support/Estimate.swift` (new), `Models/Todo.swift`,
`Views/BacklogView.swift`, `DailyPlannerTests/EstimateTests.swift` (new),
`DailyPlannerTests/CaptureTests.swift`, `docs/TODOS.md`. No `BacklogStyle`
(D2): the 2-3 style values stay inline.

**`Support/Estimate.swift`:**

```swift
enum Estimate {
    static let presets = [15, 30, 60, 120]
    static let customDefault = 45
    static let step = 15
    static let range = 15...720
    /// "15m", "1h", "1h 30m", "1h 1m". Fixed English to match the buttons.
    static func short(minutes: Int) -> String
    /// "15 minutes", "1 hour 30 minutes"; plain English pluralisation.
    static func spoken(minutes: Int) -> String
}

/// The quick-entry estimate selection. One value, so "custom open with nothing
/// picked" can't be represented (D4).
enum EstimateChoice: Equatable {
    case none, preset(Int), custom(Int)
    var minutes: Int? { get }
    func tapping(preset: Int) -> EstimateChoice   // select; same preset again → .none; other → switch
    func tappingCustom() -> EstimateChoice        // from .none/.preset → .custom(45); from .custom → .none
    func stepped(by steps: Int) -> EstimateChoice // .custom only, ±15 per step, clamped to range; no-op otherwise
}
```

**`Models/Todo.swift`:** `capture(title:estimateMinutes: Int? = nil, in:)`;
non-positive estimates stored as nil; no clamping in the model.

**`Views/BacklogView.swift`:**

```
BacklogView                 owns: @State draft, @State choice: EstimateChoice, scrollTarget
├── List(backlog) { BacklogRow(todo:) }      title + trailing Estimate.short (.secondary,
│                                           .monospacedDigit) or circle.dashed (.tertiary) (design)
│                                           a11y: "title, 30 minutes" / "title, no estimate"
└── .safeAreaInset(.bottom)
    └── QuickEntryField(text:, choice:, onReturn:)
        ├── EstimatePicker(choice:, onChange:)      focus-agnostic; reports every change
        │     chips 15m 30m 1h 2h (selected trait, "Estimate 15 minutes") + Custom
        │     Custom selected → Stepper(value: binding via EstimateChoice,
        │                              in: Estimate.range, step: Estimate.step) { Text(short) }
        │                       + small clear control (design)
        │     layout: horizontal fit / scroll (design: ViewThatFits flip, height, hit areas,
        │             selected look); any ScrollView gets .scrollDismissesKeyboard(.never)
        │     no .focusable(false) (D7)
        ├── onChange handler (in QuickEntryField):
        │     iOS:   focusRequest += 1                                   (D5)
        │     macOS: if !isFocused { isFocused = true; selection = caret at end of draft } (D6)
        └── field
              iOS:   KeyboardKeepingTextField(..., focusRequest:)  coordinator keeps lastFocusRequest;
                     on change → DispatchQueue.main.async { field.becomeFirstResponder() }
              macOS: TextField(text:, selection:) .focused($isFocused)   (TextSelection, macOS 15)
```

`submitDraft()`:

```
Todo.capture(title: draft, estimateMinutes: choice.minutes, in:)
  ├── nil (blank)  ──> draft = "", keep choice, return false (end editing)
  ├── todo         ──> draft = "", choice = .none, scrollTarget = todo.id, return true
  └── throws       ──> keep draft and choice, log, return true
```

Kept selection after a blank return is a known, visible trade-off (OV#8).

**Tests:**
- EstimateTests: `short` table 15, 45, 60, 61→"1h 1m", 90, 120, 750, 0; `spoken`
  15, 60, 61, 150; presets inside range, multiples of step, customDefault not a
  preset; `EstimateChoice`: tap preset selects / same clears / other switches;
  Custom from none and from a preset → custom(45); tapping Custom while custom → none;
  step +1 from 45 → custom(60) (stays custom); clamp at 15 and 720;
  `stepped` on `.none` and `.preset` is a no-op.
- CaptureTests: estimate 30 stored and saved (`!hasChanges`); 0 and -15 → nil;
  existing nil-default test (CaptureTests.swift:28) is the regression guard.

**Verification (added to the original list):**
- iOS, software keyboard shown: field focused, tap 30m → keyboard stays, 30m
  selected; field unfocused, keyboard down, tap 30m → keyboard rises (D5);
  hold + on the Stepper → autorepeat to 2h; horizontal drag on the chip row
  doesn't dismiss the keyboard.
- Mac: type "Call the", click 30m, type " bank" → "Call the bank" (D6); field
  unfocused, click 30m, type → text lands in the field; Full Keyboard Access on,
  Tab reaches chips, Space selects, focus returns to the field (D7).
- Baseline: 76 tests in 11 suites pass at dde7276 before changes.

## NOT in scope

- Editing an existing todo's estimate: task detail view is the next slice.
- Mac/iPad keyboard shortcuts for presets: belongs with ⌘N under "Device & input".
- Estimate prompt on drop: Plan Tomorrow slice.
- Review's actual-time control: shares only presets and formatting now.
- Unifying the 15-minute grid with `BlockDrag.snapMinutes`: other branch unmerged; TODO added (D9).
- Visual design of chips, marker, clear control, hit areas, row height: /plan-design-review.

## What already exists

- `Todo.init(title:estimateMinutes:backlogSortIndex:)` (Todo.swift:26): reused, not rebuilt.
- `QuickEntryField` seam (BacklogView.swift:65) and `KeyboardKeepingTextField`
  (BacklogView.swift:94-150): extended with the picker and `focusRequest`.
- `Store` test helper (DerivedStateTests.swift:7) and CaptureTests: extended.
- SwiftUI `Stepper` (D8) and `TextSelection` (D6): platform features over custom code.
- No existing duration formatter; `Estimate` is new. No shared-code extraction proposed.

## Failure modes

| Path | Realistic failure | Covered by | User sees |
|---|---|---|---|
| capture with estimate | save throws | existing rollback (Todo.swift capture) + D4 keeps draft and choice | text and chip stay; nothing lost (logged) |
| chip tap on iOS | keyboard drops / doesn't rise | D5 focusRequest + manual check | keyboard comes back up |
| chip click on Mac | draft gets selected, next key replaces title | D6 guarded refocus, caret at end + manual check | title intact |
| Custom stepping | runaway or off-grid value | Stepper range/step + EstimateChoice clamp tests | stops at 15m / 12h |
| stale kept choice | old "1h" applied to a later task | visible highlight (accepted, OV#8) | chip visibly selected |
| row without estimate | marker missing | preview + manual | dashed marker |

Critical gaps (no test, no handling, silent): 0.

## Worktree parallelization strategy

Sequential implementation, no parallelization opportunity. One primary module
(Backlog: Support/Estimate → Models capture → BacklogView) with a strict dependency chain.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~1h / CC: ~5min)** — Support — Add `Estimate` + `EstimateChoice` with table tests
  - Surfaced by: Section 2 — CQ1 (D4); Section 3 — 61 → "1h 1m" refinement; OV#11a
  - Files: DailyPlanner/Support/Estimate.swift, DailyPlannerTests/EstimateTests.swift
  - Verify: `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **T2 (P1, human: ~1h / CC: ~5min)** — iOS field — Add unconditional, change-only, deferred `focusRequest` to KeyboardKeepingTextField
  - Surfaced by: Outside Voice #2, #4 (D5)
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: iPhone simulator, software keyboard: unfocused tap 30m raises keyboard; focused tap keeps it
- [ ] **T3 (P1, human: ~1h / CC: ~5min)** — macOS field — Guarded refocus with caret at end via TextSelection
  - Surfaced by: Outside Voice #3 (D6)
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: Mac: "Call the" + click 30m + " bank" → "Call the bank"
- [ ] **T4 (P2, human: ~30min / CC: ~3min)** — Picker — Use SwiftUI Stepper for custom, focus-agnostic onChange, no `.focusable(false)`, `.scrollDismissesKeyboard(.never)`
  - Surfaced by: Outside Voice #6 (D8), #10 (D7), #13, #14
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: hold + autorepeats; Full Keyboard Access reaches chips; drag on chip row keeps keyboard

_No new tasks from Architecture or Performance._

## Unresolved decisions that may bite you later

Handed to /plan-design-review (next step the user requested), no answer yet:
- OV#5: Custom expansion flipping `ViewThatFits` mid-tap; inset height at AX sizes.
- OV#7: chip and Stepper hit areas (44 pt) above the keyboard.
- OV#9: selected-chip look (`.tint` alone isn't prominent).
- OV#11c: Custom started from a preset seeds 45m vs the preset's value.
- OV#12: look and a11y label of the clear-custom control.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (PLAN_REALITY), 1 unverified premise
- Architecture Review: 0 issues found
- Code Quality Review: 1 issue found (CQ1)
- Test Review: diagram produced, 1 gap identified (formatter row)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (added, D9)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 5 in this review (routed to design review)
- Outside voice: codex unavailable (sandbox blocks app-server init); native Claude Plan subagent completed (in-host), 14 findings
- Parallelization: 1 lane, 0 parallel / 1 sequential
- Lake Score: 6/6 (D3-D8 picked the 10/10-leaning option; D2 and D9 unscored)

## Suppressed findings (appendix)

- (confidence 4) Stale chip selection could be cleared on blank return; kept per decision 3 and OV#8 note.
- (confidence 3) Naming `EstimateChoice.none` vs `Optional.none`; choice is never optional.


---

# Design review (/plan-design-review, 2026-10-31)

Target: this plan, at dde7276. Report file: this file. Build from "Amended plan"
above plus "Design spec (approved)" below; where they disagree, the design spec wins.

**System audit:** no DESIGN.md (deferred by docs/TODOS.md until Backlog capture and
Plan have UI); calibration source is `TimelineStyle` (accent tint, `.secondary`,
`caption2.monospacedDigit()`, dark mode at ~2x opacity, `.snappy(duration: 0.2)`
with a reduced-motion cross-fade). UI scope: Backlog quick-entry chip row, Custom
Stepper + clear, backlog row estimate/marker; iPhone, iPad, Mac.

**Step 0:** 5/10. Interaction semantics strong; visuals deferred. Focus: all 7 passes (D1).

**Mockups:** none. The gstack designer is installed but has no OpenAI API key
("No OpenAI API key found"); text-only review. Fix: `$D setup` or `OPENAI_API_KEY`.

**Outside voices (D2):** Codex unavailable (sandbox blocks app-server init, same
session); Claude design subagent (in-host) completed: 11 findings (4 High, 7 Medium),
no hard rejections. `[single-model]`

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD:
═══════════════════════════════════════════════════════════════
  Check                                    Claude    Codex  Consensus
  ─────────────────────────────────────── ───────── ─────── ─────────
  1. Brand unmistakable in first screen?   NOT SPEC'D  —     single-model
  2. One strong visual anchor?             NO          —     single-model
  3. Scannable by headlines only?          YES         —     single-model
  4. Each section has one job?             NO          —     single-model
  5. Cards actually necessary?             YES(avoid)  —     single-model
  6. Motion improves hierarchy?            NOT SPEC'D  —     single-model
  7. Premium without decorative shadows?   NOT SPEC'D  —     single-model
  ─────────────────────────────────────── ───────── ─────── ─────────
  Hard rejections triggered:               none        —     —
═══════════════════════════════════════════════════════════════
```

Classifier: OPERATE (app UI). App UI rules apply; native system font is the
platform voice here, not a slop signal.

## Pass 1: Information Architecture — 6/10 → 8/10

Gap: five always-on chips above the field gave an optional control the same
weight as the primary action (subagent F1; original decision 2 left it open).

- **Issue 1 → 1B (auto-decided by plan-tune adjudicator; it overrode the 1A
  recommendation because hiding the row would hide a kept, armed selection).**
  The chip row stays always visible, directly above the field, but quiet:
  unselected chips are text-only in `.secondary`, and only the selected chip
  gets a fill. The field stays the anchor next to the keyboard.

```
Backlog (iPhone)
┌──────────────────────────────┐
│ Backlog                (nav) │ 1st: titles (primary)
│ Call the bank            30m │ 3rd: trailing estimate (.secondary)
│ Fix the bike light        ◌  │      or marker (subtle)
│ ...                          │
├──────────── .bar ────────────┤
│ 15m  30m (1h) 2h  Custom     │ quiet chips; only the selected one is filled
│ [ New task               ]   │ 2nd: the field, next to the keyboard
└──────────────────────────────┘
```
Re-rated 8/10: remaining IA gaps are visual specifics handled in later passes.

## Pass 2: Interaction States — 4/10 → 8/10

- **Issue 2 → 2A (auto-decided):** a blank return clears the choice as well
  (`choice = .none`), so an armed estimate can't carry over into a later, unrelated
  task. A failed save still keeps the draft and the choice. Replaces original
  decision 3's "blank return keeps the selection" and the OV#8 trade-off note.
- **Issue 3 → 3B (auto-decided; it overrode the 3A recommendation):** a failed save
  stays silent (draft and choice kept, logged), as quick-entry.md decided ("no alert
  in v1", disk-full class). Offered as a TODO below.
- **Issue 4 → 4A (auto-decided):** `tappingCustom()` from `.preset(n)` →
  `.custom(n)`; from `.none` → `.custom(45)`; from `.custom` → `.none`. The D4 test
  row "Custom from a preset → custom(45)" becomes "from .preset(60) → .custom(60)".
- **Issue 5 → 5A (auto-decided):** in custom mode the Custom chip stays visible and
  filled, with the Stepper after it; tapping the filled Custom chip clears. No
  separate clear control (supersedes the eng amended plan's "small clear control").

Interaction state table:

```
FEATURE           | LOADING | EMPTY                 | ERROR               | SUCCESS                         | PARTIAL / EDGE
------------------|---------|-----------------------|---------------------|---------------------------------|-------------------------------
Chip row          | n/a     | no chip filled        | n/a                 | tapped chip filled (accent)     | blank return: all chips unfilled (2A)
Custom            | n/a     | "Custom" unfilled     | n/a                 | Custom filled + Stepper "1h 15m"| at 15m / 12h: Stepper disables − / + (built in)
Capture           | n/a     | empty backlog: existing ContentUnavailableView, copy unchanged | save fails: field keeps text + chip, no message (3B) | row appears last with estimate, chips clear, field stays focused | title only, no chip: row shows marker
Backlog row       | n/a     | (see Capture/empty)   | n/a                 | "30m" trailing, .secondary      | 2-line title; "12h 30m" widest estimate (Pass 5)
```
Re-rated 8/10: the remaining state gap is the silent failure, which was explicitly declined (3B).

## Pass 3: User Journey — 6/10 → 8/10

```
STEP | USER DOES                          | USER FEELS                  | PLAN SPECIFIES?
-----|------------------------------------|-----------------------------|-----------------------------------------------
1    | Opens Backlog                      | "my list, calm"             | yes: titles first; quiet chips (1B)
2    | Taps field, types "Call the bank"  | in flow                     | yes: keyboard stays (D5), chips above field
3    | Taps 30m                           | quick, optional             | yes: chip fills; focus kept (D5/D6)
4    | Presses return                     | done, next                  | yes: row appears last with "30m", chips clear, field stays focused
5    | Types next task, no chip, return   | still fast, no form to fill | yes: row shows marker; capture never requires an estimate
6    | Taps 1h then Custom, + once        | fine-tuning, not restarting | yes: Custom seeds 1h → 1h 15m (4A)
7    | Return on empty field              | finished, clean slate       | yes: keyboard drops, chips clear (2A)
8    | Later scans the backlog            | sees what's sized           | yes: trailing estimates; marker on unsized rows
```
5-second: a list with a field, nothing demanding. 5-minute: chips speed up
sizing without slowing capture. Long-term: the markers show which tasks still need
an estimate before Plan Tomorrow.
Known dead end (accepted, spec-required): the marker can't be acted on until the
task detail view (next slice) or the Plan Tomorrow drop prompt exists.
Re-rated 8/10: the marker dead end is spec-mandated and closes with the next slice.

## Pass 4: AI Slop Risk — 6/10 → 8/10

Classifier OPERATE (app UI). Hard rejections: none. Litmus (own pass, evidence):
1 product unmistakable: n/a for a utility tab (nav title "Backlog") · 2 one anchor:
YES after 1B (field is the anchor, chips recede) · 3 scannable: YES (titles plus an
aligned trailing column) · 4 one job per section: YES after 1B (list = read, inset =
capture) · 5 cards: avoided · 6 motion: specified in Pass 5 · 7 premium without
shadows: YES, no shadows, quiet chips.

- **Issue 6 → 6A (auto-decided):** one private `EstimateChipStyle: ButtonStyle`,
  used on iOS, iPad and Mac. Label `.subheadline`; unselected = `.secondary` text,
  no fill; selected = `Color.accentColor` capsule with white text; pressed = 0.6
  opacity; capsule padding ~8 pt horizontal / ~6 pt vertical. The chips keep
  `.accessibilityAddTraits(.isSelected)` when selected (a custom style doesn't add
  it). Replaces `.bordered` / `.controlSize(.small)` / `.tint` from decision 5.
Re-rated 8/10.

## Pass 5: Design System Alignment — 4/10 → 8/10

No DESIGN.md (deferred per docs/TODOS.md); calibrated against `TimelineStyle`.
New components: `EstimateChipStyle`, `BacklogRow`, `BacklogStyle`; all use
existing vocabulary (accent color, `.secondary`, system text styles, `.snappy`).

- **Issue 7 → 7A (auto-decided; reopens eng D2 because the value count grew from
  2-3 to ~10):** new `DailyPlanner/Views/BacklogStyle.swift` enum next to
  `TimelineStyle`: chip font, chip padding, pressed opacity, chip hit height,
  marker font, trailing min width, row spacing; animations reference
  `TimelineStyle.tickAnimation` / `reducedTickAnimation`. Files: 7.
- **Issue 8 → 8A (auto-decided):** marker = `Image(systemName: "circle.dashed")`,
  font `.caption` (`BacklogStyle.markerFont`), `.foregroundStyle(.secondary)`, in
  the estimate's trailing slot; subtle by size, not by contrast (`.tertiary` is
  ~1.6:1). Check light and dark. The marker is hidden from accessibility; the
  row's label carries ", no estimate".
- **Issue 9 → 9A (auto-decided):** `BacklogRow` = `HStack(alignment:
  .firstTextBaseline)`: title `.lineLimit(2)`; trailing `Text(Estimate.short)`
  `.monospacedDigit()` `.foregroundStyle(.secondary)` or the marker, `.fixedSize()`,
  trailing-aligned in `frame(minWidth: trailingMinWidth)` (~52 pt,
  `@ScaledMetric`).
- **Issue 10 → 10A (auto-decided):** choice changes (chip fill, Custom stepper
  insert/remove, post-capture clear) animate with `reduceMotion ?
  TimelineStyle.reducedTickAnimation : TimelineStyle.tickAnimation`; the Stepper's
  value text uses `.contentTransition(.numericText())`. No scale, no bounce.
Re-rated 8/10: tokens are named and centralised; DESIGN.md itself remains a TODO.

## Pass 6: Responsive & Accessibility — 5/10 → 8/10

- **Issue 11 → 11A (auto-decided):** chip visual capsule ~30 pt; on iOS/iPadOS the
  tap area is `.frame(minHeight: BacklogStyle.chipHitHeight /* 44 */)` +
  `.contentShape(Rectangle())`; natural height on macOS. Stepper keeps its system size.
- **Issue 12 → 12A (auto-decided):** the chip row is always `ScrollView(.horizontal)`
  `{ HStack { chips; Custom (+ Stepper) } }`, `.scrollIndicators(.hidden)`,
  `.scrollDismissesKeyboard(.never)`, with a `ScrollViewReader` scrolling the selected
  chip / Stepper into view on choice change (animated per 10A). Replaces
  `ViewThatFits` (decision 6). At accessibility sizes the row grows in height with
  the text and scrolls sideways; nothing wraps or clips.
- **Issue 13 → 13A (auto-decided):** one layout at every width: chip row above the
  field, both on the `.bar`'s leading inset; no size-class breakpoint.

Already specified (carried): VoiceOver row label "title, 30 minutes" / "title, no
estimate"; chips "Estimate 15 minutes" + `.isSelected`; Stepper adjustable (D8);
Full Keyboard Access reaches chips (D7); focus contract (D5/D6); marker contrast (8A);
Reduce Motion (10A).
Re-rated 8/10: dark-mode marker contrast and AX-size layout still need on-device checks (listed in Verification).

## Pass 7: Unresolved Design Decisions

- **Issue 14 → 14A (auto-decided):** iOS only: `.sensoryFeedback(.selection,
  trigger: choice)` with a condition that fires only when the choice's case or preset
  changes (select, clear, Custom on/off), not on Stepper steps. Mac: none.

```
DECISION NEEDED                        | STATUS
---------------------------------------|-----------------------------------------
Chip row visibility                    | resolved 1B (always visible, quiet)
Stale armed estimate                   | resolved 2A (blank return clears)
Failed-save feedback                   | resolved 3B (silent) + TODO (issue 15)
Custom start value                     | resolved 4A (seed from preset)
Clearing custom                        | resolved 5A (tap selected Custom)
Chip look, Mac vs iOS                  | resolved 6A (shared capsule style)
Where tokens live                      | resolved 7A (BacklogStyle)
Marker look / contrast                 | resolved 8A
Row alignment / trailing column        | resolved 9A
Motion                                 | resolved 10A
Hit areas                              | resolved 11A
Overflow / layout swap                 | resolved 12A
Wide-window layout                     | resolved 13A
Haptics                                | resolved 14A
```
No open design decisions remain. Eng outside-voice items OV#5, #7, #9, #11c, #12
are closed by 12A, 11A, 6A, 4A and 5A.

## Design spec (approved, what to implement)

> **Superseded by "Final spec" at the end of this file.** Kept as review history.

Overrides the eng "Amended plan" where they differ.

- **Files (7):** eng's 6 plus `DailyPlanner/Views/BacklogStyle.swift` (7A).
- **EstimateChoice.tappingCustom():** `.preset(n)` → `.custom(n)`; `.none` →
  `.custom(45)`; `.custom` → `.none` (4A, 5A). Test rows updated: from `.preset(60)`
  → `.custom(60)`; from `.none` → `.custom(45)`; from `.custom(75)` → `.none`.
- **submitDraft():** blank → `draft = ""`, `choice = .none`, end editing (2A);
  success → as before; failure → keep draft and choice, log only (3B).
- **Chip row** (1B, 6A, 11A, 12A, 13A, 14A): always visible above the field, same
  leading inset at every width; `ScrollView(.horizontal)` with hidden indicators,
  `.scrollDismissesKeyboard(.never)`, `ScrollViewReader` scrolling the active
  control into view; chips 15m · 30m · 1h · 2h · Custom use `EstimateChipStyle`
  (`.subheadline`; unselected `.secondary` text with no fill; selected accent
  capsule with white text; pressed 0.6 opacity; ~30 pt visual, 44 pt hit area on
  iOS); custom mode = filled Custom chip + `Stepper` (value label
  `.contentTransition(.numericText())`); tap the selected chip (incl. Custom) to
  clear; iOS selection haptic on case changes only.
- **BacklogRow** (8A, 9A): `HStack(alignment: .firstTextBaseline)`; title
  `.lineLimit(2)`; trailing `Estimate.short` `.monospacedDigit()` `.secondary` or
  `circle.dashed` `.caption` `.secondary`, `.fixedSize()` in a ~52 pt
  `@ScaledMetric` minimum-width trailing column.
- **Motion** (10A): `TimelineStyle.tickAnimation` / `reducedTickAnimation` on choice changes.
- **Added verification:** dark mode: marker and estimate visible; AX5 text: chip
  row scrolls, active control scrolled into view, nothing clipped; iPhone: tap
  1h → Custom shows 1h; tap filled Custom clears; return on empty field clears the
  chips; haptic on chip tap, not on Stepper steps; iPad/Mac wide window: chips
  aligned to the field's leading edge.

## NOT in scope (design)

- Making the marker tappable: next slice (task detail view).
- "Same as last" sticky estimate: rejected by decision 3; revisit only if missed.
- Visible failed-save message: deferred to TODO (issue 15).
- DESIGN.md: still a TODO; BacklogStyle and TimelineStyle feed it.
- Mockups: designer has no OpenAI key; run `/design-review` on the built UI instead.

## What already exists (design)

`TimelineStyle` (accent, `.secondary`, `.snappy(0.2)` + reduced fade, Dynamic Type
via `@ScaledMetric`), `doneFeedback` haptic pattern (BlockView.swift), `.bar` inset
and `ContentUnavailableView` (BacklogView.swift), system `Stepper`.

## TODOS.md updates (design)

1 proposed, added (issue 15): "Show an inline message when saving a captured task
fails (currently silent, logged only)" under "1. Backlog (capture)".

## Implementation Tasks (design)
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T5 (P1, human: ~45min / CC: ~4min)** — Views — Add `BacklogStyle` and `EstimateChipStyle` (quiet unselected, accent selected, 44 pt iOS hit area)
  - Surfaced by: Pass 4 issue 6, Pass 5 issue 7, Pass 6 issue 11
  - Files: DailyPlanner/Views/BacklogStyle.swift, DailyPlanner/Views/BacklogView.swift
  - Verify: iPhone + Mac: chips look identical; selected chip is the only filled one; light and dark
- [ ] **T6 (P1, human: ~1h / CC: ~5min)** — Picker — Always-horizontal scroll row with scroll-to-active, Custom chip + Stepper, tap-selected-to-clear, selection haptic
  - Surfaced by: Pass 2 issue 5, Pass 6 issue 12, Pass 7 issue 14
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: AX5 text and iPhone SE width: no swap, active control visible; haptic on chips only
- [ ] **T7 (P1, human: ~20min / CC: ~2min)** — Support — `tappingCustom()` seeds from preset; blank return clears choice
  - Surfaced by: Pass 2 issues 2 and 4
  - Files: DailyPlanner/Support/Estimate.swift, DailyPlannerTests/EstimateTests.swift, DailyPlanner/Views/BacklogView.swift
  - Verify: EstimateTests rows; manual: 1h → Custom shows 1h; empty return clears chips
- [ ] **T8 (P2, human: ~30min / CC: ~3min)** — Row — first-baseline row, fixed trailing column, `.secondary` caption marker, motion
  - Surfaced by: Pass 5 issues 8, 9 and 10
  - Files: DailyPlanner/Views/BacklogView.swift, DailyPlanner/Views/BacklogStyle.swift
  - Verify: Estimates previews in light/dark; two-line title keeps the estimate on line 1

## Design Review Completion Summary

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md (TODO); UI: chip row, rows      |
  | Step 0               | 5/10 initial; all 7 passes (D1)              |
  | Pass 1  (Info Arch)  | 6/10 → 8/10 after fixes                      |
  | Pass 2  (States)     | 4/10 → 8/10 after fixes                      |
  | Pass 3  (Journey)    | 6/10 → 8/10 after fixes                      |
  | Pass 4  (AI Slop)    | 6/10 → 8/10 after fixes                      |
  | Pass 5  (Design Sys) | 4/10 → 8/10 after fixes                      |
  | Pass 6  (Responsive) | 5/10 → 8/10 after fixes                      |
  | Pass 7  (Decisions)  | 14 resolved, 0 deferred                      |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (5 items)                            |
  | What already exists  | written                                      |
  | TODOS.md updates     | 1 item proposed (added)                      |
  | Approved Mockups     | 0 generated, 0 approved (no OpenAI key)      |
  | Decisions made       | 15 added to plan (issues 1-15)               |
  | Decisions deferred   | 0                                            |
  | Overall design score | 4/10 → 8/10                                  |
  +====================================================================+
```

Plan is design-complete. Run /design-review after implementation for visual QA.
Note: design decisions 2A, 4A, 7A and 12A changed engineering details reviewed
earlier (blank-return rule, an EstimateChoice rule, a 7th file, no ViewThatFits).

### Unresolved Decisions
None.


---

# Eng review, re-run after design review (/plan-eng-review, 2026-10-31)

Target: this plan at dde7276 (origin/main unchanged). Scope: the design spec's
engineering changes (2A, 4A, 6A, 7A, 9A, 10A, 11A, 12A, 14A) on top of the approved
eng decisions (D2-D9), which stand.

## Scope Challenge (re-run)

- Complexity: 7 files, 6 new types (Estimate, EstimateChoice, BacklogRow,
  EstimatePicker, EstimateChipStyle, BacklogStyle). Gate tripped; no smaller
  arrangement keeps the approved decisions (7A requires BacklogStyle.swift).
- Scope record: feature answers: none proposed; structure: Original arrangement
  (D11, auto-decided by plan-tune adjudicator); accepted scope: 7 files as listed in
  the design spec, `EstimateChipStyle` lives in BacklogStyle.swift; pending remedies: R1.
- Scope Challenge result: scope accepted as-is.

REALITY: premise-table pass Stepper(value:in:step:) writes its binding directly and never calls a custom step function (SwiftUI API contract) docs/plans/backlog-estimates.md
REALITY: already-done pass origin/main still dde7276 DailyPlanner/Models/Todo.swift:81
REALITY: surface-check pass xcodebuild command verified earlier this session (76/11) project.yml:11
REALITY: binding-decisions pass D2-D9 honored; design 7A reopened D2 with recorded reason docs/plans/backlog-estimates.md
REALITY: numbers pass 7 files / 6 types counted from design spec [measured: plan] docs/plans/backlog-estimates.md
REALITY: deferred-asks pass no linked issue docs/TODOS.md:19
REALITY: pr-count pass one PR project.yml:1

## Section 1: Architecture (re-run)

1. R1 [P2] (confidence: 8/10) design spec "Custom mode = filled Custom chip +
   `Stepper`" + D8 "bound through a `Binding<Int>` ... rules and clamp stay in
   `stepped(by:)`": `Stepper(value:in:step:)` writes the bound value itself and
   never calls `EstimateChoice.stepped(by:)`, so the tested function would be dead
   code and the production path untested. Reviewer: Claude.

### R1: Route the Stepper through tested EstimateChoice code
Finding: R1, P2, 8/10, design spec + D8 accepted scope, Claude
Plan baseline: D8 approved: Stepper(value:in:step:) bound via a Binding<Int> "writes via EstimateChoice (rules and clamp stay in stepped(by:))".
Runtime evidence: SwiftUI's value-based Stepper increments/decrements the binding by `step` within `in:` and disables the control at the bounds; it has no hook for a custom step function. The onIncrement/onDecrement Stepper calls closures but has no built-in bound disabling.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 Stepper wiring | value binding + stepped(by:) (contradictory) | value binding whose setter calls `choice.settingCustom(n)`; `stepped(by:)` removed | `Stepper(onIncrement:onDecrement:)` calling `choice.stepped(by: ±1)` |
| Tested rule | stepped(by:) (unused) | `settingCustom(_:)`: only from `.custom`, clamps to range, no-op otherwise; table rows | stepped(by:) rows as approved |
| Bounds UI | system dims −/+ at bounds | system dims −/+ at bounds | no dimming (onIncrement API has none) |
| Autorepeat / VoiceOver | built in | built in | built in |
| D8, D4, design 4A/5A | approved | unchanged | unchanged |

Question D12:
D12 — How should the custom Stepper connect to the tested EstimateChoice rules?
Project/branch/task: daily-planner on claude/backlog-todos-planning-2ebe19, eng re-review of the estimate plan.
ELI10: The plan says the Stepper changes the value "through" EstimateChoice's tested `stepped(by:)` rule. But SwiftUI's Stepper doesn't work that way: given a value, it adds or subtracts 15 itself and never calls our function. So the tested code would never run in the app. Option A tests the function the Stepper actually calls (set the custom value, clamped). Option B makes the Stepper call our step function, but loses the greyed-out −/+ at the limits.
Stakes if we pick wrong: Tests pass while the real app path goes untested, or the control stops showing its limits.
Recommendation: A because it tests the exact code the Stepper runs and keeps the built-in limit dimming.
Completeness: A=9/10, B=8/10
Header: Stepper wiring
Options:
A) Value binding via settingCustom (recommended)
Stepper(value: Binding(get: choice.customMinutes ?? 45, set: { choice = choice.settingCustom($0) }), in: Estimate.range, step: Estimate.step); EstimateChoice.settingCustom(_:) clamps to range and only applies to .custom (no-op otherwise); stepped(by:) and its rows are replaced by settingCustom rows (60 → custom(60), 5 → 15, 800 → 720, on .none/.preset no-op). Effort: human ~20 min / CC ~2 min.
B) onIncrement/onDecrement via stepped(by:)
Stepper(onIncrement: { choice = choice.stepped(by: 1) }, onDecrement: { choice = choice.stepped(by: -1) }) with the value as label; stepped(by:) rows stay as approved; no automatic dimming at 15m/12h. Effort: human ~15 min / CC ~2 min.

State: approved
Actual answer: A) Value binding via settingCustom (D12, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: `Stepper(value: Binding(get: { choice.customMinutes ?? Estimate.customDefault }, set: { choice = choice.settingCustom($0) }), in: Estimate.range, step: Estimate.step)`. `EstimateChoice` gains `customMinutes: Int?` and `settingCustom(_:) -> EstimateChoice` (applies only to `.custom`, clamps to `Estimate.range`, no-op on `.none`/`.preset`); `stepped(by:)` is removed. EstimateTests: settingCustom rows (custom(45) set 60 gives custom(60); set 5 gives custom(15); set 800 gives custom(720); on .none and .preset(30) no-op) replace the stepped(by:) rows.
History: none

Dispositions: R1 accepted (D12). No other architecture issues: BacklogStyle and
EstimateChipStyle are view-layer only; Support/Models boundaries unchanged.

## Section 2: Code quality (re-run)

1. Correction (approved behavior, wrong mechanism; no question): design 14A says the
   haptic is for chip taps, "not on Stepper steps", but specifies
   `.sensoryFeedback(.selection, trigger: choice)` with a case-change condition.
   A successful capture and the 2A blank return also change the case (`.preset` →
   `.none`), so that trigger would tick on every capture. Mechanism: an
   `@State private var chipTaps = 0` in `EstimatePicker`, incremented in the preset and
   Custom button actions only; `.sensoryFeedback(.selection, trigger: chipTaps)` on iOS.
   Same approved behavior (14A).
2. Note: ScrollViewReader needs stable ids: chips `.id(preset)`, Custom `.id("custom")`;
   scroll in `.onChange(of: choice)` only when the new choice is not `.none`.

Dispositions: both recorded as required implementation of approved decisions.

## Section 3: Tests (re-run)

```
[+] Support/Estimate.swift — EstimateChoice (changed rules)
  ├── tappingCustom: .none → custom(45); .preset(60) → custom(60) (4A); .custom → .none (5A)  [PLANNED ★★★]
  ├── settingCustom (R1/D12): 60 → custom(60); 5 → 15; 800 → 720; .none/.preset no-op       [PLANNED ★★★]
  ├── tapping(preset:) select / same clears / other switches                               [PLANNED ★★★, unchanged]
  └── stepped(by:)                                                                          removed (R1)
[+] Views (blank return clears 2A, chipTaps haptic, scroll-to-active, chip style)           manual + previews
```
Regression: none new; CaptureTests.swift:28 nil-default guard still covers capture.
Value card: protects=Stepper writes go through the clamped settingCustom path; fails_when=binding writes .custom(n) directly or clamp removed; why_new=new function (R1); seam=none; no_claim=Stepper UI behavior (manual)
Tests made obsolete: the planned stepped(by:) rows (never written). Findings: 0 gaps.

## Section 4: Performance (re-run)

No issues found. One horizontal ScrollView with 5 chips; haptic and animation are per tap.

## Outside Voice (re-run)

Codex: unavailable (sandbox blocks app-server init, as in the first run).
Native fallback: Claude Plan subagent (in-host), completed in 276 s (limit 300 s).
11 findings: 1 High, 4 Medium, 6 Low.

Dispositions (required implementation or proof of approved behavior; no question):
- High: refocus wired by watching `choice` would undo 2A (blank return ends editing,
  then the choice change refocuses). → Refocus fires only from user-action callbacks
  (chip buttons, Custom chip, Stepper setter), never from `.onChange(of: choice)`.
  Verification added. (D5/D6 + 2A as approved.)
- Medium: D12 setter bypassed the refocus callback. → setter calls the picker's
  `onChange(choice.settingCustom($0))`. (D8 "Stepper changes go through the same path".)
- Medium: stale "build from this" sections. → consolidated into "Final spec" below;
  earlier sections marked superseded; the `.custom(75)` row replaced.
- Medium: D6 caret code not exercised by the planned Mac check. → checks added (Full
  Keyboard Access Tab path; unfocused field with draft); set the selection on the next
  main-queue turn if focus-gain select-all overrides it.
- Medium: Stepper buttons slide as the label grows. → D13 (new decision) below.
- Low: Stepper VoiceOver label/value (decision 11 consistency); `tapping(preset:)`
  from `.custom` row; Stepper scroll id; iPhone SE vertical-space check: all accepted.
- Low: settingCustom clamp rows test values the Stepper can't send: kept as defensive
  model rows; the wiring itself is covered by manual checks only (stated).
- Low: TODOS ticks: already in Changes §6 (tick both on ship); carried into Final spec.

### R2: Stepper value label width (new)
Finding: OV-rerun Medium #5, confidence 7/10, design spec Stepper label, outside voice (Claude subagent)
Question D13 (auto-decided): fixed-width value label vs value after the buttons.
State: approved
Actual answer: A) Fixed-width value label (D13, auto-decided by plan-tune adjudicator, 2026-10-31)
Accepted scope: Stepper label `Text(Estimate.short(minutes:)).monospacedDigit()` in `.frame(minWidth: BacklogStyle.stepperValueWidth, alignment: .trailing)`, `@ScaledMetric` sized for "10h 45m".

Approval readiness: PASS. Checked D11 (structure), R1/D12, R2/D13; corrections cite
approved D5, D6, D8, 2A, 11, 14A. Earlier approvals D2-D9 and design 1-15 carried.

## Final spec (build from this)

Single source for implementation. Supersedes "Amended plan" and "Design spec".

**Files (7):**
`DailyPlanner/Support/Estimate.swift` (new) · `DailyPlanner/Models/Todo.swift` ·
`DailyPlanner/Views/BacklogStyle.swift` (new) · `DailyPlanner/Views/BacklogView.swift` ·
`DailyPlannerTests/EstimateTests.swift` (new) · `DailyPlannerTests/CaptureTests.swift` ·
`docs/TODOS.md` (tick "Duration buttons…" and "Subtle marker…" on ship).

**Support/Estimate.swift**

```swift
enum Estimate {
    static let presets = [15, 30, 60, 120]
    static let customDefault = 45
    static let step = 15
    static let range = 15...720
    static func short(minutes: Int) -> String   // "15m", "1h", "1h 30m", "1h 1m"; fixed English
    static func spoken(minutes: Int) -> String  // "1 hour 30 minutes"; plain pluralisation
}

enum EstimateChoice: Equatable {
    case none, preset(Int), custom(Int)
    var minutes: Int? { get }
    var customMinutes: Int? { get }                      // only for .custom
    func tapping(preset: Int) -> EstimateChoice          // .preset(p) same → .none; anything else → .preset(p)
    func tappingCustom() -> EstimateChoice               // .none → .custom(45); .preset(n) → .custom(n); .custom → .none
    func settingCustom(_ minutes: Int) -> EstimateChoice // .custom only, clamped to range; no-op otherwise
}
```

**Models/Todo.swift:** `capture(title:estimateMinutes: Int? = nil, in:)`; non-positive → nil.

**Views/BacklogStyle.swift:** enum next to `TimelineStyle` with chip font
(`.subheadline`), chip padding (~8 h / ~6 v), pressed opacity 0.6, `chipHitHeight` 44
(iOS), `markerFont` `.caption`, `trailingMinWidth` (~52, `@ScaledMetric` at use site),
`stepperValueWidth` (sized for "10h 45m", `@ScaledMetric`), row spacing; and
`EstimateChipStyle: ButtonStyle` (unselected `.secondary` text no fill; selected
`Color.accentColor` capsule, white text; visual ~30 pt; iOS hit area
`.frame(minHeight: chipHitHeight)` + `.contentShape(Rectangle())`).

**Views/BacklogView.swift**

```
BacklogView           @State draft, @State choice: EstimateChoice, scrollTarget
├── List(backlog) { BacklogRow(todo:) }
│     HStack(.firstTextBaseline): title .lineLimit(2) | trailing column (minWidth trailingMinWidth):
│       estimate → Text(Estimate.short).monospacedDigit().foregroundStyle(.secondary)
│       none     → Image("circle.dashed").font(markerFont).foregroundStyle(.secondary), a11y hidden
│     row a11y: "title, 30 minutes" / "title, no estimate"
└── .safeAreaInset(.bottom) → QuickEntryField(text:, choice:, onReturn:)   (.bar, leading inset, all widths)
    ├── EstimatePicker(choice: EstimateChoice, onChange: (EstimateChoice) -> Void)
    │     ScrollViewReader { ScrollView(.horizontal) { HStack {
    │         15m 30m 1h 2h   Button → onChange(choice.tapping(preset:)), .id(preset)
    │         Custom          Button → onChange(choice.tappingCustom()), .id("custom")
    │         if .custom: Stepper(value: Binding(get: { choice.customMinutes ?? Estimate.customDefault },
    │                                           set: { onChange(choice.settingCustom($0)) }),
    │                             in: Estimate.range, step: Estimate.step) {
    │                       Text(Estimate.short).monospacedDigit()
    │                         .frame(minWidth: stepperValueWidth, alignment: .trailing)
    │                         .contentTransition(.numericText()) }
    │                     .accessibilityLabel("Custom estimate")
    │                     .accessibilityValue(Estimate.spoken(...)), .id("stepper")
    │     } } .scrollIndicators(.hidden) .scrollDismissesKeyboard(.never) }
    │     chips: EstimateChipStyle, label "Estimate 15 minutes", .isSelected when selected
    │     iOS: @State chipTaps += 1 in chip/Custom actions; .sensoryFeedback(.selection, trigger: chipTaps)
    │     scroll: in the chip/Custom/Stepper actions (not onChange(of: choice)):
    │       .custom → scrollTo("stepper", anchor: .trailing); .preset(p) → scrollTo(p); animated
    ├── QuickEntryField.handlePicker(new):            ← the ONLY refocus path
    │     withAnimation(reduceMotion ? reducedTickAnimation : tickAnimation) { choice = new }
    │     iOS:   focusRequest += 1
    │     macOS: if !isFocused { isFocused = true; caret to end of draft (next main-queue turn if needed) }
    └── field
          iOS:   KeyboardKeepingTextField(…, focusRequest:) → coordinator keeps lastFocusRequest;
                 on change → DispatchQueue.main.async { becomeFirstResponder() }
          macOS: TextField(text:, selection:) .focused($isFocused)
```

Refocus never observes `choice`: capture success and blank return change `choice`
without touching focus.

`submitDraft()`:
```
capture(title: draft, estimateMinutes: choice.minutes)
  ├── nil (blank) → draft = "", choice = .none (animated), return false (end editing; no refocus)
  ├── todo        → draft = "", choice = .none (animated), scrollTarget = todo.id, return true
  └── throws      → keep draft and choice, log only, return true
```

**Tests**
- EstimateTests:
  - `short`: 15, 45, 60, 61 → "1h 1m", 90, 120, 750, 0
  - `spoken`: 15, 60, 61, 150
  - presets inside `range`, multiples of `step`, `customDefault` not a preset
  - `tapping(preset:)`:
    - `.none` → `.preset(30)`
    - `.preset(30)` with 30 → `.none`
    - `.preset(30)` with 60 → `.preset(60)`
    - `.custom(60)` with 60 → `.preset(60)`
  - `tappingCustom()`:
    - `.none` → `.custom(45)`
    - `.preset(60)` → `.custom(60)`
    - `.custom(60)` → `.none`
  - `settingCustom`:
    - `.custom(45)` set 60 → `.custom(60)`
    - set 5 → `.custom(15)`
    - set 800 → `.custom(720)`
    - on `.none` and `.preset(30)`: no-op
- CaptureTests:
  - estimate 30 is stored and saved
  - 0 and -15 → nil
  - existing nil-default test (CaptureTests.swift:28) stays as the regression guard
- Baseline: 76 tests in 11 suites pass at dde7276. Run with:

  ```bash
  xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
  ```

  Run xcodegen + xcodebuild outside the sandbox.

**Manual verification**
- iPhone simulator, software keyboard shown (⌘K):
  - Focused field, tap 30m → keyboard stays.
  - Unfocused field, tap 30m → keyboard rises.
  - Hold + → autorepeats; the buttons don't shift.
  - Tap 1h, then Custom → shows 1h.
  - Tap the filled Custom → clears.
  - 30m selected, empty field, return → chips clear, and the keyboard drops and stays down.
  - Unfocused field, tap Stepper + → keyboard rises.
  - Haptic on chip taps only (not Stepper steps, not after capture).
  - Horizontal drag on the chip row keeps the keyboard.
- AX5 text on the smallest supported iPhone: the active control (incl. the Stepper) is scrolled into view, nothing clips, the list still shows rows.
- Dark mode: marker and estimates are visible.
- Mac:
  - "Call the" + click 30m + " bank" → "Call the bank".
  - Full Keyboard Access on: "Call the", Tab to 30m, Space, " bank" → "Call the bank".
  - Unfocused field with draft "Call the": click 30m, type " bank" → text appended.
  - 30m selected, empty field, return → field stays unfocused.
- iPad / Mac wide window: chips aligned to the field's leading edge.
- VoiceOver:
  - Rows read "title, 30 minutes" / "title, no estimate".
  - Chips read "Estimate 15 minutes", selected.
  - Stepper reads "Custom estimate, 1 hour 15 minutes", adjustable.
- Relaunch: estimates persist.

## Implementation Tasks (re-run)
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T9 (P1, human: ~20min / CC: ~2min)** — Support — Replace `stepped(by:)` with `settingCustom(_:)` and `customMinutes`; pin `tapping(preset:)` from `.custom`
  - Surfaced by: Section 1 R1 (D12); outside voice Low (preset-from-custom row)
  - Files: DailyPlanner/Support/Estimate.swift, DailyPlannerTests/EstimateTests.swift
  - Verify: `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **T10 (P1, human: ~30min / CC: ~3min)** — QuickEntryField — Refocus only via `handlePicker` (chip, Custom, Stepper setter), never on `choice` changes
  - Surfaced by: outside voice High + Medium (2A interaction, D12 setter)
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: iPhone: empty-field return with 30m keeps keyboard down; Mac: field stays unfocused
- [ ] **T11 (P2, human: ~20min / CC: ~2min)** — Picker — Fixed-width Stepper value, a11y label/value, scroll ids incl. Stepper, `chipTaps` haptic
  - Surfaced by: D13; Section 2 corrections; outside voice Lows
  - Files: DailyPlanner/Views/BacklogView.swift, DailyPlanner/Views/BacklogStyle.swift
  - Verify: hold + at AX5: buttons stay put and visible; VoiceOver reads the Stepper
- [ ] **T12 (P2, human: ~15min / CC: ~2min)** — macOS field — Caret-at-end after focus gain (defer a turn if needed)
  - Surfaced by: outside voice Medium (D6 not exercised)
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: Full Keyboard Access Tab path and unfocused-draft click both append " bank"

Earlier tasks T1-T8 remain, read against the Final spec (T1's `stepped(by:)` rows → T9).

## Completion summary (re-run)

- Step 0: Scope Challenge — scope accepted as-is (D11 confirms 7 files / 6 types)
- Reality rows: 7/7 emitted, 0 unverified premises
- Architecture Review: 1 issue found (R1)
- Code Quality Review: 0 new issues (2 mechanism corrections to approved decisions)
- Test Review: diagram produced, 0 gaps identified
- Performance Review: 0 issues found
- NOT in scope: unchanged (first run + design review)
- What already exists: unchanged
- TODOS.md updates: 0 items proposed
- Failure modes: 0 critical gaps flagged (refocus-after-blank-return closed by T10)
- Unresolved decisions: 0
- Outside voice: codex unavailable (sandbox); native Claude Plan subagent completed (in-host), 11 findings
- Parallelization: 1 lane, sequential
- Lake Score: 2/2 (D12, D13 picked the recommended option)

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex (unavailable) → native Claude Plan subagent, auto in /plan-eng-review | Independent 2nd opinion | 2 | unavailable (in-host fallbacks completed) | run 1: 14 findings; re-run: 11 findings |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 2 | ISSUES OPEN (issues found and resolved into Final spec) | 1 issue, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 1 | CLEAR | score: 4/10 → 8/10, 15 decisions |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex unavailable in all plan-review phases (sandbox blocks app-server init); native in-host Claude subagents completed (eng run 1: 14, design: 11, eng re-run: 11 findings); no external-provider coverage.
- **VERDICT:** DESIGN CLEARED; eng review has 0 unresolved decisions and 0 critical gaps but logs issues_open because it found and resolved 1 issue; plan is ready to implement from "Final spec".

NO UNRESOLVED DECISIONS
