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

// The cheapest signal in 1930, and what it costs, in 1/100 credits.
const SIGNAL = "ng_signal"
const SIGNAL_COST = 75000

// The cheapest pre-signal in 1930.
const PRE_SIGNAL = "ng_presignal"

// The slowest track on the ground in 1930.
const SLOWEST_TRACK = "narrowgauge_track"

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

// The platforms of the station, as places, row by row. A sort could not be paused.
function platform_places(turned)
{
	local platforms = []
	if (turned) {
		foreach (y in [4, 8]) {
			for (local x = 2; x <= 10; x++) {
				platforms.append([x, y])
			}
		}
		return platforms
	}
	for (local y = 2; y <= 10; y++) {
		foreach (x in [4, 8]) {
			platforms.append([x, y])
		}
	}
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

// All signals on the map, row by row, each with the directions in which trains may leave its
// tile.
function signals()
{
	local list = ""
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			local signal = ground(x, y).find_object(mo_signal)
			if (signal != null) {
				list += signal_text(x - LEFT, y - TOP, signal.get_desc().get_name(), ground(x, y).get_way_dirs_masked(wt_rail))
			}
		}
	}
	return list
}

// A signal on the tile (x,y) of the block, as signals() writes it.
function signal_text(x, y, name, dirs)
{
	return "(" + x + "," + y + ") " + name + " " + dirs + " "
}

// The signals at both ends of the four tracks, as signals() writes them. Trains drive on the
// right: south on x = 4 and 5 and north on x = 7 and 8, or if turned, west on y = 4 and 5 and
// east on y = 7 and 8.
function track_signals(turned)
{
	local list = ""
	if (turned) {
		foreach (y in [4, 5, 7, 8]) {
			foreach (x in [2, 10]) {
				list += signal_text(x, y, SIGNAL, y < 6 ? dir.west : dir.east)
			}
		}
		return list
	}
	foreach (y in [2, 10]) {
		foreach (x in [4, 5, 7, 8]) {
			list += signal_text(x, y, SIGNAL, x < 6 ? dir.south : dir.north)
		}
	}
	return list
}

// Remove every signal on the map. player is the one whose signals they are.
function remove_signals(player = pl)
{
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			if (ground(x, y).find_object(mo_signal) != null) {
				assert_equal(command_x(tool_remover).work(player, ground(x, y)), null, "remove the signal at " + x + "," + y)
			}
		}
	}
	assert_equal(signals(), "", "signals after removing them")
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

// A click on the tile (x,y) of the block builds nothing and opens no window: the result is
// null. The news line shows the text, or nothing if it is null.
function assert_no_station(x, y, text, what)
{
	local before = map_state()
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, at(x, y)), null, what + ", result")
	assert_news(text, what)
	assert_map_unchanged(before, money, what)
}

// The last click showed this text in the news line, at the middle of the block, or
// nothing if it is null.
function assert_news(text, what)
{
	local shown = news.reduce(@(list, line) list + "[" + line + "]", "")
	assert_equal(shown, text == null ? "" : "[" + text + " (" + (LEFT + 6) + "," + (TOP + 6) + ")]", what + ", news")
}

