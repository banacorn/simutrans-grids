// Tests that no click changes or removes anything that belongs to another player. The map is
// the flat one of neighbours_1930. Every test puts things of another player in the way of a
// tool. The public player clicks too: the game lets it remove everything, so only the tool
// keeps the things of the others.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: things of other players"
scenario.author = "grids"
scenario.version = "1"

company <- player_x(2)
public_player <- player_x(1)

// Who clicks, and whose things are in the way.
pairs <- [[pl, company], [pl, public_player], [public_player, company]]

function build(owner, way, x1, y1, x2, y2)
{
	assert_equal(command_x.build_way(owner, ground(x1, y1), ground(x2, y2), way, true), null, "way from (" + x1 + "," + y1 + ")")
}

function build_sign(owner, waytype, x, y)
{
	local sign = sign_desc_x.get_available_signs(waytype)[0]
	assert_equal(command_x.build_sign_at(owner, ground(x, y), sign), null, "sign on (" + x + "," + y + ")")
}

function build_marker(owner, x, y)
{
	assert_equal(label_x.create(ground(x, y), owner, "keep"), null, "marker on (" + x + "," + y + ")")
}

function road() { return way_desc_x.get_default_way_desc(wt_road) }
function rail() { return way_desc_x.get_available_ways(wt_rail, st_flat)[0] }
function power_line() { return way_desc_x.get_available_ways(wt_power, 0)[0] }

function posts()
{
	return way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
}

// Take everything off the map, and make the land flat at height 0 again.
function clear_map()
{
	local remover = command_x(tool_remover)
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			while (still_objects(ground(x, y)).len() > 0) {
				assert_equal(remover.work(public_player, ground(x, y)), null, "clear (" + x + "," + y + ")")
			}
			while (ground(x, y).z > 0 || ground(x, y).get_slope() != slope.flat) {
				assert_equal(command_x.set_slope(public_player, ground(x, y), slope.all_down_slope), null, "lower (" + x + "," + y + ")")
			}
		}
	}
}

// Everything on the map that belongs to other players than this one and does not move by itself,
// row by row. what is its place, name and owner, state is what a click may not change about it, and
// road_dirs are the directions of a road.
function others_things(player)
{
	local things = []
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local tile = ground(x, y)
			foreach (object in tile.get_objects()) {
				local type = object.get_type()
				local owner = object.get_owner()
				if (moving_objects.find(type) != null || owner == null || !owner.is_valid() || owner.nr == player.nr) {
					continue
				}
				local state = tile.z + "/" + tile.get_slope() + " " + type
				if (type == mo_building && tile.get_halt() != null) state += " station " + tile.get_halt().id
				if (type == mo_label) state += " " + object.get_text()
				if (type == mo_signal || type == mo_roadsign) {
					// its kind, and the directions that it closes
					local waytype = object.get_desc().get_waytype()
					state += " " + object.get_desc().get_name() + " " + (tile.get_way_dirs(waytype) & ~tile.get_way_dirs_masked(waytype))
				}
				local dirs = type == mo_way ? tile.get_way_dirs(object.get_waytype()) : 0
				local is_road = type == mo_way && object.get_waytype() == wt_road
				if (!is_road) state += " " + dirs
				things.append({
					what = "(" + x + "," + y + ") " + object.get_name() + "@" + owner.nr, state = state,
					road_dirs = is_road ? dirs : 0
				})
			}
		}
	}
	return things
}

// The things of before that are gone or different in after, as text. Both are lists of
// others_things. A road can have more directions, because the game joins the roads of all players.
function lost_things(before, after)
{
	local found = {}
	foreach (thing in after) {
		found[thing.what] <- thing
	}
	local lost = ""
	foreach (thing in before) {
		local now = thing.what in found ? found[thing.what] : null
		if (now == null || now.state != thing.state || (now.road_dirs & thing.road_dirs) != thing.road_dirs) lost += thing.what + " "
	}
	return lost
}

// Click on the tile (13,13) with the tool. Returns the things of other players that this changed
// or removed, as text.
function click_among_others(tool, player, what)
{
	load_tool(tool)
	local before = others_things(player)
	news.clear()
	assert_equal(work(player, ground(13, 13)), null, what + ", result")
	return lost_things(before, others_things(player))
}

// The roads of the block at (12,12), row by row.
function assert_block_roads(expected, what)
{
	foreach (y, row in expected) {
		assert_equal(block_road_row(12, 12, y), row, what + ", roads in row " + y)
	}
}

