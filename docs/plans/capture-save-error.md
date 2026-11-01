# Plan: Inline message when saving a captured task fails

Branch: `claude/backlog-todos-planning-743df6` · Base: `main` @ 28cfd1a (quick-entry selection fix shipped in #16)

## Goal

When return in the quick-entry field doesn't save the task, the field says so
instead of failing silently. From `docs/TODOS.md` → "1. Backlog (capture)":

- Show an inline message when saving a captured task fails (currently silent, logged only)

This replaces the "no alert in v1" part of quick-entry decision 5. The rest of
that decision stays: undo the insert, keep the typed text, log the error.

### Not in this slice (stay unchecked)

- Save failures elsewhere keep their current handling. `TodoDetailView.save`,
  `TodayView.toggle` and the reorder plan's `BacklogView.save(_:)` stay
  log-only. `ReviewView`'s finish already shows an alert (ReviewView.swift:51).
- An alert, a retry button, or the error's details in the UI. Return is the
  retry, and the details go to the log.
- Drag-to-reorder (`docs/plans/backlog-reorder.md`). The reorder plan lists
  this item under its own "Not in this slice", so neither plan depends on the
  other.

## Design

- **What a failed save leaves behind.** Probed with a standalone SwiftData
  binary against a read-only store (Cocoa error 513):
  - After a failed `save()`, the inserted todo is still in the context. A fetch
    on that context returned it twice, so `@Query` would show a row that looks
    saved.
  - `mainContext.autosaveEnabled` is true. Any later save would write that
    todo: an autosave, a detail edit, a block tick or a reorder. The user's
    retry would then save a duplicate. That is the ghost row.
  - After `context.delete(todo)`, the fetch no longer returns it. The next
    `save()` succeeds even on the read-only store, so the insert+delete pair
    writes nothing. `hasChanges` stays true until that next save.
- **Decision: keep the rollback and keep the draft. No model change.**
  - `Todo.capture` already deletes the insert and rethrows, and `submitDraft`
    already keeps the title and the estimate.
  - Keeping the insert and clearing the field was rejected. That leaves an
    unsaved row which only an autosave can rescue, and quitting loses it.
  - With the draft kept, the only copy of the text stays visible and editable,
    and return retries the capture.
  - No `rollback()`: it would throw away other pending changes in the shared
    main context. The reorder plan rejects it for the same reason.
  - A failing fetch inside `capture` (before the insert) throws too, and it
    gets the same message.
- **`QuickEntryState`** (new `Support/QuickEntryState.swift`, tested hostless):
  - A `nonisolated struct`, `Equatable, Sendable` like `EstimateChoice`.
  - Fields: `title`, `choice`, and `private(set) var saveFailed`.
  - `enum Outcome { case blank, captured, failed }`.
  - `mutating func finish(_:) -> Bool` returns whether the field keeps focus:
    - `.blank`: clears title, choice and `saveFailed`. Returns false.
    - `.captured`: clears title, choice and `saveFailed`. Returns true.
    - `.failed`: keeps title and choice and sets `saveFailed`. Returns true.
  - `title`'s `didSet` clears `saveFailed` when the title becomes empty.
  - It moves into a tested type the rules `submitDraft` holds today: the
    estimate clears per task, and a failure keeps both fields.
- **`BacklogView`**:
  - `@State private var entry = QuickEntryState()` replaces `draft` and
    `choice`. The field gets `$entry.title` and `$entry.choice`, still plain
    bindings.
  - `submitDraft` maps capture to an `Outcome`: nil → `.blank`, a todo →
    `.captured` (it also sets `scrollTarget`), a throw → `.failed`.
  - It then calls `withAnimation(BacklogStyle.choiceAnimation(reduceMotion:)) { entry.finish(outcome) }`,
    which replaces `clearChoice()`.
  - The log line stays as it is (`privacy: .public` for the error).
  - On `.failed` it posts `AccessibilityNotification.Announcement`. Use an
    `AttributedString` with `accessibilitySpeechAnnouncementPriority = .high`,
    so focus changes don't cut it off.
    - Post it from `submitDraft`, not from an `onChange` of `saveFailed`. A
      second failure in a row doesn't change the flag, so `onChange` wouldn't
      fire and VoiceOver would stay silent.
- **The message** (`QuickEntryField`):
  - Copy: "Couldn't save this task. Try again." The words work on every
    platform: iOS labels the return key "done".
  - Shown as `Label(…, systemImage: "exclamationmark.triangle.fill")`, so the
    icon and the text carry it, not colour alone.
    - `.footnote`, `.red`, leading-aligned.
    - `.fixedSize(horizontal: false, vertical: true)`, so it wraps at large
      text sizes instead of truncating.
    - `.transition(.opacity)`.
    - New `BacklogStyle.saveErrorFont`.
  - It sits below the text field, in the shared `VStack`, so there's one
    layout for iOS, iPadOS and macOS.
    - That's outside the `#if os(iOS)` split and inside the `.bar` inset, so it
      rides above the keyboard and survives the empty-state/list switch.
    - A new `saveFailed: Bool` parameter feeds it.
  - When it clears:
    - The next return that saves.
    - A blank return.
    - The user empties the field.
  - When it stays:
    - Edits to the draft, and picking an estimate: the text is still unsaved.
    - No timeout: a full disk doesn't recover on a timer, and a VoiceOver user
      could miss it.
  - Don't clear it on every draft edit. `KeyboardKeepingTextField` writes
    `parent.text` just before `onReturn` to commit autocorrect, so an
    edit-clear could fire around the failure and wipe the message.
- **Platform guards** (see 938ea47 and 28cfd1a):
  - The message only reads state. Nothing new writes the draft from
    `onSubmit` or `onChange`.
  - The macOS field gets no `selection:` binding back.
  - Neither `#if` field branch changes.
  - A failure returns true, so focus and the iOS keyboard stay up.
    `textFieldShouldReturn` already sets `field.text = parent.text`, which is
    the unchanged draft.
- **Overlap with `docs/plans/backlog-reorder.md`**: both plans edit
  `BacklogView.swift`, and they don't share code.
  - Its `save(_:)` stays log-only. Capture doesn't go through it.
  - After a failed capture, its `hasChanges` guard sees the leftover
    insert+delete pair. The next drop's save flushes it, and that writes
    nothing.
  - Either plan can land first. The merge conflict is the `@State` block and
    the field call: reorder touches neither, so expect only nearby lines.

## Known limits

- If the cause is another pending change in the shared context, every capture
  fails until that change is saved or dropped. The message keeps showing, and
  the log names the error.
- The draft is held only in view state. Quitting, or anything that recreates
  `BacklogView`, loses the draft and the message together, as it does today.
- The message doesn't say why the save failed (disk full, permissions). That
  goes to the log only.
- Clearing the message by emptying the field isn't animated, because the
  keystroke writes through the binding outside `withAnimation`.

## Open questions

None left. The eng review settled both:
- **Wording** *(D9)*: "Couldn't save this task. Try again."
- **When it clears** *(D10)*: only when the field is emptied, on a successful
  return, or on a blank return. Edits and chip picks keep it.

## Verification

- **`CaptureTests`**: failure-path tests on a real failing store, with no
  production seam.
  - New file-backed helper, `ReadOnlyStore`, next to `Store`:
    1. Create a container at a unique URL under
       `FileManager.default.temporaryDirectory`, with the full schema.
    2. Optionally seed it, then save.
    3. Release that container.
    4. Reopen the same URL with `ModelConfiguration(url:allowsSave: false)`.
    5. Delete the directory at the end of each test.
  - In-memory plus `allowsSave: false` fails at container load, so don't use
    it.
  - `failedSaveThrowsAndLeavesNoTodo`:
    - Seed one todo.
    - `capture` throws.
    - `fetch(Todo.openDescriptor)` returns only the seed.
    - This test fails if the `context.delete(todo)` line goes.
  - `laterSaveDoesNotPersistFailedCapture`: after the failure,
    `try store.context.save()` succeeds. Any pending write would throw 513 on
    this store.
  - Don't assert `!hasChanges` after a failure: the insert+delete pair is
    still pending.
  - `failedCaptureKeepsOtherPendingEdits` *(Eng review D11)*: rename the
    seed without saving, then force the capture failure. The seed keeps its
    new title in the context, and no captured todo remains. This test fails if
    `context.delete(todo)` becomes `rollback()`.
- **New `DailyPlannerTests/QuickEntryStateTests.swift`**: a table over
  `finish`.
  - `.blank`, `.captured` and `.failed`, each from a filled title with an
    estimate. Assert the title, the choice, `saveFailed` and the returned
    focus.
  - Failed, then captured: cleared.
  - Failed, then failed: still failed.
  - Failed, then the title is edited to non-empty: still failed.
  - Failed, then the title is emptied: cleared.
- `CaptureTests`' existing cases pass unchanged.
- Commands for the implementer. These weren't run while planning, because the
  sandbox blocked builds.
  - `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
  - `xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- **Manual regression check, macOS, saves working** *(Eng review D8)*:
  capture several tasks in a row. Type mid-word, move the caret, pick a chip.
  Expect no "String index is out of bounds" trap and the caret at the end.
  The draft is now cleared inside `withAnimation`, on the path that crashed
  in #15 and #16. If it traps, call `entry.finish` outside `withAnimation`
  and animate only the chip and the message.
- **Manual checks**: forcing a save failure.
  - macOS:
    1. Quit the app. A chmod on a file that's already open may not stop
       writes.
    2. `chmod a-w` the directory `~/Library/Application Support/de.lucaveh.DailyPlanner/`
       and its `DailyPlanner.store`, `-shm` and `-wal` files.
    3. Relaunch.
    4. Restore with `chmod -R u+w` on that directory.
    - Probed with a standalone binary only. It opened the store read-only and
      `save()` threw 513.
    - The app's container init calls `fatalError` if the store won't open, so
      first confirm it still launches.
    - If it doesn't launch, use a temporary local `throw` before
      `context.save()` in `capture`. Don't commit it.
  - iOS Simulator: do the same to `default.store*` under
    `$(xcrun simctl get_app_container booted de.lucaveh.DailyPlanner data)/Library/Application Support/`.
    Not probed.
- **Manual checks**: with saves failing.
  - The message appears below the field.
  - The draft and the estimate chip stay.
  - On iPhone the keyboard stays up.
  - VoiceOver announces it on each failed return, two in a row included, on
    iPhone and Mac.
  - Edit the draft and pick another chip: the message stays. Empty the field:
    it clears.
  - Mac: type more and press return again, then click a chip. There's no
    "String index is out of bounds" trap, and the caret goes to the end.
  - Check dark mode and the largest accessibility text size.
- **Manual checks**: after restoring permissions and relaunching.
  - None of the failed attempts left a row: no ghost and no duplicate.
  - A new capture saves once and scrolls into view.
  - A retry that succeeds in the same session, with the kept draft, can't be
    tried this way. The running app holds the store read-only, and relaunching
    drops the draft.
- **Manual check: a retry in the same session** *(Eng review D12)*, on iPhone
  and Mac.
  - Add a temporary fail-once injection: a static flag that throws before
    `context.save()` in `capture`, only the first time. Don't commit it.
  - Capture with an estimate. The save fails, and the message shows.
  - Press return again without relaunching. The kept title and estimate save
    exactly once, the message clears, and focus stays.
  - Remove the injection.

---

# Eng review (`/plan-eng-review`)

Target: `docs/plans/capture-save-error.md` (this file, as written above by the planning subagent). Report file: this file.

## Scope Challenge

- **What already exists:** `Todo.capture` already deletes the insert and rethrows (Todo.swift:87-93). `submitDraft` already keeps the draft and estimate on a throw and logs with `privacy: .public` (BacklogView.swift:68-71). `clearChoice()` already animates the chip reset (BacklogView.swift:76-78). `EstimateChoice` is the precedent for a `nonisolated` Sendable value type in Support (Estimate.swift:38). The plan reuses all of them and changes no model code.
- **Minimum change:** a message plus a state type. The state type earns its place: it moves the per-task clearing rules out of BacklogView into the hostless target (project.yml:42-45). quick-entry's review had accepted those rules as untestable.
- **Complexity:** 6 files (new Support/QuickEntryState.swift, BacklogView.swift, BacklogStyle.swift, CaptureTests.swift, DerivedStateTests.swift or a sibling for `ReadOnlyStore`, new QuickEntryStateTests.swift) and 1 new type. Below the gate; B skipped.
- **Search check:** no new architectural pattern. Skipped.
- **TODOS cross-reference:** closes "Show an inline message when saving a captured task fails"; independent of backlog-reorder.md.
- Findings: No issues found at scope level. Result: **scope accepted as-is**.

REALITY: premise-table pass 8 claims checked against code; unverified=2 (read-only-store probe results come from a standalone binary, not this app; iOS Simulator path not probed) docs/plans/capture-save-error.md:28
REALITY: already-done pass HEAD..origin/main empty after fetch; no save-error UI exists DailyPlanner/Views/BacklogView.swift:68
REALITY: surface-check pass `ModelConfiguration(url:allowsSave:)` and `AccessibilityNotification.Announcement` are current SwiftData/SwiftUI API; build commands match earlier plans docs/plans/capture-save-error.md:148
REALITY: binding-decisions pass replaces only the "no alert in v1" part of quick-entry decision 5, said explicitly; selection-binding removal (28cfd1a) honoured docs/plans/capture-save-error.md:12
REALITY: deferred-asks pass no linked issue; TODO asks only for the inline message docs/TODOS.md:31
REALITY: numbers pass no effort or perf numbers claimed docs/plans/capture-save-error.md:119
REALITY: pr-count pass one PR, default policy .gstack/pregate.json:1

## Decision ledger

### R1: macOS regression check for clearing the draft inside an animation
Finding: A1, P2, confidence 5/10 (medium confidence, verify this is actually an issue), plan Design `withAnimation(BacklogStyle.choiceAnimation(reduceMotion:)) { entry.finish(outcome) }` (capture-save-error.md:67-68), reviewer: eng review (Claude)
Plan baseline: original proposal. On a capture, the title is now cleared inside `withAnimation`. Manual checks cover the Mac trap only on the failure path (capture-save-error.md:201-202).
Runtime evidence: today `draft = ""` runs outside any animation, and only `clearChoice()` animates (BacklogView.swift:64-66, 76-78). The macOS field crashed twice on capture-time draft clearing (938ea47, 28cfd1a). Whether an animated transaction changes that is unknown. This is existing behaviour put at risk, with no automated coverage, because views are outside the test target.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 macOS capture regression | failure-path trap check only | add a success-path regression check: on Mac, capture several tasks in a row (typing mid-word, caret moved, chip picked), with no "String index is out of bounds" trap and the caret at the end; if it traps, call `finish` outside `withAnimation` and animate only the chip and message | no extra check |
| R2 wording | pending | pending | pending |
| R3 clear rule | pending | pending | pending |

Question D8:
D8 — Add a Mac success-path regression check for the animated draft clear?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan.
ELI10: The Mac task field has crashed twice when a capture cleared the typed text. This plan moves that clear inside an animation block, a small change in how SwiftUI applies it. It's probably fine, but views have no automated tests, so the only safety net is a manual check. The plan checks for the crash only after a failed save, not after a normal one, which is the common path.
Stakes if we pick wrong: a third macOS capture crash ships on the happy path.
Recommendation: A because the change touches the exact code that crashed twice, and a manual check is the only coverage possible.
Completeness: A=10/10, B=6/10
Pros / cons:
A) Add the success-path check (recommended)
  ✅ Covers the common path that crashed in #15 and #16
  ✅ Names the fallback (clear outside the animation) if it traps
  ❌ A few more minutes of manual testing on the Mac
