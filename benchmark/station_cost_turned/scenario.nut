// Measures the station tool on turned stations on the hills of tests/hills.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Station tool benchmark: turned stations on the hills of tests/hills"
scenario.author = "grids"
scenario.version = "1"

function measure()
{
	raise_hills()
	measure_station_tool(station_cases("turned", true))
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure])
}
