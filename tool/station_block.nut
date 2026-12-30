// Lays a train station in one block of the grid. grids.md describes it.
// tool/grid_station/tool.nut includes this file after shared.nut.

// The lines of track of the station, as [x, y, x, y] from one end to the other, in
// block coordinates.
station_lines <- [[5, 0, 5, 12], [7, 0, 7, 12], [4, 1, 8, 1], [4, 1, 4, 11], [8, 1, 8, 11], [4, 11, 8, 11]]

// The temporary platforms that join the two rows into one station: (5,2) touches the first
// row, (6,1) is the straight track between the junctions (5,1) and (7,1) and touches (5,2)
// and (7,2) diagonally, and (7,2) touches the second row.
station_temporary <- [[5, 2], [6, 1], [7, 2]]

// The signals at both ends of the four tracks, as [x, y, calls]. The first call of
// command_x.build_sign_at builds a signal for both directions, the second one lets trains go
// only south or west, and the third one only north or east. Trains drive on the right, also if
// the station is turned: swapping x and y mirrors it, and then south becomes west and north
// becomes east.
station_signals <- [[4, 2, 2], [5, 2, 2], [7, 2, 3], [8, 2, 3], [4, 10, 2], [5, 10, 2], [7, 10, 3], [8, 10, 3]]

// The pre-signals on the two track ends where trains enter the station, as in station_signals:
// south on x = 5 and north on x = 7. Turned, trains go west and east there, so they enter at
// the other ends.
station_entries <- [[5, 0, 2], [7, 12, 3]]
station_turned_entries <- [[5, 12, 2], [7, 0, 3]]

// The layout of the station, with x and y swapped if turned:
//   lines      the lines of track, as { a, b } with the keys of tile_key and the places
//   rows       the two rows of platforms, as lists of places
//   temporary  the places of the temporary platforms
//   signals    the places of the signals, each with its calls as in station_signals, and whether it
//              is a pre-signal
//   dirs       the planned rail directions of each track tile, by key
//   tiles      the track tiles. Such a place also has its planned directions dirs, the
//              directions allowed that a track there can have, and whether a platform or a
//              signal goes there
//   inner      the places of the track tiles without the four track ends
//   ends       the track ends, see track_ends
//   beside     the tiles that share a side with an inner track tile. near says that a station
//              there would touch a platform or a temporary platform
//   corners    the other tiles that touch one with a corner. They matter only if they are water
//   halts      the near ones of the tiles in beside
// A place is { x, y, key } in block coordinates. tiles, beside and halts hold them by row, as
// { y, spots }.
function station_layout(turned)
{
	local place = function(x, y) {
		if (turned) {
			local t = x
			x = y
			y = t
		}
		return { x = x, y = y, key = tile_key(x, y) }
	}
	local lines = []
	local dirs = {}
	local add = function(key, d) {
		dirs[key] <- (key in dirs ? dirs[key] : 0) | d
	}
	foreach (line in station_lines) {
		local a = place(line[0], line[1])
		local b = place(line[2], line[3])
		lines.append({ a = a, b = b })
		local vertical = a.x == b.x
		local step = vertical ? ROW : 1
		for (local key = a.key; key < b.key; key += step) {
			add(key, vertical ? dir.south : dir.east)
			add(key + step, vertical ? dir.north : dir.west)
		}
	}
	local rows = []
	local platform_keys = {}
	foreach (column in station_platform_columns) {
		local row = []
		for (local i = 2; i <= 10; i++) {
			local spot = place(column, i)
			row.append(spot)
			platform_keys[spot.key] <- true
		}
		rows.append(row)
	}
	local temporary = []
	foreach (p in station_temporary) {
		temporary.append(place(p[0], p[1]))
	}
	local signals = []
	local signal_keys = {}
	local add_signal = function(s, pre) {
		local spot = place(s[0], s[1])
		spot.calls <- s[2]
		spot.pre <- pre
		signals.append(spot)
		signal_keys[spot.key] <- true
	}
	foreach (s in station_signals) {
		add_signal(s, false)
	}
	foreach (s in turned ? station_turned_entries : station_entries) {
		add_signal(s, true)
	}
	local layout = { lines = lines, rows = rows, temporary = temporary, signals = signals, dirs = dirs }
	local ends = track_ends(layout)
	local allowed = {}
	foreach (end in ends) {
		allowed[end.key] <- end.vertical ? dir.northsouth : dir.eastwest
		signal_keys[end.key] <- true
	}
	// Put the places of this list of [x, y] in rows.
	local by_row = function(list) {
		local rows = array(GRID_STEP + 1)
		foreach (p in list) {
			local spot = place(p[0], p[1])
			if (rows[spot.y] == null) rows[spot.y] = { y = spot.y, spots = [] }
			rows[spot.y].spots.append(spot)
		}
		return rows.filter(@(i, row) row != null)
	}
	local track = [[5, 0], [7, 0], [5, 12], [7, 12], [6, 1], [6, 11]]
	local halts = [[6, 0], [6, 2], [6, 3]]
	local beside = [[4, 0], [6, 0], [8, 0], [4, 12], [6, 12], [8, 12]]
	for (local i = 1; i <= 11; i++) {
		foreach (x in [4, 5, 7, 8]) track.append([x, i])
		foreach (x in [3, 9]) {
			halts.append([x, i])
			beside.append([x, i])
		}
		if (i > 1 && i < 11) beside.append([6, i])
	}
	local tiles = by_row(track)
	local inner = []
	foreach (row in tiles) {
		foreach (spot in row.spots) {
			local key = spot.key
			spot.dirs <- dirs[key]
			spot.allowed <- key in allowed ? allowed[key] : dirs[key]
			spot.platform <- key in platform_keys
			spot.signal <- key in signal_keys
			if (!(key in allowed)) inner.append(spot)
		}
	}
	layout.tiles <- tiles
	layout.inner <- inner
	layout.ends <- ends
	layout.beside <- by_row(beside)
	local near = {}
	foreach (p in halts) near[place(p[0], p[1]).key] <- true
	foreach (row in layout.beside) {
		foreach (spot in row.spots) spot.near <- spot.key in near
	}
	layout.corners <- [place(3, 0), place(9, 0), place(3, 12), place(9, 12)]
	layout.halts <- by_row(halts)
	return layout
}

