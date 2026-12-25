// Puts border posts around the grid of a city, so that the city cannot grow out of it.
// grids.md describes it. tool/grid_posts/tool.nut includes this file after grid_block.nut.

// The places for the stops of a block, in block coordinates. They are roads in a block of
// either direction and beside a train station, and no other block has them.
block_marks <- [[3, 3], [9, 3], [3, 9], [9, 9]]

// A city looks for a place for an attraction or a monument up to half the width and height
// of its limits, and 10 tiles more, from its town hall (check_bau_spezial, simcity.cc). Its
// limits are 2 tiles wider on each side than its houses, which stay inside the outer roads.
const CITY_SEARCH = 10
// The largest attraction is 4x4 tiles. It starts inside that distance, and touches a road
// up to 4 tiles farther out.
const LARGEST_ATTRACTION = 4

// The key of a tile of the map, or of a block by its place in the grid.
const KEY_STEP = 100000
function map_key(x, y)
{
	return y * KEY_STEP + x
}

// Whether the block at (ox,oy) has its roads. One other road through it passes at most 2 of
// its 4 marks, and something in the way of the grid can take one.
function is_grid_block(ox, oy)
{
	if (ox < 0 || oy < 0 || !square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return false
	}
	local count = 0
	foreach (mark in block_marks) {
		if (square_x(ox + mark[0], oy + mark[1]).get_ground_tile().has_way(wt_road)) count++
	}
	return count >= 3
}

// The grid of the block at (ox,oy): all blocks that are joined to it side by side.
// Returns a table, or null if that block has no roads:
//   blocks                    { x, y } of the tile (0,0) of each block, by the map_key of its place in the grid
//   left, top, right, bottom  the outer roads farthest out
function find_grid(ox, oy)
{
	if (!is_grid_block(ox, oy)) {
		return null
	}
	local grid = { blocks = {}, left = ox, top = oy, right = ox + GRID_STEP, bottom = oy + GRID_STEP }
	local add = function(x, y) {
		grid.blocks[map_key(x / GRID_STEP, y / GRID_STEP)] <- { x = x, y = y }
	}
	add(ox, oy)
	local list = [{ x = ox, y = oy }]
	for (local i = 0; i < list.len(); i++) {
		local block = list[i]
		grid.left = min(grid.left, block.x)
		grid.top = min(grid.top, block.y)
		grid.right = max(grid.right, block.x + GRID_STEP)
		grid.bottom = max(grid.bottom, block.y + GRID_STEP)
		foreach (side in [[0, -1], [1, 0], [0, 1], [-1, 0]]) {
			local x = block.x + side[0] * GRID_STEP
			local y = block.y + side[1] * GRID_STEP
			if (x < 0 || y < 0 || map_key(x / GRID_STEP, y / GRID_STEP) in grid.blocks) {
				continue
			}
			if (is_grid_block(x, y)) {
				add(x, y)
				list.append({ x = x, y = y })
			}
		}
	}
	return grid
}

// Whether the tile (x,y) is in a block of the grid. Blocks share their outer roads, so a
// tile can be in up to 4 blocks.
function grid_has(grid, x, y)
{
	local bx = x / GRID_STEP
	local by = y / GRID_STEP
	local blocks = grid.blocks
	if (map_key(bx, by) in blocks) return true
	local on_x = x % GRID_STEP == 0 && bx > 0
	local on_y = y % GRID_STEP == 0 && by > 0
	return (on_x && map_key(bx - 1, by) in blocks) || (on_y && map_key(bx, by - 1) in blocks)
		|| (on_x && on_y && map_key(bx - 1, by - 1) in blocks)
}

// The first of the places for the stops of the block at (ox,oy) that has a road, as { x, y }.
// The block has its roads.
function block_road(ox, oy)
{
	foreach (mark in block_marks) {
		local x = ox + mark[0]
		local y = oy + mark[1]
		if (square_x(x, y).get_ground_tile().has_way(wt_road)) return { x = x, y = y }
	}
}

