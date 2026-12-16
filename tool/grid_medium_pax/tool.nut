include("../grid_block")

// newest first
stop_names <- [
	"road_busstop2001medium",
	"road_busstop1947medium",
	"road_busstop1845medium"
]

// The game calls this for a click on the tile at pos. keys says whether Shift and Ctrl
// are pressed. There is no second click, see is_valid_pos.
function do_work(player, pos, end, keys)
{
	return click_grid_block(player, pos, keys, stop_names)
}
