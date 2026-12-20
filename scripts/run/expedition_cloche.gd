class_name ExpeditionCloche
extends Node2D
## Maquette fonctionnelle solo : jamais montée sur la partie normale ou par le réseau.
const BELL_X := 112.0
const BELL_REACH := 25.0
const BELL_OBJECTIVE_SECONDS := 3.5
const BELL_HALO_EDGE := Color(1.0, 0.79, 0.24, 0.92)
const FLOOR_Y := 320.0
const RETURN_X := 39.0
const ROOT_X := 58.0
const FACADE := preload("res://art/expedition/cabane_facade.png")
const CABANE := preload("res://art/expedition/cabane_sonneur.png")
const PREDATEUR := preload("res://scenes/enemies/cabane_predateur.tscn")
const SONNEUR := preload("res://art/expedition/predateur/sonneur.png")
const ART_ORIGIN := Vector2(59, 216)
# Centre du seuil visible : x45 dans cabane_facade.png.
const DOOR_WEST_X := 113.0
const FACADE_ORIGIN := Vector2(68, FLOOR_Y - 108)
const DOOR_REACH := 17.0
const DOOR_OUT_X := 392.0
const LEFT_OUT_X := 72.0
const EXIT_HINT_REACH := 14.0
const LEFT_IN_X := 80.0
const CABANE_SHIFT := 208.0
const FISSURE_X := 140.0
const LOUP_STOP_X := 266.0
const SUNRISE_SECONDS := 2.8
const LEGACY_CYCLE_SECONDS := 180.0 # validation des sauvegardes v1, plus d’horloge en jeu
const SAVE_PATH := "user://expedition_cloche_essai.sav"
const SAVE_KIND := "expedition_cloche_essai"
const SAVE_VERSION := 2

static func valid_day(data: Dictionary) -> bool:
	if data.get("bell") != true:
		return false
	if data.get("version") == SAVE_VERSION:
		return true
	var value: Variant = data.get("clock", null)
	return data.get("version") == 1 \
		and (value is float or value is int) and is_finite(float(value)) \
		and float(value) >= 0.0 and float(value) < LEGACY_CYCLE_SECONDS

static func read_day(path: String) -> Dictionary:
	return {} if path.is_empty() else SaveStore.read(path, SAVE_KIND, valid_day)

## Jeu normal (décision du joueur, 19/12) : l'état vit dans le dossier de la partie (profil/monde), pas à part.
const WORLD_FILE := "expedition_cloche.sav"
## Témoin écrit au premier lancement d'un monde neuf : il reste de nuit même après une mort ou un retour.
const NIGHT_FILE := "expedition_cloche_nuit.sav"
const NIGHT_KIND := "expedition_cloche_nuit"

## Ancien monde déjà avancé (expédition achevée ou chef de palier vaincu) : il n'est pas renvoyé de nuit.
static func world_has_progress(dir: String) -> bool:
	if dir.is_empty():
		return false
	var d := SaveStore.read(SaveStore.world_path(dir), "monde")
	var w: Variant = d.get("world", {})
	if not w is Dictionary:
		return false
	return int(w.get("expeditions_completed", 0)) > 0 or int(w.get("tier_boss_defeats", 0)) > 0

## Lecture seule (avant _ready) : vrai si ce dossier de partie est déjà de jour.
static func day_at_start(dir: String) -> bool:
	if dir.is_empty():
		return false
	if not read_day(dir.path_join(WORLD_FILE)).is_empty():
		return true
	if FileAccess.file_exists(dir.path_join(NIGHT_FILE)):
		return false
	return world_has_progress(dir)

static func save_day(path: String) -> bool:
	if path.is_empty():
		return false
	return SaveStore.write(path, SAVE_KIND, {"version": SAVE_VERSION, "bell": true})

