// Tests the border post tool on land that is not flat. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts on slopes"
scenario.author = "grids"
scenario.version = "1"

// All markers on the map, row by row.
function labels()
{
	local list = ""
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local label = ground(x, y).find_object(mo_label)
			if (label != null) list += "(" + x + "," + y + ")@" + label.get_owner().nr
		}
	}
	return list
}

// The land on (25,14) to (25,19) is a hill with a ramp on both sides.
function assert_ramps(what)
{
	local heights = ""
	for (local y = 14; y <= 19; y++) {
		heights += ground(25, y).z + "/" + ground(25, y).get_slope() + " "
	}
	assert_equal(heights, "0/0 0/" + dir.to_slope(dir.south) + " 1/0 1/0 0/" + dir.to_slope(dir.north) + " 0/0 ", what + ", ramps")
}

// A town in the block at (12,12). On its ring, the player has a marker on (14,11), (18,11) is
// one level higher than the tiles around it, and the ramps on (25,15) and (25,18) lead to two higher tiles between them.
function make_land()
{
	found_town(12, 12)
	assert_equal(label_x.create(ground(14, 11), pl, "mine"), null, "marker")
	raise(18, 11, 1)
	raise(25, 16, 1)
	raise(25, 17, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 15), dir.to_slope(dir.south)), null, "first ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), dir.to_slope(dir.north)), null, "second ramp")
	assert_ramps("before")
	load_tool("grid_block_posts")
}

// A click with Ctrl marks the ring and shows the price, and builds nothing.
function test_preview()
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "preview, result")
	assert_map_unchanged(before, money, "preview")
	// 56 tiles with posts for 1 credit each, and one change of the land for 2000
	assert_equal(shown_news(), "[Border posts: about 2,056 credits (18,18)]", "preview, news")
	local ring = ""
	for (local y = 11; y <= 25; y++) {
		for (local x = 11; x <= 25; x++) {
			if (x == 11 || x == 25 || y == 11 || y == 25) ring += "(" + x + "," + y + ")"
		}
	}
	assert_equal(marked_tiles(), ring, "preview, marked tiles")

	// The game removes the markers after a pause, and then calls init.
	markers.clear()
	init(pl)
	assert_equal(marked_tiles(), "", "after init, marked tiles")
	step()
	assert_equal(marked_tiles(), ring, "after init and step, marked tiles")

	news.clear()
	assert_equal(work(pl, ground(1, 1), ctrl_pressed), null, "preview without roads, result")
	assert_equal(shown_news(), "[Click a block of the grid or an area with a road outside it (6,6)]", "preview without roads, news")
	step()
	assert_equal(marked_tiles(), "", "preview without roads, marked tiles")
	assert_map_unchanged(before, money, "preview without roads")
}

