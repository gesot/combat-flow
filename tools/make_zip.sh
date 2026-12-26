#!/usr/bin/env bash
# Packs two zips per edition into dist/: the addon alone, ready to unzip into a Godot
# project, and the demo as a complete project that includes the addon.
# Usage: tools/make_zip.sh [commit]. Packs committed files, HEAD by default.
set -euo pipefail
cd "$(dirname "$0")/.."
COMMIT="${1:-HEAD}"
mkdir -p dist

# pack <edition> <extra demo files...>
pack() {
    local edition="$1" version addon demo
    shift
    version="$(git show "$COMMIT:$edition/addons/combat_flow/plugin.cfg" | sed -n 's/^version="\(.*\)"/\1/p')"

    addon="dist/combat_flow_${edition}_$version.zip"
    rm -f "$addon"
    git archive --format=zip -o "$addon" --prefix=addons/combat_flow/ \
        --add-file=LICENSE --add-file="$edition/README.md" "$COMMIT:$edition/addons/combat_flow"
    echo "$addon"

    demo="dist/combat_flow_${edition}_demo_$version.zip"
    rm -f "$demo"
    git archive --format=zip -o "$demo" --prefix=combat_flow_demo/ \
        --add-file=LICENSE "$COMMIT:$edition" \
        README.md addons demo project.godot "$@"
    echo "$demo"
}

pack csharp CombatFlow.csproj
pack gdscript
