// Tests the grid road tool on a new block beside a town that has border posts. The map is the
// flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: a new block over border posts"
scenario.author = "grids"
scenario.version = "1"

// The news line after a click that takes posts off a block with an open side. (x,y) is the middle
// of the block.
function border_news(x, y)
{
	return "[The border is open at this block. Close it with \"Grid block: border posts\" (" + x + "," + y + ")]"
}

// A town in the block at (12,12) with a ring of posts. On the side of the new block, the ring
// goes over a hill at (25,19) with a ramp on both sides.
function make_land()
{
	found_town(12, 12)
	raise(25, 19, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), dir.to_slope(dir.south)), null, "first ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 20), dir.to_slope(dir.north)), null, "second ramp")
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(13, 13)), null, "posts of the town")
}

// The price in the preview counts the posts that a click would remove: 76 credits for the roads,
// 13 for the posts and 2000 for one change of the land. The posts stay.
function test_preview()
{
	load_tool("grid_roads")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(preview(25, 13), "null: Grid block: about 2,089 credits (30,18)", "preview")
	assert_map_unchanged(before, money, "preview")
}

// A click takes the posts off the new block and builds all its roads. One of them needs the tile
// of the first ramp flat. Then the ring goes around both blocks.
function test_new_block()
{
	load_tool("grid_roads")
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(25, 13, block_reach(25, 13), "new block"), null, "new block, result")
	local cost = money - pl.get_current_net_wealth()
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0.")
	land[7] = "0.1.0.0.0.0.0.0.0.0.0.0.0."
	land[8] = "0.0n0.0.0.0.0.0.0.0.0.0.0."
	assert_block(24, 12, land, "new block")
	assert_equal(shown_news(), border_news(30, 18), "new block, news")
	// in 1/100 credits: 76 for the roads, 13 for the posts and 2000 for one change of the land
	assert_equal(cost, 208900, "new block, cost")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAAAAAAAAAA8")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAA8")
	assert_posts(rows, "new block")

	load_tool("grid_block_posts")
	news.clear()
	assert_equal(click_posts(25, 13, "two blocks"), null, "two blocks, result")
	assert_equal(shown_news(), "", "two blocks, news")
	put(rows, 11, 11, "6AAAAAAAAAAAAAAAAAAAAAAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 37, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAAAAAAAAAAAAAA9")
	assert_posts(rows, "two blocks")
	assert_second_click(13, 13, 0, "two blocks")
}

// The way remover of the game also takes what is built on the posts. So a click keeps the posts
// under a platform, a signal and a wire. They stand between the roads of the new block, where
// they are in nobody's way.
function test_built_posts()
{
	local platform = building_desc_x.get_available_stations(building_desc_x.station, wt_rail, good_desc_x.passenger)[0]
	assert_equal(command_x.build_station(pl, ground(15, 25), platform), null, "platform")
	local signal = sign_desc_x.get_available_signs(wt_rail).filter(@(i, sign) sign.is_signal())[0]
	assert_equal(command_x.build_sign_at(pl, ground(20, 25), signal), null, "signal")
	local wire = wayobj_desc_x.get_available_wayobjs(wt_rail)[0]
	assert_equal(command_x.build_wayobj(pl, ground(21, 25), ground(22, 25), wire), null, "wire")

	load_tool("grid_roads")
	local price = preview(13, 25)
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(13, 25, block_reach(13, 25), "built posts"), null, "built posts, result")
	local cost = money - pl.get_current_net_wealth()
	assert_equal(ground(15, 25).get_halt() != null, true, "built posts, platform")
	assert_equal(ground(15, 25).has_way(wt_rail), true, "built posts, posts under the platform")
	assert_equal(ground(20, 25).find_object(mo_signal) != null, true, "built posts, signal")
	foreach (x in [21, 22]) {
		assert_equal(ground(x, 25).find_object(mo_wayobj) != null, true, "built posts, wire on (" + x + ",25)")
	}
	assert_equal(rail_row(25), "...........1........2A8..2AAAAAAAAAAA9..", "built posts, row 25")
	for (local y = 0; y <= 12; y++) {
		local roads = y == 0 ? "6AAAAAEAAAAAC" : y == 12 ? "3AAAAABAAAAA9" : y % 3 == 0 ? "7AAAAAFAAAAAD" : "5.....5.....5"
		assert_equal(block_road_row(12, 24, y), roads, "built posts, roads in row " + y)
	}
	assert_equal(shown_news(), border_news(18, 30), "built posts, news")
	assert_equal(price, "null: Grid block: about 85 credits (18,30)", "built posts, preview")
	// in 1/100 credits: 76 for the roads and 9 for the posts
	assert_equal(cost, 8500, "built posts, cost")
}

