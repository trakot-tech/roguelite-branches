extends Node
## V2.8 — mesure d'équilibre du bestiaire (bots) : chaque espèce (groupe normal, puis élite) et chaque mini-chef contre
## le Sabreur et le Mage seuls, sans relique, sur un terrain d'essai plat. Écrit un rapport Markdown (artefact).
## Tolérances proposées : groupe normal gagné >= 85 %, élite >= 70 %, mini-chef >= 55 % ; écart Sabreur/Mage <= 34 points.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const TIMEOUT_S: float = 90.0
const MIN_RATE: Dictionary = {"normal": 0.85, "élite": 0.7, "mini-chef": 0.55}
const MAX_GAP: float = 0.34

var _out_path: String = "user://bestiaire_auto.md"
var _seeds: int = 8
var _rows: Array[String] = []
var _violations: Array[String] = []


func _ready() -> void:
	Bestiary.enabled = false  # le terrain d'essai reste tel quel : seules les créatures placées ici combattent
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
		elif arg.begins_with("--seeds="):
			_seeds = maxi(1, int(arg.substr(8)))
	var cases: Array = []
	for kind: StringName in Bestiary.SPECIES:
		cases.append([kind, 0, "normal"])
		if (Bestiary.SPECIES[kind]["variants"] as Array).has(1):
			cases.append([kind, 1, "élite"])
	for kind: StringName in Bestiary.MINIBOSSES:
		cases.append([kind, 0, "mini-chef"])
	for c: Array in cases:
		var rates: Array[float] = []
		for data: HeroData in [SABREUR, MAGE]:
			var st := await _measure(c[0], c[1], c[2], data)
			rates.append(st["rate"])
		var gap: float = absf(rates[0] - rates[1])
		if gap > MAX_GAP:
			_violations.append("%s (%s) : écart Sabreur/Mage %.0f points" % [c[0], c[2], gap * 100.0])
	_write()
	get_tree().quit(0)


func _measure(kind: StringName, variant: int, label: String, data: HeroData) -> Dictionary:
	var wins: int = 0
	var time: float = 0.0
	var lost: float = 0.0
	for s: int in range(1, _seeds + 1):
		var r: Dictionary = await _fight(kind, variant, data, s)
		lost += float(r["lost"])
		if r["won"]:
			wins += 1
			time += float(r["time"])
	var rate: float = float(wins) / float(_seeds)
	var who: String = "Mini-chef" if label == "mini-chef" else String(Bestiary.SPECIES[kind]["label"])
	_rows.append("| %s | %s | %s | %d / %d | %.0f %% | %.1f | %.0f |" % [kind, label, data.display_name, wins, _seeds, rate * 100.0,
		time / maxf(wins, 1), lost / _seeds])
	if rate < float(MIN_RATE[label]):
		_violations.append("%s (%s, %s) : %.0f %% de victoires < %.0f %%" % [kind, label, data.display_name, rate * 100.0, float(MIN_RATE[label]) * 100.0])
	print("%s %s %s : %d/%d" % [who, label, data.display_name, wins, _seeds])
	return {"rate": rate}


func _fight(kind: StringName, variant: int, data: HeroData, s: int) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"training"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	add_child(arena)
	await get_tree().physics_frame
	for n: Node in arena.actors.get_children():
		if n is Enemy or n is TrainingDummy:
			n.queue_free()
	await get_tree().physics_frame
	var group: Array[Beast] = []
	var n_beasts: int = 1
	if Bestiary.SPECIES.has(kind):
		var sp: Dictionary = Bestiary.SPECIES[kind]
		n_beasts = clampi(roundi(1.0 / float(sp["threat"])), int(sp["pack"][0]), int(sp["pack"][1]))
	for i: int in n_beasts:
		var b: Beast = Bestiary.create(kind, variant)
		b.position = h.global_position + Vector2(200.0 + i * 22.0, -20.0)
		arena.actors.add_child(b)
		group.append(b)
	var bot := HeroBot.new()
	bot.hero = h
	bot.reaction_delay = 0.25
	bot.noise_seed = s * 10 + 1
	arena.add_child(bot)
	var hp0: int = h.health.hp
	var frames: int = 0
	var won: bool = false
	while frames < int(TIMEOUT_S * 60.0):
		await get_tree().physics_frame
		frames += 1
		if h.is_dead():
			break
		# Paramètre non typé : une créature morte est libérée, et un objet libéré ferait échouer un paramètre typé.
		won = group.all(func(b: Variant) -> bool: return not is_instance_valid(b) or not (b as Beast).is_alive())
		if won:
			break
	var r := {"won": won, "time": frames / 60.0, "lost": hp0 - h.health.hp if not h.is_dead() else hp0}
	if not won and not h.is_dead():
		# Diagnostic d'un combat trop long : où sont le héros et les créatures, que font-elles ?
		var parts: Array[String] = []
		for b: Variant in group:
			if is_instance_valid(b) and (b as Beast).is_alive():
				parts.append("%s x=%.0f y=%.0f pv=%d phase=%d engage=%s cible=%s" % [b.species, b.global_position.x, b.global_position.y,
					b.health.hp, b.phase, str(b._engaged), str(b.target != null)])
		print("  TEMPS ÉCOULÉ %s %s graine %d : héros x=%.0f y=%.0f pv=%d ; %s" % [kind, data.display_name, s, h.global_position.x,
			h.global_position.y, h.health.hp, " | ".join(parts)])
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return r


func _write() -> void:
	var lines: Array[String] = ["# Bestiaire — mesure automatique (bots)", "",
		"Chaque créature (groupe de son espèce, normal puis élite) et chaque mini-chef contre un héros seul, sans relique, %d graines." % _seeds,
		"Tolérances : normal >= 85 %, élite >= 70 %, mini-chef >= 55 % de victoires ; écart Sabreur/Mage <= 34 points.", "",
		"| Créature | Forme | Héros | Victoires | Taux | Durée moy. (s) | PV perdus moy. |", "|---|---|---|---|---|---|---|"]
	lines.append_array(_rows)
	lines.append("")
	lines.append("Dépassements de tolérance : %d" % _violations.size())
	for v: String in _violations:
		lines.append("- " + v)
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
	print("\n".join(lines))
