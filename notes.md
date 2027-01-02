# Notes

What we learned while making the grid tools work on slopes, and then making them fast. [grids.md](grids.md) says how a block is designed. This file says how the game behaves, what we measured, what we decided against, and what is still open.

File names and line numbers are from the source of Simutrans 125.0.1, in `build/simutrans-src/src/`. "Tried" means that we saw it in the game built by `make test`, not only in the source.

## How the game behaves

### Stops and stations

- A bus stop needs a flat tile whose road goes in at least one direction and is not a junction (`tool_station_aux`, `simutrans/tool/simtool.cc:5115`).
- A new stop joins a station that touches it, diagonally too. Heights do not matter, so stops join across cliffs (`suche_nahe_haltestelle`, `simtool.cc:269`). Tried, with stops 4 levels apart.
- A new stop looks for a station that the player can use: first on its own tile at any height, then along its road, and then at all 8 neighbours. A station that happens to be next to a stop can therefore take it.
- Removing the stops in between does not split a station.
- The merge tool only joins stops closer than `allow_merge_distant_halt`, which is 2 (`simtool.cc:7588`).
- A stop can replace another one only if it has a higher capacity (`simtool.cc:5285`). A player who holds Ctrl can also build a smaller one.

### Changing the land

- `command_x.set_slope` changes one tile. On a tile without a way or powerline, `all_up_slope` makes it flat and one level higher. `all_down_slope` makes a sloped tile flat at its own height, and a flat one lower. Any other slope keeps the height of the tile.
- On a tile where a single way or powerline ends, both can tilt the tile around that end instead (`simtool.cc:1303`). The grid tool does not reshape tiles with a road.
- It refuses (`tool_set_slope_work`, `simtool.cc:1226`):
  - a tile with a road straight through it, a junction, a building, a depot or a label,
  - a tile at the edge of the map, also for the public player,
  - a tile that would be more than 4 levels from a tile to the north, east, south or west,
  - a player without the money.
- A flat tile at the height of the water becomes water.
- `can_set_slope` checks one change against the land as it is now. It cannot check a list of changes.
- A slope is a number with the height of each corner as a digit in base 3: south-west, south-east, north-east, north-west, lowest digit first.

### Roads

- A road can climb 1 level per tile. Only roads made for it can climb 2.
- `build_road` has a `terraform` parameter, but it cannot connect two flat tiles at different heights, and it does not flatten the tiles for the stops.
- The road from `way_desc_x.get_default_way_desc` is the one last built with the normal road tool, not the one that is only chosen there (`simtool.cc:3014`). It can be an elevated road. Without one, or if that one is not available any more, the game takes another available road on the ground (`simtool.cc:2609`).
- `desc.is_available(world.get_time())` is wrong in a game without a timeline. Look in the lists of available stops and roads instead. Our first version with that check planned the same block forever.

### Removing things

- `tool_remover` removes one thing per call: first a label, then a city car, a powerline and a sign, and only then the stop (`simtool.cc:504`). So with a car on the tile, one call leaves the stop there.

### Money

- Of the commands that the tool uses, only `set_slope` checks whether the player has the money. Roads, stops and removals go into debt.
- The prices of slope changes and of removing stops and trees come from the settings in the savegame, not from the pakset's current ones. Roads and stones have a price of their own in the pakset, and so can stops. A slope change costs 25,000 credits in a new pak192.comic game, but 2,000 on the test maps.
- Scripts cannot read the price of removing a stop or a stone, nor whether the game is in freeplay. They can read the price of removing a tree, with `tree_desc_x.get_price()`. The most that a block can cost (`block_cost`) counts a fixed price for clearing a tile. The estimate (`estimate_cost`) counts each tree and stone.

### Towns

- The rules for houses look for a road next to the tile. They do not compare heights, so houses also grow next to a cliff (`bewerte_loc`, `simutrans/world/simcity.cc:185`).
- Houses can stand on slopes. A building of several tiles needs them all to reach the same height, so uneven land gets fewer large buildings.
- A town does not build at the edge of the map.
- A town builds houses and streets only inside its limits, which are 2 tiles wider on each side than its buildings, or 1 tile if it has few buildings for its size (`recalc_city_size`, `simcity.cc:689`).
- Attractions and monuments can be farther out. The town looks for the nearest free place that touches a road, up to half the width and height of its limits and 10 tiles more from its town hall (`check_bau_spezial`, `simcity.cc:2366`). Its limits then grow to include the new building, and houses follow. Tried: with only a ring of border posts, a town that grew by 6,000 people built a church beside the road outside, and then houses. With posts on both sides of the road too, it stayed inside.
- A marker does not stop a town. A town asks for each object on a tile whether it can be removed without a player, and only few kinds say no, such as a power line (`obj_t::check_owner`, `simutrans/obj/simobj.cc:129`). Tried: with markers on a ring of uneven land, a town built houses on them and spread outside. A way of any kind stops it.
- Border posts are a way of the type of tracks, with the system type 255. `build_way` lays them between two tiles or more, not on a single one, and not across a road. Tried.
- A station building that extends a station can stand on a slope and joins a station that it touches, also diagonally. When it is removed, the game works out the land from the corners of the grid, so a tile next to a reshaped road can come back lower or sloped. Tried. In pak192.comic the first ones are from 1887.

