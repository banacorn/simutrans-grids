// Tests the rule of the stop tool for each quarter of a block: 1 or 2 new stops that cover
// all of its land, or none. A second click changes nothing. The map is the flat one of
// tests/stops, and every test uses a block of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: quarters"
scenario.author = "grids"
scenario.version = "1"

// Build the roads of the block at (left,top) with the grid tool.
function build_roads(left, top)
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(left + 1, top + 1)), null, "grid block")
}

// The tool leaves the end tiles of its route, so this goes from one junction to the next.
function remove_road(x1, y1, x2, y2)
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(x1, y1), ground(x2, y2), "" + wt_road), null, "remove a road")
}

// Click the block at (left,top) with the stop tool twice. The second click changes nothing.
function add_stops(left, top, stations, what)
{
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	assert_equal(stop_at(left + 1, top + 1, what), null, what + ", result")
	assert_equal(block_stations(left, top), stations, what + ", stations")
	assert_equal(assert_second_stop_click(left + 1, top + 1, what), null, what + ", second result")
	assert_equal(block_stations(left, top), stations, what + ", stations after the second click")
}

// Without the middle road, no 2 stops can cover the north-west quarter, so it gets none.
function test_no_middle()
{
	build_roads(0, 0)
	remove_road(0, 3, 6, 3)
	add_stops(0, 0, " (9,3)(3,9)(9,9)", "no middle")
}

// Build a block at (left,top) whose north-west quarter has a stub from the top and the road below, so
// it needs 2 stops.
function build_stub(left, top)
{
	build_roads(left, top)
	remove_road(left, top + 3, left + 6, top + 3)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(left + 3, top), ground(left + 3, top + 2), road, true, true), null, "stub")
}

// A stub from the top and the road below cover the north-west quarter with 2 stops.
function test_stub()
{
	build_stub(12, 0)
	add_stops(12, 0, " (15,2)(21,3)(15,6)(15,9)(21,9)", "stub")
}

// The game refuses the second stop of the north-west quarter, so the tool removes the first one again.
// The stop of the south-east quarter stays. The click says nothing about it.
function test_refused_stop()
{
	build_stub(24, 24)
	load_tool("grid_stops")
	// as in add_stops
	::stop_reach <- @() 2
	local result = null
	// the later one of the stops on (27,26) and (27,30)
	local pieces = plan_click(pl, 24, 24).pieces
	local number = max(pieces.find(tile_key(3, 2)), pieces.find(tile_key(3, 6))) + 1
	local calls = refuse_command("build_station", number, function() {
		result = stop_click(25, 25, "refused stop")
	})
	assert_equal(result, null, "refused stop, result")
	assert_equal(calls, number, "refused stop, calls")
	assert_equal(block_stations(24, 24), " (33,33)", "refused stop, stations")
}

// Where a road between two quarters is missing, its tiles belong to no quarter.
function test_missing_strip()
{
	build_roads(24, 0)
	remove_road(30, 0, 30, 6)
	add_stops(24, 0, " (27,3)(33,3)(27,9)(33,9)", "missing strip")
}

// A stop on the road that two blocks share is not the station of a block that it is not
// inside of. The stops of the block stay apart from it, without and with a station there.
function test_shared_road()
{
	build_roads(0, 24)
	local stop = building_desc_x("road_busstop1845medium_post")
	assert_equal(command_x.build_station(pl, ground(12, 28), stop), null, "stop on the shared road")
	local stations = " (3,27)(9,27)(3,33)(9,33) (12,28)"
	add_stops(0, 24, stations, "shared road")
	assert_equal(command_x(tool_remover).work(pl, ground(9, 27)), null, "remove a stop")
	add_stops(0, 24, stations, "shared road, own station")
	// with too many stations around, the tool asks every tile
	assert_equal(command_x(tool_remover).work(pl, ground(9, 27)), null, "remove a stop again")
	::nearby_stations <- @(left, top, right, bottom) null
	assert_equal(stop_at(1, 25, "many stations"), null, "many stations, result")
	assert_equal(block_stations(0, 24), stations, "many stations, stations")
}

// A stub of one tile and the outer road cover the north-west quarter together.
function test_outer_road()
{
	build_roads(12, 12)
	remove_road(12, 15, 18, 15)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(18, 15), ground(17, 15), road, true, true), null, "stub")
	add_stops(12, 12, " (12,15)(17,15)(21,15)(15,21)(21,21)", "outer road")
}

// The only station of the block is a train platform, and its only roads are the outer ones. A stop on an
// outer road covers the rest of the north-west quarter and joins the platform. The other stops belong to the
// block of test_outer_road.
function test_platform_only()
{
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	assert_equal(command_x.build_way(pl, ground(2, 17), ground(4, 17), rail, true), null, "platform only, track")
	local platform = building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)[0]
	assert_equal(command_x.build_station(pl, ground(3, 17), platform), null, "platform only, platform")
	add_stops(0, 12, " (3,12)(3,17) (12,15)(17,15)(21,15)(15,21)(21,21)", "platform only")
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_no_middle, test_stub, test_refused_stop, test_missing_strip, test_shared_road, test_outer_road, test_platform_only])
}
