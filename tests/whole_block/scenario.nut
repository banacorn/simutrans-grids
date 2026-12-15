// Tests that the tool builds a whole block or changes nothing. The map is the flat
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

// The game does not pause the script while it builds a block.
function test_one_go()
{
	local wait = "wait_for_operations" in getroottable() ? wait_for_operations : null
	::wait_for_operations <- function() {}
	assert_refused(0, 0, "The grid block is too much to build in one go", "no saved operations")
	::wait_for_operations <- wait

	local build = build_block
	local saved = null
	local pauses = null
	build_block = function(player, plan) {
		saved = get_ops_remaining()
		local total = get_ops_total()
		local result = build(player, plan)
		// the game adds 10000 operations after each pause
		pauses = (get_ops_remaining() + get_ops_total() - total - saved) / 10000
		return result
	}
	raise(3, 3, 1)
	assert_equal(work(pl, ground(1, 1)), null, "one go, result")
	build_block = build
	assert_equal(saved > 10000, true, "one go, operations saved up (" + saved + ")")
	assert_equal(pauses, 0, "one go, pauses")
}

// The land changes after the tool has planned the block.
function test_changed_land()
{
	local wait = wait_for_operations
	local waits = 0
	wait_for_operations = function() {
		wait()
		if (waits++ == 0) {
			raise(13, 3, 1)
		}
	}
	assert_equal(work(pl, ground(13, 1)), null, "changed land, result")
	wait_for_operations = wait
	assert_equal(waits, 2, "changed land, plans")

	local land = array(13, flat)
	land[3] = "0.0e0w0.0.0.0.0.0.0.0.0.0."
	assert_block(12, 0, land, "changed land")
}

function start()
{
	load_tool("grid_medium_mail")
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	run_tests([test_one_go, test_changed_land])
}
