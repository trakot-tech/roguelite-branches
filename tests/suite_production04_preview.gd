extends RefCounted

const P04_PREVIEW := preload("res://scripts/core/production04_preview.gd")

const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var key := P04_PREVIEW.KEY
	t.check(not P04_PREVIEW.available(false, "1") and not P04_PREVIEW.available(true, "0")
		and P04_PREVIEW.available(true, "1"), "P04 Web : un seul opt-in et aucun opt-in PC")
	for mode: String in ["host", "client"]:
		var cfg := {"mode": mode, key: true, "save_dir": "user://keep"}
		t.check(not P04_PREVIEW.configure(cfg, true, "1") and cfg.get("save_dir") == "user://keep",
			"P04 Web : aucune application %s" % mode)
	for launch: Dictionary in [{"organica_web_trial": true}, {"dev": true}, {"encounter": &"training"}, {}]:
		var cfg := {"mode": "solo", key: not launch.is_empty(), "save_dir": "user://keep"}
		cfg.merge(launch, true)
		t.check(not P04_PREVIEW.configure(cfg, true, "1") and cfg.get("save_dir") == "user://keep",
			"P04 Web : contexte ordinaire ou autre essai intact %s" % launch)
	var regular := {"mode": "solo", key: true, "save_dir": "user://keep"}
	t.check(P04_PREVIEW.configure(regular, true, "1") and regular["save_dir"] == P04_PREVIEW.SAVE_DIR
		and regular["biome_rooms"] and not regular["guide"], "P04 Web ON : parcours V4 et dossier candidat")
	var smoke := {"mode": "solo", key: true, "fumee_puits": {}, "save_dir": "user://fumee_puits_temporaires"}
	t.check(P04_PREVIEW.configure(smoke, true, "1") and smoke["save_dir"] == "user://fumee_puits_temporaires",
		"P04 Web : vraie fumée, dossier jetable conservé")
	var cut := {"mode": "solo", key: true, "save_dir": "user://keep"}
	t.check(not P04_PREVIEW.configure(cut, true, "0") and not cut.has(key)
		and cut["save_dir"] == "user://keep", "P04 Web OFF : bascule candidate coupée sans mutation")
	await t.get_tree().process_frame
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "solo", "save_dir": "", "guide": false, "no_journal": true}
	t.add_child(arena)
	var prior := P04_PREVIEW.applied_flags(arena)
	arena.net_config = regular
	var accepted := P04_PREVIEW.apply(arena, true, "1")
	var flags := P04_PREVIEW.applied_flags(arena)
	t.check(accepted and flags.size() == 11 and flags.values().all(func(on: bool) -> bool: return on)
		and not SabreurKit.pilot_windup and not arena.p04_world_memory and not arena.p04_fresh_rotation
		and not arena.p04_climate and not arena.p04_landmarks, "P04 Web ON : liste exacte et pilotes réservés OFF")
	t.check(not P04_PREVIEW.apply(arena, false, "1"), "P04 : refus moteur hors navigateur")
	arena.organica_rooms = true
	t.check(not P04_PREVIEW.apply(arena, true, "1") and P04_PREVIEW.applied_flags(arena) == flags,
		"P04 : Organica ne déclenche aucun changement de drapeaux globaux")
	SabreurKit.pilot_p04 = prior["sabreur_p04"]
	SabreurKit.pilot_b04 = prior["sabreur_b04"]
	SabreurKit.pilot_m02 = prior["sabreur_m02"]
	SabreurKit.pilot_m03 = prior["sabreur_m03"]
	MageKit.pilot_p04 = prior["mage_p04"]
	MageKit.pilot_b04 = prior["mage_b04"]
	FaucheuseKit.pilot_p04 = prior["faucheuse_p04"]
	FaucheuseKit.pilot_b04 = prior["faucheuse_b04"]
	FaucheuseKit.pilot_m05 = prior["faucheuse_m05"]
	EnemyTactics.pressure_pilot = prior["pression"]
	arena.queue_free()
	await t.get_tree().process_frame
