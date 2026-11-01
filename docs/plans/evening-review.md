# Plan: Evening review (step 1)

Branch: `claude/todo-prioritization-0857ff` · Base: `main` @ dde7276 (quick entry shipped in #6)

## Goal

The Plan tab is a placeholder that counts unreviewed days. This slice turns it
into Step 1 of the evening session: walk through each unreviewed day, give
every block an outcome, record how long done blocks took, and save a
`DayReview`. Items from `docs/TODOS.md` → "3. Review + Plan Tomorrow" → "Step 1":

1. Review covers every unreviewed past day plus today
2. Done blocks: confirm actual time with one tap (defaults to planned, −/+ 15m · 30m · 1h · 2h · custom)
3. Not-done blocks: outcome picker (Tomorrow · Backlog · Drop)
4. Save a `DayReview` when a day's review is finished
5. Decide how blocks added to a day after its review get reviewed (see D6)

### Not in this slice (stay unchecked)

- Morning gate (reviewing before Today on the first launch after a skipped
  evening). It reuses `ReviewView` with `includingToday: false` and a different
  target day (see D4); its own slice.
- Day summary: planned vs. actual, done vs. planned, estimate accuracy, 14-day
  average. Needs the accuracy basis decided first (D8); next slice.
- Step 2, Plan tomorrow. After the last day is reviewed, the Plan tab shows a
  placeholder for it.

## Constraints from the repo

- **Parallel work.** Two other branches are open:
  - Today drag (`claude/today-todos-planning-f32d7e`) edits `Models/Block.swift`
    (`isReschedulable`, `move`, `resize`), `DayTimeline`, `BlockView`,
    `TodayView`, `TimelineStyle`, `TimelineGeometry`.
  - Backlog estimates (`claude/backlog-todos-planning-2ebe19`) adds
    `Support/Estimate.swift` and edits `Models/Todo.swift`, `BacklogView`.

  This slice touches none of those files. Review logic goes in a new
  `Models/Review.swift` as extensions; the only existing model file changed is
  `Models/DayReview.swift` (D6). `docs/TODOS.md` edits stay inside section 3.
- **Depends on `Support/Estimate.swift`** (backlog estimates) for duration
  labels (`Estimate.short`, `Estimate.spoken`) and the shared presets. Build
  the model layer and tests first; they don't need it. Build the view after
  that branch merges, then rebase. Don't write a second formatter.
- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `Models` and `Support`. Everything worth testing (which blocks to show,
  choice prefill, applying choices, the adjust clamp) lives there.
- **"Today" comes from `DayClock.today`.** Tomorrow is
  `Calendar.current.date(byAdding: .day, value: 1, to: clock.today)`, never
  `+ 86400` and never `block.day + 1` (D4).
- **macOS 15 deployment target.** Plain `List`, `Section`, `Menu`, `Button`,
  `Picker`, `Stepper`; nothing newer than iOS 18 / macOS 15.
- **No schema change.** `Block.outcome`/`actualMinutes`, `Todo.cancelledAt` and
  `DayReview` already exist.
- **Saves.** Today saves after every tick (today-timeline-blocks R2), so the
  main context has no unrelated pending changes when Review finishes a day;
  `rollback()` on failure is safe.
- **Blocks only come from the seed (R10).** Until Plan Tomorrow step 2 lands,
  nothing in the app creates blocks except `-seedToday`, so Review is
  reachable only through the seed. Plan Tomorrow step 2 is the next slice.

## Design

### Data flow

```
DayClock.today ──┐
@Query [Block] ──┼─► DayReview.unreviewedDays(…, includingToday: true) ──► [Date]
@Query [DayReview]┘                                  │ first (oldest)
                                                     ▼
                         Block.review(on: day, from: blocks) ──► [Block]
                                                     │
                                                     ▼
                     ReviewView(day:, blocks:, position: "1 of 3", targetDay:)
                       @State ReviewDraft  (choices per block id, in memory)
                                                     │ "Finish day"
                                                     ▼
          DayReview.finish(day:, blocks:, draft:, targetDay:, now:, in: context)
            applies every choice + inserts/updates DayReview, one save
                                                     │
                                                     ▼
              @Query re-runs → day leaves unreviewedDays → next day (or Step 2 placeholder)
```

### Files

| File | Change |
| --- | --- |
| `Models/Review.swift` (new) | `Block.review(on:from:)`, `ReviewChoice`, `ReviewDraft`, `DayReview.finish(…)`, `ReviewChoice.adjusted(_:by:)`. |
| `Models/DayReview.swift` | `unreviewedDays` also lists a reviewed past day that has an undecided block (D6). |
| `Views/PlanView.swift` (new) | `PlanView` moves here from `PlaceholderViews.swift`: shows `ReviewView` for the oldest unreviewed day, else the Step 2 placeholder. |
| `Views/ReviewView.swift` (new) | One day's review: header, block rows, Finish button. |
| `Views/PlaceholderViews.swift` | Deleted (empty after the move). Run `xcodegen generate`. |
| `DailyPlannerTests/ReviewTests.swift` (new) | Model tests, reusing `Store`. |
| `docs/TODOS.md` | Tick the five items above (section 3 only). |

### Which blocks a day's review shows

`Block.review(on day: Date, from blocks: [Block]) -> [Block]`: every block on
`day` with a todo, whatever its outcome. Unlike `Block.timeline` it keeps
anytime blocks (they count towards `unreviewedDays`) and closed outcomes (so a
re-review after D6 shows the whole day). Order: timed blocks by start, then
anytime blocks, ties by `id` like `timeline`.

### Choices

```swift
enum ReviewChoice: Equatable {
    case done(actualMinutes: Int)
    case tomorrow
    case backlog
    case drop
}
```

`ReviewDraft` holds `[UUID: ReviewChoice]` keyed by `Block.id`, prefilled from
the store:

| Block state | Prefill | Row shows |
| --- | --- | --- |
| open | none | outcome picker (D1 adds Done) |
| done, `actualMinutes == nil` | none | actual time, unconfirmed, prefilled with `plannedMinutes` (D2) |
| done, `actualMinutes` set | `.done(actualMinutes)` | actual time, confirmed, still adjustable |
| moved / backlog / dropped / unknown | none, locked | outcome label, no controls (D7) |

`isComplete(for blocks:)`: every block that isn't locked has a choice. The
Finish button is disabled until then, with "2 left" next to it.

Actual time: `ReviewChoice.adjusted(_ minutes: Int, by delta: Int) -> Int`,
clamped to `5...1440` (D10). Adjust menu: −15m, +15m, +30m, +1h, +2h,
Custom… (a stepper in `Estimate.step` steps, starting at the current value).
Labels come from `Estimate.short`.

### Finishing a day

`DayReview.finish(day:blocks:draft:targetDay:now:in:) throws` applies, for each
unlocked block with a choice:

- **`.done(actual)`**: if the block is open, `markDone(at: now)`. Set
  `actualMinutes = actual`.
- **`.tomorrow`**: if the block was done, `reopen()` first. `outcome = .moved`.
  Insert `Block(todo:, day: targetDay, startMinute: block.startMinute,
  plannedMinutes: block.plannedMinutes)`, unless the todo already has an open
  block on `targetDay` (no duplicate when two of its blocks both go to
  tomorrow, or it's already planned there).
- **`.backlog`**: reopen if done; `outcome = .backlog`. The todo shows up in
  the backlog through the existing derived state.
- **`.drop`**: reopen if done; `outcome = .dropped`; `todo.cancelledAt = now`;
  the todo's other open blocks also get `.dropped` (D5).

Then: if `DayReview`s exist for `day`, set `reviewedAt = now` on each (CloudKit
can duplicate them); otherwise insert one. Save once. On failure,
`context.rollback()` and rethrow; `ReviewView` keeps its draft and shows an
alert, matching how quick entry keeps the typed text.

`targetDay` comes from the caller: `PlanView` passes `clock.today + 1 day`.

### Screen sketch (for the design review)

```
Plan                                       (navigation title)
Yesterday · Thu 29 Oct          1 of 2
───────────────────────────────────────
DONE
  Morning run      07:00–07:45   [✓ 45m] [±]
  Write report     09:00–10:00   [ 1h  ] [±]    ← unconfirmed: tap to confirm
NOT DONE
  Call the bank    11:00–11:30   [Tomorrow|Backlog|Drop] [⋯ Done]
  Water plants     Anytime       [Tomorrow|Backlog|Drop] [⋯ Done]
───────────────────────────────────────
                     2 left   [Finish Thursday]
```

- Day title: "Today", "Yesterday", else weekday and date. "1 of N" only when
  N > 1.
- One `List` with sections Done / Not done / Decided (locked rows). Empty
  sections hidden.
- VoiceOver: each row one element ("Call the bank, 11:00 to 11:30, not
  decided"), choices as actions.
- `ReviewView` gets `.id(day)` so the draft resets when the next day comes up.
- After the last day: `ContentUnavailableView` "All reviewed" / "Planning
  tomorrow comes here."

## Open decisions (for the reviews)

Each has a recommendation; the eng and design reviews put them to Luca.

- **D1. Done in the not-done picker.** The spec lists Tomorrow · Backlog ·
  Drop. A forgotten tick is common, and evening review at 18:00 also sees
  today's 21:00 block. **Recommend:** add Done (in a `⋯` menu so the three spec
  outcomes stay primary); it then asks for actual time like a done block.
  `completedAt` is review time (`now`); stats use `Block.day`, not `completedAt`.
- **D2. Explicit confirm for done blocks.** Prefill planned and count it as
  confirmed (zero taps), or require one tap per block. **Recommend:** one tap.
  The spec says "confirm with one tap", and auto-confirming makes every
  unexamined block look like a perfect estimate.
- **D3. When choices are written.** Hold them in view state and apply on
  Finish, or write each tap. **Recommend:** hold and apply once. Changing your
  mind is free (no tomorrow block to delete), a half-done review leaves no
  partial state, and the whole thing is one testable function. Cost: leaving
  the app mid-review can lose the draft if the system kills it.
- **D4. Where Tomorrow lands.** In the evening session: `today + 1`, also when
  reviewing a day from last week (`block.day + 1` would create an open block on
  a past day, which reopens that day for review). The morning gate will pass
  `today` instead, since that's the next day to plan. Start time and planned
  duration are copied; Plan Tomorrow can rearrange them. **Recommend:** as
  described. Known gap: an anytime block moved to tomorrow stays invisible on
  Today until the anytime strip ships (same as any anytime block now).
- **D5. Drop and the task's other blocks.** Drop cancels the task, but its
  other open blocks would still show on Today, since `Block.timeline` doesn't
  check `todo.isOpen`. **Recommend:** Drop also marks them `.dropped`.
- **D6. Blocks added to a day after its review** (TODOS item). Today a day with
  a `DayReview` is never offered again, so a block added later (sync from
  another device, a future "add to today") is never reviewed. **Recommend:** a
  day is unreviewed when it has blocks and either no `DayReview` or an
  undecided block (open, or done without `actualMinutes`). Re-review shows the
  whole day; finishing updates `reviewedAt`. Small change to
  `unreviewedDays`, no schema change.
- **D7. Re-review of decided blocks.** Moved / backlog / dropped blocks from an
  earlier review could be editable, but undoing Tomorrow means deleting the
  block it created (which may have been rearranged since). **Recommend:**
  lock them; done blocks stay adjustable.
- **D8. Accuracy basis (for the stats slice).** Today drag (R3) lets resizing
  change `plannedMinutes`, so accuracy against planned can look better than it
  was; `Todo.estimateMinutes` is never touched by resize. **This slice:**
  record `actualMinutes` only and prefill from `plannedMinutes` as the spec
  says. Decide the basis in the stats slice.
- **D9. Today's blocks that haven't ended yet** (evening review at 18:00, block
  at 21:00). **Recommend:** no special case. The evening session is "done for
  the day"; D1's Done or Tomorrow covers it.
- **D10. Actual time limits.** **Recommend:** `5...1440` minutes. Estimates
  start at 15m, but a "took 5 minutes" answer is real and useful for accuracy.

## Tests

`DailyPlannerTests/ReviewTests.swift`, Swift Testing, reusing `Store`
(`now` is DST day, so `day(-1)` etc. cross a DST change):

- `review(on:)`: includes anytime and closed blocks; excludes other days and
  blocks without a todo; timed by start, then anytime.
- Draft prefill: open → none; done without actual → none; done with actual →
  `.done(actual)`; moved/backlog/dropped → locked. `isComplete` true only when
  every unlocked block has a choice.
- `adjusted`: steps, clamps at 5 and 1440.
- Finish, per choice:
  - `.done` on a done block sets `actualMinutes`, keeps `completedAt`.
  - `.done` on an open block marks it and the todo done.
  - `.tomorrow` from `day(-3)` with target `day(1)`: old block `.moved`, new
    open block on `day(1)` with the same start and planned minutes; nothing
    on `day(-2)`.
  - `.tomorrow` twice for one todo, or when it already has an open block on
    the target day: one block on the target day.
  - `.backlog`: todo appears in `Todo.backlog(from:today:)`.
  - `.drop`: `cancelledAt` set; the todo's open block on `day(1)` is `.dropped`.
  - done block given `.backlog`: reopened first, `todo.completedAt` cleared
    when no other block is done.
- Finish inserts one `DayReview`; finishing the same day again updates
  `reviewedAt` without a second one; the day leaves `unreviewedDays`.
- `unreviewedDays` (D6), added to `DerivedStateTests`' unreviewed suite: a
  reviewed past day with an open block is listed; with only decided blocks it
  isn't; done-without-actual counts as undecided.

## Verification

1. `xcodebuild test` for macOS with `CODE_SIGNING_ALLOWED=NO`, and for an iOS
   simulator.
2. Previews (`ReviewView`, `PlanView`) with an in-memory store seeded with
   three unreviewed days: done, done-unconfirmed, missed, anytime, and an
   already-moved block (locked row); light and dark; iPhone width and Mac.
3. Running app: launch with `-seedToday`, open Plan. Today is reviewable in the
   evening session, so the seed is enough. Finish the day, check Today hides
   moved/backlog/dropped blocks, Backlog lists the backlog choice, and
   relaunching tomorrow shows the moved block on Today. `DebugSeed` stays
   unchanged (the drag plan relies on it, and it's slated for removal).

## Done when

- Plan tab walks through every unreviewed day oldest first, then shows the
  Step 2 placeholder.
- Every choice is applied as above, with one save per finished day.
- Tests pass on macOS and iOS; previews render on iPhone and Mac widths.
- Five TODOS items ticked in section 3; morning gate and summary items stay
  open.

---

# Eng review (/gstack-plan-eng-review, 2026-10-31)

Target: `docs/plans/evening-review.md` (the plan above, unchanged). Report file: this file.
Branch `claude/todo-prioritization-0857ff`, base `origin/main` @ dde7276.

Plan open decisions are written "plan D…"; this review's questions are "eng D…".
Product and UI decisions (plan D1 Done option, D2 confirm tap, D7 locked rows,
D9 unfinished blocks) are routed to /plan-design-review. Plan D8 stays with the
stats slice.

## Scope Challenge

### Premise table

| # | Premise | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | Today saves after every tick | `Views/TodayView.swift:46-52` `try modelContext.save()`; on failure the tick "stays in memory" | true |
| P2 | `Block.timeline` ignores `todo.isOpen` | `Models/Block.swift:101-107` filter `$0.todo != nil && !$0.isAnytime && ($0.isOpen \|\| $0.outcome == .done)` | true |
| P3 | `unreviewedDays` has one production caller | `Views/PlaceholderViews.swift:15`; tests `DerivedStateTests.swift:125` | true |
| P4 | `reopen()` leaves `actualMinutes` set | `Models/Block.swift:87-89` sets only `outcome = nil`, `completedAt = nil` | true |
| P5 | No `DayReview` is written anywhere yet | grep `DayReview(` in `DailyPlanner/`: only the model's own init | true |
| P6 | `Store.now` makes `day(-1)` cross a DST change | `DerivedStateTests.swift:10`; learning `dst-test-needs-explicit-zone` | false outside EU time zones |
| P7 | `Support/Estimate.swift` isn't on main | `origin/main` @ dde7276 has no such file; it's in `backlog-estimates.md` §1 | true |
| P8 | A `Block(todo:)` insert shows up in `todo.blocks` before saving | `DerivedStateTests.swift:78-79` inserts a block and reads the backlog without a save | true (relied on by shipped tests) |

unverified=0

### Reality rows

REALITY: premise-table finding P6 false outside EU zones DailyPlannerTests/DerivedStateTests.swift:10
REALITY: already-done pass origin/main @ dde7276 has no review code; no commits since 2026-10-31 touch Models or PlaceholderViews DailyPlanner/Views/PlaceholderViews.swift:15
REALITY: surface-check pass named APIs (ModelContext.rollback, save, insert; Calendar.date(byAdding:)) exist on iOS 17/macOS 14+ DailyPlanner/Views/TodayView.swift:49
REALITY: binding-decisions pass no branch decisions logged; today-block-drag R3 leaves the accuracy basis to Review, plan D8 honors it docs/plans/today-block-drag.md:494
REALITY: numbers pass only numbers are clamp 5...1440 [estimated] and effort [estimated]; no measured claims docs/plans/evening-review.md:139
REALITY: deferred-asks pass no linked issue; TODOS section 3 items left out are listed under "Not in this slice" docs/TODOS.md:38
REALITY: pr-count pass one PR, no ship-policy file (default one PR per wave) docs/plans/evening-review.md:1

### Assessment

- **What already exists:** `DayReview.unreviewedDays` (which days), `Block.markDone`/`reopen` (done and undo, keeping `Todo.completedAt` right), `Todo.backlog` (Backlog choice needs no new code), `Todo.hasOpenBlock(onOrAfter:)`, the `Store` test helper, `DayClock.today`, the quick-entry save-failure pattern (`Todo.swift:83-88`). The plan reuses all of them.
- **Minimum change:** the five TODOS items need the model function, the draft, one view and the D6 rule. Nothing deferrable without leaving a TODOS item half done.
- **Complexity:** 8 files (3 new, 1 deleted, 4 edited), 3 new types (`ReviewChoice`, `ReviewDraft`, `ReviewView`). Gate tripped; see scope record.
- **Search check:** no new infrastructure or concurrency pattern; draft-then-commit in SwiftUI state with one `save()` is standard. Not searched.
- **TODOS cross-reference:** nothing blocks this plan. The debug-seed removal TODO is untouched.
- **Distribution:** no new artifact.

### Scope record

feature answers: none proposed (no cuts); structure: A, Original arrangement (eng D2, auto-decided by the plan-tune adjudicator on 2026-10-31); accepted scope: the plan as written, 8 files, 3 new types; pending remedies: R1, R1b, R2, R3, R4, R5, R6.

Design doc offer (eng D1): skipped, auto-decided by the plan-tune adjudicator.

### Findings

1. [P1] (confidence: 10/10) `DailyPlannerTests/DerivedStateTests.swift:141-145` and `:159-166`: `reviewedDayIsNotListed` and `eachDayIsListedOnceAndDuplicateReviewsStillCount` put **open** blocks on reviewed days and expect them unlisted. Plan D6 flips both; the plan's Tests section doesn't mention them. → R1, R1b
2. [P2] (confidence: 9/10) `Models/Block.swift:87-89`: `reopen()` keeps `actualMinutes`. A confirmed done block later unticked on Today, or given Backlog in a re-review, keeps a stale actual time that stats would count. → R2
3. [P2] (confidence: 8/10) Plan D3 (draft vs. per-tap writes) is an engineering choice with failure-mode consequences. → R3
4. [P2] (confidence: 8/10) Plan D5: `Block.timeline` (P2) shows a cancelled todo's open blocks. → R4
5. [P2] (confidence: 8/10) Plan D4: target day for Tomorrow. → R5
6. [P3] (confidence: 7/10) Plan D10: actual-time clamp. → R6
7. Correction (P6): the plan's Tests note "`now` is DST day, so `day(-1)` etc. cross a DST change" holds only in EU zones. No behavior changes; the Tests note is corrected in the amended plan.
8. [P3] (confidence: 8/10) `Views/TodayView.swift:46-52`: a failed tick save leaves the tick in memory, and Review's `rollback()` would discard it. Local store, failure is rare; noted under Failure modes, no remedy.

## Decision ledger

### R1: Re-review rule (plan D6)
Finding: 1, P1, confidence 10/10, `DailyPlannerTests/DerivedStateTests.swift:141-145`, `:159-166`, Claude (eng review)
Plan baseline: original proposal (plan D6): a day is unreviewed when it has blocks and either no `DayReview` or an undecided block (open, or done without `actualMinutes`); re-review shows the whole day; finishing updates `reviewedAt`.
Runtime evidence: `Models/DayReview.swift:22-34` lists only days without a review; two shipped tests assert that a reviewed day with an open block is not listed; no production code writes `DayReview` yet (P5), so no stored data changes meaning.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 re-review rule | proposal, pending | adopt plan D6 rule; TODOS item ticked | keep "a review closes the day for good"; TODOS item stays open |
| R1b regression test shape | pending | pending (asked next) | n/a: existing tests unchanged |
| R2–R6 | pending | pending | pending |

Question D3:
D3 — Should a reviewed day come back when it gets an undecided block?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Once you finish reviewing a day, the app writes a "reviewed" marker and never offers that day again. If a block later shows up on that day still undecided (synced from another device, or a block you unticked on Today), it would never get reviewed and would never count in your stats. Plan D6 says: any undecided block on a past day brings that day back for review. Two existing tests assert the opposite and would change.
Stakes if we pick wrong: blocks that silently never get an outcome, or a day you already reviewed popping up again.
Recommendation: A because it closes the TODOS item with one small rule change and no schema change
Completeness: A=9/10, B=6/10
Pros / cons:
A) Adopt the rule (recommended)
  ✅ No block can stay undecided forever, so stats never miss a day's work
  ✅ Closes the open TODOS item now, before CloudKit sync makes the case common
  ❌ Two shipped tests change meaning (their shape is the next question)
B) Keep a review final
  ✅ Simplest mental model: a reviewed day is done, nothing reappears
  ❌ Late or unticked blocks are never reviewed; the TODOS item stays open
Net: a small rule change now versus blocks that can slip past review for good.
Header: Re-review
Options:
A) Adopt rule (recommended)
`unreviewedDays` lists a past day (and today in the evening session) with blocks when it has no `DayReview` or any block that is open or done without `actualMinutes`. Re-review shows the whole day; Finish updates `reviewedAt` on existing reviews. Tests for both branches. (human: ~1h / CC: ~5 min)
B) Keep review final
`unreviewedDays` unchanged; the TODOS item "Decide how blocks added to a day after its review get reviewed" stays open. (human: 0 / CC: 0)

