class_name TerrainSculptor
extends RefCounted
## Outils de SCULPTURE (J8-a v2) : on part d'une masse de roche et on y creuse des formes conçues
## (salles, galeries, puits, éboulis) à des positions et tailles libres. Aucune case, aucun bord de
## module : les volumes voisins se rejoignent là où leurs creux se rencontrent.
## Formes jouables par construction : marches de 2 à 4 rangées, corniches en coin sortant des parois
## tous les 5 rangs, hauteur libre choisie. Le validateur reste seul juge.

var g: TerrainGrid
var rng: RandomNumberGenerator
var salt: int = 0
## Profil extérieur : rangée du sol à l'air libre, par colonne.
var surf := PackedInt32Array()
## Rugosité des à-pics (tirée par graine : parois lisses ou très déchiquetées).
var rugged: float = 1.0


func _init(w: int, h: int, style: StringName, p_rng: RandomNumberGenerator) -> void:
	g = TerrainGrid.new(w, h, TerrainGrid.SOLID)
	g.style = style
	rng = p_rng
	salt = rng.randi() & 0xffff
	surf.resize(w)
	surf.fill(0)


func ri(a: int, b: int) -> int:
	return rng.randi_range(a, b)


# --- Bruit entier (reproductible partout) -----------------------------------------------

func _h(n: int, ch: int) -> float:
	var v: int = (n * 374761393 + (salt + ch * 977) * 668265263) & 0x7fffffff
	v = ((v ^ (v >> 13)) * 1274126177) & 0x7fffffff
	return float((v ^ (v >> 16)) & 0xffff) / 65535.0 * 2.0 - 1.0


## Bruit lissé dans [-1, 1], période `scale` cellules.
func noise(x: int, scale: float, ch: int) -> float:
	var f: float = x / scale
	var i: int = floori(f)
	var t: float = f - i
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(_h(i, ch), _h(i + 1, ch), t)


# --- Masse et profil extérieur ------------------------------------------------------------

## Applique le profil : ciel au-dessus, roche dessous ; parois rugueuses (surplombs, creux) sur les
## grands à-pics, sans toucher au pied ni au bord supérieur.
func apply_surface() -> void:
	g.cells.fill(TerrainGrid.SOLID)
	g.back.fill(TerrainGrid.BACK_CAVE)
	for x: int in g.width:
		var i0: int = x
		for y: int in mini(surf[x], g.height):
			g.cells[i0] = TerrainGrid.AIR
			g.back[i0] = TerrainGrid.BACK_SKY
			i0 += g.width
	for x2: int in range(1, g.width):
		var a: int = surf[x2 - 1]
		var b: int = surf[x2]
		if absi(a - b) < 9:
			continue
		var top: int = mini(a, b)
		var bot: int = maxi(a, b)
		var d: int = 1 if b < a else -1  # sens de la roche
		for y2: int in range(top + 2, bot - 5):
			# Grandes ondulations (renfoncements, ventres) et détail ; amorties près du bord et du pied.
			var fade: float = minf(1.0, minf((y2 - top) / 5.0, (bot - y2) / 8.0))
			var n: int = roundi((noise(y2, 9.0, x2) * 3.2 + noise(y2, 3.0, x2 + 7) * 1.4) * fade * rugged)
			var x0: int = x2 if d > 0 else x2 - 1
			if n < 0 and y2 > bot - 12:
				continue  # pas de ventre devant une bouche de grotte
			for i: int in absi(n):
				if n > 0:
					g.set_cell(x0 + d * i, y2, TerrainGrid.AIR)
					g.set_back(x0 + d * i, y2, TerrainGrid.BACK_SKY)
				else:
					g.set_cell(x0 - d * (i + 1), y2, TerrainGrid.SOLID)


## Éboulis : pente de blocs inégaux de (x0, r0) vers r1 — petites marches serrées, gros rebords
## larges, blocs détachés derrière lesquels on redescend un peu. Jamais deux fois le même motif de
## suite : pas d'escalier. Renvoie la colonne atteinte.
func scree(x0: int, r0: int, r1: int) -> int:
	var x: int = x0
	var r: int = r0
	var d: int = signi(r1 - r0)
	var last: int = -1
	while r != r1 and x < g.width:
		var left: int = absi(r1 - r)
		var kind: int = [0, 0, 1, 2][ri(0, 3)]
		if kind == last:
			kind = (kind + 1) % 3
		if kind == 2 and left < 6:
			kind = 0
		last = kind
		match kind:
			0:
				r += d * mini(left, ri(2, 3))
				x = _tread(x, r, ri(4, 5))
			1:
				r += d * mini(left, ri(4, 5))
				x = _tread(x, r, ri(7, 12))
			2:
				# Bloc : on monte (ou descend) franchement, puis un creux derrière.
				r += d * ri(4, 5)
				x = _tread(x, r, ri(4, 6))
				r -= d * 2
				x = _tread(x, r, ri(4, 6))
	return x


