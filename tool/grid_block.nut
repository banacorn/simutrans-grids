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

function is_road_tile(x, y)
{
	return x % 6 == 0 || y % 3 == 0
}

// Junctions, corners and stops have to be flat. Every other road tile can be a
// ramp.
function is_flat_tile(x, y)
{
	return (x % 6 == 0 && y % 3 == 0) || is_permanent_stop(x, y)
}

// Whether the road on a tile that is not a junction runs from north to south.
function is_vertical(x, y)
{
	return x % 6 == 0
}

// The tiles of a block and of the ring of tiles around it, in one row.
const ROW = 15

// The key of a tile of the block, or of the ring of tiles around it.
function tile_key(x, y)
{
	return (y + 1) * ROW + x + 1
}

// Facts about the grid that are the same for every block. prepare_grid works them
// out on the first click, because the game cannot pause a script while it loads.
// Tiles are named by their tile_key, and points by their place in grid_points.
//
// The road tiles by key, and null for all other tiles:
//   flat            whether it has to be flat
//   vertical        whether its road runs from north to south
//   before, after   the points at the two ends of its road, north or west first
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

// { i, j, n }: n ramps lead from the flat tile i to the flat tile j. In this order,
// one pass carries a limit on the height of any flat tile to all the others.
grid_links <- null

// The pairs of grid_pairs, with the points before, between and after their two tiles
// a and b.
grid_pair_points <- null

// The places of the stops, and of the stops that do not stay, as { x, y, key }.
grid_stop_spots <- null
grid_temporary_spots <- null

// The whole roads, from a to b.
grid_roads <- null

