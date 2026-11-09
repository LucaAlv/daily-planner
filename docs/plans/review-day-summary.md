# Plan: Review day summary

Branch: `worktree-review-day-summary` · Base: `main` @ c88dcbc (Plan Tomorrow drag shipped in #25)

## Goal

Review gives every block an outcome and records how long done blocks took,
but nothing reads those numbers back yet. This slice adds the day summary
that SPEC.md puts in Step 1 of the evening session, so each review ends with
what the day looked like and whether estimates are improving. Items from
`docs/TODOS.md` → "3. Review + Plan Tomorrow" → "Step 1":

1. Day summary: planned vs. actual time
2. Day summary: blocks done vs. planned
3. Day summary: estimate accuracy for the day ("tasks took 1.3× your estimates")
4. Decide whether estimate accuracy compares actual time with
   `Todo.estimateMinutes` or `Block.plannedMinutes` (D1)
5. Day summary: running 14-day average of estimate accuracy

Also folded in, because the summary sums the value: issue #11's "Clamp
`actualMinutes` on every path" (see "Clamping" below).

### Not in this slice (stay unchecked)

- Morning gate. It reuses `ReviewView`, so it gets the summary for free.
- A statistics screen or trends beyond the 14-day figure (out of scope for v1
  in SPEC.md).
- Any other item from issue #11.

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `Models` and `Support`. All arithmetic (which blocks count, sums, ratios,
  the 14-day window) lives in `Models` and is tested there. The view only
  formats.
- **The summary reads the draft, not just the store.** Nothing is saved until
  Finish, so a summary built only from stored blocks would show nothing
  useful while the user confirms times. It is computed from the day's
  blocks, the `ReviewDraft` and `ReviewSession.markedDone`, and updates on
  every tap.
- **No schema change.** D1 compares against `Block.plannedMinutes`, which
  every block already has.
- **Overlaps are by design.** Planned and actual totals are plain sums of
  durations, not wall-clock coverage: two overlapping 1h blocks are 2h
  planned. That matches the capacity bar (`DayCapacity`), which sums
  `plannedMinutes` the same way.
- **Corrupt or synced values must not trap.** Same rule as the `DayCapacity`
  clamp TODO: clamp each block's minutes before summing.
- **"Today" comes from `DayClock.today`**; day arithmetic uses
  `Calendar.date(byAdding:)`, never `+ 86400`. The 14-day window crosses DST in
  tests (`Store.now` is a DST day).
- **macOS 15 deployment target.** Plain `Section`, `LabeledContent`,
  `Gauge`/`ProgressView` are fine; nothing newer than iOS 18 / macOS 15.
- **History query is unbounded** (`PlanView` queries every block; open TODO in
  issue #11). The 14-day average reads that same array, so this slice adds no
  new query. It filters to the window in one pass.

## Design

### Data flow

```
@Query [Block] (PlanView, already there)
   │
   ├─► Block.review(on: day) ──► ReviewView(day:, blocks:, history: allBlocks, …)
   │                                   │  session.draft, session.markedDone
   │                                   ▼
   │         DaySummary(day:, blocks:, draft:, markedDone:)      ← the day, live
   │         EstimateAccuracy.average(endingOn: day, days: 14,
   │                                  history:, current: summary) ← stored days + this draft
   │                                   │
   │                                   ▼
   │                      ReviewSummarySection (formats only)
   ▼
 Finish → DayReview.finish (unchanged) → next day's ReviewView
```

### Files

| File | Change |
| --- | --- |
| `Models/DaySummary.swift` (new) | `DaySummary` (per-day figures from blocks + draft) and `EstimateAccuracy` (ratio + 14-day average). `nonisolated`, like `ReviewDraft`. |
| `Models/Review.swift` | Clamp `actualMinutes` in `ReviewDraft.init` prefill and in `DayReview.finish` (#11). |
| `Views/ReviewView.swift` | Takes `history: [Block]`; adds a Summary section built from `DaySummary`. |
| `Views/ReviewSummary.swift` (new) | `ReviewSummarySection`: the rows, wording and VoiceOver labels. Keeps `ReviewView.swift` (624 lines) from growing further. |
| `Views/ReviewStyle.swift` | Summary fonts/spacing. |
| `Views/PlanView.swift` | Passes `history: allBlocks`; preview samples with history for the 14-day figure. |
| `DailyPlannerTests/DaySummaryTests.swift` (new) | Model tests, reusing `Store`. |
| `DailyPlannerTests/ReviewTests.swift` | Clamp tests for prefill and finish. |
| `docs/TODOS.md` | Tick the five items above (section 3 only). |
| Issue #11 | Tick the clamp item. |

Run `xcodegen generate` after adding the files.

### What counts

For the day under review, with the draft applied (`Block.review(on:)` order):

| Block state now | Counts as |
| --- | --- |
| Draft choice `.done(actual)` | done, actual = `actual` (confirmed) |
| Done (stored, or Mark as Done) with no confirmed choice | done, actual pending |
| Draft choice Tomorrow / Backlog / Drop | planned, not done |
| Open, no choice yet | planned, not done |
| Locked (moved, backlog, dropped, unknown outcome) | planned, not done (D4) |

```swift
nonisolated struct DaySummary: Equatable, Sendable {
    var plannedMinutes: Int        // every block on the day
    var plannedCount: Int
    var doneCount: Int             // confirmed + pending
    var pendingCount: Int          // done rows without a confirmed time
    var actualMinutes: Int         // confirmed done blocks only
    /// Basis (D1) and actual of the confirmed done blocks, for accuracy.
    var accuracySample: EstimateAccuracy.Sample

    init(day: Date, blocks: [Block], draft: ReviewDraft, markedDone: Set<UUID>)
}

nonisolated enum EstimateAccuracy {
    struct Sample: Equatable, Sendable { var basisMinutes = 0; var actualMinutes = 0 }

    /// actual / basis, nil when the sample has no basis (nothing confirmed).
    static func ratio(_ sample: Sample) -> Double?

    /// Pooled over the `days` days ending on `day` (inclusive): stored done
    /// blocks with an actual time for the earlier days, `current` for `day`.
    static func average(endingOn day: Date, days: Int, history: [Block], current: Sample) -> Double?
}
```

- **Accuracy is a ratio of sums**, not a mean of per-block ratios: a 5-minute
  task that took 15 shouldn't count as much as a 2-hour task that took 6.
  Same for the 14-day figure: one pooled sum over every confirmed done block
  in the window, not a mean of daily ratios (days with one tiny task would
  swing it).
- **Only confirmed done blocks feed accuracy and actual time.** Finish
  already requires every done row to be confirmed, so the figures are final
  by the time Finish is enabled. Before that the summary shows "2 to
  confirm".
- **The day itself in the 14-day figure uses the draft**, so the average moves
  as times are confirmed. Earlier days use stored values; an earlier day
  still waiting for review contributes only the times confirmed so far.
- **The window ends on the reviewed day**, not on today: catching up on
  Monday's review on Wednesday shows the average as of Monday (D6).

### Clamping

- Each block's planned minutes: `1...1440` (`max(plannedMinutes, 1)`, as
  `endMinute` already does).
- Each actual time: `ReviewChoice.clamped(_:)` (`5...1440`).
- #11: `ReviewDraft.init` prefills `ReviewChoice.clamped(actualMinutes)`, and
  `DayReview.finish` writes `ReviewChoice.clamped(actualMinutes)`, so a
  corrupt value is repaired the next time a day is reviewed.
- With per-block clamps, a sum needs 6 × 10¹⁵ blocks to overflow `Int`, so no
  saturating add is needed.

### Screen sketch (for the design review)

Recommended placement (D2): a Summary section at the bottom of the list, right
above the Finish bar, so it reads as the result of the rows above it.

```
Yesterday · 29 October                      1 of 2
───────────────────────────────────────────────────
DONE
  Morning run      07:00–07:45     [✓ 50m] [±]
  Write report     09:00–10:00     [ 1h  ] [±]     ← unconfirmed
NOT DONE
  Call the bank    11:00–11:30     [Tomorrow|Backlog|Drop] [⋯]
SUMMARY
  Done                      2 of 3 blocks
  Time                      50m of 2h 15m planned · 1 to confirm
  Accuracy                  Took 1.1× the planned time
  Last 14 days              1.3×
───────────────────────────────────────────────────
                          1 left   [Finish Thursday]
```

- **Done:** "2 of 3 blocks". All done: "All 3 blocks".
- **Time:** actual of planned. Planned is all blocks, actual is confirmed done
  blocks only, so the two read as "what I did" against "what I planned", not
  as a like-for-like accuracy figure; that is the next row.
- **Accuracy** (D3): "Took 1.1× the planned time", one decimal. Hidden until at
  least one done block is confirmed. "Planned time", not "your estimates",
  because D1 compares against `Block.plannedMinutes`.
- **Last 14 days:** hidden when the window has no confirmed done block, or
  when its only data is this day (the figure would repeat the row above).
- No colour judgement (no red for "over"). A ratio above 1 isn't a failure,
  and the app has no target to compare against.
- VoiceOver: each row one element, e.g. "Accuracy, tasks took 1.1 times the
  planned time"; "Last 14 days, 1.3 times".
- At accessibility sizes `LabeledContent` stacks label and value on its own.
- A day with no done blocks shows only Done ("0 of 4 blocks") and Time
  ("4h planned").

## Open decisions (for the reviews)

- **D1. Accuracy basis.** The open TODO from today-block-drag R3 and
  evening-review D8.
  - **A) `Block.plannedMinutes`** (recommended). Per block, frozen once the
    block is done (`isReschedulable` is open-only), and it is what the day
    was planned with. The cost: resizing a block on Today before doing it
    counts as replanning, so the figure measures "against the plan", not
    "against the first guess". Wording says "planned time", not "estimates".
  - **B) `Todo.estimateMinutes`.** The first guess, never touched by resize.
    But it is task-level (a task split over two days compares each block
    against the whole estimate), it can be missing (blocks planned before
    estimates were required), and task detail can still change it after the
    block is done, rewriting past days' accuracy.
  - **C) Snapshot the estimate on the block** (new optional
    `Block.estimateMinutes`, set by `Todo.plan` and copied by Tomorrow).
    Faithful to "your estimates" and immutable, but it is a schema field the
    spec doesn't list, blocks created before it have none, and for most
    blocks it equals `plannedMinutes` anyway.
  - Recommendation: A. It needs no schema change, is never missing, and the
    spec's "Learn from every day" is served as long as the wording is honest.
    Revisit with C if resizing before doing turns out to be common.
  - **Decided 2026-11-09 (user): A, `Block.plannedMinutes`.** The wording is
    "Took 1.1× the planned time". The TODO it replaces is ticked with a
    note naming this decision.
