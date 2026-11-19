# Plan: Design pass before 0.1.0

Base: `main` @ a8a23bb · Brief from `/impeccable shape`, 2026-11-18

This is the brief every design session works from. The critique snapshot it
draws on lives in `.impeccable/critique/`, which git ignores, so every finding
that matters is copied in here.

## Why

The owner wants a first release where the workflow and the look feel
finished, the kind of app a stranger would call clean on first use. The
critique of Backlog, Today, Plan and Review (iOS Simulator, iPhone 18 Pro and
iPad Pro 11", light and dark; the Mac was not run) scored **24/40**
(Acceptable). Interaction craft was already high: haptics, Reduce Motion,
VoiceOver actions, 44 pt targets. Visual craft and the evening session
were not.

## Brief

### 1. Job and audience

- Every surface is a working screen (Operate): the visitor completes a task.
  Patterns the user already knows earn their place, and character shows in
  the details.
- The owner uses it daily on iPhone, iPad and Mac, in light and dark. App
  Store strangers are a real case: first run, empty store, no idea of the
  evening habit.
- Two scenes: quick capture during the day on whatever device is at hand,
  and the evening session (Review, then Plan), often on iPhone.

### 2. Outcome and proof

- Each area holds up beside its reference app:
  - **Backlog** next to **Things 3**: capture, row rhythm, completion.
  - **Today and Plan's timeline** next to **Apple Calendar** (precision: grid,
    now-line, events) and **Structured** (blocks read as clear, finishable
    tasks).
- The evening session has a presence during the day and an ending: after
  Finish you see **tomorrow's shape** (calendar plus carried blocks, free time)
  before planning.
- A stranger's first minute teaches the rhythm (capture, plan in the
  evening, review).
- Proof: a re-run of `/impeccable critique` scores 32/40 or more with no P1
  left, plus side-by-side screenshots against the reference apps.

### 3. Selected direction

**Apple-native, at full craft:** the category standard, played straight
(chosen over Strip Bay, Station Timetable and Split-Flap Concourse). No
custom world and no costume. **Crisp and precise** is expressed only through:

- **One chosen accent**, not default system blue. It goes only on things
  you can act on and on upcoming or current blocks; state uses the system
  orange and grey.
- **A real type scale on SF Pro**, with tabular numerals wherever a time or
  duration appears.
- **States legible without colour**: done, missed, upcoming and current
  differ by fill and outline weight as well as hue.
- **Snappy motion**: short and settled, no overshoot or bounce, with a
  crossfade under Reduce Motion.
- **One spacing unit**, related to the 15-minute grid, behind the paddings.

The first proof is **Backlog capture**: typing a task, return, the row
landing in place, the field ready again. It should feel as finished as
Things 3 before any other screen moves.

### 4. Scope and boundaries

- In scope: all four areas (Backlog, Today, Plan, Review), Settings where it
  touches them, and onboarding, on iPhone, iPad and Mac, in light and dark.
  Every critique finding below.
- Untouched:
  - The product rules in `docs/SPEC.md`: blocks never move by themselves,
    the timeline reads like Calendar's day view, and capture requires
    nothing.
  - The data model and existing behaviour.
  - The accessibility guarantees: Dynamic Type, VoiceOver actions for every
    drag, Reduce Motion, 44 pt targets.
  - The plain, literal copy voice.
- Anti-goals: no gamification (streaks, confetti, scores, badges), no
  custom navigation, controls or chrome, and no decoration that competes
  with tasks and times. The app follows the system appearance; it has no
  forced evening theme.

### 5. States and ranges

- **Backlog:** 0, around 7, and 200+ tasks. Titles of one or two lines.
  Estimates from none through 15m up to 10h 45m.
- **Day:** 0 to 15 blocks, overlaps up to 4 columns, 0 to 6 timed events,
  0 to 5 all-day events, 0 to 8 Anytime rows. Past, current, done and
  missed blocks, and Free events.
- **Review:** 1 to 3 unreviewed days, a day with every block done, and a
  day with none done.
- **Calendar access:** first run without permission, permission denied,
  permission granted.
- **Display:** Dynamic Type up to AX5 (the timeline is capped at AX1),
  light and dark, and Increased Contrast.

### 6. Interaction and layout (critique findings by area)

**Evening session** (P1):
- **Cue during the day:** an evening cue on Today once the evening starts,
  and a badge on Plan while days are unreviewed.
- **Naming:** title the step "Review", with the day under it.
- **Finish:** after Finish, a short tomorrow's-shape moment (tomorrow's
  free time against its calendar and the carried blocks) that hands into
  Plan. The push transition overlapping "Today" and "Tomorrow" in a white
  box goes.