// The layouts of a station and of a turned one. The first click for each direction works its
// layout out, because the game cannot pause a script while it loads.
station_layouts <- [null, null]

function prepare_station(turned)
{
	local i = turned ? 1 : 0
	if (station_layouts[i] == null) station_layouts[i] = station_layout(turned)
	return station_layouts[i]
}

// The rail last built with the normal rail tool. If that is not one on the ground, such as
// an elevated one, the slowest rail on the ground, which the game also takes before the
// player has built any. Returns the rail, or a message if there is none.
function choose_rail()
{
	local rail = pick_way(wt_rail, way_desc_x.get_default_way_desc(wt_rail))
	return rail != null ? rail : "Choose a track on the ground with the rail tool first"
}

// The cheapest platform for passengers that trains can go through and that is one tile,
// or why there is none.
function pick_platform()
{
	local best = cheapest_building(building_desc_x.get_available_stations(building_desc_x.station, wt_rail,
		good_desc_x.passenger), @(desc) !desc.is_terminus() && desc.can_be_built_aboveground() && is_one_tile(desc))
	return best != null ? best : "No platform for a train station can be built now"
}

// The cheapest signal, or pre-signal if pre is true, that can be built now, or null if there
// is none. Of several that cost the same, it is the first one by name.
function pick_signal(pre)
{
	local best = null
	local best_cost = 0
	foreach (desc in sign_desc_x.get_available_signs(wt_rail)) {
		if (pre) {
			if (!desc.is_pre_signal()) continue
		}
		else if (!desc.is_signal()) continue
		local cost = desc.get_cost()
		if (best == null || cost < best_cost || (cost == best_cost && desc.get_name() < best.get_name())) {
			best = desc
			best_cost = cost
		}
	}
	return best
}

