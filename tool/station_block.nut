// Lays a train station in one block of the grid. grids.md describes it.
// tool/grid_station/tool.nut includes this file after grid_block.nut.

// The lines of track of the station, as [x, y, x, y] from one end to the other, in
// block coordinates.
station_lines <- [[5, 0, 5, 12], [7, 0, 7, 12], [4, 1, 8, 1], [4, 1, 4, 11], [8, 1, 8, 11], [4, 11, 8, 11]]

// The temporary platforms that join the two rows into one station: (5,2) touches the first
// row, (6,1) is the straight track between the junctions (5,1) and (7,1) and touches (5,2)
// and (7,2) diagonally, and (7,2) touches the second row.
station_temporary <- [[5, 2], [6, 1], [7, 2]]

// The signals at both ends of the four tracks, as [x, y, calls]. The first call of
// command_x.build_sign_at builds a signal for both directions, the second one lets trains go
// only south or west, and the third one only north or east. Trains drive on the right, also if
// the station is turned: swapping x and y mirrors it, and then south becomes west and north
// becomes east.
station_signals <- [[4, 2, 2], [5, 2, 2], [7, 2, 3], [8, 2, 3], [4, 10, 2], [5, 10, 2], [7, 10, 3], [8, 10, 3]]

// The pre-signals on the two track ends where trains enter the station, as in station_signals:
// south on x = 5 and north on x = 7. Turned, trains go west and east there, so they enter at
// the other ends.
station_entries <- [[5, 0, 2], [7, 12, 3]]
station_turned_entries <- [[5, 12, 2], [7, 0, 3]]

// The layout of the station, with x and y swapped if turned:
//   lines      the lines of track, as { a, b } with the keys of tile_key and the places
//   rows       the two rows of platforms, as lists of places
//   temporary  the places of the temporary platforms
//   signals    the places of the signals, each with its calls as in station_signals, and whether it
//              is a pre-signal
//   dirs       the planned rail directions of each track tile, by key
// A place is { x, y, key } in block coordinates.
function station_layout(turned)
{
	local place = function(x, y) {
		if (turned) {
			local t = x
			x = y
			y = t
		}
		return { x = x, y = y, key = tile_key(x, y) }
	}
	local lines = []
	local dirs = {}
	local add = function(spot, d) {
		dirs[spot.key] <- (spot.key in dirs ? dirs[spot.key] : 0) | d
	}
	foreach (line in station_lines) {
		local a = place(line[0], line[1])
		local b = place(line[2], line[3])
		lines.append({ a = a, b = b })
		local vertical = a.x == b.x
		local count = vertical ? b.y - a.y : b.x - a.x
		for (local i = 0; i <= count; i++) {
			local x = vertical ? a.x : a.x + i
			local y = vertical ? a.y + i : a.y
			local spot = { x = x, y = y, key = tile_key(x, y) }
			if (i > 0) add(spot, vertical ? dir.north : dir.west)
			if (i < count) add(spot, vertical ? dir.south : dir.east)
		}
	}
	local rows = []
	foreach (column in station_platform_columns) {
		local row = []
		for (local i = 2; i <= 10; i++) {
			row.append(place(column, i))
		}
		rows.append(row)
	}
	local temporary = []
	foreach (p in station_temporary) {
		temporary.append(place(p[0], p[1]))
	}
	local signals = []
	local add_signal = function(s, pre) {
		local spot = place(s[0], s[1])
		spot.calls <- s[2]
		spot.pre <- pre
		signals.append(spot)
	}
	foreach (s in station_signals) {
		add_signal(s, false)
	}
	foreach (s in turned ? station_turned_entries : station_entries) {
		add_signal(s, true)
	}
	return { lines = lines, rows = rows, temporary = temporary, signals = signals, dirs = dirs }
}

// The rail last built with the normal rail tool. If that is not one on the ground, such as
// an elevated one, the slowest rail on the ground, which the game also takes before the
// player has built any. Returns the rail, or a message if there is none.
function choose_rail()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	local slowest = null
	foreach (other in way_desc_x.get_available_ways(wt_rail, st_flat)) {
		if (rail != null && other.get_name() == rail.get_name()) {
			return rail
		}
		if (slowest == null || other.get_topspeed() < slowest.get_topspeed()) {
			slowest = other
		}
	}
	return slowest != null ? slowest : "Choose a track on the ground with the rail tool first"
}