// The limits of the city, as { left, top, right, bottom }. The game gives two opposite corners.
// After a rotation of the map, the first one can be the larger one on either axis.
function city_limits(city)
{
	local a = city.get_pos_nw()
	local b = city.get_pos_se()
	return { left = min(a.x, b.x), top = min(a.y, b.y), right = max(a.x, b.x), bottom = max(a.y, b.y) }
}

// The cities whose town hall is in the grid, as own, and the city_limits of all others, as
// others.
function find_cities(grid)
{
	local cities = { own = [], others = [] }
	foreach (city in city_list_x()) {
		if (grid_has(grid, city.x, city.y)) {
			cities.own.append(city)
		}
		else {
			cities.others.append(city_limits(city))
		}
	}
	return cities
}

// Whether the tile (x,y), which is not in the grid of the click, is inside the limits of
// another city or in another grid. others is that of find_cities, and known keeps for each
// block whether it is in a grid, by the map_key of its place.
function is_foreign(others, known, x, y)
{
	foreach (limits in others) {
		if (x >= limits.left && x <= limits.right && y >= limits.top && y <= limits.bottom) return true
	}
	local bx = x / GRID_STEP
	local by = y / GRID_STEP
	// a tile on an outer road is in the blocks on both sides of it
	for (local j = y % GRID_STEP == 0 ? by - 1 : by; j <= by; j++) {
		for (local i = x % GRID_STEP == 0 ? bx - 1 : bx; i <= bx; i++) {
			local key = map_key(i, j)
			if (!(key in known)) known[key] <- is_grid_block(i * GRID_STEP, j * GRID_STEP)
			if (known[key]) return true
		}
	}
	return false
}

// The border posts of pak192.comic, which the game treats as a kind of track that nothing
// drives on. Returns a message if there are none.
function choose_posts()
{
	foreach (way in way_desc_x.get_available_ways(wt_rail, 255)) {
		if (way.get_name() == POSTS_NAME) return way
	}
	return "No border posts can be built now"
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
		if (type != mo_label && (!(type in harmless_objects) || !harmless_objects[type])) return false
	}
	return true
}

// The four neighbours of a tile, as [x, y, direction].
post_sides <- [[0, -1, dir.north], [1, 0, dir.east], [0, 1, dir.south], [-1, 0, dir.west]]

// The height of the edge of a tile on its side d, one of the four directions. land has the
// height z and the slope of the tile. Returns null if posts cannot leave the tile there: it
// has to be flat, or slope straight towards d or away from it.
function edge_height(land, d)
{
	local s = land.slope
	local up = dir.to_slope(d)
	local down = dir.to_slope(dir.backward(d))
	// a ramp of two levels has twice the slope of a ramp of one level
	if (s == slope.flat || s == down || s == 2 * down) {
		return land.z
	}
	if (s == 2 * up) {
		return land.z + 2
	}
	return s == up ? land.z + 1 : null
}

// Whether the game can lay posts from the tile a to the tile b beside it, on its side d.
function can_join(a, b, d)
{
	local height = edge_height(a, d)
	return height != null && height == edge_height(b, dir.backward(d))
}

// The neighbour of a tile on one of the post_sides, as { x, y, z, slope }, if posts can join it:
// a free tile of the plan, with its planned land, or a tile with posts of the player. Otherwise
// null.
function post_neighbour(player, plan, spot, side)
{
	local x = spot.x + side[0]
	local y = spot.y + side[1]
	local key = map_key(x, y)
	if (key in plan.free) {
		return plan.free[key]
	}
	local square = square_x(x, y)
	if (x < 0 || y < 0 || !square.is_valid()) {
		return null
	}
	local tile = square.get_ground_tile()
	return has_own_posts(player, tile) ? { x = x, y = y, z = tile.z, slope = tile.get_slope() } : null
}

// Whether the tile can be joined to one of its neighbours as planned.
function is_joined(player, plan, spot)
{
	foreach (side in post_sides) {
		local other = post_neighbour(player, plan, spot, side)
		if (other != null && can_join(spot, other, side[2])) return true
	}
	return false
}

// Whether the tile (x,y) is at the edge of the map. The game does not reshape it, and no city
// builds there.
function is_map_edge(x, y)
{
	local size = world.get_size()
	return x == 0 || y == 0 || x == size.x - 1 || y == size.y - 1
}

