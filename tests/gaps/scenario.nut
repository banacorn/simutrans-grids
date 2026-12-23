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
	local price = preview(1, 1)
	local money = pl.get_current_net_wealth()
	assert_equal(build_at(1, 1, "outer edge"), null, "outer edge, result")
	assert_equal(price, "null: Grid block: about 81 credits (6,6)", "outer edge, preview")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 81, "outer edge, cost")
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
		"7AAAAAFAAAAA9",
		"5.....5......",
		"5.....5......",
		"3AAAAA9......"
	], "outer edge")

	assert_equal(build_at(1, 13, "block below"), null, "block below, result")
	assert_equal(block_road_row(0, 12, 0), "6AAAAAC......", "block below, roads in row 0")
}

// The edge between (18,0) and (18,3) is left out, and (18,3) is above the land.
function test_inner_edge()
{
	build_rail(17, 1, 19, 1)
	raise(18, 3, 2)
	assert_equal(build_at(13, 1, "inner edge"), null, "inner edge, result")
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
	land[3] = "0.0.0.0.0e1e2.1w0w0.0.0.0."
	land[4] = "0.0.0.0.0.0.1n0.0.0.0.0.0."
	land[5] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
	foreach (y, row in land) {
		assert_equal(land_row(12, y), row, "inner edge, land in row " + y)
	}
}

// Without the edge between (6,12) and (12,12), a limit on the height of (6,12) reaches
// (12,12) only through (6,9), (9,9) and (12,9), with 2 ramps to each.
function test_limits()
{
	prepare_grid()
	// A road leaves the block at (12,12), so the road to it stays.
	assert_equal(leave_gaps({ [tile_key(9, 12)] = "blocked" }, { [tile_key(12, 12)] = true }), null, "limits, gap")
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

// The edge between (24,3) and (30,3) is the only way to the place for a stop on it. Another
// station is next to it.
function test_stop_edge()
{
	build_rail(25, 2, 25, 4)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(27, 2), ground(28, 2), road, true, true), null, "build road")
	local stop = building_desc_x("road_busstop1845medium")
	assert_equal(command_x.build_station(pl, ground(28, 2), stop), null, "build the other station")
	assert_equal(build_at(25, 1, "stop edge"), null, "stop edge, result")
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
}

// The junction (18,18) is blocked, so the four edges that meet there are left out.
function test_junction()
{
	build_rail(17, 18, 19, 18)
	assert_equal(build_at(13, 13, "junction"), null, "junction, result")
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
}

// The edge between (27,18) and (30,18) is left out of a turned block, and not paid for.
function test_turned_block()
{
	build_rail(28, 17, 28, 19)
	local money = pl.get_current_net_wealth()
	assert_equal(build_at(25, 13, "turned", shift_pressed), null, "turned, result")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 62, "turned, cost")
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
	assert_equal(build_at(1, 25, "lake"), null, "lake, result")
	local roads = array(13, "5...........5")
	roads[0] = "6AAAAAAAAAAAC"
	roads[12] = "3AAAAAAAAAAA9"
	assert_block_roads(0, 24, roads, "lake")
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
	assert_equal(build_at(13, 25, "bridge"), null, "bridge, result")
	assert_equal(block_road_row(12, 24, 3), "7AAAAABAAAAAD", "bridge, roads in row 3")
	assert_equal(block_road_row(12, 24, 5), "5...........5", "bridge, roads in row 5")
	assert_equal(block_road_row(12, 24, 6), "7AAAAAEAAAAAD", "bridge, roads in row 6")
}

// Without any edge, there is nothing to build.
function test_nothing_left()
{
	// 4 railways are in the way of every road from north to south
	foreach (y in [1, 4, 7, 10]) {
		build_rail(0, y, 12, y)
	}
	assert_refused(0, 0, null, "only dead ends left")
	foreach (y in [1, 4, 7, 10]) {
		local err = command_x(tool_remove_way).work(pl, ground(0, y), ground(12, y), "" + wt_rail)
		assert_equal(err, null, "remove rail")
	}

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
	assert_equal(build_at(25, 25, "town hall"), null, "town hall, result")
	assert_equal(ground(30, 30).find_object(mo_building).get_desc().get_name(), "tow_fw_01", "town hall after")
	assert_equal(block_road_row(24, 24, 3), "7AAAAABAAAAAD", "town hall, roads in row 3")
	assert_equal(block_road_row(24, 24, 6), "5...........5", "town hall, roads in row 6")
	assert_equal(block_road_row(24, 24, 9), "7AAAAAEAAAAAD", "town hall, roads in row 9")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_nothing_left, test_outer_edge, test_inner_edge, test_limits, test_stop_edge, test_junction,
		test_turned_block, test_lake, test_bridge, test_town_hall])
}
