class_name DebutGuide
extends Node2D
## Début guidé (docs/narration/DEBUT_GUIDE.md, demande [V] du 30/11 « un début assez guidé »). Une instance par
## machine, enfant de l'arène, créée seulement en jeu réel (clé « guide » posée par le menu ; jamais dans les tests,
## les scénarios réseau ni les bots, sauf demande explicite). `local_enabled` = guide du joueur LOCAL ; l'arbitrage
## des accessoires pour un invité débutant (hôte) fonctionne même quand le guide local est désactivé (--no-guide).
## Les cartons E0 sont joués par le menu AVANT l'arrivée au Refuge (GuideCards) : rien ne retient le héros ici.
## - Le guide porte sur les commandes, le Refuge et la lecture du monde ; JAMAIS sur l'itinéraire du chef.
## - Rien ne bloque : sorties ouvertes, aucune pause, aucune étape n'en exige une autre. Chaque étape est cochée dès
##   que le geste RÉEL est fait (héros local), dans n'importe quel ordre ; l'invite montrée est celle de la première
##   étape non faite. Sortir du Refuge termine le guide (mémorisé par appareil : [jeu] guide_termine, reglages.cfg).
## - Coop : chaque machine guide SON héros d'après son propre réglage. L'hôte fait autorité sur les objets partagés
##   (pantin, sac) : coups et esquives comptés par joueur dans l'état du pantin (entité « dummy » existante) ; l'invité
##   signale son guide par un bit de ses intentions (HeroIntent.BIT_GUIDED). Protocole réseau inchangé.
## - Accessoires : pantin = mannequin d'entraînement existant ; sac lesté sur potence = GuideBag (formes simples).

signal step_done(step: StringName)
signal guide_finished(reason: String)

const REFUGE: StringName = &"refuge"
## Étapes (DEBUT_GUIDE.md §4). « parler » est facultative : jamais d'invite propre, jamais exigée.
const STEPS: Array[StringName] = [&"bouger", &"sauter", &"descendre", &"parler", &"attaquer", &"zone", &"esquiver"]
## Étapes qui portent une invite, dans l'ordre d'affichage ; toutes faites -> bulle du départ.
const INVITE_ORDER: Array[StringName] = [&"bouger", &"sauter", &"descendre", &"attaquer", &"zone", &"esquiver"]
const MOVE_NEEDED: float = 48.0
## Posé sur une surface au moins à 24 px au-dessus du sol du Refuge (planche J7 ou gradin J8).
const RAISED_MIN: float = 24.0
## J8 (aucune planche traversable) : redescendu d'au moins 40 px.
const DESCENT_MIN: float = 40.0
const HITS_NEEDED: int = 3
const NEAR_PANTIN: float = 120.0
const NEAR_BAG: float = 120.0
const NEAR_EXIT: float = 110.0
const BUBBLE_TIME: float = 3.2
## Pantin et sac (pieds) : sol du Refuge, entre Vernelle (560) et Cabre (820), loin des deux sorties.
const PANTIN_X: float = 660.0
const BAG_OFFSET := Vector2(90.0, 0.0)
const INVITE_COLOR := Color(1.0, 0.93, 0.62)

var arena: Node
## Guide du joueur LOCAL en cours (Refuge de la 1re expédition de cet appareil).
var active: bool = false
var started: bool = false
## Guide du joueur local autorisé sur cette machine (faux : --no-guide ; l'arbitrage hôte reste actif).
var local_enabled: bool = true
## Étapes impossibles ici (hôte sans pantin ni sac : version ancienne) : ni invite, ni bulle, ni attente.
var unavailable: Dictionary = {}
## Délai sans pantin au Refuge avant de déclarer E5–E7 « non disponibles ici » (invité d'un hôte sans guide).
const PROPS_WAIT: float = 3.0
## Tests : l'hôte ne pose pas les accessoires (simule un hôte d'une version sans guide).
var test_no_props: bool = false
var done: Dictionary = {}
var finish_reason: String = ""
## E8 (après le Refuge, 1re expédition) : renfort des invites « prendre » / « boire » jusqu'au 1er geste.
var e8_take_pending: bool = false
var e8_drink_pending: bool = false
## Renfort de la première relève en coop (« Maintenir {interact} : relever »), même portée que E8.
var e8_revive_pending: bool = false
## Tests hors ligne : joueurs supplémentaires réputés guidés (remplace le bit BIT_GUIDED d'un invité réel).
var test_guided_slots: Array[int] = []
## Hôte : pantin du Refuge (null hors Refuge ou si personne n'est guidé).
var pantin: TrainingDummy