// The cheapest platform for passengers that trains can go through and that is one tile,
// or why there is none.
function pick_platform()
{
	local best = null
	foreach (desc in building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)) {
		local size = desc.get_size(0)
		if (!desc.is_terminus() && desc.can_be_built_aboveground() && size.x == 1 && size.y == 1
			&& (best == null || desc.get_cost() < best.get_cost())) {
			best = desc
		}
	}
	return best != null ? best : "No platform for a train station can be built now"
}

// The cheapest signal, or pre-signal if pre is true, that can be built now, or null if there
// is none. Of several that cost the same, it is the first one by name.
function pick_signal(pre)
{
	local best = null
	foreach (desc in sign_desc_x.get_available_signs(wt_rail)) {
		if (!(pre ? desc.is_pre_signal() : desc.is_signal())) {
			continue
		}
		if (best == null || desc.get_cost() < best.get_cost()
			|| (desc.get_cost() == best.get_cost() && desc.get_name() < best.get_name())) {
			best = desc
		}
	}
	return best
}

// Whether the tile has the player's rail with at least these directions.
function has_own_rail(player, tile, dirs)
{
	local way = tile.get_way(wt_rail)
	if (way == null) {
		return false
	}
	local owner = way.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr && (tile.get_way_dirs(wt_rail) & dirs) == dirs
}

// Whether the tile has the player's platform of this kind.
function has_own_platform(player, tile, platform)
{
	local building = tile.find_object(mo_building)
	if (building == null || tile.get_halt() == null) {
		return false
	}
	local owner = building.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr && building.get_desc().get_name() == platform.get_name()
}

// The height of the land of the block at (ox,oy) and the ring around it, as the arrays zs
// and slopes by tile_key, the tiles themselves, by key, and the keys of the water tiles, as a
// table. Squares off the map are left out.
function read_station(ox, oy)
{
	local zs = array(ROW * ROW)
	local slopes = array(ROW * ROW, slope.flat)
	local tiles = {}
	local water = {}
	for (local y = -1; y <= GRID_STEP + 1; y++) {
		for (local x = -1; x <= GRID_STEP + 1; x++) {
			local square = square_x(ox + x, oy + y)
			if (!square.is_valid()) {
				continue
			}
			local tile = square.get_ground_tile()
			local key = tile_key(x, y)
			zs[key] = tile.z
			slopes[key] = tile.get_slope()
			tiles[key] <- tile
			if (tile.is_water()) water[key] <- true
		}
	}
	return { zs = zs, slopes = slopes, tiles = tiles, water = water }
}

