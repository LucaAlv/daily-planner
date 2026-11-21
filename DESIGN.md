---
name: Daily Planner
description: Apple-native day planner for iPhone, iPad and Mac, crisp and precise.
colors:
  accent-indigo: "#5452D1"
  accent-indigo-dark: "#767BFD"
  accent-indigo-increased: "#3F36B4"
  accent-indigo-dark-increased: "#9099FE"
  accent-fill-dark: "#6466E7"
  accent-fill-dark-increased: "#5250CE"
  on-accent: "#FFFFFF"
  now-red: "#FF3B30"
  warning-orange: "#FF9500"
  error-red: "#FF3B30"
typography:
  heading:
    fontFamily: "SF Pro (Dynamic Type: Headline)"
    fontSize: "17pt"
    fontWeight: 600
  body:
    fontFamily: "SF Pro (Dynamic Type: Body)"
    fontSize: "17pt"
    fontWeight: 400
  subhead:
    fontFamily: "SF Pro (Dynamic Type: Subheadline)"
    fontSize: "15pt"
    fontWeight: 400
  block-title:
    fontFamily: "SF Pro (Dynamic Type: Subheadline)"
    fontSize: "15pt"
    fontWeight: 500
  block-title-compact:
    fontFamily: "SF Pro (Dynamic Type: Caption 2)"
    fontSize: "11pt"
    fontWeight: 500
  control:
    fontFamily: "SF Pro (Dynamic Type: Subheadline)"
    fontSize: "15pt"
    fontWeight: 500
    fontFeature: "tnum"
  footnote:
    fontFamily: "SF Pro (Dynamic Type: Footnote)"
    fontSize: "13pt"
    fontWeight: 400
  label:
    fontFamily: "SF Pro (Dynamic Type: Caption 1)"
    fontSize: "12pt"
    fontWeight: 400
  block-time:
    fontFamily: "SF Pro (Dynamic Type: Caption 2)"
    fontSize: "11pt"
    fontWeight: 400
    fontFeature: "tnum"
  time:
    fontFamily: "SF Pro (Dynamic Type: Caption 1)"
    fontSize: "12pt"
    fontWeight: 400
    fontFeature: "tnum"
  now-time:
    fontFamily: "SF Pro (Dynamic Type: Caption 2)"
    fontSize: "11pt"
    fontWeight: 600
    fontFeature: "tnum"
  duration:
    fontFamily: "SF Pro (Dynamic Type: Body)"
    fontSize: "17pt"
    fontWeight: 400
    fontFeature: "tnum"
  duration-emphasis:
    fontFamily: "SF Pro (Dynamic Type: Body)"
    fontSize: "17pt"
    fontWeight: 600
    fontFeature: "tnum"
  duration-subhead:
    fontFamily: "SF Pro (Dynamic Type: Subheadline)"
    fontSize: "15pt"
    fontWeight: 400
    fontFeature: "tnum"
  duration-footnote:
    fontFamily: "SF Pro (Dynamic Type: Footnote)"
    fontSize: "13pt"
    fontWeight: 400
    fontFeature: "tnum"
  duration-large:
    fontFamily: "SF Pro (Dynamic Type: Title 2)"
    fontSize: "22pt"
    fontWeight: 400
    fontFeature: "tnum"
rounded:
  block: "5pt"
  panel: "12pt"
  sheet: "16pt"
  card: "26pt"
  capsule: "9999pt"
spacing:
  half: "2pt"
  xs: "4pt"
  s: "8pt"
  m: "12pt"
  l: "16pt"
  xl: "24pt"
  quarter-hour: "16pt"
  hour: "64pt"
