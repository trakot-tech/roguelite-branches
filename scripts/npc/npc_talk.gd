class_name NpcTalk
extends Node
## Conversations du joueur LOCAL avec les PNJ (une instance par machine, enfant de l'arène).
## - À portée d'un PNJ : invite « <interact> : parler » au-dessus de lui ;
## - geste sur `interact`, UN SEUL propriétaire : relâché en HOLD_LIMIT au plus = appui court = parler ; au-delà =
##   maintien = prendre / boire / relever (le dialogue ne s'ouvre jamais). Pression et relâchement sont mémorisés par
##   ÉVÉNEMENTS (un appui très bref entre deux images physiques n'est pas perdu), durée comptée en images physiques ;
##   un appui court près d'un allié à terre ouvre le dialogue et annule la relève à peine commencée ;
## - ouverture seulement héros au sol et libre (ni esquive, ni attaque, ni coup reçu) ; il s'arrête net ;
## - boîte suivante : interact, accept, saut ou attaque ; fermer : fin des boîtes, `ui_cancel` (Échap, Rond), s'éloigner ;
## - pendant la boîte, le héros ne bouge pas : hôte/solo -> Hero.dialogue_lock ; invité -> drapeau « talking » dans
##   les intentions envoyées (l'hôte immobilise le héros de l'invité dans SA simulation, la prédiction aussi) ;
## - les commandes ne reviennent qu'au relâchement de TOUTES les touches de suite / fermeture (la pression qui ferme,
##   ex. Rond = esquive, ne déclenche rien) ; le monde continue (coop), chaque joueur a sa boîte.

## Portée de la conversation (PNJ.md §0.6 : ~24 px) et distance de fermeture.
const RANGE_X: float = 28.0
const RANGE_Y: float = 40.0
const CLOSE_DIST: float = 64.0
const HOLD_LIMIT: float = 0.3
## Halo (PNJ interactif le plus proche, même voie) : entrée / maintien en px, écart vertical de voie, avantage au sortant.
const HALO_ENTER: float = 34.0
const HALO_KEEP: float = 42.0
const LANE_DY: float = 7.0
const HALO_HYSTERESIS: float = 6.0
## Proximité qui déclenche la bulle d'ambiance d'un PNJ non interactif (même voie).
const AMBIENT_RANGE: float = 34.0
const ADVANCE_ACTIONS: Array[StringName] = [&"interact", &"ui_accept", &"jump", &"attack"]
## Touches qui doivent être relâchées avant de rendre les commandes (suite, fermeture et actions de jeu voisines).
const RELEASE_ACTIONS: Array[StringName] = [&"interact", &"ui_accept", &"jump", &"attack", &"ui_cancel", &"dodge", &"zone"]

var arena: Node
var box: DialogueBox
## PNJ en conversation (null si aucune) et PNJ dont l'invite est affichée.
var talking_to: NpcActor
var target: NpcActor
## PNJ qui porte le halo (null si aucun).
var halo_npc: NpcActor
var line_id: String = ""
## Début guidé (DebutGuide) : remplace la première conversation avec Vernelle pendant le guide ; null sinon.
var guide: Node
## Tests : désactive la lecture des périphériques (les tests appellent press()/release()).
var read_device: bool = true

var _held: Dictionary = {}
var _prev: Dictionary = {}
## Geste en cours sur interact (événements) : enfoncé, image physique de la pression, appui court à traiter,
## pression à traiter (suite de la boîte), geste commencé boîte fermée et commandes libres.
var _down: bool = false
var _down_frame: int = 0
var _tap_pending: bool = false
var _press_pending: bool = false
var _gesture_ok: bool = false
var _locked_hero: Hero
var _unlock_pending: bool = false
var _net_locked: bool = false


func _ready() -> void:
	box = DialogueBox.new()
	add_child(box)


func _exit_tree() -> void:
	_unlock(true)


func local_hero() -> Hero:
	if arena == null or not arena.has_method("local_hero"):
		return null
	return arena.local_hero()


func is_open() -> bool:
	return talking_to != null and box.is_open()


