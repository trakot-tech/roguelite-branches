extends RefCounted
## PNJ en jeu (unité PNJ, docs/narration/PNJ.md, art/npcs/NPCS.md) : planches et animations, placement au sol (J7 et
## J8, refuge et entrées de routes, tout le réservoir), jamais devant une sortie, choix des répliques selon l'état du
## monde, PNJ intouchables (aucun effet sur le camp), conversation à l'action (ouverture, suite, fermeture, Échap),
## héros immobile pendant la boîte, textes mesurés dans la boîte (texte normal et agrandi).

## PNJ historiques du premier palier (les PNJ du Refuge vivant ont leur propre suite : suite_refuge_pnj.gd).
const CORE: Array[StringName] = [&"vernelle", &"cabre", &"lisandre", &"neve", &"tracelin"]
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_sheets()
	test_data()
	test_line_selection()
	await test_text_fits()
	test_pool_placements()
	await test_placement_in_game(false)
	await test_placement_in_game(true)
	await test_untouchable()
	await test_dialogue()
	await test_freeze_rules()
	await test_real_events()
	await test_tap_vs_hold()
	await test_tracelin_route()


func new_arena(generated: bool, start: StringName = SectorDefs.START) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = start
	arena.auto_respawn = false
	arena.generated_routes = generated
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena


func npcs(arena: Node) -> Dictionary:
	var out: Dictionary = {}
	for n: Node in arena.actors.get_children():
		if n is NpcActor and not n.is_queued_for_deletion():
			out[(n as NpcActor).npc_id] = n
	return out


func free_arena(arena: Node) -> void:
	arena.queue_free()
	await t._frames(2)


# --- Planches ---------------------------------------------------------------------------------

func test_sheets() -> void:
	t.check(NetSync.PROTOCOL == 12, "Réseau : protocole 12 (jauge et choix de l'ultime ; npc, conversation et profil invité conservés)")
	var rows_expected: Dictionary = {&"vernelle": 5, &"cabre": 4, &"lisandre": 4, &"neve": 4, &"tracelin": 4}
	for id: StringName in CORE:
		var sheet: Texture2D = NpcDefs.texture(NpcDefs.sheet_path(id))
		var por: Texture2D = NpcDefs.texture(NpcDefs.portrait_path(id))
		t.check(sheet != null and sheet.get_size() == Vector2(576, 64 * int(rows_expected[id])),
			"PNJ %s : planche chargée, %s (attendu 576 × %d)" % [id, str(sheet.get_size()) if sheet else "absente", 64 * int(rows_expected[id])])
		t.check(por != null and por.get_size() == Vector2(48, 48), "PNJ %s : portrait 48 × 48" % id)
		var frames := NpcDefs.build_frames(id)
		var ok: bool = frames != null
		var detail: Array[String] = []
		if ok:
			for a: Array in NpcDefs.DEFS[id]["anims"]:
				var anim := StringName(a[0])
				var good: bool = frames.has_animation(anim) and frames.get_frame_count(anim) == int(a[2]) \
					and is_equal_approx(frames.get_animation_speed(anim), float(a[3])) and frames.get_animation_loop(anim) == bool(a[4])
				if good:
					var at := frames.get_frame_texture(anim, 0) as AtlasTexture
					good = at != null and at.region.size == Vector2(96, 64) and at.region.position.y == int(a[1]) * 64
				ok = ok and good
				detail.append("%s %d img %d/s" % [anim, int(a[2]), int(a[3])])
		t.check(ok, "PNJ %s : animations construites depuis NPCS.md (%s)" % [id, ", ".join(detail)])
		# Pivot (48, 56) : la dernière rangée de pixels d'appui du repos est la rangée 55, rien en dessous.
		if sheet != null:
			var img: Image = sheet.get_image()
			var low: int = -1
			for y: int in 64:
				for x: int in 96:
					if img.get_pixel(x, y).a > 0.5:
						low = y
			t.check(low == 55, "PNJ %s : appui du repos sur y = 56 (dernière rangée opaque %d)" % [id, low])
	var luge: Texture2D = NpcDefs.texture("res://art/npcs/cabre/cabre_luge.png")
	t.check(luge != null and luge.get_size() == Vector2(64, 24), "PNJ cabre : luge 64 × 24 chargée")


# --- Données ------------------------------------------------------------------------------------

