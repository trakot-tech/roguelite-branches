class_name RefugeBourg
extends RefCounted
## Le Refuge « bourg » (heure bleue) : carte de 2560 × 360 alignée sur le décor RefugeBackdrop (art/refuge/physical.png).
## Utilisée seulement quand TestArena.refuge_bourg est vrai (mode biomes du jeu normal, solo et coop) ;
## l'ancien Refuge de 960 px (SectorDefs) reste la carte des tests historiques.
## Géométrie (prototype GPT de Bobby, handoff 2026-12-17) : sol y 300, escalier unique (620,300) -> (496,184),
## voie haute (terrasse) jusqu'à x 196, puits à x 1664 (ouverture ±23 px, margelles portantes jusqu'à ±47 px).
## Cette classe ne contient aucune logique de graphe : l'ouverture des sorties relève de TestArena._biome_gate.

## Mannequin d'entraînement : cour haute, comme dans le prototype du Refuge (bourg_essai.gd, TARGET).
const MANNEQUIN: Vector2 = Vector2(338, 184)
const WIDTH: float = 2560.0
const HEIGHT: float = 360.0
const FLOOR_Y: float = 300.0
## Limite gauche de la caméra : celle du décor peint (RefugeBackdrop.PAINTED_CAMERA_LEFT).
const CAMERA_LEFT: float = 80.0

## Escalier : pied et sommet (pieds du héros) ; la terrasse court du sommet vers la gauche jusqu'à UPPER_LEFT,
## c'est-à-dire jusqu'au bord gauche de l'écran (CAMERA_LEFT) : les Crêtes se rejoignent en sortant par ce bord.
const STAIR_FOOT: Vector2 = Vector2(620.0, 300.0)
const STAIR_TOP: Vector2 = Vector2(496.0, 184.0)
const UPPER_LEFT: float = CAMERA_LEFT
## Le mur gauche est le bord de l'écran ; le seuil des Crêtes le longe (pas de grille ni de porte : décision du joueur, 18/12).
## Ne pas laisser un cul-de-sac sous la terrasse, trop haut pour en ressortir.
const WALL_LEFT: float = UPPER_LEFT
## Mur de droite au pied du rocher qui clôt la rue (la porte de la Forêt est retirée : décision du joueur, 18/12).
const WALL_RIGHT: float = 1912.0

## Puits : centre, demi-ouverture et demi-largeur extérieure (margelle portante entre OPEN et OUTER).
const WELL_X: float = 1664.0
const WELL_OPEN: float = 23.0
const WELL_OUTER: float = 47.0
const RIM_Y: float = 274.0
## Un héros dont les pieds passent sous cette hauteur dans l'ouverture « tombe » dans le puits.
const FALL_Y: float = 312.0
## Fond invisible du puits : sans la chute vers les Puits, le héros s'y pose (tests, repli).
const PIT_FLOOR_Y: float = 440.0

## Seuils (rectangles de sortie, bas = pieds). Crêtes : bord gauche de l'écran, au bout de la voie haute. Pas de porte de la Forêt au Refuge
## (refusée par le joueur, 18/12) : la Forêt se rejoint par la corde des Puits. Le Puits n'a pas de porte.
## Les identifiants suivent TestArena.BIOME_EXITS (b = deuxième biome de départ, c = troisième).
const GATE_CRETES_ID: StringName = &"exit_b"
const GATE_FORET_ID: StringName = &"exit_c"
const GATE_CRETES: Rect2 = Rect2(CAMERA_LEFT, 124, 20, 60)

const HOME: Vector2 = Vector2(720, 300)
const ENTRY_PUITS: Vector2 = Vector2(1560, 300)
const PANTIN_X: float = 1150.0

## PNJ du Refuge : pieds, regard, réplique principale, répliques de reprise. Pas de Cabre (marchand des biomes).
const NPCS: Array[Dictionary] = [
	{"id": &"vernelle", "feet": Vector2(770, 300), "face": -1, "main": "vernelle.retenue.accueil", "repeats": ["vernelle.retenue.accueil"]},
	{"id": &"forgeronne", "feet": Vector2(868, 297), "face": -1, "main": "forgeronne.accueil", "repeats": ["forgeronne.repete"]},
	{"id": &"residente", "feet": Vector2(830, 300), "face": 1, "main": "", "repeats": []},
]


