// Tests the border post tool on land with ways above and below it. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts above and below other ways"
scenario.author = "grids"
scenario.version = "1"

// The height and slope of a tile, and whether it has posts.
function post_tile(x, y)
{
	local tile = ground(x, y)
	return tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail)
}

// The preview counts the open tiles, and two clicks leave them open. The second one changes nothing.
function assert_open_tiles(count, cost, what)
{
	local open = "Tiles where the city can still get out: " + count + " (18,18)]"
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, what + ", preview, result")
	assert_equal(shown_news(), "[Border posts: about " + cost + " credits. " + open, what + ", preview, news")
	news.clear()
	assert_equal(click_posts(13, 13, what), null, what + ", result")
	assert_equal(shown_news(), "[" + open, what + ", news")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, what + ", second click, result")
	assert_equal(shown_news(), "[" + open, what + ", second click, news")
	assert_map_unchanged(before, money, what + ", second click")
}

// Two tiles of the ring are one level lower than their neighbours, under an elevated track. The
// track over (18,11) is one level above it, so the game does not reshape that tile. The track over
// (18,25) is two levels above it, which leaves room for a ramp of one level.
function test_elevated_ways()
{
	local track = way_desc_x.get_available_ways(wt_monorail, st_elevated)[0]
	assert_equal(command_x.build_way(pl, ground(18, 9), ground(18, 11), track, true), null, "track in the north")
	foreach (y in [25, 26, 27]) raise(18, y, 1)
	assert_equal(command_x.build_way(pl, ground(18, 25), ground(18, 27), track, true), null, "track in the south")
	assert_equal(command_x.set_slope(player_x(1), ground(18, 25), slope.all_down_slope), null, "lower the tile in the south")
	foreach (y in [11, 25]) {
		foreach (x in [16, 17, 19, 20]) raise(x, y, 1)
	}
	assert_equal(label_x.create(ground(18, 11), pl, "north"), null, "marker")
	// 55 tiles with posts for 1 credit each, and one change of the land for 2000
	assert_open_tiles(1, "2,055", "elevated ways")
	assert_equal(post_tile(18, 11), "0/0 false", "elevated ways, the tile without room")
	assert_equal(ground(18, 11).find_object(mo_label).get_text(), "north", "elevated ways, marker")
	assert_equal(post_tile(18, 25), "0/" + dir.to_slope(dir.east) + " true", "elevated ways, the tile with room")
}

// Three tiles between two railways: (11,16) is under an elevated track one level above it, so it keeps its
// land. (11,17) and (11,18) are one level higher and slope across the ring. They could join each other with
// one change each, but then (11,16) would stay open. (18,11) is still open from the test before.
function test_slopes_beside_elevated_way()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(11, 14), ground(11, 20), "" + wt_rail), null, "open the ring")
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	foreach (y in [15, 19]) {
		assert_equal(command_x.build_way(pl, ground(10, y), ground(11, y), rail, true), null, "railway")
	}
	local track = way_desc_x.get_available_ways(wt_monorail, st_elevated)[0]
	assert_equal(command_x.build_way(pl, ground(9, 16), ground(11, 16), track, true), null, "elevated track")
	foreach (y in [17, 18]) {
		raise(11, y, 1)
		assert_equal(command_x.set_slope(player_x(1), ground(11, y), dir.to_slope(dir.west)), null, "slope")
	}
	assert_equal(label_x.create(ground(11, 17), pl, "west"), null, "marker of the player")
	// 3 tiles with posts for 1 credit each, 4 changes of the land for 2000, and the marker once for 1000
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "slopes beside an elevated way, preview, result")
	assert_equal(shown_news(), "[Border posts: about 9,003 credits. Tiles where the city can still get out: 1 (18,18)]",
		"slopes beside an elevated way, preview, news")
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "slopes beside an elevated way"), null, "slopes beside an elevated way, result")
	// in 1/100 credits: the same, but a marker costs only 10000 on this map
	assert_equal(wealth - pl.get_current_net_wealth(), 810300, "slopes beside an elevated way, cost")
	assert_equal(ground(11, 17).find_object(mo_label).get_text(), "west", "slopes beside an elevated way, marker")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "slopes beside an elevated way, news")
	assert_equal(post_tile(11, 16) + ", " + post_tile(11, 17) + ", " + post_tile(11, 18), "0/0 true, 0/0 true, 0/0 true",
		"slopes beside an elevated way, tiles")
}

// The corner (25,11) of the ring is one level higher than its neighbour (25,12), and two levels
// above a tunnel. If the map needs two levels between ways, the tile cannot go down. (18,11) is
// still open from the test before.
function test_tunnel()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(23, 11), ground(25, 14), "" + wt_rail), null, "open the ring")
	raise(25, 11, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(24, 11), dir.to_slope(dir.east)), null, "ramp in the west")
	assert_equal(command_x.set_slope(player_x(1), ground(26, 11), dir.to_slope(dir.west)), null, "ramp in the east")
	local tunnel = tunnel_desc_x.get_available_tunnels(wt_rail)[0]
	assert_equal(command_x(tool_build_tunnel).work(pl, ground(24, 11), tunnel.get_name()), null, "tunnel")
	assert_equal(square_x(25, 11).get_tile_at_height(0).is_tunnel(), true, "the tunnel is there")
	raise(25, 11, 1)
	foreach (y in [12, 13]) raise(25, y, 1)
	settings.get_way_height_clearance <- @() 2
	// the game goes by the setting of the map, so do not ask it
	::find_call <- @(plan, key, spot, z, s) null
	// 2 tiles with posts for 1 credit each: (25,12) and (25,13)
	assert_open_tiles(2, "2", "tunnel")
	assert_equal(post_tile(25, 11), "2/0 false", "tunnel, the corner")
	assert_equal(post_tile(25, 12), "1/0 true", "tunnel, the tile beside the corner")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	found_town(12, 12)
	load_tool("grid_block_posts")
	run_tests([test_elevated_ways, test_slopes_beside_elevated_way, test_tunnel])
}
