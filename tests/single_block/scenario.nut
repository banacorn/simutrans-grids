// Tests the grid tools one block at a time, on an empty, flat 16x16 map where
// only the block at (0,0) fits. Every bus stop is available on it.

include("../helpers")

map.file = "empty-16x16.sve"

scenario.short_description = "Grid tool tests: single block"
scenario.author = "grids"
scenario.version = "1"

block_roads <- [
	"6AAAAAEAAAAAC...",
	"5.....5.....5...",
	"5.....5.....5...",
	"7AAAAAFAAAAAD...",
	"5.....5.....5...",
	"5.....5.....5...",
	"7AAAAAFAAAAAD...",
	"5.....5.....5...",
	"5.....5.....5...",
	"7AAAAAFAAAAAD...",
	"5.....5.....5...",
	"5.....5.....5...",
	"3AAAAABAAAAA9...",
	"................",
	"................",
	"................"
]

function test_roads()
{
	load_tool("grid_medium_mail")
	assert_equal(work(pl, ground(7, 5)), null, "result")
	assert_roads(block_roads, "one block")
	remove_blocks(1, 1)
}

// For each tool, the four stops are one station, and the temporary stops are gone.
function test_stops()
{
	local tools = [
		{ name = "grid_medium_mail", stop = "road_busstop2001medium_post", mail = true },
		{ name = "grid_medium_pax", stop = "road_busstop2001medium", mail = false },
		{ name = "grid_small_mail", stop = "road_busstop2001small_post", mail = true },
		{ name = "grid_small_pax", stop = "road_busstop2001small", mail = false }
	]
	foreach (tool in tools) {
		load_tool(tool.name)
		assert_equal(work(pl, ground(7, 5)), null, tool.name + ", result")
		local stop = " " + tool.stop + " "
		assert_equal(buildings(), "(3,3)" + stop + "(9,3)" + stop + "(3,9)" + stop + "(9,9)" + stop, tool.name + ", buildings")
		assert_equal(station_tiles(3, 3), "(3,3)(9,3)(3,9)(9,9)", tool.name + ", station tiles")
		assert_equal(halt_x.get_halt(ground(3, 3), pl).accepts_good(good_desc_x.mail), tool.mail, tool.name + ", accepts mail")
		assert_roads(block_roads, tool.name)
		remove_blocks(1, 1)
	}
}

// The roads that neighbouring blocks share are already there.
function test_shared_roads()
{
	load_tool("grid_medium_mail")
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(12, 0), ground(12, 12), road, true, true), null, "shared road x = 12")
	assert_equal(command_x.build_road(pl, ground(0, 12), ground(12, 12), road, true, true), null, "shared road y = 12")
	assert_equal(work(pl, ground(0, 0)), null, "result")
	assert_roads(block_roads, "block next to others")
	remove_blocks(1, 1)
}

function test_block_off_the_map()
{
	load_tool("grid_medium_mail")
	assert_equal(work(pl, ground(13, 13)), "The grid block does not fit on the map", "result")
	assert_no_roads("block off the map")
}

function start()
{
	run_tests([test_roads, test_stops, test_shared_roads, test_block_off_the_map])
}
