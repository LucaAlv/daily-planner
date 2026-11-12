# Plan: Manual drag-to-reorder of backlog tasks

Branch: `claude/backlog-todos-planning-743df6` · Base: `main` @ 28cfd1a (quick-entry selection fix shipped in #16)

> **Status, 2026-11-12:** midpoint insertion (the D7 follow-up) is built on
> `claude/pre-cloudkit-hardening-cf4856`. `moveBacklog` now writes only the
> moved todo: it takes the midpoint of its global neighbours, or a step of 1
> past either end. When the neighbours are tied or `Double` has no room left,
> the todos around the gap are respaced too, in a window that triples until
> there's room, so a fallback writes a few records rather than all of them. An
> infinite index (corrupt synced data, sorted to an end) gets a finite one
> next to its neighbours in the same pass. NaN can't be stored (a save turns
> it into 0), but an unsaved one sorts last so the order stays total. That
> replaces Design step 5 and the
> first two Known limits below. Rows that didn't move keep their index, so a
> hidden todo keeps its place among them, and the moved row stays on its own
> side of any hidden todo in the gap it lands in (a row moved down lands right
> after its new upper neighbour, one moved up right before its new lower one;
> several rows move as one block on the side the first row picks). Ties now
> stay until a move lands between them, ordered by the tiebreak.

## Goal

Backlog rows can be dragged into a new order on iPhone, iPad and Mac, and the
order persists. From `docs/TODOS.md` → "1. Backlog (capture)":

- Manual drag-to-reorder of backlog tasks (`backlogSortIndex`)

### Not in this slice (stay unchecked)

- Dragging a task onto a timeline, and the Plan Tomorrow backlog pane. Both
  show the backlog in this order once they exist.
- Multi-select reorder on the Mac. The backlog `List` has no selection.
- Deleting a task. It isn't in the spec, so `onDelete` stays off the rows.
- An inline message when a save fails. That has its own TODO item.
- CloudKit merge behaviour for concurrent reorders. The store is local-only.

## Design

- **No schema change.** `Todo.backlogSortIndex: Double = 0` already exists. It
  is defaulted and has no unique constraint, so it's CloudKit-safe and nothing
  migrates.
- **New captures stay at the bottom, and `Todo.capture` doesn't change.**
  - It already assigns `max(open todos' index) + 1`. Quick-entry plan
    decision 2 chose that with reorder in mind.
  - The field sits at the bottom, and the scroll-to-new logic targets
    `backlog.last`.
  - `CaptureTests.capturedTodoComesLastInBacklog` keeps covering this.
- **There is one global order across all open todos.**
  - The backlog is a derived subset. Scheduled open todos are hidden, but they
    keep their index, and `capture` already counts them.
  - The order is `(backlogSortIndex, createdAt, id.uuidString)`, in a new
    `Todo.isInBacklogOrder(_:_:)`. Both `backlog(from:today:)` and the move
    use it.
  - The `id` tiebreak is new. Without it, rows with equal index and
    `createdAt` sort in fetch order, so the view and the move could disagree.
    `Block.timeline` breaks ties the same way.
- **Reorder math** (`Todo.swift`, tested hostless): a new
  `static func moveBacklog(fromOffsets:toOffset:rendered:today:in:) throws`.
  It fetches `Todo.openDescriptor` itself, like `capture`, so no caller can
  leave hidden todos out *(Eng review D2)*. `rendered` is the ids of the rows
  the view drew. If the fetched visible ids differ, the list changed between
  render and drop, and the move writes nothing *(Eng review D5)*.
  1. `global` = the open todos, sorted with `isInBacklogOrder`.
     `visible` = `backlog(from: global, today:)`. Record the global positions
     ("slots") the visible rows hold.
  2. Apply the move to `visible` with `List.onMove` semantics.
     - The arithmetic moves out of `moveChecklistItems` into
       `Array.reordered(fromOffsets:toOffset:)` in `Support/ListMove.swift`,
       and both functions call it.
     - It isn't named `move`, so it can't clash with SwiftUI's
       `MutableCollection.move` in views.
  3. Write the reordered visible rows back into those slots. Hidden todos keep
     their slots.
  4. If the order is unchanged (a drop onto its own spot), stop and write
     nothing.
  5. Otherwise renumber `global` to `0..<n`, writing only the values that
     changed, as `moveChecklistItems` does.
  - Offsets out of range are a no-op, in case `@Query` changed between render
    and drop.
  - Doesn't save, like the other model helpers.
- **Don't renumber only the visible rows** (the checklist approach). Their
  `0..<k` values would collide with the hidden todos' indices, and a scheduled
  task would come back at an arbitrary place.
- **Ties need no migration.** Step 5 makes the indices distinct, and the
  tiebreak orders any ties until then. Ties come from offline captures under
  CloudKit, from `Block.reopen()` restoring a stale index, and from preview
  inits that default to 0.
- **A returning task keeps its stored index** *(Eng review D4, D6)*. No code.
  A scheduled todo stays open, so the renumber covers it, and it comes back
  to its old place after review's "Backlog" outcome or a missed block. A
  todo that was *completed* is outside the renumber. If it's reopened (an
  untick, or review turning a done block into "Backlog", Review.swift:196-197),
  it comes back with its stale index and can land elsewhere, usually last.
