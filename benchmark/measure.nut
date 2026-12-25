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

// The road tiles that one click of the border post tool does, as ROAD_TILES of the tool.
const ROAD_CLICK = 12

// How many tiles of the map have border posts of the player.
function count_posts()
{
	local count = 0
	for (local y = 0; y < world.get_size().y; y++) {
		for (local x = 0; x < world.get_size().x; x++) {
			if (has_own_posts(pl, ground(x, y))) count++
		}
	}
	return count
}

// The tiles of the road that ends at (x,y), outside the grid. The one beside the grid comes first.
function road_out(x, y)
{
	local list = []
	local from = 0
	while (!is_foreign([], {}, x, y)) {
		list.insert(0, { x = x, y = y })
		local dirs = ground(x, y).get_way_dirs(wt_road) & ~from
		foreach (side in post_sides) {
			if (dirs & side[2]) {
				x += side[0]
				y += side[1]
				from = dir.backward(side[2])
				break
			}
		}
	}
	return list
}

// Click with the border post tool of a block on a block by itself, on a second one beside it, and
// twice on a road out of the grid, and print what that costs.
function measure_post_tool(terrain)
{
	if (terrain == "hills") raise_hills()
	load_tool("grid_roads")
	local click = function(name, x, y) {
		local before = count_posts()
		news.clear()
		// so that a case does not depend on the operations that the last one left
		wait_for_operations()
		local money = pl.get_current_net_wealth()
		local operations = get_ops_total()
		local result = work(pl, ground(x, y))
		operations = get_ops_total() - operations
		local credits = (money - pl.get_current_net_wealth()) / 100
		assert_equal(result, null, terrain + " " + name + ", result")
		assert_equal(shown_news(), "", terrain + " " + name + ", news")
		print("benchmark: " + terrain + " " + name + ": " + credits + " credits, " + operations + " operations, posts built: "
			+ (count_posts() - before))
	}
	assert_equal(work(pl, ground(13, 13)), null, terrain + ", roads of the first block")
	local desc = way_desc_x.get_available_ways(wt_road, st_flat)[0]
	foreach (part in [[24, 18, 36, 18], [36, 18, 36, 38]]) {
		assert_equal(command_x.build_road(pl, ground(part[0], part[1]), ground(part[2], part[3]), desc, false, true), null, terrain + ", road out")
	}
	load_tool("grid_block_posts")
	click("block by itself", 13, 13)
	load_tool("grid_roads")
	assert_equal(work(pl, ground(13, 1)), null, terrain + ", roads of the second block")
	load_tool("grid_block_posts")
	click("block beside it", 13, 1)
	local road = road_out(36, 38)
	click("road, first click", road[0].x, road[0].y)
	click("road, second click", road[ROAD_CLICK].x, road[ROAD_CLICK].y)
}

// Click with the station tool on the 9 blocks of a 40x40 map, and print what that costs. cases
// holds { name, block, turned, prepare, refused }. block is the place of the block in the map,
// row by row, or the place in cases if it is left out. prepare(left, top) runs right before the
// click. With refused, the click must change nothing. All but the name can be left out. Later
// blocks share their track ends with the ones before.
function measure_station_tool(cases)
{
	load_tool("grid_station")
	// as the game does while the tool is selected
	step()
	foreach (i, c in cases) {
		local block = "block" in c ? c.block : i
		local left = 12 * (block % 3)
		local top = 12 * (block / 3)
		local turned = "turned" in c && c.turned
		if ("prepare" in c) c.prepare(left, top)
		news.clear()
		// so that a case does not depend on the operations that the last one left
		wait_for_operations()
		local money = pl.get_current_net_wealth()
		local operations = get_ops_total()
		local result = work(pl, ground(left + 1, top + 1), turned ? shift_pressed : 0)
		operations = get_ops_total() - operations
		local credits = (money - pl.get_current_net_wealth()) / 100
		assert_equal(result, null, c.name + ", result")
		assert_equal(news.len(), 0, c.name + ", news")
		print("benchmark: " + c.name + ": " + credits + " credits, " + operations + " operations, "
			+ ("refused" in c ? "refused" : station_summary(left, top, turned, c.name)))
	}
}

// The cases for one station in each block. The three blocks in the middle come first, because
// their track ends are not at the edge of the map: they can choose their height.
function station_cases(name, turned)
{
	local cases = []
	foreach (block in turned ? [1, 4, 7, 0, 2, 3, 5, 6, 8] : [3, 4, 5, 0, 1, 2, 6, 7, 8]) {
		cases.append({
			name = name + " (" + 12 * (block % 3) + "," + 12 * (block / 3) + ")", block = block, turned = turned
		})
	}
	return cases
}

// Check that the station in the block at (left,top) has its whole loop at one height and its
// platforms in one station. Returns the parts that can differ between two good stations.
function station_summary(left, top, turned, what)
{
	local at = @(x, y) turned ? ground(left + y, top + x) : ground(left + x, top + y)
	local height = at(4, 1).z
	local halt = at(4, 2).get_halt()
	local tracks = 0
	local signals = 0
	for (local y = 0; y <= 12; y++) {
		for (local x = 4; x <= 8; x++) {
			local inside = y >= 1 && y <= 11 && (x != 6 || y == 1 || y == 11)
			local end = (y == 0 || y == 12) && (x == 5 || x == 7)
			if (!inside && !end) continue
			local tile = at(x, y)
			if (tile.find_object(mo_signal) != null) signals++
			local joined = tile.has_way(wt_rail)
			if (inside) {
				assert_equal(joined, true, what + ", track on (" + x + "," + y + ")")
				assert_equal(tile.z + "/" + tile.get_slope(), height + "/0", what + ", land of (" + x + "," + y + ")")
			}
			else if (joined) {
				// an end that the station leaves out can have the track of the next block
				local inward = turned ? (y == 0 ? dir.east : dir.west) : (y == 0 ? dir.south : dir.north)
				joined = (tile.get_way_dirs(wt_rail) & inward) != 0
			}
			if (joined) tracks++
			local platform = (x == 4 || x == 8) && y >= 2 && y <= 10
			assert_equal(tile.get_halt() != null, platform, what + ", platform on (" + x + "," + y + ")")
			if (platform) assert_equal(tile.get_halt().id, halt.id, what + ", station of (" + x + "," + y + ")")
		}
	}
	return "height " + height + ", tracks: " + tracks + ", signals: " + signals
}
