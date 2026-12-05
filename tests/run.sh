#!/bin/sh
# Runs the offline tests (WoW API is stubbed). Needs LuaJIT or Lua 5.1 on PATH, or set LUA=/path/to/luajit.
cd "$(dirname "$0")" || exit 1
LUA="${LUA:-luajit}"
fail=0

# every addon file must at least compile (the UI files aren't run by the tests below)
syntax=0
for f in ../BankDistro/*.lua ../BankDistro/Data/*.lua; do
  if ! "$LUA" -bl "$f" > /dev/null 2> /tmp/bankdistro_test.log; then
    echo "FAIL syntax $f"; cat /tmp/bankdistro_test.log; syntax=1; fail=1
  fi
done
[ $syntax = 0 ] && echo "ok   syntax (all addon files)"

for t in test_core.lua test_surname.lua test_features.lua; do
  if "$LUA" "$t" ../BankDistro > /tmp/bankdistro_test.log 2>&1; then
    echo "ok   $t"
  else
    echo "FAIL $t"; cat /tmp/bankdistro_test.log; fail=1
  fi
done
exit $fail
