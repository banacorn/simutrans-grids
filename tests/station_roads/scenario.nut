// Tests the three tools one after another: a train station, then the roads of its block,
// which fit the direction of the station with and without Shift, and then the stops. The map
// is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: roads of a block with a train station"
scenario.author = "grids"
scenario.version = "1"

// Four blocks that share no road: { left, top, turned, keys }. turned is for the station, and
// keys are for the click with the roads tool.
blocks <- [
	{ left = 0, top = 0, turned = false, keys = 0 },
	{ left = 24, top = 0, turned = false, keys = shift_pressed },
	{ left = 0, top = 24, turned = true, keys = 0 },
	{ left = 24, top = 24, turned = true, keys = shift_pressed }
]

// The roads of the block, as block_road_row writes them.
function expected_roads(turned)
{
	if (turned) {
		local first = "6AAAAAEAAAAAC"
		local last = "3AAAAABAAAAA9"
		local plain = "5.....5.....5"
		local none = "............."
		return [first, plain, plain, last, none, none, none, none, none, first, plain, plain, last]
	}
	local rows = array(13, "5..5.....5..5")
	rows[0] = "6AAC.....6AAC"
	rows[6] = "7AAD.....7AAD"
	rows[12] = "3AA9.....3AA9"
	return rows
}

// The one station of the block, as block_stations writes it: its platforms and four stops.
function expected_station(left, top, turned)
{
	local text = " "
	for (local y = 2; y <= 10; y++) {
		for (local x = 2; x <= 10; x++) {
			local platform = turned ? y == 4 || y == 8 : x == 4 || x == 8
			local stop = (x == 3 || x == 9) && (y == 3 || y == 9)
			if (platform || stop) text += "(" + (left + x) + "," + (top + y) + ")"
		}
	}
	return text
}

function test_workflow()
{
	// a ramp on a track end of the last block, so that its track tiles are not level
	assert_equal(command_x.set_slope(player_x(1), ground(36, 29), dir.to_slope(dir.east)), null, "ramp")
	load_tool("grid_station")
	foreach (b in blocks) {
		assert_equal(work(pl, ground(b.left + 1, b.top + 1), b.turned ? shift_pressed : 0), null, "station, result")
	}

	load_tool("grid_roads")
	foreach (b in blocks) {
		local what = (b.turned ? "turned station" : "station") + (b.keys ? ", Shift" : "")
		work(pl, ground(b.left + 1, b.top + 1), ctrl_pressed | b.keys)
		local marked = {}
		foreach (marker in markers) {
			marked[marker.x + "," + marker.y] <- true
		}
		assert_equal(build_at(b.left + 1, b.top + 1, what, b.keys), null, what + ", result")
		foreach (y, row in expected_roads(b.turned)) {
			assert_equal(block_road_row(b.left, b.top, y), row, what + ", roads in row " + y)
			local preview_row = ""
			local road_tiles = ""
			for (local x = 0; x <= 12; x++) {
				preview_row += (b.left + x) + "," + (b.top + y) in marked ? "#" : "."
				road_tiles += row.slice(x, x + 1) == "." ? "." : "#"
			}
			assert_equal(preview_row, road_tiles, what + ", preview in row " + y)
		}
	}

	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	foreach (b in blocks) {
		local what = b.turned ? "stops, turned station" : "stops, station"
		assert_equal(work(pl, ground(b.left + 1, b.top + 1)), null, what + ", result")
		assert_equal(block_stations(b.left, b.top), expected_station(b.left, b.top, b.turned), what)
	}
}

