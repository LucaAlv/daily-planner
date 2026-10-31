# Plan: Backlog quick-entry field

TODO (docs/TODOS.md, "1. Backlog (capture)", item 1):
> Always-visible quick-entry field: type a title, press return, task is saved

Spec (docs/SPEC.md, "1. Backlog (capture)"): "A quick-entry field that is always
visible. Type a title, press return, and the task is saved." Principle: "Capture
must be instant. Adding a task never requires a date, time or duration."

## Goal

On the Backlog screen, a text field is always on screen (empty backlog or long
list, iPhone/iPad/Mac). Type a title, press return: a `Todo` is created, saved,
appears at the end of the backlog, the field clears and keeps focus so the next
task can be typed right away (brain-dump flow).

## Decisions

1. **Field position: pinned at the bottom** via `.safeAreaInset(edge: .bottom)`
   on the container that holds *both* the empty state and the list, so it stays
   visible when the backlog is empty and when the list scrolls. Bottom sits
   next to the keyboard on iPhone and near the thumb.
2. **New tasks are appended.** `backlogSortIndex = max(open todos' index) + 1`
   (0 when there are none). The backlog sorts ascending by
   `(backlogSortIndex, createdAt)`, so a new task lands last, right above the
   field it was typed into. Using max+1 (instead of relying on `createdAt` with
   index 0) keeps working once drag-to-reorder assigns real indices. The max is
   taken over all open todos, not just the backlog, so a scheduled task that
   later falls back into the backlog doesn't jump behind new captures in a
   surprising way.
3. **Title handling:** trim leading/trailing whitespace and newlines. Blank
   input creates nothing. Inner whitespace is kept.
4. **Rapid entry:** after a successful submit the field clears and focus is
   re-asserted (`@FocusState`), so the keyboard stays up on iOS. Submitting an
   empty field ends focus and dismisses the keyboard, the natural way out of
   brain-dump mode. *(Eng review D3)* Re-focusing in `onSubmit` can make the
   keyboard bounce on iOS (forum reports, unconfirmed on iOS 26). Check on the
   iPhone simulator; only if it visibly bounces, switch to
   `TextField(axis: .vertical)` and turn a typed newline into submit
   (iOS only via `#if os(iOS)`, since return behaves differently in vertical
   fields on macOS; a pasted multi-line string is split at the first newline
   rather than stored with embedded newlines).
   *Outcome:* on the iOS 26.2 simulator the keyboard bounced (hidden and back,
   ~0.8 s per return). The vertical-field fallback stopped the bounce but lost
   and duplicated captures: clearing the binding mid-edit never reached the
   field, so the next keystroke sent the old text back. iOS now uses a
   `UITextField` wrapper whose `textFieldShouldReturn` returns false and
   resigns only on an empty submit; macOS keeps the SwiftUI field.
5. **Saving: explicit `context.save()`** right after insert, so "press return
   = saved" holds even if the app is killed seconds later (autosave timing is
   not guaranteed). If the save throws: remove the inserted todo from the
   context, keep the typed text in the field (nothing is lost), log the error
   with `os.Logger`. No alert in v1; a local SQLite save failing is a
   disk-full-class event.
6. **Scroll to the new task** *(Eng review D2)*: one `ScrollViewReader`
   wraps the whole content (empty state, list and the inset field). After a
   successful capture, `submit` records the new id in `scrollTarget`; the
   reader scrolls (animated) in `.onChange(of: backlog.last?.id)` once `@Query`
   has re-rendered and the row exists. Scrolling straight after `save()` would
   do nothing, because the row isn't in the list yet.
7. **Logic lives in Models, the view stays thin.** The test target is hostless
   and compiles only `DailyPlanner/Models` and `DailyPlanner/Support`
   (project.yml), so trimming, the blank check, sort index and insert/save go
   into a `Todo` static function that tests can call directly.

## Changes

### 1. `DailyPlanner/Models/Todo.swift`: capture function

```swift
// MARK: - Capture

extension Todo {
    /// Creates and saves a backlog todo from quick entry. Returns nil (and
    /// changes nothing) when the title is blank after trimming. The new todo
    /// goes after every open todo, scheduled ones included. If the save fails,
    /// the todo is removed from the context again and the error is rethrown,
    /// so the caller can keep the typed text.
    @discardableResult
    static func capture(title rawTitle: String, in context: ModelContext) throws -> Todo?
}
```

