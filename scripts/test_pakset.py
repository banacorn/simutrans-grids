"""Tests for pakset.sh, run on a small fake serverset in a temporary folder."""

import subprocess
import tempfile
import unittest
from pathlib import Path

from menuconf import add_grids
from test_menuconf import MAIN, REST

REPO = Path(__file__).resolve().parent.parent
FROM_REPO = {
    "doc/grids.txt": "workshop/grids.txt",
    **{path: path for path in (
        "tool/block_posts.nut",
        "tool/city_line.nut",
        "tool/clear_posts.nut",
        "tool/grid_block.nut",
        "tool/grid_map.nut",
        "tool/post_places.nut",
        "tool/post_ring.nut",
        "tool/shared.nut",
        "tool/station_block.nut",
        "tool/station_upgrade.nut",
        "tool/stop_block.nut",
        "tool/grid_block_posts/description.tab",
        "tool/grid_block_posts/tool.nut",
        "tool/grid_bus_line/description.tab",
        "tool/grid_bus_line/tool.nut",
        "tool/grid_clear_posts/description.tab",
        "tool/grid_clear_posts/tool.nut",
        "tool/grid_roads/description.tab",
        "tool/grid_roads/tool.nut",
        "tool/grid_station/description.tab",
        "tool/grid_station/tool.nut",
        "tool/grid_stops/description.tab",
        "tool/grid_stops/tool.nut",
        "tool/grid_upgrade/description.tab",
        "tool/grid_upgrade/tool.nut",
    )},
}


class PaksetTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.out = self.folder / "workshop/pak192.comic-grids"
        (self.folder / "serverset/config").mkdir(parents=True)
        (self.folder / "serverset/config/menuconf.tab").write_text(MAIN + REST)
        (self.folder / "serverset/ground.Outside.pak").write_text("ground")
        (self.folder / "icons.pak").write_text("icons")

    def build(self):
        subprocess.run([REPO / "scripts/pakset.sh", self.folder / "serverset", self.folder / "icons.pak", self.out],
                       check=True)

    def assert_built(self):
        files = {str(path.relative_to(self.out)): path.read_text() for path in self.out.rglob("*") if path.is_file()}
        self.assertEqual(files, {
            "config/menuconf.tab": add_grids(MAIN + REST),
            "ground.Outside.pak": "ground",
            "grids-icons.pak": "icons",
            **{path: (REPO / source).read_text() for path, source in FROM_REPO.items()},
        })

    def test_build(self):
        self.build()
        self.assert_built()

    def test_build_again(self):
        self.build()
        (self.out / "old.pak").write_text("old")
        self.build()
        self.assert_built()


if __name__ == "__main__":
    unittest.main()
