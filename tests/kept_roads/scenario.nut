// Tests that roads of another type keep their type and owner in a grid block. The map is
// the flat one of neighbours_1930.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: kept roads"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

function road_named(name)
{
	foreach (way in way_desc_x.get_available_ways(wt_road, st_flat)) {
		if (way.get_name() == name) {
			return way
		}
	}
	throw "no road " + name
}

// The name of the road on the ground at (x,y), or "-".
function road_name(x, y)
{
	local way = ground(x, y).find_object(mo_way)
	return way == null ? "-" : way.get_name()
}

// Build the block at (left,0). Check what it costs, in credits, and that the preview
// showed that.
function build_block_at(left, credits, what)
{
	local price = preview(left + 1, 1)
	local money = pl.get_current_net_wealth()
	assert_equal(build_at(left + 1, 1, what), null, what + ", result")
	money -= pl.get_current_net_wealth()
	assert_equal(money / 100, credits, what + ", cost")
	local cost = "null: Grid block: about " + credits_text(money) + " (" + (left + 6) + ",6)"
	assert_equal(price, cost, what + ", preview")
	assert_block(left, 0, array(13, flat), what)
}

function test_kept_roads()
{
	local cobblestreet = road_named("cobblestreet")
	// the default road, dirt_road, is the slowest
	assert_equal(command_x.build_road(pl, ground(1, 3), ground(5, 3), cobblestreet, true, true), null, "own road")
	assert_equal(command_x.build_road(player_x(1), ground(7, 9), ground(11, 9), cobblestreet, true, true), null, "public road")
	build_block_at(0, 79, "slower road")
	assert_equal(road_name(0, 3), "dirt_road", "slower road, road at (0,3)")
	assert_equal(road_name(6, 3), "dirt_road", "slower road, road at (6,3)")

	// a road tool with a faster road
	assert_equal(command_x.build_road(pl, ground(13, 6), ground(17, 6), cobblestreet, true, true), null, "own road")
	local chosen = default_road
	::default_road <- @() road_named("asphalt_road")
	// every new tile is paid for once, and not for a slower road first
	build_block_at(12, 7100, "faster road")
	::default_road <- chosen
	assert_equal(road_name(18, 6), "asphalt_road", "faster road, road at (18,6)")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_kept_roads])
}
