extends SceneTree
## Recette inter-processus. Lancer d’abord « coupe », puis « reprend », mêmes XDG et copie locale.

const PROBE := preload("res://tests/suite_p04_g04_live.gd")
const SAVE := "user://test_p04_g04_interruption"

func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var args := OS.get_cmdline_user_args()
	var cutting := args.has("--g04-coupe")
	var resuming := args.has("--g04-reprend")
	if cutting == resuming:
		quit(2)
		return
	var probe := PROBE.new()
	GameSettings.intro_seen = true
	var path := SaveStore.recovery_path(SAVE)
	var before := SaveStore.read(path, "reprise") if resuming else {}
	var before_hash := FileAccess.get_sha256(path) if resuming else ""
	if cutting:
		probe.seed_fixture(SAVE)
	# Pointer vers un autre héros à la relance prouve que le profil rechargé vient bien du seuil.
	var arena := await probe.launch(self, SAVE, "faucheuse" if cutting else "mage", true)
	if not is_instance_valid(arena):
		_fail("arène indisponible")
		return
	if cutting:
		if not await probe.enter_descente(self, arena):
			_fail("impossible d’atteindre la vraie porte d’entrée")
			return
		var snap := SaveStore.read(path, "reprise")
		if arena.recovery_problem(snap) != "" or snap.get("sector") != BiomeLayout.DESCENTE:
			_fail("pas de reprise native au seuil")
			return
		var mid := await probe.walk(self, arena, 1, true)
		if not mid.get("interior", false):
			_fail("le héros n’a pas atteint le milieu")
			return
		print("G04 COUPE avant toute sortie : ", mid, " sha256=", FileAccess.get_sha256(path))
		OS.kill(OS.get_process_id())  # interrompre le processus de recette, sans passer par abandon/quitter
		quit(1)
		return
	if before.is_empty() or before_hash != FileAccess.get_sha256(path) or arena.encounter != BiomeLayout.DESCENTE \
			or arena.recovered_from.get("entry") != before.get("entry") or arena.sector_version != before.get("sector_version") \
			or arena.sector_def()["room_terrain"] != before["biome_layout"]["terrain"] or arena.world.world_seed != before["world"]["world_seed"] \
			or arena.local_hero().data.hero_id != &"faucheuse" or not arena.local_hero().loadout.has(PROBE.RELIC) \
			or arena.local_hero().global_position.distance_to(before["biome_layout"]["arrival"]) > 4:
		_fail("raccord/identité/pied/héros/équipement différents à la reprise")
		return
	var arrival := await probe.walk(self, arena, 1)
	if not arrival.get("crossed", false) or SaveStore.read(path, "reprise").get("sector") != BiomeLayout.BOSS:
		_fail("le héros repris ne traverse pas physiquement le seuil de sortie")
		return
	print("G04 REPRISE OK : même seuil canonique, Faucheuse et relique restaurées, sortie réelle.")
	quit(0)


func _fail(reason: String) -> void:
	printerr("G04 REPRISE ECHEC : ", reason)
	quit(1)
