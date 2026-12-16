include("../grid_block")

// Adds stops to a block until they cover all of its land, for example after a gap and
// a detour. grids.md describes the rules. Keys are those of tile_key.

// for a block without stops
const DEFAULT_STOP = "road_busstop1845medium_post"

// What a temporary piece of station can stand on, see read_tiles.
const ON_LAND = 1
const ON_ROAD = 2

neighbour_keys <- [-ROW, -1, 1, ROW, -ROW - 1, -ROW + 1, ROW - 1, ROW + 1]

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

// The ground of the tile with this key.
function tile_of(block, key)
{
	return square_x(block.ox + key % ROW - 1, block.oy + key / ROW - 1).get_ground_tile()
}

// Only the tiles inside the outer roads get stops, and only they have to be covered:
// the outer roads belong to the neighbouring blocks too.
function is_inside(key)
{
	local x = key % ROW - 1
	local y = key / ROW - 1
	return x > 0 && x < GRID_STEP && y > 0 && y < GRID_STEP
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

// Read the block at (ox,oy). Returns an error message if it has two stations or
// one of another company, or a table:
//   station   the id of the player's station in the block, or null
//   starts    the keys of its tiles in the block
//   stop      the kind of stop to build: the same as the station has, or DEFAULT_STOP.
//             null if there is none that can be built now
//   extension the building for the temporary pieces on land, or null
//   kinds     ON_LAND or ON_ROAD for the tiles where a piece of station can stand, by
//             key, and 0 for all others
//   open      whether a tile has land that no stop covers, by key
function read_tiles(player, ox, oy)
{
	local block = {
		ox = ox, oy = oy, station = null, starts = [], stop = null, extension = pick_extension(),
		kinds = array(ROW * ROW, 0), open = array(ROW * ROW, false)
	}
	local station = null
	for (local key = tile_key(0, 0); key <= tile_key(GRID_STEP, GRID_STEP); key++) {
		if (key % ROW == 0 || key % ROW == ROW - 1) {
			continue
		}
		local square = square_x(ox + key % ROW - 1, oy + key / ROW - 1)
		// Two companies can have stations above each other.
		foreach (halt in [square.get_player_halt(player), square.get_halt()]) {
			if (!halt) {
				continue
			}
			if (block.station != null && block.station != halt.id) {
				return "There are two different stations in this block"
			}
			station = halt
			block.station = halt.id
		}
		if (square.get_player_halt(player)) {
			block.starts.append(key)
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
	}
	if (block.stop == null) {
		block.stop = pick_same_stop(DEFAULT_STOP)
	}
	if (block.stop == null) {
		return block
	}
	for (local key = tile_key(0, 0); key <= tile_key(GRID_STEP, GRID_STEP); key++) {
		if (key % ROW == 0 || key % ROW == ROW - 1) {
			continue
		}
		local tile = tile_of(block, key)
		if (tile.is_empty()) {
			if (block.extension != null && can_extend(player, tile)) {
				block.kinds[key] = ON_LAND
			}
			block.open[key] = is_inside(key)
		}
		else if (tile.has_way(wt_road)) {
			local dirs = tile.get_way_dirs(wt_road)
			local kind = { stop = true, flat = false, vertical = (dirs & dir.northsouth) != 0 }
			if (dirs != 0 && tile.get_slope() == slope.flat
				&& find_obstacle(player, tile, kind, block.stop) == 0) {
				block.kinds[key] = ON_ROAD
			}
		}
		else if (!tile.is_water() && !tile.has_ways() && tile.get_halt() == null) {
			block.open[key] = is_inside(key) && tile.find_object(mo_building) != null
		}
	}
	foreach (tile in tiles) {
		cover(block, tile.x - ox, tile.y - oy)
	}
	// A piece next to a station outside the block could join that one instead.
	local size = world.get_size()
	foreach (key, kind in block.kinds) {
		local x = ox + key % ROW - 1
		local y = oy + key / ROW - 1
		if ((x < ox || y < oy || x > ox + GRID_STEP || y > oy + GRID_STEP)
			&& x >= 0 && y >= 0 && x < size.x && y < size.y) {
			local halt = square_x(x, y).get_player_halt(player)
			if (halt && halt.id != block.station) {
				foreach (d in neighbour_keys) {
					if (key + d >= 0 && key + d < ROW * ROW) block.kinds[key + d] = 0
				}
			}
		}
	}
	return block
}

// The keys of the tiles inside the block that a stop at (x,y) of the block reaches.
function reached(x, y)
{
	local reach = stop_reach()
	local keys = []
	for (local row = max(y - reach, 1); row <= min(y + reach, GRID_STEP - 1); row++) {
		for (local column = max(x - reach, 1); column <= min(x + reach, GRID_STEP - 1); column++) {
			keys.append(tile_key(column, row))
		}
	}
	return keys
}

// Note that a stop at (x,y) of the block covers its land.
function cover(block, x, y)
{
	foreach (key in reached(x, y)) {
		block.open[key] = false
	}
}

// Follow the tiles where a piece of station can stand, from the keys in starts. Every
// piece touches the one before it, diagonally too. from[key] becomes the key of the
// piece before, or -1 for a start. Stops at goal, if it is not null.
// Returns the keys that it found, without the starts.
function follow(block, from, starts, goal)
{
	local kinds = block.kinds
	local queue = []
	foreach (key in starts) {
		from[key] = -1
		queue.append(key)
	}
	for (local i = 0; i < queue.len(); i++) {
		local key = queue[i]
		foreach (d in neighbour_keys) {
			local next = key + d
			if (from[next] == null && kinds[next]) {
				from[next] = key
				if (next == goal) {
					return queue
				}
				queue.append(next)
			}
		}
	}
	return queue.slice(starts.len())
}

// Choose places for stops among the tiles with these keys: again and again the one that
// covers most of the land that is still open.
// Returns { stops, covered }: their keys, and how many tiles they cover.
function choose_stops(block, keys)
{
	local open = clone block.open
	local places = []
	foreach (key in keys) {
		if (block.kinds[key] == ON_ROAD && is_inside(key)) {
			local keys = reached(key % ROW - 1, key / ROW - 1)
			places.append({ key = key, reached = keys, most = keys.len() })
		}
	}
	local stops = []
	local covered = 0
	while (true) {
		local best = null
		local most = 0
		foreach (place in places) {
			// It never covers more than it did in an earlier round.
			if (place.most <= most) {
				continue
			}
			local gain = 0
			foreach (key in place.reached) {
				if (open[key]) gain++
			}
			place.most = gain
			if (gain > most) {
				most = gain
				best = place
			}
		}
		if (best == null) {
			return { stops = stops, covered = covered }
		}
		stops.append(best.key)
		covered += most
		foreach (key in best.reached) {
			open[key] = false
		}
	}
}

// Choose the stops to build. All of them can be joined into one station.
// Returns their keys.
function plan_stops(block)
{
	local from = array(ROW * ROW)
	if (block.station != null) {
		return choose_stops(block, follow(block, from, block.starts, null)).stops
	}
	// Without a station, the stops go to the part of the block where they cover most.
	local best = { stops = [], covered = 0 }
	foreach (key, kind in block.kinds) {
		if (kind == ON_ROAD && from[key] == null) {
			local keys = follow(block, from, [key], null)
			keys.append(key)
			keys.sort()
			local chosen = choose_stops(block, keys)
			if (chosen.covered > best.covered) best = chosen
		}
	}
	return best.stops
}

// The keys of a chain from the station to goal, with goal as the last one, or null if
// there is no way.
function find_chain(block, goal)
{
	if (block.station == null) {
		return [goal]
	}
	local from = array(ROW * ROW)
	follow(block, from, block.starts, goal)
	if (from[goal] == null) {
		return null
	}
	local chain = []
	for (local key = goal; from[key] != -1; key = from[key]) {
		chain.append(key)
	}
	chain.reverse()
	return chain
}

// Build the pieces of a chain, and then remove all of them but the last one, which is
// the new stop. If a piece cannot be built or does not join the station, remove all of
// them, and take its tile out of the kinds. Returns whether the stop is there, or an
// error message if a piece could not be removed.
function build_chain(player, block, chain)
{
	local goal = chain.top()
	local built = []
	foreach (key in chain) {
		local tile = tile_of(block, key)
		// The map may have changed since the tool read it. The game would accept a stop
		// that is there already.
		if (tile.find_object(mo_building) != null
			|| command_x.build_station(player, tile, block.kinds[key] == ON_ROAD ? block.stop : block.extension) != null) {
			block.kinds[key] = 0
			break
		}
		built.append(key)
		local station = tile_of(block, key).get_halt().id
		if (block.station == null) {
			block.station = station
		}
		// On the outer roads a piece can join a station outside the block instead.
		if (station != block.station) {
			block.kinds[key] = 0
			break
		}
	}
	local done = built.len() == chain.len() && block.kinds[goal] != 0
	if (done) {
		built.pop()
		block.kinds[goal] = 0
		block.starts.append(goal)
		cover(block, goal % ROW - 1, goal / ROW - 1)
	}
	local remover = command_x(tool_remover)
	local err = null
	foreach (key in built) {
		// the tool removes one thing at a time, and a city car before the stop
		while (tile_of(block, key).find_object(mo_building) != null) {
			local remove_err = remover.work(player, tile_of(block, key))
			if (remove_err != null) {
				err = remove_err
				break
			}
		}
	}
	return err == null ? done : err
}

// Build a stop that joins the station. If a chain cannot be built, try another one.
// Returns whether the stop is there, or an error message if temporary pieces are left.
function build_joined_stop(player, block, goal)
{
	while (block.kinds[goal]) {
		// The game does not pause the script while the chain is there.
		save_operations()
		local chain = find_chain(block, goal)
		if (chain == null) {
			block.kinds[goal] = 0
			return false
		}
		local result = build_chain(player, block, chain)
		if (result != false) {
			return result
		}
	}
	return false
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
	local block = read_tiles(player, ox, oy)
	if (typeof block == "string") {
		return block
	}
	if (block.stop == null) {
		return "No such bus stop is available yet"
	}
	if (block.open.find(true) == null) {
		return "Stops cover all land of this block already"
	}
	local count = 0
	local failed = false
	do {
		failed = false
		foreach (key in plan_stops(block)) {
			local result = build_joined_stop(player, block, key)
			if (typeof result == "string") {
				return result
			}
			if (!result) {
				// without this stop, others may be better
				failed = true
				break
			}
			count++
		}
	} while (failed)
	return count > 0 ? null : "There is no place for another stop in this block"
}