enum Phase { PREDATEUR, CLOCHE, AUBE, JOUR }
var phase: Phase = Phase.PREDATEUR
var elapsed := 0.0
var rang := 0
var _bell_objective_left := 0.0
var held := true
var decor_only := false
var foe: Enemy
var corps: Sprite2D
var roots: CollisionShape2D
var interior := false
var _terrain_views: Array[CanvasItem] = []
var _lamp_clock := 0.0

func _ready() -> void:
	z_index = -1
	if decor_only:
		return # Contrechamp de la cheminée : aucun acteur, collision ou état de quête.
	var body := StaticBody2D.new()
	body.collision_layer = Combat.WORLD_MASK
	body.collision_mask = 0
	body.position = Vector2(ROOT_X - position.x, FLOOR_Y - 170)
	roots = CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(16, 340)
	roots.shape = shape
	body.add_child(roots)
	add_child(body)
	corps = Sprite2D.new()
	corps.name = "SonneurAuSol"
	corps.texture = SONNEUR
	corps.centered = false
	corps.position = Vector2(178, FLOOR_Y - SONNEUR.get_height())
	corps.visible = false
	add_child(corps)

## Ne masque que le rendu pendant la visite intérieure : collisions, ennemis et trajet restent actifs.
func bind_forest_views(level: Node2D) -> void:
	for child in level.get_children():
		if child != self and child is CanvasItem and child.visible:
			_terrain_views.append(child)

var _visitor_feet := Vector2(INF, INF)

func update_view(feet: Vector2) -> void:
	_visitor_feet = feet
	var local_x := to_local(feet).x
	if interior and (local_x < LEFT_OUT_X or local_x > DOOR_OUT_X):
		_set_interior(false)

func door_available(feet: Vector2) -> bool:
	var local := to_local(feet)
	return not interior and absf(local.y - FLOOR_Y) <= 12.0 \
		and absf(local.x - DOOR_WEST_X) <= DOOR_REACH

func _set_interior(next: bool) -> void:
	if next == interior:
		return
	interior = next
	corps.visible = interior
	if is_instance_valid(foe):
		foe.visible = interior
		foe.set_physics_process(interior)
	for visual in _terrain_views:
		if is_instance_valid(visual):
			visual.visible = not interior
	queue_redraw()

func mount_predator(actors: Node2D) -> void:
	if phase != Phase.PREDATEUR:
		return
	# Rencontre dédiée de l'essai, jamais enregistrée chez les chefs de région.
	var proxy: Enemy = PREDATEUR.instantiate()
	proxy.position = actors.to_local(to_global(Vector2(212, FLOOR_Y)))
	proxy.set("encounter_offset_x", global_position.x)
	proxy.visible = interior
	proxy.set_meta(&"cloche_predateur_essai", true)
	foe = proxy
	proxy.defeated.connect(_on_defeat)
	actors.add_child(proxy)
	proxy.set_physics_process(interior)

func _on_defeat(enemy: Enemy) -> void:
	if phase == Phase.PREDATEUR and enemy == foe:
		phase = Phase.CLOCHE
		_bell_objective_left = BELL_OBJECTIVE_SECONDS
		queue_redraw()

func advance(delta: float, feet: Vector2, interact: bool) -> bool:
	update_view(feet)
	_lamp_clock += delta
	var edge := interact and not held
	held = interact
	if edge and door_available(feet):
		_set_interior(true)
	elif edge and bell_available(feet):
		_ring_now()
	_tick_phase(delta)
	queue_redraw()
	return at_return(feet)

func _ring_now() -> void:
	phase = Phase.AUBE
	rang += 1
	elapsed = 0.0
	_ring()

func _tick_phase(delta: float) -> void:
	_bell_objective_left = maxf(0.0, _bell_objective_left - delta) if phase == Phase.CLOCHE else 0.0
	if phase == Phase.AUBE:
		elapsed += delta
		if elapsed >= SUNRISE_SECONDS:
			phase = Phase.JOUR
			roots.set_deferred("disabled", true)

