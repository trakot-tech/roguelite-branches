extends RefCounted
## Captures 06 / 07: actual solo arena, genuine gameplay hit and passages.
## Setup (room/feet/camera) is controlled; no synthetic map or health mutation.
const HEART_ROOM := 11
const NEIGHBOR := 0
const EPS := 5.0

func run(stage: Node) -> bool:
	var a: TestArena = stage.arena
	if a == null or a.world.world_seed != 51803 or a.organica == null:
		return _fail("expected seeded actual Organica scene")
	if not await _heart(stage, a):
		return false
	return await _map(stage, a)

func _heart(stage: Node, a: TestArena) -> bool:
	if not stage.closeup_room(HEART_ROOM):
		return _fail("could not load actual heart room")
	var m: OrganicaBlockMount = a.organica_block_mount
	var h := a.local_hero()
	if m == null or h == null or m.stream.focus() != HEART_ROOM:
		return _fail("missing authentic heart room focus")
	var seam := _physical_seam(m)
	if seam.is_empty():
		return _fail("canonical 11→0 horizontal seam absent")
	var c := _living_heart(m, HEART_ROOM)
	if c == null or not c.block_visible_scars or c.health.max_hp != 600 or c.health.hp != 600:
		return _fail("staged body is not initial healthy vivid heart")
	var heart_id := c.get_instance_id()
	var hero_id := h.get_instance_id()
	h.use_device_input = false
	h.health.grant_invulnerability(10.0)
	var direction: float = seam["direction"]
	_stage_feet(h, seam["feet"])
	await stage.frames(15)
	if not h.is_on_floor():
		return _fail("fixture before the seam did not settle on actual terrain")
	# Position du coeur stabilisée pour l'image, mais coup et soin passent
	# bien par ses méthodes et le vrai changement de salle.
	var was_processing := c.is_physics_processing()
	c.set_physics_process(false)
	c.phase = Enemy.Phase.RECOVERY
	if not c.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, 504, &"cb42_visual_test"), h) \
			or c.health.hp != 96 or a.organica.heart_hp(HEART_ROOM, 600) != 600:
		return _fail("living heart did not accept actual nonlethal impact")
	var from := h.global_position
	h.intent.move = direction
	if not await _wait_room(stage, m, NEIGHBOR, 80):
		h.intent.move = 0.0
		return _fail("movement never crossed physical seam out")
	var dx := (h.global_position.x - from.x) * direction
	if not is_instance_valid(c) or c.get_instance_id() != heart_id or c.health.hp != 348 \
			or OrganicaHeart.scar_tier(c.health.hp, c.health.max_hp) != 1 or dx < 30.0:
		h.intent.move = 0.0
		return _fail("departure did not preserve the injured heart and one retained scar")
	await stage.frames(8)
	var back := h.global_position
	h.intent.move = -direction
	var returned := await _wait_room(stage, m, HEART_ROOM, 80)
	h.intent.move = 0.0
	if not returned or not is_instance_valid(c) or c.get_instance_id() != heart_id or h.get_instance_id() != hero_id \
			or (back.x - h.global_position.x) * direction < 30.0 or c.health.hp != 348 \
			or a.organica.heart_hp(HEART_ROOM, 600) != 348:
		return _fail("actual return did not preserve the same heart, wound and body")
	# Composition only after both physical crossings: a safe grounded point
	# beside the live heart, no remount, no HP/model change.
	var near := _close_foot(m, c)
	if not near.is_finite():
		return _fail("no close grounded view within the real heart room; heart=%s, hero=%s" %
			[c.global_position, h.global_position])
	_stage_feet(h, near)
	await stage.frames(22)
	if not h.is_on_floor() or h.global_position.distance_to(near) > EPS or not c.is_alive() \
			or c.health.hp != 348 or not c.block_visible_scars or not _framed(h, c):
		c.set_physics_process(was_processing)
		return _fail("heart or hero not legibly framed, or final wound changed")
	print("CB42 06 heart ", c.health.hp, "/600, tier1, room11→0→11; out ", dx,
		"px, heart/hero distance ", h.global_position.distance_to(c.global_position), "px")
	var shot: bool = await stage.capture("06_coeur_blesse.png",
		"Cœur d’Organica dans la salle 11 après un aller-retour à pied : 348/600 PV, une fissure conservée.")
	if is_instance_valid(c):
		c.set_physics_process(was_processing)
	return shot

