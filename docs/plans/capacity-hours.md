# Plan: Capacity hours apart from the timeline's visible hours

Branch: `capacity-hours` · Base: `main` @ a1dc8b0 · Todo: `docs/TODOS.md` › Plan tomorrow · Spec: plan-calendar-events R8

## Goal

The capacity bar ("6h 30m planned · 9h free") counted free time as the
Settings timeline range minus busy calendar events. The default range is
06:00–24:00, so a day with 3h of meetings read "15h free" and the bar almost
never turned orange (R8). Now the bar counts **working hours** of their own,
while the timeline keeps showing the wider range.

## Decisions

The user chose each of these at the plan gate, all as recommended.

- **D1: Working hours default to 09:00–18:00, and a narrowed timeline carries over.**
  At launch, `WorkingHours.migrate` writes the working-hours keys once, if
  they're missing:
  - as a copy of the stored timeline range, if that isn't the default
    06:00–24:00 (R8 used to suggest narrowing the timeline to your working
    day);
  - otherwise as the default.

  Writing them in both cases is what makes it run once, so a timeline changed
  later is never copied.
- **D2: The counted range is where the working hours and the timeline's Settings hours overlap.**
  It isn't widened. A block can't be dropped outside the drawn range
  (`BlockDrag.placementBounds`), so hours the timeline doesn't show can't be
  filled and don't count as free.
  - The two sets of pickers stay independent: narrowing the timeline never
    rewrites the working hours.
  - `WorkingHours.counted(within:)` takes the overlap. It's empty, never
    backwards, when the two don't meet.
- **D3: On today, free time counts from now.** Once the counted range is empty or past (`DayCapacity.hours`):
  - The label replaces the free time with "working hours are over", or
    "working hours not on the timeline".
  - The track stays empty, and nothing turns orange (`isOver` is false).
  - This replaces a bare "0m free", which looked broken.

  The plan said this note would go in the bar's footnote line. The label
  holds it instead, so it doesn't compete with the calendar-access note.
- **D4: Timed blocks count only their minutes inside the counted range; anytime blocks count in full.**
  - On today only open blocks count, as before. Clipping to the range from
    now does the trimming `Block.remaining` used to do, so that function is
    gone.
  - An evening block no longer uses up working time.
- **D5: Settings gets a Working Hours section after Timeline, on the Mac and iOS.**
  - Starts and Ends pickers offer only valid pairs. Their VoiceOver labels are
    "Working hours start" and "Working hours end", so they don't sound the
    same as Timeline's.
  - The footer is one sentence. A second appears only when the timeline hides
    some of the hours ("Only 10:00 to 16:00 counts: …") or all of them.
  - Timeline's footer no longer mentions the bar.
- **D6: Working hours are per device**, like the timeline range. They're not
  in `SettingsSync`: ADR 0001 syncs only settings that decide how synced data
  is read.
- **D7: One helper for both callers.** Plan's bar and the Your plan summary
  both go through `Block.capacity(on:from:today:now:timeline:working:busy:)`.
  - Before, the summary passed no `from:` and counted done blocks, so on
    today it disagreed with the bar.

### Not in this slice

- **Working hours per weekday.** Added as an "if missed in daily use" TODO;
  the app has no notion of days off.

## Files

| File | Change |
| --- | --- |
| `Support/WorkingHours.swift` | New: keys, default, valid pairs, `counted(within:)`, `migrate` |
| `Support/DayCapacity.swift` | `Planned` (timed span or anytime length), `counting:` range, `hours` state, label for no hours |
| `Models/Plan.swift` | `Block.capacity` replaces `Block.remaining` |
| `DailyPlannerApp.swift` | `WorkingHours.migrate(.standard)` at launch |
| `Views/DayPage.swift`, `Views/PlanResultPage.swift` | Working-hours `@AppStorage`, the shared helper, preview keys |
| `Views/CapacityBar.swift` | Doc comment, previews |
| `Views/SettingsView.swift` | `WorkingHoursSettingsSection`, Timeline footer, previews |
| Tests | `WorkingHoursTests` (+ migration), `DayCapacityTests`, `PlanTests` and `TodayBlocksTests` (the helper), `CalendarEventTests` |

## Review record

`/autoplan` ran lean, in plan mode, with one read-only reviewer covering
product, design and engineering. Its findings were folded into D1, D3, D4, D5
and D7:

- D3 and D4 together made every evening block read as over;
- the upgrade would have cut free time for anyone who followed R8's advice;
- the summary and the bar disagreed on today;
- the two Starts/Ends pairs sounded the same to VoiceOver;
- the footer was long, and its times weren't formatted for the locale;
- "0m free" looked broken after hours;
- building the overlap naively traps when the ranges don't meet;
- the `DayCapacity` API was cluttered;
- the preview defaults suite name didn't include the working hours.

## Verification

- Unit tests, on the Mac destination:
  - valid pairs, choices and `with` clamping;
  - the overlap: inside, partial, disjoint and wider;
  - the migration: a new install, a default or corrupt timeline, a
    customized timeline, already stored, and that it runs once;
  - clipping, and before, inside and after working hours on today;
  - an empty overlap;
  - the helper on today and on another day.
- On a fresh iPhone 18 Pro simulator (iOS 27.2):
  - Settings shows the section and both footers (the default, and the
    timeline at 10:00–16:00);
  - with sample data at 11:00, Plan Today reads "44m planned · 3h 59m free"
    over the 06:00–24:00 timeline;
  - with working hours 08:00–10:00, it reads "15m planned · working hours are
    over", with an empty track.
- Not checked on the Mac. Its Settings section uses the same `Form` code.
