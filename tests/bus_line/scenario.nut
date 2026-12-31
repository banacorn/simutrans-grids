// Tests the tool that makes the bus line of a city. The map is the flat one of neighbours_1930.
// It has the roads of 3x3 blocks, and stops in all of them but the one at (24,0). A town is in the
// middle. Every test removes its lines at the end.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: the bus line of a city"
scenario.author = "grids"
scenario.version = "1"

town <- null

// A stand-in for the town, with other limits.
function town_with_limits(left, top, right, bottom)
{
	return {
		x = town.x, y = town.y
		get_name = @() town.get_name()
		get_pos_nw = @() { x = left, y = top }
		get_pos_se = @() { x = right, y = bottom }
	}
}

// Give the town other limits, because it does not grow.
function set_limits(left, top, right, bottom)
{
	local list = [town_with_limits(left, top, right, bottom)]
	::city_list_x <- @() list
}

// All lines of the player, each as its name and the tiles of its stops.
function lines()
{
	local list = []
	foreach (line in pl.get_line_list()) {
		local text = line.get_name() + ":"
		foreach (entry in line.get_schedule().entries) text += " (" + entry.x + "," + entry.y + ")"
		list.append(text)
	}
	return list.reduce(@(all, text) all + ", " + text, "").slice(list.len() > 0 ? 2 : 0)
}

function remove_lines()
{
	while (pl.get_line_list().get_count() > 0) {
		pl.get_line_list()[0].destroy(pl)
	}
}

// Click on the tile at (x,y). The click opens no window. Returns the news.
function line_click(x, y, what)
{
	news.clear()
	assert_equal(work(pl, ground(x, y)), null, what + ", result")
	return shown_news()
}

const TOO_FEW = "A bus line needs stations in at least 2 blocks of the city that roads join"

// The line has the name of the town, and a stop in each block that touches the limits.
function test_new_line()
{
	set_limits(1, 1, 13, 11)
	local text = line_click(5, 5, "two blocks")
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (15,3)", "two blocks, lines")
	assert_equal(text, "[" + town.get_name() + " Bus: 2 stops (6,6)]", "two blocks, news")
	remove_lines()

	// one of the two blocks has no stops
	set_limits(13, 1, 35, 11)
	assert_equal(line_click(14, 5, "too few stations"), "[" + TOO_FEW + " (18,6)]", "too few stations, news")
	assert_equal(lines(), "", "too few stations, lines")

	assert_equal(line_click(5, 30, "no city"), "[Click inside the limits of a city (6,30)]", "no city, news")
	assert_equal(lines(), "", "no city, lines")

	// The first town in the list has its town hall further away.
	local near = town_with_limits(1, 1, 13, 11)
	local far = town_with_limits(1, 1, 35, 35)
	far.x = 39
	far.y = 39
	far.get_name = @() "Far"
	::city_list_x <- @() [far, near]
	line_click(5, 5, "two cities")
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (15,3)", "two cities, lines")
	remove_lines()
}

// A block is in the city also if the limits only reach its outer road, on any side.
function test_limits_on_outer_road()
{
	local assert_line = function(what) {
		line_click(12, 12, what)
		assert_equal(lines(), town.get_name() + " Bus: (3,3) (15,3) (15,15) (3,15)", what + ", lines")
		remove_lines()
	}
	set_limits(1, 1, 12, 12)
	assert_line("limits that end on an outer road")
	set_limits(12, 12, 23, 23)
	assert_line("limits that start on an outer road")
}

// The places of a square of blocks in the grid.
function square_of_blocks(width)
{
	local blocks = []
	for (local y = 0; y < width; y++) {
		for (local x = 0; x < width; x++) blocks.append({ x = x, y = y })
	}
	return blocks
}

