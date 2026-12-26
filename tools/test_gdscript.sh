#!/usr/bin/env bash
# Runs the GDScript tests headlessly. Usage: tools/test_gdscript.sh [name filter]
# GODOT points at a standard (not .NET) Godot console executable; PROJECT defaults to gdscript/.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
PROJECT="${PROJECT:-gdscript}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
[ -d "$PROJECT/.godot/imported" ] || "$GODOT" --headless --path "$PROJECT" --import > /dev/null 2>&1
code=0
"$GODOT" --headless --path "$PROJECT" --fixed-fps 60 res://tests/test_runner.tscn -- "$@" 2>&1 | tee "$LOG" || code=$?
# A script error ends a function early, so a test could pass without having checked anything.
if grep -q "SCRIPT ERROR" "$LOG"; then
    echo "FAILED: there were script errors"
    exit 1
fi
exit "$code"
