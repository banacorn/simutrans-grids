include("../grid_block")

// newest first
stop_names <- [
	"road_busstop2001small",
	"road_busstop1947small",
	"road_busstop1845small"
]

function work(player, pos)
{
	return build_grid_block(player, pos, stop_names)
}
