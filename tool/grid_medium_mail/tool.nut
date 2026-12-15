include("../grid_block")

// newest first
stop_names <- [
	"road_busstop2001medium_post",
	"road_busstop1947medium_post",
	"road_busstop1845medium_post"
]

function work(player, pos)
{
	return build_grid_block(player, pos, stop_names)
}
