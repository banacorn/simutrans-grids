#!/usr/bin/env python3
"""Make neighbours_1930/flat-40x40.sve from the game's empty-16x16.sve.

Reads empty-16x16.sve as XML on stdin and writes a flat 40x40 map to stdout, with
the timeline on, so that only the bus stops of 1930 are available.

To get the XML, let the game load the map and save it again:

1. Make an empty user folder. Copy build/simutrans-src/tests/empty-16x16.sve into
   its save/ folder, and write a simuconf.tab with these two lines:
       fontname = font/Prop-Latin1.bdf
       autosaveformat = xml
2. Start the game as scripts/test.sh does, but with that -set_userdir and
   "-load empty-16x16" in place of "-scenario ...".
3. Stop it with SIGTERM after about 20 seconds. It then writes
   autosave-pak192.comic.sve into the user folder.
"""

import gzip
import re
import sys

OLD_SIZE = 16
SIZE = 40
CLIMATE = " <i8>3</i8>\n"

# size_x comes first in the settings. size_y is followed by allow_player_change,
# use_timeline and starting_year (settings_t::rdwr in settings.cc).
SETTINGS = re.compile(
    r"(<einstellungen_t>\n  <i32>)16(</i32>\n.*?<i32>)16"
    r"(</i32>\n  <i8>1</i8>\n  <i8>)0(</i8>\n  <i16>1930</i16>\n)", re.S)


def make_map(text):
    tiles = re.findall(r" <planquadrat_t>\n.*?</planquadrat_t>\n", text, re.S)
    if len(tiles) != OLD_SIZE ** 2 or len(set(tiles)) != 1:
        raise ValueError("expected 256 equal tiles")
    old = tiles[0] * OLD_SIZE ** 2 + CLIMATE * OLD_SIZE ** 2
    if text.count(old) != 1:
        raise ValueError("expected the tiles to be followed by 256 equal climates")
    text = text.replace(old, tiles[0] * SIZE ** 2 + CLIMATE * SIZE ** 2)
    text, found = SETTINGS.subn(rf"\g<1>{SIZE}\g<2>{SIZE}\g<3>1\g<4>", text, count=1)
    if found != 1:
        raise ValueError("did not find the size and timeline settings")
    return text


if __name__ == "__main__":
    sys.stdout.buffer.write(gzip.compress(make_map(sys.stdin.read()).encode(), 9, mtime=0))