func _tread(x: int, r: int, n: int) -> int:
	flat(x, x + n, r)
	return mini(x + n, g.width)


func flat(x0: int, x1: int, r: int) -> void:
	for x: int in range(maxi(0, x0), mini(g.width, x1)):
		surf[x] = r


# --- Creusement ----------------------------------------------------------------------------

func carve(x: int, y: int) -> void:
	# Toujours une croûte de roche contre le cadre.
	if x < 1 or y < 1 or x >= g.width - 1 or y >= g.height - 2 or not g.is_solid(x, y):
		return
	g.set_cell(x, y, TerrainGrid.AIR)
	g.set_back(x, y, TerrainGrid.BACK_CAVE)


## Profil de sol par terrasses de (x0, r0) à (x1, r1) : replats d'au moins `tread`, marches de 2 à 3.
func floor_profile(x0: int, x1: int, r0: int, r1: int, tread: int = 5, bumps: float = 0.0) -> PackedInt32Array:
	var n: int = x1 - x0 + 1
	var out := PackedInt32Array()
	out.resize(n)
	var steps: Array[int] = []
	var left: int = r1 - r0
	while left != 0:
		var s: int = signi(left) * mini(absi(left), ri(2, 4))
		if absi(left - s) == 1:
			s = signi(left) * (2 if absi(left) == 3 else absi(s) - 1)  # jamais de reste d'une rangée
		if s == 0 or (absi(left) == 3 and absi(s) == 2):
			s = left
		steps.append(s)
		left -= s
	# Ondulations : une montée et sa descente, si la place le permet.
	var room_for: int = n / (tread + 2) - steps.size() - 2
	while room_for >= 2 and rng.randf() < bumps:
		var b: int = ri(2, 3) * (1 if rng.randf() < 0.5 else -1)
		var at: int = ri(0, steps.size())
		steps.insert(at, b)
		steps.insert(ri(at + 1, steps.size()), -b)
		room_for -= 2
	var k: int = steps.size()
	var cuts: Array[int] = []
	# Replats de longueurs franchement inégales (poids tirés) : la pente n'est pas un escalier.
	var weights: Array[float] = []
	var sum: float = 0.0
	for i0: int in k + 1:
		var u: float = rng.randf()
		weights.append(0.35 + u * u * 2.4)
		sum += weights[i0]
	var acc: float = 0.0
	for i: int in k:
		acc += weights[i]
		cuts.append(clampi(roundi(n * acc / sum), 3, n - 3))
	# Jamais deux marches confondues : un replat d au moins 4 cellules entre elles.
	for i2: int in range(1, k):
		cuts[i2] = maxi(cuts[i2], cuts[i2 - 1] + 4)
	for i3: int in range(k - 1, -1, -1):
		cuts[i3] = mini(cuts[i3], (n - 3) if i3 == k - 1 else cuts[i3 + 1] - 4)
	var r: int = r0
	var c: int = 0
	for x: int in n:
		while c < k and cuts[c] <= x:
			r += steps[c]
			c += 1
		out[x] = r
	return out


## Salle : sol `fl` (par colonne depuis x0), hauteurs aux deux bouts et au milieu (rangées). Plafond
## en voûte irrégulière ; un bout de hauteur < 4 se ferme en arrondi dans la roche.
func room(x0: int, fl_raw: PackedInt32Array, hl: float, hm: float, hr: float, ch: int, rough: float = 1.0, cap: int = 1) -> void:
	var fl := padded(x0, fl_raw)
	var n: int = fl.size()
	for i: int in n:
		var t: float = float(i) / maxf(1.0, n - 1)
		var dl: float = minf(1.0, i / 6.0)
		var dr: float = minf(1.0, (n - 1 - i) / 6.0)
		var h: float = lerpf(hl, hr, t)
		h += (hm - (hl + hr) * 0.5) * pow(sin(PI * t), 0.7)
		if hl < 4.0:
			h = minf(h, 2.0 + (hm - 2.0) * sqrt(dl))
		if hr < 4.0:
			h = minf(h, 2.0 + (hm - 2.0) * sqrt(dr))
		h += (noise(x0 + i, 7.0, ch) * 1.6 + noise(x0 + i, 3.0, ch + 1) * 0.7) * rough * minf(dl, dr)
		var top_floor: int = fl[i]
		for d: int in range(-4, 5):
			if i + d >= 0 and i + d < n:
				top_floor = mini(top_floor, fl[i + d])
		var top: int = maxi(cap, top_floor - maxi(2, roundi(h)))  # `cap` : la voûte garde sa roche
		for y: int in range(top, fl[i]):
			carve(x0 + i, y)


