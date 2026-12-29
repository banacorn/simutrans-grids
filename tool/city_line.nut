// Makes the bus line of a city, with one stop in each of its blocks.
// grids.md describes it. tool/grid_bus_line/tool.nut includes this file after grid_map.nut.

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

// Whether the tile a comes before the tile b, row by row.
function is_before(a, b)
{
	if (a.y != b.y) return a.y < b.y
	if (a.x != b.x) return a.x < b.x
	return a.z < b.z
}

// The tiles inside the outer roads of the block where a bus of the player can pick up passengers,
// row by row. They can be on a bridge, or a platform on tram tracks in the road.
function bus_stops(player, block)
{
	local left = block.x * GRID_STEP
	local top = block.y * GRID_STEP
	// The game keeps a list of the stations that reach a tile, so a station with a tile in a square is in
	// the list of the tile in its middle. Squares of this width cover the land inside the outer roads.
	local reach = settings.get_station_coverage()
	local width = 2 * reach + 1
	// the stations with a tile in one of the squares, by their id
	local halts = {}
	local square = square_x(0, 0)
	for (local y = 1 + reach; y - reach < GRID_STEP; y += width) {
		square.y = top + (y < GRID_STEP ? y : GRID_STEP - 1)
		for (local x = 1 + reach; x - reach < GRID_STEP; x += width) {
			square.x = left + (x < GRID_STEP ? x : GRID_STEP - 1)
			foreach (halt in square.get_halt_list()) halts[halt.id] <- halt
		}
	}
	local stops = []
	foreach (halt in halts) {
		if (!halt.can_use_halt(player) || !halt.accepts_good(good_desc_x.passenger)) {
			continue
		}
		// the game cannot pause this list, which takes about 7 operations for each tile of the station
		save_operations()
		foreach (tile in halt.get_tile_list()) {
			local inside = tile.x > left && tile.x < left + GRID_STEP && tile.y > top && tile.y < top + GRID_STEP
			if (inside && tile.has_way(wt_road)) {
				// The game cannot pause a sort, so put each tile in its place.
				local at = stops.len()
				while (at > 0 && is_before(tile, stops[at - 1])) at--
				stops.insert(at, tile)
			}
		}
	}
	return stops
}

// The key of a tile or of a schedule entry. Unlike a map_key, it has the height too, because a tile can
// be on a bridge.
function place_key(place)
{
	return (place.z * KEY_STEP + place.y) * KEY_STEP + place.x
}

// Whether buses of the player may drive on the road tile. A private road is closed to other players.
function is_open_road(player, tile)
{
	local sign = tile.find_object(mo_roadsign)
	return sign == null || sign.can_pass(player)
}

// Whether a short way along roads that buses of the player may use leads from the tile from to the tile to.
// It stays inside the box, a table like city_limits. This goes towards the tile where it can and never turns
// back, so it can miss a way that is there, but in a grid it finds one with few operations.
function is_near_by_road(player, from, to, box)
{
	if (!is_open_road(player, from)) {
		return false
	}
	local road = wt_road, roadsign = mo_roadsign
	local north = dir.north, east = dir.east, south = dir.south, west = dir.west
	local left = box.left, top = box.top, right = box.right, bottom = box.bottom
	local to_x = to.x, to_y = to.y
	local x = from.x, y = from.y
	local tile = from
	local way = 0
	local back = 0
	for (local steps = abs(to_x - x) + abs(to_y - y) + 2 * GRID_STEP; steps > 0; steps--) {
		local dirs = tile.get_way_dirs(road) & ~back
		if (dirs & (dirs - 1)) {
			// at a junction, first along the longer side of the way that is left
			local across = x < to_x ? east : x > to_x ? west : 0
			local down = y < to_y ? south : y > to_y ? north : 0
			local first = abs(to_x - x) > abs(to_y - y) ? across : down
			if (dirs & first) way = first
			else if (dirs & (across | down)) way = dirs & (across | down)
			else if (!(dirs & way)) way = dirs & -dirs
		}
		else {
			way = dirs
		}
		tile = tile.get_neighbour(road, way)
		if (!tile) {
			return false
		}
		x = tile.x
		y = tile.y
		if (x < left || x > right || y < top || y > bottom) {
			return false
		}
		local sign = tile.find_object(roadsign)
		if (sign != null && !sign.can_pass(player)) {
			return false
		}
		if (x == to_x && y == to_y && tile.z == to.z) {
			return true
		}
		back = way < 4 ? way << 2 : way >> 2
	}
	return false
}

