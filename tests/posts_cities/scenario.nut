// Tests that the border post tool leaves the streets of other towns and grids alone. The map
// is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: border posts and other cities"
scenario.author = "grids"
scenario.version = "1"

// A town with a grid, a second town without one, and a block without a town, which a road joins to
// the first grid.
function test_other_cities()
{
	found_town(0, 0)
	local hall = ground(6, 28)
	assert_equal(command_x(tool_add_city).work(player_x(1), hall), null, "second town")
	local other = hall.find_object(mo_building).get_city()
	other.set_citygrowth_enabled(false)
	assert_equal(road_row(30), ".....2AA8...............................", "street of the second town")
	assert_equal(work(pl, ground(25, 1)), null, "second grid")
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(12, 6), ground(24, 6), road, true, true), null, "road between the grids")

	load_tool("grid_block_posts")
	// the first grid, and the two areas of the road
	local clicks = [[1, 1], [13, 3], [19, 3]]
	foreach (pos in clicks) {
		local what = "at (" + pos[0] + "," + pos[1] + ")"
		assert_equal(click_posts(pos[0], pos[1], what), null, "result " + what)
	}

	// the ring of the first grid, and both sides of the road to the second one
	local rows = empty_rows()
	put(rows, 13, 0, "4")
	foreach (y in [1, 2, 3, 4, 8, 9, 10, 11, 12]) {
		put(rows, 13, y, "5")
	}
	put(rows, 0, 13, "2AAAAAAAAAAAA9")
	put(rows, 13, 5, "3AAAAAAAAA8")
	put(rows, 13, 7, "6AAAAAAAAA8")
	assert_posts(rows, "other cities")
	foreach (pos in clicks) {
		assert_second_click(pos[0], pos[1], 0, "other cities, (" + pos[0] + "," + pos[1] + ")")
	}
}

// After the player rotates the map, the first corner of a town's limits can be the larger one
// on either axis. Scripts cannot rotate the map, so stand-ins with swapped corners take the
// place of the towns. A click on the street of the second town still puts no posts there.
function test_rotated_limits()
{
	local real = city_list_x
	local towns = []
	foreach (town in real()) {
		towns.append({ x = town.x, y = town.y, nw = town.get_pos_nw(), se = town.get_pos_se() })
	}
	assert_equal(towns.len(), 2, "towns")
	foreach (swap in [{ x = false, y = true }, { x = true, y = false }, { x = true, y = true }]) {
		local list = []
		foreach (town in towns) {
			local first = { x = swap.x ? town.se.x : town.nw.x, y = swap.y ? town.se.y : town.nw.y }
			local second = { x = swap.x ? town.nw.x : town.se.x, y = swap.y ? town.nw.y : town.se.y }
			list.append({ x = town.x, y = town.y, get_pos_nw = @() first, get_pos_se = @() second })
		}
		::city_list_x <- @() list
		local what = "corners swapped on" + (swap.x ? " x" : "") + (swap.y ? " y" : "")
		local before = map_state()
		local money = pl.get_current_net_wealth()
		news.clear()
		assert_equal(work(pl, ground(7, 30)), null, what + ", result")
		assert_equal(shown_news(), "[Click a block of the grid or an area with a road outside it (6,30)]", what + ", news")
		assert_map_unchanged(before, money, what)
	}
	::city_list_x <- real
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_other_cities, test_rotated_limits])
}
