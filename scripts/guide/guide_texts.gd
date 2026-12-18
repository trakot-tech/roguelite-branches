class_name GuideTexts
extends RefCounted
## Textes du début guidé (docs/narration/DEBUT_GUIDE.md), lus dans data/narration/guide.json (clés de traduction
## stables : le fichier peut être réécrit sans toucher au code). Jetons {move}, {down}, {jump}, {attack}, {zone},
## {dodge}, {interact}, {pause} remplacés à l'affichage (InputHints.fill, appareil courant).
## Variantes « _j8 » [D] : refuge creusé (J8) sans planche traversable (règle [V] du 29/11, aucune plateforme
## flottante) : on monte sur un GRADIN rattaché au sol et on en redescend par un pas dans le vide.
## Variantes « .coop » : deux joueurs (pluriel). Format : bulles 1 à 2 lignes, boîtes 3 lignes × 60 caractères.

const PATH: String = "res://data/narration/guide.json"
## Clés lues par le code (toutes doivent exister dans le fichier ; vérifié par tests/suite_debut_guide.gd).
const KEYS: Array[String] = [
	"guide.carton.1", "guide.carton.2", "guide.carton.3", "guide.carton.passer",
	"guide.carton.2.biomes", "guide.carton.3.biomes",
	"guide.invite.bouger", "guide.invite.sauter", "guide.invite.descendre", "guide.invite.descendre_j8",
	"guide.invite.parler", "guide.invite.attaquer", "guide.invite.attaquer.mage", "guide.invite.zone",
	"guide.invite.esquiver", "guide.invite.vasque.plein", "guide.invite.relever",
	"guide.bulle.bouger", "guide.bulle.bouger.coop", "guide.bulle.sauter", "guide.bulle.sauter_j8",
	"guide.bulle.descendre", "guide.bulle.descendre_j8", "guide.bulle.attaquer", "guide.bulle.zone",
	"guide.bulle.esquiver", "guide.bulle.esquiver.rate", "guide.bulle.esquiver.assez", "guide.bulle.vasque",
	"guide.bulle.depart", "guide.bulle.depart.coop",
	"guide.bulle.depart.bourg", "guide.bulle.depart.bourg.coop", "guide.bulle.sauter_bourg", "guide.bulle.descendre_bourg",
	"guide.invite.descendre_bourg",
]

static var _texts: Dictionary = {}
static var _vernelle: Array[String] = []
static var _loaded: bool = false


static func _load() -> void:
	_loaded = true
	_texts = {}
	_vernelle = []
	var data: Variant = null
	var res := load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if res != null:
		data = res.data
	else:
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary) or not ((data as Dictionary).get("textes") is Dictionary):
		push_error("Début guidé : textes illisibles (%s)" % PATH)
		return
	for k: Variant in (data["textes"] as Dictionary):
		_texts[String(k)] = String(data["textes"][k])
	for b: Variant in (data as Dictionary).get("vernelle_parler", []):
		_vernelle.append(String(b))


## Toutes les clés présentes dans le fichier -> texte.
static func all() -> Dictionary:
	if not _loaded:
		_load()
	return _texts


static func has(key: String) -> bool:
	return all().has(key)


static func text(key: String) -> String:
	return String(all().get(key, key))


## Dialogue de Vernelle pendant le guide (E4), suivi de la mention de la vasque (E8).
static func vernelle_parler() -> Array[String]:
	all()
	return _vernelle.duplicate()


## Texte affiché : jetons remplacés par les commandes de l'appareil courant.
static func shown(key: String) -> String:
	return InputHints.fill(text(key))