// Give all road tiles that a bus of the player can reach from the tile start this net in nets, by
// their place_key. Follow the roads only inside the box, a table like city_limits. Stop at a tile that
// has a net with main set already, and set it for this net too.
function follow_roads(player, start, box, nets, net)
{
	nets[place_key(start)] <- net
	if (!is_open_road(player, start)) {
		return
	}
	local road = wt_road, roadsign = mo_roadsign
	local left = box.left, top = box.top, right = box.right, bottom = box.bottom
	// the tiles with directions that the search has not taken yet, and these directions
	local open = []
	local tile = start
	local dirs = tile.get_way_dirs(road)
	while (true) {
		if (dirs == 0) {
			if (open.len() == 0) {
				return
			}
			dirs = open.pop()
			tile = open.pop()
		}
		// the direction of the lowest bit
		local way = dirs & -dirs
		dirs = dirs ^ way
		local next = tile.get_neighbour(road, way)
		if (!next) {
			continue
		}
		local x = next.x, y = next.y
		local key = (next.z * KEY_STEP + y) * KEY_STEP + x
		if (key in nets) {
			// a bus cannot drive to a stop on a closed road
			if (nets[key] != net && nets[key].main && is_open_road(player, next)) {
				net.main = true
				return
			}
			continue
		}
		if (x < left || x > right || y < top || y > bottom) {
			continue
		}
		local sign = next.find_object(roadsign)
		if (sign != null && !sign.can_pass(player)) {
			continue
		}
		nets[key] <- net
		if (dirs) {
			open.append(tile)
			open.append(dirs)
		}
		tile = next
		dirs = tile.get_way_dirs(road) & ~(way < 4 ? way << 2 : way >> 2)
	}
}

// Join the first stops of neighbouring blocks along short ways. choices is that of joined_stops, but each
// block has a stop. Returns a number for each block. Roads join the first stops of blocks with the same number.
function near_groups(player, choices, box)
{
	local groups = []
	// the place in choices of each block so far, by the place of the block
	local places = {}
	foreach (i, choice in choices) {
		local block = choice.block
		groups.append(i)
		places[map_key(block.x, block.y)] <- i
		// the block above, and the one before it in the row, or else the last one of the rows above
		local above = map_key(block.x, block.y - 1)
		above = above in places ? places[above] : null
		local before = i > 0 && (above == null || choices[i - 1].block.y == block.y) ? i - 1 : null
		foreach (j in [before, above]) {
			if (j == null || groups[j] == groups[i]
				|| !is_near_by_road(player, choices[j].stops[0], choice.stops[0], box)) {
				continue
			}
			local from = groups[j]
			local to = groups[i]
			if (to == i) {
				groups[i] = from
				continue
			}
			foreach (k, group in groups) {
				if (group == to) groups[k] = from
			}
		}
	}
	return groups
}

// The number that is in the list most often.
function most_common(numbers)
{
	local counts = {}
	local most = null
	foreach (number in numbers) {
		counts[number] <- number in counts ? counts[number] + 1 : 1
		if (most == null || counts[number] > counts[most]) most = number
	}
	return most
}

