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

// The rail directions of one row of the map, as road_row writes them.
function rail_row(y)
{
	local row = ""
	for (local x = 0; x < world.get_size().x; x++) {
		local dirs = ground(x, y).get_way_dirs(wt_rail)
		row += dirs == 0 ? "." : format("%X", dirs)
	}
	return row
}

// expected holds the rows of the whole map.
function assert_rails(expected, what)
{
	assert_equal(expected.len(), world.get_size().y, what + ", expected rows")
	foreach (y, row in expected) {
		assert_equal(rail_row(y), row, what + ", rails in row " + y)
	}
}

// Found a town in the block at (left,top), and build its roads. The town hall is on the tiles
// (3,4) to (4,5) of the block, and the first street is on its row 6. Returns the town, which
// does not grow.
function found_town(left, top)
{
	load_tool("grid_roads")
	local hall = ground(left + 3, top + 4)
	assert_equal(command_x(tool_add_city).work(player_x(1), hall), null, "town")
	local town = hall.find_object(mo_building).get_city()
	town.set_citygrowth_enabled(false)
	assert_equal(work(pl, ground(left + 1, top + 1)), null, "grid block of the town")
	return town
}

// All ways of the type of tracks inside the limits of the town, as "(x,y)".
function posts_in_town(town)
{
	local list = ""
	local nw = town.get_pos_nw()
	local se = town.get_pos_se()
	for (local y = nw.y; y <= se.y; y++) {
		for (local x = nw.x; x <= se.x; x++) {
			if (ground(x, y).has_way(wt_rail)) list += "(" + x + "," + y + ")"
		}
	}
	return list
}

// The buildings of towns outside the block at (left,top). Factories are not among them.
function town_buildings_outside(left, top)
{
	local list = ""
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local building = ground(x, y).find_object(mo_building)
			local inside = x >= left && x <= left + 12 && y >= top && y <= top + 12
			if (building != null && building.get_city() != null && !inside) {
				list += "(" + x + "," + y + ") " + building.get_desc().get_name() + " "
			}
		}
	}
	return list
}

// The tiles that the tool marked, row by row.
function marked_tiles()
{
	local tiles = clone markers
	// The game cannot pause a sort, so start it with the full number of operations.
	sleep()
	tiles.sort(@(a, b) a.y != b.y ? a.y <=> b.y : a.x <=> b.x)
	return tiles.reduce(@(list, tile) list + "(" + tile.x + "," + tile.y + ")", "")
}

// The map has exactly these border posts, which are the player's. expected holds the rows of
// the whole map, as rail_row writes them.
function assert_posts(expected, what)
{
	assert_rails(expected, what)
	foreach (y, row in expected) {
		for (local x = 0; x < world.get_size().x; x++) {
			local way = ground(x, y).get_way(wt_rail)
			if (way != null) {
				assert_equal(way.get_desc().get_name() + "@" + way.get_owner().nr, "posts@" + pl.nr, what + ", way on (" + x + "," + y + ")")
			}
		}
	}
}

// The rows of a 40x40 map with nothing on it, for assert_posts.
function empty_rows()
{
	return array(40, "........................................")
}

// Replace the part of a row that starts at x with the text.
function put(rows, x, y, text)
{
	rows[y] = rows[y].slice(0, x) + text + rows[y].slice(x + text.len())
}

// The rows of the map with only a ring of posts. (left,top) is its first tile, and
// (right,bottom) its last one.
function ring_rows(left, top, right, bottom)
{
	local rows = empty_rows()
	local across = ""
	for (local x = left + 1; x < right; x++) {
		across += "A"
	}
	put(rows, left, top, "6" + across + "C")
	for (local y = top + 1; y < bottom; y++) {
		put(rows, left, y, "5")
		put(rows, right, y, "5")
	}
	put(rows, left, bottom, "3" + across + "9")
	return rows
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
	// The game cannot pause a sort, so start it with the full number of operations.
	sleep()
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

// The block at (left,top) has the given land, all its roads, and these stations, as
// block_stations writes them. land holds its 13 rows, as land_row writes them.
function assert_block(left, top, land, what, turned = false, stations = "")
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
	assert_equal(block_stations(left, top), stations, what + ", stations")
}

