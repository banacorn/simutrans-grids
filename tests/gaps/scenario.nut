// Tests blocks with something in the way of a road: the tool leaves out the whole edge
// between two junctions. The map is the flat one of neighbours_1930. The blocks that
// the tests build stay, so every test uses blocks of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: gaps"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

// A railway is in the way of a road that does not cross it yet.
function build_rail(x1, y1, x2, y2)
{
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	assert_equal(command_x.build_way(pl, ground(x1, y1), ground(x2, y2), rail, true), null, "build rail")
}

// The roads of the block at (left,top), as block_road_row writes them.
function assert_block_roads(left, top, roads, what)
{
	assert_equal(roads.len(), 13, what + ", expected rows")
	foreach (y, row in roads) {
		assert_equal(block_road_row(left, top, y), row, what + ", roads in row " + y)
	}
}

// A railway is in the way of the road between (6,12) and (12,12), which two blocks share.
function test_outer_edge()
{
	build_rail(9, 11, 9, 13)
	assert_equal(preview(1, 1), "null: Grid block: about 30,084 credits (6,6)", "outer edge, preview")
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(1, 1)), null, "outer edge, result")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 30084, "outer edge, cost")
	assert_block_roads(0, 0, [
		"6AAAAAEAAAAAC",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"3AAAAA9.....1"
	], "outer edge")
	assert_equal(station_tiles(3, 3), "(3,3)(9,3)(3,9)(9,9)", "outer edge, station tiles")

	assert_equal(work(pl, ground(1, 13)), null, "block below, result")
	assert_equal(block_road_row(0, 12, 0), "6AAAAAC.....4", "block below, roads in row 0")
	assert_equal(station_tiles(3, 15), "(3,15)(9,15)(3,21)(9,21)", "block below, station tiles")
}

// The edge between (18,0) and (18,3) is left out, and the one below it is a step first,
// because (18,3) is above the land.
function test_inner_edge()
{
	build_rail(17, 1, 19, 1)
	raise(18, 3, 2)
	assert_equal(work(pl, ground(13, 1)), null, "inner edge, result")
	assert_block_roads(12, 0, [
		"6AAAAAAAAAAAC",
		"5...........5",
		"5...........5",
		"7AAAAAEAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"3AAAAABAAAAA9"
	], "inner edge")
	local land = array(13, flat)
	land[3] = "0.0.0.0.0.0e1.0w0.0.0.0.0."
	land[4] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
	foreach (y, row in land) {
		assert_equal(land_row(12, y), row, "inner edge, land in row " + y)
	}
	assert_equal(station_tiles(15, 3), "(15,3)(21,3)(15,9)(21,9)", "inner edge, station tiles")
}

// All stations of the block at (left,top), each as station_tiles writes it.
function block_stations(left, top)
{
	local stations = []
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			if (ground(x, y).find_object(mo_building) != null && halt_x.get_halt(ground(x, y), pl) != null) {
				local tiles = station_tiles(x, y)
				if (stations.find(tiles) == null) stations.append(tiles)
			}
		}
	}
	return stations.reduce(@(list, tiles) list + " " + tiles, "")
}

// Without the edge between (6,12) and (12,12), a limit on the height of (6,12) reaches
// (12,12) only through (6,9), (9,9) and (12,9), with 2 ramps to each.
function test_limits()
{
	prepare_grid()
	assert_equal(leave_gaps({ [tile_key(9, 12)] = "blocked" }), null, "limits, gap")
	local from = null
	local to = null
	foreach (i, point in grid_points) {
		if (point.key == tile_key(6, 12)) from = i
		if (point.key == tile_key(12, 12)) to = i
	}
	local high = array(grid_points.len(), 1000)
	high[from] = 0
	limit_ramps(high, array(grid_points.len(), -1000))
	assert_equal(high[to], 8, "limits, height of (12,12)")
}

// The edge between (24,3) and (30,3) has a stop. The other three still join. Another
// station touches only the tiles that would have the missing stops.
function test_stop_edge()
{
	build_rail(25, 2, 25, 4)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(27, 2), ground(28, 2), road, true, true), null, "build road")
	local stop = building_desc_x("road_busstop1845medium")
	assert_equal(command_x.build_station(pl, ground(28, 2), stop), null, "build the other station")
	assert_equal(work(pl, ground(25, 1)), null, "stop edge, result")
	assert_block_roads(24, 0, [
		"6AAAAAEAAAAAC",
		"5.....5.....5",
		"5..28.5.....5",
		"5.....7AAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAAFAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"3AAAAABAAAAA9"
	], "stop edge")
	assert_equal(block_stations(24, 0), " (28,2) (33,3)(27,9)(33,9)", "stop edge, stations")
}

