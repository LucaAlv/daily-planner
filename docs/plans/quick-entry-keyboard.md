# Plan: Tab through the estimate chips, and keep backlog drags out of text fields

Branch: `claude/quick-entry-keyboard-1c7b28` · Base: `main` @ 6cb0337 (⌘N shipped in #33)

TODOs (`docs/TODOS.md`):

> **1. Backlog (capture):** Tab from the quick-entry field to the estimate
> chips, and each further Tab steps through 15m · 30m · 1h · 2h · Custom (⇧Tab
> back); return still saves the task with the chosen estimate. Decide whether
> Tab selects the chip it lands on or only focuses it (space to pick), and what
> Tab does on Custom's Stepper. Hardware keyboard only (Mac, iPad, iPhone with
> a keyboard)

> **Plan tomorrow:** A backlog row dragged onto a text field (quick entry, task
> detail) inserts the task's raw UUID: drags are visible only to this process,
> but it still counts as text (plan R13)

Spec (`docs/SPEC.md`): "A quick-entry field that is always visible. Type a
title, press return, and the task is saved." · "Optional duration buttons when
adding a task: **15m · 30m · 1h · 2h · custom**." · Device layout, iPad / Mac
input: "Drag & drop, keyboard shortcuts (⌘N new task, return to save)".
Principle: "Capture must be instant."

R13 (`docs/plans/plan-tomorrow.md`, red-team pass): "A pane row dragged onto a
`TextField` (quick entry, task detail) inserts the raw UUID." The fix it named:
"a private UTType checked in `validateDrop` with `hasItemsConforming(to:)`,
which needs an exported type declaration (Info.plist through `project.yml`,
the D3 cost)."

## Goal

1. **Keyboard estimates.** With a hardware keyboard, the user types a title,
   presses Tab to step the estimate (15m, 30m, 1h, 2h, Custom, none), and
   presses return. The task is saved with that estimate, and the field clears
   and keeps focus, as it does now. The caret never leaves the field, so the
   brain-dump flow stays type → Tab → return.
2. **R13.** Dragging a Plan-tab backlog row onto any text field in the app
   inserts nothing. Dropping it on tomorrow's timeline works as it does now.

Both ship in one PR, as two commits: the drag payload change touches no
quick-entry code, so it can be reverted alone.

## Ownership (parallel batches)

This batch owns the Backlog quick-entry files, `EstimatePicker.swift` and
`PlanDragItem.swift`. Files touched here and who else might touch them:

| File | Note |
| --- | --- |
| `Views/BacklogView.swift` | This batch (`QuickEntryField`, `KeyboardKeepingTextField`) |
| `Views/EstimatePicker.swift` | This batch (scroll-into-view only, D6) |
| `Support/Estimate.swift` | Not claimed by anyone. Additive: `EstimateKey`, `EstimateChoice.pressing(_:)`, `spoken` |
| `Support/PlanDragItem.swift` | This batch |
| `Views/DayTimeline.swift` | **Not ours, and no other batch claims it.** Three lines in `TimelineDropDelegate` and `dropTarget` (D8). "Plan today" may change drop rules in the same delegate, so this goes in the shared notes for that batch |
| `project.yml` | Shared. Adds `info:` to the app target (D8). A one-hunk conflict at worst |
| `.gitignore` | Ignores the generated `DailyPlanner/Info.plist`, as it ignores the generated project |
| `DailyPlannerTests/EstimateTests.swift`, `PlanDragItemTests.swift` | This batch |

Nothing here touches `PlanView`, `PlanTomorrowView`, `RootView`, `ReviewView`,
`Review`, `Plan`, `DayClock`, `SettingsView`, `CalendarEventStore`,
`CalendarEvent` or `EventView`.

## How Tab behaves today, per platform

Checked against Apple's docs and forum answers (not yet on a device; the spike
T0 confirms each point):

