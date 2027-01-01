// Tests the stop tool on blocks with elevated ways over them, which leave little room for its raised pieces. The
// map is the flat one of neighbours_1930, and every test uses a block of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops below elevated ways"
scenario.author = "grids"
scenario.version = "1"

// Build the roads of the block at (left,top), and a track across them on row y from x = first to x = last, with
// signals between the level crossings, so no platform can stand on it. Then build elevated ways, each as [x, x, y].
function build_covered_track(left, top, first, last, y, ways)
{
	// the slowest one, because a faster one cannot cross a road
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat).reduce(@(a, b) b.get_topspeed() < a.get_topspeed() ? b : a)
	local signal = sign_desc_x.get_available_signs(wt_rail).filter(@(i, desc) desc.is_signal())[0]
	local way = way_desc_x.get_available_ways(wt_narrowgauge, st_elevated)[0]
	load_tool("grid_roads")
	assert_equal(work(pl, ground(left + 1, top + 1)), null, "roads")
	assert_equal(command_x.build_way(pl, ground(left + first, top + y), ground(left + last, top + y), rail, true), null, "track")
	for (local x = first + 1; x < last; x++) {
		// the track crosses the roads there
		if (x % 6 == 0) continue
		assert_equal(command_x.build_sign_at(pl, ground(left + x, top + y), signal), null, "signal")
	}
	foreach (run in ways) {
		assert_equal(command_x.build_way(pl, ground(left + run[0], top + run[2]), ground(left + run[1], top + run[2]), way, true), null, "elevated way")
	}
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
}

// The only way over the track has its other end over the outer road.
function test_outer_end()
{
	build_covered_track(0, 0, 0, 13, 5, [[2, 12, 5], [0, 2, 4], [0, 2, 6]])
	assert_equal(stop_at(1, 1, "outer end"), null, "outer end, result")
	assert_equal(block_stations(0, 0), " (3,3)(9,3)(3,9)(9,9)", "outer end, stations")
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_outer_end])
}