## How the game runs scripts

- The game counts every script instruction as an operation. A script can read the count with `get_ops_total()` and what it has left with `get_ops_remaining()`.
- A call into the game, such as `build_road`, counts as a few operations, however long it takes.
- A script that has none left is paused until the next step. Each time the game continues a script that has fewer than 40,000 left, it adds 10,000 (`squirrel/sq_extensions.cc:64`, `simutrans/script/script.cc:402`).
- There are about 5 steps per second at normal speed, so a script gets about 50,000 operations per second. A step takes 3,200 ms divided by the speed of the game, which is normally 16.
- So a script can save up almost 50,000: sleep until it is just below 40,000, then sleep once more. `wait_for_operations` does this.
- While a tool is selected, the game calls its `step()` in every step, also if the script does not have one (`simutrans/tool/simtool-scripted.cc:177`). That adds operations in the same way. So a click normally starts with at least 40,000 saved up.
- What a tool's script keeps in global variables is still there at the next click, as long as `restart` is not set in its `description.tab`. `prepare_grid` relies on this.
- A tool continues only while it is selected (`simutrans/world/simworld.cc:3354`).
- A tool with `type=two_click` can work with one click too, if `is_valid_pos` returns 1. Then the game calls `do_work` instead of `work`. The grid tools use this because only such tools have `mark_tile`, which puts image 2 of their icon on a tile.
- The game removes these markers at the next click, and after a click for which the script was paused. It calls the script's `init` then, and also when the player chooses another tool. Markers made in `init` would stay on the map in that case, so `step` puts them back (`simutrans/tool/simtool-scripted.cc:273`). Tried.
- `include` cannot be paused, and neither can a function that the game calls back, such as the one given to `sort`, `filter` or `acall`. They fail with "script took too long". Call `sleep()` before `include`, and keep such functions short.
- When the game loads a tool's `tool.nut`, it gives the script 100,000 operations for that (`simutrans/script/script.h:38`). They are not there for the clicks, which run in a thread with a count of its own (`simutrans/script/script.cc:121`). An `include` in a script that already runs, as in the tests, gets nothing extra.
- In a network game every command pauses the script, so a block cannot be built in one go there.

## Measurements

The early measurements of grid blocks below are from before the `split-stops` branch, when the grid tool also built the stops and joined them. It does less now.

The tool needs about 34,000 operations for a block on hills, down from about 226,000 before the `speedup` branch. The block is there 4 to 9 ms after the click, where it took about 3.5 seconds. The milliseconds are from a copy of the game without graphics, changed to select the tool and click, not from the Steam game. That change of the game is not in the repository. Operations are counted exactly: the same scenario gives the same numbers every time.

These are from the hills scenario on 2026-12-16, before at commit 31a6815 and after at 1a88fd7:

| Block | Before | After |
|---|---|---|
| (0,0), the first click | 226,050 | 54,174 |
| (12,0) | 227,388 | 34,438 |
| (24,0) | 215,713 | 30,935 |
| (0,12) | 218,038 | 33,444 |
| (12,12) | 207,360 | 31,409 |
| (24,12) | 237,883 | 34,292 |
| (0,24) | 215,103 | 32,644 |
| (12,24) | 238,581 | 34,870 |
| (24,24) | 247,476 | 36,953 |

The first click after choosing the tool also works out the grid (`prepare_grid`, 19,620 operations). Then fewer than 40,000 are left, and the tool waits until the game has added 10,000 once or twice. With 40,000 or more at the click, this wait takes one or two steps, up to about 0.4 seconds. A click right after choosing the tool can start with fewer, and then it waits longer. A second try, if the block needs one, comes on top. In the changed game it waited once: 49,905 operations at the click, 30,283 after `prepare_grid`.

Where the operations of one block go, as averages of the 9 blocks:

| Part | Functions | Operations |
|---|---|---|
| Choose the stop and the road | `pick_stop`, `default_road`, `is_available` | 231 |
| Read the block and look for obstacles | `read_block` | 12,167 |
| Limits from the fixed tiles | `fixed_limits` | 1,050 |
| Choose the heights | `choose_heights`, `limit_ramps` twice | 7,876 |
| Find the changes, check water and bridges | `find_changes` | 3,429 |
| Order the slope changes | `order_changes`, twice | 3,655 |
| Price and road pieces | `block_cost`, `cut_roads` | 857 |
| Build the block | `build_block` | 4,419 |

