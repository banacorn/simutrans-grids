// Where the border posts of a block go, and how large an area outside the grid is. grids.md describes it.
// The two border post tools include this file after shared.nut and grid_map.nut.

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
