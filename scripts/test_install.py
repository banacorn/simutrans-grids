"""Tests for install.sh, run on a temporary folder."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from menuconf import add_grids
from test_menuconf import MAIN, REST

REPO = Path(__file__).resolve().parent.parent
PRISTINE = MAIN + REST
LINKS = {
    "grids-icons.pak": str(REPO / "build/grids-icons.pak"),
    "tool/grid_roads": str(REPO / "tool/grid_roads"),
    "tool/grid_stops": str(REPO / "tool/grid_stops"),
    "tool/grid_station": str(REPO / "tool/grid_station"),
    "tool/grid_block_posts": str(REPO / "tool/grid_block_posts"),
    "tool/grid_clear_posts": str(REPO / "tool/grid_clear_posts"),
    "tool/grid_bus_line": str(REPO / "tool/grid_bus_line"),
    "tool/grid_upgrade": str(REPO / "tool/grid_upgrade"),
}


class InstallTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.addons = Path(folder.name) / "addons"
        self.menuconf = Path(folder.name) / "menuconf.tab"
        self.backup = Path(folder.name) / "menuconf.tab.grids-backup"
        self.menuconf.write_text(PRISTINE)

    def run_script(self, command):
        subprocess.run([REPO / "scripts/install.sh", command], check=True, stdout=subprocess.DEVNULL,
                       env={**os.environ, "GRIDS_ADDONS": str(self.addons), "GRIDS_MENUCONF": str(self.menuconf)})

    def links(self):
        """Everything in the addons folder that is not a folder: {path: link target}."""
        return {str(path.relative_to(self.addons)): os.readlink(path) if path.is_symlink() else "not a link"
                for path in self.addons.rglob("*") if path.is_symlink() or not path.is_dir()}

    def assert_installed(self, pristine):
        self.assertEqual(self.menuconf.read_text(), add_grids(pristine))
        self.assertEqual(self.backup.read_text(), pristine)
        self.assertEqual(self.links(), LINKS)

    def test_install(self):
        self.run_script("install")
        self.assert_installed(PRISTINE)

    def test_install_again(self):
        self.run_script("install")
        self.run_script("install")
        self.assert_installed(PRISTINE)

    def test_install_removes_old_tools(self):
        (self.addons / "tool").mkdir(parents=True)
        (self.addons / "tool/grid_old").symlink_to(REPO / "tool/grid_old")
        self.run_script("install")
        self.assert_installed(PRISTINE)

    def test_install_after_steam_update(self):
        self.run_script("install")
        updated = PRISTINE.replace("ways(1,0)", "ways(1,1)")
        self.menuconf.write_text(updated)
        self.run_script("install")
        self.assert_installed(updated)

    def test_uninstall(self):
        self.run_script("install")
        self.run_script("uninstall")
        self.assertEqual(self.menuconf.read_text(), PRISTINE)
        self.assertEqual(self.links(), {})


if __name__ == "__main__":
    unittest.main()
