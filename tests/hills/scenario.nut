// Builds 9 blocks on hills, and checks the land and the cost of each one. It also
// prints how many script operations each one takes. The map is the flat one of
// neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: hills"
scenario.author = "grids"
scenario.version = "1"

// A number that stands for the height and slope of every tile of a block.
function land_number(left, top)
{
	local number = 7
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			local tile = ground(x, y)
			number = (number * 31 + tile.z * 100 + tile.get_slope()) % 1000003
		}
	}
	return number
}

// The land before and after each block, and its cost in credits. Later blocks share
// roads with earlier ones, so look at the first one that differs.
blocks <- [
	{ left = 0, top = 0, before = 344521, after = 434004, cost = 114089 },
	{ left = 12, top = 0, before = 356112, after = 348117, cost = 88076 },
	{ left = 24, top = 0, before = 365161, after = 678663, cost = 62076 },
	{ left = 0, top = 12, before = 144879, after = 170624, cost = 66076 },
	{ left = 12, top = 12, before = 565609, after = 266094, cost = 60064 },
	{ left = 24, top = 12, before = 747, after = 319336, cost = 116064 },
	{ left = 0, top = 24, before = 538690, after = 388602, cost = 70076 },
	{ left = 12, top = 24, before = 572342, after = 225502, cost = 100064 },
	{ left = 24, top = 24, before = 596484, after = 289942, cost = 154064 }
]

function test_hills()
{
	raise_hills()
	foreach (block in blocks) {
		local left = block.left
		local top = block.top
		local what = "block (" + left + "," + top + ")"
		assert_equal(land_number(left, top), block.before, what + ", land before")
		// a preview changes nothing, and shows the real price
		local money = pl.get_current_net_wealth()
		local price = "null: Grid block: about " + credits_text(100 * block.cost) + " (" + (left + 6) + "," + (top + 6) + ")"
		assert_equal(preview(left + 1, top + 1), price, what + ", preview")
		assert_equal(land_number(left, top), block.before, what + ", land after the preview")
		assert_equal(pl.get_current_net_wealth(), money, what + ", money after the preview")
		local map = map_state()
		local roads = road_ways(left, top)
		local dirs = road_dirs(left, top)
		local operations = get_ops_total()
		assert_equal(work(pl, ground(left + 1, top + 1)), null, what + ", result")
		print(what + ": operations " + (get_ops_total() - operations))
		assert_equal(map_changes(map, map_state(), left, top), "", what + ", changes outside the block")
		assert_roads_kept(roads, road_ways(left, top), what)
		assert_no_dead_ends(dirs, road_dirs(left, top), what)
		assert_second_click(left + 1, top + 1, 0, what)
		assert_equal(land_number(left, top), block.after, what + ", land after")
		assert_equal((money - pl.get_current_net_wealth()) / 100, block.cost, what + ", cost")
		assert_equal(block_stations(left, top), "", what + ", stations")
	}
}

function start()
{
	load_tool("grid_roads")
	pl.book_cash(100000000000)
	run_tests([test_hills])
}
