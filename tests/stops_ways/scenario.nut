// Tests the stop tool on blocks with elevated ways over them, which leave little room for its raised pieces. The
// map is the flat one of neighbours_1930, and every test uses a block of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops below elevated ways"
scenario.author = "grids"
scenario.version = "1"

// Build the roads of the block at (left,top), and a track across them on row y from x = first to x = last, with
// signals between the level crossings, so no platform can stand on it. Then build elevated ways, each as [x, x, y].
// There is no signal on x = bare.
function build_covered_track(left, top, first, last, y, ways, bare = null)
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
		if (x % 6 == 0 || x == bare) continue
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

// Pieces of a chain compete for the tiles beside them, so the tool plans twice. The game pauses the script in
// the first plan, and nothing changes in the pause. So the tool builds what it planned.
function test_pause()
{
	build_covered_track(24, 24, 1, 11, 5, [[2, 7, 5], [7, 12, 6], [5, 7, 4], [8, 12, 6], [9, 12, 5]])
	local join = join_stops
	local joins = 0
	join_stops = function(block, goals) {
		if (joins++ == 0) {
			// the game only adds operations if fewer than 40000 are left
			while (get_ops_remaining() >= 40000) {
			}
			sleep()
		}
		return join(block, goals)
	}
	local result = stop_click(25, 25, "pause")
	join_stops = join
	assert_equal(result, null, "pause, result")
	assert_equal(block_stations(24, 24), " (27,27)(33,27)(27,33)(33,33)", "pause, stations")
	assert_equal(joins, 2, "pause, plans")
}

// The pieces on (4,4) and (5,5) both need the tile (5,4) for the other end of their ways. Only the one on (4,4) can
// also be a platform on the track, so the other one gets the way.
function test_one_end()
{
	build_covered_track(24, 0, 0, 12, 4, [[0, 3, 4], [6, 12, 4], [3, 5, 3]], 4)
	build_covered_track(24, 0, 0, 12, 5, [[0, 4, 5], [6, 12, 5], [4, 6, 6]])
	assert_equal(stop_at(25, 1, "one end"), null, "one end, result")
	assert_equal(block_stations(24, 0), " (27,3)(33,3)(27,9)(33,9)", "one end, stations")
}

// The pieces on (7,4) and (6,5) both need the tile (7,5) for the other end of their ways, and neither can stand on
// the ground. Without (7,4), no chain crosses the upper track. Without (6,5), one goes over (7,4) and (7,5).
function test_rivals()
{
	build_covered_track(0, 24, 0, 12, 4, [[0, 6, 4], [8, 12, 4], [6, 7, 3]])
	build_covered_track(0, 24, 0, 12, 5, [[0, 5, 5], [8, 12, 5], [6, 7, 6]])
	assert_equal(stop_at(1, 25, "rivals"), null, "rivals, result")
	assert_equal(block_stations(0, 24), " (3,27)(9,27)(3,33)(9,33)", "rivals, stations")
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_outer_end, test_pause, test_one_end, test_rivals])
}