B) No extra check
  ✅ Shorter manual list
  ✅ The failure-path check still exercises the field
  ❌ The happy-path clear, the one that crashed before, goes unchecked
Net: two minutes of Mac testing against a known crash site.
Header: Mac regress
Options:
A) Add check (recommended)
Manual regression check on macOS: capture several tasks in a row (typing mid-word, caret moved, a chip picked), with no "String index is out of bounds" trap and the caret at the end. If it traps, call `entry.finish` outside `withAnimation` and animate only the chip and message. (human: ~10 min / CC: n/a, manual). Low risk.
B) No extra check
Keep only the failure-path Mac check. No effort; the happy path stays unchecked.

State: approved
Actual answer: A) Add check (recommended), D8 auto-decided by the plan-tune adjudicator hook
Accepted scope: add a macOS success-path regression check (several captures in a row, typing mid-word, caret moved, chip picked: no trap, caret at end); fallback if it traps: call `entry.finish` outside `withAnimation` and animate only the chip and message.
History: none

### R2: Message wording
Finding: A2, P3, confidence 9/10, plan Open questions "Wording" (capture-save-error.md:133-134), reviewer: planning subagent, confirmed by eng review
Plan baseline: original proposal "Couldn't save this task. Try again."
Runtime evidence: iOS labels return "done" (`returnKeyType = .done`, BacklogView.swift:204), so any copy naming "return" misfits iOS.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 Mac regression | approved (D8) | unchanged | unchanged |
| R2 wording | proposed, unapproved | "Couldn't save this task. Try again." | "Couldn't save. Your text is kept; try again." |
| R3 clear rule | pending | pending | pending |

