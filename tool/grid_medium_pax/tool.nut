include("../grid_block")

// newest first
stop_names <- [
	"road_busstop2001medium",
	"road_busstop1947medium",
	"road_busstop1845medium"
]

function work(player, pos)
{
	return build_grid_block(player, pos, stop_names)
}