// Remove the signals, the platforms and the tracks of the station. left_out says that it has no track on
// (7,12). player is the one whose station it is.
function remove_station(turned, left_out = false, player = pl)
{
	// the game removes the signal of a tile before its platform
	remove_signals(player)
	local remover = command_x(tool_remover)
	foreach (p in platform_places(turned)) {
		assert_equal(remover.work(player, at(p[0], p[1])), null, "remove the platform at " + p[0] + "," + p[1])
	}
	local way_remover = command_x(tool_remove_way)
	foreach (line in track_lines(turned)) {
		local a = line[0]
		local b = line[1]
		if (left_out && b[0] == 7 && b[1] == 12) b = [7, 11]
		assert_equal(way_remover.work(player, at(a[0], a[1]), at(b[0], b[1]), "" + wt_rail), null, "remove a track")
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

// The height of the flat map.
const Z0 = 0

// Bring every tile of the block and the ring around it down to flat land at Z0 again,
// as the public player, who always has the money.
function level_block()
{
	local changed = true
	while (changed) {
		changed = false
		for (local y = TOP - 1; y <= TOP + 13; y++) {
			for (local x = LEFT - 1; x <= LEFT + 13; x++) {
				local tile = ground(x, y)
				if ((tile.z > Z0 || tile.get_slope() != slope.flat)
					&& command_x.set_slope(player_x(1), tile, slope.all_down_slope) == null) {
					changed = true
				}
			}
		}
	}
	for (local y = 0; y <= 12; y++) {
		assert_equal(land_row(LEFT, TOP + y), "0.0.0.0.0.0.0.0.0.0.0.0.0.", "level again, land in row " + y)
	}
}

// Give the tile (x,y) of the block this slope, as the public player.
function slope_at(x, y, s)
{
	assert_equal(command_x.set_slope(player_x(1), at(x, y), s), null, "slope at " + x + "," + y)
}

// Raise the track tiles inside x = 4..8, y = 1..11 by one level, all but (4,5).
function raise_tracks()
{
	foreach (p in track_tiles()) {
		if (p[1] >= 1 && p[1] <= 11 && (p[0] != 4 || p[1] != 5)) raise(LEFT + p[0], TOP + p[1], 1)
	}
}

// The track tiles go to the height that needs the fewest slope changes: only the one raised
// tile changes.
function test_cheapest_height()
{
	assert_equal(ground(LEFT + 1, TOP + 1).z, Z0, "height of the map")
	raise(LEFT + 4, TOP + 5, 1)
	assert_equal(plan_station(pl, LEFT, TOP, false).change_count, 1, "cheapest height, slope changes")
	news.clear()
	assert_equal(station_at(1, 1, 0, "cheapest height"), null, "cheapest height, result")
	assert_built(array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0."), station_rails, "cheapest height")
	remove_station(false)
}

// The track tiles inside x = 4..8, y = 1..11 go to one height. The land between the tracks and
// the track ends, which are ramps up to that height, stay as they are.
function test_slopes()
{
	raise_tracks()
	foreach (x in [5, 7]) {
		slope_at(x, 0, dir.to_slope(dir.south))
		slope_at(x, 12, dir.to_slope(dir.north))
	}
	assert_equal(station_at(1, 1, 0, "slopes"), null, "slopes, result")
	local land = [
		"0.0.0.0.0.0s0.0s0.0.0.0.0.",
		"0.0.0.0.1.1.1.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.1.1.1.0.0.0.0.",
		"0.0.0.0.0.0n0.0n0.0.0.0.0."
	]
	foreach (y, row in land) {
		assert_equal(land_row(LEFT, TOP + y), row, "slopes, land in row " + y)
	}
	assert_rails(station_rails, "slopes")
	assert_equal(buildings(), platform_buildings(false), "slopes, platforms")
	assert_equal(station_tiles(LEFT + 4, TOP + 2), platform_tiles(false), "slopes, one station")
	remove_station(false)
	level_block()
}

// The block has this land, as land_row writes its 13 rows, and the station with these
// rails. The news line shows nothing.
function assert_built(land, rails, what)
{
	assert_news(null, what)
	foreach (y, row in land) {
		assert_equal(land_row(LEFT, TOP + y), row, what + ", land in row " + y)
	}
	assert_rails(rails, what)
	assert_equal(buildings(), platform_buildings(false), what + ", platforms")
	assert_equal(station_tiles(LEFT + 4, TOP + 2), platform_tiles(false), what + ", one station")
}

// The track ends are flat, but the station is one level higher, so they are raised too.
function test_ends()
{
	raise_tracks()
	news.clear()
	assert_equal(station_at(1, 1, 0, "ends"), null, "ends, result")
	assert_built([
		"0.0.0.0.0.1.0.1.0.0.0.0.0.",
		"0.0.0.0.1.1.1.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.0.1.1.0.0.0.0.",
		"0.0.0.0.1.1.1.1.1.0.0.0.0.",
		"0.0.0.0.0.1.0.1.0.0.0.0.0."
	], station_rails, "ends")
	assert_second_click(LEFT + 1, TOP + 1, 0, "ends")
	remove_station(false)
	level_block()
}

// station_rails, but with these directions on some tiles, as [x, y, directions] in the
// coordinates of the block.
function rails_with(tiles)
{
	local rows = clone station_rails
	foreach (tile in tiles) {
		local x = LEFT + tile[0]
		local y = TOP + tile[1]
		rows[y] = rows[y].slice(0, x) + tile[2] + rows[y].slice(x + 1)
	}
	return rows
}

// The heights that need the fewest slope changes do not work, but another one does.
function test_other_heights()
{
	// (6,6) is 8 levels above the land around the station, so only 4 is within a cliff of
	// both.
	foreach (p in [[5, 6], [7, 6], [6, 5], [6, 7]]) {
		raise(LEFT + p[0], TOP + p[1], 4)
	}
	raise(LEFT + 6, TOP + 6, 8)
	news.clear()
	assert_equal(station_at(1, 1, 0, "tower"), null, "tower, result")
	assert_built([
		"0.0.0.0.0.4.0.4.0.0.0.0.0.",
		"0.0.0.0.4.4.4.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.4.4.4.0.0.0.0.",
		"0.0.0.0.4.4.8.4.4.0.0.0.0.",
		"0.0.0.0.4.4.4.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.0.4.4.0.0.0.0.",
		"0.0.0.0.4.4.4.4.4.0.0.0.0.",
		"0.0.0.0.0.4.0.4.0.0.0.0.0."
	], station_rails, "tower")
	assert_second_click(LEFT + 1, TOP + 1, 0, "tower")
	remove_station(false)
	level_block()

	// The track of the next block keeps its end at Z0, so the station has to be there too.
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	assert_equal(command_x.build_way(pl, at(5, -3), at(5, 0), rail, true), null, "track of the next block")
	raise(LEFT + 4, TOP + 5, 1)
	news.clear()
	assert_equal(station_at(1, 1, 0, "fixed end"), null, "fixed end, result")
	assert_built(array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0."),
		rails_with([[5, -3, "4"], [5, -2, "5"], [5, -1, "5"], [5, 0, "5"]]), "fixed end")
	assert_second_click(LEFT + 1, TOP + 1, 0, "fixed end")
	remove_way(5, -3, 5, 0, wt_rail)
	remove_station(false)
}

// The tracks of two next blocks end at different heights, so the station meets only one.
function test_left_out()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	assert_equal(command_x.build_way(pl, at(5, -3), at(5, 0), rail, true), null, "track at Z0")
	for (local y = 12; y <= 15; y++) {
		raise(LEFT + 7, TOP + y, 1)
	}
	assert_equal(command_x.build_way(pl, at(7, 12), at(7, 15), rail, true), null, "track at Z0 + 1")
	news.clear()
	assert_equal(station_at(1, 1, 0, "left out"), null, "left out, result")
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0.")
	land[12] = "0.0.0.0.0.0.0.1.0.0.0.0.0."
	assert_built(land, rails_with([[5, -3, "4"], [5, -2, "5"], [5, -1, "5"], [5, 0, "5"],
		[7, 11, "B"], [7, 12, "4"], [7, 13, "5"], [7, 14, "5"], [7, 15, "1"]]), "left out")
	assert_second_click(LEFT + 1, TOP + 1, 0, "left out")
	remove_way(5, -3, 5, 0, wt_rail)
	remove_way(7, 12, 7, 15, wt_rail)
	for (local y = 12; y <= 15; y++) {
		assert_equal(command_x.set_slope(player_x(1), at(7, y), slope.all_down_slope), null, "lower (7," + y + ")")
	}
	remove_station(false, true)
}

// (6,6) is at Z0 + 9, so the track on (5,6) has to be at Z0 + 5 or higher, because the game
// allows a cliff of no more than 4 levels. The land around the station is at Z0, so the
// track on x = 4 has to be at Z0 + 4 or lower. No height fits both.
function test_steep()
{
	foreach (p in [[4, 6], [8, 6], [5, 5], [5, 7], [7, 5], [7, 7], [6, 4], [6, 8]]) {
		raise(LEFT + p[0], TOP + p[1], 1)
	}
	raise(LEFT + 6, TOP + 6, 4)
	foreach (p in [[5, 6], [7, 6], [6, 5], [6, 7]]) {
		raise(LEFT + p[0], TOP + p[1], 5)
	}
	raise(LEFT + 6, TOP + 6, 5)
	assert_no_station(1, 1, "The land is too steep for a train station", "steep")
	level_block()
}

// Lowering a corner of the land beside a tower leaves a cliff of 6 levels, but a change of a slope cannot
// leave one of more than 4. So the track tile at the cliff cannot move by one level.
function test_high_cliffs()
{
	foreach (c in [
		// the track tile, which is the tower, and the far corner of the tile next to it
		["low tile to the north", 4, 1, 4, 0], ["low tile to the west", 4, 6, 3, 6],
		["low tile to the east", 8, 6, 10, 6], ["low tile to the south", 4, 11, 4, 13],
		// the tower next to the track tile, and the far corner of the track tile
		["tower to the north", 4, 0, 4, 2], ["tower to the west", 3, 6, 5, 6],
		["tower to the east", 9, 6, 8, 6], ["tower to the south", 4, 12, 4, 11]
	]) {
		local what = c[0]
		raise(LEFT + c[1], TOP + c[2], 4)
		for (local i = 0; i < 2; i++) {
			assert_equal(command_x.grid_lower(player_x(1), at(c[3], c[4])), null, what + ", lower the corner")
		}
		assert_no_station(1, 1, "The land is too steep for a train station", what)
		for (local i = 0; i < 2; i++) {
			assert_equal(command_x.grid_raise(player_x(1), at(c[3], c[4])), null, what + ", raise the corner")
		}
		level_block()
	}
}

// The last track built with the rail tool was an elevated one, so the station gets the
// slowest track on the ground.
function test_track()
{
	local ways = way_desc_x
	// the game needs the real way_desc_x to make this list
	local flat = ways.get_available_ways(wt_rail, st_flat)
	::way_desc_x <- { get_default_way_desc = @(wt) { get_name = @() "elevated" }, get_available_ways = @(wt, st) flat }
	news.clear()
	local result = station_at(1, 1, 0, "track")
	::way_desc_x <- ways
	assert_equal(result, null, "track, result")
	assert_news(null, "track")
	assert_rails(station_rails, "track")
	assert_equal(at(5, 6).get_way(wt_rail).get_desc().get_name(), SLOWEST_TRACK, "track, name")
	remove_station(false)
}

// If the operations are not enough even after waiting, the game pauses the tool while it
// builds, and the station is there all the same.
function test_pauses()
{
	local enough = has_station_operations
	::has_station_operations <- @(plan) false
	news.clear()
	local result = station_at(1, 1, 0, "pauses")
	::has_station_operations <- enough
	assert_equal(result, null, "pauses, result")
	assert_built(array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0."), station_rails, "pauses")
	remove_station(false)
}

// Without the money for the whole station, nothing is built. With it, a click costs what
// the tool worked out before.
function test_money()
{
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(10000 - wealth)
	assert_no_station(1, 1, null, "no money")
	pl.book_cash(wealth - 10000)

	raise(LEFT + 4, TOP + 5, 1)
	assert_cost("cost")
	level_block()

	// a faster track over a slower one of the player
	local ways = way_desc_x.get_available_ways(wt_rail, st_flat)
	local named = @(name) ways.filter(@(i, way) way.get_name() == name)[0]
	assert_equal(command_x.build_way(pl, at(5, 3), at(5, 6), named(SLOWEST_TRACK), true), null, "slower track")
	local choose = choose_rail
	::choose_rail <- @() named("narrowgauge_track_fast")
	assert_cost("cost over a slower track")
	::choose_rail <- choose
}

// Build the station, check that it costs what station_cost says, and remove it.
function assert_cost(what)
{
	local cost = station_cost(plan_station(pl, LEFT, TOP, false))
	local before = pl.get_current_net_wealth()
	news.clear()
	assert_equal(station_at(1, 1, 0, what), null, what + ", result")
	assert_news(null, what)
	assert_equal(before - pl.get_current_net_wealth(), cost, what + ", money")
	remove_station(false)
}

// The track tiles of the station, as places in the coordinates of the block.
function track_tiles()
{
	local tiles = []
	for (local y = 0; y <= 12; y++) {
		foreach (x, mark in station_rails[TOP + y].slice(LEFT, LEFT + 13)) {
			if (mark != '.') tiles.append([x, y])
		}
	}
	return tiles
}

// The track tiles are flat at one height below 0, so the station stays there.
function test_below_zero()
{
	foreach (p in track_tiles()) {
		slope_at(p[0], p[1], slope.all_down_slope)
	}
	news.clear()
	assert_equal(station_at(1, 1, 0, "below zero"), null, "below zero, result")
	local ends = "0.0.0.0.0.-1.0.-1.0.0.0.0.0."
	local loop = "0.0.0.0.-1.-1.-1.-1.-1.0.0.0.0."
	local row = "0.0.0.0.-1.-1.0.-1.-1.0.0.0.0."
	assert_built([ends, loop, row, row, row, row, row, row, row, row, row, loop, ends], station_rails, "below zero")
	remove_station(false)
	foreach (p in track_tiles()) {
		raise(LEFT + p[0], TOP + p[1], 1)
	}
	level_block()
}

// Raise ("1") or drain ("-1") the water on the tile (x,y) of the block by one level, as the
// public player. On dry land, "1" puts water at the height of the tile.
function change_water(x, y, by)
{
	assert_equal(command_x(tool_change_water_height).work(player_x(1), at(x, y), by), null, "water at " + x + "," + y)
}

// Put a pond of one tile at this height on the tile (x,y) of the block, with a rim that is
// one level higher.
function make_pond(x, y, height)
{
	raise(LEFT + x, TOP + y, height)
	for (local dy = -1; dy <= 1; dy++) {
		for (local dx = -1; dx <= 1; dx++) {
			if (dx != 0 || dy != 0) raise(LEFT + x + dx, TOP + y + dy, height + 1)
		}
	}
	change_water(x, y, "1")
	assert_equal(at(x, y).is_water(), true, "pond")
	assert_equal(at(x, y).z, height, "height of the pond")
}

// Water matters only next to a track tile that changes, and there it always does.
function test_water()
{
	// a pond in the corner of the block, higher than the station
	make_pond(0, 0, 2)
	news.clear()
	assert_equal(station_at(1, 1, 0, "pond"), null, "pond, result")
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0.")
	land[0] = "2.3.0.0.0.0.0.0.0.0.0.0.0."
	land[1] = "3.3.0.0.0.0.0.0.0.0.0.0.0."
	assert_built(land, station_rails, "pond")
	remove_station(false)
	change_water(0, 0, "-1")
	level_block()

	// The player's track is as low as the pond, so the track tiles next to the pond would
	// become water at that height.
	make_pond(3, 5, 0)
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	assert_equal(command_x.build_way(pl, at(5, 3), at(5, 6), rail, true), null, "track by the pond")
	assert_no_station(1, 1, "The land is too steep for a train station", "track by the pond")
	remove_way(5, 3, 5, 6, wt_rail)
	change_water(3, 5, "-1")
	level_block()
}

// The game does not limit the money of the public player, so the tool does not either.
function test_public_player()
{
	local public_player = player_x(1)
	local wealth = public_player.get_current_net_wealth()
	public_player.book_cash(-1000000 - wealth)
	news.clear()
	assert_equal(work(public_player, at(1, 1)), null, "public player, result")
	assert_news(null, "public player")
	assert_rails(station_rails, "public player")
	assert_equal(buildings(), platform_buildings(false), "public player, platforms")
	remove_station(false, false, public_player)
	public_player.book_cash(wealth - public_player.get_current_net_wealth())
}

// What keeps the tool from building anywhere, and a refusal of the game, go to the news line.
function test_messages()
{
	local ways = way_desc_x
	::way_desc_x <- { get_default_way_desc = @(wt) null, get_available_ways = @(wt, st) [] }
	assert_no_station(1, 1, "Choose a track on the ground with the rail tool first", "no track")
	::way_desc_x <- ways

	local pick = pick_platform
	::pick_platform <- @() "No platform for a train station can be built now"
	assert_no_station(1, 1, "No platform for a train station can be built now", "no platform")
	::pick_platform <- pick

	local build = build_station
	::build_station <- @(player, plan) "refused"
	assert_no_station(1, 1, "refused", "refused by the game")
	// the game also refuses without a reason
	::build_station <- @(player, plan) ""
	assert_no_station(1, 1, null, "refused without a reason")
	::build_station <- build
}

// A click in which the game refuses this call of the command, see refuse_command. The tool stops at that
// call and shows the reason of the game. The block then has this land in row 5, these rails, these
// platforms, as [x, y], and these signals.
function assert_stops(command, number, land, rails, platforms, signs, what)
{
	news.clear()
	local result = null
	local calls = refuse_command(command, number, function() {
		result = station_at(1, 1, 0, what)
	})
	assert_equal(result, null, what + ", result")
	assert_news("refused", what)
	assert_equal(calls, number, what + ", calls")
	assert_equal(land_row(LEFT, TOP + 5), land, what + ", land in row 5")
	assert_rails(rails, what)
	local expected = platforms.reduce(@(list, p) list + "(" + (LEFT + p[0]) + "," + (TOP + p[1]) + ") " + PLATFORM + " ", "")
	assert_equal(buildings(), expected, what + ", platforms")
	assert_equal(signals(), signs, what + ", signals")
}

// The game refuses a command, so the tool stops at once. What it built before stays, and each click
// here gets further than the one before.
function test_refused_commands()
{
	local remover = command_x(tool_remover)
	local flat = "0.0.0.0.0.0.0.0.0.0.0.0.0."
	// in row 5, the first track tile is too low, the second one is tilted, and the other two are too high
	slope_at(4, 5, slope.all_down_slope)
	slope_at(5, 5, dir.to_slope(dir.north))
	raise(LEFT + 7, TOP + 5, 1)
	raise(LEFT + 8, TOP + 5, 1)
	assert_stops("set_slope", 1, "0.0.0.0.-1.0n0.1.1.0.0.0.0.", empty_rows(), [], "", "refused raise")
	assert_stops("set_slope", 2, "0.0.0.0.0.0n0.1.1.0.0.0.0.", empty_rows(), [], "", "refused levelling")
	assert_stops("set_slope", 2, "0.0.0.0.0.0.0.1.1.0.0.0.0.", empty_rows(), [], "", "refused lowering")

	local rails = empty_rows()
	put(rails, LEFT + 5, TOP, "4")
	for (local y = 1; y <= 11; y++) put(rails, LEFT + 5, TOP + y, "5")
	put(rails, LEFT + 5, TOP + 12, "1")
	assert_stops("build_way", 2, flat, rails, [], "", "refused track")

	assert_stops("build_station", 2, flat, station_rails, [[4, 2]], "", "refused platform")
	assert_equal(remover.work(pl, at(4, 2)), null, "remove the platform")

	// the temporary platform on (5,2) is gone, and those on (6,1) and (7,2) stay
	local platforms = [[6, 1], [4, 2], [7, 2]].extend(platform_places(false).slice(1))
	assert_stops(tool_remover, 2, flat, station_rails, platforms, "", "refused removal")
	assert_equal(remover.work(pl, at(6, 1)), null, "remove the platform on (6,1)")
	assert_equal(remover.work(pl, at(7, 2)), null, "remove the platform on (7,2)")

	// the first signal takes two calls
	assert_stops("build_sign_at", 3, flat, station_rails, platform_places(false), signal_text(4, 2, SIGNAL, dir.south),
		"refused signal")

	news.clear()
	assert_equal(station_at(1, 1, 0, "nothing refused"), null, "nothing refused, result")
	assert_built(array(13, flat), station_rails, "nothing refused")
	assert_signals(track_signals(false), false, "nothing refused")
	remove_station(false)
}

// Remove the way of this type from (x1,y1) to (x2,y2) of the block.
function remove_way(x1, y1, x2, y2, type)
{
	assert_equal(command_x(tool_remove_way).work(pl, at(x1, y1), at(x2, y2), "" + type), null, "remove a way")
}

// Something on a track tile, or a station next to a platform, keeps the tool from building,
// without a message.
// The track of a neighbouring block at a track end does not.
function test_in_the_way()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	local rail = way_desc_x.get_default_way_desc(wt_rail)

	assert_equal(command_x.build_way(player_x(1), at(5, 3), at(5, 4), rail, true), null, "public rail")
	assert_no_station(1, 1, null, "public rail")
	assert_equal(command_x(tool_remove_way).work(player_x(1), at(5, 3), at(5, 4), "" + wt_rail), null, "remove the public rail")

	assert_equal(command_x.build_way(pl, at(4, 1), at(4, 3), rail, true), null, "rail for one platform")
	assert_equal(command_x.build_station(pl, at(4, 2), building_desc_x(PLATFORM)), null, "one platform")
	assert_no_station(1, 1, null, "one platform")
	assert_equal(command_x(tool_remover).work(pl, at(4, 2)), null, "remove the platform")
	remove_way(4, 1, 4, 3, wt_rail)

	// a temporary platform goes on (5,2), and removing it would remove the signal instead
	assert_equal(command_x.build_way(pl, at(5, 1), at(5, 3), rail, true), null, "rail for a signal")
	assert_equal(command_x.build_sign_at(pl, at(5, 2), sign_desc_x(SIGNAL)), null, "one signal")
	assert_no_station(1, 1, null, "one signal")
	remove_signals()
	remove_way(5, 1, 5, 3, wt_rail)

	// the station has no signal in the middle of its tracks
	assert_equal(command_x.build_way(pl, at(5, 5), at(5, 7), rail, true), null, "rail for a signal in the middle")
	assert_equal(command_x.build_sign_at(pl, at(5, 6), sign_desc_x(SIGNAL)), null, "signal in the middle")
	assert_no_station(1, 1, null, "signal in the middle of a track")
	remove_signals()
	remove_way(5, 5, 5, 7, wt_rail)

	assert_equal(command_x.build_road(pl, at(3, 1), at(3, 3), road, true, true), null, "road for a stop")
	assert_equal(command_x.build_station(pl, at(3, 2), building_desc_x("road_busstop1845medium_post")), null, "stop")
	assert_no_station(1, 1, null, "stop next to a platform")
	raise(LEFT + 8, TOP + 5, 1)
	assert_no_station(1, 1, null, "stop next to a platform, uneven land")
	assert_equal(command_x.set_slope(player_x(1), at(8, 5), slope.all_down_slope), null, "level again")
	assert_equal(command_x(tool_remover).work(pl, at(3, 2)), null, "remove the stop")
	remove_way(3, 1, 3, 3, wt_road)

	// the map tile (37,37), whose block goes over the edge of the map
	assert_no_station(25, 25, null, "off the map")

	assert_equal(command_x.build_way(pl, at(5, -3), at(5, 0), rail, true), null, "track of the next block")
	assert_equal(station_at(1, 1, 0, "next block"), null, "next block, result")
	assert_equal(at(5, 0).get_way_dirs(wt_rail), dir.northsouth, "next block, track end")
	assert_equal(buildings(), platform_buildings(false), "next block, platforms")
	remove_way(5, -3, 5, 0, wt_rail)
	remove_station(false)
}

// All platforms of the station are there, but the two rows are two stations, because nothing
// joined them. The tool changes nothing. The signals are missing, so it would have something to add.
function test_two_stations()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	foreach (line in track_lines(false)) {
		local a = line[0]
		local b = line[1]
		assert_equal(command_x.build_way(pl, at(a[0], a[1]), at(b[0], b[1]), rail, true), null, "two stations, track")
	}
	foreach (p in platform_places(false)) {
		assert_equal(command_x.build_station(pl, at(p[0], p[1]), building_desc_x(PLATFORM)), null, "two stations, platform")
	}
	assert_rails(station_rails, "two stations")
	assert_equal(buildings(), platform_buildings(false), "two stations, platforms")
	local row = @(x) platform_places(false).filter(@(i, p) p[0] == x)
		.reduce(@(list, p) list + "(" + (LEFT + p[0]) + "," + (TOP + p[1]) + ")", "")
	assert_equal(block_stations(LEFT, TOP), " " + row(4) + " " + row(8), "two stations, stations")
	assert_no_station(1, 1, null, "two stations")
	remove_station(false)
}

// Water on a track tile, or the player's track across it, keeps the tool from building, without a
// message.
function test_blocked_track_tiles()
{
	make_pond(4, 5, 0)
	assert_no_station(1, 1, null, "water on a track tile")
	change_water(4, 5, "-1")
	level_block()

	// the track of the station goes north and south on (4,5)
	local across = [[3, 5, 4, 5]]
	build_tracks(across)
	assert_no_station(1, 1, null, "track across a track tile")
	remove_tracks(across)
}

// The station has exactly these signals, as signals() writes them, and all its platforms as
// one station.
function assert_signals(expected, turned, what)
{
	assert_equal(signals(), expected, what + ", signals")
	assert_equal(buildings(), platform_buildings(turned), what + ", platforms")
	local first = platform_places(turned)[0]
	assert_equal(station_tiles(LEFT + first[0], TOP + first[1]), platform_tiles(turned), what + ", one station")
}

// Every track has a signal at both of its ends.
function test_signals()
{
	foreach (turned in [false, true]) {
		local what = turned ? "turned signals" : "signals"
		local keys = turned ? shift_pressed : 0
		news.clear()
		assert_equal(station_at(1, 1, keys, what), null, what + ", result")
		assert_news(null, what)
		assert_signals(track_signals(turned), turned, what)
		assert_second_click(LEFT + 1, TOP + 1, keys, what)
		assert_signals(track_signals(turned), turned, what + ", second click")
		remove_station(turned)
	}

	// The player turned a signal. The tool keeps it.
	assert_equal(station_at(1, 1, 0, "turned by hand"), null, "turned by hand, result")
	assert_equal(command_x.build_sign_at(pl, at(4, 2), sign_desc_x(SIGNAL)), null, "turn a signal")
	local by_hand = signals()
	assert_equal(by_hand != track_signals(false), true, "the signal is turned")
	assert_second_click(LEFT + 1, TOP + 1, 0, "turned by hand")
	assert_signals(by_hand, false, "turned by hand")

	// A station without signals gets them, and nothing else.
	remove_signals()
	local before = pl.get_current_net_wealth()
	news.clear()
	assert_equal(station_at(1, 1, 0, "signals added"), null, "signals added, result")
	assert_news(null, "signals added")
	assert_equal(before - pl.get_current_net_wealth(), 8 * SIGNAL_COST, "signals added, money")
	assert_signals(track_signals(false), false, "signals added")
	remove_station(false)

	// no signal can be built now
	local pick = pick_signal
	::pick_signal <- @(pre) null
	news.clear()
	assert_equal(station_at(1, 1, 0, "no signal"), null, "no signal, result")
	::pick_signal <- pick
	assert_news(null, "no signal")
	assert_signals("", false, "no signal")
	remove_station(false)
}

// Build the player's track, or remove it, on these lines of the block, as [x, y, x, y].
function build_tracks(lines)
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	foreach (line in lines) {
		assert_equal(command_x.build_way(pl, at(line[0], line[1]), at(line[2], line[3]), rail, true), null, "track of a next block")
	}
}

