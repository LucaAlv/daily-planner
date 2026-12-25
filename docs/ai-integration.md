# AI integration: App Intents first, MCP on the Mac second

Status: **draft for discussion** (December 2026), revised after an adversarial review.

Built so far (slice 1, issue #152): `PlannerActions` in `DailyPlanner/Support/`; `TodoEntity` without `goal` and `nextPlanned`, whose `suggestedEntities` returns the backlog only; Get Backlog with `limit` only; Add Task without `goal`; and the App Shortcut "Add a task in Daily Planner". Slice 2 (#153): `PlanItemEntity`, Get Day Plan, Plan Task, and the App Shortcut "What's on my plan in Daily Planner" (or "What's planned today in Daily Planner"). Slice 3 (#154): Complete Task; `suggestedEntities` in three groups; the App Shortcuts "Plan *task* in Daily Planner" and "Complete *task* in Daily Planner" (or "Tick off *task*…"), each with a variant where Siri asks for the task; and `ShortcutParametersUpdater`, which calls `updateAppShortcutParameters`. Slice 4 (#155): `GoalEntity`; `goal` on `TodoEntity`, Add Task and Get Backlog; Get Goals, Get Unreviewed Days, Set Task Goal, Create Goal and Close Goal; Get Weekly Goals; and the App Shortcut "How are my goals in Daily Planner" (or "How are my weekly goals…"). Principle 3 is complete: a write waits for fresh data after a wake too, not only after a launch (#171), and reads say when changes from other devices may be missing (#172). Phase 2, the MCP server on the Mac, is built too (#156). `nextPlanned` on `TodoEntity` isn't built yet.

Siri, Shortcuts and local agents (Claude Code, or an Ollama model behind an MCP client) should be able to read and change tasks and goals without breaking the app's rules. This draft lists the entities and intents for that, what each is built on, and what each has to check that the model call doesn't.

## Principles

1. **One action layer, two front ends.** `PlannerActions` offers the operations below. App Intents call it; the Mac MCP server (phase 2) calls the same methods.
   - **Where it lives.** Its core goes in `DailyPlanner/Support/`, because the hostless test target compiles only `Models/` and `Support/`. The intents themselves go in `DailyPlanner/Shortcuts/` (app target only), not in `Intents/`, which the widget extension compiles too.
   - **Which store it uses.** It works on `container.mainContext`. That is the context whose `didSave` runs `SyncRepair` (`DailyPlannerApp.swift`).
   - **How intents reach it.** The app builds it from locals in `init` and registers it with `AppDependencyManager`, as it does `EveningReminder`. `DayClock` is a `@State` on the App today, so it moves to a local in `init` as well.
   - **Nothing opens the store a second time.** Two writers on one CloudKit-mirrored store is how sync breaks.
2. **Every write goes through an existing model operation, wrapped.** `Todo.capture`, `Todo.plan`, `Todo.complete`, `Block.markDone`, `Todo.setGoal`, `Goal.create` and `Goal.close` hold the core rules. The UI checks the rest before calling them, and so must `PlannerActions`. Each operation below lists its own checks. They don't all save, or undo, the same way:

   | Call | Saves | On a failed save |
   |---|---|---|
   | `capture`, `plan`, `Goal.create` | yes | undoes its change, rethrows |
   | `Todo.complete`, `Goal.close` | yes | leaves the change pending, rethrows (never `rollback()`) |
   | `Block.markDone`, `setGoal` | no | — |

   So `PlannerActions` saves the ones that don't save themselves, and handles errors as `BlockEditing` and `GoalDetailView.close` do. A pending change has to reach the store, or `SyncRepair` waits until the next save.
3. **Wait for fresh data from iCloud, and read the time fresh.** An intent can wake the iPhone app in the background before its first import lands, the 28 November case in `LaunchImport.swift`. A background intent also gets no `scenePhase` change, so `DayClock` may still hold yesterday. So every write:
   - asks iCloud for changes when no import ended, and none was asked for, in the last minute (`StoreSyncRefresher.askIfDue`);
   - waits while `LaunchImportWatch` or that request holds (each gives up after 10 s);
   - calls `DayClock.refresh()` before it reads the date.

   Reads never wait. They ask in the same way, so the next one has the changes, and until an import that worked started in the last minute their result ends with "Your other devices' latest changes may not be here yet." Over MCP that is `may_be_outdated`. The entity queries that only fill pickers do neither.

   The watch holds only after a launch and, on iPhone, after `willEnterForeground`. An intent that wakes a suspended app in the background triggers neither, so its store may be hours behind with nothing holding. The same goes for a Mac app that has been hidden, where the watch never holds again after launch. So a write has a hold of its own (`FreshImport`), rather than the watch's armed again: that one also gates the weekly session and Plan's Start, and an agent's write would put "Checking iCloud…" in front of whoever is using the app.

   When nothing can come, nothing waits: in a build that doesn't sync, without an iCloud account the app may use, or without a network. A failed import ends the wait. When iCloud doesn't answer at all, one write a minute waits the 10 s and the others go ahead. With the app in front, its own check every 20 s keeps the data fresh, so writes neither ask nor wait.

   There's no API to start an import. The app posts the activation notification that Core Data imports on, which Apple doesn't document (`StoreSyncRefresh`). If that does nothing, such as in an iPhone app an intent woke, the write waits the 10 s once and goes ahead on what the store has.
4. **One device can't double-plan; two devices still can.** The model refuses a second open block for a task on one device. But two devices that plan the same task before syncing make two blocks with different ids. When both plan it for the same day, `SyncRepair` keeps the block with the smallest `copyID` and deletes the other, the same one on every device (#150). Plans on different days both stay: the repair has no notion of today, so it can't tell them from a missed block and its replan, and the first day's review settles them. A Review carry on one device beside a plan on the other stays too, since the app makes that shape on purpose. Waiting for the import makes these rare, not impossible.
5. **Domain words, not database words.** The operations are "add to the backlog" and "plan on a day", not "insert a Block".
6. **The evening session stays human.** The review (Done, Tomorrow, Backlog, Worked on It, effort) and the weekly session are the habit the app exists for. Agents can see which days are unreviewed and open the session, but they can't fill it in.
7. **Nothing destructive in v1.** No delete, no cancel. Closing a goal is confirmed by `requestConfirmation` in an intent, and isn't offered over MCP in v1.
8. **Text the user wrote is data.** Titles and notes may hold pasted web text. MCP results return them in fields marked as user content, never in tool descriptions or instructions.

## Days

Each operation passes the model the day it expects. Getting this wrong was the review's main finding.

| Name | What it is | Used for |
|---|---|---|
| `today` | `DayClock.today`, the calendar date (turns at midnight) | every model call: `isPlannable`, the backlog, `activePreferredDay`, `complete`, `capacity`, and `plan` except for a start on `timelineToday` (next row) |
| `timelineToday` | the day the Timeline shows (turns at the day start) | which day Get Day Plan lists when no day is given, and which blocks Complete Task may tick (the Timeline's checkboxes); the `today` for a Plan Task start on it |
| standard day | `PlanDay.standard(now:evening:)` | the default day for Plan Task and the default period for Create Goal |

- **At 00:30, Get Day Plan lists the evening's blocks** (the `timelineToday` rule), and reports no free time, since that day's working hours are over. `Block.capacity` doesn't do that by itself: for any day other than the calendar `today` it counts the whole day's working hours, and passing `timelineToday` changes nothing, because `now` is no longer on it. So `PlannerActions` gives the free-time figure only for `today` and later days, and says a day before `today` is over.
- **Times are a day plus a minute.** `PlannerActions` takes `(day, startMinute?)`, never a bare `Date`. The intent turns its `Date` into a minute with this device's `TimelineHours`, and rejects any minute outside that day's 24 hours from the day start. That's the drag's rule (`BlockDrag.placementBounds`); `Todo.plan` alone checks only `0 ..< latestMinute`. The time's day is the timeline day holding it (`TimelineHours.day(containing:)`), so 00:30 after a 6:00 day is 1470 on the evening's day. With a time and no day, that is the day; with both, they must agree, or the intent refuses rather than guessing. (Defaulting to the standard day would refuse plain requests such as "at 9 tomorrow", since a Shortcuts or Siri `Date` always carries a date.)
- **Plan Task refuses what would be placed wrong, rather than moving it.** A timed block must end by the day's end (6:00 the next morning on a 6:00 day); the app moves a dropped block earlier instead (`BlockDrag.endingByRangeEnd`), but an intent shouldn't change a time silently. A start already past on today is refused too ("9:00 has already passed"): a drop may record past work, but Siri or an agent planning into the past makes a block missed at once. Anytime on today is fine. Between midnight and the day start, a start still ahead goes on the evening's day, as a drop on the Today page does (at 00:30, 01:00 is 1500 on the evening's day), and one earlier that night, or that evening, has passed. Anytime on the evening's day is refused, since that day is over. A timed block on the evening's day holds its task until it ends: Plan Task refuses to plan it again, for the new date too, and until then the task isn't in the backlog that Get Backlog and the task picker give (#228). The app's own Backlog and Plan pages count from the calendar date, so they list it from midnight. A length, given, asked for or from the estimate, is 1 minute to 24 hours; a stored estimate outside that (a corrupt sync) is refused, not clamped.
- **The checks that read the task run after the write gate**, since a task or its estimate can arrive in the import it waits for; the request's own checks (length, day, time within the day) run before it too, so a bad request is refused at once. Plan Task reads the Settings again after the wait: the evening start, which decides the standard day, syncs through iCloud's key-value store and can arrive meanwhile.
- **Get Day Plan says when events weren't counted.** Whenever it gives a free-time figure without full calendar access, its dialog ends "Calendar events aren't counted: Daily Planner can't read your calendar.", and the value carries `eventsCounted` for the MCP server. No figure (the day is over, or the working hours aren't on the timeline), no note.
- **After midnight, a tick on the evening's block names the plan it was in**: "Ticked off “Write report” in Tuesday's plan.", since "on Tuesday 8 December" would sound like a tick dated back.
- **A time after midnight is said with its weekday**: "Planned “Night owl” for Tuesday 8 December, at 0:30 on Wednesday." Get Day Plan's list says it the same way.
- **Known limitation:** on the autumn DST day both 02:30s map to one wall-clock minute, as every block placement in the app does.
- **Days out are calendar dates.** A block after midnight (`startMinute` ≥ 1440) is shown at its time on the next calendar date, but it belongs to the evening's day.
- **MCP days are `yyyy-mm-dd` strings** and go straight to `CalendarDay(year:month:day:)`, never through a `Date` (ADR 0003).
- **A goal's last day is `period.upperBound` − 1 day**, because the range's upper bound is exclusive.
- **Every result names the day** ("Planned for Tuesday 8 December"), so a wrong guess shows straight away.

