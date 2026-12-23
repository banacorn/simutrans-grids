// Tests the grid tools on uneven land. The map is the flat one of neighbours_1930,
// and each test first raises or lowers some tiles. The blocks that the tests build
// stay, so every test uses blocks of its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: slopes"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

function build_road(x1, y1, x2, y2)
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(x1, y1), ground(x2, y2), road, true, true), null, "build road")
}

// The tiles that have a marker, row by row, with their heights.
function marked()
{
	local size = world.get_size()
	local texts = array(size.x * size.y, "")
	foreach (tile in markers) {
		texts[tile.y * size.x + tile.x] += "(" + tile.x + "," + tile.y + "," + tile.z + ")"
	}
	local list = ""
	foreach (text in texts) {
		list += text
	}
	return list
}

// What marked() returns if only the roads of the block at (left,top) have markers.
function block_markers(left, top, turned = false)
{
	local list = ""
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			if ((x - left) % (turned ? 3 : 6) == 0 || (y - top) % (turned ? 6 : 3) == 0) {
				list += "(" + x + "," + y + "," + ground(x, y).z + ")"
			}
		}
	}
	return list
}

// A click with Ctrl shows the price and marks the roads of the block.
function test_preview()
{
	raise(12, 15, 1)
	raise(13, 15, 1)
	assert_equal(is_valid_pos(pl, ground(13, 13), null), 1, "clicks that the tool needs")
	assert_equal(preview(13, 13), "null: Grid block: about 6,089 credits (18,18)", "preview, text")
	assert_equal(marked(), block_markers(12, 12), "preview, markers")
	assert_no_roads("preview")
	assert_equal(buildings(), "", "preview, buildings")

	// The game removes the markers and calls init, and later step.
	markers.clear()
	assert_equal(init(pl), true, "init, result")
	assert_equal(marked(), "", "init, markers")
	step()
	assert_equal(marked(), block_markers(12, 12), "first step, markers")
	step()
	assert_equal(marked(), block_markers(12, 12), "second step, markers")

	// a preview of another block, and a block that cannot be built
	assert_equal(preview(1, 1), "null: Grid block: about 89 credits (6,6)", "flat block, text")
	assert_equal(marked(), block_markers(0, 0), "flat block, markers")
	assert_equal(preview(1, 1, shift_pressed), "null: Grid block: about 89 credits (6,6)", "turned block, text")
	assert_equal(marked(), block_markers(0, 0, true), "turned block, markers")
	assert_equal(preview(37, 37), "null: ", "refused preview, text")
	init(pl)
	step()
	assert_equal(marked(), "", "refused preview, markers")

	// the next test builds the block
	preview(13, 13)
}

// Only roads at the left edge of the block need ramps.
function test_uneven_roads()
{
	assert_equal(build_at(13, 13, "uneven roads"), null, "uneven roads, result")

	local land = array(13, flat)
	land[2] = "0s0.0.0.0.0.0.0.0.0.0.0.0."
	land[3] = "1.1.0w0.0.0.0.0.0.0.0.0.0."
	land[4] = "0n0.0.0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 12, land, "uneven roads")
	init(pl)
	step()
	assert_equal(marked(), "", "uneven roads, markers")
}

// The junction (30,15) is one level above the place for a stop at (33,15), so there are
// ramps on both sides of it.
function test_uneven_stops()
{
	raise(27, 15, 1)
	raise(28, 15, 1)
	raise(29, 15, 1)
	raise(30, 15, 2)
	assert_equal(build_at(25, 13, "uneven stops"), null, "uneven stops, result")

	local land = array(13, flat)
	land[1] = "0.0.0.0.0.0.0s0.0.0.0.0.0."
	land[2] = "0.0.0.0.0.0.1s0.0.0.0.0.0."
	land[3] = "0.0.0e1.1.1e2.1w0w0.0.0.0."
	land[4] = "0.0.0.0.0.0.1n0.0.0.0.0.0."
	land[5] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
	assert_block(24, 12, land, "uneven stops")
}

