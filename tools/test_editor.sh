#!/usr/bin/env bash
# Tests "Add Combat Setup" the way a new user meets it: copies the addon into an
# empty temporary project, builds it, and uses the menu in a real editor.
# GODOT points at a Godot .NET console executable. SDK and FRAMEWORK must match it.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/d/Godot_v4.8-stable_mono_win64/Godot_v4.8-stable_mono_win64_console.exe}"
SDK="${SDK:-4.8.0}"
FRAMEWORK="${FRAMEWORK:-net10.0}"
GAME="$(mktemp -d)"
trap 'rm -rf "$GAME"' EXIT

mkdir -p "$GAME/addons"
cp -r csharp/addons/combat_flow "$GAME/addons/"
cp -r csharp/tests/editor "$GAME/addons/editor_tests"
rm "$GAME/addons/editor_tests/.gdignore"
cat > "$GAME/Game.csproj" <<EOF
<Project Sdk="Godot.NET.Sdk/$SDK">
  <PropertyGroup>
    <TargetFramework>$FRAMEWORK</TargetFramework>
    <EnableDynamicLoading>true</EnableDynamicLoading>
  </PropertyGroup>
</Project>
EOF
cat > "$GAME/run_check.tscn" <<EOF
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://addons/editor_tests/run_check.gd" id="1"]
[node name="Check" type="Node"]
script = ExtResource("1")
EOF
cat > "$GAME/project.godot" <<EOF
config_version=5
[application]
config/name="Game"
[dotnet]
project/assembly_name="Game"
[editor_plugins]
enabled=PackedStringArray("res://addons/combat_flow/plugin.cfg", "res://addons/editor_tests/plugin.cfg")
[input]
attack={"deadzone": 0.2, "events": []}
EOF

# Script errors count as failures, because they end a test early without a FAIL.
run() {
    local code=0
    "$GODOT" --headless --path "$GAME" "$@" > "$GAME/log.txt" 2>&1 || code=$?
    grep -E "^(PASS|FAIL|EDITOR TESTS|SCRIPT ERROR)" "$GAME/log.txt" || true
    if [ "$code" -ne 0 ] || ! grep -q "^PASS" "$GAME/log.txt" || grep -qE "^(FAIL|SCRIPT ERROR)" "$GAME/log.txt"; then
        tail -n 30 "$GAME/log.txt"
        echo "FAILED with exit code $code"
        exit 1
    fi
}

echo "== Before the first build"
EXPECT_UNBUILT=1 run --editor
echo "== After an update, with the old build"
ATTACK="$GAME/addons/combat_flow/CombatAttack.cs"
cp "$ATTACK" "$GAME/attack.txt"
sed -i 's/\[Export\] public StringName HitboxShape/public StringName HitboxShape/' "$ATTACK"
dotnet build "$GAME/Game.csproj" -v quiet -nologo -clp:ErrorsOnly
cp "$GAME/attack.txt" "$ATTACK"
EXPECT_UNBUILT=1 run --editor
echo "== After building"
dotnet build "$GAME/Game.csproj" -v quiet -nologo -clp:ErrorsOnly
run --editor
echo "== In the game"
run res://run_check.tscn
echo "All editor tests passed"
