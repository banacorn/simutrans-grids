// Tests that the stop tool joins the stops on both sides of a track into one station. The map is the
// flat one of tests/stops, and every test uses blocks of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops beside tracks"
scenario.author = "grids"
scenario.version = "1"

// Lay tracks of the player between these points of the block at (left,top), as [x, y] in block coordinates.
function build_track(left, top, points, player = pl)
{
	// the slowest one, because a faster one cannot cross a road
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat).reduce(@(a, b) b.get_topspeed() < a.get_topspeed() ? b : a)
	for (local i = 1; i < points.len(); i++) {
		local a = points[i - 1]
		local b = points[i]
		assert_equal(command_x.build_way(player, ground(left + a[0], top + a[1]), ground(left + b[0], top + b[1]), rail, true), null, "track")
	}
}

// Build the player's signals on these places of the block at (left,top), given as in build_track.
function build_signals(left, top, places)
{
	local signal = sign_desc_x.get_available_signs(wt_rail).filter(@(i, desc) desc.is_signal())[0]
	foreach (p in places) {
		assert_equal(command_x.build_sign_at(pl, ground(left + p[0], top + p[1]), signal), null, "signal")
	}
}

// Build the roads of the block at (left,top), and then its stops. The preview shows what the click costs,
// and raised is put in the place of pick_elevated.
// Returns what the click costs in credits.
function add_stops(left, top, keys, stations, what, raised = null)
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(left + 1, top + 1), keys), null, what + ", roads")
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	if (raised != null) ::pick_elevated <- raised
	local price = preview(left + 1, top + 1)
	local money = pl.get_current_net_wealth()
	assert_equal(stop_at(left + 1, top + 1, what), null, what + ", result")
	assert_equal(block_stations(left, top), stations, what + ", stations")
	local paid = (money - pl.get_current_net_wealth()) / 100
	assert_equal(price, "null: Stops: about " + credits_text(100 * paid) + " (" + (left + 6) + "," + (top + 6) + ")", what + ", preview")
	return paid
}

// Elevated platforms stand over the track of another company, here with labels on it, and over the signals on the
// player's own track. They cost less than a building on land.
function test_company_track()
{
	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	build_track(0, 0, [[0, 7], [12, 7]], player_x(2))
	for (local x = 0; x <= 12; x++) {
		assert_equal(label_x.create(ground(x, 7), player_x(2), "label"), null, "label")
	}
	build_track(0, 0, [[0, 5], [12, 5]])
	build_signals(0, 0, [[1, 5], [2, 5], [3, 5], [4, 5], [5, 5], [6, 5], [7, 5]])
	assert_equal(add_stops(0, 0, 0, " (3,3)(9,3)(3,9)(9,9)", "company track"), 15680, "company track, credits")
}

function test_two_tracks()
{
	build_track(24, 0, [[0, 5], [12, 5]])
	build_track(24, 0, [[0, 7], [12, 7]])
	add_stops(24, 0, 0, " (27,3)(33,3)(27,9)(33,9)", "two tracks")
}

// The tracks run from north to south, beside turned roads.
function test_turned()
{
	build_track(0, 24, [[5, 0], [5, 12]])
	build_track(0, 24, [[7, 0], [7, 12]])
	add_stops(0, 24, shift_pressed, " (3,27)(9,27)(3,33)(9,33)", "turned")
}

// A track with bends and straight pieces. An overhead wire is not in the way of a platform, but a signal
// is: the tool that removes the platform would remove it.
function test_bends()
{
	build_track(12, 12, [[0, 4], [5, 4], [5, 5], [12, 5]])
	local wire = wayobj_desc_x.get_available_wayobjs(wt_rail)[0]
	assert_equal(command_x.build_wayobj(pl, ground(12, 16), ground(24, 17), wire), null, "wire")
	build_signals(12, 12, [[2, 4], [3, 4], [4, 4], [6, 5], [7, 5], [8, 5], [9, 5], [10, 5]])
	add_stops(12, 12, 0, " (15,15)(21,15)(15,21)(21,21)", "bends")
}

// A diagonal track is all curves inside the block, so no platform can stand on it.
function test_diagonal()
{
	local points = []
	for (local i = -1; i < 13; i++) points.extend([[i, i], [i + 1, i]])
	build_track(24, 24, points)
	add_stops(24, 24, 0, " (33,27)(27,33)", "diagonal")
}

