class_name HealSource
extends Node2D
## Soin RARE (J7, arbitrage du joueur) : une source par itinéraire (route A, route B), donc une seule
## sur le chemin d'une expédition. Chaque héros peut l'utiliser UNE fois : maintenir « interagir »
## dessus rend 25 % de ses PV maximum, sans dépasser le maximum [T]. Elle ne relève jamais un héros à
## terre, et n'est pas consommée si les PV sont déjà pleins. Décision sur l'hôte, état répliqué.
## Forme et couleur distinctes (vasque, lueur verte montante) : jamais confondue avec un danger.

signal used(slot: int, healed: int)

const HEAL_RATIO: float = 0.25
const RADIUS_X: float = 14.0
const USE_TIME: float = 0.5
const COLOR := Color(0.45, 0.95, 0.65)

## Joueur affiché localement (pour griser la source déjà utilisée par ce joueur).
static var local_slot: int = 1

var used_by: Dictionary = {}
var hold: Dictionary = {}
var active: bool = true
## Dernier refus (PV pleins) par joueur : pour l'invite du HUD.
var full_hp_notice: Dictionary = {}
var _clock: float = 0.0
var _basin: Texture2D  # références gardées (sinon textures libérées = blanc)
var _icon: Texture2D
var _net_applied: bool = false


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	add_to_group(&"heal_sources")
	process_physics_priority = Combat.PRIORITY_ENEMY
	z_index = -1


static func heal_amount(max_hp: int) -> int:
	return int(ceil(max_hp * HEAL_RATIO))


func is_on_it(h: Hero) -> bool:
	return h != null and absf(h.global_position.x - global_position.x) <= RADIUS_X and absf(h.global_position.y - global_position.y) <= 20.0


func _physics_process(delta: float) -> void:
	_clock += delta
	queue_redraw()
	if not active:
		return
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h == null or h.absent or used_by.has(h.player_slot):
			continue
		var slot: int = h.player_slot
		if h.is_dead() or not is_on_it(h) or not h.intent.interact_held:
			hold[slot] = 0.0
			continue
		if h.health.hp >= h.health.max_hp:
			full_hp_notice[slot] = true
			hold[slot] = 0.0
			continue
		full_hp_notice.erase(slot)
		hold[slot] = float(hold.get(slot, 0.0)) + delta
		if float(hold[slot]) >= USE_TIME:
			var before: int = h.health.hp
			h.health.hp = mini(h.health.hp + heal_amount(h.health.max_hp), h.health.max_hp)
			used_by[slot] = true
			hold[slot] = 0.0
			Sfx.play(&"heal")
			used.emit(slot, h.health.hp - before)


func _draw() -> void:
	var spent: bool = used_by.has(local_slot)
	var a: float = 0.35 if spent else 1.0
	# Vasque de pierre et eau claire.
	_basin = SectorDecor.prop("heal_source")
	_icon = SectorDecor.prop("heal_icon")
	if _basin != null:
		draw_texture(_basin, Vector2(-11, -9), Color(1, 1, 1, a))
	else:
		draw_rect(Rect2(-11, -8, 22, 8), Color(0.5, 0.5, 0.55, a))
		draw_rect(Rect2(-9, -9, 18, 3), Color(0.55, 0.85, 1.0, 0.8 * a))
		draw_rect(Rect2(-11, -8, 22, 8), Color(0.25, 0.25, 0.3, a), false, 1.0)
	if not spent:
		# Symbole « + » vert au-dessus (identifiable sans texte, forme distincte des dangers).
		if _icon != null:
			draw_texture(_icon, Vector2(-4.5, -33))
		else:
			draw_rect(Rect2(-1.5, -33, 3, 9), Color(COLOR, 0.95))
			draw_rect(Rect2(-4.5, -30, 9, 3), Color(COLOR, 0.95))
		# Lueur verte qui monte (forme distincte des braises et des télégraphes).
		for i: int in 3:
			var y: float = -12.0 - fmod(_clock * 14.0 + i * 7.0, 20.0)
			draw_circle(Vector2(-5 + i * 5, y), 1.5, Color(COLOR, 0.8 - (-12.0 - y) / 26.0))
	var my_hold: float = float(hold.get(local_slot, 0.0))
	if my_hold > 0.0:
		draw_rect(Rect2(-11, -24, 22.0 * my_hold / USE_TIME, 3), COLOR)


func net_type() -> StringName:
	return &"heal_source"


func net_state() -> Dictionary:
	return {"p": global_position, "u": used_by.keys(), "h": hold.duplicate(), "fh": full_hp_notice.keys()}


func apply_net_state(s: Dictionary) -> void:
	active = false
	global_position = s["p"]
	var had: bool = used_by.has(local_slot)
	used_by.clear()
	for k: Variant in s.get("u", []):
		used_by[int(k)] = true
	hold = (s.get("h", {}) as Dictionary).duplicate()
	full_hp_notice.clear()
	for k: Variant in s.get("fh", []):
		full_hp_notice[int(k)] = true
	if _net_applied and not had and used_by.has(local_slot):
		Sfx.play(&"heal")
	_net_applied = true
	_clock = Time.get_ticks_msec() / 1000.0
	queue_redraw()
