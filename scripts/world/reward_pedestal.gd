class_name RewardPedestal
extends Node2D
## Récompense INDIVIDUELLE d'un combat important (J5-b, provisoire) : un piédestal par joueur,
## qui propose UNE relique ou UNE technique tirée par l'hôte (sans correction de malchance).
## Prendre : se tenir dessus et maintenir « interagir ». Emplacements de reliques pleins :
## haut/bas choisit la relique à DÉTRUIRE, puis maintenir « interagir » confirme (destruction
## définitive pour l'expédition). S'éloigner annule. Décisions sur l'hôte, état répliqué.

signal taken(slot: int, kind: StringName, id: StringName, destroyed: StringName)

const RADIUS_X: float = 14.0
const TAKE_TIME: float = 0.4
const CONFIRM_TIME: float = 0.8

## Joueur affiché localement (pour griser le piédestal d'un autre joueur).
static var local_slot: int = 1

var owner_slot: int = 1
## Place 0 = coffre « libre » à deux : le premier joueur qui le prend le garde pour lui seul.
## [D] 10/12 (Conseil) : avant, le coffre était toujours à l'hôte et l'invité ne pouvait jamais l'ouvrir.
const FREE_SLOT: int = 0
## Coffre libre : temps de maintien de chaque joueur (place -> secondes), tenu par l'hôte.
var _holds: Dictionary = {}
var offer_kind: StringName = &"relic"  # Reliques, techniques et améliorations d’expédition.
var offer_id: StringName = &""
var is_taken: bool = false
var selecting: bool = false
var selection: int = -1
var hold: float = 0.0
## Faux chez l'invité : affichage seulement.
var active: bool = true
## L'offre ne sert pas à ce héros (tirée pour l'autre) : refus signalé, rien n'est perdu.
var refused: bool = false
var can_grant: Callable

var _prev_aim_y: float = 0.0
var _clock: float = 0.0


func setup(slot: int, kind: StringName, id: StringName) -> void:
	owner_slot = slot
	offer_kind = kind
	offer_id = id


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group(Combat.NET_ENTITY_GROUP)
	add_to_group(&"pedestals")
	process_physics_priority = Combat.PRIORITY_ENEMY


func owner_hero() -> Hero:
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and h.player_slot == owner_slot:
			return h
	return null


func is_on_it(h: Hero) -> bool:
	return h != null and absf(h.global_position.x - global_position.x) <= RADIUS_X and absf(h.global_position.y - global_position.y) <= 20.0


func _physics_process(delta: float) -> void:
	_clock += delta
	queue_redraw()
	if not active or is_taken:
		return
	if owner_slot == FREE_SLOT:
		_process_free(delta)
		return
	var h := owner_hero()
	if h == null or h.is_dead() or h.absent or not is_on_it(h):
		selecting = false
		selection = -1
		hold = 0.0
		return
	var it: HeroIntent = h.intent
	if offer_kind in [&"technique", &"upgrade", &"bonus", &"arme", &"coffre"] or not h.loadout.is_full():
		selecting = false
		hold = hold + delta if it.interact_held else 0.0
		if hold >= TAKE_TIME:
			_grant(h, -1)
		return
	# Emplacements pleins : choisir explicitement la relique à détruire, puis confirmer.
	selecting = true
	var ay: float = it.aim.y
	if ay < -0.5 and _prev_aim_y >= -0.5:
		selection = (selection - 1 + RelicDefs.SLOTS) % RelicDefs.SLOTS if selection >= 0 else RelicDefs.SLOTS - 1
		hold = 0.0
	elif ay > 0.5 and _prev_aim_y <= 0.5:
		selection = (selection + 1) % RelicDefs.SLOTS
		hold = 0.0
	_prev_aim_y = ay
	if selection >= 0 and it.interact_held:
		hold += delta
		if hold >= CONFIRM_TIME:
			_grant(h, selection)
	else:
		hold = 0.0


## Coffre libre : chaque joueur dessus remplit son propre compteur. Le premier à TAKE_TIME le prend ;
## si deux finissent à la même image, celui qui a commencé le premier (compteur le plus haut), puis l'hôte.
func _process_free(delta: float) -> void:
	var winner: Hero = null
	var best: float = -1.0
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h == null:
			continue
		var on_it: bool = not h.is_dead() and not h.absent and is_on_it(h) and h.intent.interact_held
		var time: float = float(_holds.get(h.player_slot, 0.0)) + delta if on_it else 0.0
		_holds[h.player_slot] = time
		if time >= TAKE_TIME and (time > best or (time == best and h.player_slot < winner.player_slot)):
			winner = h
			best = time
	hold = 0.0
	for time: float in _holds.values():
		hold = maxf(hold, time)
	if winner != null:
		_grant(winner, -1)


func _grant(h: Hero, replace_slot: int) -> void:
	# La prise d'une amélioration d'arme est arbitrée par l'autel.
	if offer_kind == &"arme" and (not active or is_taken or h.player_slot != owner_slot or not can_grant.is_valid()):
		return
	if can_grant.is_valid() and not can_grant.call(h, offer_id, replace_slot):
		_refuse()
		return
	# Offre tirée pour un autre héros (place reprise par un autre invité, changement au refuge) :
	# jamais accordée si elle ne sert pas à ce héros.
	if offer_kind == &"relic" and not RelicDefs.usable_by(offer_id, h.data.hero_id):
		_refuse()
		return
	if offer_kind == &"technique" and TechniqueDefs.ALL[offer_id]["hero"] != h.data.hero_id:
		_refuse()
		return
	if offer_kind == &"upgrade" or offer_kind == &"bonus":
		if not (h.add_run_upgrade(offer_id) if offer_kind == &"upgrade" else h.add_stat_relic(offer_id)):
			_refuse()
			return
	var destroyed: StringName = &""
	if offer_kind == &"technique":
		h.loadout.technique = offer_id
	elif offer_kind == &"arme":
		if h.data == null or not h.loadout.add_weapon_upgrade(offer_id, h.data.hero_id):
			_refuse()
			return
	elif offer_kind not in [&"upgrade", &"bonus", &"coffre"]:
		if replace_slot >= 0:
			destroyed = h.loadout.replace(replace_slot, offer_id)
			if destroyed == &"":
				return
		elif not h.loadout.add(offer_id):
			return
	is_taken = true
	Sfx.play(&"reward")
	taken.emit(h.player_slot if owner_slot == FREE_SLOT else owner_slot, offer_kind, offer_id, destroyed)
	queue_free()


