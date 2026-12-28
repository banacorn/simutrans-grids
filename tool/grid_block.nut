// Builds one block of the grid. grids.md describes the layout.
// Shared by the grid tools: each tool.nut includes this file.

// Neighbouring blocks share their outer road, so blocks repeat every 12 tiles.
const GRID_STEP = 12

grid_road_xs <- [0, 6, 12]
grid_road_ys <- [0, 3, 6, 9, 12]

// The two rows of platforms of a train station run from 2 to 10, on these columns. Turned,
// x and y are swapped.
station_platform_columns <- [4, 8]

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
// The road tiles by row: row 0 is the ring above the block, and is empty. For a road tile:
//   flat, junction  whether it has to be flat, and whether it is a junction or corner
//   out             sides of the block touching the tile, as direction bits
//   vertical        whether its road runs from north to south
//   before, after   the points at the two ends of its road, north or west first
grid_rows <- null
// the same tiles in one list by key, null on tiles without a road
grid_kinds <- null
grid_road_keys <- null
// The road tiles between flat points, without the gaps.
grid_ramps <- null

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
	// The loops work on the unturned grid. Turning swaps the two strides.
	local east = turned ? ROW : 1
	local south = turned ? 1 : ROW
	local origin = tile_key(0, 0)
	local kinds = array(ROW * ROW)
	local points = []
	// the flat tiles: junctions, corners and the places for stops
	local flat_xs = [grid_road_xs, grid_road_ys, grid_road_xs, grid_road_ys, grid_road_xs]
	foreach (row, xs in flat_xs) {
		foreach (x in xs) {
			local i = points.len()
			local key = origin + x * east + 3 * row * south
			points.append({ key = key, side = 0 })
			local junction = x % 6 == 0
			local tx = turned ? 3 * row : x
			local ty = turned ? x : 3 * row
			local out = (ty == 0 ? dir.north : 0) | (tx == GRID_STEP ? dir.east : 0)
				| (ty == GRID_STEP ? dir.south : 0) | (tx == 0 ? dir.west : 0)
			kinds[key] = { key = key, x = tx, y = ty, flat = true, junction = junction,
				out = out, vertical = turned, before = i, after = i }
		}
	}

	// the ramps between two flat tiles, from (x,y) to the east or south
	local short_roads = []
	local long_roads = []
	local add_ramps = function(x, y, down, count) {
		local start = origin + x * east + y * south
		local vertical = down != turned
		local step = vertical ? ROW : 1
		local side = vertical ? SIDE_SOUTH : SIDE_EAST
		local tx = turned ? y : x
		local ty = turned ? x : y
		local finish = start + (count + 1) * step
		// Ramps touch only the sides common to both endpoints.
		local out = kinds[start].out & kinds[finish].out
		local first = kinds[start].before
		local last = kinds[finish].before
		local before = first
		for (local i = 1; i <= count; i++) {
			local key = start + i * step
			local after = last
			if (i < count) {
				after = points.len()
				points.append({ key = key, side = side })
			}
			if (vertical) ty++
			else tx++
			kinds[key] = { key = key, x = tx, y = ty, flat = false, junction = false,
				out = out, vertical = vertical, before = before, after = after }
			before = after
		}
		local edge = points.len() - 1
		if (count == 2) {
			short_roads.append({ i = first, j = last, m = edge })
		}
		else {
			long_roads.append({ i = first, j = last, p = edge - 3, q = edge - 2, r = edge - 1, s = edge })
		}
		return { i = first, j = last, n = count, key = start + step }
	}
	local back = @(link) { i = link.j, j = link.i, n = link.n, key = link.key }

	// Each row of roads goes east and then west, and the rows go south and then north.
	local across = []
	local down = []
	foreach (row, xs in flat_xs) {
		local links = []
		for (local i = 1; i < xs.len(); i++) {
			links.append(add_ramps(xs[i - 1], 3 * row, false, xs[i] - xs[i - 1] - 1))
		}
		for (local i = links.len() - 1; i >= 0; i--) {
			links.append(back(links[i]))
		}
		across.append(links)
		if (row < 4) {
			local links_south = []
			foreach (x in grid_road_xs) {
				links_south.append(add_ramps(x, 3 * row, true, 2))
			}
			down.append(links_south)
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
	local rows = [[]] // row 0 is the ring above the block
	local other = []
	local ramps = []
	// Visit only roads, in tile order. Between full rows only the
	// north-south roads cross the row.
	local columns = turned ? grid_road_ys : grid_road_xs
	local spacing = turned ? grid_road_xs[1] : grid_road_ys[1]
	local full = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
	local ring = [-1, GRID_STEP + 1]
	local across_ring = [-1]
	across_ring.extend(full)
	across_ring.append(GRID_STEP + 1)
	local between = [-1]
	foreach (x in full) {
		if (columns.find(x) == null) between.append(x)
	}
	between.append(GRID_STEP + 1)
	other.append(across_ring)
	for (local y = 0; y <= GRID_STEP; y++) {
		local row = []
		local start = tile_key(0, y)
		local xs = y % spacing == 0 ? full : columns
		foreach (x in xs) {
			local key = start + x
			local kind = kinds[key]
			row.append(kind)
			road_keys.append(key)
			if (!kind.flat) ramps.append(kind)
		}
		rows.append(row)
		other.append(xs == full ? ring : between)
	}
	other.append(across_ring)
	// Walk each line by key.
	local roads = []
	foreach (x in grid_road_xs) {
		local start = origin + x * east
		roads.append({ a = kinds[start], b = kinds[start + GRID_STEP * south] })
	}
	local edges = []
	foreach (y in grid_road_ys) {
		local start = origin + y * south
		roads.append({ a = kinds[start], b = kinds[start + GRID_STEP * east] })
		foreach (x in [0, 6]) {
			local a = start + x * east
			edges.append({ a = kinds[a], b = kinds[a + 6 * east],
				keys = [a + east, a + 2 * east, a + 3 * east, a + 4 * east, a + 5 * east] })
		}
	}
	local sides = []
	foreach (x in grid_road_xs) {
		local a = origin + x * east
		foreach (y in [0, 3, 6, 9]) {
			edges.append({ a = kinds[a], b = kinds[a + 3 * south], keys = [a + south, a + 2 * south] })
			if (x != 6 && y % 6 == 0) {
				sides.append({ a = kinds[a], b = kinds[a + 6 * south], middle = a + 3 * south,
					keys = [a + south, a + 2 * south, a + 3 * south, a + 4 * south, a + 5 * south] })
			}
			a += 3 * south
		}
	}
	made = {
		rows = rows, other = other, ramps = ramps, kinds = kinds, road_keys = road_keys, points = points,
		short_roads = short_roads, long_roads = long_roads, links = links,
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
	grid_ramps = made.ramps
	grid_points = made.points
	grid_short_roads = made.short_roads
	grid_long_roads = made.long_roads
	grid_links = made.links
	grid_roads = made.roads
	grid_sides = made.sides
	grid_edges = made.edges
}

// Take the edges with a blocked tile or end out of the grid, until the next use_grid.
// blocked holds the keys of the tiles where no road can be built, with the reasons.
// outward holds the keys of the tiles at the edge of the block whose road already
// leaves the block.
// Returns null, or an error message.
function leave_gaps(blocked, outward = {})
{
	// A road leaving the block counts as one more edge at its junction.
	local meeting = array(ROW * ROW, 0)
	foreach (key, leaves in outward) meeting[key] = 1
	local edges = []
	foreach (edge in grid_edges) {
		if (edge.a.key in blocked || edge.b.key in blocked) continue
		local free = true
		foreach (key in edge.keys) {
			if (key in blocked) free = false
		}
		if (free) {
			edges.append(edge)
			meeting[edge.a.key]++
			meeting[edge.b.key]++
		}
	}
	// Dropping a dead end can leave another one. Keep the order of the other edges.
	local dropped = true
	while (dropped) {
		dropped = false
		for (local i = edges.len() - 1; i >= 0; i--) {
			local edge = edges[i]
			if (meeting[edge.a.key] == 1 || meeting[edge.b.key] == 1) {
				meeting[edge.a.key]--
				meeting[edge.b.key]--
				edges.remove(i)
				dropped = true
			}
		}
	}
	// the tiles that still get a road
	local built = {}
	foreach (edge in edges) {
		built[edge.a.key] <- true
		built[edge.b.key] <- true
		foreach (key in edge.keys) {
			built[key] <- true
		}
	}
	if (edges.len() == 0) {
		foreach (key in grid_road_keys) {
			if (key in blocked) return blocked[key]
		}
	}

	local road_keys = []
	local ramps = []
	foreach (key in grid_road_keys) {
		if (key in built) {
			road_keys.append(key)
			local kind = grid_kinds[key]
			if (!kind.flat) ramps.append(kind)
		}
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
	grid_road_keys = road_keys
	grid_ramps = ramps
	grid_short_roads = short_roads
	grid_long_roads = long_roads
	grid_links = links
	grid_sides = sides
	grid_edges = edges
	grid_roads = edges
	return null
}

// The objects that can be on a road tile without being in the way: always if true,
// and only where no stop goes if false. The tool that removes the temporary stops would
// remove a sign first. Everything that is not listed is in the way, so that nothing can
// be forgotten.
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

// The name of the border posts of pak192.comic, which the game treats as a kind of track.
const POSTS_NAME = "posts"

// Whether the tile has border posts of the player.
function has_own_posts(player, tile)
{
	local way = tile.get_way(wt_rail)
	if (way == null || way.get_desc().get_name() != POSTS_NAME) {
		return false
	}
	local owner = way.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr
}

// What else can be on a tile with border posts, besides the harmless objects, because the way
// remover of the game takes the posts and leaves it. An aircraft is there while it flies over.
kept_over_posts <- {
	[mo_way] = true,
	[mo_powerline] = true,
	[mo_pillar] = true,
	[mo_airplane] = true
}

// Whether the tile has border posts of the player with nothing built on them. The way remover
// of the game would also take a station, a signal or an overhead wire. It leaves a marker, but
// it refuses a tile with a marker of another player.
function has_loose_posts(player, tile)
{
	if (!has_own_posts(player, tile)) {
		return false
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type == mo_label) {
			// Player 1 is the public player, who may remove everything.
			if (player.nr != 1 && object.get_owner().nr != player.nr) return false
		}
		else if (!(type in kept_over_posts) && (!(type in harmless_objects) || !harmless_objects[type])) return false
	}
	return true
}

// Whether the tile can get posts. A marker is not in their way, and a city would remove it.
// Whatever else is on a tile stays, and keeps the city from building there too, or is the
// city's already.
function is_free(tile)
{
	if (tile.is_water()) {
		return false
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type != mo_label && (!(type in harmless_objects) || !harmless_objects[type])) return false
	}
	return true
}

// Whether the tile (x,y) is at the edge of the map. The game does not reshape it, and no city
// builds there.
function is_map_edge(x, y)
{
	local size = world.get_size()
	return x == 0 || y == 0 || x == size.x - 1 || y == size.y - 1
}

// Add the tiles between the roads of the block at (ox,oy) that have border posts of the player
// with nothing built on them to the list posts. Every click does this, so it is written for few
// script operations.
function add_slot_posts(player, ox, oy, posts)
{
	local rail = wt_rail
	// Moving this costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	local other = grid_whole.other
	for (local row = 1; row <= GRID_STEP + 1; row++) {
		square.y = oy + row - 1
		// the first and the last column are the ring around the block
		foreach (dx in other[row].slice(1, -1)) {
			square.x = ox + dx
			if (square.get_ground_tile().has_way(rail)) {
				local tile = square.get_ground_tile()
				if (has_loose_posts(player, tile)) posts.append(tile)
			}
		}
	}
}

// What something on a road tile keeps the game from building there.
const NO_STOP = 1
const NO_ROAD = 2

// Look for something in the way on a road tile of the block. kind is its entry in
// grid_kinds, and gets_stop says whether a stop goes there too. Returns NO_ROAD, NO_STOP
// if only a stop cannot be built, or 0.
function find_obstacle(player, tile, kind, gets_stop = false)
{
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
		if ((type == mo_way || type == mo_crossing) && !kind.junction && dirs == along
			&& tile.find_object(mo_crossing) != null) {
			if (gets_stop) found = NO_STOP
			continue
		}
		// the player's own stop, if the road already goes straight through it
		if (type == mo_building && !kind.junction && dirs == along && tile.get_halt() != null
			&& object.get_owner().nr == player.nr) {
			if (gets_stop) found = NO_STOP
			continue
		}
		return NO_ROAD
	}
	return found
}