- **`BacklogView`**:
  - The list becomes
    `List { ForEach(backlog, id: \.id) { NavigationLink(value:) { BacklogRow } }.onMove(perform: moveTodos) }`.
    `onMove` lives on `ForEach`.
  - `moveTodos(from:to:)` calls `try Todo.moveBacklog(…, rendered: backlog.map(\.id), today: clock.today, in: modelContext)`,
    then `save("backlog order")`; a thrown fetch error is logged like a save error.
  - The new `save(_:)` copies `TodoDetailView.save`:
    - Guard `hasChanges`, so a no-op drop doesn't save.
    - Log with the `Backlog` logger, using `privacy: .public`.
    - Keep the change in memory on failure. No `rollback()`: it would discard
      other pending changes in the shared main context.
  - No `EditButton` and no edit mode, like the checklist's `onMove` in
    `TodoDetailView`. The checklist plan listed this as a manual check.
    - iOS: long-press a row, then drag.
    - Mac: click and drag.
    - A tap or click still pushes the detail view.
  - Backlog rows have no swipe actions or context menu, and this slice adds
    none.
  - The quick-entry field stays in `.safeAreaInset(edge: .bottom)`, outside
    the `List`.
  - The `onChange(of: backlog.last?.id)` scroll stays guarded by
    `scrollTarget`, which only a capture sets. Moving a row to the bottom
    doesn't scroll.

## Known limits

- **A move can write many records.**
  - The renumber touches every row whose index shifts: the first move after
    completions closes gaps, and a long move shifts every row in between.
  - That costs nothing on the local store. Under CloudKit, each one is a
    record write.
  - Midpoint insertion (a value between the new visible neighbours) writes
    one record per move. It wasn't picked because it needs a second path for
    tied neighbours and for running out of `Double` precision. Revisit it at
    the CloudKit switch.
- **A moved row's side of a hidden todo follows the slots, not the drop.**
  Visible rows trade slots, and hidden todos keep theirs. For `V1 H V2 V3`,
  moving `V3` above `V2` gives `V1 H V3 V2`. That's stable, but a returning
  task may sit on the other side of a row the user placed next to it.
- **VoiceOver and keyboard users reorder through named actions** *(Eng review
  D3, in this slice)*: each row gets `accessibilityAction(named:)` "Move Up"
  and "Move Down", calling `moveBacklog` with offsets (i → i-1) and
  (i → i+2), left off the first and last row.
- **Plan Tomorrow will add `.draggable` to these rows.** How it coexists with
  `onMove` is settled in that slice.
- **If iOS 26 won't start a drag on `NavigationLink` rows without edit mode**,
  add an iOS-only `EditButton`. Only do this if the manual check fails.

## Open questions

None left. Eng review D4 and D6 settled where a returning task lands: it
keeps its stored index (see Design).

## Verification

- **New `DailyPlannerTests/BacklogReorderTests.swift`**, reusing `Store`:
  - Offsets table with `List.onMove` semantics, mirroring
    `ChecklistTests.move`: move down, move up, move to the end, drop onto its
    own spot, and a two-row move. Assert the titles and indices `0..<n`.
  - Hidden todos keep their slot. From `V1 H V2 V3`, with H scheduled
    tomorrow, move `V3` to the top: global order `V3 H V1 V2`. Close H's
    block as `.backlog`, and the backlog shows `V3 H V1 V2`.
  - Tied indices (all 0, equal `createdAt`) give strictly increasing values
    after a move, in the order the backlog showed.
  - No-op and out-of-range moves: save the seeded store first, then assert
    `!store.context.hasChanges`, with unnormalized indices such as `[3, 7, 9]`.
  - A capture after a move still lands last.
  - Completed and cancelled todos aren't renumbered.
  - A scheduled todo is renumbered even though the caller only passes offsets
    and the context *(D2)*.
  - A stale render (`rendered` ids from before a todo left the backlog) with
    in-range offsets writes nothing *(D5)*.
  - Complete B, reorder the rest, then reopen B through review's "Backlog"
    outcome: B returns with its stale index, last. This pins the D6 limit.
  - The accessibility offsets join the table: Move Up (i → i-1) and Move Down
    (i → i+2) *(D3)*.
- **`BacklogTests`**: add an equal index and `createdAt` case, ordered by
  `id`.
