// Tests the tool that upgrades congested stations. The map is the flat one of neighbours_1930,
// whose timeline is 1930. A road and a railway run side by side through the blocks at (0,24) and
// (12,24). Every test but the last removes its stops.

include("../helpers")

map.file = "flat-40x40.sve"

scenario.short_description = "Grid tool tests: station upgrades"
scenario.author = "grids"
scenario.version = "1"

const SMALL = "road_busstop1845small_post"
const MEDIUM = "road_busstop1845medium_post"

// in 1/100 credits: a medium stop, less half the price of a small one
const SMALL_TO_MEDIUM = 75000

company <- player_x(2)

// The goods that wait, by the id of the station: { category, amount }. 0 is the category of
// passengers, 1 of mail and 5 of cattle.
waiting <- {}

// Build stops or platforms of this kind on the tiles from (x1,y) to (x2,y).
function build_stops(kind, x1, x2, y, owner = pl)
{
	for (local x = x1; x <= x2; x++) {
		assert_equal(command_x.build_station(owner, ground(x, y), building_desc_x(kind)), null, "stop on (" + x + "," + y + ")")
	}
}

// Let this much of a category wait at the station on (x,y).
function let_wait(x, y, category, amount)
{
	waiting[ground(x, y).get_halt().id] <- { category = category, amount = amount }
}

function remove_stops()
{
	waiting.clear()
	foreach (y in [27, 30, 31]) {
		for (local x = 1; x <= 22; x++) {
			if (ground(x, y).find_object(mo_building) != null) {
				assert_equal(command_x(tool_remover).work(player_x(1), ground(x, y)), null, "remove a stop")
			}
		}
	}
	assert_equal(buildings(), "", "stops after removing them")
}

// The kinds on the tiles from (x1,y) to (x2,y), as buildings writes them.
function kinds(kind, x1, x2, y)
{
	local list = ""
	for (local x = x1; x <= x2; x++) list += "(" + x + "," + y + ") " + kind + " "
	return list
}

// Click on the tile at (x,y). Then the map has these buildings, the click cost this much, and the
// news line shows this text.
function assert_upgrade(x, y, expected, cost, what, text = "")
{
	local money = pl.get_current_net_wealth()
	news.clear()
	assert_equal(work(pl, ground(x, y)), null, what + ", result")
	assert_equal(buildings(), expected, what + ", buildings")
	assert_equal(money - pl.get_current_net_wealth(), cost, what + ", money")
	assert_equal(shown_news(), text, what + ", news")
}

// All stops of a congested station go up one step, also those outside the block. The other
// station of the block stays, and so does everything if as much waits as there is room for.
function test_upgrade()
{
	build_stops(SMALL, 10, 14, 30)
	build_stops(SMALL, 3, 4, 27)
	local before = buildings()
	assert_equal(block_stations(0, 24), " (3,27)(4,27) (10,30)(11,30)(12,30)(13,30)(14,30)", "stations")
	let_wait(10, 30, 0, 125)
	assert_upgrade(1, 25, before, 0, "full")
	let_wait(10, 30, 0, 126)
	assert_upgrade(1, 37, before, 0, "click in another block")
	local after = kinds(SMALL, 3, 4, 27) + kinds(MEDIUM, 10, 14, 30)
	assert_upgrade(1, 25, after, 5 * SMALL_TO_MEDIUM, "congested")
	assert_equal(block_stations(0, 24), " (3,27)(4,27) (10,30)(11,30)(12,30)(13,30)(14,30)", "stations after the click")

	// there is no larger stop in 1930
	let_wait(10, 30, 0, 251)
	assert_upgrade(1, 25, after, 0, "largest stops")

	let_wait(3, 27, 1, 51)
	assert_upgrade(1, 25, kinds(MEDIUM, 3, 4, 27) + kinds(MEDIUM, 10, 14, 30), 2 * SMALL_TO_MEDIUM, "too much mail")
	remove_stops()
}

// One click upgrades every congested station of the block.
function test_two_stations()
{
	build_stops(SMALL, 3, 4, 27)
	build_stops("freightstation_old", 3, 4, 30)
	let_wait(3, 27, 0, 1000)
	let_wait(3, 30, 5, 1000)
	// the freight stops cost 50000 and 100000
	assert_upgrade(1, 25, kinds(MEDIUM, 3, 4, 27) + kinds("freightstation_liquids", 3, 4, 30),
		2 * SMALL_TO_MEDIUM + 2 * 75000, "two stations")
	remove_stops()
}

