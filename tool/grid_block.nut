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

// The stops that stay. The others only join them into one station.
function is_permanent_stop(x, y)
{
	return (x == 3 || x == 9) && (y == 3 || y == 9)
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

// Build the block that the tile at pos belongs to, with the first available of
// the named bus stops.
// Returns null, or an error message.
function build_grid_block(player, pos, stop_names)
{
	local stop = pick_stop(stop_names)
	if (stop == null) {
		return "No such bus stop is available yet"
	}
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return "The grid block does not fit on the map"
	}
	local tile = @(x, y) square_x(ox + x, oy + y).get_ground_tile()

	// the road last built with the normal road tool
	local road = way_desc_x.get_default_way_desc(wt_road)

	foreach (x in grid_road_xs) {
		local err = command_x.build_road(player, tile(x, 0), tile(x, GRID_STEP), road, true, true)
		if (err != null) {
			return err
		}
	}
	foreach (y in grid_road_ys) {
		local err = command_x.build_road(player, tile(0, y), tile(GRID_STEP, y), road, true, true)
		if (err != null) {
			return err
		}
	}

	foreach (p in grid_stop_chain) {
		local err = command_x.build_station(player, tile(p[0], p[1]), stop)
		if (err != null) {
			return err
		}
	}
	local remover = command_x(tool_remover)
	foreach (p in grid_stop_chain) {
		if (is_permanent_stop(p[0], p[1])) {
			continue
		}
		local err = remover.work(player, tile(p[0], p[1]))
		if (err != null) {
			return err
		}
	}
	return null
}
