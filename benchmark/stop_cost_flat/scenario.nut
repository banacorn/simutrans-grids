// Measures the stop tool on flat land, and on blocks with something in the way.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Stop tool benchmark: flat land"
scenario.author = "grids"
scenario.version = "1"

// A house on a tile. For the tools, every other building is the same.
function build_house(x, y)
{
	assert_equal(command_x(tool_build_house).work(player_x(1), ground(x, y), "1#res_cl0_E0_01_01"), null, "house")
}

function block_stop(left, top)
{
	build_house(left + 9, top + 3)
}

// A road around the house of block_stop, as a player would build it.
function build_detour(left, top)
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(left + 6, top + 2), ground(left + 12, top + 2), road, true, true), null, "detour")
}

function fill_land(left, top)
{
	for (local y = 1; y <= 11; y++) {
		for (local x = 1; x <= 11; x++) {
			if (x != 6 && y % 3 != 0) build_house(left + x, top + y)
		}
	}
}

function measure_flat()
{
	// The game builds houses only if there is a town. This one is outside the blocks.
	assert_equal(command_x(tool_add_city).work(player_x(1), ground(38, 2)), null, "town")
	measure_stop_tool([
		{ name = "flat, 1 stop missing", missing = [[9, 9]] },
		{ name = "flat, 2 stops missing", missing = [[3, 9], [9, 9]] },
		{ name = "flat, 3 stops missing", missing = [[9, 3], [3, 9], [9, 9]] },
		{ name = "flat, no stops", missing = [[3, 3], [9, 3], [3, 9], [9, 9]] },
		{ name = "house on the middle junction", missing = [], prepare = @(left, top) build_house(left + 6, top + 6) },
		{ name = "house on the road between the stops", missing = [], prepare = @(left, top) build_house(left + 6, top + 4) },
		{ name = "house on a stop tile", missing = [], prepare = block_stop },
		{ name = "house on a stop tile, with a detour", missing = [], prepare = block_stop, finish = build_detour },
		{ name = "houses on all land, no stops", missing = [[3, 3], [9, 3], [3, 9], [9, 9]], finish = fill_land }
	])
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure_flat])
}
