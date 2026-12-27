// Tests that the border post tool pays for few changes of the land. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: few changes of the land for border posts"
scenario.author = "grids"
scenario.version = "1"

// Two tiles side by side are three levels higher than the ring and slope across it. Each becomes flat
// with one change of the land, and they join each other. Joining each of them to the ring would take four.
function test_high_slopes()
{
	assert_equal(work(pl, ground(13, 13)), null, "roads")
	foreach (y in [18, 19]) {
		raise(25, y, 3)
		assert_equal(command_x.set_slope(player_x(1), ground(25, y), dir.to_slope(dir.east)), null, "slope")
	}
	load_tool("grid_block_posts")
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "click"), null, "result")
	// in 1/100 credits: two changes for 200000 each and 56 tiles with posts for 100 each
	assert_equal(wealth - pl.get_current_net_wealth(), 405600, "cost")
	assert_equal(shown_news(), "", "news")
	assert_posts(rows_with_step(), "posts")
	local land = ""
	for (local y = 17; y <= 20; y++) {
		land += ground(25, y).z + "/" + ground(25, y).get_slope() + " "
	}
	assert_equal(land, "0/0 3/0 3/0 0/0 ", "land")
	assert_second_click(13, 13, 0, "second click")
}

// The rows of the ring around the block at (12,12). No posts lead from (25,18) and (25,19) to the lower
// tiles beside them.
function rows_with_step()
{
	local rows = ring_rows(11, 11, 25, 25)
	put(rows, 25, 17, "1")
	put(rows, 25, 18, "4")
	put(rows, 25, 19, "1")
	put(rows, 25, 20, "4")
	return rows
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_high_slopes])
}
