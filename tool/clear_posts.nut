// Removes the border posts of one grid block, or of a small area outside the grid.
// grids.md describes it. tool/grid_clear_posts/tool.nut includes this file after block_posts.nut.

// Whether the tile (x,y) or one beside it, also diagonally, is in a block of a grid. known is that of
// is_known_block. An outer road is in the blocks on both sides of it, so a block reaches from its first tile
// to the first one of the next block.
function touches_grid(known, x, y)
{
	local last_x = (x + 1) / GRID_STEP
	local last_y = (y + 1) / GRID_STEP
	// from the first block that reaches x - 1 and y - 1
	for (local by = (y + GRID_STEP - 2) / GRID_STEP - 1; by <= last_y; by++) {
		for (local bx = (x + GRID_STEP - 2) / GRID_STEP - 1; bx <= last_x; bx++) {
			if (is_known_block(known, bx, by)) return true
		}
	}
	return false
}

// The tiles whose posts a click on the tile (x,y) removes: those with border posts of the player and
// nothing built on them, inside the block and where ring_lines puts its posts. If the block has no
// roads, they are in the area of the click and one tile around it, where block_posts.nut puts them.
// Those that touch a block stay there, because they are on the ring of its grid.
function piece_posts(player, x, y)
{
	local ox = x / GRID_STEP * GRID_STEP
	local oy = y / GRID_STEP * GRID_STEP
	// the lines of tiles to look at, like those of find_free
	local lines = []
	local keep = @(x, y) false
	if (is_grid_block(ox, oy)) {
		for (local ty = oy; ty <= oy + GRID_STEP; ty++) {
			lines.append({ x = ox, y = ty, dx = 1, dy = 0, count = GRID_STEP + 1 })
		}
		lines.extend(ring_lines(ox, oy))
	}
	else {
		local size = world.get_size()
		local ax = x / AREA_STEP * AREA_STEP
		local ay = y / AREA_STEP * AREA_STEP
		local left = max(ax - 1, 0)
		local right = min(ax + AREA_STEP + 1, size.x - 1)
		local bottom = min(ay + AREA_STEP + 1, size.y - 1)
		for (local ty = max(ay - 1, 0); ty <= bottom; ty++) {
			lines.append({ x = left, y = ty, dx = 1, dy = 0, count = right - left + 1 })
		}
		local known = {}
		keep = @(x, y) touches_grid(known, x, y)
	}

	local tiles = []
	// These move from tile to tile.
	local tile = tile_x(0, 0, NO_HEIGHT)
	local square = square_x(0, 0)
	local objects = tile_object_list_x(0, 0, NO_HEIGHT)
	local rail = wt_rail
	foreach (line in lines) {
		local x = line.x
		local y = line.y
		local dx = line.dx
		local dy = line.dy
		for (local i = line.count; i > 0; i--) {
			tile.x = x
			tile.y = y
			if (tile.has_way(rail) && !keep(x, y)) {
				objects.x = x
				objects.y = y
				square.x = x
				square.y = y
				local ground = square.get_ground_tile()
				// On most tiles the posts are the only object, so nothing can be built on them.
				if (objects.get_count() == 1 ? has_own_posts(player, ground) : has_loose_posts(player, ground)) {
					tiles.append(ground)
				}
			}
			x += dx
			y += dy
		}
	}
	return tiles
}

// The game calls this for a click on the tile at pos. With Ctrl, or Command on a Mac, it only
// shows a preview. This replaces the function of block_posts.nut.
// This always returns null, because the game shows any other result in a window. The price of the
// preview goes to the news line.
function do_work(player, pos, end, keys)
{
	outline = null
	local tiles = piece_posts(player, pos.x, pos.y)
	if (tiles.len() == 0) {
		return null
	}
	if (keys & ctrl_pressed) {
		outline = tiles
		mark_outline()
		show_refusal(player, "Remove border posts: about " + credits_text(posts_price(tiles)),
			pos.x / GRID_STEP * GRID_STEP, pos.y / GRID_STEP * GRID_STEP)
		return null
	}
	local remover = command_x(tool_remove_way)
	foreach (tile in tiles) {
		remover.work(player, tile, tile, "" + wt_rail)
	}
	return null
}