- **D2. Where the summary sits.** A) Section at the bottom of the list, above
  Finish (recommended: read last, as the result). B) Section at the top
  (visible at once, but it changes while the user works down the rows and
  sits above the rows that need action). C) A sheet or card after Finish (adds
  a tap per day, which makes catch-up reviews tedious).
- **D3. Accuracy when nothing is confirmed yet.** Recommend: hide the row
  rather than show "–", so a day with no done blocks doesn't show an empty
  statistic.
- **D4. Locked blocks in "planned".** A block another day's Drop closed (the
  cascade in `finish`) shows on its own day as Dropped and counts as planned,
  not done, although the user never actually had it on that day.
  Recommend: count it anyway. Telling the two apart would need a closure
  timestamp, and the case needs a task dropped while it was planned on a
  later day.
- **D5. Accuracy samples outside the day's blocks.** Done blocks of a task
  that finished on another day are unaffected: accuracy is per block.
  Nothing to decide unless the reviews find a case.
- **D6. 14-day window.** Recommend: the 14 calendar days ending on the
  reviewed day, inclusive, pooled. Alternative: the last 14 days that have
  data (stays "full" after a holiday, but the window then means
  different things on different days).

## Tests

`DailyPlannerTests/DaySummaryTests.swift`, Swift Testing, reusing `Store`
(DST day):