var _invite: Label
var _bubble: PanelContainer
var _bubble_label: Label
var _bubble_key: String = ""
var _bubble_left: float = 0.0
var _queue: Array[String] = []
var _said: Dictionary = {}
var _moved: float = 0.0
var _prev_pos: Vector2 = Vector2.INF
var _prev_dropping: bool = false
var _prev_zone_cd: float = 0.0
var _last_floor_y: float = INF
var _was_on_floor: bool = true
## Refuge bourg : la cour haute a été atteinte (l'étape « descendre » = redescendre l'escalier jusqu'à la rue).
var _bourg_up: bool = false
var _bag_seq: int = 0
var _guest_until: float = -1.0
var _clock: float = 0.0
var _vernelle_said: bool = false
var _loadout_sig: String = ""
var _refuge_time: float = 0.0
var _was_reviving: bool = false
var _in_refuge: bool = false
var _first_invite: StringName = &""


func _init() -> void:
	z_index = 60
	process_physics_priority = Combat.PRIORITY_PROJECTILE + 5  # après les héros, les ennemis et les projectiles


func _ready() -> void:
	GameSettings.ensure_loaded()
	_invite = Label.new()
	_invite.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_invite.add_theme_color_override("font_color", INVITE_COLOR)
	_invite.add_theme_color_override("font_outline_color", Color.BLACK)
	_invite.add_theme_constant_override("outline_size", 3)
	_invite.visible = false
	add_child(_invite)
	_bubble = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.93, 0.89, 0.8, 0.94)
	st.border_color = Color(0.3, 0.24, 0.18)
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	st.content_margin_left = 5
	st.content_margin_right = 5
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	_bubble.add_theme_stylebox_override("panel", st)
	_bubble_label = Label.new()
	_bubble_label.add_theme_color_override("font_color", Color(0.16, 0.12, 0.1))
	_bubble.add_child(_bubble_label)
	_bubble.visible = false
	add_child(_bubble)


# --- État -------------------------------------------------------------------------------------------

func is_done(step: StringName) -> bool:
	return done.has(step)


## Première étape non faite portant une invite (&"" = toutes faites ; les étapes non disponibles ici sont sautées).
func current_step() -> StringName:
	for s: StringName in INVITE_ORDER:
		if not done.has(s) and not unavailable.has(s):
			return s
	return &""


func all_required_done() -> bool:
	return current_step() == &""


func mark(step: StringName) -> void:
	if not active or done.has(step):
		return
	done[step] = true
	step_done.emit(step)
	if all_required_done():
		_say("guide.bulle.vasque")
		_say(_coop_key("guide.bulle.depart"))


## Passage volontaire (menu de pause, option) : le guide se termine et ne revient plus sur cet appareil.
func skip() -> void:
	_finish("passe")


func _finish(reason: String) -> void:
	if not active and finish_reason != "":
		return
	var was_active: bool = active
	active = false
	finish_reason = reason
	_queue.clear()
	_bubble_left = 0.0
	_bubble.visible = false
	_invite.visible = false
	GameSettings.guide_done = true
	GameSettings.save_settings()
	if reason == "sortie" and was_active:
		e8_take_pending = true
		e8_drink_pending = true
		e8_revive_pending = true
		_loadout_sig = _loadout_signature(_hero())
	_push_hud()
	guide_finished.emit(reason)


func _hero() -> Hero:
	return arena.local_hero() if arena != null and arena.has_method("local_hero") else null


func _slot() -> int:
	return int(arena.local_slot) if arena != null else 1


func _remote() -> bool:
	return arena != null and arena._is_remote_view()


func _coop() -> bool:
	return arena != null and (arena.heroes as Dictionary).size() >= 2


func _coop_key(key: String) -> String:
	var k: String = key + ".bourg" if _bourg() and GuideTexts.has(key + ".bourg") else key
	return k + ".coop" if _coop() and GuideTexts.has(k + ".coop") else k


## Refuge « bourg » (2560 px) : un escalier, une cour haute, et le puits pour seul départ.
func _bourg() -> bool:
	if arena == null or not arena.has_method("effective_def"):
		return false
	return (arena.effective_def() as Dictionary).get("bourg", false) == true


