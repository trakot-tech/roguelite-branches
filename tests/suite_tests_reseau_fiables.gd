extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var net := NetSync.new()
	hero.predicted = true
	var auth: Array = hero.movement_state()
	net.reconcile(hero, auth, 10, true, 0)
	auth[0] = hero.global_position + Vector2(2.0, 0.0)
	net.queue_reconcile(hero, auth, 11, false, 1)
	net.queue_reconcile(hero, auth, 12, false, 1)
	net._apply_pending_reconcile()
	t.check(net.prediction_corrections == 1 and net.test_disrupted_corrections == 1,
		"Prédiction : la rafale d'instantanés conserve l'incident d'entrée jusqu'à la réconciliation")

	auth[0] = hero.global_position + Vector2(2.0, 0.0)
	net.reconcile(hero, auth, 13, false, 1)
	t.check(net.prediction_corrections == 2 and net.test_disrupted_corrections == 1 and net.test_regular_samples == 1,
		"Prédiction : une nouvelle correction sans nouvel incident reste imputée au scénario")

	auth[0] = hero.global_position + Vector2(NetSync.SNAP_DISTANCE + 1.0, 0.0)
	net.reconcile(hero, auth, 14, false, 2)
	t.check(net.prediction_snaps == 1 and net.test_disrupted_corrections == 1,
		"Prédiction : un trou d'entrée n'excuse aucun recalage franc")

	auth[0] = hero.global_position + Vector2(2.0, 0.0)
	net.reconcile(hero, auth, 15, false)
	t.check(net.prediction_corrections == 3 and net.test_disrupted_corrections == 1,
		"Prédiction : un instantané sans champ facultatif se réconcilie normalement")
	auth[0] = hero.global_position
	net.reconcile(hero, auth, 16, false, 3)
	auth[0] = hero.global_position + Vector2(2.0, 0.0)
	net.reconcile(hero, auth, 17, false, 3)
	t.check(net.prediction_corrections == 4 and net.test_disrupted_corrections == 1,
		"Prédiction : un incident suivi d'un instantané sans erreur ne donne aucun crédit pour plus tard")
	net.free()
	await t._cleanup(world)