// The posts on the new roads are gone already, removed by hand. A click still takes the posts
// between the roads.
function test_slot_posts()
{
	local remover = command_x(tool_remove_way)
	foreach (x in [30, 36]) {
		assert_equal(remover.work(pl, ground(x, 25), ground(x, 25), "" + wt_rail), null, "remove the posts on (" + x + ",25)")
	}
	load_tool("grid_roads")
	local price = preview(25, 25)
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(25, 25, block_reach(25, 25), "slot posts"), null, "slot posts, result")
	local cost = money - pl.get_current_net_wealth()
	assert_equal(rail_row(25), "...........1........2A8..............1..", "slot posts, row 25")
	assert_equal(shown_news(), border_news(30, 30), "slot posts, news")
	assert_equal(price, "null: Grid block: about 74 credits (30,30)", "slot posts, preview")
	// in 1/100 credits: 64 for the roads and 10 for the posts
	assert_equal(cost, 7400, "slot posts, cost")
}

// The game keeps the posts under a marker of another player. So a click keeps them too, and the
// price does not count them. They stand between the roads of the new block.
function test_foreign_marker()
{
	assert_equal(label_x.create(ground(15, 11), player_x(1), "public"), null, "marker of the public player")
	load_tool("grid_roads")
	local price = preview(13, 1)
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(13, 1, block_reach(13, 1), "foreign marker"), null, "foreign marker, result")
	local cost = money - pl.get_current_net_wealth()
	assert_equal(ground(15, 11).has_way(wt_rail), true, "foreign marker, posts under the marker")
	assert_equal(rail_row(11), "...........4.............2AAAAAAAAAAAC..", "foreign marker, row 11")
	assert_equal(shown_news(), border_news(18, 6), "foreign marker, news")
	// in 1/100 credits: 76 for the roads and 12 for the posts
	assert_equal(cost, 8800, "foreign marker, cost")
	assert_equal(price, "null: Grid block: about 88 credits (18,6)", "foreign marker, preview")
	assert_equal(preview(13, 1), "null: Grid block: about 0 credits (18,6)", "foreign marker, preview of the finished block")
}

// The way remover of the game leaves a power line. So a click takes the posts under it too, and
// the line stays. It crosses the posts between the roads of the new block.
function test_power_line()
{
	local line = way_desc_x.get_available_ways(wt_power, 0)[0]
	// A line cannot end on a road, so it goes on to the free land behind it.
	assert_equal(command_x.build_way(pl, ground(27, 10), ground(27, 13), line, true), null, "power line")
	load_tool("grid_roads")
	local price = preview(25, 1)
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(25, 1, block_reach(25, 1), "power line"), null, "power line, result")
	local cost = money - pl.get_current_net_wealth()
	assert_equal(ground(27, 11).has_way(wt_rail), false, "power line, posts under the line")
	assert_equal(ground(27, 11).find_object(mo_powerline) != null, true, "power line, the line")
	assert_equal(rail_row(11), "...........4.........................4..", "power line, row 11")
	assert_equal(shown_news(), border_news(30, 6), "power line, news")
	assert_equal(price, "null: Grid block: about 76 credits (30,6)", "power line, preview")
	// in 1/100 credits: 64 for the roads and 12 for the posts
	assert_equal(cost, 7600, "power line, cost")
}

// The way remover of the game leaves the pillar of a bridge. So a click takes the posts under it
// too, and the bridge stays. It crosses the posts between the roads of the new block.
function test_pillar()
{
	local posts = way_desc_x.get_available_ways(wt_rail, 255).filter(@(i, way) way.get_name() == "posts")[0]
	assert_equal(command_x.build_way(pl, ground(3, 4), ground(3, 5), posts, true), null, "posts")
	local bridge = bridge_desc_x.get_available_bridges(wt_road)[0]
	assert_equal(command_x.build_bridge(pl, ground(2, 4), ground(4, 4), bridge), null, "bridge")
	assert_equal(ground(3, 4).find_object(mo_pillar) != null, true, "pillar")
	load_tool("grid_roads")
	local price = preview(1, 1)
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_in_reach(1, 1, block_reach(1, 1), "pillar"), null, "pillar, result")
	local cost = money - pl.get_current_net_wealth()
	assert_equal(ground(3, 4).has_way(wt_rail), false, "pillar, posts under the bridge")
	assert_equal(ground(3, 5).has_way(wt_rail), false, "pillar, posts beside the bridge")
	assert_equal(ground(3, 4).find_object(mo_pillar) != null, true, "pillar, the pillar")
	assert_equal(shown_news(), border_news(6, 6), "pillar, news")
	assert_equal(price, "null: Grid block: about 80 credits (6,6)", "pillar, preview")
	// in 1/100 credits: 76 for the roads, and 4 for the posts: two are from the ring of the town
	assert_equal(cost, 8000, "pillar, cost")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	make_land()
	run_tests([test_preview, test_new_block, test_built_posts, test_slot_posts, test_foreign_marker, test_power_line, test_pillar])
}
