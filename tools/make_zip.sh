#!/usr/bin/env bash
# Packs only the addon into dist/, ready to unzip into a Godot project.
# Usage: tools/make_zip.sh [commit]. Packs committed files, HEAD by default.
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT="${1:-HEAD}"
VERSION="$(git show "$COMMIT:csharp/addons/combat_flow/plugin.cfg" | sed -n 's/^version="\(.*\)"/\1/p')"
OUT="dist/combat_flow_csharp_$VERSION.zip"
mkdir -p dist
rm -f "$OUT"
git archive --format=zip -o "$OUT" --prefix=addons/combat_flow/ \
    --add-file=LICENSE --add-file=README.md "$COMMIT:csharp/addons/combat_flow"
echo "$OUT"
