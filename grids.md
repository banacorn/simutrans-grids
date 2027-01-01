# Grids

## The problem

I like to control how my cities grow. I start a map with cities that have almost no population, usually just the town hall and one or two houses. Then I lay a grid over the land myself: road blocks snapped to fixed coordinates, so that the blocks fit together.

Each block is about 13×13 tiles. It has 4 bus stops, which I merge into one station.

Doing all of this by hand is tedious:

- **Laying the grid.** Every road and every stop is placed one at a time, and each block must line up with the grid.
- **Slopes under the bus stops.** Roads can follow the slopes, but a bus stop needs a flat tile. On hilly land every stop tile has to be flattened first.
- **Merging the stops.** Joining the 4 stops of a block into one station is the worst part, especially when there are slopes.

## The grid itself

A block is 13×13 tiles, counted from (0, 0) at its top left corner. `#` is road, `S` is the place for a bus stop, and `.` is land for buildings.

```
   0123456789012
 0 #############
 1 #.....#.....#
 2 #.....#.....#
 3 ###S#####S###
 4 #.....#.....#
 5 #.....#.....#
 6 #############
 7 #.....#.....#
 8 #.....#.....#
 9 ###S#####S###
10 #.....#.....#
11 #.....#.....#
12 #############
```

- **Roads:** x = 0, 6, 12 and y = 0, 3, 6, 9, 12.
- **Building land:** 8 slots of 5×2 tiles, 80 tiles in total.
- **Stops:** (3, 3), (9, 3), (3, 9) and (9, 9). Each stop covers 5×5 tiles, so together they cover every slot, with no overlap.
- **Spacing:** neighbouring blocks share their outer road, so the grid repeats every 12 tiles.
- **Snap point:** the grid starts at map coordinate (0, 0). The Grids toolbar has seven buttons. With "Grid block: train station", a click lays a train station in a block, before its roads. With "Grid block: roads", clicking a tile inside a block builds the roads of that whole block. With "Grid block: stops", a second click adds the stops. "Grid block: border posts" keeps a city from growing out of its grid, one block at a time. "Grid block: remove border posts" takes them off again, also one piece at a time. "City grid: bus line" is for the bus line of a city. "Grid block: upgrade stations" makes the congested stations of a block larger.
- **Turned blocks:** a click with Shift builds the block turned by 90 degrees, with x and y swapped. Its roads are x = 0, 3, 6, 9, 12 and y = 0, 6, 12, and its slots are 2×5 tiles. The places for the stops are the same. In a block with a train station, the station sets the direction instead, see The train station.

## Slopes

Every place for a stop, every junction and every corner needs a flat tile, 19 in a block. They can have different heights, and the road tiles between them are ramps of one level each. So two flat tiles with 2 road tiles between them can differ by 2 levels.

The tool keeps the natural land wherever a road can use it, and otherwise goes halfway between digging and filling, rounded up to a whole level, because raising a sloped tile costs less than lowering it. It never changes the building land. Where that is higher or lower than the road, there is a cliff.

The game does not reshape the edge of the map or a tile with a road. Those tiles stay as they are, and the other heights are chosen to fit them.

There is one exception. A block and a turned one can share a road that has a junction every 3 tiles for one of them, but only every 6 for the other. If the road that is there slopes where the new block needs a junction, the tool takes the road off between the two junctions around that place, reshapes the 5 tiles between them, and lays the road again. Nothing else of the other block changes.

The tool checks all of this first, and changes nothing if it cannot build the block. It never opens a window with a message. It says why in the news line at the bottom of the screen if:

- the ramps would leave a cliff of more than 4 levels, which the game does not allow,
- two fixed tiles are too far apart in height for the ramps between them,
- a shared road has to change, but a vehicle other than a city car is on it,
- no road can be built on the ground now.

It stays silent if:

