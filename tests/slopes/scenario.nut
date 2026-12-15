// Tests the grid tools on uneven land. The map is the flat one of neighbours_1930,
// and each test first raises or lowers some tiles. The blocks that the tests build
// stay, so every test uses blocks of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: slopes"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

function build_road(x1, y1, x2, y2)
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(x1, y1), ground(x2, y2), road, true, true), null, "build road")
}

// Only roads at the left edge of the block need ramps.
function test_uneven_roads()
{
	raise(12, 15, 1)
	raise(13, 15, 1)
	assert_equal(work(pl, ground(13, 13)), null, "uneven roads, result")

	local land = array(13, flat)
	land[2] = "0s0.0.0.0.0.0.0.0.0.0.0.0."
	land[3] = "1.1.0w0.0.0.0.0.0.0.0.0.0."
	land[4] = "0n0.0.0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 12, land, "uneven roads")
}

// The junction (30,15) is one level above the stop (33,15), so there are ramps
// where the temporary stops go.
function test_uneven_stops()
{
	raise(27, 15, 1)
	raise(28, 15, 1)
	raise(29, 15, 1)
	raise(30, 15, 2)
	assert_equal(work(pl, ground(25, 13)), null, "uneven stops, result")

	local land = array(13, flat)
	land[2] = "0.0.0.0.0.0.0s0.0.0.0.0.0."
	land[3] = "0.0.0e1.1.1.1.0w0.0.0.0.0."
	land[4] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
	assert_block(24, 12, land, "uneven stops")
}

// The game does not reshape the edge of the map or a tile with a road.
function test_fixed_tiles()
{
	// 3 levels above the road that it shares with the block of test_uneven_roads
	for (local y = 25; y <= 36; y++) {
		for (local x = 12; x <= 24; x++) {
			raise(x, y, 3)
		}
	}
	assert_equal(work(pl, ground(13, 25)), null, "shared road, result")
	local land = array(13, "3.3.3.3.3.3.3.3.3.3.3.3.3.")
	land[0] = flat
	land[1] = "0s3.3.3.3.3.0s3.3.3.3.3.0s"
	land[2] = "1s3.3.3.3.3.1s3.3.3.3.3.1s"
	land[3] = "2.2e3.3.3.2w2.2e3.3.3.2w2."
	land[4] = "2s3.3.3.3.3.2s3.3.3.3.3.2s"
	assert_block(12, 24, land, "shared road")

	raise(1, 3, 4)
	raise(2, 3, 4)
	raise(3, 3, 4)
	assert_equal(work(pl, ground(1, 1)), null, "map edge, result")
	land = array(13, flat)
	land[3] = "0.0e1.1.0w0.0.0.0.0.0.0.0."
	assert_block(0, 0, land, "map edge")

	// The road is 2 ramps away from the corner at the map edge.
	raise(23, 3, 3)
	raise(24, 3, 3)
	build_road(23, 3, 24, 3)
	assert_refused(24, 0, "The edges of the grid block are too far apart in height", "high road")

	local err = command_x.set_slope(player_x(1), ground(18, 3), dir.to_slope(dir.east))
	assert_equal(err, null, "slope of the junction")
	raise(19, 3, 1)
	build_road(17, 3, 19, 3)
	assert_refused(12, 0, "A road or the map edge does not fit the grid block", "sloped junction")
}

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough to shape the land for every test
	pl.book_cash(100000000000)
	run_tests([test_uneven_roads, test_uneven_stops, test_fixed_tiles])
}