func test_data() -> void:
	var lines: Array = NpcLines.all()
	# Le nombre de répliques évolue avec l'écriture (69 au départ, 83 après la réécriture du 30/11) : on vérifie
	# un volume minimal et que chaque PNJ a sa réplique de première rencontre.
	var firsts: Dictionary = {}
	for l: Dictionary in lines:
		if bool((l.get("quand", {}) as Dictionary).get("premiere", false)):
			firsts[String(l.get("pnj", ""))] = true
	var all_first: bool = true
	for id: String in ["vernelle", "cabre", "lisandre", "neve", "tracelin"]:
		all_first = all_first and firsts.has(id)
	t.check(lines.size() >= 60 and all_first, "Répliques : au moins 60 (%d) et une première rencontre pour chaque PNJ" % lines.size())
	var keys_ok: bool = true
	var format_ok: bool = true
	var react_ok: bool = true
	var bad: Array[String] = []
	for e: Dictionary in lines:
		for k: String in (e["quand"] as Dictionary):
			var base: String = k.trim_suffix("_min").trim_suffix("_max")
			if not NpcLines.KEYS.has(base):
				keys_ok = false
				bad.append(k)
		var boxes: Array = e["texte"]
		if boxes.is_empty() or boxes.size() > 3:
			format_ok = false
		for b: String in boxes:
			var ls: PackedStringArray = b.split("\n")
			if ls.size() > NpcLines.MAX_LINES:
				format_ok = false
			for l: String in ls:
				if l.length() > NpcLines.MAX_CHARS:
					format_ok = false
					bad.append(String(e["id"]))
		if e.has("reaction") and not NpcDefs.anim_names(StringName(String(e["pnj"]))).has(StringName(String(e["reaction"]))):
			react_ok = false
	t.check(keys_ok, "Répliques : toutes les conditions sont comprises %s" % str(bad))
	t.check(format_ok, "Répliques : 1 à 3 lignes de 60 caractères au plus par boîte")
	t.check(react_ok, "Répliques : chaque réaction existe dans la planche du PNJ")
	for id: StringName in CORE:
		var amb: int = 0
		for e: Dictionary in NpcLines.for_npc(id):
			if (e["quand"] as Dictionary).is_empty():
				amb += 1
		t.check(amb >= 2, "Répliques %s : au moins deux répliques sans condition (jamais muet)" % id)
	t.check(NpcDefs.texture(NpcDefs.sheet_path(&"vernelle")) != null and ResourceLoader.exists(NpcLines.PATH),
		"Répliques : data/narration/pnj.json est une ressource exportable (JSON)")


# --- Choix des répliques -----------------------------------------------------------------------

func world_at(started: int) -> WorldState:
	var w := WorldState.new()
	w.expeditions_started = started
	return w


func pick(w: WorldState, npc: StringName, extra: Dictionary = {}) -> String:
	return NpcLines.pick_main(npc, NpcLines.context(w, extra))


