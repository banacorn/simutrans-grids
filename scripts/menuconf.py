#!/usr/bin/env python3
"""Add the Grids toolbar to pak192.comic's menuconf.tab (stdin to stdout).

The game drops a toolbar entry whose number is not the number of toolbars it has
read so far (tool_t::read_menu in simmenu.cc). The main toolbar opens 1 to 15,
and later toolbars open the rest. So a toolbar added at the end of the main
toolbar must be number 16, and the old 16 and up move up by one.
"""

import re
import sys

GRIDS = 16


def add_grids(text):
    main = re.findall(r"^toolbar\[0\]\[(\d+)\]=(?:toolbar\[(\d+)\])?", text, re.M)
    opened = [int(number) for _, number in main if number]
    if opened != list(range(1, GRIDS)):
        raise ValueError(f"the main toolbar opens toolbars {opened}, expected 1 to {GRIDS - 1}")
    last = max(int(index) for index, _ in main)

    def renumber(match):
        number = int(match[1])
        return f"toolbar[{number + 1 if number >= GRIDS else number}]"

    # only the toolbar's number, not the [index] after it
    text = re.sub(r"toolbar\[(\d+)\]", renumber, text)
    if not text.endswith("\n"):
        text += "\n"
    return (text + f"toolbar[0][{last + 1}]=toolbar[{GRIDS}],GridsMenu,,Grids\n"
            + f"toolbar[{GRIDS}][0]=scripts(grids)\n")


if __name__ == "__main__":
    sys.stdin.reconfigure(encoding="utf-8", newline="")
    sys.stdout.reconfigure(encoding="utf-8", newline="")
    try:
        sys.stdout.write(add_grids(sys.stdin.read()))
    except ValueError as error:
        sys.exit(f"menuconf.tab: {error}")
