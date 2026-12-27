// Tests the border post tool of a block on single tiles between roads, which posts can reach only
// in a click on the piece beside them. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: single tiles between roads"
scenario.author = "grids"
scenario.version = "1"

// Click the tile at (x,y) with the tool. The news line tells of no open tile.
function click_tile(x, y, what)
{
	news.clear()
	assert_equal(click_posts(x, y, what), null, what + ", result")
	assert_equal(shown_news(), "", what + ", news")
}

function assert_has_posts(x, y, what)
{
	assert_equal(has_own_posts(pl, ground(x, y)), true, what + ", posts on (" + x + "," + y + ")")
}

// Build the roads, each as [x, y, x, y] of its ends.
function build_roads(lines)
{
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	foreach (line in lines) {
		assert_equal(command_x.build_road(pl, ground(line[0], line[1]), ground(line[2], line[3]), road, true, true), null, "road")
	}
}

// The road bends on the corner of an area. The tile across the corner lost its posts, and the tiles
// beside it still have theirs. A second click puts them back.
function test_lost_corner()
{
	build_roads([[26, 30, 30, 30], [30, 30, 30, 26]])
	load_tool("grid_block_posts")
	click_tile(27, 27, "bend")
	assert_equal(command_x(tool_remove_way).work(pl, ground(31, 31), ground(31, 31), "" + wt_rail), null, "remove the corner")
	click_tile(27, 27, "bend, second click")
	assert_has_posts(31, 31, "bend, second click")
}

// Roads leave the block on both sides of the ring tiles (25,11) and (25,19).
function test_ring()
{
	load_tool("grid_roads")
	assert_equal(work(pl, ground(13, 13)), null, "grid block")
	build_roads([[24, 12, 24, 4], [24, 12, 34, 12], [24, 18, 34, 18], [24, 20, 34, 20]])
	load_tool("grid_block_posts")
	click_tile(13, 13, "block")
	click_tile(26, 8, "area at the corner")
	assert_has_posts(25, 11, "area at the corner")
	click_tile(26, 21, "area on the side")
	assert_has_posts(25, 19, "area on the side")
}

// Two side roads leave a road on the outer line of an area, on both sides of (7,30).
function test_side_roads()
{
	build_roads([[6, 26, 6, 34], [6, 29, 10, 29], [6, 31, 10, 31]])
	load_tool("grid_block_posts")
	click_tile(3, 27, "upper area")
	click_tile(3, 33, "lower area")
	click_tile(9, 27, "area with the side roads")
	assert_has_posts(7, 30, "area with the side roads")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_lost_corner, test_ring, test_side_roads])
}
