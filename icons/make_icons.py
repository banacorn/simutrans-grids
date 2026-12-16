#!/usr/bin/env python3
"""Draw icons/grids.png: placeholder icons for the grid tools.

The PNG is a strip of eight 192x192 cells, the size of a tile in pak192.comic.
makeobj reads them as grids.0.0 to grids.0.7. An icon is the top left 32x32 pixels
of its cell:

  0    the map cursor, a crosshair
  1-4  the tool icons: medium with mail, medium, small with mail, small
  5    the Grids toolbar button
  6    the marker that the preview puts on a tile of the map, a post
  7    the icon of the stop tool: a bus stop sign

Uses only the standard library. Pixels in 0xE7FFFF are transparent to makeobj.
"""

import struct
import zlib
from pathlib import Path

CELL = 192
CELLS = 8
WIDTH, HEIGHT = CELLS * CELL, CELL

TRANSPARENT = (0xE7, 0xFF, 0xFF)
BLACK = (0x00, 0x00, 0x00)
BLUE = (0x1F, 0x4E, 0x9A)
GREEN = (0x3C, 0x8C, 0x46)
GREY = (0x50, 0x50, 0x50)
RED = (0xDC, 0x32, 0x28)
WHITE = (0xFF, 0xFF, 0xFF)
YELLOW = (0xF2, 0xC0, 0x2E)

LETTERS = {
    "M": ["X...X", "XX.XX", "X.X.X", "X.X.X", "X...X", "X...X", "X...X"],
    "S": [".XXXX", "X....", "X....", ".XXX.", "....X", "....X", "XXXX."],
}


def draw():
    px = [[TRANSPARENT] * WIDTH for _ in range(HEIGHT)]

    def rect(cell, x0, y0, x1, y1, colour):
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[y][cell * CELL + x] = colour

    # the cursor
    rect(0, 15, 8, 17, 24, BLACK)
    rect(0, 8, 15, 24, 17, BLACK)

    # the tool icons: a letter for the size, and an envelope for mail
    for cell, letter, mail in ((1, "M", True), (2, "M", False), (3, "S", True), (4, "S", False)):
        rect(cell, 2, 2, 30, 30, BLUE)
        for row, line in enumerate(LETTERS[letter]):
            for col, mark in enumerate(line):
                if mark == "X":
                    rect(cell, 5 + 2 * col, 5 + 2 * row, 7 + 2 * col, 7 + 2 * row, WHITE)
        if mail:
            rect(cell, 16, 19, 28, 28, YELLOW)
            for i in range(6):
                rect(cell, 16 + i, 19 + i, 17 + i, 20 + i, BLACK)
                rect(cell, 27 - i, 19 + i, 28 - i, 20 + i, BLACK)

    # the toolbar button: the roads of a block on green land
    rect(5, 2, 2, 30, 30, GREEN)
    for x in (2, 15, 28):
        rect(5, x, 2, x + 2, 30, GREY)
    for y in (2, 8, 15, 22, 28):
        rect(5, 2, y, 30, y + 2, GREY)

    # the marker: a striped post in the middle of the tile, which is at (96,144) on flat
    # land. It is upright, so that it also looks right on a slope
    rect(6, 86, 70, 106, 148, BLACK)
    for stripe in range(6):
        top = 73 + 12 * stripe
        rect(6, 89, top, 103, top + 12, WHITE if stripe % 2 else RED)

    # the stop tool: a round sign with an H on a pole
    rect(7, 2, 2, 30, 30, BLUE)
    rect(7, 15, 20, 17, 29, GREY)
    for y in range(4, 22):
        for x in range(7, 25):
            if (2 * x - 31) ** 2 + (2 * y - 25) ** 2 <= 17 ** 2:
                rect(7, x, y, x + 1, y + 1, YELLOW)
    rect(7, 12, 8, 14, 18, GREEN)
    rect(7, 18, 8, 20, 18, GREEN)
    rect(7, 14, 12, 18, 14, GREEN)
    return px


def png_bytes(px):
    raw = b"".join(b"\x00" + bytes(c for rgb in row for c in rgb) for row in px)

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    header = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)  # 8-bit RGB
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    Path(__file__).with_name("grids.png").write_bytes(png_bytes(draw()))
