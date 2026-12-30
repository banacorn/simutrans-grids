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

// A preview of the tile at (x,y) shows only the text, and changes nothing. Then a click removes the
// posts for the price, in 1/100 credits, and the news line stays empty.
function remove_at(x, y, text, price, what)
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(x, y), ctrl_pressed), null, what + ", preview, result")
	assert_equal(shown_news(), text, what + ", preview, news")
	assert_map_unchanged(before, money, what + ", preview")
	news.clear()
	assert_equal(click_posts(x, y, what), null, what + ", result")
	assert_equal(shown_news(), "", what + ", news")
	assert_equal(money - pl.get_current_net_wealth(), price, what + ", cost")
}

function test_remove()
{
	make_posts()
	load_tool("grid_clear_posts")
	// An area outside the grid, with the posts on both sides of the road. The ring stays closed.
	remove_at(28, 21, "[Remove border posts: about 12 credits (30,18)]", 1200, "area")
	local rows = ring_rows(11, 11, 25, 37)
	put(rows, 25, 17, "1")
	put(rows, 25, 18, ".")
	put(rows, 25, 19, "4")
	put(rows, 14, 13, "28")
	assert_rails(rows, "area")

	// The ring of the block has 40 tiles, because its lower corners are on the sides of the block below. One of them is the road, and one
	// has the platform. Two more posts are inside. The ring of the block below stays.
	remove_at(13, 13, "[Remove border posts: about 41 credits (18,18)]", 4100, "block")
	rows = empty_rows()
	put(rows, 11, 25, "4")
	put(rows, 25, 25, "4")
	for (local y = 26; y <= 36; y++) {
		put(rows, 11, y, "5")
		put(rows, 25, y, "5")
	}
	put(rows, 11, 37, "3AAAAAAAAAAAAA9")
	assert_rails(rows, "block")
	assert_equal(ground(15, 11).get_halt() != null, true, "platform")
	assert_equal(has_own_posts(pl, ground(15, 11)), true, "posts under the platform")

	assert_second_click(28, 21, 0, "area")
	assert_second_click(13, 13, 0, "block")
	assert_second_click(1, 1, 0, "nothing to remove")
	assert_second_click(37, 1, 0, "map edge")
}

// Three areas in a row have posts along one road. A click on the middle one takes only its posts,
// and those that its neighbours share with it.
function test_beside()
{
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(8, 3), ground(34, 3), road, true, true), null, "road")
	load_tool("grid_block_posts")
	foreach (x in [13, 19, 25]) {
		assert_equal(click_posts(x, 3, "posts at " + x), null, "posts at " + x + ", result")
	}
	foreach (y in [2, 4]) {
		assert_equal(rail_row(y), "...........2AAAAAAAAAAAAAAAAAAA8........", "posts, row " + y)
	}
	load_tool("grid_clear_posts")
	assert_equal(click_posts(19, 3, "middle area"), null, "middle area, result")
	foreach (y in [2, 4]) {
		assert_equal(rail_row(y), "...........2AAAA8.........2AAAA8........", "middle area, row " + y)
	}
}

// A click that removes the posts of a block takes about as many operations as one that builds them.
function test_few_operations_block()
{
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(13, 13)), null, "posts, result")
	load_tool("grid_clear_posts")
	local money = pl.get_current_net_wealth()
	local used = count_operations(@() work(pl, ground(13, 13)))
	assert_equal(money - pl.get_current_net_wealth(), 3900, "block, cost")
	assert_equal(used < 10000, true, "block, fewer than 10000 operations and not " + used)
}

// The same for an area outside the grid. This test needs the road and the posts of test_beside.
function test_few_operations_area()
{
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(19, 3)), null, "posts, result")
	load_tool("grid_clear_posts")
	local used = count_operations(@() work(pl, ground(19, 3)))
	foreach (y in [2, 4]) {
		assert_equal(rail_row(y), "...........2AAAA8.........2AAAA8........", "area, row " + y)
	}
	assert_equal(used < 6000, true, "area, fewer than 6000 operations and not " + used)
}

// The outer roads belong to the block, so a click on it also takes the posts in their gaps.
function test_outer_roads()
{
	local remover = command_x(tool_remover)
	local posts = way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
	// a gap of two tiles on each side of the block
	foreach (gap in [[14, 12, 15, 12], [14, 24, 15, 24], [12, 14, 12, 15], [24, 14, 24, 15]]) {
		local first = ground(gap[0], gap[1])
		local last = ground(gap[2], gap[3])
		foreach (tile in [first, last]) assert_equal(remover.work(pl, tile), null, "remove a road")
		assert_equal(command_x.build_way(pl, first, last, posts, true), null, "posts in the gap")
	}
	assert_equal(rail_row(12), "..............28........................", "posts, row 12")
	assert_equal(rail_row(14), "............4...........4...............", "posts, row 14")
	assert_equal(rail_row(15), "............1...........1...............", "posts, row 15")
	assert_equal(rail_row(24), "..............28........................", "posts, row 24")

	assert_equal(work(pl, ground(13, 13)), null, "outer roads, result")
	for (local y = 12; y <= 24; y++) {
		assert_equal(rail_row(y), "........................................", "outer roads, row " + y)
	}
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_remove, test_beside, test_few_operations_block, test_few_operations_area, test_outer_roads])
}
