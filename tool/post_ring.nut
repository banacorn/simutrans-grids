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

// The four neighbours of a tile, as [x, y, step of the map_key, slope that climbs towards it]. The
// one at the place i is opposite to the one at i ^ 2.
post_sides <- [[0, -1, -KEY_STEP, dir.to_slope(dir.north)], [1, 0, 1, dir.to_slope(dir.east)],
	[0, 1, KEY_STEP, dir.to_slope(dir.south)], [-1, 0, -1, dir.to_slope(dir.west)]]
const NORTH = 0
const EAST = 1
const SOUTH = 2
const WEST = 3

// The slopes on which posts can stand: flat land, and ramps of one or two levels. For each of the
// post_sides, how many levels the edge of the tile there is above its height, or null if posts cannot
// leave the tile there.
post_edges <- { [slope.flat] = [0, 0, 0, 0] }
foreach (i, side in post_sides) {
	// a ramp of two levels has twice the slope of a ramp of one level
	foreach (levels in [1, 2]) {
		local edges = [null, null, null, null]
		edges[i] = levels
		edges[i ^ 2] = 0
		post_edges[levels * side[3]] <- edges
	}
}

// A tile for posts, or one beside it with posts of the player. Making an instance costs fewer
// operations than making a table.
class post_spot
{
	x = 0
	y = 0
	z = 0             // the land as planned
	slope = 0
	things = false    // whether something is on it, such as a tree or a marker
	fixed = false     // whether it has to keep its land
	east = null       // the neighbour in the east that it is joined to
	south = null      // and the one in the south
	west = false      // whether it is joined to its neighbour in the west
	north = false     // and to the one in the north
	alone = null      // see is_alone
	ground = 0        // the height of the land now
	changed = false   // whether the plan changes the land

	constructor(_x, _y, _z, _slope)
	{
		x = _x
		y = _y
		z = _z
		slope = _slope
		ground = _z
	}
}

// Whether the game can lay posts from the tile a to the tile b beside it, on its side i.
function can_join(a, b, i)
{
	if (!(a.slope in post_edges) || !(b.slope in post_edges)) {
		return false
	}
	local from = post_edges[a.slope][i]
	local to = post_edges[b.slope][i ^ 2]
	return from != null && to != null && a.z + from == b.z + to
}

// Whether posts can lead from the tile to a neighbour as planned.
function is_joined(spot)
{
	return spot.east || spot.west || spot.south || spot.north
}

// Join the tile spot to its neighbour other on the side i.
function join_spots(spot, other, i)
{
	if (i == EAST) {
		spot.east = other
		other.west = true
	}
	else if (i == SOUTH) {
		spot.south = other
		other.north = true
	}
	else if (i == WEST) {
		other.east = spot
		spot.west = true
	}
	else {
		other.south = spot
		spot.north = true
	}
}

// Take the tile with this map_key apart from all its neighbours.
function part_spot(plan, key, spot)
{
	if (spot.east) spot.east.west = false
	if (spot.south) spot.south.north = false
	if (spot.west) (key - 1 in plan.free ? plan.free : plan.posted)[key - 1].east = null
	if (spot.north) (key - KEY_STEP in plan.free ? plan.free : plan.posted)[key - KEY_STEP].south = null
	spot.east = null
	spot.south = null
	spot.west = false
	spot.north = false
}

// If the neighbour on the side i of the tile has posts of the player, add it to plan.posted, and
// join the two if posts can lead there. The neighbour is not in plan.free.
function join_posted(player, plan, key, spot, i)
{
	local side = post_sides[i]
	local x = spot.x + side[0]
	local y = spot.y + side[1]
	key += side[2]
	if (!(key in plan.posted)) {
		local tile = square_x(x, y).get_ground_tile()
		if (!has_own_posts(player, tile)) {
			return
		}
		plan.posted[key] <- post_spot(x, y, tile.z, tile.get_slope())
	}
	local other = plan.posted[key]
	if (can_join(spot, other, i)) join_spots(spot, other, i)
}