On 60 random maps with hills, holes, roads, bridges, railways and another company (540 blocks), the old and the new tool gave the same messages, land, roads, stops and costs. Of the 194 blocks that were built, 3 did not fit into the saved operations at the first try. With the second try they took up to 86,144 operations.

On a hilly map of 100x100 tiles with one town hall, the tool built 60 of the 64 blocks, each with its four stops in one station. The town hall stood where the other four meet. With the town hall inside a building slot, those four could be built too. That was before the tool left gaps. A block cost between about 28,000 and 160,000 credits, at 2,000 for each slope change.

A block that has to change a road that it shares with a turned block takes a little more. With every second block of the hills scenario turned, the 18 blocks of both patterns took up to 38,648 operations, and none of them needed a pause.

The stop tool used up to about 47,000 operations for the blocks of the benchmark before the split, with the building. So it first saves up almost 50,000, if fewer than 49,000 are left. A click normally starts with at least 40,000, and then this takes one step of the game, about 0.2 seconds. If the game paused the tool before it builds, or too few operations are left to build, it saves up and plans a second time. If that does not work either, it refuses the click.

`make benchmark` also measures the roads-only grid tool. `benchmark/grid-results.txt` records nine flat blocks and nine built on the same hills as `tests/hills`. Each map starts with a fresh tool, so (0,0) includes grid preparation. Subsequent clicks share roads with earlier blocks. Every block must end with 89 road tiles. The hills test separately checks the exact land, preview and cost.

The `grid-speedup` branch cut the operations of a grid click by 44.8% on average, with the same credits for every block. Averages over the blocks of `benchmark/grid-results.txt`:

| Blocks | Operations before | Operations after | Change |
|---|---|---|---|
| Flat, 9 | 18,610 | 8,101 | −56.5% |
| Hills, 9 | 28,561 | 17,935 | −37.2% |
| All 18 | 23,585 | 13,018 | −44.8% |

`make benchmark` measured a click of the stop tool on 18 blocks then, and on 27 now. It gives the same numbers every time. `benchmark/results.txt` has every block, and this is the summary from 2026-12-17: before the `stop-speedup` branch, after it, and after the `stop-credits` branch:

| Blocks | Credits, average | Credits, most | Operations, average | Operations, most |
|---|---|---|---|---|
| 4 on flat land, before | 41,000 | 54,000 | 126,794 | 138,012 |
| after `stop-speedup` | 31,000 | 42,000 | 34,457 | 39,795 |
| after `stop-credits` | 16,600 | 20,800 | 32,021 | 36,080 |
| 5 with houses in the way, before | 37,200 | 59,000 | 118,478 | 128,306 |
| after `stop-speedup` | 32,000 | 45,000 | 35,019 | 43,161 |
| after `stop-credits` | 18,480 | 28,200 | 32,842 | 37,363 |
| 9 on hills, before | 44,667 | 58,000 | 115,523 | 125,108 |
| after `stop-speedup` | 40,667 | 58,000 | 36,288 | 39,983 |
| after `stop-credits` | 29,556 | 51,200 | 34,777 | 40,598 |

The old and the new stop tool were also compared on 144 random blocks with houses, railways, ponds, power lines, roads of another company and hills. They read every block the same, and every chain had as many pieces as before. After each click the block had one station. In 141 blocks the stops were as many as before and covered as much land. In the other 3, one stop fewer covered the same land. The new tool took 37,020 operations on average and 45,842 at most.

A temporary piece on a road costs 1,200 credits with its removal, and one on land 4,000. The cheapest possible way to join the same stops was worked out outside the game: it costs 21,644 on average over the 18 blocks, and the tool takes 23,600.

Since the `split-stops` branch, the grid tool builds no stops. So 4 of the 5 blocks with houses start without any, and cost more than in this table.

Compare the stops built and the tiles not covered too: a click that builds fewer stops is cheaper, but not better.

The `cheaper-stops` branch made the 18 blocks cost **22,022 credits and 17,599 operations** per click on average, down from 23,444 credits and 41,934 operations (−6.1% and −58.0%). The most operations went from 80,222 to 23,004. All 18 blocks build the same stops and leave the same tiles uncovered as before. The credits fall because `join_stops` compares up to three trees by their price with removals, and keeps the cheapest. The minimum for these blocks is 21,956 credits on average. The tool misses it only on flat land with 3 stops missing, where `test_cost` in `tests/stops` expects 19,800 credits and a tree that crosses the block first would cost 18,600.

A second `cheaper-stops` branch, from 2027-01-01, made the 18 blocks cost **16,238 credits and 15,292 operations** per click on average, down from 20,467 credits and 18,234 operations. `make benchmark` now also measures 9 blocks with train tracks. All 27 blocks build the same stops and leave the same tiles uncovered as before, and `benchmark/results.txt` has every block.

