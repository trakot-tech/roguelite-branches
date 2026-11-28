extends Node
## Rapport d'équilibrage Sabreur / Mage par combats complets simulés (bot, arène réelle).
## godot --headless --path . --fixed-fps 60 res://tests/balance_report.tscn -- --out=<fichier.md>
## Code de sortie 1 si un critère de parité échoue. Le bot n'est PAS un joueur humain :
## ces chiffres comparent les héros entre eux à pilotage égal, ils ne valident pas le ressenti.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const HEROES: Array[HeroData] = [preload("res://data/heroes/sabreur.tres"), preload("res://data/heroes/mage.tres")]
const ENCOUNTERS: Array[StringName] = [&"grunts", &"boss"]
const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6]
const REACTIONS: Array[float] = [0.25, 0.4]
const TIMEOUT_S: float = 240.0
## Critères [P] : chaque héros gagne au moins 80 % des combats au réflexe 0,25 s,
## et aucun ne met plus de 1,5x le temps de l'autre en moyenne sur une même rencontre.
const MIN_WIN_RATE: float = 0.8
const MAX_TIME_RATIO: float = 1.5

var _out_path: String = "user://balance_report.md"
var _rows: Array[Dictionary] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
	var failures: Array[String] = []
	for reaction: float in REACTIONS:
		for enc: StringName in ENCOUNTERS:
			for hero_data: HeroData in HEROES:
				for s: int in SEEDS:
					_rows.append(await _fight(hero_data, enc, s, reaction))
	var det_a: Dictionary = await _fight(HEROES[0], &"boss", 1, 0.25)
	var det_b: Dictionary = await _fight(HEROES[0], &"boss", 1, 0.25)
	var deterministic: bool = det_a["frames"] == det_b["frames"] and det_a["damage"] == det_b["damage"]
	if not deterministic:
		failures.append("combat non deterministe a graine egale")
	var md := _summary(failures)
	md += "\nDéterminisme (même graine, même pilotage → même résultat, rejoué dans le même processus ; la reproductibilité entre deux lancements n'est pas démontrée ici) : %s\n" % ("OUI" if deterministic else "NON")
	md += "\nLimites : le bot n'est pas un humain (réflexe simulé, bruit de timing ±0,08 s, aucune erreur de manipulation). Le Mage est piloté à 70–160 px du boss : un joueur qui reste plus loin modifierait la fréquence des attaques à distance.\n"
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	f.store_string(md)
	f.close()
	print(md)
	print("Rapport ecrit : ", _out_path)
	get_tree().quit(1 if not failures.is_empty() else 0)


func _fight(hero_data: HeroData, enc: StringName, s: int, reaction: float) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = enc
	arena.auto_respawn = false
	arena.boss_seed = s
	var hero: Hero = arena.get_node("Hero")
	hero.data = hero_data
	hero.use_device_input = false
	add_child(arena)
	var bot := HeroBot.new()
	bot.hero = hero
	bot.reaction_delay = reaction
	bot.noise_seed = s
	arena.add_child(bot)
	var cleared: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: cleared[0] = true)
	await get_tree().physics_frame
	# La graine fait varier : RNG du boss, bruit de timing du bot, positions des ennemis de base.
	var spread := RandomNumberGenerator.new()
	spread.seed = s
	for node: Node in arena.actors.get_children():
		if node is Grunt:
			(node as Grunt).position.x += spread.randf_range(-40.0, 40.0)
	var frames: int = 0
	var max_frames: int = int(TIMEOUT_S * 60.0)
	while not cleared[0] and not hero.is_dead() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
	var row := {"hero": hero_data.display_name, "enc": enc, "seed": s, "reaction": reaction,
		"win": cleared[0] and not hero.is_dead(), "frames": frames, "damage": hero.damage_taken,
		"hits": hero.hits_taken, "hp_left": hero.health.hp, "timeout": frames >= max_frames}
	arena.queue_free()
	await get_tree().physics_frame
	return row


func _summary(failures: Array[String]) -> String:
	var md := "# Rapport d'équilibrage J1-b (bot, simulation)\n\n"
	md += "Pilotage identique pour les deux héros (bot à réflexe humain simulé). %d combats, graines %s, délai max %d s.\n\n" % [_rows.size(), str(SEEDS), int(TIMEOUT_S)]
	md += "| Réflexe | Rencontre | Héros | Victoires | Temps moyen (s) | Dégâts subis moy. | Coups subis moy. | PV restants moy. |\n|---|---|---|---|---|---|---|---|\n"
	for reaction: float in REACTIONS:
		for enc: StringName in ENCOUNTERS:
			var times: Dictionary = {}
			var rates: Dictionary = {}
			for hero_data: HeroData in HEROES:
				var rows: Array[Dictionary] = _rows.filter(func(r: Dictionary) -> bool:
					return r["hero"] == hero_data.display_name and r["enc"] == enc and is_equal_approx(r["reaction"], reaction))
				var wins: int = rows.filter(func(r: Dictionary) -> bool: return r["win"]).size()
				var t_sum: float = 0.0
				var dmg: float = 0.0
				var hits: float = 0.0
				var hp: float = 0.0
				for r: Dictionary in rows:
					t_sum += r["frames"] / 60.0
					dmg += r["damage"]
					hits += r["hits"]
					hp += r["hp_left"]
				var n: float = maxf(rows.size(), 1)
				times[hero_data.display_name] = t_sum / n
				rates[hero_data.display_name] = wins / n
				md += "| %.2f s | %s | %s | %d/%d | %.1f | %.1f | %.1f | %.0f |\n" % [reaction, enc, hero_data.display_name, wins, rows.size(), t_sum / n, dmg / n, hits / n, hp / n]
				if is_equal_approx(reaction, REACTIONS[0]) and wins / n < MIN_WIN_RATE:
					failures.append("%s gagne moins de %d %% contre %s" % [hero_data.display_name, int(MIN_WIN_RATE * 100), enc])
			if is_equal_approx(reaction, REACTIONS[0]):
				var ts: Array = times.values()
				var ratio: float = maxf(ts[0], ts[1]) / maxf(minf(ts[0], ts[1]), 0.001)
				md += "| | | **rapport de temps** | | **x%.2f** | | | |\n" % ratio
				if ratio > MAX_TIME_RATIO:
					failures.append("ecart de temps x%.2f sur %s" % [ratio, enc])
	md += "\nCritères [P] : victoires >= %d %% au réflexe %.2f s ; rapport de temps <= x%.1f.\n" % [int(MIN_WIN_RATE * 100), REACTIONS[0], MAX_TIME_RATIO]
	md += "Résultat : %s\n" % ("CONFORME" if failures.is_empty() else "NON CONFORME — " + "; ".join(failures))
	return md
