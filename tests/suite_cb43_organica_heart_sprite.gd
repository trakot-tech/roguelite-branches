extends RefCounted

func run(t: Node) -> void:
	var poses: Array[int] = []
	for seconds: float in [0.0, 0.21, 0.31, 0.42, 0.55, 0.64, 0.75, 0.90, 1.60, 1.8, 2.01]:
		poses.append(OrganicaHeart._beat_frame(seconds))
	t.check(poses == [0, 1, 2, 0, 1, 3, 2, 0, 0, 0, 1],
		"CB43 cœur : deux battements courts, quatre dessins, puis repos de presque une seconde")
	var all_in_atlas := true
	for seconds: float in [0.0, 0.21, 0.31, 0.64, 38.64]:
		var source := OrganicaHeart._beat_source(seconds)
		all_in_atlas = all_in_atlas and source.size == Vector2(64, 64) \
			and source.position.y == 0.0 and fmod(source.position.x, 64.0) == 0 \
			and Rect2(Vector2.ZERO, Vector2(256, 64)).encloses(source)
	t.check(all_in_atlas and OrganicaHeart._beat_frame(INF) == 0,
		"CB43 cœur : source alignée et bornée, pas de trame hors image")

	var previous_cache := OrganicaHeart._beat_asset
	var previous_lookup := OrganicaHeart._beat_asset_looked_up
	var previous_enabled := SpriteArt.enabled
	SpriteArt.enabled = true
	var heart := OrganicaHeart.new()
	t.add_child(heart)
	heart.set_physics_process(false)
	var initial_state := heart.net_state().duplicate(true)
	var fixture := _texture(Vector2i(256, 64))
	t.check(OrganicaHeart._beat_sheet_compatible(fixture)
		and not OrganicaHeart._beat_sheet_compatible(_texture(Vector2i(64, 256)))
		and not OrganicaHeart._beat_sheet_compatible(_texture(Vector2i(255, 64)))
		and not OrganicaHeart._beat_sheet_compatible(null),
		"CB43 cœur : seule une planche 4×1 64px est compatible")
	OrganicaHeart._beat_asset_looked_up = true
	OrganicaHeart._beat_asset = fixture
	t.check(heart._block_beat_texture() == null and heart.net_state() == initial_state,
		"CB43 cœur : même une texture disponible ne change pas OFF")
	heart.block_visible_scars = true
	t.check(heart._block_beat_texture() == fixture and heart.health.hp == initial_state["hp"]
		and heart.body_size == initial_state["bs"] and int(heart.phase) == initial_state["ph"],
		"CB43 cœur : ON utilise l'atlas sans modifier taille physique, phase ni PV")
	SpriteArt.enabled = false
	t.check(heart._block_beat_texture() == null and heart.block_visible_scars,
		"CB43 cœur : toggle graphique revient aux formes en gardant les cicatrices ON")
	SpriteArt.enabled = true
	OrganicaHeart._beat_asset = null
	OrganicaHeart._beat_asset_looked_up = true
	t.check(heart._block_beat_texture() == null and heart.block_visible_scars,
		"CB43 cœur : fallback si planche absente, pas de perte de l'opt-in cicatrices")
	OrganicaHeart._beat_asset_looked_up = false
	var real := heart._block_beat_texture()
	# Avant livraison d'illustration, le repli est le chemin produit réel.
	var declared := ResourceLoader.exists(OrganicaHeart.BEAT_SHEET, "Texture2D")
	t.check((declared and OrganicaHeart._beat_sheet_compatible(real)) or (not declared and real == null),
		"CB43 cœur : vrai chemin de ressource compatible s'il est livré, repli sinon")
	OrganicaHeart._beat_asset = previous_cache
	OrganicaHeart._beat_asset_looked_up = previous_lookup
	SpriteArt.enabled = previous_enabled
	heart.queue_free()


func _texture(size: Vector2i) -> ImageTexture:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(image)
