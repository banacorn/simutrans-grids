"""Tests for test.sh, run on a small fake repository in a temporary folder."""

import os
import shutil
import signal
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from test_menuconf import MAIN, REST

REPO = Path(__file__).resolve().parent.parent
# It runs the scenario.nut of the scenario as a bash script. So each test writes what
# the game does. The toolbar check starts the game without a scenario.
FAKE_GAME = """#!/bin/bash
while [ $# -gt 0 ]; do
	case "$1" in
		-set_userdir) USER_DIR="$2" ;;
		-scenario) NAME="$2" ;;
	esac
	shift
done
[ -n "${NAME:-}" ] || exit 1
source "$USER_DIR/addons/pak192.comic/scenario/$NAME/scenario.nut"
"""
PASS = "echo 'All grid tests passed.' >&2\n"
FAIL = "printf 'Script: Error:\\t%s\\n' \"$NAME is broken\" '</error>' >&2\nexec sleep 5\n"


def is_alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


class RunnerTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.repo = Path(folder.name).resolve()
        self.events_file = self.repo / "events"
        for name in ("scripts", "tool"):
            shutil.copytree(REPO / name, self.repo / name)
        for name in ("tests", "build/simutrans-src/tests", "build/game/pak192.comic/config"):
            (self.repo / name).mkdir(parents=True)
        shutil.copy(REPO / "tests/helpers.nut", self.repo / "tests")
        (self.repo / "build/simutrans-src/tests/empty-16x16.sve").touch()
        (self.repo / "build/game/pak192.comic/config/menuconf.tab").write_text(MAIN + REST)
        game = self.repo / "build/simutrans"
        game.write_text(FAKE_GAME)
        game.chmod(0o755)

    def scenario(self, name, script):
        (self.repo / "tests" / name).mkdir()
        (self.repo / "tests" / name / "scenario.nut").write_text(script)

    def start(self, *arguments, env=None, **options):
        """Start test.sh. With the argument "tests" it leaves out the toolbar check."""
        return subprocess.Popen([self.repo / "scripts/test.sh", "build/simutrans", "build/game", *arguments],
                                cwd=self.repo, stdout=subprocess.PIPE, text=True,
                                env={**os.environ, "EVENTS": str(self.events_file), **(env or {})}, **options)

    def events(self):
        """The lines that the scenarios wrote to $EVENTS."""
        return self.events_file.read_text().splitlines() if self.events_file.exists() else []

    def test_stops_the_game_at_once(self):
        self.scenario("quick", "trap '' TERM\n" + PASS + "sleep 0.8\necho 'still running' >> \"$EVENTS\"\n")
        runner = self.start("tests")
        output = runner.communicate()[0]
        self.assertEqual((runner.returncode, output, self.events()), (0, "ok: quick\n", []))

    def test_prints_nothing_about_killed_games(self):
        # With a slow kill program, bash always notices the dead game before the runner waits for it.
        # Bash reads BASH_ENV before the runner, and then uses the program and not its own kill.
        kill = self.repo / "bin/kill"
        kill.parent.mkdir()
        kill.write_text('#!/bin/bash\n/bin/kill "$@"\nsleep 0.2\n')
        kill.chmod(0o755)
        no_builtin = self.repo / "bin/no-builtin-kill"
        no_builtin.write_text("enable -n kill\n")
        self.scenario("quick", PASS + "exec sleep 5\n")
        runner = self.start("tests", stderr=subprocess.PIPE,
                            env={"PATH": f"{kill.parent}:{os.environ['PATH']}", "BASH_ENV": str(no_builtin)})
        output, errors = runner.communicate()
        self.assertEqual((runner.returncode, output, errors), (0, "ok: quick\n", ""))

    def test_reports_every_failure(self):
        self.scenario("a_fails", FAIL)
        self.scenario("b_passes", PASS)
        self.scenario("c_fails", FAIL)
        runner = self.start()
        *lines, last = runner.communicate()[0].splitlines()
        # the scenarios can end in any order
        self.assertEqual((runner.returncode, sorted(lines), last), (1, sorted([
            "FAIL: toolbar: the game exited before the tests finished",
            "FAIL: a_fails", "Script: Error:\ta_fails is broken", "Script: Error:\t</error>",
            "ok: b_passes",
            "FAIL: c_fails", "Script: Error:\tc_fails is broken", "Script: Error:\t</error>",
        ]), "failed: toolbar, a_fails, c_fails"))

    def test_runs_four_at_a_time(self):
        names = ["a", "b", "c", "d", "e"]
        for name in names:
            self.scenario(name, 'echo "start $USER_DIR" >> "$EVENTS"\nsleep 1\necho end >> "$EVENTS"\n' + PASS)
        runner = self.start("tests")
        runner.communicate()
        running = most = 0
        folders = []
        for line in self.events():
            event, *folder = line.split(maxsplit=1)
            running += 1 if event == "start" else -1
            most = max(most, running)
            folders += folder
        self.assertEqual((runner.returncode, most, sorted(folders)),
                         (0, 4, [f"{self.repo}/build/test-user/{name}/" for name in names]))

    def assert_ctrl_c_stops_all_games(self):
        for name in ("a", "b", "c", "d", "e"):
            self.scenario(name, 'echo $$ >> "$EVENTS"\nexec sleep 30\n')
        # A shell cannot trap a signal that was ignored when it started.
        runner = self.start("tests", preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
        deadline = time.monotonic() + 5
        while len(self.events()) < 4 and time.monotonic() < deadline:
            time.sleep(0.05)
        runner.send_signal(signal.SIGINT)
        try:
            runner.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            runner.kill()
            runner.communicate()
        games = [int(pid) for pid in self.events()]
        alive = [pid for pid in games if is_alive(pid)]
        for pid in alive:
            os.kill(pid, signal.SIGKILL)
        self.assertEqual((runner.returncode, len(games), alive), (130, 4, []))

    def test_ctrl_c_stops_all_games(self):
        self.assert_ctrl_c_stops_all_games()

    def test_ctrl_c_stops_games_that_just_started(self):
        # Make the moment longer in which the game runs and the runner does not know its PID.
        script = self.repo / "scripts/test.sh"
        text = script.read_text()
        self.assertEqual(text.count("\tPID=$!\n"), 1)
        script.write_text(text.replace("\tPID=$!\n", "\tsleep 5\n\tPID=$!\n"))
        self.assert_ctrl_c_stops_all_games()


if __name__ == "__main__":
    unittest.main()