func at_return(feet: Vector2) -> bool:
	return phase == Phase.JOUR and feet.x < RETURN_X and absf(feet.y - FLOOR_Y) < 18.0

# --- Jeu à deux (décision du joueur, 20/12) : l'hôte seul fait avancer la cabane ---------------------------
## L'intérieur est une seule pièce pour l'équipe : entrer ou sortir y emmène les deux héros (l'arène les replace).
var _held_by_slot: Dictionary = {}
const TEAM_FAR_OUT := 64.0

## visitors : [[emplacement, pieds, interaction maintenue]] des héros présents et vivants.
## Retour : {"enter": bool, "exit_side": -1|0|1, "leave": toute l'équipe au retour, "some_leave": au moins un}.
func team_advance(delta: float, visitors: Array, viewer_feet: Vector2) -> Dictionary:
	var result := {"enter": false, "exit_side": 0, "leave": not visitors.is_empty(), "some_leave": false}
	_visitor_feet = viewer_feet
	_lamp_clock += delta
	for v: Array in visitors:
		var slot: int = v[0]
		var feet: Vector2 = v[1]
		var interact: bool = v[2]
		var edge := interact and not bool(_held_by_slot.get(slot, true))
		_held_by_slot[slot] = interact
		if edge and door_available(feet):
			_set_interior(true)
			result["enter"] = true
		elif edge and bell_available(feet):
			_ring_now()
	if interior and not result["enter"]:
		# À deux : on sort quand toute l'équipe est dehors, ou quand un héros s'éloigne franchement
		# (un recul de coup près du passage ne vide jamais la pièce de l'équipier).
		var all_out := not visitors.is_empty()
		for v: Array in visitors:
			var local_x := to_local(v[1]).x
			var gap := maxf(LEFT_OUT_X - local_x, local_x - DOOR_OUT_X)
			if gap <= 0.0:
				all_out = false
			elif gap >= TEAM_FAR_OUT:
				result["exit_side"] = -1 if local_x < LEFT_OUT_X else 1
		if all_out and result["exit_side"] == 0:
			result["exit_side"] = -1 if to_local(visitors[0][1]).x < LEFT_OUT_X else 1
		if result["exit_side"] != 0:
			_set_interior(false)
	_tick_phase(delta)
	for v: Array in visitors:
		if at_return(v[1]):
			result["some_leave"] = true
		else:
			result["leave"] = false
	queue_redraw()
	return result

## Pieds de dedans, juste derrière le seuil, pour un équipier emmené par l'entrée.
func inside_feet() -> Vector2:
	return to_global(Vector2(DOOR_WEST_X + 6.0, FLOOR_Y))

## Pieds de dehors, du côté par lequel l'équipe est sortie.
func outside_feet(side: int) -> Vector2:
	return to_global(Vector2(LEFT_OUT_X - 6.0 if side < 0 else DOOR_OUT_X + 6.0, FLOOR_Y))

## État affiché chez l'invité (petit tableau dans l'instantané).
func net_state() -> Array:
	return [int(phase), rang, 1 if interior else 0, elapsed]

var _net_seen := false

func apply_net_state(state: Array, viewer_feet: Vector2) -> void:
	if state.size() != 4:
		return
	_visitor_feet = viewer_feet
	var next_rang := int(state[1])
	if _net_seen and next_rang > rang:
		_ring()
	rang = next_rang
	var next_phase := int(state[0]) as Phase
	if next_phase == Phase.JOUR and (phase != Phase.JOUR or not _net_seen) and roots != null:
		roots.set_deferred("disabled", true)
	phase = next_phase
	elapsed = float(state[3])
	_set_interior(int(state[2]) == 1)
	_net_seen = true
	queue_redraw()

func _ring() -> void:
	var sound := AudioStreamPlayer2D.new()
	sound.stream = preload("res://audio/expedition_cloche.wav")
	sound.position = Vector2(BELL_X, FLOOR_Y - 55)
	sound.volume_db = -7.0
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()