// Join all tiles of plan.free to the tiles beside them that posts can reach as the land is: other
// tiles of plan.free, and those with posts of the player. Every click does this for all tiles, so it
// is written for few script operations.
function join_free(player, plan)
{
	local free = plan.free
	local size = world.get_size()
	local last_x = size.x - 1
	local last_y = size.y - 1
	local flat = slope.flat
	local rail = wt_rail
	local tile = tile_x(0, 0, NO_HEIGHT)
	foreach (key, spot in free) {
		local x = spot.x
		local y = spot.y
		local level = spot.slope == flat
		tile.y = y
		if (key + 1 in free) {
			local other = free[key + 1]
			if (level && other.slope == flat ? spot.z == other.z : can_join(spot, other, EAST)) {
				spot.east = other
				other.west = true
			}
		}
		else if (x < last_x) {
			tile.x = x + 1
			if (tile.has_way(rail)) join_posted(player, plan, key, spot, EAST)
		}
		// two free tiles are joined from the west or the north
		if (!(key - 1 in free) && x > 0) {
			tile.x = x - 1
			if (tile.has_way(rail)) join_posted(player, plan, key, spot, WEST)
		}
		tile.x = x
		if (key + KEY_STEP in free) {
			local other = free[key + KEY_STEP]
			if (level && other.slope == flat ? spot.z == other.z : can_join(spot, other, SOUTH)) {
				spot.south = other
				other.north = true
			}
		}
		else if (y < last_y) {
			tile.y = y + 1
			if (tile.has_way(rail)) join_posted(player, plan, key, spot, SOUTH)
		}
		if (!(key - KEY_STEP in free) && y > 0) {
			tile.y = y - 1
			if (tile.has_way(rail)) join_posted(player, plan, key, spot, NORTH)
		}
	}
}

// Whether a flat tile at (x,y), which is not at the edge of the map, would become water at the
// height z.
function would_flood(x, y, z)
{
	local tile = tile_x(x, y, NO_HEIGHT)
	for (local i = y - 1; i <= y + 1; i++) {
		tile.y = i
		tile.x = x - 1
		local wet = tile.is_water()
		tile.x = x
		if (tile.is_water()) wet = true
		tile.x = x + 1
		if (tile.is_water()) wet = true
		// water is rare, so look at its height only now
		for (local j = x - 1; wet && j <= x + 1; j++) {
			local other = square_x(j, i).get_ground_tile()
			if (other.is_water() && other.z >= z) return true
		}
	}
	return false
}

