# Grids

## The problem

I like to control how my cities grow. I start a map with cities that have almost no population, usually just the town hall and one or two houses. Then I lay a grid over the land myself: road blocks snapped to fixed coordinates, so that the blocks fit together.

Each block is about 13×13 tiles. It has 4 bus stops, which I merge into one station.

Doing all of this by hand is tedious:

- **Laying the grid.** Every road and every stop is placed one at a time, and each block must line up with the grid.
- **Slopes under the bus stops.** Roads can follow the slopes, but a bus stop needs a flat tile. On hilly land every stop tile has to be flattened first.
- **Merging the stops.** Joining the 4 stops of a block into one station is the worst part, especially when there are slopes.

## The grid itself

A block is 13×13 tiles, counted from (0, 0) at its top left corner. `#` is road, `S` is a bus stop, `+` is a temporary stop on a road tile, and `.` is land for buildings.

```
   0123456789012
 0 #############
 1 #.....#.....#
 2 #.....#.....#
 3 ###S++#++S###
 4 #.....+.....#
 5 #.....+.....#
 6 #####+#######
 7 #.....+.....#
 8 #.....+.....#
 9 ###S++#++S###
10 #.....#.....#
11 #.....#.....#
12 #############
```

- **Roads:** x = 0, 6, 12 and y = 0, 3, 6, 9, 12.
- **Building land:** 8 slots of 5×2 tiles, 80 tiles in total.
- **Stops:** (3, 3), (9, 3), (3, 9) and (9, 9). Each stop covers 5×5 tiles, so together they cover every slot, with no overlap.
- **Spacing:** neighbouring blocks share their outer road, so the grid repeats every 12 tiles.
- **Snap point:** the grid starts at map coordinate (0, 0). Clicking a tile inside a block builds that whole block.

## Joining the stops

The 4 stops are joined with a chain of touching stops, the same way as by hand. A new stop that touches a station (diagonally counts) becomes part of it, and removing the stops in between does not split the station.

1. Lay the roads.
2. Build the 4 stops and the 13 temporary stops as one chain, each new stop touching the one before it or another stop already in the chain.
3. Remove the 13 temporary stops.

Stops can't be built on junctions, so the chain passes them diagonally.

The game's merge tool is not used: it only joins stops closer than `allow_merge_distant_halt`, which is 2, and these stops are 6 tiles apart.

## First version

The first version assumes that the land is empty and flat, apart from the roads shared with neighbouring blocks. It does not check for or handle slopes, town halls or other obstacles.
