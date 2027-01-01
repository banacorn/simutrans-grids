// Tests the tool that adds missing stops to a block. The map is the flat one of
// neighbours_1930. The blocks that the tests build stay, so every test uses blocks of
// its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

const MEDIUM = "road_busstop1845medium_post"

// A block without roads has open land, but no stop has a place there. So a preview stays silent, as
// a click does.
function test_no_place()
{
	load_tool("grid_stops")
	assert_equal(preview(1, 1), "null: ", "no place, preview")
	assert_equal(marked_tiles(), "", "no place, marked tiles")
}

// A block without stops gets one in the middle of each quarter, as one station.
function test_empty_block()
{
	build_block_with(0, 0)
	assert_equal(stop_at(1, 1, "empty"), null, "empty, result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "empty, stations")
	assert_block(0, 0, array(13, flat), "empty", false, " (3,3)(9,3)(3,9)(9,9)")
	assert_equal(assert_second_stop_click(1, 1, "full"), null, "full, result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "full, stations")
}

// The other two stops join the one that is there, across the roads and on ramps.
function test_missing_stops()
{
	raise(18, 3, 2)
	build_block_with(12, 0, MEDIUM)
	assert_equal(stop_at(13, 1, "missing"), null, "missing, result")
	assert_equal(block_stations(12, 0), " (15,3)(21,3)(15,9)(21,9)", "missing, stations")

	build_block_with(24, 0, "road_busstop1845small")
	assert_equal(stop_at(25, 1, "small stops"), null, "small stops, result")
	assert_equal(block_stations(24, 0), " (27,3)(33,3)(27,9)(33,9)", "small stops, stations")
}

// The game refuses a piece of the first chain, so the tool takes another way. A chain
// also stays away from power lines and from stations outside the block.
function test_refused_piece()
{
	build_block_with(12, 12, MEDIUM)
	local block = read_tiles(pl, 12, 12)
	local goal = tile_key(3, 9)
	// the only way goes over land
	close_tile(block, tile_key(2, 3))
	close_tile(block, tile_key(4, 3))
	local tile = null
	foreach (key in join_stops(block, [goal])) {
		// a piece over land, not on a road
		if (tile == null && block.kinds[key] == 4) tile = tile_of(block, key)
	}
	// a house that came after the tool had read the block
	assert_equal(command_x(tool_add_city).work(player_x(1), ground(38, 2)), null, "town")
	assert_equal(command_x(tool_build_house).work(player_x(1), tile, "1#res_cl0_E0_01_01"), null, "house")
	assert_equal(build_stops(pl, block, [goal], join_stops(block, [goal])), 0, "refused piece, result")
	assert_equal(build_stops(pl, block, [goal], join_stops(block, [goal])), 1, "other way, result")
	assert_equal(block_stations(12, 12), " (15,15)(15,21)", "refused piece, stations")
	assert_equal(ground(tile.x, tile.y).find_object(mo_building).get_desc().get_name(), "res_cl0_E0_01_01", "house after")

	local line = way_desc_x.get_available_ways(wt_power, st_flat)[0]
	assert_equal(command_x.build_way(pl, ground(20, 20), ground(22, 20), line, true), null, "power line")
	assert_equal(read_tiles(pl, 12, 12).kinds[tile_key(9, 8)], 0, "power line, kind of its tile")
	add_outer_tiles(block)
	// the station of the block to the left, next to the outer road
	assert_equal(block.kinds[tile_key(0, 8)], 2, "outer road, kind before")
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(10, 20), ground(11, 20), road, true, true), null, "road outside")
	assert_equal(command_x.build_station(pl, ground(11, 20), block.stop), null, "station outside")
	block = read_tiles(pl, 12, 12)
	add_outer_tiles(block)
	assert_equal(block.kinds[tile_key(0, 8)], 0, "outer road, kind after")
	assert_equal(command_x(tool_remover).work(pl, ground(11, 20)), null, "remove the station outside")
	assert_equal(command_x(tool_remove_way).work(pl, ground(10, 20), ground(11, 20), "" + wt_road), null, "remove the road outside")
}

