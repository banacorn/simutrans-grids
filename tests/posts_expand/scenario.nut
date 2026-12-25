// Tests the grid road tool on a new block beside a town that has border posts. The map is the
// flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: a new block over border posts"
scenario.author = "grids"
scenario.version = "1"

// A town in the block at (12,12) with a ring of posts. On the side of the new block, the ring
// goes over a hill at (25,19) with a ramp on both sides.
function make_land()
{
	found_town(12, 12)
	raise(25, 19, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), dir.to_slope(dir.south)), null, "first ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 20), dir.to_slope(dir.north)), null, "second ramp")
	load_tool("grid_posts")
	assert_equal(work(pl, ground(13, 13)), null, "posts of the town")
}

// The price in the preview counts the posts that a click would remove: 76 credits for the roads,
// 13 for the posts and 2000 for one change of the land. The posts stay.
function test_preview()
{
	load_tool("grid_roads")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(preview(25, 13), "null: Grid block: about 2,089 credits (30,18)", "preview")
	assert_map_unchanged(before, money, "preview")
}

// A click takes the posts off the new block and builds all its roads. One of them needs the tile
// of the first ramp flat. Then the ring goes around both blocks.
function test_new_block()
{
	load_tool("grid_roads")
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(25, 13)), null, "new block, result")
	local cost = money - pl.get_current_net_wealth()
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0.")
	land[7] = "0.1.0.0.0.0.0.0.0.0.0.0.0."
	land[8] = "0.0n0.0.0.0.0.0.0.0.0.0.0."
	assert_block(24, 12, land, "new block")
	assert_equal(shown_news(), "", "new block, news")
	// in 1/100 credits: 76 for the roads, 13 for the posts and 2000 for one change of the land
	assert_equal(cost, 208900, "new block, cost")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAAAAAAAAAA8")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAA8")
	assert_posts(rows, "new block")

	load_tool("grid_posts")
	news.clear()
	assert_equal(work(pl, ground(25, 13)), null, "two blocks, result")
	assert_equal(shown_news(), "", "two blocks, news")
	put(rows, 11, 11, "6AAAAAAAAAAAAAAAAAAAAAAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 37, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAAAAAAAAAAAAAA9")
	assert_posts(rows, "two blocks")
	assert_second_click(13, 13, 0, "two blocks")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	make_land()
	run_tests([test_preview, test_new_block])
}
