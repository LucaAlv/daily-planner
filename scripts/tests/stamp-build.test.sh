#!/bin/sh
# Tests scripts/stamp-build in throwaway folders and git repositories.
# Run: scripts/tests/stamp-build.test.sh
root="$(cd "$(dirname "$0")/../.." && pwd)"
failures=0

# A folder with the script in it, as in this repository.
setup() {
  work="$(mktemp -d)"
  mkdir "$work/scripts"
  cp "$root/scripts/stamp-build" "$work/scripts/"
  # A checkout around the temporary folder must not be found.
  export GIT_CEILING_DIRECTORIES="$(dirname "$work")"
}

setup_repository() {
  setup
  repo_git init -q -b main
  repo_git add .
  repo_git commit -qm First
  commit="$(repo_git rev-parse --short HEAD)"
}

repo_git() {
  git -C "$work" -c user.name=Test -c user.email=test@example.com \
    -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"
}

stamp() {
  # From another folder, as Xcode may run it.
  (cd / && "$work/scripts/stamp-build" "$work.plist") > "$work.output" 2>&1
  status=$?
}

value() { plutil -extract "$1" raw "$work.plist" 2>/dev/null || echo none; }

check() { # description, expected, actual
  if [ "$2" = "$3" ]; then
    echo "ok: $1"
  else
    echo "FAILED: $1: expected '$2', got '$3'"; sed 's/^/    /' "$work.output"
    failures=$((failures + 1))
  fi
}

clean_up() { rm -rf "$work" "$work.plist" "$work.output"; }

setup_repository; stamp
check "a stamp exits 0" 0 "$status"
check "it names the commit" "$commit" "$(value commit)"
check "it names the branch" main "$(value branch)"
check "a clean checkout has no uncommitted changes" false "$(value hasUncommittedChanges)"
check "it has the build time as a date" date "$(plutil -type built "$work.plist")"
clean_up

setup_repository; touch "$work/new"; stamp
check "a new file counts as an uncommitted change" true "$(value hasUncommittedChanges)"
clean_up

setup_repository; stamp; repo_git checkout -qb feature/label; stamp
check "a second stamp replaces the first" feature/label "$(value branch)"
clean_up

setup_repository; repo_git checkout -q --detach; stamp
check "with only a commit checked out, it names the commit" "$commit" "$(value commit)"
check "and no branch" none "$(value branch)"
clean_up

setup; stamp
check "outside git, it still exits 0" 0 "$status"
check "and names no commit" none "$(value commit)"
check "and has no uncommitted changes" false "$(value hasUncommittedChanges)"
clean_up

[ "$failures" -eq 0 ] && echo "All passed" || { echo "$failures failed"; exit 1; }