components:
  chip:
    textColor: "{colors.accent-indigo}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4pt 12pt"
    height: "44pt"
  chip-selected:
    backgroundColor: "{colors.accent-indigo}"
    textColor: "{colors.on-accent}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4pt 12pt"
  actual-time-button:
    textColor: "{colors.accent-indigo}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
    padding: "4pt 12pt"
    height: "44pt"
  actual-time-button-confirmed:
    backgroundColor: "{colors.accent-indigo}"
    textColor: "{colors.on-accent}"
    typography: "{typography.control}"
    rounded: "{rounded.capsule}"
  block:
    typography: "{typography.block-title}"
    rounded: "{rounded.block}"
    padding: "4pt 8pt"
  now-pill:
    backgroundColor: "{colors.now-red}"
    textColor: "{colors.on-accent}"
    typography: "{typography.now-time}"
    rounded: "{rounded.capsule}"
    padding: "1pt 4pt"
---

# Design System: Daily Planner

The Swift source of truth is `DailyPlanner/Views/Tokens.swift` (`Palette`,
`BlockLook`, `TypeScale`, `Spacing`, `Radius`, `Motion`). The component enums
`TimelineStyle`, `BacklogStyle`, `PlanStyle` and `ReviewStyle` build only from
those tokens plus component sizes (hit targets, minimum widths). Change a value
here and in `Tokens.swift` together; views never carry raw fonts, colours,
paddings or animation curves.

## Overview

**Creative North Star: "The First-Party Instrument"**

Daily Planner should pass for an app Apple shipped: system navigation,
controls, materials and SF Pro on each OS, with nothing a fluent iPhone or Mac
user would pause at. Its character is **crisp and precise**, and it comes from
four things only: one owned accent, a real type scale with tabular numerals,
block states you can read without colour, and short motion that settles
without overshoot. There is no custom world, ornament or gamification.

Every surface is a working screen. The Backlog is held to Things 3 for capture,
row rhythm and completion; Today and Plan's timeline to Apple Calendar for
precision (grid, now-line, events) and to Structured for blocks that read as
finishable tasks. Density follows the job: the timeline is dense and exact,
lists breathe like system lists.

The app follows the system appearance; light and dark are both first-class,
because the app is used by day and in the evening. Increased Contrast deepens
the accent, strengthens fills and thickens outlines.

**Key Characteristics:**
- System components and SF Symbols only; Liquid Glass where iOS 26 applies it, Mac (macOS 15) on its own materials.
- One indigo accent, used sparingly on what you can act on and on what's still to come.
- Dynamic Type text styles for every role; tabular numerals for every time and duration.
- Block states differ by fill and outline weight, not hue alone.
- A 4 pt unit tied to the timeline: a 15-minute slot is 16 pt, an hour 64 pt.

## Colors

One owned hue on a system-neutral canvas; every other colour is a system semantic colour.

### Primary
- **Evening Indigo** (`accent-indigo`; dark `accent-indigo-dark`; Increased Contrast `accent-indigo-increased` and `accent-indigo-dark-increased`): the asset catalog's `AccentColor`, which the build sets as the global accent. Buttons, links, toolbar items, the selected tab, toggles, checkboxes of open blocks, the selection outline, the capacity fill, the drop ghost, and the fill and bar of upcoming and current blocks. On the Mac it follows the user's system accent, as Mac apps do, and is indigo under Multicolor.
- **Deep Indigo Fill** (`AccentFill`; light is `accent-indigo`, dark `accent-fill-dark`, dark Increased Contrast `accent-fill-dark-increased`): solid fills under white text, such as a selected chip, a confirmed actual time and the prominent buttons (`.tint(Palette.accentFill)`). Deeper than the accent in dark so white text holds 4.5:1.

Measured contrast: white on the fill is 6.0:1 in light and 4.6:1 in dark (8.8:1 and 6.2:1 under Increased Contrast). The accent as text is 6.0:1 on white, 5.4:1 on the grouped background, and 4.9:1 on a dark grouped cell (`#1C1C1E`).

### Neutral
- **System labels** (`.primary`, `.secondary`, `.tertiary`): all text. Secondary for times, estimates and metadata; tertiary only for an empty state's hint under a secondary title.
- **Waiting fill** (`Palette.waitingFill`, secondary at 14%): a control that isn't open yet, under secondary text. Only Finish on iOS while Review's rows wait.
- **System surfaces** (`.background`, grouped backgrounds, `.bar`): canvas, lists and the bars behind quick entry, Review's footer, the evening cue and the Plan button after Review.
- **Separators** (`.separator`): hour lines (one pixel) and list dividers.

