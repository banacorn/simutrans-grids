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
	local tools = [
		{ name = "grid_medium_mail", stop = "road_busstop1845medium_post" },
		{ name = "grid_medium_pax", stop = "road_busstop1845medium" },
		{ name = "grid_small_mail", stop = "road_busstop1845small_post" },
		{ name = "grid_small_pax", stop = "road_busstop1845small" }
	]
	local stops = [
		"(3,3)", "(9,3)", "(15,3)", "(21,3)",
		"(3,9)", "(9,9)", "(15,9)", "(21,9)",
		"(3,15)", "(9,15)", "(15,15)", "(21,15)",
		"(3,21)", "(9,21)", "(15,21)", "(21,21)"
	]
	foreach (tool in tools) {
		load_tool(tool.name)
		// (12,12) is the corner that all four blocks share. It belongs to the
		// block to the right and below.
		foreach (pos in [[1, 1], [13, 1], [1, 13], [12, 12]]) {
			assert_equal(work(pl, ground(pos[0], pos[1])), null, tool.name + ", result")
		}
		assert_roads(neighbour_roads(), tool.name)

		local expected = ""
		foreach (pos in stops) {
			expected += pos + " " + tool.stop + " "
		}
		assert_equal(buildings(), expected, tool.name + ", buildings")

		assert_equal(station_tiles(3, 3), "(3,3)(9,3)(3,9)(9,9)", tool.name + ", first station")
		assert_equal(station_tiles(15, 3), "(15,3)(21,3)(15,9)(21,9)", tool.name + ", second station")
		assert_equal(station_tiles(3, 15), "(3,15)(9,15)(3,21)(9,21)", tool.name + ", third station")
		assert_equal(station_tiles(15, 15), "(15,15)(21,15)(15,21)(21,21)", tool.name + ", fourth station")
		remove_blocks(2, 2)
	}
}

function start()
{
	run_tests([test_neighbours])
}
