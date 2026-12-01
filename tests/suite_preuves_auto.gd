extends RefCounted
## Preuves automatiques à la place des tests humains : enchaîne le mappage de la manette PS5, vérifie que le pilote web du
## Mage est inactif par défaut, que la fumée de l'export est un script valide, et que les rapports de parité compilent.

var t: Node


func run(runner: Node) -> void:
	t = runner
	var mappage: GDScript = load("res://tests/suite_manette_ps_mappage.gd")
	if mappage == null or not mappage.can_instantiate():
		t.check(false, "Suite manette PS5 (mappage) chargée (erreur de compilation)")
	else:
		await mappage.new().run(t)
	# Le héros d'URL n'a aucun effet hors navigateur ou sans mode de parcours.
	var forced0: String = ParcoursWeb.force_mode
	ParcoursWeb.force_mode = ""
	t.check(ParcoursWeb.hero_override() == &"", "Parcours web : aucun héros imposé par défaut (hors navigateur)")
	ParcoursWeb.force_mode = "autopilote"
	t.check(ParcoursWeb.hero_override() == &"", "Parcours web : hors navigateur, l'URL ne choisit jamais le héros")
	ParcoursWeb.force_mode = forced0
	# La fumée de l'export compile et ne fait rien tant qu'elle n'est pas demandée par le menu.
	var fumee: GDScript = load("res://scripts/ai/fumee_export.gd")
	t.check(fumee != null and fumee.can_instantiate(), "Fumée de l'export : script valide")
	# Les rapports de la CI (parité, équilibre) compilent.
	for path: String in ["res://tests/equilibre_report.gd", "res://tests/chief_report.gd"]:
		var s: GDScript = load(path)
		t.check(s != null and s.can_instantiate(), "Rapport %s : script valide" % path)