// Whether a flat tile at (x,y), which is not at the edge of the map, would become water at the
// height z.
function would_flood(x, y, z)
{
	for (local dy = -1; dy <= 1; dy++) {
		for (local dx = -1; dx <= 1; dx++) {
			local tile = square_x(x + dx, y + dy).get_ground_tile()
			if (tile.is_water() && tile.z >= z) return true
		}
	}
	return false
}

// The least and the most height that the top of the tile (x,y) can have, as [least, most]: the
// game allows at most MAX_CLIFF levels to each of the four neighbours. These count with their
// planned land. The tile is not at the edge of the map.
function height_limits(plan, x, y)
{
	local lowest = NO_LIMIT
	local highest = -NO_LIMIT
	foreach (side in post_sides) {
		local key = map_key(x + side[0], y + side[1])
		local z = key in plan.free ? plan.free[key].z : square_x(x + side[0], y + side[1]).get_ground_tile().z
		lowest = min(lowest, z)
		highest = max(highest, z)
	}
	return [highest - MAX_CLIFF, lowest + MAX_CLIFF]
}

// The least room between the corners of a tile with the slope high and those of a tile with the slope
// low below it, in levels more than the room between the two tiles. A slope holds the height of each
// corner as a digit in base 3.
function least_gap(high, low)
{
	local gap = NO_LIMIT
	foreach (digit in [1, 3, 9, 27]) {
		gap = min(gap, high / digit % 3 - low / digit % 3)
	}
	return gap
}

// Whether the ground can have the height z and the slope s with the ways above and below it, such as
// an elevated one or a tunnel. This is the check that the game makes for each call of set_slope.
function has_clearance(spot, z, s)
{
	local square = square_x(spot.x, spot.y)
	local clearance = settings.get_way_height_clearance()
	// the tile at a height, without the ground itself
	local other_at = @(height) height != spot.tile.z ? square.get_tile_at_height(height) : null
	if (other_at(z)) {
		return false
	}
	for (local i = 1; i <= 2; i++) {
		local other = other_at(z + i)
		if (other) {
			if (i + least_gap(other.get_slope(), s) < clearance) return false
			break
		}
	}
	for (local i = 1; i <= clearance + 1; i++) {
		local other = other_at(z - i)
		if (other) {
			return i + least_gap(s, other.get_slope()) >= clearance
		}
	}
	return true
}

// The change that gives the tile the height z and the slope s: { spot, calls, land }. calls has the
// slope for each call of set_slope, and land is what the tile is like afterwards. A ramp cannot be
// lower than the tile is now. A higher one needs the tile to be raised first. limits are those of
// height_limits.
// Returns null if one of the calls breaks the limits or comes too close to another way, or if the
// tile would become water.
function make_change(spot, z, s, limits)
{
	// a ramp counts as one level higher
	local fits = function(z, s) {
		local top = s != slope.flat ? z + 1 : z
		return top >= limits[0] && top <= limits[1] && has_clearance(spot, z, s)
	}
	local change = { spot = spot, calls = [], land = { z = z, slope = s } }
	for (local top = spot.z + 1; top <= z; top++) {
		if (!fits(top, slope.flat)) return null
		change.calls.append(slope.all_up_slope)
	}
	if (s != slope.flat) {
		change.calls.append(s)
		return fits(z, s) ? change : null
	}
	if (z > spot.z) {
		return change
	}
	// the first call makes a sloped tile flat at its own height
	for (local top = spot.slope != slope.flat ? spot.z : spot.z - 1; top >= z; top--) {
		if (!fits(top, slope.flat)) return null
		change.calls.append(slope.all_down_slope)
	}
	return would_flood(spot.x, spot.y, z) ? null : change
}

