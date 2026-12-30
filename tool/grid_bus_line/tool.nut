// The game compiles all of a file before it runs the includes in it, so the constants of
// shared.nut are missing in this file. The code that needs them is in grid_map.nut and city_line.nut.
include("../shared")
include("../grid_map")
include("../city_line")
