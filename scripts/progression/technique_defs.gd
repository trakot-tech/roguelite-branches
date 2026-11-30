class_name TechniqueDefs
extends RefCounted
## Catalogue PROVISOIRE des techniques (J5-b) : variantes de la capacité de zone d'un héros.
## Système distinct des reliques. Débloquées de façon PERMANENTE dans le catalogue (possibilités,
## pas puissance brute) ; équipées seulement pour une expédition ; le kit de départ reste standard.

const AMBER: StringName = &"onde_de_conduite"

const ALL: Dictionary = {
	&"taillade_montante": {"name": "Taillade montante", "hero": &"sabreur", "unlock": &"puits",
		"desc": "Zone verticale : frappe au-dessus de soi et projette les ennemis vers le haut."},
	&"prison_givre": {"name": "Prison de givre", "hero": &"mage", "unlock": &"cretes",
		"desc": "La zone gèle au lieu d'exploser : 8 dégâts au lieu de 20, ennemis ralentis 3 s (chefs : 1,2 s, ralenti atténué) ; pose la marque."},
	AMBER: {"name": "Onde de conduite", "hero": &"mage", "unlock": &"",
		"desc": "La zone porte plus loin et frappe moins fort."},
}

const ORDER: Array[StringName] = [&"taillade_montante", &"prison_givre", AMBER]


static func display_name(id: StringName) -> String:
	return ALL.get(id, {}).get("name", String(id))


## Technique débloquée par la première défaite d'un chef donné [P].
static func unlocked_by_chief(faction: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in ORDER:
		if faction != &"" and ALL[id]["unlock"] == faction:
			out.append(id)
	return out
