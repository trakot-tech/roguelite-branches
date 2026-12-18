class_name ClanMember
extends RefCounted
## L'identité ne contient aucune donnée de jeu. La graine sert aussi d'identifiant au sein du clan.

const CLANS := [&"sabreur", &"mage"]
const SEED_MAX: int = 0x7fffffffffffffff
const NAMES := {
	&"sabreur": ["Arlo", "Brel", "Cerdan", "Déran", "Évran", "Férin", "Garlan", "Horel",
		"Istan", "Jorven", "Kervan", "Lorn", "Marcen", "Nerval", "Orvel", "Prévian",
		"Rivel", "Sarn", "Tervan", "Varlan", "Alvène", "Bréline", "Célune", "Dovelle",
		"Érande", "Féliane", "Garnelle", "Hermine", "Istrée", "Jovelle", "Kérane", "Lérine",
		"Mavelle", "Norsine", "Oranne", "Prélie", "Rivane", "Solène", "Tessane", "Vérane"],
	&"mage": ["Aubin", "Bélor", "Céril", "Doréan", "Éloas", "Faron", "Gélian", "Héviol",
		"Iolan", "Jélor", "Kélian", "Léovan", "Mérian", "Néol", "Orsil", "Pélian",
		"Rhéol", "Sélior", "Téolan", "Véren", "Aulise", "Béoline", "Cérine", "Déliane",
		"Élune", "Faélie", "Galise", "Héline", "Iolane", "Jélise", "Kaélie", "Lunelle",
		"Méolie", "Nélise", "Orelle", "Pélune", "Réolie", "Sylise", "Téline", "Véolie"],
	# V3 : prénoms de la Faucheuse (cahier V3 §2), un seul personnage dont le prénom change d'une expédition à l'autre.
	&"faucheuse": ["Nérya", "Mélyra", "Néphra", "Kaëlys", "Veyra", "Elyss", "Azélia", "Morya", "Nyx", "Lyssandra",
		"Naëlia", "Sélène", "Élyra", "Néméria", "Syrella", "Vespera", "Noctéa", "Maëlys", "Zéphyria", "Isyra", "Névélia"],
}
const TRAITS := [
	["le Têtu", "la Têtue"], ["le Prudent", "la Prudente"], ["le Discret", "la Discrète"],
	["le Patient", "la Patiente"], ["le Vif", "la Vive"], ["le Rêveur", "la Rêveuse"],
	["le Bavard", "la Bavarde"], ["le Distrait", "la Distraite"], ["le Calme", "la Calme"],
	["le Rieur", "la Rieuse"], ["le Curieux", "la Curieuse"], ["le Songeur", "la Songeuse"],
]


static func generate(clan: StringName, seed_value: int) -> Dictionary:
	if not NAMES.has(clan) or seed_value < 0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var index: int = rng.randi_range(0, NAMES[clan].size() - 1)
	return {"clan": clan, "seed": seed_value, "name": NAMES[clan][index],
		"trait": TRAITS[rng.randi_range(0, TRAITS.size() - 1)][int(index >= 20 or clan == &"faucheuse")],
		"skin": rng.randi_range(0, 3), "hair": rng.randi_range(0, 3),
		"cloth": rng.randi_range(0, 3), "accent": rng.randi_range(0, 3)}


## Le réseau et les sauvegardes transportent la graine, sans accepter de texte libre.
static func read(clan: StringName, seed_value: Variant) -> Dictionary:
	if seed_value is int:
		return generate(clan, seed_value)
	return {}


static func fresh(clan: StringName) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return generate(clan, ((int(rng.randi()) << 32) | rng.randi()) & SEED_MAX)


static func successor(member: Dictionary) -> Dictionary:
	var seed_value: int = member["seed"]
	var next := generate(member["clan"], 0 if seed_value == SEED_MAX else seed_value + 1)
	# Évite deux noms identiques à la suite tout en conservant une chaîne de graines reproductible.
	while next["name"] == member["name"]:
		seed_value = next["seed"]
		next = generate(member["clan"], 0 if seed_value == SEED_MAX else seed_value + 1)
	return next


## Nom affiché : le prénom seul (les titres « le Bavard », « la Rieuse »… ne s'affichent plus : demande du joueur, 18/12).
## Le titre reste dans la fiche (accords grammaticaux, sauvegardes).
static func label(member: Dictionary) -> String:
	return String(member["name"]) if not member.is_empty() else ""


static func clan_label(clan: StringName) -> String:
	if clan == &"faucheuse":
		return "la Faucheuse"
	return "clan des Sabreurs" if clan == &"sabreur" else "clan des Mages"