Question D9:
D9 — Which wording for the save-failure message?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan.
ELI10: When a task can't be saved, a short red line appears under the field. It should say what went wrong and what to do, without mentioning a key name that differs between iPhone ("done") and Mac ("return"). The plan proposes "Couldn't save this task. Try again." The alternative also reassures that the typed text wasn't lost.
Stakes if we pick wrong: a slightly less clear message; easy to change later.
Recommendation: A — this is a taste call, no strong preference either way.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) "Couldn't save this task. Try again." (recommended)
  ✅ Short; says what failed and the next step on every platform
  ✅ Fits one line at default text size under the field
  ❌ Doesn't say the typed text is kept (though it's visibly still there)
B) "Couldn't save. Your text is kept; try again."
  ✅ Reassures that nothing typed was lost
  ✅ Still avoids naming a platform-specific key
  ❌ Longer; more likely to wrap at large text sizes
Net: shortest clear copy, or a little reassurance at the cost of length.
Header: Wording
Options:
A) "…this task. Try again." (recommended)
Copy: "Couldn't save this task. Try again." Effort: none beyond the plan. No risk.
B) "…Your text is kept…"
Copy: "Couldn't save. Your text is kept; try again." Effort: none beyond the plan. Wraps sooner at large sizes.

State: approved
Actual answer: A) "…this task. Try again." (recommended), D9 auto-decided by the plan-tune adjudicator hook
Accepted scope: copy is "Couldn't save this task. Try again."
History: none