func _map(stage: Node, a: TestArena) -> bool:
	var plan: Dictionary = a.organica.to_dict()["plan"]
	var links: Dictionary = {}
	for l: Dictionary in plan["links"]:
		var kind: StringName = l["kind"]
		if kind in [&"shortcut", &"valve"] and not links.has(kind):
			links[kind] = l
	if not links.has(&"shortcut") or not links.has(&"valve"):
		return _fail("plan lacks shortcut or valve")
	# Stage only the source of each traversal. InputMap+real SectorGate do
	# the traversing, the normal observation hooks discover both endpoints.
	for kind: StringName in [&"shortcut", &"valve"]:
		var link: Dictionary = links[kind]
		if not stage.closeup_room(link["from"]):
			return _fail("cannot stage actual portal source %s" % kind)
		if not await _hold_portal(stage, a, link["to"]):
			return _fail("real %s did not traverse through held InputMap action" % kind)
	var h := a.local_hero()
	var m: OrganicaBlockMount = a.organica_block_mount
	if m == null or h == null:
		return _fail("missing real post-portal mount or hero")
	var target: int = links[&"valve"]["to"]
	h.use_device_input = false
	h.health.grant_invulnerability(10.0)
	var on_ground := m.recovery_foot(target, h.global_position)
	if on_ground.is_finite() and h.global_position.distance_to(on_ground) > EPS:
		_stage_feet(h, on_ground) # optional in-room composition only
	await stage.frames(18)
	var hud_map := a.hud.organica_minimap
	if not is_instance_valid(hud_map) or not hud_map.is_visible_in_tree() or not h.is_on_floor() or not _framed(h, h):
		return _fail("map or grounded hero not actually visible")
	var projection: Dictionary = hud_map._projection
	var confirmed_shortcuts := 0
	var confirmed_out := 0
	var confirmed_in := 0
	var focused := false
	for row: Dictionary in projection.get("rooms", []):
		focused = focused or (row.get("id") == target and row.get("current", false))
	for p: Dictionary in projection.get("portals", []):
		if p.get("unknown", false) or p.get("uncertain", false):
			continue
		if p.get("kind") == &"shortcut":
			confirmed_shortcuts += 1
		elif p.get("kind") == &"valve" and p.get("direction", Vector2i.ZERO) != Vector2i.ZERO:
			confirmed_out += 1 if p.get("endpoint") == &"out" else 0
			confirmed_in += 1 if p.get("endpoint") == &"in" else 0
	if not projection.get("block_portals", false) or not focused or confirmed_shortcuts < 2 or confirmed_out < 1 or confirmed_in < 1:
		return _fail("HUD's own map lacks confirmed linked rings, both directed valve ends or present room")
	print("CB42 07 confirmed shortcut ends ", confirmed_shortcuts, ", valve out/in ", confirmed_out, "/", confirmed_in, ", focus ", target)
	return await stage.capture("07_minimap_explore.png",
		"Minicarte réelle : raccourci confirmé par deux anneaux, valve confirmée et flèche directionnelle, salle occupée par le héros.")

func _hold_portal(stage: Node, a: TestArena, destination: int) -> bool:
	var h := a.local_hero()
	var g := a.gate_by_id(StringName("organica_%d" % destination))
	if h == null or g == null or not g.visible or not g.is_open:
		return false
	var visit := a.sector_version
	h.use_device_input = true
	h.health.grant_invulnerability(10.0)
	var at := Vector2(g.rect().get_center().x, g.rect().end.y - 0.15)
	_stage_feet(h, at)
	await stage.frames(12)
	if not h.is_on_floor() or not g.contains(h) or a.sector_version != visit:
		return false
	Input.action_press("interact")
	for index: int in 65:
		await stage.frames(1)
		if a.sector_version != visit:
			Input.action_release("interact")
			var m: OrganicaBlockMount = a.organica_block_mount
			return a.sector_version == visit + 1 and m != null and m.stream.focus() == destination
	Input.action_release("interact")
	return false

