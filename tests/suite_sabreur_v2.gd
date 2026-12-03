extends RefCounted
## V2.2 (Sabreur), étapes 1 à 4 : recharges, nouvelles commandes, coup lourd, coup chargé, attaque plongeante, parade et riposte, techniques.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")

const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	t.check(is_equal_approx(SABREUR.dodge_cooldown, 0.7) and is_equal_approx(SABREUR.zone_cooldown, 5.0) and is_equal_approx(SABREUR.dodge_iframes, 0.18),
		"Sabreur V2 : esquive 0,7 s (protection 0,18 s), technique puissante 5 s")
	_check_intent()
	await _check_dodge_limit()
	await _check_heavy()
	await _check_cancel()
	await _check_plunge()
	await _check_mage()
	await _check_parry()
	await _check_guard_cooldown()
	await _check_cooldown_store()
	await _check_quick()
	await _check_ultimate()
	await _check_hud()


func _check_intent() -> void:
	var names: Array[String] = ["jump", "attack", "zone", "dodge", "heavy", "guard", "tech", "ultimate"]
	t.check(names.size() == HeroIntent.EDGE_COUNT and NetSync.INPUT_SIZE == 13, "Sabreur V2 : huit fronts dans le paquet de l'invité")
	for i: int in names.size():
		var a := HeroIntent.new()
		a.set(names[i] + "_pressed", true)
		var ok: bool = a.edges()[i] and a.edges().count(true) == 1
		var b := HeroIntent.new()
		b.merge_packed(a.pack())
		ok = ok and b.edges() == a.edges()
		b.merge_packed(HeroIntent.new().pack())
		ok = ok and b.edges()[i]
		var c := HeroIntent.new()
		c.copy_from(b)
		ok = ok and c.edges() == a.edges()
		c.clear_edges()
		t.check(ok and c.edges().count(true) == 0, "Sabreur V2 : appui « %s » transmis, gardé jusqu'à son usage, puis effacé" % names[i])
	var h := HeroIntent.new()
	h.heavy_held = true
	h.guided = true
	var r := HeroIntent.new()
	r.merge_packed(h.pack())
	t.check(r.heavy_held and r.guided and r.edges().count(true) == 0, "Sabreur V2 : maintien de l'attaque lourde transmis sans faux appui")


## Recharge vérifiée à ses bornes : refusée juste avant 0,7 s, acceptée juste après.
func _check_dodge_limit() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	await t._frames(5)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(h.dodge_cd.remaining > 0.65, "Sabreur V2 : la recharge part au début de l'esquive")
	await t._frames(35)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(not h.is_dodging() and not h.dodge_cd.is_ready(), "Sabreur V2 : esquive refusée avant 0,7 s")
	await t._frames(6)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(h.is_dodging(), "Sabreur V2 : esquive de nouveau possible après 0,7 s")
	await t._cleanup(world)


## Appui bref = coup lourd ; maintien = coup chargé. Un seul coup par appui.
func _check_heavy() -> void:
	for charged: bool in [false, true]:
		var world: Node2D = t._make_world()
		var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
		var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
		await t._frames(5)
		h.intent.heavy_pressed = true
		h.intent.heavy_held = true
		await t._frames(2)
		t.check(h.act == Hero.Act.CHARGE and dummy.total_damage == 0, "Sabreur V2 : le coup lourd se prépare, rien n'est encore touché")
		await t._frames(45 if charged else 1)
		t.check(dummy.total_damage == 0, "Sabreur V2 : aucun dégât pendant la charge")
		h.intent.heavy_held = false
		await t._frames(40)
		var expected: int = SabreurKit.CHARGED_HIT["damage"] if charged else SabreurKit.HEAVY_HIT["damage"]
		t.check(dummy.total_damage == expected, "Sabreur V2 : coup %s = %d dégâts (attendu %d)" % ["chargé" if charged else "lourd", dummy.total_damage, expected])
		t.check(h.act == Hero.Act.NONE and h.state == Hero.State.NORMAL, "Sabreur V2 : contrôle rendu après le coup")
		await t._cleanup(world)
	# Bouton jamais relâché : le coup part seul, une seule fois.
	var w: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(w, SABREUR, 100.0)
	var target: TrainingDummy = t._spawn_dummy(w, 125.0)
	await t._frames(5)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(150)
	t.check(target.total_damage == int(SabreurKit.CHARGED_HIT["damage"]), "Sabreur V2 : charge maximale, le coup part seul et une seule fois")
	await t._cleanup(w)


## Esquive, coup reçu et dialogue annulent la charge sans frapper ni bloquer le héros.
func _check_cancel() -> void:
	for how: String in ["esquive", "coup reçu", "dialogue"]:
		var world: Node2D = t._make_world()
		var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
		var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
		await t._frames(5)
		h.intent.heavy_pressed = true
		h.intent.heavy_held = true
		await t._frames(6)
		match how:
			"esquive":
				h.intent.move = -1.0
				h.intent.dodge_pressed = true
			"coup reçu":
				h.receive_hit(DamageInfo.make(5, &"t"), null)
			"dialogue":
				h.dialogue_lock = true
		await t._frames(3)
		t.check(h.act == Hero.Act.NONE, "Sabreur V2 : %s annule la charge" % how)
		h.dialogue_lock = false
		h.intent.move = 0.0
		h.intent.heavy_held = false
		await t._frames(60)
		t.check(dummy.total_damage == 0 and h.state == Hero.State.NORMAL, "Sabreur V2 : %s, aucun coup parti et contrôle rendu" % how)
		await t._cleanup(world)