// The least and the most height that the top of the tile can have, as [least, most]: the
// game allows at most MAX_CLIFF levels to each of the four neighbours. These count with their
// planned land. The tile is not at the edge of the map.
function height_limits(plan, key, spot)
{
	local lowest = NO_LIMIT
	local highest = -NO_LIMIT
	foreach (side in post_sides) {
		local beside = key + side[2]
		local z = beside in plan.free ? plan.free[beside].z
			: square_x(spot.x + side[0], spot.y + side[1]).get_ground_tile().z
		if (z < lowest) lowest = z
		if (z > highest) highest = z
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

// How many levels above and below a tile is_alone looks.
const ALONE_LEVELS = 3

// Whether no other way is up to ALONE_LEVELS above or below the tile, which is true for most.
function is_alone(spot)
{
	if (spot.alone == null) {
		local square = square_x(spot.x, spot.y)
		local z = spot.ground
		spot.alone = true
		for (local i = 1; i <= ALONE_LEVELS; i++) {
			if (square.get_tile_at_height(z + i) || square.get_tile_at_height(z - i)) {
				spot.alone = false
				break
			}
		}
	}
	return spot.alone
}

// Whether the ground can have the height z and the slope s with the ways above and below it, such as
// an elevated one or a tunnel. This is the check that the game makes for each call of set_slope.
function has_clearance(spot, z, s)
{
	local clearance = settings.get_way_height_clearance()
	if (is_alone(spot) && z + 2 <= spot.ground + ALONE_LEVELS && z - clearance - 1 >= spot.ground - ALONE_LEVELS) {
		return true
	}
	local square = square_x(spot.x, spot.y)
	// the tile at a height, without the ground itself
	local other_at = @(height) height != spot.ground ? square.get_tile_at_height(height) : null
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

// The slopes for the calls of set_slope that give the tile the height z and the slope s. A ramp cannot be
// lower than the tile is now. A higher one needs the tile to be raised first. limits are those of
// height_limits.
// Returns null if one of the calls breaks the limits or comes too close to another way, or if the
// tile would become water.
function find_calls(spot, z, s, limits)
{
	// a ramp counts as one level higher
	local fits = function(z, s) {
		local top = s != slope.flat ? z + 1 : z
		return top >= limits[0] && top <= limits[1] && has_clearance(spot, z, s)
	}
	local calls = []
	for (local top = spot.z + 1; top <= z; top++) {
		if (!fits(top, slope.flat)) return null
		calls.append(slope.all_up_slope)
	}
	if (s != slope.flat) {
		calls.append(s)
		return fits(z, s) ? calls : null
	}
	if (z > spot.z) {
		return calls
	}
	// the first call makes a sloped tile flat at its own height
	for (local top = spot.slope != slope.flat ? spot.z : spot.z - 1; top >= z; top--) {
		if (!fits(top, slope.flat)) return null
		calls.append(slope.all_down_slope)
	}
	return would_flood(spot.x, spot.y, z) ? null : calls
}

// The same as find_calls for a shape that needs one call, if the game allows that call as the land is now.
// Otherwise null: then find_calls knows if it is possible in the end. Asking the game costs fewer operations.
function find_call(plan, key, spot, z, s)
{
	local free = plan.free
	local top = s != slope.flat ? z + 1 : z
	foreach (side in post_sides) {
		// the game does not know the planned land
		if (key + side[2] in free && abs(free[key + side[2]].z - top) > MAX_CLIFF) return null
	}
	local raise = z > spot.z
	// Never ask about all_down_slope: the game would change the height of the water on the tile, also if it is
	// only asked. For a sloped tile that becomes flat at its height, slope.flat asks the same.
	if (z < spot.z) {
		return null
	}
	local pos = coord3d(spot.x, spot.y, spot.z)
	if (command_x.can_set_slope(plan.player, pos, raise ? slope.all_up_slope : s) != null) {
		return null
	}
	if (raise || s != slope.flat) {
		return [raise ? slope.all_up_slope : s]
	}
	return would_flood(spot.x, spot.y, z) ? null : [slope.all_down_slope]
}

// Give the tile the land that joins it to a neighbour with the fewest calls of set_slope, and at most so many
// as most. Of these shapes, the best one joins the most tiles that are not joined yet. With start, a tile
// without a usable neighbour becomes flat, so that the ones beside it can join it with one call. With
// only, the tile has to join the neighbour on that side.
// Returns whether there is a way.
function reshape(plan, key, spot, start, most, only = null)
{
	// the sides with a neighbour that posts can join now or later: a tile of the plan, or one with
	// posts of the player
	local sides = []
	local others = [null, null, null, null]
	// the height that the edge there has to have, and what it is worth to have it
	local heights = [null, null, null, null]
	local worth = [0, 0, 0, 0]
	// The heights of the neighbours to which posts cannot lead yet. One call can move the edge of such
	// a tile up to two levels up.
	local later = [null, null, null, null]
	local free = plan.free
	local posted = plan.posted
	foreach (i, side in post_sides) {
		local beside = key + side[2]
		local has_posts = !(beside in free)
		if (has_posts && !(beside in posted)) {
			continue
		}
		local other = has_posts ? posted[beside] : free[beside]
		local edge = other.slope in post_edges ? post_edges[other.slope][i ^ 2] : null
		if (edge != null) {
			heights[i] = other.z + edge
			if (!has_posts && !is_joined(other)) worth[i] = 12
		}
		else if (!has_posts && !other.fixed && !is_joined(other)) {
			later[i] = other.z
		}
		else {
			continue
		}
		others[i] = other
		sides.append(i)
	}
	if (sides.len() == 0) {
		return false
	}
	local z = spot.z
	local to_flat = spot.slope != slope.flat ? 1 : 0
	// the shapes that the game refuses
	local refused = {}
	local limits = null
	while (true) {
		local least = most
		local best_value = 0
		local best_z = 0
		local best_slope = 0
		// Compare the land with the height to and the slope s with the best one so far. It takes at least
		// 1 call and at most as many as least.
		local consider = function(to, s, calls) {
			local edges = post_edges[s]
			local value = 0
			local joins = start
			foreach (i in sides) {
				local edge = edges[i]
				if (edge == null) {
					continue
				}
				edge += to
				if (heights[i] == edge) {
					value += worth[i]
					if (only == null || only == i) joins = true
				}
				else if (later[i] != null && edge >= later[i] && edge <= later[i] + 2) {
					value++
				}
			}
			// With only one call, one of the neighbours has to be able to join the start with one call too.
			if (!joins || (start && most == 1 && value == 0)) {
				return
			}
			// a tile that is joined already is worth nothing, but one is enough
			value++
			if ((calls < least || value > best_value) && !(to * 1000 + s in refused)) {
				least = calls
				best_value = value
				best_z = to
				best_slope = s
			}
		}
		if (start) {
			if (to_flat == 1) consider(z, 0, 1)
			consider(z + 1, 0, 1)
		}
		foreach (i in sides) {
			local height = heights[i]
			if (height == null) {
				continue
			}
			local towards = post_sides[i][3]
			local up = height - z
			if (up >= 2 && up - 1 <= least) consider(height - 2, 2 * towards, up - 1)
			if (up >= 1 && up <= least) {
				consider(height - 1, towards, up)
				consider(height, 0, up)
			}
			else if (up <= 0 && to_flat - up > 0 && to_flat - up <= least) {
				consider(height, 0, to_flat - up)
			}
			// a ramp that climbs away from the neighbour
			if (up >= 0 && up < least) consider(height, post_sides[i ^ 2][3], up + 1)
		}
		if (best_value == 0) {
			return false
		}
		local calls = least == 1 && !spot.changed ? find_call(plan, key, spot, best_z, best_slope) : null
		if (calls == null) {
			if (limits == null) limits = height_limits(plan, key, spot)
			calls = find_calls(spot, best_z, best_slope, limits)
		}
		if (calls != null) {
			plan.changes.append({ spot = spot, calls = calls, z = z, slope = spot.slope })
			spot.changed = true
			spot.z = best_z
			spot.slope = best_slope
			local edges = post_edges[best_slope]
			foreach (i in sides) {
				if (edges[i] != null && heights[i] == best_z + edges[i]) join_spots(spot, others[i], i)
			}
			return true
		}
		refused[best_z * 1000 + best_slope] <- true
	}
}

// Take back the changes of tiles that get no posts. Returns these tiles.
function take_back(plan)
{
	local spots = []
	for (local i = plan.changes.len() - 1; i >= 0; i--) {
		local change = plan.changes[i]
		local spot = change.spot
		if (!is_joined(spot)) {
			spot.z = change.z
			spot.slope = change.slope
			plan.changes.remove(i)
			// the plan can change a tile twice
			if (spot.changed) spots.append(spot)
			spot.changed = false
		}
	}
	return spots
}

// Join a tile for which plan_changes found no way: change a neighbour that the plan changes anyway once
// more. Another tile that was joined to it then has to join again, but the plan never gets more open tiles.
function join_open(plan, key, spot)
{
	if (!(spot.slope in post_edges)) {
		return
	}
	local free = plan.free
	foreach (i, edge in post_edges[spot.slope]) {
		local beside = key + post_sides[i][2]
		if (edge == null || !(beside in free) || !free[beside].changed) {
			continue
		}
		local other = free[beside]
		local joined = []
		foreach (side in post_sides) {
			if (beside + side[2] in free && is_joined(free[beside + side[2]])) joined.append(beside + side[2])
		}
		part_spot(plan, beside, other)
		local parted = joined.filter(@(j, near) !is_joined(free[near]))
		if (parted.len() <= 1 && reshape(plan, beside, other, false, NO_LIMIT, i ^ 2)) {
			foreach (near in parted) {
				if (!is_joined(free[near]) && !free[near].fixed) reshape(plan, near, free[near], false, NO_LIMIT)
			}
			return
		}
		// put it back
		foreach (j, side in post_sides) {
			local near = beside + side[2]
			local neighbour = near in free ? free[near] : (near in plan.posted ? plan.posted[near] : null)
			if (neighbour && can_join(other, neighbour, j)) join_spots(other, neighbour, j)
		}
	}
}

// Plan new land for the tiles in loose, a list of [map_key, tile] from plan.free that cannot be joined to any
// neighbour. This fills plan.changes, and gives these tiles their planned land. A tile without a usable
// neighbour can get one when that tile changes. If no tile has one, such as in a run of tiles that all
// slope across the line of posts, one of them becomes flat for the others.
// The game does not reshape a tile at the edge of the map or with a marker of another player, so such
// a tile keeps its land. Its neighbours can still change to fit it.
function plan_changes(player, plan, loose)
{
	// The tiles on which no posts can stand come first: they have to change, and that can join others.
	local open = []
	local rest = []
	foreach (place in loose) {
		local spot = place[1]
		if (is_map_edge(spot.x, spot.y)
			|| (spot.things && has_foreign_marker(player, square_x(spot.x, spot.y).get_ground_tile()))) {
			spot.fixed = true
		}
		else {
			(spot.slope in post_edges ? rest : open).append(place)
		}
	}
	open.extend(rest)
	// Reshape the open tiles with at most so many calls each. Returns whether one changed.
	local try_all = function(start, most) {
		local rest = []
		local found = false
		foreach (place in open) {
			// the change of another tile can have joined it
			if (is_joined(place[1])) {
				continue
			}
			if (!(found && (start || most > 1)) && reshape(plan, place[0], place[1], start, most)) {
				found = true
			}
			else {
				rest.append(place)
			}
		}
		open = rest
		return found
	}
	// A tile that is dear to reshape now can be cheap after another one beside it has changed.
	while (open.len() > 0 && (try_all(false, 1) || try_all(true, 1) || try_all(false, 2)
		|| try_all(false, NO_LIMIT) || try_all(true, NO_LIMIT))) {}
	// No neighbour could join the tiles that take_back returns. They can still join a neighbour themselves,
	// for a higher price.
	foreach (spot in take_back(plan)) {
		if (!is_joined(spot)) reshape(plan, map_key(spot.x, spot.y), spot, false, NO_LIMIT)
	}
	foreach (place in loose) {
		if (!is_joined(place[1]) && !is_map_edge(place[1].x, place[1].y)) join_open(plan, place[0], place[1])
	}
	take_back(plan)
}

// The tiles of lines that can get posts and have none, as post_spots by map_key. lines is a list of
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
				local things = objects.get_count() > 0
				if (!things || is_free(tile)) {
					square.x = x
					square.y = y
					local spot = post_spot(x, y, square.get_ground_tile().z, tile.get_slope())
					if (things) spot.things = true
					free[y * KEY_STEP + x] <- spot
				}
			}
			x += dx
			y += dy
		}
	}
	return free
}

