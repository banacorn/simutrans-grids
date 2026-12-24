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

// The cities whose town hall is in the grid, as own, and the limits of all others, as
// { left, top, right, bottom } in others. The game gives two opposite corners of the limits.
// After a rotation of the map, the first one can be the larger one on either axis.
function find_cities(grid)
{
	local cities = { own = [], others = [] }
	foreach (city in city_list_x()) {
		if (grid_has(grid, city.x, city.y)) {
			cities.own.append(city)
		}
		else {
			local a = city.get_pos_nw()
			local b = city.get_pos_se()
			cities.others.append({ left = min(a.x, b.x), top = min(a.y, b.y), right = max(a.x, b.x), bottom = max(a.y, b.y) })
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
		if (way.get_name() == "posts") return way
	}
	return "No border posts can be built now"
}

// Whether the tile can get posts. Whatever else is on a tile stays, and keeps the city from
// building there too, or is the city's already.
function is_free(tile)
{
	if (tile.is_water()) {
		return false
	}
	foreach (object in tile.get_objects()) {
		local type = object.get_type()
		if (!(type in harmless_objects) || !harmless_objects[type]) return false
	}
	return true
}

// Whether the tile has posts of the player.
function has_own_posts(player, tile, posts)
{
	local way = tile.get_way(wt_rail)
	if (way == null || way.get_desc().get_name() != posts.get_name()) {
		return false
	}
	local owner = way.get_owner()
	return owner != null && owner.is_valid() && owner.nr == player.nr
}

// The height of the edge of a tile on its side d, one of the four directions. Returns null if
// posts cannot leave the tile there: it has to be flat, or slope straight towards d or away
// from it.
function edge_height(tile, d)
{
	local s = tile.get_slope()
	if (s == slope.flat || s == dir.to_slope(dir.backward(d))) {
		return tile.z
	}
	return s == dir.to_slope(d) ? tile.z + 1 : null
}

// Whether the game can lay posts from the tile a to the tile b beside it, on its side d.
function can_join(a, b, d)
{
	local height = edge_height(a, d)
	return height != null && height == edge_height(b, dir.backward(d))
}

// Work out where the grid of the block at (ox,oy) needs posts, without changing the map.
// Returns a message, or a table:
//   posts    the kind of posts
//   free     the tiles that need posts and have none, as { x, y, tile } by map_key
//   pairs    the pairs of tiles to join, see find_pairs
//   markers  the tiles of free that are in no pair, by map_key
function plan_posts(player, ox, oy)
{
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
		local key = map_key(x, y)
		if (key in free || x < 0 || y < 0 || grid_has(grid, x, y)) {
			return
		}
		local square = square_x(x, y)
		if (!square.is_valid()) {
			return
		}
		local tile = square.get_ground_tile()
		if (is_free(tile)) free[key] <- { x = x, y = y, tile = tile }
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
	local plan = { posts = posts, free = free, pairs = [], markers = clone free }
	find_pairs(player, plan)
	return plan
}

// Fill plan.pairs with the tiles side by side to join with posts, as { a, b }: at least one of
// them is free, and the other one is free too or has posts of the player. The game lays no posts
// on a single tile. The tiles of the pairs need no marker.
function find_pairs(player, plan)
{
	local sides = [[0, -1, dir.north], [1, 0, dir.east], [0, 1, dir.south], [-1, 0, dir.west]]
	foreach (key, spot in plan.free) {
		foreach (side in sides) {
			local x = spot.x + side[0]
			local y = spot.y + side[1]
			local other = map_key(x, y)
			if (other in plan.free) {
				// once for two free tiles
				local tile = plan.free[other].tile
				if (side[0] + side[1] > 0 && can_join(spot.tile, tile, side[2])) {
					plan.pairs.append({ a = spot.tile, b = tile })
					if (key in plan.markers) delete plan.markers[key]
					if (other in plan.markers) delete plan.markers[other]
				}
				continue
			}
			local square = square_x(x, y)
			if (x < 0 || y < 0 || !square.is_valid()) {
				continue
			}
			local tile = square.get_ground_tile()
			if (has_own_posts(player, tile, plan.posts) && can_join(spot.tile, tile, side[2])) {
				plan.pairs.append({ a = spot.tile, b = tile })
				if (key in plan.markers) delete plan.markers[key]
			}
		}
	}
}

// Build the posts that plan_posts worked out, and then put a marker on every free tile that
// has none. That includes a tile whose pairs the game refuses for a reason that can_join does
// not check. A marker keeps the city off its tile too, and stands on any slope.
function build_posts(player, plan)
{
	foreach (pair in plan.pairs) {
		command_x.build_way(player, pair.a, pair.b, plan.posts, true)
	}
	foreach (spot in plan.free) {
		if (is_free(spot.tile)) label_x.create(spot.tile, player, "")
	}
}

// The price of a marker, in 1/100 credits, which scripts cannot read. It is cost_buy_land in
// the pakset's simuconf.tab.
const MARKER_COST = 100000

// About what building the plan costs, in 1/100 credits.
function posts_cost(plan)
{
	local tree_cost = tree_desc_x.get_price()
	local cost = plan.markers.len() * MARKER_COST + (plan.free.len() - plan.markers.len()) * plan.posts.get_cost()
	foreach (key, spot in plan.free) {
		// a marker leaves trees and stones where they are
		if (key in plan.markers) {
			continue
		}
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
	local plan = plan_posts(player, ox, oy)
	if (typeof plan == "string") {
		show_refusal(player, plan, ox, oy)
	}
	else if (keys & ctrl_pressed) {
		outline = plan.free
		mark_outline()
		show_news(player, "Border posts: about " + credits_text(posts_cost(plan)),
			square_x(ox + GRID_STEP / 2, oy + GRID_STEP / 2).get_ground_tile())
	}
	else {
		build_posts(player, plan)
	}
	return null
}