// The line goes from each block to a neighbour where it can, and does not go row by row.
function test_loop()
{
	local assert_loop = function(stops, what) {
		line_click(18, 30, what)
		assert_equal(lines(), town.get_name() + " Bus: " + stops, what + ", lines")
		remove_lines()
	}
	set_limits(13, 13, 35, 35)
	assert_loop("(15,15) (27,15) (27,27) (15,27)", "square")
	set_limits(1, 13, 35, 35)
	assert_loop("(3,15) (15,15) (27,15) (27,27) (15,27) (3,27)", "3x2 blocks")
	set_limits(1, 1, 35, 35)
	assert_loop("(3,3) (3,15) (3,27) (15,27) (27,27) (27,15) (15,15) (15,3)", "no corner")

	// a hole in the middle
	foreach (stop in [[15, 15], [21, 15], [15, 21], [21, 21]]) {
		assert_equal(command_x(tool_remover).work(pl, ground(stop[0], stop[1])), null, "remove a stop")
	}
	assert_loop("(3,3) (15,3) (27,15) (27,27) (15,27) (3,27) (3,15)", "ring")
	load_tool("grid_stops")
	::stop_reach <- @() 2
	assert_equal(work(pl, ground(13, 13)), null, "stops in the middle again")
	load_tool("grid_bus_line")

	// Too large for the map. With 25 blocks, one step has to be 2 blocks long.
	local loop = loop_order(square_of_blocks(5))
	assert_equal(loop.len(), 25, "5x5 blocks")
	assert_equal(loop_length(loop), 26, "5x5 blocks, length")

	// The game saves up at least 40,000 operations between two clicks.
	local blocks = square_of_blocks(10)
	sleep()
	local before = get_ops_total()
	loop = loop_order(blocks)
	local used = get_ops_total() - before
	assert_equal(loop_length(loop), 100, "10x10 blocks, length")
	assert_equal(used < 40000, true, "10x10 blocks, fewer than 40000 operations and not " + used)
}

// A second click changes the line that is there, also if the city has grown.
function test_update()
{
	local name = town.get_name() + " Bus"
	set_limits(1, 1, 13, 11)
	line_click(5, 5, "first click")
	local line = pl.get_line_list()[0]
	local id = line.id
	local entries = [schedule_entry_x(ground(3, 3), 0, 0), schedule_entry_x(ground(15, 3), 50, 2)]
	line.change_schedule(pl, schedule_x(wt_road, entries))

	set_limits(1, 1, 23, 23)
	assert_equal(line_click(5, 5, "larger city"), "[" + name + ": 4 stops (6,6)]", "larger city, news")
	assert_equal(lines(), name + ": (3,3) (15,3) (15,15) (3,15)", "larger city, lines")
	line = pl.get_line_list()[0]
	assert_equal(line.id, id, "larger city, line")
	// each stop with its loading and waiting settings
	local settings = ""
	foreach (entry in line.get_schedule().entries) settings += "(" + entry.load + "," + entry.wait + ")"
	assert_equal(settings, "(0,0)(50,2)(0,0)(0,0)", "larger city, settings")

	set_limits(1, 1, 11, 11)
	assert_equal(line_click(5, 5, "one block"), "[" + TOO_FEW + " (6,6)]", "one block, news")
	assert_equal(lines(), name + ": (3,3) (15,3) (15,15) (3,15)", "one block, lines")
	remove_lines()
}

// The next time the tool saves up operations, run the action after that. The player can do this too,
// because the game goes on in this pause.
function change_in_pause(action)
{
	local real = save_operations
	::save_operations <- function() {
		::save_operations <- real
		real()
		action()
	}
}