function test_steep()
{
	news.clear()
	assert_equal(click_posts(13, 13, "click"), null, "result")
	assert_equal(shown_news(), "", "news")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAAAAAAAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
		put(rows, 25, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAA9")
	assert_posts(rows, "steep land")
	assert_equal(ground(18, 11).z + "/" + ground(18, 11).get_slope(), "0/0", "the high tile")
	assert_ramps("after")
	assert_equal(labels(), "(14,11)@" + pl.nr, "markers")
	assert_second_click(13, 13, 0, "steep land")
}

// Without the money to reshape a tile, the tool builds the other posts and says that one tile
// is open. Another click with the money closes the ring.
function test_open_tiles()
{
	local remover = command_x(tool_remove_way)
	assert_equal(remover.work(pl, ground(17, 11), ground(19, 11), "" + wt_rail), null, "open the ring in the north")
	assert_equal(remover.work(pl, ground(11, 17), ground(11, 19), "" + wt_rail), null, "open the ring in the west")
	raise(18, 11, 1)
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(10000 - wealth)
	news.clear()
	assert_equal(click_posts(13, 13, "no money"), null, "no money, result")
	pl.book_cash(wealth - 10000)
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "no money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "1 false", "no money, the high tile")
	assert_equal(ground(11, 18).has_way(wt_rail), true, "no money, the other posts")

	news.clear()
	assert_equal(click_posts(13, 13, "with money"), null, "with money, result")
	assert_equal(shown_news(), "", "with money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "0 true", "with money, the high tile")
}

// The game does not reshape a tile with a marker. The tool does it anyway, and the marker
// keeps its text.
function test_marker()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(17, 11), ground(19, 11), "" + wt_rail), null, "open the ring")
	raise(18, 11, 1)
	assert_equal(label_x.create(ground(18, 11), pl, "north"), null, "marker")
	news.clear()
	assert_equal(click_posts(13, 13, "marker"), null, "marker, result")
	assert_equal(shown_news(), "", "marker, news")
	local tile = ground(18, 11)
	assert_equal(tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail), "0/0 true", "marker, the high tile")
	assert_equal(labels(), "(14,11)@" + pl.nr + "(18,11)@" + pl.nr, "marker, all markers")
	assert_equal(tile.find_object(mo_label).get_text(), "north", "marker, text")
	assert_second_click(13, 13, 0, "marker")
}

// Five tiles between two railways slope across the ring, so posts can leave none of them
// towards another one.
function test_run_of_slopes()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(11, 14), ground(11, 22), "" + wt_rail), null, "open the ring")
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	foreach (y in [15, 21]) {
		assert_equal(command_x.build_way(pl, ground(10, y), ground(11, y), rail, true), null, "railway")
	}
	for (local y = 16; y <= 20; y++) {
		assert_equal(command_x.set_slope(player_x(1), ground(11, y), dir.to_slope(dir.west)), null, "slope")
	}
	news.clear()
	assert_equal(click_posts(13, 13, "run of slopes"), null, "run of slopes, result")
	for (local y = 16; y <= 20; y++) {
		local tile = ground(11, y)
		assert_equal(tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail), "0/0 true", "run of slopes, (11," + y + ")")
	}
	assert_equal(shown_news(), "", "run of slopes, news")
	assert_second_click(13, 13, 0, "run of slopes")
}

// Posts fit on straight ramps of two levels, so these keep their land and cost only the posts.
function test_double_ramps()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(25, 14), ground(25, 19), "" + wt_rail), null, "open the ring")
	local up = 2 * dir.to_slope(dir.south)
	local down = 2 * dir.to_slope(dir.north)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 15), up), null, "first double ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), down), null, "second double ramp")
	raise(25, 16, 1)
	raise(25, 17, 1)
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "double ramps"), null, "double ramps, result")
	// in 1/100 credits: 4 tiles with posts for 100 each
	assert_equal(wealth - pl.get_current_net_wealth(), 400, "double ramps, cost")
	assert_equal(shown_news(), "", "double ramps, news")
	local tiles = ""
	for (local y = 14; y <= 19; y++) {
		local tile = ground(25, y)
		tiles += tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail) + ", "
	}
	assert_equal(tiles, "0/0 true, 0/" + up + " true, 2/0 true, 2/0 true, 0/" + down + " true, 0/0 true, ", "double ramps, tiles")
	assert_second_click(13, 13, 0, "double ramps")
}

// One ramp of two levels joins a tile to a neighbour two levels higher. That takes one change of
// the land, and raising the tile takes two.
function test_low_tile()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(14, 25), ground(20, 25), "" + wt_rail), null, "open the ring")
	foreach (x in [15, 16, 18, 19]) raise(x, 25, 2)
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "low tile"), null, "low tile, result")
	// in 1/100 credits: one change for 200000 and 5 tiles with posts for 100 each
	assert_equal(wealth - pl.get_current_net_wealth(), 200500, "low tile, cost")
	assert_equal(shown_news(), "", "low tile, news")
	local tiles = ""
	for (local x = 14; x <= 20; x++) {
		local tile = ground(x, 25)
		tiles += tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail) + ", "
	}
	local ramp = 2 * dir.to_slope(dir.east)
	assert_equal(tiles, "0/0 true, 2/0 true, 2/0 true, 0/" + ramp + " true, 2/0 true, 2/0 true, 0/0 true, ", "low tile, tiles")
	assert_second_click(13, 13, 0, "low tile")
}