| Blocks | Credits before | Credits after | Change | Operations before | Operations after | Change |
|---|---|---|---|---|---|---|
| 4 on flat land | 14,150 | 12,250 | −13.4% | 14,877 | 10,928 | −26.5% |
| 5 with houses in the way | 21,040 | 16,288 | −22.6% | 19,945 | 18,024 | −9.6% |
| 9 on hills | 22,956 | 17,982 | −21.7% | 18,775 | 15,713 | −16.3% |
| 9 with tracks | 20,711 | 12,062 | −41.8% | 23,734 | 17,411 | −26.6% |
| All 27 | 20,548 | 14,846 | −27.8% | 20,067 | 15,998 | −20.3% |

Most of the saved credits come from a raised quay wall (`kaimauer1`, from 1900). It costs 5 credits a tile, and the game counts it as an elevated way, so a landing stage can stand on it over land, tracks and junctions. Such a piece costs 1,520 credits with its removal, against 4,000 for a building on land and 11,600 for a piece on the elevated track that crossed tracks before. The operations fall because the stops of 3 or 4 quarters meet in the middle of the block without a search if they can, the stations come from the lists of the game, and the outer roads are read only if a stop needs them. Three blocks with houses take up to 2,100 operations more than before.

The old and the new tool were also compared on three sets of random blocks. In all but one of the 1,264 blocks they built the same stops, and in that one the new tool built 4 in place of 2.

| Random blocks | Credits before | Credits after | Operations before | Operations after | Most before | Most after |
|---|---|---|---|---|---|---|
| 432 with houses, tracks and hills | 19,097 | 15,336 | 20,986 | 20,267 | 32,591 | 42,293 |
| 432 more, about half with elevated ways over them | 19,794 | 16,053 | 21,489 | 22,213 | 31,950 | 59,723 |
| 399 with tracks, signals and elevated ways | 23,201 | 17,721 | 27,893 | 23,943 | 38,596 | 99,621 |

20 of these blocks cost more credits than before. Below elevated ways, the tool may have to plan again without the raised pieces that have no room, so a few clicks take many more operations than before. If two raised pieces need the same free tile beside them, only one of them gets a way. If that costs stops, the tool plans once more without the other piece. The scripts for these blocks are not in the repository.

The `cheaper-station` branch made a click of the train station tool cost **103,383 credits and 7,688 operations** on average, down from 135,279 credits and 52,732 operations. `make benchmark` measures it on 36 blocks, 9 of each kind, and `benchmark/station-results.txt` has every block. A slope change costs 2,000 credits on this map.

| Blocks | Credits before | Credits after | Change | Operations before | Operations after | Change |
|---|---|---|---|---|---|---|
| Flat | 18,094 | 18,094 | 0.0% | 39,248 | 4,706 | −88.0% |
| Hills | 134,511 | 130,511 | −3.0% | 44,859 | 8,660 | −80.7% |
| Hills, turned | 175,478 | 136,733 | −22.1% | 51,840 | 8,800 | −83.0% |
| Rough land | 213,033 | 128,194 | −39.8% | 74,982 | 8,588 | −88.5% |
| All 36 | 135,279 | 103,383 | −23.6% | 52,732 | 7,688 | −85.4% |

All of the saved credits come from the height of the station. Neighbouring stations share track ends, so another height of one station also changes the price of the next: one block on the hills costs 18,000 credits more than before. The operations do not count the layouts, which `step()` works out when the tool is chosen, about 25,600 for both. A click that comes first pays about 12,800 for its own.

The tool was also compared with a search through all heights on 120 rounds of random land. It built 428 stations and refused 276 blocks, always with the fewest ends left out and the fewest slope changes, and at the price that it had worked out. The script for that is not in the repository.

The `cheaper-block-posts` branch made a click of the border post tool of a block cost **16,528 credits and 17,859 operations** on average, down from 17,861 credits and 63,664 operations. `make benchmark` measures it on 12 clicks, 4 on each kind of land, and `benchmark/post-results.txt` has every click. A slope change costs 2,000 credits on this map.

| Clicks | Credits before | Credits after | Change | Operations before | Operations after | Change |
|---|---|---|---|---|---|---|
| Flat | 28 | 28 | 0.0% | 22,886 | 7,814 | −65.9% |
| Hills | 13,526 | 13,526 | 0.0% | 55,188 | 14,637 | −73.5% |
| Rough land | 40,029 | 36,029 | −10.0% | 112,918 | 31,126 | −72.4% |
| All 12 | 17,861 | 16,528 | −7.5% | 63,664 | 17,859 | −71.9% |