### R3: When the message clears while editing
Finding: A3, P2, confidence 8/10, plan Open questions "Clear on any edit, or only when the field is emptied?" (capture-save-error.md:135-137), reviewer: planning subagent, confirmed by eng review
Plan baseline: original proposal: clear only when the field is emptied (plus a successful or blank return).
Runtime evidence: `textFieldShouldReturn` writes `parent.text = field.text` right before `onReturn` (BacklogView.swift:245-246). An edit-triggered clear could fire in the same return that fails, and the message would be wiped as it appears.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 Mac regression | approved (D8) | unchanged | unchanged |
| R2 wording | approved (D9) | unchanged | unchanged |
| R3 clear rule | proposed, unapproved | clear on empty field, successful return, blank return; keep through edits and chip picks; tested in QuickEntryStateTests | clear on any title edit (needs ordering care on the iOS return path) |

Question D10:
D10 — Should editing the text hide the error message?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan.
ELI10: After a failed save, the red message stays under the field. The plan hides it only when the task finally saves, on an empty return, or when the field is cleared. Editing the text keeps it, because that text still isn't saved. Hiding it on every keystroke would look tidier, but the iPhone field writes the text right before handling return, so the message could vanish the instant it appears.
Stakes if we pick wrong: a message that disappears on the failing return, or one that lingers while the user edits.
Recommendation: A because the text is still unsaved while edited, and it avoids a race on the iOS return path.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Only when emptied (recommended)
  ✅ The message stays true: the text is still unsaved while edited
  ✅ No race with the iOS field's write-before-return
  ❌ The message lingers while the user retypes