// The objects that move by themselves, which map_state leaves out.
moving_objects <- [mo_pointer, mo_cloud, mo_pedestrian, mo_city_car, mo_car, mo_train, mo_monorail,
	mo_maglev, mo_narrowgauge, mo_ship, mo_airplane, mo_moving_object]

// The height of a tile and every object on it that does not move by itself, as text. The
// directions of border posts are without those in hidden.
function tile_state(tile, hidden = 0)
{
	local text = "" + tile.z
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (moving_objects.find(type) != null) {
			continue
		}
		local owner = object.get_owner()
		text += " " + type + ":" + object.get_name() + "@" + (owner != null && owner.is_valid() ? owner.nr : "-")
		if (type == mo_way) {
			local dirs = tile.get_way_dirs(object.get_waytype())
			if (object.get_name() == "posts") dirs = dirs & ~hidden
			text += "#" + dirs
		}
	}
	return text
}

// The part of the map that a click may change, as { left, top, last }: the tile at its top left
// corner, and how far its last column and row are from that. This is the block of the tile at (x,y).
function block_reach(x, y)
{
	return { left = x / 12 * 12, top = y / 12 * 12, last = 12 }
}

// The reach of a click on the tile at (x,y) with a border post tool: the block, or without
// its roads the area of 7x7 tiles, and one tile around it.
function post_reach(x, y)
{
	local step = is_grid_block(x / 12 * 12, y / 12 * 12) ? 12 : 6
	return { left = x / step * step - 1, top = y / step * step - 1, last = step + 2 }
}

// The direction from the tile at (x,y) into the reach if the tile is right beside it, otherwise 0.
function dir_into(reach, x, y)
{
	local dx = x - reach.left
	local dy = y - reach.top
	if (dx >= 0 && dx <= reach.last) {
		if (dy == -1) return dir.south
		if (dy == reach.last + 1) return dir.north
	}
	if (dy >= 0 && dy <= reach.last) {
		if (dx == -1) return dir.east
		if (dx == reach.last + 1) return dir.west
	}
	return 0
}

// Every square of the map, row by row: the slope and state of its ground tile, and
// the state of the tiles up to 4 levels above and below it, such as a bridge. With a reach,
// border posts right beside it are without the direction into it, because the game joins them
// with the posts inside.
function map_state(reach = null)
{
	local state = []
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local square = square_x(x, y)
			local tile = square.get_ground_tile()
			local text = tile.get_slope() + "/" + tile_state(tile, reach != null ? dir_into(reach, x, y) : 0)
			for (local z = tile.z - 4; z <= tile.z + 4; z++) {
				local other = z != tile.z ? square.get_tile_at_height(z) : null
				if (other) {
					text += " | " + tile_state(other)
				}
			}
			state.append(text)
		}
	}
	return state
}

// The squares that differ between two map_states, as text. With left, only the squares
// outside the block at (left,top), or outside the reach whose last column and row are last
// tiles further.
function map_changes(before, after, left = null, top = null, last = 12)
{
	local width = world.get_size().x
	local changes = ""
	foreach (i, text in before) {
		local x = i % width
		local y = i / width
		local inside = left != null && x >= left && x <= left + last && y >= top && y <= top + last
		if (text != after[i] && !inside) {
			changes += (changes == "" ? "" : ", ") + "(" + x + "," + y + ") [" + text + "] -> [" + after[i] + "]"
		}
	}
	return changes
}

// Click on the tile at (x,y) with the tool, and check that nothing outside the reach
// changes. Returns the result of the click.
function click_in_reach(x, y, reach, what)
{
	local before = map_state(reach)
	local result = work(pl, ground(x, y))
	local changes = map_changes(before, map_state(reach), reach.left, reach.top, reach.last)
	assert_equal(changes, "", what + ", changes outside the reach")
	return result
}

// The same with a border post tool.
function click_posts(x, y, what)
{
	return click_in_reach(x, y, post_reach(x, y), what)
}

