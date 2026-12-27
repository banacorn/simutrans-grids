// Tests the border post tool of a block in areas with roads outside the grid. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts along a road"
scenario.author = "grids"
scenario.version = "1"

// Click the tile at (x,y) with the tool. The news line shows only the text.
function click_tile(x, y, text, what)
{
	news.clear()
	assert_equal(click_posts(x, y, what), null, what + ", result")
	assert_equal(shown_news(), text, what + ", news")
}

// A click on the tile at (x,y) changes nothing, and the news line shows only the text.
function assert_nothing_built(x, y, text, what)
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	click_tile(x, y, text, what)
	assert_map_unchanged(before, money, what)
}

// A click does all roads in an area of 7x7 tiles, wherever it is in that area. The town in the
// grid counts as reaching past its ring, which does not stop a click.
function test_road()
{
	found_town(0, 0)
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(12, 6), ground(38, 6), road, true, true), null, "road out")
	assert_equal(command_x.build_road(pl, ground(16, 2), ground(18, 2), road, true, true), null, "loose road")
	local roads = []
	for (local y = 0; y < 40; y++) {
		roads.append(road_row(y))
	}

	load_tool("grid_block_posts")
	click_tile(1, 1, "", "block")
	click_tile(15, 4, "", "first area")
	local rows = empty_rows()
	// the ring, which the edges of the map cut off, open at (13,6)
	put(rows, 13, 0, "4")
	foreach (y in [1, 2, 3, 4, 8, 9, 10, 11, 12]) {
		put(rows, 13, y, "5")
	}
	put(rows, 0, 13, "2AAAAAAAAAAAA9")
	// both sides of the road tiles from x = 13 to 18, and the corners after them
	put(rows, 13, 5, "3AAAAA8")
	put(rows, 13, 7, "6AAAAA8")
	// around the loose road
	put(rows, 15, 1, "6AAAC")
	put(rows, 15, 2, "5...5")
	put(rows, 15, 3, "3AAA9")
	assert_posts(rows, "first area")
	assert_second_click(15, 4, 0, "first area")

	// the next area
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(21, 3), ctrl_pressed), null, "preview, result")
	assert_equal(shown_news(), "[Border posts: about 12 credits (18,6)]", "preview, news")
	assert_map_unchanged(before, money, "preview")
	click_tile(21, 3, "", "second area")
	put(rows, 13, 5, "3AAAAAAAAAAA8")
	put(rows, 13, 7, "6AAAAAAAAAAA8")
	assert_posts(rows, "second area")

	// The area at the edge of the map, with the end of the road. The middle of its block is outside
	// the map, so the news line goes to the nearest tile.
	news.clear()
	assert_equal(work(pl, ground(37, 2), ctrl_pressed), null, "map edge, preview, result")
	assert_equal(shown_news(), "[Border posts: about 11 credits (39,6)]", "map edge, preview, news")
	click_tile(37, 2, "", "map edge")
	put(rows, 35, 5, "2AAAC")
	put(rows, 39, 6, "5")
	put(rows, 35, 7, "2AAA9")
	assert_posts(rows, "map edge")
	assert_roads(roads, "map edge")

	assert_nothing_built(30, 30, "[Click a block of the grid or an area with a road outside it (30,30)]", "empty land")
}

// The road leads to a town without a grid, whose street is on row 30. Posts there would keep that
// town from growing.
function test_other_city()
{
	local hall = ground(6, 28)
	assert_equal(command_x(tool_add_city).work(player_x(1), hall), null, "second town")
	local town = hall.find_object(mo_building).get_city()
	town.set_citygrowth_enabled(false)
	assert_equal(road_row(30), ".....2AA8...............................", "street of the second town")
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(8, 30), ground(30, 30), road, true, true), null, "road to the second town")
	click_tile(12, 30, "", "road to the second town")
	assert_equal(posts_in_town(town), "", "posts in the second town")
	foreach (y in [29, 31]) {
		assert_equal(has_own_posts(pl, ground(12, y)), true, "posts on (12," + y + ")")
	}
	// the area of its street
	click_tile(7, 30, "", "street of the second town")
	assert_equal(posts_in_town(town), "", "posts in the second town after a click on its street")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_road, test_other_city])
}
