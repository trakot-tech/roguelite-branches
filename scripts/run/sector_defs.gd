class_name SectorDefs
extends RefCounted
## Données des secteurs (placeholders, noms de travail non validés [O]).
## Coordonnées : sol de base à y = 320 ; « height » > 360 = secteur vertical (le haut est en y négatif).
## Contraintes de conception vérifiées par RunGraph.validate() : toute plateforme et toute sortie
## atteignables par des sauts simples (montée ≤ 60 px, écart ≤ 80 px), chemin sûr sans ronces
## vers chaque sortie obligatoire, routes A et B qui convergent avant le repaire.
##
## Clés : title, kind (hub/route/convergence/lair/test), route ("A"/"B"/""), width, height,
## world (position sur la carte du monde, pour la géographie et les futurs événements),
## variant (identifiant de variante de secteur, pour les futures mutations de chemins),
## entries {nom: position}, gates [{id, rect, to, entry, label, requires_clear}],
## solid, platforms, hazards, dummies, grunts, lanceurs, trouvailles, boss, tint.

const GEOLIER_TEST: StringName = &"geolier_test"

const SECTORS: Dictionary = {
	# --- Expédition -----------------------------------------------------------
	&"refuge": {
		"title": "Refuge",
		"kind": "hub", "route": "", "width": 960.0, "height": 360.0,
		"world": Vector2i(0, 0), "variant": &"base", "tint": Color(0.2, 0.17, 0.2),
		"entries": {"home": Vector2(480, 320)},
		# Deux vraies sorties physiques : A en hauteur à gauche (on grimpe), B au sol à droite.
		"gates": [
			{"id": &"exit_a", "rect": Rect2(30, 92, 40, 60), "to": &"a1", "entry": "from_refuge", "label": "A : Escarpement ↑", "requires_clear": false},
			{"id": &"exit_b", "rect": Rect2(905, 260, 40, 60), "to": &"b1", "entry": "from_refuge", "label": "B : Basses terres →", "requires_clear": false},
		],
		"solid": [Rect2(0, 320, 960, 40)],
		"platforms": [Rect2(300, 264, 100, 8), Rect2(180, 208, 100, 8), Rect2(20, 152, 150, 8)],
		"hazards": [], "dummies": [], "grunts": [], "lanceurs": [], "trouvailles": [], "boss": null,
	},
	&"a1": {
		"title": "Route A — Escarpement",
		"kind": "route", "route": "A", "width": 900.0, "height": 720.0,
		"world": Vector2i(-1, -1), "variant": &"base", "tint": Color(0.14, 0.2, 0.22),
		# J8 : géométrie GÉNÉRÉE (plan a1) quand l arène active les routes générées ; ci-dessous, le secteur J7
		# écrit à la main reste le REPLI (et la géométrie des tests historiques).
		"generated": &"a1",
		"entries": {"from_refuge": Vector2(60, 320)},
		"gates": [{"id": &"a1_exit", "rect": Rect2(840, -76, 40, 60), "to": &"carrefour", "entry": "from_a", "label": "→ Carrefour", "requires_clear": false}],
		"solid": [Rect2(0, 320, 900, 40)],
		# Montée verticale à plusieurs chemins (gauche / droite) ; alcôve secrète en haut à gauche.
		# Plateformes qui se chevauchent (saut vertical à travers) : voie gauche L1→L4, voie droite
		# R1→R4, passerelle centrale M3 entre les deux, alcôve secrète A5 au-dessus de la voie gauche.
		"platforms": [
			Rect2(100, 264, 140, 8), Rect2(440, 264, 140, 8),
			Rect2(200, 208, 120, 8), Rect2(540, 208, 140, 8),
			Rect2(110, 152, 120, 8), Rect2(300, 152, 120, 8), Rect2(650, 152, 120, 8),
			Rect2(200, 96, 120, 8), Rect2(560, 96, 120, 8),
			Rect2(110, 40, 110, 8), Rect2(300, 40, 140, 8), Rect2(460, 40, 120, 8),
			Rect2(560, -16, 340, 8),
		],
		"hazards": [], "dummies": [],
		"grunts": [Vector2(500, 320), Vector2(610, 208), Vector2(360, 152), Vector2(260, 96)],
		"lanceurs": [], "trouvailles": [Vector2(160, 40)], "boss": null,
		# J7 : source de soin rare (une par itinéraire), sur le palier bas droit.
		"sources": [Vector2(510, 264)],
	},
	&"b1": {
		"title": "Route B — Basses terres",
		"kind": "route", "route": "B", "width": 1600.0, "height": 360.0,
		"world": Vector2i(1, 0), "variant": &"base", "tint": Color(0.22, 0.19, 0.13),
		"generated": &"b1",
		"entries": {"from_refuge": Vector2(60, 320)},
		# Sortie en hauteur au bout de la route : le carrefour est au nord-ouest.
		"gates": [{"id": &"b1_exit", "rect": Rect2(1550, 148, 40, 60), "to": &"carrefour", "entry": "from_b", "label": "↑ Carrefour", "requires_clear": false}],
		"solid": [Rect2(0, 320, 1600, 40)],
		# Deux manières de traverser : en bas (rapide, à travers les ronces) ou par le chemin haut
		# (sûr vis-à-vis des ronces, mais exposé aux lanceurs) ; prise de 60 px avant chaque ronce.
		# Trouvaille sur un perchoir SOUS LE FEU du premier lanceur (opportunité risquée).
		"platforms": [
			Rect2(300, 262, 210, 8), Rect2(700, 262, 230, 8), Rect2(1100, 262, 210, 8),
			Rect2(840, 206, 90, 8),
			Rect2(560, 262, 70, 8), Rect2(1360, 262, 70, 8),
			Rect2(1460, 264, 100, 8), Rect2(1500, 208, 100, 8),
		],
		"hazards": [Rect2(360, 308, 120, 12), Rect2(760, 308, 140, 12), Rect2(1160, 308, 120, 12)],
		"dummies": [], "grunts": [Vector2(1420, 320)],
		"lanceurs": [Vector2(595, 262), Vector2(1395, 262)],
		"trouvailles": [Vector2(885, 206)], "boss": null,
		# J7 : source de soin rare (une par itinéraire), au sol entre deux massifs de ronces.
		"sources": [Vector2(1030, 320)],
	},
	&"carrefour": {
		"title": "Carrefour (convergence)",
		"kind": "convergence", "route": "", "width": 1100.0, "height": 720.0,
		"world": Vector2i(0, -1), "variant": &"base", "tint": Color(0.18, 0.18, 0.24),
		# Deux accès opposés : A arrive en hauteur à l'ouest (point d'observation : la bataille au sol
		# est dans le champ de la caméra dès l'arrivée, J4), B au sol à l'est.
		# Le repaire est au nord : on y monte par la structure centrale.
		"entries": {"from_a": Vector2(170, 208), "from_b": Vector2(1040, 320)},
		"gates": [{"id": &"to_lair", "rect": Rect2(530, -20, 40, 60), "to": &"repaire", "entry": "from_carrefour", "label": "", "requires_clear": false}],
		"solid": [Rect2(0, 320, 1100, 40)],
		"platforms": [
			Rect2(0, 96, 220, 8), Rect2(240, 152, 120, 8), Rect2(120, 208, 120, 8), Rect2(260, 264, 120, 8),
			Rect2(480, 264, 120, 8), Rect2(540, 208, 120, 8), Rect2(480, 152, 120, 8), Rect2(540, 96, 120, 8), Rect2(480, 40, 140, 8),
			Rect2(820, 264, 140, 8),
		],
		"hazards": [], "dummies": [],
		# Conflit des deux communautés (J4) : la bataille autonome remplace la rencontre placeholder.
		"conflict": true,
		"grunts": [],
		"lanceurs": [], "trouvailles": [], "boss": null,
	},
	&"repaire": {
		"title": "Repaire (site fixe)",
		"kind": "lair", "route": "", "width": 640.0, "height": 360.0,
		"world": Vector2i(0, -2), "variant": &"base", "tint": Color(0.2, 0.13, 0.2),
		"entries": {"from_carrefour": Vector2(60, 320)},
		# Retour provisoire : ne s'ouvre qu'après la victoire (fin du contenu actuel, pas une run réussie).
		"gates": [{"id": &"lair_return", "rect": Rect2(590, 260, 40, 60), "to": &"refuge", "entry": "home", "label": "Refuge (retour provisoire)", "requires_clear": true}],
		"solid": [Rect2(0, 320, 640, 40)],
		# J5-a : plateforme haute centrale atteignable au saut par les deux héros (48 px au-dessus
		# des latérales, écarts de 40 px) ; deux piliers FRAGILES sautables (48 px) qui couvrent des
		# attaques horizontales jusqu'à ce qu'un impact de force 3 les brise ; une caisse de résistance 1
		# (les zones des héros la brisent aussi). Même lieu pour les deux chefs.
		"platforms": [Rect2(70, 262, 90, 8), Rect2(480, 262, 90, 8), Rect2(200, 214, 240, 8)],
		"fragile": [{"rect": Rect2(214, 272, 14, 48), "res": 3}, {"rect": Rect2(412, 272, 14, 48), "res": 3}, {"rect": Rect2(312, 302, 16, 18), "res": 1}],
		"hazards": [], "dummies": [], "grunts": [], "lanceurs": [], "trouvailles": [],
		"boss": Vector2(470, 320), "tier_boss": true,
	},
	# La géométrie est chargée depuis SiteDug dans TestArena.
	&"geolier_test": {
		"title": "Test : Geôlier des Puits",
		"kind": "test", "route": "",
		"entries": {"home": Vector2(60, 264)}, "gates": [],
		"solid": [], "platforms": [],
	},
	# J5-a : rencontres de TEST des deux chefs (même géométrie que le repaire, chef imposé).
	&"chef_puits": {
		"title": "Test : chef du Puits",
		"kind": "test", "route": "", "width": 640.0, "height": 360.0,
		"world": Vector2i(9, 9), "variant": &"base", "tint": Color(0.2, 0.13, 0.2),
		"entries": {"home": Vector2(60, 320)}, "gates": [],
		"solid": [Rect2(0, 320, 640, 40)],
		"platforms": [Rect2(70, 262, 90, 8), Rect2(480, 262, 90, 8), Rect2(200, 214, 240, 8)],
		"fragile": [{"rect": Rect2(214, 272, 14, 48), "res": 3}, {"rect": Rect2(412, 272, 14, 48), "res": 3}, {"rect": Rect2(312, 302, 16, 18), "res": 1}],
		"hazards": [], "dummies": [], "grunts": [], "lanceurs": [], "trouvailles": [],
		"boss": Vector2(470, 320), "tier_boss": true, "chief": &"puits",
	},
	&"chef_cretes": {
		"title": "Test : chef des Crêtes",
		"kind": "test", "route": "", "width": 640.0, "height": 360.0,
		"world": Vector2i(9, 9), "variant": &"base", "tint": Color(0.2, 0.13, 0.2),
		"entries": {"home": Vector2(60, 320)}, "gates": [],
		"solid": [Rect2(0, 320, 640, 40)],
		"platforms": [Rect2(70, 262, 90, 8), Rect2(480, 262, 90, 8), Rect2(200, 214, 240, 8)],
		"fragile": [{"rect": Rect2(214, 272, 14, 48), "res": 3}, {"rect": Rect2(412, 272, 14, 48), "res": 3}, {"rect": Rect2(312, 302, 16, 18), "res": 1}],
		"hazards": [], "dummies": [], "grunts": [], "lanceurs": [], "trouvailles": [],
		"boss": Vector2(470, 320), "tier_boss": true, "chief": &"cretes",
	},
	# --- Rencontres de test (touches 1/2/3) -------------------------------------
	&"training": {
		"title": "Mannequins",
		"kind": "test", "route": "", "width": 1280.0, "height": 360.0,
		"world": Vector2i(9, 9), "variant": &"base", "tint": Color(0.15, 0.16, 0.24),
		"entries": {"home": Vector2(120, 320)}, "gates": [],
		"solid": [Rect2(0, 320, 1280, 40), Rect2(1060, 280, 220, 40)],
		"platforms": [Rect2(200, 268, 96, 8), Rect2(360, 218, 96, 8), Rect2(560, 262, 120, 8), Rect2(740, 204, 80, 8), Rect2(900, 264, 120, 8)],
		"hazards": [], "dummies": [Vector2(330, 320), Vector2(620, 262), Vector2(980, 320)],
		"grunts": [], "lanceurs": [], "trouvailles": [], "boss": null,
	},
	&"grunts": {
		"title": "Ennemis",
		"kind": "test", "route": "", "width": 1280.0, "height": 360.0,
		"world": Vector2i(9, 9), "variant": &"base", "tint": Color(0.15, 0.16, 0.24),
		"entries": {"home": Vector2(80, 320)}, "gates": [],
		"solid": [Rect2(0, 320, 1280, 40)],
		"platforms": [Rect2(260, 264, 96, 8), Rect2(560, 262, 120, 8), Rect2(900, 264, 120, 8)],
		"hazards": [], "dummies": [],
		"grunts": [Vector2(420, 320), Vector2(700, 320), Vector2(1000, 320), Vector2(1100, 320)],
		"lanceurs": [], "trouvailles": [], "boss": null,
	},
	&"boss": {
		"title": "Boss provisoire",
		"kind": "test", "route": "", "width": 640.0, "height": 360.0,
		"world": Vector2i(9, 9), "variant": &"base", "tint": Color(0.15, 0.16, 0.24),
		"entries": {"home": Vector2(120, 320)}, "gates": [],
		"solid": [Rect2(0, 320, 640, 40)],
		"platforms": [Rect2(70, 262, 90, 8), Rect2(480, 262, 90, 8)],
		"hazards": [], "dummies": [], "grunts": [], "lanceurs": [], "trouvailles": [],
		"boss": Vector2(470, 320),
	},
}

## Secteur de départ de toute expédition.
const START: StringName = &"refuge"
## Secteur obligatoire où se rejoignent les routes (futur conflit, J4).
const CONVERGENCE: StringName = &"carrefour"
## Site fixe du boss de palier.
const LAIR: StringName = &"repaire"


## Point d'entrée par défaut d'un secteur (premier déclaré).
static func default_entry(id: StringName) -> String:
	var entries: Dictionary = SECTORS[id]["entries"]
	return entries.keys()[0]


static func is_run_sector(id: StringName) -> bool:
	# Les salles d'essai du plan n'appartiennent pas encore aux expéditions sauvegardées.
	return SECTORS.has(id) and SECTORS[id]["kind"] != "test"
