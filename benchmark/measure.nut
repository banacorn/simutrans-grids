// Shared by the scenarios of the benchmark.

// Build the 9 blocks of a 40x40 map with the grid tool. If a block has stops in missing,
// the stop tool fills it and those stops are removed again. The others have no stops.
// Then click each block with the stop tool, and print what that costs. cases holds
// { name, missing, prepare, finish }, row by row: prepare(left, top) runs before the grid
// tool builds the block, and finish(left, top) after all blocks are there. Both can be
// left out.
function measure_stop_tool(cases)
{
	load_tool("grid_roads")
	foreach (i, c in cases) {
		local left = 12 * (i % 3)
		local top = 12 * (i / 3)
		if ("prepare" in c) c.prepare(left, top)
		assert_equal(work(pl, ground(left + 1, top + 1)), null, c.name + ", grid block")
	}

	load_tool("grid_stops")
	// as in pak192.comic. The map has another value
	::stop_reach <- @() 2
	foreach (i, c in cases) {
		local left = 12 * (i % 3)
		local top = 12 * (i / 3)
		if (c.missing.len() > 0) {
			assert_equal(work(pl, ground(left + 1, top + 1)), null, c.name + ", add the stops")
		}
		foreach (p in c.missing) {
			assert_equal(command_x(tool_remover).work(pl, ground(left + p[0], top + p[1])), null, c.name + ", remove a stop")
		}
	}
	foreach (i, c in cases) {
		if ("finish" in c) c.finish(12 * (i % 3), 12 * (i / 3))
	}

	foreach (i, c in cases) {
		local left = 12 * (i % 3)
		local top = 12 * (i / 3)
		local before = count_stops(left, top)
		// so that a case does not depend on the operations that the last one left
		wait_for_operations()
		local money = pl.get_current_net_wealth()
		local operations = get_ops_total()
		local result = work(pl, ground(left + 1, top + 1))
		operations = get_ops_total() - operations
		local credits = (money - pl.get_current_net_wealth()) / 100
		assert_equal(result, null, c.name + ", result")
		// this also fails if the block has two stations
		local open = read_tiles(pl, left, top).open.reduce(@(sum, row) sum + bit_counts[row & 63] + bit_counts[row >> 6], 0)
		print("benchmark: " + c.name + ": " + credits + " credits, " + operations + " operations, stops built: "
			+ (count_stops(left, top) - before) + ", tiles not covered: " + open)
	}
}

// How many tiles of the block at (left,top) have a stop of the player.
function count_stops(left, top)
{
	local count = 0
	for (local y = top; y <= top + 12; y++) {
		for (local x = left; x <= left + 12; x++) {
			if (square_x(x, y).get_player_halt(pl)) count++
		}
	}
	return count
}

// Include grid preparation on the first click. Later blocks share roads with
// the blocks above and to the left, just as in tests/hills.
function measure_grid_tool(terrain)
{
	if (terrain == "hills") raise_hills()
	load_tool("grid_roads")
	for (local top = 0; top <= 24; top += 12) {
		for (local left = 0; left <= 24; left += 12) {
			local name = terrain + " (" + left + "," + top + ")"
			wait_for_operations()
			local money = pl.get_current_net_wealth()
			local operations = get_ops_total()
			local result = work(pl, ground(left + 1, top + 1))
			operations = get_ops_total() - operations
			local credits = (money - pl.get_current_net_wealth()) / 100
			assert_equal(result, null, name)
			local roads = 0
			for (local y = top; y <= top + 12; y++) {
				for (local x = left; x <= left + 12; x++) {
					if (ground(x, y).get_way_dirs(wt_road)) roads++
				}
			}
			assert_equal(roads, 89, name + ", road tiles")
			print("benchmark: " + name + ": " + credits + " credits, " + operations + " operations")
		}
	}
}
