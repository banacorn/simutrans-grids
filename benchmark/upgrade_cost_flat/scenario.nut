// Measures the station upgrade tool on flat land. The timeline of the map is 1930.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Station upgrade tool benchmark: flat land"
scenario.author = "grids"
scenario.version = "1"

function start()
{
	// in 1/100 credits: enough for all clicks
	pl.book_cash(100000000000)
	run_tests([measure_upgrade_tool])
}
