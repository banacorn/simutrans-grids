// Tests blocks that are turned by 90 degrees, with Shift, and blocks that share a road
// with a block that is turned the other way. The map is the flat one of
// neighbours_1930. The blocks that the tests build stay, so every test uses blocks of
// its own.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: turned blocks"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

// The land of test_uneven_stops in tests/slopes, with x and y swapped.
function test_turned_block()
{
	raise(3, 3, 1)
	raise(3, 4, 1)
	raise(3, 5, 1)
	raise(3, 6, 2)
	assert_equal(build_at(1, 1, "turned", shift_pressed), null, "turned, result")

	local land = array(13, flat)
	land[2] = "0.0.0.0s0.0.0.0.0.0.0.0.0."
	land[3] = "0.0.0.1.0.0.0.0.0.0.0.0.0."
	land[4] = land[3]
	land[5] = "0.0.0.1s0.0.0.0.0.0.0.0.0."
	land[6] = "0.0e1e2.1w0w0.0.0.0.0.0.0."
	land[7] = "0.0.0.1n0.0.0.0.0.0.0.0.0."
	land[8] = "0.0.0.0n0.0.0.0.0.0.0.0.0."
	assert_block(0, 0, land, "turned", true)
}

// The roads of a block are ramps where the block to its right needs a junction.
function share_right_side()
{
	foreach (y, levels in [1, 1, 2, 2, 2, 3]) {
		raise(12, 13 + y, levels)
	}
	assert_equal(build_at(1, 13, "left block", shift_pressed), null, "left block, result")
	local left = array(13, flat)
	left[1] = "0.0.0.0.0.0.0.0.0.0.0.0.0s"
	left[2] = "0.0.0.0.0.0.0.0.0.0.0.0.1."
	left[3] = "0.0.0.0.0.0.0.0.0.0.0.0.1s"
	left[4] = "0.0.0.0.0.0.0.0.0.0.0.0.2."
	left[5] = "0.0.0.0.0.0.0.0.0.0s0.0.2."
	left[6] = "0.0.0.0.0.0.0.0.0e1.1.1e2."
	left[7] = "0.0.0.0.0.0.0.0.0.0n0.0.1n"
	left[8] = "0.0.0.0.0.0.0.0.0.0.0.0.1."
	left[9] = "0.0.0.0.0.0.0.0.0.0.0.0.0n"
	assert_block(0, 12, left, "left block", true)

	local road = way_desc_x.get_default_way_desc(wt_road)
	local sign = sign_desc_x.get_available_signs(wt_road)[0]
	assert_equal(command_x.build_sign_at(pl, ground(12, 14), sign), null, "build the sign")
	assert_refused(12, 12, null, "sign on the shared road")
	assert_equal(command_x(tool_remover).work(pl, ground(12, 14)), null, "remove the sign")

	// a bus that drives up and down the shared road
	assert_equal(command_x.build_road(pl, ground(9, 14), ground(10, 14), road, true, true), null, "road to the depot")
	local depot = building_desc_x.get_available_stations(building_desc_x.depot, wt_road, good_desc_x.passenger)[0]
	assert_equal(command_x.build_depot(pl, ground(10, 14), depot), null, "build the depot")
	depot = depot_x(10, 14, 0)
	local bus = null
	foreach (vehicle in vehicle_desc_x.get_available_vehicles(wt_road)) {
		if (bus == null && vehicle.can_be_first() && vehicle.can_be_last() && vehicle.get_power() > 0) {
			bus = vehicle
		}
	}
	depot.append_vehicle(pl, convoy_x(0), bus)
	local convoy = depot.get_convoy_list()[0]
	local stops = [schedule_entry_x(ground(12, 14), 0, 0), schedule_entry_x(ground(12, 16), 0, 0)]
	convoy.change_schedule(pl, schedule_x(wt_road, stops))
	depot.start_convoy(pl, convoy)
	while (ground(12, 14).find_object(mo_car) == null) {
		sleep()
	}
	assert_refused(12, 12, "A vehicle is on a road that the grid block has to change", "bus on the shared road", true)
	convoy.destroy(pl)
	while (ground(12, 14).find_object(mo_car) != null || ground(12, 15).find_object(mo_car) != null) {
		sleep()
	}

	// The game can pause a preview, and the shared road can go before the tool looks for its price.
	local estimate = estimate_cost
	estimate_cost = function(plan) {
		local err = command_x(tool_remove_way).work(pl, ground(12, 12), ground(12, 18), "" + wt_road)
		assert_equal(err, null, "remove the shared road")
		return estimate(plan)
	}
	local shown = null
	try {
		shown = preview(13, 13)
	}
	catch (error) {
		// the game would open a window with it
		shown = "error: " + error
	}
	assert_equal(shown, "null: Grid block: about 20,091 credits (18,18)", "right block, preview without the shared road")
	estimate_cost = estimate
	assert_equal(command_x.build_road(pl, ground(12, 12), ground(12, 18), road, true, true), null, "build the shared road again")

	assert_equal(preview(13, 13), "null: Grid block: about 20,096 credits (18,18)", "right block, preview")
	local money = pl.get_current_net_wealth()
	assert_equal(build_at(13, 13, "right block"), null, "right block, result")
	assert_equal((money - pl.get_current_net_wealth()) / 100, 20096, "right block, cost")
	local right = array(13, flat)
	right[1] = "0s0.0.0.0.0.0.0.0.0.0.0.0."
	right[2] = "1.0.0.0.0.0.0.0.0.0.0.0.0."
	right[3] = "1.0w0.0.0.0.0.0.0.0.0.0.0."
	right[4] = "1s0.0.0.0.0.0.0.0.0.0.0.0."
	right[5] = "2.0.0.0.0.0.0.0.0.0.0.0.0."
	right[6] = "2.1w0w0.0.0.0.0.0.0.0.0.0."
	right[7] = "1n0.0.0.0.0.0.0.0.0.0.0.0."
	right[8] = "0n0.0.0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 12, right, "right block")
	// only the shared road of the left block is different
	for (local y = 0; y <= 12; y++) {
		left[y] = left[y].slice(0, 24) + right[y].slice(0, 2)
		assert_equal(land_row(0, 12 + y), left[y], "left block after the right one, land in row " + y)
	}
}

