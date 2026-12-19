// Tests the stop tool as the game loads it: in a script of its own, where no other tool
// was loaded before. The game compiles all of a file before it runs the includes in it, so
// the constants of an included file are missing there. Do not load another tool here.

include("../helpers")

map.file = "empty-16x16.sve"

scenario.short_description = "Grid tool tests: the stop tool alone"
scenario.author = "grids"
scenario.version = "1"

function test_stops_alone()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	foreach (x in [0, 6, 12]) {
		assert_equal(command_x.build_road(pl, ground(x, 0), ground(x, 12), road, true, true), null, "road x = " + x)
	}
	foreach (y in [0, 3, 6, 9, 12]) {
		assert_equal(command_x.build_road(pl, ground(0, y), ground(12, y), road, true, true), null, "road y = " + y)
	}
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	assert_equal(stop_at(1, 1, "stops alone"), null, "result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "stations")
}

function start()
{
	// in 1/100 credits: enough for the stops
	pl.book_cash(100000000)
	run_tests([test_stops_alone])
}