The credits fall because the tool starts with the tiles that need only one change of the land. On 18 random maps with 144 clicks, it changed no more tiles than those on which no posts could lead to a neighbour, but for one click. So fewer changes are possible only if the tool also changes tiles that get no posts: moving a corner of the land costs 10,000 credits in place of 25,000 in a new game, but it changes four tiles, also some on the roads or outside the ring.

On 360 rings on random broken land, with cliffs, railways, elevated tracks and markers of another player, 2,599 tiles stayed open in place of 2,743, for 19% less. In 140 of them fewer tiles stayed open than before, and in 31 more. The scripts for these maps are not in the repository.

The `cheaper-post-removal` branch made a click of the tool that removes border posts cost **6,606 operations** on average, down from 16,709, with the same credits and the same posts removed. `make benchmark` measures it on 6 clicks, 2 on each kind of land, and `benchmark/post-results.txt` has every click.

| Clicks | Credits before | Credits after | Operations before | Operations after | Change |
|---|---|---|---|---|---|
| Flat, remove from an area | 30 | 30 | 20,211 | 6,291 | −68.9% |
| Flat, remove from a block | 40 | 40 | 15,900 | 7,776 | −51.1% |
| Hills, remove from an area | 23 | 23 | 15,921 | 4,936 | −69.0% |
| Hills, remove from a block | 40 | 40 | 15,932 | 7,808 | −51.0% |
| Rough, remove from an area | 24 | 24 | 16,387 | 5,047 | −69.2% |
| Rough, remove from a block | 40 | 40 | 15,900 | 7,776 | −51.1% |
| All 6 | 33 | 33 | 16,709 | 6,606 | −60.5% |

About 97% of the operations went into finding the posts, and only 225 to 378 into removing them. The tool now walks the lines of tiles with objects that move, as `find_free` does, and looks at the other objects on a tile only if there are any besides the posts. In an area, it checked the 9 tiles around each post for a block of a grid. Now it checks each block near the post once, and there are at most 4.

The `cheaper-bus-line` branch made a click of the bus line tool of a city cost **20,698 operations** on average, down from 103,025. It costs no credits, before and after. `make benchmark` measures it on 7 clicks, and `benchmark/line-results.txt` has every click.

| Clicks | Credits before | Credits after | Operations before | Operations after | Change |
|---|---|---|---|---|---|
| 2 blocks, new line | 0 | 0 | 31,447 | 3,800 | −87.9% |
| 4 blocks, new line | 0 | 0 | 59,594 | 8,270 | −86.1% |
| 9 blocks, preview | 0 | 0 | 127,645 | 17,251 | −86.5% |
| 9 blocks, new line | 0 | 0 | 127,872 | 17,394 | −86.4% |
| 9 blocks, same line again | 0 | 0 | 128,085 | 17,544 | −86.3% |
| 9 blocks, no stops in the middle | 0 | 0 | 123,727 | 16,458 | −86.7% |
| 9 blocks, one without a road to the others | 0 | 0 | 122,804 | 64,169 | −47.7% |
| All 7 | 0 | 0 | 103,025 | 20,698 | −79.9% |

Most of the savings come from the roads: the tool first tries short ways between the stops of neighbouring blocks, and followed all roads if one of these tries failed. So a city with a block that no road joins to the others still cost much more. The tool also reads the stations of a block from a few tiles in place of all 121, and tries a second loop only if the first one is not the shortest possible. On random maps with missing roads, private roads and other stops, the old and the new tool planned the same line in all 2,160 comparisons. The scripts for these maps are not in the repository.

The `cheaper-cut-off-block` branch made such a click cost **24,864 operations**, down from 64,169, so it fits into the 40,000 that the game saves up between two clicks. In that case of the benchmark, the middle block has no stops. With stops in all 9 blocks, the click takes 27,271 to 34,413 operations, depending on the block that is cut off. All 7 clicks of the benchmark cost 15,455 operations on average, down from 20,698. They cost no credits, before and after.

| Clicks | Credits before | Credits after | Operations before | Operations after | Change |
|---|---|---|---|---|---|
| 2 blocks, new line | 0 | 0 | 3,800 | 3,917 | +3.1% |
| 4 blocks, new line | 0 | 0 | 8,270 | 8,520 | +3.0% |
| 9 blocks, preview | 0 | 0 | 17,251 | 17,831 | +3.4% |
| 9 blocks, new line | 0 | 0 | 17,394 | 17,974 | +3.3% |
| 9 blocks, same line again | 0 | 0 | 17,544 | 18,124 | +3.3% |
| 9 blocks, no stops in the middle | 0 | 0 | 16,458 | 16,955 | +3.0% |
| 9 blocks, one without a road to the others | 0 | 0 | 64,169 | 24,864 | −61.3% |
| All 7 | 0 | 0 | 20,698 | 15,455 | −25.3% |

