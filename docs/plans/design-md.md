# Plan: Create DESIGN.md and fold the style values into it

> **Superseded, 2026-11-18:** done by Phase 2 of `docs/plans/design-pass.md`
> without `/design-consultation`. See `DESIGN.md` and
> `DailyPlanner/Views/Tokens.swift`. Kept as a record.

Branch: `claude/foundation-todos-planning-b9cd42` · Base: `main` @ 28cfd1a

> **Status, 2026-11-02:** `main` moved after this plan was written (block drag
> #14, backlog reorder #17, capture save error #18), and this branch merged
> `main` @ 281a511. The gate text and open decisions below reflect that. The
> inventory is still the 28cfd1a snapshot (T0 re-runs it), and the eng review
> section is a dated record of the review against 28cfd1a.

## Goal

**Gate: this cannot start until Backlog capture and Plan Tomorrow have UI**
(`docs/TODOS.md` Foundation, line 15). Backlog capture is met; Plan Tomorrow
(§3 Step 2) hasn't started. Its two panes, iPhone drawer, drag onto a
timeline and capacity bar are v1's densest design problems; a system written
without them would be redone for them. The gate is met when, on `main`:

1. All four §3 Step 2 items are ticked. This prints nothing:
   `grep -nE '^- \[ \] (Two-pane layout|Drag a task from the backlog|Ask for an estimate on drop|Capacity bar)' docs/TODOS.md`
   The capacity bar counts once its UI ships, even if "free" doesn't yet
   subtract calendar events: the gate is "have UI", and EventKit
   (`docs/TODOS.md:42`) is its own slice (eng review O1).
2. The four §1 capture items are ticked (quick entry, duration buttons,
   detail, checklist; already true at 28cfd1a). The other two §1 items,
   drag-to-reorder and the save-failure message, shipped after 28cfd1a (#17,
   #18). T0 inventories their values, including the save message's
   hard-coded `.red`, `BacklogStyle.saveErrorFont` and the
   `exclamationmark.triangle.fill` glyph (`BacklogView.swift:182-184`).
3. The Plan Tomorrow view (in `PlanView` or wherever that slice puts it) has
   previews at iPhone width (drawer) and iPad/Mac width (two panes) with the
   capacity bar showing.

**Early work: do the inventory now, and nothing else.** The inventory below
is a snapshot at 28cfd1a, made as part of this plan: no code changes, no
early consultation. T0 re-runs it at gate time, because Plan Tomorrow will
add values. Rejected: running the consultation now and extending it later
(Q-final would reopen for the hardest screens, against the gate's intent),
and merging duplicates now (pressed opacity, choice animation, 44 pt), which
would pick token names and scales before the consultation does.

One request to the Plan Tomorrow slice: keep its visual values in a style
enum with the same header comment (`PlanStyle`, or additions to
`TimelineStyle`), not inline. Then T0's grep finds them.

### Not in this slice

- The code refactor to shared tokens, and applying any changed values (a new
  accent, different radii) to the views: one follow-up TODO ("Folding in").
- `/design-html`, `/design-review` or mockups of screens that don't exist yet.

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `Models` and `Support`. The style enums live in `Views/`, so previews and
  manual checks are their only verification.
- **iOS 26, macOS 15.** Liquid Glass exists only on iOS 26, so glass can't be
  a cross-platform token.
- **Generated project** (`xcodegen generate`, `.xcodeproj` gitignored).
  `.gstack/pregate.json` runs the macOS test build (`CODE_SIGNING_ALLOWED=NO`)
  on any `DailyPlanner/**` change, comments included.
- **SPEC binds the visual language:** a timeline "like Calendar's day view",
  a **red now-line**, overlaps side by side, muted past blocks, greyed
  calendar events, "Stay lean".
- **Doc layout:** `domain.md` puts `CONTEXT.md` (not yet written) at the
  root; the skill looks only for a root `DESIGN.md`.

## Inventory (snapshot at 28cfd1a)

> Taken before #14, #17 and #18, and line numbers below are from 28cfd1a.
> T0 re-runs it. Known additions since then: `TimelineStyle`'s drag values
> (lift, drop, cancel, ghost-fade and step animations, origin opacity, lift
> shadow and stroke, grabber size and inset, hold duration, Mac drag
> threshold) and the save-failure message's `.red`, `saveErrorFont` and
> warning glyph.

The three `*Style` files plus inline values in `DayTimeline`, `BlockView`,
`TodayView`, `BacklogView`, `ReviewView`, `TodoDetailView`, `RootView`, `PlanView`.

| Kind | Values today | Where |
| --- | --- | --- |
| Spacing (pt) | 1, 2, 3, 4, 6, 8, 10, 12, 20, and the default `.padding()` | Timeline: vertical pad 3 (short 1), horizontal 6, column gap 2, content 4, gutter 8, trailing inset 8; `DayTimeline:249` leading 8; now pill 4×1. Backlog: row 12, entry 4, chip gap 4, chip pad 8×6. Review: row 10, line 4, icon gap 4, time button 12×6, popover 20. `.padding()`: quick entry, review footer, Today empty state |
| Scaled sizes (`@ScaledMetric`) | gutter 58, vertical inset 12, 60 pt/hour, full content 44 tall × 120 wide, title min 64, trailing min 52, stepper value 64, glyph column 24, custom value 96 | `DayTimeline:40-46`, the three `*Style` files |
| Hit target | 44 under three names, but not one guarantee: the block checkbox is `min(44, block width)` wide and as tall as the block, so a 15-minute block at 60 pt/hour gives 15 pt (`BlockView.swift:129`). Document it as a dense-timeline exception (eng review O3) | `checkboxHitWidth`, `chipHitHeight` (iOS), `menuSize` |
| Shapes | 5 pt continuous radius (blocks); `Capsule` (chips, time button, now pill, review bar) | `TimelineStyle.shape`, button styles |
| Leading bar | 3 pt: a clipped `Rectangle` on blocks, a `Capsule` on review rows | `BlockFill`, `ReviewRow` |
| Lines | now-line 1 pt red; hour lines `1/displayScale` in `.separator` | `DayTimeline` |
| Colours | accent (`AccentColor.colorset` is **empty**, so system blue); `.red` now-line; `.orange` at 0.8 for missed; `.white` on accent/red; `.background`, `.bar`, `.fill.tertiary`, `.separator`; text `.primary`/`.secondary`/`.tertiary` | everywhere |
| Block states (light / dark) | fill: upcoming accent 0.14/0.28, current 0.24/0.42, missed secondary 0.12/0.26, done secondary 0.08/0.14. Bar: accent, orange 0.8, secondary 0.4 | `TimelineStyle.fill/bar`, reused by `ReviewStyle.bar` |
| Opacity | pressed 0.6 (twice); an hour label near now drops to 0 | Backlog/Review styles, `HourGrid` |
| Type (text styles) | block title `subheadline.medium` (short: `caption2.medium`); times `caption2` mono on the timeline and `caption` mono in review; hour labels `caption` mono; now pill `caption2.semibold` mono; checkbox `body`/`footnote`; chips `subheadline`; marker and hint `caption`; time button `subheadline.medium` mono; ± menu `title3`; custom value `title2` mono; `.headline` (custom editor, detail checklist); `.footnote` (review footer); empty state `subheadline` + `footnote` in `.tertiary` | the style enums, `ReviewView:193,591`, `TodoDetailView:43`, `TodayView:60-66` |
| Dynamic Type | the timeline is capped at `...accessibility1`; previews at xxxLarge, accessibility1, accessibility3 | `DayTimeline:25` |
| Motion | tick `snappy(0.2)`, with Reduce Motion `easeInOut(0.2)`; day change `snappy(0.3)` + `push(.trailing)`, with Reduce Motion `.opacity`; scrolls use the default `withAnimation`; symbol `.replace` (Reduce Motion: opacity); long press 0.3 s | `TimelineStyle`, `ReviewStyle`, `DayTimeline:373` |
| Haptics | `.success` (block done, review finished), `.selection` (chips, checklist) | `BlockView`, `PlanView`, `EstimatePicker`, `TodoDetailView` |
| Glyphs | `checkmark.circle.fill`/`circle`, `circle.dashed` (no estimate), outcome glyphs; tabs `tray`, `calendar.day.timeline.left`, `moon.stars` | `BlockView:102`, `TodoDetailView:181`, `ReviewStyle`, `RootView` |
| Surfaces | `.background(.bar)` behind the quick entry and the review footer; no glass yet | `BacklogView:135`, `ReviewView:210` |

**Duplicated or inconsistent** (the consultation settles each one):

1. Row spacing is 12 in Backlog and 10 in Review. There is no spacing scale:
   nine distinct values.
2. Near-twin capsule styles `EstimateChipStyle` and `ActualTimeButtonStyle`
   differ in padding (8×6 vs 12×6) and selected fill (`Color.accentColor` vs
   `.tint`, which diverge once any tint is set).
3. Times are `caption2` on blocks and `caption` in review.
4. The Today empty state uses `.tertiary`, but a `BacklogStyle` comment calls
   `.tertiary` "too faint to see".
5. The leading bar is a `Rectangle` in one place and a `Capsule` in the other.
6. `pressedOpacity` and `choiceAnimation` are duplicated verbatim;
   `TodayView:39` inlines the same ternary; `TodoDetailView` borrows
   `BacklogStyle`'s helper.
7. The 44 pt target has three names; the chip height and the time button's
   min height apply only on iOS.
8. `DayTimeline:249` hard-codes the 8 pt that `TimelineStyle` names twice.
9. The done/not-done glyph pair is written in three files.
10. `TimelineStyle` is already the shared namespace in practice: Backlog and
    Review read its motion, and Review reads its bar.

## Running `/design-consultation`

The `gstack-design-consultation` skill (`~/.claude/skills/gstack/design-consultation/SKILL.md`
and `sections/proposal-and-preview.md`, read for this plan) is interactive: Q1
(context, research or not), "the one thing someone should remember", a full
proposal with safe choices and at least two creative risks, drill-downs, a
preview (Path A: AI mockups needing the design binary and an image key, which
earlier plans lacked; Path B: an HTML page), then Q-final. It finds no
`PRODUCT.md`/`README.md` here, so the context is handed over. On approval it
writes **root `DESIGN.md`** in the google-labs design.md format (YAML tokens
in `colors`, `typography`, `rounded`, `spacing`, `components`, then prose
sections), **appends a `## Design System` section to `CLAUDE.md`**, and
creates `.gstack/tmp` (in `.git/info/exclude`).

**Hand it this brief** (with the invocation, so Q1 can be answered "context right"):

- `docs/SPEC.md` (principles, screens, device layout) and this plan's
  inventory, re-run at T0.
- Platform: native SwiftUI, one target for iPhone, iPad and Mac; iOS 26 with
  Liquid Glass, macOS 15 without; sidebar-adaptable `TabView`; Dynamic Type
  through the accessibility sizes; system light/dark; Reduce Motion
  fallbacks; haptics on iOS.
- Use scene: the timeline by day, review and planning in the evening, so
  follow the system appearance rather than fix light or dark.

**Pre-empt the skill's web defaults.** Say each of these up front. Each one
conflicts with a rule in the skill:

| Skill default | For this app |
| --- | --- |
| Bans `system-ui`/`-apple-system` as the primary face; verifies Google Fonts/Fontshare | Recommend SF through text styles: custom faces cost Dynamic Type fidelity and bundle weight. The user names SF explicitly, which the skill honours ("comply, state the tradeoff once"). Fonts then need no web verification. |
| Flags "colored left-border on cards" and "a colored edge on a rounded card" as slop | That describes the block's 3 pt bar exactly, and the review rows copy it. It's Calendar's convention. Make keeping or replacing it an explicit user decision, so the proposal doesn't drop it quietly. |
| "Frosted-glass panels as the default surface" | Glass only where iOS 26 already applies it (tab bar, toolbars, sheets), behind availability checks. The Mac falls back to `.bar`/materials. |
| Hex colours and px/rem units | Points; text-style names for type; semantic colours (`accent`, `secondary`, `separator`) with light/dark opacities as values. `gstack-design-md.ts check` validates only the front-matter shape, so these pass. Use hex only for colours the app owns, such as `AccentColor` if one is set. |
| Motion in web ms/easing buckets | SwiftUI springs (`snappy(duration:)`), each with its Reduce Motion fallback, plus haptics. |
| Path B HTML preview | A mood check only. The real check is the preview spike in Xcode (T2). Skipping Phase 5 (option E at Q2) is reasonable. |

**What the user decides during the run:**

- Q1: research or not. If yes, aim it at native planners and calendars
  (Calendar, Things 3, Structured, Fantastical), not websites.
- The memorable thing. SPEC's own line: "review today and plan tomorrow,
  every evening".
- Keep the leading bar? The red now-line stays (SPEC). The accent: system
  blue or an owned colour in `AccentColor`.
- Which creative risks to accept, and the fix for each of inconsistencies 1–9.
- Q-final: the exact `DESIGN.md` and `CLAUDE.md` text.

## What DESIGN.md contains

At the **repo root**, beside the future `CONTEXT.md`, where the skill and the
gstack review skills look. The skill's format, with this content:

- **Tokens:** `colors` (accent, now-line, warning for missed, block-state
  fills and bars as light/dark pairs, separator, surface); `typography`
  (text style + weight + monospaced digits per role); `rounded` (block,
  capsule); `spacing` (one scale replacing the nine values); `components`
  (block, now-line, estimate chip, actual-time button, row).
- **Overview:** north star, the memorable thing, mode per surface (Backlog,
  Today, Plan: Operate; review: closer to Read).
- **Colors:** the block states, including future greyed calendar events; why
  dark mode doubles the opacity; white-on-accent contrast.
- **Typography / Layout:** SF text styles, monospaced times, Dynamic Type
  caps; tab bar vs sidebar, Plan panes vs drawer, timeline geometry, hit
  targets per platform.
- **Elevation, Shapes, Components:** glass on iOS 26 only with Mac
  fallbacks, the drag lift; each component's pressed, selected, disabled,
  drag, empty, error and long-title states.
- **Motion, Do's and Don'ts:** springs with their Reduce Motion fallbacks,
  long press, haptics; checkable rules such as "no inline literals in views".
- **Extra section "Code mapping":** token → Swift constant, each marked
  *matches* or *pending follow-up*. This is the fold: every inventory row
  lands on a token or a documented exception.

## Folding in

**Recommendation:** this slice folds the values into **DESIGN.md**, which is
what the TODO asks. The code follows in a new Foundation TODO, "Adopt
DESIGN.md tokens: shared token namespace, per-feature styles read it": one
shared namespace in `Views/` with only cross-feature values (spacing scale,
hit target, pressed opacity, motion pair with a `choice(reduceMotion:)`
helper, bar width, block-state colours, checkbox glyphs). Values merge only
where the consultation decided they should match. A difference that serves a
role (dense timeline times vs. review times, an optional estimate chip vs. a
confirmation button) stays and is recorded as such. `ActualTimeButtonStyle`
keeps its single-style workaround for the iOS 26 stuck-glass bug
(`ReviewStyle.swift:73-76`) whatever happens to the chip (eng review O2). The
`*Style` enums stay, keep feature geometry
(`shortMinutes`, `fullContentMinHeight`, `adjustments`, editor widths) and
read the shared tokens for the rest. One merged enum was rejected: feature
geometry isn't design-system material, and it would grow with every screen.

Why split: the consultation may change values, which need their own full
preview pass, and this slice's risk is taste while the follow-up's is
regressions. Until it lands, the *pending* markers show where DESIGN.md and
the code disagree.

## Files

| File | Change |
| --- | --- |
| `DESIGN.md` (new, root) | Written by the skill at Q-final, including the Code mapping section drafted in T2 |
| `CLAUDE.md` | The skill's `## Design System` section. Review its wording at Q-final. |
| `docs/TODOS.md` | Tick line 15. Add the follow-up TODO. |
| `.gstack/tmp`, `.git/info/exclude` | Created by the skill. Not committed. |

## Verification

- `bun --no-env-file --config=/dev/null run ~/.claude/skills/gstack/bin/gstack-design-md.ts check DESIGN.md`
  prints `DESIGN_MD_FORMAT: spec`. `… tokens DESIGN.md` reports no
  `DESIGN_MD_TOKEN_REF_INVALID`.
- Coverage: every row of the T0 inventory and each of the inconsistencies
  1–9 appear in Code mapping as a token or an exception.
- Preview spike before Q-final, only for values the proposal changes: set
  them in the style enums locally and check Today (Past and done in light,
  dark, xxxLarge, accessibility1; Overlaps; Short blocks), Plan (Today, dark,
  accessibility3), Backlog (Empty, Tasks) and the Plan Tomorrow previews, at
  iPhone and Mac widths; Reduce Motion on in the simulator for the tick and
  day push; white-on-accent contrast if the accent changes. `git restore`
  the enums afterwards; nothing from the spike is committed. Also set an
  owned accent in `AccentColor.colorset` locally if one is proposed, and
  include the `TodoDetailView` previews (it uses the shared controls).
  Proposals the spike can't exercise (replacing the leading bar's structure,
  extra glass surfaces) are approved at Q-final as direction only, marked
  *pending follow-up* in Code mapping, and checked natively in the follow-up
  (eng review O4).
- No Swift file changes, so the pregate build isn't triggered. The `*Style`
  header comments move to the follow-up: until it lands, "implements
  DESIGN.md's tokens" would be false for the *pending* values.

## Risks

- **Web-shaped output** (web fonts, hex, px, HTML preview): reject any token
  with no SwiftUI equivalent; the pre-emption table is the guard.
- **Calendar conventions flagged as slop** (leading bar, dense timeline):
  SPEC wins; record the exception under Do's and Don'ts.
- **Path A costs paid image calls** or the design binary is missing: prefer
  Path B or skip the preview.
- **DESIGN.md drifts from the code** until the follow-up lands: the
  *pending* markers, and queue the follow-up next.
- **The skill edits the checked-in `CLAUDE.md`**, which every agent reads:
  keep its section to three lines.

## Tasks

- [ ] **T0**: Confirm the gate (the three checks under Goal) on `main` and
  rebase. Re-run the inventory and update the table:
  ```sh
  grep -nE '\.font\(|Font\.|\.opacity\(|cornerRadius|Capsule|padding\(|spacing: *[0-9]|frame\(|Color\.|accentColor|\.tint|Animation|withAnimation|\.transition\(|ScaledMetric|dynamicTypeSize|sensoryFeedback|systemName|systemImage|glassEffect|minimumPressDuration' DailyPlanner/Views/*.swift
  ```
  The grep finds call sites, not declarations (`rowSpacing = 12`,
  `barWidth = 3`, glyph names), so also read every `*Style.swift` (and any
  new Plan Tomorrow style file) in full and map each constant individually
  (eng review O5).
- [ ] **T1**: Run `/design-consultation` with the brief and pre-emptions.
- [ ] **T2**: Preview spike for changed values; draft Code mapping into the
  proposal, so Q-final approves the file as committed.
- [ ] **T3**: Q-final; run `check` and `tokens`.
- [ ] **T4**: TODOS: tick line 15, add the follow-up (which also owns the
  `*Style` header comments).

## Decisions not settled by the repo

- Keep the block's leading bar, or signal state by tint alone?
- The accent: system blue, or an owned colour in `AccentColor.colorset`?
- SF only, or a display face for headings? (Recommended: SF only.)
- Which iOS 26 surfaces get glass beyond the system defaults? (Mac: none.)
- How to write semantic colours and light/dark pairs in the YAML tokens.
- ~~Should the save-failure message (§1) wait for DESIGN.md's error colour?~~
  Moot: it shipped in #18 with a hard-coded `.red`. Code mapping maps it like
  any other inline value.

## Eng review (2026-11-02)

Reviewed with `/gstack-plan-eng-review` against `main` @ 28cfd1a. The user
asked for one report at the end. Corrections and tighter verification went
into the plan above, tagged "eng review O1–O5". Choices for the user are under
"Unresolved decisions". The six design decisions above are made *during* the
consultation run by design, so they don't block this review.

### Scope Challenge

Scope accepted as-is. The deliverable is docs only: `DESIGN.md`, a
`CLAUDE.md` section and TODOS. No new types, so the complexity gate doesn't
trip. One reduction was applied: the `*Style` header-comment edits move to the
follow-up (E1), so this slice changes no Swift.

| Premise | Receipt | Verdict |
| --- | --- | --- |
| `AccentColor.colorset` is empty | `Assets.xcassets/AccentColor.colorset/Contents.json` (no colour) | true |
| `pressedOpacity`/`choiceAnimation` duplicated | `BacklogStyle.swift:24,35`, `ReviewStyle.swift:42,68` | true |
| Backlog calls `.tertiary` too faint | `BacklogStyle.swift:13` | true |
| Timeline Dynamic Type cap | `DayTimeline.swift:25` | true |
| Pregate builds on any `DailyPlanner/**` change | `.gstack/pregate.json` guard `xcodebuild-macos-tests` | true |
| The skill appends `## Design System` to CLAUDE.md, validator path | `design-consultation/sections/proposal-and-preview.md` "update CLAUDE.md", `bin/gstack-design-md.ts` exists | true |
| Gate grep prints the four open items today | `docs/TODOS.md:60-63` | true |
| One 44 pt hit target | `BlockView.swift:129` `min(checkboxHitWidth, size.width)` × block height | **false**, now corrected (O3) |

Unverified: 0.

```
REALITY: premise-table finding 8 claims, 1 false (hit target), unverified=0 DailyPlanner/Views/BlockView.swift:129
REALITY: already-done pass no DESIGN.md on main 28cfd1a docs/TODOS.md:15
REALITY: surface-check pass gstack-design-md.ts check/tokens exist ~/.claude/skills/gstack/bin/gstack-design-md.ts
REALITY: binding-decisions pass none on branch; honours TODO "once Backlog capture and Plan Tomorrow have UI" docs/TODOS.md:15
REALITY: numbers pass "nine distinct spacing values" re-counted from inventory row [measured] docs/plans/design-md.md:65
REALITY: deferred-asks pass no linked issue; TODO's "fold TimelineStyle values" covered by Code mapping docs/TODOS.md:15
REALITY: pr-count pass one docs PR plus one follow-up TODO (not a PR in this wave) docs/plans/design-md.md:176
```

### 1. Architecture

- `[P2] (confidence: 9/10) docs/TODOS.md:63` "Capacity bar … (free = visible hour range minus calendar events)". Requiring all four Plan Tomorrow items quietly made EventKit (`TODOS.md:39`) a prerequisite. (Outside voice, O1.) Disposition: the gate now says the capacity bar's UI counts without calendar subtraction. This is U2, for the user to confirm.
- `[P2] (confidence: 8/10) docs/plans/design-md.md` (former Files row) "Header comments only: … → implements DESIGN.md's tokens". That comment would be false for values marked *pending follow-up*, and touching Swift triggers the 15-minute pregate build for a comment. (E1, Claude.) Disposition: moved to the follow-up.

### 2. Code quality

- `[P2] (confidence: 8/10) ReviewStyle.swift:73-76` "swapping between the two system styles replaces the button mid-tap, and on iOS 26 the new one stays stuck in its pressed glass shape". The follow-up's "one capsule button style replacing the twins" would bulldoze a documented workaround. It also treated role-based differences as defects. (O2.) Disposition: the follow-up merges only values the consultation decided should match, and the workaround stays.

### 3. Tests

```
CODE PATHS                         USER FLOWS
(no Swift changes in this slice)   [+] Consultation → Q-final → DESIGN.md
                                     ├── [check] gstack-design-md.ts check → DESIGN_MD_FORMAT: spec
                                     ├── [check] tokens → no DESIGN_MD_TOKEN_REF_INVALID
                                     ├── [manual] Code mapping covers every T0 constant (O5: read declarations)
                                     └── [manual] preview spike: Today, Plan, Backlog, TodoDetail (O4), Plan Tomorrow
COVERAGE: docs-only; verification is the validator plus the preview spike. No unit tests apply.
```

- `[P2] (confidence: 9/10)` T0 grep `\.font\(|…|padding\(|spacing: *[0-9]…` matches call sites, not declarations like `static let pressedOpacity: Double = 0.6` (`BacklogStyle.swift:24`). (O5.) Disposition: T0 now reads every style file in full.
- `[P2] (confidence: 8/10)` The preview spike edits only the style enums, so it can't exercise an asset accent, a restructured bar or new glass. Task detail was missing from the matrix. (O4.) Disposition: the spike now covers the accent asset and TodoDetail. Changes it can't exercise are approved as direction only and marked pending.

Tests to retire: none.

### 4. Performance

No issues found.

### Outside voice

Codex (gpt-6-astra, plan-review) completed with 5 Medium findings (O1–O5). All
five were confirmed in the code and folded in: O1 as a gate clarification, now
U2; O2–O5 as corrections and tighter verification.

### NOT in scope

- The token refactor and any value changes in views: the follow-up TODO.
- `*Style` header comments: the follow-up.
- EventKit: its own slice (§2).

### What already exists

`TimelineStyle` already acts as the shared namespace: Backlog and Review read
its motion, and Review reads its bar. The follow-up builds on that and doesn't
start from scratch.

### Failure modes

- The skill emits web-shaped tokens (hex, px, web fonts): caught by the pre-emption table and the user's Q-final, not silently.
- DESIGN.md drifts from the code before the follow-up: visible through the *pending* markers.
- The skill's `CLAUDE.md` section bloats every agent's context: reviewed at Q-final.

Critical gaps: 0.

### Parallelization

Sequential implementation, no parallelization opportunity. It's one interactive skill run.

### Unresolved decisions (at review time; answered under "Decisions (answered)")

- **U1:** where to record the request that Plan Tomorrow keep its visual values in a style enum? It lives only in this plan today. Recommend: put it in Plan Tomorrow's plan when that's written, or as a one-line note under TODOS §3 Step 2 now.
- **U2:** confirm the gate reading: the capacity bar counts without EventKit (applied). The alternative is to wait for EventKit too.

### Completion summary

- Step 0: Scope Challenge — scope accepted as-is (header comments moved to the follow-up)
- Reality rows: 7/7 emitted, 0 unverified premises, 1 false premise corrected
- Architecture Review: 2 issues found
- Code Quality Review: 1 issue found
- Test Review: diagram produced, 2 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed (U1), not yet answered
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 2 in this review
- Outside voice: codex, completed (5 findings)
- Parallelization: 1 lane, sequential
- Lake Score: N/A (no scored answers)

### Decisions (answered)

Answer: user, 2026-11-02, "Accept all" (the recommended answer for every open decision).

- **U1:** the request that Plan Tomorrow keep its values in a style enum is recorded in `docs/plans/plan-tomorrow.md` (its C3, `Views/PlanStyle.swift`).
- **U2:** the capacity bar counts for the gate once its UI ships, without EventKit (as written under Goal).

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex via `/plan-eng-review` | Independent 2nd opinion | 1 | completed | 5 findings, all folded in |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open | 5 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review, completed, 5 findings (O1–O5), all confirmed and applied.
- **VERDICT:** all decisions answered; the 5 findings were applied. Status stays issues_open, because issues were found, but nothing is pending. Ready once the gate holds. A design review is still recommended, since this is UI scope.

NO UNRESOLVED DECISIONS