- **Mac.** Tab in a text field moves to the next key view. Buttons are in that
  loop only when System Settings › Keyboard › Keyboard navigation is on
  (Apple's `FocusInteractions.activate`: focus-driven activation "only
  possible when all-controls keyboard navigation is enabled"). So today Tab
  from quick entry skips the chips unless that setting is on.
  `.onKeyPress(.tab)` on a focused view gets plain Tab, but **the system takes
  ⇧Tab before SwiftUI sees it**. Apple's DTS answer is to use
  `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` instead, checking
  keyCode 48 and returning nil to swallow the event.
- **iPad, and iPhone with a keyboard.** Tab moves between focus groups. A
  button takes keyboard focus only with Full Keyboard Access on. The iOS
  quick-entry field is our own `UITextField` (`KeyboardKeepingTextField`), so
  SwiftUI's `.onKeyPress` and `@FocusState` don't reach it. UIKit's hook is a
  `UIKeyCommand` with `wantsPriorityOverSystemBehavior = true`, which runs
  before text input and focus movement. Forum reports say it doesn't always
  win for Tab, so `pressesBegan` is the fallback. Key commands fire only for
  hardware keys, so the on-screen keyboard is unaffected, which is the scope
  the TODO asks for.
- **`focusSection()`** (macOS 13+, tvOS) only groups views for directional
  focus. It doesn't order Tab, and D1 never moves focus, so it isn't used.

## Decisions

Decided with the user on 2026-11-13; each was the recommended option.

- **D1: Tab selects the chip; the caret stays in the field.** The field takes
  Tab and ⇧Tab and changes `choice` instead of moving focus. The cycle is
  none → 15m → 30m → 1h → 2h → Custom → none and wraps around. ⇧Tab runs the
  cycle backwards, so ⇧Tab from none gives Custom. A step starts from whatever
  is selected, so after a click on 1h, Tab gives 2h. Return saves with the
  selected estimate exactly as it does now, because focus never left the
  field. Typing keeps landing in the title, and nothing depends on the
  Keyboard navigation or Full Keyboard Access settings.
  - Tab into Custom always starts at `Estimate.customDefault` (45m), from
    either direction. A click on Custom after a click on 2h starts at 2h, so
    the Stepper fine-tunes it (`tappingCustom`). Passing 2h on the way to
    Custom with Tab is incidental, so that rule doesn't carry over.
  - Accepted cost: Tab and ⇧Tab can't move focus out of quick entry. Tab with
    ⌃, ⌥ or ⌘ held is left alone, so on the Mac ⌃Tab still moves focus on
    (the system's way out of fields that use Tab; T0 checks it). A click or
    tap still moves focus anywhere.
  - Rejected: Tab moves focus onto the chips and Space picks. That needs
    `.focusable` forced on every chip, Return and typed letters forwarded from
    a focused chip, and separate focus handling between SwiftUI chips and the
    UIKit field on iPad.
- **D2: ↑/↓ step Custom by 15 minutes.** While Custom is selected, ↑ and ↓ in
  the field step it by `TimeGrid.step`, clamped to `Estimate.range`
  (15m–12h), through `EstimateChoice.settingCustom`. Holding the key repeats.
  At a limit the key is still consumed, so the caret doesn't jump. With no
  estimate or a preset selected, ↑/↓ keep their usual caret moves. The
  Stepper is never a Tab stop: Tab from Custom goes to none.
- **D3: Hardware keyboard only.** No change for the on-screen keyboard.
  iPad's on-screen Tab key keeps doing whatever UIKit does now, which T0
  writes down.
- **D4: One key path per platform.**
  - **Mac:** a local `NSEvent` keyDown monitor for Tab, ⇧Tab, ↑ and ↓
    (keyCodes 48, 126, 125). It is installed while the field is focused and
    removed when focus goes and on disappear. It acts only when all of these
    hold, and otherwise returns the event untouched:
    - the event's window is the field's window (`HostWindow` +
      `HostWindowReader`, as ⌘N uses);
    - that window's first responder is a field editor
      (`NSTextView.isFieldEditor`);
    - neither ⌃, ⌥ nor ⌘ is held;
    - the field editor has no marked text, so an input method composing
      Japanese or Chinese keeps Tab and the arrows.

    Why not `.onKeyPress`: it never sees ⇧Tab on the Mac, and two mechanisms
    for one feature would be worse than one.
  - **iOS:** `KeyboardKeepingTextField` makes a small `UITextField` subclass
    whose `keyCommands` are Tab, ⇧Tab, ↑ and ↓, each with
    `wantsPriorityOverSystemBehavior = true`.
    `canPerformAction(_:withSender:)` returns false when the key isn't ours
    right now (marked text, or ↑/↓ without Custom), so UIKit's own behaviour
    runs instead. Fallback if T0 shows Tab still going to the focus system:
    handle the same keys in `pressesBegan`/`pressesEnded` and call `super`
    for keys that aren't ours.
- **D5: The rules live in Support and are tested.** `EstimateKey` (`.tab`,
  `.backTab`, `.up`, `.down`) and `EstimateChoice.pressing(_:) ->
  EstimateChoice?`. Nil means the key isn't an estimate key in this state, so
  the field keeps it. The views only map platform key events to
  `EstimateKey`. A preset outside `Estimate.presets` can't come from quick
  entry; if one does, it steps like none.
- **D6: `QuickEntryField` owns the keys; `EstimatePicker` keeps its
  contract.** The picker still never sets `choice`. `QuickEntryField` holds
  the binding, so it applies the key result with
  `BacklogStyle.choiceAnimation`, like a click. A keyboard step doesn't
  refocus anything (`handlePicker`'s `requestFocus` isn't involved) and plays
  no haptic, since `chipTaps` drives that.
  - The picker's one change: it scrolls the selected chip, or the Stepper,
    into view whenever `choice` changes, through `.onChange(of: choice)`,
    instead of only from its own taps in `change(to:)`. At large text sizes
    Tab to Custom then stays visible. Task detail and the estimate prompt
    change `choice` only through the picker, so they see no difference. A
    capture clears to none, which doesn't scroll, as now.
- **D7: VoiceOver hears each keyboard step.** Each key that changes the
  choice posts an announcement: "Estimate 30 minutes", "Custom estimate 1
  hour 15 minutes", "No estimate" (`EstimateChoice.spoken`, tested). It uses
  default priority, so holding ↑ should speak the latest value rather than
  queue every step (checked in VoiceOver). Clicks need no announcement,
  because the chip's `.isSelected` trait already reads.
- **D8: R13 is fixed on the drag item, with a private declared type.**
  - `PlanDragItem` exports `UTType.planDragItem`
    (`de.lucaveh.DailyPlanner.plan-drag-item`, conforming to `public.data`)
    through a `DataRepresentation` that carries the UUID string's UTF-8
    bytes. It stays `.visibility(.ownProcess)`. `init(string:)` and its tests
    stay.
  - It is no longer plain text, so no text field (UIKit, AppKit or SwiftUI,
    now or later) accepts it.
  - The type is declared in `UTExportedTypeDeclarations` through
    `info.properties` in `project.yml`. XcodeGen writes
    `DailyPlanner/Info.plist` and sets `INFOPLIST_FILE`, and
    `GENERATE_INFOPLIST_FILE: YES` stays, so Xcode merges the `INFOPLIST_KEY_*`
    settings into it. The file is generated from `project.yml`, so it's
    gitignored like the project.
  - `DayTimeline` takes `.onDrop(of: [.planDragItem])`, and `validateDrop` and
    `performDrop` look for `.planDragItem` instead of `.plainText`. Foreign
    text is now refused by type before it can reach `performDrop`, which also
    closes the gap the plan-tomorrow status noted ("`hover` stays set after a
    cancelled drag, so foreign text can pass until the next drop").
  - `hover != nil` stays, so a row from a second Mac window is still refused.
    That is its own TODO, which this makes easier later.
  - The drop stays `.copy`.
  - Rejected: exporting generic `.data` (no Info.plist, but the timeline's
    type check would match nearly any drag); making each text field refuse
    the drag (SwiftUI's `TextField` has no API for it, and every new field
    would bring the bug back).

## Changes

### 1. `Support/Estimate.swift`

```swift
/// A hardware key quick entry turns into an estimate change.
nonisolated enum EstimateKey: Sendable { case tab, backTab, up, down }

extension EstimateChoice {
    /// Tab: none → 15m → 30m → 1h → 2h → Custom (45m) → none; ⇧Tab backwards.
    /// ↑/↓: step Custom by `TimeGrid.step`, clamped. Nil when the key isn't an
    /// estimate key in this state (↑/↓ without Custom), so the field keeps it.
    func pressing(_ key: EstimateKey) -> EstimateChoice?

    /// "Estimate 30 minutes", "Custom estimate 45 minutes", "No estimate".
    var spoken: String { get }
}
```

### 2. `Views/BacklogView.swift`

- `QuickEntryField` gets `handleKey(_ key: EstimateKey) -> Bool`: it calls
  `choice.pressing(key)`. On nil it returns false. Otherwise it sets `choice`
  with the choice animation, posts the D7 announcement if the choice changed,
  and returns true.
- macOS branch: a `HostWindow` with a background `HostWindowReader`, and the
  D4 monitor added and removed in `.onChange(of: isFocused)` and
  `.onDisappear`. The monitor token lives in `@State`.
- iOS branch: `KeyboardKeepingTextField` gains `onKey: (EstimateKey) -> Bool`
  and `canHandle: (EstimateKey) -> Bool` (or one closure returning the
  result; settle it while building). `makeUIView` builds the subclass
  (`EstimateKeyTextField`, private) with the key commands from D4. The
  coordinator keeps `parent` current as it does now.

### 3. `Views/EstimatePicker.swift`

The scroll moves from `change(to:proxy:)` to `.onChange(of: choice)` (D6).
`change(to:)` only reports.

### 4. `Support/PlanDragItem.swift`

`import UniformTypeIdentifiers`, `extension UTType { static let planDragItem
= UTType(exportedAs: "de.lucaveh.DailyPlanner.plan-drag-item", conformingTo:
.data) }`, and a `DataRepresentation(contentType: .planDragItem)` replaces the
`String` proxy. The importer throws on bytes that don't parse, as now. The doc
comment changes: the payload is a private type, not text.

### 5. `Views/DayTimeline.swift`

The three `.plainText` uses in `TimelineDropDelegate` and `dropTarget` become
`.planDragItem`. The comments that mention text change with them.

### 6. `project.yml`, `.gitignore`

```yaml
    info:
      path: DailyPlanner/Info.plist
      properties:
        UTExportedTypeDeclarations:
          - UTTypeIdentifier: de.lucaveh.DailyPlanner.plan-drag-item
            UTTypeDescription: Daily Planner task
            UTTypeConformsTo: [public.data]
```

The test target needs no declaration: the tests compare type identifiers, and
a hostless bundle can't register types anyway. If the build reports two
commands producing `Info.plist`, move the file out of `DailyPlanner/` (for
example `Config/DailyPlanner-Info.plist`).

### 7. Tests (hostless, Swift Testing)

`EstimateTests.swift`, a new `EstimateKeyTests` suite:

- Tab from none runs 15, 30, 60, 120, custom(45), none.
- ⇧Tab from none runs custom(45), 120, 60, 30, 15, none.
- Tab from custom(90) → none; ⇧Tab from custom(90) → preset(120).
- Tab from preset(60) → preset(120), so a click followed by Tab continues
  from it.
- ↑ on custom(45) → custom(60); ↓ on custom(60) → custom(45).
- ↓ on custom(15) → custom(15), and ↑ on custom(720) → custom(720): handled
  and clamped, not nil.
- ↑/↓ on none or preset(30) → nil.
- An off-list preset (preset(45)) steps like none.
- `spoken` for none, preset(30) and custom(75).

`PlanDragItemTests.swift`:

- The round trip goes through `.planDragItem` instead of `.utf8PlainText`.
- `exportedContentTypes(visibility: .ownProcess) == [.planDragItem]`, and no
  exported type conforms to `.text`. This is the R13 regression test: going
  back to a `String` proxy exports `.utf8PlainText` and fails it.
- `.all` still exports nothing.
- Importing "Buy milk" bytes still throws.

### 8. Docs

- `docs/TODOS.md`: tick both items when the PR merges. Reword "Drag a backlog
  row between two Mac windows": foreign text is now turned away by type, so
  only the `hover` check refuses the second window.
- `docs/plans/plan-tomorrow.md`: one dated status line under R13 pointing
  here.

## Tasks

- [ ] **T0 spike (throwaway, not committed)**
  - **S1, Mac:**
    - Does a local monitor see Tab, ⇧Tab, ↑ and ↓ in the quick-entry field
      before the field editor, and does returning nil swallow them?
    - Does ⌃Tab still move focus out?
    - With an inline prediction showing (macOS 14+), what does Tab do, and
      does `hasMarkedText()` report the prediction?
  - **S2, iPad simulator** (I/O › Keyboard › Connect Hardware Keyboard):
    - Do key commands with priority get Tab, ⇧Tab, ↑ and ↓ in the
      `UITextField` ahead of the focus system, with Full Keyboard Access both
      off and on?
    - If not, does `pressesBegan`?
    - What does iPad's on-screen Tab key do today?
  - **S3, both platforms:** with the private type declared, does a row still
    drop on the timeline (ghost, pill, block created)? Is it refused by
    another window's quick entry on the Mac, and by quick entry on iPad
    (drag with one finger, tap Backlog in the sidebar with another)?
- [ ] **T1** `EstimateKey`, `pressing`, `spoken`, and `EstimateKeyTests`.
- [ ] **T2** Mac key path in `QuickEntryField` (D4, D6, D7).
- [ ] **T3** iOS key path in `KeyboardKeepingTextField` (D4, D6, D7).
- [ ] **T4** `EstimatePicker` scroll on `onChange(of: choice)`.
- [ ] **T5** R13: `PlanDragItem` type, `project.yml` `info:`, `.gitignore`,
  `DayTimeline` drop types, `PlanDragItemTests`. Separate commit.
- [ ] **T6** Docs (section 8), then the manual checks below.

## Risks

- **R1: ⇧Tab on the Mac.** The system takes it before SwiftUI, so D4 uses a
  local monitor. If the monitor misses it too (S1), the fallback is wrapping
  the Mac field in an `NSTextField` representable whose delegate handles
  `insertTab:`/`insertBacktab:`/`moveUp:`/`moveDown:`. That costs a rewrite of
  the ⌘N caret code, which reads `firstResponder as? NSTextView`.
- **R2: Two Mac windows.** Each window keeps its own `@FocusState`, so both
  quick-entry fields can count as focused, and a window-agnostic monitor
  would change both windows' chips. The window check in D4 prevents it, and
  the Mac checks cover it. A second `HostWindowReader` in the same window
  lists that window twice in `HostWindow.windows`. ⌘N only uses `contains`
  and `first(where:)` on that list, so the duplicate changes nothing.
- **R3: Input methods.** Tab and the arrows pick candidates while text is
  composed. D4 passes them through whenever there's marked text.
- **R4: Inline predictions.** Apple documents Space for accepting an inline
  prediction on the Mac; third-party guides list Tab too. If S1 shows the
  prediction can be detected, Tab passes through while one shows. If it
  can't, Tab steps the estimate and Space still accepts. Write the outcome
  into this plan.
- **R5: iPad Tab priority.** `wantsPriorityOverSystemBehavior` is reported as
  unreliable for some keys. The fallback is `pressesBegan` (D4). Full
  Keyboard Access may still claim Tab; if so, the iPad behaves as before
  while it's on, which is acceptable and gets written down.
- **R6: Tab no longer leaves quick entry** (accepted in D1). Keyboard-only
  Mac users use ⌃Tab or a click. Nothing in quick entry needs Tab to reach it
  anymore.
- **R7: Info.plist merge.** `INFOPLIST_FILE` together with
  `GENERATE_INFOPLIST_FILE` should merge the generated keys (display name,
  calendar usage string, iPad orientations). The checks read the built app's
  plist with `plutil -p` to confirm the calendar string and the type
  declaration are both there. A wrong merge would lose calendar access
  silently.
- **R8: Merge conflicts.** `project.yml` (any batch adding `info:` or keys)
  and `DayTimeline.swift`'s drop delegate ("Plan today" may change drop
  rules). Both hunks are small, and the second goes in the shared notes.
- **R9: Pregate cost.** A `DailyPlanner/**` commit triggers the macOS test
  build, so view edits are batched per task.

## Out of scope

- Tab in task detail. Its title field keeps the system's Tab (next field),
  and its estimate saves on every click, so stepping through presets there
  would write each one.
- Keys in the estimate prompt (Plan Tomorrow), and ⌘1–⌘4 shortcuts.
- iPad's on-screen Tab key (D3).
- Dragging a row between two Mac windows (its own TODO).
- A hint that Tab steps the estimate. Revisit with TipKit, as the Today hint
  TODO does.

## Verification

- **Unit tests:** `xcodegen generate && xcodebuild test -scheme DailyPlanner
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`. The baseline at
  6cb0337 passes first, then the new suites pass. The iOS simulator build
  succeeds.
- **Mac, Keyboard navigation off, then on:**
  - Type "Call the bank" and press Tab twice: 30m is highlighted and the caret
    is still after "bank". Type " now": it appends. Return saves "Call the
    bank now" with 30m, and the field is empty and focused.
  - Six Tabs from none come back to none. ⇧Tab from none gives Custom 45m.
    ↑ three times gives 1h 30m; holding ↑ runs up and stops at 12h; ↓ at 15m
    stays.
  - With 1h selected, ↑/↓ move the caret as before. Click 1h, then Tab: 2h.
  - In a narrow window, Tab to Custom scrolls the Stepper into view.
  - Two windows with focused quick entry: Tab in one changes only that
    window.
  - Japanese input mid-composition: Tab and the arrows go to the input
    method.
  - An inline prediction showing: record what Tab does (R4).
  - ⌃Tab leaves the field. ⌘N, then Tab, works.
  - Task detail's title field: Tab moves to the next field, as before.
  - VoiceOver: each Tab and ↑ speaks the new estimate.
- **iPad simulator, hardware keyboard connected, Full Keyboard Access off then
  on:** the same sequence, plus the largest accessibility text size (the
  selected chip scrolls into view) and ⌘N then Tab.
- **iPhone simulator with a hardware keyboard:** Tab twice, then return,
  saves with 30m. With the on-screen keyboard nothing changes.
- **R13:**
  - Mac, two windows (Plan in one, Backlog in the other): drop a row on the
    other window's quick entry, then on a task's title and notes. Nothing is
    inserted, and the cursor shows the drop is refused.
  - Drop the row on its own timeline: ghost, pill and block as before, and the
    estimate prompt for a task without an estimate.
  - Drag text from TextEdit onto the timeline: refused, and TextEdit keeps
    its text.
  - iPad: drag a row, tap Backlog with a second finger, and drop it on quick
    entry: refused. A timeline drop still works.
  - `plutil -p` on the built app's `Info.plist` shows both
    `UTExportedTypeDeclarations` and `NSCalendarsFullAccessUsageDescription`,
    and the console shows no "expected to be declared" warning.
  - Observation only: what a Backlog-tab reorder drag inserts when dropped on
    quick entry.
