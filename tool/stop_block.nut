// Adds stops to the quarters of a block: 1 or 2 new ones that cover all land of a quarter,
// or none. grids.md describes the rules. Keys are those of tile_key.

// for a block without stops
const DEFAULT_STOP = "road_busstop1845medium_post"

// What a temporary piece of station can stand on, see read_tiles.
const ON_LAND = 1
const ON_ROAD = 2

// More operations than building and removing one piece of a chain takes.
const PIECE_OPS = 300

// With at least this many operations left, waiting gives almost no more.
const SAVED_OPS = 49000

// The price of removing a stop, in 1/100 credits, which scripts cannot read. It is
// cost_multiply_remove_haus in the pakset's simuconf.tab.
const REMOVE_STOP_COST = 100000

// The tiles where a piece can stand are a list of numbers with a bit for each key. A number
// holds 4 rows of tiles, so a step of a search takes 4 of them instead of 225 tiles.
const WORD = 60
const WORDS = 4

neighbour_keys <- [-ROW, -1, 1, ROW, -ROW - 1, -ROW + 1, ROW - 1, ROW + 1]

// The middles of the quarters of a block. A quarter is the 5x5 tiles around its middle.
// The tiles between the quarters belong to none of them.
QUARTERS <- [[3, 3], [9, 3], [3, 9], [9, 9]]

// The land that no stop covers is a list with a number for each row of a block. Its bits
// are the tiles of the row, with the lowest for x = 0. Only the tiles inside the outer
// roads have to be covered: the outer roads belong to the neighbouring blocks too. Stops can
// stand on the outer roads, where the roads inside are not enough.