- `title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)`; empty → `nil`.
- `backlogSortIndex` = highest open index + 1, or 0 with no open todos *(Eng review D4)*:
  fetch `Todo.openDescriptor` with `sortBy: [SortDescriptor(\.backlogSortIndex, order: .reverse)]`
  and `fetchLimit = 1`. Fetching here (not a view-supplied array) keeps the
  "all open todos, not just the backlog" rule inside the tested Models layer.
- `estimateMinutes` stays nil (duration buttons are the next TODO).
- `context.insert(todo)`; `try context.save()`; on error `context.delete(todo)` then rethrow.

### 2. `DailyPlanner/Views/BacklogView.swift` (new file)

Move `BacklogView` out of `PlaceholderViews.swift` (its header comment already
says each screen gets its own file once built) and add the field:

```
NavigationStack
└── BacklogView            owns: @State draft, @FocusState isFocused,
    │                            @State scrollTarget: UUID?, submit()
    └── ScrollViewReader { proxy in
        ├── Group
        │   ├── backlog empty → ContentUnavailableView ("Type a task below and press return.")
        │   └── else          → List(backlog) { Text(title) }   (rows identified by todo.id)
        ├── .safeAreaInset(edge: .bottom)        outside the if/else, so focus
        │   └── QuickEntryField (private)        survives empty → list
        │       inputs: $draft, FocusState<Bool>.Binding, onSubmit closure
        │       TextField("New task", text: $draft)
        │         .focused(isFocused)
        │         .submitLabel(.done)
        │         .onSubmit(onSubmit)
        │       padding + .bar background
        └── .onChange(of: backlog.last?.id) { id == scrollTarget →
                withAnimation { proxy.scrollTo(id, anchor: .bottom) }; scrollTarget = nil }
      }
```

`submit()`:

```
trimmed blank? ── yes ──> isFocused = false (dismiss keyboard), done
      │ no
      ▼
Todo.capture(title: draft, in: modelContext)
      │
      ├── success ──> draft = "", isFocused = true, scrollTarget = todo.id
      └── throws  ──> keep draft, logger.error(...)
```

`@Query(Todo.openDescriptor)` stays for rendering the backlog only.
APIs used (`TextField`, `@FocusState`, `.onSubmit`, `.submitLabel`,
`.safeAreaInset`) all exist on macOS 15 and iOS 26; nothing iOS-26-only (no tab
accessory APIs), because the single target also builds for macOS 15.

### 3. `DailyPlanner/Views/PlaceholderViews.swift`

Remove `BacklogView`; update the header comment to say only Today and Plan are
placeholders.

### 4. Regenerate the project

`xcodegen generate` (new files under `DailyPlanner/Views` and
`DailyPlannerTests`; the `.xcodeproj` is git-ignored).

### 5. `DailyPlannerTests/CaptureTests.swift` (new, Swift Testing, reuses `Store`)

- blank, whitespace-only and newline-only titles return nil and insert nothing
- surrounding whitespace is trimmed, inner whitespace kept
- the captured todo is saved: `store.context.hasChanges == false` right after
  `capture` returns (a fetch on the same context also returns unsaved inserts,
  so fetching alone proves nothing), and it is fetched back open with no estimate
- sort index: no open todos → 0; open indices `[0, 0]` → 1; `[3, 1]` → 4
- a scheduled open todo (open block tomorrow, so not in the backlog) with the
  highest index still counts: new index = its index + 1 *(D4)*
- completed and cancelled todos don't count toward the max
- the captured todo comes last in `Todo.backlog(from:today:)`

### 6. `docs/TODOS.md`

Tick the item when it ships.

## Out of scope

- Duration buttons (15m · 30m · 1h · 2h · custom): next TODO. The field sits in
  its own subview so a duration row can be added next to it later.
- ⌘N to focus the field: separate TODO under "Device & input". App-level
  `Commands` can't reach a view's `@FocusState`, so ⌘N will need a
  `FocusedValue` or shared state plus switching `RootView.selection` to
  `.backlog`. Nothing in this plan blocks that.