// Years without a building or an elevated way for the land: the chain only has roads.
function test_no_extension()
{
	local pick = pick_extension
	local pick_way = pick_elevated
	build_block_with(0, 12, MEDIUM)
	::pick_extension <- @() null
	::pick_elevated <- @() null
	assert_equal(stop_at(1, 13, "only roads"), null, "only roads, result")
	assert_equal(block_stations(0, 12), " (3,15)(9,15)(3,21)(9,21)", "only roads, stations")

	// Two pieces of road that nothing joins: the longer one covers more land. Its stops cover
	// 2 quarters, and nothing covers the tiles between them.
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(27, 15), ground(28, 15), road, true, true), null, "short road")
	assert_equal(command_x.build_road(pl, ground(26, 21), ground(33, 21), road, true, true), null, "long road")
	assert_equal(stop_at(25, 13, "two roads"), null, "two roads, result")
	assert_equal(block_stations(24, 12), " (27,21)(33,21)", "two roads, stations")
	assert_equal(assert_second_stop_click(25, 13, "other road"), null, "other road, result")
	assert_equal(block_stations(24, 12), " (27,21)(33,21)", "other road, stations")
	::pick_extension <- pick
	::pick_elevated <- pick_way
}

// The tool refuses a block with two stations, or with one of another company. It changes
// nothing, and says why in the news line. For a block that goes over the edge of the map,
// it stays silent.
function test_two_stations()
{
	build_block_with(12, 24)
	assert_equal(stop_at(13, 25, "one station"), null, "one station, result")
	local stop = building_desc_x(MEDIUM)
	assert_equal(command_x(tool_remover).work(pl, ground(15, 27)), null, "remove a stop")
	assert_equal(block_stations(12, 24), " (21,27)(15,33)(21,33)", "before the second station")
	assert_equal(command_x.build_station(pl, ground(15, 27), stop), null, "build the second station")
	assert_equal(stop_at(13, 25, "two stations"), "[There are two different stations in this block (18,30)]", "two stations, result")
	assert_equal(block_stations(12, 24), " (15,27) (21,27)(15,33)(21,33)", "two stations, stations")

	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(player_x(2), ground(3, 27), ground(5, 27), road, true, true), null, "other road")
	assert_equal(command_x.build_station(player_x(2), ground(4, 27), stop), null, "other station")
	assert_equal(stop_at(1, 25, "other station"), "[The station in this block belongs to another company (6,30)]", "other station, result")

	// the map tile (37,37), whose block goes over the edge of the map
	assert_refused(36, 36, null, "off the map")
}

// While a tool is selected, the game saves up operations for it. They are enough for a
// block without stops, so its stops are there without a pause after the click.
function test_no_pause()
{
	build_block_with(0, 0)
	local state = stop_state(0, 0)
	wait_for_operations()
	local before = received_operations()
	assert_equal(work(pl, ground(1, 1)), null, "no pause, result")
	// the game adds 10000 operations after each pause
	assert_equal((received_operations() - before) / 10000, 0, "no pause, pauses")
	assert_only_stops(state, 0, 0, "no pause")
	assert_second_stop_click(1, 1, "no pause")
}

// A city car is on a tile where a temporary stop goes. The tool removes it with the stop.
function test_city_car()
{
	build_block_with(0, 0)
	assert_equal(work(pl, ground(1, 1)), null, "city car, stops")
	// the chain to this stop goes straight along the road
	assert_equal(command_x(tool_remover).work(pl, ground(9, 3)), null, "remove a stop")
	assert_equal(command_x(tool_add_citycar).work(pl, ground(4, 3)), null, "add the city car")
	assert_equal(ground(4, 3).find_object(mo_city_car) != null, true, "the city car is there")
	local state = stop_state(0, 0)
	assert_equal(work(pl, ground(1, 1)), null, "city car, result")
	assert_equal(ground(4, 3).find_object(mo_city_car), null, "the city car is gone")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "city car, stations")
	assert_only_stops(state, 0, 0, "city car")
	assert_second_stop_click(1, 1, "city car")
}

// What three missing stops cost with all of their temporary pieces.
function test_cost()
{
	build_block_with(0, 0, MEDIUM)
	local state = stop_state(0, 0)
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(1, 1)), null, "cost, result")
	// in 1/100 credits
	assert_equal((money - pl.get_current_net_wealth()) / 100, 15180, "cost, credits")
	assert_only_stops(state, 0, 0, "cost")
	assert_second_stop_click(1, 1, "cost")
}