function remove_tracks(lines)
{
	foreach (line in lines) {
		remove_way(line[0], line[1], line[2], line[3], wt_rail)
	}
}

// A pre-signal stands where trains enter the station, if the track goes on there.
function test_pre_signals()
{
	local south = signal_text(5, 0, PRE_SIGNAL, dir.south)
	local north = signal_text(7, 12, PRE_SIGNAL, dir.north)
	local entries = [[5, -3, 5, 0], [7, 12, 7, 15]]
	build_tracks(entries)
	news.clear()
	assert_equal(station_at(1, 1, 0, "pre-signals"), null, "pre-signals, result")
	assert_news(null, "pre-signals")
	assert_signals(south + track_signals(false) + north, false, "pre-signals")
	assert_second_click(LEFT + 1, TOP + 1, 0, "pre-signals")
	assert_signals(south + track_signals(false) + north, false, "pre-signals, second click")
	remove_signals()
	remove_tracks(entries)
	remove_station(false)

	// The next blocks get their tracks after the station, and one of them has its pre-signal
	// on the exit (7,0).
	assert_equal(station_at(1, 1, 0, "alone"), null, "alone, result")
	assert_signals(track_signals(false), false, "alone")
	local ends = [[5, -3, 5, 0], [7, -3, 7, 0], [5, 12, 5, 15], [7, 12, 7, 15]]
	build_tracks(ends)
	assert_equal(command_x.build_sign_at(pl, at(7, 0), sign_desc_x(PRE_SIGNAL)), null, "pre-signal on an exit")
	news.clear()
	assert_equal(station_at(1, 1, 0, "added"), null, "added, result")
	assert_news(null, "added")
	local exit = signal_text(7, 0, PRE_SIGNAL, dir.northsouth)
	assert_signals(south + exit + track_signals(false) + north, false, "added")
	remove_signals()
	remove_tracks(ends)
	remove_station(false)

	entries = [[12, 5, 15, 5], [-3, 7, 0, 7]]
	build_tracks(entries)
	news.clear()
	assert_equal(station_at(1, 1, shift_pressed, "turned pre-signals"), null, "turned pre-signals, result")
	assert_news(null, "turned pre-signals")
	// row by row, they come between the signals of y = 5 and y = 7
	local expected = track_signals(true)
	local middle = expected.find("(2,7)")
	expected = expected.slice(0, middle) + signal_text(12, 5, PRE_SIGNAL, dir.west) + signal_text(0, 7, PRE_SIGNAL, dir.east)
		+ expected.slice(middle)
	assert_signals(expected, true, "turned pre-signals")
	assert_second_click(LEFT + 1, TOP + 1, shift_pressed, "turned pre-signals")
	remove_signals()
	remove_tracks(entries)
	remove_station(true)
}

