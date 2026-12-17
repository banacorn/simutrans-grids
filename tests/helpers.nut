// Helpers for the test scenarios. scripts/test.sh copies this file next to the
// scenario folders, and each scenario includes it.
//
// The game loads a scenario's script before its map, so the map and its size
// are only used inside functions.

pl <- player_x(0)

// Include a tool's script. The game pauses a test that runs for long, but it
// cannot pause an include, which fails if the test has few operations left.
// After sleep() the test has its full number of operations again.
// The game gives scenarios another function for messages than tools, so the tests
// keep what the tool would show in the news line.
function load_tool(name)
{
	sleep()
	include(name)
	::show_news <- function(player, text, pos) {
		news.append(text + " (" + pos.x + "," + pos.y + ")")
	}
	// only tools have this function
	::mark_tile <- function(pos) {
		markers.append({ x = pos.x, y = pos.y, z = pos.z })
	}
}

news <- []
markers <- []

// Click on a tile with the tool. Like the game, this first removes all markers.
function work(player, pos, keys = 0)
{
	markers.clear()
	return do_work(player, pos, null, keys)
}

// Preview the block of the tile at (x,y). Returns the result and the news.
function preview(x, y, keys = 0)
{
	news.clear()
	local result = work(pl, ground(x, y), ctrl_pressed | keys)
	return result + ": " + news.reduce(@(list, text) list + ", " + text, "").slice(news.len() > 0 ? 2 : 0)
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

// All stations of the block at (left,top), each as station_tiles writes it.
function block_stations(left, top)
{
	local stations = []
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			if (ground(x, y).find_object(mo_building) != null && halt_x.get_halt(ground(x, y), pl) != null) {
				local tiles = station_tiles(x, y)
				if (stations.find(tiles) == null) stations.append(tiles)
			}
		}
	}
	return stations.reduce(@(list, tiles) list + " " + tiles, "")
}

// Raise a tile by some levels, as the public player, who always has the money.
function raise(x, y, levels)
{
	for (local i = 0; i < levels; i++) {
		local err = command_x.set_slope(player_x(1), ground(x, y), slope.all_up_slope)
		assert_equal(err, null, "raise (" + x + "," + y + ")")
	}
}

// Smooth hills up to 7 levels high, and flat land at the edge of a 40x40 map.
function raise_hills()
{
	for (local level = 1; level <= 7; level++) {
		for (local y = 3; y <= 37; y++) {
			for (local x = 3; x <= 37; x++) {
				local edge = min(min(x, 40 - x), min(y, 40 - y))
				local height = 3.5 + 2.5 * sin(x / 6.0) * cos(y / 7.0) + 1.5 * sin((x + y) / 9.0)
				if (min(height, (edge - 2) / 1.5) >= level) {
					local err = command_x.grid_raise(player_x(1), ground(x, y))
					assert_equal(err, null, "raise the corner (" + x + "," + y + ")")
				}
			}
		}
	}
}

// The land of one row of a block: the height of each tile, then "." if it is flat
// or the direction in which it goes up.
function land_row(left, y)
{
	local marks = { [0] = "." }
	marks[dir.to_slope(dir.north)] <- "n"
	marks[dir.to_slope(dir.east)] <- "e"
	marks[dir.to_slope(dir.south)] <- "s"
	marks[dir.to_slope(dir.west)] <- "w"
	local row = ""
	for (local x = left; x <= left + 12; x++) {
		local tile = ground(x, y)
		local slope = tile.get_slope()
		row += tile.z + (slope in marks ? marks[slope] : "?")
	}
	return row
}

// The road directions of row y of the block at (left,top), as in road_row, without
// the directions that leave the block.
function block_road_row(left, top, y)
{
	local row = ""
	for (local x = 0; x <= 12; x++) {
		local dirs = ground(left + x, top + y).get_way_dirs(wt_road)
		if (y == 0) {
			dirs = dirs & ~dir.north
		}
		if (x == 12) {
			dirs = dirs & ~dir.east
		}
		if (y == 12) {
			dirs = dirs & ~dir.south
		}
		if (x == 0) {
			dirs = dirs & ~dir.west
		}
		row += dirs == 0 ? "." : format("%X", dirs)
	}
	return row
}

// The block at (left,top) has the given land, all its roads, and its four stops
// as one station. land holds its 13 rows, as land_row writes them.
function assert_block(left, top, land, what, turned = false)
{
	local plain = turned ? "5..5..5..5..5" : "5.....5.....5"
	local first = turned ? "6AAEAAEAAEAAC" : "6AAAAAEAAAAAC"
	local last = turned ? "3AABAABAABAA9" : "3AAAAABAAAAA9"
	local across = turned ? "7AAFAAFAAFAAD" : "7AAAAAFAAAAAD"
	for (local y = 0; y <= 12; y++) {
		assert_equal(land_row(left, top + y), land[y], what + ", land in row " + y)
		local roads = plain
		if (y == 0) {
			roads = first
		}
		else if (y == 12) {
			roads = last
		}
		else if (y % (turned ? 6 : 3) == 0) {
			roads = across
		}
		assert_equal(block_road_row(left, top, y), roads, what + ", roads in row " + y)
	}
	local stops = ""
	foreach (p in [[3, 3], [9, 3], [3, 9], [9, 9]]) {
		stops += "(" + (left + p[0]) + "," + (top + p[1]) + ")"
	}
	assert_equal(station_tiles(left + 3, top + 3), stops, what + ", station tiles")
}

// The tool refuses to build the block at (left,top), and changes nothing in it.
function assert_refused(left, top, message, what)
{
	local state = function() {
		local all = buildings()
		for (local y = 0; y <= 12; y++) {
			all += land_row(left, top + y) + " " + block_road_row(left, top, y) + " "
		}
		return all
	}
	local before = state()
	assert_equal(work(pl, ground(left + 1, top + 1)), message, what + ", result")
	assert_equal(state(), before, what + ", land, roads and buildings")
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
