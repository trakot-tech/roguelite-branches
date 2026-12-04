extends Node
## Parité automatique par bots (preuves automatiques à la place des tests humains) :
## Sabreur et Mage x chef du Puits et chef des Crêtes x sans / avec reliques x plusieurs graines, en TERRAIN CREUSÉ
## (chambre du repaire creusée, `generated_routes`).
## godot --headless --path . --fixed-fps 60 res://tests/equilibre_report.tscn -- --out=<fichier.md> [--seeds=20] [--strict]
## Mesures : taux de victoire, durée, PV perdus, causes de dégâts. Les bots (réflexe 0,25 s) ne sont PAS des joueurs
## humains : ces chiffres comparent les deux héros entre eux, ils ne mesurent pas le ressenti.
## Tolérances documentées (écart ENTRE héros, à chef et équipement égaux) :
##   - chaque héros gagne au moins MIN_WIN_RATE des combats ;
##   - écart de taux de victoire Sabreur / Mage <= MAX_WIN_GAP ;
##   - rapport des durées moyennes (victoires) <= MAX_TIME_RATIO ;
##   - rapport des PV perdus moyens <= MAX_HP_RATIO.
## Code de sortie 1 avec --strict si une tolérance est dépassée ; sans --strict, le dépassement est seulement écrit.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const CHIEFS: Array[StringName] = [&"chef_puits", &"chef_cretes"]
const TIMEOUT_S: float = 240.0
const MIN_WIN_RATE: float = 0.66
const MAX_WIN_GAP: float = 0.34
const MAX_TIME_RATIO: float = 1.6
const MAX_HP_RATIO: float = 2.0
## Reliques de l'équipement « avec » : trois neutres + une propre au héros (aucune synergie coop en solo).
const RELICS_COMMON: Array[StringName] = [&"echo_frappe", &"braise_captive", &"fer_leste"]
const RELIC_OWN: Dictionary = {&"sabreur": &"lame_remanente", &"mage": &"grimoire_reactions"}

var _out_path: String = "user://equilibre_auto.md"
var _seeds: int = 20
var _strict: bool = false
var _techniques: bool = false
var _lines: Array[String] = []
var _violations: Array[String] = []
## clé "chef|equipement|heros" -> {wins, n, time, damage, hp, causes}
var _stats: Dictionary = {}


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
		elif arg.begins_with("--seeds="):
			_seeds = maxi(1, int(arg.substr(8)))
		elif arg == "--strict":
			_strict = true
		elif arg == "--techniques":
			_techniques = true
	var t0: int = Time.get_ticks_msec()
	for chief: StringName in CHIEFS:
		for gear: String in ["sans", "avec"]:
			for data: HeroData in [SABREUR, MAGE]:
				await _measure(chief, gear, data)
	_write_report((Time.get_ticks_msec() - t0) / 1000)
	get_tree().quit(1 if (_strict and not _violations.is_empty()) else 0)


func _measure(chief: StringName, gear: String, data: HeroData) -> void:
	var st: Dictionary = {"wins": 0, "n": 0, "time": 0.0, "damage": 0.0, "hp": 0.0, "causes": {}}
	for s: int in range(1, _seeds + 1):
		var r: Dictionary = await _fight(data, chief, gear, s)
		st["n"] = int(st["n"]) + 1
		st["damage"] = float(st["damage"]) + float(r["damage"])
		st["hp"] = float(st["hp"]) + float(r["hp"])
		if r["won"]:
			st["wins"] = int(st["wins"]) + 1
			st["time"] = float(st["time"]) + float(r["time"])
		for k: Variant in (r["causes"] as Dictionary).keys():
			(st["causes"] as Dictionary)[k] = int((st["causes"] as Dictionary).get(k, 0)) + int(r["causes"][k])
	_stats["%s|%s|%s" % [chief, gear, data.display_name]] = st


func _fight(data: HeroData, chief: StringName, gear: String, s: int) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = chief
	arena.generated_routes = true  # terrain creusé
	arena.auto_respawn = false
	arena.boss_seed = s
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	add_child(arena)
	await get_tree().physics_frame
	if gear == "avec":
		for id: StringName in RELICS_COMMON:
			h.loadout.add(id)
		h.loadout.add(RELIC_OWN[data.hero_id])
	var bot := HeroBot.new()
	bot.hero = h
	bot.reaction_delay = 0.25
	bot.noise_seed = s * 10 + h.player_slot
	bot.use_techniques = _techniques
	arena.add_child(bot)
	var causes: Dictionary = {}
	h.hurt.connect(func(info: DamageInfo) -> void: causes[String(info.ability_id)] = int(causes.get(String(info.ability_id), 0)) + info.amount)
	var mage_hits: Dictionary = {&"mage_burst": 0, &"relique_reaction": 0}
	if data == MAGE:
		arena.tier_boss.damaged.connect(func(info: DamageInfo) -> void:
			if mage_hits.has(info.ability_id):
				mage_hits[info.ability_id] += 1
		)
	var won: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
	var frames: int = 0
	while not won[0] and frames < int(TIMEOUT_S * 60.0):
		await get_tree().physics_frame
		frames += 1
		if h.is_dead():
			break
	var r: Dictionary = {"won": won[0], "time": frames / 60.0, "damage": h.damage_taken, "hp": h.health.hp, "causes": causes}
	print("%s %s %s graine %d : %s en %.1f s, degats %d %s" % [chief, data.display_name, gear, s, "VICTOIRE" if won[0] else "echec", r["time"], h.damage_taken, str(causes)])
	if data == MAGE:
		print("  Mage : %d zones touchées, %d réactions touchées" % [mage_hits[&"mage_burst"], mage_hits[&"relique_reaction"]])
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return r


