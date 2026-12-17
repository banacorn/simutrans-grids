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

// The tools build no stops.
function test_no_stops()
{
	foreach (tool in ["grid_medium_mail", "grid_medium_pax", "grid_small_mail", "grid_small_pax"]) {
		load_tool(tool)
		assert_equal(work(pl, ground(7, 5)), null, tool + ", result")
		assert_equal(buildings(), "", tool + ", buildings")
		assert_roads(block_roads, tool)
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
	run_tests([test_roads, test_no_stops, test_shared_roads, test_block_off_the_map])
}