func test_line_selection() -> void:
	# 1re rencontre : au refuge, la 1re expédition vient d'être comptée (expeditions_started = 1).
	var w := world_at(1)
	var firsts: Array[String] = []
	for id: StringName in CORE:
		firsts.append(pick(w, id))
	t.check(firsts == ["vernelle.premiere.accueil", "cabre.premiere.accueil", "lisandre.premiere.accueil", "neve.premiere.accueil",
		"tracelin.premiere.accueil"], "Répliques : 1re rencontre -> accueil de chaque PNJ %s" % str(firsts))
	var ctx := NpcLines.context(w)
	var reps := NpcLines.pick_repeats(&"vernelle", ctx, "vernelle.premiere.accueil", 7)
	t.check(reps == ["vernelle.premiere.repete"], "Répliques : reparler pendant la visite -> « repete » %s" % str(reps))
	# Aucune réplique du surnaturel à la 1re expédition (ni dans aucune liste de reprise).
	var leak: bool = false
	for id: StringName in CORE:
		for e: Dictionary in NpcLines.for_npc(id):
			if (e["quand"] as Dictionary).get("surnaturel_vu", false) == true and NpcLines.matches(e, ctx):
				leak = true
	t.check(not leak, "Répliques : aucune réplique du surnaturel sélectionnable à la 1re expédition")
	# Après une victoire (chef du Puits vaincu, palier franchi).
	w = world_at(2)
	w.tier_boss_defeats = 1
	w.chief_defeats[WorldState.PUITS] = 1
	w.supernatural_intro_pending = true
	w.expedition_log.append({"outcome": "fin_contenu", "chief_defeated": "puits", "expedition": 1})
	var v: Array[String] = [pick(w, &"vernelle"), pick(w, &"cabre"), pick(w, &"lisandre"), pick(w, &"neve")]
	t.check(v == ["vernelle.victoire.premiere", "cabre.victoire", "lisandre.chef_puits", "neve.chef_puits"],
		"Répliques : après une victoire %s" % str(v))
	# L'expédition suivante, le chef n'est plus « frais » : repli sans une_fois.
	w.expeditions_started = 3
	w.expedition_log.append({"outcome": "abandon", "expedition": 2})
	t.check(pick(w, &"lisandre") != "lisandre.chef_puits" and pick(w, &"vernelle") == "vernelle.abandon",
		"Répliques : réplique « une fois » non répétée l'expédition suivante (%s, %s)" % [pick(w, &"lisandre"), pick(w, &"vernelle")])
	# Deuxième défaite du même chef : les répliques « chef vaincu » (une fois) ne reviennent pas.
	w.chief_defeats[WorldState.PUITS] = 2
	w.expedition_log.append({"outcome": "fin_contenu", "chief_defeated": "puits", "expedition": 3})
	w.expeditions_started = 4
	t.check(pick(w, &"lisandre") != "lisandre.chef_puits" and pick(w, &"neve") != "neve.chef_puits",
		"Répliques : 2e défaite du chef du Puits -> plus de « Bastre est rentré sur un brancard » (%s, %s)" % [pick(w, &"lisandre"), pick(w, &"neve")])
	# Après une défaite (seul, puis en coop), et au 3e échec.
	w = world_at(2)
	w.expedition_log.append({"outcome": "echec", "expedition": 1})
	var d: Array[String] = [pick(w, &"vernelle"), pick(w, &"cabre"), pick(w, &"cabre", {"coop": true})]
	t.check(d == ["vernelle.echec.premier", "cabre.echec.premier", "cabre.echec.coop"], "Répliques : après une défaite %s" % str(d))
	w = world_at(4)
	for i: int in 3:
		w.expedition_log.append({"outcome": "echec", "expedition": i + 1})
	var c3: Array[String] = NpcLines.boxes(pick(w, &"cabre"), {"echecs": NpcLines.context(w)["echecs"]})
	t.check(pick(w, &"cabre") == "cabre.echec" and c3[0].begins_with("3 fois"), "Répliques : 3e échec -> « 3 fois sur ma luge » (%s)" % c3[0].get_slice("\n", 0))
	# Après chaque camp (engagement), et après l'inaction.
	w = world_at(2)
	w.expedition_log.append({"outcome": "abandon", "expedition": 1})
	w.history.append({"attacker": &"cretes", "winner": &"puits", "alignment": &"puits"})
	var p: Array[String] = [pick(w, &"lisandre", {"cause": "engagement"}), pick(w, &"neve", {"cause": "engagement"})]
	t.check(p == ["lisandre.aide_puits", "neve.aide_puits"], "Répliques : après avoir soutenu le Puits %s" % str(p))
	w.history[-1] = {"attacker": &"cretes", "winner": &"cretes", "alignment": &"cretes"}
	w.relations[WorldState.PUITS]["grudge"] = 2
	var cr: Array[String] = [pick(w, &"lisandre"), pick(w, &"neve"), pick(w, &"vernelle", {"cause": "engagement"})]
	t.check(cr == ["lisandre.aide_cretes", "neve.aide_cretes", "vernelle.abandon"], "Répliques : après avoir soutenu les Crêtes %s" % str(cr))
	w.relations[WorldState.PUITS]["grudge"] = 0
	var ina: Array[String] = [pick(w, &"lisandre"), pick(w, &"neve")]
	t.check(ina == ["lisandre.inaction", "neve.inaction"] and NpcLines.context(w)["dernier_cause"] == "inaction",
		"Répliques : après l'inaction (cause déduite du monde : aucun coup sur les défenseurs) %s" % str(ina))
	t.check(pick(w, &"lisandre", {"cause": "engagement"}) == "lisandre.aide_cretes", "Répliques : la cause gardée en mémoire prime sur la déduction")
	# Surnaturel : seulement l'expédition qui suit sa première apparition.
	w = world_at(3)
	w.supernatural_intro_seen = true
	w.witness_log.append({"expedition": 2, "intro": true})
	w.expedition_log.append({"outcome": "abandon", "expedition": 2})
	t.check(pick(w, &"vernelle") == "vernelle.surnaturel" and pick(w, &"tracelin") == "tracelin.surnaturel",
		"Répliques : surnaturel vu à l'expédition précédente -> Vernelle et Tracelin en parlent")
	w.expeditions_started = 4
	t.check(pick(w, &"tracelin") == "tracelin.trace" and pick(w, &"vernelle") != "vernelle.surnaturel",
		"Répliques : ensuite, Tracelin passe aux traces (%s)" % pick(w, &"tracelin"))
	# Reprises d'ambiance : déterministes (même graine -> même ordre ; coop identique), principale exclue.
	ctx = NpcLines.context(w)
	var main: String = pick(w, &"cabre")
	var r1 := NpcLines.pick_repeats(&"cabre", ctx, main, 12345)
	var r2 := NpcLines.pick_repeats(&"cabre", ctx, main, 12345)
	t.check(r1 == r2 and not r1.is_empty() and not r1.has(main), "Répliques : reprises d'ambiance déterministes %s" % str(r1))


# --- Boîte de dialogue : mesures --------------------------------------------------------------------

