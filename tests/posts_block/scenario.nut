// Tests the border post tool of a block on blocks of a grid without a town. The map is the flat
// one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts of a block"
scenario.author = "grids"
scenario.version = "1"

// Click the block at (left,top) with the tool. The news line stays empty.
function click_block(left, top, what)
{
	news.clear()
	assert_equal(click_posts(left + 1, top + 1, what), null, what + ", result")
	assert_equal(shown_news(), "", what + ", news")
}

function test_blocks()
{
	assert_equal(work(pl, ground(13, 13)), null, "one block, roads")
	raise(18, 11, 1)

	load_tool("grid_block_posts")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "preview, result")
	// 56 tiles with posts for 1 credit each, and one change of the land for 2000
	assert_equal(shown_news(), "[Border posts: about 2,056 credits (18,18)]", "preview, news")
	assert_map_unchanged(before, money, "preview")
	local ring = ""
	for (local y = 11; y <= 25; y++) {
		for (local x = 11; x <= 25; x++) {
			if (x == 11 || x == 25 || y == 11 || y == 25) ring += "(" + x + "," + y + ")"
		}
	}
	assert_equal(marked_tiles(), ring, "preview, marked tiles")

	click_block(12, 12, "one block")
	assert_posts(ring_rows(11, 11, 25, 25), "one block")
	assert_second_click(13, 13, 0, "one block")

	// Two more blocks make an L. A click on each of them closes the ring around all three.
	load_tool("grid_roads")
	foreach (block in [[24, 12], [12, 24]]) {
		assert_equal(work(pl, ground(block[0] + 1, block[1] + 1)), null, "three blocks, roads")
	}
	load_tool("grid_block_posts")
	click_block(24, 12, "block to the right")
	click_block(12, 24, "block below")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAAAAAAAAAAAAAAAAAAAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
		put(rows, 37, y, "5")
	}
	put(rows, 11, 25, "5")
	put(rows, 25, 25, "6AAAAAAAAAAA9")
	for (local y = 26; y <= 36; y++) {
		put(rows, 11, y, "5")
		put(rows, 25, y, "5")
	}
	put(rows, 11, 37, "3AAAAAAAAAAAAA9")
	assert_posts(rows, "three blocks")
	foreach (block in [[12, 12], [24, 12], [12, 24]]) {
		assert_second_click(block[0] + 1, block[1] + 1, 0, "three blocks, (" + block[0] + "," + block[1] + ")")
	}
}

// The block in the middle of nine has no side that faces outward.
function test_middle_block()
{
	load_tool("grid_roads")
	foreach (top in [0, 12, 24]) {
		foreach (left in [0, 12, 24]) {
			assert_equal(work(pl, ground(left + 1, top + 1)), null, "nine blocks, roads")
		}
	}
	load_tool("grid_block_posts")
	assert_second_click(13, 13, 0, "middle block")
	// a block that does not fit on the map
	assert_second_click(37, 1, 0, "map edge")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_blocks, test_middle_block])
}
