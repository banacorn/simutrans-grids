"""Tests for workshop_item.py."""

import unittest
from pathlib import Path

from workshop_item import item

FOLDER = Path("/build/pak192.comic-grids")


class WorkshopItemTest(unittest.TestCase):
    def test_first_upload(self):
        self.assertEqual(item(0, FOLDER, "v0.1.0"), """"workshopitem"
{
	"appid" "434520"
	"publishedfileid" "0"
	"contentfolder" "/build/pak192.comic-grids"
	"changenote" "v0.1.0"
	"title" "pak192.comic-grids"
	"description" "pak192.comic with tools that build a grid of roads, stops and train stations."
	"visibility" "2"
}
""")

    def test_later_upload(self):
        self.assertEqual(item(123, FOLDER, "v0.2.0"), """"workshopitem"
{
	"appid" "434520"
	"publishedfileid" "123"
	"contentfolder" "/build/pak192.comic-grids"
	"changenote" "v0.2.0"
}
""")


if __name__ == "__main__":
    unittest.main()
