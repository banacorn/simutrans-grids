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

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_outer_edge, test_inner_edge, test_limits])
}
