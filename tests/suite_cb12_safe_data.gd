extends RefCounted

const LocalData = preload("res://scripts/core/local_data_reader.gd")
const G09 := "res://tests/fixtures/p04_g09"


func run(t: Node) -> void:
	var dir := "user://test_cb12_donnees_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var saved_override := GameSettings.path_override
	var old_settings: Array = [GameSettings.volume, GameSettings.muted, GameSettings.fullscreen, GameSettings.large_text,
		GameSettings.help_at_start, GameSettings.intro_seen, GameSettings.guide_done, GameSettings.effects_mode,
		GameSettings.colorblind_mode, GameSettings.pad_style_mode, GameSettings.vibration,
		GameSettings._loaded, InputRemap.custom.duplicate(true), InputRemap.saved_pad.duplicate(true), InputRemap.move_right_stick]
	var old_error := SaveStore.last_error
	var old_warning := SaveStore.last_warning
	_save_tests(t, dir)
	_settings_tests(t, dir)
	GameSettings.path_override = saved_override
	GameSettings.volume = old_settings[0]
	GameSettings.muted = old_settings[1]
	GameSettings.fullscreen = old_settings[2]
	GameSettings.large_text = old_settings[3]
	GameSettings.help_at_start = old_settings[4]
	GameSettings.intro_seen = old_settings[5]
	GameSettings.guide_done = old_settings[6]
	GameSettings.effects_mode = old_settings[7]
	GameSettings.colorblind_mode = old_settings[8]
	GameSettings.pad_style_mode = old_settings[9]
	GameSettings.vibration = old_settings[10]
	GameSettings._loaded = old_settings[11]
	InputRemap.custom = old_settings[12]
	InputRemap.saved_pad = old_settings[13]
	InputRemap.move_right_stick = old_settings[14]
	InputRemap.apply()
	SaveStore.last_error = old_error
	SaveStore.last_warning = old_warning
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _save_tests(t: Node, dir: String) -> void:
	for name: String in ["neuf", "avance", "pre_v4", "duo"]:
		var fixture := LocalData.decode(FileAccess.get_file_as_string(G09.path_join(name + ".variant")))
		var path := dir.path_join(name + ".sav")
		t.check(fixture.get("value") is Dictionary and SaveStore.write(path, PlayerProfile.KIND, fixture["value"]),
			"CB12 données : ancien profil %s accepté et écrit" % name)
		t.check(fixture.has("value") and SaveStore.read(path, PlayerProfile.KIND) == fixture["value"],
			"CB12 données : ancien profil %s préservé" % name)
	var names: Array[StringName] = [&"faucheuse", &"Éclat"]
	var rows: Array[Dictionary] = [{2: Vector2i(12, -9), &"case": Rect2(1.25, 2, 4, 8)}]
	var rooms: Dictionary[int, Array] = {3: ["Étage\nRetour\t« seuil »", null, 9223372036854775807]}
	var actual := {"names": names, "rows": rows, "rooms": rooms,
		"scalar": -9223372036854775807 - 1, "escape": "\\ u É Ω 😀 \"fin\""}
	var reuse := dir.path_join("reprise.sav")
	t.check(SaveStore.write(reuse, "reprise", actual), "CB12 données : reprise native historique écrite (%s)" % SaveStore.last_error)
	var reloaded := SaveStore.read(reuse, "reprise")
	t.check(reloaded == actual and reloaded.get("names", []) is Array[StringName]
		and reloaded.get("rows", []) is Array[Dictionary] and reloaded.get("rooms", {}) is Dictionary[int, Array],
		"CB12 données : reprise typée et UTF-8 relue")
	(reloaded["rows"] as Array).clear()
	var cached := SaveStore.read(reuse, "reprise")
	var dropped := SaveStore.read(reuse, "reprise", func(_p: Dictionary) -> bool: return false)
	t.check(cached == actual and dropped.is_empty() and SaveStore.last_error == "contenu de reprise invalide",
		"CB12 données : cache isolé du résultat mutable, filtre rejoué même sur contenu identique")
	var inert := dir.path_join("inertes.sav")
	# Fixtures inertes : enveloppe non dictionnaire, valeur finale hors schéma,
	# puis corps trop imbriqué. Aucun type susceptible d'instancier.
	for payload: String in ["[]", var_to_str(SaveStore._envelope("reprise", "[]")),
			var_to_str(SaveStore._envelope("reprise", '{"d": ' + "[".repeat(36) + "0" + "]".repeat(36) + "}"))]:
		_write(inert, payload)
		t.check(SaveStore.read(inert, "reprise").is_empty(), "CB12 données : structure hors schéma refusée")
	t.check(SaveStore.write(inert + ".bak", "reprise", {"fallback": true}), "CB12 données : secours valide préparé")
	var corrupt := FileAccess.get_file_as_string(inert)
	t.check(SaveStore.read(inert, "reprise") == {"fallback": true} and SaveStore.last_error.contains("copie de secours")
		and FileAccess.get_file_as_string(inert) == corrupt,
		"CB12 données : secours récupéré, original laissé intact et diagnostic conservé")
	t.check(not LocalData.decode('{"m": Quelconque}').has("value")
		and not LocalData.decode('{"a": 1, "a": 2}').has("value")
		and not LocalData.decode('{"a": 9223372036854775808}').has("value"),
		"CB12 données : mot inconnu, clé doublée, entier trop grand refusés")


