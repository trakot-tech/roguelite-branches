extends RefCounted
## Visual-only Organica pilot. The layout is eight columns of 8 px
## (four paired variants) by four rows of 8 px (surface, fill, ceiling, platform).
const PIXEL_SIZE := Vector2i(64, 32)
const CELL_SIZE := Vector2i(8, 8)
enum Role { SURFACE, FILL, CEILING, PLATFORM }


static func supports(texture: Texture2D) -> bool:
	return texture != null and Vector2i(texture.get_size()) == PIXEL_SIZE


static func make_source(texture: Texture2D) -> TileSetAtlasSource:
	if not supports(texture):
		return null
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = CELL_SIZE
	for y: int in 4:
		for x: int in 8:
			source.create_tile(Vector2i(x, y))
	return source


static func exposed_role(solid: bool, platform: bool, open_above: bool, open_below: bool) -> int:
	if platform:
		return Role.PLATFORM
	if not solid:
		return -1
	if open_above:
		return Role.SURFACE
	return Role.CEILING if open_below else Role.FILL


static func atlas_cell(world_cell: Vector2i, role: int) -> Vector2i:
	var pair_x: int = floori(world_cell.x * 0.5)
	var phase: int = posmod(pair_x, 32)
	var wave: int = mini(phase, 32 - phase)
	# Broad, asymmetric banks following a shallow zigzag. Stable across
	# mounts/refresh; never pick an independent random variant per tile.
	var bank: int = floori(float(pair_x + floori(world_cell.y * 0.25)) / 5.0)
	var stratum: int = floori(float(world_cell.y - floori(wave * 0.375)) / 6.0)
	var variant: int = posmod(bank + stratum * 3, 4)
	return Vector2i(2 * variant + posmod(world_cell.x, 2), role)
