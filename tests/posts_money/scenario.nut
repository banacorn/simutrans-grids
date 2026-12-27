// Tests what the border post tool does without the money for a whole click. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts without the money for all of a click"
scenario.author = "grids"
scenario.version = "1"

// The tile (18,11) of the ring is one level too high and has a marker. The money is enough for the change
// of the land, which costs 200000 in 1/100 credits, but not for the marker too. So the land stays.
function test_marker()
{
	assert_equal(work(pl, ground(13, 13)), null, "roads")
	load_tool("grid_block_posts")
	assert_equal(click_posts(13, 13, "ring"), null, "ring")
	assert_equal(command_x(tool_remove_way).work(pl, ground(17, 11), ground(19, 11), "" + wt_rail), null, "open the ring")
	raise(18, 11, 1)
	assert_equal(label_x.create(ground(18, 11), pl, "north"), null, "marker")
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(250000 - wealth)
	news.clear()
	assert_equal(click_posts(13, 13, "part of the money"), null, "part of the money, result")
	local left = pl.get_current_net_wealth()
	pl.book_cash(wealth - 250000)
	assert_equal(left, 250000, "part of the money, net wealth")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "part of the money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "1 false", "part of the money, tile")

	news.clear()
	assert_equal(click_posts(13, 13, "all of the money"), null, "all of the money, result")
	assert_equal(shown_news(), "", "all of the money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "0 true", "all of the money, tile")
	assert_equal(ground(18, 11).find_object(mo_label).get_text(), "north", "all of the money, marker")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_marker])
}
