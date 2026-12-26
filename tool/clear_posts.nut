// Removes the border posts of one grid block, or of a small area outside the grid.
// grids.md describes it. tool/grid_clear_posts/tool.nut includes this file after block_posts.nut.

// The tiles whose posts a click on the tile (x,y) removes: those with border posts of the player and
// nothing built on them, inside the block and where ring_lines puts its posts. If the block has no
// roads, they are in the area of the click and one tile around it, where block_posts.nut puts them.
// Those that touch a block stay there, because they are on the ring of its grid.
function piece_posts(player, x, y)
{
	local tiles = []
	local size = world.get_size()
	// Moving this costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	local add = function(x, y, keep) {
		if (x < 0 || y < 0 || x >= size.x || y >= size.y) {
			return
		}
		square.x = x
		square.y = y
		if (!square.get_ground_tile().has_way(wt_rail)) {
			return
		}
		local tile = square.get_ground_tile()
		if (has_loose_posts(player, tile) && !(keep && keep(x, y))) tiles.append(tile)
	}

	local ox = x / GRID_STEP * GRID_STEP
	local oy = y / GRID_STEP * GRID_STEP
	if (is_grid_block(ox, oy)) {
		for (local ty = oy; ty <= oy + GRID_STEP; ty++) {
			for (local tx = ox; tx <= ox + GRID_STEP; tx++) add(tx, ty, null)
		}
		foreach (line in ring_lines(ox, oy)) {
			for (local i = 0; i < line.count; i++) add(line.x + i * line.dx, line.y + i * line.dy, null)
		}
		return tiles
	}

	local known = {}
	local touches_grid = function(x, y) {
		for (local dy = -1; dy <= 1; dy++) {
			for (local dx = -1; dx <= 1; dx++) {
				if (is_foreign([], known, x + dx, y + dy)) return true
			}
		}
		return false
	}
	local ax = x / AREA_STEP * AREA_STEP
	local ay = y / AREA_STEP * AREA_STEP
	for (local ty = ay - 1; ty <= ay + AREA_STEP + 1; ty++) {
		for (local tx = ax - 1; tx <= ax + AREA_STEP + 1; tx++) add(tx, ty, touches_grid)
	}
	return tiles
}

// The game calls this for a click on the tile at pos. With Ctrl, or Command on a Mac, it only
// shows a preview. This replaces the function of post_ring.nut.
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
		// for mark_outline of post_ring.nut
		outline = []
		foreach (tile in tiles) {
			outline.append({ tile = tile })
		}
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
