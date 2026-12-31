// Adds stops to the quarters of a block: 1 or 2 new ones that cover all land of a quarter,
// or none. grids.md describes the rules. Keys are those of tile_key.

// What a temporary piece of station can stand on, see read_tiles.
const ON_LAND = 1
const ON_ROAD = 2
const ON_TRACK = 3
const OVER_TRACK = 4

// More operations than building and removing one piece of a chain takes.
const PIECE_OPS = 300

// With at least this many operations left, waiting gives almost no more.
const SAVED_OPS = 49000

// The tiles where a piece can stand are a list of numbers with a bit for each key. A number
// holds 4 rows of tiles, so a step of a search takes 4 of them instead of 225 tiles.
const WORD = 60
const WORDS = 4

// The land that no stop covers is a list with a number for each row of a block. Its bits
// are the tiles of the row, with the lowest for x = 0. Only the tiles inside the outer
// roads have to be covered: the outer roads belong to the neighbouring blocks too. Stops can
// stand on the outer roads, where the roads inside are not enough.

// How many of the 6 bits of a number are set.
bit_counts <- [0]
while (bit_counts.len() < 64) {
	bit_counts.append(bit_counts[bit_counts.len() / 2] + bit_counts.len() % 2)
}

// How many tiles a stop reaches in each direction.
function stop_reach()
{
	return settings.get_station_coverage()
}

// Whether the stop can stand on a road that goes on. A terminus cannot.
function is_through_stop(desc)
{
	return !desc.is_terminus() && desc.can_be_built_aboveground()
}

// The cheapest stop for passengers and mail that can be built now on a road that goes on, or null.
function pick_block_stop()
{
	return cheapest_building(building_desc_x.get_available_stations(building_desc_x.station, wt_road,
		good_desc_x.passenger), @(desc) desc.enables_mail() && is_through_stop(desc))
}

// Available buildings depend on the timeline month, or stay fixed
// without a timeline. Cache descriptors only, never tiles or stations.
temporary_month <- null
temporary_pieces <- {}

// The cheapest building of this type for which fits(building) holds, for a temporary piece of
// station, or null. It does not matter what a piece is for or how much fits in.
function pick_temporary(type, waytype, fits)
{
	local month = world.use_timeline() ? world.get_time().raw : -1
	if (temporary_month != month) {
		temporary_month = month
		temporary_pieces = {}
	}
	local key = type * 1000 + waytype
	if (key in temporary_pieces) return temporary_pieces[key]
	local best = null
	foreach (good in good_desc_list_x()) {
		best = cheapest_building(building_desc_x.get_available_stations(type, waytype, good), fits, best)
		// 0 is passengers, 1 is mail, and all others use the same buildings
		if (good.get_catg_index() > 1) break
	}
	temporary_pieces[key] <- best
	return best
}

// The cheapest stop that can be built on a road now.
function pick_road_piece()
{
	return pick_temporary(building_desc_x.station, wt_road, is_through_stop)
}

// The cheapest building of one tile that can extend a station now, or null. Freight
// ones are the cheapest in pak192.comic.
function pick_extension()
{
	return pick_temporary(building_desc_x.station_extension, wt_all,
		@(desc) is_one_tile(desc) && desc.can_be_built_aboveground())
}

// The cheapest platform of one tile that trains of this waytype can go through now, or null.
function pick_platform_piece(waytype)
{
	return pick_temporary(building_desc_x.station, waytype, @(desc) is_one_tile(desc) && is_through_stop(desc))
}

// The cheapest elevated way with a platform for it that can be built now, as { way, platform, cost }, or
// null. The cost is that of a piece over a track: 2 tiles of the way and a platform, with their removal.
function pick_elevated()
{
	local best = null
	foreach (waytype in [wt_rail, wt_narrowgauge, wt_monorail, wt_maglev]) {
		local platform = pick_platform_piece(waytype)
		if (platform == null) continue
		foreach (way in way_desc_x.get_available_ways(waytype, st_elevated)) {
			// removing a way costs as much as building it
			local cost = 4 * way.get_cost() + platform.get_cost() + REMOVE_STOP_COST
			if (best == null || cost < best.cost) best = { way = way, platform = platform, cost = cost }
		}
	}
	return best
}

// The ground of the tile with this key.
function tile_of(block, key)
{
	return square_x(block.ox + key % ROW - 1, block.oy + key / ROW - 1).get_ground_tile()
}

// Any combination of directions on a single axis is straight.
stop_bend <- []
for (local d = 0; d < 16; d++) stop_bend.append((d & dir.northsouth) && (d & dir.eastwest))

// The same neighbours are tested repeatedly while tracing chains back.
// Include the padding so that the edges need no special cases.
stop_bits <- []
stop_words <- []
for (local key = 0; key < ROW * ROW; key++) {
	stop_bits.append(1 << key % WORD)
	stop_words.append(key / WORD)
}

// Visit the outer roads in the same tie order for every block.
outer_keys <- []
for (local i = 1; i < GRID_STEP; i++) {
	outer_keys.extend([tile_key(i, 0), tile_key(0, i), tile_key(GRID_STEP, i), tile_key(i, GRID_STEP)])
}

// One bit per column, in scan order.
stop_columns <- []
for (local x = 0; x <= GRID_STEP; x++) stop_columns.append(1 << x)