- the block does not fit on the map,
- a fixed tile is sloped where the block needs a flat tile or is too steep for a ramp,
- a shared road has to change, but it is at the edge of the map or belongs to another company, or something else is on it or joins it there,
- a road tile would change to the height of water that touches it, or lower,
- a road tile would come too close to a bridge or tunnel by changing its height,
- every road of the block is blocked (see Gaps),
- the land has to change, and the player does not have enough money for that and for the roads. The public player does not need the money. In freeplay you still do, because scripts cannot tell that a game is in freeplay.

The road is the one last built with the road tool, or the slowest one on the ground if that one cannot be built on the ground now.

## Gaps

A road cannot go through a town hall. If a tile between two junctions is blocked, the tool leaves out that whole edge, so the slots on its two sides become one larger slot and no road ends halfway. If a junction is blocked, all edges that meet there are left out. An edge whose end would then meet no other road is left out too, unless a road there already leaves the block, so no road of the block ends at nothing. Apart from your own border posts, the tool never removes what is in the way, and it never builds a detour. Roads that are there already stay, with their type and owner: the chosen road goes only on tiles without a road. The game cannot keep both of two roads of different types with the same top speed on one line of the block, and a single new tile between two roads that are slower than the chosen one gets the slower road, unless another road of the block crosses it there.

A tile is blocked if there is water on it, if a bridge or tunnel is too close above or below it, or if there is anything on it that the tool does not know to be harmless. Trees, stones, people, cars, signs and roads are harmless. So are your own border posts: the tool takes them off the whole block before it builds. So is a crossing with another way, or your own stop, on a tile that the road already goes straight through. Posts with your station, signal or overhead wire on them, or with a marker of another player, stay, and on a road tile they are in the way.

## Adding the stops

A click with the stop tool adds stops to each quarter of the block: the 5×5 tiles around (3, 3), (9, 3), (3, 9) and (9, 9). A quarter gets 1 or 2 new stops that cover all of its land, houses included, or none. In a whole block without stops, those are the 4 in the drawing. The tool builds no roads: where a gap leaves a quarter without a road in the right place, the player adds a detour or a short stub, and clicks again. A stub of one tile at (5, 3), for example, is enough together with a stop on the outer road at (0, 3). The tiles between the quarters, where a road is missing, belong to no quarter. A second click on the same block changes nothing.

The stops of a block become one station, the same way as by hand: a new stop that touches a station (diagonally counts) becomes part of it, and removing the stops in between does not split the station. The game's merge tool is not used: it only joins stops closer than `allow_merge_distant_halt`, which is 2, and these stops are 6 tiles apart.