// The highest corner of a slope, in levels above the tile. The slope holds the height of
// each corner as a digit in base 3.
function top_corner(s)
{
	return max(max(s % 3, s / 3 % 3), max(s / 9 % 3, s / 27))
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

// The four ends of the through tracks, as { key, vertical, inward }: inward is the index
// in edge_heights of the edge towards the station.
function track_ends(layout)
{
	local ends = []
	for (local i = 0; i < 2; i++) {
		local line = layout.lines[i]
		local vertical = line.a.x == line.b.x
		ends.append({ key = line.a.key, vertical = vertical, inward = 1 })
		ends.append({ key = line.b.key, vertical = vertical, inward = 0 })
	}
	return ends
}

// Whether the object is the player's.
function is_own(player, object)
{
	local owner = object.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr
}

// Look for something in the way of the station. Harmless on a track tile are the objects
// that harmless_objects lists as true, the player's rail with only directions of the
// layout, both ways along the track at the ends, the player's signals on the places of the
// layout and on the ends, where the next block can have one, and the player's platforms of
// this kind if all of them are there as one station.
// Without the platforms, a signal on the place of a temporary platform is in the way: the
// tool that removes the temporary platform would remove the signal first. A station next to
// a platform or a temporary platform could split the station, so it is in the way too.
// Returns whether there is something.
function find_station_obstacle(player, land, layout, platform)
{
	local allowed = clone layout.dirs
	local signals = {}
	foreach (end in track_ends(layout)) {
		allowed[end.key] = end.vertical ? dir.northsouth : dir.eastwest
		signals[end.key] <- true
	}
	local platforms = {}
	foreach (row in layout.rows) {
		foreach (spot in row) {
			platforms[spot.key] <- spot
		}
	}
	foreach (spot in layout.signals) {
		signals[spot.key] <- true
	}
	// The places of the player's signals, by key.
	local own_signals = {}
	// The stations of the player's platforms of this kind, by key.
	local own = {}
	foreach (key, d in allowed) {
		local tile = land.tiles[key]
		if (tile.is_water()) return true
		foreach (object in tile.get_objects()) {
			local type = object.get_type()
			if (type in harmless_objects && harmless_objects[type]) {
				continue
			}
			if (type == mo_way && object.get_waytype() == wt_rail && is_own(player, object)
				&& (tile.get_way_dirs(wt_rail) & ~d) == 0) {
				continue
			}
			if (type == mo_building && key in platforms && is_own(player, object) && tile.get_halt() != null
				&& object.get_desc().get_name() == platform.get_name()) {
				own[key] <- tile.get_halt().id
				continue
			}
			if (type == mo_signal && key in signals && is_own(player, object)) {
				own_signals[key] <- true
				continue
			}
			return true
		}
	}
	if (own.len() > 0) {
		local first = null
		foreach (key, id in own) {
			if (first == null) first = id
			if (id != first) return true
		}
		if (own.len() != platforms.len()) return true
	}
	else {
		foreach (spot in layout.temporary) {
			if (spot.key in own_signals) return true
		}
	}
	// The tiles that touch a platform or a temporary platform, diagonals included.
	local touching = []
	foreach (key, spot in platforms) {
		touching.append(spot)
	}
	touching.extend(layout.temporary)
	foreach (spot in touching) {
		for (local dy = -1; dy <= 1; dy++) {
			for (local dx = -1; dx <= 1; dx++) {
				local key = tile_key(spot.x + dx, spot.y + dy)
				if (!(key in platforms) && key in land.tiles && land.tiles[key].get_halt() != null) {
					return true
				}
			}
		}
	}
	return false
}

// Whether the game cannot reshape the track end: it has a track, or it is at the edge of
// the map.
function is_fixed_end(tile)
{
	return tile.has_ways() || tile.x == 0 || tile.y == 0
		|| tile.x == world.get_size().x - 1 || tile.y == world.get_size().y - 1
}

// Whether the track end meets a station at this height as it is: flat, or a ramp of one
// level along the track.
function end_fits(land, end, height)
{
	local z = land.zs[end.key]
	local heights = edge_heights({ z = z, slope = land.slopes[end.key] }, end.vertical)
	local shape = ramp_shape(heights, end.vertical)
	return heights[end.inward] == height && shape.z == z && shape.slope == land.slopes[end.key]
}

// The heights to try for the station, in the order that settles a tie in shape_station: halfway
// between the lowest and the highest track tile, rounded up, and then the others by how near
// they are to it, the higher of two first. inner holds the keys of the track tiles without the ends.
// Track tiles with a way cannot change, so the station has to be at their height.
// Returns null if there is no such height.
function station_heights(land, layout, inner)
{
	local zs = land.zs
	local lowest = null
	local highest = null
	local way_height = null
	// the heights that are within a cliff of all land that touches the track tiles
	local least = -NO_LIMIT
	local most = NO_LIMIT
	foreach (key in inner) {
		local z = zs[key]
		local top = z + top_corner(land.slopes[key])
		if (land.tiles[key].has_ways()) {
			if (top != z || (way_height != null && way_height != z)) return null
			way_height = z
		}
		if (lowest == null || z < lowest) lowest = z
		if (highest == null || top > highest) highest = top
		foreach (d in [-ROW, -1, 1, ROW]) {
			local other = key + d
			if (other in layout.dirs) continue
			if (zs[other] - MAX_CLIFF > least) least = zs[other] - MAX_CLIFF
			if (zs[other] + MAX_CLIFF < most) most = zs[other] + MAX_CLIFF
		}
	}
	if (way_height != null) return [way_height]
	// Squirrel divides towards zero, so divide the difference, which is not negative.
	local halfway = lowest + (highest - lowest + 1) / 2
	local heights = [halfway]
	for (local d = 1; halfway + d <= most || halfway - d >= least; d++) {
		if (halfway + d >= least && halfway + d <= most) heights.append(halfway + d)
		if (halfway - d >= least && halfway - d <= most) heights.append(halfway - d)
	}
	return heights
}

// Whether one of these shapes is at the height of water that touches it, or lower. A flat
// tile there can become water.
function is_flooded(land, shapes)
{
	if (land.water.len() == 0) return false
	foreach (shape in shapes) {
		foreach (d in [-ROW - 1, -ROW, -ROW + 1, -1, 1, ROW - 1, ROW, ROW + 1]) {
			local key = shape.key + d
			if (key in land.water && shape.z <= land.zs[key]) return true
		}
	}
	return false
}

// How many slope changes make a tile flat at this height.
function level_cost(land, key, height)
{
	local z = land.zs[key]
	if (z < height) return height - z
	return z - height + (land.slopes[key] != slope.flat ? 1 : 0)
}

// Work out how the track tiles of the station come to one height. The track ends that do
// not fit it come to it too, if the game can reshape them. The others are left out. Of the
// heights of station_heights that work, this takes one that leaves out the fewest ends, and
// of those, the first one that needs the fewest slope changes.
// Returns { changes, count, left_out }, with the changes for change_station_land and the
// ends for leave_out_ends, a message, or null if a way is on a tile that has to change.
function shape_station(land, layout)
{
	local inner = []
	foreach (key, d in layout.dirs) {
		inner.append(key)
	}
	local fixed = []
	local free = []
	foreach (end in track_ends(layout)) {
		inner.remove(inner.find(end.key))
		if (is_fixed_end(land.tiles[end.key])) fixed.append(end)
		else free.append(end)
	}
	local heights = station_heights(land, layout, inner)
	if (heights == null) return null
	// the heights, by how many ends they leave out
	local tries = []
	for (local i = 0; i <= fixed.len(); i++) {
		tries.append([])
	}
	foreach (height in heights) {
		local left_out = []
		foreach (end in fixed) {
			if (!end_fits(land, end, height)) left_out.append(end)
		}
		tries[left_out.len()].append({ height = height, left_out = left_out })
	}
	foreach (group in tries) {
		foreach (attempt in group) {
			local height = attempt.height
			local cost = 0
			foreach (key in inner) cost += level_cost(land, key, height)
			foreach (end in free) {
				if (!end_fits(land, end, height)) cost += level_cost(land, end.key, height)
			}
			attempt.cost <- cost
		}
	}
	foreach (group in tries) {
		while (group.len() > 0) {
			// the first of the cheapest
			local best = 0
			foreach (i, attempt in group) {
				if (attempt.cost < group[best].cost) best = i
			}
			local attempt = group.remove(best)
			local height = attempt.height
			local shapes = []
			foreach (key in inner) {
				if (land.zs[key] != height || land.slopes[key] != slope.flat) {
					shapes.append({ key = key, z = height, slope = slope.flat })
				}
			}
			foreach (end in free) {
				if (!end_fits(land, end, height)) {
					shapes.append({ key = end.key, z = height, slope = slope.flat })
				}
			}
			if (is_flooded(land, shapes)) continue
			local changes = []
			local count = order_changes(clone land.zs, clone land.slopes, shapes, changes)
			if (count != null) {
				return { changes = changes, count = count, left_out = attempt.left_out }
			}
		}
	}
	return "The land is too steep for a train station"
}

// Take these track ends out of the layout: the through track then stops one tile before
// them.
function leave_out_ends(layout, ends)
{
	foreach (end in ends) {
		delete layout.dirs[end.key]
		foreach (line in layout.lines) {
			// inward is 1 at the north or west end of a line, and 0 at the other end
			local first = end.inward == 1
			if ((first ? line.a : line.b).key != end.key) continue
			local spot = clone (first ? line.a : line.b)
			local step = first ? 1 : -1
			if (end.vertical) spot.y += step
			else spot.x += step
			spot.key = tile_key(spot.x, spot.y)
			if (first) line.a = spot
			else line.b = spot
			local outward = end.vertical ? (first ? dir.north : dir.south) : (first ? dir.west : dir.east)
			layout.dirs[spot.key] = layout.dirs[spot.key] & ~outward
		}
	}
}

// Make the changes that order_changes listed for the block at (ox,oy).
// Returns null, or an error message.
function change_station_land(player, ox, oy, changes)
{
	local pos = coord3d(0, 0, 0)
	foreach (change in changes) {
		pos.x = ox + change.key % ROW - 1
		pos.y = oy + change.key / ROW - 1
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

// Work out what building the station in the block at (ox,oy) needs, without changing the map.
// Returns null if the station cannot be built and the tool stays silent, a message for the
// news line, or a table for build_station:
//   lines      the lines of track to lay
//   platforms  the places of the platforms to build, the first row first
//   temporary  the places of the temporary platforms, or none if no platform is missing
//   signals    the places of the signals to build, each with its kind and calls
function plan_station(player, ox, oy, turned)
{
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return null
	}
	local rail = choose_rail()
	if (typeof rail == "string") {
		return rail
	}
	local platform = pick_platform()
	if (typeof platform == "string") {
		return platform
	}
	local layout = station_layout(turned)
	local land = read_station(ox, oy)
	if (find_station_obstacle(player, land, layout, platform)) {
		return null
	}
	local shape = shape_station(land, layout)
	if (typeof shape != "table") {
		return shape
	}
	leave_out_ends(layout, shape.left_out)
	local tile_at = @(spot) square_x(ox + spot.x, oy + spot.y).get_ground_tile()
	local lines = []
	foreach (line in layout.lines) {
		local a = line.a
		local b = line.b
		local vertical = a.x == b.x
		local count = vertical ? b.y - a.y : b.x - a.x
		for (local i = 0; i <= count; i++) {
			local x = vertical ? a.x : a.x + i
			local y = vertical ? a.y + i : a.y
			if (!has_own_rail(player, square_x(ox + x, oy + y).get_ground_tile(), layout.dirs[tile_key(x, y)])) {
				lines.append(line)
				break
			}
		}
	}
	local platforms = []
	foreach (row in layout.rows) {
		foreach (spot in row) {
			if (!has_own_platform(player, tile_at(spot), platform)) {
				platforms.append(spot)
			}
		}
	}
	local signal = pick_signal(false)
	local pre_signal = pick_signal(true)
	local signals = []
	foreach (spot in layout.signals) {
		local kind = spot.pre ? pre_signal : signal
		local tile = tile_at(spot)
		// A signal that is there stays as it is.
		if (kind == null || tile.find_object(mo_signal) != null) {
			continue
		}
		if (spot.pre) {
			// The game refuses a signal where the track ends, so the next block needs its track.
			if (!(spot.key in layout.dirs)) continue
			local dirs = tile.get_way_dirs(wt_rail) | layout.dirs[spot.key]
			if (dirs != dir.northsouth && dirs != dir.eastwest) continue
		}
		signals.append({ x = spot.x, y = spot.y, kind = kind, calls = spot.calls })
	}
	local plan = {
		ox = ox, oy = oy, rail = rail, platform = platform, layout = layout, lines = lines,
		platforms = platforms, temporary = platforms.len() > 0 ? layout.temporary : [], signals = signals,
		changes = shape.changes, change_count = shape.count
	}
	// Player 1 is public, and the game does not limit its money.
	if (player.nr == 1) {
		return plan
	}
	// a finished station costs nothing, also for a player in debt
	local cost = station_cost(plan)
	return cost > 0 && cost > player.get_current_net_wealth() ? null : plan
}

// Script operations for the check and setup, and for each command.
const STATION_OPS = 300
const COMMAND_OPS = 80

// Whether the station can be built without a pause.
function has_station_operations(plan)
{
	local commands = plan.lines.len() + plan.platforms.len() + 2 * plan.temporary.len()
	foreach (signal in plan.signals) {
		commands += signal.calls
	}
	return get_ops_remaining() >= STATION_OPS + COMMAND_OPS * commands + CHANGE_OPS * plan.change_count
}

// Whether the plan has nothing to build, because the station is there already.
function is_station_finished(plan)
{
	return plan.lines.len() == 0 && plan.platforms.len() == 0 && plan.signals.len() == 0 && plan.changes.len() == 0
}

// What building the planned station costs, in 1/100 credits.
function station_cost(plan)
{
	if (is_station_finished(plan)) {
		return 0
	}
	local cost = plan.change_count * command_x.slope_get_price(slope.flat)
		+ (plan.platforms.len() + plan.temporary.len()) * plan.platform.get_cost()
		+ plan.temporary.len() * REMOVE_STOP_COST
	foreach (signal in plan.signals) {
		// only the first call costs money
		cost += signal.kind.get_cost()
	}
	local tree_cost = tree_desc_x.get_price()
	// the rail on each track tile, see lay_cost
	local current = {}
	foreach (key, d in plan.layout.dirs) {
		local tile = square_x(plan.ox + key % ROW - 1, plan.oy + key / ROW - 1).get_ground_tile()
		foreach (object in tile.get_objects()) {
			local type = object.get_type()
			if (type == mo_tree) {
				cost += tree_cost
			}
			else if (type == mo_groundobj || type == mo_moving_object) {
				cost += STONE_COST
			}
			else if (type == mo_way && object.get_waytype() == wt_rail) {
				current[key] <- object.get_desc()
			}
		}
	}
	foreach (line in plan.lines) {
		local step = line.a.x == line.b.x ? ROW : 1
		for (local key = line.a.key; key <= line.b.key; key += step) {
			cost += lay_cost(current, key, plan.rail, true)
		}
	}
	return cost
}

// Build the station that plan_station worked out.
// Returns null, or an error message.
function build_station(player, plan)
{
	if (is_station_finished(plan)) {
		return null
	}
	local ox = plan.ox
	local oy = plan.oy
	// Once a tile has its track, it is fixed, so the land comes first.
	local err = change_station_land(player, ox, oy, plan.changes)
	if (err != null) {
		return err
	}
	local tile_at = @(spot) square_x(ox + spot.x, oy + spot.y).get_ground_tile()
	foreach (line in plan.lines) {
		err = command_x.build_way(player, tile_at(line.a), tile_at(line.b), plan.rail, true)
		if (err != null) {
			return err
		}
	}
	local missing = {}
	foreach (spot in plan.platforms) {
		missing[spot.key] <- true
	}
	local build_row = function(row) {
		foreach (spot in row) {
			if (spot.key in missing) {
				local err = command_x.build_station(player, tile_at(spot), plan.platform)
				if (err != null) {
					return err
				}
			}
		}
		return null
	}
	// The first row, then the temporary platforms, which join it, and then the second row,
	// which joins them. Removing them does not split the station.
	err = build_row(plan.layout.rows[0])
	if (err != null) {
		return err
	}
	foreach (spot in plan.temporary) {
		err = command_x.build_station(player, tile_at(spot), plan.platform)
		if (err != null) {
			return err
		}
	}
	err = build_row(plan.layout.rows[1])
	if (err != null) {
		return err
	}
	local remover = command_x(tool_remover)
	foreach (spot in plan.temporary) {
		err = remover.work(player, tile_at(spot))
		if (err != null) {
			return err
		}
	}
	// The temporary platforms are gone, so removing them cannot remove a signal.
	foreach (signal in plan.signals) {
		for (local i = 0; i < signal.calls; i++) {
			err = command_x.build_sign_at(player, tile_at(signal), signal.kind)
			if (err != null) {
				return err
			}
		}
	}
	return null
}

// Build the station in the block at (ox,oy), if it can be built.
// Returns null, or a message for the news line.
function click_station(player, ox, oy, turned)
{
	save_operations()
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan is
		// good if there was no pause since here.
		local received = received_operations()
		local plan = plan_station(player, ox, oy, turned)
		local refused = typeof plan != "table"
		// Look for a pause last, as build_grid_block does. After waiting once, build in any
		// case: the game then pauses the script while it builds.
		if (((refused || has_station_operations(plan)) && received_operations() == received) || waited) {
			return refused ? plan : build_station(player, plan)
		}
		wait_for_operations()
		waited = true
	}
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Shift, the station is turned by 90 degrees.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	show_refusal(player, click_station(player, ox, oy, (keys & shift_pressed) != 0), ox, oy)
	return null
}
