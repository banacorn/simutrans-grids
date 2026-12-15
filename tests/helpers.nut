// Helpers for the test scenarios. scripts/test.sh copies this file next to the
// scenario folders, and each scenario includes it.
//
// The game loads a scenario's script before its map, so the map and its size
// are only used inside functions.

pl <- player_x(0)

// Include a tool's script. The game pauses a test that runs for long, but it
// cannot pause an include, which fails if the test has few operations left.
// After sleep() the test has its full number of operations again.
function load_tool(name)
{
	sleep()
	include(name)
}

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
	for (local x = 0; x < world.get_size().x; x++) {
		local dirs = ground(x, y).get_way_dirs(wt_road)
		row += dirs == 0 ? "." : format("%X", dirs)
	}
	return row
}

// expected holds the rows of the whole map.
function assert_roads(expected, what)
{
	assert_equal(expected.len(), world.get_size().y, what + ", expected rows")
	foreach (y, row in expected) {
		assert_equal(road_row(y), row, what + ", roads in row " + y)
	}
}

function assert_no_roads(what)
{
	local empty = ""
	for (local x = 0; x < world.get_size().x; x++) {
		empty += "."
	}
	assert_roads(array(world.get_size().y, empty), what)
}

// All buildings on the map, row by row.
function buildings()
{
	local list = ""
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local building = ground(x, y).find_object(mo_building)
			if (building != null) {
				list += "(" + x + "," + y + ") " + building.get_desc().get_name() + " "
			}
		}
	}
	return list
}

// The tiles of the station at (x,y), row by row.
function station_tiles(x, y)
{
	local tiles = halt_x.get_halt(ground(x, y), pl).get_tile_list()
	tiles.sort(@(a, b) a.y != b.y ? a.y <=> b.y : a.x <=> b.x)
	return tiles.reduce(@(list, tile) list + "(" + tile.x + "," + tile.y + ")", "")
}

// Remove a group of blocks that starts at (0,0).
function remove_blocks(columns, rows)
{
	local right = 12 * columns
	local bottom = 12 * rows
	local remover = command_x(tool_remove_way)
	for (local x = 0; x <= right; x += 6) {
		assert_equal(remover.work(pl, ground(x, 0), ground(x, bottom), "" + wt_road), null, "remove road x = " + x)
	}
	for (local y = 0; y <= bottom; y += 3) {
		assert_equal(remover.work(pl, ground(0, y), ground(right, y), "" + wt_road), null, "remove road y = " + y)
	}
	assert_no_roads("after removing the blocks")
	assert_equal(buildings(), "", "buildings after removing the blocks")
}

// scripts/test.sh waits for the last line.
function run_tests(tests)
{
	foreach (test in tests) {
		print("test: " + test.getinfos().name)
		test()
	}
	print("All grid tests passed.")
}

// The game asks every scenario for these.
function get_rule_text(pl) { return "" }
function get_goal_text(pl) { return "" }
function get_info_text(pl) { return "" }
function get_result_text(pl) { return "" }
function is_scenario_completed(pl) { return 0 }
