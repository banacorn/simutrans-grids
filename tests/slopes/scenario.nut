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

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough to shape the land for every test
	pl.book_cash(100000000000)
	run_tests([test_uneven_roads, test_uneven_stops])
}
