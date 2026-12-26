// The logic that the border post tools share: where posts can stand, how the land changes for them,
// what they cost, and how they are built. grids.md describes it. The tools include this file after
// grid_block.nut, and block_posts.nut after it.

// The places for the stops of a block, in block coordinates. They are roads in a block of
// either direction and beside a train station, and no other block has them.
block_marks <- [[3, 3], [9, 3], [3, 9], [9, 9]]

// The key of a tile of the map, or of a block by its place in the grid.
const KEY_STEP = 100000
function map_key(x, y)
{
	return y * KEY_STEP + x
}

// A height that no tile has. The game takes a tile object with this height for the ground, so one
// object can move over the map. That costs fewer operations than a new one for every tile.
const NO_HEIGHT = -128

// Whether the block at (ox,oy) has its roads. One other road through it passes at most 2 of
// its 4 marks, and something in the way of the grid can take one.
function is_grid_block(ox, oy)
{
	if (ox < 0 || oy < 0 || !square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return false
	}
	local tile = tile_x(0, 0, NO_HEIGHT)
	local missing = false
	foreach (mark in block_marks) {
		tile.x = ox + mark[0]
		tile.y = oy + mark[1]
		if (tile.has_way(wt_road)) {
			continue
		}
		if (missing) return false
		missing = true
	}
	return true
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

// Whether the block at the place (bx,by) in the grid has its roads. known keeps this for each block that
// was asked for, by its map_key.
function is_known_block(known, bx, by)
{
	local key = by * KEY_STEP + bx
	if (!(key in known)) known[key] <- is_grid_block(bx * GRID_STEP, by * GRID_STEP)
	return known[key]
}

// Whether the tile (x,y) is in a block of a grid, or inside one of the limits in others, a list of
// city_limits. known is that of is_known_block.
function is_foreign(others, known, x, y)
{
	foreach (limits in others) {
		if (x >= limits.left && x <= limits.right && y >= limits.top && y <= limits.bottom) return true
	}
	local bx = x / GRID_STEP
	local by = y / GRID_STEP
	// asking known here saves a call for nearly every tile
	local key = by * KEY_STEP + bx
	if (key in known ? known[key] : is_known_block(known, bx, by)) return true
	// a tile on an outer road is in the blocks on both sides of it
	local on_x = x % GRID_STEP == 0
	if (on_x && is_known_block(known, bx - 1, by)) return true
	if (y % GRID_STEP != 0) return false
	return is_known_block(known, bx, by - 1) || (on_x && is_known_block(known, bx - 1, by - 1))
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

// The tiles of lines that can get posts and have none, as { x, y, tile, z, slope } by map_key.
// z and slope are the land as planned. lines is a list of
// { x, y, dx, dy, count }: count tiles from (x,y) in steps of (dx,dy). All of them are on the map.
function find_free(lines)
{
	local free = {}
	// These move from tile to tile.
	local tile = tile_x(0, 0, NO_HEIGHT)
	local square = square_x(0, 0)
	local objects = tile_object_list_x(0, 0, NO_HEIGHT)
	foreach (line in lines) {
		local x = line.x
		local y = line.y
		local dx = line.dx
		local dy = line.dy
		for (local i = line.count; i > 0; i--) {
			tile.x = x
			tile.y = y
			// land without a way or a station
			if (tile.is_empty()) {
				objects.x = x
				objects.y = y
				if (objects.get_count() == 0 || is_free(tile)) {
					square.x = x
					square.y = y
					local ground = square.get_ground_tile()
					free[y * KEY_STEP + x] <- { x = x, y = y, tile = ground, z = ground.z, slope = ground.get_slope() }
				}
			}
			x += dx
			y += dy
		}
	}
	return free
}

// Work out how to put posts on the tiles of free, which find_free found, without changing the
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
	local changes = plan.changes
	local marked = false
	foreach (change in changes) {
		if (own_marker(player, tile_at(change.spot)) != null) marked = true
	}
	// If the money runs out halfway, a tile with a marker could stay open, and the new marker would cost its
	// price on every click. So then the land changes only if there is money for the whole click.
	if (marked && !can_pay(player, posts_cost(player, plan), plan.road)) changes = []
	foreach (change in changes) {
		// The game does not reshape a tile with a marker. Take the player's own one away, and
		// put it back afterwards. The remover takes a marker before anything else on a tile.
		local label = own_marker(player, tile_at(change.spot))
		local text = null
		if (label != null) {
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