- Global Quick Entry hotkey on Mac: v1 out of scope per SPEC.
- Task detail, reorder, no-estimate marker: separate TODOs.
- Auto-focusing the field when the Backlog opens: would pop the iPhone keyboard
  on every visit.

## Verification

- Unit tests (hostless): `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
  (without the flag the build stops at "Signing for DailyPlanner requires a
  development team"; baseline at 8dff86b: 19 tests in 3 suites pass).
- Manual, iOS simulator (iPhone) and Mac:
  - field visible with an empty backlog and with a list longer than the screen
  - field sits above the tab bar and above the keyboard on iPhone
  - type, return: task appears last, field clears, keyboard stays up without a
    visible bounce (if it bounces, apply the D3 fallback); type a second task
    without tapping. Show the software keyboard first (Simulator: I/O >
    Keyboard > Toggle Software Keyboard, ⌘K); with the Mac's hardware keyboard
    connected the software keyboard is hidden and the bounce check proves nothing
  - first capture into an empty backlog: the empty state turns into the list
    and the field keeps focus
  - with a backlog longer than the screen, scrolled to the top: capture
    scrolls the list to the new task
  - return on an empty field dismisses the keyboard and creates nothing
  - whitespace-only input creates nothing
  - relaunch the app: captured tasks are still there

---

# Eng review (/plan-eng-review, 2026-10-31)

Target: this plan (`docs/plans/quick-entry.md`), branch `backlog` at `8dff86b`.
Report file: this file.

## Scope Challenge

- **What already exists:** `Todo.openDescriptor` + `@Query` in `BacklogView`
  (PlaceholderViews.swift:10), `Todo.init(title:estimateMinutes:backlogSortIndex:)`
  (Todo.swift:26), `Todo.backlog(from:today:)` sort (Todo.swift:56-60), the
  `Store` test helper (DerivedStateTests.swift:7, `todo(_:sortIndex:createdAt:)` at :27).
  The plan reuses all of them; nothing is rebuilt.
- **Minimum change:** one model function, one view file, one test file. Nothing deferrable.
- **Complexity:** 5 files (Todo.swift, BacklogView.swift new, PlaceholderViews.swift,
  CaptureTests.swift new, TODOS.md), 1 new type (`QuickEntryField` view). Under the
  8-file / 2-class gate, so no complexity questions.
- **Search check** (Aside unavailable, used WebSearch):
  - Re-focusing in `.onSubmit` can make the iOS keyboard bounce (dismiss + re-present);
    no Apple-confirmed fix ([Apple forums 770226](https://developer.apple.com/forums/thread/770226),
    [HWS forum](https://www.hackingwithswift.com/forums/swiftui/keep-the-ios-keyboard-visible-while-switching-between-textfields/26857)).
    A multiline `TextField(axis: .vertical)` does not dismiss on return
    ([Daniel Saidi](https://danielsaidi.com/blog/2023/09/15/dismissing-a-multiline-textfield-with-the-return-key-in-swiftui)). [Layer 1]
  - mainContext autosave is on but deferred (timer / backgrounding), so the explicit
    save in decision 5 is justified ([Apple forums 766779](https://developer.apple.com/forums/thread/766779),
    [Use Your Loaf](https://useyourloaf.com/blog/swiftdata-saving-changes/)). [Layer 1]
- **TODOS cross-reference:** nothing blocks this. Duration buttons and ⌘N stay separate TODOs.
- **Prior learning applied:** hostless-test-sources (confidence 9/10, from 2026-10-31):
  matches decision 6; no new test sources outside Models/Support are needed.

Premise table:

| premise | claim | receipt | verdict |
|---|---|---|---|
| P1 | tests compile only Models + Support | project.yml:43-45 | true |
| P2 | backlog sorts by (backlogSortIndex, createdAt) ascending | Todo.swift:59 | true |
| P3 | BacklogView already queries open todos | PlaceholderViews.swift:10 | true |
| P4 | macOS 15 deployment target | project.yml:11 | true |
| P5 | TextField/FocusState/onSubmit/submitLabel/safeAreaInset exist on macOS 15 | API availability (macOS 12+), not checked against docs here | unverified |
| P6 | re-focusing in onSubmit keeps the iOS keyboard up cleanly | forum reports say it can bounce | unverified (contested) |
| P7 | `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS'` works | probe: fails, "Signing for DailyPlanner requires a development team"; with `CODE_SIGNING_ALLOWED=NO` 19/19 pass | false (corrected) |