State: approved
Actual answer: A) Adopt rule (recommended). Eng D3 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `unreviewedDays` lists a past day (and today in the evening session) with blocks when it has no `DayReview` or any block that is open or done without `actualMinutes`; re-review shows the whole day; Finish updates `reviewedAt` on existing reviews; tests for both branches; `docs/SPEC.md` "Derived state" definition of unreviewed days updated to match (adjudicator note: SPEC.md:152-155 still says "blocks but no `DayReview`"). The TODOS item is ticked.
History: none

### R1b: Regression test shape for the re-review rule
Finding: 1, P1, confidence 10/10, `DailyPlannerTests/DerivedStateTests.swift:141-145`, `:159-166`, Claude (eng review)
Plan baseline: R1 approved (eng D3). The plan's Tests section names no change to the two existing tests.
Runtime evidence: `reviewedDayIsNotListed` (`:141-145`) inserts `store.block(store.todo(), day: -1)` (open) plus a review and expects `isEmpty`; `eachDayIsListedOnceAndDuplicateReviewsStillCount` (`:159-166`) puts an open block on reviewed day -1 and expects only day -2. Under R1 both fail.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 re-review rule | approved (eng D3) | approved, unchanged | approved, unchanged |
| R1b test shape | pending | keep both tests' intent by giving their reviewed-day blocks a decided outcome (`.done` with `actualMinutes`, or `.backlog`); add new tests for the R1 branches | flip the two tests' expectations so they assert the new listing |
| R2–R6 | pending | pending | pending |

