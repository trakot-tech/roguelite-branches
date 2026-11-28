extends Node
## J6 — Mesures (bots ≠ humains) : builds de reliques contre les deux chefs, écart Mage/Sabreur
## face au chef des Crêtes (où passe le temps, précision des tirs), coop contre les Crêtes, et
## coût de calcul des combats chargés d'effets. Ne règle RIEN : sert à décider ce qu'un humain
## doit juger. godot --headless --path . --fixed-fps 60 res://tests/build_report.tscn -- --out=<md>

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const CHIEFS: Array[StringName] = [&"chef_puits", &"chef_cretes"]
const SEEDS: Array[int] = [1, 2, 3, 4]
const TIMEOUT_S: float = 240.0
## Builds représentatifs (5 emplacements au plus) ; « signature » = relique propre au héros.
const BUILDS: Dictionary = {
	"aucune": [],
	"offensif": [&"echo_frappe", &"braise_captive", &"signature"],
	"defensif": [&"sang_froid", &"pas_de_vent"],
	"complet (5)": [&"echo_frappe", &"braise_captive", &"fer_leste", &"sang_froid", &"signature"],
}

var _out_path: String = "user://build_report.md"
var _lines: Array[String] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
	_lines.append("# Mesures J6 : builds de reliques contre les chefs (généré)\n")
	_lines.append("Bots (réflexe 0,25 s) ≠ joueurs humains ; PV pleins ; arène du repaire ; %d graines par case.\n" % SEEDS.size())
	_lines.append("## Solo, par build\n\n| Chef | Héros | Build | Victoires | Durée moy. (s) | Dégâts subis moy. |\n|---|---|---|---|---|---|")
	var perf: Array[float] = []
	for chief: StringName in CHIEFS:
		for data: HeroData in [SABREUR, MAGE]:
			for build: String in BUILDS:
				var agg := await _series([data], chief, build, perf)
				_lines.append("| %s | %s | %s | %d / %d | %.1f | %.0f |" % [chief, data.display_name, build, agg["wins"], SEEDS.size(), agg["time"], agg["damage"]])
	_lines.append("\n## Coop (Sabreur + Mage), par build\n\n| Chef | Build | Victoires | Durée moy. (s) | Dégâts subis moy. (J1 + J2) |\n|---|---|---|---|---|")
	for chief: StringName in CHIEFS:
		for build: String in ["aucune", "complet (5)"]:
			var agg := await _series([SABREUR, MAGE], chief, build, perf)
			_lines.append("| %s | %s | %d / %d | %.1f | %.0f |" % [chief, build, agg["wins"], SEEDS.size(), agg["time"], agg["damage"]])
	_lines.append("\n## Mage contre le chef des Crêtes : où part le temps (sans relique)\n")
	var diag := await _mage_diagnostic()
	for l: String in diag:
		_lines.append(l)
	perf.sort()
	var p99: float = perf[int(perf.size() * 0.99)] if not perf.is_empty() else 0.0
	_lines.append("\n## Coût de calcul (combats avec effets, headless)\n\nTemps de physique par image : médiane %.2f ms, 99e centile %.2f ms, max %.2f ms (budget 16,7 ms)." % [
		perf[perf.size() / 2] if not perf.is_empty() else 0.0, p99, perf[-1] if not perf.is_empty() else 0.0])
	var md := "\n".join(_lines) + "\n"
	var file := FileAccess.open(_out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(md)
	print(md)
	get_tree().quit(0)


func _equip(h: Hero, build: String) -> void:
	h.loadout.clear()
	for r: StringName in BUILDS[build]:
		var id: StringName = r
		if r == &"signature":
			id = &"lame_remanente" if h.data.hero_id == &"sabreur" else &"grimoire_reactions"
		h.loadout.add(id)


func _series(datas: Array, chief: StringName, build: String, perf: Array[float]) -> Dictionary:
	var wins: int = 0
	var t_sum: float = 0.0
	var dmg: float = 0.0
	for s: int in SEEDS:
		var r := await _fight(datas, chief, s, build, perf)
		if r["won"]:
			wins += 1
			t_sum += r["time"]
		dmg += r["damage"]
	return {"wins": wins, "time": t_sum / maxf(wins, 1), "damage": dmg / SEEDS.size()}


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


func _fight(datas: Array, chief: StringName, s: int, build: String, perf: Array[float]) -> Dictionary:
	var arena := await _new_arena(chief, s, datas)
	for h: Hero in arena.present_heroes():
		_equip(h, build)
		var bot := HeroBot.new()
		bot.hero = h
		bot.reaction_delay = 0.25
		bot.noise_seed = s * 10 + h.player_slot
		arena.add_child(bot)
	var won: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
	var frames: int = 0
	while not won[0] and frames < int(TIMEOUT_S * 60.0):
		await get_tree().physics_frame
		frames += 1
		if frames % 6 == 0:
			perf.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if arena.present_heroes().all(func(h: Hero) -> bool: return h.is_dead()):
			break
	var dmg: int = 0
	for h: Hero in arena.present_heroes():
		dmg += h.damage_taken
	print("%s %s [%s] graine %d : %s en %.1f s" % [chief, "+".join(datas.map(func(d: HeroData) -> String: return d.display_name)), build, s, "VICTOIRE" if won[0] else "echec", frames / 60.0])
	var r := {"won": won[0], "time": frames / 60.0, "damage": dmg}
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return r


## Où le Mage perd du temps contre les Crêtes, comparé au Sabreur : part du combat passée par le
## chef en bond (hors d'atteinte), en ATTAQUE, dégâts infligés par seconde quand il est touchable.
func _mage_diagnostic() -> Array[String]:
	var out: Array[String] = ["| Héros | Durée moy. (s) | Dégâts/s moyens | Part du temps : chef en bond / en attaque / autre | Actions du bot (tir-combo / esquive / navigation-recul) |", "|---|---|---|---|---|"]
	for data: HeroData in [SABREUR, MAGE]:
		var t_sum: float = 0.0
		var leap: float = 0.0
		var attacking: float = 0.0
		var total: float = 0.0
		var dealt: float = 0.0
		var acts: Dictionary = {}
		for s: int in SEEDS:
			var arena := await _new_arena(&"chef_cretes", s, [data])
			var bot := HeroBot.new()
			bot.hero = arena.hero
			bot.reaction_delay = 0.25
			bot.noise_seed = s * 10 + 1
			arena.add_child(bot)
			var boss := arena.tier_boss
			var dmg_in: Array[int] = [0]
			boss.damaged.connect(func(info: DamageInfo) -> void: dmg_in[0] += info.amount)
			var won: Array[bool] = [false]
			arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
			var frames: int = 0
			while not won[0] and frames < int(TIMEOUT_S * 60.0) and not arena.hero.is_dead():
				await get_tree().physics_frame
				frames += 1
				if not is_instance_valid(boss):
					break
				total += 1.0
				var cur: Variant = boss.get("current")
				var id: String = str(cur.id) if cur != null else ""
				if id.contains("leap") or id.contains("bond"):
					leap += 1.0
				elif boss.phase == Enemy.Phase.ACTIVE or boss.phase == Enemy.Phase.WINDUP:
					attacking += 1.0
			t_sum += frames / 60.0
			dealt += dmg_in[0] / maxf(frames / 60.0, 0.1)
			for k: String in bot.action_frames:
				acts[k] = int(acts.get(k, 0)) + int(bot.action_frames[k])
			arena.queue_free()
			await get_tree().physics_frame
			await get_tree().physics_frame
		var a_total: float = 0.0
		for k: String in acts:
			a_total += float(acts[k])
		var fire: float = float(acts.get("tir", 0)) + float(acts.get("combo", 0)) + float(acts.get("approche", 0))
		var dodge: float = float(acts.get("esquive", 0)) + float(acts.get("saut", 0)) + float(acts.get("s'ecarte", 0))
		out.append("| %s | %.1f | %.1f | %.0f %% / %.0f %% / %.0f %% | %.0f %% / %.0f %% / %.0f %% |" % [data.display_name, t_sum / SEEDS.size(), dealt / SEEDS.size(),
			100.0 * leap / maxf(total, 1.0), 100.0 * attacking / maxf(total, 1.0), 100.0 * (total - leap - attacking) / maxf(total, 1.0),
			100.0 * fire / maxf(a_total, 1.0), 100.0 * dodge / maxf(a_total, 1.0), 100.0 * (a_total - fire - dodge) / maxf(a_total, 1.0)])
	return out
