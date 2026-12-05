extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const APPROACH_LIMIT_S: int = 20


func run(t: Node) -> void:
	for generated: bool in [false, true]:
		for hero_id: StringName in [&"sabreur", &"mage"]:
			await _approach(t, generated, hero_id)


func _approach(t: Node, generated: bool, hero_id: StringName) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.net_config = {"net_test": true, "mode": "solo", "hero": hero_id}
	arena.generated_routes = generated
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	arena.load_sector(SectorDefs.CONVERGENCE)
	arena._travel_to_sector(SectorDefs.LAIR, "from_carrefour")
	var boss := arena.tier_boss as Geolier
	var gate := arena.gate_by_id(&"lair_return")
	var label: String = "%s, terrain %s" % [hero_id, "creusé" if generated else "historique"]
	t.check(boss != null and boss.health.hp == Geolier.SOLO_HP and gate != null and not gate.is_open,
		"CI Geôlier (%s) : vrai boss intact et retour verrouillé" % label)
	if boss != null:
		var bot := HeroBot.new()
		bot.hero = arena.hero
		bot.nav_arena = arena
		bot.set_plan([], &"lair_return")
		arena.add_child(bot)
		var frames: int = 0
		while is_instance_valid(boss) and boss.health.hp == Geolier.SOLO_HP and not bot.hero.is_dead() \
				and frames < APPROACH_LIMIT_S * Engine.physics_ticks_per_second:
			await t._frames(1)
			frames += 1
		t.check(is_instance_valid(boss) and boss.health.hp < Geolier.SOLO_HP and not bot.hero.is_dead(),
			"CI Geôlier (%s) : première touche depuis l’entrée, en %.2f s (dernier ordre : %s)" % [
				label, float(frames) / Engine.physics_ticks_per_second, bot.last_action])
	await t._cleanup(arena)