### Semantic
- **Now Red** (`now-red`, system red): the now-line and its time pill, as in Calendar. Never used for anything else on the timeline.
- **Warning Orange** (`warning-orange`, system orange): a missed block's bar, an over-full day in the capacity bar.
- **Error Red** (`error-red`, system red): a failed save and an error line in Settings.
- **Calendar colours**: an event's bar (85% opacity) and its dot in the event sheet, from EventKit.

### Named Rules
**The Earned Accent Rule.** Indigo goes only on things you can act on and on upcoming or current blocks. State uses orange and grey; decoration gets no colour at all.

**The Deep Fill Rule.** White text sits only on `AccentFill`, never on `AccentColor`. System controls that fill with the tint take `.tint(Palette.accentFill)`.

**The Wash Rule.** A quiet control's background is the accent at 12% (22% in dark), never grey. Grey reads as a label; a tinted capsule reads as a button.

## Typography

**Font:** SF Pro, through Dynamic Type text styles only (with SF Compact where the system uses it). No other family.

**Character:** One system family carries everything; hierarchy comes from size steps and weight, and every figure that measures time is tabular so columns line up and counters don't jiggle.

### Hierarchy
- **Navigation titles**: the system large title on top-level screens, inline on detail screens. On iPad, where the floating tab bar covers an inline title, Review and tomorrow's shape repeat theirs (Large Title, bold, over a Subhead subtitle) as the first section of their list (`TypeScale.largeTitle`, `StepTitle`), and Today pins "Today" and the date the same way above its grid, where they never scroll away.
- **Heading** (Headline, 17pt semibold): sheet and pane headings, an event's title, the estimate prompt, the drawer header.
- **Body** (Body, 17pt): backlog rows, Review rows, summary labels, settings.
- **Subhead** (Subheadline, 15pt): a secondary line beside body, such as an event's time or an empty state's title.
- **Block title** (Subheadline, 15pt medium): a block's or Anytime row's title. **Compact** (Caption 2, 11pt medium) under 30 minutes or in a narrow column.
- **Control** (Subheadline, 15pt medium, tabular): chips and the actual-time button.
- **Footnote** (Footnote, 13pt): hints, notes and errors under a control.
- **Label** (Caption 1, 12pt): "All-day", "Anytime", Review's hints.

### Numbers
- **Block time** (Caption 2, 11pt, tabular): a block's range.
- **Time** (Caption 1, 12pt, tabular): hour labels and Review's ranges.
- **Now time** (Caption 2, 11pt semibold, tabular): the now pill.
- **Duration** (Body, tabular): summary values, the Stepper value. **Emphasis** (semibold): the one figure a screen leads with, Review's accuracy.
- **Duration subhead / footnote / large**: the capacity label, a backlog row's estimate and the Backlog's summary line, footer digests, an actual time being edited (Title 2).

### Named Rules
**The Tabular Time Rule.** Every time and duration uses tabular numerals (`.monospacedDigit()`), wherever it appears.

**The Text Style Rule.** No fixed point sizes. Every role is a Dynamic Type text style; the dense timeline is capped at accessibility1, everything else scales to AX5.

## Layout

The spacing unit is **4 pt**, tied to the timeline: a 15-minute slot is 4 units (16 pt) and an hour 16 units (64 pt) at the default text size, scaled with Subheadline. Paddings and gaps are multiples of the unit (4, 8, 12, 16, 24); only the dense insides of blocks, column gaps and stacked all-day rows use the half step (2 pt). The standard margin is 16 pt.