function prepare_grid()
{
	if (grid_kinds != null) {
		return
	}
	local kinds = array(ROW * ROW)
	local points = []
	local add_tile = function(x, y, flat, vertical, before, after) {
		kinds[tile_key(x, y)] = {
			x = x, y = y, flat = flat, vertical = vertical, before = before, after = after
		}
	}

	// the flat tiles: junctions, corners and the stops that stay
	local flat_xs = [[0, 6, 12], [0, 3, 6, 9, 12], [0, 6, 12], [0, 3, 6, 9, 12], [0, 6, 12]]
	local point_at = {}
	foreach (row, xs in flat_xs) {
		foreach (x in xs) {
			local i = points.len()
			point_at[tile_key(x, 3 * row)] <- i
			points.append({ key = tile_key(x, 3 * row), side = 0 })
			add_tile(x, 3 * row, true, false, i, i)
		}
	}

	// the ramps between two flat tiles, from (x,y) to the east or south
	local short_roads = []
	local long_roads = []
	local add_ramps = function(x, y, dx, dy, count) {
		local first = point_at[tile_key(x, y)]
		local last = point_at[tile_key(x + (count + 1) * dx, y + (count + 1) * dy)]
		local before = first
		for (local i = 1; i <= count; i++) {
			local after = last
			if (i < count) {
				after = points.len()
				points.append({ key = tile_key(x + i * dx, y + i * dy), side = dx == 0 ? SIDE_SOUTH : SIDE_EAST })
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
		return { i = first, j = last, n = count }
	}
	local back = @(link) { i = link.j, j = link.i, n = link.n }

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

	grid_points = points
	grid_short_roads = short_roads
	grid_long_roads = long_roads
	grid_links = links
	grid_road_keys = []
	foreach (key, kind in kinds) {
		if (kind != null) {
			grid_road_keys.append(key)
		}
	}
	local spot = @(p) { x = p[0], y = p[1], key = tile_key(p[0], p[1]) }
	grid_stop_spots = grid_stop_chain.map(spot)
	grid_temporary_spots = grid_stop_chain.filter(@(i, p) !is_permanent_stop(p[0], p[1])).map(spot)
	grid_roads = []
	foreach (x in grid_road_xs) {
		grid_roads.append({ a = spot([x, 0]), b = spot([x, GRID_STEP]) })
	}
	foreach (y in grid_road_ys) {
		grid_roads.append({ a = spot([0, y]), b = spot([GRID_STEP, y]) })
	}
	grid_pair_points = []
	foreach (pair in grid_pairs) {
		local a = spot(pair[0])
		local b = spot(pair[1])
		grid_pair_points.append({
			a = a, b = b, before = kinds[a.key].before, middle = kinds[a.key].after, after = kinds[b.key].after
		})
	}
	// last, because it shows that all of this is done
	grid_kinds = kinds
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

// The tiles of the block that get a stop, also those where it does not stay.
grid_stop_tiles <- {}
foreach (p in grid_stop_chain) {
	grid_stop_tiles[tile_key(p[0], p[1])] <- true
}

// Those tiles and all tiles that touch them, as [x, y].
grid_stop_surroundings <- {}
foreach (p in grid_stop_chain) {
	for (local y = p[1] - 1; y <= p[1] + 1; y++) {
		for (local x = p[0] - 1; x <= p[0] + 1; x++) {
			grid_stop_surroundings[tile_key(x, y)] <- [x, y]
		}
	}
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

// Whether something on the road tile (x,y) of the block would keep the game from
// building there.
function is_in_the_way(player, tile, x, y, stop)
{
	local gets_stop = tile_key(x, y) in grid_stop_tiles
	// neither a junction nor a stop
	local plain = !gets_stop && !is_flat_tile(x, y)
	local along = is_vertical(x, y) ? dir.northsouth : dir.eastwest
	local dirs = tile.get_way_dirs(wt_road)
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type in harmless_objects && (harmless_objects[type] || !gets_stop)) {
			continue
		}
		if (type == mo_way && object.get_waytype() == wt_road) {
			// A stop cannot be built on another company's road. Player 1 is the
			// public player.
			local owner = object.get_owner()
			if (gets_stop && owner.is_valid() && owner.nr != player.nr && owner.nr != 1) {
				return true
			}
			continue
		}
		// another way, if the road already crosses it
		if ((type == mo_way || type == mo_crossing) && plain && dirs == along
			&& tile.find_object(mo_crossing) != null) {
			continue
		}
		// the player's own stop, if the road already goes straight through it
		if (type == mo_building && dirs == along && tile.get_halt() != null
			&& object.get_owner().nr == player.nr) {
			local desc = object.get_desc()
			local can_stay = desc.get_name() == stop.get_name() || desc.get_capacity() < stop.get_capacity()
			if (plain || (is_permanent_stop(x, y) && can_stay)) {
				continue
			}
		}
		return true
	}
	// A stop cannot be built on a junction.
	return gets_stop && (dirs & ~along) != 0
}

// Whether the four stops would not become one station. Either they are all there
// as one station, or there is no station that a new stop could join instead.
function has_other_station(player, ox, oy)
{
	local halt_at = @(x, y) square_x(ox + x, oy + y).get_ground_tile().get_halt()
	local first = halt_at(3, 3)
	if (first != null) {
		foreach (p in [[9, 3], [3, 9], [9, 9]]) {
			local halt = halt_at(p[0], p[1])
			if (halt == null || halt.id != first.id) {
				return true
			}
		}
		return false
	}
	foreach (p in grid_stop_surroundings) {
		// at any height, because the game joins stops at any height
		if (square_x(ox + p[0], oy + p[1]).get_player_halt(player) != null) {
			return true
		}
	}
	return false
}

// Look for things that the game would not build the block with.
// Returns null, or an error message.
function find_obstacle(player, ox, oy, stop)
{
	foreach (p in grid_road_tiles) {
		local tile = square_x(ox + p[0], oy + p[1]).get_ground_tile()
		if (tile.is_water()) {
			return "There is water in the way of the grid block"
		}
		if (is_in_the_way(player, tile, p[0], p[1], stop)) {
			return "Something is in the way of the grid block"
		}
	}
	if (has_other_station(player, ox, oy)) {
		return "Another station is too close to the stops of the grid block"
	}
	return null
}

// The heights at which a bridge or tunnel would be too close to each road tile, as
// [x, y, lowest, highest, height of the ground]. They are a little generous, because
// slopes take up height too.
function clear_heights(land, step_shapes, shapes)
{
	local clearance = settings.get_way_height_clearance()
	local heights = []
	foreach (key, shape in shapes) {
		local ground = land[key].z
		local step = step_shapes[key].z
		local lowest = min(ground, min(shape.z, step)) - clearance - 2
		local highest = max(ground, max(shape.z, step)) + clearance + 1
		heights.append([shape.x, shape.y, lowest, highest, ground])
	}
	return heights
}

// Whether there is a bridge or tunnel at one of the heights from clear_heights.
function lacks_clearance(ox, oy, heights)
{
	foreach (h in heights) {
		local square = square_x(ox + h[0], oy + h[1])
		for (local z = h[2]; z <= h[3]; z++) {
			if (z != h[4] && square.get_tile_at_height(z) != null) {
				return true
			}
		}
	}
	return false
}

// The price of the road on a tile, or 0.
function road_cost(tile)
{
	local road = tile.get_way(wt_road)
	return road == null ? 0 : road.get_desc().get_cost()
}

// Every tile of the block and of the ring around it: its height and slope, the price
// of its road, and whether it is water or fixed. The game does not reshape a tile at
// the edge of the map, nor one with a road straight through it.
// ox and oy are the map coordinates of the block's tile (0,0).
function read_land(ox, oy)
{
	local land = {}
	local size = world.get_size()
	for (local y = -1; y <= GRID_STEP + 1; y++) {
		for (local x = -1; x <= GRID_STEP + 1; x++) {
			if (square_x(ox + x, oy + y).is_valid()) {
				local square = square_x(ox + x, oy + y)
				local tile = square.get_ground_tile()
				// Read once: the game can pause the script in between.
				local has_ways = tile.has_ways()
				local at_edge = tile.x == 0 || tile.y == 0 || tile.x == size.x - 1 || tile.y == size.y - 1
				land[tile_key(x, y)] <- {
					z = tile.z,
					slope = tile.get_slope(),
					water = tile.is_water(),
					has_ways = has_ways,
					road_cost = road_cost(tile),
					square = square,
					fixed = at_edge || has_ways
				}
			}
		}
	}
	return land
}

function road_tiles()
{
	local tiles = []
	for (local y = 0; y <= GRID_STEP; y++) {
		for (local x = 0; x <= GRID_STEP; x++) {
			if (is_road_tile(x, y)) {
				tiles.append([x, y])
			}
		}
	}
	return tiles
}

grid_road_tiles <- road_tiles()

// The heights that the fixed tiles allow for each point, as { high, low }.
// Returns null if a fixed tile does not have a shape that the block can use.
function fixed_limits(land)
{
	local high = array(grid_points.len(), NO_LIMIT)
	local low = array(grid_points.len(), -NO_LIMIT)
	foreach (key in grid_road_keys) {
		if (!land[key].fixed) {
			continue
		}
		local kind = grid_kinds[key]
		local first = land[key].z
		local second = first
		local tile_slope = land[key].slope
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
	// 2. The flat tiles follow each other.
	foreach (link in grid_links) {
		local i = link.i
		local j = link.j
		local n = link.n
		local z = high[i] + n
		if (high[j] > z) high[j] = z
		z = low[i] - n
		if (low[j] < z) low[j] = z
	}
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
// limits: the result of fixed_limits.
// Returns null if the fixed tiles are too far apart in height.
function choose_heights(land, limits)
{
	local heights = []
	foreach (point in grid_points) {
		local key = point.key
		local z = land[key].z
		// An edge that is not level counts as its middle, rounded down. The slope
		// holds the height of each corner as a digit in base 3, south-west first and
		// then south-east and north-east.
		local corners = land[key].slope
		if (point.side && corners) {
			z += ((point.side == SIDE_SOUTH ? corners : corners / 9) % 3 + corners / 3 % 3) / 2
		}
		heights.append(z)
	}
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

	// Lowering what is too high and raising what is too low both give usable ramps,
	// and so does the middle of the two.
	local raised = clone heights
	limit_ramps(heights, raised)
	foreach (i, z in raised) {
		heights[i] = (heights[i] + z) >> 1
	}
	return heights
}

// The shape of every road tile, for these heights of the points.
function road_shapes(heights)
{
	local shapes = {}
	foreach (key in grid_road_keys) {
		local kind = grid_kinds[key]
		local shape = ramp_shape([heights[kind.before], heights[kind.after]], kind.vertical)
		shapes[key] <- { x = kind.x, y = kind.y, z = shape.z, slope = shape.slope }
	}
	return shapes
}

// The entries of grid_pair_points that will not be two flat tiles at the same
// height. Stops cannot be built on ramps, so these pairs are steps first: flat, with
// cliffs around them.
function find_steps(heights)
{
	return grid_pair_points.filter(@(i, pair) heights[pair.before] != heights[pair.middle]
		|| heights[pair.middle] != heights[pair.after])
}

// The shapes of the tiles while the steps are there.
function add_steps(shapes, steps)
{
	local result = clone shapes
	foreach (step in steps) {
		local z = min(shapes[step.a.key].z, shapes[step.b.key].z)
		foreach (spot in [step.a, step.b]) {
			result[spot.key] = { x = spot.x, y = spot.y, z = z, slope = slope.flat }
		}
	}
	return result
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
		pieces.append({ a = start, b = road.b })
	}
	return pieces
}

// Whether a tile would change to a shape at or below water that touches it. A flat
// tile at the height of the water can become water.
function reaches_water(land, shapes)
{
	foreach (key, shape in shapes) {
		if (land[key].z == shape.z && land[key].slope == shape.slope) {
			continue
		}
		for (local y = shape.y - 1; y <= shape.y + 1; y++) {
			for (local x = shape.x - 1; x <= shape.x + 1; x++) {
				local near = tile_key(x, y)
				if (near in land && land[near].water && shape.z <= land[near].z) {
					return true
				}
			}
		}
	}
	return false
}

// List the slope changes that give the tiles these shapes, without making them.
// Each is [x, y, slope]. Every tile changes by one step at a time, so that it does
// not get too far ahead of its neighbours. land is updated to the result.
// Returns null if the land is too steep.
function plan_changes(land, shapes)
{
	local changes = []
	local waiting = shapes.values()
	while (waiting.len() > 0) {
		local unfinished = []
		local progress = false
		foreach (shape in waiting) {
			local now = land[tile_key(shape.x, shape.y)]
			if (now.z == shape.z && now.slope == shape.slope) {
				progress = true
				continue
			}
			unfinished.append(shape)

			local next = { z = shape.z, slope = shape.slope }
			local change = shape.slope
			if (now.z < shape.z) {
				next = { z = now.z + 1, slope = slope.flat }
				change = slope.all_up_slope
			}
			else if (now.z > shape.z) {
				// a sloped tile first becomes flat at its own height
				next = { z = now.slope == slope.flat ? now.z - 1 : now.z, slope = slope.flat }
				change = slope.all_down_slope
			}

			local allowed = true
			foreach (d in [[0, -1], [1, 0], [0, 1], [-1, 0]]) {
				local key = tile_key(shape.x + d[0], shape.y + d[1])
				local top = next.slope == slope.flat ? next.z : next.z + 1
				if (key in land && abs(land[key].z - top) > MAX_CLIFF) {
					allowed = false
				}
			}
			if (allowed) {
				land[tile_key(shape.x, shape.y)] = next
				changes.append([shape.x, shape.y, change])
				progress = true
			}
		}
		if (!progress) {
			return null
		}
		waiting = unfinished
	}
	return changes
}

// Make the changes that plan_changes listed.
// Returns null, or an error message.
function change_land(player, ox, oy, changes)
{
	foreach (c in changes) {
		local tile = square_x(ox + c[0], oy + c[1]).get_ground_tile()
		local err = command_x.set_slope(player, tile, c[2])
		if (err != null) {
			return err
		}
	}
	return null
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

// Prices in 1/100 credits that scripts cannot read. Removing a stop costs
// cost_multiply_remove_haus in the pakset's simuconf.tab. Clearing a tile costs less
// than this: the dearest stone in the pakset and 4 trees cost 140000.
const REMOVE_STOP_COST = 100000
const CLEAR_TILE_COST = 200000

// The most that a block can cost, in 1/100 credits. change_count is the number of
// slope changes.
function block_cost(land, stop, road, change_count, steps)
{
	local tiles = grid_road_tiles
	// the road of a step is laid twice and removed once, 2 tiles each time
	local road_count = tiles.len() + 4 * steps.len()
	local removed = grid_stop_chain.len() - 4
	local cost = change_count * command_x.slope_get_price(slope.flat)
		+ road_count * road.get_cost()
		+ tiles.len() * CLEAR_TILE_COST
		+ grid_stop_chain.len() * stop.get_cost()
		+ removed * REMOVE_STOP_COST
	// replacing a road costs the price of the dearer one
	foreach (p in tiles) {
		cost += land[tile_key(p[0], p[1])].road_cost
	}
	return cost
}

// Work out everything that building a block needs, without changing the map.
// ox and oy are the map coordinates of the block's tile (0,0).
// Returns a table for is_current and build_block, or an error message.
function plan_block(player, ox, oy, stop, road)
{
	local err = find_obstacle(player, ox, oy, stop)
	if (err != null) {
		return err
	}
	local land = read_land(ox, oy)
	local limits = fixed_limits(land)
	if (limits == null) {
		return "A road or the map edge does not fit the grid block"
	}
	local heights = choose_heights(land, limits)
	if (heights == null) {
		return "The edges of the grid block are too far apart in height"
	}
	local shapes = road_shapes(heights)
	local steps = find_steps(heights)
	foreach (step in steps) {
		if (land[step.a.key].fixed || land[step.b.key].fixed) {
			return "A road or the map edge does not fit the grid block"
		}
	}
	local step_shapes = add_steps(shapes, steps)
	if (reaches_water(land, step_shapes) || reaches_water(land, shapes)) {
		return "There is water in the way of the grid block"
	}
	local clear = clear_heights(land, step_shapes, shapes)
	if (lacks_clearance(ox, oy, clear)) {
		return "Something is in the way of the grid block"
	}
	// a copy, because plan_changes updates it
	local planned = clone land
	local changes = plan_changes(planned, step_shapes)
	local step_changes = changes == null ? null : plan_changes(planned, shapes)
	if (step_changes == null) {
		return "The land is too steep for a grid block"
	}
	// Only slope changes need the player to have money, but some come after the
	// roads and stops. Without changes, a player in debt can still build.
	local change_count = changes.len() + step_changes.len()
	local cost = change_count == 0 ? 0 : block_cost(land, stop, road, change_count, steps)
	if (cost > 0 && cost > player.get_current_net_wealth()) {
		return "Not enough money for the grid block"
	}
	return {
		ox = ox,
		oy = oy,
		stop = stop,
		road = road,
		land = land,
		clear = clear,
		cost = cost,
		// the slope changes before the roads, the pairs of tiles that are steps
		// then, and the changes that make ramps of them
		changes = changes,
		steps = steps,
		step_changes = step_changes,
		// the roads while the steps are there
		pieces = cut_roads(steps)
	}
}

// The game pauses a script that has no operations left. When it continues a script
// that has fewer than FULL_OPS, it adds 10000.
const FULL_OPS = 40000

// The operations that build_block needs: for the roads and stops, and for each
// slope change. It has to start with at least MIN_OPS: a script that was paused a
// moment ago has fewer, and then something could have changed during the pause.
const BUILD_OPS = 3500
const CHANGE_OPS = 35
const MIN_OPS = 10001

// Save up almost 50000 operations, so that the game does not pause the script
// while it builds.
function wait_for_operations()
{
	while (get_ops_remaining() < FULL_OPS) {
		sleep()
	}
	// go just below the limit, to get 10000 more
	while (get_ops_remaining() >= FULL_OPS) {
	}
	sleep()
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

// Whether nothing has changed since the block was planned. This has to be quick:
// building starts right after it, with the same saved operations.
function is_current(player, plan)
{
	if (!is_available(plan.stop, plan.road) || (plan.cost > 0 && plan.cost > player.get_current_net_wealth())) {
		return false
	}
	foreach (old in plan.land) {
		local tile = old.square.get_ground_tile()
		if (tile.z != old.z || tile.get_slope() != old.slope || tile.is_water() != old.water
			|| tile.has_ways() != old.has_ways || (old.has_ways && road_cost(tile) != old.road_cost)) {
			return false
		}
	}
	return find_obstacle(player, plan.ox, plan.oy, plan.stop) == null
		&& !lacks_clearance(plan.ox, plan.oy, plan.clear)
}

// Whether the block can be built without a pause.
function has_operations(plan)
{
	local needed = BUILD_OPS + CHANGE_OPS * (plan.changes.len() + plan.step_changes.len())
	return get_ops_remaining() >= max(needed, MIN_OPS)
}

// Build the block that plan_block worked out.
// Returns null, or an error message.
function build_block(player, plan)
{
	local ox = plan.ox
	local oy = plan.oy
	local tile = @(spot) square_x(ox + spot.x, oy + spot.y).get_ground_tile()
	local build_roads = function(pieces) {
		foreach (piece in pieces) {
			local start = tile(piece.a)
			local end = tile(piece.b)
			local err = command_x.build_road(player, start, end, plan.road, true, true)
			if (err != null) {
				return err
			}
		}
		return null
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
		err = command_x.build_station(player, tile(spot), plan.stop)
		if (err != null) {
			return err
		}
	}
	local remover = command_x(tool_remover)
	foreach (spot in grid_temporary_spots) {
		// The tool removes one thing at a time, and a city car before the stop.
		while (tile(spot).find_object(mo_building) != null) {
			err = remover.work(player, tile(spot))
			if (err != null) {
				return err
			}
		}
	}
	if (plan.steps.len() == 0) {
		return null
	}

	// The stops are joined, so the steps can become ramps.
	local way_remover = command_x(tool_remove_way)
	foreach (step in plan.steps) {
		local start = tile(step.a)
		local end = tile(step.b)
		err = way_remover.work(player, start, end, "" + wt_road)
		if (err != null) {
			return err
		}
	}
	err = change_land(player, ox, oy, plan.step_changes)
	if (err != null) {
		return err
	}
	return build_roads(grid_roads)
}

// Build the block that the tile at pos belongs to, with the first available of
// the named bus stops.
// Returns null, or an error message.
function build_grid_block(player, pos, stop_names)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	prepare_grid()
	// If something changes while the tool plans and waits, it plans again.
	while (true) {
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
		local plan = plan_block(player, ox, oy, stop, road)
		if (typeof plan == "string") {
			return plan
		}
		wait_for_operations()
		if (!is_current(player, plan)) {
			continue
		}
		if (!has_operations(plan)) {
			return "The grid block is too much to build in one go"
		}
		return build_block(player, plan)
	}
}
