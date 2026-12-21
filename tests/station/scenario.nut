// Tests the train station tool on the flat 40x40 map of neighbours_1930, whose timeline
// is 1930. The station goes in the block at (12,12), so that its track ends are not on
// the edge of the map, where the game reshapes nothing.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: train station"
scenario.author = "grids"
scenario.version = "1"

// The cheapest passenger platform for a through station in 1930.
const PLATFORM = "Narrowgauge_Station_Passenger_1"

// The block of the station.
const LEFT = 12
const TOP = 12

// The rail directions of every row of the map, with the station in the block at (12,12).
station_rails <- [
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	".................4.4....................",
	"................6FAFC...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................55.55...................",
	"................3FAF9...................",
	".................1.1....................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................"
]

// The same, turned by 90 degrees.
turned_rails <- [
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	".............6AAAAAAAAAC................",
	"............2FAAAAAAAAAF8...............",
	".............5.........5................",
	"............2FAAAAAAAAAF8...............",
	".............3AAAAAAAAA9................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................"
]

// The tile (x,y) of the block of the station.
function at(x, y)
{
	return ground(LEFT + x, TOP + y)
}

// A coordinate of the block, as [x, y], with x and y swapped if turned.
function place(x, y, turned)
{
	return turned ? [y, x] : [x, y]
}

// The lines of track of the station, as pairs of places.
function track_lines(turned)
{
	local lines = []
	foreach (line in [[5, 0, 5, 12], [7, 0, 7, 12], [4, 1, 8, 1], [4, 1, 4, 11], [8, 1, 8, 11], [4, 11, 8, 11]]) {
		lines.append([place(line[0], line[1], turned), place(line[2], line[3], turned)])
	}
	return lines
}

// The platforms of the station, as places, row by row.
function platform_places(turned)
{
	local platforms = []
	for (local i = 2; i <= 10; i++) {
		foreach (x in [4, 8]) {
			platforms.append(place(x, i, turned))
		}
	}
	platforms.sort(@(a, b) a[1] != b[1] ? a[1] <=> b[1] : a[0] <=> b[0])
	return platforms
}

// The platforms as buildings() writes them.
function platform_buildings(turned)
{
	return platform_places(turned).reduce(@(list, p) list + "(" + (LEFT + p[0]) + "," + (TOP + p[1]) + ") " + PLATFORM + " ", "")
}

// The platforms as station_tiles writes them.
function platform_tiles(turned)
{
	return platform_places(turned).reduce(@(list, p) list + "(" + (LEFT + p[0]) + "," + (TOP + p[1]) + ")", "")
}

// Click on the tile (x,y) of the block with the station tool, and check that nothing
// outside the block changes. Returns the result of the click.
function station_at(x, y, keys, what)
{
	local before = map_state()
	local result = work(pl, at(x, y), keys)
	assert_equal(map_changes(before, map_state(), LEFT, TOP), "", what + ", changes outside the block")
	return result
}

// Remove the platforms and the tracks of the station.
function remove_station(turned)
{
	local remover = command_x(tool_remover)
	foreach (p in platform_places(turned)) {
		assert_equal(remover.work(pl, at(p[0], p[1])), null, "remove the platform at " + p[0] + "," + p[1])
	}
	local way_remover = command_x(tool_remove_way)
	foreach (line in track_lines(turned)) {
		local a = line[0]
		local b = line[1]
		assert_equal(way_remover.work(pl, at(a[0], a[1]), at(b[0], b[1]), "" + wt_rail), null, "remove a track")
	}
	local empty = ""
	for (local x = 0; x < world.get_size().x; x++) {
		empty += "."
	}
	local rows = []
	for (local y = 0; y < world.get_size().y; y++) {
		rows.append(empty)
	}
	assert_rails(rows, "after removing the station")
	assert_equal(buildings(), "", "buildings after removing the station")
}

// A click lays the tracks and the platforms, and the platforms are one station.
function check_station(turned, rails, what)
{
	local keys = turned ? shift_pressed : 0
	assert_equal(station_at(1, 1, keys, what), null, what + ", result")
	assert_rails(rails, what)
	assert_equal(buildings(), platform_buildings(turned), what + ", platforms")
	local first = platform_places(turned)[0]
	assert_equal(station_tiles(LEFT + first[0], TOP + first[1]), platform_tiles(turned), what + ", one station")
	assert_second_click(LEFT + 1, TOP + 1, keys, what)
	remove_station(turned)
}

function test_station()
{
	check_station(false, station_rails, "station")
}

function test_turned()
{
	check_station(true, turned_rails, "turned station")
}

function start()
{
	// in 1/100 credits: enough for the station
	pl.book_cash(100000000)
	load_tool("grid_station")
	run_tests([test_station, test_turned])
}