func _wait_room(stage: Node, m: OrganicaBlockMount, id: int, maximum: int) -> bool:
	for i: int in maximum:
		await stage.frames(1)
		if not is_instance_valid(m):
			return false
		if m.stream.focus() == id:
			return true
	return false

func _physical_seam(m: OrganicaBlockMount) -> Dictionary:
	for link: Dictionary in m.layout["links"]:
		var p: Array = link.get("path", [])
		if p.size() != 2 or p[0].y != p[1].y or absi(p[1].x - p[0].x) != 1 or str(link["kind"]) in ["shortcut", "valve", "exit"]:
			continue
		if link["from"] == NEIGHBOR and link["to"] == HEART_ROOM:
			p = [p[1], p[0]]
		elif link["from"] != HEART_ROOM or link["to"] != NEIGHBOR:
			continue
		var d := float(p[1].x - p[0].x)
		return {"direction":d, "feet":OrganicaGridTerrain.cell_origin(p[0]) + Vector2(448.0 if d > 0 else 64.0, 157.0)}
	return {}

func _close_foot(m: OrganicaBlockMount, c: OrganicaHeart) -> Vector2:
	for side: float in [-1.0, 1.0]:
		var aim := c.global_position + Vector2(side * 68.0, 0)
		var feet := m.recovery_foot(HEART_ROOM, aim)
		var distance := feet.distance_to(c.global_position)
		if feet.is_finite() and distance >= 42.0 and distance <= 105.0 and absf(feet.y - c.global_position.y) < 14.0:
			return feet
	# Le secours de jeu écarte très largement toute bête. Après les autres
	# clichés, les monstres ont pu circuler : pour le seul cadrage, chercher
	# un appui physique réel sans imposer cette distance de sauvegarde.
	var variant: int = m.model.room_definition(HEART_ROOM)["room_terrain"]["passage"]
	var best := Vector2.INF
	var best_score := INF
	var crowd := m.zone_actors(HEART_ROOM).get_children()
	for cell: Vector2i in m.stream.footprint(HEART_ROOM):
		var grid := OrganicaGridTerrain.cell_grid(m._geometry, cell, variant)
		if grid == null:
			continue
		var base := OrganicaGridTerrain.cell_origin(cell)
		for y: int in range(4, grid.height):
			for x: int in range(2, grid.width - 2):
				var local := Vector2(x * TerrainGrid.CELL + 4, y * TerrainGrid.CELL)
				var feet := base + local
				var distance := feet.distance_to(c.global_position)
				if distance < 45.0 or distance > 130.0 or absf(feet.y - c.global_position.y) >= 38.0:
					continue
				var free := true
				for body: Node in crowd:
					if body is Enemy and body.is_alive() and feet.distance_to(body.global_position) < 24.0:
						free = false
						break
				var score := absf(distance - 68.0)
				if free and score < best_score and OrganicaBlockPortal._stands_on(grid, local):
					best = feet
					best_score = score
	return best

func _living_heart(m: OrganicaBlockMount, room: int) -> OrganicaHeart:
	var zone := m.zone_actors(room)
	if zone != null:
		for node: Node in zone.get_children():
			if node is OrganicaHeart and node.is_alive():
				return node
	return null

func _stage_feet(h: Hero, p: Vector2) -> void:
	h.global_position = p - Vector2(0, 0.2)
	h.velocity = Vector2.ZERO

func _framed(h: Hero, c: Node2D) -> bool:
	var view := h.get_viewport_rect().grow(-10.0)
	return view.has_point(h.get_global_transform_with_canvas().origin + Vector2.UP * 14.0) \
		and view.has_point(c.get_global_transform_with_canvas().origin + Vector2.UP * 20.0)

func _fail(reason: String) -> bool:
	push_error("CB42 photos 06/07: " + reason)
	return false
