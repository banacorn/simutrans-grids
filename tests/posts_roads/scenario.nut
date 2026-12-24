// Tests the border post tool on the roads outside the grid of a town. The map is the flat
// one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts along roads"
scenario.author = "grids"
scenario.version = "1"

// The town counts as standing on (4,5), and its reach is (12 + 12 + 6) / 2 + 10 + 4 = 29
// tiles. So the last road tile with posts is at x = 33.
function test_roads()
{
	found_town(0, 0)
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(12, 6), ground(38, 6), road, true, true), null, "road out")
	assert_equal(command_x.build_road(pl, ground(20, 20), ground(24, 20), road, true, true), null, "loose road")
	local roads = []
	for (local y = 0; y < 40; y++) {
		roads.append(road_row(y))
	}

	load_tool("grid_posts")
	news.clear()
	assert_equal(work(pl, ground(1, 1)), null, "result")
	assert_equal(shown_news(), "", "news")

	local rows = empty_rows()
	// the ring, which the edges of the map cut off, open at (13,6)
	put(rows, 13, 0, "4")
	foreach (y in [1, 2, 3, 4, 8, 9, 10, 11, 12]) {
		put(rows, 13, y, "5")
	}
	put(rows, 0, 13, "2AAAAAAAAAAAA9")
	// both sides of the road out, from x = 13 to 34
	put(rows, 13, 5, "3AAAAAAAAAAAAAAAAAAAA8")
	put(rows, 13, 7, "6AAAAAAAAAAAAAAAAAAAA8")
	// around the loose road
	put(rows, 19, 19, "6AAAAAC")
	put(rows, 19, 20, "5.....5")
	put(rows, 19, 21, "3AAAAA9")
	assert_posts(rows, "roads")
	assert_roads(roads, "roads")
	assert_second_click(1, 1, 0, "roads")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_roads])
}
