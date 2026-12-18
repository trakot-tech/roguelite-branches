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
		t.check(int(v[0]) > 0 and int(v[1]) >= 0 and int(v[1]) <= 10 and float(v[2]) <= Juice.MAX_SHAKE and float(v[3]) <= 0.3,
			"Juice : valeurs bornées pour %s" % id)
	t.check(codes.size() == Juice.HITS.size(), "Juice : codes réseau uniques")
	t.check(Juice._entry(int(Juice.HITS[&"sabreur_heavy"][0])) == Juice.HITS[&"sabreur_heavy"] and Juice._entry(999) == Juice.DEFAULT_HIT,
		"Juice : un code reçu retrouve son coup, un code inconnu donne le retour par défaut")
