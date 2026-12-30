#!/usr/bin/env python3
"""Draw icons/grids.png: placeholder icons for the grid tools.

The PNG is a strip of nine 192x192 cells, the size of a tile in pak192.comic.
makeobj reads them as grids.0.0 to grids.0.8. An icon is the top left 32x32 pixels
of its cell:

  0    the map cursor, a crosshair
  1    the icon of the grid tool and the Grids toolbar button: the roads of a block
  2    the marker that the preview puts on a tile of the map, a post
  3    the icon of the stop tool: a bus stop sign
  4    the icon of the train station tool: two tracks with a platform between them
  5    the icon of the border post tool: a block with posts on two sides
  6    the icon of the tool that removes border posts: posts around a city with a red cross over them
  7    the icon of the bus line tool: a loop of road with four stops on it
  8    the icon of the station upgrade tool: a platform beside a track, with an arrow up

Uses only the standard library. Pixels in 0xE7FFFF are transparent to makeobj.
"""

import struct
import zlib
from pathlib import Path

CELL = 192
CELLS = 9
WIDTH, HEIGHT = CELLS * CELL, CELL

TRANSPARENT = (0xE7, 0xFF, 0xFF)
BLACK = (0x00, 0x00, 0x00)
BLUE = (0x1F, 0x4E, 0x9A)
GREEN = (0x3C, 0x8C, 0x46)
GREY = (0x50, 0x50, 0x50)
RED = (0xDC, 0x32, 0x28)
WHITE = (0xFF, 0xFF, 0xFF)
YELLOW = (0xF2, 0xC0, 0x2E)


def draw():
    px = [[TRANSPARENT] * WIDTH for _ in range(HEIGHT)]

    def rect(cell, x0, y0, x1, y1, colour):
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[y][cell * CELL + x] = colour

    # the cursor
    rect(0, 15, 8, 17, 24, BLACK)
    rect(0, 8, 15, 24, 17, BLACK)

    # the grid tool and the toolbar button: the roads of a block on green land
    rect(1, 2, 2, 30, 30, GREEN)
    for x in (2, 15, 28):
        rect(1, x, 2, x + 2, 30, GREY)
    for y in (2, 8, 15, 22, 28):
        rect(1, 2, y, 30, y + 2, GREY)

    # the marker: a striped post in the middle of the tile, which is at (96,144) on flat
    # land. It is upright, so that it also looks right on a slope
    rect(2, 86, 70, 106, 148, BLACK)
    for stripe in range(6):
        top = 73 + 12 * stripe
        rect(2, 89, top, 103, top + 12, WHITE if stripe % 2 else RED)

    # the stop tool: a round sign with an H on a pole
    rect(3, 2, 2, 30, 30, BLUE)
    rect(3, 15, 20, 17, 29, GREY)
    for y in range(4, 22):
        for x in range(7, 25):
            if (2 * x - 31) ** 2 + (2 * y - 25) ** 2 <= 17 ** 2:
                rect(3, x, y, x + 1, y + 1, YELLOW)
    rect(3, 12, 8, 14, 18, GREEN)
    rect(3, 18, 8, 20, 18, GREEN)
    rect(3, 14, 12, 18, 14, GREEN)

    # the train station tool: two tracks with a platform between them
    rect(4, 2, 2, 30, 30, BLUE)
    for x in (5, 22):
        rect(4, x, 2, x + 2, 30, GREY)
        rect(4, x + 4, 2, x + 6, 30, GREY)
        for y in range(4, 30, 5):
            rect(4, x - 1, y, x + 7, y + 1, BLACK)
    rect(4, 13, 4, 19, 28, YELLOW)

    # the border post tool: the roads of a block with posts above and to the right
    rect(5, 2, 2, 30, 30, GREEN)
    for x in (3, 11, 19):
        rect(5, x, 11, x + 2, 29, GREY)
    for y in (11, 19, 27):
        rect(5, 3, y, 21, y + 2, GREY)
    for x, y in ((4, 3), (11, 3), (18, 3), (25, 3), (25, 10), (25, 17), (25, 24)):
        rect(5, x, y, x + 3, y + 5, WHITE)
        rect(5, x, y + 1, x + 3, y + 3, RED)

    # the tool that removes border posts: posts around a grey city, with a cross over them
    rect(6, 2, 2, 30, 30, GREEN)
    rect(6, 11, 11, 21, 21, GREY)
    for x in (4, 11, 18, 25):
        for y in (3, 10, 17, 24):
            if x in (4, 25) or y in (3, 24):
                rect(6, x, y, x + 3, y + 5, WHITE)
                rect(6, x, y + 1, x + 3, y + 3, RED)
    for i in range(3, 27):
        rect(6, i, i, i + 3, i + 3, RED)
        rect(6, i, 29 - i, i + 3, 32 - i, RED)

    # the bus line tool: a loop of road with a stop at each corner
    rect(7, 2, 2, 30, 30, GREEN)
    rect(7, 6, 6, 26, 26, GREY)
    rect(7, 10, 10, 22, 22, GREEN)
    for x in (4, 20):
        for y in (4, 20):
            rect(7, x, y, x + 8, y + 8, BLACK)
            rect(7, x + 1, y + 1, x + 7, y + 7, YELLOW)

    # the station upgrade tool: a track and a platform, with an arrow up beside them
    rect(8, 2, 2, 30, 30, BLUE)
    rect(8, 4, 2, 6, 30, GREY)
    rect(8, 8, 2, 10, 30, GREY)
    for y in range(4, 30, 5):
        rect(8, 3, y, 11, y + 1, BLACK)
    rect(8, 12, 4, 16, 28, YELLOW)
    for i in range(6):
        rect(8, 22 - i, 6 + i, 24 + i, 7 + i, WHITE)
    rect(8, 21, 12, 25, 26, WHITE)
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