func bell_available(feet: Vector2) -> bool:
	return interior and phase == Phase.CLOCHE and to_local(feet).distance_squared_to(Vector2(BELL_X, FLOOR_Y)) <= BELL_REACH * BELL_REACH

func bell_halo_visible() -> bool:
	return bell_available(_visitor_feet)

func bell_objective_alpha() -> float:
	if not interior or phase != Phase.CLOCHE or bell_halo_visible():
		return 0.0
	return minf(1.0, _bell_objective_left * 3.0)

func prompt_for(feet: Vector2) -> String:
	if bell_available(feet):
		return InputHints.fill("{interact} Sonner la cloche")
	if door_available(feet):
		return InputHints.fill("{interact} Entrer dans la cabane")
	var local := to_local(feet)
	if interior and local.x >= LEFT_OUT_X and local.x <= LEFT_OUT_X + EXIT_HINT_REACH \
		and absf(local.y - FLOOR_Y) <= 12.0:
		return "Sortie de la cabane"
	return ""

func _draw() -> void:
	var sun := clampf(elapsed / SUNRISE_SECONDS, 0.0, 1.0)
	if not interior:
		_draw_exterior_cabane()
		if sun < 1:
			_draw_roots(sun)
		return
	# Cette plaque est ancrée au sol, à 1 px pour 1 unité : pas de plan indépendant.
	draw_rect(Rect2(-1280, -768, 3220, 1536), Color.BLACK)
	draw_texture(CABANE, ART_ORIGIN, Color(0.94, 0.94, 0.96).lerp(Color.WHITE, sun))
	_draw_interior_exit(sun)
	_draw_bell()
	_draw_flame(Vector2(140, 259), 0.0)
	# La bougie renversée du coffre ne scintille plus.

## Seuil en coupe au bord ouest, aligné sur le franchissement réel.
## Le seul morceau d'extérieur visible reste dans l'encadrement ouvert.
func _draw_interior_exit(sun: float) -> void:
	var x := LEFT_OUT_X
	var y := FLOOR_Y
	var night := Color("#233847").lerp(Color("#59666a"), sun)
	var beam := Color("#536877").lerp(Color("#d4ab75"), sun)
	# Ouverture dans le mur latéral, sans recouvrir le foyer voisin.
	draw_rect(Rect2(x - 22, y - 46, 22, 46), Color("#1b161a"))
	draw_rect(Rect2(x - 20, y - 42, 17, 40), Color("#13191c").lerp(night, sun * 0.26))
	draw_colored_polygon(PackedVector2Array([Vector2(x-20, y-19), Vector2(x-15, y-13),
		Vector2(x-12, y-14), Vector2(x-7, y-8), Vector2(x-3, y-8), Vector2(x-3, y-2),
		Vector2(x-20, y-2)]), night.darkened(0.37))
	draw_rect(Rect2(x - 18, y - 8, 8, 1), night)
	draw_rect(Rect2(x - 19, y - 46, 21, 4), Color("#49332c"))
	draw_rect(Rect2(x - 19, y - 45, 17, 1), Color("#76503a"))
	draw_rect(Rect2(x - 3, y - 42, 4, 41), Color("#3d2c28"))
	draw_rect(Rect2(x - 3, y - 37, 1, 26), beam.darkened(0.38))
	draw_rect(Rect2(x - 22, y - 3, 23, 3), Color("#332725"))
	draw_rect(Rect2(x - 19, y - 3, 17, 1), beam)
	draw_colored_polygon(PackedVector2Array([Vector2(x-8, y-2), Vector2(x, y-5),
		Vector2(x+12, y-2), Vector2(x+18, y+1), Vector2(x-5, y+1)]), Color(beam, 0.37))
	draw_rect(Rect2(x - 5, y - 1, 7, 1), Color(beam, 0.65))

