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
	art.animator.anim = &"attack_1"
	art.animator.started = SpriteArt.now()
	art.freeze(5)
	t.check(art._freeze_anim == &"attack_1" and art._freeze_until == Engine.get_physics_frames() + 5,
		"Juice : gel de 5 images sur la pose en cours")
	art.freeze(0)
	t.check(art._freeze_until == Engine.get_physics_frames() + 5, "Juice : un gel nul ne change rien")
	for id: StringName in Juice.HITS:
		var v: Array = Juice.HITS[id]
		t.check(int(v[0]) >= 0 and int(v[0]) <= 10 and float(v[1]) <= Juice.MAX_SHAKE and float(v[2]) <= 0.3,
			"Juice : valeurs bornées pour %s" % id)