REALITY: premise-table finding unverified=2, P7 false project.yml:28
REALITY: already-done pass origin/main has no capture/quick-entry code (git log 8dff86b) DailyPlanner/Views/PlaceholderViews.swift:16
REALITY: surface-check finding plan's xcodebuild test command fails on signing project.yml:28
REALITY: binding-decisions pass no recorded branch decisions; plan follows SPEC docs/SPEC.md
REALITY: numbers pass only counts in plan (5 files, 1 type) [measured: plan Changes list] docs/plans/quick-entry.md
REALITY: deferred-asks pass no linked issue; TODO item fully covered docs/TODOS.md:16
REALITY: pr-count pass one PR (default, no .gstack/ship-policy.json) project.yml:1

Scope Challenge findings:

1. [P2] (confidence: 9/10) project.yml:28 `CODE_SIGN_STYLE: Automatic` with no team:
   the plan's verification command fails before any test runs. Factual correction to
   the Verification section (no behavior change): probe confirmed
   `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
   passes (19 tests, 3 suites) at 8dff86b.

Scope Challenge result: scope accepted as-is.

## Decision ledger

### R1: Scroll to the new task after capture
Finding: A1, P2, confidence 8/10, PlaceholderViews.swift:18 `List(backlog) { Text($0.title) }`, reviewer: Claude (Section 1)
Plan baseline: original proposal; new task is appended last, list position untouched.
Runtime evidence: the current list is a plain `List` with no `ScrollViewReader`; with a backlog taller than the screen and the user scrolled up, the appended row is off-screen (unverified in simulator).
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 scroll after capture | none | scroll to new row (ScrollViewReader, animated) | none |
| R2 keyboard bounce handling | pending | pending | pending |

Question D2: Scroll the backlog to a newly captured task?
Header: Scroll to new
Options:
A) Scroll to new task (recommended)
Wrap the list in ScrollViewReader and scroll to the new row after a successful capture. ~10 lines, manual check only. (human: ~30 min / CC: ~5 min)
B) Keep list position
No scroll. New task may land off-screen in a long backlog; the cleared field is the only feedback.

State: approved
Actual answer: A) Scroll to new task (plan-tune auto-decide, D2)
Accepted scope: wrap the backlog list in ScrollViewReader; after a successful capture, scroll (animated) to the new todo's row; manual simulator/Mac check.
History: none

### R2: iOS keyboard bounce when re-focusing on submit
Finding: C1, P2, confidence 6/10 (medium, verify), plan decision 4 + Apple forums 770226, reviewer: Claude (Section 2)
Plan baseline: original proposal; single-line TextField, re-assert `@FocusState` in `onSubmit`, manual simulator check.
Runtime evidence: unknown on iOS 26; forum reports show dismiss + re-present flicker on earlier iOS.
Comparison grid:

| Choice | Current | A | B | C |
|---|---|---|---|---|
| R1 scroll after capture | approved: scroll to new row (D2) | unchanged | unchanged | unchanged |
| R2 bounce handling | re-focus only | re-focus; if bounce visible in simulator, switch to vertical-axis field intercepting newline | vertical-axis field intercepting newline from the start | re-focus only, accept any bounce |

Question D3: How should the plan handle a possible keyboard bounce on iOS?
Header: Keyboard
Options:
A) Verify, then fall back (recommended)
Build the simple single-line field; check on the iPhone simulator; only if the keyboard visibly bounces, switch to TextField(axis: .vertical) that turns a typed newline into submit. (human: ~1h / CC: ~10 min if needed)
B) Multiline field from start
Always use the vertical-axis field with newline interception. No bounce, but more code and odd behavior with pasted multi-line text.
C) Accept any bounce
Ship the simple field even if the keyboard flickers on each return.

State: approved
Actual answer: A) Verify, then fall back (plan-tune auto-decide, D3)
Accepted scope: single-line field with focus re-asserted in onSubmit; check on the iPhone simulator; only if the keyboard visibly bounces, switch to TextField(axis: .vertical) that turns a typed newline into submit.
History: none

### R3: Where the capture function gets the max sort index
Finding: O3, P2, confidence 8/10, plan Change 1 `static func capture(title rawTitle: String, after existing: [Todo], in context: ModelContext)`, reviewer: outside voice (Claude Plan subagent, native fallback)
Plan baseline: original proposal; the view passes its `@Query(Todo.openDescriptor)` array as `existing` (PlaceholderViews.swift:10).
Runtime evidence: the "max over all open todos, not just the backlog" rule (decision 2) is enforced only by the view's argument; the view is outside the hostless test target (project.yml:43-45), so no test can catch a refactor that passes `backlog` instead.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R1 scroll | approved (D2) | unchanged | unchanged | unchanged | unchanged |
| R2 bounce | approved (D3) | unchanged | unchanged | unchanged | unchanged |
| R3 max source | view passes `existing: openTodos` | `capture(title:in:)` fetches max itself (openDescriptor, sort by backlogSortIndex desc, fetchLimit 1) + test that a scheduled open todo's index counts | keep `existing` param, untested rule | investigate (bounded: none needed) | defer: keep `existing` now, revisit at drag-reorder |

Question D4: Should capture look up the highest sort index itself?
Header: Max index
Options:
A) Fetch inside capture (recommended)
`capture(title:in:)` fetches the top open todo by backlogSortIndex itself; add a test that a scheduled (non-backlog) open todo's index counts. Removes the `existing` parameter. (human: ~30 min / CC: ~5 min)
B) Keep the existing param
View passes its @Query array; the open-vs-backlog rule stays untested.
C) Investigate first
No change now; look into it before implementing. Leaves the plan as-is.
D) Defer this change
Keep the `existing` parameter now; revisit when drag-to-reorder lands.

State: approved
Actual answer: A) Fetch inside capture (plan-tune auto-decide, D4)
Accepted scope: `capture(title:in:)` without `existing`; fetch the top open todo by backlogSortIndex (fetchLimit 1); tests that a scheduled open todo's index counts and closed todos don't.
History: none

## Section 1: Architecture

`[P2] (confidence: 8/10) DailyPlanner/Views/PlaceholderViews.swift:18 — List(backlog) { Text($0.title) }`:
appended task lands off-screen when a long backlog is scrolled up (A1). → R1.

Boundaries are right: persistence + validation in `Todo.capture` (Models, testable),
focus/scroll/layout in the view. No security surface (local store, no network).
Data flow:

```
keyboard ─return─> QuickEntryField.onSubmit
                      │ draft
                      ▼
            Todo.capture(title:after:in:)   (Models)
              trim ─blank─> nil
              sortIndex = max(open)+1
              insert ─> save ─throws─> delete(todo), rethrow
                      │ Todo
                      ▼
            view: clear draft, refocus, scrollTo(todo.id)
            @Query(openDescriptor) re-runs ─> Todo.backlog ─> List
