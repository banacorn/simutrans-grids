// Puts border posts on the sides of one grid block that face outward, or along the roads of a small
// area outside the grid.
// grids.md describes it. tool/grid_block_posts/tool.nut includes this file after post_ring.nut.

// The tiles around the block at (ox,oy) where its posts go, as a list of [x, y]. They can be
// outside the map. A side with another block next to it needs none.
function ring_spots(ox, oy)
{
	local spots = []
	local has_block = @(dx, dy) is_grid_block(ox + dx * GRID_STEP, oy + dy * GRID_STEP)
	local north = has_block(0, -1)
	local east = has_block(1, 0)
	local south = has_block(0, 1)
	local west = has_block(-1, 0)
	local northwest = has_block(-1, -1)
	local northeast = has_block(1, -1)
	local southeast = has_block(1, 1)
	local southwest = has_block(-1, 1)
	// the rows and columns of the ring
	local left = ox - 1
	local top = oy - 1
	local right = ox + GRID_STEP + 1
	local bottom = oy + GRID_STEP + 1
	// The first or the last tile of a side can be on the outer road of the block at that corner.
	if (!north) {
		for (local x = northwest ? ox + 1 : ox; x < (northeast ? right - 1 : right); x++) spots.append([x, top])
	}
	if (!south) {
		for (local x = southwest ? ox + 1 : ox; x < (southeast ? right - 1 : right); x++) spots.append([x, bottom])
	}
	if (!west) {
		for (local y = northwest ? oy + 1 : oy; y < (southwest ? bottom - 1 : bottom); y++) spots.append([left, y])
	}
	if (!east) {
		for (local y = northeast ? oy + 1 : oy; y < (southeast ? bottom - 1 : bottom); y++) spots.append([right, y])
	}
	// With a block on a side next to it, a corner is on the side of that block.
	if (!northwest && !north && !west) spots.append([left, top])
	if (!northeast && !north && !east) spots.append([right, top])
	if (!southeast && !south && !east) spots.append([right, bottom])
	if (!southwest && !south && !west) spots.append([left, bottom])
	return spots
}

// The tiles around the block at (ox,oy) that need posts and have none, as add_free_tile adds them.
function block_ring(ox, oy)
{
	local free = {}
	foreach (spot in ring_spots(ox, oy)) add_free_tile(free, spot[0], spot[1])
	return free
}

// Outside the grid, a click does an area of 7x7 tiles. These areas start at the multiples of
// AREA_STEP, so neighbours share their outer lines, as blocks do.
const AREA_STEP = 6

// The city_limits of the cities whose town hall is in no grid and whose limits touch the box from
// (left,top) to (right,bottom). Posts there would keep such a city from growing. The limits of a city
// in a grid do not count, because they go past the ring of its grid.
function cities_without_grid(left, top, right, bottom)
{
	local list = []
	foreach (city in city_list_x()) {
		local limits = city_limits(city)
		if (right < limits.left || left > limits.right || bottom < limits.top || top > limits.bottom) {
			continue
		}
		// a town hall on an outer line is in the blocks on both sides of it
		if (!is_foreign([], {}, city.x, city.y)) list.append(limits)
	}
	return list
}

// Look for roads in the area at (ax,ay), without the tiles of a grid and those inside the limits of
// cities_without_grid. Returns a table:
//   free  the tiles beside these roads that need posts and have none, as add_free_tile adds them
//   road  the first of these road tiles, as { x, y }, or null without any
function area_sides(ax, ay)
{
	local sides = { free = {}, road = null }
	local others = cities_without_grid(ax - 1, ay - 1, ax + AREA_STEP + 1, ay + AREA_STEP + 1)
	local known = {}
	// the tiles that are done, by map_key
	local seen = {}
	local size = world.get_size()
	local right = min(ax + AREA_STEP, size.x - 1)
	local bottom = min(ay + AREA_STEP, size.y - 1)
	// Moving this costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	for (local y = ay; y <= bottom; y++) {
		square.y = y
		for (local x = ax; x <= right; x++) {
			square.x = x
			if (!square.get_ground_tile().has_way(wt_road) || is_foreign(others, known, x, y)) {
				continue
			}
			if (sides.road == null) sides.road = { x = x, y = y }
			for (local sy = y - 1; sy <= y + 1; sy++) {
				for (local sx = x - 1; sx <= x + 1; sx++) {
					local key = map_key(sx, sy)
					if (key in seen) {
						continue
					}
					seen[key] <- true
					if (!is_foreign(others, known, sx, sy)) add_free_tile(sides.free, sx, sy)
				}
			}
		}
	}
	return sides
}

