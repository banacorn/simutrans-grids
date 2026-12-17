// Builds one block of the grid. grids.md describes the layout.
// Shared by the grid tools: each tool.nut includes this file.

// Neighbouring blocks share their outer road, so blocks repeat every 12 tiles.
const GRID_STEP = 12

grid_road_xs <- [0, 6, 12]
grid_road_ys <- [0, 3, 6, 9, 12]

// The stops in building order. Each one touches an earlier one, so it joins the
// same station. Stops cannot be built on junctions, so the chain passes them
// diagonally.
grid_stop_chain <- [
	[3, 3], [4, 3], [5, 3], [6, 4], [7, 3], [8, 3], [9, 3],
	[6, 5], [5, 6], [6, 7], [6, 8],
	[5, 9], [4, 9], [3, 9], [7, 9], [8, 9], [9, 9]
]

// The stops that do not stay stand on pairs of tiles. (4,6) has no stop, but the
// stop on (5,6) needs a road that leads somewhere.
grid_pairs <- [
	[[4, 3], [5, 3]], [[7, 3], [8, 3]],
	[[6, 4], [6, 5]], [[4, 6], [5, 6]], [[6, 7], [6, 8]],
	[[4, 9], [5, 9]], [[7, 9], [8, 9]]
]

// The stops that stay. The others only join them into one station.
function is_permanent_stop(x, y)
{
	return (x == 3 || x == 9) && (y == 3 || y == 9)
}

// The game refuses to set a tile's slope if the tile then differs by more levels
// than this from a tile to the north, east, south or west.
const MAX_CLIFF = 4

// More levels than any two tiles of a map are apart.
const NO_LIMIT = 1000

// The tiles of a block and of the ring of tiles around it, in one row.
const ROW = 15

// The key of a tile of the block, or of the ring of tiles around it.
function tile_key(x, y)
{
	return (y + 1) * ROW + x + 1
}

// Facts about the grid that are the same for every block. prepare_grid works them
// out on the first click for each direction of the grid, because the game cannot pause a script while it loads.
// Tiles are named by their tile_key, and points by their place in grid_points.
//
// The 15x15 tiles of a block and the ring around it, as rows. null is land that the
// block leaves alone. "near" tiles touch a stop. For a road tile:
//   flat, stop      whether it has to be flat, and whether it gets a stop
//   vertical        whether its road runs from north to south
//   before, after   the points at the two ends of its road, north or west first
grid_rows <- null
// the same tiles in one list, by key
grid_kinds <- null
grid_road_keys <- null

// Roads climb between points. A point is a flat tile, or the edge between two ramps:
// "side" is then the side of the tile that it is on.
grid_points <- null
const SIDE_SOUTH = 1
const SIDE_EAST = 2

// The points of the roads between two flat tiles i and j, with 2 ramps or 5.
grid_short_roads <- null
grid_long_roads <- null

// { i, j, n, key }: n ramps lead from the flat tile i to the flat tile j, and key is
// one of their tiles. In this order, one pass carries a limit on the height of any flat
// tile to all the others, if the grid has no gaps.
grid_links <- null

// The pairs of grid_pairs, with the points before, between and after their two tiles
// a and b.
grid_pair_points <- null

// The places of the stops, and of the stops that do not stay, as { x, y, key }.
grid_stop_spots <- null
grid_temporary_spots <- null

// The whole roads, from a to b.
grid_roads <- null

// The halves of the two outer roads that other roads join every 3 tiles: from the spot
// a to the spot b, with the keys of the tiles between them and of the one in the middle.
grid_sides <- null

// The roads between two junctions or corners, from the spot a to the spot b, with the
// keys of the tiles between them. If one of its tiles is blocked, the block is built
// without the whole edge.
grid_edges <- null

// The whole grid that is in use. leave_gaps takes edges out of the tables above, and
// use_grid(grid_whole) puts them back.
grid_whole <- null

// What prepare_grid worked out, for the grid as drawn in grids.md and turned by 90
// degrees. Turned, x and y are swapped.
grids <- [null, null]

