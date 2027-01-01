// The helpers that all the grid tools share: the size of a block, what is in the way, prices, script
// operations, and the preview and news. Each tool.nut includes this file first. grids.md describes the grid.

// Neighbouring blocks share their outer road, so blocks repeat every 12 tiles.
const GRID_STEP = 12

// The first tile, on one axis, of the block that holds the tile at v.
function block_start(v)
{
	return v / GRID_STEP * GRID_STEP
}

// Whether the block at (ox,oy) is on the map as a whole. ox and oy are not negative.
function is_block_on_map(ox, oy)
{
	return square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()
}

// The two rows of platforms of a train station run from 2 to 10, on these columns. Turned,
// x and y are swapped.
station_platform_columns <- [4, 8]

// The game refuses to set a tile's slope if the tile then differs by more levels
// than this from a tile to the north, east, south or west.
const MAX_CLIFF = 4

// More levels than any two tiles of a map are apart.
const NO_LIMIT = 1000

// The tiles of a block and of the ring of tiles around it, in one row.
const ROW = 15

// The key of a tile of the block, or of the ring of tiles around it.
function tile_key(x, y)
{
	return (y + 1) * ROW + x + 1
}

// The steps from the key of a tile to the tiles around it, first those that share a side.
neighbour_keys <- [-ROW, -1, 1, ROW, -ROW - 1, -ROW + 1, ROW - 1, ROW + 1]

// The middles of the quarters of a block. A quarter is the 5x5 tiles around its middle.
// The tiles between the quarters belong to none of them. The middles are the best places for
// stops. They are roads in a block of either direction and beside a train station, and no other
// block has them.
QUARTERS <- [[3, 3], [9, 3], [3, 9], [9, 9]]

// The highest corner of each slope, in levels above the tile. The slope holds the height of
// each corner as a digit in base 3.
slope_tops <- array(81, 0)
for (local s = 1; s < 81; s++) {
	slope_tops[s] = s % 3 == 2 || s / 3 % 3 == 2 || s / 9 % 3 == 2 || s / 27 == 2 ? 2 : 1
}

// The objects that can be on a road tile without being in the way: always if true,
// and only where no stop goes if false. The tool that removes the temporary stops would
// remove a sign first. Everything that is not listed is in the way, so that nothing can
// be forgotten.
harmless_objects <- {
	[mo_tree] = true,
	[mo_groundobj] = true,
	[mo_moving_object] = true,
	[mo_pedestrian] = true,
	[mo_city_car] = true,
	[mo_car] = true,
	[mo_cloud] = true,
	[mo_pointer] = true,
	[mo_roadsign] = false,
	[mo_signal] = false,
	[mo_wayobj] = false
}

// Whether an object of this type is always harmless, also where a stop goes.
function is_harmless(type)
{
	return type in harmless_objects && harmless_objects[type]
}

// The name of the border posts of pak192.comic, which the game treats as a kind of track.
const POSTS_NAME = "posts"

// Whether the tile has border posts of the player.
function has_own_posts(player, tile)
{
	local way = tile.get_way(wt_rail)
	if (way == null || way.get_desc().get_name() != POSTS_NAME) {
		return false
	}
	local owner = way.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr
}

// What else can be on a tile with border posts, besides the harmless objects, because the way
// remover of the game takes the posts and leaves it. An aircraft is there while it flies over.
kept_over_posts <- {
	[mo_way] = true,
	[mo_powerline] = true,
	[mo_pillar] = true,
	[mo_airplane] = true
}

// Whether the tile has border posts of the player with nothing built on them. The way remover
// of the game would also take a station, a signal or an overhead wire. It leaves a marker, but
// it refuses a tile with a marker of another player.
function has_loose_posts(player, tile)
{
	if (!has_own_posts(player, tile)) {
		return false
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type == mo_label) {
			// Player 1 is the public player, who may remove everything.
			if (player.nr != 1 && object.get_owner().nr != player.nr) return false
		}
		else if (!(type in kept_over_posts) && !is_harmless(type)) return false
	}
	return true
}

// Whether the tile can get posts. A marker is not in their way, and a city would remove it.
// Whatever else is on a tile stays, and keeps the city from building there too, or is the
// city's already.
function is_free(tile)
{
	if (tile.is_water()) {
		return false
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type != mo_label && !is_harmless(type)) return false
	}
	return true
}

// Whether the tile (x,y) is at the edge of the map. The game does not reshape it, and no city
// builds there.
function is_map_edge(x, y)
{
	local size = world.get_size()
	return x == 0 || y == 0 || x == size.x - 1 || y == size.y - 1
}