// The text for a test with this pair.
function pair_text(what, player, owner)
{
	return what + " of player " + player.nr + " among things of player " + owner.nr
}

// The roads tool joins a road with a sign, leaves out the roads where a railway with a signal and
// a marker are in the way, and takes only posts of the player off the block that have no marker or
// signal of another player.
function test_roads()
{
	foreach (pair in pairs) {
		local player = pair[0]
		local owner = pair[1]
		local what = pair_text("roads", player, owner)
		clear_map()
		build(owner, road(), 14, 15, 16, 15)
		build_sign(owner, wt_road, 15, 15)
		build(owner, rail(), 20, 16, 20, 20)
		build_sign(owner, wt_rail, 20, 17)
		build(owner, posts(), 13, 20, 16, 20)
		build(owner, posts(), 21, 21, 22, 21)
		build_marker(owner, 24, 20)
		build_marker(owner, 14, 22)
		build(player, posts(), 13, 22, 16, 22)
		if (player.nr == public_player.nr) {
			// The game lets the public player remove the signal of a company with its own posts.
			build(player, posts(), 13, 19, 16, 19)
			build_sign(owner, wt_rail, 14, 19)
		}
		build(owner, power_line(), 15, 21, 15, 23)
		assert_equal(click_among_others("grid_roads", player, what), "", what)
		assert_block_roads(["6AAAAAEAAAAAC", "5.....5.....5", "5.....5.....5", "7AAAAAFAAAAA9", "5.....5......", "5.....5......",
			"7AAAAAD......", "5.....5......", "5.....5......", "5.....5......", "5.....5......", "5.....5......", "3AAAAA9......"], what)
		local left = ""
		for (local x = 13; x <= 16; x++) {
			if (has_own_posts(player, ground(x, 22))) left += "(" + x + ",22)"
		}
		// The public player may take the posts under every marker.
		assert_equal(left, player.nr == public_player.nr ? "" : "(14,22)", what + ", posts of the player")
	}
}

// The road that the block at (12,12) shares with a turned block slopes where the new block needs a
// junction. The road of a company stays, and the block is refused. The roads of the public player
// are for everyone: the tool takes this one off between the junctions and builds its own.
function test_shared_road()
{
	foreach (pair in pairs) {
		local player = pair[0]
		local owner = pair[1]
		local what = pair_text("shared road", player, owner)
		clear_map()
		foreach (i, levels in [1, 1, 2, 2, 2, 3]) {
			raise(12, 13 + i, levels)
		}
		load_tool("grid_roads")
		assert_equal(work(owner, ground(1, 13), shift_pressed), null, what + ", turned block")
		local replaced = ""
		if (owner.nr == public_player.nr) {
			foreach (y in [13, 14, 15, 16, 17, 19, 20, 21, 22, 23]) replaced += "(12," + y + ") dirt_road@1 "
		}
		assert_equal(click_among_others("grid_roads", player, what), replaced, what)
		assert_equal(block_road_row(12, 12, 6), replaced == "" ? "5............" : "7AAAAAFAAAAAD", what + ", roads in row 6")
		// the owners of the shared road, from its upper end to its lower one
		local owners = ""
		for (local y = 12; y <= 24; y++) {
			owners += ground(12, y).get_way(wt_road).get_owner().nr
		}
		assert_equal(owners, replaced == "" ? "2222222222222" : "1000001000001", what + ", owners of the shared road")
	}
}

// The road with a sign keeps the chain of temporary pieces off the road, and a marker and a power
// line are on the land beside it. The stop of the other player is next to the block.
function test_stops()
{
	foreach (pair in pairs) {
		local player = pair[0]
		local owner = pair[1]
		local what = pair_text("stops", player, owner)
		clear_map()
		build(owner, road(), 17, 15, 18, 15)
		build_sign(owner, wt_road, 17, 15)
		assert_equal(click_among_others("grid_roads", player, what), "", what + ", roads")
		build(owner, power_line(), 17, 13, 17, 14)
		build_marker(owner, 17, 16)
		build(owner, road(), 9, 21, 11, 21)
		local stop = building_desc_x("road_busstop1845medium")
		assert_equal(command_x.build_station(owner, ground(10, 21), stop), null, what + ", stop of the other player")
		assert_equal(click_among_others("grid_stops", player, what), "", what)
		local kind = " road_busstop1845medium"
		assert_equal(buildings(), "(15,15)" + kind + "_post (21,15)" + kind + "_post (10,21)" + kind + " (15,21)" + kind
			+ "_post (21,21)" + kind + "_post ", what + ", stops")
	}
}