function prepare_grid(turned = false)
{
	local made = grids[turned ? 1 : 0]
	if (made != null) {
		use_grid(made)
		return
	}
	// The loops below work on the grid that is not turned. key_of and spot swap x and y.
	local key_of = turned ? @(x, y) tile_key(y, x) : tile_key
	local stops = {}
	local kinds = array(ROW * ROW)
	foreach (p in grid_stop_chain) {
		stops[key_of(p[0], p[1])] <- true
		for (local y = p[1] - 1; y <= p[1] + 1; y++) {
			for (local x = p[0] - 1; x <= p[0] + 1; x++) {
				kinds[key_of(x, y)] = { road = false, near = true }
			}
		}
	}
	local points = []
	local add_tile = function(x, y, flat, vertical, before, after) {
		local key = key_of(x, y)
		kinds[key] = {
			x = turned ? y : x, y = turned ? x : y, road = true, near = kinds[key] != null, stop = key in stops,
			flat = flat, vertical = vertical != turned, before = before, after = after
		}
	}

	// the flat tiles: junctions, corners and the stops that stay
	local flat_xs = [[0, 6, 12], [0, 3, 6, 9, 12], [0, 6, 12], [0, 3, 6, 9, 12], [0, 6, 12]]
	local point_at = {}
	foreach (row, xs in flat_xs) {
		foreach (x in xs) {
			local i = points.len()
			point_at[key_of(x, 3 * row)] <- i
			points.append({ key = key_of(x, 3 * row), side = 0 })
			add_tile(x, 3 * row, true, false, i, i)
		}
	}

	// the ramps between two flat tiles, from (x,y) to the east or south
	local short_roads = []
	local long_roads = []
	local add_ramps = function(x, y, dx, dy, count) {
		local first = point_at[key_of(x, y)]
		local last = point_at[key_of(x + (count + 1) * dx, y + (count + 1) * dy)]
		local before = first
		for (local i = 1; i <= count; i++) {
			local after = last
			if (i < count) {
				after = points.len()
				points.append({ key = key_of(x + i * dx, y + i * dy), side = (dx == 0) != turned ? SIDE_SOUTH : SIDE_EAST })
			}
			add_tile(x + i * dx, y + i * dy, false, dx == 0, before, after)
			before = after
		}
		local edge = points.len() - 1
		if (count == 2) {
			short_roads.append({ i = first, j = last, m = edge })
		}
		else {
			long_roads.append({ i = first, j = last, p = edge - 3, q = edge - 2, r = edge - 1, s = edge })
		}
		return { i = first, j = last, n = count, key = key_of(x + dx, y + dy) }
	}
	local back = @(link) { i = link.j, j = link.i, n = link.n, key = link.key }

	// Each row of roads goes east and then west, and the rows go south and then north.
	local across = []
	local down = []
	foreach (row, xs in flat_xs) {
		local links = []
		for (local i = 1; i < xs.len(); i++) {
			links.append(add_ramps(xs[i - 1], 3 * row, 1, 0, xs[i] - xs[i - 1] - 1))
		}
		for (local i = links.len() - 1; i >= 0; i--) {
			links.append(back(links[i]))
		}
		across.append(links)
		if (row < 4) {
			local south = []
			foreach (x in grid_road_xs) {
				south.append(add_ramps(x, 3 * row, 0, 1, 2))
			}
			down.append(south)
		}
	}
	local links = []
	for (local row = 0; row < 4; row++) {
		links.extend(across[row])
		links.extend(down[row])
	}
	links.extend(across[4])
	for (local row = 3; row >= 0; row--) {
		foreach (link in down[row]) {
			links.append(back(link))
		}
		links.extend(across[row])
	}

	local road_keys = []
	foreach (key, kind in kinds) {
		if (kind != null && kind.road) {
			road_keys.append(key)
		}
	}
	local spot = @(p) { x = turned ? p[1] : p[0], y = turned ? p[0] : p[1], key = key_of(p[0], p[1]) }
	// The game cannot pause a script inside map or filter, so this is a loop.
	local stop_spots = []
	local temporary_spots = []
	foreach (p in grid_stop_chain) {
		stop_spots.append(spot(p))
		if (!is_permanent_stop(p[0], p[1])) {
			temporary_spots.append(spot(p))
		}
	}
	local roads = []
	foreach (x in grid_road_xs) {
		roads.append({ a = spot([x, 0]), b = spot([x, GRID_STEP]) })
	}
	foreach (y in grid_road_ys) {
		roads.append({ a = spot([0, y]), b = spot([GRID_STEP, y]) })
	}
	local pair_points = []
	foreach (pair in grid_pairs) {
		local a = spot(pair[0])
		local b = spot(pair[1])
		pair_points.append({
			a = a, b = b, before = kinds[a.key].before, middle = kinds[a.key].after, after = kinds[b.key].after
		})
	}
	local sides = []
	foreach (x in [0, GRID_STEP]) {
		foreach (y in [0, 6]) {
			local keys = []
			for (local i = 1; i <= 5; i++) {
				keys.append(key_of(x, y + i))
			}
			sides.append({ a = spot([x, y]), b = spot([x, y + 6]), middle = key_of(x, y + 3), keys = keys })
		}
	}
	local edges = []
	foreach (y in grid_road_ys) {
		foreach (x in [0, 6]) {
			local keys = []
			for (local i = 1; i <= 5; i++) {
				keys.append(key_of(x + i, y))
			}
			edges.append({ a = spot([x, y]), b = spot([x + 6, y]), keys = keys })
		}
	}
	foreach (x in grid_road_xs) {
		foreach (y in [0, 3, 6, 9]) {
			edges.append({ a = spot([x, y]), b = spot([x, y + 3]), keys = [key_of(x, y + 1), key_of(x, y + 2)] })
		}
	}
	local rows = []
	for (local row = 0; row < ROW; row++) {
		rows.append(kinds.slice(ROW * row, ROW * (row + 1)))
	}
	made = {
		rows = rows, kinds = kinds, road_keys = road_keys, points = points,
		short_roads = short_roads, long_roads = long_roads, links = links,
		pair_points = pair_points, stop_spots = stop_spots, temporary_spots = temporary_spots,
		roads = roads, sides = sides, edges = edges
	}
	grids[turned ? 1 : 0] = made
	use_grid(made)
}

// Make the functions below work with this grid.
function use_grid(made)
{
	grid_whole = made
	grid_rows = made.rows
	grid_kinds = made.kinds
	grid_road_keys = made.road_keys
	grid_points = made.points
	grid_short_roads = made.short_roads
	grid_long_roads = made.long_roads
	grid_links = made.links
	grid_pair_points = made.pair_points
	grid_stop_spots = made.stop_spots
	grid_temporary_spots = made.temporary_spots
	grid_roads = made.roads
	grid_sides = made.sides
	grid_edges = made.edges
}

// Take the edges with a blocked tile or end out of the grid, until the next use_grid.
// blocked holds the keys of the tiles where no road can be built, with the reasons.
// Returns null, or an error message.
function leave_gaps(blocked)
{
	// the tiles that still get a road
	local built = {}
	local edges = []
	foreach (edge in grid_edges) {
		local free = !(edge.a.key in blocked) && !(edge.b.key in blocked)
		foreach (key in edge.keys) {
			if (key in blocked) free = false
		}
		if (free) {
			edges.append(edge)
			built[edge.a.key] <- true
			built[edge.b.key] <- true
			foreach (key in edge.keys) {
				built[key] <- true
			}
		}
	}
	if (edges.len() == 0) {
		foreach (key in grid_road_keys) {
			if (key in blocked) return blocked[key]
		}
	}

	// The stops on the other edges stay in the same order. A temporary stop that touches
	// fewer than two others joins nothing. The stops form a tree, so one pass from each
	// end finds them all.
	local stands = {}
	foreach (spot in grid_stop_spots) {
		if (spot.key in built) stands[spot.key] <- true
	}
	local temporary_spots = grid_temporary_spots
	local count = temporary_spots.len()
	for (local i = 1 - count; i < count; i++) {
		local key = temporary_spots[abs(i)].key
		if (key in stands) {
			local touching = 0
			foreach (d in [-ROW - 1, -ROW, -ROW + 1, -1, 1, ROW - 1, ROW, ROW + 1]) {
				if (key + d in stands) touching++
			}
			if (touching < 2) delete stands[key]
		}
	}

	// A block has only one station, so only the piece of the chain with the most stops
	// that stay is built. Every stop touches an earlier one or starts a new piece.
	local pieces = []
	foreach (spot in grid_stop_spots) {
		if (!(spot.key in stands)) {
			continue
		}
		local piece = null
		foreach (other in pieces) {
			foreach (d in [-ROW - 1, -ROW, -ROW + 1, -1, 1, ROW - 1, ROW, ROW + 1]) {
				if (spot.key + d in other.keys) piece = other
			}
		}
		if (piece == null) {
			piece = { keys = {}, size = 0 }
			pieces.append(piece)
		}
		piece.keys[spot.key] <- true
		if (is_permanent_stop(spot.x, spot.y)) piece.size++
	}
	local largest = { keys = {}, size = 0 }
	foreach (piece in pieces) {
		if (piece.size > largest.size) largest = piece
	}
	stands = largest.keys

	local standing = function(spots) {
		local list = []
		foreach (spot in spots) {
			if (spot.key in stands) list.append(spot)
		}
		return list
	}
	local pair_points = []
	foreach (pair in grid_pair_points) {
		if (pair.a.key in stands || pair.b.key in stands) pair_points.append(pair)
	}

	local road_keys = []
	foreach (key in grid_road_keys) {
		if (key in built) road_keys.append(key)
	}
	local short_roads = []
	foreach (road in grid_short_roads) {
		if (grid_points[road.m].key in built) short_roads.append(road)
	}
	local long_roads = []
	foreach (road in grid_long_roads) {
		if (grid_points[road.p].key in built) long_roads.append(road)
	}
	local links = []
	foreach (link in grid_links) {
		if (link.key in built) links.append(link)
	}
	// A side is only changed as a whole.
	local sides = []
	foreach (side in grid_sides) {
		if (side.keys[0] in built && side.keys[4] in built) sides.append(side)
	}
	grid_stop_spots = standing(grid_stop_spots)
	grid_temporary_spots = standing(temporary_spots)
	grid_pair_points = pair_points
	grid_road_keys = road_keys
	grid_short_roads = short_roads
	grid_long_roads = long_roads
	grid_links = links
	grid_sides = sides
	grid_edges = edges
	grid_roads = edges
	return null
}