## Commande pressée (périphériques, ou simulée par un test).
func pressed(action: StringName) -> bool:
	if bool(_held.get(action, false)):
		return true
	return read_device and InputMap.has_action(action) and Input.is_action_pressed(action)


## Tests : pression / relâchement simulés (interact passe par le même chemin que les événements réels).
func press(action: StringName) -> void:
	_held[action] = true
	if action == &"interact":
		_interact_event(true)


func release(action: StringName) -> void:
	_held.erase(action)
	if action == &"interact":
		_interact_event(false)


func _input(event: InputEvent) -> void:
	if read_device and event.is_action(&"interact") and not event.is_echo():
		_interact_event(event.is_pressed())


func _interact_event(down: bool) -> void:
	var frame: int = Engine.get_physics_frames()
	if down:
		if _down:
			return
		_down = true
		_down_frame = frame
		_press_pending = true
		_gesture_ok = not is_open() and not _unlock_pending
	elif _down:
		_down = false
		if _gesture_ok and float(frame - _down_frame) / Engine.physics_ticks_per_second <= HOLD_LIMIT:
			_tap_pending = true


func _blocked() -> bool:
	if arena == null:
		return true
	if arena.get("pause_menu") != null and (arena.pause_menu as Node).get("visible") == true:
		return true
	var hud: Variant = arena.get("hud")
	if hud != null and (is_instance_valid(hud.get("report_panel")) or is_instance_valid(hud.get("final_carton"))):
		return true
	return false


## Héros capable de rester en conversation (boîte ouverte).
func _hero_ok(h: Hero) -> bool:
	return h != null and not h.absent and not h.is_dead()


## Héros qui peut COMMENCER une conversation : au sol, libre (une relève à peine commencée par le même geste est
## annulée à l'ouverture), jamais en esquive, en attaque ni sous un coup.
func can_start(h: Hero) -> bool:
	if not _hero_ok(h) or not h.is_on_floor():
		return false
	return h.state == Hero.State.NORMAL or h.state == Hero.State.REVIVING


func nearest_npc(h: Hero) -> NpcActor:
	# Le PNJ qui porte le halo est l'interlocuteur : jamais un autre que celui que le joueur voit allumé.
	if halo_npc != null and is_instance_valid(halo_npc) and halo_npc.is_inside_tree() and is_ancestor_ok(halo_npc) \
			and absf(halo_npc.global_position.y - h.global_position.y) <= LANE_DY:
		return halo_npc
	var best: NpcActor = null
	var best_d: float = INF
	for node: Node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var n := node as NpcActor
		if n == null or not n.is_inside_tree() or n.is_queued_for_deletion() or n.npc_id == &"" or not n.is_interactive():
			continue
		if not is_ancestor_ok(n):
			continue
		var d: Vector2 = (n.global_position - h.global_position).abs()
		if d.x <= RANGE_X and d.y <= RANGE_Y and d.x < best_d:
			best = n
			best_d = d.x
	return best


func is_ancestor_ok(n: Node) -> bool:
	return arena == null or (arena as Node).is_ancestor_of(n)


## PNJ interactif le plus proche de `feet` sur la même voie : entrée à HALO_ENTER, maintien jusqu'à HALO_KEEP pour
## `current` (légère préférence au sortant, pas de scintillement). null si aucun. Fonction pure (testable).
static func halo_pick(npcs: Array, feet: Vector2, current: NpcActor) -> NpcActor:
	var nearest: NpcActor = null
	var closest: float = INF
	var kept: float = INF
	for node: Variant in npcs:
		var n := node as NpcActor
		if n == null or not is_instance_valid(n) or not n.is_inside_tree() or n.npc_id == &"" or not n.is_interactive():
			continue
		if absf(n.global_position.y - feet.y) > LANE_DY:
			continue
		var dist: float = absf(n.global_position.x - feet.x)
		if n == current and dist <= HALO_KEEP:
			kept = dist
		if dist <= HALO_ENTER and dist < closest:
			nearest = n
			closest = dist
	if kept != INF and (nearest == null or kept < closest + HALO_HYSTERESIS):
		return current
	return nearest