// Two stops of a block without a stop on one side meet the station in the middle of the block.
function test_cost_of_two()
{
	build_block_with(0, 0)
	assert_equal(work(pl, ground(1, 1)), null, "cost of two, stops")
	foreach (x in [3, 9]) {
		assert_equal(command_x(tool_remover).work(pl, ground(x, 9)), null, "cost of two, remove a stop")
	}
	local state = stop_state(0, 0)
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(1, 1)), null, "cost of two, result")
	// in 1/100 credits
	assert_equal((money - pl.get_current_net_wealth()) / 100, 11640, "cost of two, credits")
	assert_only_stops(state, 0, 0, "cost of two")
	assert_second_stop_click(1, 1, "cost of two")
}

// Use up operations until the game pauses the script and gives it more.
function pause()
{
	// the game only adds operations if fewer than 40000 are left
	while (get_ops_remaining() >= 40000) {
	}
	sleep()
}

// The player builds another stop in a pause after the tool has planned its own. So the
// click is refused, and costs nothing.
function test_changed_map()
{
	build_block_with(0, 0, MEDIUM)
	local join = join_stops
	local joins = 0
	local other = null
	local state = null
	join_stops = function(block, goals) {
		local pieces = join(block, goals)
		if (joins++ == 0) {
			// beside the place of the first new stop, away from the station
			other = ground(8, 3)
			assert_equal(command_x.build_station(pl, other, block.stop), null, "changed map, the other stop")
			state = stop_state(0, 0)
			pause()
		}
		return pieces
	}
	local result = stop_click(1, 1, "changed map")
	join_stops = join
	assert_equal(result, "[There are two different stations in this block (6,6)]", "changed map, result")
	assert_nothing_changed(state, 0, 0, "changed map")
	assert_second_stop_click(1, 1, "changed map")
	assert_equal(command_x(tool_remover).work(pl, other), null, "changed map, remove the other stop")
}

// The game pauses the script while the tool plans, and nothing changes in the pause. So the
// tool builds what it planned.
function test_pause()
{
	build_block_with(0, 0)
	local state = stop_state(0, 0)
	local join = join_stops
	local joins = 0
	join_stops = function(block, goals) {
		joins++
		pause()
		return join(block, goals)
	}
	local result = work(pl, ground(1, 1))
	join_stops = join
	assert_equal(result, null, "pause, result")
	assert_equal(joins, 1, "pause, plans")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "pause, stations")
	assert_only_stops(state, 0, 0, "pause")
	assert_second_stop_click(1, 1, "pause")
}

// The block changes in a pause of every plan, and too few operations are left for the second
// one. So the game pauses the tool while it builds, and the stops are there all the same.
function test_too_much()
{
	build_block_with(0, 0)
	local road = way_desc_x.get_default_way_desc(wt_road)
	local state = null
	local join = join_stops
	local joins = 0
	local before = null
	join_stops = function(block, goals) {
		joins++
		assert_equal(command_x.build_road(pl, ground(1, joins), ground(2, joins), road, true, true), null, "too much, road")
		state = stop_state(0, 0)
		pause()
		local pieces = join(block, goals)
		while (get_ops_remaining() >= 100) {
		}
		before = received_operations()
		return pieces
	}
	local result = stop_click(1, 1, "too much")
	local pauses = (received_operations() - before) / 10000
	join_stops = join
	assert_equal(result, null, "too much, result")
	assert_equal(joins, 2, "too much, plans")
	// the game adds 10000 operations after each pause
	assert_equal(pauses, 1, "too much, pauses")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "too much, stations")
	assert_only_stops(state, 0, 0, "too much")
}

