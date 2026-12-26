// Clicks the 9 blocks of tests/hills with the stop tool, where the temporary pieces stand
// on slopes and trees. The map is the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: stops on hills"
scenario.author = "grids"
scenario.version = "1"

// The stations of each block after the click, as block_stations writes them.
blocks <- [
	{ left = 0, top = 0, stations = " (3,3)(9,3)(3,9)(9,9)" },
	{ left = 12, top = 0, stations = " (15,3)(21,3)(15,9)(21,9)" },
	{ left = 24, top = 0, stations = " (27,3)(33,3)(27,9)(33,9)" },
	{ left = 0, top = 12, stations = " (3,15)(9,15)(3,21)(9,21)" },
	{ left = 12, top = 12, stations = " (15,15)(21,15)(15,21)(21,21)" },
	{ left = 24, top = 12, stations = " (27,15)(33,15)(27,21)(33,21)" },
	{ left = 0, top = 24, stations = " (3,27)(9,27)(3,33)(9,33)" },
	{ left = 12, top = 24, stations = " (15,27)(21,27)(15,33)(21,33)" },
	{ left = 24, top = 24, stations = " (27,27)(33,27)(27,33)(33,33)" }
]

function test_stops_on_hills()
{
	raise_hills()
	foreach (block in blocks) {
		assert_equal(work(pl, ground(block.left + 1, block.top + 1)), null, "grid block")
	}
	local planter = command_x(tool_plant_tree)
	for (local y = 1; y < 36; y++) {
		for (local x = 1 + y % 2; x < 36; x += 2) {
			// on any climate, at any age. There is no tree with this name, so it is a random one
			if (ground(x, y).is_empty()) planter.work(player_x(1), ground(x, y), "11,any")
		}
	}
	assert_equal(ground(2, 1).find_object(mo_tree) != null, true, "a tree")
	// another station of the player next to the block at (24,24)
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(37, 29), ground(38, 29), road, true, true), null, "road outside")
	local stop = building_desc_x("road_busstop1845medium_post")
	assert_equal(command_x.build_station(pl, ground(37, 29), stop), null, "station outside")

	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	foreach (block in blocks) {
		local what = "block (" + block.left + "," + block.top + ")"
		local text = preview(block.left + 1, block.top + 1)
		assert_equal(block_stations(block.left, block.top), "", what + ", stations after the preview")
		local money = pl.get_current_net_wealth()
		assert_equal(stop_at(block.left + 1, block.top + 1, what), null, what + ", result")
		assert_equal(text, "null: Stops: about " + credits_text(money - pl.get_current_net_wealth())
			+ " (" + (block.left + 6) + "," + (block.top + 6) + ")", what + ", preview")
		assert_equal(block_stations(block.left, block.top), block.stations, what + ", stations")
	}
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([test_stops_on_hills])
}
