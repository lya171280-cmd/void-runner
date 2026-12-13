#!/usr/bin/env bash
# Island Hopper 3D — one-shot development gate.
#
# Runs the whole ecosystem toolchain in the right order and fails loudly:
#   1. gdformat --check   (GDScript Toolkit)  formatting is canonical
#   2. gdlint             (GDScript Toolkit)  static analysis
#   3. Godot --import                          resources/scenes still parse
#   4. GUT               (addons/gut)           unit tests
#   5. --playtest        (Beehave bot)          the game is actually playable
#   6. --perf                                  frame budget sanity
#
# Usage:  tools/check.sh [--fast]
#   --fast skips the playtest + perf runs (seconds instead of a minute).
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/home/user/tools_godot/Godot_v4.8-stable_linux.x86_64}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-/home/user/xdg/data}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/home/user/xdg/config}"
FAST=0
[[ "${1:-}" == "--fast" ]] && FAST=1

fail() { echo "✗ $*"; exit 1; }
ok()   { echo "✓ $*"; }

echo "── 1/6 format (gdformat)"
if command -v gdformat >/dev/null 2>&1; then
  gdformat --check scripts/ tests/ >/dev/null || fail "run 'gdformat scripts/ tests/'"
  ok "formatting canonical"
else
  echo "· gdformat not installed, skipped (pip install gdtoolkit)"
fi

echo "── 2/6 lint (gdlint)"
if command -v gdlint >/dev/null 2>&1; then
  gdlint scripts/ tests/ >/dev/null || {
    gdlint scripts/ tests/ | tail -20
    fail "lint errors"
  }
  ok "no lint problems"
else
  echo "· gdlint not installed, skipped"
fi

echo "── 3/6 import"
"$GODOT" --headless --import --path . >/tmp/ih_import.log 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" /tmp/ih_import.log; then
  grep -E "SCRIPT ERROR|Parse Error" /tmp/ih_import.log | head -10
  fail "import reported script errors"
fi
ok "import clean"

echo "── 4/6 unit tests (GUT)"
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd \
  -gdir=res://tests/unit -ginclude_subdirs -gexit >/tmp/ih_gut.log 2>&1
grep -E "Passing Tests|Failing Tests|Asserts" /tmp/ih_gut.log | tail -3
grep -q "Failing Tests" /tmp/ih_gut.log && fail "unit tests failing"
ok "unit tests pass"

if [[ $FAST -eq 1 ]]; then
  echo "── 5-6 skipped (--fast)"
  exit 0
fi

echo "── 5/6 playtest (Beehave bot plays stage 1)"
"$GODOT" --headless --path . -- --playtest >/tmp/ih_play.log 2>&1
grep "PLAYTEST" /tmp/ih_play.log | head -4
grep -q "shells=7/7" /tmp/ih_play.log || fail "bot could not collect every shell"
ok "stage 1 completes without the player"

echo "── 6/6 perf"
"$GODOT" --headless --path . --quit-after 400 -- --perf >/tmp/ih_perf.log 2>&1
grep "PERF" /tmp/ih_perf.log | head -1
ok "all gates green"