## Définition de secteur compatible avec TestArena.load_sector (mêmes clés que SectorDefs.SECTORS[&"refuge"]).
static func def() -> Dictionary:
	return {
		"title": "Refuge",
		"kind": "hub", "route": "", "width": WIDTH, "height": HEIGHT,
		"world": Vector2i(0, 0), "variant": &"base", "tint": Color(0.08, 0.1, 0.17),
		"entries": {"home": HOME, "puits": ENTRY_PUITS},
		"gates": [
			{"id": GATE_CRETES_ID, "rect": GATE_CRETES, "to": &"a1", "entry": "from_refuge", "label": "", "requires_clear": true, "painted": true},
		],
		# Collisions posées par build() (un seul corps) : aucun rectangle coloré.
		"solid": [], "platforms": [],
		"hazards": [], "dummies": [MANNEQUIN], "grunts": [], "lanceurs": [], "trouvailles": [], "boss": null,
		"bourg": true, "pantin_x": PANTIN_X,
	}


## Pose, dans `level`, les collisions, le décor local du puits et la surveillance de chute.
static func build(level: Node, arena: Node) -> void:
	level.add_child(_body())
	level.add_child(Decor.new())
	level.add_child(Lamps.new())
	level.add_child(DecorFront.new())
	var watch := Watch.new()
	watch.name = "PuitsWatch"
	watch.arena = arena
	level.add_child(watch)


## Pose les PNJ du Refuge dans `parent` (Actors). Retourne {id: NpcActor}. Hôte/solo seulement : l'invité les reçoit par instantané.
static func spawn_npcs(parent: Node, echecs: int = 0) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in NPCS:
		var reps: Array[String] = []
		reps.assign(row["repeats"])
		var a := NpcActor.new()
		a.setup(row["id"], row["feet"], int(row["face"]), String(row["main"]), reps, echecs)
		parent.add_child(a)
		out[row["id"]] = a
	return out


static func _rect_shape(r: Rect2) -> CollisionShape2D:
	var shape := RectangleShape2D.new()
	shape.size = r.size
	var c := CollisionShape2D.new()
	c.shape = shape
	c.position = r.get_center()
	return c


static func _body() -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "BourgBody"
	body.collision_layer = Combat.WORLD_MASK
	body.collision_mask = 0
	var left_edge: float = WELL_X - WELL_OUTER
	var right_edge: float = WELL_X + WELL_OUTER
	# Sol : à gauche et à droite du puits.
	body.add_child(_rect_shape(Rect2(0, FLOOR_Y, left_edge, HEIGHT - FLOOR_Y)))
	body.add_child(_rect_shape(Rect2(right_edge, FLOOR_Y, WIDTH - right_edge, HEIGHT - FLOOR_Y)))
	# Margelles : deux blocs de 24 px qui portent, plus hautes que le sol ; les parois descendent jusqu'au fond.
	var wall_h: float = PIT_FLOOR_Y + 20.0 - RIM_Y
	body.add_child(_rect_shape(Rect2(left_edge, RIM_Y, WELL_OUTER - WELL_OPEN, wall_h)))
	body.add_child(_rect_shape(Rect2(WELL_X + WELL_OPEN, RIM_Y, WELL_OUTER - WELL_OPEN, wall_h)))
	body.add_child(_rect_shape(Rect2(WELL_X - WELL_OPEN, PIT_FLOOR_Y, WELL_OPEN * 2.0, 20.0)))
	# Terrasse + escalier : UN polygone convexe (aucune arête fantôme au raccord), pente d'environ 43°.
	var stairs := ConvexPolygonShape2D.new()
	stairs.points = PackedVector2Array([
		Vector2(UPPER_LEFT, STAIR_TOP.y), Vector2(STAIR_TOP.x, STAIR_TOP.y),
		Vector2(STAIR_FOOT.x, STAIR_FOOT.y), Vector2(UPPER_LEFT, STAIR_FOOT.y)])
	var stairs_shape := CollisionShape2D.new()
	stairs_shape.shape = stairs
	body.add_child(stairs_shape)
	# Murs d'extrémité.
	body.add_child(_rect_shape(Rect2(WALL_LEFT - 16.0, -200, 16, 500)))
	body.add_child(_rect_shape(Rect2(WALL_RIGHT, -200, 16, 500)))
	return body