// The player renames or deletes the line while the tool is about to change it.
function test_changed_line()
{
	local name = town.get_name() + " Bus"
	local first = [ground(3, 3), ground(15, 3)]
	local plan = { name = name, stops = [ground(15, 3), ground(21, 3)] }
	build_line(pl, { name = name, stops = first })
	change_in_pause(@() pl.get_line_list()[0].set_name("Custom"))
	assert_equal(build_line(pl, plan), name + ": 2 stops", "renamed line, result")
	assert_equal(lines(), name + ": (15,3) (21,3), Custom: (3,3) (15,3)", "renamed line, lines")
	remove_lines()

	build_line(pl, { name = name, stops = first })
	change_in_pause(@() pl.get_line_list()[0].destroy(pl))
	assert_equal(build_line(pl, plan), name + ": 2 stops", "deleted line, result")
	assert_equal(lines(), name + ": (15,3) (21,3)", "deleted line, lines")
	remove_lines()
}

// The player removes a station while the tool saves up operations before it lists the station's tiles.
function test_removed_station()
{
	set_limits(1, 1, 13, 11)
	change_in_pause(function() {
		foreach (stop in [[3, 3], [9, 3], [3, 9], [9, 9]]) {
			assert_equal(command_x(tool_remover).work(pl, ground(stop[0], stop[1])), null, "remove a stop")
		}
	})
	local failure = null
	news.clear()
	try {
		work(pl, ground(5, 5))
	}
	catch (error) {
		failure = error
	}
	assert_equal(failure, null, "removed station, error")
	assert_equal(shown_news(), "[Something changed during the click. Click again (6,6)]", "removed station, news")
	assert_equal(lines(), "", "removed station, lines")

	load_tool("grid_stops")
	::stop_reach <- @() 2
	assert_equal(work(pl, ground(1, 1)), null, "stops of the block at (0,0) again")
	load_tool("grid_bus_line")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "stops of the block at (0,0)")
}

// A click with Ctrl marks the stops, and neither makes nor changes a line.
function test_preview()
{
	local name = town.get_name() + " Bus"
	set_limits(1, 1, 13, 11)
	assert_equal(preview(5, 5), "null: " + name + ": 2 stops (6,6)", "preview, news")
	assert_equal(marked_tiles(), "(3,3)(15,3)", "preview, marked tiles")
	assert_equal(lines(), "", "preview, lines")

	line_click(5, 5, "click after the preview")
	assert_equal(marked_tiles(), "", "click after the preview, marked tiles")
	set_limits(1, 1, 23, 23)
	assert_equal(preview(5, 5), "null: " + name + ": 4 stops (6,6)", "preview of a larger city, news")
	assert_equal(marked_tiles(), "(3,3)(15,3)(3,15)(15,15)", "preview of a larger city, marked tiles")
	assert_equal(lines(), name + ": (3,3) (15,3)", "preview of a larger city, lines")
	remove_lines()
}

// The game saves up at least 40,000 operations between two clicks. They are enough for the stops of 20 blocks.
function test_few_operations_stops()
{
	local found = null
	local used = count_operations(@() found = bus_stops(pl, { x = 0, y = 0 }))
	local text = found.reduce(@(text, tile) text + "(" + tile.x + "," + tile.y + ")", "")
	assert_equal(text, "(3,3)(9,3)(3,9)(9,9)", "stops of a block")
	assert_equal(used < 2000, true, "stops of a block, fewer than 2000 operations and not " + used)
}

// A click on a city of 9 blocks takes fewer operations than the game saves up between two clicks.
function test_few_operations_click()
{
	set_limits(1, 1, 35, 35)
	local used = count_operations(@() line_click(5, 5, "9 blocks"))
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (3,15) (3,27) (15,27) (27,27) (27,15) (15,15) (15,3)", "9 blocks, lines")
	assert_equal(used < 40000, true, "9 blocks, fewer than 40000 operations and not " + used)
	remove_lines()
}

// Follow all roads of the 9 blocks: 13 rows of 37 tiles, and 24 more tiles in each of 7 columns.
function test_few_operations_roads()
{
	local nets = {}
	local box = { left = 0, top = 0, right = 36, bottom = 36 }
	local used = count_operations(@() follow_roads(pl, ground(3, 3), box, nets, 0))
	assert_equal(nets.len(), 649, "roads of 9 blocks, tiles")
	assert_equal(used < 100 * 649, true, "roads of 9 blocks, fewer than 100 operations for each tile and not " + used)
}