// Read the track tiles of the block at (ox,oy), and look for something in the way of the
// station. Harmless on a track tile are the objects that harmless_objects lists as true, the
// player's rail with only directions of the layout, both ways along the track at the ends, the
// player's signals on the places of the layout and on the ends, where the next block can have
// one, the player's border posts with nothing built on them, and the player's platforms of this
// kind if all of them are there as one station.
// Without the platforms, a signal on the place of a temporary platform is in the way: the
// tool that removes the temporary platform would remove the signal first. A station next to
// a platform or a temporary platform could split the station, so without the platforms it is in
// the way too. If the land is not level, shape_station still has to look at those tiles.
// Returns null if something is in the way, or a table:
//   zs, slopes  the height and slope of each track tile, by tile_key
//   height      the height of the first track tile
//   level       whether all track tiles are flat at this height
//   rails       the player's rail on each track tile, by key
//   complete    on how many track tiles it has all directions of the layout
//   signals     the keys of the track tiles with a signal of the player, as a table
//   platforms   whether the platforms are there
//   clearing    the price of the trees and stones on each track tile with some, by key
//   posts       the track tiles with border posts of the player, by key
function read_station(player, ox, oy, layout, platform)
{
	local nr = player.nr
	local start = layout.inner[0]
	// Most track tiles have the height of this one, so only the others are stored.
	local height = square_x(ox + start.x, oy + start.y).get_ground_tile().z
	local zs = array(ROW * ROW, height)
	local slopes = array(ROW * ROW, slope.flat)
	local level = true
	local rails = {}
	local complete = 0
	local signals = {}
	local platforms = 0
	local halt = null
	local clearing = {}
	local posts = {}
	local posts_name = POSTS_NAME
	local harmless = harmless_objects
	local way_type = mo_way
	local rail_type = wt_rail
	local platform_name = platform.get_name()
	// Moving this costs fewer operations than making new ones for every tile.
	local square = road_square_x(ox, oy, 0)
	foreach (row in layout.tiles) {
		square.y = oy + row.y
		foreach (spot in row.spots) {
			square.x = ox + spot.x
			local tile = square.get_ground_tile()
			if (tile.is_water()) return null
			local z = tile.z
			if (z != height) {
				zs[spot.key] = z
				level = false
			}
			local tile_slope = tile.get_slope()
			if (tile_slope) {
				slopes[spot.key] = tile_slope
				level = false
			}
			square.z = z
			foreach (object in square) {
				local type = object.get_type()
				if (type == way_type) {
					local owner = object.get_owner()
					if (object.get_waytype() != rail_type || owner == null || owner.nr != nr) return null
					// The game treats border posts as a kind of track.
					if (object.get_desc().get_name() == posts_name) {
						if (!has_loose_posts(player, tile)) return null
						posts[spot.key] <- tile
						continue
					}
					local d = object.get_dirs()
					local planned = spot.dirs
					if (d != planned) {
						if (d & ~spot.allowed) return null
						if ((d & planned) == planned) complete++
					}
					else complete++
					rails[spot.key] <- object
					continue
				}
				if (type in harmless && harmless[type]) {
					local price = clearing_price(type)
					if (price) clearing[spot.key] <- price + (spot.key in clearing ? clearing[spot.key] : 0)
					continue
				}
				// Every other object has to be the player's.
				local owner = object.get_owner()
				if (owner == null || owner.nr != nr) return null
				if (type == mo_signal) {
					if (!spot.signal) return null
					signals[spot.key] <- true
				}
				else if (type == mo_building && spot.platform) {
					local other = tile.get_halt()
					if (other == null || object.get_desc().get_name() != platform_name) return null
					if (halt == null) halt = other.id
					else if (other.id != halt) return null
					platforms++
				}
				else return null
			}
		}
	}
	if (platforms == 0) {
		if (signals.len() > 0) {
			foreach (spot in layout.temporary) {
				if (spot.key in signals) return null
			}
		}
	}
	else if (platforms != layout.rows[0].len() + layout.rows[1].len()) return null
	// On other land, read_beside looks at these tiles.
	if (level && platforms == 0) {
		foreach (row in layout.halts) {
			square.y = oy + row.y
			foreach (spot in row.spots) {
				square.x = ox + spot.x
				if (square.get_ground_tile().get_halt()) return null
			}
		}
	}
	return {
		zs = zs, slopes = slopes, height = height, level = level, rails = rails, complete = complete,
		signals = signals, platforms = platforms > 0, clearing = clearing, posts = posts
	}
}

// Whether a road is on a track tile of the block at (ox,oy). read_station stops at the first thing
// in the way, so this looks at all track tiles, but only after a refusal.
function has_road_in_way(ox, oy, layout)
{
	local square = square_x(ox, oy)
	foreach (row in layout.tiles) {
		square.y = oy + row.y
		foreach (spot in row.spots) {
			square.x = ox + spot.x
			if (square.get_ground_tile().has_way(wt_road)) return true
		}
	}
	return false
}

// The four ends of the through tracks, as { x, y, key, vertical, first, up, down, outside }:
// first says that it is the north or west end, up and down are the slopes of a ramp that goes
// up or down to the station, and outside holds the three places next to it outside the block,
// the middle one first.
function track_ends(layout)
{
	local ends = []
	for (local i = 0; i < 2; i++) {
		local line = layout.lines[i]
		local vertical = line.a.x == line.b.x
		local back = dir.to_slope(vertical ? dir.north : dir.west)
		local ahead = dir.to_slope(vertical ? dir.south : dir.east)
		foreach (first in [true, false]) {
			local spot = first ? line.a : line.b
			local outside = []
			foreach (i in [0, -1, 1]) {
				local x = spot.x + (vertical ? i : (first ? -1 : 1))
				local y = spot.y + (vertical ? (first ? -1 : 1) : i)
				outside.append({ x = x, y = y, key = tile_key(x, y) })
			}
			ends.append({
				x = spot.x, y = spot.y, key = spot.key, vertical = vertical, first = first,
				up = first ? ahead : back, down = first ? back : ahead, outside = outside
			})
		}
	}
	return ends
}

