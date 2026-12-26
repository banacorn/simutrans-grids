// Tests that a town that grows stays inside border posts on uneven land. This test is alone in
// its scenario, because the town changes the map. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: a town inside an uneven ring"
scenario.author = "grids"
scenario.version = "1"

// The tiles of the ring around the block at (12,12).
function ring_tiles()
{
	local tiles = []
	for (local y = 11; y <= 25; y++) {
		for (local x = 11; x <= 25; x++) {
			if (x == 11 || x == 25 || y == 11 || y == 25) tiles.append({ x = x, y = y })
		}
	}
	return tiles
}

function test_uneven_ring()
{
	local town = found_town(12, 12)
	// every second tile of the ring is one level higher
	foreach (p in ring_tiles()) {
		if ((p.x + p.y) % 2 == 0) raise(p.x, p.y, 1)
	}
	load_tool("grid_block_posts")
	assert_equal(work(pl, ground(13, 13)), null, "result")
	foreach (p in ring_tiles()) {
		assert_equal(ground(p.x, p.y).has_way(wt_rail), true, "posts on (" + p.x + "," + p.y + ")")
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
	run_tests([test_uneven_ring])
}