// No loop through a square of 9 blocks is shorter than the first one that the tool tries, so it tries no other.
function test_one_loop()
{
	local real = snake_order
	local tried = 0
	::snake_order <- function(blocks, turned) {
		tried++
		return real(blocks, turned)
	}
	local loop = loop_order(square_of_blocks(3))
	::snake_order <- real
	assert_equal(loop_length(loop), 10, "3x3 blocks, length")
	assert_equal(tried, 1, "3x3 blocks, loops")
}

// A straight road from (18,15) to each side counts as a short way only if all of it is in the search area.
function test_road_leaves_area()
{
	local area = @(left, top, right, bottom) { left = left, top = top, right = right, bottom = bottom }
	foreach (test in [
		// the end of the road, an area that just holds the road, and one without the end
		["west", 3, 15, area(3, 15, 18, 15), area(4, 15, 18, 15)],
		["north", 18, 3, area(18, 3, 18, 15), area(18, 4, 18, 15)],
		["east", 33, 15, area(18, 15, 33, 15), area(18, 15, 32, 15)],
		["south", 18, 33, area(18, 15, 18, 33), area(18, 15, 18, 32)]
	]) {
		local is_near = @(box) is_near_by_road(pl, ground(18, 15), ground(test[1], test[2]), box)
		assert_equal(is_near(test[3]), true, test[0] + ", road inside")
		assert_equal(is_near(test[4]), false, test[0] + ", road that leaves")
	}
}

// Take the road off a tile.
function remove_road(x, y)
{
	assert_equal(command_x(tool_remover).work(pl, ground(x, y)), null, "remove the road on (" + x + "," + y + ")")
	assert_equal(ground(x, y).has_way(wt_road), false, "no road on (" + x + "," + y + ")")
}

// The only stop of the block at (24,0) is on one of its outer roads. The line leaves the block out. The
// station has a house inside the block too, because the tool looks only at stations that reach inside.
function test_stop_on_outer_road()
{
	load_tool("grid_stops")
	local extension = pick_extension()
	load_tool("grid_bus_line")
	local stop = ground(15, 3).find_object(mo_building).get_desc()
	local name = town.get_name() + " Bus"
	set_limits(1, 1, 35, 11)
	// the stop on the outer road, and the house beside it
	foreach (test in [
		["west", 24, 4, 25, 4],
		["north", 28, 0, 28, 1],
		["east", 36, 4, 35, 4],
		["south", 28, 12, 28, 11]
	]) {
		local side = test[0]
		local road = ground(test[1], test[2])
		local house = ground(test[3], test[4])
		assert_equal(command_x.build_station(pl, road, stop), null, side + ", build the stop")
		assert_equal(command_x.build_station(pl, house, extension), null, side + ", build the house")
		assert_equal(house.get_halt().id, road.get_halt().id, side + ", station of the house")
		assert_equal(line_click(5, 5, side), "[" + name + ": 2 stops (6,6)]", side + ", news")
		assert_equal(lines(), name + ": (3,3) (15,3)", side + ", lines")
		remove_lines()
		foreach (tile in [house, road]) {
			assert_equal(command_x(tool_remover).work(pl, tile), null, side + ", remove the station")
			assert_equal(tile.find_object(mo_building), null, side + ", nothing left of the station")
		}
	}
}

