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

// The tile beside the block at (12,12) where a road leaves it, as { x, y }.
function road_exit()
{
	for (local i = 12; i <= 24; i++) {
		foreach (p in [[25, i], [i, 25], [11, i]]) {
			if (ground(p[0], p[1]).has_way(wt_road)) return { x = p[0], y = p[1] }
		}
	}
}

// The first tile of the 7x7 area outside the grid with the most road tiles, as { x, y }.
function busiest_area()
{
	local best = null
	local most = 0
	for (local top = 0; top < 36; top += 6) {
		for (local left = 0; left < 36; left += 6) {
			if (is_grid_block(left / 12 * 12, top / 12 * 12)) continue
			local count = 0
			for (local y = top; y <= top + 6; y++) {
				for (local x = left; x <= left + 6; x++) {
					if (ground(x, y).has_way(wt_road) && !is_foreign([], {}, x, y)) count++
				}
			}
			if (count > most) {
				most = count
				best = { x = left, y = top }
			}
		}
	}
	return best
}

// Short waves up to 5 levels high, and flat land at the edge of a 40x40 map. Many neighbouring tiles slope in
// different directions.
function raise_waves()
{
	for (local level = 1; level <= 5; level++) {
		for (local y = 3; y <= 37; y++) {
			for (local x = 3; x <= 37; x++) {
				local height = 2.5 + 1.8 * sin(x * 0.4) * cos(y * 0.45) + sin((x + 2 * y) * 0.3)
				if (height >= level) command_x.grid_raise(player_x(1), ground(x, y))
			}
		}
	}
}

// Click with the border post tool of a block on a block by itself, on a second one beside it, and
// on two areas with a road out of the grid: where it leaves the grid, and where it is longest. Then click with the removing tool on an area and on a
// block. Print what each click costs.
function measure_post_tool(terrain)
{
	if (terrain == "hills") raise_hills()
	if (terrain == "rough") raise_waves()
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
		print("benchmark: " + terrain + " " + name + ": " + credits + " credits, " + operations + " operations, posts: "
			+ (count_posts() - before > 0 ? "+" : "") + (count_posts() - before))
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
	local first = road_exit()
	local busiest = busiest_area()
	click("area beside the grid", first.x, first.y)
	click("area with the most road", busiest.x, busiest.y)
	load_tool("grid_clear_posts")
	click("remove from an area", busiest.x, busiest.y)
	click("remove from a block", 13, 13)
}

// Click with the station tool on the 9 blocks of a 40x40 map, and print what that costs. cases
// holds { name, block, turned, prepare, refused }. block is the place of the block in the map,
// row by row, or the place in cases if it is left out. prepare(left, top) runs right before the
// click. refused is the message that a refused click must show. All but the name can be left out. Later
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
		assert_equal(shown_news(), "refused" in c ? "[" + c.refused + " (" + (left + 6) + "," + (top + 6) + ")]" : "", c.name + ", news")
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

// Click with the bus line tool on a city that has the 9 blocks of a 40x40 map, or some of them, and
// print what that costs. The blocks get their roads and stops first.
function measure_line_tool()
{
	local town = found_town(12, 12)
	local corners = [0, 12, 24]
	foreach (tool in ["grid_roads", "grid_stops"]) {
		load_tool(tool)
		// as in pak192.comic. The map has another value
		::stop_reach <- @() 2
		foreach (top in corners) {
			foreach (left in corners) {
				assert_equal(work(pl, ground(left + 1, top + 1)), null, tool + " on the block at (" + left + "," + top + ")")
			}
		}
	}
	load_tool("grid_bus_line")

	// The town does not grow, so a stand-in for it has the limits. right and bottom are its last tiles.
	local click = function(name, right, bottom, stops, keys = 0) {
		local city = { x = town.x, y = town.y, get_name = @() town.get_name(),
			get_pos_nw = @() { x = 1, y = 1 }, get_pos_se = @() { x = right, y = bottom } }
		::city_list_x <- @() [city]
		news.clear()
		// so that a case does not depend on the operations that the last one left
		wait_for_operations()
		local money = pl.get_current_net_wealth()
		local operations = get_ops_total()
		local result = work(pl, ground(5, 5), keys)
		operations = get_ops_total() - operations
		local credits = (money - pl.get_current_net_wealth()) / 100
		assert_equal(result, null, name + ", result")
		assert_equal(shown_news(), "[" + town.get_name() + " Bus: " + stops + " stops (6,6)]", name + ", news")
		print("benchmark: " + name + ": " + credits + " credits, " + operations + " operations, stops: " + stops)
	}
	local remove_line = @() pl.get_line_list()[0].destroy(pl)
	local remove = function(x, y) {
		assert_equal(command_x(tool_remover).work(pl, ground(x, y)), null, "remove (" + x + "," + y + ")")
	}

	click("2 blocks, new line", 13, 11, 2)
	remove_line()
	click("4 blocks, new line", 23, 23, 4)
	remove_line()
	click("9 blocks, preview", 35, 35, 9, ctrl_pressed)
	click("9 blocks, new line", 35, 35, 9)
	click("9 blocks, same line again", 35, 35, 9)
	remove_line()

	foreach (stop in [[15, 15], [21, 15], [15, 21], [21, 21]]) remove(stop[0], stop[1])
	click("9 blocks, no stops in the middle", 35, 35, 8)
	remove_line()

	// all roads that go from the block at (24,24) to the others
	foreach (y in [24, 27, 30, 33, 36]) remove(23, y)
	foreach (x in [24, 30, 36]) remove(x, 23)
	click("9 blocks, one without a road to the others", 35, 35, 7)
	remove_line()
}

