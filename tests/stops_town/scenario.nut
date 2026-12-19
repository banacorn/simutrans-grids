// Tests the stop tool on a block with a town hall. The map is the flat one of tests/stops.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops around a town hall"
scenario.author = "grids"
scenario.version = "1"

// A town hall is on the middle junction. The chain goes around it. This test is alone in
// its scenario, because a town that grows replaces its town hall.
function test_town_hall()
{
	assert_equal(command_x(tool_add_city).work(player_x(1), ground(30, 30)), null, "town")
	build_block_with(24, 24, "road_busstop1845medium_post")
	assert_equal(block_stations(24, 24), " (27,27)", "town hall, stations before")
	assert_equal(stop_at(25, 25, "town hall"), null, "town hall, result")
	assert_equal(block_stations(24, 24), " (27,27)(33,27)(27,33)(33,33)", "town hall, stations")
	assert_equal(ground(30, 30).find_object(mo_building).get_desc().get_name(), "tow_fw_01", "town hall")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_town_hall])
}