// The roads in the block at (left,top), as "<name>@<owner>" by place: "(x,y)" on the
// ground, whose height can change, and "(x,y,z)" up to 4 levels above or below it.
function road_ways(left, top)
{
	local ways = {}
	local add = function(tile, place) {
		foreach (object in tile.get_objects()) {
			if (object.get_type() == mo_way && object.get_waytype() == wt_road) {
				local owner = object.get_owner()
				ways[place] <- object.get_name() + "@" + (owner != null && owner.is_valid() ? owner.nr : "-")
			}
		}
	}
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			local square = square_x(x, y)
			local tile = square.get_ground_tile()
			add(tile, "(" + x + "," + y + ")")
			for (local z = tile.z - 4; z <= tile.z + 4; z++) {
				local other = z != tile.z ? square.get_tile_at_height(z) : null
				if (other) {
					add(other, "(" + x + "," + y + "," + z + ")")
				}
			}
		}
	}
	return ways
}

// Every road of before is still there, with its type and owner.
function assert_roads_kept(before, after, what)
{
	foreach (place, way in before) {
		assert_equal(place in after ? after[place] : "no road", way, what + ", road at " + place)
	}
}

// Click on the tile at (x,y) with the road tool, and check that nothing outside its
// block changes, and that its roads keep their type and owner. If the block is built
// and again is true, a second click changes nothing. Returns the result of the click.
function build_at(x, y, what, keys = 0, again = true)
{
	local left = x / 12 * 12
	local top = y / 12 * 12
	local before = map_state()
	local roads = road_ways(left, top)
	local dirs = road_dirs(left, top)
	news.clear()
	local result = work(pl, ground(x, y), keys)
	assert_equal(shown_news(), "", what + ", news")
	assert_equal(map_changes(before, map_state(), left, top), "", what + ", changes outside the block")
	assert_roads_kept(roads, road_ways(left, top), what)
	assert_no_dead_ends(dirs, road_dirs(left, top), what)
	if (result == null && again) {
		assert_second_click(x, y, keys, what)
	}
	return result
}

// The road directions of each tile of the block at (left,top), by "(x,y)".
function road_dirs(left, top)
{
	local dirs = {}
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			dirs["(" + x + "," + y + ")"] <- ground(x, y).get_way_dirs(wt_road)
		}
	}
	return dirs
}

// No road that changed between before and after ends at its tile: a road there that
// goes in one direction only is a dead end.
function assert_no_dead_ends(before, after, what)
{
	foreach (place, dirs in after) {
		if (dirs != before[place] && (dirs == dir.north || dirs == dir.east || dirs == dir.south || dirs == dir.west)) {
			throw what + ", dead end at " + place
		}
	}
}

// A second click on the tile at (x,y), whose block is built, changes nothing on the
// map and costs nothing.
function assert_second_click(x, y, keys, what)
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(x, y), keys), null, what + ", second click, result")
	assert_equal(shown_news(), "", what + ", second click, news")
	assert_map_unchanged(before, money, what + ", second click")
}

// Nothing on the map and none of the player's money changed since before.
function assert_map_unchanged(before, money, what)
{
	assert_equal(map_changes(before, map_state()), "", what + ", map")
	assert_equal(pl.get_current_net_wealth(), money, what + ", money")
}

// The lines that the news line got since news.clear(), each in brackets.
function shown_news()
{
	return news.reduce(@(list, line) list + "[" + line + "]", "")
}

// A click on the block at (left,top) opens no window. The news line shows the text, or
// nothing if it is null.
function assert_click_refused(left, top, text, what)
{
	news.clear()
	assert_equal(work(pl, ground(left + 1, top + 1)), null, what + ", result")
	local expected = text == null ? "" : "[" + text + " (" + (left + 6) + "," + (top + 6) + ")]"
	assert_equal(shown_news(), expected, what + ", news")
}

// The tool refuses to build the block at (left,top), and changes nothing on the map. The
// news line says why, or nothing if message is null.
// With moving, a vehicle drives and pays while the map would be read, so only the block
// is compared, without the money.
function assert_refused(left, top, message, what, moving = false)
{
	if (!moving) {
		local before = map_state()
		local money = pl.get_current_net_wealth()
		assert_click_refused(left, top, message, what)
		assert_map_unchanged(before, money, what)
		return
	}
	local state = function() {
		local all = buildings()
		for (local y = 0; y <= 12; y++) {
			all += land_row(left, top + y) + " " + block_road_row(left, top, y) + " "
		}
		return all
	}
	local before = state()
	assert_click_refused(left, top, message, what)
	assert_equal(state(), before, what + ", land, roads and buildings")
}

