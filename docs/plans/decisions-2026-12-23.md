# Decisions waiting for the owner (2026-12-23)

Each open issue below needs a product or data decision before anyone can build it. Every entry has a recommendation, so a "yes" is enough to start. They come from reading the code and the plans; what wasn't checked is marked.

## First: do these before #141

**#141 deploys the CloudKit schema to Production. After that, fields can be added but never removed or renamed.** Two decisions below are easier before it: the block fields (1) and the sandbox (2).

### 1. Record why a block is where it is (#195, #197 cases 1 and 2, #235)

**Recommendation: yes, one schema version (V5) that adds optional fields to `Block`, before #141.**

These issues look separate but have one cause. When two devices' changes meet, `SyncRepair` sees where a block is, but not how it got there. So it can't tell:

| Issue | What it can't tell apart | Field that settles it |
|---|---|---|
| #235 | "The user moved it to Thursday" from "the other device carried it to another day" | `dayChangedAt`: when the user last moved it to another day |
| #197, case 1 | A carry whose source hasn't arrived from an ordinary plan | `carriedFromID`: the source block's id |
| #195 | A replan after a missed day from a second device's plan | `plannedAt`: when the block was planned |
| #197, case 2 | A new plan from the one it replaced | `plannedAt` |

All three are optional, so the migration is lightweight, like V3 to V4. Blocks from before it have none, and keep today's rules.

- **Cost:** a schema version, and every device has to run the new build before the rules help. A device on the old build ignores the fields.
- **If you'd rather not:** #235 has a smaller fix without a schema change. A carry never changes the start time, so when the other copy's start was edited, its day can come along with it. That covers a drop at a time, but not a move from Anytime to Anytime.
- **Where it goes:** since today's sync work, `MergedBlock.takeEdits` is the one place that decides a copied block's day, for the repair and for what Siri reads. `anEditOnTheOtherCopyIsRead` pins today's rule and changes with it.
- **One case it doesn't reach:** if the task itself has two copies, each with a plan on the same day, both plans stay, because `mergeSameDayPlans` groups by the task object and not by its id. Duplicate tasks are never merged. It takes an undone delete on one device while the other still has the original.

### 2. App Sandbox on the Mac (#145)

**Recommendation: yes, as its own PR before the first TestFlight build, and tried on a copy of your data first.**

- **Your data can move by itself.** With a `container-migration.plist` in the app, macOS moves the files you name into the container the first time the sandboxed app opens. The path to name is `${ApplicationSupport}/de.lucaveh.DailyPlanner`.
- **It happens once.** If the container already exists, nothing moves, so any test needs a clean container. Apple's page on it says what to delete between tries.
- **The MCP server needs an entitlement of its own** (`com.apple.security.network.server`), and calendars need theirs, as the issue says.
- **Not checked:** whether UserDefaults and the MCP token in the keychain survive the change, and whether CloudKit picks up the moved store without a full new sync.

## The evening review

### 3. Does a tick finish the task or only the session? (#125, #126)

**Recommendation: keep "a tick finishes the task", with one exception: if another block of the same task gets Backlog or Tomorrow in the same review, the task isn't finished.**

Someone who ticks the morning session and sends the afternoon one to the backlog is saying "I did some, and there's more to do". Today the task ends completed and is in no list, which is #126. With the exception, the tick counts for that session, and the task goes back to the backlog.

- **What changes:** `ReviewDraft.finishes` and the `wontCarry` case, which today let Done win over Tomorrow.
- **Not recommended:** separating sessions from tasks everywhere, as Lunatask and Akiflow do. It adds a question to every tick, for a case that needs two blocks of one task.

### 3b. "All to Backlog" in a catch-up (#127)

**Built, and waiting for your yes or no on `claude/catch-up-all-to-backlog-127`. Recommendation: a modest yes, but only when more than one day is waiting.**

Skip already covers most of the need. All to Backlog adds two things: it clears one old day while tonight still waits to be reviewed, and it fills in the chips first, so you can change a row before Next. On a morning with one missed day it's only Skip with a preview, so I'd hide it there. That is a small change to `QuickReview.offersAllToBacklog`, not made yet.

- **To see it:** on that branch, open `EveningReviewPage.swift` in Xcode with an iPhone selected and run the "Catch-up" preview.
- **To drop it:** delete the branch and close the issue. Nothing else depends on it.

### 4. Should a missed block that was moved and then removed still count as missed? (#128)

**Recommendation: no. Close it.** Moving a block to later today is replanning, which is what the app is for. Recording the miss needs a new synced field, and nothing would show it.

### 5. Log work on a past day (#131)

**Recommendation: yes, with one rule: a day where every block is done with an actual time doesn't need a review.** A log already saves its actual time, so logging on an empty past day would no longer make it due or open the morning gate. A past day that still has open blocks stays due, as now.

- **What changes:** `DayReview.unreviewedDays`, and the `day == today` check in `Todo.createPlanned`.
- **Side effect:** a day with only confirmed, done blocks stops asking for review even without a log.

### 6. "At your recent pace" in the capacity bar (#130)

**Recommendation: close it for now.** The issue says to wait until the figure means something, and the redesign made it mean less: review no longer asks for actual time and writes the planned length instead. The factor would sit near 1.0× and mostly repeat the plan.

## Siri, sync and saving

### 7. Two copies of a goal made under a second apart (#205)

**Recommendation: close it as a known limit.** It takes two devices continuing the same goal within the same second. It's already documented in `docs/ai-integration.md`.

### 8. An open plan beside a done one after sync (#196)

**Recommendation: leave it.** The leftover is visible, marked "Task done", and one Remove clears it. A merge rule here would delete blocks based on a guess. If you add the fields in (1), `plannedAt` makes a safe rule possible later.

### 9. Unticking a block can delete it and keep the other device's plan (#197, case 3)

**Recommendation: leave it until (1) is decided.** The rule is right that one plan should stay; the surprise is which one. Keeping the block that was just unticked needs a synced record of the untick, which is one more field.

### 10. A change that can never be saved (#217)

**Recommendation: close it until it's seen once.** No such change is known, and every failure so far came from the store itself. With #219 nearly every failed save now says so on screen, so you'd notice. Only planning a task and tapping a suggested goal don't, and both visibly take the change back.

## Smaller ones

### 11. Settings behind the chevron on the iPad mini (#124)

**Recommendation: give the Settings tab `.tabPlacement(.sidebarOnly)`.** On the iPad it then sits in the sidebar, one tap away, and the other four tabs fit. This is Apple's own way to keep a tab out of the bar.

- **To check first:** that it still shows in the iPhone's tab bar and in a narrow iPad window. The documentation doesn't say. If it doesn't, a gear in the toolbar is the fallback.

### 12. A separate Debug app (#147)

**Recommendation: yes, but only on the Mac.** A Debug bundle ID for the Mac alone ends the shared settings and reminders, and the MCP server's `.debug` names could go. On iPhone and iPad it would mean a second app with its own data and permissions, for little gain.

- **Cost:** a second App ID in your developer account, and Debug asks for calendar and notification access once more.
