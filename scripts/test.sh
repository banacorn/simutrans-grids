#!/bin/bash
# Run every scenario in tests/ in Simutrans with pak192.comic.
#
#   test.sh                          run them in the Steam game, which opens a
#                                    window for each
#   test.sh <program> <game folder>  run them in another build of the game, with
#                                    the pakset and base data in that folder.
#                                    make test uses a build without graphics,
#                                    which opens no window
#
# The game gets its own user folder, build/test-user, so your settings, saves and
# addons are not touched.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
STEAM="$HOME/Library/Application Support/Steam"
GAME="$STEAM/steamapps/common/Simutrans"
PROGRAM="$GAME/simutrans.app/Contents/MacOS/simutrans"
if [ $# -gt 0 ]; then
	PROGRAM="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
	GAME="$(cd "$2" && pwd)"
fi
USER_DIR="$REPO/build/test-user"
SCENARIOS="$USER_DIR/addons/pak192.comic/scenario"
TIMEOUT=120
PID=

# The game ignores a normal stop while a startup dialog is open.
stop_game() {
	[ -n "$PID" ] || return
	kill "$PID" 2>/dev/null
	for ((j = 0; j < 5; j++)); do
		kill -0 "$PID" 2>/dev/null || break
		sleep 1
	done
	kill -9 "$PID" 2>/dev/null
	wait "$PID" 2>/dev/null
	PID=
}
trap stop_game EXIT

# run_scenario <name>: returns 0 if all its tests passed
run_scenario() {
	local name="$1" log="$REPO/build/test-$1.log" alive
	# Start clean: no files, settings or log from an earlier run.
	rm -rf "$USER_DIR" || return 1
	mkdir -p "$SCENARIOS/$name" || return 1
	: > "$log" || return 1

	# The scenarios include "../helpers" and the tools "../grid_block", so both go
	# next to the scenario folder.
	cp "$REPO/tool/grid_block.nut" "$REPO/tests/helpers.nut" "$SCENARIOS/" || return 1
	cp "$REPO/tests/$name"/* "$REPO/build/simutrans-src/tests/empty-16x16.sve" "$SCENARIOS/$name/" || return 1
	for tool in "$REPO"/tool/*/tool.nut; do
		cp "$tool" "$SCENARIOS/$name/$(basename "$(dirname "$tool")").nut" || return 1
	done
	# Without a font the game opens its font selector and waits for a click.
	echo 'fontname = font/Prop-Latin1.bdf' > "$USER_DIR/simuconf.tab" || return 1

	# Steam normally provides libSDL3.dylib and the app id for its game (see
	# README.md). Other builds ignore them.
	DYLD_LIBRARY_PATH="$STEAM/Steam.AppBundle/Steam/Contents/MacOS" SteamAppId=434520 SteamGameId=434520 \
		"$PROGRAM" -set_basedir "$GAME/" -set_userdir "$USER_DIR/" \
		-objects pak192.comic/ -addons -lang en -nosound -nomidi -scenario "$name" -debug 2 >/dev/null 2>"$log" &
	PID=$!

	for ((i = 0; i < TIMEOUT; i++)); do
		sleep 1
		alive=1
		kill -0 "$PID" 2>/dev/null || alive=0
		if grep -qE '</error>|Could not load scenario' "$log"; then
			echo "FAIL: $name"
			grep -E 'Script: |Could not load scenario' "$log"
			return 1
		fi
		if grep -q 'All grid tests passed\.' "$log"; then
			echo "ok: $name"
			return 0
		fi
		if [ "$alive" -eq 0 ]; then
			echo "FAIL: $name: the game exited before the tests finished"
			tail -n 20 "$log"
			return 1
		fi
	done
	echo "FAIL: $name: the tests did not finish in ${TIMEOUT}s"
	tail -n 20 "$log"
	return 1
}

for folder in "$REPO"/tests/*/; do
	run_scenario "$(basename "$folder")" || exit 1
	stop_game
done
