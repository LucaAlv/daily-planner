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
- **Waiting fill** (`Palette.waitingFill`, secondary at 14%): a control that isn't open yet, under secondary text. Unused since the evening questionnaire; kept for the next such control.
- **System surfaces** (`.background`, grouped backgrounds, `.bar`): canvas, lists and the bars behind quick entry and the evening cue. Your plan's card sits on the grouped background.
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
- **Navigation titles**: the system large title on top-level screens, inline on detail screens. On iPad, where the floating tab bar covers an inline title, each page of the evening session pins its title (Large Title, bold, over a Subhead subtitle) in a row above the page, and the Timeline pins "Today" and the date the same way above its grid, where they never scroll away.
- **Heading** (Headline, 17pt semibold): sheet and pane headings, an event's title, the estimate prompt, the drawer header.
- **Body** (Body, 17pt): backlog rows, Review rows, summary labels, settings.
- **Subhead** (Subheadline, 15pt): a secondary line beside body, such as an event's time or an empty state's title.
- **Block title** (Subheadline, 15pt medium): a block's or Anytime row's title. **Compact** (Caption 2, 11pt medium) under 30 minutes or in a narrow column.
- **Control** (Subheadline, 15pt medium, tabular): chips.
- **Footnote** (Footnote, 13pt): hints, notes and errors under a control.
- **Label** (Caption 1, 12pt): "All-day", "Anytime", Review's hints.

### Numbers
- **Block time** (Caption 2, 11pt, tabular): a block's range.
- **Time** (Caption 1, 12pt, tabular): hour labels and Review's ranges.
- **Now time** (Caption 2, 11pt semibold, tabular): the now pill.
- **Duration** (Body, tabular): summary values, the Stepper value. **Emphasis** (semibold): the one figure a screen leads with.
- **Duration subhead / footnote / large**: the capacity label and your plan's summary line, a backlog row's estimate, the Backlog's summary line and Review's "5 of 7 done".

### Named Rules
**The Tabular Time Rule.** Every time and duration uses tabular numerals (`.monospacedDigit()`), wherever it appears.

**The Text Style Rule.** No fixed point sizes. Every role is a Dynamic Type text style; the dense timeline is capped at accessibility1, everything else scales to AX5.

## Layout

The spacing unit is **4 pt**, tied to the timeline: a 15-minute slot is 4 units (16 pt) and an hour 16 units (64 pt) at the default text size, scaled with Subheadline. Paddings and gaps are multiples of the unit (4, 8, 12, 16, 24); only the dense insides of blocks, column gaps and stacked all-day rows use the half step (2 pt). The standard margin is 16 pt.

Navigation is the system's: a tab bar on iPhone, a sidebar-adaptable tab view on iPad and Mac. Today's title is inline on iPhone, with the date under it, so the timeline starts high; on iPad, whose floating tab bar holds the bar's centre, the title and date sit in a fixed row above the all-day and Anytime rows (the system large title collapsed out of sight on an empty day, when the scroll to now moved the grid). Plan's planning page shows the backlog beside the timeline on wide layouts (a pane with a "Backlog" header, the count and quick entry pinned below) and in a pull-up drawer on iPhone: a rounded panel that floats above the tab bar with quick entry's 16 pt side margins, while the timeline scrolls on under it and the tab bar, as on Today (decided 2026-11-20; edge to edge, it ended abruptly above the tab bar). Only its header drags it. The evening session's Back sits at the bar's leading edge and Next (Skip beside it on Review, Done on the last page) at its trailing edge, so every page moves on from the same place; the planning page's drawer keeps the bottom free. The timeline is a 58 pt hour gutter (scaled with Caption 1), an 8 pt gap, the block area, and an event lane at its trailing edge; overlapping blocks sit side by side in columns, never covering each other.

Hit targets are 44 pt, with the dense timeline as a documented exception: a short block's checkbox is as tall as the block, the Mac's resize zone is the bottom 6 pt, and a short selected block opens only above its grabber's target (about 8 pt on a 15-minute block), since a tap on the grabber does nothing.

## Elevation & Depth