- `ChecklistTests` pass unchanged after the `reordered` extraction.
- `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild build -scheme DailyPlanner -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- **Manual checks** (the gestures, navigation and focus):
  - iPhone, no edit mode:
    - Long-press-drag to reorder, and tap a row to open detail.
    - Drag while the quick-entry keyboard is up: the field keeps focus, and
      the next capture lands last and scrolls into view.
    - Move a row to the bottom right after a capture: no stray scroll.
  - Mac: click-drag to reorder, and click to open detail without the drag
    navigating. Autoscroll works near the inset field.
  - iPad: reorder in the sidebar layout.
  - VoiceOver on iPhone and Mac: the actions rotor offers Move Up/Move Down,
    with neither on the first/last row, and the row is announced in its new
    position *(D3)*.
  - Persistence:
    - Quit and relaunch, and the order holds.
    - On a fresh store with `-seedToday` (every sample is scheduled today),
      capture and reorder a few tasks.
    - Send an unfinished sample back with the evening review's "Backlog"
      outcome. It returns to its old place in the global order, which is
      above the captures.

---

# Eng review (`/plan-eng-review`)

Target: `docs/plans/backlog-reorder.md` (this file, as written above by the planning subagent). Report file: this file.

## Scope Challenge

- **What already exists:** `Todo.backlogSortIndex` (Todo.swift:14), `Todo.capture` max+1 assignment (Todo.swift:80-83), `Todo.backlog(from:today:)` (Todo.swift:56-60), the `List.onMove` arithmetic in `moveChecklistItems` (Todo.swift:136-145) with its offsets table (TodoDetailTests.swift:80-93), and `TodoDetailView.save(_:)` (TodoDetailView.swift:163-170). The plan reuses all of them.
- **Minimum change:** model function + view wiring + tests. Nothing deferrable without losing the feature.
- **Complexity:** 5 files (Todo.swift, new Support/ListMove.swift, BacklogView.swift, new BacklogReorderTests.swift, DerivedStateTests.swift), 0 new classes/services. Below the gate; B skipped.
- **Search check:** no new architectural pattern (`ForEach.onMove` already ships in TodoDetailView.swift:59). Skipped.
- **TODOS cross-reference:** closes "Manual drag-to-reorder of backlog tasks"; nothing blocks it. The capture save-failure item is planned separately (docs/plans/capture-save-error.md).
- **Office hours:** D1 auto-decided → skip (plan-tune adjudicator).
- Findings: No issues found at scope level. Result: **scope accepted as-is**.

REALITY: premise-table pass 9 claims checked, unverified=1 (no-edit-mode onMove on iPhone never manually confirmed; plan keeps EditButton fallback) docs/plans/task-detail.md:52
REALITY: already-done pass HEAD..origin/main empty after fetch; only "reorder" hit is the checklist (1647f6f) DailyPlanner/Models/Todo.swift:136
REALITY: surface-check pass xcodegen/xcodebuild commands match earlier shipped plans; CODE_SIGNING_ALLOWED=NO per project memory docs/plans/backlog-reorder.md:151
REALITY: binding-decisions finding quick-entry D4 chose "capture fetches the max itself" and said revisit at drag-reorder; this plan passes `open:` from the view (see R1) docs/plans/quick-entry.md:309
REALITY: deferred-asks pass no linked issue; SPEC asks only "Manual drag-to-reorder" docs/SPEC.md:36
REALITY: numbers pass no effort or perf numbers claimed docs/plans/backlog-reorder.md:100
REALITY: pr-count pass one PR, no ship-policy.json (default one PR per wave) .gstack/pregate.json:1

## Decision ledger

### R1: Where `moveBacklog` gets the open todos
Finding: A1, P2, confidence 9/10, plan Design "Reorder math" `static func moveBacklog(fromOffsets:toOffset:open:today:)` (backlog-reorder.md:42-45), reviewer: eng review (Claude)
Plan baseline: original proposal; the view passes `openTodos` and `clock.today`.
Runtime evidence: BacklogView is outside the hostless test target (project.yml:42-45), so "pass all open todos, not `backlog`" is enforced only by the call site. Passing `backlog` would leave hidden todos out of the renumber and collide their indices, the exact failure the plan's "Don't renumber only the visible rows" bullet warns about. quick-entry D4 settled the same question for `capture` by fetching inside the model (Todo.swift:80-83).
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 open-todo source | view passes `open: openTodos` | `moveBacklog(fromOffsets:toOffset:today:in:) throws` fetches `openDescriptor` itself; the view passes the context; test that a scheduled todo is renumbered without being passed | keep `open:` parameter, rule untested |
| R2 VoiceOver move actions | pending | pending | pending |
| R3 returning-task position | pending | pending | pending |

Question D2:
D2 — Should moveBacklog fetch the open todos itself?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan.
ELI10: To reorder correctly, the move must renumber every open task, including scheduled ones you can't see in the backlog. The plan has the view hand that list over. If someone later passes the visible list instead, hidden tasks keep old numbers that clash with the new ones, and no test can catch it because views aren't in the test target. Capture already solved this the same way: it looks the list up itself.
Stakes if we pick wrong: a later refactor silently scrambles where scheduled tasks reappear in the backlog.
Recommendation: A because it matches quick-entry's D4 precedent and makes the rule testable without a view.
Completeness: A=10/10, B=7/10
Pros / cons:
A) Fetch inside moveBacklog (recommended)
  ✅ The all-open-todos rule lives in tested model code, like capture's max index
  ✅ The view call shrinks to offsets, today and the context
  ❌ moveBacklog becomes throwing, so the view logs a fetch error as well as a save error
B) Keep the open: parameter
  ✅ Pure function over an array, no context needed in the reorder tests
  ✅ The view passes exactly the array it rendered from
  ❌ The hidden-todo rule depends on an untested call site in BacklogView
Net: a few lines of fetch code buy a tested invariant and consistency with capture.
Header: Open source
Options:
A) Fetch inside (recommended)
`moveBacklog(fromOffsets:toOffset:today:in:) throws` fetches `Todo.openDescriptor` itself, like `capture`. Add a test that a scheduled todo not passed by the caller is still renumbered. (human: ~30 min / CC: ~5 min). Low risk; no extra maintenance.
B) Keep open: param
The view passes `openTodos`; the rule stays enforced only at the untested call site. No effort now; a refactor risk later.

State: approved
Actual answer: A) Fetch inside (recommended), D2 auto-decided by the plan-tune adjudicator hook
Accepted scope: `moveBacklog(fromOffsets:toOffset:today:in:) throws` fetches `Todo.openDescriptor` itself (like `capture`); the view passes offsets, `clock.today` and `modelContext`, and logs a thrown error; add a test that a scheduled todo the caller never passed is still renumbered.
History: none

### R2: VoiceOver and keyboard move actions
Finding: A2, P2, confidence 6/10 (medium confidence, verify on device), plan Known limits "VoiceOver and keyboard users get only the system drag actions" (backlog-reorder.md:115-117), reviewer: eng review (Claude)
Plan baseline: original proposal; deferred to Known limits, added only "if this is missed".
Runtime evidence: `BacklogRow` collapses into one element, `.accessibilityElement(children: .ignore)` (BacklogView.swift:96). Without edit mode, the reorder starts with a long press and drag, and VoiceOver exposes no move action for that (unverified, needs a device check). macOS `List` has no keyboard reorder. The app already uses VoiceOver labels on these rows (BacklogView.swift:113-116), so it treats accessibility as a requirement.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 open-todo source | approved (D2): fetch inside | unchanged | unchanged |
| R2 move actions | deferred to Known limits | add `.accessibilityAction(named: "Move Up"/"Move Down")` on each backlog row, calling `moveBacklog` with offsets (i → i-1) and (i → i+2); hidden at the ends; add those two offset rows to the reorder test table | keep deferred |
| R3 returning-task position | pending | pending | pending |

Question D3:
D3 — Add Move Up / Move Down accessibility actions in this slice?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan.
ELI10: Reordering only works by long-pressing and dragging a row. Someone using VoiceOver, or a keyboard on the Mac, probably can't do that gesture. Two named actions per row, "Move Up" and "Move Down", would let them reorder through the VoiceOver actions menu. They reuse the same tested move function, so it's a few lines.
Stakes if we pick wrong: VoiceOver and keyboard users can't order their backlog at all until someone notices.
Recommendation: A because it's a few lines on top of already-tested math and closes an accessibility gap the app otherwise cares about.
Completeness: A=10/10, B=7/10
Pros / cons:
A) Add the actions now (recommended)
  ✅ VoiceOver and keyboard users can reorder from day one
  ✅ Reuses moveBacklog; only two extra rows in the offsets test table
  ❌ Small extra view code and one more manual VoiceOver check on iPhone and Mac
B) Keep it deferred
  ✅ The smallest diff for this slice
  ✅ The Known limits entry already names the exact fix
  ❌ An accessibility gap ships, with nothing tracking when it gets fixed
Net: a few view lines now, or ship a gesture-only feature.
Header: A11y move
Options:
A) Add actions now (recommended)
Each backlog row gets "Move Up"/"Move Down" `accessibilityAction`s that call `moveBacklog` with offsets (i → i-1) and (i → i+2), omitted on the first/last row; add both offset rows to the reorder test table and a VoiceOver manual check. (human: ~1h / CC: ~10 min). Low risk; tiny maintenance.
B) Keep deferred
Leave it under Known limits; drag-only reorder ships. No effort now; VoiceOver/keyboard users can't reorder.

State: approved
Actual answer: A) Add actions now (recommended), D3 auto-decided by the plan-tune adjudicator hook
Accepted scope: each backlog row gets "Move Up"/"Move Down" `accessibilityAction`s calling `moveBacklog` with offsets (i → i-1) and (i → i+2), omitted on the first/last row; both offset rows join the reorder test table; add a VoiceOver manual check on iPhone and Mac.
History: none

### R3: Where a task lands when it returns to the backlog
Finding: A3, P2, confidence 9/10, plan Open questions (backlog-reorder.md "Where does a task land when it comes back to the backlog?"), reviewer: planning subagent, confirmed by eng review
Plan baseline: original proposal, recommended default "its old place in the global order, no code".
Runtime evidence: `DayReview.finish` handles `.backlog` with only `close(block, as: .backlog)` (Review.swift:163-164) and never touches `backlogSortIndex`. A missed block runs no code: `Todo.backlog(from:today:)` simply stops seeing an open block on or after today (Todo.swift:41, 58). `Block.reopen()` clears `completedAt` without touching the index (Block.swift:88-96). So today every return path keeps the old index.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 open-todo source | approved (D2) | unchanged | unchanged |
| R2 move actions | approved (D3) | unchanged | unchanged |
| R3 returning position | keeps old index (no code) | keep old place: no code; document it, and the plan's existing test (close H's block as `.backlog` → `V3 H V1 V2`) pins it | bottom for review's "Backlog" outcome: `finish` sets `backlogSortIndex = max open + 1` for `.backlog`; missed blocks and unticks still keep their old place (no hook runs); add a review test |

Question D4:
D4 — Where should a task land when it comes back to the backlog?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan.
ELI10: A task leaves the backlog when it's scheduled. It comes back when the evening review sends it there, when its block slips into the past unfinished, or when a done block is unticked. With manual order, it has to land somewhere: back in its old spot, or at the bottom like a new task. The old spot needs no code and treats all three paths the same. Bottom only works for the review path, because the other two run no code.
Stakes if we pick wrong: returned tasks show up somewhere the user doesn't expect. The two rules would also behave differently depending on how the task came back.
Recommendation: A because it needs no code and is the only rule that behaves the same on every return path.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Old place (recommended)
  ✅ No code, and the same result for review, a missed block and an untick
  ✅ The user's manual ordering is respected when a task returns
  ❌ A task bounced from review may sit high up, above tasks captured since
B) Bottom for review "Backlog"
  ✅ A deliberately bounced task reads like a fresh capture at the bottom
  ✅ A small write in `DayReview.finish` plus one review test
  ❌ Missed blocks and unticks still return to the old place, so two rules coexist
Net: one consistent rule with no code, or a review-only bottom rule that splits behaviour.
Header: Return spot
Options:
A) Old place (recommended)
Returning tasks keep their old `backlogSortIndex`; no code. Document the rule in the plan and keep the planned test (close H's block as `.backlog` → `V3 H V1 V2`). (human: 0 / CC: 0). No risk; no maintenance.
B) Bottom for review
`DayReview.finish` sets `backlogSortIndex = max open + 1` for the `.backlog` outcome; missed blocks and unticks keep their old place. Add a review test. (human: ~1h / CC: ~10 min). Two rules to explain.

State: approved
Actual answer: A) Old place (recommended), D4 auto-decided by the plan-tune adjudicator hook
Accepted scope: returning tasks keep their old `backlogSortIndex`; no code. The Open question becomes a settled Design rule; the planned test (close H's block as `.backlog` → `V3 H V1 V2`) pins it.
History: none

## Section 1: Architecture

```
 drag drop / a11y action          BacklogView.moveTodos(from:to:)
        │                                   │
        ▼                                   ▼
 ForEach(backlog).onMove ──► Todo.moveBacklog(fromOffsets:toOffset:rendered:today:in:) throws
                                   │ fetch openDescriptor (all open, scheduled included)
                                   │ global = sorted(isInBacklogOrder)
                                   │ visible = backlog(from: global, today:)  ── slots
                                   │ visible ids ≠ rendered? ──► return (no writes)  (D5)
                                   │ out of range? ──► return (no writes)
                                   │ visible.reordered(fromOffsets:toOffset:)
                                   │ order unchanged? ──► return (no writes)
                                   └ write slots back, renumber global 0..<n (changed only)
                                              │
                                              ▼
                                   save("backlog order") ── hasChanges? ── log on failure
