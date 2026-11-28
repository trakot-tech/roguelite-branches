class_name SculptEscarpement
extends RefCounted
## Route A (J8-a v3) : une MONTAGNE. À gauche le pied (entrée à l'air libre), à droite le sommet
## (sortie). Le flanc alterne terrasses, éboulis et à-pics infranchissables : il faut entrer dans la
## roche, traverser ses volumes et ressortir plus haut.
## Géographie fixe : pied, terrasse basse, grotte de la source derrière elle, belvédère, terrasse
## haute, sommet. Varient : hauteurs et longueurs, niveau de la grande nef (combat), nature des
## liaisons (puits, faille oblique, salle d'éboulement), BOUCLES, formes et profils de chaque volume.
## Boucles (au moins une par graine, exigée par le validateur) :
##   bas      : deux puits entre le niveau bas et le niveau moyen ;
##   terrasse : un puits à ciel ouvert descend de la terrasse basse et rejoint l'autre puits par-dessous ;
##   moyen    : deux puits entre le niveau moyen et le niveau haut ;
##   facade   : une cheminée gagne la corniche extérieure et évite toute la salle moyenne ;
##   haut     : la terrasse haute s'atteint par un puits à ciel ouvert OU par le fond de la caverne.

const H: int = 136  # 12 rangées de ciel en plus : on ne se cogne pas au cadre en sautant au sommet


