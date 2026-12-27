// Tests the border post tool next to cliffs as high as the game allows. The map is the flat
// one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts next to cliffs"
scenario.author = "grids"
scenario.version = "1"

// A town in the block at (12,12), and a tile 5 levels high beside two corners of its ring. A
// tile next to it cannot go down to height 0.
function make_cliffs()
{
	found_town(12, 12)
	// Posts can reach (25,25) with a ramp up to the west.
	raise(25, 25, 1)
	raise(24, 25, 2)
	raise(23, 25, 2)
	raise(26, 24, 1)
	raise(27, 25, 1)
	raise(26, 26, 1)
	raise(26, 25, 5)
	// Both neighbours of (11,11) on the ring are at height 0, so posts cannot reach it.
	raise(11, 11, 2)
	raise(9, 11, 1)
	raise(10, 10, 1)
	raise(10, 12, 1)
	raise(10, 11, 5)
}

// The height and slope of a tile, and whether it has posts.
function post_tile(x, y)
{
	local tile = ground(x, y)
	return tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail)
}

function test_cliffs()
{
	make_cliffs()
	load_tool("grid_block_posts")
	news.clear()
	assert_equal(click_posts(13, 13, "click"), null, "result")
	assert_equal(post_tile(25, 25), "1/" + dir.to_slope(dir.west) + " true", "the corner with a ramp")
	assert_equal(post_tile(11, 11), "2/0 false", "the corner that stays open")
	local open = "[Tiles where the city can still get out: 1 (18,18)]"
	assert_equal(shown_news(), open, "news")

	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "second click, result")
	assert_equal(shown_news(), open, "second click, news")
	assert_map_unchanged(before, money, "second click")
}

// The preview marks only the tiles that get posts, and says how many others stay open. After
// test_cliffs, (11,11) is the only open tile.
function test_preview_of_open_tiles()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(25, 19), ground(25, 21), "" + wt_rail), null, "open the ring")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "preview, result")
	assert_equal(marked_tiles(), "(25,20)", "preview, marked tiles")
	assert_equal(shown_news(), "[Border posts: about 1 credits. Tiles where the city can still get out: 1 (18,18)]", "preview, news")
	assert_map_unchanged(before, money, "preview")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_cliffs, test_preview_of_open_tiles])
}
