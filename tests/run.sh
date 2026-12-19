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
for f in */*.lua Libs/*/*.lua; do
  # the client skips a UTF-8 BOM, luac does not
  if ! sed '1s/^\xEF\xBB\xBF//' "$f" | $LUAC -p - 2>/dev/null; then
    echo "  FAIL $f"; sed '1s/^\xEF\xBB\xBF//' "$f" | $LUAC -p - ; status=1
  fi
done
# the client reads text as UTF-8: a stray Latin-1 byte shows as a broken character
for f in Core/*.lua Skins/*.lua Loot/*.lua Raid/*.lua Guild/*.lua UI/*.lua; do
  if ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    echo "  FAIL $f is not valid UTF-8"; status=1
  fi
done
# the game's Lua (5.0) allows a function 32 upvalues, Lua 5.1 allows 60: a
# file over it loads here and fails in the game ("too many upvalues")
for f in Core/*.lua Skins/*.lua Loot/*.lua Raid/*.lua Guild/*.lua UI/*.lua; do
  over=$(sed '1s/^\xEF\xBB\xBF//' "$f" | $LUAC -o /dev/null -l -l - 2>/dev/null | awk '
    /^(main|function) </ { h = $2 }
    / upvalues?, / { n = split($0, a, ","); for (i = 1; i <= n; i++) if (a[i] ~ /upvalue/) { gsub(/[^0-9]/, "", a[i]); if (a[i] + 0 > 32) print h " has " a[i] } }')
  if [ -n "$over" ]; then
    echo "  FAIL $f: more than 32 upvalues (the game's limit): $over"; status=1
  fi
done
[ $status -eq 0 ] && echo "  ok   all files"

for t in tests/test_*.lua; do
  echo "$t"
  $LUA "$t" . || status=1
done
exit $status