// What something on a road tile keeps the game from building there.
const NO_STOP = 1
const NO_ROAD = 2

// Look for something in the way on a road tile of the block. kind is its entry in
// grid_kinds, and gets_stop says whether a stop goes there too. Returns NO_ROAD, NO_STOP
// if only a stop cannot be built, or 0.
function find_obstacle(player, tile, kind, gets_stop = false)
{
	local along = kind.vertical ? dir.northsouth : dir.eastwest
	local dirs = tile.get_way_dirs(wt_road)
	// A stop cannot be built on a junction.
	local found = gets_stop && (dirs & ~along) != 0 ? NO_STOP : 0
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (type in harmless_objects) {
			if (gets_stop && !harmless_objects[type]) found = NO_STOP
			continue
		}
		if (type == mo_way && object.get_waytype() == wt_road) {
			// A stop cannot be built on another company's road. Player 1 is the
			// public player.
			local owner = object.get_owner()
			if (gets_stop && owner.is_valid() && owner.nr != player.nr && owner.nr != 1) {
				found = NO_STOP
			}
			continue
		}
		// another way, if the road already crosses it
		if ((type == mo_way || type == mo_crossing) && !kind.junction && dirs == along
			&& tile.find_object(mo_crossing) != null) {
			if (gets_stop) found = NO_STOP
			continue
		}
		// the player's own stop, if the road already goes straight through it
		if (type == mo_building && !kind.junction && dirs == along && tile.get_halt() != null
			&& object.get_owner().nr == player.nr) {
			if (gets_stop) found = NO_STOP
			continue
		}
		return NO_ROAD
	}
	return found
}

// The reason for a block that cannot be built if the news line shows none. The game also
// gives this one if it refuses something without a reason.
const SILENT = ""

// Both square queries use only x and y. Share those coordinates with the
// object iterator, setting z to the ground height before iterating.
class road_square_x extends tile_object_list_x {
	get_ground_tile = square_x.get_ground_tile
	get_tile_at_height = square_x.get_tile_at_height
}

// Put the slope changes that give the tiles these shapes in an order that the game
// accepts, without making them. shapes holds { key, z, slope }. Every tile goes as
// far as its neighbours allow, and then waits for them. zs and slopes are updated to
// the result.
// Appends { key, slope, z, dz, count } to changes: set this slope count times, first
// at the height z and then dz further each time.
// Returns how often a slope is set, or null if the land is too steep.
function order_changes(zs, slopes, shapes, changes)
{
	local total = 0
	local east = 1
	local south = ROW
	local cliff = MAX_CLIFF
	local flat = slope.flat
	while (shapes.len() > 0) {
		local unfinished = []
		local before = total
		foreach (shape in shapes) {
			local key = shape.key
			local goal = shape.z
			// A tile at the edge of the map never changes, so there are always four
			// neighbours. "least" and "most" are what they allow.
			local lowest = zs[key - south]
			local highest = lowest
			local z = zs[key - east]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + east]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			z = zs[key + south]
			if (z < lowest) lowest = z
			else if (z > highest) highest = z
			local least = highest - cliff
			local most = lowest + cliff

			z = zs[key]
			// A tilt or flattening at the current height needs just one command.
			if (z == goal) {
				local top = shape.slope == flat ? z : z + 1
				if (top < least || top > most) {
					unfinished.append(shape)
					continue
				}
				shape.dz <- 0
				shape.count <- 1
				changes.append(shape)
				slopes[key] = shape.slope
				total++
				continue
			}
			local tile_slope = slopes[key]
			if (z > goal) {
				// a sloped tile first becomes flat at its own height
				local to = goal < least ? least : goal
				if (tile_slope != flat && z >= least && z <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = 0, count = 1 })
					slopes[key] = tile_slope = flat
					total++
				}
				if (tile_slope == flat && z > to && z - 1 <= most) {
					changes.append({ key = key, slope = slope.all_down_slope, z = z, dz = -1, count = z - to })
					total += z - to
					zs[key] = z = to
				}
			}
			else {
				local to = goal > most ? most : goal
				if (z < to && z + 1 >= least) {
					changes.append({ key = key, slope = slope.all_up_slope, z = z, dz = 1, count = to - z })
					total += to - z
					slopes[key] = tile_slope = flat
					zs[key] = z = to
				}
			}
			local goal_slope = shape.slope
			if (z == goal && tile_slope != goal_slope) {
				local top = goal_slope == flat ? z : z + 1
				if (top >= least && top <= most) {
					changes.append({ key = key, slope = goal_slope, z = z, dz = 0, count = 1 })
					slopes[key] = tile_slope = goal_slope
					total++
				}
			}
			if (z != goal || tile_slope != goal_slope) {
				unfinished.append(shape)
			}
		}
		if (total == before) {
			return null
		}
		shapes = unfinished
	}
	return total
}

