class_name SculptBassesTerres
extends RefCounted
## Route B (J8-a v3) : un PAYS de collines, gorges, marais et ruines, traversé de gauche à droite.
## Le profil extérieur est une suite de grandes formes ; chacune propose une voie haute (à l'air
## libre) et une voie basse creusée dans sa masse (tunnel, gorge, caves).
## Géographie fixe : départ dans la plaine, vallée de l'aqueduc et sa fontaine au milieu, falaise
## maçonnée de sortie. Varient : choix, ordre, hauteur, largeur et intérieur des formes.
## Sous-sol du village, un par graine : caves, citerne maçonnée, cellier à deux étages, mine boisée, ou
## souterrain qui ressort dans la gorge ou le ravin voisin. Salles : galerie, cloche, gradin, piliers.

const H: int = 108
const BASE: int = 58

var s: TerrainSculptor
var g: TerrainGrid
var rng: RandomNumberGenerator
var x: int = 0
var r: int = BASE
var ops: Array[Callable] = []
var zones: Array[Rect2i] = []
var perches: Array[Vector2i] = []
var finds: Array[Vector2i] = []
var sources: Array[Vector2i] = []
var layout: Array[String] = []
## Outils : [nom, x0, x1] de chaque forme.
var spans: Array = []
var ch: int = 100
var under: String = "caves"
## Bout du souterrain du village, en attente de la gorge ou du ravin qui suit (colonne, rangée).
var tunnel := Vector2i(-1, -1)
## Nature de la dernière salle creusée : jamais deux fois la même de suite.
var last_hall: int = -1

## Outils : impose le premier relief (audit par forme).
static var force_form: String = ""

const FAMILY: Dictionary = {"colline": 0, "eperon": 0, "arche": 0, "gorge": 1, "ravin": 1, "marais": 2, "gradins": 3, "pitons": 3}
enum { GALERIE, CLOCHE, GRADIN, PILIERS }


static func run(plan: Dictionary, p_rng: RandomNumberGenerator) -> Dictionary:
	return SculptBassesTerres.new()._run(plan, p_rng)


func _run(plan: Dictionary, p_rng: RandomNumberGenerator) -> Dictionary:
	rng = p_rng
	s = TerrainSculptor.new(1400, H, plan["set"], rng)
	g = s.g
	# --- Choix des formes : les caves (trouvaille) sont toujours là, à une place variable ---
	var pool: Array[String] = ["colline", "gorge", "ravin", "marais", "gradins", "eperon", "pitons"]
	_shuffle(pool)
	if force_form != "":
		pool.erase(force_form)
		pool.push_front(force_form)
	# Jamais deux reliefs de la même famille dans le même pays.
	var forms: Array[String] = [pool[0]]
	for f0: String in pool:
		# Au plus un relief purement de surface : l'autre a toujours un dessous.
		if FAMILY[f0] != FAMILY[forms[0]] and (FAMILY[f0] < 2 or FAMILY[forms[0]] < 2):
			forms.append(f0)
			break
	under = ["caves", "citerne", "etages", "mine", "souterrain"][rng.randi_range(0, 4)]
	if under == "souterrain":
		# Le village surplombe une gorge ou un ravin : les caves y débouchent.
		var down: String = "gorge" if rng.randf() < 0.5 else "ravin"
		if not forms.has(down):
			forms[1 if FAMILY[forms[0]] != FAMILY[down] else 0] = down
		forms.insert(forms.find(down), "village")
		forms.insert(0 if forms[0] == "village" or rng.randf() < 0.4 else 3, "aqueduc")
	else:
		forms.insert(rng.randi_range(0, 2), "village")
		forms.insert(rng.randi_range(1, 2), "aqueduc")
	# 7b : deux grands massifs creusés sur plusieurs étages, au début et à la fin du pays ; ils remplacent
	# un des deux reliefs de surface (la carte reste de la même taille : coût d'habillage au chargement).
	for i0: int in forms.size():
		var fn: String = forms[i0]
		if fn != "village" and fn != "aqueduc" and not (under == "souterrain" and (fn == "gorge" or fn == "ravin")):
			forms.remove_at(i0)
			break
	forms.insert(0, "profondeurs")
	forms.append("profondeurs")
	_plain(rng.randi_range(14, 18), 0.0)
	var span_x0: int = x
	var span_name: String = "plaine"
	for f: String in forms:
		spans.append([span_name, span_x0, x])
		span_x0 = x
		span_name = f
		layout.append(f if f != "village" else "village (%s)" % under)
		match f:
			"colline": _hill()
			"gorge": _gorge()
			"ravin": _ravine()
			"marais": _marsh()
			"gradins": _terraces()
			"eperon": _spur()
			"arche": _arch()
			"pitons": _stacks()
			"village": _village()
			"aqueduc": _aqueduct()
			"profondeurs": _depths()
		if tunnel.x >= 0:
			continue  # la gorge ou le ravin commence au bord même du village
		_plain(rng.randi_range(5, 8), 0.0)
		# Dérive du pays : on ne revient jamais au même niveau.
		_scree(clampi(r + [-6, -5, -3, 3, 4, 5][rng.randi_range(0, 5)], BASE - 8, BASE + 5))
		_plain(rng.randi_range(8, 26), 0.75)  # entre deux formes : un sol qui ondule, jamais une règle
	spans.append([span_name, span_x0, x])
	span_x0 = x
	_tower()
	spans.append(["tour", span_x0, x])
	var w: int = x
	g = TerrainGrid.new(w, H, TerrainGrid.SOLID)
	g.style = plan["set"]
	g.origin = Vector2(0, 320 - BASE * 8)
	s.g = g
	s.surf.resize(w)
	s.rugged = rng.randf_range(0.6, 1.5)
	s.apply_surface()
	for op: Callable in ops:
		op.call()
	ops.clear()  # les fonctions retiennent l'objet
	s.stalactites(4, w - 4, BASE - 6, H - 4, 11, 0.06)
	s.cleanup()
	s.fill_slits()
	s.soften_mouths()
	s.open_sky()
	s.back_crags(20, w - 40, rng.randi_range(2, 5), rng.randi_range(8, 20))
	s.drop_back_scraps()
	var entry := s.feet(5, s.ground(5, BASE - 6))
	var exit := s.feet(w - 8, s.ground(w - 8, s.surf[w - 8] - 3))
	_shuffle_points()
	# Perchoirs éloignés d'au moins 100 cellules : jamais deux lanceurs sur la même forme.
	var lan: Array[Vector2] = []
	var taken: Array[Vector2i] = []
	for far: int in [100, 30]:
		for p: Vector2i in perches:
			var ok: bool = taken.size() < int(plan["spawns"]["lanceurs"])
			for q0: Vector2i in taken:
				ok = ok and absi(q0.x - p.x) >= far
			if ok:
				taken.append(p)
				lan.append(s.stand(p.x, p.y - 3))
	var fin: Array[Vector2] = []
	for f2: Vector2i in finds:
		fin.append(s.stand(f2.x, f2.y - 3))
	var src: Array[Vector2] = []
	for q: Vector2i in sources:
		src.append(s.stand(q.x, q.y - 3))
	return {"grid": g, "zones": zones, "path": [], "layout": {"formes": layout, "spans": spans},
		"spawns": {"entry": entry, "exit": exit, "grunts": s.place_grunts(int(plan["spawns"]["grunts"]), entry, exit),
			"lanceurs": lan, "trouvailles": fin, "sources": src}}