// The same for a turned block below one that is not turned.
function share_lower_side()
{
	foreach (x, levels in [1, 1, 2, 2, 2, 3]) {
		raise(25 + x, 12, levels)
	}
	assert_equal(build_at(25, 1, "upper block"), null, "upper block, result")
	assert_equal(land_row(24, 12), "0.0e1.1e2.2.2.1w1.0w0.0.0.", "upper block, shared road")
	assert_equal(build_at(25, 13, "lower block", shift_pressed), null, "lower block, result")
	local land = array(13, flat)
	land[0] = "0.0e1.1.1e2.2.1w0w0.0.0.0."
	land[1] = "0.0.0.0n0.0.1n0.0.0.0.0.0."
	land[2] = "0.0.0.0.0.0.0n0.0.0.0.0.0."
	assert_block(24, 12, land, "lower block", true)
}

// With a junction in the middle, 4 ramps are left between junctions 5 levels apart.
function share_steep_side()
{
	for (local level = 1; level <= 5; level++) {
		for (local y = 25; y <= 37; y++) {
			for (local x = 1; x <= 26; x++) {
				local height = min(min(5, 2 * x / 3), min(y - 24, 27 - x))
				if (y == 37) height = min(height, 1)
				if (height >= level) raise(x, y, 1)
			}
		}
	}
	assert_equal(build_at(1, 25, "steep left block", shift_pressed), null, "steep left block, result")
	assert_equal(land_row(0, 24), flat, "steep left block, land in row 0")
	assert_equal(land_row(0, 30), "0.0e1e2.2e3e4.4.4.4.4e5.5.", "steep left block, land in row 6")
	assert_refused(12, 24, "The edges of the grid block are too far apart in height", "steep shared road")
}

// Blocks that share a road with a block that is turned the other way.
function test_shared_side()
{
	share_right_side()
	share_lower_side()
	share_steep_side()
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_turned_block, test_shared_side])
}