// Read the tiles beside the track tiles, and the tiles outside the block next to the track
// ends in free. Fills in land.zs.
// Returns null if a station there is in the way of new platforms, or the keys of the water tiles, as a
// table, and the least and the greatest height: low and high of the tiles that share a side with a
// track tile that can change, and bound_low and bound_high of those that share it with an
// inner one.
function read_beside(land, layout, ox, oy, free)
{
	local zs = land.zs
	local water = {}
	local low = NO_LIMIT
	local high = -NO_LIMIT
	local square = square_x(ox, oy)
	foreach (row in layout.beside) {
		square.y = oy + row.y
		foreach (spot in row.spots) {
			square.x = ox + spot.x
			local tile = square.get_ground_tile()
			local z = tile.z
			zs[spot.key] = z
			if (spot.near && tile.get_halt() && !land.platforms) return null
			if (tile.is_water()) water[spot.key] <- true
			if (z < low) low = z
			if (z > high) high = z
		}
	}
	local bound_low = low
	local bound_high = high
	local touch = clone layout.corners
	foreach (f in free) {
		// a free end is not at the edge of the map
		touch.extend(f.end.outside)
		square.x = ox + f.end.outside[0].x
		square.y = oy + f.end.outside[0].y
		local z = square.get_ground_tile().z
		if (z < low) low = z
		if (z > high) high = z
	}
	foreach (spot in touch) {
		square.x = ox + spot.x
		square.y = oy + spot.y
		local tile = square.get_ground_tile()
		zs[spot.key] = tile.z
		if (tile.is_water()) water[spot.key] <- true
	}
	return { water = water, low = low, high = high, bound_low = bound_low, bound_high = bound_high }
}

// Whether one of these places is at the height of water that touches it, or lower, if it
// comes to this height. A flat tile there can become water.
function is_flooded(land, water, spots, height)
{
	foreach (spot in spots) {
		foreach (d in neighbour_keys) {
			local key = spot.key + d
			if (key in water && height <= land.zs[key]) return true
		}
	}
	return false
}

// Whether one of these places is more than a cliff away from a tile next to it.
function has_cliff(zs, spots)
{
	local cliff = MAX_CLIFF
	foreach (spot in spots) {
		local key = spot.key
		local least = zs[key] - cliff
		local most = zs[key] + cliff
		local z = zs[key - ROW]
		if (z < least || z > most) return true
		z = zs[key - 1]
		if (z < least || z > most) return true
		z = zs[key + 1]
		if (z < least || z > most) return true
		z = zs[key + ROW]
		if (z < least || z > most) return true
	}
	return false
}

// Count the track tiles without the four track ends by height. Returns null if their ways are not all flat
// at one height, or a table:
//   flats, tilted    how many tiles are flat, and how many are not, at each height
//   lowest, highest  the height of the lowest tile, and that of the highest corner
//   way_height       the height of the ways, or null without any
//   low, high        the heights that the track tiles can have before, between and after the changes, and
//                    those of the track ends that cannot change
//   count            how many tiles are in flats and tilted
// read_ends adds all track ends to low and high, and those that can change also to flats, tilted and count.
function read_heights(land, layout)
{
	local zs = land.zs
	local slopes = land.slopes
	local rails = land.rails
	local lowest = NO_LIMIT
	local highest = -NO_LIMIT
	local way_height = null
	local flats = {}
	local tilted = {}
	local tops = slope_tops
	foreach (spot in layout.inner) {
		local key = spot.key
		local z = zs[key]
		local tile_slope = slopes[key]
		if (key in rails) {
			if (tile_slope || (way_height != null && way_height != z)) return null
			way_height = z
		}
		if (z < lowest) lowest = z
		if (tile_slope) {
			if (z in tilted) tilted[z]++
			else tilted[z] <- 1
			z += tops[tile_slope]
		}
		else if (z in flats) flats[z]++
		else flats[z] <- 1
		if (z > highest) highest = z
	}
	return {
		flats = flats, tilted = tilted, lowest = lowest, highest = highest, way_height = way_height,
		low = lowest, high = highest, count = layout.inner.len()
	}
}

// Sort the track ends into those that the game can reshape, free, and the others, fixed. Returns these two
// lists of { end, fit }: fit is the height of the station that the end meets as it is, or null. Adds the
// ends to heights, which read_heights returned.
function read_ends(land, layout, ox, oy, heights)
{
	local zs = land.zs
	local slopes = land.slopes
	local rails = land.rails
	local flats = heights.flats
	local tilted = heights.tilted
	local low = heights.low
	local high = heights.high
	local count = heights.count
	local size = world.get_size()
	local fixed = []
	local free = []
	foreach (end in layout.ends) {
		local key = end.key
		local z = zs[key]
		local tile_slope = slopes[key]
		// the height of the station that the end meets as it is
		local fit = null
		if (!tile_slope || tile_slope == end.down) fit = z
		else if (tile_slope == end.up) fit = z + 1
		local at_edge = end.vertical
			? (end.first ? oy == 0 : oy + end.y == size.y - 1)
			: (end.first ? ox == 0 : ox + end.x == size.x - 1)
		if (at_edge || key in rails) {
			fixed.append({ end = end, fit = fit })
			// it stays, but the track tile next to it can come too far away from it
			if (z < low) low = z
			if (z > high) high = z
			continue
		}
		free.append({ end = end, fit = fit })
		if (z < low) low = z
		if (z >= high) high = tile_slope ? z + 1 : z
		count++
		if (tile_slope) {
			if (z in tilted) tilted[z]++
			else tilted[z] <- 1
		}
		else if (z in flats) flats[z]++
		else flats[z] <- 1
	}
	heights.low = low
	heights.high = high
	heights.count = count
	return { fixed = fixed, free = free }
}