func _top_causes(causes: Dictionary, n: int) -> String:
	var total: int = 0
	for k: Variant in causes.keys():
		total += int(causes[k])
	if total == 0:
		return "aucun dégât"
	var keys: Array = causes.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(causes[a]) > int(causes[b]))
	var parts: Array[String] = []
	for k: Variant in keys.slice(0, n):
		parts.append("%s %d %%" % [str(k) if str(k) != "" else "(inconnue)", roundi(100.0 * float(causes[k]) / float(total))])
	return ", ".join(parts)


func _write_report(elapsed_s: int) -> void:
	_lines.append("# Équilibre automatique par bots (généré)\n")
	_lines.append("Terrain creusé (chambre du repaire), %d graines par cas, bots à réflexe 0,25 s : ils comparent les héros entre eux, ils ne mesurent PAS le ressenti d'un joueur humain. Durée de la mesure : %d s.\n" % [_seeds, elapsed_s])
	_lines.append("Tolérances (écart entre héros à chef et équipement égaux) : victoires >= %d %% pour chaque héros ; écart de taux Sabreur/Mage <= %d points ; rapport des durées <= x%.1f ; rapport des PV perdus <= x%.1f. « Avec reliques » = %s + une relique propre au héros.\n" % [
		roundi(MIN_WIN_RATE * 100.0), roundi(MAX_WIN_GAP * 100.0), MAX_TIME_RATIO, MAX_HP_RATIO, ", ".join(RELICS_COMMON.map(func(r: StringName) -> String: return String(r)))])
	_lines.append("| Chef | Équipement | Héros | Victoires | Taux | Durée moy. victoires (s) | PV perdus moy. | Causes de dégâts (part) |\n|---|---|---|---|---|---|---|---|")
	for chief: StringName in CHIEFS:
		for gear: String in ["sans", "avec"]:
			for hname: String in ["Sabreur", "Mage"]:
				var st: Dictionary = _stats["%s|%s|%s" % [chief, gear, hname]]
				var n: int = int(st["n"])
				var w: int = int(st["wins"])
				_lines.append("| %s | %s | %s | %d / %d | %d %% | %.1f | %.0f | %s |" % [chief, gear, hname, w, n, roundi(100.0 * w / n),
					float(st["time"]) / maxf(w, 1), float(st["damage"]) / n, _top_causes(st["causes"], 3)])
				if float(w) / n < MIN_WIN_RATE:
					_violations.append("%s / %s : %s gagne %d/%d (< %d %%)" % [chief, gear, hname, w, n, roundi(MIN_WIN_RATE * 100.0)])
	_lines.append("\n## Écart Sabreur / Mage\n\n| Chef | Équipement | Écart de taux (points) | Rapport des durées | Rapport des PV perdus |\n|---|---|---|---|---|")
	var all_gaps: Array[float] = []
	for chief: StringName in CHIEFS:
		for gear: String in ["sans", "avec"]:
			var a: Dictionary = _stats["%s|%s|Sabreur" % [chief, gear]]
			var b: Dictionary = _stats["%s|%s|Mage" % [chief, gear]]
			var n: int = int(a["n"])
			var gap: float = absf(float(a["wins"]) - float(b["wins"])) / n
			var ta: float = float(a["time"]) / maxf(int(a["wins"]), 1)
			var tb: float = float(b["time"]) / maxf(int(b["wins"]), 1)
			var time_ratio: float = maxf(ta, tb) / maxf(minf(ta, tb), 0.001) if int(a["wins"]) > 0 and int(b["wins"]) > 0 else -1.0
			var ha: float = maxf(float(a["damage"]) / n, 1.0)
			var hb: float = maxf(float(b["damage"]) / n, 1.0)
			var hp_ratio: float = maxf(ha, hb) / minf(ha, hb)
			all_gaps.append(gap)
			_lines.append("| %s | %s | %d | %s | x%.2f |" % [chief, gear, roundi(gap * 100.0), ("x%.2f" % time_ratio) if time_ratio > 0.0 else "n/a (aucune victoire d'un héros)", hp_ratio])
			if gap > MAX_WIN_GAP:
				_violations.append("%s / %s : écart de taux %d points (> %d)" % [chief, gear, roundi(gap * 100.0), roundi(MAX_WIN_GAP * 100.0)])
			if time_ratio > MAX_TIME_RATIO:
				_violations.append("%s / %s : durées Sabreur %.0f s / Mage %.0f s (> x%.1f)" % [chief, gear, ta, tb, MAX_TIME_RATIO])
			if hp_ratio > MAX_HP_RATIO:
				_violations.append("%s / %s : PV perdus Sabreur %.0f / Mage %.0f (> x%.1f)" % [chief, gear, ha, hb, MAX_HP_RATIO])
	_lines.append("\nDépassements de tolérance : %d" % _violations.size())
	for v: String in _violations:
		_lines.append("- " + v)
	var md: String = "\n".join(_lines) + "\n"
	var file := FileAccess.open(_out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(md)
	print(md)
