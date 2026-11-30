class_name Imprint
extends Node2D
## Phénomène surnaturel « affleurement » (J6, nom de travail [P]) : voir PhenomenaDefs pour la loi.
## Mécanique de terrain réutilisable : n'importe quel secteur peut recevoir une disposition.
## Effets immédiats lisibles (contours qui se densifient, appuis qui apparaissent ou s'effacent,
## télégraphes avant chaque changement) ; origine jamais expliquée.
##
## États : DORMANT (introduction : attend que l'équipe soit là) → LATENT ⇄ (RISING → SURFACED →
## SINKING). Durées tirées par l'hôte (graine de l'expédition) : irrégulières, imprévisibles, et
## aucune action des joueurs ne déclenche ni ne prolonge un affleurement — sauf l'arrivée de
## l'équipe pour la TOUTE PREMIÈRE manifestation (introduction inratable [V]).
## Hôte : décide et applique ; invité : applique l'état reçu (collisions comprises, car la
## prédiction de son héros en dépend).

signal first_surfacing(imprint: Imprint)

enum Phase { DORMANT, LATENT, RISING, SURFACED, SINKING }

## Télégraphes [T] (SINK_TIME = RunGraph.IMPRINT_SINK_TIME : le validateur en dépend).
const RISE_TIME: float = 1.0
const SINK_TIME: float = RunGraph.IMPRINT_SINK_TIME
const SURFACED_MIN: float = 4.5
const SURFACED_MAX: float = 6.5
const LATENT_MIN: float = 3.5
const LATENT_MAX: float = 5.5
## Introduction : délai entre l'entrée de l'équipe dans la zone et le début de l'affleurement.
const INTRO_DELAY: float = 0.6
const GHOST_COLOR := Color(0.8, 0.86, 1.0)

var layout_id: StringName = &""
var layout: Dictionary = {}
var intro: bool = false
var phase: Phase = Phase.LATENT
var phase_left: float = 0.0
var surfacings: int = 0
## Faux chez l'invité : affichage et collisions seulement.
var active: bool = true
## Revue J6 : « observée » seulement si l'équipe est DANS la zone pendant un affleurement
## (signal émis une fois) ; déjà observée dans cette expédition (reprise) = jamais réémis.
var already_witnessed: bool = false
var _witness_sent: bool = false

var _rng := RandomNumberGenerator.new()
var _ghost_bodies: Array[StaticBody2D] = []
var _present_blocks: Array[StaticBody2D] = []
var _clock: float = 0.0
var _intro_wait: float = -1.0


func _init() -> void:
	z_index = -2


func setup(p_layout: StringName, p_intro: bool, p_seed: int) -> void:
	layout_id = p_layout
	layout = PhenomenaDefs.LAYOUTS.get(p_layout, {})
	intro = p_intro
	_rng.seed = p_seed
	if intro:
		phase = Phase.DORMANT
		phase_left = 0.0
	else:
		phase = Phase.LATENT
		phase_left = _rng.randf_range(1.5, 4.0)


## J8 : tracé fourni explicitement (calculé pour un secteur généré), même identifiant logique.
## Il voyage dans l'état réseau (l'invité ne le recalcule pas).
var custom_layout: bool = false
## J8 : l'introduction se déclenche dès que la zone entre dans l'écran du joueur (demi-écran 320 x 180 à la résolution
## interne), y compris depuis un étage parallèle. Le tracé J7 attend encore l’entrée dans la zone
## pour engager la montée. La visibilité à l’affleurement utilise la marge dans les deux modes.
const INTRO_VIEW_MARGIN: Vector2 = Vector2(320.0, 180.0)


func setup_custom(p_layout_id: StringName, p_layout: Dictionary, p_intro: bool, p_seed: int) -> void:
	setup(&"", p_intro, p_seed)
	layout_id = p_layout_id
	layout = p_layout
	custom_layout = true


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	add_to_group(&"imprints")
	process_physics_priority = Combat.PRIORITY_ENEMY
	if layout.is_empty() and layout_id != &"" and not custom_layout:
		layout = PhenomenaDefs.LAYOUTS[layout_id]
	_build()