// Take the tiles out of free that no other tile can be joined to in this click, but in a click on the
// piece beside them: those between roads that go on there. Only the tiles for which
// is_outside(x, y) holds can be in another piece too.
function drop_lonely(player, free, is_outside)
{
	local lonely = []
	local box = { left = NO_LIMIT * NO_LIMIT, top = NO_LIMIT * NO_LIMIT, right = 0, bottom = 0 }
	foreach (key, spot in free) {
		// Nearly every tile has another one beside it, so look for that first. These are the map_keys
		// of the four tiles beside it.
		if (key + 1 in free || key - 1 in free || key + KEY_STEP in free || key - KEY_STEP in free) {
			continue
		}
		if (!is_outside(spot.x, spot.y)) {
			continue
		}
		local alone = true
		foreach (side in post_sides) {
			local square = square_x(spot.x + side[0], spot.y + side[1])
			if (square.is_valid() && has_own_posts(player, square.get_ground_tile())) {
				alone = false
				break
			}
		}
		if (alone) {
			lonely.append(key)
			box.left = min(box.left, spot.x - 1)
			box.top = min(box.top, spot.y - 1)
			box.right = max(box.right, spot.x + 1)
			box.bottom = max(box.bottom, spot.y + 1)
		}
	}
	if (lonely.len() == 0) {
		return
	}
	// No click puts posts beside the roads in these limits, so a tile there stays open.
	local others = cities_without_grid(box.left, box.top, box.right, box.bottom)
	local known = {}
	local is_road_outside = function(x, y) {
		local square = square_x(x, y)
		return square.is_valid() && square.get_ground_tile().has_way(wt_road) && !is_foreign(others, known, x, y)
	}
	foreach (key in lonely) {
		local spot = free[key]
		if (is_foreign(others, known, spot.x, spot.y)) {
			continue
		}
		local shared = false
		for (local dy = -1; dy <= 1; dy++) {
			for (local dx = -1; dx <= 1; dx++) {
				if (!shared && is_road_outside(spot.x + dx, spot.y + dy)) shared = true
			}
		}
		if (shared) delete free[key]
	}
}

// Work out where a click on the tile at pos needs posts, without changing the map: around its block,
// or if that has no roads, along the roads of its area. This replaces the function of post_ring.nut,
// whose do_work calls it.
// Returns a message, or the table of finish_plan.
function plan_posts(player, pos)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	local sides = null
	local is_outside = @(x, y) true
	if (is_grid_block(ox, oy)) {
		sides = { free = block_ring(ox, oy), road = block_road(ox, oy) }
	}
	else {
		local ax = pos.x / AREA_STEP * AREA_STEP
		local ay = pos.y / AREA_STEP * AREA_STEP
		sides = area_sides(ax, ay)
		is_outside = @(x, y) x < ax || y < ay || x > ax + AREA_STEP || y > ay + AREA_STEP
		if (sides.road == null) {
			local fits = square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()
			return fits ? "Click a block of the grid or an area with a road outside it" : SILENT
		}
	}
	local posts = choose_posts()
	if (typeof posts == "string") {
		return posts
	}
	drop_lonely(player, sides.free, is_outside)
	return finish_plan(player, posts, sides.free, sides.road)
}