// The heights of a tile at the two ends of its road, north or west first. An edge
// that is not level counts as its middle, rounded down.
function edge_heights(land, vertical)
{
	// the slope holds the height of each corner as a digit in base 3
	local sw = land.slope % 3
	local se = land.slope / 3 % 3
	local ne = land.slope / 9 % 3
	local nw = land.slope / 27
	if (vertical) {
		return [land.z + (nw + ne) / 2, land.z + (sw + se) / 2]
	}
	return [land.z + (nw + sw) / 2, land.z + (ne + se) / 2]
}

// The shape of a tile whose road has these heights at its two ends.
function ramp_shape(heights, vertical)
{
	local first = heights[0]
	local second = heights[1]
	if (first == second) {
		return { z = first, slope = slope.flat }
	}
	if (first > second) {
		return { z = second, slope = dir.to_slope(vertical ? dir.north : dir.west) }
	}
	return { z = first, slope = dir.to_slope(vertical ? dir.south : dir.east) }
}

// The objects that can be on a road tile without being in the way: always if true,
// and only where the tool builds no stop if false. The tool that removes the
// temporary stops would remove a sign first. Everything that is not listed is in
// the way, so that nothing can be forgotten.
harmless_objects <- {
	[mo_tree] = true,
	[mo_groundobj] = true,
	[mo_moving_object] = true,
	[mo_pedestrian] = true,
	[mo_city_car] = true,
	[mo_car] = true,
	[mo_cloud] = true,
	[mo_pointer] = true,
	[mo_roadsign] = false,
	[mo_signal] = false,
	[mo_wayobj] = false
}

// What something on a road tile keeps the game from building there.
const NO_STOP = 1
const NO_ROAD = 2

// Look for something in the way on a road tile of the block. kind is its entry in
// grid_kinds. Returns NO_ROAD, NO_STOP if only a stop cannot be built, or 0.
function find_obstacle(player, tile, kind, stop)
{
	local gets_stop = kind.stop
	// neither a junction nor a stop
	local plain = !gets_stop && !kind.flat
	local along = kind.vertical ? dir.northsouth : dir.eastwest
	local dirs = tile.get_way_dirs(wt_road)
	// A stop cannot be built on a junction.
	local found = gets_stop && (dirs & ~along) != 0 ? NO_STOP : 0
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type in harmless_objects) {
			if (gets_stop && !harmless_objects[type]) found = NO_STOP
			continue
		}
		if (type == mo_way && object.get_waytype() == wt_road) {
			// A stop cannot be built on another company's road. Player 1 is the
			// public player.
			local owner = object.get_owner()
			if (gets_stop && owner.is_valid() && owner.nr != player.nr && owner.nr != 1) {
				found = NO_STOP
			}
			continue
		}
		// another way, if the road already crosses it
		if ((type == mo_way || type == mo_crossing) && (plain || gets_stop) && dirs == along
			&& tile.find_object(mo_crossing) != null) {
			if (gets_stop) found = NO_STOP
			continue
		}
		// the player's own stop, if the road already goes straight through it
		if (type == mo_building && (plain || gets_stop) && dirs == along && tile.get_halt() != null
			&& object.get_owner().nr == player.nr) {
			local desc = object.get_desc()
			local can_stay = desc.get_name() == stop.get_name() || desc.get_capacity() < stop.get_capacity()
			if (gets_stop && !(kind.flat && can_stay)) found = NO_STOP
			continue
		}
		return NO_ROAD
	}
	return found
}

// Whether one of the tiles with these keys is on or next to a stop that gets built.
function touch_stops(keys)
{
	foreach (spot in grid_stop_spots) {
		foreach (d in [-ROW - 1, -ROW, -ROW + 1, -1, 0, 1, ROW - 1, ROW, ROW + 1]) {
			if (keys.find(spot.key + d) != null) {
				return true
			}
		}
	}
	return false
}

// Whether the four stops of the block are there already, as one station.
function has_stops(ox, oy)
{
	local halt_at = @(x, y) square_x(ox + x, oy + y).get_ground_tile().get_halt()
	local first = halt_at(3, 3)
	if (first == null) {
		return false
	}
	foreach (p in [[9, 3], [3, 9], [9, 9]]) {
		local halt = halt_at(p[0], p[1])
		if (halt == null || halt.id != first.id) {
			return false
		}
	}
	return true
}

const SOMETHING_IN_THE_WAY = "Something is in the way of the grid block"
const ROAD_DOES_NOT_FIT = "A road or the map edge does not fit the grid block"

// How many levels more than the way height clearance a bridge or tunnel has to be
// below or above a road tile. They are a little generous, because slopes take up
// height too.
const CLEAR_BELOW = 2
const CLEAR_ABOVE = 1