// The stations of a company and of the public player stay.
function test_other_players()
{
	build_stops(SMALL, 3, 4, 27, company)
	build_stops(SMALL, 3, 4, 30, player_x(1))
	let_wait(3, 27, 0, 1000)
	let_wait(3, 30, 0, 1000)
	assert_upgrade(1, 25, kinds(SMALL, 3, 4, 27) + kinds(SMALL, 3, 4, 30), 0, "other players")
	remove_stops()
}

// The player made two stops public, and then built two more beside them. All four are one station,
// and only the two that are still the player's go up.
function test_public_stops()
{
	build_stops(SMALL, 3, 4, 30)
	assert_equal(command_x(tool_make_stop_public).work(pl, ground(3, 30)), null, "make the stops public")
	build_stops(SMALL, 5, 6, 30)
	assert_equal(block_stations(0, 24), " (3,30)(4,30)(5,30)(6,30)", "public stops, station")
	let_wait(3, 30, 0, 1000)
	assert_upgrade(1, 25, kinds(SMALL, 3, 4, 30) + kinds(MEDIUM, 5, 6, 30), 2 * SMALL_TO_MEDIUM, "public stops")
	remove_stops()
}

// Only the stops with the lowest capacity go up, and only the platforms with the lowest one.
function test_lowest()
{
	build_stops("road_ladezone_cobble", 8, 9, 30)
	build_stops("freightstation_old", 10, 11, 30)
	build_stops("sandbahnsteig", 10, 13, 31)
	build_stops("Bahnhof_Hochbahn_1", 14, 15, 31)
	let_wait(8, 30, 0, 1000)
	// 40000 for each loading bay, and 30000 for each platform
	assert_upgrade(1, 25, kinds("freightstation_old", 8, 11, 30) + kinds("Bahnhof_Hochbahn_1", 10, 15, 31),
		2 * 40000 + 4 * 30000, "mixed kinds")
	// The platform with the next higher capacity, 96, costs 180000. Two larger ones cost 60000, and this
	// one has the lower capacity of them.
	assert_upgrade(1, 25, kinds("freightstation_liquids", 8, 11, 30) + kinds("Bahnhof_Hochbahn_3", 10, 15, 31),
		4 * 75000 + 6 * 30000, "even kinds")
	remove_stops()

	// The lowest kind that can go up is the platform. There is no larger letter box, and the larger
	// freight stop is a terminus.
	build_stops("road_letter_box_1845", 3, 3, 30)
	build_stops("freightstation_liquids", 4, 4, 30)
	build_stops("sandbahnsteig", 4, 4, 31)
	let_wait(3, 30, 1, 1000)
	assert_upgrade(1, 25, kinds("road_letter_box_1845", 3, 3, 30) + kinds("freightstation_liquids", 4, 4, 30)
		+ kinds("Bahnhof_Hochbahn_1", 4, 4, 31), 30000, "largest stops with a platform")
	remove_stops()
}

// Without the money for every stop, none of them goes up.
function test_money()
{
	build_stops(SMALL, 3, 5, 30)
	let_wait(3, 30, 0, 1000)
	local before = buildings()
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(3 * SMALL_TO_MEDIUM - 1 - wealth)
	assert_upgrade(1, 25, before, 0, "no money", "[Not enough money: the station upgrade costs 2,250 credits (6,30)]")
	pl.book_cash(1)
	assert_upgrade(1, 25, kinds(MEDIUM, 3, 5, 30), 3 * SMALL_TO_MEDIUM, "just enough money")
	pl.book_cash(wealth)
	remove_stops()
}

// The game refuses the second of three stops. The tool stops at once and shows the reason of the game.
// The first stop has gone up.
function test_refused_stop()
{
	build_stops(SMALL, 3, 5, 30)
	let_wait(3, 30, 0, 1000)
	// the game lists the stop on (4,30) first
	local expected = kinds(SMALL, 3, 3, 30) + kinds(MEDIUM, 4, 4, 30) + kinds(SMALL, 5, 5, 30)
	local calls = refuse_command("build_station", 2, function() {
		assert_upgrade(1, 25, expected, SMALL_TO_MEDIUM, "refused stop", "[refused (6,30)]")
	})
	assert_equal(calls, 2, "refused stop, calls")
	remove_stops()
}

// The next platform costs less than half the old one, so the player gets money back. A player in debt
// can upgrade too.
function test_refund()
{
	build_stops("station_track_Bahnsteig_1900_1", 10, 13, 31)
	let_wait(10, 31, 0, 1000)
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(-200000 - wealth)
	assert_equal(preview(1, 25), "null: Station upgrade: pays back about 1,200 credits (6,30)", "refund, preview")
	assert_upgrade(1, 25, kinds("Bahnhof_Hochbahn_3", 10, 13, 31), -4 * 30000, "refund")
	pl.book_cash(wealth)
	remove_stops()
}