The tool now keeps the short ways that worked, and follows roads only from the blocks that they do not join to the largest group. It stops there as soon as it reaches this group. Keeping the groups makes the other clicks a little dearer. In a city with many missing roads, many short ways fail first, and a click can cost more than before. The most on random maps of 9 blocks was about 9,000 operations more. On random maps with missing roads, private roads and more stops, the old and the new tool chose the same stops in all 2,520 comparisons, 1,421 of them with blocks left out. The scripts for these maps are not in the repository.

The `cheaper-upgrades` branch made a click of the station upgrade tool cost **1,800 credits and 998 operations** on average, down from 3,857 credits and 4,757 operations. `make benchmark` measures it on 7 clicks in the year 1930, and `benchmark/upgrade-results.txt` has every click.

| Clicks | Credits before | Credits after | Change | Operations before | Operations after | Change |
|---|---|---|---|---|---|---|
| no station | 0 | 0 | 0% | 3,807 | 329 | −91.4% |
| 4 bus stops, not congested | 0 | 0 | 0% | 4,444 | 465 | −89.5% |
| 4 bus stops | 3,000 | 3,000 | 0% | 4,533 | 942 | −79.2% |
| 4 bus stops, preview | 0 | 0 | 0% | 4,634 | 1,043 | −77.5% |
| 2 bus stops and 2 freight stops, two stations | 3,000 | 3,000 | 0% | 5,064 | 1,283 | −74.7% |
| 6 platforms | 9,000 | 1,800 | −80.0% | 5,095 | 1,229 | −75.9% |
| 4 bus stops and 6 platforms | 12,000 | 4,800 | −60.0% | 5,721 | 1,697 | −70.3% |
| All 7 | 3,857 | 1,800 | −53.3% | 4,757 | 998 | −79.0% |

All of the saved credits come from platforms. Each stop now goes to the cheapest larger kind, and no longer to the one with the next higher capacity, which can cost three times as much. For the bus and freight stops of the benchmark, both are the same kind.

Most of the operations went into asking all 169 tiles of the block for a station. The tool now reads the lists of stations that the game keeps for a few tiles, as the bus line tool does. On x86, the game keeps at most 15 stations in such a list, so if one has 15 or more, the tool asks all tiles as before. It also works out the next kind once for each kind of stop, and asks for the connections of each category of goods once. The operations do not count the sorting of the goods into categories, which `step()` does once when the tool is chosen, about 900. On random stations of three players, the old and the new tool, both with the new choice of the kind, planned the same upgrades in all 400 comparisons, 73 of them with upgrades. The scripts for these are not in the repository.

## Keeping it fast

After the first click, which also works out the grid, a click is instant if two things hold: at least 40,000 operations are left when `save_operations` looks, a few operations after the click, which is normal while the tool is selected, and the planning leaves enough of them for the building. Fewer operations than now do not make such a click faster. Before building, `has_operations` reserves 300 operations for the check and setup, 80 for each road command (including removals) and 35 for each slope change. The plan lists the commands, so the reserve also covers lines split by gaps or by roads of another type.

### How it works

