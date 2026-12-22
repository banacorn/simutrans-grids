#!/usr/bin/env python3
"""Print the item file that steamcmd uploads to the Steam Workshop.

    workshop_item.py <pakset folder> <change note>

workshop/item_id holds the ID of the item, or 0 before the first upload. steamcmd changes
only what is in the file. So the title, the description and the visibility are in it only
the first time, or each upload would hide the item again and undo edits made on Steam.
"""

import sys
from pathlib import Path

SIMUTRANS = 434520
HIDDEN = 2


def item(item_id, folder, note):
    keys = {"appid": SIMUTRANS, "publishedfileid": item_id, "contentfolder": folder, "changenote": note}
    if item_id == 0:
        # the game installs the pakset into a folder with the name of the title
        keys["title"] = folder.name
        keys["description"] = "pak192.comic with tools that build a grid of roads, stops and train stations."
        keys["visibility"] = HIDDEN
    lines = "".join(f'\t"{key}" "{value}"\n' for key, value in keys.items())
    return f'"workshopitem"\n{{\n{lines}}}\n'


if __name__ == "__main__":
    item_id = int((Path(__file__).resolve().parent.parent / "workshop/item_id").read_text())
    print(item(item_id, Path(sys.argv[1]).resolve(), sys.argv[2]), end="")
