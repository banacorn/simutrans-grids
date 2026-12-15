include("../grid_block")

// newest first
stop_names <- [
	"road_busstop2001small_post",
	"road_busstop1947small_post",
	"road_busstop1845small_post"
]

function work(player, pos)
{
	return build_grid_block(player, pos, stop_names)
}