- **Nothing changes without a pause.** The game runs a script without doing anything else until the script pauses. So the tool saves up first, and then plans and builds in one go. What it read stays true, and no second check is needed.
- **A pause can be seen.** `get_ops_total() + get_ops_remaining()` changes only when the game adds operations (`received_operations`). It does that after every pause of a script that ran out of them. It does not after a `sleep()` with 40,000 or more left, so do not sleep between the plan and the building. Look for a pause after the check of the operations that are left (`has_operations`), not before it. The other way round, a pause between the two goes unnoticed.
- **The second try.** If there was a pause, or too few operations are left to build, the tool saves up almost 50,000 and plans again (`plan_in_one_go`, which the grid, station and stop tools share). It does not trust a refusal from a plan with a pause in it either. A refusal from the second try is returned.
- **The grid is worked out once**, in `prepare_grid` on the first click, and once more on the first click with Shift, for turned blocks. Doing it while the file loads failed in the tests with "script took too long", because the `include` there gets no operations of its own. When the game loads the tool itself, the 100,000 would be enough, and the first click would not have to pay for the grid. That is not tried, and the tests would need another way to load the tool.
- **Read the roads first.** `read_block` checks the proposed road tiles, including objects, bridges and tunnels. It checks for flat roads at one height during the scan. Only a gap that might remove the last slope or step needs a second check with `roads_are_level`. For a block that needs reshaping, `find_changes` records which sides change. Only those sides need the ring when `read_neighbours` fills in heights and water. A diagonal neighbour outside two sides can matter only at a changed corner, which marks both sides.
- **Short steps often need no propagation.** `try_simple_heights` checks the fixed points and the remaining ramps. For an isolated two-level step, the raised plan raises the lower end and the lowered plan lowers the upper end. Rounding their midpoint up keeps only the raise. If either adjustment could affect another ramp or a fixed point, or a step is larger, use the full `limit_ramps` calculation. `grid_links` lists the roads between flat tiles in an order in which one pass carries a limit from any flat tile to all the others, if the block has no gaps. Around a gap, `limit_ramps` repeats it until nothing changes. The old code went through all ramps until nothing changed.
- **Gaps are cut out of the grid.** If a road tile is blocked, `leave_gaps` takes its edges out of the `grid_*` tables, and the rest of the plan works with what is left. `use_grid(grid_whole)` puts everything back at the next plan. A block without gaps pays only for that, about 400 operations.
- **The stop tool works with many tiles at once.** The land that is not covered is one number for each row, with a bit for each tile, so `choose_stops` counts the tiles of a row with two lookups in `bit_counts`. The tiles where a piece can stand are four numbers for the whole block, with four rows in each, so `reached_roads` takes a step of a search for all tiles at once. That needs a game with 64-bit numbers in scripts, which every 64-bit build has. `scan_tiles` goes over the tiles inside the outer roads once, and over the outer roads only if those are not enough. It looks closer only at tiles with something on them.
- **Stations join at any height.** A new piece joins a station on any tile of the 8 squares around it, also one above or below. The stop tool uses this for its raised pieces, which stand on an elevated way over land, tracks and junctions. `tool_remove_way` takes the platform together with the way. Its merge tool does not help: with `allow_merge_distant_halt=2` it only joins stations that touch.
- **The station tool prices all heights in one pass.** `read_heights` and `read_ends` count the flat and the sloped tiles at each height. In `score_heights`, the slope changes for one height follow from those for the height below it, so no height looks at the tiles again.
- **The station tool orders slope changes only at cliffs.** All track tiles go to one height. If no tile is more than 4 levels from a tile next to it or from that height, any order works, and `change_station_land` levels the tiles straight from the plan. Otherwise `order_changes` looks for an order.
- **The plan knows the height of every tile**, so `build_block` does not look up the ground.

### What has to stay

- **The result.** Every block gets the same heights and roads, at the same cost, and is refused with the same message. If several messages apply, the first one in the present order wins.
- **No pause between reading the land and building.** Without that, a change on the map can leave half a block.
- **`harmless_objects`.** Everything that is not listed there is in the way, except for the roads, crossings and stops that `find_obstacle` allows. Do not turn it into a list of what is in the way.
- **The names that the tests use.** `tests/whole_block/scenario.nut` replaces `plan_block(player, ox, oy, road)`, `build_block(player, plan)` and `default_road()`, sets `change_count` in the plan, and calls `wait_for_operations()`.

### What costs operations

Measured by running each 100 times in a loop:

| Code | Operations |
|---|---|
| `square.get_ground_tile()` | 9 |
| `square.x = i`, to move one `square_x` instead of making a new one | 2 |
| `tile.z` | 1 |
| `if (tile.is_water())` | 3 |
| `if (square.get_player_halt(player))` | 4 |
| `foreach` over the objects of an empty tile | 2 |
| `local x = list[0]`, with a number in the code | 2 |
| `if (a > b)` | 1 |
| `if (x)` | 1 |
| `if (!x)` | 3 |
| five times `if (square.get_tile_at_height(z + 1))` with different heights | 25 |
| the same as one `if` with `\|\|` | 29 |

Also:

- `min` and `max` are functions in a script (`script_base.nut`), so each call costs several operations. In `limit_ramps` they are written out.
- A field with a name, `road.i`, is cheaper than a place in an array, `road[0]`.
- The commands take a `coord3d`, and its height has to be the real one. With a position without a height they did nothing and returned an empty text.
- Grouping the slope changes of a tile as arrays or as tables made no difference.

### How to check a change

`make test` has to pass. Two scenarios are there for this:

- `tests/hills` builds 9 blocks on hills, and checks the land and the cost of each. It prints the operations: `grep operations build/test-hills.log`. If "land before" differs, the hills are different and the rest cannot be compared. Later blocks share roads with earlier ones, so look at the first one that differs.
- `test_no_pause` in `tests/whole_block` expects no pause between a click and the finished block.

These are few shapes of land. Before a large change, also compare the old and the new tool on random maps. That found no difference here, but the maps and the script for it are not in the repository.

### How to measure each part

This script puts a mark after each part of the tool. It stops with an error if the code around a mark has changed, so move the marks along with the code. Save it as `mark.py` in a folder outside the repository, and put that folder in place of `<folder>` below.

