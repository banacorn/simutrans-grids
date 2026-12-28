// Puts border posts on the sides of one grid block that face outward, or along the roads of a small
// area outside the grid.
// grids.md describes it. tool/grid_block_posts/tool.nut includes this file after post_ring.nut.

// The tiles around the block at (ox,oy) where its posts go, as the lines of find_free. A side with another block
// next to it needs none.
function ring_lines(ox, oy)
{
	local lines = []
	local has_block = @(dx, dy) is_grid_block(ox + dx * GRID_STEP, oy + dy * GRID_STEP)
	local north = has_block(0, -1)
	local east = has_block(1, 0)
	local south = has_block(0, 1)
	local west = has_block(-1, 0)
	local northwest = has_block(-1, -1)
	local northeast = has_block(1, -1)
	local southeast = has_block(1, 1)
	local southwest = has_block(-1, 1)
	// the rows and columns of the ring, and whether they are on the map
	local left = ox - 1
	local top = oy - 1
	local right = ox + GRID_STEP + 1
	local bottom = oy + GRID_STEP + 1
	local size = world.get_size()
	local on_left = left >= 0
	local on_top = top >= 0
	local on_right = right < size.x
	local on_bottom = bottom < size.y
	// The first or the last tile of a side can be on the outer road of the block at that corner. With a block
	// on a side next to it, a corner is on the side of that block. Otherwise a row takes the corners along.
	local add_row = function(y, before, corner_before, after, corner_after) {
		local x = before ? ox + 1 : (corner_before ? left : ox)
		local last = after ? right - 2 : (corner_after ? right : right - 1)
		lines.append({ x = x, y = y, dx = 1, dy = 0, count = last - x + 1 })
	}
	local add_column = function(x, before, after) {
		local y = before ? oy + 1 : oy
		lines.append({ x = x, y = y, dx = 0, dy = 1, count = (after ? bottom - 1 : bottom) - y })
	}
	if (!north && on_top) add_row(top, northwest, !west && on_left, northeast, !east && on_right)
	if (!south && on_bottom) add_row(bottom, southwest, !west && on_left, southeast, !east && on_right)
	if (!west && on_left) add_column(left, northwest, southwest)
	if (!east && on_right) add_column(right, northeast, southeast)
	return lines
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
// cities_without_grid. The block of the area has no roads of a grid. Returns a table:
//   lines  the tiles beside these roads where posts go, as the lines of find_free
//   road   the first of these road tiles, as { x, y }, or null without any
function area_sides(ax, ay)
{
	local sides = { lines = [], road = null }
	local others = cities_without_grid(ax - 1, ay - 1, ax + AREA_STEP + 1, ay + AREA_STEP + 1)
	local known = {}
	local size = world.get_size()
	// Only the tiles outside of these can be in another block.
	local left = ax / GRID_STEP * GRID_STEP
	local top = ay / GRID_STEP * GRID_STEP
	local right = left + GRID_STEP
	local bottom = top + GRID_STEP
	// For each row, from the one above the area to the one below it, the columns with a road tile beside or on
	// them: bit 0 is the column to the left of the area.
	local rows = array(AREA_STEP + 3, 0)
	local tile = tile_x(0, 0, NO_HEIGHT)
	local road = wt_road
	local last_x = min(ax + AREA_STEP, size.x - 1)
	local last_y = min(ay + AREA_STEP, size.y - 1)
	for (local y = ay; y <= last_y; y++) {
		tile.y = y
		local inside = others.len() == 0 && y > top && y < bottom
		local columns = 0
		for (local x = ax; x <= last_x; x++) {
			tile.x = x
			if (tile.has_way(road) && (inside && x > left && x < right || !is_foreign(others, known, x, y))) {
				if (sides.road == null) sides.road = { x = x, y = y }
				columns = columns | 7 << x - ax
			}
		}
		local row = y - ay
		rows[row] = rows[row] | columns
		rows[row + 1] = rows[row + 1] | columns
		rows[row + 2] = rows[row + 2] | columns
	}
	foreach (row, columns in rows) {
		local y = ay - 1 + row
		if (columns == 0 || y < 0 || y >= size.y) {
			continue
		}
		local inside = others.len() == 0 && y > top && y < bottom
		local line = null
		for (local x = ax - 1; columns != 0; x++) {
			if ((columns & 1) != 0 && x >= 0 && x < size.x
				&& (inside && x > left && x < right || !is_foreign(others, known, x, y))) {
				if (line == null) {
					line = { x = x, y = y, dx = 1, dy = 0, count = 0 }
					sides.lines.append(line)
				}
				line.count++
			}
			else {
				line = null
			}
			columns = columns >> 1
		}
	}
	return sides
}

// Take the tiles out of plan.free that no other tile can be joined to in this click, but in a click on the
// piece beside them: those between roads that go on there. Only the tiles for which
// is_outside(x, y) holds can be in another piece too. loose is that of plan_changes.
function drop_lonely(player, plan, loose, is_outside)
{
	local free = plan.free
	local posted = plan.posted
	local lonely = []
	local box = { left = NO_LIMIT * NO_LIMIT, top = NO_LIMIT * NO_LIMIT, right = 0, bottom = 0 }
	foreach (place in loose) {
		local key = place[0]
		// Nearly every tile has another one beside it, so look for that first. These are the map_keys
		// of the four tiles beside it.
		if (key + 1 in free || key - 1 in free || key + KEY_STEP in free || key - KEY_STEP in free
			|| key + 1 in posted || key - 1 in posted || key + KEY_STEP in posted || key - KEY_STEP in posted) {
			continue
		}
		local spot = place[1]
		if (is_outside(spot.x, spot.y)) {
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
// or if that has no roads, along the roads of its area. The do_work below calls it.
// Returns a message, or the table of finish_plan.
function plan_posts(player, pos)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	local sides = null
	local is_outside = @(x, y) true
	if (is_grid_block(ox, oy)) {
		sides = { lines = ring_lines(ox, oy), road = block_road(ox, oy) }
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
	return finish_plan(player, posts, find_free(sides.lines), sides.road, is_outside)
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Ctrl, or Command on a Mac, it only shows a preview.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	outline = null
	local plan = plan_posts(player, pos)
	local text = null
	if (typeof plan == "string") {
		text = plan
	}
	else if (keys & ctrl_pressed) {
		outline = new_posts(plan)
		mark_outline()
		text = "Border posts: about " + credits_text(posts_cost(player, plan))
		if (plan.open > 0) text += ". " + open_text(plan.open)
	}
	else {
		local open = build_posts(player, plan)
		if (open > 0) text = open_text(open)
	}
	show_refusal(player, text, ox, oy)
	return null
}