func _settings_tests(t: Node, dir: String) -> void:
	GameSettings.path_override = dir.path_join("reglages.cfg")
	var keys: Array[int] = [KEY_H]
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", 0.4)
	cfg.set_value("audio", "muet", true)
	cfg.set_value("affichage", "plein_ecran", true)
	cfg.set_value("affichage", "grand_texte", true)
	cfg.set_value("jeu", "aide_au_demarrage", false)
	cfg.set_value("jeu", "presentation_vue", true)
	cfg.set_value("jeu", "guide_termine", true)
	cfg.set_value("accessibilite", "effets", "reduit")
	cfg.set_value("accessibilite", "daltonisme", "danger_contraste")
	cfg.set_value("manette", "vibrations", 35)
	cfg.set_value("manette", "noms_boutons", "playstation")
	cfg.set_value("manette", "stick_deplacement", "droit")
	cfg.set_value("commandes", "clavier_jump", keys)
	t.check(cfg.save(GameSettings.path()) == OK, "CB12 données : réglages historiques préparés")
	GameSettings.load_settings()
	t.check(is_equal_approx(GameSettings.volume, 0.4) and GameSettings.muted and GameSettings.fullscreen
		and GameSettings.large_text and not GameSettings.help_at_start and GameSettings.intro_seen and GameSettings.guide_done
		and GameSettings.effects_mode == 1 and GameSettings.colorblind_mode == 1 and GameSettings.pad_style_mode == 2
		and GameSettings.vibration == 35 and InputRemap.move_right_stick and InputRemap.keys_of(&"jump") == keys,
		"CB12 données : réglages et remappages historiques relus")
	GameSettings.save_settings()
	GameSettings.load_settings()
	t.check(InputRemap.keys_of(&"jump") == keys and GameSettings.guide_done,
		"CB12 données : aller-retour réglages via l'entrée normale")
	for value: String in ["\n[audio]\nvolume=Quelconque\n", ";".repeat(LocalData.SETTINGS_LIMIT + 1)]:
		_write(GameSettings.path(), value)
		GameSettings.load_settings()
		t.check(is_equal_approx(GameSettings.volume, 0.8) and not GameSettings.muted and not GameSettings.fullscreen
			and not GameSettings.large_text and GameSettings.help_at_start and not GameSettings.intro_seen and not GameSettings.guide_done
			and GameSettings.effects_mode == 0 and GameSettings.colorblind_mode == 0 and GameSettings.pad_style_mode == 0
			and GameSettings.vibration == 100 and not InputRemap.move_right_stick and InputRemap.custom.is_empty()
			and InputRemap.saved_pad.is_empty(), "CB12 données : rejet local et tous défauts rétablis")
		GameSettings.save_settings()
		t.check(FileAccess.get_file_as_string(GameSettings.path()) == value,
			"CB12 données : réglages refusés non remplacés par autosauvegarde")


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
