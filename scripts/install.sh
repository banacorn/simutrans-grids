#!/bin/bash
# Install the grid tools into Simutrans (Steam, macOS) for pak192.comic.
#
#   install.sh install    link the tools and icons into the user addons folder,
#                         and add the Grids toolbar to pak192.comic's menuconf.tab
#   install.sh uninstall  remove the links and restore menuconf.tab
#
# Installing again is safe. Do it after a Steam update has reset menuconf.tab.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# the tests point these two at a temporary folder
ADDONS="${GRIDS_ADDONS:-$HOME/Library/Simutrans/addons/pak192.comic}"
MENUCONF="${GRIDS_MENUCONF:-$HOME/Library/Application Support/Steam/steamapps/common/Simutrans/pak192.comic/config/menuconf.tab}"
BACKUP="$MENUCONF.grids-backup"

# whether menuconf.tab has our toolbar in it
has_grids() {
	grep -qF '(grids)' "$MENUCONF"
}

# Remove the links to this repository's tools, also those of tools that it no longer has.
remove_links() {
	local link
	for link in "$ADDONS"/tool/*; do
		if [ -L "$link" ] && [[ "$(readlink "$link")" == "$REPO/tool/"* ]]; then
			rm "$link"
		fi
	done
}

install() {
	has_grids || cp "$MENUCONF" "$BACKUP"
	local new
	new="$(mktemp)"
	python3 "$REPO/scripts/menuconf.py" < "$BACKUP" > "$new"

	mkdir -p "$ADDONS/tool"
	remove_links
	for tool in "$REPO"/tool/grid_*/; do
		ln -sfn "${tool%/}" "$ADDONS/tool/$(basename "$tool")"
	done
	ln -sfn "$REPO/build/grids-icons.pak" "$ADDONS/grids-icons.pak"
	cp "$new" "$MENUCONF"
	rm "$new"
	echo "installed the grid tools and the Grids toolbar"
}

uninstall() {
	remove_links
	rm -f "$ADDONS/grids-icons.pak"
	if has_grids; then
		cp "$BACKUP" "$MENUCONF"
	fi
	echo "removed the grid tools and the Grids toolbar"
}

case "${1:-}" in
	install) install ;;
	uninstall) uninstall ;;
	*) echo "usage: $0 install|uninstall" >&2; exit 2 ;;
esac