B) On any edit
  ✅ The message disappears as soon as the user acts on it
  ✅ Feels lighter while retyping
  ❌ Races the iOS return path and can wipe the message on the failing return
Net: an accurate, race-free message, or a tidier one with a timing hazard.
Header: Clear rule
Options:
A) Only when emptied (recommended)
The message clears on a successful return, a blank return, or an emptied field; it stays through edits and chip picks. Already covered by the planned QuickEntryStateTests rows. Effort: none beyond the plan. No risk.
B) On any edit
Clear on every title change; needs ordering care so the iOS write-before-return doesn't wipe the message. (human: ~1h / CC: ~10 min). Race risk.

State: approved
Actual answer: A) Only when emptied (recommended), D10 auto-decided by the plan-tune adjudicator hook
Accepted scope: the message clears on a successful return, a blank return, or an emptied field; it stays through edits and chip picks (the planned QuickEntryStateTests rows).
History: none

## Section 1: Architecture

```
 return in field ──► submitDraft()
                        │ try Todo.capture(title:estimateMinutes:in:)
                        │    ├─ blank ─────────────► outcome .blank
                        │    ├─ fetch/save ok ─────► outcome .captured (scrollTarget = id)
                        │    └─ throws ── delete insert ──► outcome .failed
                        │                                   ├─ log (privacy: .public)
                        │                                   └─ post VoiceOver announcement (.high)
                        ▼
              withAnimation { entry.finish(outcome) } ──► returns keep-focus Bool
                        │
     QuickEntryState { title, choice, saveFailed }  ── title emptied ⇒ saveFailed = false
                        │
     QuickEntryField(VStack: chips, field, [message if saveFailed])  (shared iOS/macOS layout)
```

- [P2] (confidence: 5/10, medium confidence, verify this is actually an issue) capture-save-error.md:67-68: the draft clear moves inside `withAnimation` on the macOS crash path (R1). Covered by D8.
- [P3] (confidence: 9/10) capture-save-error.md:133-137: wording and clear rule were unapproved product choices (R2, R3). Settled by D9 and D10.
- Realistic production failure: the disk is full on capture. The insert is undone, the draft is kept, the message shows and VoiceOver announces it. The user sees a clear error and can retry. Covered by the planned `ReadOnlyStore` tests and manual checks.
- Security, distribution: no new surface.

Dispositions: A1 accepted (D8), A2 accepted (D9), A3 accepted (D10).

## Section 2: Code quality

- `QuickEntryState` pulls the clearing rules out of the view and into tested code. No duplication with `EstimateChoice`; it composes it.
- Error handling: the fetch-before-insert throw gets the same message, and the leftover `hasChanges` after a failure is documented with its interaction with reorder's guard. No gaps.
- No new shared-code opportunity. The reorder plan's `save(_:)` and capture's path differ by design: capture must undo the insert, reorder keeps the change.
- No issues found beyond Section 1.

Dispositions: none new.

## Section 3: Tests

Framework: Swift Testing, hostless target over Models/Support (project.yml:42-45).

```
CODE PATHS                                              USER FLOWS
[+] Todo.capture failure (existing code, new tests)     [+] Failed capture
  ├── [GAP→planned ★★★] save throws → no todo left        ├── [GAP→manual] message below field, draft + chip kept
  │                     (fails if delete line removed)    ├── [GAP→manual] iPhone keyboard stays up
  └── [GAP→planned ★★★] later save succeeds (no pending)  ├── [GAP→manual] VoiceOver announces each failure, twice in a row
[+] QuickEntryState.finish (new)                          ├── [GAP→manual] edit/chip keeps message; empty clears (D10)
  ├── [GAP→planned ★★★] .blank / .captured / .failed      └── [GAP→manual] no ghost or duplicate after relaunch
  ├── [GAP→planned ★★★] failed→captured, failed→failed  [+] Regression
  └── [GAP→planned ★★★] failed→edit keeps, failed→empty     ├── [GAP→manual] Mac success-path captures, no trap (D8)
[+] Todo.capture success / blank                            └── [GAP→manual] Mac failure-path retype + chip, no trap
  └── [★★★ TESTED] CaptureTests (existing cases unchanged)

COVERAGE (after plan): code paths 8/8 planned or tested | user flows 0/7 automated (views outside the test target)
```

- Value bar: `failedSaveThrowsAndLeavesNoTodo` protects the ghost-row invariant (it fails if Todo.swift:91 goes). `laterSaveDoesNotPersistFailedCapture` protects "nothing pending gets written later". The `QuickEntryStateTests` table protects the clearing rules, which were untested before. None duplicates an existing test.
- Regression rule: the macOS capture clear is existing behaviour at risk. The contract was settled by D8 (manual success-path check plus a named fallback).
- Tests made obsolete: none.

