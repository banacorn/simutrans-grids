// Tests the train station tool in a block that has border posts of the player on its track tiles.
// The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: a train station over border posts"
scenario.author = "grids"
scenario.version = "1"

// The border posts of pak192.comic.
function posts_desc()
{
	return way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
}

// Posts with a signal on them, and posts with a marker of another player, stay. So on a track tile
// they are in the way, and the tool stays silent.
function test_posts_in_the_way()
{
	assert_equal(command_x.build_way(pl, ground(15, 14), ground(17, 14), posts_desc(), true), null, "posts")
	local signal = sign_desc_x.get_available_signs(wt_rail).filter(@(i, sign) sign.is_signal())[0]
	assert_equal(command_x.build_sign_at(pl, ground(16, 14), signal), null, "signal")
	load_tool("grid_station")
	assert_refused(12, 12, null, "posts with a signal")
	assert_equal(command_x(tool_remover).work(pl, ground(16, 14)), null, "remove the signal")

	assert_equal(label_x.create(ground(16, 14), player_x(1), "public"), null, "marker of the public player")
	assert_refused(12, 12, null, "posts with a marker of another player")
	assert_equal(command_x(tool_remover).work(player_x(1), ground(16, 14)), null, "remove the marker")
	assert_equal(command_x(tool_remove_way).work(pl, ground(15, 14), ground(17, 14), "" + wt_rail), null, "remove the posts")
	assert_posts(empty_rows(), "after removing the posts")
}

// Build a block with a train station, roads, stops and a ring of border posts at (left,top).
function build_first(left, top, keys)
{
	foreach (tool in ["grid_station", "grid_roads", "grid_stops", "grid_block_posts"]) {
		load_tool(tool)
		// as in pak192.comic. The map has another value
		::stop_reach <- @() 2
		news.clear()
		assert_equal(work(pl, ground(left + 1, top + 1), keys), null, tool + " on the first block, result")
		assert_equal(shown_news(), "", tool + " on the first block, news")
	}
}

// Click with the station tool on the block at (left,top), where the ring of the first block runs
// across 5 track tiles. The station has 8 signals and a pre-signal, and rows holds the rails and
// posts of the whole map after the click. The price in the preview is what the click costs. The rest of
// the ring stays, so a click with the roads tool then takes posts off the block, and says that
// the border is open.
function check_next(left, top, keys, rows, what)
{
	load_tool("grid_station")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	// 31,950 credits, as without posts, and 1 for each tile with posts
	assert_equal(preview(left + 1, top + 1, keys), "null: Train station: about 31,955 credits (" + (left + 6) + "," + (top + 6) + ")", what + ", preview")
	assert_map_unchanged(before, money, what + ", preview")

	news.clear()
	assert_equal(work(pl, ground(left + 1, top + 1), keys), null, what + ", result")
	assert_equal(shown_news(), "", what + ", news")
	assert_equal(money - pl.get_current_net_wealth(), 3195500, what + ", cost")
	assert_rails(rows, what)
	assert_second_click(left + 1, top + 1, keys, what)

	load_tool("grid_roads")
	news.clear()
	assert_equal(work(pl, ground(left + 1, top + 1), keys), null, what + ", roads, result")
	assert_equal(shown_news(), "[The border is open at this block. Close it with \"Grid block: border posts\" ("
		+ (left + 6) + "," + (top + 6) + ")]", what + ", roads, news")
}

// The next blocks along the tracks get their station, which meets the tracks of the first one:
// the block south of a station, and the block west of a turned one.
function test_next_block()
{
	build_first(0, 0, 0)
	local rows = empty_rows()
	put(rows, 5, 0, "4.4")
	put(rows, 4, 1, "6FAFC")
	put(rows, 4, 11, "3FAF9")
	put(rows, 5, 12, "5.5")
	put(rows, 4, 13, "6FAFC")
	put(rows, 4, 23, "3FAF9")
	put(rows, 5, 24, "1.1")
	foreach (top in [2, 14]) {
		for (local y = top; y < top + 9; y++) put(rows, 4, y, "55.55")
	}
	// the ring of the first block
	put(rows, 13, 0, "4")
	for (local y = 1; y <= 12; y++) put(rows, 13, y, "5")
	put(rows, 0, 13, "2AA8")
	put(rows, 9, 13, "2AAA9")
	check_next(0, 12, 0, rows, "block to the south")

	// the click with the roads tool took these posts
	put(rows, 0, 13, "....")
	put(rows, 9, 13, "....1")
	build_first(24, 24, shift_pressed)
	foreach (y, row in ring_rows(23, 23, 37, 37)) {
		if (y >= 23 && y <= 37) put(rows, 23, y, row.slice(23, 38))
	}
	foreach (left in [12, 24]) {
		put(rows, left + 1, 28, "6AAAAAAAAAC")
		put(rows, left, 29, "2FAAAAAAAAAF8")
		put(rows, left + 1, 30, "5.........5")
		put(rows, left, 31, "2FAAAAAAAAAF8")
		put(rows, left + 1, 32, "3AAAAAAAAA9")
	}
	foreach (y in [29, 31]) put(rows, 24, y, "A")
	// the ring of the first block, up to the tracks and after them
	put(rows, 23, 27, "1")
	put(rows, 23, 33, "4")
	check_next(12, 24, shift_pressed, rows, "block to the west")
}

// At the edge of the map, a track end cannot come to the height of the player's track, so the
// station leaves it out. Posts there stay, and cost nothing.
function test_posts_on_left_out_end()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	for (local y = 3; y <= 6; y++) raise(29, y, 1)
	assert_equal(command_x.build_way(pl, ground(29, 3), ground(29, 6), rail, true), null, "track one level up")
	load_tool("grid_station")
	local price = preview(25, 1)
	assert_equal(command_x.build_way(pl, ground(28, 0), ground(30, 0), posts_desc(), true), null, "posts")
	assert_equal(preview(25, 1), price, "left-out end, price with posts")
	news.clear()
	assert_equal(work(pl, ground(25, 1)), null, "left-out end, result")
	assert_equal(shown_news(), "", "left-out end, news")
	assert_equal(rail_row(0).slice(24, 37), "....2A8......", "left-out end, row 0")
	assert_equal(rail_row(1).slice(24, 37), "....6EAEC....", "left-out end, row 1")
}

function start()
{
	// in 1/100 credits: enough for everything
	pl.book_cash(100000000000)
	run_tests([test_posts_in_the_way, test_next_block, test_posts_on_left_out_end])
}
