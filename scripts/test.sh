#!/bin/bash
# Run every scenario in tests/ in Simutrans with pak192.comic, and list those that fail
# at the end.
#
#   test.sh                          run them in the Steam game, which opens a
#                                    window for each, one at a time
#   test.sh <program> <game folder>  run them in another build of the game, with
#                                    the pakset and base data in that folder.
#                                    make test uses a build without graphics,
#                                    which opens no window. This also checks the
#                                    toolbars of the installed mod
#   test.sh <program> <game folder> <folder>
#                                    run only the scenarios in that folder of the
#                                    repository, such as benchmark
#   test.sh --pakset <program> <game folder> <pakset folder>
#                                    only check the toolbars of a pakset that has the
#                                    mod in it, such as the one of make pakset
#
# Other builds run four scenarios at a time. Each game gets its own user folder in
# build/test-user, so your settings, saves and addons are not touched.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
STEAM="$HOME/Library/Application Support/Steam"
GAME="$STEAM/steamapps/common/Simutrans"
PROGRAM="$GAME/simutrans.app/Contents/MacOS/simutrans"
PAKSET=(-objects pak192.comic/ -addons)
JOBS=1
ONLY_PAKSET=
if [ "${1:-}" = --pakset ]; then
	ONLY_PAKSET=1
	shift
	PAKSET=(-set_installdir "$(cd "$(dirname "$3")" && pwd)/" -objects "$(basename "$3")/" -noaddons)