// The game does not reshape the edge of the map or a tile with a road.
function test_fixed_tiles()
{
	// 3 levels above the road that it shares with the block of test_uneven_roads
	for (local y = 25; y <= 36; y++) {
		for (local x = 12; x <= 24; x++) {
			raise(x, y, 3)
		}
	}
	assert_equal(build_at(13, 25, "shared road"), null, "shared road, result")
	local land = array(13, "3.3.3.3.3.3.3.3.3.3.3.3.3.")
	land[0] = flat
	land[1] = "0s3.3.3.3.3.0s3.3.3.3.3.0s"
	land[2] = "1s3.3.3.3.3.1s3.3.3.3.3.1s"
	land[3] = "2.2e3.3.3.2w2.2e3.3.3.2w2."
	land[4] = "2s3.3.3.3.3.2s3.3.3.3.3.2s"
	assert_block(12, 24, land, "shared road")

	raise(1, 3, 4)
	raise(2, 3, 4)
	raise(3, 3, 4)
	assert_equal(build_at(1, 1, "map edge"), null, "map edge, result")
	land = array(13, flat)
	land[3] = "0.0e1e2.1w0w0.0.0.0.0.0.0."
	assert_block(0, 0, land, "map edge")

	// The road is 2 ramps away from the corner at the map edge.
	raise(23, 3, 3)
	raise(24, 3, 3)
	build_road(23, 3, 24, 3)
	assert_refused(24, 0, "The edges of the grid block are too far apart in height", "high road")
	local text = "null: The edges of the grid block are too far apart in height (30,6)"
	assert_equal(preview(25, 1), text, "high road, preview")

	local err = command_x.set_slope(player_x(1), ground(18, 3), dir.to_slope(dir.east))
	assert_equal(err, null, "slope of the junction")
	raise(19, 3, 1)
	build_road(17, 3, 19, 3)
	assert_refused(12, 0, null, "sloped junction")
}

function test_refusals()
{
	// a building slot 8 levels above the land, with a rim that the road crosses
	raise(30, 28, 4)
	raise(31, 27, 4)
	raise(32, 28, 4)
	raise(31, 29, 4)
	raise(31, 28, 8)
	assert_refused(24, 24, "The land is too steep for a grid block", "tower")

	// A pond at height 2. The road next to it goes down to that height, or lower, to reach
	// the edge of the map.
	for (local y = 15; y <= 17; y++) {
		for (local x = 2; x <= 4; x++) {
			raise(x, y, x == 3 && y == 16 ? 2 : 3)
		}
	}
	local err = command_x(tool_change_water_height).work(player_x(1), ground(3, 16), "1")
	assert_equal(err, null, "water in the pond")
	assert_equal(ground(3, 16).is_water(), true, "pond")
	assert_refused(0, 12, null, "road by the pond")

	raise(3, 27, 2)
	// Enough for the 28 slope changes, but not for the roads too.
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(28 * command_x.slope_get_price(slope.flat) - wealth)
	assert_refused(0, 24, null, "money for the land only")
	pl.book_cash(wealth)
}

// The game does not limit the money of the public player, so the tool does not either. This
// is the block that test_refusals could not pay for.
function test_public_player()
{
	local public_player = player_x(1)
	local wealth = public_player.get_current_net_wealth()
	public_player.book_cash(-1000000 - wealth)
	news.clear()
	local result = work(public_player, ground(1, 25))
	public_player.book_cash(wealth - public_player.get_current_net_wealth())
	assert_equal(result, null, "public player, result")
	assert_equal(shown_news(), "", "public player, news")
	local land = array(13, "0.0.0.0.0.0.0.0.0.0.0.0.3.")
	land[0] = flat
	land[1] = "0.0.0.0.0.0.0.0.0.0.0.0.0s"
	land[2] = "0.0.0.0.0.0.0.0.0.0.0.0.1s"
	land[3] = "0.0e1e2.1w0w0.0.0.0.0e1e2."
	land[4] = "0.0.0.0.0.0.0.0.0.0.0.0.2s"
	land[6] = "0.0.0.0.0.0.0.0.0.0e1e2e3."
	land[9] = "0.0.0.0.0.0.0.0.0e1.1e2e3."
	land[12] = land[6]
	assert_block(0, 24, land, "public player")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough to shape the land for every test
	pl.book_cash(100000000000)
	run_tests([test_preview, test_uneven_roads, test_uneven_stops, test_fixed_tiles, test_refusals, test_public_player])
}
