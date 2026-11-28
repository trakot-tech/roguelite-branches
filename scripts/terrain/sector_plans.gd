class_name SectorPlans
extends RefCounted
## Plans des secteurs générés (J8). Un plan fixe la géographie reconnaissable (taille, entrée,
## sortie, repères à place fixe) ; la graine fait varier chemins, salles, détours et rencontres.
## Coordonnées : le sol de référence (rangée `ground_row`) est à y = 320, comme les secteurs J1–J7.

const PLANS: Dictionary = {
	# Route A — Escarpement : montée VERTICALE dans une paroi rocheuse (grottes, cheminées,
	# corniches, fenêtres sur le vide). Entrée en bas à gauche (depuis le refuge), sortie en haut à
	# droite (vers le carrefour). Repères fixes : pied de la paroi, grotte de la source, sommet.
	&"a1": {
		"id": &"a1", "sculpt": &"escarpement", "set": &"escarpement", "cols": 5, "rows": 6, "ground_row": 95,
		"entry_slot": Vector2i(0, 5), "exit_slot": Vector2i(4, 0),
		"moves": ["L", "R", "T"], "weights": {"L": 0.8, "R": 1.3, "T": 1.4},
		"pinned": {Vector2i(0, 5): &"a_pied", Vector2i(2, 3): &"a_source", Vector2i(4, 0): &"a_sommet"},
		"detours": 1, "loops": 2, "min_loops": 1,
		"spawns": {"grunts": 4, "lanceurs": 0, "trouvailles": 1, "sources": 1},
	},
	# Route B — Basses terres : traversée HORIZONTALE à ciel ouvert, ruines et ouvrages (puits,
	# arche, aqueduc, maison, tour de guet) ; tunnels sous le sol reliés par les puits.
	# Repères fixes : falaise d'entrée, aqueduc et sa fontaine (au milieu), tour de sortie.
	&"b1": {
		"id": &"b1", "sculpt": &"basses_terres", "set": &"basses_terres", "cols": 12, "rows": 1, "ground_row": 30,
		"entry_slot": Vector2i(0, 0), "exit_slot": Vector2i(11, 0),
		"moves": ["R"], "weights": {"R": 1.0},
		"pinned": {Vector2i(0, 0): &"b_entree", Vector2i(6, 0): &"b_aqueduc", Vector2i(11, 0): &"b_tour"},
		"detours": 0, "loops": 0, "min_loops": 1,
		"spawns": {"grunts": 1, "lanceurs": 2, "trouvailles": 1, "sources": 1},
	},
}