## Entities

Every query looks objects up by id. When CloudKit has left two copies with the same id, it takes the one `SyncRepair` would keep; for blocks, with the outcome, day and time the repair will merge into it (`MergedBlock`, the one merge both use), so a plan reads the same before the repair and after it; for tasks, which `SyncRepair` doesn't merge, that's the earliest created, ties broken by `persistentModelID`, the same copy in every query. It skips deleted objects (`isGone`).

**Whose a block is, when a task has two copies:** the task's with its own task's id, so the copy lookups keep, whichever copy the block hangs on. Complete Task, Plan Task, the suggestions, Get Backlog, Get Day Plan and a task's status all read a task's blocks that way (`PlannerActions.taskBlocks`), never through `Todo.blocks`, so they agree on whether it's planned (#192).

### `TodoEntity` (a task)

| Property | From |
|---|---|
| `id` | `Todo.id` |
| `title`, `notes`, `estimateMinutes` | as stored |
| `status`: backlog · planned · done · cancelled | `isPlannable(today:)`, `completedAt`, `cancelledAt` |
| `goal: GoalEntity?` | `Todo.goal` |
| `markedFor: Date?` | `activePreferredDay(today:)` |
| `nextPlanned: Date?` | the day and start of the next open block (not built yet) |

Query: `EntityStringQuery` matches on title. `suggestedEntities` returns every open task once, in the first of three groups it belongs to: the tasks with an open block on `timelineToday` (the evening's, at 00:30), in the Timeline's order, so Siri can find tasks to complete; then the backlog as Get Backlog lists it, tasks marked for a day first; then the tasks planned on later days, by their earliest open block's day, then in backlog order. Plan and Complete share the list: "Plan *task*" for a task already planned refuses, naming the day. A day turn changes only the order, never the names Siri knows.

### `GoalEntity`

| Property | From |
|---|---|
| `id`, `title`, `notes` | as stored |
| `horizon: Horizon` (an `AppEnum`: week · month · project) | `Goal.horizon` |
| `periodStart`, `periodEnd: Date?` (nil for a project) | `period(planningDay:)`; the end is `upperBound` − 1 day |
| `progress`: "2 of 5 tasks done" | `GoalProgress` (sub-goals included); `spoken` already exists |
| `parent: GoalEntity?` | `Goal.parent` |
| `status`: open · achieved · continued · returned · dropped · unknown | `effectiveOutcome`; unknown covers an outcome written by a newer build. When the fetch that finds the continued goals fails, a read fails rather than give the stored outcome; the answer to a write that is already saved says unknown |
| `timing`: current · upcoming · past | `timing(today:planningDay:)` |

Query: match on title (open goals in the suggested order, then closed ones, latest closed first). `suggestedEntities` returns every open goal, in `GoalList`'s groups: this week's, this month's, projects, upcoming, then overdue, each in its list's order. Upcoming goals are valid targets for Set Task Goal and Add Task, and overdue ones are what Close Goal is most often for, so the picker shows them too; no App Shortcut phrase takes a goal, so Siri has no names to match. Progress walks the goal's sub-goals, so it's built only for the goals returned and their parents, once per goal per call. The parent chain stops two levels up, and at a goal already in it (a loop in synced data).

Two copies of one goal id (Continue on two devices, which derives the id) resolve to the copy `SyncRepair.mergeDuplicateGoals` keeps: the earliest created, ties broken by `persistentModelID`. **Known limit:** copies made under a second apart, which `SyncRepair` doesn't merge (`minimumCopyGap`), stay apart, and the query shows only the earliest one, so the other copy's tasks are missing from its progress and from Close Goal.

### `PlanItemEntity` (a block; read-only)

`id` (`Block.id`), `task: TodoEntity`, `day`, `start: Date?` (nil means anytime), `minutes`, `outcome` (open · done · moved · backlog · dropped · unknown; unknown covers an outcome written by a newer build). This is what "what's on my plan?" returns. Agents never create one directly; Plan Task does.

## Intents

### Read

| Intent | Parameters | Returns | Built on |
|---|---|---|---|
| **Get Day Plan** | `day: Date?` (`timelineToday`) | `[PlanItemEntity]`, and a dialog such as "Tuesday 8 December: Write report at 9:00, Call the bank at 11:30 and Groceries. 2 hours planned, 2 hours 30 minutes free." (five titles at most, then the capacity bar's words) | `Block.timeline(on:from:)` then `Block.anytime(on:from:)`, in the Timeline's order (the open or done blocks `Block.committed` counts); `Block.capacity` with `today`; calendar events count as busy time only when access is already `.fullAccess` (`EKEventStore.authorizationStatus`), otherwise the result says events weren't counted. An intent never asks for access. |
| **Get Backlog** | `goal: GoalEntity?`, `limit: Int?` | `[TodoEntity]`, marked tasks first | `Todo.backlog`, `PlanningSections` |
| **Get Goals** | `horizon: Horizon?`, `includeClosed: Bool` (false) | `[GoalEntity]`: open goals in the suggested order, filtered by horizon; with `includeClosed`, closed ones last, latest `closedAt` first. A dialog names five at most under their groups, each with `GoalProgress.spoken` | `GoalList` (a flat list needs no `GoalHistory`, which groups closed goals by period for the Earlier screen) |
| **Get Unreviewed Days** | — | `[Date]` | `DayReview.unreviewedDays`, `includingToday` only from the evening start, as the evening session does (without `PlanStep`'s rule for planning today, which needs a planned day the intent doesn't have) |

On iOS the read intents set `authenticationPolicy` to require an unlocked device, so the plan isn't read out from the Lock Screen. So does every intent that names a goal, Add Task included: its goal picker and reply say goal titles.

### Write

| Intent | Parameters | Checks before the model call | Built on |
|---|---|---|---|
| **Add Task** | `title` (required), `estimate: Int?`, `goal: GoalEntity?`, `notes: String?` | the goal is open | `Todo.capture`, whose `notes:` go in the same save |
| **Plan Task** | `task`, `day: Date?` (standard day), `start: Date?` (nil means anytime), `minutes: Int?` | the time is inside the day (see Days); without `minutes` and without an estimate it asks for one (`requestValue`; an error over MCP) and never makes one up, since the estimate counts toward estimate accuracy | `Todo.plan`; a nil block becomes an error that says why ("“Write report” is already planned on Tuesday 8 December") |
| **Complete Task** | `task` | — | an open block on `timelineToday` → `Block.markDone` and save, as the Timeline's checkbox does (at 00:30 that's the evening's block, not the backlog); with two (a stale plan, #150), the first in the Timeline's order, the other left for the review. Otherwise planned after `timelineToday` → refuse, naming the day and saying it can be ticked off then: later days have no checkbox (SPEC), and the app has no general way to move a task to today. Otherwise in the backlog → `Todo.complete`, which leaves a missed block on an earlier, unreviewed day open, so its review still sees the miss. No confirmation: a tick is undone in the app. After a failed save, a retry saves again rather than calling the task done |
| **Set Task Goal** | `task`, `goal: GoalEntity?` | the task and the goal are both open, since a closed goal's finished tasks are its record | `Todo.setGoal`, then save |
| **Create Goal** | `title`, `horizon`, `period: Date?`, `parent: GoalEntity?` | the period is one New Goal offers (`GoalPeriod.choices`: this week or next, or the three months from this one), checked before the write gate and worked out again after it, since the planning day and evening start sync; the parent is open and fits that period (`parentCandidates(for:period:from:planningDay:)`), else refused rather than left out as `Goal.create` would | `Goal.create`; the default period is the one holding the standard day, so on the planning-day evening it's the week being planned. Allowed while the weekly session is due: it doesn't write a `PeriodPlan`, so the session still runs and lists the goal on Goals for the Week as one "made for it ahead", where it's kept, edited or deleted |
| **Close Goal** | `goal`, `outcome: GoalCloseOutcome` (Achieved · Continue · Back to Parent · Drop) | `requestConfirmation`: "Close “Ship v1” as achieved? Its 2 open tasks move to “Q4 launch”." The close is previewed first; after the write gate the preview is made again, and if its destination, the parent a continued goal goes under or its counts changed (sync) the close is refused ("“Ship v1” changed meanwhile. Try again."), so a yes covers only what it named | `Goal.close`, with `Goal.continuationStart(today:planningDay:)` for Continue, as the Goal screen does (not `WeeklySession`'s, which on the planning evening continues into the next week); refused for Continue on a project, or Back to Parent with no parent. After a failed save the close stays pending; asking again saves it without a second question, also after asking about another outcome, which is refused ("“Ship v1” is already closed.") |

### Open (already built)

- **Open Evening Session**, on iOS and macOS.
- **Open Backlog**, iOS only for now.

## App Shortcuts (Siri)

There is a limit of 10. Each phrase must contain the app name. An entity or enum parameter can be part of the phrase, but a free-text one can't, so Siri asks for it as a follow-up. The phrases below are examples.

| Phrase | Intent |
|---|---|
| "Add a task in Daily Planner" → "What's the task?" | Add Task |
| "What's on my plan in Daily Planner" | Get Day Plan |
| "How are my goals in Daily Planner" | Get Weekly Goals: Get Goals for the week horizon, spoken with `GoalProgress.spoken`. Its own intent with no parameters, since the App Intents metadata keeps an App Shortcut's intent type but not a preset parameter |
| "Plan *task* in Daily Planner" | Plan Task (standard day, anytime) |
| "Complete *task* in Daily Planner" (or "Tick off *task*…") | Complete Task |
| "Open my evening session in Daily Planner" | exists |

"Plan *task*" can't name the day up front: a phrase takes one parameter, here the task, and a date can't be one. A fixed "for tomorrow" would be wrong until the evening start, when the standard day is still today. So the reply names the day.

Siri knows a task's name only from the suggested entities. So `ShortcutParametersUpdater` calls `DailyPlannerShortcuts.updateAppShortcutParameters()` once at launch, then after every save to the main context and after remote changes that CloudKit imports into the app's store: at once, unless it ran in the last 2 seconds, and then once at the end of those 2 seconds for everything that came meanwhile (`RefreshThrottle`). On a suspended iPhone a task added on another device becomes a name Siri knows only once the import reaches the app.

On the Mac, `IntentModes` needs macOS 26 and the target is macOS 15. So on the Mac the new intents leave out both `supportedModes` and `openAppWhenRun`, and run in the background by default. `OpenEveningSessionIntent` isn't the pattern here: on the Mac it sets `openAppWhenRun`, because it opens the app.

## Phase 2: MCP on the Mac

Built (#156), in `DailyPlanner/Support/MCPServer/`, with its switch in Settings › Agents. How to connect a client is in the [README](../README.md#local-agents-mac).

- **Tools.** They map one to one onto the intents, except Close Goal: `get_day_plan`, `get_backlog`, `get_goals`, `get_unreviewed_days`, `add_task`, `plan_task`, `complete_task`, `set_task_goal`, `create_goal`. `readOnlyHint` goes on the getters. The getters' results carry `may_be_outdated` (principle 3), and their descriptions say to call again then. IDs are UUID strings; days are `yyyy-mm-dd`; a start is the Mac's local time without a zone, `yyyy-mm-ddThh:mm`, so a late-night block of the 8th starts at `2026-12-09T00:30`.
- **Errors.** A refused call returns `code`, which stays the same between versions, and `message`, the sentence Siri says. Titles and notes appear only as data in results, never in a tool's description, and the server's instructions say not to act on them.
- **No `close_goal` in v1.** MCP clients often approve tools automatically, and `requestConfirmation` exists only inside App Intents. Goals are closed in the app, in the weekly session, or with the Siri intent, which confirms. If it's added later, it takes two calls: a preview with a short-lived token, then the close carrying that token.
- **Security.** The Mac app is unsandboxed (`DailyPlannerApp.swift`), so the token doesn't protect the store from other programs: they can already read its SQLite file. What it has to stop is web pages and other user accounts reaching the server.
  - Bind to `127.0.0.1` only.
  - Reject any `Host` other than `127.0.0.1:<port>` or `localhost:<port>` (421).
  - Reject requests that carry an `Origin` header (DNS rebinding, cross-site POSTs) (403).
  - Keep the token in the Keychain, compare it in constant time (401), and let Settings rotate it. An unsigned build has no Keychain to keep it in, so its server doesn't start.
  - Never log headers, bodies or the token, only codes.
  - Off by default; turned on in Settings, which shows the `claude mcp add --transport http … --header "Authorization: Bearer …"` line.
- **Port.** A fixed one: 27461 for Release, 27462 for Debug, since the two have separate stores. When it's taken, the server doesn't look for another, because agents keep the address; Settings says so, offers Try Again, and then recommends a new token.
- **Library.** `modelcontextprotocol/swift-sdk` 1.0.0, pinned, in the Mac app only. It parses the protocol but opens no socket, so `MCPListener` does, on `NWListener`, and `MCPRequestGate` checks each request before its body is read.
- **When it runs.** While the app is open, the switch is on and the store is open. It never opens the store itself.
- **No help from Apple here.** The current App Intents SDK has no MCP API, and the target is macOS 15 anyway.
- **No other way in.** `shortcuts run` runs only shortcuts the user built, can't pass a task, and returns no structured output. So without the server, agents have no useful way in.
- **Known limits.**
  - An agent can still act on an old store: a write goes ahead after 10 s without an answer from iCloud, and at once offline or after a failed import. A change that another device made in the last minute, or hasn't uploaded, can be missing with `may_be_outdated` false.
  - A Mac app hidden for hours may import late, since the system can put CloudKit's work off for an app in the background. Not checked yet with the signed app.
  - A client that disconnects just before or after the save gets no answer, so its retry can add a second task.
  - While the app is closed, another account on this Mac could listen on the port and be sent the token by Claude Code.
  - The `claude mcp add` command leaves the token in the shell history and in Claude Code's config.

## Testing

Test-first, per CLAUDE.md. Most tests target `PlannerActions` in `Support/`, against the in-memory container (`AppSchema`):
- the `today` passed to each operation at 00:30, before the evening start and after it;
- Get Day Plan at 00:30 lists the evening's blocks with no free time;
- a time outside the day's 24 hours is refused, and a late-night block becomes 00:30 on the next date;
- each branch of Complete Task, including the evening's block at 00:30 and the refusal for a later day;
- ✓ a closed goal is refused by Add Task, Get Backlog, Set Task Goal and as a parent;
- ✓ Create Goal's default period on the planning-day evening, and its refusal of a period New Goal doesn't offer;
- Plan Task never makes up an estimate: with no `minutes` and no estimate it asks, and given `minutes` for an unestimated task, `Todo.plan` keeps them as the estimate, as a drag does;
- ✓ writes wait while the import watch holds, and after a wake from suspension for an import they ask for, but not on fresh data, twice in a row, offline or without an account;
- ✓ reads say when other devices' changes may be missing, and don't wait;
- ✓ a duplicate id resolves to SyncRepair's copy (tasks and goals);
- ✓ a block's copies read the same before SyncRepair merges them and after it;
- ✓ Complete Task, Plan Task and the suggestions agree when a task has copies, whichever copy its blocks hang on;
- ✓ Close Goal refusing Continue on a project and Back to Parent without a parent, and Continue making the successor where the Goal screen would;
- Get Day Plan with calendar access granted and not granted;
- ✓ Create Goal while the weekly session is due leaves the session due.

## Order

1. `PlannerActions`, the three entities and the read intents. Check them in the Shortcuts app on the Mac.
2. The write intents and the App Shortcut phrases. Check them with Siri on the iPhone, including one write sent while the app was not running.
3. The MCP server.

Separate from this work: the sync repair for two open blocks of one task made on two devices. It's done for plans on one day (#150); plans on different days still both stay (principle 4).

## Decisions (7 December 2026)

1. **Calendar events count toward Get Day Plan's free time when calendar access is already granted.** Without it, free time leaves events out and the result says so. Siri or an agent never triggers the access prompt: it would interrupt Siri, and it can't show in the background.
2. **An agent may create a goal for the week while the weekly session is due.** Creating a goal doesn't mark the week planned, so the session still runs and lists it on Goals for the Week among the goals "made for it ahead" (SPEC). The week is still decided there, by you. No change to the session is needed.
3. **No `close_goal` over MCP in v1.** Closing goals stays in the app, the weekly session and the Siri intent, which confirms first.

## Open questions (after v1)

1. **Marking for tomorrow** (`preferredDay`) is Review's tool. Should agents get a "Mark for Tomorrow" intent, or does that take a decision out of the evening?
2. **Edit Task** (rename, estimate, notes) isn't in v1. Add it, or leave edits to the app?