func _check_plunge() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
	await t._frames(5)
	h.intent.jump_pressed = true
	h.intent.jump_held = true
	await t._frames(14)
	h.intent.heavy_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.PLUNGE and h.velocity.y > 300.0, "Sabreur V2 : attaque plongeante lancée en l'air")
	await t._frames(60)
	t.check(h.is_on_floor() and h.act == Hero.Act.NONE and h.state == Hero.State.NORMAL, "Sabreur V2 : plongeon terminé au sol, contrôle rendu")
	t.check(dummy.total_damage == int(SabreurKit.PLUNGE_HIT["damage"]), "Sabreur V2 : plongeon = un seul choc (%d dégâts)" % dummy.total_damage)
	# Rejeu réseau : l'état de mouvement transporte l'action en cours.
	h.begin_act(Hero.Act.CHARGE, 0.3)
	h.act_time = 0.2
	var m: Array = h.movement_state()
	h.cancel_act()
	h.set_movement_state(m)
	t.check(h.act == Hero.Act.CHARGE and is_equal_approx(h.act_time, 0.2) and h.state == Hero.State.LOCKED, "Sabreur V2 : action en cours transportée par l'état de mouvement")
	await t._cleanup(world)


## Le Mage ne change pas (ses nouvelles actions sont prévues en V2.3).
func _check_mage() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, preload("res://data/heroes/mage.tres"), 100.0)
	await t._frames(5)
	h.intent.heavy_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.NONE and h.state == Hero.State.NORMAL, "Sabreur V2 : l'attaque lourde ne bloque pas le Mage")
	await t._cleanup(world)


## Parade parfaite, parade simple, trop tard, de dos, décor : chaque cas sur un héros neuf.
func _check_parry() -> void:
	for c: Dictionary in [
		{"n": "parfaite", "wait": 4, "x": 130.0, "ok": true, "perfect": true},
		{"n": "simple", "wait": 14, "x": 130.0, "ok": true, "perfect": false},
		{"n": "trop tard", "wait": 24, "x": 130.0, "ok": false, "perfect": false},
		{"n": "coup dans le dos", "wait": 4, "x": 70.0, "ok": false, "perfect": false},
		{"n": "décor", "wait": 4, "x": -1.0, "ok": false, "perfect": false},
	]:
		var world: Node2D = t._make_world()
		var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
		var foe: Enemy = null
		if c["x"] > 0.0:
			foe = GRUNT.instantiate()
			foe.position = Vector2(c["x"], h.position.y)
			world.add_child(foe)
			foe.set_physics_process(false)
		await t._frames(5)
		h.facing = 1
		h.intent.guard_pressed = true
		await t._frames(c["wait"])
		var hp: int = h.health.hp
		var counted: bool = h.receive_hit(DamageInfo.make(12, &"t", Vector2(-100, -50)), foe)
		t.check(counted and (h.health.hp == hp) == bool(c["ok"]), "Sabreur V2 : parade %s, PV %d -> %d" % [c["n"], hp, h.health.hp])
		t.check((h.riposte_time > 0.0) == bool(c["perfect"]), "Sabreur V2 : parade %s, riposte %s" % [c["n"], "ouverte" if c["perfect"] else "fermée"])
		if foe != null:
			await t._frames(2)
			t.check((foe.phase == Enemy.Phase.STAGGER) == bool(c["perfect"]), "Sabreur V2 : parade %s, ennemi %s" % [c["n"], "étourdi" if c["perfect"] else "non étourdi"])
		if c["perfect"]:
			var before: int = foe.health.hp
			h.intent.attack_pressed = true
			await t._frames(3)
			var dealt: int = before - foe.health.hp
			t.check(dealt == mini(before, int(SabreurKit.RIPOSTE_HIT["damage"])) and h.riposte_time == 0.0, "Sabreur V2 : riposte (%d dégâts), une seule fois" % dealt)
		await t._cleanup(world)


func _check_guard_cooldown() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	await t._frames(5)
	h.intent.guard_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.GUARD and h.guard_cd.remaining > 1.4, "Sabreur V2 : la recharge de la parade part à l'appui")
	await t._frames(30)
	t.check(h.act == Hero.Act.NONE and h.state == Hero.State.NORMAL, "Sabreur V2 : garde finie, contrôle rendu")
	await t._frames(50)
	h.intent.guard_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.NONE, "Sabreur V2 : parade refusée avant 1,5 s")
	await t._frames(12)
	h.intent.guard_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.GUARD, "Sabreur V2 : parade de nouveau possible après 1,5 s")
	await t._cleanup(world)


