// Removes the border posts from the area of a grid.
// grids.md describes it. tool/grid_clear_posts/tool.nut includes this file after post_ring.nut.

// The game calls this for a click on the tile at pos. This replaces the function of post_ring.nut.
// This always returns null, because the game shows any other result in a window.
function do_work(player, pos, end, keys)
{
	return null
}