// Read all of the block and the ring around it in one pass.
// ox and oy are the map coordinates of the block's tile (0,0).
// Returns a table:
//   blocked     the keys of the road tiles where something is in the way, with the
//               error messages
//   zs, slopes  the height of each tile, and the slope of each road tile, by key
//   water       the keys of the tiles of the ring and between the roads that are
//               water, as a table, or null without any
//   fixed       the keys of the road tiles that the game does not reshape: those at
//               the edge of the map and those with a road straight through them
//   road_cost   the price of all roads that are there
//   no_stops    the keys of the tiles where a road can be built, but not the stop
//   near        the keys of the tiles on or next to a stop of the block that have a
//               station of the player
function read_block(player, ox, oy, stop)
{
	local zs = array(ROW * ROW)
	local slopes = array(ROW * ROW, slope.flat)
	local water = null
	local fixed = []
	local road_cost = 0
	local blocked = {}
	local no_stops = []
	local near = []

	local size = world.get_size()
	local right = size.x - 1
	local bottom = size.y - 1
	local first_x = max(ox - 1, 0)
	local last_x = min(ox + GRID_STEP + 1, right)
	local at_edge = ox == 0 || oy == 0 || ox + GRID_STEP == right || oy + GRID_STEP == bottom
	// the levels below and above a road tile where a bridge or tunnel is too close
	local clearance = settings.get_way_height_clearance()
	local levels = []
	for (local level = -CLEAR_BELOW - clearance; level <= CLEAR_ABOVE + clearance; level++) {
		if (level != 0) {
			levels.append(level)
		}
	}
	local harmless = harmless_objects
	// Moving these costs fewer operations than making new ones for every tile.
	local square = square_x(0, 0)
	local objects = tile_object_list_x(0, 0, 0)

	foreach (row, kinds in grid_rows) {
		local y = oy + row - 1
		if (y < 0 || y > bottom) {
			continue
		}
		square.y = y
		objects.y = y
		if (at_edge) {
			kinds = kinds.slice(first_x - ox + 1, last_x - ox + 2)
		}
		local x = first_x - 1
		local key = tile_key(x - ox, row - 1)
		foreach (kind in kinds) {
			square.x = ++x
			local tile = square.get_ground_tile()
			local z = tile.z
			zs[++key] = z
			// at any height, because the game joins stops at any height
			if (kind && kind.near && square.get_player_halt(player)) {
				near.append(key)
			}
			if (!kind || !kind.road) {
				if (tile.is_water()) {
					if (water == null) {
						water = {}
					}
					water[key] <- true
				}
				continue
			}

			if (tile.is_water()) {
				if (water == null) {
					water = {}
				}
				water[key] <- true
				blocked[key] <- "There is water in the way of the grid block"
				continue
			}
			slopes[key] = tile.get_slope()
			local is_fixed = at_edge && (x == 0 || y == 0 || x == right || y == bottom)
			objects.x = x
			objects.z = z
			foreach (object in objects) {
				local type = object.get_type()
				if (type == mo_way) {
					is_fixed = true
					if (object.get_waytype() == wt_road) {
						road_cost += object.get_desc().get_cost()
						if (!kind.stop) {
							continue
						}
					}
				}
				if (type in harmless && (harmless[type] || !kind.stop)) {
					continue
				}
				local found = find_obstacle(player, tile, kind, stop)
				if (found == NO_ROAD) {
					blocked[key] <- SOMETHING_IN_THE_WAY
					break
				}
				if (found == NO_STOP) {
					no_stops.append(key)
				}
			}
			if (is_fixed) {
				fixed.append(key)
			}
			foreach (level in levels) {
				if (square.get_tile_at_height(z + level)) blocked[key] <- SOMETHING_IN_THE_WAY
			}
		}
	}
	return {
		zs = zs, slopes = slopes, water = water, fixed = fixed, road_cost = road_cost,
		blocked = blocked, no_stops = no_stops, near = near
	}
}

// Whether the road on a tile can be taken off, so that the tile can change. along is the
// direction of the road. A junction keeps its other roads, and has to have one that
// leaves to the side: otherwise the game could remove it too.
// Returns null, or why not.
function free_error(player, tile, along, junction)
{
	local dirs = tile.get_way_dirs(wt_road)
	if (junction ? (dirs & ~along) == 0 : dirs != along) {
		return ROAD_DOES_NOT_FIT
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type == mo_car) {
			return "A vehicle is on a road that the grid block has to change"
		}
		if (type == mo_way && object.get_waytype() == wt_road) {
			local owner = object.get_owner()
			if (owner.is_valid() && owner.nr != player.nr && owner.nr != 1) {
				return ROAD_DOES_NOT_FIT
			}
		}
		else if (!(type in harmless_objects) || !harmless_objects[type]) {
			return ROAD_DOES_NOT_FIT
		}
	}
	return null
}

// Find the sides where the road of a neighbour slopes at a tile that has to be flat for
// this block. Their tiles between the junctions are not fixed: build_block takes the road
// off first. They go from land.fixed to land.freed, a list of entries of grid_sides.
// Returns null, or an error message.
function free_sides(player, land, ox, oy)
{
	local freed = []
	foreach (side in grid_sides) {
		if (land.slopes[side.middle] != slope.flat && land.fixed.find(side.middle) != null) {
			freed.append(side)
		}
	}
	land.freed <- freed
	if (freed.len() == 0) {
		return null
	}
	local size = world.get_size()
	local keys = {}
	foreach (side in freed) {
		local middle = grid_kinds[side.middle]
		local x = ox + middle.x
		local y = oy + middle.y
		if (x == 0 || y == 0 || x == size.x - 1 || y == size.y - 1) {
			return ROAD_DOES_NOT_FIT
		}
		local along = side.a.x == side.b.x ? dir.northsouth : dir.eastwest
		foreach (spot in [side.a, side.b]) {
			local err = free_error(player, square_x(ox + spot.x, oy + spot.y).get_ground_tile(), along, true)
			if (err != null) {
				return err
			}
		}
		foreach (key in side.keys) {
			local kind = grid_kinds[key]
			local err = free_error(player, square_x(ox + kind.x, oy + kind.y).get_ground_tile(), along, false)
			if (err != null) {
				return err
			}
			keys[key] <- true
		}
	}
	local fixed = []
	foreach (key in land.fixed) {
		if (!(key in keys)) {
			fixed.append(key)
		}
	}
	land.fixed = fixed
	return null
}

// The heights that the fixed tiles allow for each point, as { high, low }.
// Returns null if a fixed tile does not have a shape that the block can use.
function fixed_limits(land)
{
	local high = array(grid_points.len(), NO_LIMIT)
	local low = array(grid_points.len(), -NO_LIMIT)
	foreach (key in land.fixed) {
		local kind = grid_kinds[key]
		local first = land.zs[key]
		local second = first
		local tile_slope = land.slopes[key]
		if (tile_slope != slope.flat) {
			if (kind.flat) {
				return null
			}
			local heights = edge_heights({ z = first, slope = tile_slope }, kind.vertical)
			local shape = ramp_shape(heights, kind.vertical)
			if (abs(heights[0] - heights[1]) > 1 || shape.z != first || shape.slope != tile_slope) {
				return null
			}
			first = heights[0]
			second = heights[1]
		}
		local i = kind.before
		if (first < high[i]) high[i] = first
		if (first > low[i]) low[i] = first
		i = kind.after
		if (second < high[i]) high[i] = second
		if (second > low[i]) low[i] = second
	}
	return { high = high, low = low }
}