// The train station goes between the things of the other player, but not on them.
function test_station()
{
	foreach (pair in pairs) {
		local player = pair[0]
		local owner = pair[1]
		local what = pair_text("station", player, owner)
		clear_map()
		build(owner, rail(), 14, 14, 14, 18)
		build_sign(owner, wt_rail, 14, 16)
		build(owner, posts(), 15, 14, 15, 18)
		build_marker(owner, 18, 18)
		build(owner, power_line(), 21, 14, 21, 16)
		build(owner, road(), 22, 14, 22, 18)
		build(owner, rail(), 17, 10, 17, 11)
		assert_equal(click_among_others("grid_station", player, what), "", what)
		local rows = empty_rows()
		put(rows, 17, 10, "4")
		put(rows, 17, 11, "1")
		put(rows, 17, 12, "4.4")
		put(rows, 16, 13, "6FAFC")
		put(rows, 14, 14, "4455.55")
		put(rows, 14, 15, "5555.55")
		put(rows, 14, 16, "5555.55")
		put(rows, 14, 17, "5555.55")
		put(rows, 14, 18, "1155.55")
		for (local y = 19; y <= 22; y++) put(rows, 16, y, "55.55")
		put(rows, 16, 23, "3FAF9")
		put(rows, 17, 24, "1.1")
		assert_rails(rows, what)

		// on a track tile
		clear_map()
		build(owner, rail(), 17, 15, 17, 16)
		assert_equal(click_among_others("grid_station", player, what), "", what + ", in the way")
		rows = empty_rows()
		put(rows, 17, 15, "4")
		put(rows, 17, 16, "1")
		assert_rails(rows, what + ", in the way")
	}
}

// The ring goes around posts, a railway and a power line of the other player. A tile that has to
// be reshaped stays open under a marker of the other player, but not under one of the player's.
// The tool that removes posts leaves those of the other player, and those of the player with a
// marker or signal of another one.
function test_posts()
{
	foreach (pair in pairs) {
		local player = pair[0]
		local owner = pair[1]
		local what = pair_text("posts", player, owner)
		clear_map()
		assert_equal(click_among_others("grid_roads", player, what), "", what + ", roads")
		raise(11, 16, 1)
		build_marker(owner, 11, 16)
		raise(25, 20, 1)
		build_marker(player, 25, 20)
		build_marker(owner, 11, 20)
		build(owner, posts(), 25, 14, 25, 16)
		build(owner, rail(), 16, 9, 16, 11)
		build(owner, power_line(), 20, 9, 20, 11)
		build(owner, posts(), 13, 13, 16, 13)
		assert_equal(click_among_others("grid_block_posts", player, what), "", what)
		local rows = ring_rows(11, 11, 25, 25)
		put(rows, 16, 9, "4")
		put(rows, 16, 10, "5")
		put(rows, 11, 11, "6AAA812A8.2AAAC")
		put(rows, 13, 13, "2AA8")
		put(rows, 25, 13, "1")
		put(rows, 25, 14, "4")
		put(rows, 11, 15, "1")
		put(rows, 11, 16, ".")
		put(rows, 25, 16, "1")
		put(rows, 11, 17, "4")
		put(rows, 25, 17, "4")
		assert_rails(rows, what)

		if (player.nr == public_player.nr) {
			// The game lets the public player remove the signal of a company with its own posts.
			build_sign(owner, wt_rail, 14, 11)
		}
		assert_equal(click_among_others("grid_clear_posts", player, what), "", what + ", removed")
		rows = empty_rows()
		put(rows, 16, 9, "4")
		put(rows, 16, 10, "5")
		put(rows, 16, 11, "1")
		put(rows, 13, 13, "2AA8")
		put(rows, 25, 14, "4")
		put(rows, 25, 15, "5")
		put(rows, 25, 16, "1")
		assert_rails(rows, what + ", removed")
		// The public player may take the posts under every marker.
		assert_equal(has_own_posts(player, ground(11, 20)), player.nr != public_player.nr, what + ", posts under the marker")
	}
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	world.create_player(2, 1)
	company.book_cash(100000000000)
	run_tests([test_roads, test_shared_road, test_stops, test_station, test_posts])
}
