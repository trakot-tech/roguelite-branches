class_name FumeeExport
extends Node
## Fumée de la version EXPORTÉE (binaire Linux lancé en headless par la CI) : INACTIF par défaut, demandé par « -- --solo --fumee ».
## Attend que l'arène soit en place au refuge avec un héros vivant, laisse tourner la physique quelques secondes, puis imprime
## « FUMEE OK ... » et quitte avec le code 0 ; sinon « FUMEE ECHEC ... » et le code 1 après le délai.
## Aucun effet sur le jeu normal ni sur les tests (le menu n'ajoute ce nœud que sur l'argument --fumee).

const SETTLE_FRAMES: int = 180
const TIMEOUT_S: float = 90.0

const PUITS_PATH: Array[StringName] = [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT,
	BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START]

var arena: TestArena
var play_puits: bool = false
var _bot: HeroBot
var _puits_step: int = 0
var _geolier_defeated: bool = false
var _frames: int = 0
var _t0: int = 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	if play_puits:
		arena.auto_respawn = false
		_bot = HeroBot.new()
		_bot.hero = arena.local_hero()
		_bot.nav_arena = arena
		_bot.use_techniques = true
		_bot.collect_rewards = true
		arena.add_child.call_deferred(_bot)
		arena.sector_entered.connect(_on_puits_sector)
		_on_puits_sector(arena.encounter, "")
		return
	print("FUMEE demarree : secteur demande %s" % arena.start_encounter)


func _physics_process(_delta: float) -> void:
	if play_puits:
		if not is_instance_valid(_bot.hero) or _bot.hero.is_dead() \
				or Time.get_ticks_msec() - _t0 > 420000:
			_fail_puits()
		return
	var hero: Hero = arena.local_hero()
	if hero != null and arena.encounter == SectorDefs.START and not hero.is_dead():
		_frames += 1
		if _frames >= SETTLE_FRAMES:
			print("FUMEE OK : secteur=%s heros=%s pv=%d position=(%d,%d) terrain=%s images=%d" % [arena.encounter, hero.data.hero_id,
				hero.health.hp, hero.global_position.x, hero.global_position.y, "creuse" if arena.generated_routes else "classique", _frames])
			get_tree().quit(0)
		return
	if (Time.get_ticks_msec() - _t0) / 1000.0 > TIMEOUT_S:
		print("FUMEE ECHEC : refuge non atteint en %d s (secteur=%s, heros=%s)" % [int(TIMEOUT_S), arena.encounter, hero != null])
		get_tree().quit(1)


func _on_puits_sector(sector: StringName, _entry: String) -> void:
	if _puits_step >= PUITS_PATH.size() or sector != PUITS_PATH[_puits_step]:
		_fail_puits()
		return
	print("FUMEE PUITS : secteur=%s" % sector)
	_puits_step += 1
	if _puits_step == PUITS_PATH.size():
		var log_entries := arena.world.expedition_log
		if not log_entries.is_empty() and log_entries[-1].get("outcome", "") == "fin_contenu" \
				and _geolier_defeated:
			print("FUMEE PUITS OK : Geôlier vaincu, retour au Refuge")
			get_tree().quit(0)
		else:
			_fail_puits()
		return
	if sector == BiomeLayout.BOSS and (not is_instance_valid(arena.tier_boss) or not arena.tier_boss is Geolier):
		_fail_puits()
		return
	if sector == BiomeLayout.EXIT:
		_geolier_defeated = arena.run.get("biome_boss_defeated", "") == "boss_geolier"
	_bot.set_plan([], &"exit_a" if sector == SectorDefs.START else &"puits_passage")


func _fail_puits() -> void:
	print("FUMEE PUITS ECHEC : secteur=%s étape=%d dernier ordre=%s" %
		[arena.encounter, _puits_step, _bot.last_action])
	set_physics_process(false)
	get_tree().quit(1)