// The reason for a block that cannot be built if the news line shows none. The game also
// gives this one if it refuses something without a reason.
const SILENT = ""

// How many levels more than the way height clearance a bridge or tunnel has to be
// below or above a road tile. They are a little generous, because slopes take up
// height too.
const CLEAR_BELOW = 2
const CLEAR_ABOVE = 1

// Both square queries use only x and y. Share those coordinates with the
// object iterator, setting z to the ground height before iterating.
class road_square_x extends tile_object_list_x {
	get_ground_tile = square_x.get_ground_tile
	get_tile_at_height = square_x.get_tile_at_height
}

// Read the road tiles of the block. read_neighbours reads the rest, if it is needed.
// ox and oy are the map coordinates of the block's tile (0,0).
// Returns a table:
//   blocked     the keys of the road tiles where something is in the way, with the
//               error messages
//   level       whether all road tiles that are not water are flat at one height
//   zs, slopes  the height and slope of each road tile, by key
//   water       the keys of the road tiles that are water, as a table, or null
//               without any
//   fixed       the keys of the road tiles that the game does not reshape: those at
//               the edge of the map and those with a road straight through them
//   posts       the tiles of the block with border posts of the player and nothing built on
//               them, also between the roads. These posts go before anything is built
//   road_cost   the price of all roads that are there
//   roads       the road that is on each road tile, by key
//   dearest_road the price of the dearest of them, or 0
//   outward     the keys of the road tiles at the edge of the block whose road
//               already leaves the block, as a table
function read_block(player, ox, oy)
{
	local zs = array(ROW * ROW)
	local slopes = array(ROW * ROW, slope.flat)
	local water = null
	local fixed = []
	local road_cost = 0
	local roads = {}
	local dearest_road = 0
	local outward = {}
	local blocked = {}
	local height = null
	local level = true
	local posts = []

	local size = world.get_size()
	local right = size.x - 1
	local bottom = size.y - 1
	// Only the outer rows and columns can be at a map edge.
	local edge = 0
	if (ox == 0) edge = edge | dir.west
	if (oy == 0) edge = edge | dir.north
	if (ox + GRID_STEP == right) edge = edge | dir.east
	if (oy + GRID_STEP == bottom) edge = edge | dir.south
	// the levels below and above a road tile where a bridge or tunnel is too close
	local clearance = settings.get_way_height_clearance()
	local harmless = harmless_objects
	local way_type = mo_way
	local road_type = wt_road
	// Keep the offsets in local registers for the clearance checks on every tile.
	local one = 1
	local two = 2
	local three = 3
	local four = 4
	// Moving this costs fewer operations than making new ones for every tile.
	local square = road_square_x(ox, oy, 0)

	foreach (row, kinds in grid_rows) {
		// The road tiles are inside the map: the click checks that the block fits.
		square.y = oy + row - 1
		foreach (kind in kinds) {
			local key = kind.key
			square.x = ox + kind.x
			local tile = square.get_ground_tile()
			local z = tile.z
			zs[key] = z
			if (tile.is_water()) {
				if (water == null) {
					water = {}
				}
				water[key] <- true
				blocked[key] <- SILENT
				continue
			}
			local tile_slope = tile.get_slope()
			slopes[key] = tile_slope
			if (level) {
				if (tile_slope) level = false
				else if (height != z) {
					if (height == null) height = z
					else level = false
				}
			}
			local is_fixed = kind.out & edge
			square.z = z
			foreach (object in square) {
				local type = object.get_type()
				if (type == way_type) {
					if (object.get_waytype() == road_type) {
						is_fixed = true
						local desc = object.get_desc()
						local cost = desc.get_cost()
						road_cost += cost
						if (cost > dearest_road) dearest_road = cost
						roads[key] <- desc
						if (kind.junction && kind.out && (tile.get_way_dirs(road_type) & kind.out) != 0) {
							outward[key] <- true
						}
						continue
					}
					if (has_loose_posts(player, tile)) {
						posts.append(tile)
						continue
					}
					is_fixed = true
				}
				if (type in harmless) {
					continue
				}
				if (find_obstacle(player, tile, kind) == NO_ROAD) {
					blocked[key] <- SILENT
					break
				}
			}
			if (is_fixed) {
				fixed.append(key)
			}
			// CLEAR_BELOW = 2 and CLEAR_ABOVE = 1, plus 0, 1 or 2 levels
			// of clearance on both sides. Separate checks save loop overhead.
			if (square.get_tile_at_height(z - two)) blocked[key] <- SILENT
			if (square.get_tile_at_height(z - one)) blocked[key] <- SILENT
			if (square.get_tile_at_height(z + one)) blocked[key] <- SILENT
			if (clearance) {
				if (square.get_tile_at_height(z - three)) blocked[key] <- SILENT
				if (square.get_tile_at_height(z + two)) blocked[key] <- SILENT
				if (clearance == two) {
					if (square.get_tile_at_height(z - four)) blocked[key] <- SILENT
					if (square.get_tile_at_height(z + three)) blocked[key] <- SILENT
				}
			}
		}
	}
	add_slot_posts(player, ox, oy, posts)
	return {
		zs = zs, slopes = slopes, water = water, fixed = fixed, road_cost = road_cost,
		roads = roads, dearest_road = dearest_road, outward = outward,
		blocked = blocked, level = level, posts = posts
	}
}