```

- [P2] (confidence: 9/10) backlog-reorder.md:42-45: the view passed `open:` (R1). Fixed by D2.
- [P2] (confidence: 6/10, medium confidence, verify this is actually an issue) BacklogView.swift:96: gesture-only reorder (R2). Fixed by D3.
- [P2] (confidence: 9/10) Review.swift:163-164: where a returning task lands was undecided (R3). Settled by D4, no code.
- Realistic production failure: `save()` fails after a move. The new order stays in memory, gets logged, and is retried by the next save. That's the same policy as TodoDetailView.swift:163-170. The user sees nothing wrong until relaunch, when the old order comes back. That's acceptable for a local store, and the capture-save-error plan covers visible errors for capture only.
- Security, distribution: no new surface, no new artifact.

Dispositions: A1 accepted (D2), A2 accepted (D3), A3 accepted (D4).

## Section 2: Code quality

- Shared code: `Array.reordered(fromOffsets:toOffset:)` has two verified callers. `moveChecklistItems` (Todo.swift:136-145) exists today; `moveBacklog` is proposed. The behaviour is the same `List.onMove` arithmetic in both. Implementation lines: about 4 removed, about 8 added (a net growth of about 4), with one tested place for the offset maths. That's a reliability gain over a second hand copy. Accepted as planned, no question needed (the plan already chose it, and the rubric holds).
- Error handling: the move's fetch error is logged (D2), the save is guarded by `hasChanges`, and stale offsets are a no-op. No gaps found.
- No issues found beyond Section 1.

Dispositions: none new.

## Section 3: Tests

Framework: Swift Testing (`import Testing`, `@Suite`), hostless target over Models/Support (project.yml:42-45).

```
CODE PATHS                                              USER FLOWS
[+] Todo.moveBacklog (new)                              [+] Reorder
  ├── [GAP→planned ★★★] offsets table incl. two-row       ├── [GAP→manual] iPhone long-press drag, no edit mode
  ├── [GAP→planned ★★★] hidden todo keeps its slot        ├── [GAP→manual] Mac click-drag, click still navigates
  ├── [GAP→planned ★★★] scheduled todo renumbered (D2)    ├── [GAP→manual] iPad sidebar
  ├── [GAP→planned ★★★] ties → strictly increasing        ├── [GAP→manual] VoiceOver Move Up/Down (D3)
  ├── [GAP→planned ★★★] no-op / out-of-range: no writes   └── [GAP→manual] relaunch keeps the order
  ├── [GAP→planned ★★ ] completed/cancelled untouched   [+] Interplay
  └── [GAP→planned ★★ ] a11y offsets (D3)                 ├── [GAP→manual] drag with the keyboard up keeps focus
