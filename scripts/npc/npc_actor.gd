class_name NpcActor
extends Node2D
## PNJ en jeu (PNJ.md) : sprite animé construit depuis sa planche (NPCS.md), repos par défaut, « parole » quand
## on lui parle, se tourne vers le héros qui lui parle, gestes propres (canne, encoches, inspection, craie…).
## INTOUCHABLE : aucun corps physique, aucune zone, aucun groupe de combat (ni cible, ni menace, ni unité de
## faction) : les coups le traversent, il n'entre jamais dans l'arbitrage du conflit et ne bloque personne.
## Hôte/solo : simulé ici (marche de Tracelin, gestes) et répliqué à l'invité (entité « npc », affichage seul).
## Les répliques de la visite sont choisies par l'hôte à l'arrivée (NpcLines) et transmises à l'invité.

const GROUP: StringName = &"npcs"
## Couleur des invites (blanc cassé : le jaune et le rouge sont réservés au danger, PNJ.md §8).
const PROMPT_COLOR := Color("#D8D0C0")
const WALK_SPEED: float = 9.0
## Délai entre deux gestes d'attente (s) [T].
const GESTURE_MIN: float = 5.0
const GESTURE_MAX: float = 9.0

var npc_id: StringName = &""
var facing: int = 1
## Répliques de la visite (indices dans NpcLines.all()) : principale puis reprises.
var main_line: int = -1
var repeat_lines: PackedInt32Array = PackedInt32Array()
var echecs: int = 0
## Conversations déjà tenues pendant la visite, par joueur (local à chaque machine).
var talk_counts: Dictionary = {}
## Aller-retour de Tracelin (abscisses des pieds, sol vérifié par NpcPlacer).
var wander_min: float = 0.0
var wander_max: float = 0.0

var sprite: AnimatedSprite2D
var prop: Sprite2D
var _prompt: Label
var _anim: StringName = &"idle"
var _talking: bool = false
var _talk_reaction: StringName = &""
## Invité : une conversation locale prend la main sur l'animation reçue de l'hôte.
var _local_talk: bool = false
var _rng := RandomNumberGenerator.new()
var _gesture_in: float = 0.0
var _walk_dir: int = 1
var _walk_left: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(Combat.NET_ENTITY_GROUP)
	z_index = -1  # derrière les héros et les ennemis
	if sprite == null and npc_id != &"":
		_build()


## Hôte/solo : PNJ `id` posé pieds en `feet`, répliques choisies pour la visite.
func setup(id: StringName, feet: Vector2, face: int, main_id: String, repeats: Array[String], n_echecs: int = 0) -> void:
	npc_id = id
	position = feet
	facing = 1 if face >= 0 else -1
	main_line = NpcLines.index_of(main_id)
	repeat_lines = PackedInt32Array()
	for r: String in repeats:
		var i: int = NpcLines.index_of(r)
		if i >= 0:
			repeat_lines.append(i)
	echecs = n_echecs
	wander_min = feet.x
	wander_max = feet.x
	_rng.seed = hash([String(id), int(feet.x), int(feet.y)])
	_gesture_in = _rng.randf_range(GESTURE_MIN, GESTURE_MAX)


func _build() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.centered = false
	sprite.offset = -NpcDefs.PIVOT
	sprite.sprite_frames = NpcDefs.build_frames(npc_id)
	# L'animation continue chez l'invité, où l'entité elle-même ne simule rien.
	sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
	sprite.animation_finished.connect(_on_anim_finished)
	var def: Dictionary = NpcDefs.DEFS[npc_id]
	if def.has("prop"):
		prop = Sprite2D.new()
		prop.texture = NpcDefs.texture(String(def["prop"]))
		prop.centered = false
		prop.offset = -Vector2(def["prop_pivot"])
		add_child(prop)
	add_child(sprite)
	_prompt = Label.new()
	_prompt.visible = false
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_color", PROMPT_COLOR)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 3)
	_prompt.z_index = 20
	add_child(_prompt)
	_apply_facing()
	play(&"idle")


func display_name() -> String:
	return NpcDefs.display_name(npc_id)


func portrait() -> Texture2D:
	return NpcDefs.texture(NpcDefs.portrait_path(npc_id))


func current_anim() -> StringName:
	return _anim


func is_talking() -> bool:
	return _talking or _local_talk


func play(anim: StringName) -> void:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim):
		return
	_anim = anim
	sprite.play(anim)


func _apply_facing() -> void:
	if sprite != null:
		sprite.flip_h = facing < 0  # planches regardant vers la droite
	if prop != null:
		prop.position.x = float(NpcDefs.DEFS[npc_id]["prop_dx"]) * facing
		prop.flip_h = facing < 0


func face_towards(x: float) -> void:
	if absf(x - global_position.x) > 1.0:
		facing = 1 if x > global_position.x else -1
		_apply_facing()


# --- Conversation ------------------------------------------------------------------------------

## Réplique (identifiant) de la prochaine conversation du joueur `slot` : la principale, puis les reprises.
func next_line_for(slot: int) -> String:
	var n: int = int(talk_counts.get(slot, 0))
	talk_counts[slot] = n + 1
	var idx: int = main_line
	if n > 0 and not repeat_lines.is_empty():
		idx = repeat_lines[(n - 1) % repeat_lines.size()]
	return String(NpcLines.by_index(idx).get("id", ""))