Dispositions: no new choices beyond D8.

## Section 4: Performance

- One extra `Bool` in view state and a conditional `Label`. Nothing on a hot path. No issues found.

Dispositions: none.

## Outside Voice

Running the outside voice automatically (standard step). Disable: `gstack-config set codex_reviews disabled`.

```
CODEX SAYS (plan review — outside voice):
════════════════════════════════════════════════════════════
- Medium — Recovery is never tested through the real capture path. capture-save-error.md:212 substitutes finish(.failed) → finish(.captured) for an actual retry. That cannot detect stale bindings, a context that remains unusable, or duplicate persistence. Make the proposed temporary failure injection fail once, then retry without relaunching. Verify the retained title and estimate save exactly once, the message clears, and focus remains.

- Medium — The rollback tests miss the reason selective cleanup matters. capture-save-error.md:151 tests only an already-saved seed. Replacing context.delete(todo) with the explicitly rejected context.rollback() would pass both proposed tests while discarding unrelated pending edits. Modify the seed without saving before forcing capture failure; assert that its pending edit survives and only the failed capture disappears.

Recommendation: revise the verification plan before implementation because its tests can pass while retry recovery is broken or unrelated edits are discarded.
════════════════════════════════════════════════════════════
VERDICT: clean · FINDINGS: P2 · OUTSIDE_STATUS: completed provider=codex host=claude (model gpt-6-astra)
```

Cross-model tension: both are test-depth gaps in a contract Claude's sections had already accepted. Both check out. A `rollback()` would satisfy the planned tests (only a saved seed exists), and the planned manual flow can't retry within one session.

### R4: Test that a failed capture keeps unrelated pending edits
Finding: O2, P2, confidence 9/10, capture-save-error.md Verification `failedSaveThrowsAndLeavesNoTodo` + Todo.swift:88-93, reviewer: Codex outside voice (confirmed by eng review)
Plan baseline: the plan rejects `rollback()` (Design); its tests seed only saved data.
Runtime evidence: `capture` undoes only its own insert (`context.delete(todo)`, Todo.swift:91). A `rollback()` there would also drop other pending edits in the shared main context, and no planned test would notice.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R1–R3 | approved (D8–D10) | unchanged | unchanged | unchanged | unchanged |
| R4 selective-undo proof | not tested | add `failedCaptureKeepsOtherPendingEdits`: rename the seed without saving, force the capture failure, assert the seed's new title survives in the context and the captured todo is gone | keep the tests as planned | investigate | defer |

Question D11:
D11 — Add a test that a failed capture keeps other unsaved edits?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan (Codex finding).
ELI10: When a capture fails, the code removes only the new task, so anything else you changed but didn't save yet stays. The plan deliberately avoids "undo everything" for that reason. But its tests would still pass if someone swapped in "undo everything". One more test, an unsaved rename that must survive the failed capture, catches that.
Stakes if we pick wrong: a later refactor to rollback() silently throws away the user's other unsaved edits.
Recommendation: A because it's one test that guards the exact reason the plan rejected rollback().
Completeness: A=10/10, B=7/10, C=7/10, D=7/10
Pros / cons:
A) Apply: add the test (recommended)
  ✅ Fails if rollback() replaces the selective delete
  ✅ Reuses the planned ReadOnlyStore helper
  ❌ One more test, and the seed edit must happen before the store reopens read-only
B) Keep current tests
  ✅ No extra test
  ✅ The delete line is still covered by the ghost-row test
  ❌ rollback() would pass every planned test
C) Investigate first
  ✅ Could check how SwiftData handles pending edits on a read-only store
  ✅ No commitment yet
  ❌ The test itself is the investigation; nothing to gain by waiting
D) Defer
  ✅ Smaller test diff now
  ✅ Can be added if rollback() is ever proposed
  ❌ The guard is missing exactly when someone makes that change
Net: one test that locks in the plan's key design choice.
Header: Pending edits
Options:
A) Apply: add test (recommended)
Add `failedCaptureKeepsOtherPendingEdits` to CaptureTests: on the ReadOnlyStore, rename the seed without saving, force the capture failure, assert the seed keeps its new title in the context and no captured todo remains. (human: ~20 min / CC: ~5 min).
B) Keep current
Only the planned ghost-row and later-save tests; rollback() would go unnoticed.
C) Investigate first
No change now; probe pending-edit behaviour on a read-only store first.
D) Defer this change
Leave R4 unresolved.

State: approved
Actual answer: A) Apply: add test (recommended), D11 auto-decided by the plan-tune adjudicator hook
Accepted scope: add `failedCaptureKeepsOtherPendingEdits` to CaptureTests: on the ReadOnlyStore, rename the seed without saving, force the capture failure, assert the seed keeps its new title in the context and no captured todo remains.
History: none