// Read the block at (ox,oy). Its station is the one with a tile inside the outer roads. One
// that is only on the outer roads belongs to a neighbouring block. Returns an error message
// if the block has two stations or one of another company, or a table:
//   station   the id of the player's station in the block, or null
//   starts    the keys of its tiles in the block
//   stop      the kind of stop to build, see pick_block_stop. null if there is none that can be
//             built now
//   extension the building for the temporary pieces on land, or null
//   road_piece the stop for the temporary pieces on roads
//   platform  the platform for the temporary pieces on tracks, or null
//   elevated  the way and platform for those over tracks, see pick_elevated, or null
//   tiles     ground positions for building, by key
//   kinds     ON_LAND, ON_ROAD, ON_TRACK or OVER_TRACK for the tiles where a piece of station can
//             stand, by key, and 0 for all others
//   open      the land that no stop covers, by row
//   free      the tiles of kinds that are not 0, as bits, see WORD. Those that are OVER_TRACK are
//             left out if the chains do not need them, see add_elevated
//   on_roads  those of them that are ON_ROAD
//   over      those of them that are OVER_TRACK, or null without any
//   land_price rounded cost of land in road pieces, for the search. A track costs as much there
//   elevated_price the same for a piece over a track, at least 2 and at least land_price
//   land_cost, road_cost, track_cost prices including removal, for comparing whole trees
//   roads     the keys of the tiles inside the outer roads that were ON_ROAD
function read_tiles(player, ox, oy)
{
	local extension = pick_extension()
	local block = {
		ox = ox, oy = oy, station = null, starts = [], stop = null, extension = extension,
		tiles = array(ROW * ROW), kinds = array(ROW * ROW, 0), open = array(GRID_STEP + 1, 0),
		free = array(WORDS, 0), roads = [], road_piece = pick_road_piece(),
		on_roads = array(WORDS, 0), land_price = 1, road_cost = 1, land_cost = 1,
		platform = null, track_cost = 1, elevated = null, over = null, elevated_price = 1
	}
	if (extension != null && block.road_piece != null) {
		local road_cost = block.road_piece.get_cost() + REMOVE_STOP_COST
		block.road_cost = road_cost
		block.land_cost = extension.get_cost() + REMOVE_STOP_COST
		block.land_price = max((block.land_cost + road_cost / 2) / road_cost, 1)
	}
	local found = scan_tiles(player, block)
	local shared = find_station(player, block, found.halts)
	if (typeof shared == "string") {
		return shared
	}
	// A station may extend far outside this block. Use only the squares we read.
	foreach (key in block.starts) cover(block, key % ROW - 1, key / ROW - 1)
	foreach (entry in shared) {
		if (entry[1]) cover(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
	block.stop = pick_block_stop()
	if (block.stop == null) {
		return block
	}
	add_busy_roads(player, block, found.busy_roads)
	local over = found.tracks.len() ? add_tracks(player, block, found.tracks) : null
	block.roads.sort()
	// A piece next to the station of another block could join that one instead.
	foreach (entry in shared) {
		close_around(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
	read_ring(player, block)
	if (over != null && over.len() && !is_connected(block)) add_elevated(block, over)
	return block
}

// Read the tiles of the block for read_tiles. Fills in its tiles, kinds, free, on_roads and roads, and
// open as if there were no stops. Returns a table:
//   halts       the tiles with a station, as [key, the player's station or null, the station]
//   busy_roads  the flat, straight road tiles with something else on them, or with a road of another
//               company, as [key, tile, whether the road is vertical]. They are not in kinds yet
//   tracks      the tiles with a track, also those of busy_roads, as [key, tile]. They are not in kinds
//               yet either
//
// This goes over every tile, so it is written for few script operations: the tiles
// with nothing on them and the roads with nothing else on them need no closer look.
function scan_tiles(player, block)
{
	local ox = block.ox
	local oy = block.oy
	local tiles = block.tiles
	local kinds = block.kinds
	local open = block.open
	local free = block.free
	local on_roads = block.on_roads
	local roads = block.roads
	local extension = block.extension
	local halts = []
	local busy_roads = []
	local tracks = []
	// the tiles of a row that are inside the outer roads, as bits
	local inside = (1 << GRID_STEP) - 2
	// A local variable costs fewer operations than a global one.
	local player_nr = player.nr
	local level = slope.flat
	local road_type = wt_road, rail_type = wt_rail
	local north_south = dir.northsouth
	// Moving the square costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	// The native count reads x, y and z directly. Use the ground tile
	// as its receiver instead of copying those fields into a list.
	local object_count = tile_object_list_x.get_count
	local way = mo_way, building = mo_building, one = 1
	local columns = stop_columns
	local bend = stop_bend, tops = slope_tops
	local land = ON_LAND, road_kind = ON_ROAD
	for (local row = 0; row <= GRID_STEP; row++) {
		square.y = oy + row
		local inner = row % GRID_STEP != 0
		local first = (row + 1) * ROW + 1
		local key = first - 1
		local open_row = 0
		local land_row = 0
		local road_row = 0
		square.x = ox - 1
		foreach (bit in columns) {
			key++
			square.x++
			local tile = square.get_ground_tile()
			tiles[key] = tile
			local halt = square.get_halt()
			if (halt) {
				// Two companies can have stations above each other.
				halts.append([key, square.get_player_halt(player), halt])
			}
			if (tile.is_empty()) {
				open_row = open_row | bit
				if (extension) {
					// Removal takes a power line first, and building removes a label.
					if (object_count.call(tile)) {
						if (tile.can_remove_all_objects(player) != null || tile.find_object(mo_powerline) != null
							|| tile.find_object(mo_label) != null) continue
					}
					local corners = tile.get_slope()
					if (corners != level) {
						if (square.get_tile_at_height(tile.z + 1)) continue
						// a foundation as high as the highest corner
						if (tops[corners] == 2 && square.get_tile_at_height(tile.z + 2)) continue
					}
					kinds[key] = land
					land_row = land_row | bit
				}
				continue
			}
			local dirs = tile.get_way_dirs(road_type)
			if (dirs) {
				// a stop needs a flat and straight road
				if (bend[dirs] || tile.get_slope() != level) {
					continue
				}
				// A single object has to be the road. Player 1 is public.
				if (object_count.call(tile) == one) {
					local owner = tile.find_object(way).get_owner()
					if (owner.nr == player_nr || owner.nr == 1 || !owner.is_valid()) {
						kinds[key] = road_kind
						road_row = road_row | bit
						if (inner && bit & inside) roads.append(key)
						continue
					}
				}
				busy_roads.append([key, tile, (dirs & north_south) != 0])
				if (tile.has_way(rail_type)) tracks.append([key, tile])
			}
			else if (tile.find_object(building) != null && !tile.is_water() && !tile.has_ways() && tile.get_halt() == null) {
				open_row = open_row | bit
			}
			else if (tile.has_way(rail_type)) tracks.append([key, tile])
		}
		local word = first / WORD, shift = first % WORD
		free[word] = free[word] | (land_row | road_row) << shift
		on_roads[word] = on_roads[word] | road_row << shift
		if (inner) {
			open[row] = open_row & inside
		}
	}
	return { halts = halts, busy_roads = busy_roads, tracks = tracks }
}

// Find the station of the block among halts, those of scan_tiles. Fills in the station and the starts of
// the block. Returns an error message, or the tiles with only stations of neighbouring blocks, as in halts.
function find_station(player, block, halts)
{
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
	local shared = []
	foreach (entry in halts) {
		if (entry[1] && entry[1].id == block.station) {
			block.starts.append(entry[0])
		}
		else if (entry[2].id != block.station) {
			shared.append(entry)
		}
	}
	if (station != null && !station.can_use_halt(player)) {
		return "The station in this block belongs to another company"
	}
	return shared
}

// Add those of busy_roads, the road tiles of scan_tiles, where nothing is in the way of a stop.
function add_busy_roads(player, block, busy_roads)
{
	local free = block.free
	local on_roads = block.on_roads
	foreach (road in busy_roads) {
		local kind = { junction = false, vertical = road[2] }
		if (find_obstacle(player, road[1], kind, true) == 0) {
			local key = road[0]
			local bit = 1 << key % WORD
			block.kinds[key] = ON_ROAD
			free[key / WORD] = free[key / WORD] | bit
			on_roads[key / WORD] = on_roads[key / WORD] | bit
			if (is_inside(key)) block.roads.append(key)
		}
	}
}

// Add those of tracks, the track tiles of scan_tiles, that can get a platform: flat, straight ones of the
// player or the public player, with nothing else on them but overhead wire. Returns the keys of the other
// flat ones, such as curves and tiles with a signal. Their kind is OVER_TRACK, but no piece can stand there
// before add_elevated.
function add_tracks(player, block, tracks)
{
	local platform = pick_platform_piece(wt_rail)
	block.platform = platform
	if (platform != null) block.track_cost = platform.get_cost() + REMOVE_STOP_COST
	local over = []
	foreach (track in tracks) {
		local tile = track[1]
		local way = tile.get_way(wt_rail)
		// border posts and tram tracks have another system type
		if (tile.get_slope() != slope.flat || way.get_desc().get_system_type() != st_flat) continue
		local dirs = tile.get_way_dirs(wt_rail)
		local owner = way.get_owner()
		local kind = platform != null && dirs && !stop_bend[dirs]
			&& (owner.nr == player.nr || owner.nr == 1 || !owner.is_valid()) ? ON_TRACK : OVER_TRACK
		foreach (object in tile.get_objects()) {
			local type = object.get_type()
			if (type == mo_way ? object.get_waytype() == wt_rail : type == mo_wayobj || is_harmless(type)) continue
			// the tool that removes the platform would remove a signal first
			if (type == mo_signal || type == mo_roadsign || type == mo_train || type == mo_crossing || type == mo_label
				|| (type == mo_way && object.get_waytype() == wt_road)) {
				kind = OVER_TRACK
				continue
			}
			kind = 0
			break
		}
		local key = track[0]
		block.kinds[key] = kind
		if (kind == ON_TRACK) block.free[key / WORD] = block.free[key / WORD] | 1 << key % WORD
		else if (kind) over.append(key)
	}
	return over
}

// Whether one chain can reach all roads of the block where a stop can stand.
function is_connected(block)
{
	local start = block.starts.len() ? block.starts : block.roads.slice(0, min(block.roads.len(), 1))
	local reached = reached_roads(block, start).reached
	foreach (i, roads in block.on_roads) {
		if (roads & ~reached[i]) return false
	}
	return true
}

// Let pieces stand over the tracks with these keys, where an elevated way can go over the tile and the
// next one of the track.
function add_elevated(block, over)
{
	block.elevated = pick_elevated()
	if (block.elevated == null) return
	block.elevated_price = max((block.elevated.cost + block.road_cost / 2) / block.road_cost, max(block.land_price, 2))
	block.over = array(WORDS, 0)
	foreach (key in over) {
		if (block.kinds[key] == OVER_TRACK && tile_above(block, key) == null && elevated_ends(block, key).len()) {
			local bit = 1 << key % WORD
			block.free[key / WORD] = block.free[key / WORD] | bit
			block.over[key / WORD] = block.over[key / WORD] | bit
		}
	}
}

// The tile at the height of an elevated way over the tile with this key, or null.
function tile_above(block, key)
{
	local ground = block.tiles[key]
	return square_x(ground.x, ground.y).get_tile_at_height(ground.z + settings.get_way_height_clearance())
}

// The keys of the track tiles beside the one with this key where an elevated way over it can end.
function elevated_ends(block, key)
{
	local z = block.tiles[key].z
	return neighbour_keys.slice(0, 4).map(@(step) key + step).filter(@(i, next) block.kinds[next] >= ON_TRACK
		&& block.tiles[next].z == z && tile_above(block, next) == null)
}

// Build an elevated way over the track tile with this key, if there is none yet. Its other end is over
// another one of the pieces, if it can be, because that one may have no other end. Appends the two ends of
// a new way to raised. Returns the tile above, or null if the game refuses it.
function raise_way(player, block, key, pieces, raised)
{
	local above = tile_above(block, key)
	if (above != null) return above
	local ends = elevated_ends(block, key)
	local shared = ends.filter(@(i, next) pieces.find(next) != null)
	shared.extend(ends)
	foreach (next in shared) {
		if (command_x.build_way(player, block.tiles[key], block.tiles[next], block.elevated.way, true) == null) {
			above = tile_above(block, key)
			raised.append([above, tile_above(block, next)])
			return above
		}
	}
	return null
}

// Look for the player's stations on the tiles around the block, see check_neighbour.
function read_ring(player, block)
{
	local ox = block.ox
	local oy = block.oy
	local square = square_x(0, 0)
	local size = world.get_size()
	// Walk each side once. Clip the ends before looking up squares.
	local left = ox > 0 ? -1 : 0
	local top = oy > 0 ? -1 : 0
	local right = ox + GRID_STEP + 1 < size.x ? GRID_STEP + 1 : GRID_STEP
	local bottom = oy + GRID_STEP + 1 < size.y ? GRID_STEP + 1 : GRID_STEP
	foreach (y in [top, bottom]) {
		if (y == 0 || y == GRID_STEP) continue
		square.y = oy + y
		square.x = ox + left - 1
		for (local x = left; x <= right; x++) {
			square.x++
			local halt = square.get_player_halt(player)
			if (halt) check_neighbour(halt, block, x, y)
		}
	}
	foreach (x in [left, right]) {
		if (x == 0 || x == GRID_STEP) continue
		square.x = ox + x
		square.y = oy - 1
		for (local y = 0; y <= GRID_STEP; y++) {
			square.y++
			local halt = square.get_player_halt(player)
			if (halt) check_neighbour(halt, block, x, y)
		}
	}
}

// A stop of the block's own station in the ring covers land. Next to the station of
// another block, a piece could join that one instead.
function check_neighbour(halt, block, x, y)
{
	if (halt.id == block.station) cover(block, x, y)
	else close_around(block, x, y)
}

// Whether the tile with this key is inside the outer roads.
function is_inside(key)
{
	return (key % ROW - 1) % GRID_STEP != 0 && (key / ROW - 1) % GRID_STEP != 0
}

// The tiles of a row that a stop at x reaches, as bits.
function reached_bits(x, reach)
{
	local first = x > reach ? x - reach : 0
	local last = x + reach < GRID_STEP ? x + reach : GRID_STEP
	return (1 << (last + 1)) - (1 << first)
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
	local bits = ~reached_bits(x, reach)
	local last = y + reach < GRID_STEP ? y + reach : GRID_STEP
	for (local row = y > reach ? y - reach : 0; row <= last; row++) {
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

function quarter_has_land(open, middle)
{
	local y = middle[1]
	return (open[y - 2] | open[y - 1] | open[y] | open[y + 1] | open[y + 2]) & (31 << (middle[0] - 2))
}

// Whether some quarter has land that no stop covers.
function has_open_quarter(open)
{
	foreach (middle in QUARTERS) {
		if (quarter_has_land(open, middle)) return true
	}
	return false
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

// Pack a quarter into 25 bits, five per row. Multiplying the horizontal
// reach by a column of bits repeats it on exactly the rows a stop covers.
// A pair works if the two masks of uncovered tiles have no bit in common.
function cover_quarter(land, middle, places, outer)
{
	local shift = middle[0] - 2
	local top = middle[1] - 2
	land = land >> shift
	local left = []
	local seconds = []
	foreach (i, place in places) {
		local first = place.first > top ? place.first - top : 0
		local last = place.last < top + 4 ? place.last - top : 4
		local column = ((1 << (5 * (last + 1))) - (1 << (5 * first))) / 31
		local rest = land & ~((place.bits >> shift & 31) * column)
		if (!rest) return [place]
		left.append(rest)
		if (!outer || place.outer) seconds.append(i)
	}
	foreach (i, rest in left) {
		foreach (j in seconds) {
			if (!(rest & left[j])) return [places[i], places[j]]
		}
	}
	return null
}

// A place for a stop. outer is whether it is on the outer roads.
function stop_place(key, outer, reach)
{
	local x = key % ROW - 1
	local y = key / ROW - 1
	return {
		key = key, x = x, y = y, bits = reached_bits(x, reach), first = y > reach ? y - reach : 0,
		last = y + reach < GRID_STEP ? y + reach : GRID_STEP, outer = outer
	}
}

// Go over the quarters once, and add 1 or 2 of these places to chosen for each one that they
// cover all of. With outer, one of them has to be on the outer roads, because the places inside
// failed before, and only the first such quarter gets stops. Returns whether one got stops.
function cover_quarters(chosen, keys, outer)
{
	local counts = bit_counts
	local reach = stop_reach()
	local far = reach + 2
	local open = chosen.open
	local failed = outer ? chosen.failed_outer : chosen.failed
	local more = false
	foreach (index, middle in QUARTERS) {
		local rows = quarter_open(open, middle)
		// Open land only shrinks. Identical rows mean the last failure still applies.
		local land = rows[0] | rows[1] << 5 | rows[2] << 10 | rows[3] << 15 | rows[4] << 20
		if (land == 0 || land == failed[index]) {
			continue
		}
		// The middle wins every tie and reaches the entire quarter at radius 2.
		local center = tile_key(middle[0], middle[1])
		local found = null
		if (far >= 4 && chosen.roads.find(center) != null) {
			found = [stop_place(center, false, reach)]
		}
		else {
			// At reach two, only the middle can cover three corners.
			// If all four need coverage, each of a pair must cover a
			// whole side, so its row or column passes through the middle.
			local mx = middle[0], my = middle[1]
			local corners = 17 << (mx - 2)
			local aligned = reach == 2 && (rows[0] & rows[4] & corners) == corners
			// Preserve road order at equal distances. Work out coverage
			// only for candidates that can help this quarter.
			local buckets = array(2 * far + 1)
			local inside = chosen.roads.len()
			foreach (i, key in keys) {
				local x = key % ROW - 1, y = key / ROW - 1
				if (aligned && x != mx && y != my) continue
				local dx = x > mx ? x - mx : mx - x
				local dy = y > my ? y - my : my - y
				if (dx > far || dy > far || chosen.stops.find(key) != null) continue
				local distance = dx + dy
				if (buckets[distance] == null) buckets[distance] = []
				buckets[distance].append(stop_place(key, i >= inside, reach))
			}
			local near = []
			foreach (bucket in buckets) if (bucket != null) near.extend(bucket)
			found = cover_quarter(land, middle, near, outer)
		}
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
//   roads         reachable road keys inside the outer roads
//   failed        which open tiles each quarter had when those could not cover it
//   failed_outer  the same for all places
function choose_stops(block, part)
{
	local count = QUARTERS.len()
	local chosen = {
		stops = [], covered = 0, quarters = [], open = clone block.open,
		roads = part.roads,
		failed = array(count, 0), failed_outer = array(count, 0)
	}
	while (cover_quarters(chosen, chosen.roads, false) && has_open_quarter(chosen.open)) {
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
	// Outer roads follow all inner roads in the tie order.
	local all = clone chosen.roads
	local words = stop_words, bits = stop_bits, roads = block.on_roads, reached = part.reached
	foreach (key in outer_keys) {
		local word = words[key]
		if (reached[word] & roads[word] & bits[key]) all.append(key)
	}
	while (has_open_quarter(chosen.open) && cover_quarters(chosen, all, true)) {
		while (cover_quarters(chosen, chosen.roads, false) && has_open_quarter(chosen.open)) {
		}
	}
}

// At radius two each middle covers exactly its own quarter and wins
// every tie. Without a station the first component must also win on
// total coverage, so only try this when no open land lies between quarters.
function middle_stops(block)
{
	if (stop_reach() != 2) return null
	local open = block.open
	if (block.station == null) {
		if (open[6]) return null
		foreach (row in open) if (row & (1 << 6)) return null
	}
	local stops = [], quarters = []
	foreach (i, middle in QUARTERS) {
		if (quarter_has_land(open, middle)) {
			local key = tile_key(middle[0], middle[1])
			if (block.kinds[key] != ON_ROAD) return null
			stops.append(key)
			quarters.append(i)
		}
	}
	return { stops = stops, quarters = quarters }
}

// Choose the stops and their quarters in one connected component.
function plan_stops(block)
{
	if (block.station != null) {
		local centers = middle_stops(block)
		local part = reached_roads(block, block.starts, centers)
		if (part == null) return centers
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
			local centers = best == null ? middle_stops(block) : null
			local part = reached_roads(block, [key], centers)
			if (part == null) return centers
			if (part.roads.len() == block.roads.len()) {
				local chosen = choose_stops(block, part)
				add_outer_stops(block, part, chosen)
				return chosen
			}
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
// Return null early if the component reaches all the proposed middles.
function reached_roads(block, keys, centers = null)
{
	local free = block.free
	local reached = array(WORDS, 0)
	foreach (key in keys) {
		reached[key / WORD] = reached[key / WORD] | 1 << key % WORD
	}
	// The two rows of middles are in words 1 and 2.
	local upper = 0, lower = 0
	if (centers != null) {
		foreach (key in centers.stops) {
			if (key / WORD == 1) upper = upper | 1 << key % WORD
			else lower = lower | 1 << key % WORD
		}
	}
	// Include occupied starts. Keep the four words in locals throughout
	// the flood, masking out the border after each expansion.
	local a = reached[0], b = reached[1], c = reached[2], d = reached[3]
	local f0 = free[0] | a, f1 = free[1] | b, f2 = free[2] | c, f3 = free[3] | d
	// Keep the shift counts in registers throughout the search.
	local one = 1, row = ROW, cross = WORD - ROW
	while (true) {
		local x = a | a << one | a >> one
		local y = b | b << one | b >> one
		local z = c | c << one | c >> one
		local w = d | d << one | d >> one
		local u = (x | x << row | x >> row | y << cross) & f0
		local v = (y | y << row | y >> row | x >> cross | z << cross) & f1
		local m = (z | z << row | z >> row | y >> cross | w << cross) & f2
		local n = (w | w << row | w >> row | z >> cross) & f3
		if (centers != null && (v & upper) == upper && (m & lower) == lower) return null
		if (u == a && v == b && m == c && n == d) break
		a = u
		b = v
		c = m
		d = n
	}
	reached = [a, b, c, d]
	local kinds = block.kinds
	local roads = []
	foreach (key in block.roads) {
		if (kinds[key] && reached[key / WORD] & 1 << key % WORD) roads.append(key)
	}
	return { roads = roads, reached = reached }
}

// The keys of the cheapest chain from the pieces in tree to one of the goals, with the goal as
// the last one, or null if there is no way. tree holds the pieces as bits in four words, like
// block.free.
//
// The search goes over the tiles in the order of their price, counted in pieces on roads.
// A piece on land costs as much as some of them, so the search comes to it as many steps
// later.
function chain_from_tree(block, tree, goals, diagonal, shared)
{
	// Literal array indices cost a load on each use in Squirrel.
	local zero = 0, one = 1, two = 2, three = 3
	local bits = stop_bits, words = stop_words
	local price = block.land_price
	local roads = block.on_roads
	local free = block.free
	// The first two trees start at the same tiles. The second search
	// has one target from the original set, so it cannot finish earlier
	// than the nearest target. Resume at that price, including ties.
	local steps, reached
	if (shared != null && shared.steps != null) {
		steps = shared.steps
		reached = steps.top()
	}
	else {
		// A resumed search may compare against step zero after the
		// first tree has grown another branch. Keep its original bits.
		reached = shared == null ? tree : clone tree
		steps = [reached]
		if (shared != null) shared.steps = steps
	}
	local goal = null
	// Each step stores four reached words and the four neighbours
	// from the preceding step, due on land after the extra delay.
	local near0 = 4, near1 = 5, near2 = 6, near3 = 7
	local r0 = roads[zero], r1 = roads[one], r2 = roads[two], r3 = roads[three]
	local f0 = free[zero], f1 = free[one], f2 = free[two], f3 = free[three]
	// Pieces over tracks cost more than those on land, so they come even later.
	local over = block.over, high = price
	local o0, o1, o2, o3
	if (over != null) {
		high = block.elevated_price
		o0 = f0 & over[zero]
		o1 = f1 & over[one]
		o2 = f2 & over[two]
		o3 = f3 & over[three]
		f0 = f0 & ~o0
		f1 = f1 & ~o1
		f2 = f2 & ~o2
		f3 = f3 & ~o3
	}
	local a = reached[zero], b = reached[one], c = reached[two], d = reached[three]
	local first = goals[zero]
	local word = words[first]
	local bit = bits[first]
	// Most branches have only one or two targets. Keep their tie order.
	local count = goals.len()
	local second_word, second_bit
	if (count > one) {
		second_word = words[goals[one]]
		second_bit = bits[goals[one]]
	}
	local delayed = steps.len() - price
	if (reached[word] & bit) goal = first
	// Keep the shift counts in registers throughout the search.
	local row = ROW, cross = WORD - ROW
	while (goal == null) {
		// Same expansion as reached_roads, with a delay for land.
		local x = a | a << one | a >> one
		local y = b | b << one | b >> one
		local z = c | c << one | c >> one
		local w = d | d << one | d >> one
		local u = x | x << row | x >> row | y << cross
		local v = y | y << row | y >> row | x >> cross | z << cross
		local m = z | z << row | z >> row | y >> cross | w << cross
		local n = w | w << row | w >> row | z >> cross
		a = a | u & r0
		b = b | v & r1
		c = c | m & r2
		d = d | n & r3
		if (delayed >= zero) {
			if (price == one) {
				a = a | u & f0
				b = b | v & f1
				c = c | m & f2
				d = d | n & f3
			}
			else {
				local late = steps[delayed + one]
				a = a | late[near0] & f0
				b = b | late[near1] & f1
				c = c | late[near2] & f2
				d = d | late[near3] & f3
			}
		}
		// high is at least 2 with pieces over tracks, so the step with their neighbours is there.
		local first_due = steps.len() - high
		if (first_due >= zero) {
			if (over != null) {
				local late = steps[first_due + one]
				a = a | late[near0] & o0
				b = b | late[near1] & o1
				c = c | late[near2] & o2
				d = d | late[near3] & o3
			}
			// Reach only grows. No change over the highest price
			// means that no pending neighbour can extend the search.
			local old = steps[first_due]
			if (a == old[zero] && b == old[one] && c == old[two] && d == old[three]) return null
		}
		delayed++
		reached = [a, b, c, d, u, v, m, n]
		steps.append(reached)
		if (reached[word] & bit) goal = first
		else if (count > one) {
			if (reached[second_word] & second_bit) goal = goals[one]
			else for (local i = two; i < count; i++) {
				local key = goals[i]
				if (reached[words[key]] & bits[key]) {
					goal = key
					break
				}
			}
		}
	}
	local chain = [goal]
	local key = goal
	local i = steps.len() - 1
	local kinds = block.kinds
	local offsets = diagonal ? diagonal_keys : neighbour_keys
	local road = ON_ROAD
	while ((i -= kinds[key] == road ? one : kinds[key] == OVER_TRACK ? high : price) > 0) {
		local step = steps[i]
		// Rounding the land price down can make two paths tie. Prefer roads.
		local previous = null
		foreach (offset in offsets) {
			local next = key + offset
			if (step[words[next]] & bits[next]) {
				if (kinds[next] == road) {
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

diagonal_keys <- [-ROW + 1, -ROW - 1, ROW - 1, ROW + 1, -ROW, -1, 1, ROW]

// Grow a tree from the station or the first stop. Optionally cross the
// block first so that later branches can share the middle of the chain.
function grow_tree(block, left, across, diagonal, shared = null)
{
	local tree = array(WORDS, 0)
	local words = stop_words, bits = stop_bits
	foreach (key in block.starts) tree[words[key]] = tree[words[key]] | bits[key]
	local pieces = []
	if (block.station == null) {
		pieces.append(left.remove(0))
		local first = pieces[0]
		tree[first / WORD] = 1 << first % WORD
	}
	while (left.len()) {
		local chain = chain_from_tree(block, tree, across ? [left.top()] : left, diagonal, shared)
		shared = null
		if (chain == null) break
		// Only add the new branch. The search never backtracks to
		// step zero, so the starting bits can be reused in place.
		if (left.len() > 1) {
			foreach (key in chain) tree[words[key]] = tree[words[key]] | bits[key]
		}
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

// All candidates contain the same permanent stops, so their prices cancel.
function tree_cost(block, pieces)
{
	local cost = 0, on_road = ON_ROAD, on_land = ON_LAND
	local kinds = block.kinds
	local road = block.road_cost, land = block.land_cost
	foreach (key in pieces) {
		local kind = kinds[key]
		cost += kind == on_road ? road : kind == on_land ? land : kind == ON_TRACK ? block.track_cost : block.elevated.cost
	}
	return cost
}

// plan_stops selected goals in one connected component. Compare at most
// three ways to join them, keeping the nearest-first tree on ties. With
// one stop per quarter, the first and last goals are opposite corners.
function join_stops(block, goals)
{
	local shared = { steps = null }
	local best = grow_tree(block, clone goals, false, false, shared)
	local n = goals.len()
	if (n < 2 || n > 4) return best
	local cost = tree_cost(block, best)
	local alternative = clone goals
	if (block.station == null) {
		// A diagonal is less useful without a road beside the central junction.
		if (n < 3 || (block.kinds[tile_key(5, 6)] != ON_ROAD && block.kinds[tile_key(7, 6)] != ON_ROAD)) return best
	}
	else {
		// Keep the existing all-road build order for larger expansions.
		// For a pair, try diagonal steps toward the middle on ties. Start
		// with the last goal on roads, the first when crossing land.
		if (n > 2 && cost == best.len() * block.road_cost) return best
		if (n == 2 && cost != best.len() * block.road_cost) alternative.reverse()
	}
	local other = grow_tree(block, alternative, true, block.station != null && n == 2, shared)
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

// The building for a temporary piece of this kind.
function piece_on(block, kind)
{
	if (kind == ON_ROAD) return block.road_piece
	if (kind == ON_LAND) return block.extension
	return kind == ON_TRACK ? block.platform : block.elevated.platform
}

// Build the pieces that join_stops returned for the goals, and then remove all of them but
// the stops on the goals. If a piece cannot be built or does not join the station, take its
// tile out of the kinds, and leave out the pieces after it. Returns how many stops are
// there, or null if a piece could not be removed: it stays on the map.
// If click_stop_block has too few operations even after waiting, the game pauses the script
// while the pieces are there.
function build_stops(player, block, goals, pieces, update_coverage = true)
{
	local temporary = []
	// the ends of the elevated ways
	local raised = []
	local built = []
	local tiles = block.tiles, kinds = block.kinds, building = mo_building
	foreach (key in pieces) {
		local tile = tiles[key]
		local is_goal = goals.find(key) != null
		local kind = kinds[key]
		// The map may have changed since the tool read it. The game would accept a stop
		// that is there already.
		local free = tile.find_object(building) == null
		if (free && kind == OVER_TRACK) tile = raise_way(player, block, key, pieces, raised)
		if (!free || tile == null || command_x.build_station(player, tile, is_goal ? block.stop : piece_on(block, kind)) != null) {
			close_tile(block, key)
			break
		}
		// A foundation can change the ground height. Roads stay in place.
		if (kind == ON_LAND) tile = tile_of(block, key)
		local station = tile.get_halt().id
		if (block.station == null) {
			block.station = station
		}
		// On the outer roads a piece can join a station outside the block instead.
		if (station != block.station) {
			temporary.append(tile)
			close_tile(block, key)
			break
		}
		if (is_goal) {
			close_tile(block, key)
			built.append(key)
		}
		else {
			temporary.append(tile)
		}
	}
	local remover = command_x(tool_remover)
	local all_removed = true
	foreach (tile in temporary) {
		// the tool removes one thing at a time, and a city car before the stop
		while (tile.find_object(building) != null) {
			if (remover.work(player, tile) != null) {
				all_removed = false
				break
			}
		}
	}
	foreach (ends in raised) {
		if (command_x(tool_remove_way).work(player, ends[0], ends[1], "" + block.elevated.way.get_waytype()) != null) all_removed = false
	}
	if (!all_removed) {
		return null
	}
	// not earlier, because it takes operations
	foreach (key in built) {
		block.starts.append(key)
		if (update_coverage) cover(block, key % ROW - 1, key / ROW - 1)
	}
	return built.len()
}

// Remove the new stops of each quarter that the stops that stay do not cover all of, until
// every quarter with new stops is covered. open is the land that no stop covered before the
// click, chosen is what plan_stops returned, and added the keys of the stops that were built.
// If the game refuses to remove a stop, that stop and all others stay.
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
			if (!quarter_has_land(rows, middle)) {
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
					if (remover.work(player, tile_of(block, key)) != null) {
						return
					}
				}
			}
		}
	}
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
// Returns an error message, SILENT if there is no place for another stop, null if there is no
// open land, or a table:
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
		return "No bus stop can be built now"
	}
	if (!has_open_quarter(block.open)) {
		return null
	}
	if (typeof last == "table" && is_same_block(block, last.block)) {
		return { block = block, chosen = last.chosen, pieces = last.pieces }
	}
	// One plan only: another one could give a quarter a third stop.
	local chosen = plan_stops(block)
	if (chosen.stops.len() == 0) {
		return SILENT
	}
	return { block = block, chosen = chosen, pieces = join_stops(block, chosen.stops) }
}

// About what building the plan of plan_click costs, in 1/100 credits. A temporary piece costs
// its price and its removal, and on land also the trees and stones there.
function stops_cost(plan)
{
	local block = plan.block
	local cost = 0
	foreach (key in plan.pieces) {
		if (plan.chosen.stops.find(key) != null) {
			cost += block.stop.get_cost()
		}
		else if (block.kinds[key] == ON_ROAD) {
			cost += block.road_piece.get_cost() + REMOVE_STOP_COST
		}
		else if (block.kinds[key] != ON_LAND) {
			cost += block.kinds[key] == ON_TRACK ? block.track_cost : block.elevated.cost
		}
		else {
			cost += block.extension.get_cost() + REMOVE_STOP_COST + clearing_cost(block.tiles[key])
		}
	}
	return cost
}

// Mark the places of the stops that a click on the block at (ox,oy) adds, and build nothing.
// Returns a message for show_refusal: about what the click costs, or why it cannot build.
function preview_stops(player, ox, oy)
{
	if (!is_block_on_map(ox, oy)) {
		return SILENT
	}
	if (get_ops_remaining() < SAVED_OPS) {
		wait_for_operations()
	}
	local plan = plan_click(player, ox, oy)
	if (typeof plan == "string") {
		return plan
	}
	local cost = 0
	if (plan != null) {
		cost = stops_cost(plan)
		outline = []
		foreach (key in plan.chosen.stops) outline.append(plan.block.tiles[key])
		mark_outline()
	}
	return "Stops: about " + credits_text(cost)
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Ctrl, or Command on a Mac, it only shows a preview.
function do_work(player, pos, end, keys)
{
	local ox = block_start(pos.x)
	local oy = block_start(pos.y)
	outline = null
	local text = keys & ctrl_pressed ? preview_stops(player, ox, oy) : click_stop_block(player, ox, oy)
	show_refusal(player, text, ox, oy)
	return null
}

// Add the missing stops to the block at (ox,oy). Returns null, or an error message for
// show_refusal if the tool changes nothing.
function click_stop_block(player, ox, oy)
{
	if (!is_block_on_map(ox, oy)) {
		return SILENT
	}
	if (get_ops_remaining() < SAVED_OPS) {
		wait_for_operations()
	}
	// After a pause, this reads the block again, and plans again only if it changed.
	local plan = plan_in_one_go(@(last) plan_click(player, ox, oy, last),
		@(plan) get_ops_remaining() >= PIECE_OPS * (plan.pieces.len() + 1))
	if (typeof plan != "table") {
		return plan
	}
	local block = plan.block
	local chosen = plan.chosen
	// Keep the original coverage for cleanup if only some stops get built.
	local before = block.starts.len()
	local built = build_stops(player, block, chosen.stops, plan.pieces, false)
	// Only a partial build can invalidate the planned coverage.
	if (built != null && built != chosen.stops.len()) {
		keep_whole_quarters(player, block, block.open, chosen, block.starts.slice(before))
	}
	return null
}