func test_text_fits() -> void:
	var box := DialogueBox.new()
	t.add_child(box)
	await t._frames(1)
	var large0: bool = GameSettings.large_text
	for large: bool in [false, true]:
		GameSettings.large_text = large
		var worst: float = 0.0
		var wrapped: int = 0
		var ok: bool = true
		for e: Dictionary in NpcLines.all():
			var boxes: Array[String] = NpcLines.boxes(String(e["id"]), {"echecs": 12})
			var pages: Array = box.paginate(boxes)
			var raw: int = 0
			for b: String in boxes:
				raw += b.split("\n").size()
			var shown: int = 0
			for pg: Array in pages:
				shown += pg.size()
				if pg.size() > DialogueBox.MAX_LINES:
					ok = false
				for l: String in pg:
					worst = maxf(worst, box.measure(l))
					if box.measure(l) > box.text_width():
						ok = false
			wrapped += shown - raw
		var r: Rect2 = box.panel_rect()
		var inside: bool = Rect2(0, 0, 640, 360).encloses(r)
		var lines_fit: bool = DialogueBox.MAX_LINES * box.line_height() + box.text_font().get_height(GameSettings.font(DialogueBox.NAME_FONT)) <= r.size.y
		t.check(ok and inside and lines_fit, "Boîte (%s) : toutes les répliques tiennent (ligne la plus large %d / %d px, %d ligne(s) recoupée(s), boîte %s)"
			% ["texte agrandi" if large else "texte normal", int(worst), int(box.text_width()), wrapped, str(r)])
	GameSettings.large_text = large0
	box.queue_free()
	await t._frames(1)


# --- Placement ------------------------------------------------------------------------------------

func on_ground(def: Dictionary, p: Vector2) -> bool:
	return absf(NpcPlacer.ground_y(def, p.x, p.y) - p.y) < 0.5


func not_on_platform(def: Dictionary, p: Vector2) -> bool:
	for r: Rect2 in def.get("platforms", []):
		if absf(r.position.y - p.y) < 1.0 and p.x >= r.position.x and p.x <= r.end.x:
			return false
	return true


func outside_exits(def: Dictionary, p: Vector2) -> bool:
	for g: Dictionary in def.get("gates", []):
		if (g["rect"] as Rect2).grow(48.0).has_point(p - Vector2(0, 1)):
			return false
	return true


func test_pool_placements() -> void:
	var counts: Dictionary = {}
	var bad: Array[String] = []
	var behind: int = 0
	var last_resort: int = 0
	for id: StringName in [&"a1", &"b1"]:
		var plan: StringName = SectorDefs.SECTORS[id]["generated"]
		var n: int = MapPool.size(plan)
		var placed: int = 0
		for i: int in n:
			var d := MapPool.load_def(id, i)
			if d.is_empty():
				bad.append("%s/%d illisible" % [id, i])
				continue
			var pl: Dictionary = NpcPlacer.placements(id, d, id)
			var npc: StringName = NpcDefs.ROUTE_NPC[id]
			if not pl.has(npc):
				bad.append("%s/%d sans %s" % [id, i, npc])
				continue
			var e: Vector2 = d["entries"]["from_refuge"]
			for k: StringName in pl:
				var p: Vector2 = pl[k]
				var safe: bool = NpcPlacer.spot_ok(d, p, [], NpcPlacer.BEHIND_DX - 0.5)
				# Dernier repli : derrière le point d'arrivée, quand l'arrivée est déjà à portée du premier ennemi.
				var resort: bool = not safe and p.x < e.x and NpcPlacer.spot_ok(d, p, [], NpcPlacer.BEHIND_DX - 0.5, false) \
					and not NpcPlacer.spot_ok(d, e, [], 0.0)
				if p.x < e.x:
					behind += 1
				if resort:
					last_resort += 1
				if not on_ground(d, p) or not (safe or resort) or not outside_exits(d, p) or not_on_platform(d, p) == false:
					bad.append("%s/%d %s mal posé %s" % [id, i, k, p])
			placed += 1
		counts[id] = "%d/%d" % [placed, n]
	t.check(bad.is_empty(), "Placement J8 (réservoir complet) : Nève et Lisandre posées au sol, hors des sorties, loin des ennemis et ronces %s ; %d placements (Tracelin compris) derrière l'arrivée, dont %d où l'arrivée est déjà à portée %s"
		% [str(counts), behind, last_resort, str(bad.slice(0, 5))])


## Pieds sur un sol de COLLISION réel (physique de l'arène, pas une plateforme traversable), corps libre au-dessus.
func physics_ground(arena: Node2D, p: Vector2) -> bool:
	var space := arena.get_world_2d().direct_space_state
	var q := PhysicsPointQueryParameters2D.new()
	q.collision_mask = Combat.WORLD_MASK
	q.position = p + Vector2(0, 2)
	var below: bool = not space.intersect_point(q, 1).is_empty()
	q.position = p + Vector2(0, -6)
	var above: bool = not space.intersect_point(q, 1).is_empty()
	q.collision_mask = Combat.PLATFORM_MASK
	q.position = p + Vector2(0, 2)
	var plat: bool = not space.intersect_point(q, 1).is_empty()
	return below and not above and not plat