// Limit the heights of the points so that no ramp climbs more than one level: points
// of high that are too high come down, and points of low that are too low go up.
//
// This is the part of the planning that calculates most, so it is written for few
// script operations: local variables, no calls, and both directions in one pass.
function limit_ramps(high, low)
{
	local short_roads = grid_short_roads
	local long_roads = grid_long_roads
	// 1. The flat tiles at the two ends of each road follow its edges.
	foreach (road in short_roads) {
		local i = road.i
		local j = road.j
		local m = road.m
		local z = high[m] + 1
		if (high[i] > z) high[i] = z
		if (high[j] > z) high[j] = z
		z = low[m] - 1
		if (low[i] < z) low[i] = z
		if (low[j] < z) low[j] = z
	}
	foreach (road in long_roads) {
		local i = road.i
		local j = road.j
		local p = high[road.p]
		local q = high[road.q]
		local r = high[road.r]
		local s = high[road.s]
		// the least of p + 1, q + 2, r + 3 and s + 4
		local z = s + 1
		if (r < z) z = r
		if (q <= z) z = q - 1
		if (p <= z + 1) z = p - 2
		if (high[i] > z + 3) high[i] = z + 3
		z = p + 1
		if (q < z) z = q
		if (r <= z) z = r - 1
		if (s <= z + 1) z = s - 2
		if (high[j] > z + 3) high[j] = z + 3
		p = low[road.p]
		q = low[road.q]
		r = low[road.r]
		s = low[road.s]
		z = s - 1
		if (r > z) z = r
		if (q >= z) z = q + 1
		if (p >= z - 1) z = p + 2
		if (low[i] < z - 3) low[i] = z - 3
		z = p - 1
		if (q > z) z = q
		if (r >= z) z = r + 1
		if (s >= z - 1) z = s + 2
		if (low[j] < z - 3) low[j] = z - 3
	}
	// 2. The flat tiles follow each other. One pass is enough for a whole grid, but around
	// a gap a limit can have to go back and forth.
	local changed = false
	do {
		changed = false
		foreach (link in grid_links) {
			local i = link.i
			local j = link.j
			local n = link.n
			local z = high[i] + n
			if (high[j] > z) {
				high[j] = z
				changed = true
			}
			z = low[i] - n
			if (low[j] < z) {
				low[j] = z
				changed = true
			}
		}
	} while (changed && grid_edges.len() < grid_whole.edges.len())
	// 3. The edges follow the flat tiles and each other.
	foreach (road in short_roads) {
		local i = road.i
		local j = road.j
		local m = road.m
		local z = high[i]
		if (high[j] < z) z = high[j]
		if (high[m] > z + 1) high[m] = z + 1
		z = low[i]
		if (low[j] > z) z = low[j]
		if (low[m] < z - 1) low[m] = z - 1
	}
	foreach (road in long_roads) {
		local z = high[road.i]
		local p = high[road.p]
		local q = high[road.q]
		local r = high[road.r]
		local s = high[road.s]
		if (p > z + 1) p = z + 1
		if (q > p + 1) q = p + 1
		if (r > q + 1) r = q + 1
		if (s > r + 1) s = r + 1
		z = high[road.j]
		if (s > z + 1) s = z + 1
		if (r > s + 1) r = s + 1
		if (q > r + 1) q = r + 1
		if (p > q + 1) p = q + 1
		high[road.p] = p
		high[road.q] = q
		high[road.r] = r
		high[road.s] = s
		z = low[road.i]
		p = low[road.p]
		q = low[road.q]
		r = low[road.r]
		s = low[road.s]
		if (p < z - 1) p = z - 1
		if (q < p - 1) q = p - 1
		if (r < q - 1) r = q - 1
		if (s < r - 1) s = r - 1
		z = low[road.j]
		if (s < z - 1) s = z - 1
		if (r < s - 1) r = s - 1
		if (q < r - 1) q = r - 1
		if (p < q - 1) p = q - 1
		low[road.p] = p
		low[road.q] = q
		low[road.r] = r
		low[road.s] = s
	}
}

// Choose the height of every point: the natural land where a road can use it, and
// otherwise as close to it as the ramps allow.
// limits: the result of fixed_limits, or null without fixed tiles.
// Returns null if the fixed tiles are too far apart in height.
function choose_heights(land, limits)
{
	local zs = land.zs
	local slopes = land.slopes
	local heights = []
	foreach (point in grid_points) {
		local key = point.key
		local z = zs[key]
		// An edge that is not level counts as its middle, rounded down. The slope
		// holds the height of each corner as a digit in base 3, south-west first and
		// then south-east and north-east.
		if (point.side && slopes[key]) {
			local corners = slopes[key]
			z += ((point.side == SIDE_SOUTH ? corners : corners / 9) % 3 + corners / 3 % 3) / 2
		}
		heights.append(z)
	}
	if (limits != null) {
		local high = limits.high
		local low = limits.low
		limit_ramps(high, low)
		foreach (i, z in heights) {
			if (low[i] > high[i]) {
				return null
			}
			if (z > high[i]) heights[i] = high[i]
			else if (z < low[i]) heights[i] = low[i]
		}
	}

	// Lowering what is too high and raising what is too low both give usable ramps,
	// and so does the middle of the two.
	local raised = clone heights
	limit_ramps(heights, raised)
	foreach (i, z in raised) {
		heights[i] = (heights[i] + z) >> 1
	}
	return heights
}

// Work out which tiles have to change for these heights of the points.
// Returns an error message, or a table:
//   steps   the entries of grid_pair_points that will not be two flat tiles at the
//           same height. Stops cannot be built on ramps, so these pairs are steps
//           first: flat, with cliffs around them
//   first   the shapes while the steps are there, as [key, height, slope], without
//           the tiles that already have their shape
//   second  the final shapes of the tiles that are steps first
function find_changes(land, heights, ox, oy)
{
	local zs = land.zs
	local slopes = land.slopes
	local steps = []
	local step_heights = {}
	foreach (pair in grid_pair_points) {
		local before = heights[pair.before]
		local middle = heights[pair.middle]
		local after = heights[pair.after]
		if (before != middle || middle != after) {
			steps.append(pair)
			local z = min(before, min(middle, after))
			step_heights[pair.a.key] <- z
			step_heights[pair.b.key] <- z
		}
	}
	if (steps.len() > 0) {
		foreach (key in land.fixed) {
			if (key in step_heights) {
				return ROAD_DOES_NOT_FIT
			}
		}
	}

	local first = []
	local second = []
	local clear = true
	local water = land.water
	local below = CLEAR_BELOW + settings.get_way_height_clearance()
	local above = CLEAR_ABOVE + settings.get_way_height_clearance()
	local up_north = dir.to_slope(dir.north)
	local up_east = dir.to_slope(dir.east)
	local up_south = dir.to_slope(dir.south)
	local up_west = dir.to_slope(dir.west)
	foreach (key in grid_road_keys) {
		local kind = grid_kinds[key]
		local ground = zs[key]
		// the final shape
		local z = heights[kind.before]
		local end = heights[kind.after]
		local tile_slope = slope.flat
		if (z > end) {
			z = end
			tile_slope = kind.vertical ? up_north : up_west
		}
		else if (z < end) {
			tile_slope = kind.vertical ? up_south : up_east
		}
		local lowest = z
		local changes = z != ground || tile_slope != slopes[key]
		if (key in step_heights) {
			local low = step_heights[key]
			if (z != low || tile_slope != slope.flat) {
				second.append([key, z, tile_slope])
			}
			if (low != ground || slopes[key] != slope.flat) {
				first.append([key, low, slope.flat])
				lowest = low
				changes = true
			}
		}
		else if (changes) {
			first.append([key, z, tile_slope])
		}
		if (!changes) {
			continue
		}

		// A flat tile at the height of the water can become water.
		if (water != null) {
			foreach (d in [-ROW - 1, -ROW, -ROW + 1, -1, 1, ROW - 1, ROW, ROW + 1]) {
				if (key + d in water && lowest <= zs[key + d]) {
					return "There is water in the way of the grid block"
				}
			}
		}
		// read_block looked for bridges and tunnels around the ground as it is now
		if (lowest < ground || z > ground) {
			local square = square_x(ox + kind.x, oy + kind.y)
			for (local at = lowest - below; at < ground - below; at++) {
				if (square.get_tile_at_height(at)) clear = false
			}
			for (local at = z + above; at > ground + above; at--) {
				if (square.get_tile_at_height(at)) clear = false
			}
		}
	}
	if (!clear) {
		return SOMETHING_IN_THE_WAY
	}
	return { steps = steps, first = first, second = second }
}

