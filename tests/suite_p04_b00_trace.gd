extends RefCounted
## P04 · B00 : trace de référence du combat AVANT tout changement (recette B00-01).
## Même terrain, même mannequin, mêmes appuis pour les trois héros, au rythme réel du moteur (60 images/s).
## Chaque appui part dès que le héros est libre (tests/p04_combat_driver.gd). Chaque séquence imprime une ligne « B00TRACE {json} » : image de chaque appui, image de chaque touche
## reçue par le mannequin (dégâts, attaque, étiquette) et changements d'état du héros.
## Ce test ne change rien au jeu : il sert de point de comparaison pour B01/B02.

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
## C = appui court attaque, T = appui court lourde, H = lourde maintenue (charge), _ = pause longue.
const SEQUENCES: Array[String] = ["C", "CC", "CCC", "CCCC", "T", "H", "CTC", "CTT", "CCCT", "C_C"]
const DRIVER := preload("res://tests/p04_combat_driver.gd")


func run(t: Node) -> void:
	for data: HeroData in HEROES:
		for sequence: String in SEQUENCES:
			await _trace(t, data, sequence)


func _trace(t: Node, data: HeroData, sequence: String) -> void:
	var trace: Dictionary = await DRIVER.play(t, data, sequence)
	var hits: Array = trace["hits"]
	var damage: int = 0
	for hit: Array in hits:
		damage += int(hit[1])
	trace["hero"] = String(data.hero_id)
	trace["seq"] = sequence
	trace["damage"] = damage
	print("B00TRACE ", JSON.stringify(trace))
	# Depuis CB17-02, T bref seul est une charge annulée en production.
	# La trace doit enregistrer zéro contact pour ce cas, et des contacts sinon.
	var cancelled: bool = data.hero_id == &"mage" and sequence == "T" and not MageKit.pilot_p04
	t.check(hits.is_empty() if cancelled else not hits.is_empty(),
		"B00-01 · trace %s %s : %s (%d touches, %d dégâts)"
		% [data.hero_id, sequence, "annulation attendue" if cancelled else "contact attendu", hits.size(), damage])
