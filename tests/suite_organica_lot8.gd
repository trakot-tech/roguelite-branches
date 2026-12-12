extends RefCounted
## Lot 8 d'Organica : mutations des monstres et serviteurs (MOB-01, NEC-01).

const D := OrganicaHostility.DORMANCE
const I := OrganicaHostility.IRRITATION
const A := OrganicaHostility.AGRESSION


func run(t: Node) -> void:
	_test_rules(t)
	_test_bodies(t)
	_test_save(t)


func _test_rules(t: Node) -> void:
	var book := OrganicaBestiary.new()
	t.check(OrganicaBestiary.SPECIES.size() == 10, "MOB-01 · dix espèces")
	t.check(book.spawn(&"inconnu", 0) == -1 and book.spawn(&"parasite", -1) == -1,
		"MOB-01 · refus d'une espèce ou d'une salle inconnue")
	var bug := book.spawn(&"parasite", 0)
	# En Dormance, les actions comptent mais le monstre reste Originel.
	var calm: int = book.record(bug, 7, D)
	# L'hostilité monte : il atteint le stade déjà mérité, un cran à la fois.
	var first: int = book.refresh(I)
	var mid: int = book.stage(bug)
	book.refresh(A)
	t.check(calm == OrganicaBestiary.ORIGINEL and first == 1 and mid == OrganicaBestiary.MUTE
		and book.stage(bug) == OrganicaBestiary.ABOMINATION,
		"MOB-01 · l'hostilité plafonne le stade, puis libère ce qui est mérité")
	var eye := book.spawn(&"oeil", 1)
	var steps: Array[int] = []
	for _event: int in range(7):
		steps.append(book.record(eye, 1, A))
	t.check(steps == [0, 0, 1, 1, 1, 2, 2], "MOB-01 · Muté après 3 actions, Abomination après 6 (%s)" % [steps])
	book.refresh(D)
	t.check(book.stage(eye) == OrganicaBestiary.ABOMINATION, "MOB-01 · une mutation n'est jamais perdue")


func _test_bodies(t: Node) -> void:
	var book := OrganicaBestiary.new()
	var guard := book.spawn(&"gardien", 2)
	book.record(guard, 4, I)
	t.check(book.raise_servant(guard) == -1, "NEC-01 · on ne relève pas un monstre vivant")
	t.check(book.kill(guard) and not book.kill(guard) and book.record(guard, 1, I) == -1,
		"NEC-01 · un monstre ne meurt qu'une fois et n'agit plus après")
	var kept: int = book.raise_servant(guard)
	t.check(kept == OrganicaBestiary.MUTE and book.fate(guard) == OrganicaBestiary.SERVANT,
		"NEC-01 · le serviteur garde la mutation du monstre")
	t.check(book.raise_servant(guard) == -1, "NEC-01 · un corps n'est relevé qu'une fois")
	var eater := book.spawn(&"devoreur", 2)
	var leech := book.spawn(&"sangsue", 2)
	book.kill(leech)
	t.check(not book.devour(eater, guard, I), "NEC-01 · un serviteur ne peut pas être dévoré")
	t.check(book.devour(eater, leech, I) and book.fate(leech) == OrganicaBestiary.EATEN
		and book.raise_servant(leech) == -1 and not book.devour(eater, leech, I),
		"NEC-01 · un corps dévoré ne peut plus être relevé ni redévoré")
	var other := book.spawn(&"parasite", 2)
	book.kill(other)
	t.check(not book.devour(leech, other, I) and not book.devour(other, other, I),
		"MOB-01 · seul un Dévoreur vivant mange les corps")