Flat at rest. Depth comes from the system's own materials (Liquid Glass bars on iOS 26, `.bar` and window materials on macOS 15) and from tonal fills, not shadows. One shadow exists, as a response to state: a lifted block casts a soft shadow (radius 6 pt, offset 2 pt down, black at 16% in light and 45% in dark, plus a 0.5 pt white hairline in dark where a shadow barely shows). The iPhone drawer, a floating panel, carries a soft shadow (radius 8 pt, 2 pt down, 15%).

### Named Rules
**The Lift-Only Rule.** A shadow means "you're holding this". Nothing at rest has one.

## Shapes

Small continuous corners on the timeline (5 pt), so a 15-minute block keeps its shape; capsules for chips and the now pill; grouped panels at 12 pt, and the drawer, your plan's card and quick entry's glass card at 26 pt, close to iOS 26's own grouped rows. A block has a 3 pt leading bar in its state colour (dashed on a leftover), Calendar's convention, clipped by the block's corners.

## Components

### Timeline block
The signature component: a task placed in time, which should read as clearly finishable.
- **Upcoming:** accent fill at 13% (26% dark), accent bar, accent checkbox.
- **Current:** accent fill at 24% (42% dark), accent bar, 1.5 pt accent outline (2 pt under Increased Contrast).
- **Missed:** almost no fill (grey 3%, 6% dark), orange bar, 1 pt grey outline (45%; 80% and 1.5 pt under Increased Contrast). An empty box: the time passed with nothing in it.
- **Done:** grey fill at 9% (16% dark), grey bar, filled grey check, secondary title.
- **Lifted or selected:** the fill a step stronger; selected adds the 1.5 pt accent outline and, on an open block, a resize grabber (a done block can be selected but not resized). A selected block too narrow for its title shows the clipped title in place of its checkbox, since a tap on it now opens it.
- **Goal:** a task's goal follows the time on the same line ("14:00 – 16:00 · Flight-ready airframe"), in the time's style and only where the time shows. A line of its own would cost an hour-long block its title's second line; on a narrow block the goal is cut short, never the time.
- **Leftover:** an open block of a task already done (Review's Tomorrow on a done task, or a review Done that keeps today's block). It keeps its time state's look, since it's often deliberate extra work, and its bar is dashed: 4 pt on, 2 pt off from the top, fixed points, drawn over the outline on the block's own fill so the outline doesn't show through the gaps. The dash is the one mark every layout has room for (compact, clipped, checkbox-only, lifted, the drag ghost, strip rows). In the full layout "· Task done" follows the time, before the goal, in the time's style; the goal is cut first but keeps at least 40 pt (scaled with the time's text), so no lone ellipsis follows the words, and when that doesn't fit the words are dropped whole, never truncated. A strip row reads "Task done · 15m" only while the whole title fits beside it, and drops the words otherwise; Your Plan's list "9:00 – 9:30 · Task done", VoiceOver "…, upcoming, task already done", the Mac tooltip "Title · Task done". Plan's detail shows "The task stays done." under its Remove, and every Remove of one announces "<title> removed, task stays done". Ticked, it's an ordinary done block.
- Increased Contrast adds 8% (10% dark) to every fill. The opaque background under the tint keeps hour lines from striking through the title.

### Calendar event
Read-only and quieter than any block: grey fill (10%, 20% dark), 0.5 pt hairline, the calendar's colour on the bar, no checkbox. A Free event has half the fill and a dashed 1 pt outline.

