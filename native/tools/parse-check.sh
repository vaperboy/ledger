#!/bin/bash
# Syntax-checks the app's Swift files changed since the integration branch; catches unbalanced braces and bad #if without a Mac.
SWIFTC=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swiftc
if [ ! -x "$SWIFTC" ]; then echo "no Swift toolchain: run native/tools/install-swift.sh"; exit 2; fi
cd "$(git rev-parse --show-toplevel)"
if [ "${1:-}" = "--all" ]; then
  FILES=$(git ls-files 'native/App/*.swift' | sort -u)
else
  BASE=${1:-origin/main}
  FILES=$( { git diff --name-only --diff-filter=d "$BASE"...HEAD; git diff --name-only --diff-filter=d; git diff --name-only --cached --diff-filter=d; } | grep -E '^native/App/.*\.swift$' | sort -u)
fi
# Files that use syntax newer than this toolchain are listed in parse-skip.txt and left out.
SKIP=native/tools/parse-skip.txt
if [ -f "$SKIP" ] && [ -n "$FILES" ]; then
  FILES=$(echo "$FILES" | grep -vxFf <(grep -v '^#' "$SKIP" | grep -v '^$') || true)
fi
if [ -z "$FILES" ]; then echo "no changed app files"; exit 0; fi
N=$(echo "$FILES" | wc -l | tr -d ' ')
# shellcheck disable=SC2086
if "$SWIFTC" -parse -swift-version 5 $FILES; then
  python3 native/tools/import-check.py || exit 1
  echo "parse-check: $N files, OK"
else
  exit $?
fi