// Put the slope changes that give the tiles these shapes in an order that the game
// accepts, without making them. shapes holds [key, height, slope]. Every tile goes as
// far as its neighbours allow, and then waits for them. zs and slopes are updated to
// the result.
// Appends { key, slope, z, dz, count } to changes: set this slope count times, first
// at the height z and then dz further each time.
// Returns how often a slope is set, or null if the land is too steep.
function order_changes(zs, slopes, shapes, changes)
{
	local total = 0
	while (shapes.len() > 0) {
		local unfinished = []
		local before = total
		foreach (shape in shapes) {
			local key = shape[0]
			local goal = shape[1]
			// A tile at the edge of the map never changes, so there are always four
			// neighbours. "least" and "most" are what they allow.
			local lowest = zs[key - ROW]
			local highest = lowest
			local z = zs[key - 1]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + 1]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + ROW]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			local least = highest - MAX_CLIFF
			local most = lowest + MAX_CLIFF

			z = zs[key]
			local tile_slope = slopes[key]
			if (z > goal) {
				// a sloped tile first becomes flat at its own height
				local to = goal < least ? least : goal
				if (tile_slope != slope.flat && z >= least && z <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = 0, count = 1 })
					slopes[key] = tile_slope = slope.flat
					total++
				}
				if (tile_slope == slope.flat && z > to && z - 1 <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = -1, count = z - to })
					total += z - to
					zs[key] = z = to
				}
			}
			else if (z < goal) {
				local to = goal > most ? most : goal
				if (z < to && z + 1 >= least) {
					changes.append({ key = key, slope = slope.all_up_slope, z = z, dz = 1, count = to - z })
					total += to - z
					slopes[key] = tile_slope = slope.flat
					zs[key] = z = to
				}
			}
			local goal_slope = shape[2]
			if (z == goal && tile_slope != goal_slope) {
				local top = goal_slope == slope.flat ? z : z + 1
				if (top >= least && top <= most) {
					changes.append({ key = key, slope = goal_slope, z = z, dz = 0, count = 1 })
					slopes[key] = tile_slope = goal_slope
					total++
				}
			}
			if (z != goal || tile_slope != goal_slope) {
				unfinished.append(shape)
			}
		}
		if (total == before) {
			return null
		}
		shapes = unfinished
	}
	return total
}

// The pieces of all roads, from a to b. A step is a piece of its own, because its
// road cannot climb the cliffs at its ends.
function cut_roads(steps)
{
	if (steps.len() == 0) {
		return grid_roads
	}
	local pieces = []
	foreach (road in grid_roads) {
		local vertical = road.a.x == road.b.x
		local dx = vertical ? 0 : 1
		local dy = vertical ? 1 : 0
		local start = road.a
		foreach (step in steps) {
			if (step.a.key < road.a.key || step.a.key > road.b.key) {
				continue
			}
			if (vertical ? step.a.x != road.a.x || step.b.x != road.a.x : step.a.y != road.a.y || step.b.y != road.a.y) {
				continue
			}
			local end = { x = step.a.x - dx, y = step.a.y - dy, key = tile_key(step.a.x - dx, step.a.y - dy) }
			// a junction between two steps is also part of the road that crosses
			if (end.key > start.key) {
				pieces.append({ a = start, b = end })
			}
			pieces.append(step)
			start = { x = step.b.x + dx, y = step.b.y + dy, key = tile_key(step.b.x + dx, step.b.y + dy) }
		}
		// an edge can end with a step
		if (start.key < road.b.key) {
			pieces.append({ a = start, b = road.b })
		}
	}
	return pieces
}

// The first of the named bus stops that can be built now, or null.
function pick_stop(names)
{
	local available = building_desc_x.get_available_stations(building_desc_x.station, wt_road, good_desc_x.passenger)
	foreach (name in names) {
		foreach (stop in available) {
			if (stop.get_name() == name) {
				return stop
			}
		}
	}
	return null
}

// The cheapest stop that can be built on a road now. It is only for temporary pieces, so
// it does not matter what it is for or how much fits in. A terminus cannot stand on a
// road that goes on.
function pick_road_piece()
{
	local best = null
	foreach (good in good_desc_list_x()) {
		local group = good.get_catg_index()
		foreach (desc in building_desc_x.get_available_stations(building_desc_x.station, wt_road, good)) {
			if (!desc.is_terminus() && desc.can_be_built_aboveground() && (best == null || desc.get_cost() < best.get_cost())) {
				best = desc
			}
		}
		if (group > 1) {
			break
		}
	}
	return best
}

// Prices in 1/100 credits that scripts cannot read. Removing a stop costs
// cost_multiply_remove_haus in the pakset's simuconf.tab. Clearing a tile costs less
// than this: the dearest stone in the pakset and 4 trees cost 140000.
const REMOVE_STOP_COST = 100000
const CLEAR_TILE_COST = 200000

// The most that a block can cost, in 1/100 credits. change_count is the number of
// slope changes, and piece is the temporary stop.
function block_cost(land, stop, piece, road, change_count, steps)
{
	local tile_count = grid_road_keys.len()
	// the road of a step is laid twice and removed once, 2 tiles each time
	local road_count = tile_count + 4 * steps.len()
	local removed = grid_stop_chain.len() - 4
	return change_count * command_x.slope_get_price(slope.flat)
		+ road_count * road.get_cost()
		+ tile_count * CLEAR_TILE_COST
		+ 4 * stop.get_cost()
		+ removed * (piece.get_cost() + REMOVE_STOP_COST)
		// replacing a road costs the price of the dearer one
		+ land.road_cost
}

// The price of the dearest stone in the pakset, in 1/100 credits.
const STONE_COST = 100000

