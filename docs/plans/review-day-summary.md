# Plan: Review day summary

Branch: `worktree-review-day-summary` (the plan's original branch; the
implementation branch is chosen when building) · Base: `main` @ c88dcbc
(Plan Tomorrow drag shipped in #25)

> **Reviewed 2026-11-10 with `/autoplan`** (CEO, design, DX and eng phases,
> then design and eng again after the final gate). Every accepted amendment
> (E0, S1–S21, C1–C5, DS1–DS18, DX1–DX12, EN1–EN17) is folded into the text
> below; the "Review record" section after it keeps the review history, the
> original amendment blocks and the decision audit trail.

## Goal

Review gives every block an outcome and records how long done blocks took,
but nothing reads those numbers back yet. This slice adds the day summary
that SPEC.md puts in Step 1 of the evening session, so each review ends with
what the day looked like and how the day's accuracy compares with the
recent figure. Items from `docs/TODOS.md` → "3. Review + Plan Tomorrow" →
"Step 1":

1. Day summary: planned vs. actual time
2. Day summary: blocks done vs. planned
3. Day summary: estimate accuracy for the day
4. Decide whether estimate accuracy compares actual time with
   `Todo.estimateMinutes` or `Block.plannedMinutes` (D1, decided)
5. Day summary: running 14-day average of estimate accuracy

Also folded in, because the summary sums the value: issue #11's "Clamp
`actualMinutes` on every path" (see "Clamping").

### Not in this slice (stay unchecked)

- Morning gate. It will reuse `ReviewView`, which now requires a
  `priorAccuracy:` argument, so the gate must compute and pass one.
- A statistics screen or trends beyond the 14-day figure (out of scope for v1
  in SPEC.md).
- Showing the 14-day factor on Plan Tomorrow (added to `docs/TODOS.md` by
  this review; waits until untouched confirms are understood).
- Storing a first-guess estimate on each block (D1 option C). Not added; if
  it is ever added, its history starts on the day it ships.
- Any other item from issue #11, including marking a past day's done block
  not done.

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `Models` and `Support`. All arithmetic and every user-visible string (which
  blocks count, sums, ratios, the 14-day window, the row wording) lives in
  `Models` and is tested there. Views only lay out.
- **The summary reads the draft, not just the store.** Nothing is saved until
  Finish, so the summary is computed from the day's blocks, the `ReviewDraft`
  and `ReviewSession.markedDone`, and updates on every tap.
- **No schema change.** D1 compares against `Block.plannedMinutes`, which
  every block already has.
- **Overlaps are by design.** Planned and actual totals are plain sums of
  durations, not wall-clock coverage: two overlapping 1h blocks are 2h
  planned. That is the capacity bar's (`DayCapacity`) approach too, but it is
  clamped differently: `DayCapacity` floors at 0 with no cap; the summary uses
  1...1440 (planned) and 5...1440 (actual).
- **Corrupt or synced values must not trap.** Clamp each block's minutes
  before summing.
- **"Today" comes from `DayClock.today`**; day arithmetic uses
  `Calendar.date(byAdding:)`, never `+ 86400`, and blocks are matched by
  `Calendar.current.startOfDay(for: block.day)`, as `Block.review(on:from:)`
  does. The 14-day window crosses DST in tests (`Store.now` is a DST day).
- **macOS 15 deployment target.** `Section`, `LabeledContent`, `ViewThatFits`
  and `.contentTransition(.numericText())` are all available.
- **Default actor isolation is MainActor** (`project.yml:12`). New Models
  types are `nonisolated`, like `ReviewDraft`; new static members on `Block`
  are `nonisolated static`.
- **History query is unbounded** (`PlanView` queries every block; open TODO in
  issue #11). The earlier-days sample reads that same array once per
  `PlanView` render, never per tap, and adds no query.

## Design

### Data flow

```
@Query [Block] allBlocks (PlanView, already there)
   │
   ├─ PlanView.body, only inside `if let day = reviewDay`:
   │    prior = EstimateAccuracy.earlierSample(endingOn: day, days: 14, history: allBlocks)
   │
   └─► ReviewView(day:, blocks: Block.review(on: day, from: allBlocks), priorAccuracy: prior, …)
          body (once per render, outside TimelineView):
            summary   = DaySummary(day:, from: blocks, draft:, markedDone:)
            window    = EstimateAccuracy.window(earlier: priorAccuracy, current: summary.accuracySample)
            remaining = (existing count of undecided rows)
          list(nowMinute:) inside TimelineView(.everyMinute):
            rows ── ReviewDraft.countsAsDone (sections)       laterToday = count of "Later today" rows
            ReviewSummarySection(summary, window, laterToday) ── SummaryText
          finishBar(remaining, digest: remaining == 0 ? SummaryText.digest(summary) : nil)
   ▼
 Finish → DayReview.finish (clamp kept as a silent guard) → next day's review
```

### Files

| File | Change |
| --- | --- |
| `Models/DaySummary.swift` (new) | `DaySummary`, `EstimateAccuracy` (`Sample`, `Window`, `ratio`, `label`, `spokenLabel`, `earlierSample`, `window`) and `SummaryText`. All `nonisolated`. |
| `Models/Review.swift` | `ReviewDraft.countsAsDone(_:markedDone:)` (moved from `ReviewView.isShownDone`); prefill clamp with a repair log in `ReviewDraft.init` (#11); `DayReview.finish` clamps silently. |
| `Models/Block.swift` | `nonisolated static let plannedMinutesRange = 1...1440` and `clampedPlannedMinutes`. |
| `Views/ReviewView.swift` | Required `priorAccuracy: EstimateAccuracy.Sample` parameter; sections and `isMarkedDone` use `countsAsDone`; `DaySummary` built once in `body`; Finish-bar digest; `laterToday` counted in `list(nowMinute:)`. |
| `Views/ReviewSummary.swift` (new) | `ReviewSummarySection`: lays out `SummaryText` lines and the footer. Keeps `ReviewView.swift` (624 lines) from growing. |
| `Views/ReviewStyle.swift` | Summary fonts and spacing (see "Visual treatment"). |
| `Views/PlanView.swift` | Computes `earlierSample` and passes `priorAccuracy`; preview history helper and the previews listed under Verification. |
| `DailyPlannerTests/DaySummaryTests.swift` (new) | `DaySummary`, `EstimateAccuracy` and `SummaryText` tests, reusing `Store`. |
| `DailyPlannerTests/ReviewTests.swift` | Prefill clamp and `countsAsDone` tests. |
| `DailyPlannerTests/DerivedStateTests.swift` | `Store.block` gains `actualMinutes: Int? = nil`. |
| `docs/TODOS.md` | Tick the five items above (section 3 only); item 3's quoted wording becomes "took 1.3× the planned time". |
| `docs/SPEC.md` | Line 70: "tasks took 1.3× your estimates" becomes "took 1.3× the planned time". |
| Issue #11 | Tick the clamp item. |

Run `xcodegen generate` after adding the files.

### What counts

`ReviewDraft.countsAsDone(_ block: Block, markedDone: Set<UUID>) -> Bool` is
the one rule for "this block counts as done in this review". `ReviewView`'s
sections, `isMarkedDone` (`ReviewView.swift:122`) and `DaySummary` all call
it, so the Done section and the Done count can't disagree. `row()` keeps
checking `isReviewLocked` before it.

| Block state now | Counts as |
| --- | --- |
| Draft choice `.done(actual)` | done, actual = `actual` (confirmed) |
| Done (stored, or open and in `markedDone`) with no applicable choice | done, actual pending |
| Draft choice Tomorrow / Backlog / Drop | planned, not done |
| Open, no choice yet (including "Later today" in a Today review) | planned, not done |
| Locked (moved, backlog, dropped, unknown outcome; also a block another day's Drop closed) | planned, not done (D4) |

A locked block counts as not done even if its id is in `markedDone` or a
stale `.done` entry exists, because `ReviewDraft.choice(for:)` returns nil
for it. If a block's basis changes under the review (an open block confirmed
at 40m is then ticked on Today, or a done block is unticked), the draft
choice no longer applies: the ticked block counts as done but pending, the
unticked one as not done. Anytime blocks count like timed ones, as in
`DayCapacity`.

### Types

```swift
nonisolated struct DaySummary: Equatable, Sendable {
    var plannedMinutes: Int    // every block on the day, each clamped to 1...1440
    var plannedCount: Int
    var doneCount: Int         // confirmed + pending
    var pendingCount: Int      // done rows without a confirmed time
    var actualMinutes: Int     // confirmed done blocks only, each clamped to 5...1440
    var accuracySample: EstimateAccuracy.Sample  // basis and actual of the confirmed done blocks

    /// Any superset of the day's blocks is safe: it filters with
    /// `Block.review(on:from:)` (todo required, same start of day).
    init(day: Date, from blocks: [Block], draft: ReviewDraft, markedDone: Set<UUID>)
}

nonisolated enum EstimateAccuracy {
    struct Sample: Equatable, Sendable {
        var basisMinutes = 0
        var actualMinutes = 0
        var clampedCount = 0          // blocks whose planned or actual minutes were clamped
        var earliestDaysBack: Int?    // earlierSample only: calendar days from the earliest pooled day to the reviewed day
    }

    struct Window: Equatable, Sendable {
        var sample: Sample            // earlier + current, pooled
        var includesEarlierDays: Bool // earlier.basisMinutes > 0
        var daysCovered: Int          // (earlier.earliestDaysBack ?? 0) + 1
        var ratio: Double { … }       // computed from `sample`, never stored
    }

    /// actual / basis; nil when the basis is 0.
    static func ratio(_ sample: Sample) -> Double?
    /// One decimal, half-up, "." separator, from integers:
    /// tenths = (actual * 20 + basis) / (2 * basis); "<0.1" when tenths == 0.
    static func label(_ sample: Sample) -> String
    /// Same number for VoiceOver; "less than 0.1" when tenths == 0.
    static func spokenLabel(_ sample: Sample) -> String
    /// Stored `.done` blocks with an actual time on the `days − 1` calendar
    /// days before `day`. Precondition: days > 0.
    static func earlierSample(endingOn day: Date, days: Int, history: [Block]) -> Sample
    /// Pure. nil when the pooled basis is 0. clampedCount sums both samples;
    /// the span comes from `earlier`.
    static func window(earlier: Sample, current: Sample) -> Window?
}

nonisolated enum SummaryText {
    struct Line: Equatable, Sendable { var visible: String; var spoken: String; var detail: String? }
    struct Digest: Equatable, Sendable { var full: String; var short: String; var spoken: String }

    static func done(_ summary: DaySummary, laterToday: Int) -> Line
    static func time(_ summary: DaySummary) -> Line
    static func accuracy(_ sample: EstimateAccuracy.Sample) -> Line
    static func window(_ window: EstimateAccuracy.Window) -> Line
    /// nil while any done row is pending.
    static func digest(_ summary: DaySummary) -> Digest?
}
```

### Rules

- **Accuracy is a ratio of sums**, not a mean of per-block ratios: a 5-minute
  task that took 15 shouldn't count as much as a 2-hour task that took 6. The
  14-day figure is one pooled sum over every confirmed done block in the
  window, not a mean of daily ratios.
- **A day with no blocks shows no Summary section** (`plannedCount == 0`;
  unreachable from `PlanView`, whose unreviewed days always have blocks).
- **Only confirmed done blocks feed accuracy and actual time.** Finish
  requires every done row to be confirmed, so the figures are final when
  Finish is enabled. Pending done rows are a subset of `remaining`, so the
  digest (shown only at `remaining == 0`) is always final.
- **The reviewed day comes from the draft; earlier days from the store.**
  Earlier days contribute the stored `actualMinutes` of their `.done` blocks
  only; drafts of other days never count, and stored blocks on the reviewed
  day are ignored by `earlierSample` even when they carry actual times.
  (`PlanView` always reviews the oldest unreviewed day, so no earlier day in
  the window is still waiting.)
- **The window is the 14 calendar days ending on the reviewed day,
  inclusive** (D6), not ending on today: catching up on Monday's review on
  Wednesday shows the figure as of Monday. Window bounds are computed once
  with `Calendar.date(byAdding:)`; blocks are compared by
  `startOfDay(block.day)` in `Calendar.current`.
- **`earlierSample` filters cheaply first:** `outcome == .done && actualMinutes
  != nil`, then the window bounds, then `startOfDay` and `todo != nil`. If the
  window start can't be computed, it logs `.fault` (day, `days`, calendar
  identifier) and returns an empty `Sample`, so the row is hidden. No debug
  assertion.
- **Honest limits, stated where the figures are explained:**
  - Accuracy measures only the deviation the user enters. A confirm left at
    the one-tap default records the planned time and reads 1.0×.
  - It counts done blocks only: a block that overran and went to Tomorrow or
    Backlog adds nothing, so a day of unfinished overruns can read near 1.0×.
    Later trend features must not treat it as covering unfinished work.
  - A 1–4 minute block confirmed at its default reads 5× or more (planned
    floor 1, actual floor 5); the pooled sum makes this negligible.
- The rows are driven by `Sample` / `Window?`, so a future setting could hide
  them without touching Models. Nothing is built for that now.

### Clamping

- Each block's planned minutes: `Block.clampedPlannedMinutes`
  (`min(max(plannedMinutes, 1), 1440)`, range `Block.plannedMinutesRange`),
  used by `DaySummary` and `earlierSample`. `DayCapacity` is unchanged.
- Each actual time: `ReviewChoice.clamped(_:)` (`5...1440`).
- `clampedCount` counts blocks whose planned or actual minutes were clamped.
  The read path doesn't log (it re-runs on every tap); tests read the count.
- #11: `ReviewDraft.init` prefills `ReviewChoice.clamped(actualMinutes)`. This
  is the repair point: when it changes a value, it logs `.error` through
  `Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Review")` with the
  block UUID and both integers marked `privacy: .public`, never the task
  title. It runs only when a day is reviewed again (for example after a block
  was added); a fully decided day never returns to review, and the
  summary's own clamps protect the figures. `DayReview.finish` keeps its clamp
  as a silent guard (every choice it writes is already clamped).
- With per-block clamps, a sum needs about 6.4 × 10¹⁵ blocks to overflow
  `Int`, and `actual * 20` in `label` stays far from it; no saturating add
  is needed.

### Wording

| Row | Visible | VoiceOver |
| --- | --- | --- |
| Done | "2 of 3 blocks"; all done "All 3 blocks"; one block "0 of 1 block" / "1 of 1 block". Detail when any row is "Later today": "2 later today" | "Done, 2 of 3 blocks"; "Done, all 3 blocks"; "Done, 1 of 1 block"; appends ", 2 later today" |
| Time | No done blocks: "4h planned". Done, none confirmed: "2h planned", detail "2 still to confirm". Some or all confirmed: "50m done · 2h 15m planned", detail "1 still to confirm" when any are pending | "Time, 4 hours planned"; "Time, 50 minutes done, 2 hours 15 minutes planned, 1 still to confirm" (`Estimate.spoken`) |
| Accuracy | "Took 1.1× the planned time" (D1); "<0.1×" below 0.05. Hidden until a done block is confirmed (D3) | "Accuracy, took 1.1 times the planned time"; "less than 0.1 times" |
| Last 14 days | Label "Last 14 days", or "Last N days" while `daysCovered < 14`; value "1.3× on average". Hidden when `window` is nil or `includesEarlierDays` is false (it would repeat the Accuracy row) | "Last 14 days, took 1.3 times the planned time on average" |
| Footer | "Based on the times you confirmed." Shown under Accuracy or the 14-day row, whichever is visible | read as text |
| Finish-bar digest | Shown only at `remaining == 0`, where "N left" sits: "3 of 4 done · 1.1× planned", falling back to "3 of 4 done", then nothing | The Finish button's `accessibilityValue`: "3 of 4 done, took 1.1 times the planned time" |

The "still to confirm" detail stays visibly different from the Finish bar's
"N left", which counts every undecided row.

### Screen sketch

D2: a Summary section at the bottom of the list, right above the Finish bar,
read as the result of the rows above it.

```
Yesterday · 29 October                      1 of 2
───────────────────────────────────────────────────
DONE
  Morning run      07:00–07:45     [✓ 50m] [±]
  Write report     09:00–10:00     [ 1h  ] [±]     ← unconfirmed
NOT DONE
  Call the bank    11:00–11:30     [Tomorrow|Backlog|Drop] [⋯]
SUMMARY
  Done                                2 of 3 blocks
  Time                    50m done · 2h 15m planned
                                  1 still to confirm
  Accuracy               Took 1.1× the planned time
  Last 14 days                      1.3× on average
  Based on the times you confirmed.
───────────────────────────────────────────────────
                          1 left   [Finish Thursday]
```

Once every row is decided, "1 left" becomes "2 of 3 done · 1.1× planned".
On a long day the Summary section is below the fold; the digest is the
guaranteed touchpoint and the section is there when you scroll. No
auto-scroll, and the 14-day figure isn't added to the digest.

### Visual treatment and accessibility

- `ReviewStyle`: section header "Summary"; row labels `.body`; values
  `.body.monospacedDigit()` in `.secondary`; the Accuracy value in `.primary`
  with `.weight(.medium)`, the one emphasised figure; detail lines and the
  footer in caption, secondary; the digest in footnote, secondary,
  `monospacedDigit`. No colour judgement anywhere (no red, green or amber).
- Row layout: label leading, value trailing. `LabeledContent` only if the Mac
  preview shows trailing values inside `List(.inset)`; otherwise an `HStack`
  with a `Spacer`. Two-line values use `VStack(alignment: .trailing)`.
  At accessibility sizes label and value stack.
- Finish bar: the button gets `.fixedSize(horizontal: false, vertical: true)`
  and `.layoutPriority(1)`: never truncated, and it wraps rather than running
  off a narrow screen at accessibility sizes (a full `.fixedSize()` did, found
  in code review); the digest is `ViewThatFits(in: .horizontal)` with
  `.lineLimit(1)` on each candidate.
- Motion: the Accuracy and 14-day rows appear and disappear with the List's
  default row animation; values use `.contentTransition(.numericText())`,
  turned off when `@Environment(\.accessibilityReduceMotion)` is set (as
  `PlanView` and `AnytimeStrip` do).
- VoiceOver: each row is one element with the spoken wording above.

## Decisions

- **D1. Accuracy basis. Decided 2026-11-09 (user): A, `Block.plannedMinutes`.**
  It is per block, frozen once the block is done (`isReschedulable` is
  open-only), never missing, and needs no schema change. The figure measures
  "against the plan", not "against the first guess", so the wording says
  "planned time". Options considered: B `Todo.estimateMinutes` (task-level,
  can be missing, editable after the block is done); C a snapshot on the
  block (schema field; at the 2026-11-10 gate the user chose not to add it now).
  A block resized while in progress counts as replanned.
- **D2–D6** were auto-decided by `/autoplan` with the recommended options and
  confirmed by the user at the final gate on 2026-11-10 (`rec`):
  - **D2 placement:** bottom section above Finish, plus the Finish-bar digest.
  - **D3 nothing confirmed:** hide the Accuracy row.
  - **D4 locked blocks:** count as planned, not done (telling a cascade-closed
    block apart would need a closure timestamp).
  - **D5 samples outside the day:** nothing to decide; accuracy is per block.
  - **D6 window:** 14 calendar days ending on the reviewed day, inclusive,
    pooled.
- **Gate choices, 2026-11-10 (user, `rec`):** span label while the window
  has less than 14 days of data (adopted, see Wording); untouched-confirm bias
  handled by the footer, the limits note and an all-default preview, with no
  extra display rule; the past-day done-block fix stays in #11; no estimate
  snapshot field; the Plan Tomorrow factor added to `docs/TODOS.md`.

## Tests

`DailyPlannerTests/DaySummaryTests.swift` and `ReviewTests.swift`, Swift
Testing, reusing `Store` (DST day; `Store.block` gains `actualMinutes:`).

**`DaySummary`**
- Counts for each "What counts" row: confirmed done, done pending, Mark as
  Done (via `markedDone`), not-done choice, open without choice, locked
  outcomes, a block closed by another day's Drop (planned and "of M", not
  done), anytime blocks (counted). Blocks on other days and blocks without a
  todo are excluded; passing all blocks gives the same result.
- A draft choice overrides stored state both ways: a stored done block given
  Tomorrow counts as not done; an open block given `.done(40)` counts as done
  with 40.
- Basis changes mid-review: an open block confirmed at 40 then ticked counts
  as done but pending, with its 40 minutes out of actual and accuracy; a done
  block confirmed then unticked counts as not done.
- Re-review day: prefilled confirmed done blocks plus a newly added open
  block; actual and the accuracy sample include the prefilled times and
  `plannedCount` includes the new block.
- Planned is the sum of every block's clamped planned minutes; actual is
  confirmed done blocks only.
- Clamping: `plannedMinutes` 0 → 1 and `Int.max` → 1440; `actualMinutes`
  `Int.max` → 1440 and −5 → 5; no trap with several huge values;
  `clampedCount` counts them.
- Empty day: all counts zero.

**`EstimateAccuracy`**
- `ratio`: nil for an empty sample; ratio of sums, not mean of ratios (5m
  took 15m and 2h took 2h give 135/125 = 1.08, not 2.0).
- `label` / `spokenLabel` from samples: 21/20 → "1.1", 3/20 → "0.2", 1/40 →
  "<0.1" / "less than 0.1", 1/20 → "0.1", 24/25 → "1.0", 617/50 → "12.3",
  1/1 → "1.0".
- `earlierSample`: includes day −13, excludes day −14, the reviewed day itself
  (even with stored actual times) and days after it; ignores done blocks
  without an actual time, not-done blocks and blocks without a todo; clamps
  corrupt history (`Int.max`, −5, `plannedMinutes` 0 / `Int.max`) and counts
  the clamps; counts calendar days across the DST change; `days == 1` gives
  an empty sample; `earliestDaysBack` is 2 when the earliest data is two
  days back and 13 at day −13.
- `window`: nil when the pooled basis is 0; `includesEarlierDays` false when
  only the reviewed day has data and true with one earlier confirmed block,
  even when the day and window ratios coincide; with an empty `current` and
  one earlier block it returns that block's ratio (a later Plan Tomorrow
  caller); a reviewed day with no confirmed blocks plus one earlier block
  gives a window; `daysCovered` 3, 2 and 14 for earliest data 2, 1 and 13 days
  back; `clampedCount` sums both samples.
