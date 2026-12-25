// Tests the tool that removes the border posts of a grid. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: remove border posts"
scenario.author = "grids"
scenario.version = "1"

// Two blocks with a ring, a road out of it with posts, two posts inside a block, and a platform on
// the ring.
function make_posts()
{
	foreach (y in [13, 25]) {
		assert_equal(work(pl, ground(13, y)), null, "roads")
	}
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(24, 18), ground(38, 18), road, true, true), null, "road out")
	load_tool("grid_block_posts")
	foreach (pos in [[13, 13], [13, 25], [25, 18]]) {
		assert_equal(work(pl, ground(pos[0], pos[1])), null, "posts")
	}
	local posts = way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
	assert_equal(command_x.build_way(pl, ground(14, 13), ground(15, 13), posts, true), null, "posts inside")
	local platform = building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)[0]
	assert_equal(command_x.build_station(pl, ground(15, 11), platform), null, "platform")
	assert_equal(shown_news(), "", "posts, news")
}

function test_remove()
{
	make_posts()
	load_tool("grid_clear_posts")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "preview, result")
	// The ring has 80 tiles. One of them is a road, and one has the platform. Two more are inside.
	assert_equal(shown_news(), "[Remove border posts: about 80 credits (18,18)]", "preview, news")
	assert_map_unchanged(before, money, "preview")

	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "result")
	assert_equal(shown_news(), "", "news")
	// in 1/100 credits
	assert_equal(money - pl.get_current_net_wealth(), 8000, "cost")
	// only the posts along the road outside the ring
	local rows = empty_rows()
	put(rows, 26, 17, "2AAAAAAAAAA8")
	put(rows, 26, 19, "2AAAAAAAAAA8")
	assert_rails(rows, "posts")
	assert_equal(ground(15, 11).get_halt() != null, true, "platform")
	assert_equal(has_own_posts(pl, ground(15, 11)), true, "posts under the platform")
	assert_second_click(13, 13, 0, "posts")

	news.clear()
	assert_equal(work(pl, ground(1, 1)), null, "no roads, result")
	assert_equal(shown_news(), "[Click a block of a city's grid (6,6)]", "no roads, news")
	// a block that does not fit on the map
	assert_second_click(37, 1, 0, "map edge")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_remove])
}