func test_placement_in_game(j8: bool) -> void:
	var label: String = "J8" if j8 else "J7"
	var arena := await new_arena(j8)
	await t._frames(2)
	var expected: Dictionary = {SectorDefs.START: [&"vernelle", &"cabre", &"tracelin"], &"a1": [&"neve"], &"b1": [&"lisandre"]}
	for id: StringName in [SectorDefs.START, &"a1", &"b1"]:
		if id != SectorDefs.START:
			arena.load_sector(id, "from_refuge")
			await t._frames(3)
		var def: Dictionary = arena.sector_def()
		var found: Dictionary = npcs(arena)
		var names: Array = found.keys()
		names.sort()
		var want: Array = (expected[id] as Array).duplicate()
		want.sort()
		t.check(names == want, "Placement %s %s : PNJ présents %s" % [label, id, str(names)])
		for k: StringName in found:
			var n: NpcActor = found[k]
			var p: Vector2 = n.global_position
			t.check(physics_ground(arena, p) and on_ground(def, p) and not_on_platform(def, p),
				"Placement %s %s : %s pieds sur le sol réel en %s (jamais une plateforme flottante)" % [label, id, k, p])
			t.check(outside_exits(def, p) and NpcPlacer.spot_ok(def, p, [], NpcPlacer.BEHIND_DX - 0.5),
				"Placement %s %s : %s hors des sorties et du passage, loin des ennemis" % [label, id, k])
			t.check(n.current_anim() == &"idle" and n.sprite != null and n.sprite.is_playing(), "Placement %s %s : %s au repos (animation idle)" % [label, id, k])
		if id == SectorDefs.START and j8:
			t.check(arena.terrain_skin != null and def.has("terrain"), "Placement J8 : refuge creusé (SiteDug) chargé")
		if id != SectorDefs.START and j8:
			t.check(def.has("terrain") and (def["gen"] as Dictionary).has("pool"), "Placement J8 %s : carte du réservoir (terrain creusé)" % id)
	# Tracelin marche lentement sans quitter son sol (refuge).
	arena.load_sector(SectorDefs.START)
	await t._frames(2)
	var tr: NpcActor = npcs(arena).get(&"tracelin")
	if tr != null:
		var def2: Dictionary = arena.sector_def()
		var xs: Array[float] = []
		var all_ok: bool = true
		for i: int in 40:
			await t._frames(15)
			xs.append(tr.global_position.x)
			all_ok = all_ok and on_ground(def2, tr.global_position) and tr.global_position.x >= tr.wander_min - 0.01 and tr.global_position.x <= tr.wander_max + 0.01
		t.check(all_ok and xs.max() - xs.min() > 2.0, "Placement %s : Tracelin fait quelques pas (%.0f px) sans quitter son sol" % [label, xs.max() - xs.min()])
	await free_arena(arena)


func test_tracelin_route() -> void:
	var arena := await new_arena(false)
	arena.world.supernatural_intro_seen = true
	arena.run["phenomena"] = {&"b1": &"x"}
	t.check(arena._tracelin_route() == &"b1", "Tracelin : surnaturel vu -> à l'entrée de la route qui porte la manifestation")
	arena.load_sector(&"b1", "from_refuge")
	await t._frames(2)
	var found := npcs(arena)
	t.check(found.has(&"tracelin") and found.has(&"lisandre"), "Tracelin : posé à l'entrée de la route B avec Lisandre %s" % str(found.keys()))
	t.check(not NpcPlacer.placements(SectorDefs.START, SectorDefs.SECTORS[SectorDefs.START], arena._tracelin_route()).has(&"tracelin"),
		"Tracelin : absent du refuge pendant ce temps")
	arena.world.supernatural_intro_seen = false
	await free_arena(arena)


# --- Intouchables -----------------------------------------------------------------------------------

func no_physics(n: Node) -> bool:
	for c: Node in n.get_children():
		if c is CollisionObject2D or not no_physics(c):
			return false
	return true


func test_untouchable() -> void:
	var arena := await new_arena(false, &"carrefour")
	await t._frames(2)
	var h: Hero = arena.hero
	var npc := NpcActor.new()
	npc.setup(&"lisandre", h.global_position + Vector2(18, 0), -1, "lisandre.ambiance.travail", [] as Array[String])
	arena.actors.add_child(npc)
	await t._frames(1)
	var groups_ok: bool = not npc.is_in_group(Combat.THREAT_GROUP) and not npc.is_in_group(&"enemies") and not npc.is_in_group(&"faction_units") \
		and not npc.is_in_group(&"heroes") and not ((npc as Node) is Enemy) and no_physics(npc)
	t.check(groups_ok, "Intouchable : aucun corps, aucune zone, aucun groupe de combat")
	var state: ConflictState = arena.conflict
	h.facing = 1
	var swings: int = 0
	for i: int in 90:
		h.intent.attack_pressed = true
		if h.state != Hero.State.NORMAL:
			swings += 1
		await t._frames(1)
	var zero_hits: bool = int(state.team_hits.get(state.attacker, 0)) == 0 and int(state.team_hits.get(state.defender, 0)) == 0
	t.check(swings > 0 and state.alignment == ConflictState.UNDECIDED and not state.is_engaged() and zero_hits and is_instance_valid(npc),
		"Intouchable : des coups portés sur un PNJ au carrefour ne fixent aucun camp (%d images d'attaque, camp %s)" % [swings, state.alignment])
	await free_arena(arena)


