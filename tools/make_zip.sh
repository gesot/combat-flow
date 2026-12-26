#!/usr/bin/env bash
# Packs two zips into dist/: the addon alone, ready to unzip into a Godot project,
# and the demo as a complete project that includes the addon.
# Usage: tools/make_zip.sh [commit]. Packs committed files, HEAD by default.
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT="${1:-HEAD}"
VERSION="$(git show "$COMMIT:csharp/addons/combat_flow/plugin.cfg" | sed -n 's/^version="\(.*\)"/\1/p')"
mkdir -p dist

ADDON="dist/combat_flow_csharp_$VERSION.zip"
rm -f "$ADDON"
git archive --format=zip -o "$ADDON" --prefix=addons/combat_flow/ \
    --add-file=LICENSE --add-file=README.md "$COMMIT:csharp/addons/combat_flow"
echo "$ADDON"

DEMO="dist/combat_flow_csharp_demo_$VERSION.zip"
rm -f "$DEMO"
git archive --format=zip -o "$DEMO" --prefix=combat_flow_demo/ \
    --add-file=LICENSE --add-file=README.md "$COMMIT:csharp" \
    addons demo project.godot CombatFlow.csproj
echo "$DEMO"