// The change that makes the tile fit one of its neighbours with the fewest calls of set_slope,
// or null if there is none.
function find_change(player, plan, spot)
{
	local limits = height_limits(plan, spot.x, spot.y)
	local best = null
	foreach (side in post_sides) {
		local other = post_neighbour(player, plan, spot, side)
		local height = other != null ? edge_height(other, dir.backward(side[2])) : null
		if (height == null) {
			continue
		}
		local shapes = [{ z = height, slope = slope.flat }]
		// A ramp that climbs one or two levels to the neighbour, or one level away from it. A tile
		// more than two levels lower is raised first, which takes one call less than raising it
		// all the way.
		if (height == spot.z + 1) shapes.insert(0, { z = spot.z, slope = dir.to_slope(side[2]) })
		if (height >= spot.z + 2) shapes.append({ z = height - 2, slope = 2 * dir.to_slope(side[2]) })
		if (height == spot.z) shapes.append({ z = spot.z, slope = dir.to_slope(dir.backward(side[2])) })
		foreach (shape in shapes) {
			local change = make_change(spot, shape.z, shape.slope, limits)
			if (change != null && (best == null || change.calls.len() < best.calls.len())) best = change
		}
	}
	return best
}

// The change that makes a sloped tile flat, at its own height or one level higher, so that a
// free neighbour can join it. Returns null if there is none.
function find_start(plan, spot)
{
	if (spot.slope == slope.flat) {
		return null
	}
	foreach (side in post_sides) {
		local x = spot.x + side[0]
		local y = spot.y + side[1]
		if (map_key(x, y) in plan.free && !is_map_edge(x, y)) {
			local limits = height_limits(plan, spot.x, spot.y)
			local change = make_change(spot, spot.z, slope.flat, limits)
			return change != null ? change : make_change(spot, spot.z + 1, slope.flat, limits)
		}
	}
	return null
}

// Plan new land for the free tiles that cannot be joined to any neighbour. This fills
// plan.changes, and gives these tiles their planned land. A tile without a usable neighbour
// can get one when that tile changes. If no tile has one, such as in a run of tiles that all
// slope across the line of posts, one of them becomes flat for the others.
// The game does not reshape a tile with a marker of another player, so such a tile keeps its
// land. Its neighbours can still change to fit it.
function plan_changes(player, plan)
{
	local open = []
	foreach (spot in plan.free) {
		if (!is_map_edge(spot.x, spot.y) && !has_foreign_marker(player, spot.tile) && !is_joined(player, plan, spot)) {
			open.append(spot)
		}
	}
	local apply = function(change) {
		local spot = change.spot
		change.before <- { z = spot.z, slope = spot.slope }
		spot.z = change.land.z
		spot.slope = change.land.slope
		plan.changes.append(change)
	}
	local progress = true
	while (progress) {
		progress = false
		local rest = []
		foreach (spot in open) {
			// the change of another tile can have joined it
			if (is_joined(player, plan, spot)) {
				continue
			}
			local change = find_change(player, plan, spot)
			if (change == null) {
				rest.append(spot)
				continue
			}
			apply(change)
			progress = true
		}
		open = rest
		if (progress) {
			continue
		}
		foreach (spot in open) {
			local change = find_start(plan, spot)
			if (change != null) {
				apply(change)
				progress = true
				break
			}
		}
	}
	// Take back the changes of tiles that still get no posts.
	for (local i = plan.changes.len() - 1; i >= 0; i--) {
		local change = plan.changes[i]
		if (!is_joined(player, plan, change.spot)) {
			change.spot.z = change.before.z
			change.spot.slope = change.before.slope
			plan.changes.remove(i)
		}
	}
}

// Add the tile (x,y) to the table free, by its map_key, if it is on the map and can get posts:
// { x, y, tile, z, slope }. z and slope are the land as planned.
function add_free_tile(free, x, y)
{
	local key = map_key(x, y)
	if (key in free || x < 0 || y < 0) {
		return
	}
	local square = square_x(x, y)
	if (!square.is_valid()) {
		return
	}
	local tile = square.get_ground_tile()
	if (is_free(tile)) free[key] <- { x = x, y = y, tile = tile, z = tile.z, slope = tile.get_slope() }
}