// The objects of a tile that do not move by themselves, each as text.
function still_objects(tile)
{
	local list = []
	foreach (object in tile.get_objects()) {
		if (moving_objects.find(object.get_type()) == null) {
			list.append(object.get_type() + ":" + object.get_name())
		}
	}
	return list
}

// What the checks of a stop click compare: the map, the money, the station tiles of the
// map, the objects of the empty tiles of the block at (left,top), and what the tool reads
// of that block. Both lists are by the index of the tile in map_state.
function stop_state(left, top)
{
	local width = world.get_size().x
	local state = { map = map_state(), money = pl.get_current_net_wealth(), stations = {}, empty = {},
		block = read_tiles(pl, left, top) }
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < width; x++) {
			local tile = ground(x, y)
			local halt = tile.get_halt()
			if (halt) {
				state.stations[y * width + x] <- { halt = halt.id, name = tile.find_object(mo_building).get_desc().get_name() }
			}
			if (x < left || x > left + 12 || y < top || y > top + 12 || !tile.is_empty()) {
				continue
			}
			local only_plants = true
			foreach (object in tile.get_objects()) {
				local type = object.get_type()
				if (type != mo_tree && type != mo_groundobj && moving_objects.find(type) == null) only_plants = false
			}
			if (only_plants) state.empty[y * width + x] <- still_objects(tile)
		}
	}
	return state
}

// Every station tile of before is still there, with its station and kind of building.
function assert_stations_kept(before, after, what)
{
	local width = world.get_size().x
	foreach (i, tile in before.stations) {
		local place = what + ", station at (" + i % width + "," + i / width + ")"
		assert_equal(i in after.stations, true, place)
		assert_equal(after.stations[i].halt, tile.halt, place + ", id")
		assert_equal(after.stations[i].name, tile.name, place + ", building")
	}
}

// Nothing on the map, none of its stations and none of the player's money changed since
// before, which is a stop_state.
function assert_nothing_changed(before, left, top, what)
{
	assert_map_unchanged(before.map, before.money, what)
	local after = stop_state(left, top)
	assert_stations_kept(before, after, what)
	assert_equal(after.stations.len(), before.stations.len(), what + ", station tiles")
}

// Whether (x,y) is inside the outer roads of the block at (left,top). A station that is only
// on the outer roads belongs to a neighbouring block.
function is_inside_block(x, y, left, top)
{
	return x > left && x < left + 12 && y > top && y < top + 12
}

// Since before, which is a stop_state, the block at (left,top) only got new stops on its
// roads. Its empty tiles may have another height or slope, and fewer trees and stones.
// All its stops are one station, apart from those that were on its outer roads, with at most
// 2 new ones for each quarter that the click covered.
function assert_only_stops(before, left, top, what)
{
	local after = stop_state(left, top)
	assert_equal(map_changes(before.map, after.map, left, top), "", what + ", changes outside the block")
	assert_stations_kept(before, after, what)
	local width = world.get_size().x
	foreach (i, text in before.map) {
		if (after.map[i] == text) {
			continue
		}
		local place = what + ", tile (" + i % width + "," + i / width + ")"
		if (i in before.empty) {
			assert_equal(i in after.empty, true, place + ", still empty")
			local left_over = clone before.empty[i]
			foreach (object in after.empty[i]) {
				local at = left_over.find(object)
				assert_equal(at != null, true, place + ", " + object + " was there before")
				left_over.remove(at)
			}
			continue
		}
		assert_equal(i in after.stations && !(i in before.stations), true, place + ", new stop")
		assert_equal(after.stations[i].name, "road_busstop1845small_post", place + ", kind")
		local tile = ground(i % width, i / width)
		assert_equal(tile.has_way(wt_road), true, place + ", road")
		// the tiles above and below come after the ground
		local end = text.find(" | ")
		if (end == null) end = text.len()
		local stop = " " + mo_building + ":" + tile.find_object(mo_building).get_name() + "@" + pl.nr
		assert_equal(after.map[i], text.slice(0, end) + stop + text.slice(end), place + ", objects")
	}
	local halts = []
	local added = 0
	foreach (i, tile in after.stations) {
		local x = i % width
		local y = i / width
		if (x >= left && x <= left + 12 && y >= top && y <= top + 12) {
			local is_new = !(i in before.stations)
			if ((is_new || is_inside_block(x, y, left, top)) && halts.find(tile.halt) == null) halts.append(tile.halt)
			if (is_new) added++
		}
	}
	assert_equal(halts.len(), 1, what + ", stations in the block")
	local has_land = @(block, middle) quarter_open(block.open, middle).reduce(@(all, row) all | row) != 0
	local covered = 0
	foreach (middle in QUARTERS) {
		if (has_land(before.block, middle) && !has_land(after.block, middle)) covered++
	}
	assert_equal(covered > 0, true, what + ", a quarter is covered")
	assert_equal(added <= 2 * covered, true, what + ", " + added + " new stops for " + covered + " quarters")
}

