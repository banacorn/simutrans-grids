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
- **Turned blocks:** a click with Shift builds the block turned by 90 degrees, with x and y swapped. Its roads are x = 0, 3, 6, 9, 12 and y = 0, 6, 12, and its slots are 2×5 tiles. The stops stay in the same places.

## Joining the stops

The 4 stops are joined with a chain of touching stops, the same way as by hand. A new stop that touches a station (diagonally counts) becomes part of it, and removing the stops in between does not split the station.

1. Lay the roads.
2. Build the 4 stops and the 13 temporary stops as one chain, each new stop touching the one before it or another stop already in the chain. The temporary ones are the cheapest road stop that there is, such as a loading bay.
3. Remove the 13 temporary stops.

Stops can't be built on junctions, so the chain passes them diagonally.

The game's merge tool is not used: it only joins stops closer than `allow_merge_distant_halt`, which is 2, and these stops are 6 tiles apart.

## Slopes

Every stop, junction and corner needs a flat tile, 19 in a block. They can have different heights, and the road tiles between them are ramps of one level each. So two flat tiles with 2 road tiles between them can differ by 2 levels.

The tool keeps the natural land wherever a road can use it, and otherwise changes the road tiles as little as the ramps allow. It never changes the building land. Where that is higher or lower than the road, there is a cliff.

Temporary stops need flat tiles too, but they stand where the ramps go. They join across cliffs, so they first stand on steps: 7 pairs of flat tiles, each pair at its own height with its own piece of road. The tile (4, 6) has no stop and only gives the stop on (5, 6) a road.

1. Shape the land, with steps in place of the ramps between the stops.
2. Lay the roads. The road of a step is not connected to the others yet.
3. Build the chain of stops and remove the temporary ones, as above.
4. Remove the road of each step, turn the steps into ramps, and lay the roads again.

A pair that is flat in the end anyway needs no step. On flat land there are none.

The game does not reshape the edge of the map or a tile with a road. Those tiles stay as they are, and the other heights are chosen to fit them.

There is one exception. A block and a turned one can share a road that has a junction every 3 tiles for one of them, but only every 6 for the other. If the road that is there slopes where the new block needs a junction, the tool takes the road off between the two junctions around that place, reshapes the 5 tiles between them, and lays the road again. Nothing else of the other block changes.

The tool checks all of this first. It changes nothing and says why if:

- the ramps would leave a cliff of more than 4 levels, which the game does not allow,
- a fixed tile is sloped where the block needs a flat tile, is too steep for a ramp, or is in the way of a step,
- two fixed tiles are too far apart in height for the ramps between them,
- a shared road has to change, but a vehicle other than a city car is on it, it is at the edge of the map or belongs to another company, or something else is on it or joins it there,
- a road tile would change to the height of water that touches it, or lower,
- there is another company's road, a side road, a sign, an overhead line, a crossing with another way or a better stop of yours where a stop goes,
- a road tile would come too close to a bridge or tunnel by changing its height,
- every road of the block is blocked (see Gaps),
- another station touches the tiles where the stops go, so that a new stop could join that one,
- the road chosen in the road tool is not one that can be built on the ground now,
- the land has to change, and the player does not have enough money for that and for the roads and stops. The message says about what the block costs.

## Gaps

A road cannot go through a town hall. If a tile between two junctions is blocked, the tool leaves out that whole edge with its stops, so the slots on its two sides become one larger slot and no road ends halfway. If a junction is blocked, all edges that meet there are left out. The tool never removes what is in the way, and it never builds a detour. Roads that are there already stay.

A tile is blocked if there is water on it, if a bridge or tunnel is too close above or below it, or if there is anything on it that the tool does not know to be harmless. Trees, stones, people, cars, signs and roads are harmless. So is a crossing with another way, or your own stop, on a tile that the road already goes straight through.

The tool never builds more than one station in a block. If a gap in the middle breaks the chain of stops into pieces, the tool builds only the piece with the most stops, and only the temporary stops that it needs. The stop tool can add the others.

## Adding missing stops

A gap and a detour leave slots of other shapes, which the four stops do not cover. The stop tool has a button of its own. A click adds stops to the block until they cover all land inside its outer roads, as far as that is possible. It works with the roads that are there, also those that the player built.

- The stops that are there stay. New ones are of the same kind, or medium ones with mail if the block has none.
- A stop needs a flat, straight piece of road inside the outer roads. The tool takes the place that covers the most open land first, and goes on until no place covers any more.
- Every new stop joins the station of the block. The tool looks for the cheapest chain of temporary pieces that touch each other: station buildings on free land, and stops on flat, straight roads. A building costs about as much as three stops, so the chain often goes around by road. For the pieces on roads it takes the cheapest road stop that there is, such as a loading bay. The chains of one click share their pieces: each one can start at any piece that is there already, and the stop that is the cheapest to join comes next. The tool removes all pieces at the end. In years without such a building, the chain has only stops on roads.
- If no chain can reach a place, for example because it would have to cross a road on a slope, no stop is built there. So the block still has only one station.
- If the block has two different stations already, or one that you may not use because it belongs to another company, the tool refuses it and changes nothing.
- On uneven land, a tile next to a road can change its height or slope when the temporary building on it is removed.

## Preview

A click with Ctrl, or with Command on a Mac, builds nothing. It shows about what the block costs in the news line at the bottom of the screen, and puts red and white posts on all tiles where its roads go. With Shift as well, it shows the turned block. If the block cannot be built, a window says why. The player's money does not matter for this.

- The price counts every slope change, road, stop, tree and stone. Scripts cannot read the price of removing a stop or a stone, so those use the prices of pak192.comic.
- The posts go away at the next click with the tool, or when another tool is chosen.

## All or nothing

The tool builds a whole block, apart from its gaps, or changes nothing.

1. Make sure that enough script operations are saved up. The game pauses a script when it has used up its operations, but it gives more to the selected tool between two clicks. So there is usually nothing to wait for, and the block is there at once.
2. Plan the block: choose the heights, list the slope changes and the pieces of road, and check everything above.
3. Build the block. The saved operations are enough for the plan and for this, so the game does not pause the script after step 1, and nothing can change in between.

If the game did pause the script, or too few operations are left for step 3, the tool saves up as many as possible and plans again. If the second try does not work either, the tool says why, or that the block is too much to build in one go, and changes nothing. While the tool plans or waits, choosing another tool stops it, and nothing has changed yet.

The game can still refuse a part of the block for a reason that the tool does not check. Then the tool stops with the game's message, and the block is not finished.
