// Puts border posts on the sides of one grid block that face outward, or along a road outside the grid.
// grids.md describes it. tool/grid_block_posts/tool.nut includes this file after post_ring.nut.

// The tiles around the block at (ox,oy) that need posts and have none, as add_free_tile adds them.
// A side with another block next to it needs none.
function block_ring(ox, oy)
{
	local free = {}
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
		for (local x = northwest ? ox + 1 : ox; x < (northeast ? right - 1 : right); x++) add_free_tile(free, x, top)
	}
	if (!south) {
		for (local x = southwest ? ox + 1 : ox; x < (southeast ? right - 1 : right); x++) add_free_tile(free, x, bottom)
	}
	if (!west) {
		for (local y = northwest ? oy + 1 : oy; y < (southwest ? bottom - 1 : bottom); y++) add_free_tile(free, left, y)
	}
	if (!east) {
		for (local y = northeast ? oy + 1 : oy; y < (southeast ? bottom - 1 : bottom); y++) add_free_tile(free, right, y)
	}
	// With a block on both sides next to it, a corner is on the sides of these two blocks. This one
	// has no tile beside it to join it to.
	if (!northwest && !(north && west)) add_free_tile(free, left, top)
	if (!northeast && !(north && east)) add_free_tile(free, right, top)
	if (!southeast && !(south && east)) add_free_tile(free, right, bottom)
	if (!southwest && !(south && west)) add_free_tile(free, left, bottom)
	return free
}

// How many road tiles one click on a road outside the grid does: as many as a block is long.
const ROAD_TILES = 12

// The city_limits of the cities that a click on the road at (x,y) can reach and whose town hall is
// in no grid. Posts there would keep such a city from growing. The limits of a city in a grid do
// not count, because they go past the ring of its grid.
function cities_without_grid(x, y)
{
	local list = []
	foreach (city in city_list_x()) {
		local limits = city_limits(city)
		if (x < limits.left - ROAD_TILES || x > limits.right + ROAD_TILES
			|| y < limits.top - ROAD_TILES || y > limits.bottom + ROAD_TILES) {
			continue
		}
		if (!is_grid_block(city.x / GRID_STEP * GRID_STEP, city.y / GRID_STEP * GRID_STEP)) list.append(limits)
	}
	return list
}

// The tiles on both sides of the road at (x,y) that need posts and have none, as add_free_tile
// adds them. This follows the road in all directions, the nearest tiles first, for ROAD_TILES
// tiles. It stops where is_foreign holds for others and known: at a grid, and at the limits in
// others. It also stops at a part of the road that has its posts already, so a click after such a
// part goes on from there.
function road_sides(player, others, known, x, y)
{
	local free = {}
	local found = {}
	found[map_key(x, y)] <- true
	local list = [{ x = x, y = y }]
	local count = 0
	for (local i = 0; i < list.len() && count < ROAD_TILES; i++) {
		local spot = list[i]
		local has_free = false
		local has_posts = false
		for (local dy = -1; dy <= 1; dy++) {
			for (local dx = -1; dx <= 1; dx++) {
				local sx = spot.x + dx
				local sy = spot.y + dy
				if (is_foreign(others, known, sx, sy)) {
					continue
				}
				add_free_tile(free, sx, sy)
				if (map_key(sx, sy) in free) {
					has_free = true
				}
				else if (!has_posts) {
					local square = square_x(sx, sy)
					has_posts = square.is_valid() && has_own_posts(player, square.get_ground_tile())
				}
			}
		}
		if (has_posts && !has_free) {
			continue
		}
		count++
		local dirs = square_x(spot.x, spot.y).get_ground_tile().get_way_dirs(wt_road)
		foreach (side in post_sides) {
			local nx = spot.x + side[0]
			local ny = spot.y + side[1]
			local key = map_key(nx, ny)
			if (!(dirs & side[2]) || key in found) {
				continue
			}
			found[key] <- true
			local square = square_x(nx, ny)
			if (square.is_valid() && square.get_ground_tile().has_way(wt_road) && !is_foreign(others, known, nx, ny)) {
				list.append({ x = nx, y = ny })
			}
		}
	}
	return free
}

// Work out where a click on the tile at pos needs posts, without changing the map. This replaces
// the function of post_ring.nut, whose do_work calls it.
// Returns a message, or the table of finish_plan.
function plan_posts(player, pos)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	local fits = square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()
	local on_block = fits && is_grid_block(ox, oy)
	local others = null
	local known = {}
	if (!on_block) {
		local on_road = square_x(pos.x, pos.y).get_ground_tile().has_way(wt_road)
		if (on_road) others = cities_without_grid(pos.x, pos.y)
		if (!on_road || is_foreign(others, known, pos.x, pos.y)) {
			return fits ? "Click a block of the grid or a road outside it" : SILENT
		}
	}
	local posts = choose_posts()
	if (typeof posts == "string") {
		return posts
	}
	if (on_block) {
		return finish_plan(player, posts, block_ring(ox, oy), block_road(ox, oy))
	}
	return finish_plan(player, posts, road_sides(player, others, known, pos.x, pos.y), { x = pos.x, y = pos.y })
}