func _shuffle(a: Array[String]) -> void:
	for i: int in range(a.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: String = a[i]
		a[i] = a[j]
		a[j] = t


func _shuffle_points() -> void:
	for i: int in range(perches.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Vector2i = perches[i]
		perches[i] = perches[j]
		perches[j] = t


# --- Profil ------------------------------------------------------------------------------

func _plain(n: int, amount: float) -> void:
	if amount > 0.0 and n > 20:
		s.rolling(x, x + n, r, amount)
	else:
		s.flat(x, x + n, r)
	x += n


func _scree(to: int) -> void:
	x = s.scree(x, r, to)
	r = to


func _next_ch() -> int:
	ch += 7
	return ch


## Salle creusée de `a` à `b` (sol `row`, `height` rangées de roche disponibles au-dessus). `axes` : puits
## à laisser dégagés. La nature change d'une salle à l'autre.
func _hall(a: int, b: int, row: int, height: int, axes: Array[int], hl: float = 7.0, hr: float = 7.0) -> void:
	var c: int = _next_ch()
	var kind: int = rng.randi_range(0, 3)
	if kind == last_hall:
		kind = (kind + 1) % 4
	var top: float = maxf(7.0, height - 5.0)
	var cap: int = row - height + 3
	var bench := _bench_place(a, b, axes) if kind == GRADIN else Vector2i(-1, -1)
	if kind == GRADIN and (bench.x < 0 or top < 11.0):
		kind = PILIERS if last_hall != PILIERS else GALERIE
	if kind == CLOCHE and top < 10.0:
		kind = GALERIE
	last_hall = kind
	match kind:
		GALERIE:
			s.room(a, s.floor_profile(a, b, row, row, 6, 0.9), hl, minf(9.0, top), hr, c, 1.4, cap)
		CLOCHE:
			s.room(a, s.floor_profile(a, b, row, row, 9, 0.3), hl, minf(17.0, top), hr, c, 1.0, cap)
			s.stalactites(a + 4, b - 4, row - 20, row - 4, 11, 0.22)
		PILIERS:
			s.room(a, s.floor_profile(a, b, row, row, 8, 0.5), hl, minf(11.0, top), hr, c, 0.7, cap)
			_columns(a + 5, b - 5, row, axes)
		GRADIN:
			# Banquette rocheuse : deux niveaux de sol dans la même salle.
			s.room(a, s.floor_profile(a, b, row, row, 9, 0.0), hl, minf(14.0, top), hr, c, 1.0, cap)
			_bench(bench.x, bench.y, row, 4 if top < 13.0 else rng.randi_range(4, 6))


## Plus longue place libre loin des puits (et des bouts) pour une banquette d'au moins 18 cellules.
func _bench_place(a: int, b: int, axes: Array[int]) -> Vector2i:
	var best := Vector2i(-1, -1)
	var start: int = a + 6
	for cx: int in range(a + 6, b - 4):
		var free: bool = cx < b - 5
		for ax: int in axes:
			free = free and absi(ax - cx) > 16
		if not free:
			if cx - start >= 18 and cx - start > best.y - best.x:
				best = Vector2i(start, mini(cx - 1, start + 30))
			start = cx + 1
	return best


func _bench(x0: int, x1: int, row: int, up: int) -> void:
	for cx: int in range(x0, x1 + 1):
		var edge: int = mini(cx - x0, x1 - cx)
		var h: int = up if edge >= 4 else up / 2
		for y: int in range(row - h, row + 6):
			if y >= row and g.is_solid(cx, y):
				break
			if cx > 0 and cx < g.width - 1:
				g.set_cell(cx, y, TerrainGrid.SOLID)


## Colonnes naturelles en arrière-plan (on passe devant) : elles portent la voûte sans gêner.
func _columns(x0: int, x1: int, row: int, axes: Array[int]) -> void:
	var cx: int = x0 + rng.randi_range(0, 4)
	while cx < x1:
		var near: bool = false
		for ax: int in axes:
			near = near or absi(ax - cx) < 12
		if not near:
			var f: int = s.floor_near(cx, row)
			var top: int = f - 1
			while top > 1 and not g.is_solid(cx, top - 1) and f - top < 18:
				top -= 1
			if f - top < 18:
				for y: int in range(top, f):
					var t: float = absf(float(y) - (f + top) * 0.5) / maxf(1.0, (f - top) * 0.5)
					var half: int = 2 if t > 0.75 else 1
					for dx: int in range(-half + 1, half + 1):
						if not g.is_solid(cx + dx, y):
							g.supports[y * g.width + cx + dx] = TerrainGrid.SUPPORT_ROCK
		cx += rng.randi_range(9, 15)


## Ruines d'arrière-plan : fûts brisés, sans collision (silhouettes sur le ciel).
func _ruin_back(x0: int, n: int, row_at: int) -> void:
	for k: int in n:
		var cx: int = x0 + k * rng.randi_range(5, 8)
		var h: int = rng.randi_range(3, 11)
		for dx: int in 2:
			if cx + dx < 1 or cx + dx >= g.width - 1:
				continue
			for j: int in h - (1 if dx == 1 and h > 4 else 0):
				var y: int = s.surf[cx + dx] - 1 - j
				if g.in_bounds(cx + dx, y) and g.get_cell(cx + dx, y) == TerrainGrid.AIR and absi(y - row_at) < 16:
					g.supports[y * g.width + cx + dx] = TerrainGrid.SUPPORT_PILLAR


## Colline : un flanc en éboulis (on marche dessus, rien dessous) ou en falaise (on y entre). Les
## creux de la masse montent au sommet par une cheminée ; deux falaises = traversée complète.
func _hill() -> void:
	var left: bool = rng.randf() < 0.6
	_massif(rng.randi_range(19, 25), rng.randi_range(46, 62), left, not left or rng.randf() < 0.4, 0.9)


func _massif(height: int, pw: int, cliff_l: bool, cliff_r: bool, rough: float, soft_l: bool = true, soft_r: bool = true) -> void:
	var up: int = r - height
	var r0: int = r
	if cliff_l:
		r = up
	else:
		_scree(up)
	var t0: int = x
	_plain(pw, rough)
	# Le puits n'est pas toujours au milieu : la masse penche d'un côté.
	var xs: int = t0 + (pw / 2 if pw < 44 else clampi(roundi(pw * rng.randf_range(0.36, 0.64)), 20, pw - 20))
	perches.append(Vector2i(t0 + pw - 8, up - 3))
	var t1: int = x
	if cliff_r:
		r = r0
	else:
		_scree(r0)
	if not cliff_l and not cliff_r:
		return
	s.flat(xs - 15, xs + 16, up)
	s.pads.append(Vector3i(xs, up, r0))
	if cliff_l and soft_l:
		s.shoulder(t0, 1, up, xs - 16 - t0)
	if cliff_r and soft_r:
		s.shoulder(t1 - 1, -1, up, t1 - xs - 17)
	var a: int = t0 - 1 if cliff_l else xs - 7
	var b: int = t1 + 1 if cliff_r else xs + 7
	var foot: bool = cliff_l and cliff_r
	var first: int = 1 if cliff_l else -1
	ops.append(func() -> void:
		var c: int = _next_ch()
		s.gallery(a, r0, b, r0, 7.0, 8.0, c, 0.0)
		_hall(a + 5, b - 5, r0, height, [xs])
		s.shaft(xs, 18, s.floor_near(xs, up), s.floor_near(xs, r0), first, 0.0, c + 2, foot)
		if foot:
			_leg(t0, up, r0)
			_leg(t1 - 3, up, r0))
	zones.append(Rect2i(xs - 8, up - 8, 16, 12))
	if foot:
		zones.append(Rect2i(t1 - 10, r0 - 8, 6, 14))


## Piédroit rocheux en arrière-plan, sous un toit traversé de part en part : on passe devant.
func _leg(x0: int, up: int, row: int) -> void:
	for dx: int in 3:
		var y: int = row - 1 + (0 if g.is_solid(x0 + dx, row) else 1)
		while y > up:
			if not g.is_solid(x0 + dx, y):
				g.supports[y * g.width + x0 + dx] = TerrainGrid.SUPPORT_ROCK
			y -= 1


## Gorge : vallée encaissée à fond large (combat). Le flanc amont est un éboulis, ou une falaise dont
## la grotte remonte par un puits ; le flanc aval est un éboulis.
func _gorge() -> void:
	var from := tunnel
	tunnel = Vector2i(-1, -1)
	_plain(36, 0.0)
	var r0: int = r
	var low: int = r + (rng.randi_range(16, 19) if from.x >= 0 else rng.randi_range(12, 17))
	var xc: int = x - 18
	var cliff: bool = from.x >= 0 or rng.randf() < 0.75
	if cliff:
		s.pads.append(Vector3i(xc, r0, low))
		r = low
	else:
		_scree(low)
	var f0: int = x
	_plain(rng.randi_range(36, 48), 0.6)
	_scree(r0 + rng.randi_range(-4, 4))
	if not cliff:
		return
	ops.append(func() -> void:
		var c: int = _next_ch()
		s.gallery(xc - 9, low, f0 + 1, low, 7.0, 9.0, c, 0.0)
		if from.x >= 0:
			s.gallery(from.x, from.y, xc - 6, low, 7.0, 9.0, c + 2, 0.6)
		s.shaft(xc, 18, s.floor_near(xc, r0), s.floor_near(xc, low), -1, 0.0, c + 1, from.x >= 0))
	zones.append(Rect2i(xc + 13, r0 - 8, 4, 20))


## Ravin à pic : deux éperons rocheux se font presque face (saut), le fond ressort par une grotte
## et une cheminée sur l'autre rive.
func _ravine() -> void:
	var from := tunnel
	tunnel = Vector2i(-1, -1)
	var low: int = r + (rng.randi_range(16, 18) if from.x >= 0 else rng.randi_range(14, 17))
	var r0: int = r
	if from.x >= 0:
		_plain(16, 0.0)
	var a: int = x
	var gap: int = rng.randi_range(26, 32)
	s.flat(x, x + gap, low)
	x += gap
	var b: int = x
	_plain(48, 0.0)
	var xc: int = b + 24
	s.pads.append(Vector3i(xc, r0, low))
	var mid: int = (a + b) / 2 + rng.randi_range(-3, 3)
	ops.append(func() -> void:
		_spur_rock(a, 1, r0, mid - 3 - a)
		_spur_rock(b - 1, -1, r0, b - 1 - (mid + 2))
		var c: int = _next_ch()
		if from.x >= 0:
			s.gallery(from.x, from.y, a + 1, low, 7.0, 9.0, c + 5, 0.6)
		s.gallery(b - 2, low, b + 12, low, 7.0, 8.0, c, 0.0)
		s.room(b + 10, s.floor_profile(b + 10, xc + 11, low, low, 8, 0.0), 8.0, 9.0, 6.0, c + 1)
		s.shaft(xc, 18, s.floor_near(xc, r0), s.floor_near(xc, low), 1, 0.0, c + 2))
	perches.append(Vector2i(b + 4, r0))
	zones.append(Rect2i(mid - 4, r0 - 6, 8, 10))
	zones.append(Rect2i(b + 2, r0 - 6, 6, 10))


## Éperon en encorbellement : mince au bout, très épais à la paroi.
func _spur_rock(x0: int, d: int, row: int, length: int) -> void:
	for i: int in length:
		var from_tip: int = length - 1 - i
		var th: int = 2 + from_tip * from_tip / 14 + roundi(s.noise(x0 + i, 3.0, 5) * 0.8)
		for j: int in clampi(th, 2, 7):
			g.set_cell(x0 + d * i, row + j, TerrainGrid.SOLID)


## Marais : cuvette, îlots inégaux et fosses de ronces (sauts courts).
func _marsh() -> void:
	var r0: int = r
	_scree(r + rng.randi_range(5, 8))
	for i: int in rng.randi_range(2, 4):
		_plain(rng.randi_range(7, 14), 0.0)
		var w: int = rng.randi_range(3, 5)
		# Fosse creusée sous le PLUS BAS des deux bords : les ronces n'affleurent jamais le sol voisin.
		var next_r: int = clampi(r + rng.randi_range(-2, 2), r0 + 4, r0 + 9)
		var deep: int = maxi(r, next_r) + 3
		s.flat(x, x + w, deep)
		var px: int = x
		var pr: int = deep - 1
		ops.append(func() -> void:
			for k: int in w:
				g.set_cell(px + k, pr, TerrainGrid.HAZARD))
		x += w
		r = next_r
	_plain(8, 0.0)
	_scree(r0 + rng.randi_range(-2, 2))


## Arche effondrée : une masse traversée de part en part par une haute ouverture où l'on voit le ciel ;
## la voûte s'est rompue au milieu, l'éboulis qui en reste mène sur ses deux moitiés.
func _arch() -> void:
	var height: int = rng.randi_range(19, 20)
	var up: int = r - height
	var r0: int = r
	var a: int = x
	r = up
	_plain(rng.randi_range(76, 84), 0.0)
	r = r0
	var b: int = x
	var mid: int = (a + b) / 2 + rng.randi_range(-5, 5)
	s.shoulder(a, 1, up, 9)
	s.shoulder(b - 1, -1, up, 9)
	perches.append(Vector2i(mid + (17 if rng.randf() < 0.5 else -17), up))
	ops.append(func() -> void:
		var c: int = _next_ch()
		for cx: int in range(a - 3, b + 3):
			var t: float = absf(cx - (a + b) * 0.5) / ((b - a) * 0.5)
			# Intrados : haut au milieu, retombant vers les pieds.
			var thick: int = 3 + roundi(minf(1.0, t * t * t) * 6.0 + absf(s.noise(cx, 5.0, c)) * 1.4)
			for y: int in range(up + thick, r0):
				if cx > 0 and cx < g.width - 1:
					g.set_cell(cx, y, TerrainGrid.AIR)
					# Piédroits et piles lus à l'arrière ; ailleurs, le jour.
					var leg: bool = (t > 0.74 - 0.1 * float(y - up) / height and t < 0.99) or (absf(cx - mid) > 12.0 and absf(cx - mid) < 16.0 + s.noise(y, 4.0, c + 1) * 2.0)
					g.set_back(cx, y, TerrainGrid.BACK_SKY)
					if leg:
						g.supports[y * g.width + cx] = TerrainGrid.SUPPORT_ROCK
		for cx2: int in range(mid - 12, mid + 13):
			for y2: int in range(up - 2, r0):
				g.set_cell(cx2, y2, TerrainGrid.AIR)
				g.set_back(cx2, y2, TerrainGrid.BACK_SKY)
				g.supports[y2 * g.width + cx2] = TerrainGrid.SUPPORT_NONE
		s.mound(mid, r0, 12 - (8 if (height - 5) % 3 == 0 else 0), height - 5))
	zones.append(Rect2i(a + 8, r0 - 6, 6, 9))


## Pitons : chaos de buttes tronquées de hauteurs inégales, séparées par des couloirs étroits ; on
## saute de tête en tête ou l'on passe au fond.
func _stacks() -> void:
	var r0: int = r
	_plain(4, 0.0)
	var n: int = rng.randi_range(3, 4)
	var prev: int = 0
	for i: int in n:
		var h: int = [4, 5, 8, 9][rng.randi_range(0, 3)]
		if h == prev:
			h = 13 - h
		prev = h
		# Gradin d'approche, tête, gradin de descente : jamais plus de 5 rangées d'un coup.
		if h > 5:
			r = r0 - rng.randi_range(4, 5)
			_plain(rng.randi_range(4, 6), 0.0)
		r = r0 - h
		_plain(rng.randi_range(7, 13), 0.0)
		if i == n / 2:
			perches.append(Vector2i(x - 4, r))
		if h > 5:
			r = r0 - rng.randi_range(4, 5)
			_plain(rng.randi_range(4, 6), 0.0)
		r = r0
		_plain(rng.randi_range(6, 10), 0.0)


## Gradins : longue montée puis longue descente en replats larges et inégaux.
func _terraces() -> void:
	var r0: int = r
	for i: int in 3:
		r -= rng.randi_range(3, 5)
		_plain(rng.randi_range(8, 20), 0.0)
	var top: int = r
	perches.append(Vector2i(x - 4, top))
	for j: int in 2:
		r += rng.randi_range(2, 5)
		_plain(rng.randi_range(8, 20), 0.0)
	var edge: int = x
	r = r0 + rng.randi_range(-2, 2)
	var rr: int = r
	if rr - s.surf[edge - 1] < 5 or rr - top < 12:
		_scree(rr)
		return
	var shelf: int = s.surf[edge - 1]
	# Abri sous roche ouvert côté aval, sous le dernier replat.
	if rr - shelf >= 9:
		ops.append(func() -> void:
			s.room(edge - 22, s.floor_profile(edge - 22, edge + 1, rr, rr, 8, 0.0), 2.0, float(mini(8, rr - shelf - 4)), 6.0, _next_ch()))


## Éperon : falaise franche barrant la plaine ; on y entre, une cheminée mène au sommet, et une
## galerie peut traverser toute la masse.
func _spur() -> void:
	var up: int = r - rng.randi_range(13, 17)
	var r0: int = r
	var a: int = x
	var pw: int = rng.randi_range(58, 68)
	r = up
	_plain(pw, 0.0)
	var xs: int = a + 24
	s.shoulder(a, 1, up, 8)
	s.pads.append(Vector3i(xs, up, r0))
	perches.append(Vector2i(x - 8, up))
	var lower: int = r0 + rng.randi_range(-2, 2)
	var through: bool = rng.randf() < 0.65
	if rng.randf() < 0.5:
		_scree(lower)
	else:
		r = lower
	var b: int = x
	ops.append(func() -> void:
		var c: int = _next_ch()
		s.gallery(a - 1, r0, a + 12, r0, 7.0, 8.0, c, 0.0)
		_hall(a + 10, a + 42, r0, r0 - up, [xs], 8.0, 7.0)
		if through:
			s.gallery(a + 38, r0, b + 1, lower, 7.0, 10.0, c + 2, 0.5)
		s.shaft(xs, 18, s.floor_near(xs, up), s.floor_near(xs, r0), 1, 0.0, c + 3, true))
	zones.append(Rect2i(a + 46, r0 - 10, 8, 14))
	zones.append(Rect2i(a + 44, up - 6, 10, 8))


## Profondeurs (7b) : un haut massif, traversé au pied par une galerie (c'est le chemin), coiffé d'un
## plateau que l'on gagne par un puits. Dessous, DEUX étages de plus en plus étroits, chacun relié à
## celui du dessus par deux puits (deux façons de monter ou descendre = boucles) : salles de combat
## longues et planes, lancers en embuscade. Tout est taillé dans la roche : aucune planche, aucun pont.
func _depths() -> void:
	var r0: int = r
	var pw: int = rng.randi_range(150, 166)
	var a: int = x
	_massif(rng.randi_range(24, 27), pw, true, true, 0.5, true, true)
	var b: int = x
	var t1: int = r0 + rng.randi_range(13, 14)
	var t2: int = t1 + rng.randi_range(13, 14)
	var xa: int = a + 22
	var xb: int = b - 24
	var xc: int = a + 58 + rng.randi_range(0, 4)
	var xd: int = b - 60 - rng.randi_range(0, 4)
	s.pads.append(Vector3i(xa, r0, t1))
	s.pads.append(Vector3i(xb, r0, t1))
	s.pads.append(Vector3i(xc, t1, t2))
	s.pads.append(Vector3i(xd, t1, t2))
	perches.append(Vector2i((xa + xc) / 2 + 2, t1))
	perches.append(Vector2i((xc + xd) / 2, t2))
	ops.append(func() -> void:
		var c: int = _next_ch()
		var cap1: int = r0 + 6
		var cap2: int = t1 + 6
		s.room(xa - 10, s.floor_profile(xa - 10, xb + 10, t1, t1, 9, 0.3), 8.0, 9.0, 8.0, c, 0.6, cap1)
		s.room(xc - 10, s.floor_profile(xc - 10, xd + 10, t2, t2, 9, 0.3), 8.0, 9.0, 8.0, c + 3, 0.6, cap2)
		s.shaft(xa, 18, s.floor_near(xa, r0), s.floor_near(xa, t1), 1, 0.0, c + 5, true)
		s.shaft(xb, 18, s.floor_near(xb, r0), s.floor_near(xb, t1), -1, 0.0, c + 6, true)
		s.shaft(xc, 18, s.floor_near(xc, t1), s.floor_near(xc, t2), -1, 0.0, c + 7, true)
		s.shaft(xd, 18, s.floor_near(xd, t1), s.floor_near(xd, t2), 1, 0.0, c + 8, true))
	zones.append(Rect2i((xa + xb) / 2 - 8, r0 - 8, 16, 12))
	zones.append(Rect2i((xa + xb) / 2 - 8, t1 - 8, 16, 12))


## Village en ruine : ce qu'il y a dessous dépend de `under` (toujours deux puits et la trouvaille).
func _village() -> void:
	match under:
		"etages": _cellars()
		"mine": _mine()
		_: _caves()


## Caves (une grande salle), citerne (salle maçonnée à piliers), ou caves ouvertes sur un souterrain.
func _caves() -> void:
	var r0: int = r
	var low: int = r + rng.randi_range(17, 20)
	var a: int = x
	var w: int = rng.randi_range(78, 98)
	_plain(w, 0.0)
	var x1: int = a + 16
	var x2: int = a + w - 18
	s.pads.append(Vector3i(x1, r0, low))
	s.pads.append(Vector3i(x2, r0, low))
	var left: bool = under == "souterrain" or rng.randf() < 0.5
	var vault: bool = under == "citerne"
	var open: bool = under == "souterrain"
	if open:
		tunnel = Vector2i(x2 + 7, low)
	ops.append(func() -> void:
		var c: int = _next_ch()
		if vault:
			_cistern(x1 - 10, x2 + 10, low, mini(13, low - r0 - 4), [x1, x2])
		else:
			_hall(x1 - 10, x2 + 10, low, low - r0, [x1, x2], 8.0, 8.0)
		_nook(x1 - 8 if left else x2 + 8, -1 if left else 1, low, c + 1)
		s.shaft(x1, 18, s.floor_near(x1, r0), s.floor_near(x1, low), 1 if left else -1, 0.0, c + 3, left)
		s.shaft(x2, 18, s.floor_near(x2, r0), s.floor_near(x2, low), 1 if left else -1, 0.0, c + 4, not left or open)
		if vault:
			# Appareil : murs, voûtes et marches de la citerne (après les puits, qui y posent leurs buttes).
			for cx2: int in range(x1 - 13, x2 + 14):
				for y2: int in range(r0 + 3, low + 3):
					if g.in_bounds(cx2, y2) and g.is_solid(cx2, y2):
						g.mat[y2 * g.width + cx2] = TerrainGrid.MAT_MASONRY
		_houses(x1 + 14, x2 - 14, r0))
	zones.append(Rect2i(x1 + 15, r0 - 12, 12, 14))


## Trouvaille au fond d'un boyau.
func _nook(ax: int, d: int, row: int, c: int) -> void:
	var ar: int = s.floor_near(ax, row)
	s.gallery(ax, ar, ax + d * 8, ar, 6.5, 7.0, c, 0.0)
	var e: int = ax + d * 19
	if d > 0:
		s.room(ax + 7, s.floor_profile(ax + 7, e, ar, ar, 6, 0.0), 7.0, 8.0, 3.0, c + 1)
	else:
		s.room(e, s.floor_profile(e, ax - 7, ar, ar, 6, 0.0), 3.0, 8.0, 7.0, c + 1)
	finds.append(Vector2i(ax + d * 14, ar))


## Citerne : sol plat, voûtes maçonnées régulières sur piliers (arrière-plan), murs appareillés.
func _cistern(x0: int, x1: int, row: int, h: int, axes: Array[int]) -> void:
	var span: int = rng.randi_range(12, 15)
	for cx: int in range(x0, x1 + 1):
		var k: float = absf(float(posmod(cx - x0, span)) / span - 0.5) * 2.0  # 0 au milieu de l'arc, 1 au pilier
		var rise: int = maxi(8, h - roundi(k * k * 4.0))
		for y: int in range(row - rise, row):
			s.carve(cx, y)
	var px: int = x0 + span
	while px < x1 - 4:
		var near: bool = false
		for ax: int in axes:
			near = near or absi(ax - px) < 13
		if not near:
			for dx: int in [0, 1]:
				for y3: int in range(row - h, row):
					if not g.is_solid(px + dx, y3):
						g.supports[y3 * g.width + px + dx] = TerrainGrid.SUPPORT_PILLAR
		px += span


## Cellier à deux étages : un puits mène au niveau haut, un puits intérieur au niveau bas, un troisième
## remonte au jour plus loin.
func _cellars() -> void:
	var r0: int = r
	var up: int = r0 + rng.randi_range(12, 13)
	var low: int = up + rng.randi_range(11, 13)
	var a: int = x
	var x1: int = a + 17
	var x2: int = x1 + rng.randi_range(38, 44)
	var x3: int = x2 + rng.randi_range(38, 44)
	_plain(x3 + 18 - a, 0.0)
	s.pads.append(Vector3i(x1, r0, up))
	s.pads.append(Vector3i(x2, up, low))
	s.pads.append(Vector3i(x3, r0, low))
	ops.append(func() -> void:
		var c: int = _next_ch()
		s.room(x1 - 10, s.floor_profile(x1 - 10, x2 + 11, up, up, 8, 0.0), 7.0, float(up - r0 - 4), 7.0, c, 0.5)
		_hall(x2 - 10, x3 + 10, low, low - up + 3, [x2, x3], 7.0, 7.0)
		_nook(x2 - 8, -1, low, c + 1)
		s.shaft(x1, 18, s.floor_near(x1, r0), s.floor_near(x1, up), -1, 0.0, c + 3)
		s.shaft(x2, 18, s.floor_near(x2, up), s.floor_near(x2, low), 1, 0.0, c + 4, true)
		s.shaft(x3, 18, s.floor_near(x3, r0), s.floor_near(x3, low), 1, 0.0, c + 5)
		_houses(x1 + 16, x3 - 16, r0))
	zones.append(Rect2i(x2 - 6, r0 - 12, 12, 14))


## Mine boisée : une longue galerie étayée, creusée en cuvette sous le village, deux puits aux bouts.
func _mine() -> void:
	var r0: int = r
	var low: int = r0 + rng.randi_range(13, 15)
	var a: int = x
	var x1: int = a + 17
	var x2: int = x1 + rng.randi_range(84, 98)
	_plain(x2 + 18 - a, 0.0)
	s.pads.append(Vector3i(x1, r0, low))
	s.pads.append(Vector3i(x2, r0, low))
	var dip: int = low + rng.randi_range(6, 10)
	var m0: int = x1 + 17
	var mx: int = (x1 + x2) / 2 + rng.randi_range(-8, 8)
	var m1: int = x2 - 17
	var left: bool = rng.randf() < 0.5
	ops.append(func() -> void:
		var c: int = _next_ch()
		var fl := TerrainSculptor.joined(s.floor_profile(x1 - 10, m0, low, low, 6, 0.0), s.floor_profile(m0 + 1, mx, low, dip, 5, 0.0))
		fl = TerrainSculptor.joined(fl, s.floor_profile(mx + 1, m1, dip, low, 5, 0.0))
		fl = TerrainSculptor.joined(fl, s.floor_profile(m1 + 1, x2 + 10, low, low, 6, 0.0))
		s.room(x1 - 10, fl, 7.0, 8.5, 7.0, c, 0.8)
		_nook(x1 - 8 if left else x2 + 8, -1 if left else 1, low, c + 1)
		s.shaft(x1, 18, s.floor_near(x1, r0), s.floor_near(x1, low), 1 if left else -1, 0.0, c + 3, left)
		s.shaft(x2, 18, s.floor_near(x2, r0), s.floor_near(x2, low), 1 if left else -1, 0.0, c + 4, not left)
		# Étais : cadres tous les 8 à 11 pas (décor), jamais dans un puits.
		var px: int = x1 + 13
		while px < x2 - 13:
			var f: int = s.floor_near(px, low)
			var y: int = f - 1
			while y > 1 and not g.is_solid(px, y) and f - y < 13:
				g.supports[y * g.width + px] = TerrainGrid.SUPPORT_POST
				y -= 1
			px += rng.randi_range(8, 11)
		_houses(x1 + 16, x2 - 16, r0))
	zones.append(Rect2i((x1 + x2) / 2 - 6, r0 - 12, 12, 14))


## Bâtiments en ruine répartis entre deux puits : maisons, tour éventrée, colonnade d'arrière-plan.
func _houses(x0: int, x1: int, row: int) -> void:
	var at: int = x0
	var last: int = -1
	while at + 15 <= x1:
		var kind: int = rng.randi_range(0, 2)
		if kind == last:
			kind = (kind + 1) % 3
		last = kind
		match kind:
			0:
				_house(at, row)
				at += 15
			1:
				_ruined_tower(at + 1, row)
				at += 13
			2:
				_ruin_back(at, rng.randi_range(2, 3), row)
				at += 18
		at += rng.randi_range(5, 10)


## Tour éventrée : deux pans de mur inégaux, maçonnés depuis le sol, en degrés ; ouverte sur le ciel.
## Les hauts de murs ne tiennent plus qu'en silhouettes d'arrière-plan.
func _ruined_tower(x0: int, row: int) -> void:
	var w: int = 11
	for side: int in 2:
		var h: int = rng.randi_range(5, 8)
		for i: int in 3:
			var cx: int = x0 + (i if side == 0 else w - 1 - i)
			var top: int = maxi(3, h - i * rng.randi_range(1, 2))
			for j: int in top:
				_brick(cx, row - 1 - j)
			if i == 1:
				for j2: int in range(top, h + 7):
					if g.get_cell(cx, row - 1 - j2) == TerrainGrid.AIR:
						g.supports[(row - 1 - j2) * g.width + cx] = TerrainGrid.SUPPORT_PILLAR
	# Paroi du fond, crevée en diagonale (silhouette).
	for i2: int in range(3, w - 3):
		for j3: int in maxi(3, 11 - i2):
			if g.get_cell(x0 + i2, row - 1 - j3) == TerrainGrid.AIR:
				g.supports[(row - 1 - j3) * g.width + x0 + i2] = TerrainGrid.SUPPORT_PILLAR


## Maison effondrée : deux pans de mur maçonnés posés sur le sol (jamais en l'air), un éboulis entre eux
## par où l'on monte ; les linteaux brisés ne subsistent qu'en silhouettes d'arrière-plan.
func _house(x0: int, row: int) -> void:
	var w: int = 15
	var hl: int = rng.randi_range(4, 7)
	var hr: int = rng.randi_range(3, 6)
	for i: int in w:
		var wall_h: int = 0
		if i < 3:
			wall_h = hl - (1 if i == 2 else 0)
		elif i >= w - 3:
			wall_h = hr - (1 if i == w - 3 else 0)
		for j: int in wall_h:
			_brick(x0 + i, row - 1 - j)
		# Jambage et linteau en silhouette (décor, sans collision).
		if i < 2 or i >= w - 2:
			for j2: int in range(wall_h, 10):
				if g.get_cell(x0 + i, row - 1 - j2) == TerrainGrid.AIR:
					g.supports[(row - 1 - j2) * g.width + x0 + i] = TerrainGrid.SUPPORT_PILLAR
	# Éboulis intérieur : marches de 2 puis 4 rangées, rattachées au sol.
	for k: int in 5:
		for j3: int in (2 if k < 2 else 4):
			_brick(x0 + 5 + k, row - 1 - j3)


func _brick(cx: int, cy: int) -> void:
	if g.in_bounds(cx, cy):
		g.set_cell(cx, cy, TerrainGrid.SOLID)
		g.mat[cy * g.width + cx] = TerrainGrid.MAT_MASONRY


## Vallée de l'aqueduc (repère fixe) : deux massifs reliés par le tablier (voie haute) ; leurs grottes
## s'ouvrent sur la vallée et sa fontaine (voie basse).
func _aqueduct() -> void:
	var r0: int = r
	var ah: int = rng.randi_range(20, 22)
	var up: int = r - ah
	_massif(ah, rng.randi_range(36, 42), rng.randf() < 0.5, true, 0.0, true, false)
	var v0: int = x
	var vw: int = rng.randi_range(46, 58)
	s.rolling(x, x + vw, r0, 0.6)
	x += vw
	var v1: int = x
	_massif(ah, rng.randi_range(36, 42), true, rng.randf() < 0.5, 0.0, false, true)
	var hole: int = v0 + rng.randi_range(14, vw - 20)
	# Brèche à sauter, ou tablier effondré d'un côté (il faut redescendre dans la vallée).
	# Tablier entier (pont de roche maçonnée rattaché aux deux massifs), ou effondré : il ne reste que
	# deux moignons collés aux massifs, on redescend dans la vallée.
	var hole_w: int = 0 if rng.randf() < 0.5 else v1 - v0
	sources.append(Vector2i(v0 + vw / 2, r0 - 4))
	# Portée des arches et état des piles varient d'une graine à l'autre.
	var span: int = rng.randi_range(9, 15)
	var ruined: float = rng.randf_range(0.0, 0.6)
	ops.append(func() -> void:
		for cx: int in range(v0, v1):
			if hole_w > 0 and cx - v0 >= 10 and v1 - cx > 10:
				continue
			# Arcs : le tablier s'épaissit vers chaque pile.
			var k: int = posmod(cx - v0, span)
			var d: int = mini(k, span - k)
			var th: int = 3 + (2 if d <= 1 else 1 if d <= 3 else 0)
			for j: int in th:
				_brick(cx, up + j)
			if d == 0 and cx > v0:
				# Pile entière, ou ruinée (moignon au sol) : de loin, l'ouvrage n'est jamais le même.
				var stump: bool = s.noise(cx, 1.0, 640) * 0.5 + 0.5 < ruined
				for y: int in range(up + th if not stump else s.surf[cx] - rng.randi_range(2, 5), s.surf[cx]):
					if not g.is_solid(cx, y):
						g.supports[y * g.width + cx] = TerrainGrid.SUPPORT_PILLAR)
	zones.append(Rect2i(v0 + 4, up - 6, 8, 8))
	zones.append(Rect2i(v0 + 4, r0 - 8, 8, 11))


## Falaise maçonnée de sortie (repère fixe) : poterne, puits intérieur, terrasse haute.
func _tower() -> void:
	if rng.randf() < 0.5:
		_keep()
		return
	layout.append("poterne")
	var r0: int = r
	var up: int = r - rng.randi_range(16, 19)
	var a: int = x
	r = up
	_plain(62, 0.0)
	var xs: int = a + 22
	s.shoulder(a, 1, up, 6)
	s.pads.append(Vector3i(xs, up, r0))
	ops.append(func() -> void:
		var c: int = _next_ch()
		s.gallery(a - 2, r0, a + 14, r0, 7.0, 8.0, c, 0.0)
		s.room(a + 12, s.floor_profile(a + 12, xs + 9, r0, r0, 8, 0.0), 8.0, 9.0, 6.0, c + 1)
		s.shaft(xs, 18, s.floor_near(xs, up), s.floor_near(xs, r0), 1, 0.0, c + 2)
		for cx: int in range(a, a + 44):
			for y: int in range(up, r0):
				if g.is_solid(cx, y):
					g.mat[y * g.width + cx] = TerrainGrid.MAT_MASONRY)


## Variante : enceinte à ciel ouvert — rempart crénelé percé d'une porte, cour, puis grands degrés
## maçonnés jusqu'à la terrasse de sortie. Passé la porte, on peut aussi prendre le chemin de ronde.
func _keep() -> void:
	layout.append("enceinte")
	var r0: int = r
	var up: int = r - rng.randi_range(16, 19)
	var a: int = x
	var wall_top: int = up + rng.randi_range(0, 3)
	var ww: int = rng.randi_range(14, 18)
	s.flat(x, x + ww, wall_top)
	x += ww
	var yard: int = rng.randi_range(22, 30)
	_plain(yard, 0.0)
	var at: int = x
	# Degrés : le premier, large, sert de palier.
	while r > up:
		r = maxi(up, r - rng.randi_range(3, 5))
		_plain(rng.randi_range(9, 14) if rng.randf() < 0.3 else rng.randi_range(4, 6), 0.0)
	var b: int = x
	_plain(40, 0.0)
	ops.append(func() -> void:
		# Ouvrage : l'érosion des à-pics ne le touche pas.
		for ex: int in range(a - 6, a + ww + 6):
			for ey: int in range(wall_top, r0):
				var inside: bool = ex >= a and ex < a + ww
				g.set_cell(ex, ey, TerrainGrid.SOLID if inside else TerrainGrid.AIR)
				g.set_back(ex, ey, TerrainGrid.BACK_CAVE if inside else TerrainGrid.BACK_SKY)
		for cx: int in range(a, a + ww):
			for y: int in range(r0 - 7, r0):
				g.set_cell(cx, y, TerrainGrid.AIR)
				g.set_back(cx, y, TerrainGrid.BACK_SKY)  # porte : on voit le jour de la cour
			# Créneaux : redents de deux rangées, mâchicoulis en ressaut côté plaine.
			if posmod(cx - a, 4) >= 2 and cx > a:
				g.set_cell(cx, wall_top, TerrainGrid.AIR)
				g.set_back(cx, wall_top, TerrainGrid.BACK_SKY)
		for j: int in 4:
			_brick(a - 1, wall_top + j)
			_brick(a + ww, wall_top + j)
		for jamb: int in [a + 1, a + ww - 2]:
			for y2: int in range(r0 - 7, r0):
				g.supports[y2 * g.width + jamb] = TerrainGrid.SUPPORT_PILLAR
		for cx2: int in range(a, b + 12):
			for y3: int in range(wall_top - 1, r0 + 2):
				if g.is_solid(cx2, y3) and y3 < r0 + 2:
					g.mat[y3 * g.width + cx2] = TerrainGrid.MAT_MASONRY
		# Fût de tour brisé dans la cour (arrière-plan).
		var tx: int = a + ww + 7
		for i: int in 8:
			for y4: int in range(r0 - 15 + absi(i - 3) * 2 + (i % 3), r0):
				if not g.is_solid(tx + i, y4):
					g.supports[y4 * g.width + tx + i] = TerrainGrid.SUPPORT_PILLAR)
	perches.append(Vector2i(at + 6, r0 - 4))
