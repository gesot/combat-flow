#!/usr/bin/env bash
# Builds and runs the C# tests headlessly. Usage: tools/test_csharp.sh [name filter]
# GODOT points at a Godot .NET console executable; PROJECT defaults to csharp/.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/d/Godot_v4.8-stable_mono_win64/Godot_v4.8-stable_mono_win64_console.exe}"
PROJECT="${PROJECT:-csharp}"
dotnet build "$PROJECT/CombatFlow.csproj" -v quiet -nologo -clp:ErrorsOnly
[ -d "$PROJECT/.godot/imported" ] || "$GODOT" --headless --path "$PROJECT" --import > /dev/null 2>&1
"$GODOT" --headless --path "$PROJECT" --fixed-fps 60 res://tests/test_runner.tscn -- "$@"
