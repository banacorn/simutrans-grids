include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"
scenario.short_description = "Grid tool benchmark: flat"
scenario.author = "grids"
scenario.version = "1"

function start()
{
	pl.book_cash(100000000000)
	run_tests([@() measure_grid_tool("flat")])
}