// A tile three levels lower than its neighbours is raised once, and then becomes a ramp of two
// levels. That takes two changes of the land, and raising it all the way takes three.
function test_lower_tile()
{
	// the posts of the last test, which joined the ramp only to the tile east of it
	local remover = command_x(tool_remove_way)
	assert_equal(remover.work(pl, ground(15, 25), ground(16, 25), "" + wt_rail), null, "open the ring west of the ramp")
	assert_equal(remover.work(pl, ground(17, 25), ground(19, 25), "" + wt_rail), null, "open the ring from the ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(17, 25), slope.all_down_slope), null, "make the ramp flat")
	foreach (x in [15, 16, 18, 19]) raise(x, 25, 1)
	assert_equal(ground(17, 25).z + "/" + ground(17, 25).get_slope(), "0/0", "lower tile, before")
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "lower tile"), null, "lower tile, result")
	// in 1/100 credits: two changes for 200000 each and 5 tiles with posts for 100 each
	assert_equal(wealth - pl.get_current_net_wealth(), 400500, "lower tile, cost")
	assert_equal(shown_news(), "", "lower tile, news")
	local tiles = ""
	for (local x = 14; x <= 20; x++) {
		local tile = ground(x, 25)
		tiles += tile.z + "/" + tile.get_slope() + " " + tile.has_way(wt_rail) + ", "
	}
	local ramp = 2 * dir.to_slope(dir.east)
	assert_equal(tiles, "0/0 true, 3/0 true, 3/0 true, 1/" + ramp + " true, 3/0 true, 3/0 true, 0/0 true, ", "lower tile, tiles")
	assert_second_click(13, 13, 0, "lower tile")
}

// Two tiles between two railways slope across the ring and are three levels apart, so no single change
// of one of them lets the other one join it with a single change.
function test_slopes_apart()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(11, 16), ground(11, 20), "" + wt_rail), null, "open the ring")
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat)[0]
	assert_equal(command_x.build_way(pl, ground(10, 18), ground(11, 18), rail, true), null, "railway")
	raise(11, 17, 3)
	foreach (y in [16, 17]) {
		assert_equal(command_x.set_slope(player_x(1), ground(11, y), dir.to_slope(dir.west)), null, "slope")
	}
	news.clear()
	assert_equal(click_posts(13, 13, "slopes apart"), null, "slopes apart, result")
	assert_equal(shown_news(), "", "slopes apart, news")
	assert_equal(ground(11, 16).has_way(wt_rail) + " " + ground(11, 17).has_way(wt_rail), "true true", "slopes apart, posts")
	assert_second_click(13, 13, 0, "slopes apart")
}

// Open the closed ring at (18,11), and raise that tile under its marker.
function raise_marked_tile(levels = 1)
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(17, 11), ground(19, 11), "" + wt_rail), null, "open the ring")
	assert_equal(command_x(tool_remover).work(pl, ground(18, 11)), null, "take the marker away")
	raise(18, 11, levels)
	assert_equal(label_x.create(ground(18, 11), pl, "north"), null, "marker")
}

