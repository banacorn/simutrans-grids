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
	{ left = 0, top = 0, before = 344521, after = 434004, cost = 164105 },
	{ left = 12, top = 0, before = 356112, after = 348117, cost = 136092 },
	{ left = 24, top = 0, before = 365161, after = 678663, cost = 100080 },
	{ left = 0, top = 12, before = 144879, after = 170624, cost = 116096 },
	{ left = 12, top = 12, before = 565609, after = 266094, cost = 102076 },
	{ left = 24, top = 12, before = 747, after = 319336, cost = 156076 },
	{ left = 0, top = 24, before = 538690, after = 388602, cost = 114092 },
	{ left = 12, top = 24, before = 572342, after = 225502, cost = 146080 },
	{ left = 24, top = 24, before = 596484, after = 289942, cost = 192076 }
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
		local operations = get_ops_total()
		assert_equal(work(pl, ground(left + 1, top + 1)), null, what + ", result")
		print(what + ": operations " + (get_ops_total() - operations))
		assert_equal(land_number(left, top), block.after, what + ", land after")
		assert_equal((money - pl.get_current_net_wealth()) / 100, block.cost, what + ", cost")
		local stops = ""
		foreach (p in [[3, 3], [9, 3], [3, 9], [9, 9]]) {
			stops += "(" + (left + p[0]) + "," + (top + p[1]) + ")"
		}
		assert_equal(station_tiles(left + 3, top + 3), stops, what + ", station tiles")
	}
}

function start()
{
	load_tool("grid_medium_mail")
	pl.book_cash(100000000000)
	run_tests([test_hills])
}