Behavior to preserve: a day with no `DayReview` is listed; a reviewed day whose blocks are all decided is not; duplicate reviews still count as one; days sorted oldest first; orphan blocks ignored.
Intended change: a reviewed past day with an open block, or a done block without `actualMinutes`, is listed.

Question D4:
D4 — How should the two existing unreviewed-day tests change?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Two shipped tests check that a reviewed day disappears from the list, but they happen to use an undecided block on that day. The new rule brings such a day back, so both tests would fail. Either keep what they were meant to check (a fully reviewed day stays gone) by making their blocks decided, or turn them into tests of the new behavior.
Stakes if we pick wrong: losing the only test that a properly reviewed day stays gone, so a later change could bring every reviewed day back without any test failing.
Recommendation: A because it keeps the old guarantee tested and adds the new one separately
Completeness: A=10/10, B=6/10
Pros / cons:
A) Keep their intent (recommended)
  ✅ "Reviewed day with decided blocks stays gone" and "duplicate reviews count once" stay tested
  ✅ New rule gets its own named tests, so a failure says which rule broke
  ❌ Touches two existing tests plus adds two new ones in DerivedStateTests.swift
B) Flip their expectations
  ✅ Fewest edits: two `#expect` lines change
  ❌ Nothing tests that a fully reviewed day stays gone any more
Net: two extra small tests versus losing coverage of the main guarantee.
Header: Test shape
Options:
A) Keep their intent (recommended)
In `reviewedDayIsNotListed` and `eachDayIsListedOnceAndDuplicateReviewsStillCount`, make the reviewed-day blocks decided (`.backlog`, or `.done` with `actualMinutes`), expectations unchanged. Add tests: reviewed day with an open block is listed; reviewed day with a done block without `actualMinutes` is listed. (The rewritten `reviewedDayIsNotListed` already covers "only decided blocks: not listed".) (human: ~30 min / CC: ~3 min)
B) Flip expectations
Keep both tests' fixtures and change their `#expect` to the new listing; add no other tests. (human: ~10 min / CC: ~1 min)

State: approved
Actual answer: A) Keep their intent (recommended). Eng D4 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: in `reviewedDayIsNotListed` and `eachDayIsListedOnceAndDuplicateReviewsStillCount`, make the reviewed-day blocks decided (`.backlog`, or `.done` with `actualMinutes`), expectations unchanged; add tests "reviewed day with an open block is listed" and "reviewed day with a done block without `actualMinutes` is listed".
History: none

### R2: Stale `actualMinutes` on blocks that end up not done
Finding: 2, P2, confidence 9/10, `DailyPlanner/Models/Block.swift:87-89`, Claude (eng review)
Plan baseline: original proposal: Finish reopens a done block before applying Tomorrow/Backlog/Drop and says nothing about `actualMinutes`.
Runtime evidence: `reopen()` runs `outcome = nil` and `completedAt = nil` only (`Block.swift:87-89`), so `actualMinutes` survives. Reachable two ways once Review ships: a confirmed done block given Backlog in a re-review (R1), or a confirmed block unticked on Today. `Models/Block.swift` is being edited on the Today drag branch (`isReschedulable`, `move`, `resize`).
Comparison grid:

| Choice | Current | A | B | C |
| --- | --- | --- | --- | --- |
| R2 actual time on non-done blocks | kept (pending) | Finish sets `actualMinutes = nil` for every Tomorrow/Backlog/Drop choice; `Block.swift` untouched | A, plus `reopen()` clears `actualMinutes` (edit in `Block.swift`) | unchanged; the stats slice filters on `outcome == .done` |
| R1, R1b | approved | approved, unchanged | approved, unchanged | approved, unchanged |
| R3–R6 | pending | pending | pending | pending |

Question D5:
D5 — Clear the actual time when a block ends up not done?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: When you confirm "this took 45 minutes", the block stores 45. If that block later becomes not done (you untick it on Today, or pick Backlog when re-reviewing), the 45 stays behind. Stats that add up actual times would then count work that didn't happen. The fix is to wipe the number whenever Review gives a block a not-done outcome.
Stakes if we pick wrong: estimate accuracy that quietly counts time from tasks that were never finished.
Recommendation: A because it keeps "actual time only on done blocks" true after every review without touching the file the drag branch is editing
Completeness: A=9/10, B=9/10, C=5/10
Pros / cons:
A) Clear on Finish (recommended)
  ✅ After any finished review, only done blocks carry an actual time
  ✅ Untick then re-tick on Today keeps the confirmed time, so no needless re-review
  ❌ Between an untick on Today and the next review, the stale value sits on an open block
B) Clear on Finish and in reopen()
  ✅ No stale value at any moment, not even before the next review
  ❌ Edits Block.swift, which the drag branch is changing, so a likely merge conflict
  ❌ Untick then re-tick forces the day back into review to confirm the time again
C) Leave it, filter in stats
  ✅ No code now; the stats slice decides how to read the data
  ❌ Every future reader of actualMinutes has to remember the outcome filter
Net: one assignment in Finish versus a rule every stats query must remember.
Header: Actual time
Options:
A) Clear on Finish (recommended)
`DayReview.finish` sets `actualMinutes = nil` on every block it gives Tomorrow, Backlog or Drop (after `reopen()` for done blocks). Test: a confirmed done block given Backlog ends with `actualMinutes == nil`. (human: ~15 min / CC: ~2 min)
B) Also clear in reopen()
A, plus `Block.reopen()` sets `actualMinutes = nil`, with a TodayBlocksTests case. Edits `Models/Block.swift`. (human: ~20 min / CC: ~3 min)
C) Leave it
No change; note in the stats slice that actual time counts only when `outcome == .done`. (human: 0 / CC: 0)

State: approved
Actual answer: A) Clear on Finish (recommended). Eng D5 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `DayReview.finish` sets `actualMinutes = nil` on every block it gives Tomorrow, Backlog or Drop (after `reopen()` for done blocks); test: a confirmed done block given Backlog ends with `actualMinutes == nil`. `Models/Block.swift` untouched.
History: none

### R3: When review choices are written (plan D3)
Finding: 3, P2, confidence 8/10, plan "Finishing a day" + plan D3, Claude (eng review)
Plan baseline: original proposal (plan D3): hold choices in `@State ReviewDraft`, apply all of them plus the `DayReview` in `DayReview.finish` with one `save()`; on failure `rollback()` and keep the draft.
Runtime evidence: Today and quick entry both save immediately per action (`TodayView.swift:46-52`, `Todo.swift:83-88`). No draft pattern exists in the app yet. `@State` in a `TabView` tab survives tab switches but not the app being killed.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R3 write timing | proposal, pending | draft in view state; one `finish` applies all choices + `DayReview`, one save, `rollback()` on failure | every tap writes and saves at once (Tomorrow inserts its block at tap; changing it deletes that block); Finish only writes the `DayReview` |
| R1, R1b, R2 | approved | approved, unchanged | approved, unchanged (R2's clear happens at tap time under B) |
| R4–R6 | pending | pending | pending |

Question D6:
D6 — Save review choices on Finish, or on every tap?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: While you review a day you tap a choice for each block. The plan keeps those taps in memory and saves everything at once when you press Finish. The alternative saves each tap right away. Saving at once means a half-done review never leaves the data half changed, and changing your mind costs nothing. Saving per tap means nothing is lost if the app is killed mid-review, but changing "Tomorrow" back means deleting the block it just created.
Stakes if we pick wrong: half-applied reviews and orphan tomorrow blocks, or a few lost taps if the app is killed mid-review.
Recommendation: A because one function owns every write, which is easy to test and can't leave a day half reviewed
Completeness: A=9/10, B=7/10
Pros / cons:
A) Save on Finish (recommended)
  ✅ All-or-nothing: a review is either fully applied with its DayReview or not at all
  ✅ One pure function to test every choice, including the save-failure rollback
  ❌ If the system kills the app mid-review, that day's taps are lost (the day itself stays unreviewed)
B) Save every tap
  ✅ Taps survive the app being killed
  ❌ Changing Tomorrow back must find and delete the block it created, which drag may have moved
  ❌ A day can sit half applied: some blocks moved, no DayReview yet
Net: re-tapping a few choices after a rare kill versus undo logic and half-applied days.
Header: Write timing
Options:
A) Save on Finish (recommended)
`ReviewView` keeps `@State ReviewDraft`; `DayReview.finish(day:blocks:draft:targetDay:now:in:)` applies every choice and inserts/updates the `DayReview`, then saves once; on failure `context.rollback()`, rethrow, keep the draft, show an alert. (human: ~2h / CC: ~10 min)
B) Save every tap
Each tap applies its outcome and saves; Tomorrow inserts the new block immediately and changing away deletes it; Finish inserts the `DayReview`. Needs undo per choice and tests for each undo. (human: ~4h / CC: ~20 min)

State: approved
Actual answer: A) Save on Finish (recommended). Eng D6 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `ReviewView` keeps `@State ReviewDraft`; `DayReview.finish(day:blocks:draft:targetDay:now:in:)` applies every choice and inserts/updates the `DayReview`, then saves once; on failure `context.rollback()`, rethrow, keep the draft, show an alert.
History: none

### R4: Drop and the task's other open blocks (plan D5)
Finding: 4, P2, confidence 8/10, `DailyPlanner/Models/Block.swift:101-107`, Claude (eng review)
Plan baseline: original proposal (plan D5): Drop sets `cancelledAt` and marks the todo's other open blocks `.dropped`.
Runtime evidence: `Block.timeline` keeps open blocks without checking `todo.isOpen` (P2), so a cancelled todo's open block on today or later stays on the Today timeline. New case found here: one todo can have two blocks on the reviewed day with different choices (block 1 Drop, block 2 Tomorrow); the plan doesn't say which wins.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R4 other blocks on Drop | proposal, pending | Drop is applied after all other choices and marks every still-open block of the todo `.dropped`, including a block this review just created for tomorrow | Drop touches only the reviewed block; other open blocks stay and still show on Today |
| R1–R3 | approved | approved, unchanged | approved, unchanged |
| R5, R6 | pending | pending | pending |

