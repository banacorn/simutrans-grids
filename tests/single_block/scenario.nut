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
	load_tool("grid_roads")
	assert_equal(build_at(7, 5, "block"), null, "result")
	assert_roads(block_roads, "one block")
	remove_blocks(1, 1)
}

// The tool builds no stops.
function test_no_stops()
{
	load_tool("grid_roads")
	assert_equal(build_at(7, 5, "no stops"), null, "no stops, result")
	assert_equal(buildings(), "", "no stops, buildings")
	assert_roads(block_roads, "no stops")
	remove_blocks(1, 1)
}

// The roads that neighbouring blocks share are already there.
function test_shared_roads()
{
	load_tool("grid_roads")
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(12, 0), ground(12, 12), road, true, true), null, "shared road x = 12")
	assert_equal(command_x.build_road(pl, ground(0, 12), ground(12, 12), road, true, true), null, "shared road y = 12")
	assert_equal(build_at(0, 0, "block"), null, "result")
	assert_roads(block_roads, "block next to others")
	remove_blocks(1, 1)
}

function test_block_off_the_map()
{
	load_tool("grid_roads")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(13, 13)), "The grid block does not fit on the map", "result")
	assert_map_unchanged(before, money, "block off the map")
}

function start()
{
	run_tests([test_roads, test_no_stops, test_shared_roads, test_block_off_the_map])
}