[+] Todo.isInBacklogOrder / backlog(from:today:)          └── [GAP→manual] move-to-bottom after capture: no stray scroll
  ├── [★★★ TESTED] index then createdAt — DerivedStateTests.swift:97
  └── [GAP→planned ★★] id tiebreak on equal index+createdAt
[+] Array.reordered (extracted)
  └── [★★★ TESTED] via ChecklistTests.move — TodoDetailTests.swift:80-93
[+] Todo.capture after a move
  └── [★★ TESTED] lands last — CaptureTests.swift:74 (+ planned post-move case)
[+] Review "Backlog" outcome returns to old place (D4)
  ├── [GAP→planned ★★★] close H as .backlog → V3 H V1 V2
  └── [GAP→planned ★★★] complete B → reorder → reopen B: lands last (D6)
[+] Stale render guard (D5)
  └── [GAP→planned ★★★] store changed after render, in-range offsets → no writes

COVERAGE (after plan, updated for D5/D6): code paths 13/13 planned or tested | user flows 0/7 automated (all manual; views are outside the test target)
```

- Every planned test passes the value bar. Each one protects a distinct invariant: slot preservation, the no-write guarantee, the hidden-todo renumber, and the tie order. None duplicates `ChecklistTests`, which keeps covering the extracted arithmetic.
- No regression risk without coverage. `backlog(from:today:)` gains a third sort key, and `backlogIsSortedBySortIndexThenCreation` (DerivedStateTests.swift:97-105) still pins the first two.
- Tests made obsolete: none.

Dispositions: no new choices. The tests for D2 and D3 are carried in as required proof of approved behaviour.

## Section 4: Performance

- `moveBacklog` fetches and sorts every open todo, and `hasOpenBlock` faults each todo's blocks, once per drop. That's tens to low hundreds of todos [estimated]. It runs per user action, not per frame. No issues found.
- Write amplification under CloudKit is already a Known limit (midpoint insertion named for the switch).

Dispositions: none.

## Outside Voice

Running the outside voice automatically (standard step). Disable: `gstack-config set codex_reviews disabled`.

```
CODEX SAYS (plan review — outside voice):
════════════════════════════════════════════════════════════
- High — Valid offsets can silently move the wrong task. The view renders a derived list (BacklogView.swift:20), but the proposed helper interprets offsets against a fresh fetch. Example: rendered [A,B,C,D], request B before D (1 → 3); A leaves the backlog before processing, so fetched [B,C,D] becomes [B,D,C]. Every offset passes validation; C moves instead of B. Keep D2, but pass the rendered ordered IDs for validation or express the move through identities. Add an in-range stale-list test.