```

Dispositions: A1 accepted (D2, scroll to new task).

## Section 2: Code quality

`[P2] (confidence: 6/10) plan decision 4 — re-focus in onSubmit` may bounce the iOS
keyboard. Medium confidence, verify this is actually an issue on iOS 26 (C1). → R2.

`[P3] (confidence: 8/10) plan Change 1 — "on error context.delete(todo) then rethrow"`:
the save-failure branch has no unit test; an in-memory store can't be made to fail
`save()` without a test-only seam, which the engineering preferences reject (C2).
Kept as reviewed-by-reading; the user-visible result (text stays in the field) is safe.

No shared-code extraction: the only caller of the capture logic is `BacklogView`.

Dispositions: C1 accepted (D3, verify then fall back). C2 accepted as-is (no remedy, factual note).

## Section 3: Tests

Framework: Swift Testing (`import Testing`, DerivedStateTests.swift:3), hostless target.

`[P2] (confidence: 9/10) plan Change 5 — "the captured todo is persisted (fetched back from the store)"`:
a fetch on the same `ModelContext` returns unsaved inserts, so that test would pass
even if `save()` were removed (T1). Required proof of plan decision 5, so carried
into the plan without a separate question: assert `store.context.hasChanges == false`.

```
CODE PATHS                                         USER FLOWS
[+] Todo.capture(title:after:in:)                  [+] Brain-dump capture
  ├── [PLANNED ★★★] blank / spaces / newlines        ├── [MANUAL] type, return, task appears, field clears
  ├── [PLANNED ★★★] trim outer, keep inner           ├── [MANUAL] keyboard stays up (D3 bounce check)
  ├── [PLANNED ★★ ] sortIndex: none→0, [0,0]→1,      ├── [MANUAL] return on empty field dismisses keyboard
  │                 [3,1]→4                          └── [MANUAL] long list scrolls to new task (D2)
  ├── [PLANNED ★★ ] saved (hasChanges == false)    [+] Empty / boundary
  ├── [PLANNED ★★ ] last in Todo.backlog order       ├── [MANUAL] field visible with empty backlog
  └── [GAP]         save throws → delete, rethrow    └── [MANUAL] field above tab bar + keyboard