## Halos et bulles d'ambiance du héros local (visuel local : rien n'est envoyé, rien ne bloque la marche).
func update_proximity(h: Hero, delta: float) -> void:
	var npcs: Array = []
	for node: Node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		if is_ancestor_ok(node):
			npcs.append(node)
	var ok: bool = _hero_ok(h)
	# Un PNJ libéré (changement de salle) ne doit jamais être passé à halo_pick (argument typé).
	# (un objet libéré peut ne plus se comparer à null : on teste seulement sa validité)
	if not is_instance_valid(halo_npc):
		halo_npc = null
	var pick: NpcActor = null
	if ok and not is_open() and not _blocked():
		pick = halo_pick(npcs, h.global_position, halo_npc)
	if pick != halo_npc:
		if halo_npc != null:
			halo_npc.set_halo(false)
		halo_npc = pick
	if halo_npc != null:
		halo_npc.set_halo(true)
	for node: Variant in npcs:
		var n := node as NpcActor
		if n == null or n.is_interactive():
			continue
		var near: bool = ok and absf(n.global_position.y - h.global_position.y) <= LANE_DY \
			and absf(n.global_position.x - h.global_position.x) <= AMBIENT_RANGE
		n.ambient_step(delta, near)


func _physics_process(delta: float) -> void:
	var h := local_hero()
	update_proximity(h, delta)
	var now: Dictionary = {}
	for a: StringName in RELEASE_ACTIONS:
		now[a] = pressed(a)
	if is_open():
		_process_open(h, now)
	else:
		_process_closed(h)
	_press_pending = false
	_tap_pending = false
	if _unlock_pending and not is_open():
		var any: bool = _down
		for a: StringName in RELEASE_ACTIONS:
			any = any or bool(now[a])
		if not any:
			_unlock(false)
	_prev = now


func _edge(now: Dictionary, a: StringName) -> bool:
	return bool(now.get(a, false)) and not bool(_prev.get(a, false))


func _process_closed(h: Hero) -> void:
	var t: NpcActor = null
	if _hero_ok(h) and not _blocked():
		t = nearest_npc(h)
	if t != target:
		if target != null and is_instance_valid(target):
			target.set_prompt("")
		target = t
	if target != null:
		target.set_prompt("%s : parler" % InputHints.key(&"interact"))
	if _tap_pending and target != null and not _unlock_pending and not _blocked():
		open_with(target)
	elif _tap_pending and not _unlock_pending and _hero_ok(h) and not _blocked():
		if arena.has_method("request_branch_altar") and arena.request_branch_altar(h):
			return
		if arena.has_method("request_amber_exam"):
			arena.request_amber_exam(h)


func _process_open(h: Hero, now: Dictionary) -> void:
	if not is_instance_valid(talking_to) or not talking_to.is_inside_tree() or not _hero_ok(h) or _blocked() \
			or talking_to.global_position.distance_to(h.global_position) > CLOSE_DIST:
		close()
		return
	_place_box(h)
	if _press_pending:
		advance()
		return
	for a: StringName in ADVANCE_ACTIONS:
		if a != &"interact" and _edge(now, a):
			advance()
			return


