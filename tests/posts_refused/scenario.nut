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

// Blocks at the right and bottom edge that do not fit on the map: the tool stays silent. An
// error of the script would open a window.
function test_map_edge()
{
	foreach (block in [[36, 0], [36, 36]]) {
		foreach (keys in [0, ctrl_pressed]) {
			local error = null
			try {
				work(pl, ground(block[0] + 1, block[1] + 1), keys)
			}
			catch (e) {
				error = e
			}
			assert_equal(error, null, "map edge, error at (" + block[0] + "," + block[1] + ") with keys " + keys)
		}
		assert_refused(block[0], block[1], null, "map edge at (" + block[0] + "," + block[1] + ")")
	}
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_refusals, test_map_edge])
}
