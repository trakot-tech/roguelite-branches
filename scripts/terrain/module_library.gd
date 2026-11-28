class_name ModuleLibrary
extends RefCounted
## Modules de terrain CONÇUS À LA MAIN (J8), assemblés ensuite automatiquement.
## Un module est une grille ASCII de la taille d'une case de l'assembleur, avec des PRISES
## (sockets) normalisées sur ses bords : deux modules voisins se connectent si la prise est la même.
## Le bord d'un module (2 cellules d'épaisseur) est réécrit par l'assembleur : roche partout, sauf
## les fenêtres des prises réellement utilisées. L'intérieur est libre et doit relier les prises
## déclarées (vérifié par le validateur sur chaque assemblage).
##
## Légende :
##   #  roche            M  maçonnerie (construction)      ?  roche ou vide selon la graine
##   .  vide (paroi de grotte derrière)                    (espace) vide (ciel derrière)
##   =  planche traversable (racine, poutre, plancher) : doit être ANCRÉE à un mur ou un poteau
##   |  poteau / corde (habillage : vide pour la physique, justifie une planche)
##   m  pile / mur de maçonnerie à l'arrière-plan (habillage : vide pour la physique, porte un tablier)
## Règle de vue de côté : tout obstacle POSÉ sur un chemin au sol reste franchissable d'un saut ;
## ce qui est plus haut devient un passage (tablier, plancher, poutre) porté par un appui visible.
##   ^  ronces (sur le sol)     !  ronces ou non selon la graine
##   g  ennemi de base   l  lanceur   t  trouvaille   h  source de soin   (posés sur le sol dessous)
##   E  entrée de l'équipe     X  sortie du secteur (pieds de la porte sur le sol dessous)

## Prises horizontales : liste de fenêtres [première rangée vide, dernière rangée vide] ; le sol est la rangée suivante
## (une prise composée, ex. g30t = sol + tunnel, ouvre plusieurs fenêtres sur la même jointure).
## Prises verticales : liste de fenêtres [première colonne vide, dernière colonne vide].
const SOCKETS: Dictionary = {
	&"escarpement": {
		"size": Vector2i(20, 16),
		"h": {&"bas": [Vector2i(8, 13)], &"mi": [Vector2i(5, 10)], &"haut": [Vector2i(2, 7)]},
		"v": {&"wd": [Vector2i(3, 16)]},
		"open_top": false,
	},
	&"basses_terres": {
		"size": Vector2i(20, 44),
		"h": {&"g30": [Vector2i(0, 29)], &"g26": [Vector2i(0, 25)], &"g30t": [Vector2i(0, 29), Vector2i(35, 39)], &"g26t": [Vector2i(0, 25), Vector2i(35, 39)]},
		"v": {},
		"open_top": true,
	},
}