## Façade sur le plan jouable : les seuils occupent les derniers pixels
## du sol, sans ressaut ni collision. L'intérieur ne dessine pas cette passe.
func _draw_exterior_cabane() -> void:
	draw_texture(FACADE, FACADE_ORIGIN)
	# Cassures ponctuelles du contact bois/terre, pas d'aplat sur le chemin.
	for segment: Vector2i in [Vector2i(79, 20), Vector2i(128, 24),
			Vector2i(178, 15), Vector2i(229, 30), Vector2i(264, 10)]:
		draw_rect(Rect2(float(segment.x), FLOOR_Y, float(segment.y), 1.0), Color(0.10, 0.075, 0.065, 0.63))
		draw_rect(Rect2(float(segment.x + 3), FLOOR_Y + 1.0, float(segment.y - 7), 1.0),
			Color(0.13, 0.09, 0.08, 0.34))
	_draw_exterior_threshold(DOOR_WEST_X, false)


func _draw_exterior_threshold(x: float, alternate: bool) -> void:
	var y := FLOOR_Y
	# Une marche de dessin seulement : le héros reste au niveau du chemin.
	draw_rect(Rect2(x - 9.0, y - 2.0, 18.0, 2.0), Color("#33241f"))
	draw_rect(Rect2(x - 7.0, y - 2.0, 14.0, 1.0), Color("#72513a"))
	draw_rect(Rect2(x - 12.0, y, 24.0, 1.0), Color(0.15, 0.10, 0.08, 0.68))
	draw_rect(Rect2(x - 9.0, y + 1.0, 18.0, 1.0), Color(0.15, 0.10, 0.08, 0.40))
	# Reflets courts et discontinus, ancrés à la porte ; pas de halo rond.
	draw_rect(Rect2(x - 5.0, y - 1.0, 10.0, 1.0), Color(0.96, 0.62, 0.24, 0.58))
	draw_rect(Rect2(x - 8.0, y, 16.0, 1.0), Color(0.90, 0.48, 0.19, 0.22))
	var shift := -1.0 if alternate else 1.0
	for fleck: Vector2i in [Vector2i(-9, 1), Vector2i(-5, 2), Vector2i(-2, 1),
			Vector2i(1, 2), Vector2i(4, 1), Vector2i(7, 3)]:
		draw_rect(Rect2(x + shift + float(fleck.x), y + float(fleck.y), 2.0, 1.0),
			Color(0.86, 0.48, 0.22, 0.28 if fleck.y < 3 else 0.15))


func _draw_bell() -> void:
	# La cloche est plus petite, mais sa zone d'interaction ne change pas.
	draw_set_transform(Vector2(BELL_X, 271) * 0.25, 0.0, Vector2(0.75, 0.75))
	var rim := Color("#a97042")
	var metal := Color("#b5844d")
	var x := BELL_X
	draw_rect(Rect2(x - 1, 266, 2, 5), Color("#5d4637"))
	draw_rect(Rect2(x - 1, 293, 2, 10), Color("#876548"))
	var silhouette := PackedVector2Array([
		Vector2(x - 4, 271), Vector2(x + 4, 271), Vector2(x + 7, 274),
		Vector2(x + 8, 283), Vector2(x + 12, 290), Vector2(x + 12, 292),
		Vector2(x - 12, 292), Vector2(x - 12, 290), Vector2(x - 8, 283),
		Vector2(x - 7, 274)])
	if bell_halo_visible():
		for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var edge := silhouette.duplicate()
			for i: int in edge.size():
				edge[i] += offset * 2.0
			draw_colored_polygon(edge, BELL_HALO_EDGE)
	draw_colored_polygon(silhouette, Color("#231a21"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 3, 273), Vector2(x + 3, 273), Vector2(x + 6, 276),
		Vector2(x + 7, 284), Vector2(x + 9, 289), Vector2(x - 9, 289),
		Vector2(x - 6, 283), Vector2(x - 5, 276)]), metal)
	draw_rect(Rect2(x - 9, 289, 18, 2), rim)
	draw_rect(Rect2(x - 4, 276, 2, 9), Color("#ecd19b"))
	draw_rect(Rect2(x + 3, 276, 3, 11), Color("#6d483b"))
	draw_rect(Rect2(x - 1, 292, 3, 2), metal)
	draw_set_transform(Vector2.ZERO)


