"""Tests for test.sh, run on a small fake repository in a temporary folder."""

import os
import shutil
import subprocess
import tempfile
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
FAIL = "printf 'Script: Error:\\t%s\\n' \"$NAME is broken\" '</error>' >&2\nsleep 5\n"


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

    def start(self, *arguments, **options):
        """Start test.sh. With the argument "tests" it leaves out the toolbar check."""
        return subprocess.Popen([self.repo / "scripts/test.sh", "build/simutrans", "build/game", *arguments],
                                cwd=self.repo, stdout=subprocess.PIPE, text=True,
                                env={**os.environ, "EVENTS": str(self.events_file)}, **options)

    def events(self):
        """The lines that the scenarios wrote to $EVENTS."""
        return self.events_file.read_text().splitlines() if self.events_file.exists() else []

    def test_stops_the_game_at_once(self):
        self.scenario("quick", "trap '' TERM\n" + PASS + "sleep 0.8\necho 'still running' >> \"$EVENTS\"\n")
        runner = self.start("tests")
        output = runner.communicate()[0]
        self.assertEqual((runner.returncode, output, self.events()), (0, "ok: quick\n", []))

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


if __name__ == "__main__":
    unittest.main()