// The only stop of the block at (24,0) is one that the player's buses cannot use for passengers, although
// roads join it to the others. The line leaves the block out.
function test_unusable_stops()
{
	set_limits(1, 1, 35, 11)
	local name = town.get_name() + " Bus"
	local assert_left_out = function(what) {
		assert_equal(line_click(5, 5, what), "[" + name + ": 2 stops (6,6)]", what + ", news")
		assert_equal(lines(), name + ": (3,3) (15,3)", what + ", lines")
		remove_lines()
	}
	assert_equal(command_x.build_station(pl, ground(27, 3), building_desc_x("road_letter_box_1845")), null, "build a letter box")
	assert_left_out("letter box")
	assert_equal(command_x(tool_remover).work(pl, ground(27, 3)), null, "remove the letter box")

	// a company can build a stop only on its own road
	local company = player_x(2)
	world.create_player(company.nr, 1)
	company.book_cash(100000000000)
	local road = ground(27, 3).get_way(wt_road).get_desc()
	local stop = ground(15, 3).find_object(mo_building).get_desc()
	remove_road(27, 3)
	assert_equal(command_x.build_way(company, ground(26, 3), ground(28, 3), road, true), null, "road of the company")
	assert_equal(command_x.build_station(company, ground(27, 3), stop), null, "stop of the company")
	assert_equal(ground(27, 3).get_halt().get_owner().nr, company.nr, "owner of the stop")
	assert_left_out("stop of a company")

	assert_equal(command_x(tool_remover).work(company, ground(27, 3)), null, "remove the stop of the company")
	assert_equal(command_x(tool_remover).work(company, ground(27, 3)), null, "remove the road of the company")
	assert_equal(command_x.build_way(pl, ground(26, 3), ground(28, 3), road, true), null, "road of the player again")
	assert_equal(ground(27, 3).get_way(wt_road).get_owner().nr, pl.nr, "owner of the road")
}

// The only stop of the block at (24,0) is a platform on tram tracks in the road.
function test_tram_platform()
{
	local track = way_desc_x.get_available_ways(wt_rail, st_tram)[0]
	assert_equal(command_x.build_way(pl, ground(26, 3), ground(28, 3), track, true), null, "tram tracks")
	foreach (platform in building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)) {
		if (command_x.build_station(pl, ground(27, 3), platform) == null) break
	}
	assert_equal(ground(27, 3).find_object(mo_building).get_desc().get_waytype(), wt_rail, "tram platform")

	set_limits(13, 1, 35, 11)
	local name = town.get_name() + " Bus"
	assert_equal(line_click(14, 5, "tram platform"), "[" + name + ": 2 stops (18,6)]", "tram platform, news")
	assert_equal(lines(), name + ": (15,3) (27,3)", "tram platform, lines")
	remove_lines()

	assert_equal(command_x(tool_remover).work(pl, ground(27, 3)), null, "remove the platform")
	assert_equal(command_x(tool_remove_way).work(pl, ground(26, 3), ground(28, 3), "" + wt_rail), null, "remove the tracks")
	assert_equal(ground(27, 3).has_way(wt_rail) || !ground(27, 3).has_way(wt_road), false, "only the road is left")
}

// The only stop of the block at (24,0) is on a bridge, one level above the ground.
function test_bridge()
{
	remove_road(27, 3)
	local bridge = bridge_desc_x.get_available_bridges(wt_road)[0]
	assert_equal(command_x.build_bridge(pl, ground(26, 3), ground(28, 3), bridge), null, "build the bridge")
	local deck = square_x(27, 3).get_tile_at_height(1)
	local stop = ground(15, 3).find_object(mo_building).get_desc()
	assert_equal(command_x.build_station(pl, deck, stop), null, "build a stop on the bridge")

	set_limits(13, 1, 35, 11)
	local name = town.get_name() + " Bus"
	assert_equal(line_click(14, 5, "bridge"), "[" + name + ": 2 stops (18,6)]", "bridge, news")
	assert_equal(lines(), name + ": (15,3) (27,3)", "bridge, lines")
	assert_equal(pl.get_line_list()[0].get_schedule().entries[1].z, 1, "bridge, height of the stop")
	remove_lines()
	assert_equal(command_x(tool_remover).work(pl, deck), null, "remove the stop on the bridge")
	assert_equal(!!deck.get_halt(), false, "no stop on the bridge")
}