## Changer de héros ne recharge rien ; une ancienne sauvegarde ou une valeur folle reste sans danger.
func _check_cooldown_store() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	await t._frames(3)
	h.restore_extra_cooldowns([1.0, 2.0, 15.0])
	h.swap_data(preload("res://data/heroes/mage.tres"))
	h.swap_data(SABREUR)
	t.check(h.extra_cooldowns() == ([1.0, 2.0, 15.0] as Array[float]), "Sabreur V2 : changer de héros ne recharge ni défense, ni technique, ni ultime")
	h.restore_extra_cooldowns([NAN, 99.0, "x"])
	t.check(h.extra_cooldowns() == ([0.0, 3.0, 0.0] as Array[float]), "Sabreur V2 : recharges sauvegardées bornées")
	h.restore_extra_cooldowns(null)
	t.check(h.extra_cooldowns() == ([0.0, 0.0, 0.0] as Array[float]), "Sabreur V2 : ancienne sauvegarde acceptée")
	await t._cleanup(world)


func _check_quick() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 140.0)
	await t._frames(5)
	h.intent.tech_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.QUICK and h.tech_cd.remaining > 2.9 and dummy.total_damage == 0, "Sabreur V2 : percée lancée, recharge de 3 s partie")
	var zone_ready: bool = h.zone_cd.is_ready()
	h.intent.zone_pressed = true
	await t._frames(2)
	t.check(zone_ready and h.zone_cd.is_ready() and h.act == Hero.Act.QUICK, "Sabreur V2 : la technique puissante n'interrompt pas la percée")
	await t._frames(30)
	t.check(dummy.total_damage == int(SabreurKit.QUICK_HIT["damage"]) and h.position.x > 160.0, "Sabreur V2 : percée, un seul coup (%d) et ennemi traversé (x %.0f)" % [dummy.total_damage, h.position.x])
	t.check(h.state == Hero.State.NORMAL and h.act == Hero.Act.NONE, "Sabreur V2 : percée, contrôle rendu")
	await t._frames(130)
	h.intent.tech_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.NONE, "Sabreur V2 : percée refusée avant 3 s")
	await t._frames(20)
	h.intent.tech_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.QUICK, "Sabreur V2 : percée de nouveau possible après 3 s")
	await t._cleanup(world)


func _check_ultimate() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
	await t._frames(5)
	h.intent.ultimate_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.ULTIMATE and h.ultimate_cd.remaining > 19.9, "Sabreur V2 : ultime lancé, recharge de 20 s partie")
	t.check(not h.receive_hit(DamageInfo.make(10, &"t"), null) and h.health.hp == h.health.max_hp, "Sabreur V2 : intouchable pendant l'ultime")
	await t._frames(90)
	var total: int = SabreurKit.ULT_DAMAGE * 4 + SabreurKit.ULT_FINAL_DAMAGE
	t.check(dummy.total_damage == total, "Sabreur V2 : ultime = %d dégâts (attendu %d)" % [dummy.total_damage, total])
	t.check(h.state == Hero.State.NORMAL and not h.health.is_invulnerable(), "Sabreur V2 : fin de l'ultime, contrôle rendu et vulnérable")
	h.ultimate_cd.remaining = 0.5
	h.intent.ultimate_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.NONE, "Sabreur V2 : ultime refusé avant la fin de sa recharge")
	var ready: Array[int] = [0]
	h.gesture.connect(func(id: StringName) -> void: ready[0] += 1 if id == &"ultimate_ready" else 0)
	await t._frames(60)
	t.check(ready[0] == 1, "Sabreur V2 : retour de l'ultime signalé une seule fois")
	# Interrompu par l'esquive : aucun coup de plus, recharge perdue.
	h.position.x = 100.0
	var before: int = dummy.total_damage
	h.intent.ultimate_pressed = true
	await t._frames(3)
	h.intent.move = -1.0
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(h.is_dodging() and h.act == Hero.Act.NONE, "Sabreur V2 : l'esquive interrompt l'ultime")
	h.intent.move = 0.0
	await t._frames(60)
	t.check(dummy.total_damage == before and h.ultimate_cd.remaining > 15.0, "Sabreur V2 : ultime interrompu, aucun coup et recharge perdue")
	await t._cleanup(world)


## Recharges affichées, aide complète ; rien d'ajouté pour le Mage.
func _check_hud() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var hud := Hud.new()
	hud.hero = h
	world.add_child(hud)
	await t._frames(3)
	h.restore_extra_cooldowns([1.2, 0.0, 12.0])
	hud._process(0.0)
	t.check("Défense : 1.2 s · Rapide : prête · Ultime : 12.0 s" in hud._status.text, "Sabreur V2 : recharges affichées (%s)" % hud._status.text.replace("\n", " / "))
	h.swap_data(preload("res://data/heroes/mage.tres"))
	hud._process(0.0)
	t.check(not "Ultime" in hud._status.text, "Sabreur V2 : pas de recharges inutiles chez le Mage")
	t.check("ultime" in Hud.help_text() and "SABREUR" in HowToPlay.text(), "Sabreur V2 : aide et « Comment jouer » complétées")
	await t._cleanup(world)
