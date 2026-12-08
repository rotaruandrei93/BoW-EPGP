#!/bin/sh
# Runs the offline test suite: a syntax check of every Lua file, then each
# tests/test_*.lua in its own Lua 5.1 process. Exit code is non-zero on any
# failure. Usage: sh tests/run.sh   (from the repository root)
set -u
cd "$(dirname "$0")/.."
LUA=${LUA:-lua5.1}
LUAC=${LUAC:-luac5.1}
status=0

echo "Syntax check"
for f in *.lua Libs/*/*.lua tests/*.lua; do
  # the client skips a UTF-8 BOM, luac does not
  if ! sed '1s/^\xEF\xBB\xBF//' "$f" | $LUAC -p - 2>/dev/null; then
    echo "  FAIL $f"; sed '1s/^\xEF\xBB\xBF//' "$f" | $LUAC -p - ; status=1
  fi
done
# the client reads text as UTF-8: a stray Latin-1 byte shows as a broken character
for f in *.lua; do
  if ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    echo "  FAIL $f is not valid UTF-8"; status=1
  fi
done
[ $status -eq 0 ] && echo "  ok   all files"

for t in tests/test_*.lua; do
  echo "$t"
  $LUA "$t" . || status=1
done
exit $status