### All-day row
One line above the timeline: events side by side at 112 pt or wider (scaled with Caption 1), and a "+2" control for the rest, which expands the row into a grid of every event and collapses it with a chevron. The control is accent text on the wash, as tall as an event (the dense timeline's exception to 44 pt), its hit area reaching into the row's padding. Expanded, the row scrolls past three lines.

### Overflow
A capped scroll area (the Anytime strip past its rows, an expanded all-day row, the estimate chips in a narrow pane) fades its content out over half a row at an edge with more beyond it, so a cut-off row reads as "more this way". An edge scrolled to the end stays crisp. The Anytime strip shows three and a half rows, two and a half on a compact width or at accessibility sizes. Past that, a chevron under its "Anytime" label (accent on the wash, like the all-day row's control) expands it to every row, up to 3/5 of the page's height, where it scrolls again; the chevron flips to collapse it. A compact width at accessibility sizes shows one and a half rows, too short to hold the chevron under the label, so there the strip only scrolls.

### Narrow titles
Block and event titles wrap only between words. When a word doesn't fit the column, the title keeps to one line and truncates ("Denti…") rather than hyphenating ("Den-tist").

### Now-line
A 1 pt system-red line across the block area with a red capsule pill in the gutter, white tabular time. Hour labels within 10 minutes fade so the pill can sit there.

### Estimate chip
Optional estimates in quick entry and task detail: 15m · 30m · 1h · 2h · Custom.
- **Unselected:** accent text on a 12% accent wash, a 28 pt capsule inside a 44 pt hit area on iOS. In dark the wash is 14% and the text the accent mixed 30% toward white (`Palette.chipText`, `Palette.chipWash`), whatever the Mac's accent: indigo on its own 22% wash was only 3.6:1. Computed: about 5.8:1 over a dark grouped cell (`#1C1C1E`) and 4.8:1 over an elevated one (`#2C2C2E`); light 5.0:1 on white. Measured in the running apps: 5.9:1 in the iPhone's dark sheet, 6.2:1 in the Mac's dark popover and 4.8:1 in its light one. Review's and Close the Week's outcome chips share the style (decided 2026-11-29).
- **Selected:** white on `AccentFill`, with the selected trait.
- **Pressed:** 60% opacity. Selection animates with `Motion.standard`.

### Estimate prompt
"How long will this take?" (Heading, a VoiceOver heading), the task's title (Subhead, secondary, two lines), the estimate chips; a preset places the task at once, Custom adds the Stepper and Add (prominent). `Spacing.l` padding.
- **Popover** for a drag drop on the Mac and a regular-width iPad: above the grid's drop slot, pointing down at it, and below the Anytime strip; the system flips it when there's no room. A slot out of view gets the popover at the timeline's nearest edge, so there is always one to dismiss. It stays where the task was dropped while Custom grows the ghost, and grows upward as Custom adds its footer. `PlanStyle.promptWidth` (400 pt) wide. No Cancel: a click or tap outside and Esc cancel, so the footer shows only for Custom's Add. While it's open the day's blocks, events, anytime rows and empty grid take no clicks, so the click that dismisses it on the Mac never also ticks a block, opens a task or starts the double-click that makes one (decided 2026-11-29, replacing the system default). Esc also cancels from the page, and on iPad from an invisible cancel shortcut, in case the system doesn't take it. On the Mac the prompt brings its window forward and gives it the keyboard, so Esc works after a drag from another window too (#234). On iPad it's as tall as its content and scrolls when large text doesn't fit; an iPad window that goes compact turns it into a sheet the window's width, which a swipe down cancels.
- **What a popover's closing cancels:** turning the page, a tab switch (the app's own too) and, on the Mac, switching to another app, which closes a transient popover (system behaviour; the sheet survived that). Add to … for a task without an estimate cancels it too: the popover closes first and the new prompt opens about 0.4 s later, never in its place at once; another asked for meanwhile waits in its place. Turning the page meanwhile cancels it, and an add says it didn't happen. On the Timeline the empty strip that stayed while the popover was open collapses as it closes, as after any drop, and the grid moves up with it.
- **Sheet** on iPhone, in a compact window, and for Add to … from the Mac's menu or VoiceOver, which have no slot to point at: Cancel leading, Add trailing. On iOS one detent, the measured height of its content (`PlanStyle.promptHeight` until measured), so the chips show above the fold at any text size, and what doesn't fit scrolls; `PlanStyle.promptWidth` wide on the Mac. A tab switch, the app's own included (the morning gate, ⌘N, the Lock Screen's backlog button), doesn't cancel its drop: only its own dismissal does, which announces an add.