static func run(plan: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# --- Choix de structure ---
	var scree1: bool = rng.randf() < 0.42       # pied -> terrasse basse par l'extérieur
	var scree4: bool = rng.randf() < 0.5        # terrasse haute -> sommet par l'extérieur
	# Liaison moyen -> haut : 0 grand puits, 1 faille oblique, 2 salle d éboulement en diagonale.
	var link: int = [0, 0, 0, 1, 1, 1, 1, 1, 2, 2][rng.randi_range(0, 9)]
	var fault: bool = link == 1
	var collapse: bool = link == 2
	if collapse:
		scree4 = false
	# Boucles voulues : tirées une à une, une au moins.
	var pick: Dictionary = {
		"bas": false, "terrasse": false,
		"moyen": link == 0 and rng.randf() < 0.7,
		"facade": not collapse and rng.randf() < (0.7 if fault else 0.25),
		"haut": link == 0 and not scree4 and rng.randf() < 0.8,
	}
	# Une boucle du bas en plus, moins souvent quand il y en a déjà une au-dessus.
	var upper: bool = pick["moyen"] or pick["facade"] or pick["haut"]
	if rng.randf() < (0.75 if upper else 1.0):
		pick["terrasse" if scree1 else "bas"] = true
	if not (pick["bas"] or pick["terrasse"] or pick["moyen"] or pick["facade"] or pick["haut"]):
		pick["terrasse" if scree1 else "bas"] = true
	if pick["facade"]:
		pick["bas"] = false  # les deux puits se gêneraient derrière la grotte de la source
	var facade: bool = pick["facade"]
	var low_loop: bool = pick["bas"]
	var open_well: bool = not collapse and (scree4 or pick["haut"] or rng.randf() < 0.4)
	var nef: int = rng.randi_range(1, 2) if scree1 else rng.randi_range(0, 2)
	if collapse:
		nef = 1
	elif facade and nef == 1:
		nef = 2  # la nef reste sur le parcours commun aux deux chemins
	if fault and nef == 1:
		nef = 2 if scree1 or rng.randf() < 0.5 else 0  # la faille occupe la hauteur de la salle moyenne
	# --- Cotes ---
	var r0: int = 124
	var r1: int = rng.randi_range(93, 100)
	var r2: int = rng.randi_range(63, 71)
	var r3: int = rng.randi_range(41, 46)
	var r4: int = rng.randi_range(23, 26)
	var s := TerrainSculptor.new(480, H, plan["set"], rng)
	var c1: int = rng.randi_range(19, 26)
	var t1: int = c1
	s.flat(0, 480, r0)
	if scree1:
		t1 = s.scree(rng.randi_range(13, 16), r0, r1)
	var ws: int = t1 + rng.randi_range(17, 19)  # puits de la terrasse basse
	var c2: int = t1 + (rng.randi_range(36, 42) if pick["terrasse"] else rng.randi_range(14, 22) if scree1 else rng.randi_range(16, 24))
	var xf: int = c2 + rng.randi_range(36, 39)  # cheminée de façade
	var c3: int = c2 + (rng.randi_range(53, 60) if facade else rng.randi_range(15, 22))
	var sa: int = c2 + (rng.randi_range(76, 82) if low_loop else rng.randi_range(70, 78) if facade else rng.randi_range(56, 64) if fault else rng.randi_range(38, 62))
	var xb: int = sa + (rng.randi_range(88, 94) if collapse else rng.randi_range(62, 72) if link > 0 else rng.randi_range(74, 80) if pick["moyen"] else rng.randi_range(50, 66))
	if pick["haut"]:
		xb = maxi(xb, c3 + rng.randi_range(100, 106))
	if fault:
		xb = maxi(xb, c3 + rng.randi_range(98, 104))  # la faille a besoin de sa longueur
	# Remontée au MILIEU de la montagne : salles moyenne et haute continuent derrière le puits B.
	var ext: int = rng.randi_range(26, 34) if link == 0 and rng.randf() < 0.5 else 0
	# Trouvaille : recoin du bas, boyau au bout du niveau moyen, ou abri perché (salle d'éboulement).
	var nook: StringName = &"bas"
	var nk: float = rng.randf()
	if link == 0:
		nook = &"moyen" if nk < 0.38 and ext == 0 else &"haut" if nk < 0.75 else &"bas"
	elif fault:
		nook = &"moyen" if nk < 0.55 else &"bas"
	else:
		nook = &"sommet" if nk < 0.45 else &"abri" if nk < 0.65 and not low_loop else &"bas"
	var W: int = xb + 24 + ext + (30 if nook in [&"moyen", &"haut", &"sommet"] else 0)
	var c4: int = mini(c3 + rng.randi_range(48, 64), W - (80 if collapse else 64))
	if pick["haut"]:
		c4 = mini(c4, xb - 50)
	if c4 < c3 + 22:
		return {}
	var sx: int = c2 + rng.randi_range(7, 10)
	var xl: int = sx + 26
	var xd: int = xb - rng.randi_range(36, 39)
	var xe: int = xb + 9 + ext
	if fault:
		xe = maxi(xb - rng.randi_range(52, 57), c3 + 46)
	if collapse:
		xe = c3 + 24  # belvédère : simple abri en retrait
	var well_at: int = mini(c4 - 13, xe - 16)
	var well: bool = not collapse and ((open_well and well_at >= c3 + 20) or c4 + 32 > xe - 12 or (link == 0 and c4 + 20 > xb - 28))
	var xw: int = rng.randi_range(c3 + 20, maxi(c3 + 20, well_at))
	var xc: int = c4 + rng.randi_range(17, 20)
	var xt: int = c4 + (20 if collapse else rng.randi_range(40, 44))
	var use_top: bool = pick["haut"] and well and not scree4 and xb - xc >= 30 and xc - xw >= 30
	var use_low: bool = low_loop and sa - xl >= 28
	var top_at: int = xw if well else xc
	var use_mid: bool = pick["moyen"] and xd - top_at >= 32 and xd - sa >= 32 and (not use_top or absi(xd - xc) >= 32)
	if not (use_low or use_mid or use_top or facade or pick["terrasse"]):
		return {}  # aucune boucle ne tient dans ces cotes : tentative suivante (coût nul)
	s.surf.resize(W)
	s.g = TerrainGrid.new(W, H, TerrainGrid.SOLID)
	s.g.style = plan["set"]
	var g := s.g
	g.origin = Vector2(0, 360 - H * 8)
	s.pads.append(Vector3i(sa, r1, r0))
	if not fault:
		s.pads.append(Vector3i(xb, r3 if collapse else r2, r2 if collapse else r1))
	if use_low:
		s.pads.append(Vector3i(xl, r1, r0))
	if pick["terrasse"]:
		s.pads.append(Vector3i(ws, r1, r0))
	if use_mid:
		s.pads.append(Vector3i(xd, r2, r1))
	if facade:
		s.pads.append(Vector3i(xf, r2, r1))
	if not collapse:
		s.pads.append(Vector3i(top_at, r3, r2))
	if use_top:
		s.pads.append(Vector3i(xc, r3, r2))
	if not scree4:
		s.pads.append(Vector3i(xt, r4, r3))
	# --- Flanc de la montagne ---
	s.rolling(t1, c2, r1, 0.6)
	if not scree1:
		s.shoulder(c1, 1, r1, rng.randi_range(3, 7))
	s.rolling(c2, c3, r2, 0.6)
	s.shoulder(c2, 1, r2, rng.randi_range(2, 5))
	s.rolling(c3, c4, r3, 0.85)
	s.shoulder(c3, 1, r3, rng.randi_range(3, 8))
	var plateau: int = c4
	if scree4:
		plateau = s.scree(c4, r3, r4)
	s.rolling(plateau, W, r4, 0.8)
	if not scree4:
		s.shoulder(c4, 1, r4, rng.randi_range(3, 7))
	s.flat(W - 24, W, r4)  # abords de la sortie sans bosse
	# Paliers des puits débouchant à l air libre.
	if pick["terrasse"]:
		s.flat(ws - 14, ws + 15, r1)
	if facade:
		s.flat(xf - 14, xf + 15, r2)
	if well:
		s.flat(xw - 14, xw + 15, r3)
	if not scree4:
		s.flat(xt - 14, xt + 15, r4)
	s.rugged = rng.randf_range(0.55, 1.6)
	s.apply_surface()
	var zones: Array[Rect2i] = []
	# --- Niveau bas : bouche de grotte au pied, salle, puits A ---
	var low0: int = c1 + s.ri(9, 14) if not scree1 else sa - s.ri(46, 58)
	if pick["terrasse"]:
		low0 = ws - s.ri(16, 22)
	var low_floor: int = r0 + s.ri(-4, 2)
	if not scree1:
		s.gallery(c1 - 2, r0, low0 + 4, r0, 6.5, 9.0, 10, 0.0)
	s.room(low0, s.floor_profile(low0, sa + 9, r0, low_floor, 13 if nef == 0 else 6, 0.1 if nef == 0 else 0.8),
		3.0 if scree1 else 8.0, 18.0 if nef == 0 else float(s.ri(10, 13)), 9.0, 20)
	zones.append(Rect2i(sa - 30, r0 - 18, 14, 24))
	# --- Niveau moyen : terrasse basse, grotte de la source, salle ou nef, vers B ---
	var m_floor: int = r1 + s.ri(-3, 2)
	s.gallery(c2 - 2, s.surf[c2 - 2], sx, r1, 6.5, 8.0, 30, 0.0)
	s.room(sx - 2, s.floor_profile(sx - 2, sx + 17, r1, r1, 8, 0.0), 7.0, float(s.ri(11, 14)), 7.0, 32)
	s.gallery(sx + 15, r1, sa - 6, m_floor, 7.0, 11.0, 34, 0.5)
	if pick["terrasse"]:
		zones.append(Rect2i(sx + 17, r1 - 14, 8, 22))
	var up1: int = r1 + s.ri(-8, 3)
	if collapse:
		# Sol plat (combat) puis éboulis intérieur jusqu au niveau haut, sous une voûte très haute.
		up1 = r2 + s.ri(0, 3)
		var flat_to: int = sa + 24
		s.room(sa - 8, TerrainSculptor.joined(s.floor_profile(sa - 8, flat_to, m_floor, m_floor, 12, 0.0), TerrainSculptor.joined(s.floor_profile(flat_to + 1, xb - 17, m_floor, up1, 4, 0.0), s.floor_profile(xb - 16, xb + 9, up1, up1, 5, 0.0))),
			9.0, float(s.ri(15, 19)), 9.0, 36)
	elif fault:
		up1 = r1 + s.ri(-6, 2)
		s.room(sa - 8, TerrainSculptor.joined(s.floor_profile(sa - 8, xb - 38, m_floor, up1, 6, 0.6), s.floor_profile(xb - 37, xb + 9, up1, up1, 12, 0.0)), 8.0, 9.0, 8.5, 36)
	else:
		s.room(sa - 8, s.floor_profile(sa - 8, xb + 9 + ext, m_floor, up1, 13 if nef == 1 else 6, 0.15 if nef == 1 else 0.9),
			8.0, clampf(r1 - r2 - 10.0, 13.0, 19.0) if nef == 1 else float(s.ri(9, 13)), 8.5, 36)
	zones.append(Rect2i(sa + 14, up1 - 18, 16, 26))
	# --- Niveau haut : belvédère, caverne ou nef ; jusqu'au puits B, ou jusqu'à la faille ---
	var h2: int = r2 + s.ri(-2, 3)
	var up2: int = r2 + s.ri(-3, 3)
	s.gallery(c3 - 2, s.surf[c3 - 2], c3 + 14, h2, 6.5, 9.0, 50, 0.0)
	s.room(c3 + 11, s.floor_profile(c3 + 11, xe, h2, up2, 13 if nef == 2 else 6, 0.1 if nef == 2 else 0.9),
		8.0, clampf(r2 - r3 - 8.0, 12.0, 16.0) if nef == 2 else float(s.ri(9, 12)), 8.5, 52)
	if not collapse:
		zones.append(Rect2i(c3 + 26, r2 - 18, 14, 26))
	if fault:
		var low: int = s.floor_near(xb, up1)
		var ff := s.gallery(xe - 3, up2, xb + 4, low, 9.0, 14.0, 56, 0.0)
		# La dalle de la faille s'arrête là où l'on passe encore debout dessous ; au-delà elle est ouverte
		# et un éboulis raide y remonte depuis la salle.
		var tip: int = -1
		for i: int in ff.size():
			var x: int = xe - 3 + i
			var under: int = ff[i]
			while under < H - 3 and g.is_solid(x, under):
				under += 1
			if under - ff[i] > 14 or ff[i] < up2 + 5:
				continue  # encore pleine roche : la faille n'a pas rejoint la salle
			# On passe encore dessous (5 rangées) et l'éboulis peut y monter (16 rangées au plus).
			var gap: int = s.ground(x, under) - under
			if gap < 9 and gap >= 5 and s.ground(x, under) - ff[i] <= 16:
				if tip < 0:
					tip = x
		if tip < sa + 18 or tip < xe + 4:
			return {}
		for x2: int in range(tip, mini(tip + 40, xb + 5)):
			for y: int in range(ff[mini(x2 - xe + 3, ff.size() - 1)], s.floor_near(x2, low)):
				s.carve(x2, y)
		var tip_row: int = ff[tip - xe + 2]
		var base: int = s.floor_near(tip + 3, low)
		if base - tip_row > 17 or tip + 26 > xb + 9:
			return {}
		if base - tip_row > 5:
			s.steps_right(tip + 2, base, base - tip_row - 5)
	# --- Puits (après les salles : ils percent leurs sols) ---
	var alcove_right: bool = not scree1 or rng.randf() < 0.6
	s.shaft(sa, s.ri(18, 20), s.floor_near(sa, r1), s.floor_near(sa, r0), 1, rng.randf_range(-2.0, 2.0), 60, alcove_right)
	zones.append(Rect2i(sa - 12, m_floor + 3, 24, r0 - m_floor - 12))
	if link == 0:
		s.shaft(xb, s.ri(18, 20), s.floor_near(xb, r2), s.floor_near(xb, up1), 1, rng.randf_range(-2.0, 1.0), 64, ext > 0 or nook == &"moyen")
		zones.append(Rect2i(xb - 13, up2 + 4, 26, up1 - up2 - 14))
	if collapse:
		s.gallery(c4 - 2, s.surf[c4 - 1], xb + 9, r3, 7.0, 10.0, 76, 0.3)
		s.shaft(xb, 18, s.floor_near(xb, r3), s.floor_near(xb, up1), 1, 0.0, 64)
	if use_low:
		s.shaft(xl, 18, s.floor_near(xl, r1), s.floor_near(xl, r0), -1, 0.0, 66, true)
		zones.append(Rect2i(xl - 10, r1 + 4, 20, r0 - r1 - 16))
	if pick["terrasse"]:
		s.shaft(ws, 18, s.floor_near(ws, s.surf[ws]), s.floor_near(ws, r0), -1, 0.0, 67, true)
		zones.append(Rect2i(ws - 10, r1 + 4, 20, r0 - r1 - 16))
	if use_mid:
		s.shaft(xd, 18, s.floor_near(xd, r2), s.floor_near(xd, r1), -1, 0.0, 68, true)
		zones.append(Rect2i(xd - 10, r2 + 6, 20, r1 - r2 - 16))
	if facade:
		s.shaft(xf, 18, s.floor_near(xf, s.surf[xf]), s.floor_near(xf, r1), -1, 0.0, 70, true)
		zones.append(Rect2i(xf - 10, r2 + 5, 20, r1 - r2 - 14))
	# --- Vers la terrasse haute : puits à ciel ouvert, et / ou cheminée au fond et galerie vers le jour ---
	if not collapse:
		if well:
			s.shaft(xw, 18, s.floor_near(xw, s.surf[xw]), s.floor_near(xw, r2), 1, 0.0, 72, true)
			zones.append(Rect2i(xw - 10, r3 + 4, 20, r2 - r3 - 14))
		if use_top or not well:
			s.gallery(c4 - 2, s.surf[c4 - 1], xc + 8, r3, 7.0, 9.0, 76, 0.0)
			s.shaft(xc, 18, s.floor_near(xc, r3), s.floor_near(xc, r2), 1, 0.0, 78, true)
			zones.append(Rect2i(xc - 10, r3 + 4, 20, r2 - r3 - 14))
	if not scree4:
		# À-pic sommital : cheminée derrière la paroi jusqu'au plateau.
		s.gallery(c4 - 2, s.surf[c4 - 1], xt + 9, r3, 7.0, 10.0, 80, 0.0)
		if not use_top:
			s.slab(xt - 12, xt + 12, r3)
		else:
			s.slab(maxi(xt - 12, xc + 12), xt + 12, r3)
		s.shaft(xt, 18, s.floor_near(xt, s.surf[xt]), s.floor_near(xt, r3), 1, 0.0, 84, collapse)
	# --- Détour : alcôve au bout d'un boyau, avec la trouvaille ---
	var find_at: Vector2i
	if nook == &"abri":
		find_at = Vector2i(xe - 6, s.floor_near(xe - 6, r2) - 3)
	else:
		var ax: int = sa + 8 if alcove_right else low0 + 3
		var ar: int = s.floor_near(ax, low_floor if alcove_right else r0)
		var dir: int = 1 if alcove_right else -1
		if nook == &"moyen":
			ax = xb + 8
			ar = s.floor_near(ax, up1)
			dir = 1
		elif nook == &"haut":
			ax = xe - 2
			ar = s.floor_near(ax, up2)
			dir = 1
		elif nook == &"sommet":
			ax = xb + 8
			ar = s.floor_near(ax, r3)
			dir = 1
		var end_r: int = ar + s.ri(-4, 3)
		s.gallery(ax, ar, ax + dir * 8, ar, 6.5, 7.5, 90, 0.0)
		var a0: int = ax + dir * 6
		var a1: int = ax + dir * s.ri(19, 25)
		if dir > 0:
			s.room(a0, s.floor_profile(a0, a1, ar, end_r, 5, 0.0), 7.0, 9.0, 3.0, 92)
		else:
			s.room(a1, s.floor_profile(a1, a0, end_r, ar, 5, 0.0), 3.0, 9.0, 7.0, 92)
		find_at = Vector2i(a1 - dir * 5, end_r - 3)
	# --- Relief des plafonds ---
	var nef_row: int = [r0, r1, r2][nef]
	var nef_a: int = [low0 + 10, sa + 14, c3 + 22][nef]
	var nef_b: int = [sa - 14, xb - 16, xe - 12][nef]
	s.stalactites(nef_a, nef_b, nef_row - 30, nef_row - 5, 13, 0.13)
	s.stalactites(4, W - 4, 4, H - 4, 14, 0.02)
	s.cleanup()
	s.fill_slits()
	s.soften_mouths()
	s.open_sky()
	# Silhouettes : aiguilles et dents derrière les terrasses et le sommet (aucune collision).
	s.back_crags(c2, W - 6, rng.randi_range(0, 3), rng.randi_range(10, 26))
	s.drop_back_scraps()
	# --- Emplacements ---
	var entry := s.feet(5, s.ground(5, r0 - 4))
	var exit := s.feet(W - 9, s.ground(W - 9, r4 - 5))
	var finds: Array[Vector2] = [s.stand(find_at.x, find_at.y)]
	var src: Array[Vector2] = [s.stand(sx + 8, r1 - 4)]
	var lan: Array[Vector2] = []
	# Combats : deux dans la nef, un en bas, un en haut.
	var arena := Rect2i(nef_a, nef_row - 22, maxi(8, nef_b - nef_a), 30)
	var prefer: Array[Rect2i] = [arena, arena, Rect2i(low0, r0 - 16, sa + 24 - low0, 24), Rect2i(c3 + 20, r2 - 14, 60, 22)]
	var avoid: Array[Rect2i] = []
	if collapse:
		avoid.append(Rect2i(c2, r2 - 12, c3 + 30 - c2, 18))  # abri du belvédère : hors du parcours
	return {"grid": g, "zones": zones, "path": [],
		"layout": {"nef": nef, "eboulis_bas": scree1, "eboulis_haut": scree4, "liaison": link, "trouvaille": String(nook),
			"boucles": {"bas": use_low, "terrasse": pick["terrasse"], "moyen": use_mid, "facade": facade, "haut": use_top}},
		"spawns": {"entry": entry, "exit": exit, "grunts": s.place_grunts(int(plan["spawns"]["grunts"]), entry, exit, prefer, avoid),
			"lanceurs": lan, "trouvailles": finds, "sources": src}}