## Galerie de (ax, ar) à (bx, br) : sol en terrasses, hauteur ondulant entre h0 et h1.
func gallery(ax: int, ar: int, bx: int, br: int, h0: float, h1: float, ch: int, bumps: float = 0.4) -> PackedInt32Array:
	if bx < ax:
		return gallery(bx, br, ax, ar, h0, h1, ch, bumps)
	var fl := padded(ax, floor_profile(ax, bx, ar, br, 5, bumps))
	var n: int = fl.size()
	for i: int in n:
		var h: float = lerpf(h0, h1, 0.5 + 0.5 * noise(ax + i, 11.0, ch)) + noise(ax + i, 3.0, ch + 1) * 0.7
		var top_floor: int = fl[i]
		for d: int in range(-4, 5):
			if i + d >= 0 and i + d < n:
				top_floor = mini(top_floor, fl[i + d])
		for y: int in range(top_floor - maxi(6, roundi(h)), fl[i]):
			carve(ax + i, y)
	return fl


## Butte posée sur un sol existant : marches des deux côtés, sommet plat.
func mound(cx: int, row: int, top_w: int, height: int) -> void:
	var y: int = row
	var half: int = top_w / 2 + (height / 3) * 4
	var h: int = 0
	for x0: int in range(cx - half, cx + half + 1):
		var yy: int = row  # la butte descend jusqu au sol réel
		while yy < row + 9 and not g.is_solid(x0, yy):
			g.set_cell(x0, yy, TerrainGrid.SOLID)
			yy += 1
	while h < height:
		var s: int = mini(3, height - h)
		for j: int in s:
			y -= 1
			for x: int in range(cx - half, cx + half + 1):
				g.set_cell(x, y, TerrainGrid.SOLID)
		h += s
		half -= 4


## Butte adossée au vide : face gauche raide (marches de 4), dos en pente douce vers la droite.
func steps_right(x0: int, base: int, height: int) -> void:
	var h: int = 0
	var x: int = x0
	while h < height:
		h = mini(h + 4, height)
		var w: int = 3 if h < height else 7
		for i: int in w:
			fill_to_floor(x + i, base - h, base)
		x += w
	while h > 3:
		h -= 3
		for i2: int in 4:
			fill_to_floor(x + i2, base - h, base)
		x += 4


func fill_to_floor(x: int, row: int, base: int) -> void:
	for y: int in range(row, base + 9):
		if y >= base and g.is_solid(x, y):
			break
		g.set_cell(x, y, TerrainGrid.SOLID)
	for y2: int in range(row - 9, row):
		carve(x, y2)


## Dalle de roche (3 rangées) : sol garanti sous une galerie, même si une voûte l'a percée.
func slab(x0: int, x1: int, row: int) -> void:
	for x: int in range(maxi(1, x0), mini(g.width - 1, x1 + 1)):
		for y: int in range(row, row + 3):
			g.set_cell(x, y, TerrainGrid.SOLID)


## Corniche en coin : sort de la paroi vers `dir`, mince au bout, épaisse contre le mur.
## Épaisseur minimale du bout d'une corniche (7b : 2).
static var tip_thick: int = 2
## Écart moyen entre deux corniches d un puits (rangées) ; 5.5 avant 7b.
static var ledge_gap: float = 6.0
## Cases retirées au bout des corniches (le bout épaissi gêne moins les sauts).
static var ledge_trim: int = 0


func ledge(wall_x: int, dir: int, row: int, length_full: int, max_thick: int = 4) -> void:
	var length: int = length_full - ledge_trim
	for s: int in length:
		var from_tip: int = length - 1 - s
		# 7b : jamais moins de 2 cases d'épaisseur (corniche taillée dans la paroi, pas une planche).
		var thick: int = tip_thick if from_tip < 3 else maxi(tip_thick, mini(max_thick, 1 + (from_tip - 1) / 2))
		for j: int in thick:
			g.set_cell(wall_x + dir * s, row + j, TerrainGrid.SOLID)