## Décor dessiné de la rue au-delà du village peint : puits (arrière, lueurs, bord avant devant le héros), rambarde et
## rocher qui closent la rue (plus de grille des Crêtes : on sort par le bord gauche). Dessins de GPT de Bobby (prototype 2026-12-17), pixels entiers à l'échelle 1 ;
## le sol, lui, est peint dans physical.png jusqu'à x 2560.
const PORTAIL := preload("res://scripts/visual/refuge_portail.gd")
const PUITS := preload("res://scripts/visual/refuge_puits.gd")
const BACKDROP := preload("res://scripts/visual/refuge_backdrop.gd")
## Raccord du sol peint (rue pavée / chemin de terre) à x 1594, généré par tools/gen_refuge_raccord_sol.gd.
const RACCORD_SOL: Texture2D = preload("res://art/refuge/sol_raccord.png")
const RACCORD_SOL_POS := Vector2(1594, 300)


## Pièces immobiles derrière le héros (dessinées une seule fois).
class Decor extends Node2D:
	func _init() -> void:
		name = "BourgDecor"
		z_index = -1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		draw_texture(RefugeBourg.RACCORD_SOL, RefugeBourg.RACCORD_SOL_POS, RefugeBourg.BACKDROP.DUSK_TERRAIN)
		RefugeBourg.PUITS.back_static(self, RefugeBourg.WELL_X)
		RefugeBourg.PORTAIL.static_bout_de_rue(self)


## Lanternes, flammes et lueurs derrière le héros : seules pièces animées (une douzaine d'images par seconde suffit).
class Lamps extends Node2D:
	const STEP: float = 1.0 / 12.0
	var time: float = 0.0
	var _since: float = 0.0

	func _init() -> void:
		name = "BourgLamps"
		z_index = -1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		time += delta
		_since += delta
		if _since >= STEP:
			_since = 0.0
			queue_redraw()

	func _draw() -> void:
		RefugeBourg.PUITS.back_anim(self, RefugeBourg.WELL_X, time)


## Bord avant de la margelle, devant le héros (il disparaît derrière en tombant dans l'ouverture).
class DecorFront extends Node2D:
	func _init() -> void:
		name = "BourgDecorFront"
		z_index = 1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		RefugeBourg.PUITS.front(self, RefugeBourg.WELL_X)


## Détecte un héros qui passe sous le sol dans l'ouverture du puits et demande la chute (une seule fois par visite).
class Watch extends Node:
	var arena: Node
	var fired: bool = false
	var fall_count: int = 0

	func _physics_process(_delta: float) -> void:
		if fired or arena == null or not is_instance_valid(arena):
			return
		if bool(arena.call(&"_is_remote_view")):
			return
		var present: Array = arena.call(&"present_heroes")
		for item: Variant in present:
			var h: Hero = item as Hero
			if h == null or h.is_dead():
				continue
			var p: Vector2 = h.global_position
			if absf(p.x - RefugeBourg.WELL_X) < RefugeBourg.WELL_OPEN and p.y > RefugeBourg.FALL_Y:
				fired = true
				fall_count += 1
				_fall.call_deferred()
				return

	## Chute acceptée : l'arène change de carte. Refusée (coéquipier absent ou en connexion, ancien plan des Puits) :
	## personne ne reste coincé au fond, l'équipe revient au bord du puits et peut réessayer.
	func _fall() -> void:
		if arena == null or not is_instance_valid(arena):
			return
		if arena.has_method(&"_enter_puits_by_fall") and bool(arena.call(&"_enter_puits_by_fall")):
			return
		# Refus expliqué au joueur (jamais un retour au bord silencieux).
		var hud_node: Variant = arena.get(&"hud")
		if hud_node is Object and is_instance_valid(hud_node):
			(hud_node as Object).set(&"banner", "Le puits attend toute l'équipe.")
		for item: Variant in arena.call(&"present_heroes"):
			var h: Hero = item as Hero
			if h != null and absf(h.global_position.x - RefugeBourg.WELL_X) < RefugeBourg.WELL_OPEN \
					and h.global_position.y > RefugeBourg.FALL_Y:
				h.global_position = Vector2(RefugeBourg.WELL_X - RefugeBourg.WELL_OPEN - 40.0, RefugeBourg.FLOOR_Y)
				h.velocity = Vector2.ZERO
		fired = false