- The nil-window-start branch has no test (the Gregorian calendar never fails
  here); it is checked in code review.

**`SummaryText`**
- Done: (0 done, 1 planned) "0 of 1 block"; (1, 1) "1 of 1 block"; (3, 3)
  "All 3 blocks"; (2, 3) "2 of 3 blocks"; `laterToday: 2` adds the "2 later
  today" detail, `laterToday: 0` none; spoken forms.
- Time: the four variants above, with "1 still to confirm" / "2 still to
  confirm"; spoken forms.
- Accuracy and window: visible and spoken forms, including "<0.1" and "Last 3
  days" / "Last 14 days".
- Digest: full and short forms with and without a ratio; nil while anything
  is pending; "0 of 4 done" on a day with no done blocks.

**`ReviewDraft` / `DayReview`**
- `countsAsDone`: Mark as Done counts only while the block is open; a locked
  block is false even with its id in `markedDone` and a stale `.done` entry.
- Prefill: stored `actualMinutes` nil stays unconfirmed; 3 → 5; 2000 → 1440.
- `finish` writes the draft's (already clamped) value.

## Verification

1. Tests:
   - `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
   - the same with `-destination 'platform=iOS Simulator,name=<an installed iPhone simulator>'`

   Skipping `xcodegen generate` after adding files shows "cannot find
   'DaySummary' in scope".
2. Previews (`PlanView`), all history built by one helper (for example
   `PlanPreview.history(days:)`) whose days are all in `reviewedDaysAgo` and
   have no open block, so `PlanView` opens on today (`DayReview.unreviewedDays`
   also returns any day with an undecided block):
   - today with a mix of confirmed, unconfirmed and missed blocks plus 10
     days of history;
   - a day with no done blocks, with history;
   - a first day with no history (no 14-day row);
   - a day where every done block is confirmed at its default ("Took 1.0×");
   - a ratio below 1.0 ("Took 0.8×");
   - 3 days of history ("Last 3 days");
   - a day with a block closed by another day's Drop;
   - a re-review mixing already-decided blocks and a newly added one;
   - the digest on a day with no done blocks ("0 of 4 done");
   - the moment the Accuracy row first appears (judge the insertion with the
     Finish bar inset);
   - the Finish bar with `remaining == 0` at iPhone SE width and at
     accessibility3: pass only if the button label is never truncated;
   - a one-block day on Mac, with Summary rows aligned;
   - light, dark, accessibility3; iPhone and Mac widths. The Today and
     Re-review previews must keep every row in the same section as before.
3. Running app: plan tomorrow's blocks, tick some on Today, review in the
   evening; confirm times and watch the summary update with no visible delay
   on taps; decide the last row and check the digest; Finish; check the next
   day's summary includes the previous day in the 14-day figure.

## Done when

- The review screen shows Done, Time, Accuracy, the 14-day row, the footer
  and the Finish-bar digest as specified, updating with every choice.
- D1 is recorded in this plan, in `docs/SPEC.md:70` and in the TODO text it
  replaces.
- Tests pass on macOS and iOS; previews render on iPhone and Mac widths.
- Five TODOS items ticked in section 3; #11's clamp item ticked.

## Implementation tasks

Aggregated from the review phases (see the Review record for each task's
source). P1 blocks shipping; P2 should land on the same branch.

- [x] **P1** Models: `ReviewDraft.countsAsDone`; switch `ReviewView` sections and `isMarkedDone` to it.
- [x] **P1** Models: `DaySummary`, `EstimateAccuracy` (`earlierSample`, `window`, integer `label`/`spokenLabel`, span, clamps, `clampedCount`, nil-start fault log, `days` precondition), `SummaryText`.
- [x] **P1** Views: `PlanView` passes `priorAccuracy`; `ReviewView` builds `DaySummary` once; `ReviewSummarySection` with the wording, footer, visual treatment and motion above; Finish-bar digest with `ViewThatFits`.
- [x] **P1** Tests: everything under "Tests".
- [x] **P2** Models: prefill repair log with public UUID; silent `finish` guard; `nonisolated` planned-minutes range.
- [x] **P2** Tests/previews: `Store.block(actualMinutes:)`; preview history helper; the previews under Verification.
- [ ] **P2** Docs: `docs/SPEC.md:70`, TODOS ticks, #11.

## Review record

# /autoplan review (2026-11-10)

Run `claude-review-day-summary-plan-review-ec572a-20261110-001507`, on branch
`claude/review-day-summary-plan-review-ec572a`. The user chose `/autoplan` in
place of separate `/plan-eng-review` and `/plan-design-review` runs (gstack
1.98 folds the eng review into autoplan's Phase 3). Phases: CEO, Design (UI
scope detected: `Views/ReviewView.swift`, `Views/ReviewSummary.swift`,
`Views/ReviewStyle.swift`, `Views/PlanView.swift`), Eng. DX was first
skipped (1 term match, threshold 2). After the CEO amendments, the scope
rerun counts 2 matches ("argument", "action"), and autoplan's rule lets no
context label override a positive result, so DX (Phase 2.5) runs after
Design.
Codex is not installed, so there is no outside coverage. Each phase ran
its native Claude reviewer only. The user skipped `/office-hours` at intake.

D1 is settled (user, 2026-11-09): accuracy compares actual time with
`Block.plannedMinutes`, worded "Took 1.1× the planned time". The review does
not reopen it (see CEO 0A, premise P1).

## Phase 1: CEO review

Mode: SELECTIVE EXPANSION (autoplan override). Review depth:
implementation-ready.

### Pre-review system audit

- Branch is one commit ahead of `main` (`918dec9`, this plan only). No
  stashes. No TODO/FIXME in the touched files; five view files point at
  DESIGN.md "until it exists" (`ReviewStyle.swift:4` among them).
- Most-touched files in the last 30 days: `docs/TODOS.md`, `TodayView`,
  `DayTimeline`, `BacklogView`. None of the Review files has churned since
  #10 (`13e4eb0`), so the summary builds on stable code.
- Related open work: issue #11 (evening review follow-ups). This slice folds
  in its clamp item. Its first item ("a done block on a past day can't be
  marked not-done… its actual time feeds stats") becomes visible once stats
  exist (see expansion E2). TODOS section 3 still lists the morning gate,
  which will reuse `ReviewView` and so inherit the summary.
- Retrospective: evening-review's reviews (D8, R3) already deferred the
  accuracy basis to this slice, and D1 has now settled it. No reverts on
  the Review files.
- Taste calibration. Good references: `Support/DayCapacity.swift` (pure
  `nonisolated` value type with clamping, `label` and `spokenLabel` side by
  side, fully hostless-tested) and `ReviewDraft` in `Models/Review.swift`
  (draft state with a documented basis rule). Pattern to avoid: growing
  `Views/ReviewView.swift` (624 lines), and logic that lives only in a
  view's private helper (`ReviewView.isShownDone`, line 128), where tests
  can't reach it.
- Landscape (WebSearch; Aside not installed). Planned-vs-actual review is a
  common daily-planner feature (Sunsama, Amazing Marvin, Quarter, Personal
  Planner), and Sunsama users ask for accuracy over time. The standard
  correction factor is total actual ÷ total estimated, which is what the plan
  pools. [Layer 1] Ratio of sums over a window, as planned. [Layer 2] Apps
  that "learn your pace" feed the factor back into planning. [Layer 3] The
  number is only as honest as the confirmations. With a one-tap default
  equal to the plan, untouched confirms read 1.0× (premise P1).
- Prior learnings: none for this project (`LEARNINGS: 0`). The
  cross-project-learnings setup question was auto-decided as "keep
  project-scoped" without writing config (audit #1).

### 0A. Premise challenge

The real problem is the spec's "Learn from every day". Review already
records planned and actual minutes, but nothing reads them back. Doing
nothing leaves Step 1 of the spec incomplete and makes the user confirm times
that no screen ever uses. The plan addresses that directly, not a proxy.

| # | Premise | Claim | Receipt | Verdict |
|---|---|---|---|---|
| P1 | A one-tap confirmation gives a reliable actual time | The unconfirmed row defaults to `block.actualMinutes ?? block.plannedMinutes`, so an untouched confirm records exactly the plan | `Views/ReviewView.swift:113`; SPEC.md:61-62 | Holds, with a known bias: untouched confirms count as 1.0×, which pulls the figure toward 1.0×. The bias does not depend on D1 (with the estimate basis, `plannedMinutes` is copied from the estimate, so most untouched confirms would also read 1.0×). Not a reason to reopen D1. Surfaced as cross-phase theme T1. |
| P2 | Tests are hostless and compile only `Models` and `Support` | `DailyPlannerTests` sources | `project.yml:43-49` | Verified |
| P3 | No schema change is needed | `Block.plannedMinutes` and `actualMinutes` exist | `Models/Block.swift:23-26` | Verified |
| P4 | `plannedMinutes` is frozen once a block is done | `resize` and `move` require `isReschedulable`, which is open-only | `Models/Block.swift:96,101-114` | Verified |
| P5 | Finish requires every done row to be confirmed | `isComplete` needs a choice for every unlocked block; a done block without `.done(actual)` has none | `Models/Review.swift:109-111`; `ReviewView.swift:56,218` | Verified |
| P6 | `Store.now` is a DST day | 29 March 2026, the start of EU summer time | `DailyPlannerTests/DerivedStateTests.swift:10-11` | Verified |
| P7 | The history query is unbounded and already there | `@Query private var allBlocks` | `Views/PlanView.swift:30` | Verified (issue #11 tracks bounding it) |
| P8 | `ReviewDraft.init` and `DayReview.finish` write `actualMinutes` unclamped | prefill and `.done` write paths | `Models/Review.swift:88-93,152` | Verified |
| P9 | The capacity bar sums `plannedMinutes` the same way | `planned.reduce(0) { $0 + max($1, 0) }` | `Support/DayCapacity.swift:21` | Verified; note it clamps at 0, not to 1...1440 |
| P10 | An earlier day can still be waiting for review inside the window | PlanView always reviews the oldest unreviewed day | `Views/PlanView.swift:55-56`; `Models/DayReview.swift:24-40` | Unreachable from PlanView today (every earlier day is reviewed first), but harmless; keep the rule for the morning gate and tests. |
| P11 | The morning gate gets the summary for free | It will reuse `ReviewView` | TODOS.md:55 | Reasonable (not built yet) |

`unverified=0`.

### 0B. Existing code leverage

| Sub-problem | Existing code | Plan reuses it? |
|---|---|---|
| Which blocks belong to the day | `Block.review(on:from:)`, `Models/Review.swift:15` | Yes |
| Whether a row counts as done now | `ReviewView.isShownDone`, `ReviewView.swift:128-134` (private to the view) | **No: the plan re-derives it in `DaySummary`.** Two copies of one rule will drift (see E0) |
| The draft choice that applies to a block | `ReviewDraft.choice(for:)` | Yes |
| Clamping actual times | `ReviewChoice.clamped(_:)` | Yes |
| Clamping planned minutes | `max(plannedMinutes, 1)` in `Block.endMinute` | Yes (same rule, plus the 1440 cap) |
| Duration formatting | `Estimate.short` / `Estimate.spoken` | Yes (implied by the sketch; made explicit in E0's obligations) |
| Live updates | `ReviewSession` is `@Observable` | Yes |
| History | `PlanView.allBlocks` | Yes |

Reality rows:

REALITY: premise-table pass 11 premises with receipts, unverified=0 docs/plans/review-day-summary.md:1
REALITY: already-done pass no commits on origin/main since 2026-11-08 touch Review.swift/ReviewView.swift/PlanView.swift/ReviewStyle.swift; no DaySummary or EstimateAccuracy symbol on origin/main DailyPlanner/Models/Review.swift:1
REALITY: surface-check pass `xcodegen` (/opt/homebrew/bin) and `xcodebuild` exist; issue #11 carries the "Clamp actualMinutes on every path" item project.yml:1
REALITY: binding-decisions pass branch decision log is empty; plan's D1 (user, 2026-11-09) is honoured and not reopened docs/plans/review-day-summary.md:219
REALITY: numbers pass Int.max/1440 ≈ 6.4×10¹⁵ [measured: arithmetic]; ReviewView 624 lines [measured: wc -l]; 135/125 = 1.08 and (3+1)/2 = 2.0 [measured: arithmetic] DailyPlanner/Views/ReviewView.swift:624
REALITY: deferred-asks finding issue #11 items left out are listed with reasons in "NOT in scope"; item 1 (past-day done block can't be marked not-done) now feeds the new stats, so it is raised as E2 rather than silently left docs/plans/review-day-summary.md:28
REALITY: pr-count pass no .gstack/ship-policy.json, so the default is one PR; the plan is one slice docs/plans/review-day-summary.md:84

### 0C. Dream state

```
  CURRENT STATE                  THIS PLAN                       12-MONTH IDEAL
  Review records actual    --->  Review ends with the day's  --->  The factor feeds back into
  minutes; nothing reads         figures and a pooled 14-day       planning: Plan Tomorrow says
  them back; accuracy basis      factor, computed in Models,       "you usually take 1.3×", and
  undecided                      clamped, tested hostless          the numbers can be trusted
                                                                   (mistaken ticks fixable,
                                                                   untouched confirms visible)
