#!/bin/bash
# Run tests/scenario.nut in the Steam copy of Simutrans with pak192.comic. The
# game gets its own user folder, build/test-user, so your settings, saves and
# addons are not touched. A game window opens while the test runs.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
STEAM="$HOME/Library/Application Support/Steam"
GAME="$STEAM/steamapps/common/Simutrans"
USER_DIR="$REPO/build/test-user"
SCENARIOS="$USER_DIR/addons/pak192.comic/scenario"
LOG="$REPO/build/test.log"
TIMEOUT=120

# The tools include "../grid_block", so it goes next to the scenario folder.
mkdir -p "$SCENARIOS/grids"
cp "$REPO/tool/grid_block.nut" "$SCENARIOS/" || exit 1
cp "$REPO/tests/scenario.nut" "$REPO/build/simutrans-src/tests/empty-16x16.sve" "$SCENARIOS/grids/" || exit 1
for tool in "$REPO"/tool/*/tool.nut; do
	cp "$tool" "$SCENARIOS/grids/$(basename "$(dirname "$tool")").nut" || exit 1
done

# Without a font the game opens its font selector and waits for a click.
echo 'fontname = font/Prop-Latin1.bdf' > "$USER_DIR/simuconf.tab" || exit 1

# Steam normally provides libSDL3.dylib and the app id (see README.md).
DYLD_LIBRARY_PATH="$STEAM/Steam.AppBundle/Steam/Contents/MacOS" SteamAppId=434520 SteamGameId=434520 \
	"$GAME/simutrans.app/Contents/MacOS/simutrans" -set_basedir "$GAME/" -set_userdir "$USER_DIR/" \
	-objects pak192.comic/ -addons -lang en -nosound -nomidi -scenario grids -debug 2 >/dev/null 2>"$LOG" &
PID=$!

# The game ignores a normal stop while a startup dialog is open.
stop_game() {
	kill "$PID" 2>/dev/null
	for ((j = 0; j < 5; j++)); do
		kill -0 "$PID" 2>/dev/null || break
		sleep 1
	done
	kill -9 "$PID" 2>/dev/null
	wait "$PID" 2>/dev/null
}
trap stop_game EXIT

for ((i = 0; i < TIMEOUT; i++)); do
	sleep 1
	alive=1
	kill -0 "$PID" 2>/dev/null || alive=0
	if grep -qE '</error>|Could not load scenario' "$LOG"; then
		echo "FAIL: grid tests"
		grep -E 'Script: |Could not load scenario' "$LOG"
		exit 1
	fi
	if grep -q 'All grid tests passed\.' "$LOG"; then
		echo "ok: grid tests"
		exit 0
	fi
	if [ "$alive" -eq 0 ]; then
		echo "FAIL: the game exited before the tests finished"
		tail -n 20 "$LOG"
		exit 1
	fi
done
echo "FAIL: the tests did not finish in ${TIMEOUT}s"
tail -n 20 "$LOG"
exit 1
