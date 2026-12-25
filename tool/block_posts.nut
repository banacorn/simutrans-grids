// Puts border posts on the sides of one grid block that face outward.
// grids.md describes it. tool/grid_block_posts/tool.nut includes this file after post_ring.nut.

// Work out where a click on the tile at pos needs posts, without changing the map. This replaces
// the function of post_ring.nut, whose do_work calls it.
// Returns a message, or the table of finish_plan.
function plan_posts(player, pos)
{
	return SILENT
}
