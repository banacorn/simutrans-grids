#!/bin/bash
# Build a pak192.comic pakset with the grid tools, their icons and the Grids toolbar in it.
#
#   pakset.sh <serverset folder> <icons pak> <output folder>
#
# The output folder is made from scratch each time.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SERVERSET="$1"
ICONS="$2"
OUT="$3"

rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
cp -R "$SERVERSET" "$OUT"
python3 "$REPO/scripts/menuconf.py" < "$SERVERSET/config/menuconf.tab" > "$OUT/config/menuconf.tab"
cp "$ICONS" "$OUT/grids-icons.pak"

mkdir -p "$OUT/tool" "$OUT/doc"
cp "$REPO"/tool/*.nut "$OUT/tool/"
# only these two files: the game writes logs into the tool folders of an installed mod
for tool in "$REPO"/tool/grid_*/; do
	name="$(basename "$tool")"
	mkdir "$OUT/tool/$name"
	cp "$tool/tool.nut" "$tool/description.tab" "$OUT/tool/$name/"
done
cp "$REPO/workshop/grids.txt" "$OUT/doc/grids.txt"