// The blocks of test_workflow have their stops, and then the next blocks get tracks. A click with
// the station tool adds the pre-signal that was left out, and nothing else. entries holds the track
// of a next block, from the track end of the station, and where trains go from there.
function test_missing_pre_signals()
{
	load_tool("grid_station")
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	local entries = [
		{ x = 7, y = 12, to_x = 7, to_y = 15, dirs = dir.north },
		{ x = 31, y = 12, to_x = 31, to_y = 15, dirs = dir.north },
		{ x = 12, y = 29, to_x = 15, to_y = 29, dirs = dir.west },
		{ x = 24, y = 31, to_x = 21, to_y = 31, dirs = dir.east }
	]
	foreach (n, b in blocks) {
		local entry = entries[n]
		local what = "pre-signal at " + entry.x + "," + entry.y
		local keys = b.turned ? shift_pressed : 0
		local tile = ground(entry.x, entry.y)
		assert_equal(command_x.build_way(pl, tile, ground(entry.to_x, entry.to_y), rail, true), null, what + ", track")
		local before = map_state()
		assert_equal(work(pl, ground(b.left + 1, b.top + 1), keys), null, what + ", result")
		local signal = tile.find_object(mo_signal)
		assert_equal(signal != null ? signal.get_desc().get_name() : null, "ng_presignal", what)
		assert_equal(tile.get_way_dirs_masked(wt_rail), entry.dirs, what + ", directions")
		local i = entry.y * world.get_size().x + entry.x
		before[i] = map_state()[i]
		assert_equal(map_changes(before, map_state()), "", what + ", other changes")
		assert_second_click(b.left + 1, b.top + 1, keys, what)
	}
}

// Bus stops on streets with tram tracks, on all platform places of a station that is not
// turned, are no train station.
function test_tram_street()
{
	load_tool("grid_roads")
	local road = way_desc_x.get_default_way_desc(wt_road)
	local tram = way_desc_x.get_available_ways(wt_rail, st_tram)[0]
	foreach (x in [16, 20]) {
		assert_equal(command_x.build_road(pl, ground(x, 13), ground(x, 23), road, true, true), null, "street")
		assert_equal(command_x.build_way(pl, ground(x, 13), ground(x, 23), tram, true), null, "tram tracks")
		for (local y = 14; y <= 22; y++) {
			assert_equal(command_x.build_station(pl, ground(x, y), building_desc_x("road_busstop1845medium_post")), null, "stop")
		}
	}
	assert_equal(build_at(13, 13, "tram street"), null, "tram street, result")
	local rows = array(13, "5...5.5.5...5")
	rows[0] = "6AAAAAEAAAAAC"
	rows[1] = "5...4.5.4...5"
	rows[11] = "5...1.5.1...5"
	rows[12] = "3AAAAABAAAAA9"
	foreach (y, row in rows) {
		assert_equal(block_road_row(12, 12, y), row, "tram street, roads in row " + y)
	}
}

// The last platform of a station comes while the tool waits for operations, as if another
// player built it then. The roads fit the station all the same.
function test_station_during_pause()
{
	load_tool("grid_roads")
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	local platform = building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)[0]
	foreach (x in [16, 20]) {
		assert_equal(command_x.build_way(pl, ground(x, 2), ground(x, 10), rail, true), null, "track")
		for (local y = 2; y <= 10; y++) {
			if (x == 20 && y == 10) break
			assert_equal(command_x.build_station(pl, ground(x, y), platform), null, "platform")
		}
	}
	local has = has_operations
	local wait = wait_for_operations
	has_operations = @(plan) false
	wait_for_operations = function() {
		has_operations = has
		wait_for_operations = wait
		assert_equal(command_x.build_station(pl, ground(20, 10), platform), null, "last platform")
		wait()
	}
	assert_equal(build_at(13, 1, "pause", 0, false), null, "pause, result")
	assert_equal(ground(20, 10).get_halt() != null, true, "pause, last platform")
	local rows = array(13, "5..5..5..5..5")
	rows[0] = "6AAEAAEAAEAAC"
	rows[6] = "7AAD..5..7AAD"
	rows[12] = "3AABAABAABAA9"
	foreach (y, row in rows) {
		assert_equal(block_road_row(12, 0, y), row, "pause, roads in row " + y)
	}
}

function start()
{
	// in 1/100 credits: enough for everything
	pl.book_cash(100000000000)
	run_tests([test_workflow, test_missing_pre_signals, test_tram_street, test_station_during_pause])
}