fi
if [ $# -gt 0 ]; then
	PROGRAM="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
	GAME="$(cd "$2" && pwd)"
	JOBS=4
fi
FOLDER="$REPO/${3:-tests}"
TIMEOUT=600
PID=

# Kill the game without asking it to stop first. It would save the map, which nobody
# needs, and it ignores a normal stop while a startup dialog is open. The jobs of a
# run_job are the game and the command it waits for, such as sleep. PID is still empty
# right after the game has started. Without kill and wait for each PID in one redirected
# loop, bash prints a line about some of the killed games.
stop_game() {
	local pid
	for pid in $(jobs -p); do
		kill -9 "$pid"
		wait "$pid"
	done 2>/dev/null
	PID=
}

# Stop every run_job in the background, which stops its game.
stop_all() {
	local pid
	for pid in $(jobs -p); do
		kill "$pid"
		wait "$pid"
	done 2>/dev/null
}
trap stop_all EXIT
# Without this, Ctrl-C can get lost while the shell waits for sleep.
trap 'exit 130' INT

# clean_start <name> <log>: a user folder of its own for the game, with no files,
# settings or log from an earlier run
clean_start() {
	USER_DIR="$REPO/build/test-user/$1"
	rm -rf "$USER_DIR" || return 1
	mkdir -p "$USER_DIR" || return 1
	: > "$2" || return 1
	# Without a font the game opens its font selector and waits for a click.
	# The other lines let fast forward run as fast as the computer can.
	printf '%s\n' 'fontname = font/Prop-Latin1.bdf' 'fast_forward = 10000' \
		'fast_forward_frames_per_second = 100' > "$USER_DIR/simuconf.tab"
}

# start_game <log> <argument>...: start the game in the background
start_game() {
	local log="$1"
	shift
	# Steam normally provides libSDL3.dylib and the app id for its game (see
	# README.md). Other builds ignore them.
	DYLD_LIBRARY_PATH="$STEAM/Steam.AppBundle/Steam/Contents/MacOS" SteamAppId=434520 SteamGameId=434520 \
		"$PROGRAM" -set_basedir "$GAME/" -set_userdir "$USER_DIR/" \
		"${PAKSET[@]}" -lang en -nosound -nomidi "$@" >/dev/null 2>"$log" &
	PID=$!
}

# wait_for <name> <log> <text>: returns 0 once the text is in the log
wait_for() {
	local name="$1" log="$2" text="$3" alive end=$((SECONDS + TIMEOUT))
	while [ "$SECONDS" -lt "$end" ]; do
		sleep 0.05
		alive=1
		kill -0 "$PID" 2>/dev/null || alive=0
		if grep -qE '</error>|Could not load scenario' "$log"; then
			echo "FAIL: $name"
			grep -E 'Script: |Could not load scenario' "$log"
			return 1
		fi
		grep -qF "$text" "$log" && return 0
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

# run_scenario <name>: returns 0 if all its tests passed
run_scenario() {
	local name="$1" log="$REPO/build/test-$1.log" scenarios freeplay=
	clean_start "$name" "$log" || return 1
	scenarios="$USER_DIR/addons/pak192.comic/scenario"
	mkdir -p "$scenarios/$name" || return 1

	# The scenarios include "../helpers" and the tools "../grid_block" and
	# "../stop_block", so they go next to the scenario folder.
	cp "$REPO"/tool/*.nut "$REPO/tests/helpers.nut" "$scenarios/" || return 1
	cp "$FOLDER/$name"/* "$REPO/build/simutrans-src/tests/empty-16x16.sve" "$scenarios/$name/" || return 1
	if [ -f "$FOLDER/measure.nut" ]; then
		cp "$FOLDER/measure.nut" "$scenarios/" || return 1
	fi
	for tool in "$REPO"/tool/*/tool.nut; do
		cp "$tool" "$scenarios/$name/$(basename "$(dirname "$tool")").nut" || return 1
	done

	# Scripts cannot switch the free play mode on.
	[[ "$name" == *_freeplay ]] && freeplay=1

	# With -until the game runs in fast forward, here to a month that never comes. At
	# normal speed the tests mostly wait: a script gets its operations step by step.
	start_game "$log" -scenario "$name" -debug 2 -until 999999 ${freeplay:+-freeplay}
	wait_for "$name" "$log" 'All grid tests passed.' || return 1
	echo "ok: $name"
}

# run_job <name> <command>...: run a command that starts the game, and print its output
# in one go. It runs in the background.
run_job() {
	local output="$REPO/build/test-$1.out" result=0
	shift
	trap stop_game EXIT
	"$@" > "$output" 2>&1 || result=1
	stop_game
	cat "$output"
	rm "$output"
	exit "$result"
}

# install_grids install|uninstall: run the installer on the game folder
install_grids() {
	GRIDS_ADDONS="$USER_DIR/addons/pak192.comic" GRIDS_MENUCONF="$GAME/pak192.comic/config/menuconf.tab" \
		"$REPO/scripts/install.sh" "$1" >/dev/null
}

# count_buttons <log> <create|update> <toolbar>: how many buttons the game put in
# the toolbar, the first time it logged that. The main toolbar has an empty name.
count_buttons() {
	awk -v start="$2 toolbar $3" '
		/toolbar_t::update\(\):.*(create|update) toolbar / {
			if (found) exit
			sub(/^.*toolbar_t::update\(\):[ \t]*/, "")
			found = ($0 == start)
		}
		found && /tool_selector_t::add_tool\(\):.*at position / { count++ }
		END { print count + 0 }' "$1"
}

# start_toolbars <name> <log>: start the game until it has built its toolbars. It needs
# a build with MSG_LEVEL 4, which the Steam game is not.
start_toolbars() {
	local result=0
	mkdir -p "$USER_DIR/save" || return 1
	cp "$REPO/build/simutrans-src/tests/empty-16x16.sve" "$USER_DIR/save/" || return 1

	# The game fills every toolbar twice. Only the second time ("update") does the
	# main toolbar have the buttons that open the other toolbars.
	start_game "$2" -load empty-16x16 -debug 4
	wait_for "$1" "$2" 'update toolbar Last used tools' || result=1
	stop_game
	return "$result"
}

# compare_toolbars <name> <log>: compare the toolbars that the game built
compare_toolbars() {
	local name="$1" log="$2" expected actual
	# The first toolbar is the main one, which has no name. With a missing menu icon
	# the game still builds Grids, but the main toolbar has one button less.
	expected="$(printf '%s\n' 'toolbars:' '' VIEW SLOPETOOLS ROADTOOLS TRAMTOOLS RAILTOOLS NARROWGAUGE \
		SHIPTOOLS AIRTOOLS SCHWEBEBAHN MAGLEVTOOLS BUILDINGS SPECIALTOOLS ABRISSTOOLS LISTTOOLS EDITTOOLS \
		Grids SLOPETOOLSEXTRA TRACKS_TRACK SIGNALS_TRACK SIGNALS_NG 'Last used tools' \
		'buttons in Grids: 7' 'buttons in the main toolbar: 36')"
	actual="$(echo 'toolbars:'
		sed -n 's/^.*toolbar_t::update():[[:space:]]*create toolbar //p' "$log"
		echo "buttons in Grids: $(count_buttons "$log" create Grids)"
		echo "buttons in the main toolbar: $(count_buttons "$log" update '')")"
	if [ "$actual" != "$expected" ]; then
		echo "FAIL: $name"
		echo "expected:"
		echo "$expected"
		echo "actual:"
		echo "$actual"
		return 1
	fi
	echo "ok: $name"
}

# run_toolbar: install the mod, start the game, and compare the toolbars that it builds
run_toolbar() {
	local log="$REPO/build/test-toolbar.log" result=0
	clean_start toolbar "$log" || return 1
	if install_grids install; then
		start_toolbars toolbar "$log" || result=1
	else
		echo "FAIL: toolbar: could not install the mod"
		result=1
	fi
	if ! install_grids uninstall; then
		echo "FAIL: toolbar: could not uninstall the mod"
		result=1
	fi
	[ "$result" -eq 0 ] || return 1
	compare_toolbars toolbar "$log"
}

# run_pakset: start the game with a pakset that has the mod in it, and compare the
# toolbars that it builds
run_pakset() {
	local log="$REPO/build/test-pakset.log"
	clean_start pakset "$log" || return 1
	start_toolbars pakset "$log" || return 1
	compare_toolbars pakset "$log"
}

if [ -n "$ONLY_PAKSET" ]; then
	run_job pakset run_pakset &
	wait $!
	exit
fi

failed=()
if [ $# -eq 2 ]; then
	run_job toolbar run_toolbar &
	wait $! || failed+=(toolbar)
fi
names=()
pids=()
for folder in "$FOLDER"/*/; do
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do
		sleep 0.05
	done
	name="$(basename "$folder")"
	run_job "$name" run_scenario "$name" &
	names+=("$name")
	pids+=($!)
done
for i in "${!pids[@]}"; do
	wait "${pids[i]}" || failed+=("${names[i]}")
done
if [ "${#failed[@]}" -gt 0 ]; then
	list="$(printf ', %s' "${failed[@]}")"
	echo "failed: ${list:2}"
	exit 1
fi