// Rate the heights that the station can have, from the height first on. heights, ends and beside are what
// read_heights, read_ends and read_beside returned. Returns a table:
//   first   the first height
//   counts  the number of slope changes for each height
//   scores  how bad each height is, or null if it is too far from the land beside the track tiles. The
//           height halfway between lowest and highest always has a score
// With a way, its height is the only one.
function score_heights(land, heights, ends, beside)
{
	local flats = heights.flats
	local tilted = heights.tilted
	local count = heights.count
	local slopes = land.slopes
	local halfway = heights.way_height
	// the heights that are within a cliff of all land that touches the track tiles
	local least = halfway
	local most = halfway
	if (halfway == null) {
		// Squirrel divides towards zero, so divide the difference, which is not negative.
		local lowest = heights.lowest
		halfway = lowest + (heights.highest - lowest + 1) / 2
		least = beside.bound_high - MAX_CLIFF
		most = beside.bound_low + MAX_CLIFF
		if (least > most) least = most = halfway
	}
	local first = halfway < least ? halfway : least
	local last = halfway > most ? halfway : most

	// How bad each height from first to last is. The slope changes at one height follow from
	// those at the height before: a tile below it needs one more, and a tile above it one less.
	local changes = 0
	// the tiles that need one more change at the next height
	local below = 0
	foreach (z, n in flats) {
		if (z <= first) {
			changes += (first - z) * n
			below += n
		}
		else changes += (z - first) * n
	}
	foreach (z, n in tilted) {
		if (z < first) {
			changes += (first - z) * n
			below += n
		}
		else changes += (z - first + 1) * n
	}
	local counts = []
	local scores = []
	for (local height = first; height <= last; height++) {
		local far = height - halfway
		counts.append(changes)
		scores.append((height >= least && height <= most) || far == 0
			? changes * 100 + (far > 0 ? 2 * far - 1 : -2 * far) : null)
		local here = height in tilted ? tilted[height] : 0
		changes += 2 * below + here - count
		below += here
		if (height + 1 in flats) below += flats[height + 1]
	}
	// An end that fits as a ramp needs no change, where a flat one needs one.
	foreach (f in ends.free) {
		local fit = f.fit
		if (fit != null && slopes[f.end.key] && fit >= first && fit <= last && scores[fit - first] != null) {
			counts[fit - first]--
			scores[fit - first] -= 100
		}
	}
	foreach (f in ends.fixed) {
		local fit = f.fit
		if (fit != null && fit >= first && fit <= last && scores[fit - first] != null) {
			scores[fit - first] -= 1000000
		}
	}
	return { first = first, counts = counts, scores = scores }
}

// Plan the land of a station at this height, with count slope changes if their order does not matter.
// Returns the table of shape_station, or null if a tile would become water or the land is too steep.
function shape_at(land, layout, heights, ends, beside, height, count)
{
	local zs = land.zs
	local slopes = land.slopes
	local low = heights.low
	local high = heights.high
	local spots = clone layout.inner
	local level_ends = []
	foreach (f in ends.free) {
		if (f.fit != height) level_ends.append(f.end)
	}
	spots.extend(level_ends)
	local changes = null
	if (beside.water.len() > 0 && is_flooded(land, beside.water, spots.filter(@(i, spot) zs[spot.key] != height || slopes[spot.key]), height)) return null
	// The order matters only if a track tile can come more than a cliff away from a tile
	// next to it.
	local least_z = height < low ? height : low
	local most_z = height > high ? height : high
	if ((most_z - least_z > MAX_CLIFF || most_z - beside.low > MAX_CLIFF || beside.high - least_z > MAX_CLIFF)
		&& (high - height > MAX_CLIFF || height - low > MAX_CLIFF || beside.high - height > MAX_CLIFF
			|| height - beside.low > MAX_CLIFF || has_cliff(zs, spots))) {
		local shapes = []
		foreach (spot in spots) {
			local key = spot.key
			if (zs[key] != height || slopes[key]) shapes.append({ key = key, z = height, slope = slope.flat })
		}
		changes = []
		count = order_changes(clone zs, clone slopes, shapes, changes)
		if (count == null) return null
	}
	local left_out = []
	foreach (f in ends.fixed) {
		if (f.fit != height) left_out.append(f.end)
	}
	return { height = height, spots = spots, level_ends = level_ends, changes = changes, count = count, left_out = left_out }
}