// The game refuses to remove the temporary pieces, or a stop that is not needed. The click
// says nothing about it, and the pieces stay.
function test_refused_removal()
{
	build_block_with(0, 0)
	assert_equal(work(pl, ground(1, 1)), null, "refused removal, stops")
	// the chain to this stop goes straight along the road
	assert_equal(command_x(tool_remover).work(pl, ground(9, 3)), null, "refused removal, remove a stop")
	local result = null
	refuse_command(tool_remover, 0, function() {
		result = stop_click(1, 1, "refused removal")
	})
	assert_equal(result, null, "refused removal, result")
	assert_equal(block_stations(0, 0), " (6,2)(3,3)(4,3)(5,3)(7,3)(8,3)(9,3)(3,9)(9,9)", "refused removal, stations")
	for (local y = 1; y < 12; y++) {
		for (local x = 1; x < 12; x++) {
			if (ground(x, y).find_object(mo_building) != null) {
				assert_equal(command_x(tool_remover).work(pl, ground(x, y)), null, "refused removal, remove a piece")
			}
		}
	}

	build_block_with(24, 24)
	local build = build_stops
	local keep = keep_whole_quarters
	::build_stops <- @(player, block, goals, pieces, update_coverage, ways) 0
	::keep_whole_quarters <- @(player, block, open, chosen, added) "refused"
	result = stop_click(25, 25, "refused stop")
	::build_stops <- build
	::keep_whole_quarters <- keep
	assert_equal(result, null, "refused stop, result")
}

// The game offers only stops that take no mail, so the tool changes nothing and says so.
function test_no_stop_with_mail()
{
	build_block_with(0, 0)
	local descs = building_desc_x
	local stub = { station = descs.station, station_extension = descs.station_extension }
	stub.get_available_stations <- function(type, wt, good) {
		// the game needs the real building_desc_x to make this list
		::building_desc_x <- descs
		local list = descs.get_available_stations(type, wt, good)
		::building_desc_x <- stub
		return list.filter(@(i, desc) !desc.enables_mail())
	}
	::building_desc_x <- stub
	assert_refused(0, 0, "No bus stop can be built now", "no stop with mail")
	::building_desc_x <- descs
}

// A click with Ctrl marks the places of the new stops and shows their price, and builds nothing.
// The price is what the click without Ctrl costs.
function test_preview()
{
	build_block_with(0, 0, MEDIUM)
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(preview(1, 1), "null: Stops: about 15,180 credits (6,6)", "preview, text")
	assert_map_unchanged(before, money, "preview")
	assert_equal(marked_tiles(), "(9,3)(3,9)(9,9)", "preview, marked tiles")

	// The game removes the markers and calls init, and later step.
	markers.clear()
	init(pl)
	assert_equal(marked_tiles(), "", "preview, marked tiles after init")
	step()
	assert_equal(marked_tiles(), "(9,3)(3,9)(9,9)", "preview, marked tiles after step")

	assert_equal(stop_at(1, 1, "preview"), null, "preview, result of the click")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 15180, "preview, credits")
	init(pl)
	step()
	assert_equal(marked_tiles(), "", "preview, marked tiles after the click")
	assert_equal(preview(1, 1), "null: Stops: about 0 credits (6,6)", "full block, preview")
	assert_equal(marked_tiles(), "", "full block, marked tiles")

	// what keeps a click from building: test_two_stations left this block
	assert_equal(preview(13, 25), "null: There are two different stations in this block (18,30)", "two stations, preview")
	assert_equal(marked_tiles(), "", "two stations, marked tiles")
	assert_equal(preview(37, 37), "null: ", "off the map, preview")
}

// The new stops are the cheapest ones that take people and mail, whatever kind the block has. The
// stop that is there stays.
function test_cheapest_stop_with_mail()
{
	local kinds = function() {
		return [[3, 3], [9, 3], [3, 9], [9, 9]].reduce(@(text, p) text + " "
			+ ground(p[0], p[1]).find_object(mo_building).get_desc().get_name(), "")
	}
	local with_mail = " road_busstop1845small_post"
	build_block_with(0, 0)
	assert_equal(stop_click(1, 1, "no stops"), null, "no stops, result")
	assert_equal(kinds(), with_mail + with_mail + with_mail + with_mail, "no stops, kinds")

	build_block_with(0, 0, "road_busstop1845small")
	assert_equal(stop_click(1, 1, "stop without mail"), null, "stop without mail, result")
	assert_equal(kinds(), " road_busstop1845small" + with_mail + with_mail + with_mail, "stop without mail, kinds")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_no_place, test_empty_block, test_missing_stops, test_refused_piece, test_no_extension, test_two_stations, test_no_pause,
		test_city_car, test_changed_map, test_pause, test_too_much, test_refused_removal,
		test_no_stop_with_mail, test_preview, test_cheapest_stop_with_mail, test_cost, test_cost_of_two])
}