func offer_name() -> String:
	if offer_kind == &"coffre":
		return "Coffre de la réserve"
	if offer_kind == &"arme":
		return String(WeaponUpgrades.ALL.get(offer_id, {}).get("name", offer_id))
	if offer_kind == &"bonus":
		return String(RelicStats.definition(offer_id).get("name", offer_id))
	if offer_kind == &"upgrade":
		return String(ProgressDefs.UPGRADES.get(offer_id, {}).get("label", offer_id))
	return TechniqueDefs.display_name(offer_id) if offer_kind == &"technique" else RelicDefs.display_name(offer_id)


func offer_desc() -> String:
	if offer_kind == &"arme":
		return String(WeaponUpgrades.ALL.get(offer_id, {}).get("desc", ""))
	if offer_kind == &"bonus":
		return String(RelicStats.definition(offer_id).get("desc", ""))
	if offer_kind == &"upgrade":
		return String(ProgressDefs.UPGRADES.get(offer_id, {}).get("text", ""))
	if offer_kind == &"technique":
		return TechniqueDefs.ALL.get(offer_id, {}).get("desc", "")
	return RelicDefs.description(offer_id)


var _base: Texture2D  # référence gardée (sinon texture libérée = blanc)


func _draw() -> void:
	var mine: bool = owner_slot == local_slot or owner_slot == FREE_SLOT
	var a: float = 1.0 if mine else 0.35
	_base = SectorDecor.prop("reward_pedestal")
	if _base != null:
		draw_texture(_base, Vector2(-9, -8), Color(1, 1, 1, a))
	else:
		draw_rect(Rect2(-9, -8, 18, 8), Color(0.45, 0.42, 0.5, a))
	var bob := roundf(sin(_clock * 3.0) * 2.0)
	var icon_id: StringName = WeaponUpgrades.ALL.get(offer_id, {}).get("legacy_id", offer_id) if offer_kind == &"arme" else offer_id
	var icon: Texture2D = LoadoutIcons.texture(icon_id)
	var tint := Color(1, 1, 1, a)
	var font := GameSettings.BODY_FONT
	var font_size := GameSettings.FONT_NATIVE
	var owner := _local_hero() if owner_slot == FREE_SLOT else owner_hero() if mine else null
	var caption := offer_name() if (icon != null or offer_kind in [&"arme", &"coffre"]) and is_on_it(owner) else ""
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left := -8.0 if caption.is_empty() else -roundf((width + 18.0) / 2.0)
	if icon != null:
		draw_texture(icon, Vector2(left, -24 + bob), tint)
	else:
		var gem := Color(0.95, 0.75, 0.3, a) if offer_kind == &"relic" else Color(0.75, 0.5, 1.0, a) if offer_kind == &"upgrade" else Color(0.5, 0.95, 0.75, a)
		draw_set_transform(Vector2(0, -16 + bob), PI / 4.0)
		draw_rect(Rect2(-4, -4, 8, 8), gem)
		draw_set_transform(Vector2.ZERO)
	if not caption.is_empty():
		var at := Vector2(left + 18.0, -12 + bob)
		draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color.BLACK)
		draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
	var tag := "Libre" if owner_slot == FREE_SLOT else "J%d" % owner_slot
	var tag_width := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(-roundf(tag_width / 2.0), -25 + bob), tag,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, tint)
	if hold > 0.0:
		var total: float = CONFIRM_TIME if selecting else TAKE_TIME
		draw_rect(Rect2(-10, 2, 20.0 * clampf(hold / total, 0.0, 1.0), 2), Color(1, 1, 1, 0.9))


func _local_hero() -> Hero:
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and h.player_slot == local_slot:
			return h
	return null


func net_type() -> StringName:
	return &"pedestal"


func net_state() -> Dictionary:
	# Forme compacte sous une seule clé (budget d'instantané < 6000 octets, plusieurs piédestaux par salle) :
	# [position, propriétaire, type d'offre, offre, sélection, en choix, maintien en centièmes, refusé].
	return {"a": [global_position, owner_slot, offer_kind, offer_id, selection, selecting, roundi(hold * 100.0), refused]}


func apply_net_state(s: Dictionary) -> void:
	active = false
	if s.get("a") is Array and (s["a"] as Array).size() == 8:
		var a: Array = s["a"]
		global_position = a[0]
		owner_slot = a[1]
		offer_kind = a[2]
		offer_id = a[3]
		selection = a[4]
		selecting = a[5]
		hold = float(a[6]) / 100.0
		refused = a[7] == true
		queue_redraw()
		return
	global_position = s["p"]
	owner_slot = s["o"]
	offer_kind = s["k"]
	offer_id = s["id"]
	selection = s["sel"]
	selecting = s["s"]
	hold = s["h"]
	refused = s.get("rf", false)
	queue_redraw()


func _refuse() -> void:
	refused = true
	hold = 0.0
