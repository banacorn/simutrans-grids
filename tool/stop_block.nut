// Adds stops to the quarters of a block: 1 or 2 new ones that cover all land of a quarter,
// or none. grids.md describes the rules. Keys are those of tile_key.

// What a temporary piece of station can stand on, see read_tiles.
const ON_LAND = 1
const ON_ROAD = 2
const ON_TRACK = 3
const RAISED = 4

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
elevated_month <- null
elevated_piece <- null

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

// The cheapest elevated way with a platform for it that can be built now, as { way, platform, way_cost,
// piece_cost }, or null if there is none or a building on land is cheaper. The costs are in 1/100 credits:
// of building and removing 2 tiles of the way, and a platform. In pak192.comic it is a quay wall with a
// landing stage.
function pick_elevated()
{
	local month = world.use_timeline() ? world.get_time().raw : -1
	if (elevated_month == month) return elevated_piece
	local best = null
	foreach (waytype in [wt_rail, wt_narrowgauge, wt_monorail, wt_maglev, wt_water]) {
		local platform = pick_platform_piece(waytype)
		if (platform == null) continue
		local piece_cost = platform.get_cost() + REMOVE_STOP_COST
		foreach (way in way_desc_x.get_available_ways(waytype, st_elevated)) {
			// removing a way costs as much as building it
			local way_cost = 4 * way.get_cost()
			if (best == null || way_cost + piece_cost < best.way_cost + best.piece_cost) {
				best = { way = way, platform = platform, way_cost = way_cost, piece_cost = piece_cost }
			}
		}
	}
	local extension = pick_extension()
	if (best != null && extension != null && best.way_cost + best.piece_cost > extension.get_cost() + REMOVE_STOP_COST) best = null
	elevated_month = month
	elevated_piece = best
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
		tiles = array(ROW * ROW), kinds = array(ROW * ROW, 0), open = array(GRID_STEP + 1, (1 << GRID_STEP) - 2),
		free = array(WORDS, 0), roads = [], road_piece = pick_road_piece(),
		on_roads = array(WORDS, 0), cheap = array(WORDS, 0), land_price = 1, road_cost = 1, land_cost = 1,
		platform = null, track_cost = 1, platforms = {}, raised = pick_elevated(), raised_cost = 1,
		player = player, shared = null, has_outer = false, lowered = {}
	}
	// nothing has to be covered on the outer roads
	block.open[0] = block.open[GRID_STEP] = 0
	if (block.raised != null) block.raised_cost = block.raised.way_cost + block.raised.piece_cost
	if (block.road_piece != null) block.road_cost = block.road_piece.get_cost() + REMOVE_STOP_COST
	if (extension != null && block.road_piece != null) {
		local road_cost = block.road_cost
		block.land_cost = extension.get_cost() + REMOVE_STOP_COST
		block.land_price = max((block.land_cost + road_cost / 2) / road_cost, 1)
	}
	local halts = read_halts(player, ox, oy)
	local shared = find_station(player, block, halts.inside)
	if (typeof shared == "string") {
		return shared
	}
	// A station may extend far outside this block. Use only the squares we read.
	foreach (key in block.starts) cover(block, key % ROW - 1, key / ROW - 1)
	foreach (entry in shared) {
		if (entry[1]) cover(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
	foreach (entry in halts.ring) {
		// A stop of the block's own station in the ring covers land.
		if (entry[1].id == block.station) cover(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
		else shared.append(entry)
	}
	block.stop = pick_block_stop()
	if (block.stop == null) {
		return block
	}
	block.shared = shared
	add_tiles(block, INNER_LINES)
	return block
}

// The tiles of the block in lines from west to east, each as [y, x of the first tile, a bit for each x]:
// those inside the outer roads, and the others.
INNER_LINES <- []
OUTER_LINES <- [[0, 0, stop_columns], [GRID_STEP, 0, stop_columns]]
for (local y = 1; y < GRID_STEP; y++) {
	INNER_LINES.append([y, 1, stop_columns.slice(1, GRID_STEP)])
	OUTER_LINES.append([y, 0, [1]])
	OUTER_LINES.append([y, GRID_STEP, [1 << GRID_STEP]])
}

// Read these lines of tiles, and add the places for pieces there to the block.
function add_tiles(block, lines)
{
	local player = block.player
	local found = scan_tiles(player, block, lines)
	add_busy_roads(player, block, found.busy_roads)
	if (found.tracks.len()) add_tracks(player, block, found.tracks)
	block.roads.sort()
	// A piece next to the station of another block could join that one instead.
	foreach (entry in block.shared) {
		close_around(block, entry[0] % ROW - 1, entry[0] / ROW - 1)
	}
}

// Read the outer roads too, which most blocks do not need. Returns false if they were read before.
function add_outer_tiles(block)
{
	if (block.has_outer) return false
	block.has_outer = true
	add_tiles(block, OUTER_LINES)
	return true
}

// Read the tiles of the block for read_tiles. Fills in its tiles, kinds, free, on_roads and roads, and
// takes the tiles without open land out of open. Returns a table:
//   busy_roads  the flat, straight road tiles with something else on them, or with a road of another
//               company, as [key, tile, whether the road is vertical]. They are not in kinds yet
//   tracks      the tiles with a track, also those of busy_roads, as [key, tile]. They are not in kinds
//               yet either
//
// This goes over every tile, so it is written for few script operations: the tiles
// with nothing on them and the roads with nothing else on them need no closer look.
function scan_tiles(player, block, lines)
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
	local bend = stop_bend, tops = slope_tops
	local land = ON_LAND, road_kind = ON_ROAD, raised = RAISED
	local can_raise = block.raised != null
	local flat_land = can_raise ? RAISED : ON_LAND
	local has_pieces = extension != null || can_raise
	local cheap = block.cheap
	foreach (line in lines) {
		local row = line[0]
		square.y = oy + row
		local inner = row % GRID_STEP != 0
		local first = (row + 1) * ROW + 1
		local key = first + line[1] - 1
		local open_row = 0
		local land_row = 0
		local level_row = 0, raised_row = 0
		local road_row = 0
		square.x = ox + line[1] - 1
		foreach (bit in line[2]) {
			key++
			square.x++
			local tile = square.get_ground_tile()
			tiles[key] = tile
			if (tile.is_empty()) {
				open_row = open_row | bit
				if (has_pieces) {
					// Removal takes a power line first, and building removes a label.
					if (object_count.call(tile)) {
						if (tile.can_remove_all_objects(player) != null || tile.find_object(mo_powerline) != null
							|| tile.find_object(mo_label) != null) continue
					}
					local corners = tile.get_slope()
					if (corners == level) {
						kinds[key] = flat_land
						level_row = level_row | bit
						continue
					}
					if (extension) {
						if (square.get_tile_at_height(tile.z + 1)) continue
						// a foundation as high as the highest corner
						if (tops[corners] == 2 && square.get_tile_at_height(tile.z + 2)) continue
						kinds[key] = land
						land_row = land_row | bit
					}
				}
				continue
			}
			local dirs = tile.get_way_dirs(road_type)
			if (dirs) {
				// a stop needs a flat and straight road
				if (tile.get_slope() != level) continue
				if (bend[dirs]) {
					// a junction or a curve
					if (can_raise && object_count.call(tile) == one) {
						kinds[key] = raised
						raised_row = raised_row | bit
					}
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
		free[word] = free[word] | (land_row | level_row | road_row | raised_row) << shift
		cheap[word] = cheap[word] | (road_row | raised_row | (can_raise ? level_row : 0)) << shift
		on_roads[word] = on_roads[word] | road_row << shift
		if (inner && line[1] == 1) {
			open[row] = open[row] & open_row
		}
	}
	return { busy_roads = busy_roads, tracks = tracks }
}

// The tiles with a station in the block at (ox,oy) and in the ring of tiles around it, by key. Returns a table:
//   inside  those in the block, as [key, the station if the player can use it or null, the station]
//   ring    those around it with a station that the player can use, as [key, the station]
function read_halts(player, ox, oy)
{
	local size = world.get_size()
	local left = ox - 1, top = oy - 1, last = GRID_STEP + 2
	local right = min(left + last, size.x - 1), bottom = min(top + last, size.y - 1)
	local inside = [], ring = []
	local row = ROW
	local square = square_x(0, 0)
	// Several stations can be above each other. This takes the first one, and the first one the player can use.
	local add = function(x, y) {
		square.x = left + x
		square.y = top + y
		local usable = square.get_player_halt(player)
		if (x && y && x != last && y != last) {
			local halt = square.get_halt()
			if (halt) inside.append([y * row + x, usable ? usable : null, halt])
		}
		else if (usable) ring.append([y * row + x, usable])
	}
	local halts = nearby_stations(left, top, right, bottom)
	if (halts != null) {
		local seen = {}
		foreach (halt in halts) {
			foreach (tile in halt.get_tile_list()) {
				local x = tile.x - left, y = tile.y - top
				if (x < 0 || y < 0 || x > last || y > last) continue
				local key = y * row + x
				if (key in seen) continue
				seen[key] <- true
				add(x, y)
			}
		}
	}
	else {
		for (local y = top < 0 ? 1 : 0; top + y <= bottom; y++) {
			for (local x = left < 0 ? 1 : 0; left + x <= right; x++) add(x, y)
		}
	}
	// the order of the tiles, for starts
	local by_key = @(a, b) a[0] <=> b[0]
	inside.sort(by_key)
	ring.sort(by_key)
	return { inside = inside, ring = ring }
}

// Find the station of the block among halts, the tiles inside of read_halts. Fills in the station and the
// starts of the block. Returns an error message, or the tiles with only stations of neighbouring blocks, as in halts.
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
			block.cheap[key / WORD] = block.cheap[key / WORD] | bit
			if (is_inside(key)) block.roads.append(key)
		}
	}
}

// Add those of tracks, the track tiles of scan_tiles, where a piece can stand: over any flat one, or if
// there is no elevated way, a platform on a flat, straight one of the player or the public player, with
// nothing else on it but overhead wire.
function add_tracks(player, block, tracks)
{
	local can_raise = block.raised != null
	local platform = pick_platform_piece(wt_rail)
	block.platform = platform
	if (platform != null) block.track_cost = platform.get_cost() + REMOVE_STOP_COST
	foreach (track in tracks) {
		local key = track[0], tile = track[1]
		local way = tile.get_way(wt_rail)
		// border posts and tram tracks have another system type
		if (tile.get_slope() != slope.flat || way.get_desc().get_system_type() != st_flat) continue
		local dirs = tile.get_way_dirs(wt_rail)
		local owner = way.get_owner()
		local has_room = platform != null && dirs && !stop_bend[dirs]
			&& (owner.nr == player.nr || owner.nr == 1 || !owner.is_valid())
		local kind = can_raise ? RAISED : has_room ? ON_TRACK : 0
		foreach (object in tile.get_objects()) {
			local type = object.get_type()
			if (type == mo_way ? object.get_waytype() == wt_rail : type == mo_wayobj || is_harmless(type)) continue
			// a platform on the ground has no room, or the tool that removes it would remove a signal first
			if (can_raise && (type == mo_signal || type == mo_roadsign || type == mo_train || type == mo_crossing
				|| type == mo_label || (type == mo_way && object.get_waytype() == wt_road))) {
				has_room = false
				continue
			}
			kind = 0
			break
		}
		block.kinds[key] = kind
		if (kind) {
			local word = key / WORD, bit = 1 << key % WORD
			block.free[word] = block.free[word] | bit
			if (can_raise) {
				block.cheap[word] = block.cheap[word] | bit
				if (has_room) block.platforms[key] <- true
			}
		}
	}
}

// The tile at the height of an elevated way over the tile with this key, or null.
function tile_above(block, key)
{
	local ground = block.tiles[key]
	return square_x(ground.x, ground.y).get_tile_at_height(ground.z + settings.get_way_height_clearance())
}

// The elevated ways for the pieces that are RAISED, each as the keys of its two tiles. Two pieces next to
// each other share one. Returns a table:
//   ways     the ways
//   missing  the pieces that get none, as [key, null if something is above it, or else the keys beside it that
//            no other piece takes, where a way cannot end]
// The other end of a way is not over another piece, which would stand below it.
function find_ways(block, pieces)
{
	local ways = [], missing = []
	local kinds = block.kinds, tiles = block.tiles
	local raised = RAISED, level = slope.flat
	local clearance = settings.get_way_height_clearance()
	local square = square_x(0, 0)
	// Nothing can be above a tile of a way, or it would join another way.
	local is_open = function(tile) {
		square.x = tile.x
		square.y = tile.y
		return square.get_tile_at_height(tile.z + clearance) == null
	}
	// the pieces that have no way yet
	local left = {}
	foreach (key in pieces) if (kinds[key] == raised && is_open(tiles[key])) left[key] <- true
	foreach (key in pieces) {
		if (!(key in left)) {
			if (kinds[key] == raised && !is_in_way(ways, key)) missing.append([key, null])
			continue
		}
		delete left[key]
		local z = tiles[key].z
		local end = null
		foreach (step in side_keys) {
			local next = key + step
			if (next in left && tiles[next].z == z) {
				end = next
				delete left[next]
				break
			}
		}
		local unfit = []
		if (end == null) foreach (step in side_keys) {
			local next = key + step
			if (!kinds[next] || pieces.find(next) != null || is_in_way(ways, next)) continue
			local tile = tiles[next]
			if (tile.z == z && tile.get_slope() == level && is_open(tile)) {
				end = next
				break
			}
			unfit.append(next)
		}
		if (end != null) ways.append([key, end])
		else missing.append([key, unfit])
	}
	return { ways = ways, missing = missing }
}

// The result of find_ways, where a piece that can only be raised comes before those that can also stand on the
// ground, if they need the same tile.
function share_ways(block, pieces)
{
	local found = find_ways(block, pieces)
	// Each try puts the pieces that got none to the front.
	for (local tries = 0; tries < 3; tries++) {
		local first = []
		foreach (entry in found.missing) {
			if (is_end_taken(block, entry) && !ground_kind(block, entry[0])) first.append(entry[0])
		}
		if (!first.len()) break
		local only_raised = [], others = []
		foreach (key in pieces) {
			if (first.find(key) != null) continue
			if (block.kinds[key] == RAISED && !ground_kind(block, key)) only_raised.append(key)
			else others.append(key)
		}
		first.extend(only_raised)
		first.extend(others)
		pieces = first
		found = find_ways(block, pieces)
	}
	return found
}

// Whether a tile beside this entry of missing went to another piece, see find_ways.
function is_end_taken(block, entry)
{
	local unfit = entry[1]
	if (unfit == null) return false
	foreach (step in side_keys) {
		local next = entry[0] + step
		if (block.kinds[next] && unfit.find(next) == null) return true
	}
	return false
}

// The piece whose way ends on a tile beside this entry of missing, or null, see find_ways.
function find_rival(block, entry, ways)
{
	if (!is_end_taken(block, entry)) return null
	foreach (way in ways) {
		if (side_keys.find(way[1] - entry[0]) != null) return way[0]
	}
	return null
}

// What can stand on the ground in place of a raised piece: ON_LAND, ON_TRACK, or 0 for nothing.
function ground_kind(block, key)
{
	return can_build_on(block, key) ? ON_LAND : key in block.platforms ? ON_TRACK : 0
}

// Note that no elevated way can go over the tile with this key. On land there is room for a building, and on
// some tracks for a platform. unfit is what find_ways said about it.
function lower_piece(block, key, unfit)
{
	block.lowered[key] <- unfit
	local kind = ground_kind(block, key)
	if (!kind) return close_tile(block, key)
	block.kinds[key] = kind
	block.cheap[key / WORD] = block.cheap[key / WORD] & ~(1 << key % WORD)
}

// Whether the reason why a piece got no way still holds, see find_ways.
function is_still_blocked(block, key, unfit)
{
	if (unfit == null) return tile_above(block, key) != null
	local z = block.tiles[key].z
	foreach (next in unfit) {
		local tile = block.tiles[next]
		if (tile.z == z && tile.get_slope() == slope.flat && tile_above(block, next) == null) return false
	}
	return true
}

// Whether one of the pieces of missing is beside an outer road that was not read yet. A way could end there.
function needs_outer_tiles(block, missing)
{
	if (block.has_outer) return false
	foreach (entry in missing) {
		foreach (step in side_keys) if (block.tiles[entry[0] + step] == null) return true
	}
	return false
}

// Lower the pieces of missing, which find_ways returned. The first time, also lower all other raised tiles with
// something above them, so that the next plan does not run into those.
function lower_pieces(block, missing)
{
	local is_first = !block.lowered.len()
	foreach (entry in missing) lower_piece(block, entry[0], entry[1])
	if (!is_first) return
	local tiles = block.tiles, raised = RAISED
	local clearance = settings.get_way_height_clearance()
	local square = square_x(0, 0)
	foreach (key, kind in block.kinds) {
		if (kind != raised) continue
		local tile = tiles[key]
		square.x = tile.x
		square.y = tile.y
		if (square.get_tile_at_height(tile.z + clearance)) lower_piece(block, key, null)
	}
}

// Whether a building can stand on the tile with this key in place of a raised piece.
function can_build_on(block, key)
{
	return block.extension != null && block.tiles[key].is_empty()
}

// Whether the tile with this key is an end of one of the ways of find_ways.
function is_in_way(ways, key)
{
	foreach (way in ways) if (way[0] == key || way[1] == key) return true
	return false
}

side_keys <- neighbour_keys.slice(0, 4)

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
	block.cheap[key / WORD] = block.cheap[key / WORD] & others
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
	// The station can be the only place inside the outer roads where a chain can start.
	if (add_outer_tiles(block)) part = reached_roads(block, block.station == null ? part.roads : block.starts)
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
		// the other roads can be connected over the outer ones
		if (part.roads.len() != block.roads.len() && add_outer_tiles(block)) part = reached_roads(block, block.starts)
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
			if (add_outer_tiles(block)) return plan_stops(block)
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
// A building on land costs as much as some of them, so the search comes to it as many steps
// later. A raised piece counts as one on a road.
function chain_from_tree(block, tree, goals, diagonal, shared)
{
	// Literal array indices cost a load on each use in Squirrel.
	local zero = 0, one = 1, two = 2, three = 3
	local bits = stop_bits, words = stop_words
	local price = block.land_price
	local cheap = block.cheap
	local free = block.free
	// Two trees can start at the same tiles. The second search goes on
	// where the first one ended.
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
	local r0 = cheap[zero], r1 = cheap[one], r2 = cheap[two], r3 = cheap[three]
	local f0 = free[zero] & ~r0, f1 = free[one] & ~r1, f2 = free[two] & ~r2, f3 = free[three] & ~r3
	// Without buildings on land, nothing comes later.
	local has_land = f0 | f1 | f2 | f3
	if (!has_land) price = one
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
			if (has_land) {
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
			// Reach only grows. No change over the price of land
			// means that no pending neighbour can extend the search.
			local old = steps[delayed]
			if (a == old[zero] && b == old[one] && c == old[two] && d == old[three]) return null
		}
		delayed++
		reached = has_land ? [a, b, c, d, u, v, m, n] : [a, b, c, d]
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
	if (shared != null) {
		// The other tree may have gone past this goal.
		local goal_word = words[goal], goal_bit = bits[goal]
		while (i > 0 && steps[i - 1][goal_word] & goal_bit) i--
	}
	local kinds = block.kinds
	local offsets = diagonal ? diagonal_keys : neighbour_keys
	local road = ON_ROAD, land = ON_LAND, track = ON_TRACK
	while ((i -= kinds[key] == land || kinds[key] == track ? price : one) > 0) {
		local step = steps[i]
		// Rounding the prices can make two paths tie. Prefer roads.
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
	local road = block.road_cost, land = block.land_cost, raised = block.raised_cost
	foreach (key in pieces) {
		local kind = kinds[key]
		cost += kind == on_road ? road : kind == on_land ? land : kind == ON_TRACK ? block.track_cost : raised
	}
	return cost
}

// plan_stops selected goals in one connected component. If the stops cannot meet in the middle of the
// block, compare two trees that cross it first, from different stops, and keep the first one on ties.
function join_stops(block, goals)
{
	local n = goals.len()
	if (n < 2) return grow_tree(block, clone goals, false, false)
	local star = join_in_middle(block, goals)
	if (star != null) return star
	// From a station, both trees start at the same tiles.
	local shared = block.station == null ? null : { steps = null }
	local best = grow_tree(block, clone goals, true, true, shared)
	local other = clone goals
	if (n == 4) other = [goals[1], goals[0], goals[3], goals[2]]
	else other.reverse()
	other = grow_tree(block, other, true, true, shared)
	return tree_cost(block, other) < tree_cost(block, best) ? other : best
}

// The keys of the 2 tiles between the middle of each quarter and the middle of the block, diagonally, by
// the key of the quarter's middle. They start at the quarter.
stop_arms <- {}
foreach (middle in QUARTERS) {
	local x = middle[0], y = middle[1]
	local right = x < GRID_STEP / 2 ? 1 : -1, down = y < GRID_STEP / 2 ? 1 : -1
	stop_arms[tile_key(x, y)] <- [tile_key(x + right, y + down), tile_key(x + 2 * right, y + 2 * down)]
}

// The pieces that join these stops in the middle of the block, if a piece that is not a building can stand
// everywhere on the way, or null. No other tree of 3 or 4 middles has fewer pieces.
function join_in_middle(block, goals)
{
	local arms = stop_arms, kinds = block.kinds, land = ON_LAND
	local ends = clone goals
	if (block.station != null) {
		local start = null
		foreach (key in block.starts) {
			if (key in arms) {
				start = key
				break
			}
		}
		if (start == null) return null
		ends.insert(0, start)
	}
	if (ends.len() < 3) return null
	local hub = tile_key(GRID_STEP / 2, GRID_STEP / 2)
	if (!kinds[hub] || kinds[hub] == land) return null
	local pieces = []
	foreach (i, key in ends) {
		if (!(key in arms)) return null
		local near = arms[key][0], far = arms[key][1]
		if (!kinds[near] || kinds[near] == land || !kinds[far] || kinds[far] == land) return null
		if (i) pieces.extend([far, near, key])
		else {
			if (block.station == null) pieces.append(key)
			pieces.extend([near, far, hub])
		}
	}
	return pieces
}

// The building for a temporary piece of this kind.
function piece_on(block, kind)
{
	if (kind == ON_ROAD) return block.road_piece
	if (kind == ON_LAND) return block.extension
	return kind == ON_TRACK ? block.platform : block.raised.platform
}

// Build the pieces that join_stops returned for the goals, and then remove all of them but
// the stops on the goals. If a piece cannot be built or does not join the station, take its
// tile out of the kinds, and leave out the pieces after it. Returns how many stops are
// there, or null if a piece could not be removed: it stays on the map.
// ways are those of find_ways for the pieces. Without them, it works them out.
// If click_stop_block has too few operations even after waiting, the game pauses the script
// while the pieces are there.
function build_stops(player, block, goals, pieces, update_coverage = true, ways = null)
{
	local temporary = []
	local built = []
	local tiles = block.tiles, kinds = block.kinds, building = mo_building
	// the tiles above those of an elevated way, by key, and the two ends of each way
	local above = {}
	local raised = []
	if (ways == null) ways = share_ways(block, pieces).ways
	foreach (way in ways) {
		if (command_x.build_way(player, tiles[way[0]], tiles[way[1]], block.raised.way, true) != null) continue
		local ends = [tile_above(block, way[0]), tile_above(block, way[1])]
		raised.append(ends)
		foreach (i, key in way) above[key] <- ends[i]
	}
	foreach (key in pieces) {
		local tile = tiles[key]
		local is_goal = goals.find(key) != null
		local kind = kinds[key]
		// The map may have changed since the tool read it. The game would accept a stop
		// that is there already.
		local free = tile.find_object(building) == null
		if (kind == RAISED) {
			if (key in above) tile = above[key]
			// a building can stand on the land if the way cannot
			else if (can_build_on(block, key)) kind = ON_LAND
			else free = false
		}
		if (!free || command_x.build_station(player, tile, is_goal ? block.stop : piece_on(block, kind)) != null) {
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
			if (kind != RAISED) temporary.append(tile)
			close_tile(block, key)
			break
		}
		if (is_goal) {
			close_tile(block, key)
			built.append(key)
		}
		else if (kind != RAISED) {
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
	if (raised.len()) {
		// this also removes the platforms
		local way_remover = command_x(tool_remove_way)
		local waytype = "" + block.raised.way.get_waytype()
		foreach (ends in raised) {
			if (way_remover.work(player, ends[0], ends[1], waytype) != null) all_removed = false
		}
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
	foreach (name in ["open", "free", "cheap", "on_roads", "starts"]) {
		if (a[name].len() != b[name].len()) {
			return false
		}
		foreach (i, value in a[name]) {
			if (value != b[name][i]) return false
		}
	}
	return a.station == b.station && a.land_price == b.land_price
}

// Whether all these keys are in the list.
function has_all(list, keys)
{
	foreach (key in keys) if (list.find(key) == null) return false
	return true
}

// Work out what a click on the block at (ox,oy) builds, without changing anything.
// last is the plan from before a pause, or null. It is used again if the block is the same.
// Returns an error message, SILENT if there is no place for another stop, null if there is no
// open land, or a table:
//   block   what read_tiles returned
//   chosen  the stops, as plan_stops returned them
//   pieces  the pieces that join them, as join_stops returned them
//   ways    the elevated ways for them, see find_ways
function plan_click(player, ox, oy, last = null, leave_other = false)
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
	if (typeof last == "table") {
		// as the last plan left the block
		if (last.block.has_outer) add_outer_tiles(block)
		foreach (key, unfit in last.block.lowered) {
			if (block.kinds[key] == RAISED && is_still_blocked(block, key, unfit)) lower_piece(block, key, unfit)
		}
		if (is_same_block(block, last.block)) {
			// something can be above the tiles now
			local found = share_ways(block, last.pieces)
			if (!found.missing.len()) return { block = block, chosen = last.chosen, pieces = last.pieces, ways = found.ways }
		}
		// The lowered tiles may be free now, so read the block again.
		if (block.lowered.len()) return plan_click(player, ox, oy)
	}
	local plan = plan_block(block, leave_other)
	if (plan.is_short && !leave_other) {
		// Two pieces needed the same tile, and leaving out one of them cost stops. Try without the other one.
		local other = plan_click(player, ox, oy, null, true)
		if (typeof other == "table" && count_quarters(other.chosen) > count_quarters(plan.chosen)) return other
	}
	return plan.chosen.stops.len() ? plan : SILENT
}

// How many quarters get stops, for what plan_stops returned.
function count_quarters(chosen)
{
	local seen = {}
	foreach (index in chosen.quarters) seen[index] <- true
	return seen.len()
}

// The plan for a block that read_tiles returned, as plan_click returns it, and also:
//   is_short  whether fewer quarters get stops because two pieces needed the same tile for the ends of their ways
// It can have no stops. If two pieces need the same tile, the tile of one of them is closed: that of the piece
// without a way, or with leave_other, that of the other piece.
function plan_block(block, leave_other)
{
	// One plan only: another one could give a quarter a third stop.
	local chosen = plan_stops(block)
	local first = chosen
	local is_new = true, has_rivals = false
	local pieces = [], ways = []
	while (chosen.stops.len()) {
		pieces = join_stops(block, chosen.stops)
		// The stops stay the same as long as a chain reaches all of them.
		if (!is_new && !has_all(pieces, chosen.stops)) {
			chosen = plan_stops(block)
			is_new = true
			continue
		}
		local found = share_ways(block, pieces)
		if (needs_outer_tiles(block, found.missing)) {
			add_outer_tiles(block)
			found = share_ways(block, pieces)
		}
		ways = found.ways
		if (!found.missing.len()) break
		foreach (i, entry in found.missing) {
			if (ground_kind(block, entry[0])) continue
			local rival = find_rival(block, entry, ways)
			if (rival == null) continue
			has_rivals = true
			if (leave_other) found.missing[i] = [rival, []]
		}
		lower_pieces(block, found.missing)
		is_new = false
	}
	local is_short = has_rivals && count_quarters(chosen) < count_quarters(first)
	return { block = block, chosen = chosen, pieces = pieces, ways = ways, is_short = is_short }
}

// About what building the plan of plan_click costs, in 1/100 credits. A temporary piece costs
// its price and its removal, and on land also the trees and stones there.
function stops_cost(plan)
{
	local block = plan.block
	local goals = plan.chosen.stops
	local cost = 0
	local has_way = {}
	foreach (way in plan.ways) {
		cost += block.raised.way_cost
		foreach (key in way) has_way[key] <- true
	}
	foreach (key in plan.pieces) {
		local kind = block.kinds[key]
		if (goals.find(key) != null) cost += block.stop.get_cost()
		else if (kind == ON_ROAD) cost += block.road_cost
		else if (kind == ON_TRACK) cost += block.track_cost
		else if (key in has_way) cost += block.raised.piece_cost
		else cost += block.land_cost + clearing_cost(block.tiles[key])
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
	local built = build_stops(player, block, chosen.stops, plan.pieces, false, plan.ways)
	// Only a partial build can invalidate the planned coverage.
	if (built != null && built != chosen.stops.len()) {
		keep_whole_quarters(player, block, block.open, chosen, block.starts.slice(before))
	}
	return null
}