func _build() -> void:
	for b: StaticBody2D in _ghost_bodies:
		b.queue_free()
	_ghost_bodies.clear()
	if layout.is_empty():
		return
	var tangible_ghosts: Array = [] if layout.get("visual_only", false) else layout["ghosts"]
	for r: Rect2 in tangible_ghosts:
		var body := StaticBody2D.new()
		# Chez l'invité, l'entité est désactivée : le corps doit rester dans la physique.
		body.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
		body.collision_layer = 0
		body.collision_mask = 0
		body.position = r.get_center()
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var col := CollisionShape2D.new()
		col.shape = shape
		col.one_way_collision = true
		body.add_child(col)
		add_child(body)
		_ghost_bodies.append(body)
	_present_blocks.clear()
	_apply_collisions()


## Plateformes du présent qui s'effacent (construites par l'arène) : retrouvées par leur rectangle.
func _resolve_present() -> void:
	if not _present_blocks.is_empty() or layout.is_empty() or not is_inside_tree():
		return
	var wanted: Array = layout["fading"]
	for node: Node in get_tree().get_nodes_in_group(&"terrain_blocks"):
		var body := node as StaticBody2D
		if body != null and not body.is_queued_for_deletion() and wanted.has(body.get_meta(&"rect", Rect2())):
			_present_blocks.append(body)


func is_tangible() -> bool:
	return (phase == Phase.SURFACED or phase == Phase.SINKING) and not layout.get("visual_only", false)


func _apply_collisions() -> void:
	_resolve_present()
	var on: bool = is_tangible()
	for b: StaticBody2D in _ghost_bodies:
		b.collision_layer = Combat.PLATFORM_MASK if on else 0
	for b: StaticBody2D in _present_blocks:
		if is_instance_valid(b):
			b.collision_layer = 0 if on else Combat.PLATFORM_MASK
			b.modulate.a = 0.22 if on else 1.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_clock += delta
	queue_redraw()
	if not active:
		return
	match phase:
		Phase.DORMANT:
			if _intro_wait < 0.0 and _team_in_zone(INTRO_VIEW_MARGIN if custom_layout else Vector2.ZERO):
				_intro_wait = INTRO_DELAY
			if _intro_wait >= 0.0:
				_intro_wait -= delta
				if _intro_wait < 0.0:
					_set_phase(Phase.RISING, RISE_TIME)
		_:
			phase_left -= delta
			if phase_left <= 0.0:
				match phase:
					Phase.LATENT:
						_set_phase(Phase.RISING, RISE_TIME)
					Phase.RISING:
						if intro and not _witness_sent and not _team_in_zone(INTRO_VIEW_MARGIN):
							_intro_wait = -1.0
							_set_phase(Phase.DORMANT, 0.0)
						else:
							_set_phase(Phase.SURFACED, _rng.randf_range(SURFACED_MIN, SURFACED_MAX))
					Phase.SURFACED:
						_set_phase(Phase.SINKING, SINK_TIME)
					Phase.SINKING:
						_set_phase(Phase.LATENT, _rng.randf_range(LATENT_MIN, LATENT_MAX))
	# Le témoin doit être présent pendant l'affleurement. Un seul constat par expédition.
	if phase == Phase.SURFACED and not _witness_sent and not already_witnessed \
			and _team_in_zone(INTRO_VIEW_MARGIN if intro else Vector2.ZERO):
		_witness_sent = true
		first_surfacing.emit(self)


func _set_phase(p: Phase, duration: float) -> void:
	phase = p
	phase_left = duration
	if p == Phase.RISING:
		Sfx.play(&"imprint")
	if p == Phase.SURFACED:
		surfacings += 1
	_apply_collisions()


func _team_in_zone(margin: Vector2 = Vector2.ZERO) -> bool:
	var zone: Rect2 = (layout["zone"] as Rect2).grow_individual(margin.x, margin.y, margin.x, margin.y)
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.absent and not h.is_dead() and zone.has_point(h.global_position):
			return true
	return false


## Plateformes effectivement praticables maintenant (bots de test, outils).
func effective_def(def: Dictionary) -> Dictionary:
	return RunGraph.phase_def(def, layout, phase == Phase.SURFACED and not layout.get("visual_only", false))


# --- Rendu (placeholder lisible) ------------------------------------------------------