func _test_save(t: Node) -> void:
	var expedition := OrganicaState.begin(51803)
	if expedition == null:
		t.check(false, "MOB-01 · préparation de l'expédition")
		return
	var old_save := expedition.to_dict()
	old_save.erase("monsters")
	var legacy := OrganicaState.from_dict(old_save)
	t.check(legacy != null and legacy.bestiary.count() == expedition.bestiary.count() and legacy.bestiary.count() > 0,
		"MOB-01 · une ancienne sauvegarde sans monstres est repeuplée avec le même tirage")
	# Un cœur détruit fait monter l'hostilité, pour qu'un monstre puisse muter.
	var plan: Dictionary = expedition.to_dict()["plan"]
	for room_id: int in range(plan["rooms"].size()):
		if plan["rooms"][room_id]["heart"] != &"":
			expedition.announce_contraction(room_id)
			break
	# Un monstre du tirage d'origine (on n'en ajoute pas : un registre doit garder ce tirage).
	var bug: int = int(expedition.bestiary.ids()[0])
	expedition.bestiary.record(bug, 4, expedition.hostility())
	expedition.bestiary.kill(bug)
	var kept: int = expedition.bestiary.stage(bug)
	var saved := expedition.to_dict()
	var restored := OrganicaState.from_dict(saved)
	t.check(restored != null and restored.to_dict() == saved and restored.bestiary.stage(bug) == kept
		and restored.bestiary.events(bug) == 4 and restored.bestiary.fate(bug) == OrganicaBestiary.DEAD,
		"MOB-01 · les monstres et leurs mutations persistent (stade %d)" % kept)
	var forged := saved.duplicate(true)
	forged["monsters"]["monsters"][bug]["stage"] = OrganicaBestiary.ABOMINATION
	t.check(OrganicaState.from_dict(forged) == null, "MOB-01 · refus d'un stade plus haut que mérité")
	forged = saved.duplicate(true)
	forged["monsters"]["monsters"][bug]["room"] = 999
	t.check(OrganicaState.from_dict(forged) == null, "MOB-01 · refus d'un monstre hors des salles")
	forged = saved.duplicate(true)
	forged["monsters"]["next"] = bug
	t.check(OrganicaState.from_dict(forged) == null, "MOB-01 · refus d'un identifiant déjà réservé")
	forged = saved.duplicate(true)
	forged["monsters"]["next"] = 0
	forged["monsters"]["monsters"] = {}
	t.check(OrganicaState.from_dict(forged) == null, "MOB-02 · refus d'un compteur de monstres à zéro")
	# Mêmes règles que le tirage : pas 2 Génitrices dans une salle.
	forged = saved.duplicate(true)
	var extra: int = int(forged["monsters"]["next"])
	forged["monsters"]["next"] = extra + 2
	for offset: int in range(2):
		forged["monsters"]["monsters"][extra + offset] = {"species": &"genitrice", "room": int(plan["entry"]), "events": 0,
			"stage": OrganicaBestiary.ORIGINEL, "fate": OrganicaBestiary.ALIVE}
	t.check(OrganicaState.from_dict(forged) == null, "MOB-02 · refus de 2 Génitrices dans la même salle")
	# Un stade plus haut que ce que permet l'hostilité est refusé (même si les actions le méritent).
	forged = saved.duplicate(true)
	forged["monsters"]["monsters"][bug]["events"] = 6
	if expedition.hostility() == OrganicaHostility.AGRESSION or expedition.hostility() == OrganicaHostility.AGONIE:
		forged["monsters"]["monsters"][bug]["events"] = 0
	forged["monsters"]["monsters"][bug]["stage"] = OrganicaBestiary.ABOMINATION
	t.check(OrganicaState.from_dict(forged) == null, "MOB-02 · refus d'un stade au-dessus de l'hostilité")
	# BUG-03 (relecture du 08/12) : le registre doit rester celui du tirage de la graine.
	var tampered: Array[String] = []
	forged = saved.duplicate(true)
	forged["monsters"] = {}
	if OrganicaState.from_dict(forged) != null:
		tampered.append("registre vide")
	forged = saved.duplicate(true)
	forged["monsters"]["monsters"].erase(bug)
	if OrganicaState.from_dict(forged) != null:
		tampered.append("monstre retiré")
	forged = saved.duplicate(true)
	var other: StringName = &"oeil" if forged["monsters"]["monsters"][bug]["species"] != &"oeil" else &"gardien"
	forged["monsters"]["monsters"][bug]["species"] = other
	forged["monsters"]["monsters"][bug]["events"] = 0
	forged["monsters"]["monsters"][bug]["stage"] = OrganicaBestiary.ORIGINEL
	if OrganicaState.from_dict(forged) != null:
		tampered.append("espèce changée")
	forged = saved.duplicate(true)
	var next_id: int = int(forged["monsters"]["next"])
	forged["monsters"]["next"] = next_id + 1
	forged["monsters"]["monsters"][next_id] = {"species": &"parasite", "room": int(plan["entry"]), "events": 0,
		"stage": OrganicaBestiary.ORIGINEL, "fate": OrganicaBestiary.ALIVE}
	if OrganicaState.from_dict(forged) != null:
		tampered.append("monstre ajouté dans l'entrée")
	t.check(tampered.is_empty(), "MOB-02 · BUG-03 · registre trafiqué refusé (accepté à tort : %s)" % [tampered])
