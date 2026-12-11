extends RefCounted
## P04 · G02 : poulie des Crêtes et recu écrit au seuil, en appels moteur réels (sans affichage).
## Les 6 cas de la recette : résolution locale invalide, échec avant seuil, échec après seuil,
## écriture qui échoue, écriture concurrente, repli décoratif. Fichiers dans un dossier user:// isolé.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const ANCHOR: String = WorldMemory.ANCHOR_POULIE

var t: Node
var root: String


func run(runner: Node) -> void:
	t = runner
	root = "user://test_g02_poulie_%d" % Time.get_ticks_usec()
	var last_error := SaveStore.last_error
	var last_warning := SaveStore.last_warning
	_registre()
	await _resolution_locale()
	await _echec_avant_seuil()
	await _echec_apres_seuil()
	await _ecriture_echoue()
	await _accuse_navigateur_lent()
	await _ecriture_concurrente()
	await _repli_decoratif()
	await _vue_invite()
	_nettoyer(root)
	SaveStore.last_error = last_error
	SaveStore.last_warning = last_warning


# --- Aides ----------------------------------------------------------------

func _nettoyer(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_nettoyer(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _arena(dir: String, switch_on: bool, recovery: String = "abandon", guest: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = false
	arena.biome_rooms_enabled = false
	arena.auto_respawn = false
	arena.quit_after_abandon = false
	arena.p04_world_memory = switch_on
	arena.net_config = {"save_dir": dir, "recovery": recovery, "net_test": true}
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	if guest:
		arena.spawn_guest(&"sabreur")
	return arena


## Entre dans a1 (premier seuil, reprise écrite), puis pose les deux postes près du héros hôte.
func _in_a1(arena: TestArena) -> PoulieCretes:
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	var base: Vector2 = arena.hero_for_slot(NetSync.HOST_SLOT).global_position
	return arena._attach_poulie(base + Vector2(-30, 0), base + Vector2(300, 0))


func _place(arena: TestArena, slot: int, post: int) -> void:
	arena.hero_for_slot(slot).global_position = arena.poulie.to_global(arena.poulie.spots[post])


## Règle les deux postes (gauche : 2 crans, droite : 3 crans). Retourne les réponses non vides.
func _regler(arena: TestArena, slot_gauche: int, slot_droit: int) -> Array[String]:
	var refus: Array[String] = []
	# Un seul héros peut tenir les deux postes : on le place devant chaque poste juste avant de le tourner.
	_place(arena, slot_gauche, 0)
	for i: int in 2:
		var r := arena.poulie_request(slot_gauche, 0, arena.sector_version)
		if r != "":
			refus.append(r)
	_place(arena, slot_droit, 1)
	for i: int in 3:
		var r := arena.poulie_request(slot_droit, 1, arena.sector_version)
		if r != "":
			refus.append(r)
	return refus


func _franchir(arena: TestArena) -> void:
	arena._take_gate(arena.gate_by_id(&"a1_exit"))


func _reprise(dir: String) -> Dictionary:
	return SaveStore.read(SaveStore.recovery_path(dir), "reprise")


func _monde(dir: String) -> Dictionary:
	return SaveStore.read(SaveStore.world_path(dir), "monde")


# --- Registre (clé versionnée, anciennes sauvegardes, entrées invalides) ----

func _registre() -> void:
	var ancien := WorldState.from_dict({"expeditions_started": 2})
	t.check(ancien.world_memory.is_empty() and not ancien.to_dict().has(WorldMemory.KEY)
		and not ancien.to_dict().has(WorldMemory.QUARANTINE_KEY),
		"G02 · ancienne sauvegarde sans la clé : registre vide, sauvegarde réécrite sans nouvelle clé")
	var bon := WorldMemory.receipt_entry(3, 5)
	var w := WorldState.from_dict({WorldMemory.KEY: {"v": 1, "anchors": {ANCHOR: bon}}})
	t.check(w.world_memory.get(ANCHOR) == bon and WorldState.from_dict(w.to_dict()).world_memory == w.world_memory,
		"G02 · entrée valide relue et aller-retour identique (rb2_world, version 1)")
	var mauvais := bon.duplicate()
	mauvais["receipt"] = "poulie ?"
	var q := WorldState.from_dict({"expeditions_started": 7, WorldMemory.KEY: {"v": 1, "anchors": {ANCHOR: mauvais}}})
	t.check(q.world_memory.is_empty() and q.world_memory_rejected.get(ANCHOR) == mauvais and q.expeditions_started == 7
		and WorldState.from_dict(q.to_dict()).world_memory_rejected.get(ANCHOR) == mauvais,
		"G02 · entrée invalide écartée, gardée telle quelle en quarantaine, jamais réparée ; reste du monde intact")
	var futur := WorldState.from_dict({WorldMemory.KEY: {"v": 2, "anchors": {ANCHOR: bon}}})
	t.check(futur.world_memory.is_empty() and futur.world_memory_rejected.has("_root"),
		"G02 · version inconnue : registre vide, bloc gardé en quarantaine")
	var haut := {ANCHOR: bon}
	var bas := bon.duplicate()
	bas["state"] = 1
	WorldMemory.merge(haut, {ANCHOR: bas})
	t.check(haut[ANCHOR]["state"] == 2, "G02 · l'état ne baisse jamais à la fusion")


# --- Cas 1 : résolution locale invalide ---------------------------------------

func _resolution_locale() -> void:
	var dir := root.path_join("locale")
	var arena := _arena(dir, true)
	var poulie := _in_a1(arena)
	var visite: int = arena.sector_version
	var host: Hero = arena.hero_for_slot(NetSync.HOST_SLOT)
	host.global_position = poulie.to_global(poulie.spots[1]) + Vector2(0, -400)
	t.check(arena.poulie_request(NetSync.HOST_SLOT, 0, visite) == "portee", "G02 cas 1 · hors de portée : demande refusée")
	_place(arena, NetSync.HOST_SLOT, 0)
	t.check(arena.poulie_request(NetSync.HOST_SLOT, 1, visite) == "portee", "G02 cas 1 · mauvais poste : demande refusée")
	host.absent = true
	t.check(arena.poulie_request(NetSync.HOST_SLOT, 0, visite) == "heros", "G02 cas 1 · héros absent : demande refusée")
	host.absent = false
	host.state = Hero.State.DEAD
	t.check(arena.poulie_request(NetSync.HOST_SLOT, 0, visite) == "heros", "G02 cas 1 · héros à terre : demande refusée")
	host.state = Hero.State.NORMAL
	t.check(poulie.crans == [0, 3] and arena._poulie_pending.is_empty(), "G02 cas 1 · aucun cran changé par les demandes refusées")
	_franchir(arena)
	var snap := _reprise(dir)
	t.check(not snap.is_empty() and not (snap["world"] as Dictionary).has(WorldMemory.KEY) and arena.world.world_memory.is_empty(),
		"G02 cas 1 · énigme non résolue : le seuil n'écrit aucun recu")
	await t._cleanup(arena)

	# Vraie salle des Crêtes (cretes_remparts) : interrupteur coupé puis allumé.
	var plan := BiomeLayout.regional_plan(BiomeLayout.CRETES, 12345)
	var def: Dictionary = BiomeLayout.regional_room_def(BiomeLayout.CRETES_RAMPARTS, plan) if not plan.is_empty() else {}
	t.check(not def.is_empty(), "G02 cas 1 · la vraie salle cretes_remparts se construit")
	var coupe := _arena(root.path_join("coupe"), false)
	if not def.is_empty():
		coupe._attach_poulie_for_room(def)
		t.check(coupe.poulie == null, "G02 cas 1 · interrupteur coupé : aucune poulie dans cretes_remparts")
		coupe.p04_world_memory = true
		coupe._attach_poulie_for_room(def)
		t.check(coupe.poulie != null,
			"G02 cas 1 · interrupteur allumé : poulie posée dans cretes_remparts (échec = NpcPlacer.find_spot n'a trouvé aucune place)")
	coupe.p04_world_memory = false
	coupe._take_gate(coupe.gate_by_id(&"exit_a"))
	t.check(coupe.poulie_request(NetSync.HOST_SLOT, 0, coupe.sector_version) == "inactif",
		"G02 cas 1 · interrupteur coupé : demande ignorée")
	_franchir(coupe)
	t.check(not (_reprise(root.path_join("coupe"))["world"] as Dictionary).has(WorldMemory.KEY),
		"G02 cas 1 · interrupteur coupé : sauvegarde sans la clé")
	await t._cleanup(coupe)

	# Chemin réel : héros à portée, interact_held, images de physique, jusqu'à poulie_request.
	var reel := _arena(root.path_join("reel"), true)
	_in_a1(reel)
	_place(reel, NetSync.HOST_SLOT, 0)
	var chef: Hero = reel.hero_for_slot(NetSync.HOST_SLOT)
	chef.intent.interact_held = true
	await t._frames(3)
	t.check(reel.poulie.crans == [1, 3], "G02 cas 1 · chemin réel : interact_held à portée tourne le poste d'un cran (crans = %s)" % str(reel.poulie.crans))
	await t._frames(3)
	t.check(reel.poulie.crans == [1, 3], "G02 cas 1 · chemin réel : touche maintenue = un seul cran")
	chef.intent.interact_held = false
	await t._cleanup(reel)


# --- Cas 2 : échec avant le seuil ---------------------------------------------

func _echec_avant_seuil() -> void:
	var dir := root.path_join("avant")
	var arena := _arena(dir, true)
	_in_a1(arena)
	var refus := _regler(arena, NetSync.HOST_SLOT, NetSync.HOST_SLOT)
	t.check(refus.is_empty() and arena.poulie.solved and not arena._poulie_pending.is_empty(),
		"G02 cas 2 · énigme réglée, recu seulement en attente (rien d'écrit)")
	t.check(not (_reprise(dir)["world"] as Dictionary).has(WorldMemory.KEY) and arena.world.world_memory.is_empty(),
		"G02 cas 2 · aucun recu sur disque ni au monde avant le seuil")
	# Défaite / abandon avant toute porte : on relance depuis la reprise de l'entrée d'a1.
	await t._cleanup(arena)
	var back := _arena(dir, true)
	t.check(back.world.world_memory.is_empty() and not (_monde(dir).get("world", {}) as Dictionary).has(WorldMemory.KEY),
		"G02 cas 2 · après retour au Refuge : état 0, monde.sav sans rb2_world")
	await t._cleanup(back)


# --- Cas 3 : échec après le seuil ---------------------------------------------

func _echec_apres_seuil() -> void:
	var dir := root.path_join("apres")
	var arena := _arena(dir, true)
	_in_a1(arena)
	_regler(arena, NetSync.HOST_SLOT, NetSync.HOST_SLOT)
	var visite: int = arena.sector_version
	var expedition: int = int(arena.run.get("expedition", 0))
	_franchir(arena)
	var ecrit: Dictionary = (_reprise(dir)["world"] as Dictionary).get(WorldMemory.KEY, {})
	var entree: Dictionary = ecrit.get("anchors", {}).get(ANCHOR, {})
	t.check(ecrit.get("v") == 1 and entree == WorldMemory.receipt_entry(expedition, visite),
		"G02 cas 3 · le recu est écrit avec le seuil (même fichier de reprise), v=1, état 2")
	t.check(arena.world.world_memory.get(ANCHOR) == entree and arena._poulie_pending.is_empty(),
		"G02 cas 3 · état confirmé au monde seulement après l'écriture, attente vidée")
	await t._cleanup(arena)
	# Défaite après le seuil : relance, la reprise est refusée/abandonnée, le monde garde le recu.
	var back := _arena(dir, true)
	t.check(back.world.world_memory.get(ANCHOR) == entree, "G02 cas 3 · relance : état 2 conservé depuis la reprise")
	await t._cleanup(back)
	var encore := _arena(dir, true)
	t.check(encore.world.world_memory.get(ANCHOR) == entree
		and (_monde(dir).get("world", {}) as Dictionary).get(WorldMemory.KEY, {}).get("anchors", {}).get(ANCHOR) == entree,
		"G02 cas 3 · monde.sav relu : état 2, aucune seconde entrée")
	t.check(encore.poulie == null, "G02 cas 3 · au Refuge, aucune poulie rejouable")
	await t._cleanup(encore)


# --- Cas 4 : l'écriture au seuil échoue ---------------------------------------

func _ecriture_echoue() -> void:
	var dir := root.path_join("echec")
	var arena := _arena(dir, true)
	_in_a1(arena)
	var avant: Dictionary = _reprise(dir)
	_regler(arena, NetSync.HOST_SLOT, NetSync.HOST_SLOT)
	# Un DOSSIER à la place du temporaire : SaveStore.write ne peut pas ouvrir le fichier.
	var tmp: String = SaveStore.recovery_path(dir) + ".tmp"
	DirAccess.make_dir_recursive_absolute(tmp)
	_franchir(arena)
	t.check(arena.world.world_memory.is_empty() and arena._poulie_pending.is_empty(),
		"G02 cas 4 · écriture échouée : état confirmé conservé (vide), recu non sauvegardé perdu")
	t.check(_reprise(dir) == avant, "G02 cas 4 · l'ancienne reprise reste intacte et relisible")
	DirAccess.remove_absolute(tmp)
	arena.write_recovery("from_a")
	t.check(not (_reprise(dir)["world"] as Dictionary).has(WorldMemory.KEY),
		"G02 cas 4 · pas de garde jusqu'au seuil suivant : aucun recu écrit plus tard")
	await t._cleanup(arena)


# --- Cas 4 bis : navigateur, 2e point de reprise avant l'accusé du 1er (relecture GPT de Bobby, 11/12) ---

func _accuse_navigateur_lent() -> void:
	var dir := root.path_join("navigateur")
	var arena := _arena(dir, true)
	arena.web_save_wait = true  # comme sur le navigateur : rien n'est confirmé avant l'accusé
	_in_a1(arena)
	_regler(arena, NetSync.HOST_SLOT, NetSync.HOST_SLOT)
	_franchir(arena)
	var premier: Dictionary = (_reprise(dir)["world"] as Dictionary).get(WorldMemory.KEY, {}).get("anchors", {})
	t.check(premier.has(ANCHOR) and arena.world.world_memory.is_empty() and arena._poulie_web_candidate != null,
		"G02 cas 4 bis · seuil sur navigateur : recu écrit, pas encore confirmé au monde")
	arena.write_recovery("from_a")
	var second: Dictionary = (_reprise(dir)["world"] as Dictionary).get(WorldMemory.KEY, {}).get("anchors", {})
	t.check(second.get(ANCHOR) == premier.get(ANCHOR) and arena.world.world_memory.is_empty()
		and arena._poulie_web_candidate != null and arena._poulie_web_candidate.world_memory.has(ANCHOR),
		"G02 cas 4 bis · 2e point de reprise avant l'accusé : le recu y est recopié, toujours en attente")
	await t._cleanup(arena)


# --- Cas 5 : écriture concurrente (hôte et invité locaux) ----------------------

func _ecriture_concurrente() -> void:
	var dir := root.path_join("concurrent")
	var arena := _arena(dir, true, "abandon", true)
	_in_a1(arena)
	var h := NetSync.HOST_SLOT
	var g := NetSync.GUEST_SLOT
	_place(arena, h, 0)
	_place(arena, g, 1)
	var visite: int = arena.sector_version
	t.check(arena.poulie_request(g, 1, visite - 1) == "visite" and arena.poulie.crans == [0, 3],
		"G02 cas 5 · demande portant une ancienne visite : refusée, rien ne change")
	for i: int in 2:
		arena.poulie_request(h, 0, visite)
	for i: int in 3:
		arena.poulie_request(g, 1, visite)
	var recu: Dictionary = arena._poulie_pending.duplicate()
	t.check(arena.poulie.crans == [2, 2] and not recu.is_empty(), "G02 cas 5 · les deux joueurs règlent la poulie : un seul recu en attente")
	# Les deux actionnent encore : refusées, aucun second changement.
	var r1 := arena.poulie_request(h, 0, visite)
	var r2 := arena.poulie_request(g, 1, visite)
	t.check(r1 == "deja_regle" and r2 == "deja_regle" and arena.poulie.crans == [2, 2] and arena._poulie_pending == recu,
		"G02 cas 5 · demandes simultanées après réglage : refusées, recu inchangé")
	_franchir(arena)
	var anchors: Dictionary = (_reprise(dir)["world"] as Dictionary).get(WorldMemory.KEY, {}).get("anchors", {})
	t.check(anchors.size() == 1 and anchors.get(ANCHOR) == recu and arena.world.world_memory.size() == 1,
		"G02 cas 5 · après le seuil : une seule entrée, un seul changement")
	await t._cleanup(arena)


# --- Cas 6 : repli décoratif ---------------------------------------------------

func _signature(arena: TestArena) -> Dictionary:
	var def: Dictionary = arena.sector_def()
	var corps: int = 0
	var pile: Array[Node] = [arena.level]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is CollisionObject2D:
			corps += 1
		pile.append_array(n.get_children())
	var grille: String = ""
	var terrain: Variant = def.get("terrain")
	if terrain != null:
		grille = str((terrain as TerrainGrid).width) + "x" + str((terrain as TerrainGrid).height)
	return {"solid": var_to_str(def.get("solid")), "platforms": var_to_str(def.get("platforms")),
		"corps": corps, "grille": grille}


func _repli_decoratif() -> void:
	var dir := root.path_join("repli")
	var arena := _arena(dir, true)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	var base := _signature(arena)
	# État 2 forcé, variante de terrain non validée : la grille d'origine reste, seul le décor change.
	arena.world.memory_merge({ANCHOR: WorldMemory.receipt_entry(1, 1)})
	var b: Vector2 = arena.hero_for_slot(NetSync.HOST_SLOT).global_position
	var poulie := arena._attach_poulie(b + Vector2(-30, 0), b + Vector2(300, 0))
	t.check(poulie.confirmed and poulie.solved and poulie.crans == [2, 2],
		"G02 cas 6 · état 2 : contrepoids affichés réglés avec le repère gravé")
	t.check(_signature(arena) == base, "G02 cas 6 · solides, plateformes, corps de collision et grille identiques à la salle de base")
	t.check(poulie.get_children().is_empty() and not poulie.is_class("CollisionObject2D"), "G02 cas 6 · aucun tablier ni collision ajoutés")
	_place(arena, NetSync.HOST_SLOT, 0)
	t.check(arena.poulie_request(NetSync.HOST_SLOT, 0, arena.sector_version) == "deja_regle" and arena._poulie_pending.is_empty(),
		"G02 cas 6 · pas de rejeu : aucune nouvelle demande acceptée, aucun nouveau recu")
	await t._cleanup(arena)


## À deux : l'hôte envoie les crans dans ses méta-données ; l'invité les affiche tels quels.
func _vue_invite() -> void:
	var arena := _arena(root.path_join("invite"), true)
	var poulie := _in_a1(arena)
	_place(arena, NetSync.HOST_SLOT, 0)
	arena.poulie_request(NetSync.HOST_SLOT, 0, arena.sector_version)
	var m: Dictionary = arena.meta()
	t.check(m.get("poulie") is Dictionary and m["poulie"]["c"] == [1, 3] and m["poulie"]["s"] == false,
		"G02 à deux · l'hôte envoie les crans tournés à l'invité %s" % [m.get("poulie")])
	var vue := PoulieCretes.new()
	vue.show_state(m["poulie"])
	t.check(vue.crans == poulie.crans and not vue.solved,
		"G02 à deux · l'invité affiche les mêmes crans que l'hôte")
	vue.show_state({"c": [9, 0], "s": true})
	vue.show_state({"c": "abc"})
	t.check(vue.crans == poulie.crans and not vue.solved,
		"G02 à deux · un état invalide reçu est ignoré")
	vue.free()
	await t._cleanup(arena)