// Choose one stop for each block, so that roads join them all. choices has a table for each block of
// the city:
//   block  its place in the grid
//   stops  the tiles of its stops, or an empty list. The roads of the block count in any case
// If the roads fall apart into several nets, take the one with stops in the most blocks, and leave
// out the other blocks. Only the roads in the rectangle around the blocks count.
// Returns a list of { block, stop }.
function joined_stops(player, choices)
{
	local box = { left = NO_LIMIT * NO_LIMIT, top = NO_LIMIT * NO_LIMIT, right = 0, bottom = 0 }
	foreach (choice in choices) {
		local x = choice.block.x * GRID_STEP
		local y = choice.block.y * GRID_STEP
		box.left = min(box.left, x)
		box.top = min(box.top, y)
		box.right = max(box.right, x + GRID_STEP)
		box.bottom = max(box.bottom, y + GRID_STEP)
	}
	local with_stops = []
	foreach (choice in choices) {
		if (choice.stops.len() > 0) with_stops.append(choice)
	}
	local groups = near_groups(player, with_stops, box)
	// The main net has the most first stops that short ways join. Usually it has all of them.
	local largest = most_common(groups)
	local first = []
	foreach (i, choice in with_stops) {
		if (groups[i] == largest) first.append({ block = choice.block, stop = choice.stops[0] })
	}
	if (first.len() == with_stops.len()) {
		return first
	}
	local main = { main = true, joined = [] }
	local nets = {}
	foreach (joined in first) nets[place_key(joined.stop)] <- main
	// Follow the roads only from the other blocks, until they reach the main net or end.
	foreach (i, choice in with_stops) {
		if (groups[i] == largest) {
			continue
		}
		foreach (stop in choice.stops) {
			local key = place_key(stop)
			if (!(key in nets)) follow_roads(player, stop, box, nets, { main = false, joined = [] })
			if (nets[key].main) break
		}
	}
	// For each net, the first stop of each block on it. A stop without a net is in a block of the main net,
	// after the stop there. So its net has no more blocks than the main one, and comes after it.
	local all = []
	foreach (choice in with_stops) {
		foreach (stop in choice.stops) {
			local key = place_key(stop)
			if (!(key in nets)) {
				continue
			}
			local joined = nets[key].main ? main.joined : nets[key].joined
			if (joined.len() == 0) all.append(joined)
			if (joined.len() == 0 || joined.top().block != choice.block) joined.append({ block = choice.block, stop = stop })
		}
	}
	local most = []
	foreach (joined in all) {
		if (joined.len() > most.len()) most = joined
	}
	return most
}

// How many blocks the block b is away from the block a, along the grid.
function block_distance(a, b)
{
	return abs(a.x - b.x) + abs(a.y - b.y)
}

// The length of the loop through the blocks in this order and back to the first one.
function loop_length(blocks)
{
	local length = 0
	local last = blocks.top()
	foreach (block in blocks) {
		length += block_distance(last, block)
		last = block
	}
	return length
}

// The blocks in the order of a path that starts at the top left of the rectangle around them, goes
// through the other columns row by row, back and forth, and returns up the first column:
//   1 2 3     With an odd number of rows, it goes through     1 2 3
//   6 5 4     the last two of them up and down instead:       9 7 4
//                                                             8 6 5
// If the blocks fill the rectangle, no loop is shorter. With turned, the rows and columns change
// places.
function snake_order(blocks, turned)
{
	local across = turned ? "y" : "x"
	local down = turned ? "x" : "y"
	local places = {}
	local left = NO_LIMIT * NO_LIMIT, top = left, right = 0, bottom = 0
	foreach (block in blocks) {
		local x = block[across], y = block[down]
		places[map_key(x, y)] <- block
		left = min(left, x)
		top = min(top, y)
		right = max(right, x)
		bottom = max(bottom, y)
	}
	local order = []
	local add = function(x, y) {
		local key = map_key(x, y)
		if (key in places) order.append(places[key])
	}
	add(left, top)
	local rows = bottom - top + 1
	local pairs = rows >= 3 && rows % 2 == 1
	local last = pairs ? bottom - 2 : bottom
	for (local y = top; y <= last; y++) {
		local back = (y - top) % 2 == 1
		for (local i = 1; i <= right - left; i++) add(back ? right + 1 - i : left + i, y)
	}
	if (pairs) {
		for (local x = right; x > left; x--) {
			local up = (right - x) % 2
			add(x, bottom - 1 + up)
			add(x, bottom - up)
		}
	}
	for (local y = bottom; y > top; y--) add(left, y)
	return order
}

// Turn pieces of the loop around as long as that makes it shorter. This changes the list.
// Turning a piece around replaces the step before it and the one after it. No step is shorter than 1,
// so this helps only if one of the two is longer.
function shorten_loop(blocks)
{
	local count = blocks.len()
	local changed = true
	while (changed) {
		changed = false
		for (local i = 0; i < count; i++) {
			if (block_distance(blocks[i], blocks[(i + 1) % count]) == 1) {
				continue
			}
			for (local j = 0; j < count; j++) {
				if (j == i) {
					continue
				}
				local first = min(i, j)
				local last = max(i, j)
				local a = blocks[first], b = blocks[(first + 1) % count]
				local c = blocks[last], d = blocks[(last + 1) % count]
				if (block_distance(a, c) + block_distance(b, d) >= block_distance(a, b) + block_distance(c, d)) {
					continue
				}
				for (local from = first + 1, to = last; from < to; from++, to--) {
					local block = blocks[from]
					blocks[from] = blocks[to]
					blocks[to] = block
				}
				changed = true
			}
		}
	}
	return blocks
}