// Click with the station upgrade tool on blocks of a 40x40 map whose timeline is 1930, and print what
// that costs. Each case has a block of its own.
function measure_upgrade_tool()
{
	local small = "road_busstop1845small_post"
	local rail = way_desc_x.get_available_ways(wt_narrowgauge, st_flat)[0]
	local road = way_desc_x.get_default_way_desc(wt_road)
	foreach (top in [0, 12, 24]) {
		assert_equal(command_x.build_road(pl, ground(1, top + 6), ground(38, top + 6), road, true, true), null, "road")
		assert_equal(command_x.build_way(pl, ground(1, top + 7), ground(38, top + 7), rail, true), null, "railway")
	}
	load_tool("grid_upgrade")
	// as the game does while the tool is selected
	step()
	// the category of the good that waits, by the id of the station
	local waiting = {}
	::most_waiting <- @(halt, goods) halt.id in waiting && goods[0].get_catg_index() == waiting[halt.id] ? 1000 : 0

	// Build the stops in stops, and click on the block. They are [kind, x1, x2, y], counted from the corner
	// of the block. crowded holds [x, y, category]: 1000 of a good of the category wait at the station there.
	local click = function(name, left, top, stops, crowded, keys = 0) {
		foreach (row in stops) {
			for (local x = row[1]; x <= row[2]; x++) {
				assert_equal(command_x.build_station(pl, ground(left + x, top + row[3]), building_desc_x(row[0])), null, name + ", stop")
			}
		}
		foreach (p in crowded) waiting[ground(left + p[0], top + p[1]).get_halt().id] <- p[2]
		news.clear()
		// so that a case does not depend on the operations that the last one left
		wait_for_operations()
		local money = pl.get_current_net_wealth()
		local operations = get_ops_total()
		local result = work(pl, ground(left + 5, top + 5), keys)
		operations = get_ops_total() - operations
		local credits = (money - pl.get_current_net_wealth()) / 100
		assert_equal(result, null, name + ", result")
		assert_equal(shown_news(), keys & ctrl_pressed
			? "[Station upgrade: about 3,000 credits (" + (left + 6) + "," + (top + 6) + ")]" : "", name + ", news")
		print("benchmark: " + name + ": " + credits + " credits, " + operations + " operations")
	}
	click("no station", 0, 0, [], [])
	click("4 bus stops, not congested", 12, 0, [[small, 3, 6, 6]], [])
	click("4 bus stops", 24, 0, [[small, 3, 6, 6]], [[3, 6, 0]])
	click("4 bus stops, preview", 0, 12, [[small, 3, 6, 6]], [[3, 6, 0]], ctrl_pressed)
	click("2 bus stops and 2 freight stops, two stations", 12, 12,
		[[small, 2, 3, 6], ["freightstation_old", 8, 9, 6]], [[2, 6, 0], [8, 6, 5]])
	click("6 platforms", 24, 12, [["Bahnhof_Hochbahn_1", 3, 8, 7]], [[3, 7, 0]])
	click("4 bus stops and 6 platforms", 0, 24, [[small, 3, 6, 6], ["Bahnhof_Hochbahn_1", 3, 8, 7]], [[3, 6, 0]])
}
