// Builds one block of the grid. grids.md describes the layout.
// Shared by the grid tools: each tool.nut includes this file.

// Neighbouring blocks share their outer road, so blocks repeat every 12 tiles.
const GRID_STEP = 12

grid_road_xs <- [0, 6, 12]
grid_road_ys <- [0, 3, 6, 9, 12]

// Build the block that the tile at pos belongs to.
// Returns null, or an error message.
function build_grid_block(player, pos)
{
	local ox = pos.x / GRID_STEP * GRID_STEP
	local oy = pos.y / GRID_STEP * GRID_STEP
	if (!square_x(ox + GRID_STEP, oy + GRID_STEP).is_valid()) {
		return "The grid block does not fit on the map"
	}
	local tile = @(x, y) square_x(ox + x, oy + y).get_ground_tile()

	// the road last built with the normal road tool
	local road = way_desc_x.get_default_way_desc(wt_road)

	foreach (x in grid_road_xs) {
		local err = command_x.build_road(player, tile(x, 0), tile(x, GRID_STEP), road, true, true)
		if (err != null) {
			return err
		}
	}
	foreach (y in grid_road_ys) {
		local err = command_x.build_road(player, tile(0, y), tile(GRID_STEP, y), road, true, true)
		if (err != null) {
			return err
		}
	}
	return null
}