// About what building a planned block costs, in 1/100 credits. It looks at every
// tile, so it is closer than block_cost, and not less than the real cost. It takes
// too many operations for a click that builds.
function estimate_cost(plan)
{
	local road_cost = plan.road.get_cost()
	local stop_cost = plan.stop.get_cost()
	local tree_cost = tree_desc_x.get_price()
	// the road of a step is removed and laid again, 2 tiles each time
	local cost = plan.change_count * command_x.slope_get_price(slope.flat)
		+ 4 * plan.steps.len() * road_cost
		+ grid_temporary_spots.len() * (plan.piece.get_cost() + REMOVE_STOP_COST)
	local freed = {}
	foreach (side in plan.freed) {
		foreach (key in side.keys) {
			freed[key] <- true
		}
	}
	foreach (key in grid_road_keys) {
		local kind = grid_kinds[key]
		local old_road = null
		foreach (object in square_x(plan.ox + kind.x, plan.oy + kind.y).get_ground_tile().get_objects()) {
			local type = object.get_type()
			if (type == mo_tree) {
				cost += tree_cost
			}
			else if (type == mo_groundobj || type == mo_moving_object) {
				cost += STONE_COST
			}
			else if (type == mo_way && object.get_waytype() == wt_road) {
				old_road = object.get_desc()
			}
		}
		if (old_road == null) {
			cost += road_cost
		}
		else if (key in freed) {
			// removing a road costs as much as laying it
			cost += old_road.get_cost() + road_cost
		}
		else if (old_road.get_name() != plan.road.get_name()) {
			// replacing a road costs the price of the dearer one
			cost += max(old_road.get_cost(), road_cost)
		}
	}
	foreach (spot in grid_stop_spots) {
		// the temporary stops are counted above
		if (!grid_kinds[spot.key].flat) {
			continue
		}
		local building = square_x(plan.ox + spot.x, plan.oy + spot.y).get_ground_tile().find_object(mo_building)
		if (building == null || building.get_desc().get_name() != plan.stop.get_name()) {
			cost += stop_cost
		}
	}
	return cost
}

// An amount in 1/100 credits as text, such as "1,480,000 credits".
function credits_text(amount)
{
	local digits = "" + (amount + 50) / 100
	local text = ""
	while (digits.len() > 3) {
		text = "," + digits.slice(-3) + text
		digits = digits.slice(0, -3)
	}
	return digits + text + " credits"
}

// Work out everything that building a block needs, without changing the map.
// ox and oy are the map coordinates of the block's tile (0,0).
// Returns a table for build_block, or an error message.
function plan_block(player, ox, oy, stop, road)
{
	local plan = shape_block(player, ox, oy, stop, road)
	if (typeof plan == "string") {
		return plan
	}
	// Only slope changes need the player to have money, but some come after the
	// roads and stops. Without changes, a player in debt can still build.
	if (plan.change_count > 0) {
		local money = player.get_current_net_wealth()
		if (plan.most_cost > money) {
			local cost = estimate_cost(plan)
			if (cost > money) {
				return "Not enough money for the grid block: it costs about " + credits_text(cost)
			}
		}
	}
	return plan
}

// The part of plan_block that does not look at the player's money.
function shape_block(player, ox, oy, stop, road)
{
	use_grid(grid_whole)
	local land = read_block(player, ox, oy, stop)
	if (land.blocked.len() > 0) {
		local err = leave_gaps(land.blocked)
		if (err != null) {
			return err
		}
		local fixed = []
		foreach (key in land.fixed) {
			if (grid_road_keys.find(key) != null) fixed.append(key)
		}
		land.fixed = fixed
	}
	foreach (spot in land.no_stops.len() > 0 ? grid_stop_spots : []) {
		if (land.no_stops.find(spot.key) != null) {
			return SOMETHING_IN_THE_WAY
		}
	}
	// A new stop could join another station instead.
	if (land.near.len() > 0 && touch_stops(land.near) && !has_stops(ox, oy)) {
		return "Another station is too close to the stops of the grid block"
	}
	local limits = null
	land.freed <- []
	if (land.fixed.len() > 0) {
		local err = free_sides(player, land, ox, oy)
		if (err != null) {
			return err
		}
		limits = fixed_limits(land)
		if (limits == null) {
			return ROAD_DOES_NOT_FIT
		}
	}
	local heights = choose_heights(land, limits)
	if (heights == null) {
		return "The edges of the grid block are too far apart in height"
	}
	local shapes = find_changes(land, heights, ox, oy)
	if (typeof shapes == "string") {
		return shapes
	}
	// order_changes updates the heights and slopes of the land
	local changes = []
	local count = order_changes(land.zs, land.slopes, shapes.first, changes)
	local step_zs = clone land.zs
	local step_changes = []
	local step_count = count == null ? null : order_changes(land.zs, land.slopes, shapes.second, step_changes)
	if (step_count == null) {
		return "The land is too steep for a grid block"
	}
	local change_count = count + step_count
	local piece = pick_road_piece()
	return {
		ox = ox,
		oy = oy,
		stop = stop,
		// the temporary stop, which is never dearer
		piece = piece,
		road = road,
		change_count = change_count,
		// the most that the block can cost
		most_cost = block_cost(land, stop, piece, road, change_count, shapes.steps),
		// the slope changes before the roads, the pairs of tiles that are steps
		// then, and the changes that make ramps of them
		changes = changes,
		steps = shapes.steps,
		// the sides whose road has to go before the land changes
		freed = land.freed,
		step_changes = step_changes,
		// the heights of the tiles while the steps are there, and at the end
		step_zs = step_zs,
		zs = land.zs,
		// the roads while the steps are there
		pieces = cut_roads(shapes.steps)
	}
}

// The game pauses a script that has no operations left. When it continues a script
// that has fewer than FULL_OPS, it adds 10000.
const FULL_OPS = 40000

// The operations that build_block needs: for the roads and stops, and for each
// slope change.
const BUILD_OPS = 3500
const CHANGE_OPS = 35

// Wait until at least FULL_OPS are saved up. While a tool is selected, the game
// saves them up between two clicks, so this rarely has to wait.
function save_operations()
{
	while (get_ops_remaining() < FULL_OPS) {
		sleep()
	}
}

// Save up almost 50000 operations, the most that the game gives.
function wait_for_operations()
{
	save_operations()
	// go just below the limit, to get 10000 more
	while (get_ops_remaining() >= FULL_OPS) {
	}
	sleep()
}

// All operations that the script has got so far. This changes only when the game
// pauses the script and adds some.
function received_operations()
{
	return get_ops_total() + get_ops_remaining()
}

// The road last built with the normal road tool.
function default_road()
{
	return way_desc_x.get_default_way_desc(wt_road)
}

// Whether the game can build this stop now, and this road on the ground.
function is_available(stop, road)
{
	local contains = function(list, desc) {
		foreach (other in list) {
			if (other.get_name() == desc.get_name()) {
				return true
			}
		}
		return false
	}
	return contains(building_desc_x.get_available_stations(building_desc_x.station, wt_road, good_desc_x.passenger), stop)
		&& contains(way_desc_x.get_available_ways(wt_road, st_flat), road)
}

// Whether the block can be built without a pause.
function has_operations(plan)
{
	return get_ops_remaining() >= BUILD_OPS + CHANGE_OPS * plan.change_count
}