// Work out how the track tiles of the station come to one height. The track ends that do
// not fit it come to it too, if the game can reshape them. The others are left out. Of the
// heights that work, this takes one that leaves out the fewest ends, and of those, one that
// needs the fewest slope changes. On a tie, it is the one that is nearest to halfway between
// the lowest and the highest track tile, rounded up, and the higher one of two.
// Track tiles with a way cannot change, so the station has to be at their height.
// Returns a message, null if a way is on a tile that has to change or a station beside the track
// tiles is in the way of new platforms, or a table:
//   height    the height of the station
//   spots     the places that come to this height, if they are not flat there already
//   level_ends  the track ends among them
//   changes   the changes of order_changes, if their order matters, or null
//   count     the number of slope changes
//   left_out  the ends for leave_out_ends
function shape_station(land, layout, ox, oy)
{
	if (land.level) return { height = land.height, spots = [], level_ends = [], changes = null, count = 0, left_out = [] }
	local heights = read_heights(land, layout)
	if (heights == null) return null
	local ends = read_ends(land, layout, ox, oy, heights)
	local beside = read_beside(land, layout, ox, oy, ends.free)
	if (beside == null) return null
	local rated = score_heights(land, heights, ends, beside)
	local scores = rated.scores
	while (true) {
		local best = null
		foreach (i, score in scores) {
			if (score != null && (best == null || score < scores[best])) best = i
		}
		if (best == null) return "The land is too steep for a train station"
		scores[best] = null
		local shape = shape_at(land, layout, heights, ends, beside, rated.first + best, rated.counts[best])
		if (shape != null) return shape
	}
}

// The layout without these track ends: the through track then stops one tile before them.
function leave_out_ends(layout, ends)
{
	local dirs = clone layout.dirs
	local lines = clone layout.lines
	foreach (end in ends) {
		delete dirs[end.key]
		foreach (i, line in lines) {
			if ((end.first ? line.a : line.b).key != end.key) continue
			local step = end.first ? 1 : -1
			local spot = { x = end.x + (end.vertical ? 0 : step), y = end.y + (end.vertical ? step : 0) }
			spot.key <- tile_key(spot.x, spot.y)
			lines[i] = end.first ? { a = spot, b = line.b } : { a = line.a, b = spot }
			local outward = end.vertical ? (end.first ? dir.north : dir.south) : (end.first ? dir.west : dir.east)
			dirs[spot.key] = dirs[spot.key] & ~outward
		}
	}
	local result = clone layout
	result.dirs = dirs
	result.lines = lines
	return result
}

// Bring the land of the plan to the height of the station.
// Returns null, or an error message.
function change_station_land(player, plan)
{
	local ox = plan.ox
	local oy = plan.oy
	if (plan.changes != null) return change_land(player, ox, oy, plan.changes)
	local pos = coord3d(0, 0, 0)
	local set_slope = command_x.set_slope
	local zs = plan.zs
	local slopes = plan.slopes
	local height = plan.height
	local up = slope.all_up_slope
	local down = slope.all_down_slope
	foreach (spot in plan.spots) {
		local key = spot.key
		local z = zs[key]
		local tile_slope = slopes[key]
		if (z == height && !tile_slope) continue
		pos.x = ox + spot.x
		pos.y = oy + spot.y
		pos.z = z
		if (z < height) {
			do {
				local err = set_slope(player, pos, up)
				if (err) return err
				pos.z = ++z
			} while (z < height)
			continue
		}
		if (tile_slope) {
			// a sloped tile first becomes flat at its own height
			local err = set_slope(player, pos, down)
			if (err) return err
		}
		while (z > height) {
			local err = set_slope(player, pos, down)
			if (err) return err
			pos.z = --z
		}
	}
	return null
}

