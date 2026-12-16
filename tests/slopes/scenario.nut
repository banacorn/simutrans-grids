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
	assert_equal(preview(13, 13), "null: Grid block: about 36,089 credits (18,18)", "preview, text")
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
	assert_equal(preview(1, 1), "null: Grid block: about 30,089 credits (6,6)", "flat block, text")
	assert_equal(marked(), block_markers(0, 0), "flat block, markers")
	assert_equal(preview(1, 1, shift_pressed), "null: Grid block: about 30,089 credits (6,6)", "turned block, text")
	assert_equal(marked(), block_markers(0, 0, true), "turned block, markers")
	assert_equal(preview(37, 37), "The grid block does not fit on the map: ", "refused preview, text")
	init(pl)
	step()
	assert_equal(marked(), "", "refused preview, markers")

	// the next test builds the block
	preview(13, 13)
}

// Only roads at the left edge of the block need ramps.
function test_uneven_roads()
{
	assert_equal(work(pl, ground(13, 13)), null, "uneven roads, result")

	local land = array(13, flat)
	land[2] = "0s0.0.0.0.0.0.0.0.0.0.0.0."
	land[3] = "1.1.0w0.0.0.0.0.0.0.0.0.0."
	land[4] = "0n0.0.0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 12, land, "uneven roads")
	init(pl)
	step()
	assert_equal(marked(), "", "uneven roads, markers")
}

// The junction (30,15) is one level above the stop (33,15), so there are ramps
// where the temporary stops go.
function test_uneven_stops()
{
	raise(27, 15, 1)
	raise(28, 15, 1)
	raise(29, 15, 1)
	raise(30, 15, 2)
	assert_equal(work(pl, ground(25, 13)), null, "uneven stops, result")

	local land = array(13, flat)
	land[2] = "0.0.0.0.0.0.0s0.0.0.0.0.0."
	land[3] = "0.0.0e1.1.1.1.0w0.0.0.0.0."
	land[4] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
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
	assert_equal(work(pl, ground(13, 25)), null, "shared road, result")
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
	assert_equal(work(pl, ground(1, 1)), null, "map edge, result")
	land = array(13, flat)
	land[3] = "0.0e1.1.0w0.0.0.0.0.0.0.0."
	assert_block(0, 0, land, "map edge")

	// The road is 2 ramps away from the corner at the map edge.
	raise(23, 3, 3)
	raise(24, 3, 3)
	build_road(23, 3, 24, 3)
	assert_refused(24, 0, "The edges of the grid block are too far apart in height", "high road")

	local err = command_x.set_slope(player_x(1), ground(18, 3), dir.to_slope(dir.east))
	assert_equal(err, null, "slope of the junction")
	raise(19, 3, 1)
	build_road(17, 3, 19, 3)
	assert_refused(12, 0, "A road or the map edge does not fit the grid block", "sloped junction")
}

// This test is the last one, because its town could grow.
function test_refusals()
{
	// a building slot 8 levels above the land, with a rim that the road crosses
	raise(30, 28, 4)
	raise(31, 27, 4)
	raise(32, 28, 4)
	raise(31, 29, 4)
	raise(31, 28, 8)
	assert_refused(24, 24, "The land is too steep for a grid block", "tower")

	// a pit: 4 levels down, then 2 more inside its rim, down to the water
	for (local i = 0; i < 6; i++) {
		local rim = i < 4 ? 0 : 1
		for (local y = 14 + rim; y <= 22 - rim; y++) {
			for (local x = 2 + rim; x <= 10 - rim; x++) {
				local err = command_x.set_slope(player_x(1), ground(x, y), slope.all_down_slope)
				assert_equal(err, null, "lower (" + x + "," + y + ")")
			}
		}
	}
	assert_equal(ground(6, 18).is_water(), true, "lake")
	assert_refused(0, 12, "There is water in the way of the grid block", "lake")

	raise(3, 27, 2)
	// Enough for the 25 slope changes. The last 2 come after the roads and stops,
	// which use up some of it.
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(25 * command_x.slope_get_price(slope.flat) - wealth)
	assert_refused(0, 24, "Not enough money for the grid block: it costs about 80,084 credits", "money for the land only")
	pl.book_cash(wealth)

	assert_equal(command_x(tool_add_city).work(player_x(1), ground(6, 30)), null, "town")
	assert_refused(0, 24, "Something is in the way of the grid block", "town hall")
}

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough to shape the land for every test
	pl.book_cash(100000000000)
	run_tests([test_preview, test_uneven_roads, test_uneven_stops, test_fixed_tiles, test_refusals])
}
