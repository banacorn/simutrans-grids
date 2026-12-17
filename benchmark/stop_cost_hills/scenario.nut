// Measures the stop tool on the 9 blocks of tests/hills.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Stop tool benchmark: hills"
scenario.author = "grids"
scenario.version = "1"

function measure_hills()
{
	raise_hills()
	local all = [[3, 3], [9, 3], [3, 9], [9, 9]]
	measure_stop_tool([
		{ name = "hills, 1 stop missing", missing = [[9, 9]] },
		{ name = "hills, 2 stops missing in a row", missing = [[3, 9], [9, 9]] },
		{ name = "hills, 2 stops missing in a column", missing = [[9, 3], [9, 9]] },
		{ name = "hills, 2 stops missing across", missing = [[3, 3], [9, 9]] },
		{ name = "hills, 3 stops missing", missing = [[9, 3], [3, 9], [9, 9]] },
		{ name = "hills, no stops, block (24,12)", missing = all },
		{ name = "hills, no stops, block (0,24)", missing = all },
		{ name = "hills, no stops, block (12,24)", missing = all },
		{ name = "hills, no stops, block (24,24)", missing = all }
	])
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure_hills])
}