```python
import sys
text = open(sys.argv[1]).read()
marks = [
    ("\t\tprepare_direction(ox, oy, keys)\n\t\tlocal road", "start"),
    ("\tlocal land = read_block(player, ox, oy)\n", "choose the road"),
    ("\tland.freed <- []\n", "read the block"),
    ("\t\tlocal heights = choose_heights(land, limits)\n", "fixed tiles"),
    ("\t\tlocal shapes = find_changes(land, heights, ox, oy)\n", "heights"),
    ("\tif (shapes.len()) read_neighbours", "changes"),
    ("\t\t// order_changes updates the heights", "neighbours and water"),
    ("\t// Only slope changes need the player", "order of changes"),
    ("\tlocal err = build_block(player, plan)\n", "price"),
]
for before, name in marks:
    assert text.count(before) == 1, name
    text = text.replace(before, '\tmark("%s")\n' % name + before)
built = "\tlocal err = build_block(player, plan)\n"
text = text.replace(built, built + '\tmark("build")\n')
text += '''
last_mark <- 0
function mark(name)
{
	local now = get_ops_total()
	print("phase " + name + ": " + (now - last_mark))
	last_mark = get_ops_total()
}
'''
open(sys.argv[2], "w").write(text)
```

Use it in a copy of the repository, so that the marks never get into the real tool. The copy has only the hills scenario, and borrows the game from `build`, so run `make test` in the repository first:

```
REPO=$PWD
COPY=$(mktemp -d)
mkdir "$COPY/build" "$COPY/tests"
cp -R tool scripts "$COPY/"
cp -RL tests/hills tests/helpers.nut "$COPY/tests/"
for f in simutrans game simutrans-src grids-icons.pak; do ln -s "$REPO/build/$f" "$COPY/build/$f"; done
python3 <folder>/mark.py tool/grid_block.nut "$COPY/tool/grid_block.nut"
"$COPY/scripts/test.sh" "$COPY/build/simutrans" "$COPY/build/game"
grep -E 'phase|block \(' "$COPY/build/test-hills.log"
```

`phase <part>` is what that part took. Ignore `phase start`. The marks add about 170 operations to a block. Do not wrap the functions with `acall` to measure them: what runs inside it cannot be paused.

### What is left

- Reading the block is the largest part, about 12,000 operations for 225 tiles. A prototype that was harder to read needed about 31,000 for a whole block instead of 34,000.

## What we decided against

- **One height for the middle of a block.** It is not needed, because stops join across cliffs. It costs more, and neighbouring blocks fit together less often.
- **Raising `allow_merge_distant_halt` to 7 and using the merge tool.** It would need no temporary stops, but it changes a setting of the game.
- **An automatic undo.** It costs money, can fail too, and cannot always restore what was there.
- **Searching for the cheapest heights.** It is more code for little gain. The heights stay close to the natural land instead.
- **A list of what is in the way.** It always misses something. `harmless_objects` lists what is not in the way instead.
- **A limit on the number of slope changes.** The check of the operations that are left covers it, and busy roads too.
- **Checking the land a second time right before building.** It took about 31,000 operations. Planning without a pause needs no check.
- **A minimum of 10,001 operations before building.** That was a way to notice a pause. `received_operations` notices every pause that comes from running out of operations, and the minimum would refuse good plans.
- **A limit on the operations in a test.** It would break with small changes that nobody notices in the game. `test_no_pause` tests what matters.
- **More tuning of the station tool.** A shared function for the rows of platforms and shorter loops for the heights and signals took as many operations as before, or more.

## Open

- **Rivers and railways.** The tool leaves out every edge with another way on it, unless the road already crosses it. On the pakset's demo map rivers and canals were in the way of at least 43 of 210 blocks. Whether the game can build a crossing depends on the speeds of both ways and the year. `way_planner_x.is_allowed_step` checks that for two neighbouring tiles, but does not promise that building works. The tool does not use it. Not tried.
- **The edge of the map.** The outermost tiles cannot be reshaped, and the grid starts at (0, 0). On a map with hills at its edge, many of the blocks there are refused.
- **Many clicks at once.** With one click in each of 5 steps in a row, 4 of the 5 blocks were built. The game gives only about 50,000 operations per second.
- **Freeplay.** If the land has to change, a player with too little money is refused, although the game would allow it.
- **Unknown refusals.** If the game refuses a command for a reason that the tool does not check, such as a rule of a scenario, the block stays unfinished.
- **Not tested:** the hill and all-or-nothing scenarios in the Steam game (`make test-steam`), and the checks for powerlines, labels, depots and transformers.

## Tips for tests

- Raise and lower land as the public player, `player_x(1)`, who always has the money. Give the player money with `pl.book_cash`, in 1/100 credits.
- A test can replace a function of the tool, such as `plan_block`, to change the map between planning and building.
- A scenario stops at its first test that fails, so a test that is expected to fail goes last in its scenario. The other scenarios still run.
- For a map with smooth hills, start with a flat one from `tests/make_map.py` with a larger `SIZE`, and call `command_x.grid_raise` in a scenario once for each level of each corner. The game saves the map when it gets SIGTERM. `scripts/test.sh` kills the game before it can do that, so start the game as `tests/make_map.py` says.