func _draw() -> void:
	if layout.is_empty():
		return
	var zone: Rect2 = layout["zone"]
	# Zone : fines ondulations verticales, plus visibles pendant un affleurement.
	var strength: float = 0.05
	match phase:
		Phase.RISING:
			strength = 0.05 + 0.12 * (1.0 - phase_left / RISE_TIME)
		Phase.SURFACED:
			strength = 0.17
		Phase.SINKING:
			strength = 0.06 + 0.11 * (phase_left / SINK_TIME)
	var n: int = int(zone.size.x / 22.0)
	for i: int in n:
		var x: float = zone.position.x + 11.0 + i * 22.0 + sin(_clock * 1.7 + i * 0.9) * 4.0
		draw_line(Vector2(x, zone.position.y), Vector2(x + sin(_clock + i) * 6.0, zone.end.y), Color(GHOST_COLOR, strength * 0.6), 1.0)
	for r: Rect2 in layout["ghosts"]:
		_draw_ghost(r)
	# Présent qui va s'effacer : vacille pendant la montée (télégraphe lisible).
	if phase == Phase.RISING:
		for r: Rect2 in layout["fading"]:
			if GameSettings.effects_mode > 0 or int(_clock * 12.0) % 2 == 0:  # réduit/désactivé : contour fixe
				draw_rect(r.grow(1.0), Color(GHOST_COLOR, 0.5), false, 1.0)
	var trace: Variant = layout.get("trace")
	if trace != null:
		var tp: Vector2 = trace
		draw_circle(tp + Vector2(0, -26), 2.5 + sin(_clock * 3.0), Color(GHOST_COLOR, 0.35 + strength))


func _draw_ghost(r: Rect2) -> void:
	match phase:
		Phase.SURFACED:
			draw_rect(r, Color(GHOST_COLOR, 0.7))
			draw_rect(r, Color(1, 1, 1, 0.9), false, 1.0)
		Phase.RISING:
			var a: float = 0.15 + 0.5 * (1.0 - phase_left / RISE_TIME)
			draw_rect(r, Color(GHOST_COLOR, a * 0.5))
			draw_rect(r, Color(GHOST_COLOR, a), false, 1.0)
		Phase.SINKING:
			# Clignotement qui s'accélère : la structure va disparaître sous les pieds.
			var rate: float = 6.0 + 14.0 * (1.0 - phase_left / SINK_TIME)
			var a2: float = 0.7 if sin(_clock * rate) > 0.0 else 0.25
			if GameSettings.effects_mode > 0:
				a2 = 0.5  # pas de clignotement rapide ; la forme se rétrécit déjà
			draw_rect(r, Color(GHOST_COLOR, a2))
			draw_rect(r, Color(1, 1, 1, a2), false, 1.0)
		_:
			# Latence : contours pointillés à peine visibles.
			var x: float = r.position.x
			while x < r.end.x:
				draw_line(Vector2(x, r.position.y), Vector2(minf(x + 4.0, r.end.x), r.position.y), Color(GHOST_COLOR, 0.28), 1.0)
				x += 8.0


# --- Réseau -------------------------------------------------------------------------

func net_type() -> StringName:
	return &"imprint"


func net_state() -> Dictionary:
	var s: Dictionary = {"L": layout_id, "ph": phase, "pl": snappedf(phase_left, 0.05), "in": intro}
	if custom_layout:
		s["lay"] = layout
	return s


func apply_net_state(s: Dictionary) -> void:
	active = false
	if layout_id != s["L"]:
		layout_id = s["L"]
		layout = s["lay"] if s.has("lay") else PhenomenaDefs.LAYOUTS.get(layout_id, {})
		custom_layout = s.has("lay")
		intro = s.get("in", false)
		if is_node_ready():
			_build()
	var p: Phase = s["ph"]
	phase_left = s["pl"]
	_clock = Time.get_ticks_msec() / 1000.0  # l'entité invitée ne tourne pas : horloge d'affichage
	if p == Phase.RISING and phase != Phase.RISING:
		Sfx.play(&"imprint")
	if p != phase or _present_blocks.is_empty():
		phase = p
		_apply_collisions()
	queue_redraw()