// How many of the 6 bits of a number are set.
bit_counts <- [0]
while (bit_counts.len() < 64) {
	bit_counts.append(bit_counts[bit_counts.len() / 2] + bit_counts.len() % 2)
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

// How many tiles a stop reaches in each direction.
function stop_reach()
{
	return settings.get_station_coverage()
}

// The first stop that can be built now: the one with this name, or else the same size
// from other years, newest first. Returns null if there is none.
function pick_same_stop(name)
{
	local names = [name]
	if (name.find("road_busstop") == 0) {
		foreach (year in ["2001", "1947", "1845"]) {
			names.append("road_busstop" + year + name.slice(16))
		}
	}
	return pick_stop(names)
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

// The ground of the tile with this key.
function tile_of(block, key)
{
	return square_x(block.ox + key % ROW - 1, block.oy + key / ROW - 1).get_ground_tile()
}

// The cheapest building of one tile that can extend a station now, or null. Freight
// ones are the cheapest in pak192.comic.
function pick_extension()
{
	local best = null
	foreach (good in good_desc_list_x()) {
		// 0 is passengers, 1 is mail, and all others use the same buildings
		local group = good.get_catg_index()
		foreach (desc in building_desc_x.get_available_stations(building_desc_x.station_extension, wt_all, good)) {
			local size = desc.get_size(0)
			if (size.x == 1 && size.y == 1 && desc.can_be_built_aboveground()
				&& (best == null || desc.get_cost() < best.get_cost())) {
				best = desc
			}
		}
		if (group > 1) {
			break
		}
	}
	return best
}

// Whether a station building can stand on an empty tile, and leaves it as it was. A
// slope needs a free space above it for the foundation. The tool that removes the
// building would remove a power line first, and the game removes a label.
function can_extend(player, tile)
{
	if (tile.can_remove_all_objects(player) != null || tile.find_object(mo_powerline) != null
		|| tile.find_object(mo_label) != null) {
		return false
	}
	local corners = tile.get_slope()
	if (corners == slope.flat) {
		return true
	}
	local square = square_x(tile.x, tile.y)
	// the height of each corner is a digit in base 3
	local steep = corners % 3 == 2 || corners / 3 % 3 == 2 || corners / 9 % 3 == 2 || corners / 27 == 2
	return !square.get_tile_at_height(tile.z + 1) && !(steep && square.get_tile_at_height(tile.z + 2))
}

// Read the block at (ox,oy). Its station is the one with a tile inside the outer roads. One
// that is only on the outer roads belongs to a neighbouring block. Returns an error message
// if the block has two stations or one of another company, or a table:
//   station   the id of the player's station in the block, or null
//   starts    the keys of its tiles in the block
//   stop      the kind of stop to build: the same as the station has, or DEFAULT_STOP.
//             null if there is none that can be built now
//   extension the building for the temporary pieces on land, or null
//   road_piece the stop for the temporary pieces on roads
//   kinds     ON_LAND or ON_ROAD for the tiles where a piece of station can stand, by
//             key, and 0 for all others
//   open      the land that no stop covers, by row
//   free      the tiles of kinds that are not 0, as bits, see WORD
//   on_roads  those of them that are ON_ROAD
//   land_price how many pieces on roads cost as much as one on land, rounded, for the search
//   land_cost, road_cost prices including removal, for comparing whole trees
//   roads     the keys of the tiles inside the outer roads that were ON_ROAD
//
// This goes over every tile, so it is written for few script operations: the tiles
// with nothing on them and the roads with nothing else on them need no closer look.
function read_tiles(player, ox, oy)
{
	local kinds = array(ROW * ROW, 0)
	local open = array(GRID_STEP + 1, 0)
	local free = array(WORDS, 0)
	local on_roads = array(WORDS, 0)
	local roads = []
	local starts = []
	local extension = pick_extension()
	local block = {
		ox = ox, oy = oy, station = null, starts = starts, stop = null, extension = extension,
		kinds = kinds, open = open, free = free, roads = roads, road_piece = pick_road_piece(),
		on_roads = on_roads, land_price = 1, road_cost = 1, land_cost = 1
	}
	if (extension != null && block.road_piece != null) {
		local road_cost = block.road_piece.get_cost() + REMOVE_STOP_COST
		block.road_cost = road_cost
		block.land_cost = extension.get_cost() + REMOVE_STOP_COST
		block.land_price = max((block.land_cost + road_cost / 2) / road_cost, 1)
	}
	// the tiles with a station, as [key, the player's station or false, the station]
	local halts = []
	// the tiles of a row that are inside the outer roads, as bits
	local inside = (1 << GRID_STEP) - 2
	// the road tiles with something else on them, as [key, tile, whether the road is vertical]
	local busy_roads = []
	// A local variable costs fewer operations than a global one.
	local level = slope.flat
	local road_type = wt_road
	local north_south = dir.northsouth
	local east_west = dir.eastwest
	// Moving these costs fewer operations than making new ones for every tile.
	local square = square_x(0, 0)
	local objects = tile_object_list_x(0, 0, 0)
	for (local row = 0; row <= GRID_STEP; row++) {
		objects.y = square.y = oy + row
		local key = tile_key(0, row)
		local open_row = 0
		local free_row = 0
		local road_row = 0
		for (local bit = 1, x = ox; bit <= 1 << GRID_STEP; bit = bit << 1, x++, key++) {
			square.x = x
			local tile = square.get_ground_tile()
			if (square.get_halt()) {
				// Two companies can have stations above each other.
				halts.append([key, square.get_player_halt(player), square.get_halt()])
			}
			if (tile.is_empty()) {
				open_row = open_row | bit
				if (extension != null) {
					objects.x = x
					objects.z = tile.z
					local is_bare = tile.get_slope() == level
					if (is_bare) {
						foreach (object in objects) {
							is_bare = false
							break
						}
					}
					if (is_bare || can_extend(player, tile)) {
						kinds[key] = ON_LAND
						free_row = free_row | bit
					}
				}
				continue
			}
			local dirs = tile.get_way_dirs(road_type)
			if (dirs) {
				// a stop needs a flat and straight road
				local vertical = (dirs & north_south) != 0
				if (vertical && (dirs & east_west) || tile.get_slope() != level) {
					continue
				}
				objects.x = x
				objects.z = tile.z
				local count = 0
				local owner = null
				foreach (object in objects) {
					count++
					owner = object.get_owner()
				}
				// The only object is the road. Player 1 is the public player.
				if (count == 1 && (!owner.is_valid() || owner.nr == player.nr || owner.nr == 1)) {
					kinds[key] = ON_ROAD
					free_row = free_row | bit
					road_row = road_row | bit
					if (row % GRID_STEP && bit & inside) roads.append(key)
				}
				else {
					busy_roads.append([key, tile, vertical])
				}
			}
			else if (tile.find_object(mo_building) != null && !tile.is_water() && !tile.has_ways() && tile.get_halt() == null) {
				open_row = open_row | bit
			}
		}
		local first = tile_key(0, row)
		free[first / WORD] = free[first / WORD] | free_row << first % WORD
		on_roads[first / WORD] = on_roads[first / WORD] | road_row << first % WORD
		if (row % GRID_STEP) {
			open[row] = open_row & inside
		}
	}
	local station = null
	foreach (entry in halts) {
		if (!is_inside(entry[0])) {
			continue
		}
		foreach (halt in [entry[1], entry[2]]) {
			if (!halt) {
				continue
			}
			if (station != null && station.id != halt.id) {
				return "There are two different stations in this block"
			}
			station = halt
			block.station = halt.id
		}
	}
	// the tiles with only stations of neighbouring blocks, as in halts
	local shared = []
	foreach (entry in halts) {
		if (entry[1] && entry[1].id == block.station) {
			starts.append(entry[0])
		}
		else if (entry[2].id != block.station) {
			shared.append(entry)
		}
	}
	if (station != null && !station.can_use_halt(player)) {
		return "The station in this block belongs to another company"
	}
	local tiles = station == null ? [] : station.get_tile_list()
	foreach (tile in tiles) {
		// not a stop for freight or only for mail, which pick_stop does not find
		if (block.stop == null && tile.has_way(wt_road)) {
			block.stop = pick_same_stop(tile.find_object(mo_building).get_desc().get_name())
		}
		cover(block, tile.x - ox, tile.y - oy)
	}
	foreach (entry in shared) {
		if (entry[1]) cover(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
	if (block.stop == null) {
		block.stop = pick_same_stop(DEFAULT_STOP)
	}
	if (block.stop == null) {
		return block
	}
	foreach (road in busy_roads) {
		local kind = { junction = false, vertical = road[2] }
		if (find_obstacle(player, road[1], kind, true) == 0) {
			local key = road[0]
			local bit = 1 << key % WORD
			kinds[key] = ON_ROAD
			free[key / WORD] = free[key / WORD] | bit
			on_roads[key / WORD] = on_roads[key / WORD] | bit
			if ((key / ROW - 1) % GRID_STEP && 1 << key % ROW - 1 & inside) roads.append(key)
		}
	}
	roads.sort()
	// A piece next to the station of another block could join that one instead.
	foreach (entry in shared) {
		close_around(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
	local size = world.get_size()
	for (local i = -1; i <= GRID_STEP + 1; i++) {
		foreach (p in [[i, -1], [i, GRID_STEP + 1], [-1, i], [GRID_STEP + 1, i]]) {
			square.x = ox + p[0]
			square.y = oy + p[1]
			if (square.x < 0 || square.y < 0 || square.x >= size.x || square.y >= size.y) {
				continue
			}
			local halt = square.get_player_halt(player)
			if (halt && halt.id != block.station) {
				close_around(block, p[0], p[1])
			}
		}
	}
	return block
}

// Whether the tile with this key is inside the outer roads.
function is_inside(key)
{
	return (key % ROW - 1) % GRID_STEP != 0 && (key / ROW - 1) % GRID_STEP != 0
}

// The tiles of a row that a stop at x reaches, as bits.
function reached_bits(x)
{
	local reach = stop_reach()
	local bits = 0
	for (local i = max(x - reach, 0); i <= min(x + reach, GRID_STEP); i++) {
		bits = bits | 1 << i
	}
	return bits
}

// Note that a stop at (x,y) of the block covers its land.
function cover(block, x, y)
{
	cover_rows(block.open, x, y)
}

// Note that a stop at (x,y) covers these rows of open land.
function cover_rows(open, x, y)
{
	local reach = stop_reach()
	local bits = ~reached_bits(x)
	for (local row = max(y - reach, 0); row <= min(y + reach, GRID_STEP); row++) {
		open[row] = open[row] & bits
	}
}

// The open land of the quarter with this middle: its 5 rows, with only its tiles.
function quarter_open(open, middle)
{
	local bits = 31 << middle[0] - 2
	local top = middle[1] - 2
	return [open[top] & bits, open[top + 1] & bits, open[top + 2] & bits, open[top + 3] & bits, open[top + 4] & bits]
}

// Whether some quarter has land that no stop covers.
function has_open_quarter(open)
{
	foreach (middle in QUARTERS) {
		if (quarter_open(open, middle).reduce(@(all, row) all | row)) {
			return true
		}
	}
	return false
}

// All neighbours of these tiles, and the tiles themselves, with bits as in block.free. Some
// bits outside the block are set too.
function neighbours_of(tiles)
{
	local a = tiles[0]
	local b = tiles[1]
	local c = tiles[2]
	local d = tiles[3]
	a = a | a << 1 | a >> 1
	b = b | b << 1 | b >> 1
	c = c | c << 1 | c >> 1
	d = d | d << 1 | d >> 1
	return [
		a | a << 15 | a >> 15 | b << 45,
		b | b << 15 | b >> 15 | a >> 45 | c << 45,
		c | c << 15 | c >> 15 | b >> 45 | d << 45,
		d | d << 15 | d >> 15 | c >> 45
	]
}

// Note that no piece of station can stand on the tile with this key.
function close_tile(block, key)
{
	block.kinds[key] = 0
	local others = ~(1 << key % WORD)
	block.free[key / WORD] = block.free[key / WORD] & others
	block.on_roads[key / WORD] = block.on_roads[key / WORD] & others
}

// Note that no piece of station can stand on (x,y), which can be next to the block, or on
// the tiles around it.
function close_around(block, x, y)
{
	for (local row = max(y - 1, 0); row <= min(y + 1, GRID_STEP); row++) {
		for (local column = max(x - 1, 0); column <= min(x + 1, GRID_STEP); column++) {
			close_tile(block, tile_key(column, row))
		}
	}
}

// The rows of a quarter, as quarter_open gives them, that a stop at place does not cover.
function rows_left(rows, top, place)
{
	local left = clone rows
	for (local i = 0; i < 5; i++) {
		if (top + i >= place.first && top + i <= place.last) {
			left[i] = left[i] & ~place.bits
		}
	}
	return left
}

// The 1 or 2 places among these that cover all of the rows of a quarter, as quarter_open
// gives them, or null. One place is tried before two. The second one is among seconds.
function cover_quarter(rows, top, places, seconds)
{
	local reach = stop_reach()
	local lefts = []
	foreach (place in places) {
		local left = rows_left(rows, top, place)
		if (left.reduce(@(all, row) all | row) == 0) {
			return [place]
		}
		lefts.append(left)
	}
	foreach (i, place in places) {
		// The second place has to reach the box around the land that is left.
		local left = lefts[i]
		local first = 0
		while (left[first] == 0) first++
		local last = 4
		while (left[last] == 0) last--
		local bits = left.reduce(@(all, row) all | row)
		local low = 0
		while (!(bits & 1 << low)) low++
		local high = GRID_STEP
		while (!(bits & 1 << high)) high--
		foreach (other in seconds) {
			if (other != place && other.x - reach <= low && other.x + reach >= high
				&& other.y - reach <= top + first && other.y + reach >= top + last) {
				return [place, other]
			}
		}
	}
	return null
}

// A place for a stop. outer is whether it is on the outer roads.
function stop_place(key, outer)
{
	local reach = stop_reach()
	local x = key % ROW - 1
	local y = key / ROW - 1
	return {
		key = key, x = x, y = y, bits = reached_bits(x), first = y > reach ? y - reach : 0,
		last = y + reach < GRID_STEP ? y + reach : GRID_STEP, outer = outer
	}
}

// The places for stops on the outer roads, among the tiles that a chain can reach.
function outer_places(block, reached)
{
	local places = []
	for (local i = 1; i < GRID_STEP; i++) {
		foreach (key in [tile_key(i, 0), tile_key(0, i), tile_key(GRID_STEP, i), tile_key(i, GRID_STEP)]) {
			if (reached[key / WORD] & block.on_roads[key / WORD] & 1 << key % WORD) {
				places.append(stop_place(key, true))
			}
		}
	}
	return places
}

// Go over the quarters once, and add 1 or 2 of these places to chosen for each one that they
// cover all of. With outer, one of them has to be on the outer roads, because the places inside
// failed before, and only the first such quarter gets stops. Returns whether one got stops.
function cover_quarters(chosen, places, outer)
{
	local counts = bit_counts
	local far = stop_reach() + 2
	local open = chosen.open
	local failed = outer ? chosen.failed_outer : chosen.failed
	local more = false
	foreach (index, middle in QUARTERS) {
		local rows = quarter_open(open, middle)
		local land = 0
		foreach (row in rows) land += counts[row & 63] + counts[row >> 6]
		// Open land only shrinks, so the same number means the same land.
		if (land == 0 || land == failed[index]) {
			continue
		}
		// the places that reach the quarter, the closest to its middle first, then by their
		// order in places
		local near = []
		local distances = []
		foreach (place in places) {
			local dx = place.x > middle[0] ? place.x - middle[0] : middle[0] - place.x
			local dy = place.y > middle[1] ? place.y - middle[1] : middle[1] - place.y
			if (dx > far || dy > far || chosen.stops.find(place.key) != null) {
				continue
			}
			local i = near.len()
			while (i > 0 && distances[i - 1] > dx + dy) i--
			near.insert(i, place)
			distances.insert(i, dx + dy)
		}
		local seconds = outer ? near.filter(@(i, place) place.outer) : near
		local found = cover_quarter(rows, middle[1] - 2, near, seconds)
		if (found == null) {
			failed[index] = land
			continue
		}
		foreach (place in found) {
			chosen.stops.append(place.key)
			chosen.quarters.append(index)
			for (local row = place.first; row <= place.last; row++) {
				local tiles = open[row] & place.bits
				if (tiles) chosen.covered += counts[tiles & 63] + counts[tiles >> 6]
				open[row] = open[row] & ~place.bits
			}
		}
		if (outer) {
			return true
		}
		more = true
	}
	return more
}

// Choose places for stops among the roads of a part, which reached_roads returned: for each
// quarter 1 or 2 that cover all of its land, or none. A quarter that the stops of a later one
// make coverable gets its stops in the next pass. Returns a table:
//   stops         their keys
//   covered       how many tiles they cover
//   quarters      for each stop the index of its quarter in QUARTERS
//   open          the land that is left, as in the block
//   places        the places inside the outer roads
//   failed        how much open land each quarter had when those could not cover it
//   failed_outer  the same for all places
function choose_stops(block, part)
{
	local count = QUARTERS.len()
	local chosen = {
		stops = [], covered = 0, quarters = [], open = clone block.open,
		places = part.roads.map(@(key) stop_place(key, false)),
		failed = array(count, 0), failed_outer = array(count, 0)
	}
	while (cover_quarters(chosen, chosen.places, false)) {
	}
	return chosen
}

// Add stops to what choose_stops returned for the part, with the outer roads too. They only
// cover what the roads inside cannot: after each quarter those are tried again.
function add_outer_stops(block, part, chosen)
{
	if (!has_open_quarter(chosen.open)) {
		return
	}
	local all = clone chosen.places
	all.extend(outer_places(block, part.reached))
	while (has_open_quarter(chosen.open) && cover_quarters(chosen, all, true)) {
		while (cover_quarters(chosen, chosen.places, false)) {
		}
	}
}

// Choose the stops to build. All of them can be joined into one station.
// Returns them as choose_stops does.
function plan_stops(block)
{
	if (block.station != null) {
		local part = reached_roads(block, block.starts)
		local chosen = choose_stops(block, part)
		add_outer_stops(block, part, chosen)
		return chosen
	}
	// Without a station, the stops go to the part of the block where they cover most. The
	// outer roads only count for that if no part covers a quarter without them.
	local parts = []
	local best = null
	local seen = {}
	foreach (key in block.roads) {
		if (block.kinds[key] && !(key in seen)) {
			local part = reached_roads(block, [key])
			foreach (other in part.roads) {
				seen[other] <- true
			}
			parts.append({ part = part, chosen = choose_stops(block, part) })
			if (best == null || parts.top().chosen.covered > best.chosen.covered) best = parts.top()
		}
	}
	if (best == null) {
		return { stops = [], covered = 0, quarters = [] }
	}
	if (best.chosen.covered > 0) {
		add_outer_stops(block, best.part, best.chosen)
		return best.chosen
	}
	foreach (entry in parts) {
		add_outer_stops(block, entry.part, entry.chosen)
		if (entry.chosen.covered > best.chosen.covered) best = entry
	}
	return best.chosen
}

// What a chain from these keys can reach: roads, the keys of the roads inside the outer ones,
// and reached, all tiles as bits, as in block.free.
function reached_roads(block, keys)
{
	local free = block.free
	local reached = array(WORDS, 0)
	foreach (key in keys) {
		reached[key / WORD] = reached[key / WORD] | 1 << key % WORD
	}
	local more = true
	while (more) {
		more = false
		local next = neighbours_of(reached)
		foreach (i, tiles in free) {
			local all = next[i] & tiles | reached[i]
			if (all != reached[i]) {
				reached[i] = all
				more = true
			}
		}
	}
	local kinds = block.kinds
	local roads = []
	foreach (key in block.roads) {
		if (kinds[key] && reached[key / WORD] & 1 << key % WORD) roads.append(key)
	}
	return { roads = roads, reached = reached }
}

// The keys of the cheapest chain from the pieces with these keys to one of the goals, with
// the goal as the last one, or null if there is no way.
//
// The search goes over the tiles in the order of their price, counted in pieces on roads.
// A piece on land costs as much as some of them, so the search comes to it as many steps
// later.
function find_chain(block, keys, goals, diagonal = false)
{
	local price = block.land_price
	// the tiles that the search has not come to
	local roads = clone block.on_roads
	local land = clone block.free
	foreach (i, tiles in roads) {
		land[i] = land[i] & ~tiles
	}
	local none = array(WORDS, 0)
	local front = clone none
	foreach (key in keys) {
		front[key / WORD] = front[key / WORD] | 1 << key % WORD
	}
	// for each step the tiles that it came to, and their neighbours
	local steps = [front]
	local nears = []
	local goal = null
	local quiet = 0
	while (goal == null) {
		local near = quiet ? none : neighbours_of(front)
		nears.append(near)
		local late = nears.len() < price ? none : nears[nears.len() - price]
		front = [0, 0, 0, 0]
		quiet++
		foreach (i, tiles in near) {
			local road = tiles & roads[i]
			local other = late[i] & land[i]
			if (road || other) {
				roads[i] = roads[i] & ~road
				land[i] = land[i] & ~other
				front[i] = road | other
				quiet = 0
			}
		}
		if (quiet > price) {
			return null
		}
		steps.append(front)
		if (quiet == 0) {
			foreach (key in goals) {
				if (front[key / WORD] & 1 << key % WORD) {
					goal = key
					break
				}
			}
		}
	}
	local chain = [goal]
	local key = goal
	local i = steps.len() - 1
	local offsets = diagonal ? diagonal_keys : neighbour_keys
	while ((i -= block.kinds[key] == ON_ROAD ? 1 : price) > 0) {
		local step = steps[i]
		// Rounding the land price down can make two paths tie. Prefer roads.
		local previous = null
		foreach (d in offsets) {
			local next = key + d
			if (step[next / WORD] & 1 << next % WORD) {
				if (block.kinds[next] == ON_ROAD) {
					previous = next
					break
				}
				if (previous == null) previous = next
			}
		}
		key = previous
		chain.append(key)
	}
	chain.reverse()
	return chain
}

// The neighbours with the diagonals first, for tracing a chain back across the block.
diagonal_keys <- [-ROW + 1, -ROW - 1, ROW - 1, ROW + 1, -ROW, -1, 1, ROW]

// Grow a tree of pieces from the station, or from the first goal of left without one. Each
// chain can start at any piece of the chains before it, so they share pieces, and the next
// chain goes to the goal that is the cheapest to join. With across, the first chain goes to
// the last goal instead, so that later chains can share the middle of it. diagonal makes
// tracing a chain back take the diagonals first. left is changed.
function grow_tree(block, left, across, diagonal)
{
	local tree = clone block.starts
	local pieces = []
	if (block.station == null) {
		pieces.append(left.remove(0))
		tree.append(pieces[0])
	}
	while (left.len() > 0) {
		local chain = find_chain(block, tree, across ? [left.top()] : left, diagonal)
		if (chain == null) {
			break
		}
		tree.extend(chain)
		pieces.extend(chain)
		left.remove(left.find(chain.top()))
		if (across) {
			// The long chain may already have gone through another goal.
			for (local i = left.len() - 1; i >= 0; i--) {
				if (chain.find(left[i]) != null) left.remove(i)
			}
			across = false
		}
	}
	return pieces
}

// The price of these pieces with their removal. Every tree has the same goals, so their
// prices cancel out in a comparison.
function tree_cost(block, pieces)
{
	local cost = 0
	foreach (key in pieces) cost += block.kinds[key] == ON_ROAD ? block.road_cost : block.land_cost
	return cost
}

// The pieces that join stops on these tiles to the station, as keys. Each one touches the
// station or a piece before it. This compares at most three trees and keeps the cheapest,
// the nearest-first one on ties. With one stop per quarter, the first and last goals are
// opposite corners.
function join_stops(block, goals)
{
	local best = grow_tree(block, clone goals, false, false)
	local n = goals.len()
	if (n < 2 || n > 4) return best
	local cost = tree_cost(block, best)
	local all_road = best.len() * block.road_cost
	local alternative = clone goals
	if (block.station == null) {
		// Crossing first is less useful without a road beside the central junction.
		if (n < 3 || (block.kinds[tile_key(5, 6)] != ON_ROAD && block.kinds[tile_key(7, 6)] != ON_ROAD)) return best
	}
	else {
		// Keep the all-road tree for 3 or 4 new stops. For a pair, start with the last goal
		// if the first tree is all road, and with the first one if it crosses land.
		if (n > 2 && cost == all_road) return best
		if (n == 2 && cost != all_road) alternative.reverse()
	}
	local other = grow_tree(block, alternative, true, block.station != null && n == 2)
	local price = tree_cost(block, other)
	if (price < cost) {
		best = other
		cost = price
	}
	if (block.station == null && n == 4 && cost != best.len() * block.road_cost) {
		local g = goals
		// Start at the end with less road leading toward the middle.
		local order = [g[1], g[0], g[3], g[2]]
		if (block.kinds[g[2] + 1] != ON_ROAD && block.kinds[g[1] - 1] == ON_ROAD) order.reverse()
		other = grow_tree(block, order, true, false)
		if (tree_cost(block, other) < cost) return other
	}
	return best
}

// Build the pieces that join_stops returned for the goals, and then remove all of them but
// the stops on the goals. If a piece cannot be built or does not join the station, take its
// tile out of the kinds, and leave out the pieces after it. Returns how many stops are
// there, or an error message if a piece could not be removed.
// do_work makes sure that the game does not pause the script while the pieces are there.
function build_stops(player, block, goals, pieces)
{
	local temporary = []
	local built = []
	foreach (key in pieces) {
		local tile = tile_of(block, key)
		local is_goal = goals.find(key) != null
		// The map may have changed since the tool read it. The game would accept a stop
		// that is there already.
		if (tile.find_object(mo_building) != null
			|| command_x.build_station(player, tile, is_goal ? block.stop : block.kinds[key] == ON_ROAD ? block.road_piece : block.extension) != null) {
			close_tile(block, key)
			break
		}
		local station = tile_of(block, key).get_halt().id
		if (block.station == null) {
			block.station = station
		}
		// On the outer roads a piece can join a station outside the block instead.
		if (station != block.station) {
			temporary.append(key)
			close_tile(block, key)
			break
		}
		if (is_goal) {
			close_tile(block, key)
			built.append(key)
		}
		else {
			temporary.append(key)
		}
	}
	local remover = command_x(tool_remover)
	local err = null
	foreach (key in temporary) {
		// the tool removes one thing at a time, and a city car before the stop
		while (tile_of(block, key).find_object(mo_building) != null) {
			local remove_err = remover.work(player, tile_of(block, key))
			if (remove_err != null) {
				err = remove_err
				break
			}
		}
	}
	if (err != null) {
		return err
	}
	// not earlier, because it takes operations
	foreach (key in built) {
		block.starts.append(key)
		cover(block, key % ROW - 1, key / ROW - 1)
	}
	return built.len()
}

// Remove the new stops of each quarter that the stops that stay do not cover all of, until
// every quarter with new stops is covered. open is the land that no stop covered before the
// click, chosen is what plan_stops returned, and added the keys of the stops that were built.
// Returns how many stay, or an error message.
function keep_whole_quarters(player, block, open, chosen, added)
{
	local kept = clone added
	local remover = command_x(tool_remover)
	local changed = true
	while (changed) {
		changed = false
		local rows = clone open
		foreach (key in kept) {
			cover_rows(rows, key % ROW - 1, key / ROW - 1)
		}
		foreach (index, middle in QUARTERS) {
			if (quarter_open(rows, middle).reduce(@(all, row) all | row) == 0) {
				continue
			}
			foreach (i, key in chosen.stops) {
				local at = kept.find(key)
				if (chosen.quarters[i] != index || at == null) {
					continue
				}
				kept.remove(at)
				changed = true
				while (tile_of(block, key).find_object(mo_building) != null) {
					local err = remover.work(player, tile_of(block, key))
					if (err != null) {
						return err
					}
				}
			}
		}
	}
	return kept.len()
}

// Whether two results of read_tiles for the same block lead to the same plan.
function is_same_block(a, b)
{
	foreach (name in ["open", "free", "on_roads", "starts"]) {
		if (a[name].len() != b[name].len()) {
			return false
		}
		foreach (i, value in a[name]) {
			if (value != b[name][i]) return false
		}
	}
	return a.station == b.station && a.land_price == b.land_price
}

// Work out what a click on the block at (ox,oy) builds, without changing anything.
// last is the plan from before a pause, or null. It is used again if the block is the same.
// Returns an error message, null if there is no place for another stop, or a table:
//   block   what read_tiles returned
//   chosen  the stops, as plan_stops returned them
//   pieces  the pieces that join them, as join_stops returned them
function plan_click(player, ox, oy, last = null)
{
	local block = read_tiles(player, ox, oy)
	if (typeof block == "string") {
		return block
	}
	if (block.stop == null) {
		return "No such bus stop is available yet"
	}
	if (!has_open_quarter(block.open)) {
		return "Stops cover all land of this block already"
	}
	if (typeof last == "table" && is_same_block(block, last.block)) {
		return { block = block, chosen = last.chosen, pieces = last.pieces }
	}
	// One plan only: another one could give a quarter a third stop.
	local chosen = plan_stops(block)
	if (chosen.stops.len() == 0) {
		return null
	}
	return { block = block, chosen = chosen, pieces = join_stops(block, chosen.stops) }
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return "The grid block does not fit on the map"
	}
	if (get_ops_remaining() < SAVED_OPS) {
		wait_for_operations()
	}
	local plan = null
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan is
		// good if there was no pause since here.
		local received = received_operations()
		plan = plan_click(player, ox, oy, plan)
		// Look for a pause last, as build_grid_block does.
		local ready = typeof plan != "table" || get_ops_remaining() >= PIECE_OPS * (plan.pieces.len() + 1)
		if (ready && received_operations() == received) {
			break
		}
		if (waited) {
			return typeof plan != "table" ? plan : "The stops are too much to build in one go"
		}
		// Read the block again with as many operations as possible, and plan again if it changed.
		wait_for_operations()
		waited = true
	}
	if (typeof plan != "table") {
		return plan
	}
	local block = plan.block
	local chosen = plan.chosen
	local open = clone block.open
	local before = block.starts.len()
	local built = build_stops(player, block, chosen.stops, plan.pieces)
	if (typeof built == "string") {
		return built
	}
	local count = keep_whole_quarters(player, block, open, chosen, block.starts.slice(before))
	return typeof count == "string" ? count : null
}
