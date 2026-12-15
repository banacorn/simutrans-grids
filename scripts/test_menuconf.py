"""Tests for menuconf.py."""

import re
import unittest

from menuconf import add_grids

MAIN = "".join(f"toolbar[0][{i}]=toolbar[{i + 1}],{i},,MENU{i + 1},menu.txt\n" for i in range(15))
REST = """toolbar[0][15]=-,15
toolbar[1][0]=ways(1,0)
toolbar[2][0]=toolbar[16],32,,SLOPES,slopes.txt
toolbar[5][3]=toolbar[17],123,,TRACKS,tracks.txt
#toolbar[16][40]=general_tool[4],240,,40
toolbar[16][0]=general_tool[4],200,,0
toolbar[17][0]=ways(8,0)"""

NEW_REST = """toolbar[0][15]=-,15
toolbar[1][0]=ways(1,0)
toolbar[2][0]=toolbar[17],32,,SLOPES,slopes.txt
toolbar[5][3]=toolbar[18],123,,TRACKS,tracks.txt
#toolbar[17][40]=general_tool[4],240,,40
toolbar[17][0]=general_tool[4],200,,0
toolbar[18][0]=ways(8,0)
toolbar[0][16]=toolbar[16],GridsMenu,,Grids
toolbar[16][0]=scripts(grids)
"""


def opened_toolbars(text):
    """Read toolbars in the game's order: {title: its entries that are not toolbars}."""
    entries = dict(re.findall(r"^(toolbar\[\d+\]\[\d+\])=(.*)$", text, re.M))
    titles = ["main"]
    result = {}
    number = 0
    while number < len(titles):
        result[titles[number]] = []
        index = 0
        while (value := entries.get(f"toolbar[{number}][{index}]")) is not None:
            toolbar = re.match(r"toolbar\[(\d+)\],[^,]*,[^,]*,([^,]*)", value)
            if toolbar is None:
                result[titles[number]].append(value)
            elif int(toolbar[1]) == len(titles):  # otherwise the game drops it
                titles.append(toolbar[2])
            index += 1
        number += 1
    return result


class MenuconfTest(unittest.TestCase):
    def test_text(self):
        self.assertEqual(add_grids(MAIN + REST), MAIN + NEW_REST)

    def test_every_toolbar_still_opens(self):
        before = opened_toolbars(MAIN + REST)
        self.assertEqual(opened_toolbars(add_grids(MAIN + REST)), {**before, "Grids": ["scripts(grids)"]})

    def test_unexpected_main_toolbar(self):
        with self.assertRaises(ValueError) as caught:
            add_grids(MAIN + "toolbar[0][15]=toolbar[16],1,,EXTRA\n")
        self.assertEqual(str(caught.exception),
                         f"the main toolbar opens toolbars {list(range(1, 17))}, expected 1 to 15")


if __name__ == "__main__":
    unittest.main()
