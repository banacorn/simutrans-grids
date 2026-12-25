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

// The city_limits of the cities that the posts of the area at (ax,ay) can reach and whose town hall
// is in no grid. Posts there would keep such a city from growing. The limits of a city in a grid do
// not count, because they go past the ring of its grid.
function cities_without_grid(ax, ay)
{
	local list = []
	foreach (city in city_list_x()) {
		local limits = city_limits(city)
		if (ax + AREA_STEP + 1 < limits.left || ax - 1 > limits.right
			|| ay + AREA_STEP + 1 < limits.top || ay - 1 > limits.bottom) {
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
	local others = cities_without_grid(ax, ay)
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
	// If roads cross on a corner of the area, the tile across it can have no other tile of this click
	// beside it. That corner is in the area across it too, whose click puts the posts there.
	local free = sides.free
	foreach (dy in [-1, 1]) {
		local cy = dy < 0 ? ay : ay + AREA_STEP
		foreach (dx in [-1, 1]) {
			local cx = dx < 0 ? ax : ax + AREA_STEP
			local key = map_key(cx + dx, cy + dy)
			if (key in free && !(map_key(cx, cy + dy) in free) && !(map_key(cx + dx, cy) in free)) delete free[key]
		}
	}
	return sides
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
	if (is_grid_block(ox, oy)) {
		sides = { free = block_ring(ox, oy), road = block_road(ox, oy) }
	}
	else {
		sides = area_sides(pos.x / AREA_STEP * AREA_STEP, pos.y / AREA_STEP * AREA_STEP)
		if (sides.road == null) {
			local fits = square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()
			return fits ? "Click a block of the grid or an area with a road outside it" : SILENT
		}
	}
	local posts = choose_posts()
	if (typeof posts == "string") {
		return posts
	}
	return finish_plan(player, posts, sides.free, sides.road)
}
