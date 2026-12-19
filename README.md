# Daily Planner

A personal day planner for Mac, iPad and iPhone. It combines the fast capture
of Things 3 with the time-based day view of Apple Calendar, and is built around
one habit: review today and plan tomorrow, every evening.

Built with SwiftUI and SwiftData. Your data, the evening start and the weekly
planning day sync between your devices through your own iCloud; there is no
other server and no account to make. Simulators, Debug Mac builds and builds
without the iCloud entitlement keep the store local (`StoreSync`).

## Requirements

- Xcode 27.2 (the version this was built with)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- Deployment targets: macOS 15.0, iOS and iPadOS 26.0

## Build

```sh
brew install xcodegen
xcodegen generate
open DailyPlanner.xcodeproj
```

`DailyPlanner.xcodeproj` is generated from `project.yml` and git-ignored. Run
`xcodegen generate` again after adding files. To have git regenerate it after
every pull, branch switch and rebase, install the hooks once per clone:

```sh
scripts/install-git-hooks
```

To install or update the Mac app for everyday use, build Release into
`/Applications`:

```sh
git pull
scripts/install-mac-app
```

It quits the running app, replaces it and opens the new one; a failed build, or
one not signed for iCloud, leaves the installed app as it was. It stops if a
Release copy is running from another folder, since both would use the same data.
Xcode's Run button builds Debug, which keeps its own local data (see below).

## Tests

```sh
# macOS
xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO

# iOS simulator
xcodebuild test -scheme DailyPlanner -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO
```

The test bundle is hostless: it compiles only `DailyPlanner/Models` and
`DailyPlanner/Support`.

After changing `scripts/install-mac-app`, run
`scripts/tests/install-mac-app.test.sh`; CI doesn't.

## Where the data lives

- iOS and iPadOS: the app's container. Deleting the app deletes the data.
- Mac: `~/Library/Application Support/de.lucaveh.DailyPlanner/DailyPlanner.store`.
  The Mac app is unsandboxed. Debug builds on the Mac use
  `de.lucaveh.DailyPlanner.debug`.

## Debug launch arguments

Debug builds only; set them in the scheme or pass them after `--args`.

- `-sampleBlocks N`: on a store without blocks, add N reviewed days of history and blocks today (one ticked, one late in the evening) and tomorrow, plus leftovers: open blocks of the ticked task today at 12:00, in today's Anytime strip and tomorrow at 7:00.
- `-sampleBacklog N`: on a store without tasks, add N backlog tasks with mixed estimates.
- `-sampleGoals`: on a store without goals, add a project, a monthly and four weekly goals with their own tasks, and a history for Earlier: closed weeks (one continued), last month and a closed project.
- `-sampleTemplates`: on a store without checklist templates, add Trip home and Gym bag.
- `-openTab backlog|goals|timeline|plan|settings`: open on that tab instead of Timeline.
- `-seedEvents`: show sample calendar events without touching EventKit.
- `-seedAllDayEvents N`: with `-seedEvents`, show N all-day events today (0 to 6) instead of three.
- `-clockOffsetDays N`, `-clockOffsetMinutes M`: shift the app's clock.
- `-clockTime HH:mm`: set the time of day at launch and let it run on.
- `-eveningReminderTest N`: schedule one extra reminder N seconds after launch.
- `-eveningReminderReset`: remove pending and delivered reminders at launch.
- `-resetTips`: clear shown and closed tips.
- `-showAllTips`: show every tip, whatever its rules.

## Documentation

- [docs/SPEC.md](docs/SPEC.md): what the app does and why
- [docs/TODOS.md](docs/TODOS.md): what has shipped, one item per feature, and parked ideas
- [GitHub Issues](https://github.com/LucaAlv/daily-planner/issues): open work
- [CONTEXT.md](CONTEXT.md): domain terms
- [PRODUCT.md](PRODUCT.md): the product brief: who it's for, its principles and brand, read by the design skills
- [DESIGN.md](DESIGN.md): the design system: colours, type, layout and components
- [CHANGELOG.md](CHANGELOG.md): what changed, release by release
- [docs/ai-integration.md](docs/ai-integration.md): Siri, Shortcuts and MCP: the plan, and what is built
- [docs/plans/](docs/plans/): design notes per feature
- [docs/adr/](docs/adr/): architecture decisions