Question D7:
D7 — When you drop a task, close its other planned blocks too?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Drop means "I'm not doing this task". But the same task might also be planned on another day, and the Today screen would keep showing that block for a task you cancelled. The plan closes those blocks too. There's also a tie to settle: if one task has two blocks on the reviewed day and you pick Drop for one and Tomorrow for the other, Drop should win, otherwise a cancelled task gets a fresh block tomorrow.
Stakes if we pick wrong: cancelled tasks still showing up on Today and in tomorrow's plan.
Recommendation: A because a cancelled task should have no open blocks anywhere, whatever order the choices are applied in
Completeness: A=9/10, B=5/10
Pros / cons:
A) Drop closes all (recommended)
  ✅ A cancelled task never shows on Today again, on any day
  ✅ Drop wins over Tomorrow for the same task, so the result doesn't depend on row order
  ❌ Dropping from an old day also closes a block you planned for next week, with no prompt
B) Only the reviewed block
  ✅ Never touches blocks outside the day being reviewed
  ❌ The cancelled task keeps appearing on Today until each block is reviewed
  ❌ Drop plus Tomorrow on one task leaves a cancelled task with an open block
Net: one extra loop in Finish versus cancelled tasks lingering on the timeline.
Header: Drop scope
Options:
A) Drop closes all (recommended)
`finish` applies Drop choices last: `outcome = .dropped`, `actualMinutes = nil`, `todo.cancelledAt = now`, and every still-open block of that todo (any day, including one created by this review's Tomorrow) gets `.dropped`. Tests: other-day block closed; Drop + Tomorrow on one todo leaves no open block. (human: ~30 min / CC: ~3 min)
B) Only the reviewed block
`finish` sets `.dropped` and `cancelledAt` on the reviewed block's todo only; other blocks untouched. (human: ~10 min / CC: ~1 min)

State: approved
Actual answer: A) Drop closes all (recommended). Eng D7 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `finish` applies Drop choices last: `outcome = .dropped`, `actualMinutes = nil`, `todo.cancelledAt = now`, and every still-open block of that todo (any day, including one created by this review's Tomorrow) gets `.dropped`; tests: other-day block closed; Drop + Tomorrow on one todo leaves no open block.
History: none

### R5: What the Tomorrow block looks like (plan D4)
Finding: 5, P2, confidence 8/10, plan "Finishing a day" + plan D4, Claude (eng review)
Plan baseline: original proposal (plan D4): new block on the caller's `targetDay` (`clock.today + 1` in the evening session), copying `startMinute` and `plannedMinutes`; skipped when the todo already has an open block on `targetDay`.
Runtime evidence: `Block.timeline` hides anytime blocks (`Block.swift:101-107`), and no anytime strip exists yet, so an anytime block is invisible on Today. `Todo.hasOpenBlock(onOrAfter:)` (`Todo.swift:38-42`) keeps a todo with such a block out of the backlog too. The target day itself is not a real choice: any rule based on the reviewed day reduces to `today + 1` because the reviewed day is never after today.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R5 new block's time | proposal, pending | copy `startMinute` (nil stays nil) and `plannedMinutes` | always anytime (`startMinute = nil`), copy `plannedMinutes`; Plan Tomorrow places it |
| R5 target day | proposal | `targetDay` from caller (`today + 1`); no block if the todo already has an open one that day | same |
| R1–R4 | approved | approved, unchanged | approved, unchanged |
| R6 | pending | pending | pending |

Question D8:
D8 — Should a block sent to Tomorrow keep its start time?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Picking Tomorrow creates a new block on tomorrow's plan. It can keep the same time of day it had (9:00 today becomes 9:00 tomorrow), or land with no time ("anytime") for you to place later. Today the app can't show anytime blocks at all, so an anytime block would vanish from both Today and the Backlog until the anytime strip ships.
Stakes if we pick wrong: tasks you moved to tomorrow disappearing from every screen, or landing at a time that clashes with tomorrow's plan.
Recommendation: A because the task stays visible, and Plan Tomorrow can move it once that step exists
Completeness: A=9/10, B=6/10
Pros / cons:
A) Keep start time (recommended)
  ✅ The moved task shows up on tomorrow's timeline right away, at a familiar time
  ✅ Anytime blocks stay anytime, so nothing changes kind behind your back
  ❌ Can overlap other blocks tomorrow; overlaps are allowed by the spec, but it may need moving
B) Make it anytime
  ✅ Doesn't guess a time; you place it while planning tomorrow
  ❌ Invisible on Today and missing from the Backlog until the anytime strip exists
Net: a possibly clashing time versus a task that vanishes until another slice ships.
Header: Tomorrow time
Options:
A) Keep start time (recommended)
New block on `targetDay` copies `startMinute` (nil stays nil) and `plannedMinutes`; no new block when the todo already has an open block on `targetDay`. Tests: start and duration copied; lands on `day(1)` when reviewing `day(-3)`; no duplicate. (human: ~20 min / CC: ~2 min)
B) Make it anytime
New block on `targetDay` with `startMinute = nil`, copying `plannedMinutes`; same duplicate rule. Same tests with nil start. (human: ~20 min / CC: ~2 min)

State: approved
Actual answer: A) Keep start time (recommended). Eng D8 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: new block on `targetDay` (caller passes `clock.today + 1` via `Calendar.date(byAdding:)`) copies `startMinute` (nil stays nil) and `plannedMinutes`; no new block when the todo already has an open block on `targetDay`; tests: start and duration copied; lands on `day(1)` when reviewing `day(-3)`; no duplicate.
History: none

### R6: Actual-time limits (plan D10)
Finding: 6, P3, confidence 7/10, plan "Choices" + plan D10, Claude (eng review)
Plan baseline: original proposal (plan D10): `ReviewChoice.adjusted(_:by:)` clamps to `5...1440` minutes.
Runtime evidence: the backlog estimates plan sets `Estimate.range = 15...720` and `Estimate.step = 15` as UI limits for estimates (`backlog-estimates.md` §8), not for actual time. `Block.plannedMinutes` has no limit in the model (`Block.swift:22`).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R6 actual-time range | proposal, pending | `5...1440` in `ReviewChoice`, Review's own constant | reuse `Estimate.range` (`15...720`) |
| R1–R5 | approved | approved, unchanged | approved, unchanged |

Question D9:
D9 — What range should the actual-time buttons allow?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: When you adjust how long a block really took, the value needs a floor and a ceiling. The estimate buttons will allow 15 minutes to 12 hours. Actual time is different: "took 5 minutes" is a real and useful answer for learning your estimates, and a 14-hour day of one task is possible.
Stakes if we pick wrong: real answers you can't enter, which skews the accuracy stats.
Recommendation: A because actual time measures what happened, so it needs a wider range than estimates
Completeness: A=9/10, B=7/10
Pros / cons:
A) 5 minutes to 24 hours (recommended)
  ✅ Lets you record quick tasks that took far less than the smallest estimate
  ✅ No dependency on the estimates branch for this rule
  ❌ A second range constant next to Estimate.range to keep in mind
B) Reuse Estimate.range
  ✅ One shared range for every duration in the app
  ❌ Can't record anything under 15 minutes, so quick tasks look slower than they were
Net: one more constant versus actual times the app can't hold.
Header: Time limits
Options:
A) 5m to 24h (recommended)
`ReviewChoice.adjusted(_:by:)` clamps to `5...1440`; tests at both ends. (human: ~10 min / CC: ~1 min)
B) Reuse Estimate.range
Clamp to `Estimate.range` (`15...720`); tests at both ends. Needs the estimates branch merged first. (human: ~10 min / CC: ~1 min)

State: approved
Actual answer: A) 5m to 24h (recommended). Eng D9 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `ReviewChoice.adjusted(_:by:)` clamps to `5...1440`; tests at both ends.
History: none

Scope Challenge result: scope accepted as-is. Dispositions: findings 1 (R1, R1b), 2 (R2), 3 (R3), 4 (R4), 5 (R5), 6 (R6) accepted as recommended; 7 corrected in the amended plan; 8 noted under Failure modes.

## Section 1: Architecture

```
PlanView (@Query blocks, reviews; DayClock)
  │ unreviewedDays(includingToday: true)          [R1 rule]
  ├─ empty ──────────────► ContentUnavailableView "All reviewed"
  └─ first day ──► ReviewView(day, blocks: Block.review(on:), targetDay: today+1)   .id(day)
                     @State ReviewDraft ◄── prefill from block state (once per day)
                     rows: locked | done (confirm/adjust) | not done (picker)
                     Finish (enabled when draft.isComplete(for: current blocks))
                        │
                        ▼
                DayReview.finish(day:blocks:draft:targetDay:now:in:)
                  1. done / tomorrow / backlog choices   [R2 clears actualMinutes]
                  2. drop choices last                    [R4]
                  3. insert or touch DayReview
                  4. save ── fail ──► rollback(), rethrow ──► alert, draft kept
```

- Boundaries are right: all rules in `Models/Review.swift` (hostless-testable), the view only holds the draft. No coupling to the drag or estimates branches beyond `Estimate.short`/`spoken` for labels.
- Single realistic production failure on the new path: the Finish save fails. Handled (R3: rollback, alert, draft kept, day stays unreviewed).
- No security surface: local store, no network, no auth.
- Distribution: no new artifact.

Findings:
1. [P2] (confidence: 8/10) plan "Choices" + "Finishing a day": the draft is filled once per day (`.id(day)`), but blocks can change while it's open: a block ticked or unticked on Today, a block synced in, or a block dropped by another day's review (R4). The plan doesn't say whether `isComplete` and `finish` use the draft's snapshot or the current blocks. → R7
2. [P3] (confidence: 6/10, medium confidence, verify) plan "Finishing a day": a review finished just after midnight uses the new `today + 1`, so a block reviewed for Saturday at 00:30 Sunday goes to Monday. Rare, and the morning-gate slice will settle "after midnight" target days. Noted under Failure modes; no remedy now.

### R7: Draft against blocks that change mid-review
Finding: Section 1 #1, P2, confidence 8/10, plan "Choices"/"Finishing a day", Claude (eng review)
Plan baseline: R3 approved (eng D6): draft in view state, one `finish`. The plan doesn't define how draft entries match blocks that changed after the draft was filled.
Runtime evidence: `@Query` re-runs on every save (Today saves each tick, `TodayView.swift:46-52`), so `ReviewView` receives fresh blocks while its `@State` draft keeps the old prefill. `Block.id` is a stable UUID (`Block.swift:17`).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R7 draft vs. live blocks | undefined, pending | rows, `isComplete` and `finish` read the **current** `Block.review(on:)`; a draft entry is used only for a block that is currently unlocked; a block with no entry needs a choice; entries for vanished or now-locked blocks are ignored | refill the whole draft whenever the blocks change (`.id` on day + block states) |
| R1–R6 | approved | approved, unchanged | approved, unchanged |

Question D10:
D10 — What if a block changes while you're reviewing its day?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Your review choices live in memory until Finish. Meanwhile the blocks can change: you tick one on Today, or a block from another day gets dropped. The review should always work from the blocks as they are now, use your choice only where it still applies, and ask about any block it hasn't seen. The alternative throws away your choices whenever anything changes.
Stakes if we pick wrong: Finish applying a choice to a block that's already closed, or losing all your taps because one block changed.
Recommendation: A because it keeps your taps and never acts on a block in a state you didn't see
Completeness: A=9/10, B=6/10
Pros / cons:
A) Follow live blocks (recommended)
  ✅ Taps survive unrelated changes; only the changed block needs a fresh look
  ✅ Finish can never write to a block another review already closed
  ❌ Three more draft tests (vanished, newly locked, newly added block)
B) Refill on any change
  ✅ The draft always matches the store exactly, no matching logic
  ❌ One tick on Today wipes every choice you made for that day
