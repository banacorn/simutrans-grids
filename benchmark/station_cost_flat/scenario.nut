// Measures the station tool on flat land, also where a part of the station is there already.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Station tool benchmark: flat land"
scenario.author = "grids"
scenario.version = "1"

// Build the station that the measured click then finds.
function build_first(left, top, turned = false)
{
	assert_equal(work(pl, ground(left + 1, top + 1), turned ? shift_pressed : 0), null, "first click")
}

function remove_block_signals(left, top)
{
	build_first(left, top)
	foreach (p in [[4, 2], [5, 2], [7, 2], [8, 2], [4, 10], [5, 10], [7, 10], [8, 10]]) {
		assert_equal(command_x(tool_remover).work(pl, ground(left + p[0], top + p[1])), null, "remove a signal")
	}
}

function build_track(left, top)
{
	local rail = way_desc_x.get_default_way_desc(wt_rail)
	assert_equal(command_x.build_way(pl, ground(left + 5, top + 1), ground(left + 5, top + 11), rail, true), null, "track")
}

function build_road_across(left, top)
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(left + 3, top + 6), ground(left + 9, top + 6), road, true, true), null, "road")
}

function measure_flat()
{
	measure_station_tool([
		{ name = "flat, empty block" },
		{ name = "flat, turned", turned = true },
		{ name = "flat, finished station", prepare = @(left, top) build_first(left, top) },
		{ name = "flat, below a station" },
		{ name = "flat, signals missing", prepare = remove_block_signals },
		{ name = "flat, one track there", prepare = build_track },
		{ name = "flat, road in the way", prepare = build_road_across, refused = "A road is in the way of the train station" },
		{ name = "flat, finished turned station", turned = true, prepare = @(left, top) build_first(left, top, true) },
		{ name = "flat, last block" }
	])
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure_flat])
}