# --- Conversation ---------------------------------------------------------------------------------

func test_dialogue() -> void:
	var arena := await new_arena(false)
	var talk: NpcTalk = arena.npc_talk
	talk.read_device = false
	var v: NpcActor = npcs(arena).get(&"vernelle")
	var h: Hero = arena.hero
	t.check(v != null and talk != null, "Conversation : Vernelle et le contrôleur de conversation présents")
	if v == null:
		await free_arena(arena)
		return
	h.global_position = v.global_position + Vector2(-60, 0)
	await t._frames(3)
	t.check(v.prompt_text() == "", "Conversation : pas d'invite hors de portée")
	h.global_position = v.global_position + Vector2(-16, 0)
	h.velocity = Vector2.ZERO
	await t._frames(3)
	InputHints.using_pad = false
	t.check(v.prompt_text() == "E : parler", "Conversation : invite « %s » au-dessus du PNJ (clavier)" % v.prompt_text())
	InputHints.using_pad = true
	var pad0: int = GameSettings.pad_style_mode
	GameSettings.pad_style_mode = 2
	await t._frames(1)
	t.check(v.prompt_text() == "L1 : parler", "Conversation : invite « %s » (manette PS5)" % v.prompt_text())
	GameSettings.pad_style_mode = 1
	await t._frames(1)
	t.check(v.prompt_text() == "LB : parler", "Conversation : invite « %s » (manette Xbox)" % v.prompt_text())
	GameSettings.pad_style_mode = pad0
	InputHints.using_pad = false
	# Appui maintenu (prendre / relever) : aucune conversation.
	talk.press(&"interact")
	await t._frames(30)
	talk.release(&"interact")
	await t._frames(2)
	t.check(not talk.is_open(), "Conversation : l'appui MAINTENU sur interact n'ouvre rien")
	# Appui court : ouverture.
	talk.press(&"interact")
	await t._frames(3)
	talk.release(&"interact")
	await t._frames(2)
	t.check(talk.is_open() and talk.box.speaker == "Vernelle" and talk.line_id == "vernelle.premiere.accueil",
		"Conversation : appui court -> boîte ouverte (Vernelle, %s)" % talk.line_id)
	t.check(talk.box.current_lines().size() == 2 and talk.box._portrait.texture != null and talk.box._portrait.texture.get_size() == Vector2(48, 48),
		"Conversation : portrait 48 × 48, nom et 2 lignes")
	t.check(v.is_talking() and v.current_anim() == &"talk" and v.facing == -1, "Conversation : Vernelle se tourne vers le héros et parle")
	var br: Rect2 = talk.box.panel_rect()
	var hidden: bool = false
	for r: Rect2 in talk.speaker_rects(h):
		hidden = hidden or br.intersects(r)
	t.check(not hidden and Rect2(0, 0, 640, 360).encloses(br) and talk.box.is_raised() and arena.hud.dialogue_open and not arena.hud._reward.visible,
		"Conversation : la boîte ne cache ni Vernelle ni le héros (sol plat : remontée au-dessus d'eux, %s) ; consignes du HUD masquées" % str(br))
	# Héros immobile pendant la boîte (intentions de déplacement et de saut neutralisées).
	var x0: float = h.global_position.x
	var y0: float = h.global_position.y
	for i: int in 30:
		h.intent.move = 1.0
		await t._frames(1)
	t.check(absf(h.global_position.x - x0) < 0.5 and absf(h.global_position.y - y0) < 0.5 and h.dialogue_lock,
		"Conversation : le héros qui parle ne bouge pas (dx %.1f px)" % (h.global_position.x - x0))
	# Suite (saut), puis fin (accept) -> fermeture.
	talk.press(&"jump")
	await t._frames(2)
	talk.release(&"jump")
	await t._frames(2)
	t.check(talk.is_open() and talk.box.page == 1 and talk.box.is_last_page() and talk.box._hint.text == "E : fermer",
		"Conversation : saut -> boîte suivante (dernière : « %s »)" % talk.box._hint.text)
	t.check(absf(h.global_position.y - y0) < 0.5, "Conversation : la touche de saut ne fait pas sauter le héros pendant la boîte")
	talk.press(&"ui_accept")
	await t._frames(2)
	t.check(not talk.is_open() and not v.is_talking(), "Conversation : validation après la dernière boîte -> fermée")
	t.check(h.dialogue_lock, "Conversation : commandes rendues seulement après le relâchement de la touche")
	talk.release(&"ui_accept")
	await t._frames(2)
	t.check(not h.dialogue_lock and v.current_anim() == &"idle", "Conversation : commandes rendues, Vernelle revient au repos")
	for i: int in 20:
		h.intent.move = 1.0
		await t._frames(1)
	t.check(h.global_position.x > x0 + 5.0, "Conversation : le héros bouge de nouveau après la fermeture")
	h.intent.move = 0.0
	await t._frames(10)
	# Reparler : « repete » ; Échap ferme sans ouvrir la pause.
	h.global_position = v.global_position + Vector2(-16, 0)
	await t._frames(3)
	talk.press(&"interact")
	await t._frames(2)
	talk.release(&"interact")
	await t._frames(2)
	t.check(talk.is_open() and talk.line_id == "vernelle.premiere.repete", "Conversation : reparler -> %s" % talk.line_id)
	var ev := InputEventAction.new()
	ev.action = &"ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	await t._frames(2)
	var ev2 := InputEventAction.new()
	ev2.action = &"ui_cancel"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	await t._frames(2)
	t.check(not talk.is_open() and not arena.pause_menu.visible, "Conversation : Échap ferme la boîte sans ouvrir la pause")
	# Texte agrandi : la boîte grandit et tient toujours dans l'écran.
	var large0: bool = GameSettings.large_text
	GameSettings.large_text = true
	await t._frames(1)
	talk.press(&"interact")
	await t._frames(2)
	talk.release(&"interact")
	await t._frames(2)
	var r: Rect2 = talk.box.panel_rect()
	t.check(talk.is_open() and Rect2(0, 0, 640, 360).encloses(r) and talk.box._text.get_theme_font_size("font_size") == GameSettings.font(DialogueBox.TEXT_FONT),
		"Conversation : texte agrandi -> police %d px, boîte %s dans l'écran" % [GameSettings.font(DialogueBox.TEXT_FONT), str(r)])
	GameSettings.large_text = large0
	# S'éloigner (poussé) ferme la boîte.
	h.global_position += Vector2(-90, 0)
	await t._frames(2)
	t.check(not talk.is_open(), "Conversation : s'éloigner du PNJ ferme la boîte")
	await t._frames(2)
	await free_arena(arena)


