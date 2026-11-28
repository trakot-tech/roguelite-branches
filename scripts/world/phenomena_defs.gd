class_name PhenomenaDefs
extends RefCounted
## Dispositions du phénomène surnaturel « affleurement » (nom de travail [P], nature et origine
## volontairement NON définies — mystère [V]). Une même loi, réutilisable dans tout secteur :
## dans une zone, une EMPREINTE du lieu (contours qui n'appartiennent pas au présent) affleure par
## intermittence. Pendant un affleurement :
## - les structures de l'empreinte deviennent tangibles (plateformes traversables par-dessous) ;
## - certaines structures du présent, dans la zone, perdent leur consistance (on passe au travers).
## Entre deux affleurements, l'empreinte reste visible en contours pâles, intangible.
## Garanties vérifiées par RunGraph.validate_phenomenon : dans CHAQUE état, toute sortie obligatoire
## reste atteignable sans ronces ; un héros surpris par un changement d'état ne tombe jamais dans
## un danger et peut toujours rejoindre la sortie ; la « trace » (récompense) n'est accessible
## que pendant un affleurement.
##
## Clés : sector, zone (Rect2), ghosts (plateformes de l'empreinte), fading (plateformes du
## présent qui s'effacent : rectangles IDENTIQUES à ceux du secteur), trace (Vector2 ou null).

const LAYOUTS: Dictionary = {
	# Route A (escarpement) : le palier haut du centre s'efface, l'empreinte offre deux autres
	# appuis vers la sortie et un escalier vers une trace au-dessus de l'alcôve.
	# Revue J6 : aucune plateforme effacée ne porte d'ennemi ni de trouvaille ; chaque structure de
	# l'empreinte est nettement décalée (≥ 16 px en hauteur ou à part) des plateformes effacées.
	&"a1_intro": {
		"sector": &"a1", "zone": Rect2(90, -140, 720, 430),
		"ghosts": [Rect2(330, 64, 110, 8), Rect2(450, 4, 100, 8), Rect2(600, 64, 100, 8), Rect2(130, -16, 90, 8), Rect2(250, -70, 80, 8)],
		"fading": [Rect2(300, 40, 140, 8), Rect2(460, 40, 120, 8)],
		"trace": Vector2(290, -70),
	},
	&"a1_alt": {
		"sector": &"a1", "zone": Rect2(90, -180, 790, 470),
		"ghosts": [Rect2(330, 64, 110, 8), Rect2(450, 4, 100, 8), Rect2(760, -70, 90, 8), Rect2(660, -124, 90, 8)],
		"fading": [Rect2(300, 40, 140, 8), Rect2(110, 152, 120, 8)],
		"trace": Vector2(705, -124),
	},
	# Route B (basses terres) : le chemin haut se rompt au milieu, mais une passerelle de
	# l'empreinte enjambe les ronces au ras du sol ; trace en hauteur, sous le feu du lanceur.
	&"b1_intro": {
		"sector": &"b1", "zone": Rect2(660, 110, 640, 220),
		"ghosts": [Rect2(744, 292, 172, 8), Rect2(1000, 206, 90, 8), Rect2(1110, 152, 80, 8)],
		"fading": [Rect2(700, 262, 230, 8)],
		"trace": Vector2(1150, 152),
	},
	&"b1_alt": {
		"sector": &"b1", "zone": Rect2(280, 110, 1060, 220),
		"ghosts": [Rect2(346, 292, 148, 8), Rect2(1146, 292, 148, 8), Rect2(720, 206, 80, 8), Rect2(760, 150, 80, 8)],
		"fading": [Rect2(300, 262, 210, 8), Rect2(1100, 262, 210, 8)],
		"trace": Vector2(800, 150),
	},
}


## Introduction : la même manifestation logique sur le premier secteur de CHAQUE route.
static func intro_plan() -> Dictionary:
	return {&"a1": &"a1_intro", &"b1": &"b1_intro"}


## Secteurs où un cycle ordinaire peut survenir (le carrefour et le repaire en sont exclus en V1 :
## ne pas perturber la bataille et les chefs avant validation humaine [P]).
static func cycle_sectors() -> Array[StringName]:
	return [&"a1", &"b1"]


static func cycle_layouts(sector: StringName) -> Array:
	var out: Array = []
	for id: StringName in LAYOUTS:
		if LAYOUTS[id]["sector"] == sector:
			out.append(id)
	return out


static func has_layout(id: StringName) -> bool:
	return LAYOUTS.has(id)