- **Review rows** (P1):
  - The empty circle becomes the done toggle, the same gesture as on Today.
    Today it's an inert glyph, and Mark as Done sits in ⋯.
  - The outcome control (Tomorrow · Backlog · Drop) shows only on rows that
    aren't done, compact, with a batch "All to Tomorrow".
  - "Last 7 days 1.2× on average" becomes plain words ("Tasks took 1.2×
    their estimate").
  - The selected outcome needs more contrast in light mode.
- **Open decision for that session:** keep Review as a list with the
  undecided row in focus, or show one block at a time.

**Visual system** (P1): accent, type scale, state fills and spacing
recorded in DESIGN.md and applied across all views (Phase 2).

**Today header** (P1):
- **Header size:** the large title, date, three all-day rows and the
  Anytime strip take about 36% of the iPhone screen. Use an inline title
  with the date under it, all-day events in one row with "+2", and
  cut-off rows that read as intentional.
- **Overlap bug:** on first launch the Settings button sat over the large
  title ("⚙day").

**First run** (P2):
- **Calendar access:** ask in context (when Plan first needs it, or from an
  inline "Show your calendar" row), not as the first thing on launch.
- **Orientation:** first-run orientation to the rhythm, with empty states
  that teach instead of the defaults ("Backlog Empty", "Nothing scheduled
  today", "Backlog · 0 tasks").
- Done 2026-11-19 (first-run session): no prompt on launch; Show Calendar
  on Today's empty day and beside Plan's capacity note (Open Settings after
  a refusal). The rhythm sits in Today's empty day until anything is
  planned; the Backlog has first-use and cleared states; Plan's backlog
  pane says where tasks come from, with Add a Task.

**Minor:**
- **iPad Plan:** centre the Today/Tomorrow switch, which sits under the
  floating tab bar over neither pane. The backlog pane needs a header and
  quick entry; today it says "Capture tasks in the Backlog tab".
- **Anytime row:** it has a checkbox on Today but none on Plan.
- **Event sheet:** it opens tall for three lines of content.
- **Narrow events on iPhone:** titles get hyphenated ("Den-tist").
- **Quick-entry estimate chips:** they are bare grey text until selected,
  so they read as labels rather than buttons.
- **Toolbar icons:** Skip to Plan (forward.end) and Recently Completed
  (checkmark.circle) have no labels.
- **Backlog:** Complete and Delete can't be undone. Left open by the
  first-run session: Complete is already reversible from Recently
  Completed, and undoing Delete means restoring a deleted task with its
  checklist, or a cancelled one with its blocks' outcomes, which is more
  than an empty-state pass should carry.

### 7. Constraints and open decisions

- **OS versions:** iOS and iPadOS 26 (Liquid Glass) and macOS 15 (no glass,
  system materials). No macOS 26 APIs.
- **Components:** SwiftUI system components and SF Symbols only.
- **Tokens:** one place in Swift, mirrored by DESIGN.md. The four `*Style`
  enums are the inventory.
- **Open decisions:**
  - **Accent hue:** decided in Phase 2 from in-app previews in light and
    dark. It must hold 4.5:1 for text on its fills and work under
    Increased Contrast.
    Decided 2026-11-18: **indigo** (`#5452D1` light, `#767BFD` dark),
    picked by the owner from four candidates (teal, cobalt, indigo, violet).
  - **Review layout:** decided in the evening session.
    Decided 2026-11-19: **a list**, with the next undecided row scrolled
    into view after each choice, picked by the owner over one block at a
    time from simulator screenshots of both
    (`docs/design-pass/phase-3-evening/option-*.jpg`).
  - **First-run orientation format:** decided in the onboarding session.
    It must be skippable and never block capture.
    Decided 2026-11-19: **in Today's empty day**, picked by the owner from
    two simulator builds (a welcome sheet on first launch, or the rhythm
    in Today's empty timeline). Nothing to dismiss, and nothing between
    launch and capture.
- **App icon:** stays a placeholder, tracked under Release 0.1.0.

## Phases

1. **Direction and brief** (done): this file, and the brand commitment in
   `PRODUCT.md`.
2. **Design system** (one session, one PR; done 2026-11-18, see `DESIGN.md`):
   - Pick the accent from previews.
   - Fold the `TimelineStyle`, `BacklogStyle`, `PlanStyle` and
     `ReviewStyle` values into tokens.
   - Write DESIGN.md.
   - Apply colour and type across all views (`/impeccable colorize`,
     `/impeccable typeset`).
   - Land Backlog capture to the Things 3 bar as the first proof.
3. **Three parallel sessions** in their own worktrees, after Phase 2
   merges:
   - **Evening session:** cue and badge, Review rows, wording, the moment
     after Finish, the transition. Mostly `ReviewView`, `ReviewSummary`,
     `PlanView` and `RootView`.
   - **Timeline layout:** Today's header and the title overlap, iPad Plan,
     the event sheet, narrow events, the Anytime checkbox. Mostly
     `TodayView`, `DayTimeline`, `AnytimeStrip`, `PlanDayView` and
     `EventDetails`.
   - **First run:** the calendar prompt in context, orientation, empty
     states.
4. **Polish and re-critique:** iPhone, iPad and Mac in light, dark and at
   large text, then `/impeccable critique` again.