## Ouvre la conversation avec `npc` (héros local à portée, au sol et libre).
func open_with(npc: NpcActor) -> bool:
	var h := local_hero()
	if npc == null or not can_start(h):
		return false
	var slot: int = h.player_slot
	var boxes: Array[String] = []
	if npc.npc_id == &"vernelle" and arena.encounter == SectorDefs.START \
			and arena.refuge_bourg_active and arena._cloche_essai_actif():
		line_id = "vernelle.essai_cloche.retour" if arena._cloche_jour else "vernelle.essai_cloche.depart"
		boxes = NpcLines.boxes(line_id)
	elif npc.npc_id == &"forgeronne" and arena.encounter == SectorDefs.START \
			and arena.refuge_bourg_active and arena._cloche_essai_actif() and not arena._cloche_jour:
		line_id = "forgeronne.essai_cloche.depart"
		boxes = NpcLines.boxes(line_id)
	elif npc.npc_id == &"vernelle" and arena.encounter == SectorDefs.START and arena.profile.retenue_note \
			and (arena.biome_run or arena.coop_biomes_active):
		line_id = "vernelle.retenue.releve"
		boxes = NpcLines.boxes(line_id)
	elif guide != null and is_instance_valid(guide) and guide.has_method("vernelle_override"):
		boxes = guide.vernelle_override(npc)
		if not boxes.is_empty():
			line_id = "guide.vernelle.parler"
	if boxes.is_empty():
		line_id = npc.next_line_for(slot)
		if line_id == "":
			return false
		boxes = NpcLines.boxes(line_id, {"echecs": npc.echecs,
			"heros": h.member.get("name", "voyageur"), "clan": ClanMember.clan_label(h.data.hero_id),
			"tombe": arena.clan_fallen_name() if arena.has_method("clan_fallen_name") else "le membre tombé"})
	box.open(npc.display_name(), npc.portrait(), boxes)
	if not box.is_open():
		return false
	if h.is_reviving():
		h._cancel_revive()  # l'appui court appartient au dialogue
	talking_to = npc
	_place_box(h)
	npc.set_prompt("")
	npc.begin_talk(h.global_position.x, line_id, _remote())
	_lock(h)
	return true


## Boîte suivante, ou fermeture après la dernière.
func advance() -> void:
	if not is_open():
		return
	if not box.advance():
		close()


func close() -> void:
	if talking_to != null and is_instance_valid(talking_to):
		talking_to.end_talk(_remote())
	talking_to = null
	line_id = ""
	box.close()
	_tap_pending = false
	_gesture_ok = false
	var hud: Variant = arena.get("hud") if arena != null else null
	if hud != null and "dialogue_open" in hud:
		hud.dialogue_open = false
	_unlock_pending = true  # commandes rendues quand toutes les touches sont relâchées


## Rectangles à l'écran (640 × 360) du héros et du PNJ qui se parlent : la boîte ne les recouvre pas.
func speaker_rects(h: Hero) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var xf: Transform2D = get_viewport().get_canvas_transform()
	for node: Node2D in [h, talking_to]:
		if node != null and is_instance_valid(node):
			var feet: Vector2 = xf * node.global_position
			out.append(Rect2(feet.x - 16.0, feet.y - 44.0, 32.0, 46.0))
	return out


func _place_box(h: Hero) -> void:
	box.place_avoiding(speaker_rects(h))
	var hud: Variant = arena.get("hud") if arena != null else null
	if hud != null and "dialogue_open" in hud:
		hud.dialogue_open = box.is_open()


func _unhandled_input(event: InputEvent) -> void:
	# Échap / Rond ferme la boîte sans ouvrir la pause (même touche) ; la pression ne sert à rien d'autre.
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _remote() -> bool:
	return arena != null and arena.has_method("_is_remote_view") and arena._is_remote_view()


## Le héros qui parle ne bouge plus. Hôte/solo : Hero.dialogue_lock (arrêt net, tampons vidés, intentions ignorées).
## Invité : plus aucune lecture des périphériques, intention neutre portant le drapeau « talking » : l'hôte applique
## la même immobilisation dans sa simulation, la prédiction locale aussi (rejeu cohérent).
func _lock(h: Hero) -> void:
	_unlock_pending = false
	_locked_hero = h
	if _remote():
		var net: Node = arena.net
		_net_locked = true
		net.use_device_input = false
		net.local_intent.copy_from(HeroIntent.new())
		net.local_intent.talking = true
	else:
		h.dialogue_lock = true
		h.velocity.x = 0.0


func _unlock(force: bool) -> void:
	_unlock_pending = false
	if _locked_hero != null and is_instance_valid(_locked_hero):
		_locked_hero.dialogue_lock = false
	_locked_hero = null
	if _net_locked and arena != null and is_instance_valid(arena) and arena.get("net") != null:
		_net_locked = false
		arena.net.local_intent.talking = false
		var paused: bool = arena.get("pause_menu") != null and (arena.pause_menu as Node).get("visible") == true
		if force or not paused:
			arena.net.use_device_input = true