// Work out how to put posts on the tiles of free, which find_free found, without changing the
// map. road is a tile { x, y } with a road, for can_pay, and is_outside is for drop_lonely. Returns a
// table:
//   player   the player
//   posts    the kind of posts
//   free     the tiles that need posts and have none, by map_key
//   posted   the tiles beside them with posts of the player, by map_key
//   changes  the changes of the land in their order, as { spot, calls, z, slope }. calls is that of
//            find_calls, and z and slope are the land before
//   open     the number of tiles of free that get no posts, without those at the edge of the map
//   road     the tile road
function finish_plan(player, posts, free, road, is_outside)
{
	local plan = { player = player, posts = posts, free = free, posted = {}, changes = [], open = 0, road = road }
	join_free(player, plan)
	local loose = []
	foreach (key, spot in free) {
		if (!is_joined(spot)) loose.append([key, spot])
	}
	// Most tiles can be joined as they are, and planning the land takes many operations.
	if (loose.len() > 0) {
		drop_lonely(player, plan, loose, is_outside)
		loose = loose.filter(@(i, place) place[0] in free)
		plan_changes(player, plan, loose)
		foreach (place in loose) {
			local spot = place[1]
			if (!is_joined(spot) && !is_map_edge(spot.x, spot.y)) plan.open++
		}
	}
	return plan
}