func _draw_flame(point: Vector2, offset: float) -> void:
	var shift := int(round(sin(_lamp_clock * 8.0 + offset)))
	var height := 1 + int(absf(sin(_lamp_clock * 5.0 + offset)) > 0.55)
	draw_rect(Rect2(point.x, point.y - 2, 2, 2), Color("#ffb657"))
	draw_rect(Rect2(point.x + shift, point.y - 2 - height, 1, height), Color("#ffdf9a"))

## Racines du seuil gauche : le pied s'arrache du sol et remonte jusqu'au bois,
## sans fondu sur le passage. Le verrou physique s'ouvre à la fin de l'aube.
func _draw_roots(sun: float) -> void:
	# Les tiges partent du tronc derrière le talus, pas d'un socle flottant.
	var anchor := Vector2(ROOT_X - CABANE_SHIFT, FLOOR_Y - 172)
	var roots_paths: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(-28,-20), Vector2(-14,4), Vector2(-14,28),
			Vector2(-5,48), Vector2(-8,77), Vector2(3,104), Vector2(-1,131),
			Vector2(-7,151), Vector2(-19,172)]),
		PackedVector2Array([Vector2(-22,-7), Vector2(-5,14), Vector2(5,37), Vector2(3,59),
			Vector2(12,82), Vector2(8,108), Vector2(17,132), Vector2(11,154), Vector2(15,172)]),
		PackedVector2Array([Vector2(-32,-12), Vector2(-24,17), Vector2(-25,40), Vector2(-17,58),
			Vector2(-21,82), Vector2(-11,106), Vector2(-17,137), Vector2(-13,157), Vector2(-5,172)]),
		PackedVector2Array([Vector2(-10,27), Vector2(8,53), Vector2(1,73), Vector2(-9,101),
			Vector2(2,129), Vector2(4,154), Vector2(8,171)]),
	]
	var tone := Color("#53453b").lerp(Color("#9f8050"), sun * 0.6)
	for i: int in roots_paths.size():
		var withdraw := smoothstep(float(i) * 0.045, 0.98, sun)
		var points := PackedVector2Array()
		for q: Vector2 in roots_paths[i]:
			var down := maxf(q.y, 0)
			var curl := sin(down * 0.10 + float(i)) * withdraw * minf(down * 0.15, 8.0)
			points.push_back((anchor + Vector2(q.x + curl, minf(q.y, 0) + down * (1.0 - withdraw))).round())
		var bark := tone.darkened(0.085 * float(i))
		for j: int in range(1, points.size()):
			var f := float(j) / float(points.size() - 1)
			var width := lerpf(11.0 - float(i) * 1.5, 3.0, f)
			draw_line(points[j-1], points[j], Color("#171d24"), width + 2.0)
			draw_circle(points[j-1], (width + 2.0) * 0.5, Color("#171d24"))
		for j: int in range(1, points.size()):
			var f := float(j) / float(points.size() - 1)
			var width := lerpf(11.0 - float(i) * 1.5, 3.0, f)
			draw_line(points[j-1], points[j], bark, width)
			draw_circle(points[j-1], width * 0.5, bark)
			if (j + i) % 3 != 0:
				var p := points[j-1].lerp(points[j], 0.20).round() + Vector2(1, 0)
				var q := points[j-1].lerp(points[j], 0.62).round() + Vector2(1, 0)
				draw_line(p, q, Color("#737252").darkened(float(i) * 0.07))