// The line leaves out what no road joins to its other stops. The tests after this one need its map,
// because it takes roads away.
function test_cut_off()
{
	local name = town.get_name() + " Bus"
	// The stop on (15,3) is alone, so the block needs another one.
	remove_road(14, 3)
	remove_road(16, 3)
	set_limits(1, 1, 13, 11)
	assert_equal(line_click(5, 5, "stop cut off"), "[" + name + ": 2 stops (6,6)]", "stop cut off, news")
	assert_equal(lines(), name + ": (3,3) (21,3)", "stop cut off, lines")
	remove_lines()

	// all roads that go from the block at (24,24) to the others
	foreach (y in [24, 27, 30, 33, 36]) remove_road(23, y)
	foreach (x in [24, 30, 36]) remove_road(x, 23)
	set_limits(1, 1, 35, 35)
	assert_equal(line_click(5, 5, "block cut off"), "[" + name + ": 7 stops (6,6)]", "block cut off, news")
	assert_equal(lines(), name + ": (3,3) (21,3) (27,15) (15,15) (15,27) (3,27) (3,15)", "block cut off, lines")
	remove_lines()

	// This block and one of the others are not enough.
	set_limits(25, 13, 35, 35)
	assert_equal(line_click(30, 30, "only two blocks"), "[" + TOO_FEW + " (30,30)]", "only two blocks, news")
	assert_equal(lines(), "", "only two blocks, lines")
}

// The roads of a city with a block that no road joins to the others take fewer operations than the game saves
// up between two clicks. This test needs the map of test_cut_off.
function test_few_operations_cut_off()
{
	set_limits(1, 1, 35, 35)
	local used = count_operations(@() line_click(5, 5, "block cut off"))
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (21,3) (27,15) (15,15) (15,27) (3,27) (3,15)", "block cut off, lines")
	assert_equal(used < 40000, true, "block cut off, fewer than 40000 operations and not " + used)
	remove_lines()
}

// The only road between two blocks is private: only the public player's vehicles may use it.
function test_private_road()
{
	foreach (y in [0, 6, 9, 12]) remove_road(11, y)
	local signs = sign_desc_x.get_available_signs(wt_road).filter(@(i, sign) sign.is_private_way())
	assert_equal(command_x.build_sign_at(player_x(1), ground(11, 3), signs[0]), null, "build the sign")
	set_limits(1, 1, 13, 11)
	assert_equal(line_click(5, 5, "private road"), "[" + TOO_FEW + " (6,6)]", "private road, news")
	assert_equal(lines(), "", "private road, lines")

	assert_equal(command_x(tool_remover).work(player_x(1), ground(11, 3)), null, "remove the sign")
	local name = town.get_name() + " Bus"
	assert_equal(line_click(5, 5, "open road"), "[" + name + ": 2 stops (6,6)]", "open road, news")
	assert_equal(lines(), name + ": (3,3) (21,3)", "open road, lines")
	remove_lines()
}

// Roads through a block without stops can join the others. This test needs the map of test_cut_off,
// where (21,3) is the first stop on the roads of its block.
function test_detour()
{
	foreach (stop in [[3, 15], [9, 15], [3, 21], [9, 21], [15, 15], [21, 15], [15, 21], [21, 21]]) {
		assert_equal(command_x(tool_remover).work(pl, ground(stop[0], stop[1])), null, "remove a stop")
	}
	// the last road that goes from the block at (0,0) to the one at (12,0), see test_private_road
	remove_road(11, 3)
	set_limits(1, 1, 23, 23)
	local name = town.get_name() + " Bus"
	assert_equal(line_click(5, 5, "detour"), "[" + name + ": 2 stops (6,6)]", "detour, news")
	assert_equal(lines(), name + ": (3,3) (21,3)", "detour, lines")
	remove_lines()
}

// The game cannot pause every function, and one that runs out of operations then fails with a window.
// Returns how often the action fails, for many numbers of operations that are left.
function count_failures(action)
{
	local failed = 0
	for (local left = 500; left <= 10500; left += 500) {
		sleep()
		while (get_ops_remaining() > left) {
		}
		try {
			action()
		}
		catch (error) {
			failed++
		}
	}
	return failed
}