// Work out what building the station in the block at (ox,oy) needs, without changing the map
// and without looking at the player's money.
// Returns null if the station cannot be built and the tool stays silent, a message for the
// news line, or a table for build_station:
//   lines      the lines of track to lay
//   platforms  how many platforms to build: all of them or none
//   temporary  the places of the temporary platforms, or none if no platform is missing
//   signals    the signals to build, as { spot, kind }, with their number of calls in
//              signal_calls and their price in signal_cost
//   posts      the tiles whose border posts have to go first
function design_station(player, ox, oy, turned)
{
	if (!is_block_on_map(ox, oy)) {
		return null
	}
	local rail = choose_rail()
	if (typeof rail == "string") {
		return rail
	}
	local platform = pick_platform()
	if (typeof platform == "string") {
		return platform
	}
	local layout = prepare_station(turned)
	local land = read_station(player, ox, oy, layout, platform)
	if (land == null) {
		return has_road_in_way(ox, oy, layout) ? "A road is in the way of the train station" : null
	}
	local shape = shape_station(land, layout, ox, oy)
	if (typeof shape != "table") {
		return shape
	}
	local complete = land.complete == layout.dirs.len()
	if (shape.left_out.len() > 0) {
		layout = leave_out_ends(layout, shape.left_out)
		complete = false
	}
	local rails = land.rails
	local lines = complete ? [] : layout.lines
	if (!complete && rails.len() > 0) {
		lines = []
		foreach (line in layout.lines) {
			local step = line.a.x == line.b.x ? ROW : 1
			for (local key = line.a.key; key <= line.b.key; key += step) {
				if (!(key in rails) || (rails[key].get_dirs() & layout.dirs[key]) != layout.dirs[key]) {
					lines.append(line)
					break
				}
			}
		}
	}
	// the signal and the pre-signal, once they are needed
	local kinds = {}
	local own_signals = land.signals
	local signals = []
	local signal_calls = 0
	local signal_cost = 0
	foreach (spot in layout.signals) {
		local key = spot.key
		// A signal that is there stays as it is.
		if (key in own_signals) continue
		if (spot.pre) {
			// The game refuses a signal where the track ends, so the next block needs its track.
			if (!(key in layout.dirs) || !(key in rails)) continue
			local d = rails[key].get_dirs() | layout.dirs[key]
			if (d != dir.northsouth && d != dir.eastwest) continue
		}
		if (!(spot.pre in kinds)) kinds[spot.pre] <- pick_signal(spot.pre)
		local kind = kinds[spot.pre]
		if (kind == null) continue
		signals.append({ spot = spot, kind = kind })
		signal_calls += spot.calls
		// only the first call costs money
		signal_cost += kind.get_cost()
	}
	// posts on a track end that is left out stay
	local posts = []
	foreach (key, tile in land.posts) {
		if (key in layout.dirs) posts.append(tile)
	}
	return {
		ox = ox, oy = oy, rail = rail, platform = platform, layout = layout, lines = lines,
		platforms = land.platforms ? 0 : 18, temporary = land.platforms ? [] : layout.temporary, signals = signals,
		signal_calls = signal_calls, signal_cost = signal_cost,
		height = shape.height, spots = shape.spots, level_ends = shape.level_ends, changes = shape.changes, change_count = shape.count,
		zs = land.zs, slopes = land.slopes, rails = rails, clearing = land.clearing, posts = posts
	}
}

// The plan of design_station for a click that builds, or null if the player does not have the
// money for it.
function plan_station(player, ox, oy, turned)
{
	local plan = design_station(player, ox, oy, turned)
	// Player 1 is public, and the game does not limit its money.
	if (typeof plan != "table" || player.nr == 1) {
		return plan
	}
	// a finished station costs nothing, also for a player in debt
	local cost = station_cost(plan)
	return cost > 0 && cost > player.get_current_net_wealth() ? null : plan
}

// Script operations for the check and setup, and for each command.
const STATION_OPS = 300
const COMMAND_OPS = 80

// Whether the station can be built without a pause.
function has_station_operations(plan)
{
	local commands = plan.lines.len() + plan.platforms + 2 * plan.temporary.len() + plan.signal_calls
	return get_ops_remaining() >= STATION_OPS + COMMAND_OPS * commands + CHANGE_OPS * plan.change_count
		+ POST_OPS * plan.posts.len()
}

// Whether the plan has nothing to build, because the station is there already.
function is_station_finished(plan)
{
	return plan.lines.len() == 0 && plan.platforms == 0 && plan.signals.len() == 0 && plan.change_count == 0
}

// What building the planned station costs, in 1/100 credits.
function station_cost(plan)
{
	if (is_station_finished(plan)) {
		return 0
	}
	local cost = plan.change_count * command_x.slope_get_price(slope.flat)
		+ (plan.platforms + plan.temporary.len()) * plan.platform.get_cost()
		+ plan.temporary.len() * REMOVE_STOP_COST
	cost += plan.signal_cost + posts_price(plan.posts)
	local dirs = plan.layout.dirs
	// nothing is cleared on a track end that is left out
	foreach (key, price in plan.clearing) {
		if (key in dirs) cost += price
	}
	local rails = plan.rails
	local price = plan.rail.get_cost()
	local name = plan.rail.get_name()
	local missing = dirs.len()
	local same = true
	foreach (key, rail in rails) {
		if (key in dirs) missing--
		if (rail.get_desc().get_name() != name) same = false
	}
	// The player's track stays if it is of the same kind, and the other tiles get a new one.
	if (same) return cost + missing * price
	local current = {}
	foreach (key, rail in rails) {
		current[key] <- rail.get_desc()
	}
	foreach (line in plan.lines) {
		local step = line.a.x == line.b.x ? ROW : 1
		for (local key = line.a.key; key <= line.b.key; key += step) {
			cost += lay_cost(current, key, plan.rail, true)
		}
	}
	return cost
}

