// Puts border posts around the grid of a city, so that the city cannot grow out of it.
// grids.md describes it. tool/grid_posts/tool.nut includes this file after grid_block.nut.

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos.
// This always returns null, because the game shows any other result in a window.
function do_work(player, pos, end, keys)
{
	return null
}