// Without the money to reshape a tile, its marker stays, and the click does not buy a new one.
function test_marker_without_money()
{
	raise_marked_tile()
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(10000 - wealth)
	news.clear()
	assert_equal(click_posts(13, 13, "marker without money"), null, "marker without money, result")
	local left = pl.get_current_net_wealth()
	pl.book_cash(wealth - 10000)
	assert_equal(left, 10000, "marker without money, net wealth")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "marker without money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "1 false", "marker without money, the high tile")
	assert_equal(ground(18, 11).find_object(mo_label).get_text(), "north", "marker without money, text")

	news.clear()
	assert_equal(click_posts(13, 13, "marker with money"), null, "marker with money, result")
	assert_equal(shown_news(), "", "marker with money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "0 true", "marker with money, the high tile")
	assert_equal(ground(18, 11).find_object(mo_label).get_text(), "north", "marker with money, text")
}

// Three changes of the land cost 200000 each, in 1/100 credits. With the money for only one of
// them, the tile and its marker stay as they are.
function test_marker_with_part_of_money()
{
	raise_marked_tile(3)
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(300000 - wealth)
	news.clear()
	assert_equal(click_posts(13, 13, "part of the money"), null, "part of the money, result")
	local left = pl.get_current_net_wealth()
	pl.book_cash(wealth - 300000)
	assert_equal(left, 300000, "part of the money, net wealth")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "part of the money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "3 false", "part of the money, the high tile")
	assert_equal(ground(18, 11).find_object(mo_label).get_text(), "north", "part of the money, text")

	news.clear()
	assert_equal(click_posts(13, 13, "all of the money"), null, "all of the money, result")
	assert_equal(shown_news(), "", "all of the money, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "0 true", "all of the money, the high tile")
}

// Two tiles side by side with markers are three levels higher than the ring and slope across it, and the
// money is enough for one change of the land, or for two but not for the markers. Neither closes the ring, so
// the click pays for no change.
function test_two_markers_with_part_of_money()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(25, 20), ground(25, 23), "" + wt_rail), null, "open the ring")
	foreach (y in [21, 22]) {
		raise(25, y, 3)
		assert_equal(command_x.set_slope(player_x(1), ground(25, y), dir.to_slope(dir.east)), null, "slope")
		assert_equal(label_x.create(ground(25, y), pl, "east " + y), null, "marker")
	}
	foreach (money in [300000, 400000]) {
		local what = "two markers and " + money
		local wealth = pl.get_current_net_wealth()
		pl.book_cash(money - wealth)
		news.clear()
		assert_equal(click_posts(13, 13, what), null, what + ", result")
		local left = pl.get_current_net_wealth()
		pl.book_cash(wealth - money)
		assert_equal(left, money, what + ", net wealth")
		assert_equal(shown_news(), "[Tiles where the city can still get out: 2 (18,18)]", what + ", news")
	}

	news.clear()
	assert_equal(click_posts(13, 13, "two markers with money"), null, "two markers with money, result")
	assert_equal(shown_news(), "", "two markers with money, news")
	foreach (y in [21, 22]) {
		assert_equal(ground(25, y).has_way(wt_rail), true, "two markers with money, posts on (25," + y + ")")
		assert_equal(ground(25, y).find_object(mo_label).get_text(), "east " + y, "two markers with money, text")
		assert_equal(command_x(tool_remover).work(pl, ground(25, y)), null, "take the marker away")
	}
}

// The preview counts the marker that is placed again: 1 credit for the posts, 2000 for the
// change and 1000 for the marker.
function test_marker_price()
{
	raise_marked_tile()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "marker price, result")
	assert_equal(shown_news(), "[Border posts: about 3,001 credits (18,18)]", "marker price, news")
}

// The game does not reshape a tile with a marker of another player, so the tile stays open. The
// high tile is still open from the test before, and the rest of the ring has posts.
function test_foreign_marker()
{
	assert_equal(command_x(tool_remover).work(pl, ground(18, 11)), null, "take the marker away")
	assert_equal(label_x.create(ground(18, 11), player_x(1), "public"), null, "marker of the public player")
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(13, 13), ctrl_pressed), null, "foreign marker, preview, result")
	assert_equal(shown_news(), "[Border posts: about 0 credits. Tiles where the city can still get out: 1 (18,18)]", "foreign marker, preview, news")
	assert_equal(marked_tiles(), "", "foreign marker, preview, marked tiles")
	assert_map_unchanged(before, money, "foreign marker, preview")

	news.clear()
	assert_equal(click_posts(13, 13, "foreign marker"), null, "foreign marker, result")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "foreign marker, news")
	assert_equal(ground(18, 11).z + " " + ground(18, 11).has_way(wt_rail), "1 false", "foreign marker, the high tile")
	assert_equal(labels(), "(14,11)@" + pl.nr + "(18,11)@1", "foreign marker, all markers")
}

