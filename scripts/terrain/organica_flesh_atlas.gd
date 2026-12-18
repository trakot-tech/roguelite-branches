extends RefCounted
## Visual-only Organica terrain. The layout is eight columns of 8 px
## (four paired variants) by four rows of 8 px (surface, fill, ceiling, platform).
const PIXEL_SIZE := Vector2i(64, 32)
const CELL_SIZE := Vector2i(8, 8)
enum Role { SURFACE, FILL, CEILING, PLATFORM }
enum Finish { NATURAL, FOLD, SHADE, LEFT_WALL, RIGHT_WALL, LEFT_CORNER, RIGHT_CORNER, NARROW }
const INK: Array[Color] = [
	Color.WHITE, Color("#f0cad8"), Color("#cba8b5"), Color("#c99eaa"),
	Color("#d2b3c5"), Color("#f7d1d2"), Color("#f3c4d2"), Color("#dfbcc7"),
]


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
			var coord := Vector2i(x, y)
			source.create_tile(coord)
			for id: int in range(1, INK.size()):
				source.create_alternative_tile(coord, id)
				source.get_tile_data(coord, id).modulate = INK[id]
	return source


static func exposed_role(solid: bool, platform: bool, open_above: bool, open_below: bool) -> int:
	if platform:
		return Role.PLATFORM
	if not solid:
		return -1
	if open_above:
		return Role.SURFACE
	return Role.CEILING if open_below else Role.FILL


## Domain separation: lip silhouettes stay paired in world space, while
## folds under them drift with depth instead of repeating a fixed sine wave.
static func atlas_cell(world_cell: Vector2i, role: int, finish: int = Finish.NATURAL) -> Vector2i:
	var pair_x := floori(float(world_cell.x) / 2.0)
	var stratum := floori(float(world_cell.y) / (5.0 if role == Role.FILL else 3.0))
	var domain := floori(float(pair_x) / 7.0)
	var span := 2 + (_mix(domain, stratum, role, 97) % 4)
	var half_i: int = int(posmod(pair_x, 7) >= span)
	var bank := _mix(domain, stratum, role, 1871) & 3
	if half_i == 1:
		bank = posmod(bank + 1 + (_mix(domain, stratum, role, 5179) % 3), 4)
	# Paint exposed shapes from distinct palettes of the authored atlas.
	# Non-edge pairs still share an unbroken silhouette and ink.
	if finish == Finish.LEFT_CORNER or finish == Finish.RIGHT_CORNER:
		bank = (bank & 2) + int(finish == Finish.RIGHT_CORNER)
	elif finish == Finish.NARROW:
		bank = 3
	return Vector2i(2 * bank + posmod(world_cell.x, 2), role)


static func finish_for(cell: Vector2i, role: int, open_left: bool, open_right: bool) -> int:
	if role != Role.PLATFORM:
		if open_left and open_right:
			return Finish.NARROW
		if open_left:
			return Finish.LEFT_WALL if role == Role.FILL else Finish.LEFT_CORNER
		if open_right:
			return Finish.RIGHT_WALL if role == Role.FILL else Finish.RIGHT_CORNER
	var pair_x := floori(float(cell.x) / 2.0)
	var base := _mix(floori(float(pair_x) / 3.0), floori(float(cell.y) / 5.0), role, 10781)
	if base % 7 < 2:
		return Finish.SHADE
	return Finish.FOLD if base % 7 < 4 else Finish.NATURAL


static func _mix(x: int, y: int, role: int, salt: int) -> int:
	# Positive integer, deterministic on Web, PC and co-op; no camera/clock.
	var n: int = (x * 73856093 ^ y * 19349663 ^ (role + salt) * 83492791) & 2147483647
	n = ((n ^ (n >> 15)) * 1160201) & 2147483647
	return n ^ (n >> 11)