# --- Immobilisation, événements réels, appui court / maintien ----------------------------------------

func _vernelle_setup(arena: TestArena) -> NpcActor:
	var v: NpcActor = npcs(arena).get(&"vernelle")
	arena.hero.global_position = v.global_position + Vector2(-16, 0)
	arena.hero.velocity = Vector2.ZERO
	return v


func _tap(talk: NpcTalk) -> void:
	talk.press(&"interact")
	await t._frames(2)
	talk.release(&"interact")
	await t._frames(2)


func test_freeze_rules() -> void:
	var arena := await new_arena(false)
	var talk: NpcTalk = arena.npc_talk
	talk.read_device = false
	var h: Hero = arena.hero
	var v := _vernelle_setup(arena)
	await t._frames(4)
	# En l'air : refusé.
	h.global_position = v.global_position + Vector2(-16, -40)
	h.velocity = Vector2.ZERO
	await t._frames(1)
	talk.press(&"interact")
	await t._frames(1)
	talk.release(&"interact")
	await t._frames(1)
	t.check(not talk.is_open() and not h.is_on_floor(), "Immobilisation : en l'air, le dialogue ne s'ouvre pas")
	await t._frames(40)
	# En mouvement : ouverture et arrêt net, tampons vidés.
	h.global_position = v.global_position + Vector2(-26, 0)
	for i: int in 6:
		h.intent.move = 1.0
		await t._frames(1)
	var moving: bool = absf(h.velocity.x) > 10.0
	h.intent.move = 1.0
	talk.press(&"interact")
	await t._frames(1)
	h.intent.move = 1.0
	talk.release(&"interact")
	await t._frames(1)
	# Tampons remplis juste avant l'image suivante : la simulation doit les vider.
	h._jump_buffer = 0.1
	h._attack_buffer = 0.1
	var x0: float = h.global_position.x
	for i: int in 20:
		h.intent.move = 1.0
		h.intent.jump_pressed = true
		h.intent.attack_pressed = true
		await t._frames(1)
	t.check(moving and talk.is_open() and absf(h.velocity.x) < 0.01 and absf(h.global_position.x - x0) < 0.5 and h.state == Hero.State.NORMAL
		and h._jump_buffer == 0.0 and h._attack_buffer == 0.0 and h.is_on_floor(),
		"Immobilisation : ouverture en pleine course -> arrêt net, ni saut ni attaque, tampons vidés (dx %.2f)" % (h.global_position.x - x0))
	talk.close()
	h.intent = HeroIntent.new()
	await t._frames(4)
	# Pendant une esquive : refusé.
	h.global_position = v.global_position + Vector2(-16, 0)
	await t._frames(2)
	h.intent.dodge_pressed = true
	await t._frames(2)
	var dodging: bool = h.is_dodging()
	talk.press(&"interact")
	await t._frames(1)
	talk.release(&"interact")
	await t._frames(1)
	t.check(dodging and not talk.is_open(), "Immobilisation : pendant une esquive, le dialogue ne s'ouvre pas")
	await t._frames(30)
	# Héros de l'invité chez l'hôte : le drapeau reçu immobilise SA simulation (vitesse forcée comprise).
	var g := arena.spawn_guest(&"mage")
	await t._frames(3)
	g.input_driven = false
	g.global_position = v.global_position + Vector2(60, 0)
	await t._frames(10)
	var gx: float = g.global_position.x
	var packed := HeroIntent.new()
	packed.move = 1.0
	packed.jump_pressed = true
	packed.talking = true
	g.intent.merge_packed(packed.pack())
	g.velocity.x = 150.0
	for i: int in 15:
		g.intent.move = 1.0
		await t._frames(1)
	t.check(g.intent.talking and absf(g.global_position.x - gx) < 0.5 and absf(g.velocity.x) < 0.01,
		"Immobilisation : héros de l'invité « en conversation » (drapeau réseau) immobile dans la simulation de l'hôte")
	g.intent.talking = false
	await free_arena(arena)


