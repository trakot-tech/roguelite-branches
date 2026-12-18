extends RefCounted
## Juice (18/12) : secousse d'écran bornée, décroissante, coupée par « Secousses et flashs : désactivé » ;
## gel de pose purement visuel. Valeurs provisoires, à caler sur CB-20261218-09.


func run(t: Node) -> void:
	var mode := GameSettings.effects_mode
	GameSettings.effects_mode = 0
	Juice.reset()
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : aucune secousse au repos")
	Juice.shake(10.0, 0.2)
	var peak := 0.0
	for i: int in 4:
		var o := Juice.camera_offset(1.0 / 60.0)
		peak = maxf(peak, maxf(absf(o.x), absf(o.y)))
	t.check(peak > 0.0 and peak <= Juice.MAX_SHAKE, "Juice : secousse visible et plafonnée (%s px)" % peak)
	for i: int in 20:
		Juice.camera_offset(1.0 / 60.0)
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : la secousse s'éteint d'elle-même")
	GameSettings.effects_mode = 2
	Juice.shake(3.0, 0.2)
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : réglage « désactivé » : aucune secousse")
	GameSettings.effects_mode = mode
	Juice.reset()
	var art := HeroArt.new()
	art.freeze(5)
	art.freeze(0)
	t.check(art._freeze_pending == 5 and art._freeze_until == -1, "Juice : la demande de gel attend le dessin (et un gel nul ne change rien)")
	# Contact avant que la pose d'attaque ne soit choisie : c'est la pose dessinée ensuite qui se fige.
	var now := Engine.get_physics_frames()
	var t1 := art._frozen_time(&"attack_1", 0.05)
	t.check(art._freeze_anim == &"attack_1" and art._freeze_until == now + 5 and is_equal_approx(t1, 0.05),
		"Juice : la pose d'attaque dessinée après le contact est celle qui se fige")
	t.check(is_equal_approx(art._frozen_time(&"attack_1", 0.30), 0.05), "Juice : pendant le gel, la pose ne bouge pas")
	t.check(art._frozen_time(&"run", 0.2) == 0.2 and art._freeze_until == -1, "Juice : changer d'animation lève le gel")
	var codes: Dictionary = {}
	for id: StringName in Juice.HITS:
		var v: Array = Juice.HITS[id]
		codes[int(v[0])] = true
		t.check(int(v[0]) > 0 and int(v[1]) >= 0 and int(v[1]) <= 4 and float(v[2]) <= Juice.MAX_SHAKE
			and int(v[3]) >= 0 and int(v[3]) <= 8 and int(v[4]) >= 0 and int(v[4]) <= 2,
			"Juice : valeurs bornées pour %s (gel ≤ 4 images, secousse ≤ 3 px)" % id)
	# Tableau CB-20261218-09 : le CCCC du Sabreur ne secoue qu'aux contacts 4 et 7, la Mage ne fige jamais le lanceur.
	t.check(float(Juice.HITS[&"sabreur_slash"][2]) == 0.0 and int(Juice.HITS[&"sabreur_slash"][1]) == 0
		and float(Juice.HITS[&"sab_c3b"][2]) == 2.0 and float(Juice.HITS[&"sab_c4c"][2]) == 3.0
		and int(Juice.HITS[&"sab_c4c"][1]) == 3, "Juice : CCCC du Sabreur, accents aux contacts 4 et 7 seulement")
	var mage_frozen := false
	for id: StringName in Juice.HITS:
		if String(id).begins_with("mage"):
			mage_frozen = mage_frozen or int(Juice.HITS[id][1]) > 0
	t.check(not mage_frozen, "Juice : tirs de la Mage, le lanceur n'est jamais figé")
	var info := DamageInfo.from_player(1, 5, &"sabreur_slash")
	info.juice = &"sab_c4c"
	t.check(info.copy().juice == &"sab_c4c", "Juice : la copie d'un coup garde son contact")
	t.check(codes.size() == Juice.HITS.size(), "Juice : codes réseau uniques")
	# Codes figés (transmis à l'invité) : on ajoute à la suite, on ne renumérote jamais.
	var frozen: Dictionary = {&"sabreur_slash": 1, &"sab_c3b": 2, &"sab_c4c": 3, &"sabreur_combo_launch": 4, &"sabreur_combo_slam": 5, &"sabreur_crescent": 6, &"sabreur_heavy": 7, &"sabreur_charged": 8, &"sabreur_upcut": 9, &"sabreur_plunge": 10, &"sabreur_wave": 11, &"sabreur_riposte": 12, &"sabreur_precision": 13, &"mage_bolt": 14, &"mage_c3b": 15, &"mage_c4a": 16, &"mage_c4b": 17, &"mage_nova": 18, &"mage_heavy": 19, &"mage_charged": 20, &"mage_burst": 21, &"mage_plunge": 22, &"fau_c1": 23, &"fau_c2": 24, &"fau_c3": 25, &"fau_c4": 26, &"faucheuse_moisson": 27, &"faucheuse_guillotine": 28, &"fau_ctt2": 29, &"faucheuse_rappel": 30, &"faucheuse_guillotine_chargee": 31, &"faucheuse_plongee": 32, &"faucheuse_crochet": 33, &"faucheuse_tornade": 34, &"faucheuse_execution": 35, &"faucheuse_riposte": 36}
	var same := true
	for id: StringName in frozen:
		same = same and Juice.HITS.has(id) and int(Juice.HITS[id][0]) == int(frozen[id])
	t.check(same, "Juice : codes réseau figés")
	t.check(Juice._entry(int(Juice.HITS[&"sabreur_heavy"][0])) == Juice.HITS[&"sabreur_heavy"] and Juice._entry(999) == Juice.DEFAULT_HIT,
		"Juice : un code reçu retrouve son coup, un code inconnu donne le retour par défaut")
	_sparks(t)


func _sparks(t: Node) -> void:
	var mode := GameSettings.effects_mode
	var root := Node2D.new()
	t.add_child(root)
	var target := Node2D.new()
	root.add_child(target)
	GameSettings.effects_mode = 0
	ImpactSparks.spawn(target, 43, 1)
	ImpactSparks.spawn(target, 1, 0)
	var made: Array = root.get_children().filter(func(n: Node) -> bool: return n is ImpactSparks)
	t.check(made.size() == 2 and (made[0] as ImpactSparks)._rays.size() == ImpactSparks.MAX_SPARKS
		and (made[1] as ImpactSparks)._rays.size() == ImpactSparks.MIN_SPARKS,
		"Éclats de contact : nombre selon les dégâts (5 à 19)")
	GameSettings.effects_mode = 2
	ImpactSparks.spawn(target, 43, 1)
	t.check(root.get_children().filter(func(n: Node) -> bool: return n is ImpactSparks).size() == 2,
		"Éclats de contact : aucun avec « Secousses et flashs : désactivé »")
	GameSettings.effects_mode = mode
	root.queue_free()
