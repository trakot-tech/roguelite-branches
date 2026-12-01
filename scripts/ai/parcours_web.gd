class_name ParcoursWeb
extends Node
## Télémétrie et pilote automatique de la VERSION NAVIGATEUR, pour le parcours automatique de la CI
## (tools/parcours_web.py). DÉSACTIVÉ PAR DÉFAUT : rien n'est créé sans paramètre d'URL explicite.
##   ?parcours=1   : télémétrie seule (état exposé dans window.__etat, lignes « [parcours] » dans la console) ;
##   ?autopilote=1 : télémétrie + un HeroBot parcourt l'expédition (refuge -> route -> carrefour -> repaire), une fois
##                   le début guidé terminé OU dès que la page pose window.__autopilote_go = true.
##   ?route=B      : route visée par le pilote (A par défaut) ;
##   ?heros=mage   : héros joué (Sabreur par défaut), seulement avec ?parcours=1 / ?autopilote=1.
## Hors navigateur, la lecture de l'URL renvoie toujours vide : aucun effet sur le jeu de bureau ni sur les tests.

## Tests : force un mode ("parcours" ou "autopilote") sans navigateur.
static var force_mode: String = ""

var arena: TestArena
var autopilot: bool = false
var route: String = "A"
var bot: HeroBot
var runner: RouteRunner
var runner_done: bool = false
var visited: Array[String] = []
var outcomes: Array[String] = []
var frame_log: Array = []  # [temps_ms, delta_ms]
var last_sector_stats: Dictionary = {}
var _clock: float = 0.0
var _state_timer: float = 0.0
var _beat_timer: float = 0.0
var _go_timer: float = 0.0
var _started: bool = false
var _steps: Array[String] = []
var _ms0: int = 0


## Valeur d'un paramètre d'URL (« » si absent ou hors navigateur). Le JavaScript évalué est CONSTANT : le nom de la clé
## n'y est jamais interpolé ; les paramètres sont relus côté GDScript comme des données.
static func url_param(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify(Object.fromEntries(new URLSearchParams(window.location.search)))", true)
	var parsed: Variant = JSON.parse_string(str(raw)) if raw != null else null
	if parsed is Dictionary and (parsed as Dictionary).has(key):
		return str((parsed as Dictionary)[key])
	return ""


## Terrain demandé par l'URL : pris en compte SEULEMENT quand un mode de parcours (?parcours=1 / ?autopilote=1) est actif.
static func terrain_override() -> String:
	if requested_mode() == "":
		return ""
	return url_param("terrain")


## Héros demandé par l'URL (?heros=mage|sabreur) : pris en compte SEULEMENT quand un mode de parcours est actif, sinon &"".
static func hero_override() -> StringName:
	if requested_mode() == "":
		return &""
	var h: String = url_param("heros")
	return StringName(h) if h == "mage" or h == "sabreur" else &""


## "" (défaut), "parcours" ou "autopilote".
static func requested_mode() -> String:
	if force_mode != "":
		return force_mode
	if url_param("autopilote") == "1":
		return "autopilote"
	if url_param("parcours") == "1":
		return "parcours"
	return ""


## Appelé par le menu après la création de l'arène ; null (et rien d'ajouté) si aucun mode n'est demandé.
static func attach_if_requested(p_arena: TestArena) -> ParcoursWeb:
	var mode: String = requested_mode()
	if mode == "":
		return null
	var node := ParcoursWeb.new()
	node.name = "ParcoursWeb"
	node.arena = p_arena
	node.autopilot = mode == "autopilote"
	var r: String = url_param("route")
	if r == "A" or r == "B":
		node.route = r
	p_arena.add_child(node)
	return node


func _ready() -> void:
	_ms0 = Time.get_ticks_msec()
	arena.sector_entered.connect(_on_sector)
	arena.encounter_outcome.connect(_on_outcome)
	print("[parcours] actif : pilote=%s route=%s" % [autopilot, route])
	_on_sector(arena.encounter, "")


func _on_sector(sector: StringName, _entry: String) -> void:
	visited.append(String(sector))
	# Chargement du secteur = plus longue image des 2 dernières secondes (le chargement est synchrone).
	var worst: float = 0.0
	for f: Array in frame_log:
		worst = maxf(worst, float(f[1]))
	last_sector_stats = {"secteur": String(sector), "image_max_ms": snappedf(worst, 0.1)}
	print("[parcours] secteur=%s image_max_2s=%.0f ms t=%d s" % [sector, worst, (Time.get_ticks_msec() - _ms0) / 1000])


func _on_outcome(o: Dictionary) -> void:
	outcomes.append("%s:%s" % [o.get("enc", ""), o.get("result", "")])
	print("[parcours] issue=%s" % outcomes[-1])


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	frame_log.append([now, delta * 1000.0])
	while not frame_log.is_empty() and now - int(frame_log[0][0]) > 2000:
		frame_log.pop_front()
	_clock += delta
	if arena.guide != null:
		_steps_synced()
	_state_timer += delta
	if _state_timer >= 0.2:
		_state_timer = 0.0
		_publish()
	_beat_timer += delta
	if _beat_timer >= 5.0:
		_beat_timer = 0.0
		var h: Hero = arena.local_hero()
		if h != null:
			print("[parcours] battement secteur=%s pos=(%d,%d) pv=%d restants=%d action=%s" % [arena.encounter, h.global_position.x,
				h.global_position.y, h.health.hp, arena._remaining, bot.last_action if bot != null else "-"])
	if autopilot and not _started:
		_go_timer += delta
		if _go_timer >= 0.5:
			_go_timer = 0.0
			if _may_start():
				_start_bot()


func _steps_synced() -> void:
	var g: DebutGuide = arena.guide
	for s: StringName in g.done.keys():
		if not _steps.has(String(s)):
			_steps.append(String(s))
			print("[parcours] geste_guide=%s" % s)


func _may_start() -> bool:
	if arena.local_hero() == null:
		return false
	var g: DebutGuide = arena.guide
	if g == null or not g.local_enabled or g.finish_reason != "" or GameSettings.guide_done:
		return true
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("!!window.__autopilote_go", true))
	return false