```

The plan moves straight toward the ideal and blocks nothing: `EstimateAccuracy` is
a pure function any later screen can call.

### 0D. Alternatives

No new approach decision was needed. The approach (computed live, pooled
ratio of sums, Models-only arithmetic) is the highest-completeness option,
and D1 is settled.

### 0E. Mode

SELECTIVE EXPANSION, set by autoplan's CEO override (no question asked).
About 10 files, against the 15-file reduction threshold [estimated from the
plan's Files table].

### 0F/0G. Hold-scope checks and cherry-picks

Hold-scope checks: 10 files and 2 new types (`DaySummary`,
`EstimateAccuracy`). That is over the "8 files" complexity prompt, but 4 of
the 10 are tests, docs or previews, and each type has one job. No cut
proposed. Minimum change: Models arithmetic, one view section, the clamp
fix. Nothing deferrable without breaking the "Done when".

10x check: the 10x version tells you at planning time, not review time:
"you usually take 1.3×, so this 6h plan is closer to 8h". That needs the
pooled factor this plan builds, so it is a follow-on, not a rewrite.

Delight scan (30-minute touches):
1. Say "Took about the planned time" instead of "1.0×" (design phase owns the wording).
2. Order the summary as the result: Done, Time, Accuracy, 14 days (already planned).
3. The summary is one VoiceOver element per row (already planned).
4. Hide the 14-day row when it would repeat the day's figure (already planned).
5. A first-review state: when there is no history, explain nothing; just leave the row out (already planned).

Candidates (each auto-decided per the 6 principles; Taste items go to the final gate):

| # | Proposal | Effort | Risk | Decision | Principle | Reasoning |
|---|---|---|---|---|---|---|
| E0 | Move the done-row rule (`ReviewView.isShownDone`) into Models, used by both the rows and `DaySummary` | S | low | **ACCEPTED** (mechanical) | P4 DRY, P2 | The summary would otherwise copy a private view rule. Rows and summary disagreeing ("Done 3 of 5" while four rows show in Done) is the likeliest bug in this slice. In the blast radius, under 1 day, no new files. |
| E1 | Show the 14-day factor on Plan Tomorrow next to the capacity bar | M | medium | **DEFERRED** (proposed TODO, needs your approval at the gate) | P3 | Outside the blast radius (`PlanTomorrowView`, `CapacityBar`). It needs its own design. The spec keeps statistics to the review for v1. |
| E2 | Let a past day's done block be marked not done in review (#11 item 1), so a mistaken tick doesn't feed accuracy | S | medium | **DEFERRED, TASTE** (stays in #11) | P3 vs P2 | In the blast radius and small, but #11 files it under "Needs a UX decision". The summary works without it. Recommendation: keep it in #11. Alternative: fold it in, which adds a done-row control and a design decision to this slice. |
| E3 | Show how many confirmed times were left at the planned default | M | medium | **SKIPPED** | P5 | It can't be measured: a confirmed 1h on a 1h block may be a real answer, and telling them apart needs new draft state. T1 covers the bias as a watch item instead. |

### 0H. CEO plan

Saved to `~/.gstack/projects/LucaAlv-daily-planner/ceo-plans/2026-11-10-review-day-summary.md`;
the spec review outcome is recorded below.

<!-- autoplan-accepted:ceo -->
- E0: the rule "this block counts as done in this review" (draft `.done` → done; draft Tomorrow/Backlog/Drop → not done; no choice → stored `.done`, or open and in `markedDone`) moves out of `ReviewView` into Models, for example as a `ReviewDraft` method taking `markedDone`. `ReviewView`'s rows and `DaySummary` both call it, so the Done section and the Done count can't disagree. Verified by `DaySummaryTests` (Mark as Done counts only while the block is open; a draft choice overrides stored state both ways) plus an existing-behaviour check that `ReviewView` still sorts rows the same way (previews: Today, Re-review).
- E0's signature is fixed as `ReviewDraft.countsAsDone(_ block: Block, markedDone: Set<UUID>) -> Bool`. The existing-behaviour check is that every row still lands in the same section (Done / Not done / Already decided) in the Today and Re-review previews; row order is unchanged anyway.
- S1, planned-minutes clamp: each block's planned minutes are `min(max(plannedMinutes, 1), 1440)`, which replaces the plan's `max(plannedMinutes, 1)` (the "6 × 10¹⁵" overflow argument depends on that upper bound). Actual minutes are `ReviewChoice.clamped` (`5...1440`). Both `DaySummary` and `EstimateAccuracy.average` clamp per block before summing. Test: an `average` case with stored history holding `actualMinutes = Int.max`, `-5` and `plannedMinutes = 0` / `Int.max` gives the clamped pooled figure and doesn't trap.
- S2, capacity-bar wording: the constraint reads "plain sums, like the capacity bar (`DayCapacity`), but clamped differently: `DayCapacity` floors at 0 with no cap; the summary uses 1...1440". The "sums the same way" claim is dropped.
- S3, repair claim: #11's clamp repairs a corrupt stored `actualMinutes` only when that day is reviewed again (a block added after its review). A fully decided day never returns to review. The summary's own per-block clamp is what protects the figures. This replaces "repaired the next time a day is reviewed".
- S4, data-flow call: the 14-day call passes `current: summary.accuracySample`.
- S5, the 14-day hide rule lives in Models: `EstimateAccuracy.average` returns `EstimateAccuracy.Window?` (`ratio: Double`, `includesEarlierDays: Bool`) instead of `Double?`. It is nil when the pooled sample has no basis. The view hides the row when the result is nil or `includesEarlierDays` is false. Tests: only the reviewed day has data → `includesEarlierDays == false`; one earlier confirmed block → true; and coincidentally equal day and window ratios still show the row.
- S6, filtering: `DaySummary.init` and `average` apply the same filter as `Block.review(on:from:)`: blocks without a todo are skipped, and `DaySummary` takes the day's blocks after filtering them itself (it calls `Block.review(on: day, from: blocks)`), so passing all blocks is safe. Test: an `average` case where a done block with an actual time but no todo, inside the window, is ignored.
- S7, missing wording: the Time row with done blocks but none confirmed reads "0m of 2h planned · 2 to confirm". VoiceOver labels are needed for every row: "Done, 2 of 3 blocks"; "Time, 50 minutes of 2 hours 15 minutes planned, 1 to confirm" (built with `Estimate.spoken`); "Accuracy, tasks took 1.1 times the planned time"; "Last 14 days, 1.3 times". The design phase may refine the wording; these are the defaults.
- S8, ratio format: fixed one decimal, rounded half-up, with a "." separator regardless of locale (matching `Estimate.short`'s fixed English), via a Models helper `EstimateAccuracy.label(_ ratio: Double) -> String` that the view calls. Tests: 1.05 → "1.1", 0.96 → "1.0", 1.0 → "1.0", 12.34 → "12.3".
- S9, SPEC wording: `docs/SPEC.md:70` changes from "tasks took 1.3× your estimates" to the D1 wording ("took 1.3× the planned time"), added to the Files table with the TODOS edit.
- S10: the plan header's branch name (`worktree-review-day-summary`) is the plan's original branch. The implementation branch is chosen at implementation time. No change.
- S11: `DaySummaryTests` adds `plannedMinutes = Int.max` → 1440, plus a no-trap sum over several such blocks (alongside the existing `plannedMinutes = 0` → 1 case).
- S12: the preview with history passes every history day in `reviewedDaysAgo`, with each done block carrying an actual time, so `PlanView` opens on today rather than on a history day.
- S13: on a day with no done blocks, the summary shows Done, Time, and Last 14 days when earlier days in the window have confirmed blocks (S5's rule). Only the day's Accuracy row is hidden (D3). This replaces "shows only Done … and Time". Test: `average` for a reviewed day with no confirmed blocks and one earlier confirmed block returns a window with `includesEarlierDays == true`. Preview: the "no done blocks" day has history.
- S14: the morning gate (not in this slice) will have to pass `history:` too. `ReviewView` gains a required `history: [Block]` parameter, constructed today only at `PlanView.swift:60`. This replaces "gets the summary for free".
- S15: `EstimateAccuracy.label` computes `tenths = Int((ratio * 10).rounded(.toNearestOrAwayFromZero))` and formats it as `"\(tenths / 10).\(tenths % 10)"`. A ratio under 0.05 (tenths == 0) reads "<0.1". Test: 0.04 → "<0.1"; 0.05 → "0.1". The design phase may refine the wording.
- S16, singular wording: the Done row uses "block" when the day has one block and "blocks" otherwise. Some not done: "N of M blocks" ("0 of 1 block" on a one-block day). All done: "All M blocks" when M > 1, "1 of 1 block" when M == 1. VoiceOver: "Done, 2 of 3 blocks"; "Done, all 3 blocks"; "Done, 1 of 1 block". The design phase may refine the wording. Test: the label for (done 0, planned 1), (1, 1) and (3, 3).
- S17, spoken "<0.1": `EstimateAccuracy` exposes the spoken form beside the visible one. The VoiceOver default for a ratio under 0.05 is "less than 0.1 times" ("Accuracy, tasks took less than 0.1 times the planned time"; "Last 14 days, less than 0.1 times"). Test: the spoken form of 0.04 is "less than 0.1"; of 1.05 is "1.1".
- S18, Files table: `Models/Review.swift` also gains `ReviewDraft.countsAsDone` (E0), and `Views/ReviewView.swift` replaces `isShownDone` with a call to it. In `docs/TODOS.md`, item 3 ("Day summary: estimate accuracy for the day") is ticked with its quoted wording changed to the D1 wording ("took 1.3× the planned time"), matching S9's SPEC change.
- S19, Time-row variants, stated explicitly: no done blocks → "4h planned" (VoiceOver "Time, 4 hours planned"); every done block confirmed → "50m of 2h 15m planned"; some done blocks unconfirmed → "50m of 2h 15m planned · 1 to confirm", including "0m of 2h planned · 2 to confirm" when none is confirmed (S7).
- S20, preview setup: every history block has an outcome (done with `actualMinutes`, or moved, backlog or dropped) and none is open, because `DayReview.unreviewedDays` also returns any day with an undecided block (`DayReview.swift:39`, `.union(undecided)`). This completes S12.
- S21, earlier days in the window: earlier days contribute the stored `actualMinutes` of their `.done` blocks only; drafts of other days never count. This replaces "an earlier day still waiting for review contributes only the times confirmed so far". (`PlanView` always reviews the oldest unreviewed day, so no earlier day in the window is waiting anyway.)
- C1, honest limit of the figure: the plan states that accuracy measures only the deviation the user enters. A confirm left at the one-tap default records the planned time and reads 1.0×. Preview: a review day where every done block is confirmed at its default (Accuracy reads "Took 1.0× the planned time"), so the look of an all-default day is known.
- C2, reusable 14-day figure: `EstimateAccuracy.average` works with an empty `current` (`EstimateAccuracy.Sample()`), so a later Plan Tomorrow caller can use it with no draft. Test: empty `current` plus one earlier confirmed block returns a window with that block's ratio and `includesEarlierDays == true`.
- C3, done-only limit: next to D4/D5 the plan notes that accuracy is computed from done blocks only. A block that overran and went to Tomorrow or Backlog adds nothing, so a day of unfinished overruns can read near 1.0×. Later trend features must not treat the figure as covering unfinished work.
- C4, window start: if `Calendar.date(byAdding:)` returns nil for the window start, `average` returns nil (row hidden); no force unwrap.
- C5, empty day: a `DaySummary` for a day with no blocks (unreachable from `PlanView`, whose unreviewed days always have blocks) has `plannedCount == 0`, and the Summary section is not shown. Test: `DaySummary` for an empty day gives all-zero counts.
- All of the source plan's requirements stand unchanged except where S1–S9, S11–S21 and C1–C5 above replace or add specific wording: the Done/Time/Accuracy/14-day rows, clamping (#11), D1's wording, the tests listed under "Tests", the Files table, previews, and the "Done when" list.
<!-- /autoplan-accepted:ceo -->

Spec review loop outcome: three launches (the cap). Round 1 scored 7/10
with 14 issues (S1–S10); round 2 scored 8/10 with 5 issues (S11–S15);
round 3 scored 8/10 with 6 issues (S16–S21), no blocking defects, Scope and
Feasibility PASS. At the cap the round-3 fixes were checked against the
amended text rather than re-reviewed: issues verified: 6 of 6 (applied
edits, not a verdict). **Spec not re-verified** after S16–S21.

Scope-document approval (0H): auto-decided **A, approve these documents and
continue to 0I**. The working plan and the CEO scope summary agree on E0–E3,
S1–S21 and the deferred E1; this approves the document versions only, not
D2–D6 or any implementation.

### 0I. Temporal interrogation

```
  HOUR 1 (foundations):   ReviewDraft.choice(for:) (nil for locked blocks),
                          Block.review(on:from:) (todo filter, startOfDay match),
                          ReviewChoice.clamped, ReviewView.isShownDone; the
                          Store test helper (now = 29 Mar 2026, DST); xcodegen
                          after adding DaySummary.swift / ReviewSummary.swift.
  HOUR 2-3 (core logic):  countsAsDone first (E0), then DaySummary, then
                          EstimateAccuracy (ratio, Window, label, spoken).
                          Ambiguities already settled: clamps (S1), what counts
                          (table + E0), window = startOfDay(day − 13 days via
                          Calendar.date(byAdding:)) ... startOfDay(day), block
                          matched by startOfDay(block.day) as review(on:) does;
                          earlier days stored only (S21); label rounding (S15).
  HOUR 4-5 (integration): ReviewView gains required history: (one call site,
                          PlanView.swift:60); rows switch to countsAsDone; the
                          Summary section recomputes in body from session
                          state, so it updates per tap with no extra state.
                          Surprise to expect: previews open on a history day
                          unless every history block is decided (S20).
  HOUR 6+ (polish/tests): DST window test, singular wording (S16), spoken
                          forms (S7, S17), accessibility3 + Mac previews,
                          TODOS/SPEC/#11 edits (S9, S18).
```

Feasibility blockers: none. Pending choices: D2–D6 (final gate), E2 (taste,
final gate), the E1 TODO and theme T1 (final gate). Effort: human team about
1.5 days; CC + gstack about 1.5 hours.

### Step 0.5. CEO voices

- **Claude CEO subagent:** completed. It read the full snapshot
  (`INPUT: ceo 5d92b921…`, matching the snapshot hash).
- **Codex:** not installed, so the outside voice was unavailable and no
  outside process was started. The table's Consensus column is N/A.

Native findings and what happened to each:

| # | Finding (severity) | Disposition | Class |
|---|---|---|---|
| V1 | One-tap default records the plan, so the figure drifts to 1.0× (high). Same as P1 / T1 | Accepted the honest note plus an all-default preview (C1). The stronger rule ("show the Accuracy row only when a confirmed time differs from planned", or "N of M confirmed at planned time") goes to the final gate | C1 mechanical; rule is **Taste** |
| V2 | A block resized while in progress hides its overrun under D1-A (high). Checked: `resize` needs `isReschedulable` = `isOpen && !isAnytime` (`Block.swift:102,120`), and an in-progress block is open | Folded into V3. It is a limit of D1-A, which the user chose; it doesn't reopen D1 | Recorded |
| V3 | Deferring D1-C loses history for good: blocks created before a snapshot field have no first guess, and `Todo.estimateMinutes` is mutable (high). Proposed hedge: add optional `Block.estimateMinutes`, set by `Todo.plan`, copied by Tomorrow, and keep displaying A | **Asked at the final gate**, not auto-decided. It touches D1 and breaks the plan's "no schema change" constraint, and the task brief says D1 changes go to the user. Default if declined: record that C's history starts on the day C ships | Gate question |
| V4 | The figure shows after the day, where it can't change anything; the 10x version feeds Plan Tomorrow (medium) | Already E1 (deferred TODO). Accepted C2 so `average` works with no draft; the E1 TODO text now notes it should wait for V1/V3 so it doesn't amplify a 1.0× echo | C2 mechanical |
| V5 | "Last 14 days" shows from one small block (medium) | Minimum-sample rule (for example at least 3 confirmed blocks from earlier days) goes to the final gate. Recommendation: keep as written; the row says "Last 14 days" truthfully, and any threshold number is arbitrary | **Taste** |
| V6 | Accuracy counts done blocks only (survivorship) (medium) | Accepted as a note (C3) | Mechanical |
| V7 | 21 amendments on a four-row feature; fold them into the body (medium) | Accepted as an implementation task: after the final gate, fold all accepted obligations into the plan body once, so implementers read one text | Mechanical (P6) |
| V8 | Competitive risk is low; Sunsama and others already show planned vs actual (low) | No change | — |

```
CEO DUAL VOICES — CONSENSUS TABLE:
  Dimension                            Claude              Codex  Consensus
  1. Premises valid?                    mostly (P1 bias)    N/A    N/A
  2. Right problem to solve?            yes                 N/A    N/A
  3. Scope calibration correct?         yes                 N/A    N/A
  4. Alternatives sufficiently explored? no (D1-C as hedge) N/A    N/A
  5. Competitive/market risks covered?  yes (low)           N/A    N/A
  6. 6-month trajectory sound?          at risk (V3)        N/A    N/A