- The stops that are there stay. New ones are the cheapest that take both people and mail and that a road can go through, whatever kind the block has. One of them is enough for the whole station of the block to take mail, its train platforms included. If the game offers no such stop, the tool changes nothing and says so in the news line.
- A stop needs a flat, straight piece of road. For each quarter the tool tries one place, the closest to the middle first, and then pairs. It uses the roads inside the block first, and the outer roads only for a quarter that those cannot cover. A stop on an outer road also covers some land of the neighbouring block. Land that other stops cover already counts as covered, so a quarter that stops of the next one make coverable gets its stops in the same click.
- If a quarter keeps only part of its new stops, for example because a chain cannot reach one of them, the tool removes the others again.
- Every new stop joins the station of the block. The tool looks for the cheapest chain of temporary pieces that touch each other: stops on flat, straight roads, and platforms on a raised piece of way over flat land, tracks, and the junctions and curves of roads. The way is the cheapest elevated one that there is, in pak192.comic a quay wall of 2 tiles with a landing stage, and two pieces side by side share it. Such a piece costs about as much as a stop on a road, and nothing below it changes. So the stops on both sides of a track become one station, also where there is a curve, a signal, a level crossing, a label, a train or the track of another company. Only on sloped land, or if the game refuses the raised way, a piece is a station building, which costs about 3 times as much. Where an elevated way is there already, a piece is a station building on land, and a platform on a straight track of yours or of the public player. For the pieces on roads the tool takes the cheapest road stop that there is, such as a loading bay. The chains of one click share their pieces. Each chain can start at any piece that is there already. With stops in 3 or 4 quarters, the chains meet in the middle of the block if raised pieces or stops can stand on the way. Otherwise the tool tries two plans that cross the block first, each from another stop, so more branches can share the same pieces, and compares their prices, including removals. The tool removes all pieces at the end. In years without an elevated way, before 1900, the pieces on land are station buildings and those on tracks are platforms, and in years without such a building either, the chain has no pieces on land.
- If no chain can reach a place, for example because it would have to cross a road or a track on a slope, no stop is built there. So the block still has only one station.
- The station of a block is the one with a stop inside the outer roads. A stop that is only on an outer road belongs to the neighbouring block that shares the road: the land that it reaches counts as covered, but the new stops do not join its station.
- If the block has two different stations already, or one that you may not use because it belongs to another company, the tool changes nothing and says so in the news line.
- **Preview:** a click with Ctrl, or with Command on a Mac, builds nothing. It puts red and white posts on the places of the new stops, and shows about what the click would cost in the news line. The price counts the temporary pieces and their removal, but they are not marked. If there is nothing to add, the price is 0. If the tool cannot add stops to the block, the preview says why in the news line or stays silent, as a click without Ctrl does. The red and white posts go away at the next click.
- **No windows:** the tool never opens a window with a message. It writes to the news line at the bottom of the screen, or stays silent. If there is no bus stop to build with, it changes nothing and says so there. If the block does not fit on the map, or if stops cover all of its land already, it changes nothing and stays silent. If the game refuses to remove a temporary piece or a stop that is not needed, that stays on the map, and the tool stays silent.
- On uneven land, a tile next to a road can change its height or slope when the temporary building on it is removed. Trees and stones on a tile with a temporary building are gone afterwards. Under a raised piece, the land stays as it is, with its trees.
- The tool saves up script operations first, and then plans and builds in one go, so nothing can change on the map in between. If the game paused it before it builds, it saves up and reads the block again. If nothing changed, it builds what it planned, and otherwise it plans again. If the operations are not enough for the second try either, it builds anyway, and the game pauses it in between. If something changes on the map in such a pause, or if you choose another tool, the block can stay unfinished, with temporary pieces on it.

## The train station

"Grid block: train station" lays a train station in a block. It is meant to be used before the roads tool. `T` is track, `P` is a platform on track, `v` and `^` are signals for trains going south and north, and `C` is a pre-signal. The signals on x = 4 and x = 8 stand on a platform.

```
   0123456789012
 0 .....C.T.....
 1 ....TTTTT....
 2 ....vv.^^....
 3 ....PT.TP....
 4 ....PT.TP....
 5 ....PT.TP....
 6 ....PT.TP....
 7 ....PT.TP....
 8 ....PT.TP....
 9 ....PT.TP....
10 ....vv.^^....
11 ....TTTTT....
12 .....T.C.....
```

- **Tracks:** two through tracks at x = 5 and x = 7 run across the whole block, so they meet the tracks of the next block. A loop of track goes around them, from x = 4 to 8 and from y = 1 to 11.
- **Platforms:** two rows of 9, on x = 4 and x = 8 from y = 2 to 10.
- **Signals:** one-way signals at both ends of the four tracks, at y = 2 and y = 10, for trains that drive on the right: south on x = 4 and 5, and north on x = 7 and 8. The signal is the cheapest one, and the first by name if several cost the same. If no signal can be built now, the station has none. Your own signals on these tiles stay as they are, and a click adds the ones that are missing.
- **Pre-signals:** one on each track end where trains enter the station: (5, 0) for trains going south and (7, 12) for trains going north. A train passes it only if it can also pass the next signal. So a train that has to wait for its track waits there, and the junctions behind it stay free. The game refuses a signal where the track ends. So if the next block has no track there yet, the pre-signal is left out, and a click after that adds it. The other two ends are the entries of the next blocks, so the tool leaves them to those. The kind is chosen as for the signals.
- **Turned:** with Shift, the whole station is turned by 90 degrees, with x and y swapped. Trains still drive on the right: west on y = 4 and 5, and east on y = 7 and 8. So the pre-signals are on (12, 5) and (0, 7).
- **Roads:** a click with the roads tool afterwards builds the roads in the direction that fits the station, with or without Shift: turned if the tracks run from north to south, and not turned if the station is turned. The other direction would build no roads in a block by itself, because the station cuts them all. The tool looks for all 18 platforms, so an unfinished station does not count. The kind of the platforms and their owner do not matter. The roads are a closed loop on each side of the station, and the stops tool then adds the four stops (`S`), which join the station:

```
   0123456789012
 0 ####.T.T.####
 1 #..#TTTTT#..#
 2 #..#PT.TP#..#
 3 #..SPT.TPS..#
 4 #..#PT.TP#..#
 5 #..#PT.TP#..#
 6 ####PT.TP####
 7 #..#PT.TP#..#
 8 #..#PT.TP#..#
 9 #..SPT.TPS..#
10 #..#PT.TP#..#
11 #..#TTTTT#..#
12 ####.T.T.####
```

- **Track and platform:** the track is the one last built with the rail tool, or the slowest one on the ground if that was an elevated one. The platform is the cheapest one for passengers that trains can go through.
- **One station:** the two rows are 4 tiles apart, so the tool joins them with temporary platforms on (5, 2), (6, 1) and (7, 2), and removes these again. If all platforms are there already, it needs none.
- **Slopes:** every track tile from x = 4 to 8 and from y = 1 to 11 goes to one height: the one that needs the fewest slope changes. If several need as few, it is the one nearest to halfway between the lowest and the highest of these tiles, rounded up. The land between the tracks and around them stays as it is. If that would leave a cliff of more than 4 levels, bring a track tile down to water that touches it, or does not fit a track end that cannot change, the tool tries the other heights, the cheapest first. If none works, it changes nothing and says in the news line that the land is too steep. Tracks of yours that are there already keep their height, so the station goes to it.
- **Track ends:** the four ends at y = 0 and y = 12 are shared with the next block. An end that is flat at the height of the station, or a ramp of one level up or down to it along the track, stays as it is. The tool makes any other end flat at the height of the station. The game cannot reshape an end that already has a track, or one at the edge of the map. So the station goes to a height that fits as many of these ends as possible. The track to the others is left out: it stops at the loop.
- **Border posts:** the tool takes your border posts off the track tiles before it builds, which costs 1 credit for each tile. So you can build a station in the next block along the tracks, where the posts around the first block run across them. The other posts stay, also those on a track end that is left out. A click with the roads tool takes those off the block, and says if the border is open.
- **Money:** the tool works out what the station costs first. If you do not have that much, it changes nothing and stays silent. The public player does not need the money. In freeplay you still do, because scripts cannot tell that a game is in freeplay.
- **Pauses:** the tool saves up script operations first and builds in one go, as for the roads. If the operations are not enough even after waiting once, it builds anyway, and the game pauses it in between. If something changes on the map in such a pause, the station can stay unfinished.
- A second click on a finished station changes nothing.
- **Preview:** a click with Ctrl, or with Command on a Mac, builds nothing. It puts red and white posts on all track tiles of the station, and shows about what the click would cost in the news line. With Shift as well, it shows the turned station. A track end that the station leaves out has no post. If the station cannot be built, the preview says why in the news line or stays silent, as a click without Ctrl does. The player's money does not matter for this. The red and white posts go away at the next click.
- **No windows:** the tool never opens a window with a message. It writes to the news line at the bottom of the screen, or stays silent. If the game refuses a part of the station, the tool stops and writes the game's reason there. If there is no track or no platform to build with, it changes nothing and says so there. If the block does not fit on the map, it changes nothing and stays silent.
- **In the way:** the tool changes nothing if a track tile is water or has anything but trees, stones, people, cars, your own track in the directions of the station, your own signals on the places above or on a track end, your own border posts, or your own platforms of the station. Posts with your station, signal or overhead wire on them, or with a marker, are in the way. Your platforms count only if all 18 are there as one station. If the platforms are missing, a station next to a platform or a temporary platform is in the way too, because a new piece could join it and split the station. So is your signal on (5, 2) or (7, 2), because the game would remove it with the temporary platform. The track of the next block at a track end is not in the way. If a road is on a track tile, the tool says in the news line that a road is in the way. For example, the outer road of the next block is on two track ends if the tracks run across it, but a station with its tracks along that road can be built. The tool stays silent about everything else that is in the way.