// Make the changes that order_changes listed.
// Returns null, or an error message.
function change_land(player, ox, oy, changes)
{
	local pos = coord3d(0, 0, 0)
	foreach (change in changes) {
		local kind = grid_kinds[change.key]
		pos.x = ox + kind.x
		pos.y = oy + kind.y
		pos.z = change.z
		for (local i = 0; i < change.count; i++) {
			local err = command_x.set_slope(player, pos, change.slope)
			if (err != null) {
				return err
			}
			pos.z += change.dz
		}
	}
	return null
}

// Build the block that plan_block worked out. The plan knows the height of every
// tile, so nothing has to be looked up on the map.
// Returns null, or an error message.
function build_block(player, plan)
{
	local ox = plan.ox
	local oy = plan.oy
	local zs = plan.step_zs
	// Moving these costs fewer operations than making new ones for every command.
	local pos = tile_x(0, 0, 0)
	local end = coord3d(0, 0, 0)
	local move = function(pos, spot) {
		pos.x = ox + spot.x
		pos.y = oy + spot.y
		pos.z = zs[spot.key]
	}
	local build_roads = function(pieces) {
		foreach (piece in pieces) {
			move(pos, piece.a)
			move(end, piece.b)
			local err = command_x.build_road(player, pos, end, plan.road, true, true)
			if (err != null) {
				return err
			}
		}
		return null
	}

	// The junctions at the ends keep their heights, so the plan knows them already.
	local way_remover = command_x(tool_remove_way)
	foreach (side in plan.freed) {
		move(pos, side.a)
		move(end, side.b)
		local err = way_remover.work(player, pos, end, "" + wt_road)
		if (err != null) {
			return err
		}
	}

	// Once a tile has its road, it is fixed, so the land comes first.
	local err = change_land(player, ox, oy, plan.changes)
	if (err != null) {
		return err
	}
	err = build_roads(plan.pieces)
	if (err != null) {
		return err
	}

	foreach (spot in grid_stop_spots) {
		move(pos, spot)
		// only the stops that stay are on flat tiles of the grid
		err = command_x.build_station(player, pos, grid_kinds[spot.key].flat ? plan.stop : plan.piece)
		if (err != null) {
			return err
		}
	}
	local remover = command_x(tool_remover)
	foreach (spot in grid_temporary_spots) {
		move(pos, spot)
		// The tool removes one thing at a time, and a city car before the stop.
		while (pos.find_object(mo_building) != null) {
			err = remover.work(player, pos)
			if (err != null) {
				return err
			}
		}
	}
	if (plan.steps.len() == 0) {
		return null
	}

	// The stops are joined, so the steps can become ramps.
	foreach (step in plan.steps) {
		move(pos, step.a)
		move(end, step.b)
		err = way_remover.work(player, pos, end, "" + wt_road)
		if (err != null) {
			return err
		}
	}
	err = change_land(player, ox, oy, plan.step_changes)
	if (err != null) {
		return err
	}
	zs = plan.zs
	return build_roads(grid_roads)
}

// The stop and the road for the block at (ox,oy): the first available of the named
// bus stops, and the road of the road tool.
// Returns { stop, road }, or an error message.
function choose_parts(ox, oy, stop_names)
{
	local stop = pick_stop(stop_names)
	if (stop == null) {
		return "No such bus stop is available yet"
	}
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return "The grid block does not fit on the map"
	}
	local road = default_road()
	if (road == null || !is_available(stop, road)) {
		return "Choose a road on the ground with the road tool first"
	}
	return { stop = stop, road = road }
}

// The block that the last preview marked, as { x, y } of its tile (0,0), or null.
outline <- null

// Whether the game may have removed the markers of the outline.
outline_lost <- false

// Put a marker on the road tiles of the block of the last preview. Only tools with
// type=two_click have mark_tile. The game removes the markers at the next click, or when
// the player chooses another tool.
function mark_outline()
{
	foreach (key in grid_road_keys) {
		local kind = grid_kinds[key]
		mark_tile(square_x(outline.x + kind.x, outline.y + kind.y).get_ground_tile())
	}
}

// The game calls this when the player chooses the tool, after a click for which the
// script was paused, and also when the player chooses another tool. It has just removed
// all markers. Do not mark anything here: after another tool was chosen, it would stay.
function init(player)
{
	outline_lost = true
	return true
}

// The game calls this all the time while the tool is selected.
function step()
{
	if (outline_lost) {
		outline_lost = false
		if (outline != null) {
			mark_outline()
		}
	}
}

// The game asks this for every click. 1 means that one click is enough.
function is_valid_pos(player, pos, start)
{
	return 1
}

// Show a text in the news line at the bottom of the screen. The game also puts it in
// the list of messages, with the place.
function show_news(player, text, pos)
{
	gui.add_message_at(player, text, pos)
}

// Mark the road tiles of the block, show in the news line about what the block
// costs, and build nothing.
// Returns null, or why the block cannot be built.
function preview_block(player, ox, oy, stop_names)
{
	local parts = choose_parts(ox, oy, stop_names)
	if (typeof parts == "string") {
		return parts
	}
	local plan = shape_block(player, ox, oy, parts.stop, parts.road)
	if (typeof plan == "string") {
		return plan
	}
	outline = { x = ox, y = oy }
	mark_outline()
	local middle = square_x(ox + GRID_STEP / 2, oy + GRID_STEP / 2).get_ground_tile()
	show_news(player, "Grid block: about " + credits_text(estimate_cost(plan)), middle)
	return null
}

// What a click on the tile at pos does: build its block, or only show a preview if
// Ctrl is pressed. With Shift, the block is turned by 90 degrees. On a Mac, the Command key counts as Ctrl.
// Returns null, or an error message.
function click_grid_block(player, pos, keys, stop_names)
{
	outline = null
	local turned = (keys & shift_pressed) != 0
	if ((keys & ctrl_pressed) == 0) {
		return build_grid_block(player, pos, stop_names, turned)
	}
	prepare_grid(turned)
	return preview_block(player, pos.x / GRID_STEP * GRID_STEP, pos.y / GRID_STEP * GRID_STEP, stop_names)
}

// Build the block that the tile at pos belongs to, with the first available of
// the named bus stops. turned says whether the block is turned by 90 degrees.
// Returns null, or an error message.
function build_grid_block(player, pos, stop_names, turned)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	prepare_grid(turned)
	save_operations()
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan
		// is good if there was no pause since here.
		local received = received_operations()
		local parts = choose_parts(ox, oy, stop_names)
		if (typeof parts == "string") {
			return parts
		}
		local plan = plan_block(player, ox, oy, parts.stop, parts.road)
		local refused = typeof plan == "string"
		// Look for a pause last: one could come before has_operations, but not after
		// it, because then enough operations are left.
		if ((refused || has_operations(plan)) && received_operations() == received) {
			return refused ? plan : build_block(player, plan)
		}
		if (waited) {
			return refused ? plan : "The grid block is too much to build in one go"
		}
		// Plan again with as many operations as possible.
		wait_for_operations()
		waited = true
	}
}