Net: a few matching rules versus losing all taps on any change.
Header: Live blocks
Options:
A) Follow live blocks (recommended)
`ReviewDraft` stores choices by `Block.id`; rows, `isComplete(for:)` and `finish` take the current `Block.review(on:)`; a choice applies only to a block that is currently unlocked; blocks without a choice need one; entries for vanished or now-locked blocks are ignored. Tests for each case. (human: ~30 min / CC: ~3 min)
B) Refill on any change
`ReviewView` re-creates the draft whenever any block on the day changes state. One test that a change resets the draft. (human: ~20 min / CC: ~2 min)

State: approved
Actual answer: A) Follow live blocks (recommended). Eng D10 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `ReviewDraft` stores choices by `Block.id`; rows, `isComplete(for:)` and `finish` take the current `Block.review(on:)`; a choice applies only to a block that is currently unlocked; blocks without a choice need one; entries for vanished or now-locked blocks are ignored; tests for each case.
History: none

Section 1 dispositions: #1 accepted (R7, eng D10); #2 noted under Failure modes, no remedy.

## Section 2: Code quality

- **Organization:** rules in `Models/Review.swift` as extensions next to the models they touch, matching `Todo.capture` and `Block.timeline`. One view per file (eng D2).
- **Shared code:** no extraction. The "open block on `targetDay`" check has one caller; `Todo.hasOpenBlock(onOrAfter:)` is `>=`, not `==`, so reusing it would be wrong. `Estimate.short`/`spoken` are reused, not rebuilt.
- **Error handling:** the one throwing path (Finish save) has rollback, rethrow and an alert (R3). `rollback()` also drops any other unsaved change in the main context; only a failed Today tick can be pending there (finding 8).
- **Edge cases:** covered by R1–R7. One remaining low-confidence case is in the appendix.
- **Diagram:** the plan's "Data flow" diagram doesn't show Drop running last (R4) or the live-block rule (R7). The Section 1 diagram replaces it in the amended plan.

No issues found that need a decision.

## Section 3: Tests

Framework: Swift Testing, hostless `DailyPlannerTests` (compiles `Models` + `Support`, `project.yml:39-45`). Existing helpers: `Store` (`DerivedStateTests.swift:7-55`).

```
CODE PATHS (Models/Review.swift, Models/DayReview.swift)          USER FLOWS
[+] Block.review(on:from:)                                        [+] Evening review
  ├── [★★★ PLANNED] anytime kept, closed kept, order               ├── [★★ PREVIEW] oldest day first, "1 of N"
  └── [★★★ PLANNED] other days + orphans excluded                  ├── [★★★ PLANNED] Finish disabled until complete (isComplete)
[+] ReviewDraft                                                    ├── [★★ PREVIEW] after Finish, next day / "All reviewed"
  ├── [★★★ PLANNED] prefill: open / done-no-actual / done-actual / locked   └── [GAP, manual] Finish save fails → alert, draft kept
  ├── [★★★ PLANNED] isComplete true only with every unlocked block chosen
  └── [★★★ PLANNED, R7] vanished entry ignored, newly locked ignored, new block needs choice
[+] ReviewChoice.adjusted                                          [+] Re-review (R1)
  └── [★★★ PLANNED, R6] steps, clamp 5 and 1440                     ├── [★★★ PLANNED, R1b] reviewed day + open block listed
[+] DayReview.finish                                                ├── [★★★ PLANNED, R1b] reviewed day + done-no-actual listed
  ├── .done on done block → actual set, completedAt kept             └── [★★★ REWRITTEN, R1b] reviewed day, decided blocks → not listed
  ├── .done on open block → marked done, todo done
  ├── .tomorrow → moved + new block on targetDay (start, minutes copied)
  │     ├── [★★★ PLANNED, R5] from day(-3) lands on day(1), nothing on day(-2)
  │     ├── [★★★ PLANNED, R5] no duplicate (two blocks, or already planned)
  │     └── [GAP → add, R5] anytime block stays anytime (nil start copied)
  ├── .backlog → todo back in Todo.backlog
  ├── done block given non-done → reopened, todo.completedAt cleared   [★★★ PLANNED]
  ├── [★★★ PLANNED, R2] actualMinutes nil after Tomorrow/Backlog/Drop
  ├── [★★★ PLANNED, R4] Drop last: other-day block dropped; Drop + Tomorrow → no open block
  ├── [★★★ PLANNED] DayReview inserted once; second finish updates reviewedAt
  └── [GAP, no seam] save failure → rollback (needs a failing store; no production seam)

COVERAGE (planned): every code path above has a planned test except the two GAP rows; user flows other than the save-failure alert are covered by model tests or previews
GAPS: 2 → 1 added (anytime Tomorrow), 1 accepted without test (save failure; alert is visible, not silent)
```

Legend: ★★★ behavior + edge + error | ★★ happy path | ★ smoke check | PLANNED = in the plan's Tests list | PREVIEW = checked by previews, not tests

Added test (from the gap):
- `ReviewTests`: Tomorrow on an anytime block creates an anytime block on the target day.
  Value: protects=Tomorrow keeps an anytime block anytime (R5); fails_when=finish defaults the new block's startMinute to 0 or the old block's day; why_new=planned Tomorrow test uses a timed block only; seam=none; no_claim=visibility on Today (anytime strip not built)

Regression (IRON RULE): the two `UnreviewedDaysTests` changed by R1 are settled by R1b (eng D4): their intent is kept with decided-block fixtures.

Correction: the plan's note that `Store.now` makes day steps cross DST holds only in EU time zones (P6). No Review test depends on DST; the tomorrow test compares `startOfDay` values from `Calendar.current`.

Tests made obsolete by this plan: none.

Test Plan Artifact: written to the gstack project folder (path in the completion summary).

Section 3 dispositions: anytime-Tomorrow gap accepted as required proof of R5 (eng D8); save-failure gap accepted without a test (no production seam; the user sees an alert).

## Section 4: Performance

- `PlanView` runs `@Query` over all blocks and all reviews, and `unreviewedDays` plus `Block.review(on:)` scan them on each body pass: O(blocks). Scale [estimated]: ~10 blocks a day, ~3,650 a year, so a few thousand items in memory. Same pattern as the shipped `PlanView` and `TodayView`. Fine for v1.
- `finish` touches only the day's blocks plus, for Drop, each todo's own blocks. One save.
- No caching needed.

No issues found.

## Outside voice

Running the outside voice automatically (standard step). Disable: `gstack-config set codex_reviews disabled`.

```
CODEX SAYS (plan review — outside voice):
════════════════════════════════════════════════════════════
- **High — R7 still allows stale choices to overwrite newer changes.** [evening-review.md:705]. A confirmed done block prefills `.done(actual)`. Untick it on Today while another block keeps the day unreviewed, then finish the review: the block is still "unlocked," so the stale prefill marks it done again. Changes between unlocked states escape R7 entirely. Track the source state for each choice and require reconfirmation when that state changes.

- **High — Block choices promise task-level results they cannot guarantee.** [evening-review.md:137]. Choose Backlog for an old block whose task already has an open block tomorrow: the task remains excluded from Backlog by [Todo.swift:58]. Choose Tomorrow for an old missed block whose task was completed through another block: the plan creates an open placement for a completed task. R4 resolves only Drop conflicts. Define task-level eligibility and reconciliation for the other outcomes, with tests spanning multiple days.

- **Medium — The slice has no production path to its input.** [evening-review.md:25]. Block creation currently exists only in previews and the debug seed; capture creates only todos. Neither in-flight branch supplies initial scheduling. Deferring Plan Tomorrow therefore leaves ordinary users permanently at "All reviewed." The seeded verification hides this dependency. Sequence a minimal scheduling action before this slice's release and verify capture → schedule → review without seed data.

Recommendation: revise before implementation because the approved rules still permit overwriting newer decisions and saving outcomes that contradict the task's actual state.
════════════════════════════════════════════════════════════
VERDICT: findings · FINDINGS: P1 · OUTSIDE_STATUS: completed provider=codex host=claude (model gpt-6-astra)
```

Cross-model tension, checked against the code:
- O1 confirmed: a done block with `actualMinutes` prefills `.done(actual)` (plan "Choices" table) and stays unlocked after an untick (`Block.swift:87-89`), so R7 as approved would re-mark it done. Real gap in R7. → R8
- O2 confirmed in part: `Todo.backlog` excludes a todo with any open block on or after today (`Todo.swift:56-59`), so Backlog on an old block doesn't put a task that's planned tomorrow back in the Backlog. Tomorrow on a completed todo creates an open block (completion is set by any done block, `Block.swift` `markDone`). Whether these need rules or just defined, tested behavior is a choice. → R9
- O3 confirmed: the only non-preview `Block(todo:)` call is `Support/DebugSeed.swift:43`. → R10

### R8: Choices made against a block state that has since changed (O1)
Finding: O1, P1 (Codex High), confidence 9/10, `Models/Block.swift:87-89` + plan "Choices" table, Codex (outside voice), confirmed by Claude
Plan baseline: R7 approved (eng D10): a draft choice applies to any block that is currently unlocked.
Runtime evidence: prefill gives a done block with `actualMinutes` the choice `.done(actual)`; `reopen()` on Today makes it open but still unlocked, so `finish` would call `markDone` again. Same for a user tap: Backlog chosen for an open block that is then ticked done on Today would reopen it.
Comparison grid:

| Choice | Current | A | B | C | D |
| --- | --- | --- | --- | --- | --- |
| R8 stale-state guard | none (R7 only checks locked) | each draft entry stores the block's state when chosen (open / done); an entry whose state no longer matches is ignored, so the row asks again; tests for prefill-then-untick and tap-then-tick | keep R7 as approved | investigate for ≤15 min whether `@Query` updates make this reachable on one device, then return to this row | leave unresolved |
| R1–R7 | approved | approved, unchanged | approved, unchanged | approved, unchanged | approved, unchanged |
| R9, R10 | pending | pending | pending | pending | pending |

Question D11:
D11 — Should a review choice expire when its block changes state?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Codex found a hole in the "follow live blocks" rule. Say you confirmed a block as done, 45 minutes. Then you untick it on Today because you hadn't really finished. The review still remembers "done, 45 minutes" and would mark it done again when you press Finish. The fix: each choice remembers whether the block was open or done when you chose, and if that changes, the review asks you again for that block.
Stakes if we pick wrong: Finish silently undoing what you just changed on Today.
Recommendation: A because a choice should only apply to the block state you actually saw
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change (recommended)
  ✅ Finish can never undo a tick or untick you made after choosing
  ✅ Only the changed block asks again; your other taps stay
  ❌ One more field per draft entry and two more tests
B) Keep R7 as approved
  ✅ No extra state in the draft
  ❌ Unticking a confirmed block on Today gets reversed at Finish
C) Investigate first
  ✅ Confirms the path is reachable before adding code (15 minutes, then this question again)
  ❌ The code path is already confirmed by reading Block.swift, so this mostly delays
D) Defer this change
  ✅ Keeps this slice's scope as it is
  ❌ Leaves a known way for Finish to overwrite newer changes
Net: one stored state per choice versus Finish reversing your own edits.
Header: Stale choice
Options:
A) Apply this change (recommended)
`ReviewDraft` stores, per entry, the block state it was made against (open or done); `isComplete` and `finish` ignore entries whose state differs from the block now, so that row needs a fresh choice. Tests: confirmed block unticked → needs a choice, not re-marked done; Backlog chosen then ticked on Today → needs a choice, not reopened. (human: ~30 min / CC: ~3 min)
B) Keep R7 as approved
No state stored; any unlocked block uses its draft entry. (human: 0 / CC: 0)
C) Investigate first
Spend ≤15 minutes confirming reachability in a preview or test, then ask this row again; no implementation approved. (human: ~15 min / CC: ~5 min)
D) Defer this change
Leave this row unresolved and listed under Unresolved decisions; R7 stays as approved. (human: 0 / CC: 0)

