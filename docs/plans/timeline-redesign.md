# Plan: Timeline tab and the evening questionnaire

Base: `main` @ 7d4ccf7. Requested 2026-11-21 after trying the app.

## Why

Today and Plan overlap: both show a day's timeline, and Plan also does quick
scheduling for today. Meanwhile neither does the whole job. Putting a task
on today means four steps (Backlog, Plan, switch to Today, drag), and only
then does it show on Today. Settings sit on Today and Plan but not on the
Backlog.

The new split:

- **Timeline** (was Today) shows any day, like Calendar's day view, and does
  all the quick scheduling: create a task where you hold, and drag one in
  from a backlog bubble.
- **Plan** does only the evening session, as a short questionnaire.
- **Settings** gets a tab of its own.

## Decisions (2026-11-21, with the user)

- **D1 Settings is a fourth tab** on iPhone and iPad: Backlog · Timeline ·
  Plan · Settings. The gear leaves Timeline and Plan. The Mac keeps its ⌘,
  Settings window and gets no tab.
- **D2 Review is lightweight.** Each of the day's todos gets one of three
  choices: tick it, Tomorrow, or Backlog. Drop sits in a menu. A done block's
  planned time counts as its actual time, with no confirm step. A one-line
  summary ("5 of 7 done") at the top. The 14-day accuracy figure keeps working
  from planned = actual until a stats screen needs better numbers.
- **D3 A missed evening is reviewed the next morning.** The questionnaire
  reviews the unreviewed day(s) and plans today instead of tomorrow. The
  morning gate (open Plan on the first launch of a day with an unreviewed
  day) stays.
- **D4 One PR per piece**, in the order below, each tried in the simulator.

## PR 1: Timeline tab, day paging, Settings tab

- Rename the Today tab to **Timeline** (same icon). The view shows one day at
  a time, today by default.
- **Swipe** left for the next day, right for the previous one, like Calendar.
  A horizontal paging scroll view over day pages, so the page follows the
  finger. It's locked while a block is lifted, so a block drag never pages.
- The title reads "Today", "Tomorrow", "Yesterday", or the weekday, with the
  date under it. **Small chevrons** (‹ ›) sit either side of it and step one
  day. On the Mac they're toolbar buttons, with ⌘← and ⌘→.
- A **Today** button at the top left appears when another day is shown and
  jumps back.
- Per day:
  - Past days and today keep checkboxes, so a forgotten tick can be made
    later. Future days have none, as on Plan: ticking ahead would complete
    a task early.
  - Move and resize work on every day.
  - The now-line, the scroll to now, the empty-day rhythm message and the
    move tip are today's only. Other days scroll to their first block, or
    to the start of the hour range.
- **Settings tab** wraps `SettingsView` in its own navigation stack. Leaving
  the tab posts `.settingsClosed`, as closing the sheet did, so a new evening
  start applies at the same point.
- Copy that says "Today" for the tab ("Work from Today", the hour-range and
  calendar notes in Settings) says Timeline.

## PR 2: hold on empty timeline space to create a task

As in Calendar: a long press on empty grid (no block, no event under it)
drops a 30-minute ghost at the snapped time. Letting go asks for a title in
an inline field, and return saves a `Todo` with a block on that day at that
time. Dragging before letting go stretches the ghost, which sets the
estimate. Cancel, or an empty title, removes the ghost and writes nothing.
On the Mac a double-click on empty grid does the same.

Since 2026-11-30 the drag after the hold sizes the task instead of moving
it: the held cell anchors it and the finger stretches it up or down, and the
sheet then asks only for the title (`HoldCreate.range`). A hold let go in
place still gives 30 minutes and the chips. On the Mac a drag on empty grid
sizes straight away; the double-click stays. On the Timeline's today a slot
that has started offers a Done toggle, which logs it as done with the range
as its actual time (TODOS.md, "Drag from a start time to an end time").

## PR 3: backlog bubble on Timeline

- A backlog button (tray icon) at the top right of Timeline.
- A tap blows a bubble up from the button: anchored top right, scaling from
  the button's frame, about a third of the screen high, over the all-day row
  and the Anytime strip.
- It lists the backlog, with the "for tomorrow" tasks first (from PR 4's
  review; until then, plain backlog order).
- **Dragging a task out of the bubble closes it**, so the Anytime strip and the
  whole timeline are drop targets again. A drop lands as on Plan: on the
  grid with a time, on the strip without, and the estimate prompt when the
  task has none. Tap outside or the button again to close.
- On iPad the same bubble, narrower. On the Mac, a popover from the toolbar
  button.

## PR 4: the evening questionnaire on Plan

Plan stops being a timeline. It becomes four pages, with Back and Next:

1. **Intro**: "Let's review today and plan tomorrow." (In the morning after a
   missed evening, "Let's review yesterday and plan today", D3.)
2. **Review today**: the day's todos in one list. Each one: tick it (a
   forgotten tick), **Tomorrow** or **Backlog**. Drop is in its menu. **Skip**
   sends every open todo to the backlog and goes on. Several unreviewed days
   are listed one after the other, oldest first.
3. **Plan tomorrow**: tomorrow's timeline, as on the Timeline tab, with the
   backlog more prominent than the bubble: on iPhone a drawer that starts at
   medium height (today's Plan drawer), on iPad and the Mac the side pane.
   Tasks marked Tomorrow in step 2 are listed first, under their own
   heading.
4. **Your plan for tomorrow**: a Timeline · List switch, then a large card
   with either tomorrow's timeline or the list of its blocks with their
   times. An expand button on the card's top right grows it to nearly full
   screen. Done closes the session.

### "Tomorrow" in review

Today's Tomorrow outcome puts the block straight onto the plan of the next
day. The questionnaire instead marks the task **for tomorrow**: it goes back
to the backlog, and the planning page lists it first. That needs one new
field, `Todo.preferredDay: Date?` (CloudKit-safe: optional, added). It's
cleared once the task gets a block on or after that day, and ignored once
the day has passed, so a task never stays pinned to the top. The block keeps
the outcome `moved`, so history reads as before.

### What this retires

- The Today · Tomorrow switch on Plan, and the standard day's role in picking
  it. Plan always plans the day after the last unreviewed day (D3), so the
  "Standard day" glossary entry changes with this PR.
- The actual-time confirmation and the full day summary in Review (D2).
- `TomorrowShapeView`, which page 4 replaces.

Nothing in the data model is removed; old reviews keep their actual times.

## Open questions for later

- Whether the Timeline needs a week strip under the title (as Calendar has)
  once paging is in daily use.
- Whether Mac and iPad want the backlog bubble or a permanent side pane on
  Timeline.