## The border posts of a block

"Grid block: border posts" keeps a city from growing out of its grid, one block at a time. It is meant to be used after the other tools. A city builds no houses and no roads on a tile with border posts, which pak192.comic has among the special tools.

- **A block:** a click on a block puts posts on the tiles just outside its outer roads, on the sides that face outward. A side with another block next to it gets none, so a click on a block in the middle of the grid changes nothing. With a click on each block at the edge of the grid, the ring is closed. A block counts if it has roads on at least 3 of the 4 places for stops. It needs no town hall.
- **Roads outside:** a click outside the grid puts posts on both sides of all roads in an area of 7x7 tiles. You can click any tile of the area, not only the road. The areas start at the multiples of 6, so neighbours share their outer lines, as blocks do, and four of them fill the space of a block. Click the next area to go on, so you decide how far the posts go. The tool puts no posts inside a block, and none inside the limits of a city that has no grid, because these would keep it from growing.
- **Why the roads:** houses stay inside the ring by themselves. But a city also builds attractions and monuments, beside any road up to a distance from its town hall, and then houses follow. For a full grid with the town hall in the middle, the posts on a straight road have to go about 19 tiles from the edge of the grid for 1x1 blocks, 25 for 2x2 and 31 for 3x3. The tool does not check this.
- **Larger grids:** to add a block later, click it with "Grid block: roads", which takes your posts off that block. If a tile beside the block on an outward side can get posts and has none, the news line then says that the border is open there. Then click it with this tool. The roads tool looks only at the tiles around the block, so it can also say this if the block beside it has a gap or a train station there.
- **Slopes:** posts can stand on flat land and on ramps of one or two levels along the line of posts. The tool reshapes any other tile, such as one that is higher than its neighbours, until posts fit. It starts with the tiles that need only one change, because their new land can make a change of the tiles beside them cheaper or needless. For each tile it takes the shape that needs the fewest changes, and of those one that joins the most open tiles. This finds a cheap way, but not always the cheapest one. No shape leaves a cliff of more than 4 levels. The shape must also keep clear of ways above and below the tile, such as an elevated track or a tunnel. The tool changes only tiles that get posts, and it does not lower a tile to the height of water beside it. But if the money runs out during a change of several levels, the tile keeps the levels that are paid for and gets no posts. Another click with enough money goes on from there. If a tile cannot be reshaped, for example because the money is missing or a cliff would be too high, the tool builds the other posts and says in the news line how many tiles of this click are open. Another click tries again.
- **Markers:** a marker of yours on a tile that has to be reshaped is placed again with its text, which costs the price of a marker. If a tile with a marker of yours has to change and the money for the whole click is missing, the click changes no land, and the marker stays as it is. A tile with a marker of another player keeps its land, so it stays open if posts do not fit on it.
- **What stays:** a tile with anything but trees, stones, people, cars and markers stays as it is. So the ring is open where a road goes through it.
- **What it does not stop:** factories, power stations and prisons. The game places them by other rules.
- **Preview:** a click with Ctrl, or with Command on a Mac, builds nothing. It puts red and white posts on the tiles that this click would give border posts, and shows about what they cost in the news line. Tiles that stay open are not marked, and the news line says how many there are. The preview assumes that you have enough money for the click. A tile with posts costs 1 credit. A change of the land costs much more: 25,000 credits in a new pak192.comic game. Trees and stones in the way are counted too, and 1,000 credits, as in pak192.comic, for each marker that is placed again. The red and white posts go away at the next click.
- **Again:** a second click adds only what is missing.
- **Time:** the game saves up at least 40,000 script operations between two clicks, and gives about 50,000 per second. On flat land, a block by itself takes about 10,000 and an area with a straight road about 6,000. On hills, these take about 26,000 and 9,000, so the posts are there at once. On rough land, where many tiles have to change, a block can take about 58,000, and then the game pauses the tool for a moment. If you choose another tool before the posts are there, some can be missing, and another click adds them.
- **No windows:** the tool never opens a window with a message. It writes to the news line if tiles are still open, if there is neither a block nor a road outside the grid where you click, or if the pakset has no border posts. If there is nothing to click and the block does not fit on the map, it stays silent.

