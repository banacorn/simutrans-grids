// Tests the tool that makes the bus line of a city. The map is the flat one of neighbours_1930.
// It has the roads of 3x3 blocks, and stops in all of them but the one at (24,0). A town is in the
// middle. Every test removes its lines at the end.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: the bus line of a city"
scenario.author = "grids"
scenario.version = "1"

town <- null

// A stand-in for the town, with other limits.
function town_with_limits(left, top, right, bottom)
{
	return {
		x = town.x, y = town.y
		get_name = @() town.get_name()
		get_pos_nw = @() { x = left, y = top }
		get_pos_se = @() { x = right, y = bottom }
	}
}

// Give the town other limits, because it does not grow.
function set_limits(left, top, right, bottom)
{
	local list = [town_with_limits(left, top, right, bottom)]
	::city_list_x <- @() list
}

// All lines of the player, each as its name and the tiles of its stops.
function lines()
{
	local list = []
	foreach (line in pl.get_line_list()) {
		local text = line.get_name() + ":"
		foreach (entry in line.get_schedule().entries) text += " (" + entry.x + "," + entry.y + ")"
		list.append(text)
	}
	return list.reduce(@(all, text) all + ", " + text, "").slice(list.len() > 0 ? 2 : 0)
}

function remove_lines()
{
	while (pl.get_line_list().get_count() > 0) {
		pl.get_line_list()[0].destroy(pl)
	}
}

// Click on the tile at (x,y). The click opens no window. Returns the news.
function line_click(x, y, what)
{
	news.clear()
	assert_equal(work(pl, ground(x, y)), null, what + ", result")
	return shown_news()
}

const TOO_FEW = "A bus line needs stations in at least 2 blocks of the city that roads join"

// The line has the name of the town, and a stop in each block that touches the limits.
function test_new_line()
{
	set_limits(1, 1, 13, 11)
	local text = line_click(5, 5, "two blocks")
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (15,3)", "two blocks, lines")
	assert_equal(text, "[" + town.get_name() + " Bus: 2 stops (6,6)]", "two blocks, news")
	remove_lines()

	// one of the two blocks has no stops
	set_limits(13, 1, 35, 11)
	assert_equal(line_click(14, 5, "too few stations"), "[" + TOO_FEW + " (18,6)]", "too few stations, news")
	assert_equal(lines(), "", "too few stations, lines")

	assert_equal(line_click(5, 30, "no city"), "[Click inside the limits of a city (6,30)]", "no city, news")
	assert_equal(lines(), "", "no city, lines")

	// The first town in the list has its town hall further away.
	local near = town_with_limits(1, 1, 13, 11)
	local far = town_with_limits(1, 1, 35, 35)
	far.x = 39
	far.y = 39
	far.get_name = @() "Far"
	::city_list_x <- @() [far, near]
	line_click(5, 5, "two cities")
	assert_equal(lines(), town.get_name() + " Bus: (3,3) (15,3)", "two cities, lines")
	remove_lines()
}

function start()
{
	// in 1/100 credits: enough for the tests
	pl.book_cash(100000000000)
	town = found_town(12, 12)
	local corners = [0, 12, 24]
	foreach (top in corners) {
		foreach (left in corners) {
			assert_equal(work(pl, ground(left + 1, top + 1)), null, "roads of the block at (" + left + "," + top + ")")
		}
	}
	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	foreach (top in corners) {
		foreach (left in corners) {
			if (left == 24 && top == 0) {
				continue
			}
			assert_equal(work(pl, ground(left + 1, top + 1)), null, "stops of the block at (" + left + "," + top + ")")
		}
	}
	load_tool("grid_bus_line")
	run_tests([test_new_line])
}