// Level crossings and signals take turns on a track, so no platform can stand on it. The track goes on
// into the next blocks, which other tests built before.
function test_crossings()
{
	build_track(12, 0, [[-1, 4], [13, 4]])
	local road = way_desc_x.get_default_way_desc(wt_road)
	foreach (x in [0, 2, 4, 6, 8, 10, 12]) {
		// the tracks of the next blocks end below the first and the last crossing
		local other = x % 12 == 0 ? 3 : 5
		assert_equal(command_x.build_road(pl, ground(12 + x, 4), ground(12 + x, other), road, true, true), null, "crossing")
	}
	build_signals(12, 0, [[1, 4], [3, 4], [5, 4], [7, 4], [9, 4], [11, 4]])
	add_stops(12, 0, 0, " (15,3)(21,3)(15,9)(21,9)", "crossings")
}

// Two tracks full of signals, with elevated ways over most of their tiles. The way over the first track
// has to end over the second one, on the tile of the next piece, which has no other end. At the edge of the
// map, the tracks cross a road. The first one joins the track of test_bends.
function test_elevated_ways()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(0, 15), ground(0, 18), road, true, true), null, "road")
	build_track(0, 12, [[0, 4], [12, 4]])
	build_track(0, 12, [[0, 5], [13, 5]])
	for (local x = 1; x <= 12; x++) build_signals(0, 12, [[x, 4], [x, 5]])
	local way = pick_elevated().way
	// each as [x, x, y]. They leave (3,4)(4,4)(9,4)(10,4) and (3,5)(9,5)(10,5) free
	foreach (run in [[0, 2, 4], [5, 8, 4], [11, 12, 4], [0, 2, 5], [4, 8, 5], [11, 12, 5]]) {
		assert_equal(command_x.build_way(pl, ground(run[0], 12 + run[2]), ground(run[1], 12 + run[2]), way, true), null, "elevated way")
	}
	add_stops(0, 12, 0, " (3,15)(9,15)(3,21)(9,21)", "elevated ways")
}

// The game pauses the script while the tool plans the block of test_under_way again, and nothing changes in the
// pause. So the tool builds what it planned, though it first tried pieces over the track.
function test_pause_under_way()
{
	load_tool("grid_stops")
	::stop_reach <- @() 2
	foreach (p in [[15, 27], [21, 27], [15, 33], [21, 33]]) {
		assert_equal(command_x(tool_remover).work(pl, ground(p[0], p[1])), null, "pause under a way, remove a stop")
	}
	local join = join_stops
	local joins = 0
	local paused = false
	join_stops = function(block, goals) {
		joins++
		if (!paused) {
			paused = true
			// the game only adds operations if fewer than 40000 are left
			while (get_ops_remaining() >= 40000) {
			}
			sleep()
		}
		return join(block, goals)
	}
	local result = work(pl, ground(13, 25))
	join_stops = join
	assert_equal(result, null, "pause under a way, result")
	assert_equal(block_stations(12, 24), " (15,27)(21,27)(15,33)(21,33)", "pause under a way, stations")
	// over the track, and then on it
	assert_equal(joins, 2, "pause under a way, plans")
}

// Years without an elevated way: the chain crosses a straight track with a platform on it.
function test_platform()
{
	build_track(24, 12, [[0, 7], [12, 7]])
	add_stops(24, 12, 0, " (27,15)(33,15)(27,21)(33,21)", "platform", @() null)
}

// An elevated way is over the whole track already, so the chain crosses it with a platform below.
function test_under_way()
{
	build_track(12, 24, [[1, 5], [11, 5]])
	local way = way_desc_x.get_available_ways(wt_narrowgauge, st_elevated)[0]
	assert_equal(command_x.build_way(pl, ground(13, 29), ground(23, 29), way, true), null, "elevated way")
	add_stops(12, 24, 0, " (15,27)(21,27)(15,33)(21,33)", "under a way")
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_company_track, test_two_tracks, test_turned, test_diagonal, test_bends, test_crossings, test_elevated_ways, test_under_way, test_pause_under_way, test_platform])
}