## Removing the border posts

"Grid block: remove border posts" takes your border posts off one piece at a time.

- **A block:** a click on a block takes the posts inside it, and those that a click with "Grid block: border posts" puts around it. The posts around the other blocks stay. But the rings of two blocks can share up to two tiles, and a click on either block takes them: at the ends of the shared road if the blocks are side by side, or where the rings cross if they touch only at a corner. A click on the other block with "Grid block: border posts" puts them back.
- **Outside the grid:** a click takes the posts in an area of 7x7 tiles and one tile around it, the same area as for the posts along roads. The ring of a grid beside it stays closed.
- **What stays:** posts with your station, signal or overhead wire on them, or with a marker of another player, and all posts of other players.
- **Price:** removing costs as much as building, 1 credit for each tile. The land stays as it is.
- **Preview:** a click with Ctrl, or with Command on a Mac, removes nothing. It puts red and white posts on the tiles whose border posts would go, and shows about what that costs in the news line.
- **Time:** a click usually takes about 5,000 to 8,000 script operations. The game saves up at least 40,000 between two clicks, so the posts are gone at once.
- **No windows:** the tool never opens a window with a message. It writes only the price of a preview to the news line, and stays silent if there is nothing to remove.

## The bus line of a city

"City grid: bus line" makes a line for buses that stops in every block of a city. It is meant to be used after the stops tool. It buys no buses: choose the line in a depot.

- **A city:** click any tile inside the limits of the city. If the limits of several cities hold the tile, it is the city with the nearest town hall. The line gets the name of the city, such as "Springfield Bus".
- **Its blocks:** a block belongs to the city if any part of it is inside the limits, its outer roads included. A block without stops is left out. A block can belong to two cities, and then both lines stop there.
- **Its stops:** the line stops once in each block. The stops of a block are one station, so passengers from the whole block can use that stop. It is the first stop inside the outer roads, row by row, that you may use, that takes passengers, and that roads join to the other blocks.
- **Blocks without a road to the others:** these are left out. If the roads fall apart into several nets, the line is for the net with stops in the most blocks. The tool follows only the roads in the rectangle around the blocks of the city. A private road that is closed to you does not count. The tool ignores one-way signs.
- **The loop:** from the last stop, the buses drive to the first one again. The tool looks for a short loop, counted in blocks. If the blocks fill a rectangle, no loop is shorter. In other shapes, the loop can be a bit longer than needed. The game chooses the roads between two stops.
- **Again:** if you have a line for buses with this name already, a click gives that line the new stops, for example after the city has grown. Its buses stay on it. The stops that it keeps also keep their settings for loading and waiting. A line that you rename is no longer found, so the next click makes a new one.
- **Too few stations:** with stations in fewer than 2 blocks that roads join, the tool makes no line and says so in the news line. A line that is there stays as it is.
- **Preview:** a click with Ctrl, or with Command on a Mac, makes and changes no line. It puts red and white posts on the stops of the line. The news line says the same as for a click. The red and white posts go away at the next click.
- **No windows:** the tool never opens a window. The news line says how many stops the line has, or why there is none. A click on a city of 9 blocks takes about 18,000 script operations, or about 27,000 to 34,000 if no road joins one of the blocks to the others, and more in a larger city. The game pauses the tool for a moment, because the tool saves up operations before it lists the tiles of a station and before it changes the line. If you take stations or roads away in such a pause, the news line can ask you to click again, but the tool does not notice every change: the line can get a stop that is gone or that no road joins any more. Another click then corrects the line, or says that too few stations are left.

