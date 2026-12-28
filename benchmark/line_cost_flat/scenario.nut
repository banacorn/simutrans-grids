// Measures the bus line tool on flat land.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Bus line tool benchmark: flat land"
scenario.author = "grids"
scenario.version = "1"

function start()
{
	// in 1/100 credits: enough for all blocks
	pl.book_cash(100000000000)
	run_tests([measure_line_tool])
}
