// Lays a train station in one block of the grid. grids.md describes it.
// tool/grid_station/tool.nut includes this file after grid_block.nut.

// The lines of track of the station, as [x, y, x, y] from one end to the other, in
// block coordinates.
station_lines <- [[5, 0, 5, 12], [7, 0, 7, 12], [4, 1, 8, 1], [4, 1, 4, 11], [8, 1, 8, 11], [4, 11, 8, 11]]

// The two rows of platforms run from 2 to 10, on these columns.
station_platform_columns <- [4, 8]

// The temporary platforms that join the two rows into one station: (5,2) touches the first
// row, (6,1) is the straight track between the junctions (5,1) and (7,1) and touches (5,2)
// and (7,2) diagonally, and (7,2) touches the second row.
station_temporary <- [[5, 2], [6, 1], [7, 2]]

// The layout of the station, with x and y swapped if turned:
//   lines      the lines of track, as { a, b } with the keys of tile_key and the places
//   rows       the two rows of platforms, as lists of places
//   temporary  the places of the temporary platforms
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
	return { lines = lines, rows = rows, temporary = temporary, dirs = dirs }
}

// The rail last built with the normal rail tool, or why there is none.
function choose_rail()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	if (rail != null) {
		foreach (other in way_desc_x.get_available_ways(wt_rail, st_flat)) {
			if (other.get_name() == rail.get_name()) {
				return rail
			}
		}
	}
	return "Choose a track on the ground with the rail tool first"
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

// Work out what building the station in the block at (ox,oy) needs, without changing the map.
// Returns a table for build_station, or an error message:
//   lines      the lines of track to lay
//   platforms  the places of the platforms to build, the first row first
//   joined     whether the two rows still have to be joined by the temporary platforms
function plan_station(player, ox, oy, turned)
{
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return "The train station does not fit on the map"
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
	return {
		ox = ox, oy = oy, rail = rail, platform = platform, layout = layout, lines = lines,
		platforms = platforms
	}
}

// Script operations for the check and setup, and for each command.
const STATION_OPS = 300
const COMMAND_OPS = 80

// Whether the station can be built without a pause.
function has_station_operations(plan)
{
	local commands = plan.lines.len() + plan.platforms.len() + 2 * plan.layout.temporary.len()
	return get_ops_remaining() >= STATION_OPS + COMMAND_OPS * commands
}

// Build the station that plan_station worked out.
// Returns null, or an error message.
function build_station(player, plan)
{
	if (plan.lines.len() == 0 && plan.platforms.len() == 0) {
		return null
	}
	local ox = plan.ox
	local oy = plan.oy
	local tile_at = @(spot) square_x(ox + spot.x, oy + spot.y).get_ground_tile()
	foreach (line in plan.lines) {
		local err = command_x.build_way(player, tile_at(line.a), tile_at(line.b), plan.rail, true)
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
	local err = build_row(plan.layout.rows[0])
	if (err != null) {
		return err
	}
	foreach (spot in plan.layout.temporary) {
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
	foreach (spot in plan.layout.temporary) {
		err = remover.work(player, tile_at(spot))
		if (err != null) {
			return err
		}
	}
	return null
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Shift, the station is turned by 90 degrees.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	local turned = (keys & shift_pressed) != 0
	save_operations()
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan is
		// good if there was no pause since here.
		local received = received_operations()
		local plan = plan_station(player, ox, oy, turned)
		local refused = typeof plan == "string"
		// Look for a pause last, as build_grid_block does.
		if ((refused || has_station_operations(plan)) && received_operations() == received) {
			return refused ? plan : build_station(player, plan)
		}
		if (waited) {
			return refused ? plan : "The train station is too much to build in one go"
		}
		wait_for_operations()
		waited = true
	}
}