const MODULES_BASSES_TERRES: Array[Dictionary] = [
	# ===================== BASSES TERRES (route B, constructions, horizontale) =====================
	# Colonnes de 20 × 44 : ciel (0–29), sol (30 ou 26), terre, tunnel (35–39), terre.
	{"id": &"b_entree", "set": &"basses_terres", "sockets": {"R": [&"g30", &"g30t"]}, "tags": [&"landmark"], "rows": [
		"####                ", "###                 ", "###                 ", "##                  ",
		"##                  ", "##                  ", "#                   ", "#                   ",
		"#                   ", "#                   ", "#                   ", "#                   ",
		"#                   ", "#                   ", "#                   ", "#                   ",
		"#                   ", "#                   ", "#                   ", "#                   ",
		"#                   ", "#                   ", "#                   ", "#                   ",
		"#                   ", "#                   ", "#                   ", "##                  ",
		"##   E              ", "###                 ",
		"####################", "####################", "####################", "####################",
		"####################", "###########.........", "##########..........", "#########...........",
		"########............", "#######.............", "####################", "####################",
		"####################", "####################"]},
	# Plaine aux ronces : un mur effondré (maçonnerie) permet de passer au-dessus des ronces.
	{"id": &"b_plaine", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"hazard"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                t   ",
		"               MMM  ", "  g            MMM  ", "        MMMM   MMM  ", "        MMMM   MMM  ",
		"        MMMM   MMM  ", "    ^^^^MMMM^^^MMM  ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Puits : margelle maçonnée, poutres ancrées dans le conduit pour remonter du tunnel.
	{"id": &"b_puits", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"link"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "      |    |        ", "      |====|        ",
		"     MM    MM       ", "     MM    MM   g   ",
		"######.....#########", "######.....#########", "######==...#########", "######.....#########",
		"######...==#########", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Arche : grande arche maçonnée ; on monte par les gravats, un lanceur garde le sommet.
	{"id": &"b_arche", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"perch"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "         l          ",
		"   ==============   ", "   mmmmmmmmmmmmmm   ", "   mmm        mmm   ", "   mmm        mmm   ",
		"   mmm        mmm   ", "   ====       mmm   ", "   mmm        mmm   ", "   mmm        mmm   ",
		"   mmm        mmm   ", "   mmm        mmm   ", "   mmm        mmm   ", "   mmm  MMM   mmm   ",
		"   mmm  MMM   mmm   ", "   mmm  MMM   mmm   ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Butte : le sol remonte (prise basse à gauche, haute à droite), rochers et racines.
	{"id": &"b_butte", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g26", &"g26t"]}, "tags": [], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                 |  ", "                 |  ", "           #########", "           #########",
		"      ##############", "    g ##############",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Descente : le sol redescend (prise haute à gauche, basse à droite).
	{"id": &"b_descente", "set": &"basses_terres", "sockets": {"L": [&"g26", &"g26t"], "R": [&"g30", &"g30t"]}, "tags": [], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "     MM             ",
		"     MM             ", "     MM             ", "#########           ", "#########           ",
		"##############  g   ", "##############      ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Maison effondrée : murs de maçonnerie, planchers de bois ancrés, toit percé.
	{"id": &"b_maison", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"perch"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"       t            ", "    |========|      ", "    |        |      ", "    |        |      ",
		"    |   l    |      ", "    |========|      ", "    |        |      ", "   M|        |M     ",
		"   M|        |M     ", "  MM|        |MM    ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Fossé : creux aux ronces enjambé par un tronc couché (ancré aux deux berges).
	{"id": &"b_fosse", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"hazard"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"   ##==========##   ", "   ##          ##   ",
		"#####          #####", "######^^^^^^^^######", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Ravin : pont de corde au-dessus d'une faille qui plonge jusqu'au tunnel ; poutres ancrées dans
	# les parois pour remonter ; ronces possibles au fond.
	{"id": &"b_ravin", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"link"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "     |        |     ",
		"     |        |     ", "     |        |     ",
		"######========######", "######........######", "######........######", "######===..===######",
		"######........######", "....................", "....................", "........####........",
		"........####........", "..t..!!.####.!!.....", "####################", "####################",
		"####################", "####################"]},
	# Colline : butte en terrasses ; un lanceur tient le sommet.
	{"id": &"b_colline", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"perch"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "          l         ",
		"         ####       ", "         ####       ", "       ########     ", "       ########     ",
		"     ############   ", "     ############   ", "   ################ ", "   ################ ",
		"   ################ ", "   ################ ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Repère : aqueduc en ruine et sa fontaine (soin rare).
	{"id": &"b_aqueduc", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g30t"], "R": [&"g30", &"g30t"]}, "tags": [&"landmark"], "rows": [
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"                    ", "                    ", "                    ", "                    ",
		"====================", "mmmmmmmmmmmmmmmmmmmm", "  mmm    mmm    mmm ", "  mmm    mmm    mmm ",
		"  mmm    mmm    mmm ", "  mmm    mmm    mmm ", "  mmm    mmm====mmm ", "  mmm    mmm    mmm ",
		"  mmm    mmm    mmm ", "  mmm    mmm    mmm ", "  mmm h  mmm    mmm ", "  mmm    MMM    mmm ",
		"  mmm    MMM    mmm ", "  mmm    MMM    mmm ",
		"####################", "####################", "####################", "####################",
		"####################", "....................", "....................", "....................",
		"....................", "....................", "####################", "####################",
		"####################", "####################"]},
	# Repère : tour de guet en ruine, sortie en hauteur vers le carrefour (au nord-ouest).
	{"id": &"b_tour", "set": &"basses_terres", "sockets": {"L": [&"g30", &"g26", &"g30t", &"g26t"]}, "tags": [&"landmark"], "rows": [
		"                ####", "                ####", "                ####", "                ####",
		"                ####", "                ####", "                ####", "                ####",
		"          X     ####", "     |        |  ###", "     |========|  ###", "     |        |  ###",
		"     |        |  ###", "     |        |  ###", "     |========|  ###", "     |        |  ###",
		"     |        |  ###", "     |        |  ###", "     |        |  ###", "     |========|  ###",
		"     |        |  ###", "     |        |  ###", "     |        |  ###", "     |        |  ###",
		"     |========|  ###", "     |        |  ###", "     |        |  ###", "     |MMMMMMMM|  ###",
		"     |MMMMMMMM|  ###", "     |MMMMMMMM|  ###",
		"####################", "####################", "####################", "####################",
		"####################", "...............#####", "...............#####", "...............#####",
		"...............#####", "...............#####", "####################", "####################",
		"####################", "####################"]},
]


static func by_set(set_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in all_modules():
		if m["set"] == set_id:
			out.append(m)
	return out


static func by_id(id: StringName) -> Dictionary:
	for m: Dictionary in all_modules():
		if m["id"] == id:
			return m
	return {}


## Contrôle de forme (dimensions, caractères connus) : liste d'erreurs.
static func lint() -> Array[String]:
	var errors: Array[String] = []
	var known: String = "#Mm?. =|^!gltehEX"
	for m: Dictionary in all_modules():
		var size: Vector2i = SOCKETS[m["set"]]["size"]
		var rows: Array = m["rows"]
		if rows.size() != size.y:
			errors.append("%s : %d rangées au lieu de %d" % [m["id"], rows.size(), size.y])
		for i: int in rows.size():
			var r: String = rows[i]
			if r.length() != size.x:
				errors.append("%s : rangée %d de %d caractères au lieu de %d" % [m["id"], i, r.length(), size.x])
			for ch: String in r:
				if not known.contains(ch):
					errors.append("%s : caractère inconnu '%s' rangée %d" % [m["id"], ch, i])
		for side: String in m["sockets"]:
			var table: Dictionary = SOCKETS[m["set"]]["h" if side == "L" or side == "R" else "v"]
			for s: StringName in m["sockets"][side]:
				if not table.has(s):
					errors.append("%s : prise %s inconnue côté %s" % [m["id"], s, side])
	return errors


## Tous les modules, toutes régions (une région = un fichier de modules + une entrée de SOCKETS).
static func all_modules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(ModulesEscarpement.MODULES)
	out.append_array(MODULES_BASSES_TERRES)
	return out
