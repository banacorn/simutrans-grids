// Removes the border posts from the area of a grid.
// grids.md describes it. tool/grid_clear_posts/tool.nut includes this file after post_ring.nut.

// The tiles in the blocks of the grid and on the ring around them that have border posts of the
// player with nothing built on them.
function grid_posts(player, grid)
{
	local tiles = {}
	local size = world.get_size()
	// Moving this costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	foreach (block in grid.blocks) {
		local first = max(block.x - 1, 0)
		local last = min(block.x + GRID_STEP + 1, size.x - 1)
		local bottom = min(block.y + GRID_STEP + 1, size.y - 1)
		for (local y = max(block.y - 1, 0); y <= bottom; y++) {
			square.y = y
			for (local x = first; x <= last; x++) {
				square.x = x
				if (!square.get_ground_tile().has_way(wt_rail)) {
					continue
				}
				// blocks share their outer roads, and their rings overlap
				local key = map_key(x, y)
				local tile = square.get_ground_tile()
				if (!(key in tiles) && has_loose_posts(player, tile)) tiles[key] <- tile
			}
		}
	}
	return tiles
}

// The game calls this for a click on the tile at pos. With Ctrl, or Command on a Mac, it only
// shows a preview. This replaces the function of post_ring.nut.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	outline = null
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return null
	}
	local text = null
	local grid = find_grid(ox, oy)
	if (grid == null) {
		text = "Click a block of a city's grid"
	}
	else {
		local tiles = grid_posts(player, grid)
		if (keys & ctrl_pressed) {
			// for mark_outline of post_ring.nut
			outline = []
			foreach (tile in tiles) {
				outline.append({ tile = tile })
			}
			mark_outline()
			text = "Remove border posts: about " + credits_text(posts_price(tiles))
		}
		else {
			local remover = command_x(tool_remove_way)
			foreach (tile in tiles) {
				remover.work(player, tile, tile, "" + wt_rail)
			}
		}
	}
	show_refusal(player, text, ox, oy)
	return null
}