// (4,6) comes down 5 levels and the track tiles beside it 1 level. The game allows a cliff of no more than
// 4 levels, so (4,6) has to come down before the tiles beside it.
function test_slope_order()
{
	foreach (p in [[4, 5], [3, 6], [5, 6], [4, 7]]) {
		raise(LEFT + p[0], TOP + p[1], 1)
	}
	raise(LEFT + 4, TOP + 6, 5)
	assert_equal(plan_station(pl, LEFT, TOP, false).change_count, 8, "slope order, slope changes")
	news.clear()
	assert_equal(station_at(1, 1, 0, "slope order"), null, "slope order, result")
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.0.")
	land[6] = "0.0.0.1.0.0.0.0.0.0.0.0.0."
	assert_built(land, station_rails, "slope order")
	remove_station(false)
	level_block()
}

// The next block's track ends at Z0 and keeps its height. The cheapest height, Z0 + 5, is more
// than a cliff above it, so the track tile next to that end cannot come there. Z0 + 4 works.
function test_cliff_at_end()
{
	for (local y = -1; y <= 13; y++) {
		for (local x = 3; x <= 9; x++) {
			if (x != 7 || y < 12) raise(LEFT + x, TOP + y, 1)
		}
	}
	foreach (p in track_tiles()) {
		if (p[1] >= 1 && p[1] <= 11) raise(LEFT + p[0], TOP + p[1], p[0] == 7 && p[1] == 11 ? 3 : 4)
	}
	// keeps the station above Z0
	raise(LEFT + 6, TOP + 6, 4)
	build_tracks([[7, 12, 7, 15]])
	news.clear()
	assert_equal(station_at(1, 1, 0, "cliff at an end"), null, "cliff at an end, result")
	local ends = "0.0.0.1.1.4.1.4.1.1.0.0.0."
	local loop = "0.0.0.1.4.4.4.4.4.1.0.0.0."
	local row = "0.0.0.1.4.4.1.4.4.1.0.0.0."
	assert_built([ends, loop, row, row, row, row, "0.0.0.1.4.4.5.4.4.1.0.0.0.", row, row, row, row, loop, "0.0.0.1.1.4.1.0.1.1.0.0.0."],
		rails_with([[7, 11, "B"], [7, 12, "4"], [7, 13, "5"], [7, 14, "5"], [7, 15, "1"]]), "cliff at an end")
	assert_second_click(LEFT + 1, TOP + 1, 0, "cliff at an end")
	remove_way(7, 12, 7, 15, wt_rail)
	remove_station(false, true)
	level_block()
}

