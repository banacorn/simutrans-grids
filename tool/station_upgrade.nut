// The logic of the tool that upgrades the congested stations of a grid block.
// grids.md describes it. tool/grid_upgrade/tool.nut includes this file after shared.nut.

// A good that every pakset has. It stands for all goods but passengers and mail, because the same stops
// take all of those.
const FREIGHT = "None"

// The goods of each category but passengers and mail, by its index. Goods of one category wait at the
// same stops and go to the same next stations. Null until the tool needs them, see freight_goods.
freight_categories <- null

function freight_goods()
{
	if (freight_categories == null) {
		local categories = {}
		foreach (good in good_desc_list_x()) {
			local category = good.get_catg_index()
			// 0 is passengers, and 1 is mail
			if (category < 2) continue
			if (category in categories) categories[category].append(good)
			else categories[category] <- [good]
		}
		// not before all are there, because the player can choose another tool during a pause
		freight_categories = categories
	}
	return freight_categories
}

// The largest amount of one of these goods that waits at the station. All of them are of one
// category. Scripts can only ask for the amount that goes to a given next station, and the
// connections of the station are all of those.
function most_waiting(halt, goods)
{
	local connections = halt.get_connections(goods[0])
	if (connections.len() == 0) return 0
	local most = 0
	foreach (good in goods) {
		local amount = 0
		foreach (next in connections) amount += halt.get_freight_to_halt(good, next)
		if (amount > most) most = amount
	}
	return most
}

// Whether more of some good waits at the station than it has room for. This is when the game
// calls a station overcrowded.
function is_congested(halt)
{
	local good = good_desc_x.passenger
	if (halt.accepts_good(good) && most_waiting(halt, [good]) > halt.get_capacity(good)) return true
	good = good_desc_x.mail
	if (halt.accepts_good(good) && most_waiting(halt, [good]) > halt.get_capacity(good)) return true
	// a station takes all other goods or none of them, and has the same room for each
	local freight = good_desc_x(FREIGHT)
	if (!halt.accepts_good(freight)) return false
	local room = halt.get_capacity(freight)
	foreach (goods in freight_goods()) {
		if (most_waiting(halt, goods) > room) return true
	}
	return false
}

// The lowest and the highest tile that a map can have.
const LOWEST_TILE = -127
const HIGHEST_TILE = 127

// Add the stations of the square that the player can use to halts, by their id.
function collect_stations(player, square, halts)
{
	// This returns only one of the stations, and null if there is none at any height.
	local first = square.get_player_halt(player)
	if (!first) return
	halts[first.id] <- first
	// The list has every station of the square, and those near it.
	local complete = true
	foreach (halt in square.get_halt_list()) {
		if (!(halt.id in halts) && halt.can_use_halt(player)) complete = false
	}
	if (complete) return
	// One of them can be above or below the first one, such as an underground station.
	for (local z = LOWEST_TILE; z <= HIGHEST_TILE; z++) {
		local tile = square.get_tile_at_height(z)
		local halt = tile ? tile.get_halt() : null
		if (halt && halt.can_use_halt(player)) halts[halt.id] <- halt
	}
}

// Whether one of the tiles is in the block at (ox,oy), its outer roads included.
function is_in_block(tiles, ox, oy)
{
	foreach (tile in tiles) {
		local x = tile.x - ox
		local y = tile.y - oy
		if (x >= 0 && x <= GRID_STEP && y >= 0 && y <= GRID_STEP) return true
	}
	return false
}

// The most stations that the game keeps in the list of a tile on some computers (MAX_PLAN_SIZE in
// simplan.h).
const FULL_LIST = 15

