// Tests the border post tool of a block on roads outside the grid. The map is the flat one of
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
	assert_equal(work(pl, ground(x, y)), null, what + ", result")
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

// The town in the grid counts as reaching past its ring, which does not stop a click.
function test_road()
{
	found_town(0, 0)
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(12, 6), ground(38, 6), road, true, true), null, "road out")
	local roads = []
	for (local y = 0; y < 40; y++) {
		roads.append(road_row(y))
	}

	load_tool("grid_block_posts")
	click_tile(1, 1, "", "block")
	click_tile(13, 6, "", "first click")
	local rows = empty_rows()
	// the ring, which the edges of the map cut off, open at (13,6)
	put(rows, 13, 0, "4")
	foreach (y in [1, 2, 3, 4, 8, 9, 10, 11, 12]) {
		put(rows, 13, y, "5")
	}
	put(rows, 0, 13, "2AAAAAAAAAAAA9")
	// both sides of the road tiles from x = 13 to 24, and the corners after them
	put(rows, 13, 5, "3AAAAAAAAAAA8")
	put(rows, 13, 7, "6AAAAAAAAAAA8")
	assert_posts(rows, "first click")
	assert_second_click(13, 6, 0, "first click")

	// a click after the finished part goes on from there
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(25, 6), ctrl_pressed), null, "preview, result")
	assert_equal(shown_news(), "[Border posts: about 24 credits (30,6)]", "preview, news")
	assert_map_unchanged(before, money, "preview")
	click_tile(25, 6, "", "second click")
	put(rows, 13, 5, "3AAAAAAAAAAAAAAAAAAAAAAA8")
	put(rows, 13, 7, "6AAAAAAAAAAAAAAAAAAAAAAA8")
	assert_posts(rows, "second click")
	assert_roads(roads, "second click")

	assert_nothing_built(30, 30, "[Click a block of the grid or a road outside it (30,30)]", "empty land")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_road])
}
