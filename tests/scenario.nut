// Tests the grid tools in the game. scripts/test.sh starts this scenario on an
// empty, flat 16x16 map, where only the block at (0,0) fits.

map.file = "empty-16x16.sve"

scenario.short_description = "Grid tool tests"
scenario.author = "grids"
scenario.version = "1"

const MAP_SIZE = 16

pl <- player_x(0)

function assert_equal(actual, expected, what)
{
	if (actual != expected) {
		throw what + ": expected " + expected + ", got " + actual
	}
}

function ground(x, y)
{
	return square_x(x, y).get_ground_tile()
}

// The road directions of one row of the map, as hex digits (1 = north,
// 2 = east, 4 = south, 8 = west), with "." for no road.
function road_row(y)
{
	local row = ""
	for (local x = 0; x < MAP_SIZE; x++) {
		local dirs = ground(x, y).get_way_dirs(wt_road)
		row += dirs == 0 ? "." : format("%X", dirs)
	}
	return row
}

function assert_roads(expected, what)
{
	foreach (y, row in expected) {
		assert_equal(road_row(y), row, what + ", roads in row " + y)
	}
}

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

no_roads <- array(MAP_SIZE, "................")

function remove_block()
{
	local remover = command_x(tool_remove_way)
	foreach (x in [0, 6, 12]) {
		assert_equal(remover.work(pl, ground(x, 0), ground(x, 12), "" + wt_road), null, "remove road x = " + x)
	}
	foreach (y in [0, 3, 6, 9, 12]) {
		assert_equal(remover.work(pl, ground(0, y), ground(12, y), "" + wt_road), null, "remove road y = " + y)
	}
	assert_roads(no_roads, "after removing the block")
}

function test_roads()
{
	include("grid_medium_mail")
	assert_equal(work(pl, ground(7, 5)), null, "result")
	assert_roads(block_roads, "one block")
	remove_block()
}

// The roads that neighbouring blocks share are already there.
function test_shared_roads()
{
	include("grid_medium_mail")
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(12, 0), ground(12, 12), road, true, true), null, "shared road x = 12")
	assert_equal(command_x.build_road(pl, ground(0, 12), ground(12, 12), road, true, true), null, "shared road y = 12")
	assert_equal(work(pl, ground(0, 0)), null, "result")
	assert_roads(block_roads, "block next to others")
	remove_block()
}

function test_block_off_the_map()
{
	include("grid_medium_mail")
	assert_equal(work(pl, ground(13, 13)), "The grid block does not fit on the map", "result")
	assert_roads(no_roads, "block off the map")
}

function start()
{
	foreach (test in [test_roads, test_shared_roads, test_block_off_the_map]) {
		print("test: " + test.getinfos().name)
		test()
	}
	print("All grid tests passed.")
}

function get_rule_text(pl) { return "" }
function get_goal_text(pl) { return "" }
function get_info_text(pl) { return "" }
function get_result_text(pl) { return "" }
function is_scenario_completed(pl) { return 0 }
