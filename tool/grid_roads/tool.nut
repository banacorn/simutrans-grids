// The game compiles all of a file before it runs the includes in it, so the constants of
// shared.nut are missing in this file. The code that needs them is in grid_block.nut.
include("../shared")
include("../grid_block")

// The game calls this for a click on the tile at pos. keys says whether Shift and Ctrl
// are pressed. There is no second click, see is_valid_pos.
// This always returns null, because the game shows any other result in a window.
function do_work(player, pos, end, keys)
{
	click_grid_block(player, pos, keys)
	return null
}