### R5: Manual retry within one session
Finding: O1, P2, confidence 8/10, capture-save-error.md Verification "A retry that succeeds in the same session … can't be tried this way", reviewer: Codex outside voice (confirmed by eng review)
Plan baseline: same-session retry is covered only by `QuickEntryStateTests` (failed → captured), not through the real capture path.
Runtime evidence: the chmod method keeps the store read-only for the whole session (plan Verification), so a real fail-then-succeed flow is never exercised. Stale bindings, an unusable context or a duplicate save on retry would go unseen.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R1–R4 | approved (D8–D11) | unchanged | unchanged | unchanged | unchanged |
| R5 same-session retry | state-table only | manual check with a temporary, uncommitted fail-once injection (a static flag that throws before `context.save()` once): fail, retry without relaunch; the kept title+estimate save exactly once, the message clears, focus stays; on iPhone and Mac | keep state-table only | investigate | defer |

Question D12:
D12 — Add a manual fail-once-then-retry check in one session?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan (Codex finding).
ELI10: The plan proves the message logic in a unit test, but never tries the real flow: a save fails, you press return again, and it works. Locking the store's files makes every save fail until relaunch, and relaunching loses the typed text. A throwaway code switch that fails only the first save lets you try the real retry: the task saves once, the message goes away, and the keyboard stays.
Stakes if we pick wrong: a retry that saves twice, or leaves the field broken, ships unnoticed.
Recommendation: A because it's the only way to exercise the real retry path, and the injection is throwaway.
Completeness: A=10/10, B=7/10, C=7/10, D=7/10
Pros / cons:
A) Apply: fail-once manual check (recommended)
  ✅ Exercises the real capture, binding and focus path on a retry
  ✅ Catches a duplicate save or a stuck message directly
  ❌ Needs a temporary code edit that must not be committed
B) Keep state-table only
  ✅ No temporary code
  ✅ Clearing rules are still unit-tested
  ❌ The real retry path is never run end to end
C) Investigate first
  ✅ Could look for a way to flip the store writable at runtime
  ✅ No temporary code yet
  ❌ Adds research for a check that's simple with a throwaway flag
D) Defer
  ✅ Shorter manual list
  ✅ Can be done if a retry bug is reported
  ❌ Ships the most likely user flow untried
Net: one throwaway flag to try the real retry, or trust the unit table.
Header: Retry check
Options:
A) Apply: fail-once check (recommended)
Manual check on iPhone and Mac with a temporary, uncommitted fail-once injection (throw before `context.save()` the first time only): fail, retry without relaunch; the kept title and estimate save exactly once, the message clears, focus stays. (human: ~20 min / CC: n/a, manual).
B) Keep current
Same-session retry stays covered by QuickEntryStateTests only.
C) Investigate first
No change now; look for a runtime way to make the store writable again.
D) Defer this change
Leave R5 unresolved.

State: approved
Actual answer: A) Apply: fail-once check (recommended), D12 auto-decided by the plan-tune adjudicator hook
Accepted scope: a manual check on iPhone and Mac using a temporary, uncommitted fail-once injection (throw before `context.save()` the first time only): fail, retry without relaunching; the kept title and estimate save exactly once, the message clears, focus stays.
History: none

Approval readiness: PASS. R1 (D8 auto), R2 (D9 auto), R3 (D10 auto), R4 (D11 auto), R5 (D12 auto). Every accepted remedy cites its own answer.

## TODOS.md proposals

### R6: TODO: visible feedback for save failures outside capture
Finding: T1, P3, confidence 7/10, plan "Not in this slice" (save failures elsewhere stay log-only), reviewer: eng review (Claude)
Plan baseline: out of scope, no TODO.
Runtime evidence: `TodoDetailView.save` logs and keeps the edit in memory (TodoDetailView.swift:163-170), so the next save retries it, and it's lost only if the app quits first. Capture is different: it undoes its own insert (Todo.swift:91), so without a message the user believes the task is saved.
- **What:** show an inline or banner error when detail, Today tick, review finish or reorder saves fail.
- **Why:** those edits are lost on quit if the store keeps failing.
- **Pros:** consistent error surfacing across the app.
- **Cons:** UI in four places for a failure a local store rarely hits; the edits retry on the next save anyway.
- **Context:** capture's `QuickEntryState` is the pattern to copy if this comes up.
- **Depends on:** nothing.
Comparison grid:

| Choice | Current | A | B | C |
|---|---|---|---|---|
| R1–R5 | approved | unchanged | unchanged | unchanged |
| R6 TODO | none | add a TODOS.md line | skip | build now |

Question D13:
D13 — Add a TODO for save-failure messages outside capture?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the capture save-failure plan.
ELI10: This plan only shows an error when saving a newly captured task fails, because that's where typed text would otherwise vanish. Other saves (editing a task, ticking a block, finishing a review, reordering) also fail silently, but their changes stay in memory and the next save retries them. They're only lost if the app quits while saving keeps failing. A TODO would track adding messages there too.
Stakes if we pick wrong: either a TODO nobody needs, or rare lost edits nobody tracks.
Recommendation: B because those edits are retried automatically and the store is local, so the payoff is small.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Add to TODOS.md
  ✅ The remaining silent failures are tracked
  ✅ The capture pattern is ready to copy
  ❌ An open item for a rare failure that already self-heals on the next save