## Upgrading the stations

"Grid block: upgrade stations" gives the congested stations of a block larger stops and platforms.

- **Congested:** a station is congested if more passengers, mail or goods of one kind wait there than it has room for. This is when the game calls a station overcrowded.
- **Which stations:** all congested ones with a stop or platform in the block, its outer roads included. The tool does not look at the rest of the city. If no station of the block is congested, a click changes nothing and stays silent.
- **The whole station:** a click upgrades the bus stops and the platforms of the station, also those outside the block. Station buildings beside the road or track, docks, and the stops of other players stay.
- **One step:** each stop becomes the cheapest kind with a higher capacity that can be built now and that takes everything the old one takes, such as mail. Of several with the same price, it is the one with the lowest capacity. If there is no such kind, the stop stays as it is, and the tool stays silent. Another click goes one step further if the station is still congested.
- **Mixed kinds:** if the station has bus stops of several kinds, only those with the lowest capacity go up, out of those that can. So a few clicks make them even. Platforms are compared with platforms only, and each type of track by itself.
- **Money:** the game takes the price of the new stop, less half the price of the old one. If the new one is much cheaper, you get money back, and can make the upgrade also in debt. If you do not have the money for the whole click, the tool changes nothing and says in the news line what it costs. The public player does not need the money. In freeplay you still do, because scripts cannot tell that a game is in freeplay.
- **Preview:** a click with Ctrl, or with Command on a Mac, builds nothing. It puts red and white posts on the stops and platforms that the click would upgrade, and shows about what that costs or pays back in the news line. If the click would do nothing, the preview stays silent. The player's money does not matter for this. The red and white posts go away at the next click.
- **No windows:** the tool never opens a window with a message. If the game refuses an upgrade, the tool stops and writes the game's reason in the news line. The game can pause the tool while it reads the stations. If you remove one of them in such a pause, the news line can ask you to click again.

## Preview

A click with Ctrl, or with Command on a Mac, builds nothing. It shows about what the block costs in the news line at the bottom of the screen, and puts red and white posts on all tiles where its roads go. With Shift as well, it shows the turned block. In a block with a train station, it shows the direction that fits the station, as a click does. If the block cannot be built, it says why in the news line or stays silent, as a click without Ctrl does. The player's money does not matter for this.

- The price counts every slope change, road, tree and stone, and your border posts that go, but no stops. Scripts cannot read the price of removing a stone, so that one is from pak192.comic.
- The posts go away at the next click with the tool, or when another tool is chosen.

## All or nothing

The tool builds a whole block, apart from its gaps, or changes nothing. The two exceptions are at the end of this section.

1. Make sure that enough script operations are saved up. The game pauses a script when it has used up its operations, but it gives more to the selected tool between two clicks. So there is usually nothing to wait for, and the block is there at once.
2. Plan the block: choose the heights, list the slope changes, and check everything above.
3. Build the block. The saved operations are enough for the plan and for this, so the game does not pause the script after step 1, and nothing can change in between.

If the game did pause the script, or too few operations are left for step 3, the tool saves up as many as possible and plans again. If the operations are not enough for the second try either, it builds anyway, and the game pauses it in between. If something changes on the map in such a pause, the block can stay unfinished. The same happens if you choose another tool before the block is finished, because that stops the tool. While the tool still plans or waits, choosing another tool also stops it, but nothing has changed yet.

The game can still refuse a part of the block for a reason that the tool does not check. Then the tool stops and writes the game's reason in the news line, and the block is not finished.