Navigation is the system's: a tab bar on iPhone, a sidebar-adaptable tab view on iPad and Mac. Today's title is inline on iPhone, with the date under it, so the timeline starts high; on iPad, whose floating tab bar holds the bar's centre, the title and date sit in a fixed row above the all-day and Anytime rows (the system large title collapsed out of sight on an empty day, when the scroll to now moved the grid). Plan shows the backlog beside the timeline on wide layouts (a pane with a "Backlog" header, the count and quick entry pinned below) and in a pull-up drawer on iPhone: a rounded panel that floats above the tab bar with quick entry's 16 pt side margins, while the timeline scrolls on under it and the tab bar, as on Today (decided 2026-11-20; edge to edge, it ended abruptly above the tab bar). Only its header drags it. On iPad the Today · Tomorrow switch sits centred at the top of the timeline pane, with the date on its leading side; elsewhere it is in the bar's centre, and on iPhone the date is a row of its own under the bar, since a subtitle squeezed in under the switch sat hard against the notch and the all-day row. The timeline is a 58 pt hour gutter (scaled with Caption 1), an 8 pt gap, the block area, and an event lane at its trailing edge; overlapping blocks sit side by side in columns, never covering each other.

Hit targets are 44 pt, with the dense timeline as a documented exception: a short block's checkbox is as tall as the block, and the Mac's resize zone is the bottom 6 pt.

## Elevation & Depth

Flat at rest. Depth comes from the system's own materials (Liquid Glass bars on iOS 26, `.bar` and window materials on macOS 15) and from tonal fills, not shadows. One shadow exists, as a response to state: a lifted block casts a soft shadow (radius 6 pt, offset 2 pt down, black at 16% in light and 45% in dark, plus a 0.5 pt white hairline in dark where a shadow barely shows). The iPhone drawer, a floating panel, carries a soft shadow (radius 8 pt, 2 pt down, 15%).

### Named Rules
**The Lift-Only Rule.** A shadow means "you're holding this". Nothing at rest has one.

## Shapes

Small continuous corners on the timeline (5 pt), so a 15-minute block keeps its shape; capsules for chips, the actual-time button and the now pill; grouped panels at 12 pt, and the drawer and quick entry's glass card at 26 pt, close to iOS 26's own grouped rows. A block has a 3 pt leading bar in its state colour, Calendar's convention, clipped by the block's corners.

## Components

### Timeline block
The signature component: a task placed in time, which should read as clearly finishable.
- **Upcoming:** accent fill at 13% (26% dark), accent bar, accent checkbox.
- **Current:** accent fill at 24% (42% dark), accent bar, 1.5 pt accent outline (2 pt under Increased Contrast).
- **Missed:** almost no fill (grey 3%, 6% dark), orange bar, 1 pt grey outline (45%; 80% and 1.5 pt under Increased Contrast). An empty box: the time passed with nothing in it.
- **Done:** grey fill at 9% (16% dark), grey bar, filled grey check, secondary title.
- **Lifted or selected:** the fill a step stronger; selected adds the 1.5 pt accent outline and a resize grabber.
- Increased Contrast adds 8% (10% dark) to every fill. The opaque background under the tint keeps hour lines from striking through the title.

### Calendar event
Read-only and quieter than any block: grey fill (10%, 20% dark), 0.5 pt hairline, the calendar's colour on the bar, no checkbox. A Free event has half the fill and a dashed 1 pt outline.