## Début de conversation avec un héros en `hero_x` : il se tourne vers lui, réagit si la réplique le prévoit, parle.
func begin_talk(hero_x: float, line_id: String = "", local_only: bool = false) -> void:
	if local_only:
		_local_talk = true
	else:
		_talking = true
	face_towards(hero_x)
	_walk_left = 0.0
	_talk_reaction = StringName(String(NpcLines.line(line_id).get("reaction", "")))
	if _talk_reaction != &"" and sprite != null and sprite.sprite_frames.has_animation(_talk_reaction):
		play(_talk_reaction)
	else:
		_talk_reaction = &""
		play(&"talk")


func end_talk(local_only: bool = false) -> void:
	if local_only:
		_local_talk = false
	else:
		_talking = false
	_talk_reaction = &""
	if not is_talking():
		play(&"idle")


func _on_anim_finished() -> void:
	# Réaction jouée : on parle ensuite, sauf si la pose est tenue (bras croisés, debout).
	if is_talking():
		if _talk_reaction != &"" and _anim == _talk_reaction and not NpcDefs.holds_last(npc_id, _anim):
			play(&"talk")
		return
	if NpcDefs.holds_last(npc_id, _anim):
		return
	play(&"idle")


## Invite au-dessus du PNJ (joueur local à portée), vide = cachée.
func set_prompt(text: String) -> void:
	if _prompt == null:
		return
	_prompt.visible = text != ""
	if text == "":
		return
	_prompt.text = text
	_prompt.add_theme_font_size_override("font_size", GameSettings.font(12))
	var w: float = 240.0 if GameSettings.large_text else 160.0
	_prompt.size = Vector2(w, 18)
	_prompt.position = Vector2(-w * 0.5, -float(NpcDefs.DEFS[npc_id]["body"]) - 26.0 - (GameSettings.font(12) - GameSettings.FONT_NATIVE))


func prompt_text() -> String:
	return _prompt.text if _prompt != null and _prompt.visible else ""


# --- Vie au repos (hôte/solo) ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if sprite == null or is_talking():
		return
	if wander_max > wander_min + 1.0:
		_wander(delta)
		return
	var gesture: String = String(NpcDefs.DEFS[npc_id].get("idle_gesture", ""))
	if gesture == "" or _anim != &"idle":
		return
	_gesture_in -= delta
	if _gesture_in <= 0.0:
		_gesture_in = _rng.randf_range(GESTURE_MIN, GESTURE_MAX)
		play(StringName(gesture))


## Accueil G08 de Vernelle : réutilise le geste de canne, ne déclenche jamais une conversation.
func play_refuge_welcome(hero_x: float) -> bool:
	if npc_id != &"vernelle" or sprite == null or _anim != &"idle" or is_talking():
		return false
	face_towards(hero_x)
	play(&"cane_tap")
	_gesture_in = maxf(_gesture_in, GESTURE_MIN)
	return true


## Tracelin : quelques pas lents, demi-tour, et parfois il se fige (PNJ.md §7).
func _wander(delta: float) -> void:
	if _anim == &"freeze":
		return  # fin de l'animation : retour au repos
	if _walk_left <= 0.0:
		if _anim == &"walk":
			play(&"idle")
		_gesture_in -= delta
		if _gesture_in > 0.0:
			return
		_gesture_in = _rng.randf_range(2.0, 4.0)
		if _rng.randf() < 0.3:
			play(&"freeze")
			return
		_walk_dir = 1 if global_position.x < (wander_min + wander_max) * 0.5 else -1
		_walk_left = _rng.randf_range(8.0, wander_max - wander_min)
		facing = _walk_dir
		_apply_facing()
		play(&"walk")
		return
	var step: float = minf(WALK_SPEED * delta, _walk_left)
	position.x = clampf(position.x + step * _walk_dir, wander_min, wander_max)
	_walk_left -= step
	if position.x <= wander_min or position.x >= wander_max:
		_walk_left = 0.0


# --- Réseau (entité « npc ») ---------------------------------------------------------------------

func net_type() -> StringName:
	return &"npc"


func net_state() -> Dictionary:
	var lines := PackedInt32Array([main_line])
	lines.append_array(repeat_lines)
	return {"i": NpcDefs.index_of(npc_id), "p": position, "f": facing,
		"a": NpcDefs.anim_names(npc_id).find(_anim), "l": lines, "n": echecs}


func apply_net_state(s: Dictionary) -> void:
	var idx: int = int(s.get("i", -1))
	if idx < 0 or idx >= NpcDefs.ORDER.size():
		return
	if npc_id == &"":
		npc_id = NpcDefs.ORDER[idx]
	if sprite == null and is_inside_tree():
		_build()
	position = s.get("p", position)
	var lines: PackedInt32Array = s.get("l", PackedInt32Array())
	if not lines.is_empty():
		main_line = lines[0]
		repeat_lines = lines.slice(1)
	echecs = int(s.get("n", 0))
	if _local_talk or sprite == null:
		return  # conversation locale de l'invité : il reste tourné vers lui et parle
	var f: int = int(s.get("f", facing))
	if f != facing:
		facing = f
		_apply_facing()
	var names: Array[StringName] = NpcDefs.anim_names(npc_id)
	var a: int = int(s.get("a", 0))
	if a >= 0 and a < names.size() and names[a] != _anim:
		play(names[a])