Outside voice unavailable (Codex not installed): Consensus N/A, never CONFIRMED.
Single-voice high findings flagged: V1, V3.
```

### Review sections

Current scope: mode SELECTIVE EXPANSION (autoplan override, audit #2).
Accepted: E0, S1–S21, C1–C5. Deferred: E1 (TODO pending the gate). Taste,
pending the gate: E2, V1's rule, V5. Asked at the gate: V3. Skipped: E3.
Open for the gate: D2–D6.

#### Section 1: Architecture

```
  PlanView ──@Query allBlocks──┬──► Block.review(on:) ──► ReviewView(day, blocks, history)
                               │                              │ ReviewSession (draft, markedDone)
                               │                              ▼
                               │              ReviewDraft.countsAsDone  ◄── rows (E0)
                               │                              │
                               │                              ▼
                               │              DaySummary(day, blocks, draft, markedDone)
                               └──────────────► EstimateAccuracy.average(…, history, current)
                                                              │
                                                              ▼
                                       ReviewSummarySection (formats; label/spoken from Models)
  New: DaySummary, EstimateAccuracy (+Sample, Window), countsAsDone, ReviewSummarySection.
  Unchanged: DayReview.finish write path except the clamp.
```

Data-flow paths for `DaySummary` and `average`:

```
  happy : blocks + draft ──► per-block clamp ──► sums ──► ratio ──► rows
  nil   : no confirmed done block ──► ratio nil ──► Accuracy hidden (D3)
          window start nil ──► average nil ──► row hidden (C4)
  empty : day with no blocks ──► plannedCount 0 ──► section hidden (C5)
          history empty ──► window from current only ──► includesEarlierDays false ──► row hidden
  error : corrupt/synced minutes ──► clamped 1...1440 / 5...1440 ──► no trap (S1)