// Two tiles side by side are one level higher than the ring and slope across it. (11,22) has a marker of
// the public player and keeps its land, so (11,23) goes down to the posts on its other side. (18,11) is
// still open from the test before.
function test_slope_beside_marker()
{
	assert_equal(command_x(tool_remove_way).work(pl, ground(11, 22), ground(11, 24), "" + wt_rail), null, "open the ring")
	foreach (y in [22, 23]) {
		raise(11, y, 1)
		assert_equal(command_x.set_slope(player_x(1), ground(11, y), dir.to_slope(dir.west)), null, "slope")
	}
	assert_equal(label_x.create(ground(11, 22), player_x(1), "public"), null, "marker of the public player")
	local wealth = pl.get_current_net_wealth()
	news.clear()
	assert_equal(click_posts(13, 13, "slope beside a marker"), null, "slope beside a marker, result")
	// in 1/100 credits: two changes for 200000 each and one tile with posts for 100
	assert_equal(wealth - pl.get_current_net_wealth(), 400100, "slope beside a marker, cost")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 2 (18,18)]", "slope beside a marker, news")
	assert_equal(ground(11, 22).has_way(wt_rail) + " " + ground(11, 23).has_way(wt_rail), "false true", "slope beside a marker, posts")
	assert_equal(ground(11, 23).z + "/" + ground(11, 23).get_slope(), "0/0", "slope beside a marker, land")
}

// (11,22) is flat, has a marker of the public player, and has a railway on its other side. (11,23) could
// join (11,24) for less, which is as high, but then (11,22) would stay open. So both go down to it.
function test_slopes_beside_marker()
{
	local public = player_x(1)
	assert_equal(command_x(tool_remove_way).work(pl, ground(11, 23), ground(11, 25), "" + wt_rail), null, "open the ring")
	assert_equal(command_x(tool_remover).work(public, ground(11, 22)), null, "take the marker away")
	for (local i = 0; i < 2; i++) {
		assert_equal(command_x.set_slope(public, ground(11, 22), slope.all_down_slope), null, "lower the marked tile")
	}
	assert_equal(label_x.create(ground(11, 22), public, "public"), null, "marker of the public player")
	foreach (y in [23, 24]) {
		raise(11, y, 1)
		assert_equal(command_x.set_slope(public, ground(11, y), dir.to_slope(dir.west)), null, "slope")
	}
	news.clear()
	assert_equal(click_posts(13, 13, "slopes beside a marker"), null, "slopes beside a marker, result")
	assert_equal(shown_news(), "[Tiles where the city can still get out: 1 (18,18)]", "slopes beside a marker, news")
	local tiles = ""
	for (local y = 22; y <= 24; y++) {
		tiles += ground(11, y).z + "/" + ground(11, y).get_slope() + " " + ground(11, y).has_way(wt_rail) + ", "
	}
	assert_equal(tiles, "0/0 true, 0/0 true, 0/0 true, ", "slopes beside a marker, tiles")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	make_land()
	run_tests([test_preview, test_steep, test_open_tiles, test_marker, test_run_of_slopes,
		test_double_ramps, test_low_tile, test_lower_tile, test_slopes_apart, test_marker_without_money, test_marker_with_part_of_money, test_two_markers_with_part_of_money,
		test_marker_price, test_foreign_marker, test_slope_beside_marker, test_slopes_beside_marker])
}