State: approved
Actual answer: A) Apply this change (recommended). Eng D11 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: `ReviewDraft` stores, per entry, the block state it was made against (open or done); `isComplete` and `finish` ignore entries whose state differs from the block now, so that row needs a fresh choice; tests: confirmed block unticked → needs a choice, not re-marked done; Backlog chosen then ticked on Today → needs a choice, not reopened.
History: none

### R9: Backlog and Tomorrow against the task's other blocks (O2)
Finding: O2, P2 (Codex High, Claude downgraded: behavior is consistent, only undefined), confidence 8/10, `Models/Todo.swift:56-59`, Codex (outside voice), confirmed in part by Claude
Plan baseline: original proposal: Backlog sets the block's outcome only; Tomorrow creates a block unless one is open on `targetDay`. R4 approved (Drop closes all).
Runtime evidence: a todo with an open block on or after today stays out of the Backlog (`Todo.swift:56-59`). A todo is completed when any of its blocks is done (`Block.swift` `markDone`), even if more work remains; the spec allows several blocks per task. So both cases are consistent with the data model, but the plan neither states nor tests them.
Comparison grid:

| Choice | Current | A | B | C | D |
| --- | --- | --- | --- | --- | --- |
| R9 task-level behavior | undefined | define and test as-is: Backlog closes only this block (task stays planned where it's planned); Tomorrow on a completed task creates the block and leaves `completedAt`; design review decides whether rows show "also planned Thu" / "done on Mon" hints | add rules: hide Backlog when the task has a later open block; hide Tomorrow for completed tasks | investigate how often multi-block tasks occur once Plan Tomorrow exists, then return | leave unresolved |
| R1–R8 | approved / pending | unchanged | unchanged | unchanged | unchanged |
| R10 | pending | pending | pending | pending | pending |

Question D12:
D12 — What should Backlog and Tomorrow do when the task has other blocks?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Choices apply to one block, but a task can have several. If you pick Backlog for last Monday's block but the task is already planned for tomorrow, it won't appear in the Backlog, because it's still planned. If a task was finished in one block and you send another of its blocks to Tomorrow, you get a new block for a finished task (fine if it needed more work). Codex wants rules for these. The lighter fix: write this behavior down, test it, and let the design review add a small hint on the row.
Stakes if we pick wrong: either surprising results nobody wrote down, or choices hidden in cases where they were exactly what you wanted.
Recommendation: A because both results are consistent with how tasks and blocks work, and hiding choices would block real multi-session tasks
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change (recommended)
  ✅ Behavior is written down and tested across days, so nothing is accidental
  ✅ Multi-session tasks keep working: a task done once can still get another block
  ❌ A task picked for Backlog may not show in Backlog until its other block passes
B) Keep current (undefined)
  ✅ No extra tests or plan text
  ❌ The cross-day behavior stays accidental and untested
C) Investigate first
  ✅ Waits for real usage of multi-block tasks before deciding
  ❌ Plan Tomorrow doesn't exist yet, so there's no usage to look at
D) Defer this change
  ✅ Keeps the slice's scope as it is
  ❌ Leaves Codex's finding open going into implementation
Net: two documented tests now versus undefined cross-day behavior.
Header: Task blocks
Options:
A) Apply this change (recommended)
Plan states: Backlog closes only the reviewed block; a task with another open block today or later stays where it's planned. Tomorrow on a completed task creates the block and keeps `completedAt`. Tests: Backlog with a later open block → task not in backlog, later block untouched; Tomorrow on a completed task → new open block, todo still completed. Row hints go to /plan-design-review. (human: ~30 min / CC: ~3 min)
B) Keep current
No plan text or tests for these cases. (human: 0 / CC: 0)
C) Investigate first
Revisit after Plan Tomorrow ships; no change now, row stays pending. (human: 0 / CC: 0)
D) Defer this change
Leave unresolved under Unresolved decisions. (human: 0 / CC: 0)

State: approved
Actual answer: A) Apply this change (recommended). Eng D12 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Plan states: Backlog closes only the reviewed block; a task with another open block today or later stays where it's planned. Tomorrow on a completed task creates the block and keeps `completedAt`. Tests: Backlog with a later open block → task not in backlog, later block untouched; Tomorrow on a completed task → new open block, todo still completed. Row hints go to /plan-design-review.
History: none

### R10: No production way to create blocks yet (O3)
Finding: O3, P2 (Codex Medium), confidence 10/10, `Support/DebugSeed.swift:43` (the only non-preview `Block(todo:)`), Codex (outside voice), confirmed by Claude
Plan baseline: original proposal: Review ships before Plan Tomorrow; manual verification uses `-seedToday`.
Runtime evidence: blocks are created only by `DebugSeed` and previews. Backlog estimates and Today drag create none. TODOS already says to remove the seed "once Plan Tomorrow can create blocks" (`docs/TODOS.md:13`).
Comparison grid:

| Choice | Current | A | B | C | D |
| --- | --- | --- | --- | --- | --- |
| R10 scheduling before Review ships | none | add a minimal "Add to today" action in this slice (touches `BacklogView`, which the estimates branch edits) | keep: ship Review as planned, state in the plan that it's only reachable through `-seedToday` until Plan Tomorrow lands, and make Plan Tomorrow step 2 the next slice | investigate the smallest scheduling entry point that avoids the other branches' files, then return | leave unresolved |
| R1–R9 | approved / pending | unchanged | unchanged | unchanged | unchanged |

Question D13:
D13 — Add a way to schedule blocks in this slice?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: Right now nothing in the app creates a block except the debug seed. So until Plan Tomorrow exists, a real user never has anything to review. Codex suggests adding a small scheduling action first. That would mean editing the Backlog screen, which the estimates agent is changing right now. The alternative: build Review now (it's complete and testable on its own), say plainly that it's only reachable with the debug seed, and make Plan Tomorrow the next slice.
Stakes if we pick wrong: a merge fight with the estimates branch, or a review screen nobody can reach for a while.
Recommendation: B because Plan Tomorrow is the real way to create blocks, and adding a stopgap now collides with the estimates branch
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change
  ✅ Review is usable by a real user as soon as it merges
  ❌ Edits BacklogView.swift, which the estimates branch is changing right now
  ❌ A stopgap scheduling action that Plan Tomorrow replaces soon after
B) Keep current plan (recommended)
  ✅ No overlap with either in-flight branch; Review stays a clean, testable slice
  ✅ The dependency is written down, and Plan Tomorrow step 2 becomes the next slice
  ❌ Until Plan Tomorrow lands, Review is only reachable with the -seedToday debug seed
C) Investigate first
  ✅ Might find a scheduling entry point outside the other branches' files
  ❌ Any such entry point is still throwaway once Plan Tomorrow ships
D) Defer this change
  ✅ No decision now
  ❌ The dependency stays unwritten, and Codex's finding stays open
Net: a stopgap that collides with another branch versus a slice that waits on Plan Tomorrow to be reachable.
Header: Scheduling
Options:
A) Apply this change
Add a minimal "Add to today" action on Backlog rows in this slice (creates an anytime or timed block for today); edits `Views/BacklogView.swift`; tests for the model function. (human: ~2h / CC: ~15 min)
B) Keep current plan (recommended)
Ship Review as planned; add to the plan's Constraints that blocks come only from `-seedToday` until Plan Tomorrow step 2 lands, and note Plan Tomorrow as the next slice. (human: ~5 min / CC: ~1 min)
C) Investigate first
Spend ≤20 minutes finding a scheduling entry point that avoids `BacklogView`, `TodayView` and `DayTimeline`, then ask this row again; nothing approved. (human: ~20 min / CC: ~5 min)
D) Defer this change
Leave unresolved under Unresolved decisions. (human: 0 / CC: 0)

State: approved
Actual answer: B) Keep current plan (recommended). Eng D13 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Ship Review as planned; add to the plan's Constraints that blocks come only from `-seedToday` until Plan Tomorrow step 2 lands, and note Plan Tomorrow as the next slice.
History: none

Outside voice dispositions: O1 accepted (R8, eng D11); O2 accepted as defined behavior with tests (R9, eng D12); O3 kept as planned with the dependency written down (R10, eng D13).

## TODOS.md proposals

Considered and not proposed: the accuracy-basis TODO ("`Todo.estimateMinutes` or `Block.plannedMinutes`") is already approved for `docs/TODOS.md` on the Today drag branch (today-block-drag R3 accepted scope); adding it here too would duplicate it on merge. Plan D8 points to it.

### R11: TODO for Tomorrow's target day after midnight
Finding: Section 1 #2, P3, confidence 6/10, plan "Finishing a day", Claude (eng review)
Plan baseline: R5 approved: the caller passes `clock.today + 1`. Morning gate is out of this slice.
Runtime evidence: `DayClock.refresh()` moves `today` at midnight (`Support/DayClock.swift`), so a review finished at 00:30 targets the day after the new today.
Comparison grid:

| Choice | Current | A | B | C |
| --- | --- | --- | --- | --- |
| R11 TODO | none | add a TODO under section 3: "Morning gate: decide Tomorrow's target day for reviews finished after midnight (evening session passes `today + 1`)" | skip | build now: pick a rule in this slice |
| R1–R10 | approved | unchanged | unchanged | unchanged |

**What:** settle which day Tomorrow targets when a review is finished after midnight or from the morning gate.
**Why:** after midnight `today + 1` skips a day (Saturday's block reviewed at 00:30 Sunday lands on Monday).
**Pros:** decided together with the morning gate, which owns "review before Today".
**Cons:** until then, a late-night review can place a block one day later than meant.
**Context:** `ReviewView` takes `targetDay` as a parameter (R5), so the fix is in the caller only. Start in `PlanView` and the morning-gate entry point.
**Depends on / blocked by:** the morning gate slice.

Question D14:
D14 — Add a TODO for Tomorrow's target day after midnight?
Project/branch/task: claude/todo-prioritization-0857ff, Review step 1 plan.
ELI10: If you finish the evening review after midnight, "tomorrow" is computed from the new day, so a Saturday block you send to tomorrow lands on Monday instead of Sunday. The morning-gate slice has to decide the target day for reviews outside the evening anyway, so this belongs there. Question: write it down as a TODO now, skip it, or solve it in this slice.
Stakes if we pick wrong: a late-night review places a block one day later than you meant, and nobody remembers why.
Recommendation: A because the morning gate owns this rule, and a TODO keeps it from being forgotten
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Add to TODOS.md (recommended)
  ✅ The morning-gate slice sees the edge case when it starts
  ✅ No extra work in this slice; the target day is already a parameter
  ❌ The after-midnight edge case ships as-is until then
B) Skip
  ✅ TODOS.md stays shorter
  ❌ The edge case is likely forgotten when the morning gate is built
C) Build it now
  ✅ Fixed immediately
  ❌ Decides a morning-gate rule before that slice has been designed
Net: one TODO line versus a rule decided in the wrong slice.
Header: TODO
Options:
A) Add to TODOS.md (recommended)
Add under "3. Review + Plan Tomorrow" → Step 1: "Morning gate: decide Tomorrow's target day for reviews finished after midnight (the evening session passes `today + 1`)". (human: ~2 min / CC: ~1 min)
B) Skip
No TODO; the edge case stays only in this review's Failure modes. (human: 0 / CC: 0)
C) Build it now
Pick a rule in this slice (e.g. target = max(today, reviewed day + 1) after midnight) with tests. (human: ~1h / CC: ~5 min)

