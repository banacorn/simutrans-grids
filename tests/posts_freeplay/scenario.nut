// Tests the border post tool in the free play mode, in which a player without money can still
// build. scripts/test.sh switches the mode on. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts in free play"
scenario.author = "grids"
scenario.version = "1"

// A town in the block at (12,12), a high tile with a marker on its ring, and a player in debt.
function test_debt()
{
	found_town(12, 12)
	raise(18, 11, 1)
	assert_equal(label_x.create(ground(18, 11), pl, "north"), null, "marker")
	load_tool("grid_posts")
	pl.book_cash(-10000 - pl.get_current_net_wealth())
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "debt, result")
	assert_equal(shown_news(), "", "debt, news")
	local tile = ground(18, 11)
	assert_equal(tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail), "0/0 true", "debt, the high tile")
	assert_equal(tile.find_object(mo_label).get_text(), "north", "debt, text of the marker")
	// in 1/100 credits: 56 tiles with posts for 100 each, one change of the land for 200000 and
	// the marker for 10000
	assert_equal(pl.get_current_net_wealth(), -225600, "debt, net wealth")
	assert_second_click(13, 13, 0, "debt")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the town
	pl.book_cash(100000000000)
	run_tests([test_debt])
}
