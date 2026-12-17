// Tests neighbouring blocks on a flat 40x40 map in 1930, when only the bus stops
// of 1845 are available. make_map.py made the map.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: neighbouring blocks in 1930"
scenario.author = "grids"
scenario.version = "1"

// The roads of 2x2 blocks: the rows from 1 to 24 repeat every 3 tiles.
function neighbour_roads()
{
	local rest = "..............." // the 15 tiles to the right of the blocks
	local rows = ["6AAAAAEAAAAAEAAAAAEAAAAAC" + rest]
	for (local y = 1; y < 24; y++) {
		rows.append((y % 3 == 0 ? "7AAAAAFAAAAAFAAAAAFAAAAAD" : "5.....5.....5.....5.....5") + rest)
	}
	rows.append("3AAAAABAAAAABAAAAABAAAAA9" + rest)
	while (rows.len() < 40) {
		rows.append("........................................")
	}
	return rows
}

function test_neighbours()
{
	foreach (tool in ["grid_medium_mail", "grid_medium_pax", "grid_small_mail", "grid_small_pax"]) {
		load_tool(tool)
		// (12,12) is the corner that all four blocks share. It belongs to the
		// block to the right and below.
		foreach (pos in [[1, 1], [13, 1], [1, 13], [12, 12]]) {
			assert_equal(work(pl, ground(pos[0], pos[1])), null, tool + ", result")
		}
		assert_roads(neighbour_roads(), tool)

		assert_equal(buildings(), "", tool + ", buildings")
		remove_blocks(2, 2)
	}
}

function start()
{
	run_tests([test_neighbours])
}
