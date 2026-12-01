extends RefCounted
## Pilote automatique du parcours navigateur (ParcoursWeb) : INACTIF par défaut, actif seulement sur demande explicite.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var forced0: String = ParcoursWeb.force_mode
	ParcoursWeb.force_mode = ""
	t.check(ParcoursWeb.requested_mode() == "" and ParcoursWeb.url_param("autopilote") == "" and ParcoursWeb.url_param("terrain") == "",
		"Parcours web : aucun mode demandé hors navigateur (défaut = inactif)")
	var arena: TestArena = _arena()
	t.add_child(arena)
	await t.get_tree().physics_frame
	t.check(ParcoursWeb.attach_if_requested(arena) == null and arena.get_node_or_null("ParcoursWeb") == null,
		"Parcours web : rien n'est ajouté à l'arène par défaut")
	await t.get_tree().create_timer(1.0).timeout
	t.check(arena.get_children().all(func(n: Node) -> bool: return not (n is HeroBot) and not (n is RouteRunner)),
		"Parcours web : aucun bot ni parcours dans l'arène par défaut")
	arena.queue_free()
	await t.get_tree().physics_frame

	# Télémétrie seule : pas de bot.
	ParcoursWeb.force_mode = "parcours"
	arena = _arena()
	t.add_child(arena)
	await t.get_tree().physics_frame
	var pw: ParcoursWeb = ParcoursWeb.attach_if_requested(arena)
	t.check(pw != null and not pw.autopilot, "Parcours web : mode télémétrie seule (sans pilote)")
	await t.get_tree().create_timer(1.2).timeout
	t.check(pw.bot == null, "Parcours web : la télémétrie seule ne crée aucun bot")
	arena.queue_free()
	await t.get_tree().physics_frame

	# Pilote automatique demandé : le bot démarre (aucun guide dans cette arène de test).
	ParcoursWeb.force_mode = "autopilote"
	arena = _arena()
	t.add_child(arena)
	await t.get_tree().physics_frame
	pw = ParcoursWeb.attach_if_requested(arena)
	t.check(pw != null and pw.autopilot and pw.visited == ["refuge"], "Parcours web : pilote demandé, refuge enregistré")
	await t.get_tree().create_timer(1.2).timeout
	t.check(pw.bot != null and pw.runner != null and pw.bot.nav_arena == arena, "Parcours web : le bot et le parcours démarrent sur demande")
	arena.queue_free()
	await t.get_tree().physics_frame
	ParcoursWeb.force_mode = forced0
	# Profil ayant déjà terminé le guide : le pilote n'attend pas le signal JavaScript.
	ParcoursWeb.force_mode = "autopilote"
	arena = _arena()
	t.add_child(arena)
	await t.get_tree().physics_frame
	pw = ParcoursWeb.attach_if_requested(arena)
	var guide := DebutGuide.new()
	guide.local_enabled = true
	arena.guide = guide
	var done0: bool = GameSettings.guide_done
	GameSettings.guide_done = false
	t.check(not pw._may_start(), "Parcours web : guide en cours et pas de signal -> le pilote attend")
	GameSettings.guide_done = true
	t.check(pw._may_start(), "Parcours web : profil ayant terminé le guide -> le pilote démarre sans attendre")
	GameSettings.guide_done = done0
	arena.guide = null
	guide.free()
	arena.queue_free()
	await t.get_tree().physics_frame
	# Terrain d'URL sans mode de parcours : aucun effet.
	ParcoursWeb.force_mode = ""
	t.check(ParcoursWeb.terrain_override() == "", "Parcours web : le terrain d'URL est ignoré sans mode de parcours")
	ParcoursWeb.force_mode = forced0
	# Régression trouvée par le parcours web : les zones d'apparition des secteurs classiques a1 ET b1 sont réservées.
	for sector: StringName in [&"a1", &"b1"]:
		var zones: Array = DecorDresser.exclusions(sector, SectorDefs.SECTORS[sector])
		var ids: Array = PhenomenaDefs.cycle_layouts(sector)
		t.check(not ids.is_empty(), "Décor : %s a des dispositions d'apparition" % sector)
		for id: StringName in ids:
			t.check(zones.has((PhenomenaDefs.LAYOUTS[id]["zone"] as Rect2).grow(4)), "Décor : exclusions de %s incluent la zone %s" % [sector, id])


func _arena() -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	return arena