// A click with Ctrl marks the stops that would go up and shows the price, also without the money,
// and builds nothing.
function test_preview()
{
	build_stops(SMALL, 10, 14, 30)
	assert_equal(preview(1, 25), "null: ", "preview, not congested")
	assert_equal(marked_tiles(), "", "preview, not congested, marked tiles")
	let_wait(10, 30, 0, 1000)
	local wealth = pl.get_current_net_wealth()
	pl.book_cash(10000 - wealth)
	local before = map_state()
	local money = pl.get_current_net_wealth()
	assert_equal(preview(1, 25), "null: Station upgrade: about 3,750 credits (6,30)", "preview")
	assert_equal(marked_tiles(), "(10,30)(11,30)(12,30)(13,30)(14,30)", "preview, marked tiles")
	assert_map_unchanged(before, money, "preview")
	pl.book_cash(wealth - 10000)
	remove_stops()
}

// The player removes a station while the game pauses the tool. The tool opens no window.
function test_removed_station()
{
	build_stops(SMALL, 3, 4, 30)
	local count = most_waiting
	::most_waiting <- function(halt, goods) {
		if (ground(3, 30).get_halt()) remove_stops()
		return 1000
	}
	local failure = null
	news.clear()
	try {
		work(pl, ground(1, 25))
	}
	catch (error) {
		failure = error
	}
	::most_waiting <- count
	assert_equal(failure, null, "removed station, error")
	assert_equal(shown_news(), "[Something changed during the click. Click again (6,30)]", "removed station, news")
}

// A company's public stop is below each platform of an elevated station. The tool finds the station
// all the same, and leaves the public stops.
function test_two_levels()
{
	local rail = way_desc_x.get_available_ways(wt_narrowgauge, st_elevated)[0]
	assert_equal(command_x.build_way(pl, ground(3, 30), ground(8, 30), rail, true), null, "elevated railway")
	local platforms = [4, 5].map(@(x) square_x(x, 30).get_tile_at_height(1))
	foreach (tile in platforms) {
		assert_equal(command_x.build_station(pl, tile, building_desc_x("Bahnhof_Hochbahn_1")), null, "platform")
	}
	build_stops(SMALL, 4, 5, 30, company)
	assert_equal(command_x(tool_make_stop_public).work(company, ground(4, 30)), null, "public stops")
	local station = platforms[0].get_halt().id
	assert_equal(square_x(4, 30).get_player_halt(pl).id != station, true, "the game finds the public station")

	waiting[station] <- { category = 0, amount = 1000 }
	news.clear()
	assert_equal(work(pl, ground(1, 25)), null, "two levels, result")
	assert_equal(shown_news(), "", "two levels, news")
	assert_equal(buildings(), kinds(SMALL, 4, 5, 30), "two levels, public stops")
	foreach (tile in platforms) {
		assert_equal(tile.find_object(mo_building).get_desc().get_name(), "Bahnhof_Hochbahn_3", "platform after the click")
	}

	foreach (tile in platforms) assert_equal(command_x(tool_remover).work(pl, tile), null, "remove a platform")
	local first = square_x(3, 30).get_tile_at_height(1)
	local last = square_x(8, 30).get_tile_at_height(1)
	assert_equal(command_x(tool_remove_way).work(pl, first, last, "" + wt_narrowgauge), null, "remove the elevated railway")
	remove_stops()
}

// A platform in a tunnel goes up to one that can be built underground. Bahnhof_Hochbahn_3 is larger and
// cheaper, but it can only be built above the ground.
function test_underground()
{
	foreach (x in [5, 6]) raise(x, 34, 1)
	assert_equal(command_x.set_slope(player_x(1), ground(4, 34), dir.to_slope(dir.east)), null, "ramp in the west")
	assert_equal(command_x.set_slope(player_x(1), ground(7, 34), dir.to_slope(dir.west)), null, "ramp in the east")
	local tunnel = tunnel_desc_x.get_available_tunnels(wt_narrowgauge)[0]
	assert_equal(command_x(tool_build_tunnel).work(pl, ground(4, 34), tunnel.get_name()), null, "tunnel")
	local platform = square_x(5, 34).get_tile_at_height(0)
	assert_equal(platform.is_tunnel(), true, "the tunnel is there")
	assert_equal(command_x.build_station(pl, platform, building_desc_x("Bahnhof_Untergrundbahn_1902_1")), null, "platform")

	waiting[platform.get_halt().id] <- { category = 0, amount = 1000 }
	// the platforms cost 100000 and 125000, and there are no stops above the ground
	assert_upgrade(1, 25, "", 75000, "underground")
	assert_equal(platform.find_object(mo_building).get_desc().get_name(), "Bahnhof_Untergrundbahn_1912_1",
		"platform after the click")

	assert_equal(command_x(tool_remover).work(pl, platform), null, "remove the platform")
	remove_stops()
}

