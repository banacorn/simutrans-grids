// Tests that the tool builds a whole block or changes nothing, with a pause if it has to. The map is the flat
// one of neighbours_1930. The blocks that the tests build stay, so every test uses
// blocks of its own.
//
// Some tests replace a function of the tool for a while, to get between its parts.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: whole block"
scenario.author = "grids"
scenario.version = "1"

// a row of flat land, as land_row writes it
flat <- "0.0.0.0.0.0.0.0.0.0.0.0.0."

function road()
{
	return way_desc_x.get_default_way_desc(wt_road)
}

// The slowest railway, because a faster one cannot cross the road.
function rail()
{
	local slowest = null
	foreach (way in way_desc_x.get_available_ways(wt_rail, st_flat)) {
		if (slowest == null || way.get_topspeed() < slowest.get_topspeed()) {
			slowest = way
		}
	}
	return slowest
}

function build_way(player, way, x1, y1, x2, y2)
{
	assert_equal(command_x.build_way(player, ground(x1, y1), ground(x2, y2), way, true), null, "build way")
}

function remove_road(x1, y1, x2, y2)
{
	local err = command_x(tool_remove_way).work(pl, ground(x1, y1), ground(x2, y2), "" + wt_road)
	assert_equal(err, null, "remove road")
}

// If the operations are not enough even after waiting, the game pauses the tool while it
// builds, and the block is there all the same.
function test_pauses()
{
	local enough = has_operations
	has_operations = @(plan) false
	local build = build_block
	local pauses = null
	build_block = function(player, plan) {
		// leave too few operations for the block
		while (get_ops_remaining() >= 100) {
		}
		local before = get_ops_remaining() + get_ops_total()
		local result = build(player, plan)
		// the game adds 10000 operations after each pause
		pauses = (get_ops_remaining() + get_ops_total() - before) / 10000
		return result
	}
	local result = build_at(1, 1, "pauses", 0, false)
	has_operations = enough
	build_block = build
	assert_equal(result, null, "pauses, result")
	assert_equal(pauses, 1, "pauses, pauses")
	assert_block(0, 0, array(13, flat), "pauses")
	remove_blocks(1, 1)
}

// The game refuses one command of a click. The tool stops at once and shows the reason of the game. What
// it did before that stays.
function test_refused_command()
{
	local untouched = map_state()
	// the road over this tile needs a ramp on both sides, and the one at (13,3) comes first
	raise(15, 3, 2)
	local before = map_state()
	local calls = refuse_command("set_slope", 2, @() assert_click_refused(12, 0, "refused", "refused slope"))
	assert_equal(calls, 2, "refused slope, calls")
	assert_equal(land_row(12, 3), "0.0e0.2.0.0.0.0.0.0.0.0.0.", "refused slope, land in row 3")
	assert_equal(map_changes(before, map_state(), 13, 3, 0), "", "refused slope, changes beside the first ramp")

	// make the land flat again
	local public_player = player_x(1)
	assert_equal(command_x.set_slope(public_player, ground(13, 3), slope.flat), null, "remove the ramp")
	for (local i = 0; i < 2; i++) {
		assert_equal(command_x.set_slope(public_player, ground(15, 3), slope.all_down_slope), null, "lower (15,3)")
	}
	assert_equal(map_changes(untouched, map_state()), "", "flat land again")

	calls = refuse_command("build_road", 2, @() assert_click_refused(12, 0, "refused", "refused road"))
	assert_equal(calls, 2, "refused road, calls")
	remove_road(12, 0, 12, 12)
	assert_equal(map_changes(untouched, map_state()), "", "refused road, changes beside the first road")
}

// The game does not pause the script while it builds a block.
function test_one_go()
{
	local build = build_block
	local pauses = null
	build_block = function(player, plan) {
		local before = get_ops_remaining() + get_ops_total()
		local result = build(player, plan)
		// the game adds 10000 operations after each pause
		pauses = (get_ops_remaining() + get_ops_total() - before) / 10000
		return result
	}
	raise(3, 3, 1)
	local dirs = road_dirs(0, 0)
	assert_equal(work(pl, ground(1, 1)), null, "one go, result")
	build_block = build
	assert_equal(pauses, 0, "one go, pauses")
	assert_no_dead_ends(dirs, road_dirs(0, 0), "one go")
	assert_second_click(1, 1, 0, "one go")
}

// The game can refuse a part of the block for a reason that the tool does not check.
function test_refused_by_the_game()
{
	local build = build_block
	build_block = @(player, plan) "refused"
	assert_refused(12, 0, "refused", "refused by the game")
	// the game also refuses without a reason
	build_block = @(player, plan) ""
	assert_refused(12, 0, null, "refused without a reason")
	build_block = build
}