## Puits de la rangée `top` (sol du haut) à `bot` (sol du bas) : gaine rocheuse sinueuse, corniches
## alternées réparties (4 à 5 rangées), goulot de 7 cellules en haut (franchissable en sautant, et on
## en sort des deux côtés). `first` : côté de la première corniche. `foot` : le bas est au milieu
## d une salle (pas de paroi) -> une butte remplace la première corniche.
func shaft(xc: int, width: int, top: int, bot: int, first: int, _drift: float, ch: int, foot: bool = false) -> void:
	var rows: int = bot - top
	if rows < 9:
		return  # pas la hauteur d'un puits : le validateur rejettera si le passage manque
	# Trois natures de puits, jamais deux fois la même à la suite.
	var kind: int = ri(0, 2) if force_kind < 0 else force_kind
	if kind == last_shaft:
		kind = (kind + 1) % 3
	if kind == 2 and (foot or rows < 16 or rows > 24):
		kind = 1 if last_shaft != 1 else 0
	last_shaft = kind
	if kind == 2:
		ramps(xc, top, bot, first, ch)
		return
	# 0 : cheminée serrée et droite ; 1 : diaclase oblique plus large (le haut reste à sa place).
	var lean: float = 0.0
	if kind == 1:
		width += ri(2, 4)
		lean = float(-first * ri(2, 4)) if not foot else float([-3, 3][ri(0, 1)])
	else:
		width -= ri(0, 3)
	# Corniches tous les 5 ou 6 rangs (11 entre deux du même côté : on saute sans se cogner) ; le reste
	# est repris au pied par une butte ou une marche.
	var n: int = maxi(2, floori(rows / ledge_gap))
	var rest: int = maxi(0, rows - floori(n * ledge_gap))
	if foot:
		n = maxi(2, ceili((rows - 8) / ledge_gap) + 1)
		rest = rows - floori((n - 1) * ledge_gap)
	# Puits très court au milieu d'une salle : une seule butte centrée sous un goulot large.
	var low: bool = foot and rows <= 14
	if low:
		n = 1
		rest = rows - 5
	var neck: int = 6 if low else 4
	var lo: Dictionary = {}
	var hi: Dictionary = {}
	for y: int in range(top, bot):
		var t: float = float(bot - y) / rows
		var c: float = xc + lean * (1.0 - t)
		lo[y] = roundi(c - width * 0.5 + noise(y, 5.0, ch) * 1.4)
		hi[y] = roundi(c + width * 0.5 + noise(y, 5.0, ch + 1) * 1.4)
	for y2: int in range(top, bot):
		var up: int = bot - y2
		# Gaine : la roche redescend autour du puits (au-dessus de la tête de qui passe dessous).
		for side: int in [-1, 1]:
			var start: int = 13 if foot and side == first else 8
			if up > start and y2 > top + 1:
				var edge: int = lo[y2] if side < 0 else hi[y2]
				for k: int in 4:
					var x: int = edge + side * (k + 1)
					if x > 0 and x < g.width - 1 and not (g.get_back(x, y2) == TerrainGrid.BACK_SKY and not g.is_solid(x, y2)):
						g.set_cell(x, y2, TerrainGrid.SOLID)
		for x2: int in range(lo[y2], hi[y2] + 1):
			carve(x2, y2)
	var lip: int = 2 if low else 3 if foot and rows < 18 else 4
	# Pied de puits : sol aplani, voûte d au moins 8 rangées (on passe dessous sans se cogner).
	for x5: int in range(xc - width / 2 - 7, xc + width / 2 + 8):
		if not foot and (x5 - xc) * first > width / 2 + 1:
			continue  # côté paroi : rien à ouvrir (recoin sans issue)
		if not g.is_solid(x5, bot - 4):
			for y5: int in range(bot - 8, bot):
				if x5 > 0 and x5 < g.width - 1:
					carve(x5, y5)
	if foot:
		var bx: int = xc if low else xc + first * 5
		var reach: int = 4 + ((rest + 2) / 3) * 4
		for y3: int in range(maxi(top + lip, bot - rest - 8), bot):
			for x3: int in range(bx - reach, bx + reach + 1):
				if not (low and absi(x3 - bx) > 11 and y3 < top + 4):  # le toit garde son épaisseur
					carve(x3, y3)
		mound(bx, bot, 5 - (8 if low and rest % 3 == 0 else 0), rest)
	elif rest > 0:
		for j2: int in range(-5, 20):
			var x9: int = xc + first * j2
			var hh: int = rest if rest <= 3 or j2 >= -1 else 3
			for y9: int in range(bot - hh, bot):
				g.set_cell(x9, y9, TerrainGrid.SOLID)
	var side2: int = first
	for k2: int in range(1, n):
		if not (foot and k2 == 1):
			var row: int = top + floori((n - k2) * ledge_gap)
			var wall: int = (lo[row] if side2 < 0 else hi[row]) + side2
			var seek: int = 0
			while not g.is_solid(wall, row) and seek < 9:
				wall += side2  # la paroi réelle est parfois plus loin que la gaine (salle du bas)
				seek += 1
			var c2: int = xc + roundi(lean * (row - top) / rows)
			# Dernière corniche : jusque sous le goulot ; les autres laissent 3 cellules au centre.
			var tip: int = c2 if k2 == n - 1 else c2 + side2 * 2
			# Diaclase : jamais plus avancée que la corniche du même côté en dessous (on s'y cognerait).
			var below: int = xc + roundi(lean * (mini(row + 11, bot) - top) / rows) + (0 if k2 == n - 1 else side2 * 2) - side2 * (1 if foot or rows >= 32 else 2)
			tip = mini(tip, below) if side2 < 0 else maxi(tip, below)
			# Au-dessus de la butte : corniche mince, on y tient debout dessous.
			ledge(wall, -side2, row, absi(wall - tip) + 1, 1 if foot and k2 == 2 else 4)
		side2 = -side2
	# (puits court sur butte : lèvres minces, on tient debout sur l'épaule de la butte)
	# Palier du haut aplani : pas de bosse ni de marche au bord du goulot.
	for x7: int in range(xc - width / 2 - 5, xc + width / 2 + 6):
		for y7: int in range(top - 6, top):
			if x7 > 0 and x7 < g.width - 1 and g.is_solid(x7, y7):
				g.set_cell(x7, y7, TerrainGrid.AIR)
				g.set_back(x7, y7, g.get_back(xc, top - 3))
		if absi(x7 - xc) > width / 2 + 1:
			for y8: int in range(top, top + lip):
				g.set_cell(x7, y8, TerrainGrid.SOLID)
	# Goulot : lèvres en coin de part et d autre, au ras du sol du haut.
	for s: int in [-1, 1]:
		var w2: int = (lo[top + 1] if s < 0 else hi[top + 1]) + s
		ledge(w2, -s, top, absi(w2 - (xc + s * neck)) + 1, lip)