## Refuge sans planche traversable (refuge creusé J8) : variantes « gradin ».
func dug_refuge() -> bool:
	if arena == null:
		return false
	var def: Dictionary = arena.effective_def() if arena.has_method("effective_def") else {}
	if def.is_empty():
		return false
	return (def.get("platforms", []) as Array).is_empty()


## Abscisse du pantin : celle de la carte en cours (Refuge « bourg ») sinon la constante historique.
func pantin_x() -> float:
	if arena != null:
		return float((arena.effective_def() as Dictionary).get("pantin_x", PANTIN_X))
	return PANTIN_X


func ground_y() -> float:
	if arena != null:
		var def: Dictionary = arena.effective_def()
		var entries: Dictionary = def.get("entries", {})
		if entries.has("home"):
			return (entries["home"] as Vector2).y
	return 320.0


# --- Boucle --------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_clock += delta
	if arena == null:
		return
	var enc: StringName = arena.encounter
	var h := _hero()
	var loading: bool = bool(arena.get("_client_loading"))
	var in_refuge: bool = enc == REFUGE and not loading
	if not started and in_refuge and h != null and local_enabled and not GameSettings.guide_done:
		_start()
	if active and GameSettings.guide_done and finish_reason == "":
		_finish("passe")  # option « Début guidé » désactivée pendant le guide
	if active and not in_refuge and not loading and enc != &"":
		_finish("sortie")  # l'équipe a franchi une sortie : guide du Refuge terminé (E9)
	if in_refuge and not _in_refuge:
		e8_take_pending = false  # retour au Refuge : fin de la 1re expédition (E8 contextuelle)
		e8_drink_pending = false
		e8_revive_pending = false
		_refuge_time = 0.0
	_in_refuge = in_refuge
	if in_refuge:
		_refuge_time += delta
	if not _remote():
		_host_props(in_refuge)
	if _remote() and arena.net != null:
		arena.net.local_intent.guided = active and in_refuge
	_watch_bag()
	if active and in_refuge:
		_check_props_available()
	if active and h != null and in_refuge:
		_observe(h)
		_check_exit_approach(h)
	_check_e8(h)
	_push_hud()


func _process(delta: float) -> void:
	if _bubble_left > 0.0:
		_bubble_left -= delta
		if _bubble_left <= 0.0:
			_next_bubble()
	_update_bubble_position()
	_update_invite()


func _start() -> void:
	started = true
	active = true
	finish_reason = ""
	done.clear()
	_said.clear()
	_moved = 0.0
	_prev_pos = Vector2.INF
	_say(_coop_key("guide.bulle.bouger"))


## Gestes réels du héros local (position, sol, descente, recharges ; coups et esquives comptés par l'hôte).
func _observe(h: Hero) -> void:
	var talking: bool = h.dialogue_lock or h.intent.talking
	var pos: Vector2 = h.global_position
	if _prev_pos != Vector2.INF and not talking:
		var dx: float = absf(pos.x - _prev_pos.x)
		if dx < 20.0:  # un replacement (arrivée, reprise) n'est pas un déplacement
			_moved += dx
	_prev_pos = pos
	if _moved >= MOVE_NEEDED:
		mark(&"bouger")
	var on_floor: bool = h.is_on_floor()
	if on_floor and pos.y <= ground_y() - RAISED_MIN:
		mark(&"sauter")
	# Descendre : J7 = « bas + saut » à travers une planche ; J8 (aucune planche) = redescendre d'un gradin.
	var dropping: bool = h.is_dropping()
	if dropping and not _prev_dropping:
		mark(&"descendre")
	_prev_dropping = dropping
	if on_floor and _bourg():
		if pos.y <= ground_y() - RAISED_MIN:
			_bourg_up = true
		elif _bourg_up and pos.y >= ground_y() - 2.0:
			mark(&"descendre")
	if on_floor:
		if not _was_on_floor and dug_refuge() and pos.y >= _last_floor_y + DESCENT_MIN:
			mark(&"descendre")
		_last_floor_y = pos.y
	_was_on_floor = on_floor
	# Parler à Vernelle (facultatif) : la première boîte est affichée.
	var talk: NpcTalk = arena.get("npc_talk")
	if talk != null and talk.is_open() and talk.talking_to != null and talk.talking_to.npc_id == &"vernelle":
		mark(&"parler")
	# Pantin : coups de CE joueur comptés par l'hôte (répliqués à l'invité).
	var p := _pantin()
	var slot: int = h.player_slot
	if p != null:
		if int(p.hits_by_slot.get(slot, 0)) >= HITS_NEEDED:
			mark(&"attaquer")
		if int(p.zone_hits_by_slot.get(slot, 0)) >= 1:
			mark(&"zone")
	var zcd: float = h.zone_cd.remaining
	if zcd > _prev_zone_cd + 0.5 and p != null and absf(pos.x - p.global_position.x) < NEAR_PANTIN:
		mark(&"zone")  # zone lancée près du pantin
	_prev_zone_cd = zcd
	var bag := _bag()
	if bag != null and (bag.dodges_of(slot) >= 1 or bag.fails_of(slot) >= GuideBag.MAX_FAILS):
		mark(&"esquiver")
	var cur := current_step()
	if cur != _first_invite:
		_first_invite = cur
		if cur != &"" and cur != &"bouger":
			var key: String = "guide.bulle.%s" % cur
			if (cur == &"sauter" or cur == &"descendre") and _bourg():
				key += "_bourg"
			elif (cur == &"sauter" or cur == &"descendre") and dug_refuge():
				key += "_j8"
			_say(key, true)