// The junction (18,18) is blocked, so the four edges that meet there are left out, and
// nothing joins the stops.
function test_junction()
{
	build_rail(17, 18, 19, 18)
	assert_equal(work(pl, ground(13, 13)), null, "junction, result")
	assert_block_roads(12, 12, [
		"6AAAAAEAAAAAC",
		"5.....5.....5",
		"5.....5.....5",
		"7AAAAABAAAAAD",
		"5...........5",
		"5...........5",
		"5...........5",
		"5...........5",
		"5...........5",
		"7AAAAAEAAAAAD",
		"5.....5.....5",
		"5.....5.....5",
		"3AAAAABAAAAA9"
	], "junction")
	assert_equal(block_stations(12, 12), " (15,15) (21,15) (15,21) (21,21)", "junction, stations")
}

// The edge between (27,18) and (30,18) would join the two stops on the left. The tool
// builds no temporary stops that join nothing, so the price has only those on the right.
function test_turned_block()
{
	build_rail(28, 17, 28, 19)
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(25, 13), shift_pressed), null, "turned, result")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 14062, "turned, cost")
	assert_block_roads(24, 12, [
		"6AAEAAEAAEAAC",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"7AAD..7AAFAAD",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"5..5..5..5..5",
		"3AABAABAABAA9"
	], "turned")
	assert_equal(block_stations(24, 12), " (27,15) (33,15)(33,21) (27,21)", "turned, stations")
}

// The water covers the inner roads, so only the outer ones are built.
function test_lake()
{
	// 4 levels down, then 2 more inside the rim, down to the water
	for (local i = 0; i < 6; i++) {
		local rim = i < 4 ? 0 : 1
		for (local y = 26 + rim; y <= 34 - rim; y++) {
			for (local x = 2 + rim; x <= 10 - rim; x++) {
				local err = command_x.set_slope(player_x(1), ground(x, y), slope.all_down_slope)
				assert_equal(err, null, "lower (" + x + "," + y + ")")
			}
		}
	}
	assert_equal(ground(6, 30).is_water(), true, "lake")
	assert_equal(work(pl, ground(1, 25)), null, "lake, result")
	local roads = array(13, "5...........5")
	roads[0] = "6AAAAAAAAAAAC"
	roads[12] = "3AAAAAAAAAAA9"
	assert_block_roads(0, 24, roads, "lake")
	assert_equal(block_stations(0, 24), "", "lake, stations")
}

// A bridge is one level above (18,28).
function test_bridge()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	raise(18, 27, 1)
	foreach (x in [16, 19]) {
		assert_equal(command_x.build_road(pl, ground(x, 28), ground(x + 1, 28), road, true, true), null, "build road")
	}
	local bridge = bridge_desc_x.get_available_bridges(wt_road)[0]
	assert_equal(command_x.build_bridge(pl, ground(17, 28), ground(19, 28), bridge), null, "build the bridge")
	assert_equal(square_x(18, 28).get_tile_at_height(1).is_bridge(), true, "the bridge is there")
	assert_equal(work(pl, ground(13, 25)), null, "bridge, result")
	assert_equal(block_road_row(12, 24, 3), "7AAAAABAAAAAD", "bridge, roads in row 3")
	assert_equal(block_road_row(12, 24, 5), "5...........5", "bridge, roads in row 5")
	assert_equal(block_road_row(12, 24, 6), "7AAAAAEAAAAAD", "bridge, roads in row 6")
	assert_equal(block_stations(12, 24), " (15,27) (21,27) (15,33)(21,33)", "bridge, stations")
}

// Without any edge, there is nothing to build.
function test_nothing_left()
{
	prepare_grid()
	local blocked = {}
	foreach (key in grid_road_keys) {
		blocked[key] <- "blocked"
	}
	assert_equal(leave_gaps(blocked), "blocked", "nothing left")
}

// This test is the last one, because its town could grow.
function test_town_hall()
{
	assert_equal(command_x(tool_add_city).work(player_x(1), ground(30, 30)), null, "town")
	assert_equal(ground(30, 30).find_object(mo_building).get_desc().get_name(), "tow_fw_01", "town hall")
	assert_equal(work(pl, ground(25, 25)), null, "town hall, result")
	assert_equal(ground(30, 30).find_object(mo_building).get_desc().get_name(), "tow_fw_01", "town hall after")
	assert_equal(block_road_row(24, 24, 3), "7AAAAABAAAAAD", "town hall, roads in row 3")
	assert_equal(block_road_row(24, 24, 6), "5...........5", "town hall, roads in row 6")
	assert_equal(block_road_row(24, 24, 9), "7AAAAAEAAAAAD", "town hall, roads in row 9")
	assert_equal(block_stations(24, 24), " (27,27) (33,27) (27,33) (33,33)", "town hall, stations")
}

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_outer_edge, test_inner_edge, test_limits, test_stop_edge, test_junction,
		test_turned_block, test_lake, test_bridge, test_nothing_left, test_town_hall])
}