State: approved
Actual answer: A) Add to TODOS.md (recommended). Eng D14 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: add under "3. Review + Plan Tomorrow" → Step 1: "Morning gate: decide Tomorrow's target day for reviews finished after midnight (the evening session passes `today + 1`)". Added to `docs/TODOS.md` during this review.
History: none

Approval readiness: PASS. Checked R1 (eng D3), R1b (eng D4), R2 (eng D5), R3 (eng D6), R4 (eng D7), R5 (eng D8), R6 (eng D9), R7 (eng D10), R8 (eng D11), R9 (eng D12), R10 (eng D13), R11 (eng D14); each cites its own auto-decided answer from the plan-tune adjudicator. Scope record: eng D1, D2. Regression contract for the changed unreviewed-day tests: R1b.

## Amended plan (what to implement)

Build from the original plan above with these changes. Where they disagree, this section wins.

1. **Constraints, add (R10):** until Plan Tomorrow step 2 lands, nothing in the app creates blocks except `-seedToday`, so Review is reachable only through the seed. Plan Tomorrow step 2 is the next slice.
2. **Re-review rule (R1):** `DayReview.unreviewedDays` lists a past day (and today when `includingToday`) with blocks when it has no `DayReview` **or** any block that is open or done without `actualMinutes`. Update `docs/SPEC.md` "Derived state" to match. Finish updates `reviewedAt` on existing reviews, else inserts one.
3. **Live blocks (R7, R8):** `ReviewDraft` maps `Block.id` → (choice, block state when chosen: open or done). Rows, `isComplete(for:)` and `finish` take the current `Block.review(on:)`. An entry counts only when its block is unlocked **and** still in the state it was chosen in; otherwise that row needs a fresh choice. Prefilled `.done(actual)` entries carry state "done".
4. **Finish order (R2, R3, R4, R5):** in one `finish(day:blocks:draft:targetDay:now:in:)`:
   1. `.done(actual)`: `markDone(at: now)` if open; `actualMinutes = actual`.
   2. `.tomorrow`: `reopen()` if done; `outcome = .moved`; `actualMinutes = nil`; insert a block on `targetDay` copying `startMinute` (nil stays nil) and `plannedMinutes`, unless the todo already has an open block on `targetDay`.
   3. `.backlog`: `reopen()` if done; `outcome = .backlog`; `actualMinutes = nil`. Only this block closes; a task with another open block today or later stays where it's planned (R9).
   4. `.drop`, applied last: `reopen()` if done; `outcome = .dropped`; `actualMinutes = nil`; `todo.cancelledAt = now`; every still-open block of the todo, on any day and including one just created by step 2, gets `.dropped`.
   5. Insert or touch the `DayReview`; save once; on failure `context.rollback()`, rethrow; `ReviewView` keeps the draft and shows an alert.
   Tomorrow on a completed task creates the block and keeps `completedAt` (R9). `PlanView` passes `targetDay = Calendar.current.date(byAdding: .day, value: 1, to: clock.today)`.
5. **Actual time (R6):** `ReviewChoice.adjusted(_:by:)` clamps to `5...1440`.
6. **Diagram:** use the Section 1 diagram in place of the original "Data flow" diagram.
7. **Tests, add to the original list:**
   - `DerivedStateTests` (R1b): rewrite `reviewedDayIsNotListed` and `eachDayIsListedOnceAndDuplicateReviewsStillCount` with decided blocks on the reviewed day, expectations unchanged; new: reviewed day + open block is listed; reviewed day + done block without `actualMinutes` is listed.
   - `ReviewTests`: actualMinutes nil after Tomorrow/Backlog/Drop (R2); Drop closes another day's open block, and Drop + Tomorrow on one todo leaves no open block (R4); Tomorrow from an anytime block stays anytime (R5, Section 3 gap); vanished entry ignored, newly locked block ignored, new block needs a choice (R7); confirmed block unticked needs a choice and isn't re-marked done, Backlog chosen then ticked needs a choice and isn't reopened (R8); Backlog with a later open block leaves the task out of the backlog and the later block untouched, Tomorrow on a completed task keeps `completedAt` (R9); clamp at 5 and 1440 (R6).
   - Correction: drop the claim that `Store.now` makes day steps cross DST; it holds only in EU zones (P6).