// Click on the tile at (x,y) with the stop tool. The click opens no window. Returns what
// the news line shows, or null if it stays silent.
function stop_click(x, y, what)
{
	news.clear()
	assert_equal(work(pl, ground(x, y)), null, what + ", window")
	return news.len() > 0 ? shown_news() : null
}

// One more click with the stop tool on the tile at (x,y) changes nothing. Returns what
// stop_click returns.
function assert_second_stop_click(x, y, what)
{
	local left = x / 12 * 12
	local top = y / 12 * 12
	local before = stop_state(left, top)
	local result = stop_click(x, y, what + ", second click")
	assert_nothing_changed(before, left, top, what + ", second click")
	return result
}

// Click on the tile at (x,y) with the stop tool, and check that the click only adds stops
// to its block, or changes nothing if the news line says why. A second click changes
// nothing. Returns what stop_click returns for the first click.
function stop_at(x, y, what)
{
	local left = x / 12 * 12
	local top = y / 12 * 12
	local before = stop_state(left, top)
	local result = stop_click(x, y, what)
	if (result == null) {
		assert_only_stops(before, left, top, what)
	}
	else {
		assert_nothing_changed(before, left, top, what)
	}
	local second = assert_second_stop_click(x, y, what)
	if (result != null) {
		assert_equal(second, result, what + ", second click, result")
	}
	return result
}

// Build the block at (left,top) with the grid tool, with only this stop on (3,3), or with
// none. Then go back to the stop tool.
function build_block_with(left, top, stop = null)
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(left + 1, top + 1)), null, "grid block")
	foreach (p in [[3, 3], [9, 3], [3, 9], [9, 9]]) {
		local tile = ground(left + p[0], top + p[1])
		if (tile.find_object(mo_building) != null) {
			assert_equal(command_x(tool_remover).work(pl, tile), null, "remove a stop")
		}
	}
	if (stop != null) {
		assert_equal(command_x.build_station(pl, ground(left + 3, top + 3), building_desc_x(stop)), null, "build a stop")
	}
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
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

// The operations that the action takes. It starts with as many as the game saves up between two clicks.
function count_operations(action)
{
	sleep()
	local before = get_ops_total()
	action()
	return get_ops_total() - before
}

// Run the action, in which the game refuses a command: only the call with this number, counted from
// 1, or every call if the number is 0. command is the name of a function of command_x, such as
// "set_slope", or a tool whose work is refused, such as tool_remover. A refused call does nothing
// and returns "refused". Throws if the call to refuse never came.
// Returns how many calls of the command the action made, with the refused ones.
function refuse_command(command, number, action)
{
	local real = command_x
	local calls = 0
	local is_refused = @() ++calls == number || number == 0
	local stub
	if (typeof command == "string") {
		local run = real[command]
		stub = class extends real {}
		stub[command] <- function(...) {
			return is_refused() ? "refused" : run.acall([this].extend(vargv))
		}
	}
	else {
		stub = class extends real {
			tool = null
			constructor(id)
			{
				base.constructor(id)
				tool = id
			}
			function work(...)
			{
				return tool == command && is_refused() ? "refused" : base.work.acall([this].extend(vargv))
			}
		}
	}
	::command_x <- stub
	try {
		action()
	}
	catch (error) {
		::command_x <- real
		throw error
	}
	::command_x <- real
	assert_equal(calls > 0 && calls >= number, true, "refused call " + number + " of " + command)
	return calls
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