// The game does not take border posts off, so the tool stops before it builds anything. Here a track
// of another company, outside all blocks, stands in for them. The game refuses that without a reason.
function test_refused_posts()
{
	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	build_way(player_x(2), rail(), 37, 38, 38, 38)
	local make_plan = plan_block
	plan_block = function(player, ox, oy, road) {
		local plan = make_plan(player, ox, oy, road)
		plan.posts = [ground(37, 38)]
		return plan
	}
	assert_refused(12, 0, null, "posts that stay")
	plan_block = make_plan
}

// The land changes in a pause after the tool has planned the block.
function test_changed_land()
{
	local make_plan = plan_block
	local plans = 0
	plan_block = function(player, ox, oy, road) {
		local plan = make_plan(player, ox, oy, road)
		if (plans++ == 0) {
			raise(13, 3, 1)
			// the game only adds operations if fewer than 40000 are left
			while (get_ops_remaining() >= 40000) {
			}
			sleep()
		}
		return plan
	}
	assert_equal(build_at(13, 1, "changed land", 0, false), null, "changed land, result")
	plan_block = make_plan
	assert_equal(plans, 2, "changed land, plans")
	assert_second_click(13, 1, 0, "changed land")

	local land = array(13, flat)
	land[3] = "0.0e0w0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 0, land, "changed land")
}

// Things that are not in the way.
function test_obstacles()
{
	// a crossing that is there already
	build_way(pl, road(), 24, 1, 24, 3)
	build_way(pl, rail(), 23, 2, 25, 2)
	assert_equal(build_at(25, 1, "crossing"), null, "crossing, result")
	assert_block(24, 0, array(13, flat), "crossing")

	build_way(player_x(1), road(), 15, 15, 17, 15)
	assert_equal(build_at(13, 13, "public road"), null, "public road, result")
	assert_block(12, 12, array(13, flat), "public road")

	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	build_way(player_x(2), road(), 27, 15, 29, 15)
	assert_equal(build_at(25, 13, "road of another company"), null, "road of another company, result")
	assert_block(24, 12, array(13, flat), "road of another company")

	// a stop in the middle of an edge
	build_way(pl, road(), 2, 27, 4, 27)
	local stop = building_desc_x("road_busstop1845medium")
	assert_equal(command_x.build_station(pl, ground(3, 27), stop), null, "build the stop")
	assert_equal(build_at(1, 25, "stop"), null, "stop, result")
	assert_block(0, 24, array(13, flat), "stop", false, " (3,27)")
	assert_equal(build_at(1, 25, "finished block"), null, "finished block, result")
	assert_block(0, 24, array(13, flat), "finished block", false, " (3,27)")

	local sign = sign_desc_x.get_available_signs(wt_road)[0]
	build_way(pl, road(), 27, 33, 29, 33)
	assert_equal(command_x.build_sign_at(pl, ground(28, 33), sign), null, "build the sign")
	assert_equal(build_at(25, 25, "sign"), null, "sign, result")
	assert_block(24, 24, array(13, flat), "sign")
	assert_equal(ground(28, 33).find_object(mo_roadsign) != null, true, "the sign is still there")
}

// While a tool is selected, the game saves up operations for it. They are enough for
// a block, so it is there without a pause after the click.
function test_no_pause()
{
	raise(3, 15, 1)
	raise(6, 18, 2)
	raise(9, 21, 3)
	local roads = road_ways(0, 12)
	local dirs = road_dirs(0, 12)
	wait_for_operations()
	local before = get_ops_remaining() + get_ops_total()
	assert_equal(work(pl, ground(1, 13)), null, "no pause, result")
	// the game adds 10000 operations after each pause
	assert_equal((get_ops_remaining() + get_ops_total() - before) / 10000, 0, "no pause, pauses")
	assert_roads_kept(roads, road_ways(0, 12), "no pause")
	assert_no_dead_ends(dirs, road_dirs(0, 12), "no pause")
	assert_second_click(1, 13, 0, "no pause")
}

// The operations that the tool wants before it builds are enough to build.
function test_reserve()
{
	local build = build_block
	local pauses = null
	build_block = function(player, plan) {
		// leave no more than the tool wants
		while (has_operations(plan)) {
		}
		local before = get_ops_remaining() + get_ops_total()
		local result = build(player, plan)
		// the game adds 10000 operations after each pause
		pauses = (get_ops_remaining() + get_ops_total() - before) / 10000
		return result
	}
	assert_equal(build_at(13, 25, "reserve", 0, false), null, "reserve, result")
	build_block = build
	assert_equal(pauses, 0, "reserve, pauses")
	assert_second_click(13, 25, 0, "reserve")
	assert_block(12, 24, array(13, flat), "reserve")
}

function start()
{
	load_tool("grid_roads")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_pauses, test_refused_command, test_one_go, test_refused_by_the_game, test_refused_posts, test_changed_land, test_obstacles, test_no_pause, test_reserve])
}