// More stations are near a tile than the game keeps in the list of the tile. The tool finds those of
// the player all the same. A click in the block next to them, which they only come near, does nothing.
function test_many_stations()
{
	for (local x = 1; x <= 8; x++) {
		foreach (y in [27, 30]) build_stops(SMALL, x, x, y, x % 2 ? pl : company)
		if (x % 2) build_stops("sandbahnsteig", x, x, 31, player_x(1))
	}
	foreach (y in [27, 30]) {
		for (local x = 1; x <= 7; x += 2) let_wait(x, y, 0, 1000)
	}
	local before = buildings()
	assert_upgrade(1, 13, before, 0, "many stations, click in the next block")
	local expected = ""
	foreach (y in [27, 30]) {
		for (local x = 1; x <= 8; x++) expected += kinds(x % 2 ? MEDIUM : SMALL, x, x, y)
	}
	for (local x = 1; x <= 7; x += 2) expected += kinds("sandbahnsteig", x, x, 31)
	assert_upgrade(1, 25, expected, 8 * SMALL_TO_MEDIUM, "many stations")
	remove_stops()
}

function stop_kind(x, y)
{
	return ground(x, y).find_object(mo_building).get_desc().get_name()
}

// The tool counts the passengers that wait at a station. A bus goes between two towns, and more
// passengers come than it can take. The bus stop has room for 25, and the tool does nothing until
// more wait. The towns change the map, so this test is the last one.
function test_waiting_passengers()
{
	local towns = [found_town(12, 12), found_town(24, 12)]
	local places = [ground(15, 15), ground(27, 15)]
	foreach (place in places) {
		assert_equal(command_x.build_station(pl, place, building_desc_x(SMALL)), null, "bus stop")
	}
	local road = way_desc_x.get_default_way_desc(wt_road)
	assert_equal(command_x.build_road(pl, ground(24, 14), ground(23, 14), road, true, true), null, "road to the depot")
	local kind = building_desc_x.get_available_stations(building_desc_x.depot, wt_road, good_desc_x.passenger)[0]
	assert_equal(command_x.build_depot(pl, ground(23, 14), kind), null, "depot")
	local depot = depot_x(23, 14, 0)
	local bus = vehicle_desc_x.get_available_vehicles(wt_road).filter(@(i, vehicle) vehicle.can_be_first()
		&& vehicle.can_be_last() && vehicle.get_power() > 0 && vehicle.get_freight().get_catg_index() == 0)[0]
	depot.append_vehicle(pl, convoy_x(0), bus)
	local convoy = depot.get_convoy_list()[0]
	convoy.change_schedule(pl, schedule_x(wt_road, places.map(@(place) schedule_entry_x(place, 0, 0))))
	depot.start_convoy(pl, convoy)
	foreach (town in towns) town.change_size(1500)

	// without the stand-in for most_waiting
	load_tool("grid_upgrade")
	news.clear()
	local halt = places[0].get_halt()
	assert_equal(halt.get_capacity(good_desc_x.passenger), 25, "room")
	assert_equal(work(pl, ground(13, 13)), null, "empty stop, result")
	assert_equal(stop_kind(15, 15), SMALL, "empty stop, kind")
	// the bus takes no mail, so only passengers wait
	while (halt.get_waiting()[0] <= 25) sleep()
	assert_equal(work(pl, ground(13, 13)), null, "congested stop, result")
	assert_equal(stop_kind(15, 15), MEDIUM, "congested stop, kind")
	assert_equal(shown_news(), "", "news")
}

function start()
{
	// in 1/100 credits: enough for every test
	pl.book_cash(100000000000)
	world.create_player(2, 1)
	company.book_cash(100000000000)
	local road = way_desc_x.get_default_way_desc(wt_road)
	foreach (y in [27, 30]) {
		assert_equal(command_x.build_road(player_x(1), ground(1, y), ground(22, y), road, true, true), null, "road")
	}
	local rail = way_desc_x.get_available_ways(wt_narrowgauge, st_flat)[0]
	assert_equal(command_x.build_way(pl, ground(1, 31), ground(22, 31), rail, true), null, "railway")
	load_tool("grid_upgrade")
	::most_waiting <- function(halt, goods) {
		return halt.id in waiting && waiting[halt.id].category == goods[0].get_catg_index() ? waiting[halt.id].amount : 0
	}
	run_tests([test_upgrade, test_two_stations, test_other_players, test_public_stops, test_lowest, test_money,
		test_refused_stop, test_refund, test_preview, test_removed_station, test_two_levels, test_underground,
		test_many_stations, test_waiting_passengers])
}