[+] BacklogView / QuickEntryField                  [+] Persistence
  └── [MANUAL] no UI test target exists              └── [MANUAL] relaunch keeps captured tasks

COVERAGE: 6/7 model paths with planned unit tests | user flows: manual only (no UI test target)
GAPS: 1 (save-failure branch, C2)
```

Value cards:
- blank rejection — Value: protects=blank or whitespace-only input creates no todo; fails_when=trim or empty guard removed; why_new=no capture code exists; seam=none; no_claim=view-level submit wiring
- trimming — Value: protects=stored title has no outer whitespace; fails_when=raw draft stored; why_new=new behavior; seam=none; no_claim=none beyond protects
- sort index — Value: protects=new task appended after highest open index; fails_when=index left at 0 or min used; why_new=backlog sort test only covers given indices; seam=none; no_claim=drag-reorder interplay (not built yet)
- saved — Value: protects=return means saved; fails_when=save() call removed; why_new=no save assertions exist; seam=none; no_claim=on-disk store (in-memory container)
- backlog order — Value: protects=new task shows last in the backlog; fails_when=sortIndex/createdAt rules diverge; why_new=links capture to Todo.backlog; seam=none; no_claim=UI rendering

Tests made obsolete: none.

Dispositions: T1 accepted (required proof, folded into Change 5). C2 gap accepted.

## Section 4: Performance

No issues found. `capture` scans the open todos once for the max index (O(n), n = open
todos, low hundreds at most [estimated]); one insert + one save per return press.

## Outside Voice

Codex: unavailable (usage limit reached; resets 2:43 PM). Native fallback: Claude Plan
subagent, completed within the 5-minute limit. This is in-host coverage, not outside coverage.

| # | Sev | Finding | Disposition |
|---|---|---|---|
| O1 | High | D2 scroll can't work: `ScrollViewReader` was inside the `else` branch, out of `submit`'s reach, and scrolling right after `save()` runs before the row exists | Accepted as required implementation of approved D2: one reader around everything, scroll in `.onChange(of: backlog.last?.id)` (Decision 6, Change 2) |
| O2 | Medium | Plan contradicts itself on who owns focus/draft/submit | Accepted as factual correction: `BacklogView` owns them; `QuickEntryField` takes bindings + closure |
| O3 | Medium | "Max over all open todos" rule untested, lives in the view | D4: fetch inside `capture`, plus tests (R3 approved) |
| O4 | Medium | Simulator hides the software keyboard, so the D3 bounce check can pass vacuously | Accepted as required proof of D3: Verification now says toggle the software keyboard (⌘K). Real-device check not added (optional depth) |
| O5 | Low | Save-failure rollback untested | Agrees with C2; no change |
| O6 | Low | D3 fallback edge cases: pasted newlines, macOS return behavior | Accepted as notes on the approved fallback (iOS-only, split at first newline) |
| O7 | Low | "⌘N will set the view's @FocusState" is wrong | Accepted as factual correction in Out of scope |
| O8 | Low | App opens on Today, so iPhone capture needs a tab switch | Noted only: SPEC puts the field on Backlog; no change |

Cross-model tension: both reviewers agree on the save-failure gap (C2/O5). The
outside voice caught the D2 wiring bug that the native review missed.

## TODOS.md updates

No new TODOs proposed. O8 (launch tab) is a product call against SPEC, not a gap in
this feature; ⌘N already has its own TODO.

## NOT in scope

- Duration buttons, ⌘N, task detail, reorder, no-estimate marker: separate TODOs in docs/TODOS.md.
- Global Mac Quick Entry hotkey: v1 out of scope in SPEC.
- Auto-focus on opening Backlog: would pop the iPhone keyboard on every visit.
- UI test target: none exists; view behavior is checked by hand this round.
- Real-device keyboard check: simulator with software keyboard is the required check.

## What already exists

Reused, not rebuilt: `Todo.openDescriptor` (Todo.swift:50), `Todo.init` (Todo.swift:26),
`Todo.backlog(from:today:)` ordering (Todo.swift:59), `@Query` in `BacklogView`
(PlaceholderViews.swift:10), `Store` test helper (DerivedStateTests.swift:7).

## Failure modes

| Path | Realistic failure | Handled | Test | User sees |
|---|---|---|---|---|
| capture → save | store write fails (disk full) | delete insert, rethrow, keep draft, log | none (C2) | text stays in field; no alert |
| scroll after capture | row not rendered yet | scroll in onChange after re-render | manual | list jumps to new task |
| refocus on return | keyboard bounce on iOS | D3 fallback if seen | manual (software keyboard) | flicker, if unfixed |
| empty → list switch | field loses focus | inset outside if/else | manual | keyboard stays |

Critical gaps (no test AND no handling AND silent): 0.

## Worktree parallelization strategy

Sequential implementation, no parallelization opportunity.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~1h / CC: ~10min)** — Models — Add `Todo.capture(title:in:)` with trim, blank guard, fetched max+1 index, insert/save/rollback
  - Surfaced by: Plan Change 1 + D4 (O3)
  - Files: DailyPlanner/Models/Todo.swift
  - Verify: `xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Tests — Add CaptureTests incl. `hasChanges == false` save proof and scheduled-todo max test
  - Surfaced by: Section 3 T1 + D4
  - Files: DailyPlannerTests/CaptureTests.swift
  - Verify: same test command, new suite green
