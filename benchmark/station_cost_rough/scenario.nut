// Measures the station tool on rough land.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Station tool benchmark: rough land"
scenario.author = "grids"
scenario.version = "1"

// Raise 600 corners that look random but are the same every time.
function raise_corners()
{
	local seed = 12345
	for (local i = 0; i < 600; i++) {
		seed = (seed * 1103515245 + 12345) % 2147483648
		local x = 3 + (seed / 65536) % 34
		seed = (seed * 1103515245 + 12345) % 2147483648
		local y = 3 + (seed / 65536) % 34
		assert_equal(command_x.grid_raise(player_x(1), ground(x, y)), null, "raise a corner")
	}
}

function measure()
{
	raise_corners()
	measure_station_tool(station_cases("rough", false))
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure])
}
