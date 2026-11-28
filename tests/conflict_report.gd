extends Node
## Rapport de calibrage du conflit des communautés (bataille autonome du carrefour, hôte réel).
## godot --headless --path . --fixed-fps 60 res://tests/conflict_report.tscn -- --out=<fichier.md>
## Pour chaque état du monde et chaque graine : issue sans intervention, avec un bot qui soutient
## les défenseurs, avec un bot qui soutient les assaillants. Code de sortie 1 si une règle [V]
## est violée (sans intervention, les assaillants doivent l'emporter).
## Le bot n'est PAS un joueur humain : ces chiffres valident les règles, pas le ressenti.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const SEEDS: Array[int] = [0, 1, 2, 3, 4, 5]
const TIMEOUT_S: float = 100.0
## Point d'observation hors de portée des combattants (corniche ouest de la route A).
const WATCH_POS := Vector2(60, 96)

var _out_path: String = "user://conflict_report.md"
var _rows: Array[Dictionary] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
	var failures: Array[String] = []
	for world_name: String in world_variants().keys():
		for s: int in SEEDS:
			for mode: String in ["aucune", "soutien_defenseurs", "soutien_assaillants"]:
				for data: HeroData in ([SABREUR] if mode == "aucune" else [SABREUR, MAGE]):
					var row := await run_one(world_name, s, mode, data)
					_rows.append(row)
					if mode == "aucune" and row["winner"] != row["attacker"]:
						failures.append("%s graine %d : sans intervention, les assaillants perdent" % [world_name, s])
					if mode != "aucune" and row["alignment"] != row["expected_alignment"]:
						failures.append("%s graine %d %s : camp %s au lieu de %s" % [world_name, s, mode, row["alignment"], row["expected_alignment"]])
	_write(failures)
	for f: String in failures:
		print("ECHEC ", f)
	print("CONFLIT : %d batailles, %d echec(s) de regle" % [_rows.size(), failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


## États du monde variés (première expédition, rôles inversés, forces extrêmes).
static func world_variants() -> Dictionary:
	var fresh := WorldState.new()
	var swapped := WorldState.new()
	swapped.conflicts_resolved = 3
	swapped.factions[WorldState.PUITS]["water"] = 10
	swapped.factions[WorldState.CRETES]["water"] = 60
	var strong_def := WorldState.new()
	strong_def.conflicts_resolved = 2
	strong_def.factions[WorldState.PUITS]["strength"] = WorldState.STRENGTH_MAX
	strong_def.factions[WorldState.CRETES]["strength"] = WorldState.STRENGTH_MIN
	var weak_def := WorldState.new()
	weak_def.conflicts_resolved = 2
	weak_def.factions[WorldState.PUITS]["strength"] = WorldState.STRENGTH_MIN
	return {"premiere_expedition": fresh, "roles_inverses": swapped, "defenseurs_forts": strong_def, "defenseurs_faibles": weak_def}


func run_one(world_name: String, s: int, mode: String, data: HeroData) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	add_child(arena)
	await get_tree().physics_frame
	arena.world = WorldState.from_dict((world_variants()[world_name] as WorldState).to_dict())
	arena.world.tension = s  # graine de disposition différente, mêmes règles
	arena.conflict = null
	arena.load_sector(SectorDefs.CONVERGENCE)
	var st: ConflictState = arena.conflict
	var bot: HeroBot = null
	if mode == "aucune":
		arena.hero.global_position = WATCH_POS
	else:
		# Chaque bot arrive du côté du camp qu'il vise (un tir à travers la mêlée toucherait l'autre camp).
		arena.hero.global_position = Vector2(560, 320) if mode == "soutien_defenseurs" else Vector2(200, 320)
		bot = HeroBot.new()
		bot.hero = arena.hero
		bot.engage_faction = st.attacker if mode == "soutien_defenseurs" else st.defender
		arena.add_child(bot)
	var frames: int = 0
	while not st.resolved and frames < int(TIMEOUT_S * 60.0):
		await get_tree().physics_frame
		frames += 1
	var row := {"world": world_name, "seed": s, "mode": mode, "hero": data.display_name,
		"attacker": st.attacker, "winner": st.winner, "alignment": st.alignment, "cause": st.alignment_cause,
		"expected_alignment": st.attacker if mode == "aucune" else (st.defender if mode == "soutien_defenseurs" else st.attacker),
		"time": frames / 60.0, "loads": st.loads, "sacked": st.sacked, "att_losses": st.attacker_losses,
		"def_losses": st.defender_losses, "garrison": st.plan["garrison"], "raiders": st.plan["raiders"],
		"hero_hp": arena.hero.health.hp, "hero_down": arena.hero.is_dead(), "boss": st.boss_faction()}
	print("%s s%d %s %s : vainqueur %s (%s) en %.1f s, charges %d, pertes A/D %d/%d, camp %s, boss %s, PV heros %d" % [
		world_name, s, mode, data.display_name, row["winner"], "assaillants" if row["winner"] == row["attacker"] else "defenseurs",
		row["time"], row["loads"], row["att_losses"], row["def_losses"], row["alignment"], row["boss"], row["hero_hp"]])
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return row


func _write(failures: Array[String]) -> void:
	var lines: Array[String] = ["# Rapport de calibrage du conflit (J4, généré)", "",
		"Bataille autonome du carrefour sur l'hôte réel, %d graines par état du monde. Bot ≠ humain." % SEEDS.size(), "",
		"| Monde | Graine | Intervention | Héros | Assaillants | Vainqueur | Camp équipe | Boss (J5) | Durée | Charges | Pertes A/D | PV héros |",
		"|---|---|---|---|---|---|---|---|---|---|---|---|"]
	for r: Dictionary in _rows:
		lines.append("| %s | %d | %s | %s | %s | %s | %s (%s) | %s | %.1f s | %d%s | %d/%d | %d%s |" % [
			r["world"], r["seed"], r["mode"], r["hero"], r["attacker"], r["winner"], r["alignment"], r["cause"], r["boss"],
			r["time"], r["loads"], " (sac)" if r["sacked"] else "", r["att_losses"], r["def_losses"], r["hero_hp"], " à terre" if r["hero_down"] else ""])
	lines.append("")
	lines.append("Échecs de règle : %d" % failures.size())
	for f: String in failures:
		lines.append("- " + f)
	var file := FileAccess.open(_out_path, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines) + "\n")