// Make the changes that order_changes listed.
// Returns null, or an error message.
function change_land(player, ox, oy, changes)
{
	local pos = coord3d(0, 0, 0)
	local set_slope = command_x.set_slope
	// the tile with the key 0, and local copies, because this runs for every change
	local left = ox - 1
	local top = oy - 1
	local row = ROW
	foreach (change in changes) {
		local key = change.key
		pos.x = left + key % row
		pos.y = top + key / row
		pos.z = change.z
		local remaining = change.count
		while (true) {
			local err = set_slope(player, pos, change.slope)
			if (err != null) {
				return err
			}
			if (--remaining == 0) break
			pos.z += change.dz
		}
	}
	return null
}

// The way preferred, if the game can build it on the ground now, or else the slowest one that it
// can build there. preferred can be null. Returns null if there is none.
function pick_way(waytype, preferred)
{
	local slowest = null
	foreach (way in way_desc_x.get_available_ways(waytype, st_flat)) {
		if (preferred != null && way.get_name() == preferred.get_name()) {
			return preferred
		}
		if (slowest == null || way.get_topspeed() < slowest.get_topspeed()) {
			slowest = way
		}
	}
	return slowest
}

// Whether the building stands on a single tile.
function is_one_tile(desc)
{
	local size = desc.get_size(0)
	return size.x == 1 && size.y == 1
}

// The cheapest of these buildings for which fits(building) holds, and of the building best, if it is
// not null. Of several that cost the same, it is the first one. Returns null if there is none.
function cheapest_building(descs, fits, best = null)
{
	foreach (desc in descs) {
		if (fits(desc) && (best == null || desc.get_cost() < best.get_cost())) best = desc
	}
	return best
}

// What laying this road on the tile with this key costs, as the game charges it, in
// 1/100 credits. current holds the road on each tile, and is updated. keep_faster says
// whether a faster road stays.
function lay_cost(current, key, road, keep_faster)
{
	if (!(key in current)) {
		current[key] <- road
		return road.get_cost()
	}
	local old = current[key]
	if (old.get_name() == road.get_name() || (keep_faster && old.get_topspeed() > road.get_topspeed())) {
		return 0
	}
	current[key] = road
	// replacing a road costs the price of the dearer one
	return max(old.get_cost(), road.get_cost())
}

// The price of the dearest stone in the pakset, in 1/100 credits.
const STONE_COST = 100000

// The price of removing an object of this type, in 1/100 credits: 0 if it is no tree or stone.
function clearing_price(type)
{
	if (type == mo_tree) return tree_desc_x.get_price()
	return type == mo_groundobj || type == mo_moving_object ? STONE_COST : 0
}

// The price of removing the trees and stones on the tile, in 1/100 credits.
function clearing_cost(tile)
{
	local cost = 0
	foreach (object in tile.get_objects()) cost += clearing_price(object.get_type())
	return cost
}

// The price of removing a stop, in 1/100 credits, which scripts cannot read. It is
// cost_multiply_remove_haus in the pakset's simuconf.tab.
const REMOVE_STOP_COST = 100000

// The price of removing the border posts from the tiles, in 1/100 credits. The game takes as
// much for that as for laying them.
function posts_price(tiles)
{
	local price = 0
	foreach (tile in tiles) {
		price += tile.get_way(wt_rail).get_desc().get_cost()
	}
	return price
}

// Take the border posts off the tiles. If the game refuses a tile, stop there and return its reason,
// or with go_on, go on with the other tiles. Returns null otherwise.
function remove_posts(player, tiles, go_on = false)
{
	local remover = command_x(tool_remove_way)
	local waytype = "" + wt_rail
	foreach (tile in tiles) {
		local err = remover.work(player, tile, tile, waytype)
		if (err && !go_on) return err
	}
	return null
}

// An amount in 1/100 credits as text, such as "1,480,000 credits".
function credits_text(amount)
{
	local digits = "" + (amount + 50) / 100
	local text = ""
	while (digits.len() > 3) {
		text = "," + digits.slice(-3) + text
		digits = digits.slice(0, -3)
	}
	return digits + text + " credits"
}

// The game pauses a script that has no operations left. When it continues a script
// that has fewer than FULL_OPS, it adds 10000.
const FULL_OPS = 40000

