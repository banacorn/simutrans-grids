// Tests that a town that grows stays inside its border posts. This test is alone in its
// scenario, because the town changes the map. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: a town inside border posts"
scenario.author = "grids"
scenario.version = "1"

function test_town_stays()
{
	local town = found_town(12, 12)
	local road = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	assert_equal(command_x.build_road(pl, ground(24, 18), ground(38, 18), road, true, true), null, "road out")
	load_tool("grid_block_posts")
	// the block, and the three areas of the road out
	foreach (pos in [[13, 13], [25, 18], [31, 18], [37, 18]]) {
		assert_equal(work(pl, ground(pos[0], pos[1])), null, "result at (" + pos[0] + "," + pos[1] + ")")
	}
	assert_equal(town_buildings_outside(12, 12), "", "town buildings outside, before")
	town.set_citygrowth_enabled(true)
	for (local i = 0; i < 12; i++) {
		town.change_size(500)
		sleep()
	}
	assert_equal(town.get_citizens()[0] > 6000, true, "the town grew")
	assert_equal(town_buildings_outside(12, 12), "", "town buildings outside, after")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_town_stays])
}
