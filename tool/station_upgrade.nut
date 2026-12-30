// The logic of the tool that upgrades the congested stations of a grid block.
// grids.md describes it. tool/grid_upgrade/tool.nut includes this file after shared.nut.

// The game calls this for a click on the tile at pos. There is no second click, see is_valid_pos.
// This always returns null, because the game shows any other result in a window.
function do_work(player, pos, end, keys)
{
	return null
}