var last_shaft: int = -1
## Nature imposée (banc d essai) ; -1 = tirage.
var force_kind: int = -1


## Puits d'éboulis : grande cheminée oblique à deux volées. Un talus plein monte vers la paroi
## `first`, puis une rampe en surplomb revient vers le goulot. Le haut est aligné sur `xc`.
func ramps(xc: int, top: int, bot: int, first: int, ch: int) -> void:
	var rows: int = bot - top
	var up1: int = rows - 10                 # palier du tournant (rangées au-dessus du bas)
	var wall: int = xc + first * 10             # paroi du tournant
	var far: int = xc - first * 12
	# Volume : une salle haute, voûte resserrée vers le goulot.
	for y: int in range(top + 1, bot):
		var t: float = float(y - top) / rows
		var half: float = lerpf(6.0, 13.0, minf(1.0, t * 2.2))
		for d: int in range(-13, 14):
			var edge: float = half + noise(y, 4.0, ch + (1 if d > 0 else 0)) * 1.2
			if absf(d) <= edge:
				carve(xc + d, y)
	# Talus plein : marches de 2 vers la paroi.
	var h: int = 0
	var x: int = wall - first * (8 + ((up1 + 1) / 2 - 1) * 3)
	while h < up1:
		h = mini(h + 2, up1)
		for i: int in (3 if h < up1 else 9):
			for y2: int in range(bot - h, bot):
				g.set_cell(x, y2, TerrainGrid.SOLID)
			for y3: int in range(maxi(top + 3, bot - h - 9), bot - h):
				carve(x, y3)  # toujours debout, et de quoi sauter, au-dessus du talus
			x += first
	# Pas de fente entre le talus et la paroi.
	for gap: int in 7:
		if x < 1 or x >= g.width - 1 or (g.is_solid(x, bot - up1) and g.is_solid(x, bot - up1 / 2) and g.is_solid(x, bot - 1)):
			break
		for y5: int in range(bot - up1, bot):
			g.set_cell(x, y5, TerrainGrid.SOLID)
		x += first
	# Rampe en surplomb, ancrée à la paroi opposée par une masse épaisse.
	var lh: int = up1 + 5
	var xr: int = wall - first * 10
	while lh <= up1 + 5:
		for i2: int in 4:
			var thick: int = 1
			for j: int in mini(thick, 5):
				g.set_cell(xr, bot - lh + j, TerrainGrid.SOLID)
			xr -= first
		lh += 3
	while absi(xr - xc) <= 14 and (xr - far) * first >= -2:
		# mince au-dessus du talus, de plus en plus épaisse vers la paroi opposée
		for j2: int in 1 + maxi(0, absi(xr - (wall - first * 10)) - 4) / 2:
			g.set_cell(xr, bot - (lh - 3) + j2, TerrainGrid.SOLID)
		xr -= first
	# Palier et goulot.
	for x7: int in range(xc - 14, xc + 15):
		for y7: int in range(top - 6, top):
			if x7 > 0 and x7 < g.width - 1 and g.is_solid(x7, y7):
				g.set_cell(x7, y7, TerrainGrid.AIR)
				g.set_back(x7, y7, g.get_back(xc, top - 3))
		if absi(x7 - xc) > 4:
			for y8: int in range(top, top + 3):
				g.set_cell(x7, y8, TerrainGrid.SOLID)
		else:
			for y9: int in range(top, top + 4):
				carve(x7, y9)


