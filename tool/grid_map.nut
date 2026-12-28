// Facts about the map that the border post tools and the bus line tool share: which blocks have their
// roads, and where the cities are. grids.md describes the grid. The tools include this file after
// grid_block.nut.

// The places for the stops of a block, in block coordinates. They are roads in a block of
// either direction and beside a train station, and no other block has them.
block_marks <- [[3, 3], [9, 3], [3, 9], [9, 9]]

// The key of a tile of the map, or of a block by its place in the grid.
const KEY_STEP = 100000
function map_key(x, y)
{
	return y * KEY_STEP + x
}

// A height that no tile has. The game takes a tile object with this height for the ground, so one
// object can move over the map. That costs fewer operations than a new one for every tile.
const NO_HEIGHT = -128

// Whether the block at (ox,oy) has its roads. One other road through it passes at most 2 of
// its 4 marks, and something in the way of the grid can take one.
function is_grid_block(ox, oy)
{
	if (ox < 0 || oy < 0 || !square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return false
	}
	local tile = tile_x(0, 0, NO_HEIGHT)
	local missing = false
	foreach (mark in block_marks) {
		tile.x = ox + mark[0]
		tile.y = oy + mark[1]
		if (tile.has_way(wt_road)) {
			continue
		}
		if (missing) return false
		missing = true
	}
	return true
}

// The first of the places for the stops of the block at (ox,oy) that has a road, as { x, y }.
// The block has its roads.
function block_road(ox, oy)
{
	foreach (mark in block_marks) {
		local x = ox + mark[0]
		local y = oy + mark[1]
		if (square_x(x, y).get_ground_tile().has_way(wt_road)) return { x = x, y = y }
	}
}

// The limits of the city, as { left, top, right, bottom }. The game gives two opposite corners.
// After a rotation of the map, the first one can be the larger one on either axis.
function city_limits(city)
{
	local a = city.get_pos_nw()
	local b = city.get_pos_se()
	return { left = min(a.x, b.x), top = min(a.y, b.y), right = max(a.x, b.x), bottom = max(a.y, b.y) }
}

// Whether the block at the place (bx,by) in the grid has its roads. known keeps this for each block that
// was asked for, by its map_key.
function is_known_block(known, bx, by)
{
	local key = by * KEY_STEP + bx
	if (!(key in known)) known[key] <- is_grid_block(bx * GRID_STEP, by * GRID_STEP)
	return known[key]
}

// Whether the tile (x,y) is in a block of a grid, or inside one of the limits in others, a list of
// city_limits. known is that of is_known_block.
function is_foreign(others, known, x, y)
{
	foreach (limits in others) {
		if (x >= limits.left && x <= limits.right && y >= limits.top && y <= limits.bottom) return true
	}
	local bx = x / GRID_STEP
	local by = y / GRID_STEP
	// asking known here saves a call for nearly every tile
	local key = by * KEY_STEP + bx
	if (key in known ? known[key] : is_known_block(known, bx, by)) return true
	// a tile on an outer road is in the blocks on both sides of it
	local on_x = x % GRID_STEP == 0
	if (on_x && is_known_block(known, bx - 1, by)) return true
	if (y % GRID_STEP != 0) return false
	return is_known_block(known, bx, by - 1) || (on_x && is_known_block(known, bx - 1, by - 1))
}
