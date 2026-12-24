// Tests the border post tool on land that is not flat. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts on slopes"
scenario.author = "grids"
scenario.version = "1"

// All markers on the map, row by row.
function labels()
{
	local list = ""
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local label = ground(x, y).find_object(mo_label)
			if (label != null) list += "(" + x + "," + y + ")@" + label.get_owner().nr
		}
	}
	return list
}

// A town in the block at (12,12). On its ring, (18,11) is one level higher than the tiles
// around it, and the ramps on (25,15) and (25,18) lead to two higher tiles between them.
function make_land()
{
	found_town(12, 12)
	raise(18, 11, 1)
	raise(25, 16, 1)
	raise(25, 17, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 15), dir.to_slope(dir.south)), null, "first ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), dir.to_slope(dir.north)), null, "second ramp")
	local heights = ""
	for (local y = 14; y <= 19; y++) {
		heights += ground(25, y).z + "/" + ground(25, y).get_slope() + " "
	}
	assert_equal(heights, "0/0 0/" + dir.to_slope(dir.south) + " 1/0 1/0 0/" + dir.to_slope(dir.north) + " 0/0 ", "ramps")
	load_tool("grid_posts")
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

// A click with Ctrl marks the ring and shows the price, and builds nothing.
function test_preview()
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "preview, result")
	assert_map_unchanged(before, money, "preview")
	// 55 tiles with posts for 1 credit each, and a marker for 1000
	assert_equal(shown_news(), "[Border posts: about 1,055 credits (18,18)]", "preview, news")
	local ring = ""
	for (local y = 11; y <= 25; y++) {
		for (local x = 11; x <= 25; x++) {
			if (x == 11 || x == 25 || y == 11 || y == 25) ring += "(" + x + "," + y + ")"
		}
	}
	assert_equal(marked_tiles(), ring, "preview, marked tiles")

	// The game removes the markers after a pause, and then calls init.
	markers.clear()
	init(pl)
	assert_equal(marked_tiles(), "", "after init, marked tiles")
	step()
	assert_equal(marked_tiles(), ring, "after init and step, marked tiles")

	news.clear()
	assert_equal(work(pl, ground(1, 1), ctrl_pressed), null, "preview without roads, result")
	assert_equal(shown_news(), "[Click a block of a city's grid (6,6)]", "preview without roads, news")
	step()
	assert_equal(marked_tiles(), "", "preview without roads, marked tiles")
	assert_map_unchanged(before, money, "preview without roads")
}

function test_steep()
{
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "result")
	assert_equal(shown_news(), "", "news")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAA8.2AAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
		put(rows, 25, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAA9")
	assert_posts(rows, "steep land")
	assert_equal(labels(), "(18,11)@" + pl.nr, "markers")
	assert_second_click(13, 13, 0, "steep land")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	make_land()
	run_tests([test_preview, test_steep])
}
