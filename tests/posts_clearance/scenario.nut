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
	assert_equal(work(pl, ground(13, 13)), null, what + ", result")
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

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	found_town(12, 12)
	load_tool("grid_posts")
	run_tests([test_elevated_ways])
}