// Look for the stops of a block with many of them, with any number of operations left.
function test_many_stops()
{
	local stop = ground(3, 3).find_object(mo_building).get_desc()
	foreach (y in [3, 9]) {
		foreach (x in [1, 2, 4, 5, 7, 8]) {
			assert_equal(command_x.build_station(pl, ground(x, y), stop), null, "build a stop on (" + x + "," + y + ")")
		}
	}
	local block = { x = 0, y = 0 }
	local row = @(y) [1, 2, 3, 4, 5, 7, 8, 9].reduce(@(text, x) text + "(" + x + "," + y + ")", "")
	local found = bus_stops(pl, block).reduce(@(text, tile) text + "(" + tile.x + "," + tile.y + ")", "")
	assert_equal(found, row(3) + row(9), "many stops")

	assert_equal(count_failures(@() bus_stops(pl, block)), 0, "many stops, searches that failed")
}

// The station of the block at (0,24) has 121 tiles, most of them on the land below its outer road.
function test_large_station()
{
	load_tool("grid_stops")
	local extension = pick_extension()
	load_tool("grid_bus_line")
	local stop = ground(3, 27).find_object(mo_building).get_desc()
	assert_equal(command_x.build_station(pl, ground(3, 36), stop), null, "build a stop on the outer road")
	local station = ground(3, 36).get_halt()
	foreach (y in [37, 38, 39]) {
		for (local i = 0; i < 40; i++) {
			// from the stop to the right, and then to the left
			local x = i < 37 ? 3 + i : 39 - i
			assert_equal(command_x.build_station(pl, ground(x, y), extension), null, "extend to (" + x + "," + y + ")")
		}
	}
	assert_equal(station.get_tile_list().len(), 121, "large station, tiles")
	assert_equal(count_failures(@() bus_stops(pl, { x = 0, y = 2 })), 0, "large station, searches that failed")
}

// The longest line that the game allows: twice through 127 tiles of road.
function test_long_line()
{
	local stops = []
	for (local i = 0; stops.len() < 127; i++) {
		local tile = ground(i % 37, i / 37)
		if (tile.has_way(wt_road)) stops.append(tile)
	}
	for (local i = 0; i < 127; i++) stops.append(stops[i])
	local plan = { name = "Long Bus", stops = stops }
	build_line(pl, plan)
	assert_equal(pl.get_line_list()[0].get_schedule().entries.len(), 254, "long line, stops")
	assert_equal(count_failures(@() build_line(pl, plan)), 0, "long line, updates that failed")
	assert_equal(pl.get_line_list().get_count(), 1, "long line, lines")
	remove_lines()
}

function start()
{
	// in 1/100 credits: enough for the tests
	pl.book_cash(100000000000)
	town = found_town(12, 12)
	local corners = [0, 12, 24]
	foreach (top in corners) {
		foreach (left in corners) {
			assert_equal(work(pl, ground(left + 1, top + 1)), null, "roads of the block at (" + left + "," + top + ")")
		}
	}
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	foreach (top in corners) {
		foreach (left in corners) {
			if (left == 24 && top == 0) {
				continue
			}
			assert_equal(work(pl, ground(left + 1, top + 1)), null, "stops of the block at (" + left + "," + top + ")")
		}
	}
	load_tool("grid_bus_line")
	run_tests([test_new_line, test_limits_on_outer_road, test_loop, test_update, test_changed_line, test_removed_station, test_preview, test_few_operations_stops, test_few_operations_click, test_few_operations_roads, test_one_loop, test_road_leaves_area,
		test_unusable_stops, test_stop_on_outer_road, test_tram_platform, test_bridge, test_cut_off, test_few_operations_cut_off, test_private_road, test_detour, test_many_stops, test_large_station, test_long_line])
}