## Événements réels (clavier, manette) : le tap très bref, Échap et Rond qui ferment sans rien déclencher d'autre.
func test_real_events() -> void:
	var arena := await new_arena(false)
	var talk: NpcTalk = arena.npc_talk
	talk.read_device = true
	var h: Hero = arena.hero
	_vernelle_setup(arena)
	await t._frames(4)
	h.use_device_input = true
	# Appui ET relâchement entre deux images physiques : le geste n'est pas perdu.
	_action(&"interact", true)
	_action(&"interact", false)
	await t._frames(2)
	t.check(talk.is_open(), "Événements : un appui très bref (pression et relâchement dans la même image) ouvre la boîte")
	# Rond (manette) = ui_cancel ET esquive : ferme, sans esquive, jusqu'au relâchement.
	var cd0: bool = h.dodge_cd.is_ready()
	_pad(JOY_BUTTON_B, true)
	var dodged: bool = false
	for i: int in 8:
		await t._frames(1)
		dodged = dodged or h.is_dodging()
	var closed: bool = not talk.is_open()
	var still_locked: bool = h.dialogue_lock
	_pad(JOY_BUTTON_B, false)
	for i: int in 8:
		await t._frames(1)
		dodged = dodged or h.is_dodging()
	t.check(closed and still_locked and not dodged and cd0 and h.dodge_cd.is_ready() and not arena.pause_menu.visible and not h.dialogue_lock,
		"Événements : Rond ferme la boîte sans esquive (commandes rendues au relâchement), ni pause")
	# Échap (clavier) : ferme sans ouvrir la pause.
	_action(&"interact", true)
	await t._frames(2)
	_action(&"interact", false)
	await t._frames(2)
	var reopened: bool = talk.is_open()
	_key(KEY_ESCAPE, true)
	await t._frames(3)
	_key(KEY_ESCAPE, false)
	await t._frames(3)
	t.check(reopened and not talk.is_open() and not arena.pause_menu.visible and not h.dialogue_lock,
		"Événements : Échap ferme la boîte sans ouvrir la pause")
	h.use_device_input = false
	talk.read_device = false
	await free_arena(arena)


## Un seul propriétaire par geste : à côté d'un PNJ ET d'un allié à terre, le maintien relève, l'appui court parle.
func test_tap_vs_hold() -> void:
	var arena := await new_arena(false)
	var talk: NpcTalk = arena.npc_talk
	talk.read_device = true
	var h: Hero = arena.hero
	var v := _vernelle_setup(arena)
	var g := arena.spawn_guest(&"mage")
	await t._frames(3)
	g.global_position = v.global_position + Vector2(-34, 0)
	g.velocity = Vector2.ZERO
	await t._frames(10)
	g.receive_hit(DamageInfo.make(5000, &"t"), null)
	await t._frames(2)
	h.use_device_input = true
	_action(&"interact", true)
	var opened: bool = false
	for i: int in int(Hero.REVIVE_TIME * 60.0) + 20:
		await t._frames(1)
		opened = opened or talk.is_open()
	_action(&"interact", false)
	await t._frames(3)
	t.check(not g.is_dead() and not opened and not talk.is_open(), "Geste : maintenir interagir près d'un PNJ et d'un allié à terre relève l'allié, sans dialogue")
	await t._frames(70)
	g.receive_hit(DamageInfo.make(5000, &"t"), null)
	await t._frames(2)
	_action(&"interact", true)
	await t._frames(4)
	_action(&"interact", false)
	await t._frames(3)
	t.check(talk.is_open() and g.is_dead() and g.revive_progress == 0.0 and h.state == Hero.State.NORMAL,
		"Geste : un appui court au même endroit ouvre le dialogue (relève à peine commencée annulée, jauge à zéro)")
	talk.close()
	await t._frames(3)
	h.use_device_input = false
	talk.read_device = false
	await free_arena(arena)


func _action(action: StringName, down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	Input.parse_input_event(ev)


func _pad(button: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = down
	Input.parse_input_event(ev)


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