8. **TODOS.md:** tick the five Step 1 items listed in Goal. The R11 TODO is already added.
9. **Routed to /plan-design-review:** plan D1 (Done option), D2 (explicit confirm tap), D7 (locked decided rows), D9 (today's unfinished blocks), and the row hints from R9 ("also planned Thu", "done on Mon").

## NOT in scope

- Morning gate: own slice; reuses `ReviewView` with a different `targetDay` (R11 TODO covers the after-midnight rule).
- Day summary stats and the accuracy basis (plan D8): next slice; the basis TODO comes from the Today drag branch.
- Plan Tomorrow step 2: the real way to create blocks (R10); next slice.
- A stopgap "Add to today" action: rejected in R10 to stay out of `BacklogView`.
- Clearing `actualMinutes` in `Block.reopen()`: rejected in R2 to stay out of `Block.swift`.

## What already exists

- `DayReview.unreviewedDays` (`Models/DayReview.swift:22-34`): reused, one rule added (R1).
- `Block.markDone` / `reopen` (`Models/Block.swift:77-94`): reused for done and undo, keeps `Todo.completedAt` right.
- `Todo.backlog` / `hasOpenBlock(onOrAfter:)` (`Models/Todo.swift:38-59`): the Backlog choice needs no new code.
- `Todo.capture` save-failure pattern (`Models/Todo.swift:83-88`): mirrored by Finish's rollback.
- `Store` test helper (`DerivedStateTests.swift:7-55`): reused by `ReviewTests`.
- `Estimate.short` / `spoken` (backlog estimates branch): reused for labels, not rebuilt.

## Failure modes

| New path | Realistic failure | Test / handling | User sees |
| --- | --- | --- | --- |
| Finish save | store write fails | no test (no failing-store seam); rollback, rethrow, alert, draft kept | clear alert, can retry |
| Finish rollback | a failed Today tick is still pending in the context and gets discarded | Today logs the failed save; no test | the tick is lost, as it would be on relaunch; rare |
| Draft vs. live blocks | block ticked/unticked on Today mid-review | R7 + R8 tests | the changed row asks again |
| Drop vs. other choices | Drop and Tomorrow on one task | R4 test | no open block for the cancelled task |
| Tomorrow after midnight | target skips a day | R11 TODO, no test | block visible on the later day |
| Review reachability | no blocks without the seed | R10, written in Constraints | "All reviewed" until Plan Tomorrow ships |

Critical gaps (no test, no handling, silent): 0.

## Worktree parallelization strategy

| Step | Modules touched | Depends on |
| --- | --- | --- |
| Model layer + tests | `Models/`, `DailyPlannerTests/`, `docs/SPEC.md` | — |
| Views | `Views/` | model layer; `Support/Estimate.swift` merged from the estimates branch |
| Docs | `docs/TODOS.md` | views |

Sequential implementation, no parallelization opportunity: the views need the model layer, and both are one small module each. Conflict flags: none with the drag branch (no shared files); `docs/TODOS.md` edits stay in section 3, which neither other branch touches.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.
Effort assumption: tests ~50x, features ~30x human ÷ CC.

- [x] **T1 (P1, human: ~3h / CC: ~10min)** — Models — Add `Block.review(on:from:)`, `ReviewChoice` + `adjusted`, `ReviewDraft` with per-entry block state
  - Surfaced by: Section 1 #1 (R7), Outside voice O1 (R8), Scope finding 6 (R6)
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: `xcodebuild test -scheme DailyPlanner -destination platform=macOS CODE_SIGNING_ALLOWED=NO`
- [x] **T2 (P1, human: ~4h / CC: ~15min)** — Models — Implement `DayReview.finish` in the amended order
  - Surfaced by: Scope findings 2–5 (R2, R3, R4, R5), Outside voice O2 (R9)
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: same test command; all amended-plan item 7 `ReviewTests` cases pass
- [x] **T3 (P1, human: ~1h / CC: ~5min)** — Models — Re-review rule in `unreviewedDays` and its regression tests
  - Surfaced by: Scope finding 1 (R1, R1b)
  - Files: `DailyPlanner/Models/DayReview.swift`, `DailyPlannerTests/DerivedStateTests.swift`, `docs/SPEC.md`
  - Verify: same test command; rewritten and new `UnreviewedDaysTests` pass
- [x] **T4 (P2, human: ~1 day / CC: ~20min)** — Views — `PlanView.swift`, `ReviewView.swift`; delete `PlaceholderViews.swift`; `xcodegen generate` (unsandboxed)
  - Surfaced by: Scope record (eng D2), Section 3 user flows
  - Files: `DailyPlanner/Views/PlanView.swift`, `DailyPlanner/Views/ReviewView.swift`, `DailyPlanner/Views/PlaceholderViews.swift`
  - Verify: previews on iPhone and Mac widths, light and dark; run with `-seedToday` and finish today's review
- [x] **T5 (P2, human: ~10min / CC: ~1min)** — Docs — Tick the five Step 1 items; add the R10 note to Constraints
  - Surfaced by: R10, plan Goal
  - Files: `docs/TODOS.md`, `docs/plans/evening-review.md`
  - Verify: `git diff docs/TODOS.md` touches section 3 only

## Unresolved decisions

None in this review. Plan D1, D2, D7 and D9 are routed to /plan-design-review, not left open here.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY` tier 1), 0 unverified premises (P6 false outside EU zones, corrected)
- Architecture Review: 2 issues found
- Code Quality Review: 0 issues found
- Test Review: diagram produced, 2 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (accepted, added)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: codex (gpt-6-astra), completed, 3 findings (O1, O2 accepted; O3 kept as planned with the dependency written down)
- Parallelization: 1 lane, 0 parallel / 3 sequential
- Lake Score: 1/8 = answers picking a 10/10 option / answers scored for Completeness (the other recommended options scored 9/10)
- Test plan artifact: `~/.gstack/projects/daily-planner/Luca-claude-todo-prioritization-0857ff-eng-review-test-plan-20261031-224229.md`

## Suppressed findings

- [P3] (confidence: 4/10) plan "Finishing a day": Done chosen for an open block whose todo was cancelled elsewhere would set `completedAt` on a cancelled todo. Unreachable after R4 (Drop closes every open block of the todo) except for blocks synced from another device. No action.

---

# Design review (/gstack-plan-design-review, 2026-10-31)

Target: `docs/plans/evening-review.md` (this file). UI scope: the Plan tab's evening review (`PlanView`, `ReviewView`). No DESIGN.md (the existing TODO creates it after Plan Tomorrow). Text-only: the gstack designer has no OpenAI key, so no mockups. Outside design voices skipped (design D2). Design decisions are "design D…"; they extend the eng-approved behavior and change none of it.

## Design spec (approved, what to implement)

| Element | Spec | Decision |
| --- | --- | --- |
| Title | `navigationTitle` "Today" / "Yesterday" / weekday ("Thursday"); `navigationSubtitle` long date, plus " · 1 of 3" when more than one day is waiting. Back to "Plan" when nothing is left | design D4 |
| List | native `List` (`.insetGrouped` on iOS, `.inset` on Mac), sections in order: Done, Not done, Already decided; empty sections hidden. No cards, no custom row backgrounds | plan sketch, design D16 |
| Row glyphs | done: `checkmark.circle.fill` in accent; not done: `circle` plus a 3 pt leading bar in `TimelineStyle.bar(.missed)`; decided: `.secondary` outcome symbol (`arrow.turn.up.right` moved, `tray` backlog, `xmark.circle` dropped). Values in `Views/ReviewStyle.swift`, noted for DESIGN.md | design D10 |
| Row text | line 1: title `.body` (up to 2 lines) + trailing time `.caption.monospacedDigit()` `.secondary` ("9:00 – 9:45", "Anytime"); optional hint `.caption` `.secondary` under the title: "Also planned Thu" (earliest later open block) else "Done Mon" (todo completed through another block), at most one | design D18 |
| Not-done control | line 2: `Picker(.segmented)` Tomorrow \| Backlog \| Drop, full width, bound to an optional choice (nothing selected until tapped). At accessibility text sizes: `Picker(.menu)` "Outcome" showing the choice or "Choose", time moves under the title | design D9, D11 |
| Mark as Done | trailing `Menu` (`ellipsis.circle`, 44 pt) on not-done rows: "Mark as Done" moves the row into Done as unconfirmed with the planned time; the same menu on such a row offers "Mark as Not Done" | design D13 |
| Done control | trailing `.bordered` button "45m" (`Estimate.short`, `.monospacedDigit()`); tap confirms → `.borderedProminent` with `checkmark`; tap again un-confirms. Beside it a `Menu` (`plusminus.circle`, 44 pt): −15m, +15m, +30m, +1h, +2h, Custom…; every item confirms | design D14 |
| Custom… | `.popover` (sheet in compact width): value in `.title2.monospacedDigit()`, `Stepper` in 5-minute steps clamped to 5…1440, starting at the current value; Cancel / Done (Done confirms) | design D15 |
| Later today | today's open block starting after now: "Later today" in place of the time, `TimelineStyle.bar(.upcoming)` instead of the missed amber; same controls | design D17 |
| Decided rows | section "Already decided" (re-reviews only): glyph + title `.secondary`, trailing `.caption` `.secondary` "Moved to Sat 1 Nov" (the todo's earliest block after this day; "Moved" if none), "In Backlog", "Dropped"; not tappable | design D16 |
| Finish bar | `.safeAreaInset(edge: .bottom)` on all platforms, `.bar` background: leading `.footnote` `.secondary` "2 left" (hidden at 0), trailing `.borderedProminent` "Finish Thursday" / "Finish Today", `.controlSize(.large)` on iOS, disabled until complete. `.keyboardShortcut(.return, modifiers: .command)` | design D3, D12 |
| After Finish | next day (or done state) transitions with `.push(from: .trailing)` in `withAnimation(.snappy(duration: 0.3))`; Reduce Motion: `.opacity`. `.sensoryFeedback(.success)` on iOS after a successful save. No toast or summary | design D6 |
| Save error | `.alert` "Couldn't save this review", message "Your choices are still here.", "Try Again" (default, reruns Finish) and "Cancel"; the error goes to `Logger` | design D7 |
| All reviewed | `ContentUnavailableView` `Label("All reviewed", systemImage: "checkmark.circle")`, description "Every day so far has an outcome."; no button; also when there was never anything to review | design D5 |
| VoiceOver | each row one element: "title, 9:00 to 9:45, not decided / Tomorrow / done 45 minutes, not confirmed", plus the hint; actions: the three outcomes, Mark as Done, Confirm, Adjust. Finish announces "2 left" when disabled | plan sketch, design D13, D14, D18 |

### Screen structure

```
┌ Thursday ─────────────────────────────────┐  nav title = day (D4)
│ 29 October · 1 of 2                       │  subtitle
├───────────────────────────────────────────┤
│ DONE                                      │
│ ✓ Morning run          7:00–7:45 [✓45m][±]│  confirmed (prominent)
│ ✓ Write report         9:00–10:00 [ 1h ][±]│  unconfirmed (bordered)
│ NOT DONE                                  │
│▌○ Call the bank        11:00–11:30     [⋯]│
│   Also planned Sat                        │  hint (D18)
│   [ Tomorrow | Backlog |  Drop  ]         │  segmented (D9)
│▌○ Water plants         Anytime         [⋯]│
│   [ Tomorrow | Backlog |  Drop  ]         │
├───────────────────────────────────────────┤
│ 2 left                 [ Finish Thursday ]│  pinned bar (D3), ⌘↩
└───────────────────────────────────────────┘
Loudness: Finish (when enabled) > undecided rows > confirmed rows > decided rows
```

### Interaction states

| Feature | Loading | Empty | Error | Success | Partial |
| --- | --- | --- | --- | --- | --- |
| Review list | none (local store) | "All reviewed" (D5) | n/a | rows per state table | re-review shows "Already decided" (D16) |
| Finish | n/a | n/a | alert, choices kept, Try Again (D7) | slide to next day + haptic (D6) | disabled with "N left" (D3) |
| Not-done row | n/a | n/a | n/a | segment selected | no segment selected until tapped; block changed on Today → selection cleared, row asks again (eng R8) |
| Done row | n/a | n/a | n/a | prominent ✓ time | bordered planned time until tapped (D14) |
| Custom time | n/a | n/a | n/a | value confirmed | Cancel keeps the previous value |

### Journey storyboard

| Step | User does | User feels | Plan specifies |
| --- | --- | --- | --- |
| 1 | Opens Plan in the evening | oriented: "which day am I closing" | day as title, "1 of N" (D4) |
| 2 | Scans the Done section | small pride | done glyph from Today (D10), one-tap confirm (D14) |
| 3 | Corrects a time that ran long | in control | Adjust menu confirms in one step (D14), Custom for odd values (D15) |
| 4 | Decides missed blocks | honest, not scolded | quiet amber bar, all three outcomes visible (D9, D10) |
| 5 | Notices a forgotten tick | relieved | Mark as Done (D13) |
| 6 | Sees "Also planned Sat" | informed | hint before choosing (D18) |
| 7 | Presses Finish | closure | slide + haptic, next day or "All reviewed" (D6, D5) |
| 8 | Returns after skipping 4 evenings | burdened | "1 of 4" progress; bulk shortcut is a TODO (D8) |

5-second: which day, how many left. 5-minute: every tap is reversible until Finish. Long term: stats you trust because each time was confirmed.

## Design decision log

| # | Issue | Answer | Source |
| --- | --- | --- | --- |
| D1 | Focus | All 7 passes | auto-decided |
| D2 | Outside design voices | Skipped (web-centric checklist) | auto-decided |
| D3 | Finish placement | 1A pinned bottom bar | auto-decided |
| D4 | Day label | 2A day as nav title | auto-decided |
| D5 | All-reviewed state | 3A calm done state | auto-decided |
| D6 | After Finish | 4A slide + haptic | auto-decided |
| D7 | Save error | 5A reassuring alert | auto-decided |
| D8 | Catch-up after skipped evenings | 6B TODO for later | auto-decided |
| D9 | Not-done control | 7A segmented under title | auto-decided |
| D10 | Row visuals | 8A reuse Today's language | auto-decided |
| D11 | Large text | 9A menu at accessibility sizes | user |
| D12 | Keyboard | 10A ⌘Return finishes | auto-decided |
| D13 | Done option (plan D1) | 11A Done in a ⋯ menu | auto-decided |
| D14 | Confirm tap (plan D2) | 12A tap to confirm | auto-decided |
| D15 | Custom time | 13A popover, 5-minute steps | auto-decided |
| D16 | Decided rows (plan D7) | 14A quiet "Already decided" section | auto-decided |
| D17 | Later today (plan D9) | 15A caption, upcoming bar | auto-decided |
| D18 | Task hints (eng R9) | 16A caption hints | auto-decided |

"Auto-decided" = answered by the plan-tune adjudicator on 2026-10-31. Note on D16: a moved block has no link to its new block, so "Moved to …" uses the todo's earliest block after the reviewed day, or plain "Moved" when there is none.

Pass ratings: 1 Info architecture 5→8, 2 States 4→8, 3 Journey 5→8, 4 Generic-UI risk 6→8 (classifier: OPERATE; no hard rejections; native List, no cards), 5 Design system 5→8, 6 Responsive/accessibility 5→8. None reaches 10 because nothing was checked visually (no mockups) and DESIGN.md doesn't exist yet.

## NOT in scope (design)

- Catch-up shortcut ("rest to Backlog"): TODO added (D8).
- Mockups: designer has no OpenAI key; verify visually with previews instead.
- DESIGN.md: existing TODO; `ReviewStyle` values are marked for it.
- Swipe actions on rows: not needed with visible segmented controls (subtraction).

## What already exists (design)

- `TimelineStyle` state colours and the done glyph (`Views/TimelineStyle.swift`, Today design spec): reused (D10, D17).
- `.sensoryFeedback(.success)` and the Reduce Motion pattern from `BlockView` (Today design D7): reused (D6).
- `navigationTitle` + `navigationSubtitle` from `TodayView`: reused (D4).
- `ContentUnavailableView` from the existing Plan placeholder: kept (D5).
- `Estimate.short` / `spoken` from the estimates branch: labels for every duration.

## Design implementation tasks

- [x] **DT1 (P2, human: ~1 day / CC: ~25min)** — Views — Build `ReviewView` rows, controls and Finish bar per the design spec (D3, D4, D9–D18); `Views/ReviewStyle.swift`
  - Files: `DailyPlanner/Views/ReviewView.swift`, `DailyPlanner/Views/ReviewStyle.swift`, `DailyPlanner/Views/PlanView.swift`
  - Verify: previews: confirmed/unconfirmed done rows, undecided/decided not-done rows, later-today row, hint row, decided section, accessibility3 text size, iPhone and Mac widths, light and dark
- [x] **DT2 (P2, human: ~2h / CC: ~5min)** — Views — Finish transition, haptic, error alert, All-reviewed state (D5, D6, D7)
  - Files: `DailyPlanner/Views/PlanView.swift`, `DailyPlanner/Views/ReviewView.swift`
  - Verify: run with `-seedToday`, finish today's review, see the slide and "All reviewed"; Reduce Motion on gives a crossfade
- [ ] **DT3 (P3, human: ~2min / CC: ~1min)** — Docs — TODO for the catch-up shortcut (D8). Done during this review.

## Design Review Completion Summary

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope: Plan tab review     |
  | Step 0               | 5/10 initial; all 7 passes (D1)             |
  | Pass 1  (Info Arch)  | 5/10 → 8/10 after fixes                     |
  | Pass 2  (States)     | 4/10 → 8/10 after fixes                     |
  | Pass 3  (Journey)    | 5/10 → 8/10 after fixes                     |
  | Pass 4  (AI Slop)    | 6/10 → 8/10 after fixes                     |
  | Pass 5  (Design Sys) | 5/10 → 8/10 after fixes                     |
  | Pass 6  (Responsive) | 5/10 → 8/10 after fixes                     |
  | Pass 7  (Decisions)  | 6 resolved, 0 deferred                      |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (4 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 1 item (D8, added)                          |
  | Approved Mockups     | 0 generated, 0 approved (no designer key)   |
  | Decisions made       | 16 added to plan (D3–D18)                   |
  | Decisions deferred   | 0                                           |
  | Overall design score | 4/10 → 8/10                                 |
  +====================================================================+
```

Unresolved decisions: none.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex via `/plan-eng-review` | Independent 2nd opinion | 1 | completed | 3 findings (2 High, 1 Medium); all resolved (R8, R9, R10) |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open | 4 issues, 0 critical gaps (all mapped to tasks T1–T5) |
| Design Review | `/plan-design-review` | UI/UX gaps | 1 | clean | score: 4/10 → 8/10, 16 decisions |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex (gpt-6-astra), eng plan-review phase, completed, 3 findings resolved. Design phase: outside voices skipped by choice (design D2).
- **VERDICT:** DESIGN CLEARED. Eng Review has issues open (mapped to tasks T1–T5); eng review required before ship.

NO UNRESOLVED DECISIONS