func _start_bot() -> void:
	_started = true
	var h: Hero = arena.local_hero()
	bot = HeroBot.new()
	bot.hero = h
	bot.collect_rewards = false
	arena.add_child(bot)
	runner = RouteRunner.new()
	runner.route = route
	arena.add_child(runner)
	var bots: Array[HeroBot] = [bot]
	runner.start(arena, bots)
	runner.finished.connect(func(ok: bool) -> void:
		runner_done = true
		print("[parcours] boucle_terminee succes=%s secteurs=%s" % [ok, ",".join(runner.visited)]))
	print("[parcours] pilote automatique démarré (secteur %s)" % arena.encounter)


func _publish() -> void:
	if not OS.has_feature("web"):
		return
	var h: Hero = arena.local_hero()
	var d: Dictionary = {"secteur": String(arena.encounter), "t_ms": Time.get_ticks_msec() - _ms0, "visites": visited,
		"issues": outcomes, "pilote": _started, "boucle_finie": runner_done, "image_max_ms": last_sector_stats.get("image_max_ms", 0.0),
		"restants": arena._remaining}
	d["seed"] = str(arena.world.world_seed)
	d["route"] = arena.run.get("route", "")
	if arena.conflict != null:
		d["camp"] = String(arena.conflict.alignment)
	if h != null:
		d["heros"] = String(h.data.hero_id)
		d["x"] = snappedf(h.global_position.x, 0.1)
		d["y"] = snappedf(h.global_position.y, 0.1)
		d["pv"] = h.health.hp
		d["sol"] = h.is_on_floor()
	var g: DebutGuide = arena.guide
	if g != null:
		d["guide_actif"] = g.active
		d["guide_fait"] = g.done.keys().map(func(k: Variant) -> String: return String(k))
		var p: TrainingDummy = g._pantin()
		if p != null:
			d["pantin_x"] = snappedf(p.global_position.x, 0.1)
			var bag: GuideBag = p.guide_bag
			if bag != null:
				d["sac_x"] = snappedf(bag.global_position.x, 0.1)
				d["sac_phase"] = int(bag.phase)
	JavaScriptBridge.eval("window.__etat = " + JSON.stringify(d), true)
