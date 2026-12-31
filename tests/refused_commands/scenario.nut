// Tests refuse_command, the helper that makes the game refuse a chosen command, on an empty,
// flat 16x16 map.

include("../helpers")

map.file = "empty-16x16.sve"

scenario.short_description = "Grid tool tests: refused commands"
scenario.author = "grids"
scenario.version = "1"

// Raise the tile at (x,y) by one level, as the player. Returns the result of the game.
function raise_once(x, y)
{
	return command_x.set_slope(pl, ground(x, y), slope.all_up_slope)
}

// The error of refuse_command, or null if there is none.
function refusal_error(command, number, action)
{
	try {
		refuse_command(command, number, action)
	}
	catch (error) {
		return error
	}
	return null
}

// A test does not pass if the call that it wants refused never comes.
function test_no_call()
{
	local real = command_x
	assert_equal(refusal_error("set_slope", 1, function() {}),
		"refused call 1 of set_slope: expected true, got false", "no call, error")
	assert_equal(refusal_error("set_slope", 2, @() raise_once(2, 2)),
		"refused call 2 of set_slope: expected true, got false", "too few calls, error")
	assert_equal(command_x == real, true, "no call, real commands")
}

// Only the chosen call is refused, and the calls after it count too.
function test_one_call()
{
	local low = ground(4, 2).z
	local results = []
	local calls = refuse_command("set_slope", 2, function() {
		foreach (x in [4, 6, 8]) results.append(raise_once(x, 2))
	})
	assert_equal(calls, 3, "one call, calls")
	assert_equal(results[0], null, "one call, first result")
	assert_equal(results[1], "refused", "one call, second result")
	assert_equal(results[2], null, "one call, third result")
	assert_equal(ground(4, 2).z, low + 1, "one call, first tile")
	assert_equal(ground(6, 2).z, low, "one call, second tile")
	assert_equal(ground(8, 2).z, low + 1, "one call, third tile")
}

function test_every_call()
{
	local before = map_state()
	local results = []
	local calls = refuse_command("set_slope", 0, function() {
		foreach (x in [4, 6]) results.append(raise_once(x, 5))
	})
	assert_equal(calls, 2, "every call, calls")
	assert_equal(results[0], "refused", "every call, first result")
	assert_equal(results[1], "refused", "every call, second result")
	assert_equal(map_changes(before, map_state()), "", "every call, map")
}

// A tool is chosen by its id, and the other tools go on.
function test_tool()
{
	local road = way_desc_x.get_default_way_desc(wt_road)
	foreach (y in [8, 10]) {
		assert_equal(command_x.build_road(pl, ground(2, y), ground(6, y), road, true, true), null, "tool, road")
	}
	local stop = building_desc_x("road_busstop1845small")
	assert_equal(command_x.build_station(pl, ground(4, 8), stop), null, "tool, stop")
	local results = []
	local calls = refuse_command(tool_remover, 1, function() {
		results.append(command_x(tool_remove_way).work(pl, ground(2, 10), ground(6, 10), "" + wt_road))
		results.append(command_x(tool_remover).work(pl, ground(4, 8)))
		results.append(command_x(tool_remover).work(pl, ground(4, 8)))
	})
	assert_equal(calls, 2, "tool, calls")
	assert_equal(results[0], null, "tool, other tool")
	assert_equal(results[1], "refused", "tool, first result")
	assert_equal(results[2], null, "tool, second result")
	assert_equal(buildings(), "", "tool, buildings")
	assert_equal(road_row(8), "..2AAA8.........", "tool, road under the stop")
	assert_equal(road_row(10), "................", "tool, other road")
}

// The real commands are back for a test that catches an error of the action.
function test_error()
{
	local real = command_x
	local error = refusal_error("set_slope", 0, function() {
		raise_once(10, 2)
		throw "oops"
	})
	assert_equal(error, "oops", "error, text")
	assert_equal(command_x == real, true, "error, real commands")
}

function start()
{
	// in 1/100 credits: enough for the test
	pl.book_cash(100000000000)
	run_tests([test_no_call, test_one_call, test_every_call, test_tool, test_error])
}
