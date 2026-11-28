extends Node
## Rapport de combat des chefs de faction (J5-a) : vrais combats dans l'arène, pilotés par bot.
## godot --headless --path . --fixed-fps 60 res://tests/chief_report.tscn -- --out=<fichier.md>
## Mesures : victoires et durées solo (Sabreur, Mage) contre chaque chef, coop, répartition de
## l'attention, et pression subie selon la position (perché, à distance, au contact).
## Le bot n'est PAS un joueur humain : ces chiffres comparent, ils ne valident pas le ressenti.
## Code de sortie 1 si un critère [P] échoue.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const CHIEFS: Array[StringName] = [&"chef_puits", &"chef_cretes"]
const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6]
const TIMEOUT_S: float = 240.0
## Critères [P] : chaque héros bat chaque chef dans ≥ 4 combats sur 6 au réflexe 0,25 s ;
## écart de durée Sabreur/Mage ≤ ×1,5 ; coop : attention équilibrée (écart ≤ 2 attaques) ;
## un héros perché subit une menace au moins toutes les 6 s en moyenne.
const MIN_WINS: int = 4
const MAX_TIME_RATIO: float = 1.5

var _out_path: String = "user://chief_report.md"
var _lines: Array[String] = []
var _failures: Array[String] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
	_lines.append("# Rapport de combat des chefs (J5-a, généré)\n")
	_lines.append("Bots (réflexe 0,25 s, bruit ±0,08 s) ≠ joueurs humains. PV pleins, arène du repaire.\n")
	_lines.append("## Solo\n\n| Chef | Héros | Victoires | Durée moy. (s) | Dégâts subis moy. | PV restants moy. |\n|---|---|---|---|---|---|")
	for chief: StringName in CHIEFS:
		var times: Dictionary = {}
		for data: HeroData in [SABREUR, MAGE]:
			var wins: int = 0
			var t_sum: float = 0.0
			var dmg: float = 0.0
			var hp: float = 0.0
			for s: int in SEEDS:
				var r := await _fight([data], chief, s)
				if r["won"]:
					wins += 1
					t_sum += r["time"]
				dmg += r["damage"][0]
				hp += r["hp"][0]
			var avg_t: float = t_sum / maxf(wins, 1)
			times[data.display_name] = avg_t
			_lines.append("| %s | %s | %d / %d | %.1f | %.0f | %.0f |" % [chief, data.display_name, wins, SEEDS.size(), avg_t, dmg / SEEDS.size(), hp / SEEDS.size()])
			if wins < MIN_WINS:
				_failures.append("%s : %s gagne %d/%d" % [chief, data.display_name, wins, SEEDS.size()])
		var ta: float = float(times.get("Sabreur", 0.0))
		var tb: float = float(times.get("Mage", 0.0))
		if ta > 0.0 and tb > 0.0 and maxf(ta, tb) / minf(ta, tb) > MAX_TIME_RATIO:
			_failures.append("%s : durées Sabreur %.0f s / Mage %.0f s (> x%.1f)" % [chief, ta, tb, MAX_TIME_RATIO])
	_lines.append("\n## Coop (Sabreur + Mage)\n\n| Chef | Victoires | Durée moy. (s) | Attaques reçues J1 / J2 (moy.) |\n|---|---|---|---|")
	for chief: StringName in CHIEFS:
		var wins: int = 0
		var t_sum: float = 0.0
		var a1: float = 0.0
		var a2: float = 0.0
		for s: int in [1, 2, 3, 4]:
			var r := await _fight([SABREUR, MAGE], chief, s)
			if r["won"]:
				wins += 1
				t_sum += r["time"]
			a1 += float(r["attacks_on"].get(1, 0))
			a2 += float(r["attacks_on"].get(2, 0))
		_lines.append("| %s | %d / 4 | %.1f | %.1f / %.1f |" % [chief, wins, t_sum / maxf(wins, 1), a1 / 4.0, a2 / 4.0])
		if absf(a1 - a2) / 4.0 > 2.0:
			_failures.append("%s coop : attention déséquilibrée (%.1f / %.1f)" % [chief, a1 / 4.0, a2 / 4.0])
	_lines.append("\n## Pression selon la position (héros qui ne fait qu'esquiver, 30 s)\n\n| Chef | Position | Menaces visant le héros | Intervalle moyen (s) | Dégâts subis |\n|---|---|---|---|---|")
	for chief: StringName in CHIEFS:
		for pos_name: String in ["perche", "pilier", "distance", "contact"]:
			var r := await _pressure(chief, pos_name)
			_lines.append("| %s | %s | %d | %.1f | %d |" % [chief, pos_name, r["threats"], r["interval"], r["damage"]])
			if (pos_name == "perche" or pos_name == "pilier") and float(r["interval"]) > 6.0:
				_failures.append("%s : héros perché quasi intouchable (une menace toutes les %.1f s)" % [chief, r["interval"]])
	_lines.append("\nÉchecs de critère : %d" % _failures.size())
	for f: String in _failures:
		_lines.append("- " + f)
	var md := "\n".join(_lines) + "\n"
	var file := FileAccess.open(_out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(md)
	print(md)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _new_arena(chief: StringName, s: int, datas: Array) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = chief
	arena.auto_respawn = false
	arena.boss_seed = s
	var h: Hero = arena.get_node("Hero")
	h.data = datas[0]
	h.use_device_input = false
	add_child(arena)
	await get_tree().physics_frame
	if datas.size() > 1:
		arena.spawn_guest((datas[1] as HeroData).hero_id)
		arena.load_sector(chief)
		await get_tree().physics_frame
	return arena


func _fight(datas: Array, chief: StringName, s: int) -> Dictionary:
	var arena := await _new_arena(chief, s, datas)
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		var bot := HeroBot.new()
		bot.hero = h
		bot.reaction_delay = 0.25
		bot.noise_seed = s * 10 + h.player_slot
		arena.add_child(bot)
		bots.append(bot)
	var by_attack: Dictionary = {}
	for h: Hero in arena.present_heroes():
		h.hurt.connect(func(info: DamageInfo) -> void: by_attack[info.ability_id] = int(by_attack.get(info.ability_id, 0)) + info.amount)
	var won: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
	var frames: int = 0
	var boss := arena.tier_boss
	while not won[0] and frames < int(TIMEOUT_S * 60.0):
		await get_tree().physics_frame
		frames += 1
		if arena.present_heroes().all(func(h: Hero) -> bool: return h.is_dead()):
			break
	var r := {"won": won[0], "time": frames / 60.0, "damage": [], "hp": [],
		"attacks_on": boss.attacks_on.duplicate() if is_instance_valid(boss) else {}}
	for h: Hero in arena.present_heroes():
		r["damage"].append(h.damage_taken)
		r["hp"].append(h.health.hp)
	print("%s %s graine %d : %s en %.1f s, degats %s par attaque %s" % [chief, "+".join(datas.map(func(d: HeroData) -> String: return d.display_name)), s, "VICTOIRE" if won[0] else "echec", r["time"], str(r["damage"]), str(by_attack)])
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return r


## Héros qui ne fait qu'esquiver (aucune attaque) à une position donnée : combien de menaces
## du chef le visent réellement (zones annoncées qui le recouvrent) et à quel rythme.
func _pressure(chief: StringName, pos_name: String) -> Dictionary:
	var arena := await _new_arena(chief, 1, [MAGE])
	var h := arena.hero
	match pos_name:
		"pilier":
			h.global_position = Vector2(221, 272)  # sommet du pilier fragile gauche
		"perche":
			h.global_position = Vector2(320, 214)
		"distance":
			h.global_position = Vector2(60, 320)
		"contact":
			h.global_position = Vector2(430, 320)
	var bot := HeroBot.new()
	bot.hero = h
	bot.offense_enabled = false
	bot.reaction_delay = 0.25
	arena.add_child(bot)
	var seen: Dictionary = {}
	var hits: Array[float] = []
	for f: int in 30 * 60:
		await get_tree().physics_frame
		if h.is_dead():
			break
		# Corps réel du héros (aucune marge) : seules les zones qui le recouvrent vraiment comptent.
		var body := Rect2(h.global_position + Vector2(-7, -24), Vector2(14, 24))
		var present: Dictionary = {}
		for n: Node in arena.get_tree().get_nodes_in_group(Combat.THREAT_GROUP):
			if not n.has_method("get_threats"):
				continue
			for th: Dictionary in n.get_threats():
				if not (th["rect"] as Rect2).intersects(body):
					continue
				# Clé = source + attaque/danger en cours : un danger persistant n'est compté qu'une fois
				# tant qu'il reste présent sans interruption.
				var cur: Variant = n.get("current")
				var key := "%d:%s" % [int(th["id"]), str(cur.id) if cur != null else "danger"]
				present[key] = true
				if not seen.has(key):
					seen[key] = true
					hits.append(f / 60.0)
		for k: String in seen.keys():
			if not present.has(k):
				seen.erase(k)
	var interval: float = 30.0 if hits.size() < 2 else (hits[-1] - hits[0]) / float(hits.size() - 1)
	var r := {"threats": hits.size(), "interval": interval, "damage": h.damage_taken}
	print("%s pression %s : %d menaces, intervalle %.1f s, degats %d" % [chief, pos_name, hits.size(), interval, h.damage_taken])
	arena.queue_free()
	await get_tree().physics_frame
	return r
