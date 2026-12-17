include("../grid_block")

// The game calls this for a click on the tile at pos. keys says whether Shift and Ctrl
// are pressed. There is no second click, see is_valid_pos.
function do_work(player, pos, end, keys)
{
	return click_grid_block(player, pos, keys)
}