// The stations near the block at (ox,oy), by their id. Those with a tile in it that the player can use
// are among them. right and bottom are its last tiles on the map.
function nearby_stations(player, ox, oy, right, bottom)
{
	// The game keeps a list of the stations that reach a tile, at every height. So a station with a tile
	// in a square is in the list of the tile in its middle. Squares of this width cover the block.
	local reach = settings.get_station_coverage()
	local width = 2 * reach + 1
	local halts = {}
	local square = square_x(0, 0)
	for (local y = oy + reach; y - reach <= bottom; y += width) {
		square.y = min(y, bottom)
		for (local x = ox + reach; x - reach <= right; x += width) {
			square.x = min(x, right)
			local list = square.get_halt_list()
			// a full list can leave out stations
			if (list.len() >= FULL_LIST) return scan_stations(player, ox, oy, right, bottom)
			foreach (halt in list) halts[halt.id] <- halt
		}
	}
	return halts
}

// The same from every tile of the block, which takes more operations.
function scan_stations(player, ox, oy, right, bottom)
{
	local halts = {}
	for (local y = oy; y <= bottom; y++) {
		for (local x = ox; x <= right; x++) collect_stations(player, square_x(x, y), halts)
	}
	return halts
}

// The tiles of each congested station that has a tile in the block at (ox,oy) and that the player can
// use, as one list for each station.
function congested_stations(player, ox, oy)
{
	local size = world.get_size()
	local right = min(ox + GRID_STEP, size.x - 1)
	local bottom = min(oy + GRID_STEP, size.y - 1)
	local congested = []
	foreach (halt in nearby_stations(player, ox, oy, right, bottom)) {
		if (!halt.can_use_halt(player)) continue
		local tiles = halt.get_tile_list()
		// first the tiles, because counting the goods of a freight station takes many operations
		if (is_in_block(tiles, ox, oy) && is_congested(halt)) congested.append(tiles)
	}
	return congested
}

// The cheapest stop with a higher capacity that can replace this one now, or null. It takes all that
// this one takes. Of several with the same price, it is the one with the lowest capacity.
function next_kind(desc, underground)
{
	local pax = desc.enables_pax()
	local mail = desc.enables_mail()
	local freight = desc.enables_freight()
	local good = null
	if (pax) good = good_desc_x.passenger
	else if (mail) good = good_desc_x.mail
	else if (freight) good = good_desc_x(FREIGHT)
	if (good == null) return null
	local capacity = desc.get_capacity()
	local terminus = desc.is_terminus()
	local best = null
	local best_cost = 0
	local best_capacity = 0
	// all of these take the good
	foreach (kind in building_desc_x.get_available_stations(building_desc_x.station, desc.get_waytype(), good)) {
		local room = kind.get_capacity()
		if (room <= capacity) continue
		local cost = kind.get_cost()
		if (best != null && (cost > best_cost || (cost == best_cost && room >= best_capacity))) continue
		if (kind.is_terminus() != terminus || (mail && !kind.enables_mail()) || (freight && !kind.enables_freight())
			|| !(underground ? kind.can_be_built_underground() : kind.can_be_built_aboveground())) {
			continue
		}
		best = kind
		best_cost = cost
		best_capacity = room
	}
	return best
}

// How a stop of this kind goes up: the new kind, the price in 1/100 credits, and the capacity and the type
// of way of the old one. Returns null if it cannot go up.
function upgrade_step(desc, underground)
{
	if (desc.get_type() != building_desc_x.station) return null
	local kind = next_kind(desc, underground)
	if (kind == null) return null
	// the game takes off half the price of the old stop
	local price = kind.get_cost() - desc.get_cost() / 2
	return { kind = kind, price = price, capacity = desc.get_capacity(), waytype = desc.get_waytype() }
}