B) Skip (recommended)
  ✅ TODOS.md stays focused on spec features
  ✅ Those edits stay in memory and retry automatically
  ❌ If saving keeps failing until the app quits, those edits are lost without a trace in the UI
C) Build it now
  ✅ Consistent error UI everywhere
  ✅ No follow-up needed
  ❌ Four more views in a slice meant for one TODO
Net: track a rare, self-healing failure, or keep the list to spec features.
Header: Other saves
Options:
A) Add to TODOS.md
Add a line: "Show an error when non-capture saves fail (detail, Today tick, review finish, reorder); edits are lost only on quit." (human: ~2 min / CC: ~1 min).
B) Skip (recommended)
No TODO; other saves stay log-only and retry on the next save.
C) Build it now
Add error UI to the four other save sites in this slice. (human: ~4h / CC: ~30 min). Bigger diff.

State: approved
Actual answer: B) Skip (recommended), D13 auto-decided by the plan-tune adjudicator hook
Accepted scope: none (no TODO). Factual correction: review finish isn't silent, since `ReviewView` already shows a "Couldn't save this review" alert (ReviewView.swift:51, 178). The silent sites left are detail, the Today tick and reorder, and all of them retry on the next save.
History: none

Approval readiness (rechecked after R6): PASS. R1–R5 as above; R6 skipped by D13 (auto), no remedy.

## NOT in scope

- Error UI for detail, Today tick and reorder saves: they retry on the next save (D13).
- Showing the failure's cause: it goes to the log only.
- Persisting the draft across relaunch: unchanged from today.

## What already exists

`Todo.capture`'s selective undo and rethrow (reused unchanged). `submitDraft`'s keep-the-draft branch (folded into `QuickEntryState.finish`). `clearChoice()`'s animation (moved into the `finish` call). `EstimateChoice` as the value-type pattern (composed). The `Store` test helper (the new `ReadOnlyStore` sits next to it).

## Failure modes

| Path | Realistic failure | Test / handling | User sees |
|---|---|---|---|
| capture save | disk full / read-only store | selective delete + message + announcement; ReadOnlyStore tests (D11) | inline message, draft kept |
| capture fetch | fetch throws before insert | same `.failed` outcome | inline message |
| retry | duplicate save or stuck message | manual fail-once check (D12), state table | message clears, one row |
| macOS clear in animation | caret index trap | manual success-path check (D8), fallback named | no crash |
| another pending change poisons the context | every capture fails | Known limit, logged | persistent message |

Critical gaps: 0.

## Worktree parallelization strategy

Sequential implementation, no parallelization opportunity. One view and its state type. It can land before or after backlog-reorder.md, with only nearby-line conflicts in BacklogView.swift.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P2, human: ~20min / CC: ~5min)** — CaptureTests — `failedCaptureKeepsOtherPendingEdits`
  - Surfaced by: Outside Voice R4 (D11)
  - Files: DailyPlannerTests/CaptureTests.swift
  - Verify: `xcodebuild test … CODE_SIGNING_ALLOWED=NO`
- [ ] **T2 (P2, human: ~10min / CC: n/a)** — Manual — Mac success-path capture regression check
  - Surfaced by: Section 1 R1 (D8)
  - Files: none (manual), fallback in DailyPlanner/Views/BacklogView.swift
  - Verify: several Mac captures, no trap, caret at end
- [ ] **T3 (P2, human: ~20min / CC: n/a)** — Manual — fail-once retry check on iPhone and Mac
  - Surfaced by: Outside Voice R5 (D12)
  - Files: temporary, uncommitted edit in DailyPlanner/Models/Todo.swift
  - Verify: one row saved, message cleared, focus kept

_No new tasks from Code Quality, Tests (beyond the above) or Performance._

## Unresolved decisions that may bite you later

None.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted, 2 unverified premises (probe on standalone binary; iOS Simulator not probed)
- Architecture Review: 3 issues found
- Code Quality Review: 0 issues found
- Test Review: diagram produced, 0 unplanned gaps (8/8 code paths planned or tested; 7 user flows manual)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (skipped, D13)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: Codex (gpt-6-astra), completed, 2 findings (both accepted: D11, D12)
- Parallelization: 1 lane, 0 parallel / 1 sequential
- Lake Score: 3/3 (D8, D11, D12 picked the 10/10 option)

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | Codex CLI via `/plan-eng-review` | Independent 2nd opinion | 1 | completed (issues_found) | 2 findings, 2 accepted |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | ISSUES OPEN | 3 issues, 0 critical gaps (all resolved in plan) |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review phase, completed, 2 findings (real retry path P2, selective-undo proof P2), both accepted.
- **CROSS-MODEL:** Claude found R1–R3 (Mac animation regression, wording, clear rule). Codex found two test-depth gaps (R4, R5). No overlap, no disagreement.
- **VERDICT:** no review CLEAR. Eng review is ISSUES OPEN: its 3 findings are mapped work (T1–T3), each with an approved remedy and nothing left undecided. Eng review required.
NO UNRESOLVED DECISIONS
