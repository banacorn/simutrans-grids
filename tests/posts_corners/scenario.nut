// Tests that the border post tool of a block leaves a corner to the piece beside it if only that
// one can join it. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: corners of border posts"
scenario.author = "grids"
scenario.version = "1"

// Click the tile at (x,y) with the tool. The news line tells of no open tile.
function click_tile(x, y, what)
{
	news.clear()
	assert_equal(click_posts(x, y, what), null, what + ", result")
	assert_equal(shown_news(), "", what + ", news")
}

// The line between two blocks goes on as a road to the left. So the corner (11,11) of the lower
// block has no free tile of its own ring beside it. It is on the left side of the upper block.
function test_ring_corner()
{
	foreach (y in [1, 13]) {
		assert_equal(work(pl, ground(13, y)), null, "roads")
	}
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(12, 12), ground(4, 12), road, true, true), null, "road to the left")
	load_tool("grid_block_posts")
	click_tile(13, 13, "lower block")
	click_tile(13, 1, "upper block")
	assert_equal(has_own_posts(pl, ground(11, 11)), true, "posts on (11,11)")
}

// Two roads cross at (30,30), the corner that four areas share. In a click on the area above and to
// the left of it, (31,31) has only these roads beside it. The area across the corner has it too.
function test_area_corner()
{
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	foreach (line in [[30, 26, 30, 34], [26, 30, 34, 30]]) {
		assert_equal(command_x.build_road(pl, ground(line[0], line[1]), ground(line[2], line[3]), road, true, true), null, "roads that cross")
	}
	click_tile(27, 27, "first area")
	click_tile(33, 33, "area across the corner")
	assert_equal(has_own_posts(pl, ground(31, 31)), true, "posts on (31,31)")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_ring_corner, test_area_corner])
}