## Approche d'une sortie : mention de la vasque puis bulle du départ (une seule fois chacune) ; aucune mise en avant
## d'une sortie plutôt que l'autre.
func _check_exit_approach(h: Hero) -> void:
	if _bourg():
		# Le départ du Refuge bourg est le puits (Crêtes et Forêt fermées) : la bulle part près de la margelle.
		if absf(h.global_position.x - RefugeBourg.WELL_X) <= NEAR_EXIT and absf(h.global_position.y - RefugeBourg.FLOOR_Y) <= 30.0:
			_say(_coop_key("guide.bulle.depart"), true)
			_say("guide.bulle.vasque")
		return
	for g: SectorGate in arena.gates:
		var c: Vector2 = g.rect().get_center()
		if absf(h.global_position.x - c.x) <= NEAR_EXIT and absf(h.global_position.y - g.rect().end.y) <= 60.0:
			# Près d'une porte, la bulle du départ passe EN PREMIER (la vasque attend derrière elle).
			_say(_coop_key("guide.bulle.depart"), true)
			_say("guide.bulle.vasque")
			return


## Invité d'un hôte qui ne fournit ni pantin ni sac (version sans guide) : E5–E7 « non disponibles ici », sans bruit.
func _check_props_available() -> void:
	if _pantin() != null:
		unavailable.clear()
	elif _refuge_time >= PROPS_WAIT and unavailable.is_empty():
		for s: StringName in [&"attaquer", &"zone", &"esquiver"]:
			unavailable[s] = true
		if all_required_done():
			_say(_coop_key("guide.bulle.depart"))
			_say("guide.bulle.vasque")


func _pantin() -> TrainingDummy:
	if pantin != null and is_instance_valid(pantin) and pantin.is_inside_tree():
		return pantin
	for n: Node in get_tree().get_nodes_in_group(GuideBag.PANTIN_GROUP):
		var d := n as TrainingDummy
		if d != null and arena.is_ancestor_of(d) and not d.is_queued_for_deletion():
			return d
	return null


func _bag() -> GuideBag:
	var p := _pantin()
	return p.guide_bag if p != null else null


## Hôte/solo : pantin et sac présents au Refuge tant qu'un joueur est guidé ; le sac ne vise que les joueurs guidés
## dont l'esquive n'est pas encore acquise.
func _host_props(in_refuge: bool) -> void:
	var guided: Array[int] = []
	if active:
		guided.append(_slot())
	if arena.net != null and arena.net.guest_guided():
		_guest_until = _clock + 1.0
	if _clock < _guest_until:
		guided.append(NetSync.GUEST_SLOT)
	for s: int in test_guided_slots:
		if not guided.has(s):
			guided.append(s)
	if not in_refuge:
		pantin = null
		return
	if test_no_props:
		return
	var p := _pantin()
	if p == null and not guided.is_empty():
		pantin = arena._spawn(TestArena.DUMMY_SCENE, Vector2(pantin_x(), ground_y())) as TrainingDummy
		pantin.make_guide_pantin(BAG_OFFSET)
	elif p != null and guided.is_empty():
		# Plus personne n'est guidé : pantin et sac retirés (le sac ne vise plus personne, même armé).
		p.get_parent().remove_child(p)
		p.queue_free()
		pantin = null
		return
	var bag := _bag()
	if bag != null:
		var needy: Array[int] = []
		for s: int in guided:
			if bag.dodges_of(s) == 0 and bag.fails_of(s) < GuideBag.MAX_FAILS:
				needy.append(s)
		bag.needy_slots = needy