// Work out how to put posts on the tiles of free, which add_free_tile added, without changing the
// map. road is a tile { x, y } with a road, for can_pay. Returns a table:
//   posts    the kind of posts
//   free     the tiles that need posts and have none, by map_key
//   changes  the changes of the land, see find_change
//   pairs    the pairs of tiles to join, see find_pairs
//   joined   the tiles of free that are in a pair, by map_key
//   open     the number of the other tiles of free, without those at the edge of the map
//   road     the tile road
function finish_plan(player, posts, free, road)
{
	local plan = { posts = posts, free = free, changes = [], pairs = [], joined = {}, open = 0, road = road }
	local count_open = function() {
		local count = 0
		foreach (key, spot in free) {
			if (!(key in plan.joined) && !is_map_edge(spot.x, spot.y)) count++
		}
		return count
	}
	find_pairs(player, plan)
	plan.open = count_open()
	// Most tiles can be joined as they are, and planning the land takes many operations.
	if (plan.open > 0) {
		plan_changes(player, plan)
		if (plan.changes.len() > 0) {
			plan.pairs = []
			plan.joined = {}
			find_pairs(player, plan)
			plan.open = count_open()
		}
	}
	return plan
}

// Work out where the grid of the block of the tile at pos needs posts, without changing the map.
// Returns a message, or the table of finish_plan.
function plan_posts(player, pos)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return SILENT
	}
	local grid = find_grid(ox, oy)
	if (grid == null) {
		return "Click a block of a city's grid"
	}
	local cities = find_cities(grid)
	if (cities.own.len() == 0) {
		return "There is no town hall in this grid"
	}
	local posts = choose_posts()
	if (typeof posts == "string") {
		return posts
	}
	local free = {}
	local add = function(x, y) {
		if (!grid_has(grid, x, y)) add_free_tile(free, x, y)
	}
	// the ring around each block, without the tiles in other blocks
	foreach (block in grid.blocks) {
		for (local i = -1; i <= GRID_STEP + 1; i++) {
			add(block.x + i, block.y - 1)
			add(block.x + i, block.y + GRID_STEP + 1)
			add(block.x - 1, block.y + i)
			add(block.x + GRID_STEP + 1, block.y + i)
		}
	}
	// Both sides of every road that a city of the grid can reach. A road at a corner of an
	// attraction is enough for it, so the tiles at the corners get posts too. Posts beside the
	// streets of another city would keep that one from growing.
	local reach = (grid.right - grid.left + grid.bottom - grid.top + 6) / 2 + CITY_SEARCH + LARGEST_ATTRACTION
	local size = world.get_size()
	// Moving this costs fewer operations than making a new one for every tile.
	local square = square_x(0, 0)
	local known = {}
	foreach (city in cities.own) {
		local first = max(city.x - reach, 0)
		local last = min(city.x + reach, size.x - 1)
		local bottom = min(city.y + reach, size.y - 1)
		for (local y = max(city.y - reach, 0); y <= bottom; y++) {
			square.y = y
			for (local x = first; x <= last; x++) {
				square.x = x
				if (!square.get_ground_tile().has_way(wt_road) || grid_has(grid, x, y)
					|| is_foreign(cities.others, known, x, y)) {
					continue
				}
				for (local dy = -1; dy <= 1; dy++) {
					for (local dx = -1; dx <= 1; dx++) {
						if (!is_foreign(cities.others, known, x + dx, y + dy)) add(x + dx, y + dy)
					}
				}
			}
		}
	}
	return finish_plan(player, posts, free, block_road(ox, oy))
}

// Fill plan.pairs with the tiles side by side to join with posts, as { a, b }: at least one of
// them is free, and the other one is free too or has posts of the player. The game lays no posts
// on a single tile. The free tiles of the pairs go into plan.joined.
function find_pairs(player, plan)
{
	foreach (key, spot in plan.free) {
		foreach (side in post_sides) {
			local other = post_neighbour(player, plan, spot, side)
			if (other == null || !can_join(spot, other, side[2])) {
				continue
			}
			plan.joined[key] <- spot
			// once for two free tiles
			if (side[0] + side[1] > 0 || !(map_key(other.x, other.y) in plan.free)) {
				plan.pairs.append({ a = spot, b = other })
			}
		}
	}
}

// The marker of the player on the tile, or null.
function own_marker(player, tile)
{
	local label = tile.find_object(mo_label)
	return label != null && label.get_owner().nr == player.nr ? label : null
}

// Whether the tile has a marker of another player.
function has_foreign_marker(player, tile)
{
	return tile.find_object(mo_label) != null && own_marker(player, tile) == null
}

