#!/bin/sh
# Tests scripts/install-mac-app through its command line, with stand-ins for
# the build, signing and app-control tools. Never touches /Applications.
# Run: scripts/tests/install-mac-app.test.sh
root="$(cd "$(dirname "$0")/../.." && pwd)"
failures=0

setup() {
  work="$(mktemp -d)"
  mkdir -p "$work/bin" "$work/Applications/DailyPlanner.app/Contents/MacOS"
  echo old > "$work/Applications/DailyPlanner.app/Contents/MacOS/DailyPlanner"

  cat > "$work/bin/xcodegen" <<'STUB'
#!/bin/sh
STUB
  # Writes a "new" app where the real tool would put it.
  cat > "$work/bin/xcodebuild" <<'STUB'
#!/bin/sh
[ -z "$BUILD_FAILS" ] || exit 65
while [ $# -gt 0 ]; do
  [ "$1" = -derivedDataPath ] && out="$2"
  [ "$1" = -configuration ] && configuration="$2"
  shift
done
app="$out/Build/Products/$configuration/DailyPlanner.app/Contents/MacOS"
mkdir -p "$app" && echo "new $configuration" > "$app/DailyPlanner"
STUB
  cat > "$work/bin/codesign" <<'STUB'
#!/bin/sh
case "$*" in
  *--entitlements*) [ -n "$NO_ICLOUD" ] || echo '<string>iCloud.de.lucaveh.DailyPlanner</string>' ;;
esac
STUB
  # The file `running` holds the path of every running program, one per line.
  echo /sbin/launchd > "$work/running"
  cat > "$work/bin/ps" <<'STUB'
#!/bin/sh
cat "$WORK/running"
STUB
  # Quits the installed app only, as the script asks for it by its path.
  cat > "$work/bin/osascript" <<'STUB'
#!/bin/sh
[ -z "$WONT_QUIT" ] || exit 0
grep -v "^$INSTALL_DIR/" "$WORK/running" > "$WORK/still-running"
mv "$WORK/still-running" "$WORK/running"
STUB
  cat > "$work/bin/open" <<'STUB'
#!/bin/sh
echo "$*" > "$WORK/opened"
STUB
  cat > "$work/bin/git" <<'STUB'
#!/bin/sh
case "$1" in
  log) echo "abc1234 Latest commit" ;;
  status) [ -z "$UNCOMMITTED" ] || echo " M DailyPlanner/DailyPlannerApp.swift" ;;
esac
STUB
  # Moves files, but can fail or be interrupted as the new app goes in.
  cat > "$work/bin/mv" <<'STUB'
#!/bin/sh
case "$SWAP:$1" in
  fails:*.incoming) exit 1 ;;
  interrupted:*.incoming) kill -TERM $PPID; exit 1 ;;
esac
exec /bin/mv "$@"
STUB
  chmod +x "$work/bin/"*
}

# install [VAR=value ...]: runs the script in the stand-in world.
install() {
  env PATH="$work/bin:$PATH" WORK="$work" INSTALL_DIR="$work/Applications" \
    BUILD_DIR="$work/build.noindex" QUIT_TIMEOUT=1 "$@" \
    "$root/scripts/install-mac-app" > "$work/output" 2>&1
  status=$?
}

# run_app <folder>: the copy of the app in that folder is running.
run_app() { echo "$1/DailyPlanner.app/Contents/MacOS/DailyPlanner" >> "$work/running"; }

installed() { cat "$work/Applications/DailyPlanner.app/Contents/MacOS/DailyPlanner"; }

check() { # description, expected, actual
  if [ "$2" = "$3" ]; then
    echo "ok: $1"
  else
    echo "FAILED: $1: expected '$2', got '$3'"; sed 's/^/    /' "$work/output"
    failures=$((failures + 1))
  fi
}

setup; install
check "a good build exits 0" 0 "$status"
check "a good build replaces the installed app with the Release build" "new Release" "$(installed)"
check "the installed copy is opened" "$work/Applications/DailyPlanner.app" "$(cat "$work/opened" 2>/dev/null)"
check "nothing else is left beside it" "DailyPlanner.app" "$(ls -A "$work/Applications")"
check "the last line names the commit" "Installed abc1234 Latest commit in $work/Applications" "$(tail -1 "$work/output")"
rm -rf "$work"

setup; install UNCOMMITTED=1
check "the last line says when uncommitted changes were built" \
  "Installed abc1234 Latest commit, plus uncommitted changes, in $work/Applications" "$(tail -1 "$work/output")"
rm -rf "$work"

setup; install BUILD_FAILS=1
check "a failed build exits non-zero" 65 "$status"
check "a failed build keeps the old app" old "$(installed)"
rm -rf "$work"

setup; install NO_ICLOUD=1
check "a build without iCloud is refused" 1 "$status"
check "a build without iCloud keeps the old app" old "$(installed)"
rm -rf "$work"

setup; run_app "$work/Applications"; install
check "a running app is quit, then replaced" "new Release" "$(installed)"
check "a running app was really quit" /sbin/launchd "$(cat "$work/running")"
rm -rf "$work"

setup; run_app "$work/Applications"; install WONT_QUIT=1
check "an app that won't quit stops the install" 1 "$status"
check "an app that won't quit is kept" old "$(installed)"
rm -rf "$work"

# Every Release copy opens the same store, wherever it runs from.
setup; run_app "$work/old build/Release"; install
check "a copy running from another folder stops the install" 1 "$status"
check "a copy running from another folder keeps the old app" old "$(installed)"
check "the message names the other copy" yes \
  "$(grep -qF "$work/old build/Release/DailyPlanner.app" "$work/output" && echo yes || echo no)"
rm -rf "$work"

setup; run_app "$work/DerivedData/Debug"; install
check "a running Debug copy, which has its own data, doesn't stop it" "new Release" "$(installed)"
rm -rf "$work"

setup; install SWAP=fails
check "a failed swap exits non-zero" 1 "$status"
check "a failed swap puts the old app back" old "$(installed)"
rm -rf "$work"

setup; install SWAP=interrupted
check "an interrupted swap exits non-zero" yes "$([ "$status" -ne 0 ] && echo yes || echo no)"
check "an interrupted swap puts the old app back" old "$(installed)"
install
check "the next run installs the new app" "new Release" "$(installed)"
check "the next run leaves nothing else beside it" "DailyPlanner.app" "$(ls -A "$work/Applications")"
rm -rf "$work"

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "All passed"
