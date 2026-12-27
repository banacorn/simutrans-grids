// Tests the border post tool of a block with a town hall on the outer line of its grid. The map is
// the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts and a town hall on the edge"
scenario.author = "grids"
scenario.version = "1"

// The town hall covers (23,16) to (24,17), and the last tile counts as its place. That is on the
// right outer line of the block at (12,12), and the block beyond that line has no roads. The town
// still has a grid, so its limits do not stop a click on the road that leaves the grid.
function test_hall_on_line()
{
	local hall = ground(23, 16)
	assert_equal(command_x(tool_add_city).work(player_x(1), hall), null, "town")
	local town = hall.find_object(mo_building).get_city()
	town.set_citygrowth_enabled(false)
	assert_equal(town.x + "," + town.y, "24,17", "place of the town")
	assert_equal(work(pl, ground(13, 13)), null, "roads")
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(24, 21), ground(36, 21), road, true, true), null, "road out")

	load_tool("grid_block_posts")
	foreach (pos in [[13, 13], [26, 21]]) {
		local what = "at (" + pos[0] + "," + pos[1] + ")"
		assert_equal(click_posts(pos[0], pos[1], what), null, "result " + what)
	}
	foreach (y in [20, 22]) {
		for (local x = 26; x <= 28; x++) {
			assert_equal(has_own_posts(pl, ground(x, y)), true, "posts on (" + x + "," + y + ")")
		}
	}
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_hall_on_line])
}