// Plant a tree on the tile (x,y) of the map.
function plant_tree(x, y)
{
	assert_equal(command_x(tool_plant_tree).work(player_x(1), ground(x, y)), null, "plant a tree")
	assert_equal(ground(x, y).find_object(mo_tree) != null, true, "tree on (" + x + "," + y + ")")
}

// In the block at (0,0), the player's track is one level above the track ends at the edge of the
// map, so the station leaves them out. A tree there stays, and costs nothing.
function test_tree_on_left_out_end()
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	for (local y = 3; y <= 6; y++) raise(5, y, 1)
	assert_equal(command_x.build_way(pl, ground(5, 3), ground(5, 6), rail, true), null, "track one level up")
	local cost = @() station_cost(plan_station(pl, 0, 0, false))
	local bare = cost()
	plant_tree(4, 1)
	assert_equal(cost(), bare + tree_desc_x.get_price(), "price with a tree on a track tile")
	plant_tree(5, 0)
	assert_equal(cost(), bare + tree_desc_x.get_price(), "price with a tree on a left-out end")
	foreach (p in [[4, 1], [5, 0]]) {
		assert_equal(command_x(tool_remover).work(player_x(1), ground(p[0], p[1])), null, "remove a tree")
	}
	assert_equal(command_x(tool_remove_way).work(pl, ground(5, 3), ground(5, 6), "" + wt_rail), null, "remove the track")
	for (local y = 3; y <= 6; y++) assert_equal(command_x.set_slope(player_x(1), ground(5, y), slope.all_down_slope), null, "level again")
}

