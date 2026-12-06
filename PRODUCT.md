# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

One SwiftUI target for iPhone, iPad and Mac. Each OS follows its own conventions: a tab bar on iPhone, a sidebar on iPad and Mac; Liquid Glass only where iOS 26 applies it, with the Mac (macOS 15, no glass) on its own materials; platform controls, menus and keyboard shortcuts per OS.

## Users

The owner first: one person who plans their own days and uses the app daily on Mac, iPad and iPhone. The app is meant to ship on the App Store later, so future work should not assume the user already knows the app, its terms or its habit. Strangers, a first run and an empty store are real cases, even though nobody but the owner uses it today.

The job: get tasks out of their head the moment they appear, then each evening look back at what actually happened today and lay out tomorrow against real time and real calendar commitments.

## Product Purpose

A personal day planner that combines the instant capture of Things 3 with the time-based day view of Apple Calendar, built around one habit: **review today and plan tomorrow, every evening.**

Success is the habit holding: the evening session gets done, skipped days don't get lost, and estimates get better because every day's planned-versus-actual record is kept.

## Positioning

Most task apps stop at the list and most calendars stop at the schedule. Daily Planner joins them through the evening session: review every unreviewed day (each block gets an outcome, done blocks get a one-tap actual time), then plan tomorrow by dragging backlog tasks onto a timeline that already shows the calendar. Because a task's placements are separate blocks, the record of what was planned survives rescheduling, which is what makes the estimate-accuracy figure honest.

## Operating Context

- **During the day:** quick capture into the Backlog from whichever device is at hand; the Today timeline with a moving now-line, ticking blocks done, moving or resizing them.
- **In the evening:** from the evening start (18:00 by default, set in Settings) Plan opens on Tomorrow and reviews today. An optional reminder at that time opens the evening session.
- **Next morning, if the evening was skipped:** the first launch on a new day opens Plan to review the missed days and plan today before Today.
- **Alongside Apple Calendar:** events appear read-only on the timelines and count against free time in the capacity bar.
- Input differs by device: touch drag and drop on iPhone and iPad (with a pull-up backlog drawer on iPhone), pointer, context menus and keyboard (⌘N, return to save, Tab to step the estimate) on Mac and with hardware keyboards.

## Capabilities and Constraints

**Shipped in 0.1.0** (see `CHANGELOG.md`, `docs/SPEC.md`):
- Backlog: always-visible quick entry, optional estimate chips (15m · 30m · 1h · 2h · custom), task detail with notes and a reorderable checklist, checklist templates (add a saved list such as a packing list to any task's checklist; saved from a task or made in Settings), drag to reorder, complete, delete, Recently Completed with Reopen.
- Today: vertical timeline of a 24-hour day from a configurable day start (default 06:00 to 06:00), so a late night stays on the evening's day, red now-line, pull past either end to flow into the next day, blocks sized to their length, overlaps side by side in columns, Anytime strip, tick/move/resize/open, read-only calendar events.
- Evening session: Review (outcomes Tomorrow, Backlog, Drop; actual time on done blocks; day summary with estimate accuracy and a 14-day average) then Plan (Today · Tomorrow switch, backlog beside or under the timeline, capacity bar).
- Settings: day start, evening start, evening reminder and its weekdays, checklist templates, calendar access and which calendars show, and whether iCloud sync works.

**Product rules that bind the interface** (from `docs/SPEC.md`):
- Capture never requires a date, time or duration.
- Blocks stay put: a block never moves on its own; overlaps are intentional slack.
- The timeline reads like Calendar's day view: a red now-line, overlapping blocks side by side and never covering each other, muted styling for past blocks that aren't done, greyed read-only calendar events.
- Actual time is confirmed by hand in Review, not inferred.

**Technical constraints:** SwiftUI and SwiftData; the store syncs through CloudKit's private database, with no server or account of its own, so the schema follows CloudKit's rules. EventKit read-only, UserNotifications, TipKit. macOS 15 and iOS/iPadOS 26 deployment targets; APIs that need macOS 26 are off-limits.

**Terminology** (`CONTEXT.md` is the glossary): Task (`Todo` in code), Backlog, Block, Anytime, Review, Evening session, Evening start, Standard day, Plan, Capacity bar. Use these words in UI and docs.

**Out of scope for v1:** projects/areas, tags, deadlines, repeating tasks, import from Things, widgets, Live Activities, a global Quick Entry hotkey on Mac, a statistics screen. Projects/areas come first if they turn out to be missed.

## Brand Commitments

**Visual world: Apple-native, at full craft** (chosen 2026-11-18 over three custom worlds; see `docs/plans/design-pass.md`). The app looks and behaves like a first-party Apple app on each OS: system navigation, controls, materials and SF Pro. It is not reskinned in a custom world. Its character is **crisp and precise**, carried by a chosen accent, a real type scale with tabular numerals, legible states and snappy motion, never by ornament.

The craft bar is set per area by the apps this one combines: **Things 3 for the Backlog** (capture, list rhythm, completion), **Apple Calendar and Structured for the day view** (Today and Plan's timeline, blocks and events).

Ruled out on purpose: gamification (streaks, confetti, scores, badges), custom navigation, controls or chrome a fluent Apple user would pause at, and decoration or colour that competes with tasks and times.

The name "Daily Planner" and the current app icon (`DailyPlanner/Assets.xcassets/AppIcon.appiconset`) are both placeholders; future work must not treat either as brand. `AccentColor.colorset` is still empty, so the accent is system blue until the design pass picks one.

Voice in the app and docs so far is plain and literal: short labels that name the action ("Add to Tomorrow", "Move to Anytime", "Skip to Plan").

## Evidence on Hand

- Product truth: `docs/SPEC.md`, `CHANGELOG.md`, `CONTEXT.md`, `docs/plans/`, `docs/adr/`.
- Sample data for previews and screenshots comes from debug launch arguments (`-sampleBlocks N`, `-seedEvents`; see `README.md`), not real usage.
- There are no users besides the owner, no testimonials, reviews, press, App Store listing, marketing copy or usage statistics. Future work must not invent any of these.

## Product Principles

1. **Capture must be instant.** Nothing stands between a thought and a saved task.
2. **The plan is the user's.** Blocks never move by themselves; the app shows consequences (capacity, overlaps, misses) and leaves the decision to the user.
3. **Every day leaves a record.** Planned versus actual is kept so estimates improve; nothing a review settled is rewritten later.
4. **The evening habit is the product.** Review and planning should feel short enough to do every night, and a skipped evening is caught up, not lost.
5. **Stay lean.** Add features only when they are missed in daily use.

## Accessibility & Inclusion

Treated as a requirement throughout the existing code and TODOs:
- Dynamic Type through the accessibility sizes (the dense timeline is capped at accessibility1).
- VoiceOver actions and announcements for every drag interaction (add, log, move, resize, remove), so no task needs a drag.
- Reduce Motion fallbacks for every animation and scroll.
- 44 pt hit targets, with the dense timeline as a documented exception for short or narrow blocks.
- System light and dark appearance, since the app is used both by day and in the evening.
- Tips stay hidden while VoiceOver or Switch Control is on.
