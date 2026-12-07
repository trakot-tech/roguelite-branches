extends RefCounted
## Lot 14 d'Organica, 1re tranche : catalogue et évolution des reliques (récit H-14).


func run(t: Node) -> void:
	_test_catalog(t)
	_test_families(t)
	_test_evolution(t)
	_test_caps(t)
	_test_last_stand(t)
	_test_journal_and_save(t)


func _test_catalog(t: Node) -> void:
	var living: int = 0
	var bad: Array[String] = []
	for id: StringName in OrganicaRelics.CATALOG:
		var entry: Dictionary = OrganicaRelics.CATALOG[id]
		var steps: Array = entry.get("steps", [])
		var bonuses: Array = entry["bonuses"]
		if steps.is_empty():
			if bonuses.size() != 1:
				bad.append(String(id))
		else:
			living += 1
			if bonuses.size() != 3 or steps.size() != 2 or int(steps[0]) >= int(steps[1]):
				bad.append(String(id))
	t.check(OrganicaRelics.CATALOG.size() == 15 and living == 6 and bad.is_empty(),
		"REL-01 · 15 reliques, dont 6 vivantes à 3 stades (%s)" % [bad])


func _test_families(t: Node) -> void:
	var bag := OrganicaRelics.new()
	t.check(not bag.add(&"croc_ancestral") and bag.add(&"croc_ancestral", true) and not bag.add(&"croc_ancestral", true),
		"REL-01 · une relique parasitaire doit être acceptée, et une seule fois")
	t.check(not bag.add(&"dernier_battement") and not bag.add(&"dernier_battement", false, &"ver_primordial")
		and bag.add(&"dernier_battement", false, &"coeur_parasitaire") and not bag.add(&"inconnue"),
		"REL-01 · un trophée vient seulement de son issue de boss")
	var values: Dictionary = bag.bonuses()
	t.check(is_equal_approx(values.get(&"boss_damage", 0.0), 0.25) and is_equal_approx(values.get(&"healing", 0.0), -0.20),
		"REL-01 · le Croc ancestral : +25 %% contre les boss, mais -20 %% de soins")


func _test_evolution(t: Node) -> void:
	var bag := OrganicaRelics.new()
	bag.add(&"fibre_musculaire")
	# Une seule rencontre ne peut donner qu'un quart du palier (600 -> 150).
	bag.record(&"degats_infliges", 5000, "salle_1")
	var capped: bool = bag.stage(&"fibre_musculaire") == OrganicaRelics.DORMANT \
		and int(bag.carried[&"fibre_musculaire"]["progress"]) == 150
	var evolved: Array[StringName] = []
	for room: int in range(2, 6):
		evolved.append_array(bag.record(&"degats_infliges", 200, "salle_%d" % room))
	t.check(capped and evolved.size() == 1 and bag.stage(&"fibre_musculaire") == OrganicaRelics.MUTATED,
		"REL-02 · la Fibre devient Mutée après 600 dégâts répartis sur plusieurs rencontres, pas sur une seule")
	t.check(bag.record(&"degats_encaisses", 500, "salle_9").is_empty() and bag.record(&"degats_infliges", 0, "salle_9").is_empty(),
		"REL-02 · une action qui ne la concerne pas ne la fait pas évoluer")
	for room: int in range(10, 40):
		bag.record(&"degats_infliges", 450, "salle_%d" % room)
	t.check(bag.stage(&"fibre_musculaire") == OrganicaRelics.TRANSCENDED
		and is_equal_approx(bag.bonuses()[&"power"], 0.12)
		and bag.record(&"degats_infliges", 450, "salle_99").is_empty(),
		"REL-02 · Transcendée à 1 800, puis plus d'évolution (dégâts +12 %%)")


func _test_caps(t: Node) -> void:
	var bag := OrganicaRelics.new()
	for id: StringName in [&"coeur_secondaire", &"cellule_mutante", &"essence_primordiale", &"glande_corrosive"]:
		bag.add(id, true)
	bag.carried[&"cellule_mutante"]["stage"] = OrganicaRelics.TRANSCENDED
	var values: Dictionary = bag.bonuses()
	# Cœur 15 % et Cellule 5 %, renforcés de 25 % = 25 %, puis la Glande retire 10 % (non renforcée).
	t.check(is_equal_approx(values[&"max_hp"], 0.15), "REL-02 · l'Essence renforce les avantages, pas les contreparties (PV %.2f)" % values[&"max_hp"])
	var strong := OrganicaRelics.new()
	for id: StringName in [&"fibre_musculaire", &"cellule_mutante", &"essence_primordiale"]:
		strong.add(id)
	strong.carried[&"fibre_musculaire"]["stage"] = OrganicaRelics.TRANSCENDED
	strong.carried[&"cellule_mutante"]["stage"] = OrganicaRelics.TRANSCENDED
	t.check(is_equal_approx(strong.bonuses()[&"power"], OrganicaRelics.CAPS[&"power"]),
		"REL-02 · plafond des dégâts respecté (+20 %%) même avec l'Essence")


func _test_last_stand(t: Node) -> void:
	var bag := OrganicaRelics.new()
	bag.add(&"dernier_battement", false, &"coeur_parasitaire")
	var first: bool = bag.try_last_stand()
	var second: bool = bag.try_last_stand()
	bag.enter_region()
	t.check(first and not second and bag.try_last_stand(), "REL-02 · le Dernier Battement sauve une fois par région")


func _test_journal_and_save(t: Node) -> void:
	var journal: Array = [&"coeur_secondaire"]
	var added: Array[StringName] = OrganicaRelics.discover(journal, [&"coeur_secondaire", &"fibre_musculaire", &"faux"])
	t.check(added.size() == 1 and journal.size() == 2, "REL-01 · le journal garde chaque découverte une seule fois")
	var bag := OrganicaRelics.new()
	bag.add(&"carapace_vivante")
	bag.record(&"degats_encaisses", 30, "salle_1")
	var copy := OrganicaRelics.from_dict(bag.to_dict())
	t.check(copy != null and copy.to_dict() == bag.to_dict(), "REL-01 · reliques relues à l'identique")
	var forged: Dictionary = bag.to_dict()
	forged["carried"][&"carapace_vivante"]["stage"] = OrganicaRelics.TRANSCENDED
	t.check(OrganicaRelics.from_dict(forged) == null and OrganicaRelics.from_dict({}) == null,
		"REL-01 · refus d'un stade que le progrès ne permet pas")
	# Nouvelle expédition : un sac neuf, le journal reste.
	t.check(OrganicaRelics.new().carried.is_empty() and journal.size() == 2,
		"REL-01 · nouvelle expédition : plus de reliques, journal conservé")