- Counts: confirmed done, done pending, Mark as Done (via `markedDone`),
  not-done choice, open without choice, locked outcomes, anytime blocks.
  Blocks on other days and blocks without a todo excluded.
- A draft choice overrides stored state both ways: a stored done block given
  Tomorrow counts as not done, an open block given `.done(40)` counts as done
  with 40.
- A `markedDone` id on a block that is no longer open is ignored (same rule as
  `ReviewView.isShownDone`).
- Planned is the sum of every block's planned minutes; actual is confirmed
  done blocks only.
- Clamping: a block with `plannedMinutes = 0` counts as 1; `actualMinutes =
  Int.max` and `-5` count as 1440 and 5; no trap with many huge values.
- `ratio`: nil for an empty sample, actual/basis otherwise. Ratio of sums, not
  mean of ratios: blocks planned 5m/took 15m and planned 2h/took 2h give
  135/125 = 1.08, not (3 + 1) / 2 = 2.0.
- `average`: includes the reviewed day from `current`, not from its stored
  blocks; includes day −13, excludes day −14 and days after the reviewed day;
  ignores stored done blocks without an actual time and not-done blocks;
  nil when nothing in the window; window counted in calendar days across
  the DST change.
- `ReviewTests`: prefill clamps a stored out-of-range `actualMinutes`;
  `finish` writes a clamped value.

## Verification

1. `xcodebuild test` for macOS with `CODE_SIGNING_ALLOWED=NO`, and for an iOS
   simulator.
2. Previews (`PlanView`): today with a mix of confirmed, unconfirmed and
   missed blocks plus 10 days of history; a day with no done blocks; a first
   day with no history (no 14-day row); light, dark, accessibility3; iPhone
   width and Mac.
3. Running app: plan tomorrow's blocks, tick some on Today, review in the
   evening; confirm times and watch the summary update; Finish; check the
   next day's summary includes the previous day in the 14-day figure.

## Done when

- The review screen shows Done, Time, Accuracy and Last 14 days as above,
  updating with every choice.
- D1 is recorded in this plan and in the TODO text it replaces.
- Tests pass on macOS and iOS; previews render on iPhone and Mac widths.
- Five TODOS items ticked in section 3; #11's clamp item ticked.