// Whether the game lets the player pay the price. Player 1 is public, and the game does not
// limit its money. In the free play mode it limits nobody's, but scripts cannot read the mode.
// So ask for a new city on the tile road, { x, y }, which has a road. The game checks the money for
// that first, which is far more than any price here, and then refuses a tile with a road. Never ask
// on a tile without one: on free ground, the game would found the city.
function can_pay(player, price, road)
{
	if (player.nr == 1 || player.get_current_net_wealth() >= price) {
		return true
	}
	local tile = square_x(road.x, road.y).get_ground_tile()
	return tile.has_way(wt_road) && command_x(tool_add_city).work(player, tile) != "Insufficient funds!"
}

// Reshape the land and build the posts that finish_plan worked out. If the game refuses a part,
// the others are still built, and another click tries it again.
// Returns the number of tiles that have no posts at the end, without those at the edge of the
// map.
function build_posts(player, plan)
{
	// A tile object keeps its height when the land changes, so look the tiles up each time.
	local tile_at = @(spot) square_x(spot.x, spot.y).get_ground_tile()
	foreach (change in plan.changes) {
		// The game does not reshape a tile with a marker. Take the player's own one away, and
		// put it back afterwards. The remover takes a marker before anything else on a tile.
		local label = own_marker(player, tile_at(change.spot))
		local text = null
		if (label != null) {
			// Without the money for the whole change, the tile would stay open, and the new
			// marker would cost its price on every click.
			if (!can_pay(player, change.calls.len() * command_x.slope_get_price(slope.flat), plan.road)) {
				continue
			}
			text = label.get_text()
			command_x(tool_remover).work(player, tile_at(change.spot))
		}
		foreach (s in change.calls) {
			if (command_x.set_slope(player, tile_at(change.spot), s) != null) break
		}
		if (text != null) label_x.create(tile_at(change.spot), player, text)
	}
	foreach (pair in plan.pairs) {
		command_x.build_way(player, tile_at(pair.a), tile_at(pair.b), plan.posts, true)
	}
	local open = 0
	foreach (spot in plan.free) {
		if (!is_map_edge(spot.x, spot.y) && !has_own_posts(player, tile_at(spot))) open++
	}
	return open
}

// The price of a marker, in 1/100 credits, which scripts cannot read. It is cost_buy_land in
// the pakset's simuconf.tab.
const MARKER_COST = 100000

// About what building the plan costs, in 1/100 credits.
function posts_cost(player, plan)
{
	local tree_cost = tree_desc_x.get_price()
	local cost = plan.joined.len() * plan.posts.get_cost()
	foreach (change in plan.changes) {
		cost += change.calls.len() * command_x.slope_get_price(slope.flat)
		// build_posts puts the marker back
		if (own_marker(player, change.spot.tile) != null) cost += MARKER_COST
	}
	foreach (spot in plan.joined) {
		foreach (object in spot.tile.get_objects()) {
			local type = object.get_type()
			if (type == mo_tree) {
				cost += tree_cost
			}
			else if (type == mo_groundobj || type == mo_moving_object) {
				cost += STONE_COST
			}
		}
	}
	return cost
}

// The text for the news line if count tiles have no posts.
function open_text(count)
{
	return "Tiles where the city can still get out: " + count
}

// Put a marker on the tiles of the last preview, which this tool keeps in outline. This
// replaces the function of grid_block.nut, whose step calls it after a pause.
function mark_outline()
{
	foreach (spot in outline) {
		mark_tile(spot.tile)
	}
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Ctrl, or Command on a Mac, it only shows a preview.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	outline = null
	local plan = plan_posts(player, pos)
	local text = null
	if (typeof plan == "string") {
		text = plan
	}
	else if (keys & ctrl_pressed) {
		outline = plan.joined
		mark_outline()
		text = "Border posts: about " + credits_text(posts_cost(player, plan))
		if (plan.open > 0) text += ". " + open_text(plan.open)
	}
	else {
		local open = build_posts(player, plan)
		if (open > 0) text = open_text(open)
	}
	show_refusal(player, text, ox, oy)
	return null
}