## Bouches de grotte : le fond sombre ne s'arrête pas sur une verticale nette.
func soften_mouths() -> void:
	var src: PackedByteArray = g.back.duplicate()
	for y: int in g.height:
		for x: int in range(1, g.width - 1):
			var i0: int = y * g.width + x
			if src[i0] != TerrainGrid.BACK_SKY or g.cells[i0] == TerrainGrid.SOLID:
				continue
			if src[i0 - 1] == TerrainGrid.BACK_SKY and g.cells[i0 - 1] != 1 and src[i0 + 1] == TerrainGrid.BACK_SKY and g.cells[i0 + 1] != 1 \
					and (x < 8 or x > g.width - 9 or (src[i0 - 5] == TerrainGrid.BACK_SKY and src[i0 - 4] == TerrainGrid.BACK_SKY and src[i0 - 3] == TerrainGrid.BACK_SKY and src[i0 - 2] == TerrainGrid.BACK_SKY and src[i0 + 2] == TerrainGrid.BACK_SKY and src[i0 + 3] == TerrainGrid.BACK_SKY and src[i0 + 4] == TerrainGrid.BACK_SKY and src[i0 + 5] == TerrainGrid.BACK_SKY)):
				continue  # plein ciel : rien à adoucir à portée
			for d: int in [-1, 1]:
				var n: int = 1 + roundi(2.2 + noise(y, 2.5, 900 + d) * 2.4)
				for i: int in range(1, n):
					if x + d * i < 1 or x + d * i >= g.width - 1 or g.is_solid(x + d * i, y):
						break
					if src[y * g.width + x + d * i] == TerrainGrid.BACK_CAVE:
						g.set_back(x + d * i, y, TerrainGrid.BACK_SKY)


## Fond sombre SANS toit (galerie débouchant dans un éboulis) : c'est du ciel. Les goulots de puits, plus
## étroits que 14 cellules, gardent leur ombre. Ne touche jamais à la roche.
func open_sky() -> void:
	var w: int = g.width
	var first := PackedInt32Array()
	first.resize(w)
	for x: int in w:
		var y: int = 0
		while y < g.height and g.cells[y * w + x] != TerrainGrid.SOLID:
			y += 1
		first[x] = y
	for y2: int in g.height:
		var x2: int = 0
		while x2 < w:
			var x0: int = x2
			while x2 < w and y2 < first[x2]:
				x2 += 1
			if x2 - x0 >= 14:
				for x3: int in range(x0, x2):
					g.back[y2 * w + x3] = TerrainGrid.BACK_SKY
			x2 = maxi(x2, x0 + 1)


## Crêtes lointaines : silhouettes de roche derrière le relief, SANS collision (appuis visuels pâles).
## `count` aiguilles, mesas ou dents entre les colonnes x0 et x1, posées sur le profil extérieur.
func back_crags(x0: int, x1: int, count: int, tall: int) -> void:
	for i: int in count:
		var cx: int = ri(x0, maxi(x0, x1))
		var kind: int = ri(0, 2)
		var h: int = ri(tall / 2, tall)
		var w: int = [ri(3, 6), ri(10, 18), ri(6, 10)][kind]
		for dx: int in range(-w, w + 1):
			var x: int = cx + dx
			if x < 1 or x >= g.width - 1:
				continue
			var t: float = absf(float(dx)) / maxf(1.0, w)
			var col_h: float
			match kind:
				0: col_h = h * (1.0 - t * t)                       # aiguille
				1: col_h = h * (0.75 if t < 0.8 else (1.0 - t) * 3.7)  # mesa
				_: col_h = h * (1.0 - t) * (0.7 + 0.3 * absf(noise(x, 2.0, 600 + i)))  # dent
			col_h += noise(x, 3.0, 610 + i) * 1.5
			var base: int = surf[x]
			for j: int in roundi(col_h):
				var y: int = base - 1 - j
				if y > 0 and g.get_cell(x, y) == TerrainGrid.AIR and g.get_back(x, y) == TerrainGrid.BACK_SKY and g.get_support(x, y) == 0:
					g.supports[y * g.width + x] = TerrainGrid.SUPPORT_CRAG


## Lambeaux de paroi sombre isolés sur le ciel (moins de 12 cellules) : effacés.
func drop_back_scraps() -> void:
	var w: int = g.width
	var seen := PackedByteArray()
	seen.resize(w * g.height)
	for start: int in range(w, w * (g.height - 1)):
		if seen[start] != 0 or g.back[start] != TerrainGrid.BACK_CAVE or g.cells[start] == TerrainGrid.SOLID:
			continue
		var comp := PackedInt32Array([start])
		seen[start] = 1
		var head: int = 0
		while head < comp.size():
			var i: int = comp[head]
			head += 1
			for j: int in [i - 1, i + 1, i - w, i + w]:
				if j >= 0 and j < seen.size() and seen[j] == 0 and g.back[j] == TerrainGrid.BACK_CAVE and g.cells[j] != TerrainGrid.SOLID:
					seen[j] = 1
					comp.append(j)
		if comp.size() < 12:
			for k: int in comp:
				g.back[k] = TerrainGrid.BACK_SKY