// Build the station that plan_station worked out.
// Returns null, or an error message.
function build_station(player, plan)
{
	if (is_station_finished(plan)) {
		return null
	}
	local ox = plan.ox
	local oy = plan.oy
	// The game treats posts as a kind of track, and does not reshape a tile with them.
	local err = plan.posts.len() ? remove_posts(player, plan.posts) : null
	if (err) return err
	// Once a tile has its track, it is fixed, so the land comes first.
	err = change_station_land(player, plan)
	if (err != null) {
		return err
	}
	local height = plan.height
	// Only a track end can be at another height, as a ramp or as the track of the next block.
	local end_zs = {}
	foreach (end in plan.layout.ends) {
		end_zs[end.key] <- plan.zs[end.key]
	}
	foreach (end in plan.level_ends) {
		end_zs[end.key] = height
	}
	// Moving these costs fewer operations than making new ones for every command.
	local pos = tile_x(0, 0, height)
	local end = coord3d(0, 0, 0)
	local rail = plan.rail
	local build_way = command_x.build_way
	foreach (line in plan.lines) {
		local a = line.a
		local b = line.b
		pos.x = ox + a.x
		pos.y = oy + a.y
		pos.z = a.key in end_zs ? end_zs[a.key] : height
		end.x = ox + b.x
		end.y = oy + b.y
		end.z = b.key in end_zs ? end_zs[b.key] : height
		err = build_way(player, pos, end, rail, true)
		if (err) return err
	}
	pos.z = height
	if (plan.platforms > 0) {
		local platform = plan.platform
		local build = command_x.build_station
		// The first row, then the temporary platforms, which join it, and then the second row,
		// which joins them. Removing them does not split the station.
		foreach (row in [plan.layout.rows[0], plan.temporary, plan.layout.rows[1]]) {
			foreach (spot in row) {
				pos.x = ox + spot.x
				pos.y = oy + spot.y
				if (err = build(player, pos, platform)) return err
			}
		}
		local remover = command_x(tool_remover)
		foreach (spot in plan.temporary) {
			pos.x = ox + spot.x
			pos.y = oy + spot.y
			err = remover.work(player, pos)
			if (err) return err
		}
	}
	// The temporary platforms are gone, so removing them cannot remove a signal.
	local build_sign_at = command_x.build_sign_at
	foreach (signal in plan.signals) {
		local spot = signal.spot
		pos.x = ox + spot.x
		pos.y = oy + spot.y
		pos.z = spot.pre ? end_zs[spot.key] : height
		local kind = signal.kind
		for (local i = spot.calls; i > 0; i--) {
			if (err = build_sign_at(player, pos, kind)) return err
		}
	}
	return null
}

// Build the station in the block at (ox,oy), if it can be built.
// Returns null, or a message for the news line.
function click_station(player, ox, oy, turned)
{
	save_operations()
	local plan = plan_in_one_go(@(last) plan_station(player, ox, oy, turned), has_station_operations)
	return typeof plan == "table" ? build_station(player, plan) : plan
}

// Mark the track tiles of the station in the block at (ox,oy), and build nothing.
// Returns a message for the news line: about what the station costs, or why it cannot be built.
// The result is null if the tool stays silent about that.
function preview_station(player, ox, oy, turned)
{
	save_operations()
	local plan = design_station(player, ox, oy, turned)
	if (typeof plan != "table") {
		return plan
	}
	outline = []
	foreach (key, d in plan.layout.dirs) {
		outline.append(square_x(ox + key % ROW - 1, oy + key / ROW - 1).get_ground_tile())
	}
	mark_outline()
	return "Train station: about " + credits_text(station_cost(plan))
}

// The game calls this for a click on the tile at pos. There is no second click, see
// is_valid_pos. With Shift, the station is turned by 90 degrees. With Ctrl, or Command on a
// Mac, it only shows a preview.
// This always returns null, because the game shows any other result in a window. Messages
// go to the news line.
function do_work(player, pos, end, keys)
{
	local ox = block_start(pos.x)
	local oy = block_start(pos.y)
	outline = null
	local turned = (keys & shift_pressed) != 0
	local text = keys & ctrl_pressed ? preview_station(player, ox, oy, turned) : click_station(player, ox, oy, turned)
	show_refusal(player, text, ox, oy)
	return null
}

// The game calls this all the time while the tool is selected. Works the layouts out before the
// first click needs them. This replaces the function of shared.nut.
function step()
{
	restore_outline()
	prepare_station(false)
	prepare_station(true)
}