// The straight lines of posts that join all tiles of the plan, as [first, last].
function find_lines(plan)
{
	local lines = []
	foreach (spots in [plan.free, plan.posted]) {
		foreach (spot in spots) {
			if (spot.east && !spot.west) {
				local last = spot.east
				while (last.east) last = last.east
				lines.append([spot, last])
			}
			if (spot.south && !spot.north) {
				local last = spot.south
				while (last.south) last = last.south
				lines.append([spot, last])
			}
		}
	}
	return lines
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
	local complete = true
	// the last change of each tile, because the plan can change a tile twice
	local last_changes = {}
	local marked = false
	foreach (change in plan.changes) {
		local spot = change.spot
		last_changes[spot] <- change
		if (spot.things && own_marker(player, tile_at(spot)) != null) marked = true
	}
	local changes = plan.changes
	// If the money runs out halfway, a tile with a marker could stay open, and the new marker would cost its
	// price on every click. So then the land changes only if there is money for the whole click.
	if (marked && !can_pay(player, posts_cost(player, plan), plan.road)) {
		changes = []
		complete = false
	}
	// the texts of the player's markers that are taken away
	local texts = {}
	foreach (change in changes) {
		local spot = change.spot
		// The game does not reshape a tile with a marker. Take the player's own one away, and
		// put it back afterwards. The remover takes a marker before anything else on a tile.
		local label = spot.things ? own_marker(player, tile_at(spot)) : null
		if (label != null) {
			texts[spot] <- label.get_text()
			command_x(tool_remover).work(player, tile_at(spot))
		}
		foreach (s in change.calls) {
			if (command_x.set_slope(player, tile_at(spot), s) != null) {
				complete = false
				break
			}
		}
		if (spot in texts && last_changes[spot] == change) label_x.create(tile_at(spot), player, texts[spot])
	}
	local build_way = command_x.build_way
	foreach (line in find_lines(plan)) {
		local first = line[0]
		local last = line[1]
		local start = coord3d(first.x, first.y, first.z)
		if (build_way(player, start, coord3d(last.x, last.y, last.z), plan.posts, true) == null) {
			continue
		}
		// Something is in the way of a part of the line, so build what is possible.
		complete = false
		local east = first.y == last.y
		while (first != last) {
			local next = east ? first.east : first.south
			build_way(player, tile_at(first), tile_at(next), plan.posts, true)
			first = next
		}
	}
	if (complete) {
		return plan.open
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

// The tiles of the plan that get posts.
function new_posts(plan)
{
	local tiles = []
	foreach (spot in plan.free) {
		if (is_joined(spot)) tiles.append(square_x(spot.x, spot.y).get_ground_tile())
	}
	return tiles
}

// About what building the plan costs, in 1/100 credits.
function posts_cost(player, plan)
{
	local tree_cost = tree_desc_x.get_price()
	local cost = 0
	local markers = {}
	foreach (change in plan.changes) {
		cost += change.calls.len() * command_x.slope_get_price(slope.flat)
		// build_posts puts the marker back
		local spot = change.spot
		local tile = square_x(spot.x, spot.y).get_ground_tile()
		if (own_marker(player, tile) != null) markers[map_key(spot.x, spot.y)] <- true
	}
	cost += markers.len() * MARKER_COST
	foreach (tile in new_posts(plan)) {
		cost += plan.posts.get_cost()
		foreach (object in tile.get_objects()) {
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
	foreach (tile in outline) {
		mark_tile(tile)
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
		outline = new_posts(plan)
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
