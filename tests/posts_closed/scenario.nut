// Tests that a click with the grid road tool that takes border posts off a block says that the border
// is open only if it is. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: closed border after a road click"
scenario.author = "grids"
scenario.version = "1"

// Lay border posts of the player from (x,y) to the tile on its right.
function lay_posts(x, y)
{
	local posts = way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
	assert_equal(command_x.build_way(pl, ground(x, y), ground(x + 1, y), posts, true), null, "posts on (" + x + "," + y + ")")
}

// Click the tile at (x,y) with the road tool. It takes the posts on (post_x,post_y) off.
function click_roads(x, y, post_x, post_y, expected, what)
{
	assert_equal(ground(post_x, post_y).has_way(wt_rail), true, what + ", posts before the click")
	load_tool("grid_roads")
	news.clear()
	assert_equal(click_in_reach(x, y, block_reach(x, y), what), null, what + ", result")
	assert_equal(ground(post_x, post_y).has_way(wt_rail), false, what + ", posts after the click")
	assert_equal(shown_news(), expected, what + ", news")
}

// The new block fills the hole between four others, so none of its sides faces outward. The posts
// are those of the upper block, on its lower side.
function test_hole()
{
	foreach (pos in [[13, 1], [1, 13], [25, 13], [13, 25]]) {
		assert_equal(work(pl, ground(pos[0], pos[1])), null, "hole, roads")
	}
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(13, 1)), null, "hole, posts")
	click_roads(13, 13, 14, 13, "", "hole")
}

// The block has posts on both sides that face outward, and two more between its roads.
function test_closed()
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(25, 25)), null, "closed, roads")
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(25, 25)), null, "closed, posts")
	lay_posts(26, 25)
	click_roads(25, 25, 26, 25, "", "closed")
}

// A road goes out through the right side of the block. It is not the road of a block there.
function test_road_out()
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(25, 1)), null, "road out, roads")
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(36, 6), ground(39, 6), road, true, true), null, "road out")
	lay_posts(26, 1)
	click_roads(25, 1, 26, 1, "[The border is open at this block. Close it with \"Grid block: border posts\" (30,6)]", "road out")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_hole, test_closed, test_road_out])
}
