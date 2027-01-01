// Measures the stop tool on flat blocks with train tracks between their roads.

include("../helpers")
include("../measure")

map.file = "flat-40x40.sve"

scenario.short_description = "Stop tool benchmark: tracks"
scenario.author = "grids"
scenario.version = "1"

// Lay tracks of the player between these points of the block at (left,top), as [x, y] in block coordinates.
function lay_track(left, top, points, player = pl)
{
	// the slowest one, because a faster one cannot cross a road
	local rail = way_desc_x.get_available_ways(wt_rail, st_flat).reduce(@(a, b) b.get_topspeed() < a.get_topspeed() ? b : a)
	for (local i = 1; i < points.len(); i++) {
		local a = points[i - 1]
		local b = points[i]
		assert_equal(command_x.build_way(player, ground(left + a[0], top + a[1]), ground(left + b[0], top + b[1]), rail, true), null, "track")
	}
}

// Lay a track from west to east on row y of the block.
function lay_row(left, top, y, player = pl)
{
	lay_track(left, top, [[1, y], [11, y]], player)
}

function lay_signals(left, top)
{
	lay_row(left, top, 5)
	local signal = sign_desc_x.get_available_signs(wt_rail).filter(@(i, desc) desc.is_signal())[0]
	for (local x = 2; x < 11; x++) {
		assert_equal(command_x.build_sign_at(pl, ground(left + x, top + 5), signal), null, "signal")
	}
}

// A track of only curves, where no platform can stand.
function lay_diagonal(left, top)
{
	local points = []
	for (local i = 1; i < 11; i++) points.extend([[i, i], [i + 1, i]])
	lay_track(left, top, points)
}

function lay_two_rows(left, top)
{
	lay_row(left, top, 5)
	lay_row(left, top, 7)
}

function measure_tracks()
{
	world.create_player(2, 1)
	player_x(2).book_cash(100000000)
	measure_stop_tool([
		{ name = "track, no stops", missing = [], prepare = @(left, top) lay_row(left, top, 5) },
		{ name = "track, 1 stop missing", missing = [[9, 9]], prepare = @(left, top) lay_row(left, top, 5) },
		{ name = "track, 2 stops missing behind it", missing = [[3, 9], [9, 9]], prepare = @(left, top) lay_row(left, top, 5) },
		{ name = "two tracks, no stops", missing = [], prepare = lay_two_rows },
		{ name = "two tracks, 2 stops missing behind them", missing = [[3, 9], [9, 9]], prepare = lay_two_rows },
		{ name = "track full of signals, no stops", missing = [], prepare = lay_signals },
		{ name = "track of another company, no stops", missing = [], prepare = @(left, top) lay_row(left, top, 5, player_x(2)) },
		{ name = "track of only curves, no stops", missing = [], prepare = lay_diagonal },
		{ name = "track of only curves, 1 stop missing", missing = [[3, 9]], prepare = lay_diagonal }
	])
}

function start()
{
	// in 1/100 credits: enough for every block
	pl.book_cash(100000000000)
	run_tests([measure_tracks])
}
