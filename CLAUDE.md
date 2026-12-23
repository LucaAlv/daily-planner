## Build and test

Run the tests quietly: a full `xcodebuild` log is 300 to 560 KB. This builds the app too, prints the reason for each failing test, and exits non-zero on any failure:

```sh
R=$(mktemp -d)/tests.xcresult
xcodegen generate --quiet &&
xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' -quiet -resultBundlePath "$R" CODE_SIGNING_ALLOWED=NO ||
{ xcrun xcresulttool get test-results summary --path "$R"; false; }
```

For the simulator, use `-destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2'`. Name the `OS`: without it `xcodebuild` looks only at the newest installed runtime, and exits 70 if that one has no such device. `xcrun simctl list devices available` shows which runtimes do.

Judge the run by its exit code: simulator runs that pass still print `error: the following command failed with exit code 0`. A summary with `"result" : "unknown"` and no tests means the build failed; the compile errors are in the output above it.

## Project settings

Change targets, build settings, schemes and Info.plist keys in `project.yml`, then run `xcodegen generate`. It rewrites `DailyPlanner.xcodeproj` and `DailyPlanner/Info.plist`, so what Xcode's tools (`UpdateTargetBuildSetting`, `AddInfoPlist`, `XcodeNewTarget`) write there is lost. Entitlements go straight into `DailyPlanner/DailyPlanner.entitlements`, which is not generated.

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues for LucaAlv/daily-planner, managed with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Uses the five default triage labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

### /gstack-ship and TODOs

Ship's TODOS.md steps run against GitHub Issues here; `docs/TODOS.md` stays as shipped history.

- When ship asks to create `TODOS.md`, choose Skip.
- File each approved deferral, and each pre-existing test failure kept as a P0 TODO, as an issue labelled `needs-triage`, and list the new issue numbers under `## TODOS` in the PR body.
- For the scope check, take the branch's stated intent from the issue it fixes (`gh issue view <n>`).