// The stops and platforms of the player on the tiles of a station that go up one step, as
// { tile, kind, price }. Those are the ones with the lowest capacity on each type of way, out of those
// that can go up. So bus stops and platforms do not wait for each other.
function station_upgrades(player, tiles)
{
	local nr = player.nr
	local building_type = mo_building
	// what the tool knows about each kind of stop, by its name, or null if it cannot go up
	local steps = {}
	// the lowest capacity and the upgrades of the stops that have it, by the type of way
	local lowest = {}
	foreach (tile in tiles) {
		local building = tile.find_object(building_type)
		if (building == null || building.get_owner().nr != nr) continue
		local desc = building.get_desc()
		local underground = tile.is_tunnel()
		local key = desc.get_name()
		if (underground) key += " underground"
		if (!(key in steps)) steps[key] <- upgrade_step(desc, underground)
		local step = steps[key]
		if (step == null) continue
		local upgrade = { tile = tile, kind = step.kind, price = step.price }
		local waytype = step.waytype
		if (!(waytype in lowest) || step.capacity < lowest[waytype].capacity) {
			lowest[waytype] <- { capacity = step.capacity, upgrades = [upgrade] }
		}
		else if (step.capacity == lowest[waytype].capacity) lowest[waytype].upgrades.append(upgrade)
	}
	local upgrades = []
	foreach (group in lowest) upgrades.extend(group.upgrades)
	return upgrades
}

// Work out the upgrades of all congested stations in the block at (ox,oy), and what they cost in
// 1/100 credits. Returns null if there are none.
function design_upgrade(player, ox, oy)
{
	local upgrades = []
	foreach (tiles in congested_stations(player, ox, oy)) upgrades.extend(station_upgrades(player, tiles))
	if (upgrades.len() == 0) {
		return null
	}
	local cost = 0
	foreach (upgrade in upgrades) cost += upgrade.price
	return { upgrades = upgrades, cost = cost }
}

// The same, or a message for the news line if the player does not have the money for all of it.
function plan_upgrade(player, ox, oy)
{
	local plan = design_upgrade(player, ox, oy)
	// Player 1 is public, and the game does not limit its money. An upgrade can also pay money back,
	// and then a player in debt can make it.
	if (plan == null || player.nr == 1 || plan.cost <= 0 || plan.cost <= player.get_current_net_wealth()) {
		return plan
	}
	return "Not enough money: the station upgrade costs " + credits_text(plan.cost)
}

// Script operations for the setup, and for each stop.
const UPGRADE_OPS = 100
const UPGRADE_STOP_OPS = 40

// Upgrade the congested stations in the block at (ox,oy).
// Returns null, or a message for the news line.
function click_upgrade(player, ox, oy)
{
	save_operations()
	local plan = plan_in_one_go(@(last) plan_upgrade(player, ox, oy),
		@(plan) get_ops_remaining() >= UPGRADE_OPS + UPGRADE_STOP_OPS * plan.upgrades.len())
	if (typeof plan != "table") {
		return plan
	}
	foreach (upgrade in plan.upgrades) {
		local err = command_x.build_station(player, upgrade.tile, upgrade.kind)
		if (err != null) return err
	}
	return null
}

// Mark the stops and platforms that a click would upgrade, and build nothing.
// Returns a message for the news line about what the click costs, or null if it does nothing.
function preview_upgrade(player, ox, oy)
{
	save_operations()
	local plan = design_upgrade(player, ox, oy)
	if (plan == null) {
		return null
	}
	outline = []
	foreach (upgrade in plan.upgrades) outline.append(upgrade.tile)
	mark_outline()
	// credits_text writes no negative amounts
	return "Station upgrade: " + (plan.cost < 0 ? "pays back about " + credits_text(-plan.cost)
		: "about " + credits_text(plan.cost))
}

// The game calls this all the time while the tool is selected. This sorts the goods before the first
// click needs them. It replaces the function of shared.nut.
function step()
{
	restore_outline()
	freight_goods()
}

// The game calls this for a click on the tile at pos. There is no second click, see is_valid_pos.
// With Ctrl, or Command on a Mac, it only shows a preview.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = block_start(pos.x)
	local oy = block_start(pos.y)
	outline = null
	local text
	try {
		text = keys & ctrl_pressed ? preview_upgrade(player, ox, oy) : click_upgrade(player, ox, oy)
	}
	catch (error) {
		// The game goes on while it pauses the script, so a station that the tool read before can be
		// gone by now. Without this, the game would open a window with the error.
		print("station upgrade: " + error)
		text = "Something changed during the click. Click again"
	}
	show_refusal(player, text, ox, oy)
	return null
}