## Fentes d'au plus 3 cellules dans un sol : comblées (on n'y bute ni n'y tombe pour rien).
func fill_slits() -> void:
	for y: int in range(g.height - 3, 1, -1):
		var x: int = 1
		var row: int = y * g.width
		var under: int = row + g.width
		while x < g.width - 1:
			var x0: int = x
			while x < g.width - 1 and g.cells[row + x] == TerrainGrid.AIR and g.cells[under + x] == TerrainGrid.SOLID:
				x += 1
			if x > x0 and x - x0 <= 3 and g.is_solid(x0 - 1, y) and g.is_solid(x, y) and g.get_cell(x0, y - 1) == TerrainGrid.AIR:
				for i: int in range(x0, x):
					g.set_cell(i, y, TerrainGrid.SOLID)
			x = maxi(x, x0 + 1)


## Stalactites : pointes sous les plafonds hauts (au moins `min_h` rangées libres).
func stalactites(x0: int, x1: int, y0: int, y1: int, min_h: int, density: float) -> void:
	for x: int in range(x0, x1):
		if rng.randf() > density or x < 0 or x >= g.width:
			continue
		var in_shaft: bool = false  # jamais sous les corniches d'un puits : elles gêneraient les sauts
		for p: Vector3i in pads:
			in_shaft = in_shaft or absi(p.x - x) <= 13
		if in_shaft:
			continue
		for y: int in range(maxi(1, y0), mini(g.height, y1)):
			if g.cells[y * g.width + x] == TerrainGrid.AIR and g.cells[(y - 1) * g.width + x] == TerrainGrid.SOLID and g.mat[(y - 1) * g.width + x] == TerrainGrid.MAT_ROCK and g.back[y * g.width + x] == TerrainGrid.BACK_CAVE:
				var free: int = 0
				while free < 40 and g.get_cell(x, y + free) == TerrainGrid.AIR:
					free += 1
				if free >= min_h:
					var ln: int = ri(2, mini(5, free - min_h + 2))
					for j: int in ln:
						var hw: int = 1 if j < ln / 2 else 0
						for dx: int in range(-hw, hw + 1):
							g.set_cell(x + dx, y + j, TerrainGrid.SOLID)
				break


## Dernier lissage : pas de cellule isolée (miette ou trou d'une cellule) loin des sols.
func cleanup() -> void:
	var w: int = g.width
	for y: int in range(1, g.height - 1):
		for i: int in range(y * w + 1, y * w + w - 1):
			var c: int = g.cells[i]
			if c == TerrainGrid.SOLID:
				if g.cells[i + 1] != 1 and g.cells[i - 1] != 1 and g.cells[i + w] != 1 and g.cells[i - w] != 1:
					g.cells[i] = TerrainGrid.AIR
			elif c == TerrainGrid.AIR and g.cells[i + 1] == 1 and g.cells[i - 1] == 1 and g.cells[i + w] == 1 and g.cells[i - w] == 1:
				g.cells[i] = TerrainGrid.SOLID


# --- Emplacements ---------------------------------------------------------------------------

func feet(x: int, row: int) -> Vector2:
	return g.origin + Vector2(x * 8 + 4, row * 8)


## Place où l'on tient debout à l'aise, au plus près de (x, y) : sol plat sur trois cellules, 5 rangées libres.
func stand(x: int, y: int) -> Vector2:
	for off: int in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6]:
		var r: int = ground(x + off, y)
		if r > 5 and ground(x + off - 1, y) == r and ground(x + off + 1, y) == r and g.headroom(x + off, r - 1, 8) >= 5 and g.headroom(x + off - 1, r - 1, 8) >= 5 and g.headroom(x + off + 1, r - 1, 8) >= 5:
			return feet(x + off, r)
	return feet(x, ground(x, y))


## Premier sol sous (x, y).
func ground(x: int, y: int) -> int:
	while y < g.height and not g.is_floor(x, y):
		y += 1
	return y


## Sols continus : [{x0, x1, row, head}] (hauteur libre minimale sur la bande).
func floor_runs(min_len: int) -> Array:
	var out: Array = []
	for y: int in range(1, g.height):
		var x: int = 0
		var row: int = y * g.width
		var above: int = row - g.width
		while x < g.width:
			var x0: int = x
			var head: int = 99
			while x < g.width and g.cells[above + x] == TerrainGrid.AIR and (g.cells[row + x] == TerrainGrid.SOLID or g.cells[row + x] == TerrainGrid.ONE_WAY):
				head = mini(head, g.headroom(x, y - 1, 40))
				x += 1
			if x - x0 >= min_len:
				out.append({"x0": x0, "x1": x - 1, "row": y, "head": head})
			x = maxi(x, x0 + 1)
	return out