// The blocks in the order of a short loop. If they do not fill a rectangle, there can be a shorter one.
function loop_order(blocks)
{
	// Each step is at least 1 long, and a loop on a grid has an even length.
	local shortest = blocks.len() + blocks.len() % 2
	local loop = snake_order(blocks, false)
	if (loop_length(loop) == shortest || loop_length(shorten_loop(loop)) == shortest) {
		return loop
	}
	local turned = shorten_loop(snake_order(blocks, true))
	return loop_length(turned) < loop_length(loop) ? turned : loop
}

// Work out the bus line of the city at the tile pos, without changing anything.
// Returns a message, or a table:
//   name   the name of the line
//   stops  the tiles of its stops, in the order of the loop
function plan_line(player, pos)
{
	local city = city_at(pos.x, pos.y)
	if (city == null) {
		return "Click inside the limits of a city"
	}
	local choices = []
	foreach (block in city_blocks(city)) {
		choices.append({ block = block, stops = bus_stops(player, block) })
	}
	local blocks = []
	// the stop of each of these blocks
	local stop_of = {}
	foreach (joined in joined_stops(player, choices)) {
		blocks.append(joined.block)
		stop_of[joined.block] <- joined.stop
	}
	if (blocks.len() < 2) {
		return "A bus line needs stations in at least 2 blocks of the city that roads join"
	}
	local stops = []
	foreach (block in loop_order(blocks)) stops.append(stop_of[block])
	return { name = city.get_name() + " Bus", stops = stops }
}

// The road line of the player with this name, or null.
function find_line(player, name)
{
	foreach (line in player.get_line_list()) {
		if (line.get_waytype() == wt_road && line.get_name() == name) return line
	}
	return null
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

// The line of the player with this name, or a new one, with enough operations left to change it without
// a pause. Returns null if there is none.
function ready_line(player, name)
{
	while (true) {
		local line = find_line(player, name)
		local current = name
		if (line == null) {
			line = make_line(player)
			if (line == null) {
				return null
			}
			line.set_name(name)
			current = line.get_name()
		}
		// The game can pause here, and the player can rename or delete the line. Then look again.
		save_operations()
		if (line.is_valid() && line.get_name() == current) {
			return line
		}
	}
}

// Give the line of the plan its stops. If the player has no line with its name, make one. A stop that
// the line has already keeps its settings for loading and waiting. Returns a message for the news line.
function build_line(player, plan)
{
	local line = ready_line(player, plan.name)
	if (line == null) {
		return "The game made no bus line"
	}
	local old = {}
	foreach (entry in line.get_schedule().entries) old[place_key(entry)] <- entry
	local entries = []
	foreach (stop in plan.stops) {
		local key = place_key(stop)
		entries.append(key in old ? old[key] : schedule_entry_x(stop, 0, 0))
	}
	line.change_schedule(player, schedule_x(wt_road, entries))
	return line_text(plan)
}

function line_text(plan)
{
	return plan.name + ": " + plan.stops.len() + " stops"
}

// Make or change the line of the city at the tile pos, or only mark its stops with Ctrl, or Command on
// a Mac. Returns the text for the news line.
function click_city(player, pos, keys)
{
	local plan = plan_line(player, pos)
	if (typeof plan == "string") {
		return plan
	}
	if (keys & ctrl_pressed) {
		outline = plan.stops
		mark_outline()
		return line_text(plan)
	}
	return build_line(player, plan)
}

// The game calls this for a click on the tile at pos.
// This always returns null, because the game shows any other result in a window. The text goes to
// the news line.
function do_work(player, pos, end, keys)
{
	outline = null
	local text
	try {
		text = click_city(player, pos, keys)
	}
	catch (error) {
		// The game goes on while it pauses the script, so something that the tool read before, such as a
		// station, can be gone by now. Without this, the game would open a window with the error.
		print("bus line: " + error)
		text = "Something changed during the click. Click again"
	}
	show_refusal(player, text, pos.x / GRID_STEP * GRID_STEP, pos.y / GRID_STEP * GRID_STEP)
	return null
}