- [ ] **T3 (P1, human: ~2h / CC: ~15min)** — Views — Build BacklogView.swift with bottom inset field, BacklogView-owned focus/draft/submit, one ScrollViewReader, scroll in onChange
  - Surfaced by: A1/D2, O1, O2
  - Files: DailyPlanner/Views/BacklogView.swift, DailyPlanner/Views/PlaceholderViews.swift
  - Verify: manual checklist in Verification (iPhone simulator with software keyboard, Mac)
- [ ] **T4 (P2, human: ~1h / CC: ~10min)** — Views — Check keyboard bounce; apply iOS-only vertical-axis fallback only if seen
  - Surfaced by: C1/D3, O4, O6
  - Files: DailyPlanner/Views/BacklogView.swift
  - Verify: ⌘K software keyboard in Simulator, several returns in a row
- [ ] **T5 (P2, human: ~5min / CC: ~1min)** — Project — `xcodegen generate`; tick TODOS.md item
  - Surfaced by: Plan Changes 4 and 6
  - Files: docs/TODOS.md
  - Verify: project builds; TODO ticked

## Decision ledger summary

Approval readiness: PASS (R1 ← D2 auto-decide A; R2 ← D3 auto-decide A; R3 ← D4 auto-decide A).
Factual corrections without questions: test command flag (Scope finding 1), save-proof
assertion (T1), O1/O2/O4/O6/O7 as required implementation or proof of approved choices.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted, 2 unverified premises (P5, P6)
- Architecture Review: 1 issue found (A1)
- Code Quality Review: 2 issues found (C1, C2)
- Test Review: diagram produced, 1 gap identified (save-failure branch); 1 test fix (T1)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 items proposed to user
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: codex unavailable (usage limit); native Claude Plan fallback completed, 8 findings
- Parallelization: 1 lane, 0 parallel / 5 sequential
- Lake Score: 3/3 = answers picking the top-completeness option / answers scored

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex via `/plan-eng-review` (native fallback) | Independent 2nd opinion | 1 | unavailable (in-host fallback: issues_found) | 8 findings (1 high, 3 medium, 4 low), all dispositioned |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open | 4 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review phase, unavailable (usage limit). Native Claude Plan subagent fallback completed in-host; it does not count as outside coverage.
- **VERDICT:** No review CLEAR. All 4 eng findings are resolved into the plan (issues_open counts mapped work). Eng review required: the status stays issues_open until a clean re-run.

NO UNRESOLVED DECISIONS