// Only slope changes need the heights and water of the other tiles of the block and
// the ring. sides holds the sides of the block where a tile changes, as direction bits:
// the ring is read only on those sides.
function read_neighbours(land, ox, oy, sides)
{
	local square = square_x(0, 0)
	local zs = land.zs
	local water = land.water
	// A tile at the edge of the map never changes, so its side is never in sides, and
	// no tile beyond the map edge is read.
	local clip_left = sides & dir.west ? 0 : 1
	local clip_right = sides & dir.east ? 0 : 1
	local first = sides & dir.north ? 0 : 1
	local last = sides & dir.south ? ROW - 1 : ROW - 2
	local other = grid_whole.other
	for (local row = first; row <= last; row++) {
		local xs = other[row]
		square.y = oy + row - 1
		local start = row * ROW + 1
		// Every row starts and ends with the two columns of the ring.
		local columns = clip_left || clip_right ? xs.slice(clip_left, xs.len() - clip_right) : xs
		foreach (dx in columns) {
			square.x = ox + dx
			local tile = square.get_ground_tile()
			zs[start + dx] = tile.z
			if (tile.is_water()) {
				if (water == null) water = {}
				water[start + dx] <- true
			}
		}
	}
	land.water = water
}

// Whether the road on a tile can be taken off, so that the tile can change. along is the
// direction of the road. A junction keeps its other roads, and has to have one that
// leaves to the side: otherwise the game could remove it too.
// Returns null, or why not.
function free_error(player, tile, along, junction)
{
	local dirs = tile.get_way_dirs(wt_road)
	if (junction ? (dirs & ~along) == 0 : dirs != along) {
		return SILENT
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type == mo_car) {
			return "A vehicle is on a road that the grid block has to change"
		}
		if (type == mo_way && object.get_waytype() == wt_road) {
			local owner = object.get_owner()
			if (owner.is_valid() && owner.nr != player.nr && owner.nr != 1) {
				return SILENT
			}
		}
		else if (!(type in harmless_objects) || !harmless_objects[type]) {
			return SILENT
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
			return SILENT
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
	local kinds = grid_kinds
	local zs = land.zs
	local slopes = land.slopes
	local flat = slope.flat
	local high = array(grid_points.len(), NO_LIMIT)
	local low = array(grid_points.len(), -NO_LIMIT)
	foreach (key in land.fixed) {
		local kind = kinds[key]
		local first = zs[key]
		local second = first
		local tile_slope = slopes[key]
		if (tile_slope != flat) {
			if (kind.flat) {
				return null
			}
			// Only a single rise or fall along the road is usable.
			if (tile_slope == dir.to_slope(kind.vertical ? dir.north : dir.west)) first++
			else if (tile_slope == dir.to_slope(kind.vertical ? dir.south : dir.east)) second++
			else return null
		}
		local i = kind.before
		if (first < high[i]) high[i] = first
		if (first > low[i]) low[i] = first
		if (kind.flat) continue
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
	// fixed_limits sets both bounds together. With no fixed edge on a
	// road there is nothing to propagate from its interior in this pass.
	foreach (road in short_roads) {
		local i = road.i
		local j = road.j
		local m = road.m
		if (high[m] == NO_LIMIT) continue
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
		if (p == NO_LIMIT && q == NO_LIMIT && r == NO_LIMIT && s == NO_LIMIT) continue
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

// The caller has checked the natural heights against the fixed points.
// A two-level step needs just its lower end raised by one in the raised
// plan, and its higher end lowered by one in the lowered plan, provided
// neither adjustment has to travel any further. Check both plans: if they
// fit the fixed points too, the natural heights already lie inside the
// propagated fixed limits. The full calculation would give the same plans.
function try_simple_heights(heights, limits)
{
	local zero = 0
	local one = 1
	local two = 2
	local uphill = array(heights.len(), false)
	local downhill = array(heights.len(), false)
	local raise = {}
	local lower = {}
	foreach (kind in grid_ramps) {
		local i = kind.before
		local j = kind.after
		local rise = heights[j] - heights[i]
		if (rise == zero) continue
		if (rise < zero) {
			local swap = i
			i = j
			j = swap
			rise = -rise
		}
		uphill[i] = downhill[j] = true
		if (rise == one) continue
		if (rise > two) return false
		raise[i] <- true
		lower[j] <- true
	}
	foreach (i, unused in raise) {
		if (downhill[i] || (limits != null && limits.high[i] == heights[i])) return false
	}
	foreach (i, unused in lower) {
		if (uphill[i] || (limits != null && limits.low[i] == heights[i])) return false
	}
	// The midpoint rounds up, so only the raises survive.
	foreach (i, unused in raise) heights[i]++
	return true
}

// Choose the height of every point: the natural land where a road can use it, and
// otherwise as close to it as the ramps allow.
// limits: the result of fixed_limits, or null without fixed tiles.
// Returns null if the fixed tiles are too far apart in height.
function choose_heights(land, limits)
{
	local zs = land.zs
	local slopes = land.slopes
	local heights = array(grid_points.len())
	local low = limits == null ? null : limits.low
	local high = limits == null ? null : limits.high
	local fits = true
	local radix = 3
	local south = SIDE_SOUTH
	local northeast = radix * radix
	local two = 2
	foreach (i, point in grid_points) {
		local key = point.key
		local z = zs[key]
		// An edge that is not level counts as its middle, rounded down. The slope
		// holds the height of each corner as a digit in base 3, south-west first and
		// then south-east and north-east.
		if (point.side && slopes[key]) {
			local corners = slopes[key]
			z += ((point.side == south ? corners : corners / northeast) % radix + corners / radix % radix) / two
		}
		heights[i] = z
		if (limits) {
			if (z < low[i]) fits = false
			if (z > high[i]) fits = false
		}
	}
	if (fits && try_simple_heights(heights, limits)) return heights
	if (limits != null) {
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
	// and so does the middle of the two. Between two levels it rounds up: raising a sloped
	// tile by a level takes one slope change, and lowering it takes two.
	local raised = clone heights
	limit_ramps(heights, raised)
	foreach (i, z in raised) {
		heights[i] = (heights[i] + z + 1) >> 1
	}
	return heights
}

// Work out which tiles have to change for these heights of the points.
// Returns an error message, or the shapes that the tiles get, as { key, z, slope },
// without the tiles that already have their shape.
function find_changes(land, heights, ox, oy)
{
	local zs = land.zs
	local slopes = land.slopes
	local kinds = grid_kinds
	local shapes = []
	local clear = true
	local sides = 0
	local below = CLEAR_BELOW + settings.get_way_height_clearance()
	local above = CLEAR_ABOVE + settings.get_way_height_clearance()
	local square = square_x(ox, oy)
	local flat = slope.flat
	local up_north = dir.to_slope(dir.north)
	local up_east = dir.to_slope(dir.east)
	local up_south = dir.to_slope(dir.south)
	local up_west = dir.to_slope(dir.west)
	foreach (key in grid_road_keys) {
		local kind = kinds[key]
		local ground = zs[key]
		// the final shape
		local z = heights[kind.before]
		local end = heights[kind.after]
		local tile_slope = flat
		if (z > end) {
			z = end
			tile_slope = kind.vertical ? up_north : up_west
		}
		else if (z < end) {
			tile_slope = kind.vertical ? up_south : up_east
		}
		if (z == ground) {
			if (tile_slope == slopes[key]) continue
		}
		else {
			// read_block covered the current clearance. Check only the
			// extra levels below a lowered tile or above a raised one.
			square.x = ox + kind.x
			square.y = oy + kind.y
			local first, last
			if (z < ground) {
				first = z - below
				last = ground - below
			}
			else {
				first = ground + above + 1
				last = z + above + 1
			}
			for (local at = first; at < last; at++) {
				if (square.get_tile_at_height(at)) clear = false
			}
		}
		shapes.append({ key = key, z = z, slope = tile_slope })
		sides = sides | kind.out
	}
	if (shapes.len()) read_neighbours(land, ox, oy, sides)
	// A flat tile at the height of the water can become water.
	local water = land.water
	if (water != null) {
		local offsets = [-ROW - 1, -ROW, -ROW + 1, -1, 1, ROW - 1, ROW, ROW + 1]
		foreach (shape in shapes) {
			foreach (d in offsets) {
				local k = shape.key + d
				if (k in water && shape.z <= zs[k]) {
					return SILENT
				}
			}
		}
	}
	if (!clear) {
		return SILENT
	}
	return shapes
}

// Put the slope changes that give the tiles these shapes in an order that the game
// accepts, without making them. shapes holds { key, z, slope }. Every tile goes as
// far as its neighbours allow, and then waits for them. zs and slopes are updated to
// the result.
// Appends { key, slope, z, dz, count } to changes: set this slope count times, first
// at the height z and then dz further each time.
// Returns how often a slope is set, or null if the land is too steep.
function order_changes(zs, slopes, shapes, changes)
{
	local total = 0
	local east = 1
	local south = ROW
	local cliff = MAX_CLIFF
	local flat = slope.flat
	while (shapes.len() > 0) {
		local unfinished = []
		local before = total
		foreach (shape in shapes) {
			local key = shape.key
			local goal = shape.z
			// A tile at the edge of the map never changes, so there are always four
			// neighbours. "least" and "most" are what they allow.
			local lowest = zs[key - south]
			local highest = lowest
			local z = zs[key - east]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + east]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + south]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			local least = highest - cliff
			local most = lowest + cliff

			z = zs[key]
			// A tilt or flattening at the current height needs just one command.
			if (z == goal) {
				local top = shape.slope == flat ? z : z + 1
				if (top < least || top > most) {
					unfinished.append(shape)
					continue
				}
				shape.dz <- 0
				shape.count <- 1
				changes.append(shape)
				slopes[key] = shape.slope
				total++
				continue
			}
			local tile_slope = slopes[key]
			if (z > goal) {
				// a sloped tile first becomes flat at its own height
				local to = goal < least ? least : goal
				if (tile_slope != flat && z >= least && z <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = 0, count = 1 })
					slopes[key] = tile_slope = flat
					total++
				}
				if (tile_slope == flat && z > to && z - 1 <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = -1, count = z - to })
					total += z - to
					zs[key] = z = to
				}
			}
			else {
				local to = goal > most ? most : goal
				if (z < to && z + 1 >= least) {
					changes.append({ key = key, slope = slope.all_up_slope, z = z, dz = 1, count = to - z })
					total += to - z
					slopes[key] = tile_slope = flat
					zs[key] = z = to
				}
			}
			local goal_slope = shape.slope
			if (z == goal && tile_slope != goal_slope) {
				local top = goal_slope == flat ? z : z + 1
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

// The most that clearing a tile costs, in 1/100 credits. Scripts cannot read all of the
// prices: the dearest stone in the pakset and 4 trees cost 140000.
const CLEAR_TILE_COST = 200000

// The most that a block can cost, in 1/100 credits. change_count is the number of
// slope changes.
function block_cost(land, road, change_count)
{
	local tile_count = grid_road_keys.len()
	return change_count * command_x.slope_get_price(slope.flat)
		// a tile can get a slower road first, see plan_roads
		+ tile_count * (road.get_cost() + CLEAR_TILE_COST + land.dearest_road)
		// replacing a road costs the price of the dearer one
		+ land.road_cost
}

// Plan the commands for both the preview and the build. Join each line with
// its slowest road, and lay the chosen road on each run of two or more tiles
// that had no road. A command has the ends a and b, and either a different
// road for joining, or upgrade for a run, or neither for an ordinary line.
function plan_roads(road, roads)
{
	if (roads.len() == 0) return grid_roads
	local speed = road.get_topspeed()
	local name = road.get_name()
	local slower = {}
	foreach (key, other in roads) {
		local limit = other.get_topspeed()
		// On a tie the first existing road of a different type wins.
		if (limit < speed || (limit == speed && other.get_name() != name)) {
			slower[key] <- other
		}
	}
	// Usually the whole lines can be laid just as they are.
	if (slower.len() == 0) return grid_roads

	local commands = []
	foreach (line in grid_roads) {
		local a = line.a.key
		local b = line.b.key
		local step = line.a.x == line.b.x ? ROW : 1
		local slowest = null
		for (local key = a; key <= b; key += step) {
			if (key in slower && (slowest == null || slower[key].get_topspeed() < slowest.get_topspeed())) {
				slowest = slower[key]
			}
		}
		if (slowest == null) {
			commands.append(line)
			continue
		}
		// Join last to avoid buying the slower road under the faster one.
		// On a tie the game would replace the chosen road, so join first.
		local join = { a = line.a, b = line.b, road = slowest }
		local faster = slowest.get_topspeed() < speed
		if (!faster) commands.append(join)
		// One step past b closes a run that reaches the end.
		local first = a
		for (local key = a; key <= b + step; key += step) {
			if (key > b || key in roads) {
				if (first < key - step) {
					commands.append({ a = grid_kinds[first], b = grid_kinds[key - step], upgrade = true })
				}
				first = key + step
			}
		}
		if (faster) commands.append(join)
	}
	return commands
}

// What laying this road on the tile with this key costs, as the game charges it, in
// 1/100 credits. current holds the road on each tile, and is updated. keep_faster says
// whether a faster road stays.
function lay_cost(current, key, road, keep_faster)
{
	if (!(key in current)) {
		current[key] <- road
		return road.get_cost()
	}
	local old = current[key]
	if (old.get_name() == road.get_name() || (keep_faster && old.get_topspeed() > road.get_topspeed())) {
		return 0
	}
	current[key] = road
	// replacing a road costs the price of the dearer one
	return max(old.get_cost(), road.get_cost())
}

// The price of the dearest stone in the pakset, in 1/100 credits.
const STONE_COST = 100000

// The price of removing the trees and stones on the tile, in 1/100 credits.
function clearing_cost(tile)
{
	local cost = 0
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type == mo_tree) {
			cost += tree_desc_x.get_price()
		}
		else if (type == mo_groundobj || type == mo_moving_object) {
			cost += STONE_COST
		}
	}
	return cost
}

// The price of removing a stop, in 1/100 credits, which scripts cannot read. It is
// cost_multiply_remove_haus in the pakset's simuconf.tab.
const REMOVE_STOP_COST = 100000

// The price of removing the border posts from the tiles, in 1/100 credits. The game takes as
// much for that as for laying them.
function posts_price(tiles)
{
	local price = 0
	foreach (tile in tiles) {
		price += tile.get_way(wt_rail).get_desc().get_cost()
	}
	return price
}

// About what building a planned block costs, in 1/100 credits. It looks at every
// tile, so it is closer than block_cost, and not less than the real cost. It takes
// too many operations for a click that builds.
function estimate_cost(plan)
{
	local tree_cost = tree_desc_x.get_price()
	local cost = plan.change_count * command_x.slope_get_price(slope.flat) + posts_price(plan.posts)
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
		if (old_road != null && key in freed) {
			// removing a road costs as much as laying it
			cost += old_road.get_cost()
		}
	}
	// the passes of build_block, in its order
	local current = clone plan.roads
	foreach (line in plan.commands) {
		local road = "road" in line ? line.road : plan.road
		local step = line.a.x == line.b.x ? ROW : 1
		for (local key = line.a.key; key <= line.b.key; key += step) {
			cost += lay_cost(current, key, road, !("upgrade" in line))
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
function plan_block(player, ox, oy, road)
{
	local plan = shape_block(player, ox, oy, road)
	if (typeof plan == "string") {
		return plan
	}
	// Only slope changes need the player to have money. Without changes, a player in
	// debt can still build. Player 1 is public, and the game does not limit its money.
	if (plan.change_count > 0 && player.nr != 1) {
		local money = player.get_current_net_wealth()
		if (plan.most_cost > money && estimate_cost(plan) > money) {
			return SILENT
		}
	}
	return plan
}

// A single level of flat road tiles satisfies all fixed heights and ramps.
// Recheck only the roads left after cutting gaps.
function roads_are_level(zs, slopes)
{
	local height = zs[grid_road_keys[0]]
	foreach (key in grid_road_keys) {
		if (slopes[key]) return false
		if (zs[key] != height) return false
	}
	return true
}

// The part of plan_block that does not look at the player's money.
function shape_block(player, ox, oy, road)
{
	use_grid(grid_whole)
	local land = read_block(player, ox, oy)
	if (land.blocked.len() > 0) {
		local err = leave_gaps(land.blocked, land.outward)
		if (err != null) {
			return err
		}
		local fixed = []
		foreach (key in land.fixed) {
			if (grid_road_keys.find(key) != null) fixed.append(key)
		}
		land.fixed = fixed
		// A gap may have removed the only slope or step.
		if (!land.level) land.level = roads_are_level(land.zs, land.slopes)
	}
	land.freed <- []
	local changes = []
	local change_count = 0
	if (!land.level) {
		local limits = null
		if (land.fixed.len() > 0) {
			local err = free_sides(player, land, ox, oy)
			if (err != null) {
				return err
			}
			limits = fixed_limits(land)
			if (limits == null) {
				return SILENT
			}
		}
		// The road of a freed side goes, and comes back as the block's road.
		foreach (side in land.freed) {
			foreach (key in side.keys) {
				if (key in land.roads) delete land.roads[key]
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
		change_count = order_changes(land.zs, land.slopes, shapes, changes)
		if (change_count == null) {
			return "The land is too steep for a grid block"
		}
	}
	return {
		ox = ox,
		oy = oy,
		road = road,
		change_count = change_count,
		// the most that the block can cost
		most_cost = block_cost(land, road, change_count) + posts_price(land.posts),
		changes = changes,
		// the sides whose road has to go before the land changes
		freed = land.freed,
		// the tiles whose border posts have to go first
		posts = land.posts,
		// the road on each tile that keeps it, by key
		roads = land.roads,
		commands = plan_roads(road, land.roads),
		// the heights of the tiles at the end
		zs = land.zs
	}
}

// The game pauses a script that has no operations left. When it continues a script
// that has fewer than FULL_OPS, it adds 10000.
const FULL_OPS = 40000

// Allow for the check and setup, then each road command (including removals),
// each call to set_slope, and each tile whose border posts go. A gap or a slower road
// can split a line.
const BUILD_OPS = 300
const ROAD_OPS = 80
const CHANGE_OPS = 35
const POST_OPS = 12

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

// Plan a click so that it can be built without a pause after the planning.
// make_plan(last) returns the plan, a table, or anything else if the click builds nothing. last is
// what it returned before a pause, or null. has_operations_for(plan) says whether enough operations
// are left to build the plan.
// Returns what make_plan returned last. Build it at once.
function plan_in_one_go(make_plan, has_operations_for)
{
	local plan = null
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan
		// is good if there was no pause since here.
		local received = received_operations()
		plan = make_plan(plan)
		// Look for a pause last: one could come before has_operations_for, but not after
		// it, because then enough operations are left.
		// After waiting once, build in any case: the game then pauses the script while it builds.
		if (((typeof plan != "table" || has_operations_for(plan)) && received_operations() == received) || waited) {
			return plan
		}
		// Plan again with as many operations as possible.
		wait_for_operations()
		waited = true
	}
}

// The road last built with the normal road tool.
function default_road()
{
	return way_desc_x.get_default_way_desc(wt_road)
}

// Whether the block can be built without a pause.
function has_operations(plan)
{
	local roads = plan.commands.len() + plan.freed.len()
	return get_ops_remaining() >= BUILD_OPS + ROAD_OPS * roads + CHANGE_OPS * plan.change_count
		+ POST_OPS * plan.posts.len()
}

// Make the changes that order_changes listed.
// Returns null, or an error message.
function change_land(player, ox, oy, changes)
{
	local pos = coord3d(0, 0, 0)
	local kinds = grid_kinds
	local set_slope = command_x.set_slope
	foreach (change in changes) {
		local kind = kinds[change.key]
		pos.x = ox + kind.x
		pos.y = oy + kind.y
		pos.z = change.z
		local remaining = change.count
		while (true) {
			local err = set_slope(player, pos, change.slope)
			if (err != null) {
				return err
			}
			if (--remaining == 0) break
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
	local zs = plan.zs
	// Moving these costs fewer operations than making new ones for every command.
	local pos = tile_x(0, 0, 0)
	local end = coord3d(0, 0, 0)
	if (plan.posts.len()) {
		local post_remover = command_x(tool_remove_way)
		foreach (tile in plan.posts) {
			post_remover.work(player, tile, tile, "" + wt_rail)
		}
	}
	// The junctions at the ends keep their heights, so the plan knows them already.
	if (plan.freed.len()) {
		local way_remover = command_x(tool_remove_way)
		foreach (side in plan.freed) {
			local a = side.a
			local b = side.b
			pos.x = ox + a.x
			pos.y = oy + a.y
			pos.z = zs[a.key]
			end.x = ox + b.x
			end.y = oy + b.y
			end.z = zs[b.key]
			local err = way_remover.work(player, pos, end, "" + wt_road)
			if (err != null) {
				return err
			}
		}
	}

	// Once a tile has its road, it is fixed, so the land comes first.
	local err = change_land(player, ox, oy, plan.changes)
	if (err != null) {
		return err
	}
	local build_road = command_x.build_road
	foreach (line in plan.commands) {
		local a = line.a
		local b = line.b
		pos.x = ox + a.x
		pos.y = oy + a.y
		pos.z = zs[a.key]
		end.x = ox + b.x
		end.y = oy + b.y
		end.z = zs[b.key]
		local road = "road" in line ? line.road : plan.road
		// Without keep_city_roads, the game keeps a road that is faster.
		local upgrade = "upgrade" in line
		err = build_road(player, pos, end, road, true, upgrade)
		if (err != null) {
			return err
		}
	}
	return null
}

// The road for the block at (ox,oy): the one of the road tool, or the slowest one on the
// ground if the game cannot build that one on the ground now.
// Returns the road, or an error message.
function choose_road(ox, oy)
{
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return SILENT
	}
	local road = default_road()
	local slowest = null
	foreach (other in way_desc_x.get_available_ways(wt_road, st_flat)) {
		if (road != null && other.get_name() == road.get_name()) {
			return road
		}
		if (slowest == null || other.get_topspeed() < slowest.get_topspeed()) {
			slowest = other
		}
	}
	return slowest != null ? slowest : "No road can be built on the ground now"
}

// The tiles that the last preview marked, or null.
outline <- null

// Whether the game may have removed the markers of the outline.
outline_lost <- false

// Put a marker on the tiles of the last preview. Only tools with
// type=two_click have mark_tile. The game removes the markers at the next click, or when
// the player chooses another tool.
function mark_outline()
{
	foreach (tile in outline) {
		mark_tile(tile)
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

// Put the markers of the last preview back if the game has removed them.
function restore_outline()
{
	if (outline_lost) {
		outline_lost = false
		if (outline != null) {
			mark_outline()
		}
	}
}

// The game calls this all the time while the tool is selected.
function step()
{
	restore_outline()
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
function preview_block(player, ox, oy)
{
	local road = choose_road(ox, oy)
	if (typeof road == "string") {
		return road
	}
	local plan = shape_block(player, ox, oy, road)
	if (typeof plan == "string") {
		return plan
	}
	// The game cannot pause a script inside map(), so this is a loop.
	outline = []
	foreach (key in grid_road_keys) {
		local kind = grid_kinds[key]
		outline.append(square_x(ox + kind.x, oy + kind.y).get_ground_tile())
	}
	mark_outline()
	local middle = square_x(ox + GRID_STEP / 2, oy + GRID_STEP / 2).get_ground_tile()
	show_news(player, "Grid block: about " + credits_text(estimate_cost(plan)), middle)
	return null
}

// Show in the news line why the block at (ox,oy) cannot be built, or nothing if the text
// is null or SILENT. A tool never returns the text to the game, which would open a window
// with it. The news has a place: the middle of the block, or the nearest tile to it on the map.
function show_refusal(player, text, ox, oy)
{
	if (text != null && text != SILENT) {
		local size = world.get_size()
		local x = min(ox + GRID_STEP / 2, size.x - 1)
		local y = min(oy + GRID_STEP / 2, size.y - 1)
		show_news(player, text, square_x(x, y).get_ground_tile())
	}
}

// The direction of the roads that fits the train station in the block at (ox,oy): true if they
// have to be turned, because its tracks run from north to south, false if the station is
// turned, and null if there is none with all its platforms. A road stop on tram tracks is no
// platform. Only the platforms are read, and the first one that is missing settles it.
function roads_beside_station(ox, oy)
{
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return null
	}
	foreach (turned in [true, false]) {
		local complete = true
		foreach (column in station_platform_columns) {
			for (local i = 2; complete && i <= 10; i++) {
				local square = turned ? square_x(ox + column, oy + i) : square_x(ox + i, oy + column)
				local tile = square.get_ground_tile()
				complete = tile.has_way(wt_rail) && tile.get_halt() != null
					&& tile.find_object(mo_building).get_desc().get_waytype() == wt_rail
			}
		}
		if (complete) {
			return turned
		}
	}
	return null
}

// Prepare the grid in the direction for the block at (ox,oy): the one that fits its train
// station, or without a station, turned by 90 degrees if keys has Shift.
function prepare_direction(ox, oy, keys)
{
	local turned = roads_beside_station(ox, oy)
	prepare_grid(turned != null ? turned : (keys & shift_pressed) != 0)
}

// What a click on the tile at pos does: build its block, or only show a preview if
// Ctrl is pressed. With Shift, the block is turned by 90 degrees, unless a train station in it
// settles the direction. On a Mac, the Command key counts as Ctrl.
// Messages go to the news line.
function click_grid_block(player, pos, keys)
{
	outline = null
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	local text = null
	if (keys & ctrl_pressed) {
		prepare_direction(ox, oy, keys)
		text = preview_block(player, ox, oy)
	}
	else {
		text = build_grid_block(player, ox, oy, keys)
	}
	show_refusal(player, text, ox, oy)
}

// Whether the block at (ox,oy) has a side that faces outward with a tile beside it that can get
// border posts and has none of the player's. This reads only the ring around the block. A
// neighbouring block shows there by its roads at both ends and in the middle of the side, which it
// has in either direction. A road by itself is only one of them, and the blocks at the corners have
// only those at the ends. A neighbour with a gap there, or a train station, counts as none.
function is_border_open(player, ox, oy)
{
	local far = GRID_STEP + 1
	// the first tile of each side, and the step to the next one
	foreach (side in [[0, -1, 1, 0], [far, 0, 0, 1], [0, far, 1, 0], [-1, 0, 0, 1]]) {
		local x = ox + side[0]
		local y = oy + side[1]
		if (x < 0 || y < 0 || !square_x(x, y).is_valid()) {
			continue
		}
		local tile_at = @(i) square_x(x + i * side[2], y + i * side[3]).get_ground_tile()
		if ([0, GRID_STEP / 2, GRID_STEP].filter(@(_, i) !tile_at(i).has_way(wt_road)).len() == 0) {
			continue
		}
		for (local i = 0; i <= GRID_STEP; i++) {
			local tile = tile_at(i)
			if (!is_map_edge(tile.x, tile.y) && !has_own_posts(player, tile) && is_free(tile)) return true
		}
	}
	return false
}

// The text for the news line after a click that took border posts off the block, if
// is_border_open holds.
const OPEN_BORDER = "The border is open at this block. Close it with \"Grid block: border posts\""

// Build the block at (ox,oy). keys are those of the click, for prepare_direction.
// Returns null, or a message for the news line: why it failed, or OPEN_BORDER.
function build_grid_block(player, ox, oy, keys)
{
	save_operations()
	local plan = plan_in_one_go(function(last) {
		prepare_direction(ox, oy, keys)
		local road = choose_road(ox, oy)
		return typeof road == "string" ? road : plan_block(player, ox, oy, road)
	}, has_operations)
	if (typeof plan == "string") {
		return plan
	}
	local err = build_block(player, plan)
	if (err != null) {
		return err
	}
	return plan.posts.len() > 0 && is_border_open(player, ox, oy) ? OPEN_BORDER : null
}
