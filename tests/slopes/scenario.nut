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

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough to shape the land for every test
	pl.book_cash(100000000000)
	run_tests([test_uneven_roads])
}
