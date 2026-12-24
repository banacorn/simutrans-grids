// Tests the border post tool around the grid of a town that no road leaves. The map is the
// flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts around a grid"
scenario.author = "grids"
scenario.version = "1"

// The rows of the map with only a ring of posts. (left,top) is its first tile, and
// (right,bottom) its last one.
function ring_rows(left, top, right, bottom)
{
	local rows = empty_rows()
	local across = ""
	for (local x = left + 1; x < right; x++) {
		across += "A"
	}
	put(rows, left, top, "6" + across + "C")
	for (local y = top + 1; y < bottom; y++) {
		put(rows, left, y, "5")
		put(rows, right, y, "5")
	}
	put(rows, left, bottom, "3" + across + "9")
	return rows
}

function test_ring()
{
	found_town(12, 12)
	load_tool("grid_posts")
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "one block, result")
	assert_equal(shown_news(), "", "one block, news")
	assert_posts(ring_rows(11, 11, 25, 25), "one block")
	assert_second_click(13, 13, 0, "one block")

	// The ring opens for one more block, and then goes around both. The corners keep their
	// posts, because they are on the larger ring too.
	assert_equal(command_x(tool_remove_way).work(pl, ground(25, 11), ground(25, 25), "" + wt_rail), null, "open the ring")
	load_tool("grid_roads")
	assert_equal(work(pl, ground(25, 13)), null, "second block, roads")
	load_tool("grid_posts")
	assert_equal(work(pl, ground(25, 13)), null, "two blocks, result")
	assert_posts(ring_rows(11, 11, 37, 25), "two blocks")
	assert_second_click(13, 13, 0, "two blocks")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_ring])
}
