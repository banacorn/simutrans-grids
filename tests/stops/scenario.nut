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

// A block without stops gets one in the middle of each quarter, as one station.
function test_empty_block()
{
	build_block_with(0, 0)
	assert_equal(stop_at(1, 1, "empty"), null, "empty, result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "empty, stations")
	assert_block(0, 0, array(13, flat), "empty", false, " (3,3)(9,3)(3,9)(9,9)")
	assert_equal(assert_second_stop_click(1, 1, "full"), "Stops cover all land of this block already", "full, result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "full, stations")
}

// The other two stops join the one that is there, across the roads and on ramps. They
// are of the same kind.
function test_missing_stops()
{
	raise(18, 3, 2)
	build_block_with(12, 0, MEDIUM)
	assert_equal(stop_at(13, 1, "missing"), null, "missing, result")
	assert_equal(block_stations(12, 0), " (15,3)(21,3)(15,9)(21,9)", "missing, stations")

	build_block_with(24, 0, "road_busstop1845small")
	assert_equal(stop_at(25, 1, "small stops"), null, "small stops, result")
	assert_equal(block_stations(24, 0), " (27,3)(33,3)(27,9)(33,9)", "small stops, stations")
	local stop = ground(33, 9).find_object(mo_building).get_desc().get_name()
	assert_equal(stop, "road_busstop1845small", "small stops, name")
	// a stop that is not there yet, as one that is not sold any more
	assert_equal(pick_same_stop("road_busstop2001small_post").get_name(), "road_busstop1845small_post", "same stop of another year")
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
	foreach (key in find_chain(block, block.starts, [goal])) {
		// a piece on land, not on a road
		if (tile == null && block.kinds[key] == 1) tile = tile_of(block, key)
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
	// the station of the block to the left, next to the outer road
	assert_equal(block.kinds[tile_key(0, 8)], 2, "outer road, kind before")
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(10, 20), ground(11, 20), road, true, true), null, "road outside")
	assert_equal(command_x.build_station(pl, ground(11, 20), block.stop), null, "station outside")
	assert_equal(read_tiles(pl, 12, 12).kinds[tile_key(0, 8)], 0, "outer road, kind after")
	assert_equal(command_x(tool_remover).work(pl, ground(11, 20)), null, "remove the station outside")
	assert_equal(command_x(tool_remove_way).work(pl, ground(10, 20), ground(11, 20), "" + wt_road), null, "remove the road outside")
}

// Years without a building for the land: the chain only has roads.
function test_no_extension()
{
	local pick = pick_extension
	build_block_with(0, 12, MEDIUM)
	::pick_extension <- @() null
	assert_equal(stop_at(1, 13, "only roads"), null, "only roads, result")
	assert_equal(block_stations(0, 12), " (3,15)(9,15)(3,21)(9,21)", "only roads, stations")

	// Two pieces of road that nothing joins: the longer one covers more land. Its stops cover
	// 2 quarters, and nothing covers the tiles between them.
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(27, 15), ground(28, 15), road, true, true), null, "short road")
	assert_equal(command_x.build_road(pl, ground(26, 21), ground(33, 21), road, true, true), null, "long road")
	assert_equal(stop_at(25, 13, "two roads"), null, "two roads, result")
	assert_equal(block_stations(24, 12), " (27,21)(33,21)", "two roads, stations")
	assert_equal(assert_second_stop_click(25, 13, "other road"), "There is no place for another stop in this block", "other road, result")
	assert_equal(block_stations(24, 12), " (27,21)(33,21)", "other road, stations")
	::pick_extension <- pick
}

// The tool refuses a block with two stations, or with one of another company, and
// changes nothing.
function test_two_stations()
{
	build_block_with(12, 24)
	assert_equal(stop_at(13, 25, "one station"), null, "one station, result")
	local stop = building_desc_x(MEDIUM)
	assert_equal(command_x(tool_remover).work(pl, ground(15, 27)), null, "remove a stop")
	assert_equal(block_stations(12, 24), " (21,27)(15,33)(21,33)", "before the second station")
	assert_equal(command_x.build_station(pl, ground(15, 27), stop), null, "build the second station")
	assert_equal(stop_at(13, 25, "two stations"), "There are two different stations in this block", "two stations, result")
	assert_equal(block_stations(12, 24), " (15,27) (21,27)(15,33)(21,33)", "two stations, stations")

	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(player_x(2), ground(3, 27), ground(5, 27), road, true, true), null, "other road")
	assert_equal(command_x.build_station(player_x(2), ground(4, 27), stop), null, "other station")
	assert_equal(stop_at(1, 25, "other station"), "The station in this block belongs to another company", "other station, result")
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
	build_block_with(0, 0, MEDIUM)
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
	assert_equal((money - pl.get_current_net_wealth()) / 100, 19800, "cost, credits")
	assert_only_stops(state, 0, 0, "cost")
	assert_second_stop_click(1, 1, "cost")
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
			// on the piece before the first new stop, away from the station
			local i = 0
			while (goals.find(pieces[i]) == null) i++
			other = tile_of(block, pieces[i - 1])
			assert_equal(command_x.build_station(pl, other, block.stop), null, "changed map, the other stop")
			state = stop_state(0, 0)
			pause()
		}
		return pieces
	}
	local result = work(pl, ground(1, 1))
	join_stops = join
	assert_equal(result, "There are two different stations in this block", "changed map, result")
	assert_equal(other.x + "," + other.y, "8,3", "changed map, place of the other stop")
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

// The block changes in a pause of every plan, so the tool gives up and changes nothing.
function test_too_much()
{
	build_block_with(0, 0)
	local road = way_desc_x.get_default_way_desc(wt_road)
	local state = null
	local join = join_stops
	local joins = 0
	join_stops = function(block, goals) {
		joins++
		assert_equal(command_x.build_road(pl, ground(1, joins), ground(2, joins), road, true, true), null, "too much, road")
		state = stop_state(0, 0)
		pause()
		return join(block, goals)
	}
	local result = work(pl, ground(1, 1))
	join_stops = join
	assert_equal(result, "The stops are too much to build in one go", "too much, result")
	assert_equal(joins, 2, "too much, plans")
	assert_nothing_changed(state, 0, 0, "too much")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_empty_block, test_missing_stops, test_refused_piece, test_no_extension, test_two_stations, test_no_pause,
		test_city_car, test_cost, test_changed_map, test_pause, test_too_much])
}
