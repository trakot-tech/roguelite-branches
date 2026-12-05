extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	for side: float in [-1.0, 1.0]:
		var world: Node2D = t._make_world()
		var boss := Geolier.new()
		boss.position = Vector2(320, 320)
		world.add_child(boss)
		boss.set_physics_process(false)
		var hero: Hero = t._spawn_hero(world, MAGE, 320.0 + side * 90.0)
		await t._frames(3)
		boss.target = hero
		t.check(boss._can_use(boss.delayed_grid), "Geôlier : grille retardée disponible à distance")
		boss.start_attack(boss.delayed_grid)
		var mark: Rect2 = boss.telegraph_rects()[0]
		t.check(is_equal_approx(mark.get_center().x, hero.position.x - side * 42.0)
			and not mark.intersects(hero._body_rect()),
			"Geôlier : la grille distante laisse la position de tir libre des deux côtés")
		boss.step(boss.delayed_grid.windup + 0.01)
		t.check(hero.hits_taken == 0, "Geôlier : tenir sa distance évite l'impact")
		hero.position.x = mark.get_center().x
		await t._frames(1)
		boss.step(0.01)
		t.check(boss.telegraph_rects()[0] == mark and hero.hits_taken == 1,
			"Geôlier : la grille reste fixe et touche si le héros franchit la zone")
		await t._cleanup(world)
	Sfx.played = sounds