```

No new state machine: `DaySummary` is a value recomputed from
`ReviewSession`, which already exists. New coupling: `ReviewView` takes
`history` (one call site), and `DaySummary` depends on `ReviewDraft`. Both are
justified, since the summary must reflect the draft. Scaling: `average` walks
the unbounded history once per body evaluation; see Section 7. There is no
network, account or server, so no auth boundary and no remote integration
point. Rollback is reverting the commit, with no schema change and no data
written by new code beyond the clamp. The plan adds no process artifact
(report or checklist) that nothing consumes. E0 fits cleanly: it removes a
view-private rule. No issues requiring a change.

#### Section 2: Error and rescue map

Swift here has no throwing calls; the failure classes are traps and wrong
values.

```
  METHOD/CODEPATH              | WHAT CAN GO WRONG                     | CLASS
  DaySummary.init              | corrupt planned/actual minutes        | Int overflow trap
                               | locked/unknown outcome                | wrong count
  EstimateAccuracy.ratio       | basis 0                               | division by zero / NaN
  EstimateAccuracy.average     | Calendar.date(byAdding:) returns nil  | force-unwrap trap
  EstimateAccuracy.label       | ratio inf/NaN or huge                 | Int(Double) trap
  ReviewDraft.init / finish    | stored actualMinutes out of range     | bad stored value

  CLASS              | RESCUED? | RESCUE ACTION                         | USER SEES
  overflow trap      | Y        | per-block clamp (S1)                  | normal figures
  wrong count        | Y        | "What counts" table, D4               | consistent counts
  division by zero   | Y        | ratio nil when basis 0                | row hidden
  force-unwrap trap  | Y        | C4: return nil                        | row hidden
  Int(Double) trap   | Y        | ratio ≤ 1440 (basis ≥ 1, actual ≤ 1440 per block), never NaN | normal label
  bad stored value   | Y        | ReviewChoice.clamped on prefill/finish (#11) | clamped time
```

Finding: C4 (nil window start), accepted. No catch-all handling is added.

#### Section 3: Security and threat model

Local SwiftData app with CloudKit sync and no new inputs: the summary reads
values the user already entered. The only untrusted input is synced or
corrupt numbers, handled by the clamps (S1, #11). No secrets, dependencies,
endpoints or injection surfaces. No issues found.

#### Section 4: Data flow and interaction edge cases

```
  INPUT (blocks, draft, markedDone) ─► VALIDATE (todo filter, day match) ─► TRANSFORM (clamp, sum)
       ─► PERSIST (none; finish unchanged) ─► OUTPUT (rows)
  shadow: nil todo → skipped (S6) · out-of-range → clamped · stale draft id for a deleted block →
          ignored (not in blocks) · sync adds a block mid-review → included on next render
```

There is no async ordering: everything runs on the main actor, with no
awaits between reading the draft and rendering.

| Interaction | Edge case | Handled? | How |
|---|---|---|---|
| Confirm / outcome taps | rapid taps | Yes | each tap mutates the draft; summary recomputes |
| Mark as Done | then outcome chosen | Yes | draft choice wins (E0 rule) |
| Navigate away mid-review | draft kept or lost | Yes | existing `ReviewSessions` behaviour, unchanged |
| Day list | zero blocks | Yes | C5 |
| Day list | 50+ blocks | Yes | sums are O(n) |
| Day list | changes from sync | Yes | `@Query` re-renders |
| Finish | double tap | Yes | existing finish guard, unchanged |

Finding: C5 (empty day), accepted.

#### Section 5: Code quality

New code follows `DayCapacity`'s pattern (pure `nonisolated` value, label
and spoken side by side). E0 removes the duplicated done rule. Naming:
`EstimateAccuracy` keeps the spec's term although the basis is planned
time. Kept, because the type is the spec's "estimate accuracy" feature and
the wording carries the D1 meaning. `DaySummary.init` branches over the
five "What counts" rows, at the complexity limit but table-driven. No
over-engineering: no protocols or generic stats layer. No issues requiring
a change.

#### Section 6: Tests

```
  NEW ITEM                         TYPE  HAPPY                 FAILURE / EDGE
  countsAsDone (E0)                unit  draft .done → done    markedDone on closed block ignored
  DaySummary counts                unit  mixed day             locked, anytime, no todo, empty day (C5)
  DaySummary clamps                unit  normal minutes        0, Int.max, -5 (S1, S11)
  ratio                            unit  135/125               empty sample → nil
  average window                   unit  −13 in, −14 out       DST span, nil start (C4, no direct test)
  average sources                  unit  current for day       stored-only earlier days (S21), no todo (S6)
  average reuse (C2)               unit  empty current         —
  Window.includesEarlierDays (S5)  unit  earlier block → true  day-only → false
  label / spoken (S8, S15–S17)     unit  1.05 → "1.1"          0.04 → "<0.1" / "less than 0.1"
  Done/Time wording (S16, S19)     unit or preview             singular, no done, pending
  prefill / finish clamp (#11)     unit  in range              Int.max, -5
  Summary section render           preview  mixed day          no done, no history, all-default (C1)
```

Assertions: each test names an exact value (counts, minutes, labels), not a
lower bound. `no_claim` for the model tests: on-screen layout and
VoiceOver reading order (previews and manual checks stand in). C4's nil
branch has no direct test, because `Calendar.current` never returns nil for
a 13-day offset in practice; the code path is a guard. Friday-2am test: a
DST-spanning window with clamped corrupt history. Hostile test: a Mark as
Done block later dropped by another day's cascade (locked, counts as
planned). No flakiness: `Store.now` is fixed. Pyramid: all unit plus
previews. No gaps beyond what C1–C5 add.

#### Section 7: Performance

`average` and `DaySummary` walk the block array on each `ReviewView` body
evaluation, which happens on each tap. History grows by roughly 5–10 blocks
a day, about 3,500 a year, so each pass is microseconds. No SwiftData query is
added (P7). The unbounded `@Query` is already tracked in #11. No issues
found; watch item only.

#### Section 8: Observability

A personal app with no logging or analytics stack. Every figure is a pure
function of stored blocks and the draft, so a reported bug can be reproduced
from a store snapshot in a unit test, which is the debuggability this repo
uses elsewhere. No dashboards or alerts apply. No issues found.

#### Section 9: Deployment and rollout

No migration (no schema change), no feature flag, and no server. CloudKit
sync means old and new app versions can share a store. The new code only
reads and clamps on write, so there is no mixed-version hazard. Rollback:
revert the commit. Post-ship check: the running-app step in Verification.
No risks flagged. If V3's field is approved at the gate, it is an additive
optional CloudKit field, still safe for mixed versions.

#### Section 10: Long-term trajectory

Debt: the amendment layering (V7, folded after the gate). Reversibility
5/5 as planned, or 4/5 if V3's field is added (an optional field can be ignored but
not removed from a CloudKit schema). Next: E1 (factor on Plan Tomorrow), which
C2 keeps open. Retrospective on cherry-picks: E0 was right. V1–V3 show that
trust in the numbers matters more than presentation, which raises the stakes
of E2 (fixing a mistaken tick) and V3. Both are at the gate.

#### Section 11: Design and UX

UI scope is present. Reading order: rows that need action first, then the
summary as the result (D2-A). State coverage:

| Feature | Loading | Empty | Error | Success | Partial |
|---|---|---|---|---|---|
| Summary section | n/a (sync, local) | no blocks → hidden (C5); no history → no 14-day row | n/a (clamped) | all rows | pending confirms → "· N to confirm" |

```
  open review ─► rows (Done / Not done / Decided) ─► Summary updates per tap
       └─► confirm last time ─► Finish enabled ─► Finish ─► next day's review (14-day includes this day)
```

The plan avoids generic dashboard patterns (no colour judgement, no
charts). DESIGN.md doesn't exist yet; `ReviewStyle` is the reference.
Accessibility: VoiceOver labels per row (S7, S17), and `LabeledContent`
stacks at accessibility sizes. Phase 2 (`/plan-design-review` via autoplan)
reviews this in depth.

### Required outputs (CEO)

**NOT in scope**
- Deferred: E1, the 14-day factor on Plan Tomorrow (TODO pending gate approval; should wait for V1/V3).
- Deferred, taste: E2, marking a past day's done block not done (stays in #11).
- Rejected: E3, counting untouched confirms (not measurable without new draft state).
- Not in this slice per the plan: morning gate, statistics screen, other #11 items.

**What already exists:** see 0B. Reused: `Block.review(on:from:)`,
`ReviewDraft.choice(for:)`, `ReviewChoice.clamped`, `Estimate.short/spoken`,
`ReviewSession`, `PlanView.allBlocks`. Moved and reused: `isShownDone` →
`countsAsDone` (E0).

**Dream state delta:** after this slice the review reads its numbers back,
with a pooled factor any screen can call (C2). Still missing for the 12-month
ideal: the factor in planning (E1), trustworthy confirms (V1's rule, E2), and
first-guess history (V3).

**Error and rescue registry:** the Section 2 table, 6 rows, 0 gaps.

**Failure modes registry**

```
  CODEPATH          | FAILURE MODE              | RESCUED? | TEST? | USER SEES?        | LOGGED?
  DaySummary.init   | overflow on corrupt data  | Y        | Y     | normal figures    | n/a
  DaySummary.init   | rows/summary disagree     | Y (E0)   | Y     | consistent        | n/a
  ratio             | basis 0                   | Y        | Y     | row hidden        | n/a
  average           | nil window start          | Y (C4)   | N     | row hidden        | n/a
  label             | Int(Double) trap          | Y        | Y     | normal label      | n/a
  prefill/finish    | out-of-range stored value | Y (#11)  | Y     | clamped time      | n/a
  accuracy meaning  | 1.0× from default confirms| partial (C1 note) | preview | plausible but biased figure | n/a
```

0 critical gaps. The biased-figure row isn't silent (C1 states it), and its
stronger fixes are at the gate.

**Implementation tasks (CEO)**

- [ ] **T1 (P1, human: ~2h / CC: ~15min)** — Models — Add `ReviewDraft.countsAsDone` and switch `ReviewView` rows to it
  - Surfaced by: 0B / E0
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlanner/Views/ReviewView.swift`, `DailyPlannerTests/DaySummaryTests.swift`
  - Verify: `xcodebuild test`; Today and Re-review previews keep every row in its section
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Models — Guard the window start and the empty day (C4, C5) and allow an empty `current` (C2)
  - Surfaced by: Sections 2 and 4; V4
  - Files: `DailyPlanner/Models/DaySummary.swift`, `DailyPlannerTests/DaySummaryTests.swift`
  - Verify: empty-day and empty-current tests pass
- [ ] **T3 (P2, human: ~30min / CC: ~5min)** — Previews — Add the all-default review day (C1)
  - Surfaced by: V1
  - Files: `DailyPlanner/Views/PlanView.swift`
  - Verify: the preview shows "Took 1.0× the planned time"
- [ ] **T4 (P2, human: ~30min / CC: ~10min)** — Docs — Fold the accepted obligations into the plan body after the final gate (V7)
  - Surfaced by: V7
  - Files: `docs/plans/review-day-summary.md`
  - Verify: the plan body states every accepted requirement with no "replaces" references

**Completion summary (CEO)**

```
  +====================================================================+
  |            MEGA PLAN REVIEW — COMPLETION SUMMARY                   |
  +====================================================================+
  | Mode selected        | SELECTIVE EXPANSION (autoplan override)     |
  | System Audit         | stable Review code; isShownDone view-only;  |
  |                      | #11 overlaps; no prior learnings            |
  | Step 0               | E0 accepted, E1 deferred, E2 taste, E3 skip;|
  |                      | spec loop 3 rounds, S1–S21                  |
  | Section 1  (Arch)    | 0 issues found                              |
  | Section 2  (Errors)  | 6 error paths mapped, 0 GAPS (C4 added)     |
  | Section 3  (Security)| 0 issues found, 0 High severity             |
  | Section 4  (Data/UX) | 7 edge cases mapped, 0 unhandled (C5 added) |
  | Section 5  (Quality) | 0 issues found                              |
  | Section 6  (Tests)   | Diagram produced, 0 gaps                    |
  | Section 7  (Perf)    | 0 issues found (1 watch item, #11)          |
  | Section 8  (Observ)  | 0 gaps found                                |
  | Section 9  (Deploy)  | 0 risks flagged                             |
  | Section 10 (Future)  | Reversibility: 5/5, debt items: 1 (V7)      |
  | Section 11 (Design)  | 0 issues (deep review in Phase 2)           |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (4 items)                           |
  | What already exists  | written                                     |
  | Dream state delta    | written                                     |
  | Error/rescue registry| 6 rows, 0 CRITICAL GAPS                     |
  | Failure modes        | 7 total, 0 CRITICAL GAPS                    |
  | TODOS.md updates     | 1 item proposed (E1, at the gate)           |
  | Scope proposals      | 4 proposed, 1 accepted (EXP + SEL)          |
  | CEO plan             | written                                     |
  | Outside voice        | codex: unavailable (not installed)          |
  | Lake Score           | N/A (no coverage-scored questions)          |
  | Diagrams produced    | 5 (architecture, data flow, error map,      |
  |                      | data-flow shadow paths, user flow)          |
  | Stale diagrams found | 0 (the plan's own data-flow diagram gets S4)|
  | Unresolved decisions | 6 (D2–D6 at the gate; V3 asked at the gate) |
  | Reality rows         | 7/7 rows (PLAN_REALITY), 0 unverified       |
  +====================================================================+
```

Approval readiness: PASS for E0 (audit #3), S1–S21 (#7–#9), C1–C5 (#11),
and the 0H documents (#10). E1, E2, V1's rule, V5 and V3 are pending the gate and kept
out of accepted work.

## Phase 2: Design review

### Step 0. Design scope

- **Initial rating: 6/10.** The model side is exact (counts, clamps, labels,
  hide rules, VoiceOver strings). What's missing: the moment the user
  actually sees the result, what the Time row means to a person, and
  any visual treatment. A 10 here would name the payoff moment, give each row a
  wording that can't be misread, state fonts and emphasis in `ReviewStyle`
  terms, and preview the narrow, sparse and below-1.0 cases.
- **DESIGN.md:** none (TODOS tracks it; five view files point at it "until
  it exists"). Calibrated against `ReviewStyle.swift` and `TimelineStyle`
  instead.
- **Existing patterns to reuse:** `ReviewStyle` (fonts like
  `Font.caption.monospacedDigit()`, no colour judgement except amber for
  missed rows), the Finish bar in `safeAreaInset` with "N left"
  (`ReviewView.swift:62,201-219`), `.insetGrouped` / `.inset` list styles
  (`ReviewView.swift:84-86`), `Estimate.short` / `spoken`.
- **Focus areas:** all seven (autoplan override, no question).
- **Mockups:** not generated. The designer binary is installed, but autoplan
  defines this phase's Step 0.5 as the reviewer pass. A comparison board would
  need you to pick a variant mid-run, which autoplan rules out, so the
  review is text-only (audit #17).

### Step 0.5. Design voices

- **Claude design subagent:** completed. It read the full snapshot
  (`INPUT: design d5cdcb25…`, matching the snapshot hash) and checked
  `ReviewView.swift`. It found 3 high and 10 medium issues and no critical
  ones.
- **Codex:** not installed, so the outside voice was unavailable.

```
DESIGN OUTSIDE VOICES — LITMUS SCORECARD:
  Check                                    Claude        Codex  Consensus
  1. Brand unmistakable in first screen?   n/a (a list section inside an existing screen)  N/A  N/A
  2. One strong visual anchor?             NO until DS4 (Accuracy has no emphasis)         N/A  N/A
  3. Scannable by headlines only?          YES (four labelled rows)                        N/A  N/A
  4. Each section has one job?             YES                                             N/A  N/A
  5. Cards actually necessary?             YES, none used                                  N/A  N/A
  6. Motion improves hierarchy?            NOT SPEC'D until DS9                            N/A  N/A
  7. Premium without decorative shadows?   YES (system List)                               N/A  N/A
  Hard rejections triggered:               none                                            N/A  N/A
Outside voice unavailable: Consensus N/A, never CONFIRMED.
```

### Passes

Classifier: OPERATE (app UI), so the App UI rules apply.

**Pass 1, information architecture: 6 → 8.** Reading order is: rows that
need action, then Summary, then Finish (D2-A). Issues:
- **H1, the payoff can be skipped.** On an iPhone with 5 or more blocks the
  Summary is below the fold. Finish is always visible, and `onFinished`
  moves on at once, so the completed summary may never be seen.
  Auto-fixed as a structural gap (P5, P1): **DS1**, a digest in the Finish
  bar once nothing is left. Auto-scrolling was rejected because it moves
  the list under the user's thumb.
- **M2, no emphasis.** Accuracy is the only new figure, but all four rows
  have equal weight. Fixed by DS4.

```
  ┌ header: Yesterday · 29 October          1 of 2 ┐
  │ DONE rows          (act: confirm times)        │
  │ NOT DONE rows      (act: pick outcomes)        │
  │ ALREADY DECIDED    (read only)                 │
  │ SUMMARY            (result; Accuracy emphasised)│
  └ Finish bar: "N left" → "3 of 4 done · 1.1×"  [Finish] ┘
```

Remaining gap: on a long day the summary is still below the fold, but
the digest carries the headline.

**Pass 2, interaction states: 6 → 8.**

| Feature | Loading | Empty | Error | Success | Partial |
|---|---|---|---|---|---|
| Summary section | none (local, synchronous) | no blocks: hidden (C5); no done blocks: Done "0 of 4 blocks", Time "4h planned", 14-day row if earlier data (S13, S19) | none (clamped values; Finish errors already alert) | all rows, Accuracy and 14-day per hide rules | "50m done · 2h 15m planned" with a second line "1 time to confirm" (DS2, DS3) |
| Finish-bar digest | none | hidden while rows remain ("N left" as today) | none | "3 of 4 done · 1.1×" (DS1) | n/a: shown only when nothing is left |

Issues:
- **H2.** Unconfirmed rows show a prefilled time that the summary ignores,
  and "0m of 2h planned" greets the common case. Fixed by DS2.
- **M3.** "N left" and "N to confirm" count different things. DS2 words
  it "N time(s) to confirm", so the two are clearly different counts.
- **M5.** In the Today review, "Later today" blocks count as planned and
  not done. Documented as DS5; no special treatment.
- **M4, sparse 14-day data.** It joins CEO V5 as cross-phase theme T2 and
  goes to the final gate (see Unresolved below).

**Pass 3, journey and emotional arc: 5 → 8.**

| Step | User does | User feels | Plan specifies? |
|---|---|---|---|
| 1 | Opens the evening review | "What did today look like?" | Header, rows (existing) |
| 2 | Sees Summary before confirming | Before DS2: "0m? I did two things" (deflated) | DS2: "2h planned · 2 times to confirm" |
| 3 | Confirms times | Watches the figures fill in | Live recompute; DS9 numeric transition |
| 4 | Decides not-done rows | "Did I underplan?" | Time row no longer reads as a score (H3, DS2) |
| 5 | Last row decided | "Done, what's the verdict?" | DS1 digest beside Finish |
| 6 | Finish | Closure, next day or Plan Tomorrow | Existing |

- **H3.** "X of Y" reads as a progress score, although actual and planned
  aren't like-for-like. Fixed by DS2 ("done · planned").
- **M6.** The Goal says "whether estimates are improving", but the UI shows
  two bare ratios. Fixed by DS6, which rewords the Goal sentence; no
  comparison sentence is added.
- **M7.** Wording at the edges ("Took 0.8×", "Took 1.0×" on an all-default
  day). The D1 wording is your decision, so it is not changed: percentage
  phrasing would reopen D1's wording. A below-1.0 preview is added (DS7) so
  the look is known. 5-second: one emphasised ratio. 5-minute: the figures
  fill in as times are confirmed. 5-year: the 14-day row, whose meaning
  depends on honest confirms (T1).

**Pass 4, AI slop risk: 8 → 8.** OPERATE surface: a plain List section
with `LabeledContent` rows, no cards, no icons, no gradients and no colour
judgement. There are no hard rejections. The App UI rules are met: calm
hierarchy, utility language ("Done", "Time", "Accuracy"), minimal chrome.
Generic label risk: the "Summary" header. Kept, because it states what the
area is (App UI rule). No issues requiring a change.

**Pass 5, design system alignment: 5 → 7.** No DESIGN.md exists. M1: the
plan named `ReviewStyle` for "fonts/spacing" without values. Fixed by
DS4, which uses `ReviewStyle`'s existing vocabulary. Remaining gap: DESIGN.md
itself (an existing TODO, not this slice), so this pass stays below 8.

**Pass 6, responsive and accessibility: 7 → 9.**
- **M8.** The long Time value truncates at iPhone SE or mini widths. Fixed
  by DS3 (second line) and DS7 (SE-width preview).
- **M9.** "1.3×" has no referent. Fixed by DS8.
- **Animation.** Row insertion and value changes are unspecified. Fixed by
  DS9, with Reduce Motion respected.

VoiceOver: one element per row (S7, S17, DS8), and the digest is the
Finish button's `accessibilityValue` (DS1). Touch targets: no new
controls. Mac: `.inset` list style, plus a one-block-day Mac preview (DS7).

**Pass 7, unresolved design decisions.**

| Decision needed | If deferred, what happens |
|---|---|
| T2: sparse 14-day data, span label ("Last 3 days") or minimum sample (CEO V5) | One small block shows as an established "Last 14 days" average |
| D2: placement (open for the gate; DS1 assumes D2-A) | If D2 changes to top or sheet, DS1's digest needs revisiting |
| Percentage wording below 1.0 | Not proposed: it would reopen D1's wording. Raise only if you want it |

Resolved in this phase: 9 (DS1–DS9). Deferred to the gate: 1 (T2, with V5).

<!-- autoplan-accepted:design -->
- DS1, Finish-bar digest (with D2-A): when `remaining == 0`, the Finish bar shows a one-line digest where "N left" sits today, for example "3 of 4 done · 1.1×" (Done count, then the day's ratio when Accuracy is shown; just "3 of 4 done" when it is hidden). Footnote size, secondary colour, `monospacedDigit`. It is also the Finish button's `accessibilityValue` ("3 of 4 done, tasks took 1.1 times the planned time"). The string comes from a Models helper, so it is unit-tested hostless. Tests: digest with and without a ratio; singular day ("1 of 1 block done").
- DS2, Time row wording, replacing the "X of Y planned" forms in S7 and S19: no done blocks → "4h planned"; done blocks, none confirmed → "2h planned" with "2 times to confirm"; some or all confirmed → "50m done · 2h 15m planned", with "1 time to confirm" when any are pending. "time"/"times" follows the count. VoiceOver: "Time, 50 minutes done, 2 hours 15 minutes planned, 1 time to confirm". The "N time(s) to confirm" wording keeps it visibly different from the Finish bar's "N left". Tests: the four variants, singular and plural.
- DS3, the "N time(s) to confirm" part is a second line under the Time value (caption, secondary), so the value fits at iPhone SE width at default Dynamic Type.
- DS4, visual treatment in `ReviewStyle`: section header "Summary"; row labels `.body`; values `.body.monospacedDigit()` in `.secondary`; the Accuracy value in `.primary` with `.weight(.medium)`, the one emphasised figure. No colour judgement anywhere (no red, green or amber).
- DS5, Today review: blocks shown as "Later today" count as planned and not done, like any open block. The summary does not treat them specially, and the plan states this.
- DS6, the Goal's phrase "whether estimates are improving" is read as "how the day's accuracy compares with the 14-day figure". No comparison sentence is added.
- DS7, previews added to Verification: a day with a ratio below 1.0 ("Took 0.8× the planned time"); iPhone SE width; a one-block day on Mac; a day with a D4 cascade-dropped block (shows in Already decided and counts in "of M").
- DS8, 14-day referent: the value reads "1.3× on average"; VoiceOver "Last 14 days, tasks took 1.3 times the planned time on average" ("less than 0.1 times" per S17).
- DS9, motion: the Accuracy and 14-day rows appear and disappear with the List's default row animation; values use `.contentTransition(.numericText())` (iOS 17 / macOS 14, inside the macOS 15 target). With Reduce Motion on, no numeric transition.
- DS10, span label for sparse history (gate d5b, user via `rec`, 2026-11-10): while the pooled data covers fewer than 14 days, the 14-day row's label names the real span. `EstimateAccuracy.Window` gains `daysCovered: Int`, the calendar days from the earliest day with a confirmed sample in the window through the reviewed day, inclusive, counted with `Calendar.date(byAdding:)` / `dateComponents([.day], …)` (DST-safe). For this, the earlier-days sample records the earliest day it pooled (`Sample.firstDay: Date?`, nil for the reviewed day's own sample). Label: "Last N days" when `daysCovered < 14`, else "Last 14 days" (`SummaryText.window`); VoiceOver "Last 3 days, tasks took 1.3 times the planned time on average". The hide rules (S5, EN1) are unchanged. Tests: earliest earlier data two days back → `daysCovered == 3` and "Last 3 days"; earliest at day −13 → 14 and "Last 14 days"; a span across the DST change counts calendar days; a single earlier day one day back → "Last 2 days".
- DS11, Summary footer (rerun finding 1, option b): a one-line section footer under Summary reads "Based on the times you confirmed above." (caption, secondary), so a 1.0× from untouched defaults is read for what it is (T1, C1). DS4's emphasis on the Accuracy value stays.
- DS12, "to confirm" wording (rerun finding 3), replacing DS2's "N time(s) to confirm": the Time row's detail line reads "N still to confirm" (no "time"/"times", so it can't clash with "1.1 times"); VoiceOver "Time, 50 minutes done, 2 hours 15 minutes planned, 1 still to confirm". Tests follow.
- DS13, Finish-bar digest fit (rerun finding 4), refining DS1: the digest uses `ViewThatFits` in this order: "3 of 4 done · 1.1× planned", then "3 of 4 done", then nothing. Each candidate has `.lineLimit(1)`, and the Finish button never truncates. The ratio carries its referent ("× planned"). Previews: the bar with `remaining == 0` at iPhone SE width and at accessibility3.
- DS14, Today review with blocks still to come (rerun finding 5), refining DS5: when any row is "Later today", the Done row gets a detail line "N later today" (caption, secondary, same `Line.detail` slot as DS3); VoiceOver appends ", N later today". Counts are unchanged. Test: `SummaryText.done` with later-today blocks gives the detail.
- DS15, Mac row layout (rerun finding 8): each Summary row puts the label leading and the value trailing. `LabeledContent` is used only if the Mac preview shows trailing values inside `List(.inset)`; otherwise an `HStack` with a `Spacer`. Two-line values use a `VStack(alignment: .trailing)`. DS7 adds "Mac, Summary rows aligned".
- DS16, below the fold (rerun finding 9): stated explicitly. The Finish-bar digest is the guaranteed touchpoint; the Summary section, including the 14-day row, is for when you scroll. No auto-scroll, and the 14-day figure is not added to the digest.
- DS17, VoiceOver subject (rerun finding 10): spoken Accuracy and 14-day labels drop "tasks", matching the visible text: "Accuracy, took 1.1 times the planned time"; "Last 14 days, took 1.3 times the planned time on average". This replaces the "tasks took" forms in S7, S17, DS1 and DS8.
- DS18, more previews (rerun finding 11), added to DS7: a re-review mixing already-decided blocks with a newly added one; the digest on a day with no done blocks ("0 of 4 done"); and the moment the Accuracy row first appears (to judge DS9's insertion with the Finish bar inset).
<!-- /autoplan-accepted:design -->

**NOT in scope (design):** mockups (not generated, see Step 0); DESIGN.md
(existing TODO); percentage wording (would reopen D1); a comparison sentence
between the day and the 14-day figure (DS6 chose not to add one).

**What already exists:** `ReviewStyle` fonts and glyph vocabulary, the
Finish bar, list styles, `Estimate.short/spoken`, and `TimelineStyle` colours.
All reused.

**TODOS.md updates (design):** none proposed. DESIGN.md is already a TODO.

**Implementation tasks (design)**

- [ ] **T1 (P1, human: ~2h / CC: ~15min)** — Views — Summary section with DS2–DS4, DS8, DS9 wording and style
  - Surfaced by: Passes 2, 3, 5, 6 (H2, H3, M1, M8, M9)
  - Files: `DailyPlanner/Views/ReviewSummary.swift`, `DailyPlanner/Views/ReviewStyle.swift`, `DailyPlanner/Models/DaySummary.swift`
  - Verify: wording tests pass; previews at iPhone SE, accessibility3, Mac
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Views — Finish-bar digest (DS1)
  - Surfaced by: Pass 1 (H1)
  - Files: `DailyPlanner/Views/ReviewView.swift`, `DailyPlanner/Models/DaySummary.swift`
  - Verify: digest tests; preview with every row decided shows the digest
- [ ] **T3 (P2, human: ~1h / CC: ~10min)** — Previews — Below-1.0, SE width, one-block Mac, cascade-dropped (DS7)
  - Surfaced by: Passes 3 and 6 (M7, M8)
  - Files: `DailyPlanner/Views/PlanView.swift`
  - Verify: previews render

**Design review completion summary**

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope: Summary section,    |
  |                      | Finish bar, previews                        |
  | Step 0               | 6/10 initial; all 7 dimensions              |
  | Pass 1  (Info Arch)  | 6/10 → 8/10 after fixes                     |
  | Pass 2  (States)     | 6/10 → 8/10 after fixes                     |
  | Pass 3  (Journey)    | 5/10 → 8/10 after fixes                     |
  | Pass 4  (AI Slop)    | 8/10 → 8/10 after fixes                     |
  | Pass 5  (Design Sys) | 5/10 → 7/10 after fixes                     |
  | Pass 6  (Responsive) | 7/10 → 9/10 after fixes                     |
  | Pass 7  (Decisions)  | 9 resolved, 1 deferred (T2, to the gate)    |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (4 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 0 items proposed                            |
  | Approved Mockups     | 0 generated, 0 approved                     |
  | Decisions made       | 9 added to plan (auto-decided)              |
  | Decisions deferred   | 1 (T2)                                      |
  | Overall design score | 5/10 → 7/10 (lowest pass; Pass 5 needs DESIGN.md) |
  +====================================================================+
```

Unresolved (design): T2, sparse 14-day data, at the final gate.

### Design rerun after the gate (2026-11-10)

You answered the gate with `rec`, which applied d5b (span label, DS10) and,
through p1b, required a rerun of the affected phases. The design methodology
was unchanged (same file and hash) and had been loaded earlier in this
session, so only the phase driver was re-read.

- **Claude design subagent:** completed (`INPUT: design c4868f8b…`, matching the snapshot). It found 4 high and 7 medium issues, none critical.
- **Codex:** unavailable (not installed).

| # | Finding | Disposition |
|---|---|---|
| 1 | Emphasised Accuracy will mostly read 1.0× | Accepted, option b: footer (DS11). Option a (drop emphasis) not taken; DS4 stands |
| 2 | Rename "Accuracy", parallel "1.1× planned" values | **Rejected**: changes the D1 wording you chose ("Took 1.1× the planned time"). The SE-width check of the Accuracy row is kept (DS18 previews, DS15 layout) |
| 3 | "N times to confirm" is ambiguous | Accepted: "N still to confirm" (DS12) |
| 4 | Digest overflow on narrow screens | Accepted: `ViewThatFits` fallback, "× planned" referent (DS13) |
| 5 | Today review reads low while blocks are still to come | Accepted: "N later today" detail (DS14) |
| 6 | Minimum sample before showing an average | **Rejected**: this is gate option d5c, which you declined in favour of d5b |
| 7 | Time row mixes bases | No change: DS2's wording was settled; the DS11 footer and the Accuracy row carry the like-for-like figure |
| 8 | Mac `LabeledContent` alignment assumed | Accepted (DS15) |
| 9 | 14-day row below the fold | Accepted as an explicit statement (DS16) |
| 10 | "tasks" vs "blocks" in VoiceOver | Accepted: drop the subject (DS17) |
| 11 | Missing previews | Accepted (DS18) |

Scores after the rerun: Pass 1 8, Pass 2 8, Pass 3 8, Pass 4 8, Pass 5 7
(DESIGN.md still missing), Pass 6 9. Overall 7/10, unchanged. No new decision
for you. The two rejections keep your gate answers and D1.

## Phase 2.5: DX review

Mode: DX POLISH (autoplan override). This phase runs because the scope rerun
counted 2 developer-facing terms. The plan has no CLI, HTTP API or SDK.
Its developer surface is the new in-process Models API (`DaySummary`,
`EstimateAccuracy`, `countsAsDone`), which later code will call (the morning
gate, S14; Plan Tomorrow, C2), plus building, testing and previewing the
change. Product type: internal Swift library inside an app (closest gstack
type: Library). Persona, target and vehicle were auto-decided (P6, P5).

### Step 0. DX investigation

```
TARGET DEVELOPER PERSONA
========================
Who:       The repo's maintainer, and the AI coding agent (Claude Code) that implements
           these plans from the plan text alone
Context:   Picking up this plan to build it, or later calling DaySummary /
           EstimateAccuracy from the morning gate or Plan Tomorrow
Tolerance: One build-and-test loop; an agent can't ask follow-up questions and retries literally
Expects:   Exact commands, fixed signatures, hostless tests for every string, no
           contradictions between the plan body and its amendments
```

**Empathy narrative (agent's view, from the plan and repo).** I open the
plan and read the Design section: `average` returns `Double?`, and the Time
row says "50m of 2h 15m planned". Then I reach about 40 amendments at the
end, which replace the return type (S5), the call (S4) and the Time wording
twice (S7/S19, then DS2). I have to merge them in my head, and the body still
shows the old values. Verification says "`xcodebuild test` for macOS" with
no scheme or destination. I find the full command in `plan-tomorrow.md`, not
here. Several amendments say "a Models helper" for strings without naming
it, so I might put the wording in the view, where the hostless tests can't reach it.
`Store.block` has no `actualMinutes:` parameter, so I'd have to extend it
without being told. If a clamp fires in `finish`, the corrupt value is
overwritten and nothing records what it was. (Observed: the plan text and
the files cited. Predicted: where I'd go wrong.)

**Benchmark.** There are no external peers for an in-app module. I compared
against this repo's own earlier plans, the onboarding the persona actually
uses. No web search was run (none applies).

| Tool | Start → result | Time + evidence type | DX choice | Source |
|---|---|---|---|---|
| plan-tomorrow plan | checkout → green macOS tests | ~3 min, estimated (warm build) | exact copy-paste commands | `docs/plans/plan-tomorrow.md:944`, `today-block-drag.md:173-178` |
| this plan, before review | checkout → green macOS tests | ~5 min, estimated (command reconstructed from older plans) | prose only | Verification step 1 |

TTHW clock: from a fresh worktree to seeing `DaySummaryTests` pass on macOS.
Target, auto-decided: **Competitive (2–5 min)**. A cold Xcode build sets
the floor, so Champion isn't reachable for a native app.

**Magical moment:** one copy-paste command runs `xcodegen generate` and the
macOS tests and shows the new suite green. The vehicle is the exact
commands in Verification (DX1), which use existing tooling only.

**Developer journey**

| Stage | Developer does | Friction points | Status |
|---|---|---|---|
| 1. Discover | reads the plan | ~40 amendments contradict the body (code sketch, diagram, screen sketch, Clamping, Files table) | deferred to T4 fold after the gate (V7) |
| 2. Install | `xcodegen generate` | forgetting it gives "cannot find 'DaySummary' in scope" | fixed (DX1) |
| 3. Hello world | runs the macOS tests | no exact command in this plan | fixed (DX1) |
| 4. Real usage | writes `DaySummaryTests` and previews | `Store.block` lacks `actualMinutes:`; preview history trap (S12/S20) | fixed (DX2, DX9) |
| 5. Debug | chases a "24.0×" figure | clamp repair in `finish` erases the evidence; nil window looks like no data | fixed (DX6, DX7) |
| 6. Upgrade | morning gate adds `history:` | one call site; required parameter forces the choice (S14) | ok |

```
FIRST-TIME DEVELOPER REPORT
Persona: AI coding agent implementing this plan
T+0:00  Reads Design; codes `average -> Double?` from the sketch.
T+0:30  Hits S5 at the end of the file; reworks to `Window?`. Confused: which Time wording is current?
T+1:00  Picks S19's "50m of 2h 15m planned"; misses DS2 further down.   → addressed by T4 fold (gate)
T+2:00  Writes the Time string in ReviewSummarySection; wording tests can't compile hostless. → DX3
T+3:00  Needs done blocks with actual times in tests; extends Store ad hoc. → DX9
```

### Step 0.5. DX voices

- **Claude DX subagent:** completed. It read the full snapshot
  (`INPUT: dx 431b293a…`, matching the snapshot hash) and checked the
  cited files. It found 1 critical, 5 high and 9 medium issues.
- **Codex:** not installed, so the outside voice was unavailable.

```
DX DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude         Codex  Consensus
  1. Getting started < 5 min?          yes, with DX1  N/A    N/A
  2. API/CLI naming guessable?         partly (DX3–DX5) N/A  N/A
  3. Error messages actionable?        no (CAP4, 3× CAP6) N/A N/A
  4. Docs findable & complete?         no (amendment layering) N/A N/A
  5. Upgrade path safe?                yes            N/A    N/A
  6. Dev environment friction-free?    mostly (DX2, DX9) N/A N/A
Outside voice unavailable: Consensus N/A, never CONFIRMED.
Single-voice critical flagged: CAP4 (nil window signalled as "no data").
```

### Passes

**Pass 1, getting started: 7 → 9.** The commands were missing, so DX1
writes them out. The preview trap becomes one helper (DX2). Residual: a
cold build is several minutes on any Xcode project.

**Pass 2, API design: 6 → 8.**
- The string API is promised but not named: DX3 fixes the formatter type
  and its signatures in Models.
- The `blocks:` label is ambiguous: DX4 renames it to `from:`, matching
  `Block.review(on:from:)`.
- Rounding goes through `Double`: DX5 computes the label from the
  integer `Sample`.
- There are two clamping conventions: DX8 adds a named planned-minutes
  range, used by the summary. `DayCapacity` is unchanged, because changing
  it would change the capacity bar, which is outside this slice.
- Splitting `average` into an earlier-days sample plus a combine call is
  an architecture choice, so it goes to Phase 3 (audit #29). Residual:
  that choice.

**Pass 3, errors (agent-ready-v1): 4 → 8.**

```
ERROR PATH MATRIX (agent-ready-v1)
Path                          | Class      | what | fix | recovery | code | context | trace | redaction | channel | Cap
average: window start nil (C4)| unexpected | fail→pass | N/A | pass (row hidden) | N/A | fail→pass | fail→pass | pass | fail→pass | CAP4 (fixed, DX6)
finish/prefill clamp (#11)    | repair     | fail→pass | N/A | pass | N/A | fail→pass | N/A | pass | pass | CAP6 (fixed, DX7)
DaySummary/average read clamp | repair     | fail→partial | N/A | pass | N/A | partial | N/A | pass | pass | CAP6 (partial, DX7)
average(days: ≤ 0)            | usage      | fail→pass | fail→pass | N/A | N/A | N/A | N/A | pass | fail→pass | CAP6 (fixed, DX8)
empty day (C5)                | state      | pass | N/A | pass | N/A | N/A | N/A | pass | pass | —
```

N/A reasons: no error code or doc anchor, because nothing is shown to a
user or crosses a process boundary. A fix line is N/A for repairs, which
heal themselves. Today an agent sees nothing: a hidden 14-day row looks
the same as "no data", and a clamped "24h" has no record. Corrected
lines:
- `Review: window start nil day=2026-03-29 days=14 calendar=gregorian` (fault, plus a debug assertion)
- `Review: clamped actualMinutes block=<UUID> from=-5 to=5` (error)

Residual: read-path clamps aren't logged, because `DaySummary` recomputes
on every tap and would repeat the line on each one. They are counted
instead (`clampedCount`, test-visible). So this pass stays at 8.

**Pass 4, documentation: 4 → 6.** The body contradicts its amendments in
eight places, and the tests are scattered across the addenda. Both are
fixed by the fold already accepted as CEO V7 / task T4, which now also
collects every test into the Tests section (DX10). It runs after the final
gate. Until then the score stays at 6, and after the fold it would be 8.
This is now cross-phase theme T3, raised by CEO V7 and DX.

**Pass 5, upgrade path: 8 → 8.** No schema change. `ReviewView` gains a
required `history:` at its one call site, which forces the future morning
gate to decide (S14). `Sample` keeps an estimate-snapshot basis (V3)
possible without an API change. No issues found.

**Pass 6, dev environment: 7 → 8.** `Store.block` needs `actualMinutes:`
(DX9), and the preview helper is covered by DX2. The Reduce Motion mechanism
is named in DX11. Residual: there's no CI (no `.github/workflows`), so tests
run only locally. A gstack pregate guard exists per earlier plans. Not this
slice.

**Pass 7, community: 5 → 5.** A personal repo with no README or contributing
guide. That is outside this slice; noted under NOT in scope. No change.

**Pass 8, DX measurement: 3 → 5.** The TTHW clock and target are now
written down (Competitive, macOS tests green). No telemetry or recurring
audit is proposed, which would be too much for a personal repo. A
`/devex-review` after implementation could measure the real time.

<!-- autoplan-accepted:dx -->
- DX1, exact commands in Verification: `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`, and the same with `-destination 'platform=iOS Simulator,name=<an installed iPhone simulator>'`. A note says that skipping `xcodegen generate` after adding files shows "cannot find 'DaySummary' in scope".
- DX2, one preview helper for history: a named helper in `PlanView`'s preview code (for example `PlanPreview.history(days:)`) builds history days that are all in `reviewedDaysAgo` and have no open block (S12, S20). Every new preview with history uses it.
- DX3, named text API in Models: one formatter type (for example `nonisolated enum SummaryText`) returns a `Line(visible: String, spoken: String, detail: String?)` from fixed signatures: `done(_ summary: DaySummary)`, `time(_ summary: DaySummary)` (with `detail` = "N time(s) to confirm"), `accuracy(_ sample: EstimateAccuracy.Sample)`, `window(_ window: EstimateAccuracy.Window)` and `digest(_ summary: DaySummary)`. These carry the wording of S16, S17, S19, DS1, DS2 and DS8. `ReviewSummarySection` and the Finish bar only lay them out. Every wording test targets these functions.
- DX4, initializer label: `DaySummary.init(day: Date, from blocks: [Block], draft: ReviewDraft, markedDone: Set<UUID>)`, matching `Block.review(on:from:)`. Its doc comment says any superset of the day's blocks is safe (S6).
- DX5, integer rounding: the ratio label is computed from a `Sample`, not a `Double`: `tenths = (actual * 20 + basis) / (2 * basis)` (half-up), formatted as in S15, with "<0.1" when tenths == 0. `Window` carries its pooled `sample` beside `ratio`. This replaces S8/S15's `label(_ ratio: Double)` signature with `label(_ sample: Sample)`. Tests: 21/20 → "1.1", 3/20 → "0.2", 1/40 → "<0.1", plus S8's cases expressed as samples.
- DX6, nil window start is signalled: when `Calendar.date(byAdding:)` returns nil, `average` calls `assertionFailure` (debug builds only) and logs `.fault` through `Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Review")` with the day, `days` and calendar identifier, then returns nil (C4 still holds: no trap in release).
- DX7, clamp repairs are recorded: when `ReviewDraft.init` prefill or `DayReview.finish` clamps a stored `actualMinutes` to a different value, it logs `.error` with the block UUID, the original value and the clamped value, and never the task title. `DaySummary` and `Window` expose `clampedCount` (blocks whose planned or actual minutes were clamped), with no logging on the read path, which re-runs every tap. Test: a corrupt history block gives `clampedCount == 1`.
- DX8, usage guard and named range: `average` has `precondition(days > 0, …)` and a doc comment (pass 14). `Block.plannedMinutesRange = 1...1440` and `Block.clampedPlannedMinutes` sit next to `ReviewChoice.actualMinutesRange`, and the summary uses them (S1). `DayCapacity` is unchanged. Test: `days == 1` covers only the reviewed day.
- DX9, test helper: `Store.block` gains `actualMinutes: Int? = nil`, listed in the Files table (`DailyPlannerTests/DerivedStateTests.swift`).
- DX10, the V7/T4 fold also moves every test named in the amendments (S5, S6, S11, S13, S16, S17, C2, C5, DS1, DS2, DX5, DX7, DX8) into the Tests section, grouped as `DaySummary`, `EstimateAccuracy`, `SummaryText`.
- DX11, Reduce Motion: DS9's numeric transition is gated by `@Environment(\.accessibilityReduceMotion)`, as `PlanView` and `AnytimeStrip` already do.
- DX12, note: the Accuracy and 14-day rows are driven by `Sample` / `Window?`, so a future setting could hide them without changing Models. Nothing is built for this now.
<!-- /autoplan-accepted:dx -->

**NOT in scope (DX):** README and contributing guide (personal repo); CI
workflow; telemetry; splitting `average` (handed to Phase 3); `DayCapacity`
adopting the named range (would change the capacity bar).

**What already exists:** `ReviewChoice.actualMinutesRange`, `Logger` with
category "Review" (`ReviewView.swift:45`), the `Store` test helper, the
`PlanPreview` fixtures, the Reduce Motion environment pattern, and earlier
plans' exact commands. All reused.

**TODOS.md updates (DX):** none proposed.

**Implementation tasks (DX)**

- [ ] **T1 (P1, human: ~2h / CC: ~15min)** — Models — `SummaryText` formatter, integer label, `from:` label (DX3–DX5)
  - Surfaced by: Pass 2
  - Files: `DailyPlanner/Models/DaySummary.swift`, `DailyPlannerTests/DaySummaryTests.swift`
  - Verify: wording and rounding tests pass hostless
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Models — Signal nil window, log clamp repairs, `clampedCount`, `days` precondition, named range (DX6–DX8)
  - Surfaced by: Pass 3 (CAP4, CAP6)
  - Files: `DailyPlanner/Models/DaySummary.swift`, `DailyPlanner/Models/Review.swift`, `DailyPlanner/Models/Block.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: `clampedCount` and `days == 1` tests; log lines visible in Console during a corrupt-data test run
- [ ] **T3 (P2, human: ~30min / CC: ~5min)** — Tests/Previews — `Store.block(actualMinutes:)`, preview history helper, exact commands (DX1, DX2, DX9)
  - Surfaced by: Passes 1 and 6
  - Files: `DailyPlannerTests/DerivedStateTests.swift`, `DailyPlanner/Views/PlanView.swift`, `docs/plans/review-day-summary.md`
  - Verify: the Verification command runs green

**DX scorecard**

```
+====================================================================+
|              DX PLAN REVIEW — SCORECARD                             |
+====================================================================+
| Dimension            | Score  | Prior  | Trend  |
| Getting Started      |  9/10  |  7/10  |  ↑     |
| API/CLI/SDK          |  8/10  |  6/10  |  ↑     |
| Error Messages       |  8/10  |  4/10  |  ↑     |
| Documentation        |  6/10  |  4/10  |  ↑ (8 after the T4 fold) |
| Upgrade Path         |  8/10  |  8/10  |  =     |
| Dev Environment      |  8/10  |  7/10  |  ↑     |
| Community            |  5/10  |  5/10  |  =     |
| DX Measurement       |  5/10  |  3/10  |  ↑     |
+--------------------------------------------------------------------+
| TTHW                 | ~3 min | ~5 min |  ↑ (estimated)  |
| Competitive Rank     | Competitive                                 |
| Magical Moment       | designed via exact Verification command     |
| Product Type         | internal Swift library (in-app Models API)  |
| Mode                 | POLISH                                      |
| Overall DX           |  7/10  |  5/10  |  ↑     |
+====================================================================+
| Zero Friction: covered · Learn by Doing: covered (tests as examples)|
| Fight Uncertainty: covered (DX6, DX7) · Opinionated + Escape Hatches:|
| covered (days:, Sample) · Code in Context: covered · Magical Moments:|
| covered · Agents Are Users: covered (fixed signatures, exact commands)|
+====================================================================+
```

No dimension is below 6 except Community and Measurement, which are
deliberate for a personal repo, not adoption debt. TTHW is under 10 minutes.

```
DX IMPLEMENTATION CHECKLIST
[ ] Time to green macOS tests < 5 min (Competitive)
[ ] Install is one command (xcodegen generate)
[ ] First run shows DaySummaryTests passing
[ ] Every new failure path meets agent-ready-v1 (DX6–DX8)
[ ] Names guessable: from:, SummaryText, plannedMinutesRange
[ ] Every parameter has a sensible default (days passed explicitly; Store.block actualMinutes = nil)
[ ] Plan body folded, no contradicting amendments (T4)
[n/a] TypeScript types · free tier · community channel · changelog (personal Swift app)
```

Unresolved (DX): none new. The `average` split goes to Phase 3.

## Phase 3: Eng review

### Step 0. Scope challenge

**What already solves each sub-problem:** see CEO 0B. Additions found here:
- `DayReview.finish` already force-unwraps `calendar.date(byAdding:)` (`Review.swift:144`); C4/DX6 are deliberately more careful in new code.
- `PlanView` already computes `unreviewed` in its body (`PlanView.swift:51-56`), so it is a natural place to compute the earlier-days sample once (E1).
- `ReviewView` redraws its list every minute inside `TimelineView(.everyMinute)` (`ReviewView.swift:58`).

**Complexity:** about 12 changed files [estimated from the Files table plus S9, S18, DX8 and DX9]:
- `Models/DaySummary.swift` (new)
- `Review.swift`
- `Block.swift`
- `ReviewView.swift`
- `ReviewSummary.swift` (new)
- `ReviewStyle.swift`
- `PlanView.swift`
- `DaySummaryTests.swift` (new)
- `ReviewTests.swift`
- `DerivedStateTests.swift`
- `docs/TODOS.md`
- `docs/SPEC.md`

It adds 4 new types: `DaySummary`, `EstimateAccuracy` (with `Sample` and `Window`), `SummaryText` and `ReviewSummarySection`. Both counts trip the gate, which asks about structure only.
- No feature cut is proposed (autoplan: never reduce).
- **Structure, auto-decided: original arrangement** (`plan-eng-review-structure` preference check returned ASK_NORMALLY; autoplan's authority auto-decides it, audit #30).
  - The smaller arrangement would fold `SummaryText` into `DaySummary` and `ReviewSummarySection` into `ReviewView.swift`. That grows a 624-line view and mixes wording with arithmetic.
  - Five of the 12 files are tests or docs, and each type has one job.
- Scope record: feature answers none; structure: original (audit #30); accepted scope as-is; pending remedies: none.

**Search check:** no new architectural pattern, infrastructure or concurrency approach. The work is pure value types plus a SwiftUI section, so no search ran.

**TODOS cross-reference:** `docs/TODOS.md` section 3 holds the five items this plan ticks, plus the morning gate (not blocked; S14 names its new requirement). The DESIGN.md TODO is unchanged.

**Distribution:** no new artifact. The app builds as before.

Premise table (eng):

| # | Premise | Receipt | Verdict |
|---|---|---|---|
| P1–P11 | CEO premises | CEO 0A table | Carried, unchanged |
| P12 | `ReviewView` re-renders every minute | `ReviewView.swift:58` | Verified |
| P13 | Default actor isolation is MainActor | `project.yml:12` | Verified |
| P14 | `Store.block` has no `actualMinutes:` | `DerivedStateTests.swift:35-43` | Verified |
| P15 | `ReviewView` is constructed only in `PlanView` | `PlanView.swift:60` | Verified |
| P16 | Blocks can be resized down to 1 minute | `Block.swift:120-121` | Verified |
| P17 | Anytime blocks' `plannedMinutes` comes from a real estimate | no creation path found in Models | Unverified; the implementer checks it (E6) |

`unverified=1`.

REALITY: premise-table pass 17 premises, 16 with receipts, unverified=1 (P17) DailyPlanner/Models/Block.swift:32
REALITY: already-done pass origin/main head is c88dcbc; nothing after the plan's base touches DailyPlanner/; no DaySummary/EstimateAccuracy symbol exists DailyPlanner/Models/Review.swift:1
REALITY: surface-check pass the plan names no CLI beyond xcodegen/xcodebuild, whose scheme and flags match earlier plans docs/plans/today-block-drag.md:177
REALITY: binding-decisions pass branch decision log is empty; D1 (user) honoured; the user's "TODOS.md only with approval" outranks autoplan's auto-write docs/plans/review-day-summary.md:232
REALITY: numbers pass 12 files and 4 types [estimated: Files table + amendments]; Int.max/1440 ≈ 6.4×10¹⁵ and (20a+b)/(2b) half-up [measured: arithmetic] DailyPlanner/Models/Review.swift:48
REALITY: deferred-asks finding #11's other items stay out with reasons; item 1 is E2 (gate taste item) docs/plans/review-day-summary.md:41
REALITY: pr-count pass no .gstack/ship-policy.json, so the default is one PR project.yml:1

### Step 0.5. Eng voices

- **Claude eng subagent:** completed. It read the full snapshot (`INPUT: eng a37069bd…`, matching the snapshot hash) and checked the cited files. Findings: 0 critical, 4 medium (E1, E2, E4, E9), 7 low and 4 info.
- **Codex:** not installed, so the outside voice was unavailable.

```
ENG DUAL VOICES — CONSENSUS TABLE:
  Dimension                           Claude              Codex  Consensus
  1. Architecture sound?               yes, with E1/E2     N/A    N/A
  2. Test coverage sufficient?         yes, with E4/E10    N/A    N/A
  3. Perf risks + budget/bench named?  per-tap history pass (E1) N/A N/A
  4. Security threats covered?         yes (E12 log privacy) N/A  N/A
  5. Error paths handled?              yes (E13 finish clamp dead) N/A N/A
  6. Deployment risk manageable?       yes (no schema change) N/A N/A
Outside voice unavailable: Consensus N/A, never CONFIRMED. No single-voice critical findings.
```

### Section 1. Architecture

```
  PlanView ──@Query allBlocks──┬─► Block.review(on:) ─► ReviewView(day, blocks, priorAccuracy, session)
     │                         │                           │ body: summary = DaySummary(day, from: blocks, draft, markedDone)  (once, E2)
     │                         │                           │       remaining (existing)
     │                         │                           ├─► rows ── ReviewDraft.countsAsDone (E0)
     │                         │                           ├─► ReviewSummarySection(summary, window) ── SummaryText (DX3)
     │                         │                           └─► finishBar(remaining, digest: SummaryText.digest(summary)) (DS1)
     └─ body: prior = EstimateAccuracy.earlierSample(endingOn: day, days: 14, history: allBlocks)   (once per PlanView render, E1)
        window = EstimateAccuracy.window(earlier: prior, current: summary.accuracySample)  (pure, in ReviewView)
```

Design-twice:
- **Shape A** (the plan before this phase): `ReviewView(history:)`, with `average` walking all history on every tap and every minute.
- **Shape B** (E1): `PlanView` computes `earlierSample` once and passes a `Sample`, so `ReviewView` combines two `Sample`s.

B is deeper. The history policy (window, filter, clamp, logging) hides behind one function with a small output. `ReviewView`'s surface shrinks from all history to one value, and the morning gate passes one `Sample` too. **Picked B** (audit #31).

Red flags:
- Two ways to compute the window (`average` vs split): B removes `average`, so there is one way.
- Information leakage of the clamp range: DX8 names it once.
- Split ownership: none. `PlanView` owns the history read, `ReviewSession` owns the draft.

Coupling, security and rollback are unchanged from the CEO review. The realistic production failure, sync changing a block mid-review, is handled by recomputing on the next render (E4 tests the case).

Findings:
- `[INFORMATIONAL] (confidence: 9/10) DailyPlanner/Views/ReviewView.swift:58` — `TimelineView(.everyMinute) { _ in` re-runs the list every minute, so any history walk inside it repeats each minute and on every tap. **Accepted as E1**: `PlanView` computes `earlierSample`, and `ReviewView` takes `priorAccuracy: Sample`.
- `[INFORMATIONAL] (confidence: 8/10) DailyPlanner/Views/ReviewView.swift:56` — `let remaining = blocks.filter { … }` sits in `body`. The summary belongs beside it, computed once for the section and the digest. **Accepted as E2.**
- E3 (keep `isReviewLocked` before `countsAsDone` in `row()`): **accepted as a note.**

Dispositions: E1 accepted (#31), E2 accepted (#32), E3 accepted (#32).

### Section 2. Code quality

Findings:
- `[INFORMATIONAL] (confidence: 9/10) DailyPlanner/Models/Review.swift:165` — `block.actualMinutes = actualMinutes` writes the draft's choice, and every choice is already clamped (stepper `adjusted`, or the prefill once #11 clamps it). So `finish`'s clamp never changes a value, and DX7's `finish` log can't fire. **E13 accepted:** the prefill is the repair point and logs; `finish` keeps the clamp as a silent guard; S3's wording follows.
- `[INFORMATIONAL] (confidence: 7/10) project.yml:12` — `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`. DX8's `Block.plannedMinutesRange` must be readable from `nonisolated` types. **E14 accepted:** declare them `nonisolated static`, as `ReviewChoice.actualMinutesRange` is used today.
- `[INFORMATIONAL] (confidence: 8/10)` — `os.Logger` treats interpolated strings as private, so a logged UUID shows as `<private>`. **E12 accepted:** use `privacy: .public` for the UUID and the integers; titles are never logged.

Shared code: E0 (`countsAsDone`) is the only extraction. It has two verified callers (`ReviewView.isShownDone` at `ReviewView.swift:128-134`, and the proposed `DaySummary`), removes about 7 view lines and adds about 7 Models lines plus tests. Net neutral, with a reliability gain (one rule).

Dispositions: E12, E13 and E14 accepted (#33).

### Section 3. Tests

Framework: Swift Testing, hostless (CLAUDE.md has no Testing section; detected from `project.yml` and `DailyPlannerTests/`).

```
CODE PATHS                                              USER FLOWS
[+] Models/Review.swift                                  [+] Evening review
  ├── ReviewDraft.countsAsDone (E0)                        ├── [GAP→planned] confirm times, summary updates (preview + manual)
  │   ├── [★★★ planned] draft .done / not-done / none      ├── [GAP→planned] last row decided → digest (DS1 test + preview)
  │   └── [★★★ planned] markedDone on closed block         └── [GAP→planned] Finish → next day's 14-day row (manual)
  └── ReviewDraft.init prefill clamp (#11)                [+] Catch-up review
      └── [★★★ planned] nil / 3→5 / 2000→1440 (E10)         └── [GAP→planned] window ends on reviewed day (unit)
[+] Models/DaySummary.swift
  ├── DaySummary.init
  │   ├── [★★★ planned] counts per "What counts" row, locked, anytime (E6), cascade-dropped (E10)
  │   ├── [★★★ planned] clamps 0 / Int.max / -5, clampedCount (S1, S11, DX7)
  │   ├── [★★★ planned] empty day (C5)
  │   └── [★★★ planned] basis change mid-review, both directions (E4)
  ├── EstimateAccuracy.earlierSample (E1)
  │   ├── [★★★ planned] −13 in / −14 out / DST / later days out / reviewed day out (E10)
  │   ├── [★★★ planned] no todo, no actual, not done → ignored (S6)
  │   ├── [★★  planned] days == 1 → empty (DX8)
  │   └── [no test] nil window start → fault + empty (E11: debug assertion makes it untestable)
  ├── EstimateAccuracy.window(earlier:current:)
  │   └── [★★★ planned] nil when no basis; includesEarlierDays; empty current (C2)
  └── EstimateAccuracy.label / spoken (DX5, S15, S17)
      └── [★★★ planned] 21/20, 3/20, 1/40, S8 cases as samples
[+] Models/SummaryText (DX3)
  └── [★★★ planned] Done singular/plural, four Time variants, accuracy, window "on average", digest only when nothing pending
[+] Views (not in test target)
  └── [preview] Today, Re-review, no done, no history, all-default, below 1.0, SE width, one-block Mac, cascade-dropped

COVERAGE (planned): Models code paths 22/23 (nil window start untested by design) | user flows covered by previews + manual
```

Regression rule: the existing behaviour at risk is the section each review row lands in (E0). Contract: every row lands in the same section as before, checked in the Today and Re-review previews, with `countsAsDone` as the only predicate the sections use (E0 already approved this, so it's carried forward). New tests: E4's two basis-change cases and E10's prefill, cascade-dropped, reviewed-day and digest cases (**accepted**, #34). The test plan artifact is written to `~/.gstack/projects/LucaAlv-daily-planner/luca-claude-review-day-summary-plan-review-ec572a-eng-review-test-plan-20261110-101346.md`. LLM/evals: none apply.

Dispositions: E4, E10 and E11 accepted (#34). E9 (amendment stack) is the V7/T4/DX10 fold after the gate, now raised by three phases (theme T3).

### Section 4. Performance

`earlierSample` walks `allBlocks` once per `PlanView` render. That happens on query changes, review changes or a clock tick, not on taps, and costs about 5k blocks after several years [estimated], a few milliseconds at most. `DaySummary` walks only the day's blocks, once per `ReviewView` body. No query, index or cache is added. The budget is no measurable delay on a tap, checked by eye in the running app (Verification step 3). There's no benchmark in this slice, but E1 makes the per-tap path O(day's blocks). E5 (1-minute blocks read 5×) and E8 (compare `startOfDay(block.day)`) are documented. The pre-filter idea was rejected as needless (P5).

Dispositions: E5, E6 and E8 accepted as notes (#35).

<!-- autoplan-accepted:eng -->
- EN1, history pass in PlanView (E1), replacing S5's `average`, S14's `history:` parameter and C2's empty-`current` call: `EstimateAccuracy.earlierSample(endingOn day: Date, days: Int, history: [Block]) -> Sample` pools the stored `.done` blocks with an actual time on the `days − 1` calendar days before `day` (S6 filter, S1/DX8 clamps, S21). `EstimateAccuracy.window(earlier: Sample, current: Sample) -> Window?` is pure: nil when the pooled basis is 0; `Window` holds the pooled `sample`, `ratio` and `includesEarlierDays = earlier.basisMinutes > 0`. `average` is not added. `PlanView` computes `earlierSample` in its body and passes `priorAccuracy: EstimateAccuracy.Sample` to `ReviewView` (required parameter; the morning gate will pass one too). DX6's nil-window-start handling and DX8's `days` precondition move into `earlierSample` (nil start → fault log, debug assertion, empty `Sample`). `Sample` carries `clampedCount` (DX7). Tests from S5, S13, C2 and DX8 target `earlierSample` and `window`.
- EN2, compute once (E2): `ReviewView.body` builds `DaySummary` once, next to `remaining`, and passes it to the Summary section and the Finish bar, never inside `TimelineView`. The digest (DS1) is produced only when `remaining == 0`; pending done rows are a subset of `remaining`.
- EN3, `row()` keeps checking `isReviewLocked` before `countsAsDone` (E3).
- EN4, tests (E4, E10): a `.done(40)` confirmed on an open block that is then ticked counts as done but pending, with its 40 minutes out of actual and accuracy; the mirror case (a time confirmed on a done block that is then unticked) counts as not done. Prefill: nil stays unconfirmed, 3 → 5, 2000 → 1440. A D4 cascade-dropped block counts in planned and "of M", not done. `earlierSample` ignores stored blocks on the reviewed day even with actual times. The digest is nil while anything is pending.
- EN5, the nil-window-start branch has no test (its debug assertion would stop the test run); it is checked in code review only (E11).
- EN6, logging (E12, E13): the prefill in `ReviewDraft.init` is the repair point. It logs `.error` with the block UUID and both integers marked `privacy: .public`, never the title. `DayReview.finish` keeps its clamp as a silent guard, with no log. This replaces DX7's `finish` log and S3's description of where repair happens.
- EN7, isolation (E14): `Block.plannedMinutesRange` and `clampedPlannedMinutes` are `nonisolated static`, readable from the `nonisolated` `DaySummary` / `EstimateAccuracy`.
- EN8, notes (E5, E6, E8): a 1-minute block confirmed at its default reads 5× (planned floor 1, actual floor 5), documented next to C1/C3. Anytime blocks count in planned and accuracy like timed blocks, as `DayCapacity` counts them; the "anytime blocks" test asserts it, and the implementer checks how anytime blocks get their `plannedMinutes` (premise P17). `earlierSample` compares `startOfDay(block.day)` with the window bounds in `Calendar.current`, as `review(on:)` does, stated in its doc comment.
- EN9, span without a calendar in `window` (rerun finding 2), replacing DS10's `Sample.firstDay`: `earlierSample` records `earliestDaysBack: Int?`, the calendar days between the earliest pooled day and the reviewed day, counted with `Calendar.current` (DST-safe); nil when nothing was pooled. `window(earlier:current:)` stays pure: `daysCovered = (earlier.earliestDaysBack ?? 0) + 1`, `clampedCount` is the sum of both samples, and the span always comes from `earlier`. DS10's tests target `earlierSample` (span) and `window` (daysCovered).
- EN10, "later today" stays out of `DaySummary` (rerun finding 3), refining DS14 and DX3: the signature is `SummaryText.done(_ summary: DaySummary, laterToday: Int)`. `laterToday` is counted inside `list(nowMinute:)` from the rows already built (`.notDone(_, isLaterToday: true)`), where the Summary section also renders, so it updates each minute while `DaySummary` (EN2) stays free of time. Test: `done` with `laterToday: 2` gives the "2 later today" detail; `laterToday: 0` gives none.
- EN11, Finish-bar layout (rerun finding 4), refining DS13: the Finish button gets `.fixedSize()` and `.layoutPriority(1)`; the digest is `ViewThatFits(in: .horizontal)`. The iPhone SE and accessibility3 previews of the bar with `remaining == 0` are a pass/fail check: the button label is never truncated.
- EN12, more model tests and wiring (rerun finding 5): a re-review day with prefilled confirmed done blocks plus a newly added open block, where actual minutes and the accuracy sample include the prefilled times and `plannedCount` includes the new block; `countsAsDone` returns false for a locked block even when its id is in `markedDone` and a stale `.done` entry exists (pinned with a doc comment); `earlierSample` excludes blocks after the reviewed day as well as on it. `PlanView` calls `earlierSample(endingOn: day, …)` with the reviewed day (never `clock.today`), on one line, only inside `if let day = reviewDay`.
- EN13, cheap filter order (rerun finding 6): `earlierSample` checks `outcome == .done && actualMinutes != nil` first, computes the window bounds once, and only then calls `startOfDay` and checks `todo != nil`.
- EN14, nil window start without a debug trap (rerun finding 7), replacing DX6's `assertionFailure` and EN5: the branch logs `.fault` (day, days, calendar identifier) and returns an empty `Sample`. With no assertion, a test is still impractical (the Gregorian calendar never fails here), so the branch is code-review only.
- EN15, `clampedCount` kept (rerun finding 8) for the read-path trace DX7 needs; its merge rule is EN9's sum. Tests that compare whole `Sample` values set it explicitly.
- EN16, one source of truth in `Window` (rerun finding 10): `ratio` is a computed property derived from `sample`, not a stored `Double`.
- EN17, notes (rerun findings 9, 11, 12; hidden-complexity item 5): the 1–4 minute block bias stays as documented (EN8). Premise P17 is now verified: nothing in the app creates anytime blocks; they arrive only by sync, or by Tomorrow copying a nil start, carrying their stored `plannedMinutes`, so EN8's "count them" stands. New instance helpers follow the existing `nonisolated` pattern. `ReviewView.isMarkedDone` (`ReviewView.swift:122`) and every section predicate call `countsAsDone`.
<!-- /autoplan-accepted:eng -->

**NOT in scope (eng):** benchmark harness; history pre-filter; bounding the `@Query` (#11); CI; flooring the accuracy basis at 5 (E5, note only).

**What already exists:** `Block.review(on:from:)`, `ReviewDraft.choice(for:)`, `ReviewChoice.actualMinutesRange` and `clamped`, `Logger` (Review), the `PlanView` body computation of `unreviewed`, `PlanPreview(reviewedDaysAgo:)` with actual times, and the `Store` helper. All reused; nothing rebuilt.

**Failure modes**

```
  CODEPATH              | FAILURE MODE                         | RESCUED? | TEST?  | USER SEES?            | LOGGED?
  DaySummary.init       | corrupt minutes overflow             | Y (S1)   | Y      | normal figures        | counted (clampedCount)
  DaySummary.init       | block ticked/unticked mid-review     | Y        | Y (EN4)| pending / not done    | n/a
  earlierSample         | nil window start                     | Y (EN1)  | N (EN5)| no 14-day row         | Y (fault)
  earlierSample         | days ≤ 0 (misuse)                    | precondition | Y (days==1) | crash in debug only | n/a
  window                | basis 0                              | Y        | Y      | row hidden            | n/a
  label                 | half-way Double rounding             | Y (DX5)  | Y      | correct tenth         | n/a
  prefill (#11)         | corrupt stored actual                | Y        | Y      | clamped time          | Y (error, public UUID)
  rows vs summary       | section/count disagree               | Y (E0)   | preview| consistent            | n/a
```

0 critical gaps. The one untested rescue (nil window start) is logged and visible as a hidden row, so it isn't silent.

**Parallelization:** sequential implementation, no parallelization opportunity. Models changes come first; the views depend on them.

**TODOS.md updates (all phases), proposed at the final gate, not auto-written** (your brief requires approval; this overrides autoplan's auto-write): E1 (14-day factor on Plan Tomorrow, waiting on V1/V3). Every other deferral stays in #11 or is a note.

**Implementation tasks (eng)**

- [ ] **T1 (P1, human: ~2h / CC: ~15min)** — Models/Views — Split the 14-day figure (`earlierSample` + `window`), pass `priorAccuracy` from `PlanView`, compute `DaySummary` once (EN1, EN2)
  - Surfaced by: Section 1 (E1, E2)
  - Files: `DailyPlanner/Models/DaySummary.swift`, `DailyPlanner/Views/PlanView.swift`, `DailyPlanner/Views/ReviewView.swift`
  - Verify: `earlierSample` / `window` tests; the review responds instantly to taps in the running app
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — Tests — Basis-change, prefill, cascade-dropped, reviewed-day and digest cases (EN4)
  - Surfaced by: Section 3 (E4, E10)
  - Files: `DailyPlannerTests/DaySummaryTests.swift`, `DailyPlannerTests/ReviewTests.swift`
  - Verify: `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
- [ ] **T3 (P2, human: ~20min / CC: ~5min)** — Models — Prefill logging with public UUID, silent `finish` guard, `nonisolated` range (EN6, EN7)
  - Surfaced by: Section 2 (E12–E14)
  - Files: `DailyPlanner/Models/Review.swift`, `DailyPlanner/Models/Block.swift`
  - Verify: builds under MainActor default isolation; Console shows the UUID during a corrupt-data run

**Eng completion summary**

- Step 0: Scope Challenge — scope accepted as-is (structure: original arrangement, auto-decided)
- Reality rows: 7/7 applicable rows emitted (`PLAN_REALITY` below), 1 unverified premise (P17)
- Architecture Review: 3 issues found (E1, E2, E3)
- Code Quality Review: 3 issues found (E12, E13, E14)
- Test Review: diagram produced, 2 gaps identified (E4, E10), 1 path untested by design (E11)
- Performance Review: 0 issues found beyond E1 (E5, E8 notes)
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (E1, at the gate)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (gate items belong to earlier phases)
- Outside voice: codex, unavailable (not installed)
- Parallelization: 1 lane, 0 parallel / 1 sequential
- Lake Score: N/A (no coverage-scored questions)

Approval readiness (eng): PASS for EN1–EN8 (audit #30–#35).

### Eng rerun after the gate (2026-11-10)

This rerun covered the gate change (DS10) and the design rerun (DS11–DS18).
The eng methodology was unchanged and had been loaded earlier in this
session; only the phase driver was re-read.

- **Claude eng subagent:** completed (`INPUT: eng afb884c9…`, matching the snapshot). It found 3 high, 3 medium and 4 low issues, plus 2 info notes.
- **Codex:** unavailable (not installed).

Dispositions:
- Finding 1 (amendment stack): accepted as the fold, done after approval and before the commit (T3 theme).
- Finding 2: EN9.
- Finding 3: EN10.
- Finding 4: EN11.
- Finding 5: EN12.
- Finding 6: EN13.
- Finding 7: EN14, which drops DX6's debug assertion. The eng tiebreakers (explicit over clever, pragmatic) outrank DX's preference here.
- Finding 8: EN15 keeps `clampedCount`, with a merge rule.
- Finding 9: note only.
- Finding 10: EN16.
- Findings 11 and 12: EN17 (P17 now verified).

No new decision for you, and no critical gaps. The test plan artifact
gains EN9, EN10 and EN12's cases (appended below its Edge Cases list).

## Pre-gate verification

| Phase | Required outputs | Status |
|---|---|---|
| CEO | REALITY lines and `PLAN_REALITY` complete (7/7); sections 1–11; error and failure registries; NOT in scope; What already exists; dream state delta; completion summary; consensus table | present |
| Design | 6 rated passes plus Pass 7; litmus scorecard; decided issues (DS1–DS9) | present |
| DX | 8 scored dimensions; journey map; empathy narrative; TTHW and target; checklist; consensus table | present |
| Eng | scope challenge with REALITY lines and `PLAN_REALITY` complete (7/7); architecture diagram; test diagram; test plan on disk; NOT in scope; What already exists; failure modes; completion summary; consensus table | present |

Every phase's native voice completed with a matching input hash. Outside voice: Codex not installed, unavailable in all four phases.

## D2–D6 (open decisions from the source plan)

All five were **auto-decided** by autoplan using the recommended options, with no question asked mid-run, and are shown at the final gate so you can override them. None was asked before the gate.

| Decision | Auto-decision | Why | Audit |
|---|---|---|---|
| D2 placement | A: section at the bottom, above Finish, plus the Finish-bar digest (DS1) | Read as the result; DS1 keeps the payoff visible on long days; a sheet adds a tap per catch-up day | #36 |
| D3 nothing confirmed | Hide the Accuracy row | No empty statistic; Design agreed (S13 keeps the 14-day row when earlier data exists) | #37 |
| D4 locked blocks | Count as planned, not done | Telling them apart needs a closure timestamp (schema); rare case; Design added a preview (DS7) | #38 |
| D5 samples outside the day | Nothing to decide | Accuracy is per block; no phase found a case (Eng E7 confirmed S21) | #39 |
| D6 window | 14 calendar days ending on the reviewed day, inclusive, pooled | Same meaning every day; DST-safe; sparse-data labelling is a separate gate item (T2) | #40 |

## Cross-phase themes

- **T1, untouched confirms read 1.0×** (CEO P1 and V1; Design M7). Accepted: the honest note and an all-default preview (C1). At the gate: a stronger display rule (V1).
- **T2, sparse 14-day data** (CEO V5; Design M4). At the gate.
- **T3, amendment layering** (CEO V7; DX Pass 4; Eng E9). Accepted: fold everything into the plan body after the gate (T4/DX10).
- **T4, per-tap history work** (DX handoff; Eng E1). Resolved by EN1.

<!-- AUTONOMOUS DECISION LOG -->
## Decision Audit Trail

| # | Phase | Decision | Classification | Principle | Rationale | Rejected |
|---|-------|----------|----------------|-----------|-----------|----------|
| 1 | CEO | Cross-project learnings: keep project-scoped, write no config | Mechanical | P5 | Setup question. Auto-deciding must not change persistent gstack config, and the project has no learnings to compare with anyway | Enable cross-project search |
| 2 | CEO | Mode SELECTIVE EXPANSION | Mechanical | autoplan override | Set by the CEO phase's override rules | HOLD, EXPANSION, REDUCTION |
| 3 | CEO | E0: move the done-row rule into Models, shared by rows and summary | Mechanical | P4, P2 | One rule instead of a view-private copy; in the blast radius, size S | Duplicate the rule in `DaySummary` |
| 4 | CEO | E1: 14-day factor on Plan Tomorrow, deferred (TODO proposed at gate) | Mechanical | P3 | Outside the blast radius; the spec keeps stats in Review for v1 | Add to this slice |
| 5 | CEO | E2: mark a past done block not done, kept in #11 | Taste | P3 vs P2 | Needs its own UX decision; the summary works without it | Fold into this slice |
| 6 | CEO | E3: count untouched confirms, skipped | Mechanical | P5 | Not measurable without new draft state; T1 tracks the bias | Build it |
| 7 | CEO | Spec review round 1: apply S1–S10 (clamp bound, capacity-bar wording, repair claim, call signature, 14-day hide rule in Models, filtering, missing wording, ratio format, SPEC wording, branch note) | Mechanical | P1, P5 | Each was a factual defect or gap the spec reviewer cited against the code; none changes approved behaviour | Leave the plan text as written |
| 8 | CEO | Spec review round 2: apply S11–S15 (DaySummary upper-clamp test, preview history reviewed, no-done-blocks day keeps the 14-day row, morning gate must pass history, label rounding and "<0.1") | Mechanical | P1, P5 | Gaps and one contradiction cited against the plan text; S13 follows S5 and D3 rather than the older sketch line | Keep "shows only Done and Time" |
| 9 | CEO | Spec review round 3 (the cap): apply S16–S21 (singular wording, spoken "<0.1", Files table and TODO wording for E0/D1, explicit Time-row variants, preview history fully decided, earlier days use stored values only); record "spec not re-verified" | Mechanical | P1, P5 | Each was cited against the plan text and checked in code (`DayReview.swift:39`, `docs/TODOS.md:60`); none changes approved behaviour. The loop's three-launch cap stops a fourth review | Re-review a fourth time; leave the gaps |
| 10 | CEO | 0H scope-document approval: A, approve and continue to 0I | Mechanical | P6 | Both documents reflect the exact decisions; approval covers the documents only | Revise; pause |
| 11 | CEO | Accept C1–C5 (honest-limit note and all-default preview, `average` with empty current, done-only note, nil window start, empty day) | Mechanical | P1, P5 | Notes and guards in the blast radius; no behaviour change for normal days | Leave unstated |
| 12 | CEO | V1 stronger rule (hide Accuracy unless a confirm differs, or "N of M at planned time"): keep as written for now | Taste | P5 vs P1 | Hiding a genuine 1.0× day is wrong too; the note (C1) is honest. Alternative changes the Accuracy row's behaviour | Add the rule |
| 13 | CEO | V3 estimate snapshot field: not auto-decided, asked at the gate | Gate question | — | Touches D1 and the "no schema change" constraint; the task brief sends D1 matters to the user | Auto-add; auto-reject |
| 14 | CEO | V5 minimum sample for the 14-day row: keep as written | Taste | P5 | Truthful label; any threshold is arbitrary. Alternative: at least 3 earlier confirmed blocks | Add a threshold |
| 15 | CEO | V7 fold amendments into the body after the gate | Mechanical | P6 | One rewrite once every phase has amended the plan | Fold now, before Design and Eng |
| 16 | CEO | DX phase runs (scope rerun: 2 term matches) | Mechanical | autoplan rule | No context label may negate a positive DX result | Keep DX skipped |
| 17 | Design | No mockups (text-only review) | Mechanical | P6 | Autoplan's design checklist defines Step 0.5 as the voices; a variant board needs a mid-run pick | Generate variants and wait |
| 18 | Design | DS1 Finish-bar digest when nothing is left | Mechanical | P5, P1 | Structural gap: the payoff can be skipped on long days | Auto-scroll; leave it |
| 19 | Design | DS2/DS3 Time row "done · planned", "N time(s) to confirm", second line | Mechanical | P5 | "X of Y" misreads as a score and "0m" misstates the common case | Keep S7/S19 wording |
| 20 | Design | DS4 visual tokens in ReviewStyle vocabulary, Accuracy emphasised | Mechanical | P5 | Follows existing ReviewStyle fonts; no DESIGN.md to defer to | Leave values to the implementer |
| 21 | Design | DS5–DS9 (Later-today note, Goal wording, previews, 14-day referent, motion) | Mechanical | P1, P5 | Specify states and edge cases the plan left open | Leave unstated |
| 22 | Design | Percentage wording below 1.0: not adopted | Mechanical | user decision | D1's wording was chosen by the user | Percentages |
| 23 | Design | M4 sparse 14-day label: joins V5 as theme T2, to the gate | Taste | P1 vs P5 | Raised in CEO and Design; span label vs threshold vs as written | Decide now |
| 24 | DX | Persona (maintainer + AI coding agent), TTHW target Competitive, vehicle = exact commands, mode POLISH | Mechanical | P6, P5 | Inferred from repo (no README; plans implemented by Claude Code); cold Xcode builds rule out Champion | Ask the user |
| 25 | DX | DX1–DX5, DX9–DX12 (commands, preview helper, named text API, `from:` label, integer rounding, Store helper, test consolidation, Reduce Motion, off-switch note) | Mechanical | P5, P1 | Agent-implementable plan; hostless tests for every string | Leave to implementer |
| 26 | DX | DX6 signal nil window (CAP4) | Mechanical | P1 | Agent-ready contract required by override; failure was indistinguishable from "no data" | Silent nil |
| 27 | DX | DX7 log write-path clamps; count read-path clamps without logging | Mechanical | P1, P3 | Read path re-runs per tap and would spam; count keeps it testable | Log on every read |
| 28 | DX | DX8 `days` precondition and named planned range; DayCapacity unchanged | Mechanical | P4, P5 | One convention for the summary; changing DayCapacity alters the capacity bar | Adopt in DayCapacity too |
| 29 | DX | Split `average` into earlier-days sample + combine: handed to Eng | Mechanical | P5 | Architecture choice; Eng phase owns it | Decide in DX |
| 30 | Eng | Complexity gate: original arrangement (no cuts) | Mechanical | P2, P5 | Smaller arrangement grows a 624-line view and mixes wording with arithmetic; autoplan never reduces scope | Smaller arrangement |
| 31 | Eng | EN1: earlierSample in PlanView + pure window; ReviewView takes priorAccuracy (resolves #29) | Mechanical | P5, P3 | Deeper module, removes per-tap/per-minute history walk, one way to compute | Keep `average` + `history:` |
| 32 | Eng | EN2/EN3: DaySummary once per body; keep locked-first row order | Mechanical | P3 | One computation for section and digest; no section changes | Compute in each consumer |
| 33 | Eng | EN6/EN7: prefill is the logging repair point (public UUID), finish clamp silent; nonisolated range | Mechanical | P5 | finish never sees an unclamped value; Logger redacts by default; MainActor default isolation | Log in finish; private UUID |
| 34 | Eng | EN4/EN5: basis-change and extra tests; no test for nil window start | Mechanical | P1 | Covers the case most likely to look like lost data; debug assertion blocks testing that path | Skip tests |
| 35 | Eng | EN8 notes: 1-minute 5× ratio documented; anytime blocks count; startOfDay comparison | Mechanical | P5 | Rare cases; consistent with DayCapacity; matches review(on:) | Floor basis at 5; exclude anytime |
| 36 | Gate | D2: A, bottom section above Finish + DS1 digest (auto-decided, shown at gate) | Mechanical | P5, P1 | Result reads last; digest covers long days | Top section; sheet after Finish |
| 37 | Gate | D3: hide Accuracy when nothing is confirmed (auto-decided, shown at gate) | Mechanical | P5 | No empty statistic | Show "–" |
| 38 | Gate | D4: locked blocks count as planned (auto-decided, shown at gate) | Mechanical | P3 | Distinguishing needs schema; rare | Exclude cascade-dropped |
| 39 | Gate | D5: nothing to decide (auto-decided, recorded) | Mechanical | P6 | Per-block accuracy; no case found in any phase | — |
| 40 | Gate | D6: 14 calendar days ending on the reviewed day (auto-decided, shown at gate) | Mechanical | P5 | Fixed meaning; DST-safe | Last 14 days with data |
| 41 | Gate | User reply `rec` (gate_rev 1): d1a d2a d3a d4a d5b d6a d7a d8a d9a p1b | User | — | D2/D3/D4/D6 confirmed by the user; d5b span label; d8a no snapshot field; d9a TODO written | — |
| 42 | Design rerun | DS11–DS18 accepted; rerun findings 2 and 6 rejected, 7 no change | Mechanical | P5, P1 | Structural wording/fit/state fixes; rejections preserve D1 wording and the gate's d5b | Rename Accuracy; add a threshold |
| 43 | Eng rerun | EN9–EN17 accepted (span in earlierSample, laterToday parameter, Finish-bar layout, tests, filter order, no debug assertion, clampedCount merge, computed ratio, notes) | Mechanical | P5, P3 | Signature conflicts between DS10/DS14 and EN1/EN2 resolved; P17 verified | Leave conflicts for the implementer |
