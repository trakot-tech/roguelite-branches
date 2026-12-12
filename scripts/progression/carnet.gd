class_name Carnet
extends RefCounted
## P04 · G07, lot 1 (essai TestArena.p04_landmarks, coupé par défaut) : carnet personnel des repères.
## Ce que CE joueur a vu, rangé dans son profil : jamais l'état du monde de l'hôte, jamais partagé
## avec l'autre joueur. Une entrée ne recule jamais (inconnu -> observé -> hypothèse -> confirmé).
## Données : production02/donnees/codex.json et points_interet.json (dossier P04).
## [D] 11/12 (périmètre proposé par GPT de Bobby, repris par Claude) : seuls les repères posés sur un
## objet qui existe déjà dans le jeu entrent au lot 1 ; les autres attendent leurs objets.

const STATES: Array[StringName] = [&"unknown", &"observed", &"hypothesis", &"confirmed"]
const UNKNOWN: StringName = &"unknown"
const OBSERVED: StringName = &"observed"
## Repères du lot 1 : id du point d'intérêt -> titre, région, objet du jeu qui le porte.
const LANDMARKS: Dictionary = {
	&"rb2_poi_07": {"title": "Poulie du col", "region": &"biome_cretes", "anchor": &"poulie"},
	&"rb2_poi_11": {"title": "Vasque couverte", "region": &"biome_foret", "anchor": &"source"},
}
## Invite du premier repère (tutoriel.json, rb2_tut_1) : une fois par profil, touche de l'appareil courant.
const HINT_FIRST_POI: String = "rb2_tut_1"
const HINT_FIRST_POI_TEXT: String = "Observer le repère avec {interact}."


static func state(book: Dictionary, poi: StringName) -> StringName:
	var value: Variant = book.get(String(poi), UNKNOWN)
	return StringName(str(value)) if STATES.has(StringName(str(value))) else UNKNOWN


## Note le repère comme observé. Vrai si le carnet a changé (jamais de recul, rien pour un repère inconnu).
static func observe(book: Dictionary, poi: StringName) -> bool:
	if not LANDMARKS.has(poi):
		return false
	if STATES.find(state(book, poi)) >= STATES.find(OBSERVED):
		return false
	book[String(poi)] = String(OBSERVED)
	return true


const STATE_WORDS: Dictionary = {&"observed": "observé", &"hypothesis": "hypothèse", &"confirmed": "confirmé"}


## Texte de la page « Carnet » : seulement ce que CE joueur a vu (rien d'inconnu n'est montré, pas de spoiler).
static func page(book: Dictionary) -> String:
	var lines: Array[String] = []
	for poi: StringName in LANDMARKS:
		var s: StringName = state(book, poi)
		if s != UNKNOWN:
			lines.append("• %s : %s" % [title(poi), STATE_WORDS.get(s, String(s))])
	if lines.is_empty():
		lines.append("Aucun repère observé pour l'instant.")
	lines.append("")
	lines.append("Ce carnet est à toi : l'autre joueur a le sien.")
	return "\n".join(lines)


static func title(poi: StringName) -> String:
	return String(LANDMARKS.get(poi, {}).get("title", ""))


## Lecture défensive d'un carnet sauvegardé : repères connus et états valides seulement.
static func sanitize(raw: Variant) -> Dictionary:
	var book: Dictionary = {}
	if not raw is Dictionary:
		return book
	for key: Variant in raw:
		if not key is String or not LANDMARKS.has(StringName(key)):
			continue
		var value := StringName(str(raw[key]))
		if STATES.has(value) and value != UNKNOWN:
			book[key] = String(value)
	return book