## Événements du sac (hôte ou état reçu) : bulles de Vernelle, visibles des deux joueurs.
func _watch_bag() -> void:
	var bag := _bag()
	if bag == null or bag.event_seq == _bag_seq:
		return
	_bag_seq = bag.event_seq
	match bag.event_kind:
		"windup":
			_say("guide.bulle.esquiver", true, true)
		"hit":
			if bag.fails_of(bag.event_slot) >= GuideBag.MAX_FAILS:
				_say("guide.bulle.esquiver.assez", true, true)
			else:
				_say("guide.bulle.esquiver.rate", true, true)


## E8 : première prise sur un piédestal, première gorgée à une source (1re expédition, après le Refuge).
func _check_e8(h: Hero) -> void:
	if h == null or (not e8_take_pending and not e8_drink_pending and not e8_revive_pending):
		return
	if e8_take_pending and _loadout_signature(h) != _loadout_sig:
		e8_take_pending = false  # attribution réussie (ajout OU remplacement), vue aussi chez l'invité (équipement répliqué)
	if e8_revive_pending:
		var reviving: bool = h.is_reviving()
		var partner: Hero = _partner()
		if _was_reviving and not reviving and partner != null and not partner.is_dead():
			e8_revive_pending = false  # première relève réussie
		_was_reviving = reviving
	if e8_drink_pending:
		for n: Node in get_tree().get_nodes_in_group(&"heal_sources"):
			var s := n as HealSource
			if s != null and s.used_by.has(h.player_slot):
				e8_drink_pending = false


func _loadout_signature(h: Hero) -> String:
	if h == null:
		return ""
	return "%s|%s" % [str(h.loadout.relics), h.loadout.technique]


## Hôte/solo : récompense attribuée (RewardPedestal.taken, branché par l'arène) : E8 « prendre » faite pour ce joueur.
func note_reward_taken(slot: int) -> void:
	if arena != null and slot == _slot():
		e8_take_pending = false


## Joueur parti ou place réattribuée : ses compteurs sur le pantin et le sac sont effacés (un nouvel invité n'hérite
## jamais des gestes de l'ancien J2). Une reconnexion du même invité ne passe pas par ici.
func forget_slot(slot: int) -> void:
	var p := _pantin()
	if p != null:
		p.forget_slot(slot)


func _partner() -> Hero:
	if arena == null:
		return null
	for slot: int in (arena.heroes as Dictionary):
		if slot != _slot():
			return arena.hero_for_slot(slot)
	return null


func _push_hud() -> void:
	var hud: Variant = arena.get("hud") if arena != null else null
	if hud == null:
		return
	hud.guide_take_pending = e8_take_pending
	hud.guide_drink_pending = e8_drink_pending
	hud.guide_active = active


# --- Dialogue de Vernelle (E4) -------------------------------------------------------------------

## Appelé par NpcTalk à l'ouverture : pendant le guide, la première conversation avec Vernelle est celle du guide
## (pantin, sac, puis la vasque) ; ensuite, ses répliques ordinaires.
func vernelle_override(npc: NpcActor) -> Array[String]:
	var out: Array[String] = []
	if not active or _vernelle_said or npc == null or npc.npc_id != &"vernelle":
		return out
	_vernelle_said = true
	_said["guide.bulle.vasque"] = true
	out.assign(GuideTexts.vernelle_parler())
	return out


# --- Bulles et invites ---------------------------------------------------------------------------

## Bulle de Vernelle (une seule fois par clé, sauf `repeatable`) ; `now` remplace la bulle en cours (les bulles en
## attente restent en file).
func _say(key: String, now: bool = false, repeatable: bool = false) -> void:
	if _said.has(key) and not repeatable:
		return
	_said[key] = true
	if now:
		_show_bubble(key)
	elif _bubble_left <= 0.0:
		_show_bubble(key)
	else:
		_queue.append(key)


func _show_bubble(key: String) -> void:
	_bubble_key = key
	_bubble_label.text = GuideTexts.shown(key)
	_bubble_label.add_theme_font_size_override("font_size", GameSettings.font(12))
	_bubble_left = BUBBLE_TIME
	_bubble.reset_size()
	_bubble.visible = _vernelle() != null


func _next_bubble() -> void:
	if _queue.is_empty():
		_bubble.visible = false
		_bubble_key = ""
		return
	_show_bubble(_queue.pop_front())