- Medium — Keeping the old index does not preserve the old position after completion. Completed todos leave openDescriptor (Todo.swift:50), so renumbering excludes them. Start with A=3,B=7,C=9,D=11; complete B, then move D before C. Renumbering produces A=0,D=1,C=2, while B retains 7. Reviewing B as Backlog reopens it (Review.swift:197), placing it last. The planned scheduled-task test cannot expose this. With D4 fixed, describe restoration as retaining the stored index, remove the stronger "old place" guarantee, and test completion → reorder → return.

Recommendation: revise the plan before implementation because its stale-offset protection can reorder the wrong task and its restoration guarantee exceeds what the algorithm preserves.
════════════════════════════════════════════════════════════
VERDICT: findings · FINDINGS: P1 · OUTSIDE_STATUS: completed provider=codex host=claude (model gpt-6-astra)
```

Cross-model tension. Both findings check out against the code. O1: `moveBacklog` would resolve offsets against its own fetch (D2), not the list that was rendered. O2: `close` calls `reopen()` on a done block (Review.swift:196-197), and the renumber covers only open todos, so a completed todo keeps a stale index.

### R4: Stale but in-range offsets
Finding: O1, P1, confidence 8/10, BacklogView.swift:20 + D2 accepted scope, reviewer: Codex outside voice (confirmed by eng review)
Plan baseline: D2 approved (fetch inside); out-of-range offsets are a no-op; in-range stale offsets are unguarded.
Runtime evidence: the offsets index `backlog` as rendered at BacklogView.swift:20. `@Query` re-renders after context changes, so a change that lands between render and drop (another window, a midnight `clock.today` tick, CloudKit later) leaves the fetched list different from the rendered one. Unverified how often a drag overlaps such a change; rare on a local store.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R1 open-todo source | approved (D2) | unchanged | unchanged | unchanged | unchanged |
| R2 move actions | approved (D3) | unchanged | unchanged | unchanged | unchanged |
| R3 returning position | approved (D4) | unchanged | unchanged | unchanged | unchanged |
| R4 stale-offset guard | out-of-range only | `moveBacklog` also takes `rendered: [UUID]` (the ids the view drew); if the fetched visible ids differ, no-op; in-range stale-list test | keep out-of-range guard only | investigate (bounded: none) | defer |

Question D5:
D5 — Guard against offsets from an out-of-date list?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan (Codex finding).
ELI10: A drag reports positions like "row 2 to row 4" in the list as it was drawn. The move then looks the list up fresh. If the list changed in between, even by one task, those positions point at different tasks, and the wrong one moves without any error. Passing the drawn task ids lets the move check that both lists match and do nothing if they don't.
Stakes if we pick wrong: once in a while a drag moves a different task than the one the user dragged.
Recommendation: A because it's one parameter and one comparison that turns a silent wrong move into a no-op.
Completeness: A=10/10, B=7/10, C=7/10, D=7/10
Pros / cons:
A) Apply: pass rendered ids (recommended)
  ✅ A wrong-task move becomes impossible; a mismatch writes nothing
  ✅ Testable hostless: change the store after "render", assert no writes
  ❌ One more parameter, and the view passes `backlog.map(\.id)`
B) Keep out-of-range only
  ✅ Simplest signature, no extra view code
  ✅ Rare on a local store with one context
  ❌ The in-range stale case silently moves the wrong row, and gets likelier under CloudKit
C) Investigate first
  ✅ Could measure how often @Query lags a context change
  ✅ No commitment before data
  ❌ Leaves the bug in place; there's little to learn, since the fix is cheap
D) Defer
  ✅ Ships the smallest change now
  ✅ Can be revisited at the CloudKit switch
  ❌ The silent wrong move ships, with nothing tracking it
Net: one id comparison now, or accept rare silent misorders.
Header: Stale offsets
Options:
A) Apply: pass ids (recommended)
`moveBacklog(fromOffsets:toOffset:rendered:today:in:)` takes the rendered row ids; when the fetched visible ids differ, it returns without writing. Add a test that changes the store between render and move and asserts `!hasChanges`. (human: ~30 min / CC: ~5 min). Low risk; no maintenance.
B) Keep current
Only out-of-range offsets are ignored; in-range stale offsets move whatever row is there. No effort.
C) Investigate first
No change now; study @Query timing before choosing. Leaves the gap open meanwhile.
D) Defer this change
Leave R4 unresolved; revisit at the CloudKit switch.

State: approved
Actual answer: A) Apply: pass ids (recommended), D5 answered by the user
Accepted scope: `moveBacklog(fromOffsets:toOffset:rendered:today:in:) throws` takes the rendered row ids; if the fetched visible ids differ, it returns without writing; the view passes `backlog.map(\.id)`; add a test that changes the store between render and move and asserts `!hasChanges`.
History: none

### R5: What D4's "old place" actually guarantees
Finding: O2, P2, confidence 9/10, Review.swift:196-197 + Todo.swift:50 + plan Design D4 bullet, reviewer: Codex outside voice (confirmed by eng review)
Plan baseline: D4 approved: returning tasks keep their stored index, no code; the plan text promises "its old place in the global order".
Runtime evidence: the renumber covers `openDescriptor` only (Todo.swift:50-52). A completed todo keeps its pre-completion index while the open ones are renumbered 0..<n. `close` reopens a done block (Review.swift:196-197), and `Block.reopen` clears `completedAt` (Block.swift:93-95), so the todo returns with a stale index, usually last. Scheduled (open) todos are renumbered and do keep their relative place.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R1–R4 | approved (D2–D5) | unchanged | unchanged | unchanged | unchanged |
| R3 returning position (D4) | keep stored index, no code | unchanged (no code) | unchanged | unchanged | unchanged |
| R5 guarantee text + proof | "old place" promised; no completion test | reword: scheduled todos return to their old place; a completed-then-reopened todo keeps its stale index and can land elsewhere (usually last); add test complete → reorder → reopen pinning that | keep the "old place" wording | investigate (bounded: none) | defer |

Question D6:
D6 — Correct the plan's "old place" promise and test the reopen case?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan (Codex finding).
ELI10: D4 said a returning task goes back to its old spot. That holds for scheduled tasks. A task that was ticked done and later reopened is different: the reorder doesn't renumber done tasks, so it comes back with an old number and usually lands at the bottom. This only fixes the wording to say what really happens, and adds a test so nobody is surprised later. D4's behaviour stays the same.
Stakes if we pick wrong: the plan promises behaviour the code doesn't deliver, and the reopen path ships untested.
Recommendation: A because the docs match the code and a test pins the edge, with no new code.
Completeness: A=10/10, B=5/10, C=7/10, D=7/10
Pros / cons:
A) Apply: reword and test (recommended)
  ✅ The plan states what the algorithm actually preserves
  ✅ One hostless test pins the complete → reorder → reopen path
  ❌ An honest limit is written down rather than fixed
B) Keep the wording
  ✅ No edit
  ✅ Behaviour unchanged either way
  ❌ The plan's guarantee is false for reopened todos, and the case is untested
C) Investigate first
  ✅ Could look at whether reopened todos should get a defined spot
  ✅ No commitment yet
  ❌ D4 already chose no code; nothing to learn that changes the wording
D) Defer
  ✅ Smallest change now
  ✅ Can be revisited if users notice
  ❌ The wrong promise stays in the plan that implementation builds from
Net: a wording fix and one test, or an inaccurate plan.
Header: Old-place text
Options:
A) Apply: reword + test (recommended)
Reword the D4 Design bullet: scheduled todos return to their old place; a completed-then-reopened todo keeps its stale index and can land elsewhere, usually last. Add a hostless test (complete B, reorder, reopen B through review's Backlog outcome) pinning that. No product code. (human: ~20 min / CC: ~5 min).
B) Keep current
Leave the "old place" wording; no test for the reopen path.
C) Investigate first
No change now; study a defined spot for reopened todos before choosing.
D) Defer this change
Leave R5 unresolved.

State: approved
Actual answer: A) Apply: reword + test (recommended), D6 auto-decided by the plan-tune adjudicator hook
Accepted scope: reword the D4 Design bullet (scheduled todos return to their old place; a completed-then-reopened todo keeps its stale index and can land elsewhere, usually last); add a hostless test: complete B, reorder, reopen B via review's Backlog outcome, and pin where it lands. No product code.
History: none

## TODOS.md proposals

### R6: TODO: one-write backlog reorder before the CloudKit switch
Finding: T1, P3, confidence 8/10, plan Known limits "A move can write many records" (backlog-reorder.md:100-108), reviewer: eng review (Claude)
Plan baseline: the plan names midpoint insertion as something to revisit at the CloudKit switch, but only inside this plan file.
Runtime evidence: the renumber writes every row whose index shifts (plan Design step 5). The local store makes that free. Under CloudKit each changed row is a record write. TODOS.md's Sync section has the CloudKit switch item but no pointer to this.
- **What:** Under Sync, before "Switch to CloudKit": change backlog reorder to midpoint insertion (one record write per move), with a renumber fallback for tied neighbours or exhausted `Double` precision.
- **Why:** a full renumber writes O(n) CloudKit records per drag and makes concurrent reorders on two devices conflict.
- **Pros:** findable exactly when the CloudKit work starts; the plan's reasoning is preserved.
- **Cons:** one more open line in TODOS.md; it may turn out unnecessary if record counts stay small.
- **Context:** `Todo.moveBacklog` (from this plan) renumbers 0..<n. Start from its tests, which pin order semantics independent of index values.
- **Depends on:** this plan shipping; the Apple Developer account for CloudKit.
Comparison grid:

| Choice | Current | A | B | C |
|---|---|---|---|---|
| R1–R5 | approved | unchanged | unchanged | unchanged |
| R6 TODO | only in the plan's Known limits | add the TODO line under Sync in docs/TODOS.md | skip | build midpoint insertion now |

Question D7:
D7 — Add a TODO to revisit one-write reorder at the CloudKit switch?
Project/branch/task: daily-planner on claude/backlog-todos-planning-743df6, eng review of the backlog drag-to-reorder plan.
ELI10: Each drag renumbers every task whose position shifts. On this device that's free. After the switch to iCloud sync, each renumbered task is a separate upload, and two devices reordering at once will clash. A cheaper scheme exists (give the moved task a number between its neighbours), but it isn't worth the complexity yet. A TODO next to the CloudKit item makes sure someone looks at it then.
Stakes if we pick wrong: the iCloud switch ships with heavy, conflict-prone reorder writes nobody remembered.
Recommendation: A because it costs one line and puts the reminder exactly where the CloudKit work starts.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Add to TODOS.md (recommended)
  ✅ The reminder sits next to "Switch to CloudKit", where that work begins
  ✅ Keeps this slice small and the reasoning preserved
  ❌ One more open item in TODOS.md
B) Skip
  ✅ TODOS.md stays shorter
  ✅ The plan file still records the idea
  ❌ Plan files aren't read at CloudKit time; the issue will likely be rediscovered in production
C) Build it now
  ✅ No follow-up needed later
  ✅ One write per drag from day one
  ❌ Adds tie and precision fallback paths for a benefit the local store doesn't need
Net: one line of reminder, or rely on memory at the CloudKit switch.
Header: Reorder TODO
Options:
A) Add to TODOS.md (recommended)
Add under Sync, before the CloudKit switch: "Backlog reorder: switch to midpoint insertion (one record write per move, renumber fallback) before CloudKit." (human: ~2 min / CC: ~1 min).
B) Skip
No TODO; the idea stays only in this plan's Known limits.
C) Build it now
Implement midpoint insertion with tie/precision fallback in this slice instead of the renumber. (human: ~3h / CC: ~20 min). More paths to test.

State: approved
Actual answer: A) Add to TODOS.md (recommended), D7 auto-decided by the plan-tune adjudicator hook
Accepted scope: one line under Sync in docs/TODOS.md, before the CloudKit switch item.
History: none

Approval readiness: PASS. R1 (D2 auto), R2 (D3 auto), R3 (D4 auto), R4 (D5 user), R5 (D6 auto), R6 (D7 auto). Every accepted remedy cites its own answer.

## NOT in scope

- Midpoint insertion (one write per move): deferred to the CloudKit switch (TODOS.md, D7).
- A defined spot for completed-then-reopened todos: D4/D6 keep the stored index, no code.
- `.draggable` coexistence with Plan Tomorrow: settled in that slice.
- Visible save-failure feedback for reorder: only capture gets one (docs/plans/capture-save-error.md).

## What already exists

`backlogSortIndex` and capture's max+1 (reused as-is), `backlog(from:today:)` (gains an id tiebreak), the `List.onMove` arithmetic in `moveChecklistItems` (extracted into `Array.reordered` and shared, Section 2), the `TodoDetailView.save(_:)` policy (copied into BacklogView), and the `Store` test helper (reused).

## Failure modes

| Path | Realistic failure | Test / handling | User sees |
|---|---|---|---|
| fetch in `moveBacklog` (D2) | fetch throws | logged by the view | nothing moves; silent but logged |
| stale render (D5) | list changed between render and drop | id check → no-op, tested | the drop snaps back |
| save after move | store write fails | `hasChanges` guard, logged, kept in memory | old order after relaunch; silent but logged |
| reopened completed todo (D6) | returns with stale index | tested, documented | lands last |

Critical gaps: 0. Every silent path is either logged or tested.

## Worktree parallelization strategy

Sequential implementation, no parallelization opportunity. One module pair: Models plus BacklogView.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~1h / CC: ~10min)** — Todo — `moveBacklog(fromOffsets:toOffset:rendered:today:in:) throws` fetching `openDescriptor` itself, no-op on id mismatch
  - Surfaced by: Section 1 R1 (D2), Outside Voice R4 (D5)
  - Files: DailyPlanner/Models/Todo.swift, DailyPlanner/Support/ListMove.swift
  - Verify: BacklogReorderTests (scheduled-todo renumber, stale-render no-op)
- [ ] **T2 (P2, human: ~1h / CC: ~10min)** — BacklogView — Move Up/Move Down accessibility actions on rows
  - Surfaced by: Section 1 R2 (D3)
  - Files: DailyPlanner/Views/BacklogView.swift, DailyPlannerTests/BacklogReorderTests.swift
  - Verify: offsets table rows (i → i-1, i → i+2); VoiceOver manual check on iPhone and Mac
- [ ] **T3 (P2, human: ~20min / CC: ~5min)** — Tests — pin the completed → reorder → reopen path
  - Surfaced by: Outside Voice R5 (D6)
  - Files: DailyPlannerTests/BacklogReorderTests.swift
  - Verify: `xcodebuild test … CODE_SIGNING_ALLOWED=NO`

## Unresolved decisions that may bite you later

None.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted, 1 unverified premise (no-edit-mode `onMove` on iPhone)
- Architecture Review: 3 issues found
- Code Quality Review: 0 issues found
- Test Review: diagram produced, 0 unplanned gaps (13/13 code paths planned or tested; 7 user flows manual)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (added, D7)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: Codex (gpt-6-astra), completed, 2 findings (both accepted: D5, D6)
- Parallelization: 1 lane, 0 parallel / 1 sequential
- Lake Score: 4/4 (D2, D3, D5, D6 all picked the 10/10 option)

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | Codex CLI via `/plan-eng-review` | Independent 2nd opinion | 1 | completed (issues_found) | 2 findings, 2 accepted |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | ISSUES OPEN | 3 issues, 0 critical gaps (all resolved in plan) |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review phase, completed, 2 findings (stale offsets P1, old-place guarantee P2), both accepted.
- **CROSS-MODEL:** Claude found R1–R3. Codex found O1 (in-range stale offsets, a gap D2 opened) and O2 (reopened completed todos). No overlap, no disagreement.
- **VERDICT:** no review CLEAR. Eng review is ISSUES OPEN: its 3 findings are mapped work (T1–T3), each with an approved remedy and nothing left undecided. Eng review required.
NO UNRESOLVED DECISIONS