// Allow for each call to set_slope, and each tile whose border posts go.
const CHANGE_OPS = 35
const POST_OPS = 12

// Wait until at least FULL_OPS are saved up. While a tool is selected, the game
// saves them up between two clicks, so this rarely has to wait.
function save_operations()
{
	while (get_ops_remaining() < FULL_OPS) {
		sleep()
	}
}

// Save up almost 50000 operations, the most that the game gives.
function wait_for_operations()
{
	save_operations()
	// go just below the limit, to get 10000 more
	while (get_ops_remaining() >= FULL_OPS) {
	}
	sleep()
}

// All operations that the script has got so far. This changes only when the game
// pauses the script and adds some.
function received_operations()
{
	return get_ops_total() + get_ops_remaining()
}

// Plan a click so that it can be built without a pause after the planning.
// make_plan(last) returns the plan, a table, or anything else if the click builds nothing. last is
// what it returned before a pause, or null. has_operations_for(plan) says whether enough operations
// are left to build the plan.
// Returns what make_plan returned last. Build it at once.
function plan_in_one_go(make_plan, has_operations_for)
{
	local plan = null
	local waited = false
	while (true) {
		// Nothing can change on the map while the script is not paused. So the plan
		// is good if there was no pause since here.
		local received = received_operations()
		plan = make_plan(plan)
		// Look for a pause last: one could come before has_operations_for, but not after
		// it, because then enough operations are left.
		// After waiting once, build in any case: the game then pauses the script while it builds.
		if (((typeof plan != "table" || has_operations_for(plan)) && received_operations() == received) || waited) {
			return plan
		}
		// Plan again with as many operations as possible.
		wait_for_operations()
		waited = true
	}
}

// The tiles that the last preview marked, or null.
outline <- null

// Whether the game may have removed the markers of the outline.
outline_lost <- false

// Put a marker on the tiles of the last preview. Only tools with
// type=two_click have mark_tile. The game removes the markers at the next click, or when
// the player chooses another tool.
function mark_outline()
{
	foreach (tile in outline) {
		mark_tile(tile)
	}
}

// The game calls this when the player chooses the tool, after a click for which the
// script was paused, and also when the player chooses another tool. It has just removed
// all markers. Do not mark anything here: after another tool was chosen, it would stay.
function init(player)
{
	outline_lost = true
	return true
}

// Put the markers of the last preview back if the game has removed them.
function restore_outline()
{
	if (outline_lost) {
		outline_lost = false
		if (outline != null) {
			mark_outline()
		}
	}
}

// The game calls this all the time while the tool is selected.
function step()
{
	restore_outline()
}

// The game asks this for every click. 1 means that one click is enough.
function is_valid_pos(player, pos, start)
{
	return 1
}

// Show a text in the news line at the bottom of the screen. The game also puts it in
// the list of messages, with the place.
function show_news(player, text, pos)
{
	gui.add_message_at(player, text, pos)
}

// Show in the news line why the block at (ox,oy) cannot be built, or nothing if the text
// is null or SILENT. A tool never returns the text to the game, which would open a window
// with it. The news has a place: the middle of the block, or the nearest tile to it on the map.
function show_refusal(player, text, ox, oy)
{
	if (text != null && text != SILENT) {
		local size = world.get_size()
		local x = min(ox + GRID_STEP / 2, size.x - 1)
		local y = min(oy + GRID_STEP / 2, size.y - 1)
		show_news(player, text, square_x(x, y).get_ground_tile())
	}
}

// The most stations that the game keeps in the list of a tile on some computers (MAX_PLAN_SIZE in
// simplan.h).
const FULL_LIST = 15

// The stations near the tiles from (left,top) to (right,bottom), by their id. All those with a tile there
// are among them. right and bottom are on the map. Returns null if the lists can leave out stations.
function nearby_stations(left, top, right, bottom)
{
	// The game keeps a list of the stations that reach a tile, at every height. So a station with a tile
	// in a square is in the list of the tile in its middle. Squares of this width cover the area.
	local reach = settings.get_station_coverage()
	local width = 2 * reach + 1
	local halts = {}
	local square = square_x(0, 0)
	for (local y = top + reach; y - reach <= bottom; y += width) {
		square.y = y < bottom ? y : bottom
		for (local x = left + reach; x - reach <= right; x += width) {
			square.x = x < right ? x : right
			local list = square.get_halt_list()
			if (list.len() >= FULL_LIST) return null
			foreach (halt in list) halts[halt.id] <- halt
		}
	}
	return halts
}