## n ennemis au sol sur des bandes longues et hautes, éloignés entre eux, de l'entrée et de la sortie.
## `prefer` : zones de combat voulues, une place d'abord dans chacune (dans l'ordre) ; `avoid` : jamais.
func place_grunts(n: int, entry: Vector2, exit: Vector2, prefer: Array[Rect2i] = [], avoid: Array[Rect2i] = []) -> Array[Vector2]:
	var cands: Array = []
	for r: Dictionary in floor_runs(11):
		if int(r["head"]) < 8:
			continue
		var x: int = r["x0"] + 5
		while x <= r["x1"] - 5:
			cands.append(feet(x, r["row"]))
			x += 9
	for i: int in range(cands.size() - 1, 0, -1):
		var j: int = ri(0, i)
		var t: Vector2 = cands[i]
		cands[i] = cands[j]
		cands[j] = t
	var out: Array[Vector2] = []
	cands = cands.filter(func(c: Vector2) -> bool:
		for z: Rect2i in avoid:
			if z.has_point(g.to_cell(c)):
				return false
		return true)
	for z2: Rect2i in prefer:
		for c2: Vector2 in cands:
			var near: bool = out.size() >= n or not z2.has_point(g.to_cell(c2)) or c2.distance_to(entry) < 140.0
			for o2: Vector2 in out:
				near = near or o2.distance_to(c2) < 90.0
			if not near:
				out.append(c2)
				break
	for gap: float in [190.0, 110.0, 60.0]:
		for c: Vector2 in cands:
			var ok: bool = out.size() < n and c.distance_to(entry) > 140.0 and c.distance_to(exit) > 110.0
			for o: Vector2 in out:
				ok = ok and o.distance_to(c) >= gap
			if ok:
				out.append(c)
	return out


## Terrasse accidentée : le sol erre autour de `r` (replats inégaux, montées et descentes de 2 à 3
## rangées, plus souvent au-dessus qu'au-dessous) et revient à `r` aux deux bouts.
func rolling(x0: int, x1: int, r: int, amount: float) -> void:
	flat(x0, x1, r)
	var x: int = x0 + ri(6, 9)
	var cur: int = r
	while true:
		# Place nécessaire pour redescendre proprement au niveau du bord.
		var back: int = 4 * ceili(absi(cur - r) / 3.0) + 7
		if x + 5 >= x1 - back:
			break
		if rng.randf() < amount:
			var k: int = ri(2, 3) * (-1 if rng.randf() < 0.6 else 1)
			if cur + k < r - 6 or cur + k > r + 3 or (cur != r and signi(cur - r) == signi(k) and rng.randf() < 0.5):
				k = -k
			if cur + k >= r - 6 and cur + k <= r + 3 and x + 5 < x1 - (4 * ceili(absi(cur + k - r) / 3.0) + 7):
				cur += k if absi(cur + k - r) != 1 else (r - cur)
		var ln: int = ri(4, 7) if rng.randf() < 0.55 else ri(8, 13)
		flat(x, mini(x + ln, x1 - 7), cur)
		x += ln
	x = mini(x, x1 - 7 - 4 * ceili(absi(cur - r) / 3.0))
	while cur != r:
		cur += clampi(r - cur, -3, 3)
		flat(x, x1, cur)
		x += 4


## Épaule érodée : le bord d'un plateau (rangée `up`) descend en gradins inégaux vers le vide.
func shoulder(x0: int, d: int, up: int, width: int) -> void:
	var at: int = 0
	var drop: int = ri(3, 6)
	while drop > 0 and at < width:
		var ln: int = mini(ri(2, 6), width - at)
		for i: int in ln:
			var c: int = x0 + d * (at + i)
			if c >= 0 and c < g.width:
				surf[c] = up + drop
		at += ln
		drop -= ri(2, 3)


## Sol le plus proche de la rangée attendue. Dans la roche, on cherche la cavité la plus proche, en haut
## COMME en bas (chercher vers le haut seulement menait parfois au sol de l'étage supérieur).
func floor_near(x: int, row: int) -> int:
	if not g.is_solid(x, row - 1):
		return ground(x, row)
	for k: int in range(1, g.height):
		if row - 1 - k > 1 and not g.is_solid(x, row - 1 - k):
			return row - k
		if row - 1 + k < g.height - 2 and not g.is_solid(x, row - 1 + k):
			return ground(x, row - 1 + k)
	return row


## Deux profils de sol bout à bout (salles à partie plate puis éboulis intérieur).
static func joined(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var out := a.duplicate()
	out.append_array(b)
	return out


## Paliers plats (axes des puits du secteur) : aucune marche à moins de 15 cellules de l axe. Le profil
## rejoint ensuite sa forme par marches de 3 rangées au plus, replats de 4 cellules au moins.
var pads: Array[Vector3i] = []  # (axe, rangée du haut, rangée du bas)


func padded(x0: int, fl: PackedInt32Array) -> PackedInt32Array:
	var out := fl.duplicate()
	var r: int = fl[0]
	var since: int = 9
	for i: int in fl.size():
		var free: bool = true
		for p: Vector3i in pads:
			if absi(x0 + i - p.x) <= 15 and (absi(r - p.y) <= 8 or absi(r - p.z) <= 8):
				free = false
		since += 1
		if free and since >= 4 and fl[i] != r:
			r += clampi(fl[i] - r, -4, 4)
			since = 0
		out[i] = r
	return out