### Review rows
The evening session's second page: one list, a section per unreviewed day with its date and "5 of 7 done · 2 left" on the heading line (decided 2026-11-21, timeline-redesign D2: no actual-time step).
- **Checkbox:** the leading circle is the done toggle, as on the Timeline: accent circle while not done, filled grey check once done. A 44 pt target taken back out of the layout, so the row doesn't grow.
- **Outcome chips:** Tomorrow (Today in the morning) · Backlog on rows that aren't done, in the estimate chip's style (accent on the wash, white on `AccentFill` when chosen; a second tap clears). Drop lives in the row's ⋯ menu and shows as a third, chosen chip once picked; a leftover row has Tomorrow · Drop instead (below). The chips stack when they don't fit one line.
- **Worked on It:** above Drop in the ⋯ menu, a checkmarked toggle with one fixed label (`clock`) that keeps the row's planned length as effort if it goes to Tomorrow or the Backlog. Hidden while Drop is chosen, which erases it. VoiceOver gets "Worked on It" / "Remove Worked on It".
- **"· Worked on it":** follows the time on the same line ("9:00 – 10:00 · Worked on it"), in the time's style, only on rows that aren't done, since only those keep it at Finish. It wraps at large sizes, never truncates.
- **Closed rows** (moved, sent to the backlog or dropped by an earlier review): the outcome's glyph and word, secondary, no controls. One with effort kept reads "Moved · Worked on it" or "Back in the backlog · Worked on it"; a leftover's dropped session reads "Dropped · Task done".
- **Leftover rows** (an open block of a task already done, as on the Timeline): "· Task done" follows the time and comes before "· Worked on it" ("9:00 – 9:30 · Task done · Worked on it"), in the time's style, wrapping at large sizes and never truncated; VoiceOver adds ", task already done" after the state. Ticked in the review, it's an ordinary done row and the marker goes. Its chips are Tomorrow · Drop, with no Backlog, since the task is in no list to go back to, and Drop is always shown there. The ⋯ menu holds Worked on It only: Drop is the chip, and red is kept for what destroys something. While Drop is chosen the menu has nothing to offer, and a hidden copy of its label holds the place so the row doesn't shift. Drop ends only that session and the task stays done, as Remove does on Plan; the closed row reads "Dropped · Task done" ("…, Dropped, task already done"). Skip drops a leftover's session the same way.
- **All to Backlog** (#127): only when more than one day waits (with one, Skip already does it), and on past days only, never tonight's: a plain accent Footnote button under the day's rows, so they've gone by before it's reached. It shows when two or more rows that can go to the backlog have no choice, and stays, disabled once none is left, so nothing jumps. It chooses Backlog on those rows as their chips would, leaves every choice made, and leaves a leftover to be decided. Nothing is saved until Next. On iOS it has its own 44 pt height, not an outset over the last row's chips. VoiceOver reads the day after its title and announces "Backlog chosen for 3 tasks".
- **Next** is the bar's prominent button once every row has a choice, disabled before; **Skip** beside it sends the rest to the backlog.

### Close the Week
The weekly session's first page, in the review rows' language: a first row with how the week went ("2 of 3 goals achieved · 11 tasks done", Heading with tabular numerals) over a Footnote hint, then a section per week, headed by its dates, and after them a section per month left open, headed by its name ("October 2026").
- **Goal row:** the goal row's title, parent line, count and progress bar, with the outcome chips under the bar: Achieved · Continue · Back to "…" (only with a parent), in the estimate chip's style. Drop lives in the row's ⋯ menu and shows as a chosen chip once picked. The chips stack when they don't fit one line. A chosen chip is replaced by another, never cleared, since every goal needs an outcome.
- **Next** is the bar's prominent button once every goal has an outcome; **Skip** beside it continues the rest.
- **Closed:** after Back, `ContentUnavailableView` with a check, "Week Closed" and the result line.

### Goals for the Week (and Month)
The weekly session's goals pages: a system grouped list with the week's dates (or the month's name) as the bar's subtitle. Goals for the Month comes first while the week's month has no goals set (normally at its first week), and is the same page with projects as its suggestions. Each goal is a section: its goal row (which opens the goal), its open tasks with where each stands, Add Task and Add from Backlog, as in the goal's detail. Then New Goal in a section of its own, and Suggestions: a title over a Footnote line ("Project · 2 open tasks") with an accent `plus.circle` on the trailing edge; the whole row is the button. Next is always enabled.
- **For:** on the month page, a menu of three months by their bare names ("December 2026", "January 2027", "February 2027"), the page's month chosen; the page's month is often not the calendar month, so "This" and "Next" would mislead. While a later month is picked, the section's Footnote footer says where the goal goes: "It shows under Coming Up at the end of this page, and again when you set January's goals." The week page's For row stays a value.
- **Coming Up:** the month page's last section, after Suggestions, headed "Coming Up" as in the Goals tab: the open goals of its two later months, earlier month first, each a goal row with its month as the dates ("January 2027"), under a Footnote footer: "Goals for a later month. Each comes back when you set that month's goals." Left out when there are none; closed ones stay in the Goals tab and on their own month's page.
- **Copy:** the month page names its month: "No goals for December yet. Add one, start from a suggestion, or go on without." and "A tap starts a December goal under it." ("an" before a vowel). The week page keeps "this week".
- **After Add:** a goal for a later month scrolls into view with Standard once the sheet has closed (no animation under Reduce Motion) and VoiceOver announces "Added to January 2027"; focus stays where the system puts it after the sheet. A goal for the page's month, Cancel, a failed save and a goal arriving by sync do neither.

### Your plan
The evening session's last page: a segmented Timeline · List switch, the day's summary line (blocks, planned, free) and a card (26 pt corners, the system background on the grouped canvas, a hairline) holding the day's timeline or its blocks as a list, title over time. The card's header has the day and date and an expand button (icon only) that grows the card to nearly the whole page with Settle, hiding the switch and the summary.

### Session end and the reminder offer
The evening session's intro after Done: a secondary `checkmark.circle`, "Tomorrow is planned." (Large Title), "It's on the Timeline. Change it there any time." (Subhead, secondary) and a bordered Plan Again, centred; it scrolls only when it doesn't fit (the largest text sizes). Once per device, for someone who never set the evening reminder there, a system tip sits 24 pt under Plan Again, the column's full width: a secondary `bell` (decoration, so no accent), "Get a reminder each evening?", a line naming the evening start, and one action, Turn On, on `AccentFill`; TipKit's ✕ declines it for good. It enters with Standard. After Turn On, one centred Footnote line takes its place (secondary, or `Palette.error` for a failure) saying what happened, and VoiceOver announces it. Unlike the block-move tip it shows under VoiceOver: it offers a setting, not a gesture.

### Evening cue
The Timeline's bar above the tab bar from the evening start while a day waits for review or the week's goals wait to be set: a secondary `moon.stars`, "Evening session" (Heading) over what's next (Footnote, secondary), and a prominent Start that opens Plan. Glyph and detail drop at accessibility sizes. Plan's tab carries the system badge with the number of days waiting, all day.

### Buttons
System styles throughout. Prominent buttons (Next, Done, Start, Add) are `.borderedProminent` with `.tint(Palette.accentFill)`; everything else is plain or bordered in the accent. Destructive actions use the system red role, with `.tint(Palette.error)` on swipe actions, which the app-wide accent tint would otherwise turn indigo. Toolbar actions whose symbol would need explaining are words: "Skip" in Review, "Completed" on the Backlog.

### Failed saves
A failed save keeps the change and shows a system alert, "Couldn't Save the Change" / "It isn't saved yet. The app keeps trying.", with OK. That alert then stays quiet until a save succeeds.
- **The window shows it,** one alert for all its screens and for Undo: the Backlog, block edits on the Timeline and on Plan, goals, a task's detail and checklist templates. So it's seen when the screen closes as its save fails, or another tab is in front by then (a Backlog tick completes a moment after the tap), and a store that fails every save raises one alert, not one per screen. On the Mac, Settings is a window of its own.
- **Recently Completed:** the sheet shows its own, and hands it to the window if it closes first with the change still unsaved. A sheet added later that opens a task must do the same.
- **Add from Backlog:** the sheet closes as it saves, so the window shows the alert once the sheet has closed.
- **VoiceOver:** some block edits also end in ", not saved yet". It says which edit the alert is about, and is all there is to hear while the alert stays quiet.

Quick entry keeps its Footnote line under the field. Add Task on a goal's page and on Plan's goals page shows the same line over its field, since the keyboard covers what's under a field in a list. In both the title stays in the field and return tries again. A title still typed as Plan's page goes away is kept as a task, under the alert. Review's Finish and the weekly pages' Next have their own alert. Planning a task and a tap on a suggested goal show none for now: a failed save there takes the change back, so "The app keeps trying" wouldn't be true.

### Undo
Shake on iOS, ⌘Z and the Edit menu on the Mac (⇧⌘Z for Redo); no undo button or toast. The menu names the action in the words of its own button where it has one: "Undo Complete", "Undo Delete", "Undo Remove", "Undo Move to Anytime", "Undo Move to Timeline", "Undo Log Work Done", and otherwise plainly: "Undo Mark Done", "Undo Mark Not Done", "Undo Move", "Undo Change Length", "Undo Move to Another Day", "Undo Plan Task", "Undo New Task". The change animates back as a drop does. An undo that no longer fits, because the task or block has changed since, does nothing and says nothing.

### Lists and quick entry
The Backlog is a system list drawn as task cards (decided 2026-11-20, when the stock grouped list read as primitive). On iOS each row is its own rounded card, 8 pt apart, through the list's row spacing, so swipes and drag-reorder stay the system's; there are no dividers and no chevrons. The card's fill is rounded itself, so a swiped row stays a card beside its action instead of ending in a straight edge. The Mac keeps its plain list rows. Under the title, a secondary line gives the count and the estimated total ("9 tasks · 5h 15m estimated").

A backlog row is a completion circle, the title (Body, up to two lines) and its estimate (Duration subhead, secondary) on the trailing edge; a task without an estimate shows nothing there. At accessibility sizes the estimate goes under the title, which takes up to four lines.
- **Circle:** as on Today and in Review, accent while open (Title 3, a 44 pt target taken back out of the layout). A tap shows a filled grey check and a secondary title for 0.45 s, then the row leaves; a second tap in that time takes it back. Complete and Delete stay as swipes, and both can be undone (shake on iOS, ⌘Z and the Edit menu on the Mac). A short swipe shows Delete; pulling on deletes without a second tap, as in Mail. Complete has no full swipe. Plan's backlog rows have no circle: they are for dragging.
- **Landing:** a captured row carries the accent wash for a second and fades with Linger, so the eye finds it at the far end of the list from the field.

Quick entry is pinned below the list. On iOS the chips and the field share one Liquid Glass card (26 pt corners, 16 pt side margins) that floats above the tab bar while the list softens behind it: a `plus` glyph, the borderless field, and a send button (white arrow on `AccentFill`) that appears once something is typed and does what return does. This is the one place the app puts glass on its own control, by the owner's overrule of the no-custom-glass rule on 2026-11-20, after Messages' field. The Mac, with no glass on macOS 15, keeps a bordered field on the system bar with 16 pt padding. Return saves, the row lands with `Motion.standard`, the field clears and keeps the keyboard. A pull down on the list takes the keyboard with it, as in Messages, with the card riding on top.

### Capacity bar
A 6 pt capsule: secondary track at 20%, accent fill, orange past the free time, with a tabular label above. With no working hours left to count (past them on today, or none on the timeline) the label says so in place of the free time ("15m planned · working hours are over"), the track stays empty and nothing is orange. Without calendar access a footnote line follows, with its way out (Show Calendar or Open Settings) as a borderless accent button at its trailing edge, its hit area grown to 44 pt without moving the layout.

### Goals
The Goals tab is a system grouped list: Still Open, This Week, This Month, Coming Up and Projects, the current week's and month's dates at the trailing edge of their headings in tabular numerals; then Earlier and Closed Projects, which look back. Coming Up is in time order, by each goal's week or month, a week before a month that starts the same day.
- **Goal row:** the title (Body, up to two lines) over a Footnote line in secondary (its dates where the heading doesn't give them, then the goal it's part of, so a long parent name is cut before the month), the count ("1 of 3", Duration subhead, secondary) on the trailing edge, and the progress bar under both. At accessibility sizes the count goes under the Footnote line, as the backlog row's estimate does, and the title takes up to four lines and the Footnote line two: beside the count, the row kept a broken word of the title and "Ja…" of the month.
- **New Goal:** For is a menu. In the Goals tab and a goal's detail it counts from today and says so where it's true: "This Week · …", "Next Week · …"; "This Month · November 2026", "Next Month · December 2026", then "January 2027", as a date picker goes Today, Tomorrow, then dates. It goes back to the first entry when the horizon changes, and Part of quietly drops a goal that no longer fits the chosen period (a month that starts after the chosen week ends).
- **Progress bar:** the capacity bar's 6 pt capsule and track, accent fill to the finished share, animated with Standard. The count beside it is the accessible form; the bar is hidden from VoiceOver.
- **Closed goal:** a secondary title, the outcome's glyph and word in the Footnote line (Achieved, Continued, Sent back, Dropped) and a grey fill in place of the accent: a record, not something to act on. The glyph and word sit in a plain stack, since a `Label` in a list row opens a wide icon column.
- **In planning:** Plan's backlog (drawer and pane) and the Timeline's bubble give each of the week's goals a section between the marked tasks and Everything Else, headed "Build the drone · 2 left" in the list's own section header style. Rows under it leave the goal's name out, since the heading has it.
- **Period row** (Earlier, a project's Weeks): the dates (Body, tabular numerals) over a Footnote line in secondary: the result line in Earlier, the goals' titles and the tasks done in Weeks. No count on the trailing edge, since the line says it. It opens the period's page: the goals under the result line as the section's header, the title "Week of 9 – 15 Nov" or "October 2026" inline.
- **Goal detail:** a list like the task's: the title (Heading), a summary line ("1 of 3 tasks done" and the dates) over the bar, Part of as a menu, Continues and Continued in as navigation rows with the other goal's dates, then Goals, Tasks, Done, a project's Weeks and Notes. Goals is left out of a closed goal with none under it. A task row has its title and where it stands on the trailing edge (Duration subhead, secondary); a done one a grey filled check and a secondary title. Closing lives in the bar's ⋯ menu, which is left out when nothing applies.

### Empty states and first run
Empty states say what goes here and how it gets there, in the plain voice, and never stand in for a missing feature.
- **System lists** (Backlog, Plan's backlog pane) use `ContentUnavailableView` with the tray symbol. A first use explains capture ("Start Your Backlog"); a cleared list only says so ("Backlog Clear"). Plan's pane points at its own quick entry on iPad and the Mac; the iPhone's drawer, which has none, adds Add a Task, which opens the Backlog's quick entry as ⌘N does.
- **Timelines** (Today, Plan) put a Subhead title and a tertiary Footnote hint in the blocks column, beside the hour gutter, over an opaque patch (both timelines, 12 pt corners) so hour lines don't run through the text, tinted a shade off the canvas (grey 7%, 14% dark) so it reads as a panel, not a hole in the grid (decided 2026-11-29). They follow the timeline's accessibility1 cap.
- **First run** is the rhythm in three steps on Today's empty day, one per tab and with that tab's symbol in secondary (Heading title, secondary Subhead line), then Add a Task (prominent) and Show Calendar (bordered). No welcome screen: nothing to dismiss, and nothing between launch and capture. At large text it falls back to the short message.

### When the store doesn't open
The app's data can't be opened: a centred `ContentUnavailableView` with a plain `exclamationmark.triangle` (the view's own grey, not `Palette.error`) takes the place of the whole main window, and on the Mac of Settings' Templates tab; Settings' other tabs keep working. It scrolls only when it doesn't fit.
- **Copy:** "Couldn't Open Your Data", then that nothing was deleted, what to try, and on iPhone and iPad not to delete the app, which would delete the data. A store from a newer version says "Update Daily Planner" instead and has no button, since only an update helps. It never offers to reset or delete anything.
- **Try Again:** prominent, at the large control size, and Return on the Mac. A try that fails says so under the button, "Still couldn't open it." (Subhead), and VoiceOver announces it. The app also tries quietly each time it comes to the front, with no line and no announcement.
- **Error code:** one last line, "Error NSCocoaErrorDomain 259" (Footnote, secondary, selectable), for a bug report. The whole error goes to the system log.

### Motion
Short and settled, from critically damped springs with no overshoot (`Motion` in `Tokens.swift`):
- **Step** (0.12 s): each 15-minute step of a drag.
- **Lift** (0.15 s): a block lifting, its shadow settling.
- **Standard** (0.2 s): a tick, a drop, a chip, a row landing, the capacity bar.
- **Linger** (0.4 s ease-out): a landing tint fading, on the Anytime strip and on a captured backlog row.
- **Settle** (0.3 s): the drawer and your plan's card expanding; the evening session's pages cross-fade, never push, so two screens with different backgrounds don't slide over each other.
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
