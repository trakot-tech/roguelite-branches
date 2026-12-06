extends "res://tests/suite_souverain_lot1.gd"


func run(t: Node) -> void:
	var salle := await _fixture(t)
	var boss := salle.get_node("Boss") as BossCretes
	boss.global_position = Vector2(365, 320)
	boss.target.position = Vector2(465, 320)
	await t._frames(2)
	var zone: Rect2 = boss._trail_zone(365.0, 565.0)
	t.check(boss.target.is_on_floor() and zone.intersects(boss.target._body_rect())
		and not boss._heroes_can_escape(zone, boss.trail.windup),
		"Souverain : devant le boss, la cible ne peut pas sortir de la course à pied")
	boss.start_attack(boss.trail)
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.current == boss.trail and boss.facing == 1
		and boss.telegraph_rects() == [zone],
		"Souverain : course acceptée face au héros sur sol plat grâce au saut")

	_solid(salle, Rect2(440, 264, 50, 12))
	await t._frames(2)
	boss.phase = Enemy.Phase.IDLE
	boss.current = null
	boss.start_attack(boss.trail)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.current == null,
		"Souverain : la course est refusée quand le plafond ferme la dernière issue")

	boss.target.position = Vector2(515, 320)
	boss.global_position = Vector2(554, 320)
	boss._trail_from = 354.0
	boss._ember_warning = boss._ember_rect(554.0)
	await t._frames(2)
	t.check(not boss._heroes_can_escape(boss._ember_warning, BossCretes.TRAIL_ARM),
		"Souverain : la bande de braises est trop large pour en sortir à pied avant l'armement")
	var count: int = t.get_tree().get_nodes_in_group(&"hazards").size()
	boss._lay_trail()
	t.check(t.get_tree().get_nodes_in_group(&"hazards").size() == count + 1,
		"Souverain : les braises se posent si le héros peut sauter jusqu'au sol sûr")
	salle.queue_free()
	await t._frames(2)