### All-day row
One line above the timeline: events side by side at 112 pt or wider (scaled with Caption 1), and a "+2" control for the rest, which expands the row into a grid of every event and collapses it with a chevron. The control is accent text on the wash, as tall as an event (the dense timeline's exception to 44 pt), its hit area reaching into the row's padding. Expanded, the row scrolls past three lines.

### Overflow
A capped scroll area (the Anytime strip past its rows, an expanded all-day row, the estimate chips in a narrow pane) fades its content out over half a row at an edge with more beyond it, so a cut-off row reads as "more this way". An edge scrolled to the end stays crisp. The Anytime strip shows three and a half rows, two and a half on a compact width.

### Narrow titles
Block and event titles wrap only between words. When a word doesn't fit the column, the title keeps to one line and truncates ("Denti…") rather than hyphenating ("Den-tist").

### Now-line
A 1 pt system-red line across the block area with a red capsule pill in the gutter, white tabular time. Hour labels within 10 minutes fade so the pill can sit there.

### Estimate chip
Optional estimates in quick entry and task detail: 15m · 30m · 1h · 2h · Custom.
- **Unselected:** accent text on the accent wash, a 28 pt capsule inside a 44 pt hit area on iOS.
- **Selected:** white on `AccentFill`, with the selected trait.
- **Pressed:** 60% opacity. Selection animates with `Motion.standard`.

### Actual-time button
Review's done rows: accent text on the wash until confirmed, then white on `AccentFill` with a check. One style for both states, because swapping system button styles mid-tap leaves iOS 26's glass stuck.

### Review rows
A list, with the next undecided row scrolled into view after each choice (decided 2026-11-19 over one block at a time).
- **Checkbox:** the leading circle is the done toggle, as on Today: accent circle while not done, filled grey check once done. Tapping moves the row between Done and Not done. A 44 pt target taken back out of the layout, so the row doesn't grow.
- **Outcome chips:** Tomorrow · Backlog · Drop on not-done rows only, in the estimate chip's style (accent on the wash, white on `AccentFill` when chosen; a second tap clears). They stack at accessibility sizes.
- **All to Tomorrow:** a borderless accent button in the Not done header, shown once two rows are not done and kept (dimmed) until Finish so the header doesn't jump. It sets only the rows without a choice.
- **Done rows:** title with the time under it, then the actual-time button and the ± menu.
- **Finish:** "N left" and the button share the bar. While rows wait, iOS shows Finish as secondary text on the waiting fill, the size of a large prominent button (a disabled system button is faint glass that vanished into the bar in light mode); once nothing waits it is the prominent `AccentFill` button. The Mac keeps the system's disabled prominent button.

### Evening cue
Today's bar above the tab bar from the evening start while a day waits for review: a secondary `moon.stars`, "Evening session" (Heading) over what's next (Footnote, secondary), and a prominent Start that opens Plan. Glyph and detail drop at accessibility sizes. Plan's tab carries the system badge with the number of days waiting, all day.

### Tomorrow's shape
After the evening's last Finish, before planning: the free time as the lead figure (Duration large), planned and left (orange when over) under it, and the day as one strip over the timeline's hours. Calendar events sit in the top lane (grey at 30%, 45% dark; Free at half), timed blocks in the bottom lane (current-block fill with the accent bar), free time is the empty track (grey 6%, 12% dark), with hour marks under it. Then the planned blocks (carried ones marked "Carried over") and the calendar, and "Plan Tomorrow" on the bar.

### Buttons
System styles throughout. Prominent buttons (Finish, Done, Add) are `.borderedProminent` with `.tint(Palette.accentFill)`; everything else is plain or bordered in the accent. Destructive actions use the system red role, with `.tint(Palette.error)` on swipe actions, which the app-wide accent tint would otherwise turn indigo. Toolbar actions whose symbol would need explaining are words: "Skip to Plan" in Review, "Completed" on the Backlog.

### Lists and quick entry
The Backlog is a system list drawn as task cards (decided 2026-11-20, when the stock grouped list read as primitive). On iOS each row is its own rounded card, 8 pt apart, through the list's row spacing, so swipes and drag-reorder stay the system's; there are no dividers and no chevrons. The card's fill is rounded itself, so a swiped row stays a card beside its action instead of ending in a straight edge. The Mac keeps its plain list rows. Under the title, a secondary line gives the count and the estimated total ("9 tasks · 5h 15m estimated").

A backlog row is a completion circle, the title (Body, up to two lines) and its estimate (Duration subhead, secondary) on the trailing edge; a task without an estimate shows nothing there. At accessibility sizes the estimate goes under the title, which takes up to four lines.
- **Circle:** as on Today and in Review, accent while open (Title 3, a 44 pt target taken back out of the layout). A tap shows a filled grey check and a secondary title for 0.45 s, then the row leaves; a second tap in that time takes it back. Complete and Delete stay as swipes, and both can be undone (shake on iOS, ⌘Z and the Edit menu on the Mac). A short swipe shows Delete; pulling on deletes without a second tap, as in Mail. Complete has no full swipe. Plan's backlog rows have no circle: they are for dragging.
- **Landing:** a captured row carries the accent wash for a second and fades with Linger, so the eye finds it at the far end of the list from the field.

Quick entry is pinned below the list. On iOS the chips and the field share one Liquid Glass card (26 pt corners, 16 pt side margins) that floats above the tab bar while the list softens behind it: a `plus` glyph, the borderless field, and a send button (white arrow on `AccentFill`) that appears once something is typed and does what return does. This is the one place the app puts glass on its own control, by the owner's overrule of the no-custom-glass rule on 2026-11-20, after Messages' field. The Mac, with no glass on macOS 15, keeps a bordered field on the system bar with 16 pt padding. Return saves, the row lands with `Motion.standard`, the field clears and keeps the keyboard. A pull down on the list takes the keyboard with it, as in Messages, with the card riding on top.

### Capacity bar
A 6 pt capsule: secondary track at 20%, accent fill, orange past the free time, with a tabular label above. Without calendar access a footnote line follows, with its way out (Show Calendar or Open Settings) as a borderless accent button at its trailing edge, its hit area grown to 44 pt without moving the layout.

### Empty states and first run
Empty states say what goes here and how it gets there, in the plain voice, and never stand in for a missing feature.
- **System lists** (Backlog, Plan's backlog pane) use `ContentUnavailableView` with the tray symbol. A first use explains capture ("Start Your Backlog"); a cleared list only says so ("Backlog Clear"). Plan's pane points at its own quick entry on iPad and the Mac; the iPhone's drawer, which has none, adds Add a Task, which opens the Backlog's quick entry as ⌘N does.
- **Timelines** (Today, Plan) put a Subhead title and a tertiary Footnote hint in the blocks column, beside the hour gutter, over a patch of the canvas (both timelines) so hour lines don't run through the text. They follow the timeline's accessibility1 cap.
- **First run** is the rhythm in three steps on Today's empty day, one per tab and with that tab's symbol in secondary (Heading title, secondary Subhead line), then Add a Task (prominent) and Show Calendar (bordered). No welcome screen: nothing to dismiss, and nothing between launch and capture. At large text it falls back to the short message.

### Motion
Short and settled, from critically damped springs with no overshoot (`Motion` in `Tokens.swift`):
- **Step** (0.12 s): each 15-minute step of a drag.
- **Lift** (0.15 s): a block lifting, its shadow settling.
- **Standard** (0.2 s): a tick, a drop, a chip, a row landing, the capacity bar.
- **Linger** (0.4 s ease-out): a landing tint fading, on the Anytime strip and on a captured backlog row.
- **Settle** (0.3 s): the drawer; the evening session's steps (the next day in Review, tomorrow's shape, planning) cross-fade, never push, so two screens with different backgrounds don't slide over each other.
- Scrolls to now and to a revealed block keep the system's default scroll animation; the scroll to a captured row moves with Standard, together with the row.
- Under Reduce Motion each becomes a 0.2 s cross-fade (`Motion.fade`) or no animation; symbol replacements become opacity.

## Do's and Don'ts

### Do:
- **Do** take every colour, font, padding, radius and curve from `Tokens.swift`; add a token (and its line here) before adding a value.
- **Do** use `.monospacedDigit()` roles for every time and duration.
- **Do** put white text only on `AccentFill`, and tint prominent system buttons with it.
- **Do** keep each block state distinct by fill and outline, and check new states in light, dark and Increased Contrast.
- **Do** give every animation its Reduce Motion fallback through `Motion.standard(reduceMotion:)` or `Motion.settle(reduceMotion:)`.
- **Do** keep 44 pt targets outside the dense timeline.

### Don't:
- **Don't** use the accent for decoration, headers or state other than upcoming and current.
- **Don't** use springs with bounce (`.snappy`, `.bouncy`, `.spring` with bounce above 0).
- **Don't** hard-code point sizes, hex colours or system colour names (`.blue`, `.green`) in views.
- **Don't** add custom navigation, controls, chrome or glass the OS doesn't provide. One overrule: quick entry's glass card on iOS (see Lists and quick entry).
- **Don't** add gamification: streaks, confetti, scores, badges.
- **Don't** use red on the timeline for anything but now.