func bubble_text() -> String:
	return _bubble_label.text if _bubble.visible else ""


func bubble_key() -> String:
	return _bubble_key if _bubble.visible else ""


func _vernelle() -> NpcActor:
	if arena == null:
		return null
	for n: Node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var a := n as NpcActor
		if a != null and a.npc_id == &"vernelle" and arena.is_ancestor_of(a):
			return a
	return null


func _update_bubble_position() -> void:
	if _bubble_left > 0.0 and _bubble_key != "":
		# Masquée sous une boîte de dialogue ouverte (elle reste en cours et réapparaît à la fermeture).
		var talk: NpcTalk = arena.get("npc_talk") if arena != null else null
		_bubble.visible = _vernelle() != null and not (talk != null and talk.is_open())
	if not _bubble.visible:
		return
	var v := _vernelle()
	if v == null:
		_bubble.visible = false
		return
	var sz: Vector2 = _bubble.get_combined_minimum_size()
	_bubble.size = sz
	var body: float = float(NpcDefs.DEFS[&"vernelle"]["body"])
	var p: Vector2 = v.global_position + Vector2(-sz.x * 0.5, -body - 30.0 - sz.y)
	# Toujours dans l'écran (bords de la caméra).
	var cam: Camera2D = arena.get("camera")
	if cam != null:
		var c: Vector2 = cam.get_screen_center_position()
		p.x = clampf(p.x, c.x - 316.0, c.x + 316.0 - sz.x)
		p.y = maxf(p.y, c.y - 176.0)
	_bubble.position = p.round()


## Texte de l'invite à montrer maintenant pour le héros local ("" = aucune).
func invite_text() -> String:
	var h := _hero()
	if not active:
		# E8 coop : première relève renforcée (invite au-dessus du héros local, près de l'allié à terre).
		var partner := _partner()
		if e8_revive_pending and h != null and not h.is_dead() and partner != null and partner.is_dead() and not partner.absent \
				and partner.global_position.distance_to(h.global_position) <= Hero.REVIVE_RANGE * 3.0:
			return GuideTexts.shown("guide.invite.relever")
		return ""
	if h == null or h.is_dead():
		return ""
	var talk: NpcTalk = arena.get("npc_talk")
	if talk != null and (talk.is_open() or talk.target != null):
		return ""  # l'invite « parler » du PNJ, ou la boîte, a la priorité
	var cur := current_step()
	match cur:
		&"":
			return ""
		&"descendre":
			if _bourg():
				return GuideTexts.shown("guide.invite.descendre_bourg")
			if dug_refuge():
				return GuideTexts.shown("guide.invite.descendre_j8")
			return GuideTexts.shown("guide.invite.descendre")
		&"attaquer":
			if not _near_pantin(h):
				return ""
			if h.data != null and h.data.kind == HeroData.Kind.MAGE:
				return GuideTexts.shown("guide.invite.attaquer.mage")
			return GuideTexts.shown("guide.invite.attaquer")
		&"zone":
			return GuideTexts.shown("guide.invite.zone") if _near_pantin(h) else ""
		&"esquiver":
			var bag := _bag()
			if bag == null or absf(h.global_position.x - bag.global_position.x) > NEAR_BAG:
				return ""
			return GuideTexts.shown("guide.invite.esquiver")
	return GuideTexts.shown("guide.invite.%s" % cur)


func _near_pantin(h: Hero) -> bool:
	var p := _pantin()
	return p != null and absf(h.global_position.x - p.global_position.x) < NEAR_PANTIN


func _update_invite() -> void:
	var text: String = invite_text()
	_invite.visible = text != ""
	if text == "":
		return
	var h := _hero()
	_invite.text = text
	_invite.add_theme_font_size_override("font_size", GameSettings.font(12))
	var w: float = 360.0 if GameSettings.large_text else 260.0
	_invite.size = Vector2(w, 18)
	var p: Vector2 = h.global_position + h.visual_offset + Vector2(-w * 0.5, -62.0 - (GameSettings.font(12) - GameSettings.FONT_NATIVE))
	var cam: Camera2D = arena.get("camera")
	if cam != null:
		var c: Vector2 = cam.get_screen_center_position()
		p.x = clampf(p.x, c.x - 320.0, c.x + 320.0 - w)
		p.y = maxf(p.y, c.y - 176.0)
	_invite.position = p.round()


func invite_shown() -> String:
	return _invite.text if _invite.visible else ""