// A click with Ctrl marks the track tiles of the station and shows its price, also without the
// money for it, and builds nothing. The price is what the click without Ctrl costs.
function test_preview()
{
	foreach (turned in [false, true]) {
		raise(LEFT + 4, TOP + 5, 1)
		plant_tree(LEFT + 5, TOP + 6)
		local what = turned ? "turned preview" : "preview"
		local keys = turned ? shift_pressed : 0
		local wealth = pl.get_current_net_wealth()
		pl.book_cash(10000 - wealth)
		local before = map_state()
		local money = pl.get_current_net_wealth()
		local text = preview(LEFT + 1, TOP + 1, keys)
		assert_map_unchanged(before, money, what)
		pl.book_cash(wealth - 10000)
		local tiles = track_tiles().map(@(p) place(p[0], p[1], turned))
		sleep()
		tiles.sort(@(a, b) a[1] != b[1] ? a[1] <=> b[1] : a[0] <=> b[0])
		local expected = tiles.reduce(@(list, p) list + "(" + (LEFT + p[0]) + "," + (TOP + p[1]) + ")", "")
		assert_equal(marked_tiles(), expected, what + ", marked tiles")

		// The game removes the markers and calls init, and later step.
		markers.clear()
		init(pl)
		assert_equal(marked_tiles(), "", what + ", marked tiles after init")
		step()
		assert_equal(marked_tiles(), expected, what + ", marked tiles after step")

		money = pl.get_current_net_wealth()
		assert_equal(station_at(1, 1, keys, what), null, what + ", result of the click")
		assert_equal(text, "null: Train station: about " + credits_text(money - pl.get_current_net_wealth()) + " (18,18)", what + ", text")
		init(pl)
		step()
		assert_equal(marked_tiles(), "", what + ", marked tiles after the click")
		assert_equal(preview(LEFT + 1, TOP + 1, keys), "null: Train station: about 0 credits (18,18)", what + ", finished station")
		remove_station(turned)
		level_block()
	}

	// what keeps a click from building
	local pick = pick_platform
	::pick_platform <- @() "No platform for a train station can be built now"
	assert_equal(preview(LEFT + 1, TOP + 1), "null: No platform for a train station can be built now (18,18)", "no platform, preview")
	::pick_platform <- pick
	assert_equal(marked_tiles(), "", "no platform, marked tiles")
	assert_equal(preview(37, 37), "null: ", "off the map, preview")
}

