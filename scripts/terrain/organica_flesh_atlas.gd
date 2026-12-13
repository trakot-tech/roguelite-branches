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
	# Lips keep paired silhouettes. Fill uses fewer, wider banks so the
	# contour's relief is distinct from the shape of the surrounding mass.
	var bank_width: float = 7.0 if role == Role.FILL else 4.0
	var bank: int = floori(float(pair_x + floori(world_cell.y * 0.25)) / bank_width)
	var stratum: int = floori(float(world_cell.y - floori(wave * 0.375)) / 6.0)
	var group: int = floori(bank * 0.25)
	# Stable, aperiodic at room scale, no RNG, no checkerboard. Each local
	# group visits all four variants without a fixed 0,1,2,3 stripe cycle.
	var mixed: int = _bank_mix(group, stratum)
	var offset: int = (mixed >> 12) & 3
	var ordering: int = 1 if ((mixed >> 15) & 1) == 0 else 3
	var variant: int = posmod(offset + bank * ordering, 4)
	return Vector2i(2 * variant + posmod(world_cell.x, 2), role)


static func _bank_mix(group: int, stratum: int) -> int:
	# Bounded integer mixing: stable on both 32- and 64-bit Godot targets.
	var n: int = posmod(group * 4093 + stratum * 6151, 1048576)
	n = ((n ^ (n >> 9)) * 7919) & 1048575
	return ((n ^ (n >> 7)) * 8191) & 1048575
