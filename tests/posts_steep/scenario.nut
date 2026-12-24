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

// A town in the block at (12,12). On its ring, (18,11) is one level higher than the tiles
// around it, and the ramps on (25,15) and (25,18) lead to two higher tiles between them.
function make_land()
{
	found_town(12, 12)
	raise(18, 11, 1)
	raise(25, 16, 1)
	raise(25, 17, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(25, 15), dir.to_slope(dir.south)), null, "first ramp")
	assert_equal(command_x.set_slope(player_x(1), ground(25, 18), dir.to_slope(dir.north)), null, "second ramp")
	local heights = ""
	for (local y = 14; y <= 19; y++) {
		heights += ground(25, y).z + "/" + ground(25, y).get_slope() + " "
	}
	assert_equal(heights, "0/0 0/" + dir.to_slope(dir.south) + " 1/0 1/0 0/" + dir.to_slope(dir.north) + " 0/0 ", "ramps")
	load_tool("grid_posts")
}

function test_steep()
{
	news.clear()
	assert_equal(work(pl, ground(13, 13)), null, "result")
	assert_equal(shown_news(), "", "news")
	local rows = empty_rows()
	put(rows, 11, 11, "6AAAAA8.2AAAAAC")
	for (local y = 12; y <= 24; y++) {
		put(rows, 11, y, "5")
		put(rows, 25, y, "5")
	}
	put(rows, 11, 25, "3AAAAAAAAAAAAA9")
	assert_posts(rows, "steep land")
	assert_equal(labels(), "(18,11)@" + pl.nr, "markers")
	assert_second_click(13, 13, 0, "steep land")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	make_land()
	run_tests([test_steep])
}
