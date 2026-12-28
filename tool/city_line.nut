// Makes the bus line of a city, with one stop in each of its blocks.
// grids.md describes it. tool/grid_bus_line/tool.nut includes this file after post_ring.nut.

// The city whose limits hold the tile (x,y), or null. If there are several, it is the one with the
// nearest town hall.
function city_at(x, y)
{
	local nearest = null
	local shortest = 0
	foreach (city in city_list_x()) {
		local limits = city_limits(city)
		if (x < limits.left || x > limits.right || y < limits.top || y > limits.bottom) {
			continue
		}
		local distance = abs(city.x - x) + abs(city.y - y)
		if (nearest == null || distance < shortest) {
			nearest = city
			shortest = distance
		}
	}
	return nearest
}

// The blocks with roads that touch the limits of the city, row by row, as { x, y }: their places in
// the grid. A block is 13 tiles wide, so a tile on an outer road is in the blocks on both sides.
function city_blocks(city)
{
	local limits = city_limits(city)
	local blocks = []
	for (local y = max(limits.top - 1, 0) / GRID_STEP; y * GRID_STEP <= limits.bottom; y++) {
		for (local x = max(limits.left - 1, 0) / GRID_STEP; x * GRID_STEP <= limits.right; x++) {
			if (is_grid_block(x * GRID_STEP, y * GRID_STEP)) blocks.append({ x = x, y = y })
		}
	}
	return blocks
}

// The tiles inside the outer roads of the block where a bus of the player can pick up passengers,
// row by row.
function bus_stops(player, block)
{
	local stops = []
	local square = square_x(0, 0)
	for (local y = 1; y < GRID_STEP; y++) {
		square.y = block.y * GRID_STEP + y
		for (local x = 1; x < GRID_STEP; x++) {
			square.x = block.x * GRID_STEP + x
			local tile = square.get_ground_tile()
			local halt = tile.get_halt()
			if (halt && tile.has_way(wt_road) && tile.find_object(mo_building).get_desc().get_waytype() == wt_road
				&& halt.can_use_halt(player) && halt.accepts_good(good_desc_x.passenger)) stops.append(tile)
		}
	}
	return stops
}

// Work out the bus line of the city at the tile pos, without changing anything.
// Returns a message, or a table:
//   name   the name of the line
//   stops  the tiles of its stops, in their order
function plan_line(player, pos)
{
	local city = city_at(pos.x, pos.y)
	if (city == null) {
		return "Click inside the limits of a city"
	}
	local stops = []
	foreach (block in city_blocks(city)) {
		local choices = bus_stops(player, block)
		if (choices.len() > 0) stops.append(choices[0])
	}
	if (stops.len() < 2) {
		return "A bus line needs stations in at least 2 blocks of the city that roads join"
	}
	return { name = city.get_name() + " Bus", stops = stops }
}

// Make a line without stops. The game sorts the lines by name and does not say which one is new.
// Returns the line, or null if there is none.
function make_line(player)
{
	local old = {}
	foreach (line in player.get_line_list()) old[line.id] <- true
	player.create_line(wt_road)
	foreach (line in player.get_line_list()) {
		if (!(line.id in old)) return line
	}
	return null
}

// Make the line of the plan. Returns a message for the news line.
function build_line(player, plan)
{
	local line = make_line(player)
	if (line == null) {
		return "The game made no bus line"
	}
	line.set_name(plan.name)
	local entries = []
	foreach (stop in plan.stops) entries.append(schedule_entry_x(stop, 0, 0))
	line.change_schedule(player, schedule_x(wt_road, entries))
	return line_text(plan)
}

function line_text(plan)
{
	return plan.name + ": " + plan.stops.len() + " stops"
}

// The game calls this for a click on the tile at pos. This replaces the function of post_ring.nut.
// This always returns null, because the game shows any other result in a window. The text goes to
// the news line.
function do_work(player, pos, end, keys)
{
	local plan = plan_line(player, pos)
	local text = typeof plan == "string" ? plan : build_line(player, plan)
	show_refusal(player, text, pos.x / GRID_STEP * GRID_STEP, pos.y / GRID_STEP * GRID_STEP)
	return null
}
