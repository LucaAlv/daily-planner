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
  # The installed app "runs" while the file `running` exists.
  cat > "$work/bin/pgrep" <<'STUB'
#!/bin/sh
[ -e "$WORK/running" ]
STUB
  cat > "$work/bin/osascript" <<'STUB'
#!/bin/sh
[ -n "$WONT_QUIT" ] || rm -f "$WORK/running"
STUB
  cat > "$work/bin/open" <<'STUB'
#!/bin/sh
echo "$*" > "$WORK/opened"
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
rm -rf "$work"

setup; install BUILD_FAILS=1
check "a failed build exits non-zero" 65 "$status"
check "a failed build keeps the old app" old "$(installed)"
rm -rf "$work"

setup; install NO_ICLOUD=1
check "a build without iCloud is refused" 1 "$status"
check "a build without iCloud keeps the old app" old "$(installed)"
rm -rf "$work"

setup; touch "$work/running"; install
check "a running app is quit, then replaced" "new Release" "$(installed)"
check "a running app was really quit" no "$([ -e "$work/running" ] && echo yes || echo no)"
rm -rf "$work"

setup; touch "$work/running"; install WONT_QUIT=1
check "an app that won't quit stops the install" 1 "$status"
check "an app that won't quit is kept" old "$(installed)"
rm -rf "$work"

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "All passed"
