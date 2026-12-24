// Tests the clicks that the border post tool refuses. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: refused border posts"
scenario.author = "grids"
scenario.version = "1"

function test_refusals()
{
	load_tool("grid_posts")
	assert_refused(12, 12, "Click a block of a city's grid", "no roads")
	load_tool("grid_roads")
	assert_equal(work(pl, ground(13, 13)), null, "grid block")
	load_tool("grid_posts")
	assert_refused(12, 12, "There is no town hall in this grid", "no town")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_refusals])
}
