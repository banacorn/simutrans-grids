// Tests blocks that are turned by 90 degrees, with Shift. The map is the flat one of
// neighbours_1930. The blocks that the tests build stay, so every test uses blocks of
// its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: turned blocks"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

// The land of test_uneven_stops in tests/slopes, with x and y swapped.
function test_turned_block()
{
	raise(3, 3, 1)
	raise(3, 4, 1)
	raise(3, 5, 1)
	raise(3, 6, 2)
	assert_equal(work(pl, ground(1, 1), shift_pressed), null, "turned, result")

	local land = array(13, flat)
	land[2] = "0.0.0.0s0.0.0.0.0.0.0.0.0."
	land[3] = "0.0.0.1.0.0.0.0.0.0.0.0.0."
	land[4] = land[3]
	land[5] = land[3]
	land[6] = "0.0.0e1.0w0.0.0.0.0.0.0.0."
	land[7] = "0.0.0.0n0.0.0.0.0.0.0.0.0."
	assert_block(0, 0, land, "turned", true)
}

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_turned_block])
}
