# Plan: Remove the `-seedToday` debug seed

Branch: `claude/foundation-todos-planning-b9cd42` · Base: `main` @ 28cfd1a

> **Status, 2026-11-02:** `main` moved after this plan was written (block drag
> #14, backlog reorder #17, capture save error #18), and this branch merged
> `main` @ 281a511. Line references in the plan body were re-checked against
> that merge. The eng review section is a dated record of the review against
> 28cfd1a and is left as written. Find code by the symbol named, not by line
> number alone.

> **Status, 2026-11-05:** shipped as T12 of Plan Tomorrow's PR 2, with one
> change. Since calendar events (#22), `DebugSeed.swift` also held the event
> samples that `TodayPreview` and `-seedEvents` use, so those moved to
> `Support/SampleEvents.swift` and `-seedEvents` stays: nothing else can show
> events on a simulator. `DebugSeedTests` lost its seed tests, and its event test
> moved to `SampleEventsTests`. The empty-store walkthrough passed on the iOS
> simulator (drag, by XCUITest) and on the Mac (drag, by hand).

## Goal

**Gate: this cannot ship until Plan Tomorrow step 2 has landed** ("Drag a task
from the backlog onto the timeline to create a block", `docs/TODOS.md` §3
Step 2). As of `main` @ 28cfd1a, nothing in the running app gives a task a
block it didn't already have. Only `DebugSeed` and the SwiftUI previews do
that. `Models/Review.swift:158` also creates a `Block`, but only as the
"Tomorrow" outcome copying a block that already exists. Removing the seed
before Plan Tomorrow lands would leave the timeline, block drag and the
evening review with no data in the running app.

The gate is met when all three of these hold:

The slice ships as T12 of Plan Tomorrow's PR 2 (U2), so each condition is
checked on that PR's branch right after its T11, not on `main`.

1. `docs/TODOS.md` §3 Step 2 "Drag a task from the backlog onto the timeline to
   create a block" is ticked on that branch.
2. This grep lists `Models/Plan.swift` (Plan Tomorrow's only creation site,
   per its T3), and `PlanTomorrowView` calls `plan(on:…)`. "At least one hit"
   alone proves nothing, because the preview hits below are always there:

   ```sh
   grep -rnE '(^|[^A-Za-z_.])Block\(' --include='*.swift' DailyPlanner \
     | grep -v "Support/DebugSeed.swift\|Models/Review.swift"
   ```

   Its hits are `Models/Plan.swift` (`Todo.plan`, Plan Tomorrow's creation
   site) and preview sample code: `TodayPreview`, `PlanPreview` and
   `PlanTomorrowPreview`.
   The pattern matches a bare `Block(` and not `Block(todo:`, because
   `Review.swift` splits the call across lines and a new call site might too.
   The leading character class skips `hasOpenBlock(`, `BlockView(` and the
   like.
3. In the running app (iOS simulator and Mac), **starting from an empty
   store**, capture a task, open Plan directly (nothing to review, so
   `PlanView` is not showing `ReviewView`, `PlanView.swift:28`), create the
   task's first block by any path PR 2 ships on that platform (drag onto the
   timeline, or "Add to Tomorrow" if spike S4 sent iPhone to the fallback),
   and the block is still there after a relaunch. Both the Mac and the iOS
   simulator must pass; record which path each used. An
   already-seeded store doesn't count: it only proves planning works after a
   review, not that a new user can create their first block (eng review O1).

Once the gate holds, the slice deletes the seed, its launch hook and its
tests, and ticks the Foundation item (`docs/TODOS.md:13`).

### Not in this slice

- A replacement fixture or a "seed tomorrow" launch argument (see Decisions).
- Cleaning sample data out of stores that were already seeded (see Risks).
- Editing historical plans that mention `-seedToday` (see below).

## Constraints from the repo

- **The project is generated** from `project.yml`, and `DailyPlanner.xcodeproj/`
  is gitignored (`.gitignore`). The generated `project.pbxproj` lists
  `DebugSeed.swift` in **both** targets: the app, and the hostless tests,
  which compile all of `DailyPlanner/Support`. After deleting the file, run
  `xcodegen generate`, or Xcode fails with a missing build input. The
  regenerated project isn't committed.
- **Tests are hostless**: `DailyPlannerTests` compiles only `DailyPlanner/Models`
  and `DailyPlanner/Support`. That is why `DebugSeed` lives in Support.
- **Deployment targets: iOS 26, macOS 15.** No API changes in this slice.
- **macOS `xcodebuild test` needs `CODE_SIGNING_ALLOWED=NO`** (no dev team yet).
- **Plan Tomorrow schedules tomorrow, not today** (SPEC §3 Step 2). See
  "Hand-checking after the seed is gone".

## Changes

| File | Change |
| --- | --- |
| `DailyPlanner/Support/DebugSeed.swift` | Delete the whole file (`#if DEBUG` … `#endif`). |
| `DailyPlanner/DailyPlannerApp.swift:33-41` | Delete the whole `#if DEBUG` … `#endif` block at the end of `init`, which checks `DebugSeed.launchArgument` and calls `seedTodayIfEmpty`. Nothing else in `init` changes. |
| `DailyPlannerTests/TodayBlocksTests.swift:228-264` | Delete `#if DEBUG`, `@Suite("Debug seed") struct DebugSeedTests` (6 tests) and the closing `#endif`. Find it by the `@Suite("Debug seed")` symbol, not the line range: block drag (#14) added tests above it, and lines 139-175 are now the live "Move and resize" tests. Also drop the blank line before it. Leave the imports alone: Swift doesn't warn about unused ones, and trimming them isn't this slice's job. |
| `docs/TODOS.md:13` | Tick "Remove the `-seedToday` debug seed …". |
| `DailyPlanner.xcodeproj` (local, ignored) | Regenerate with `xcodegen generate`. |

Checked, nothing to change:

- `project.yml`: no reference to the seed. Support is included as a folder.
- Shared scheme `xcshareddata/xcschemes/DailyPlanner.xcscheme`: all three
  `<CommandLineArguments>` blocks are empty. It's generated and ignored too.
- The worktree has no `.claude/launch.json`, `scripts/` or CI config.
- Previews: each builds its own in-memory store (`TodayPreview`,
  `PlanPreview`), but since calendar events (#22) `TodayPreview` samples its
  events with `DebugSeed.event` and `allDayEvent`. Those helpers must move
  before the file goes, and `-seedEvents` needs a decision.
- `DailyPlannerTests/DerivedStateTests.swift` `Store` is a shared helper with
  no tie to the seed. No other test calls `DebugSeed`.
- Historical plans stay as written: `docs/plans/today-timeline-blocks.md`
  (created the seed, R6/R9), `evening-review.md` (R10, verification with
  `-seedToday`) and `today-block-drag.md` (verification, P8). They record
  how those slices were checked at the time. Rewriting them would falsify
  the record. `-seedToday` stays in them as history.

## Test coverage that goes away

| `DebugSeedTests` test | Covers | Elsewhere? | Verdict |
| --- | --- | --- | --- |
| `seedsTodaysBlocksIntoAnEmptyStore` | seed inserts N blocks, timed and anytime; `Block.timeline` and `Block.anytime` return them; one of each is done | `Block.timeline`, `Block.anytime` and `markDone` are tested elsewhere in `TodayBlocksTests` | disappears |
| `anytimeSeedFillsTheStrip` | enough anytime samples for the strip to overflow | the samples and `anytimeCount` exist only in `DebugSeed` | disappears with the code |
| `eventSeedDrawsAtAnyHour` | sample events stay on the day and draw | the samples exist only in `DebugSeed` | disappears with the code |
| `seedStaysWithinTheDay` | slide-to-fit shift (`24 * 60 - latest`) | that math exists only in `DebugSeed` | disappears with the code |
| `storeWithTodosButNoBlocksGetsNothing` | empty-store guard (todos) | the guard exists only to keep sample data off real data | disappears |
| `storeWithBlocksGetsNothing` | empty-store guard (blocks) | same | disappears |

Nothing moves. No test depends on `DebugSeed` indirectly. The Plan Tomorrow
slice brings its own tests for block creation (start minute and day bounds).

## Hand-checking after the seed is gone

Plan Tomorrow puts blocks on **tomorrow's** timeline. Once the seed is gone,
the running app has no way to put blocks on *today* the same day. That
affects the hand checks for the Today timeline, block drag and reviewing
today. What replaces the seed:

- **Same-day visual checks: the existing previews.** `TodayView` (Past and
  done, light/dark/xxxLarge/accessibility1, Overlaps, Short blocks, Edge of
  range, Empty day, Fixed day), `PlanView` (Today, dark, accessibility3,
  Re-review 1 of 2, All reviewed) and `DayTimeline` (6–24, 9–17). Together
  they cover everything the seed's samples did: missed, current, upcoming,
  done, an overlap and short back-to-back blocks.
- **Real-app checks: the Plan Tomorrow flow, one day later.** Plan tomorrow,
  then check Today and the review the next day. Or plan, then move the
  simulator's or the Mac's date forward. The evening review's "Tomorrow"
  outcome also carries blocks forward.

## Risks

- **A saved `-seedToday` launch argument** (in someone's local scheme, which
  is ignored by git) becomes a harmless no-op. Nothing reads it any more.
- **Stores that were already seeded keep the sample tasks** ("Morning run",
  "Groceries", …) and their blocks. Removing the code doesn't clean them up.
  To start fresh by hand:
  - Mac: delete `~/Library/Application Support/de.lucaveh.DailyPlanner/DailyPlanner.store`
    and its `-shm`/`-wal` files.
  - iOS simulator: delete the app.

  This doesn't block the slice.
- **Today's empty state points at the Plan tab** (`TodayView.swift:81`, "Plan
  your day from the Plan tab."), but Plan Tomorrow schedules tomorrow. With
  the seed gone, following that hint leaves Today empty. That copy belongs to
  the Plan Tomorrow slice, not this one (eng review O2).
- **Forgetting `xcodegen generate`** leaves a stale `project.pbxproj` that
  still references the deleted file, so the build fails. The fix is to
  regenerate.

## Verification

- `grep -rn "DebugSeed\|seedToday" DailyPlanner DailyPlannerTests project.yml`
  returns nothing.
- `xcodegen generate`, then:
  - `xcodebuild test -scheme DailyPlanner -destination platform=macOS CODE_SIGNING_ALLOWED=NO`
  - the same on an iOS 26 simulator.
  - T12's own diff removes exactly the 4 `DebugSeedTests` tests and no
    others. PR 2 adds tests too, so compare against the run right before T12,
    not against `main`. No failures.
- Debug build for iOS and macOS, launched with and without `-seedToday`: the
  app starts and nothing is inserted into an empty store.
- Previews listed above still render.

## Tasks

- [x] **T0**: Confirm the gate (three conditions under Goal). Per U2 this slice ships as **T12 of the Plan Tomorrow PR 2** (`docs/plans/plan-tomorrow.md`), not as its own PR, so the gate is checked on that branch right after its T11.
- [x] **T1**: Delete `Support/DebugSeed.swift`, the `#if DEBUG` hook in `DailyPlannerApp.init`, and `DebugSeedTests` with its guards.
  - Files: `DailyPlanner/Support/DebugSeed.swift`, `DailyPlanner/DailyPlannerApp.swift`, `DailyPlannerTests/TodayBlocksTests.swift`
  - Verify: `xcodegen generate`, the grep and both test runs above.
- [x] **T2**: Tick `docs/TODOS.md:13`.
  - Verify: the diff shows one box ticked.

## Decisions not settled by the repo

- **Same-day seeding: settled (U1, accepted).** Real-app checks of Today and
  block drag lag a day behind planning (or need a date change); previews cover
  same-day checks. No replacement seed.

## Eng review (2026-11-01)

Reviewed with `/gstack-plan-eng-review` against `main` @ 28cfd1a. The user
asked for one report at the end, so I didn't stop for per-finding questions.
Factual fixes and a tighter gate check went into the plan above. Choices that
belong to the user are listed under "Unresolved decisions".

### Scope Challenge

Scope accepted as-is: 3 files edited or deleted plus TODOS, no new types. The
complexity gate doesn't trip.

Premises checked against the code:

| Premise | Receipt | Verdict |
| --- | --- | --- |
| Seed hook is lines 33-41 of `init` | `DailyPlannerApp.swift:33-41` | true |
| `DebugSeedTests` spans 139-175, 4 tests | `TodayBlocksTests.swift:139-175` | true |
| `Review.swift` creates a `Block` across lines | `Review.swift:158-160` | true |
| Gate grep only hits previews today | `TodayView.swift:100`, `PlanView.swift:115,123` | true |
| `.xcodeproj` is gitignored and Support is compiled by tests | `.gitignore:1`, `project.yml:44-45` | true |
| Mac store path | `DailyPlannerApp.swift:18-23` | true |
| Plan Tomorrow schedules tomorrow only | `docs/SPEC.md:73-75` | true |

Unverified: 0.

```
REALITY: premise-table pass 7 claims, unverified=0 DailyPlannerApp.swift:33
REALITY: already-done pass seed still present on main 28cfd1a DailyPlanner/Support/DebugSeed.swift:8
REALITY: surface-check pass xcodegen/xcodebuild flags match prior plans docs/plans/today-block-drag.md:325
REALITY: binding-decisions pass no branch decisions; plan honours R9 "remove once Plan Tomorrow can create blocks" docs/plans/today-timeline-blocks.md:677
REALITY: numbers pass "drops by exactly 4" = 4 @Test in DebugSeedTests [measured] DailyPlannerTests/TodayBlocksTests.swift:147
REALITY: deferred-asks pass no linked issue docs/TODOS.md:13
REALITY: pr-count finding one extra PR unless folded into Plan Tomorrow (U2) docs/TODOS.md:13
```

### 1. Architecture

`[P2] (confidence: 9/10) PlanView.swift:27` — `if let day = unreviewed.first { ReviewView(...) }`. Plan shows Review whenever any day is unreviewed, so a seeded store tests a different path than a fresh install. The original gate condition 3 accepted either. (Found by the outside voice.)
Disposition: accepted as a tighter gate check. Condition 3 now requires an empty-store walkthrough.

### 2. Code quality

No issues found. Deleting the whole `#if DEBUG` blocks, with no partial edits, is the smallest clear change.

### 3. Tests

```
CODE PATHS                                   USER FLOWS
[-] DebugSeed.seedTodayIfEmpty (deleted)     [+] Launch, empty store, no seed arg
  ├── empty-store guard ×2 → tests deleted     └── [manual] app starts, store stays empty
  ├── slide-to-fit       → test deleted      [+] Launch with stale -seedToday arg
  └── insert N blocks    → test deleted          └── [manual] no-op, nothing inserted
[~] DailyPlannerApp.init (#if DEBUG removed) [+] First block via Plan Tomorrow
  └── container creation unchanged               └── [gate] covered by Plan Tomorrow's own tests
COVERAGE: no new behavior; 4 tests retire with the code they test.
```

Tests to retire: the 4 `DebugSeedTests`, which go with the code. No new tests:
the slice adds no behavior, and the only regression risk (`init` failing
without the hook) is caught by the launch check under Verification.

### 4. Performance

No issues found. This slice only removes code.

### Outside voice

Codex (gpt-6-astra, plan-review) completed:

- O1 Medium: the gate doesn't prove a fresh install can reach planning. Confirmed at `PlanView.swift:27`. Accepted (see Architecture).
- O2 Low: `TodayView.swift:64` "Plan your day from the Plan tab." contradicts a tomorrow-only Plan. Confirmed. It's out of scope here, so it's recorded under Risks and as U3.

### NOT in scope

- A replacement seed or fixture (U1 decides whether one is wanted).
- Cleaning up stores that were already seeded: it's a manual step and doesn't block anything.
- Today's empty-state copy, which belongs to Plan Tomorrow (U3).

### What already exists

Previews (`TodayPreview`, `PlanPreview`, `DayTimeline`) already cover every
state the seed's samples did, so nothing is rebuilt.

### Failure modes

- Stale `project.pbxproj` after deleting the file: the build fails loudly, and the fix is `xcodegen generate`. Not silent.
- Seed removed before Plan Tomorrow can create a first block: the app has no blocks and features can't be checked by hand. The empty-store gate prevents this.

Critical gaps: 0.

### Parallelization

Sequential implementation, no parallelization opportunity.

### Unresolved decisions (at review time; answered under "Decisions (answered)")

- **U1:** keep same-day seeding or accept the one-day lag? After removal, real-app checks of Today, block drag and today's review lag one day behind planning. Options: (A) accept it and use previews for same-day checks, which is the plan's assumption and my recommendation, because the seed was always a bridge; (B) keep `-seedToday` permanently as a QA tool; (C) add a debug-only "seed tomorrow".
- **U2:** separate PR, or the last task of the Plan Tomorrow PR? Folding it in removes one gate and one PR, and the gate is then trivially met. I recommend folding it in.
- **U3:** add a TODO, or fold the `TodayView.swift:64` empty-state copy fix into Plan Tomorrow's plan? I recommend folding it into Plan Tomorrow.

### Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 emitted, 0 unverified premises
- Architecture Review: 1 issue found
- Code Quality Review: 0 issues found
- Test Review: diagram produced, 0 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed (U3), not yet answered
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 3 in this review
- Outside voice: codex, completed (2 findings)
- Parallelization: 1 lane, sequential
- Lake Score: N/A (no scored answers)

### Decisions (answered)

Answer: user, 2026-11-02, "Accept all" (the recommended answer for every open decision).

- **U1:** accept the one-day lag and use previews for same-day checks. No replacement seed.
- **U2:** ship as the last task (T12) of the Plan Tomorrow PR 2, not as a separate PR.
- **U3:** the `TodayView.swift:64` empty-state copy is fixed in the Plan Tomorrow slice (its C2, task T8).

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex via `/plan-eng-review` | Independent 2nd opinion | 1 | completed | 2 findings (1 accepted, 1 deferred to U3) |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open | 1 issue, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review, completed, 2 findings (O1 accepted, O2 → U3).
- **VERDICT:** all decisions answered; the 1 finding was applied. Status stays issues_open, because issues were found, but nothing is pending. Ready to implement once the gate holds.

NO UNRESOLVED DECISIONS