// A click on the block builds nothing, and the news line says that a road is in the way. A preview
// says the same, and marks nothing.
function assert_road_in_way(what)
{
	local text = "A road is in the way of the train station"
	assert_no_station(1, 1, text, what)
	assert_equal(preview(LEFT + 1, TOP + 1), "null: " + text + " (18,18)", what + ", preview")
	assert_equal(marked_tiles(), "", what + ", marked tiles")
}

// A road on a track tile keeps the tool from building, and it says so.
function test_road_in_the_way()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	local rail = way_desc_x.get_default_way_desc(wt_rail)

	assert_equal(command_x.build_road(pl, at(3, 6), at(4, 6), road, true, true), null, "road")
	assert_road_in_way("road out of the grid")

	// the tool finds this rail before the road
	assert_equal(command_x.build_way(player_x(1), at(5, 3), at(5, 4), rail, true), null, "public rail")
	assert_road_in_way("road and public rail")
	assert_equal(command_x(tool_remove_way).work(player_x(1), at(5, 3), at(5, 4), "" + wt_rail), null, "remove the public rail")
	remove_way(3, 6, 4, 6, wt_road)

	// The outer road of the block to the north is on two track ends. The tracks of a turned
	// station do not touch it.
	assert_equal(command_x.build_road(pl, at(0, 0), at(12, 0), road, true, true), null, "outer road")
	assert_road_in_way("outer road of the next block")
	news.clear()
	assert_equal(station_at(1, 1, shift_pressed, "turned beside the road"), null, "turned beside the road, result")
	assert_news(null, "turned beside the road")
	assert_rails(turned_rails, "turned beside the road")
	remove_station(true)
	remove_way(0, 0, 12, 0, wt_road)
}

function start()
{
	// in 1/100 credits: enough for the stations of all tests
	pl.book_cash(100000000000)
	load_tool("grid_station")
	run_tests([test_station, test_turned, test_slopes, test_ends, test_other_heights, test_left_out, test_steep, test_track, test_pauses, test_money, test_messages, test_refused_commands, test_in_the_way, test_two_stations, test_blocked_track_tiles, test_below_zero, test_water,
		test_public_player, test_signals, test_pre_signals, test_cheapest_height, test_slope_order, test_cliff_at_end, test_high_cliffs, test_tree_on_left_out_end, test_preview, test_road_in_the_way])
}
