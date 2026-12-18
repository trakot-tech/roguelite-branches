extends RefCounted
## Margelle et décor du puits du Refuge (port du prototype de GPT de Bobby, handoff 2026-12-17 : bourg_margelle.gd + draw_lip de bourg_puits.gd).
## Tout est dessiné en pixels entiers autour de l'axe du puits (x, sol y 300) ; `c` est le CanvasItem qui dessine
## (type Object pour que la prévisualisation hors moteur puisse fournir un faux canevas).
## Trois temps : back_static (arrière, immobile), back_anim (flammes, eau du seau, lueurs) et front (devant le héros).

const GLOW: Texture2D = preload("res://art/refuge/puits_lueur.png")


static func _stone(c: Object, o: Vector2, coords: Array, col: String) -> void:
	var points := PackedVector2Array()
	for p: Array in coords:
		points.append(o + Vector2(p[0], p[1]))
	c.draw_colored_polygon(points, Color(col))


static func _b(c: Object, o: Vector2, x: float, y: float, w: float, h: float, col: String) -> void:
	c.draw_rect(Rect2(o.x + x, o.y + y, w, h), Color(col))


## Arrière du puits : poteaux, auvent de tuiles, seau, lanternes éteintes (sans flamme), anneau de pierre.
static func back_static(c: Object, x: float) -> void:
	var o := Vector2(x, 300.0)
	_stone(c, o, [[-57, 1], [-46, -6], [43, -6], [57, 0], [49, 5], [-53, 5]], "#23212c")
	for side: int in [-1, 1]:
		var px: float = side * 45.0
		_b(c, o, px - 5, -101, 10, 102, "#28202a")
		_b(c, o, px - 4, -101, 6, 96, "#79554a")
		_b(c, o, px - 3, -100, 2, 86, "#bd8662")
		_b(c, o, px + 2, -100, 2, 81, "#523a3a")
		for y: int in [-88, -74, -61, -45]:
			_b(c, o, px - 3 + float((y * 7) % 3), y, 1, 7, "#4c3434")
		_b(c, o, px - 7, -53, 12, 4, "#342e37")
		_b(c, o, px - 6, -53, 2, 1, "#a4a19b")
	_stone(c, o, [[-58, -99], [-46, -109], [-28, -121], [-2, -125], [24, -122], [43, -112], [57, -100], [53, -94], [-52, -96]], "#251f2c")
	for row: int in range(5):
		var yy: float = -124.0 + row * 6.0
		var extent: float = [11.0, 24.0, 34.0, 44.0, 53.0][row]
		var left: float = -extent - 2.0
		_b(c, o, left, yy, extent * 2.0 + 2.0, 6, "#65413d")
		for i: int in range(14):
			var xx: float = left + float(i * 8 + (row % 2) * 3)
			if xx >= extent - 3.0:
				break
			var w: float = minf(7.0, extent - xx)
			var col: String = ["#8e6253", "#81554c", "#a6765e", "#77504b", "#976957"][(i * 3 + row * 7) % 5]
			_b(c, o, xx, yy + 1, w, 4, col)
			_b(c, o, xx + 1, yy + 1, w - 1, 1, "#af7c64")
	_b(c, o, -53, -96, 106, 4, "#4d3838")
	_b(c, o, -49, -96, 98, 1, "#ac7859")
	_b(c, o, -18, -89, 38, 5, "#362730")
	_b(c, o, -15, -89, 31, 2, "#a27350")
	_b(c, o, 12, -83, 2, 40, "#645146")
	_b(c, o, 12, -82, 1, 39, "#bd976b")
	_stone(c, o, [[6, -42], [8, -47], [15, -49], [20, -46], [22, -41], [20, -40], [17, -45], [13, -46], [9, -44], [8, -40]], "#54433f")
	_stone(c, o, [[4, -43], [23, -43], [21, -34], [18, -31], [9, -31], [6, -34]], "#614a42")
	_b(c, o, 6, -42, 15, 3, "#314e5b")
	_b(c, o, 8, -42, 12, 1, "#86afa8")
	_b(c, o, 5, -39, 18, 2, "#a2876c")
	_b(c, o, 9, -35, 1, 3, "#93755d")
	_b(c, o, 19, -37, 1, 4, "#3e2e32")
	_b(c, o, 8, -33, 12, 1, "#ac8a65")
	for px: float in [-38.0, 38.0]:
		_b(c, o, px - 2, -72, 4, 8, "#2b262d")
		_b(c, o, px - 4, -68, 8, 7, "#3d3133")
		_b(c, o, px - 2, -67, 4, 4, "#e7a458")
	_stone(c, o, [[-47, -25], [-37, -33], [-21, -38], [21, -38], [38, -33], [48, -25], [43, -18], [25, -12], [-28, -12], [-47, -18]], "#777376")
	_stone(c, o, [[-39, -25], [-29, -31], [-15, -34], [19, -34], [33, -30], [39, -25], [31, -19], [16, -17], [-19, -17], [-33, -20]], "#15111d")
	_stone(c, o, [[-32, -25], [-23, -28], [-14, -28], [15, -29], [27, -26], [32, -23], [21, -17], [-20, -17], [-32, -21]], "#201925")
	for side: int in [-1, 1]:
		_stone(c, o, [[24 * side, -29], [35 * side, -31], [44 * side, -27], [48 * side, -24], [41 * side, -19], [29 * side, -20], [23 * side, -24]], "#958784")
		_b(c, o, side * 33.0 - 6, -27, 12, 1, "#c0a08a")
		_b(c, o, side * 33.0 - 3, -24, 8, 1, "#756765")
	for i: int in range(7):
		var xx: float = -31.0 + i * 10.0
		_b(c, o, xx, -35.0 - float(i in [2, 3, 4]) * 2.0, 5, 1, "#ae9181")


## Parties vivantes de l'arrière : eau du seau, flamme des deux torchères, lueur chaude de chaque torchère.
static func back_anim(c: Object, x: float, time: float) -> void:
	var o := Vector2(x, 300.0)
	_b(c, o, 11.0 + roundf(sin(time * 3.1) * 2.0), -41, 7, 1, "#548593")
	for px: float in [-38.0, 38.0]:
		_b(c, o, px - 1, -67.0 + float(int(time * 11.0 + px) % 2), 2, 3, "#ffe1a0")
	for dx: float in [-38.0, 38.0]:
		var flicker: float = .27 + .045 * sin(time * 9.2 + dx) + .023 * sin(time * 19.1 + dx)
		c.draw_texture_rect(GLOW, Rect2(x + dx - 18.0, 216.0, 36.0, 36.0), false, Color(1.0, .66, .35, flicker))


## Bord avant de la margelle : passe devant le héros qui tombe dans l'ouverture.
static func front(c: Object, x: float) -> void:
	var o := Vector2(x, 300.0)
	_stone(c, o, [[-48, -24], [-35, -18], [-18, -14], [17, -14], [36, -19], [48, -24], [44, -7], [34, -1], [16, 2], [-16, 2], [-34, -2], [-44, -8]], "#39313a")
	for row: int in range(3):
		for k: int in range(10):
			var xx: float = -44.0 + k * 9.0 + (row % 2) * 3.0
			var yy: float = -16.0 + row * 6.0 - floorf(absf(xx + 3.0) * .115)
			var ccol: String = ["#6b5b59", "#786865", "#615558", "#89746c", "#594f54"][(k * 7 + row * 11) % 5]
			if row == 2 and absf(xx + 3.0) > 32.0:
				continue
			_b(c, o, xx, yy, 8, 5, ccol)
			_b(c, o, xx + 1, yy, 6, 1, "#a08777" if row == 0 else "#806e68")
			_b(c, o, xx + 3, yy + 2, 3, 1, "#6b585a")
	c.draw_polyline(PackedVector2Array([o + Vector2(-45, -21), o + Vector2(-35, -17), o + Vector2(-19, -13), o + Vector2(19, -13), o + Vector2(36, -17), o + Vector2(45, -21)]), Color("#ab9385"), 1)
	for i: int in range(55):
		var xx: float = float((i * 71) % 99) - 49.0
		var yy: float = float((i * 31) % 14) - 10.0
		if absf(xx) < 26.0 and yy > 0.0:
			continue
		if yy > -4.0 or absf(xx) > 34.0:
			_b(c, o, xx, yy, 1.0 + float(i % 3 == 0), 1.0, ["#63594f", "#404835", "#8c745e", "#3c4033"][i % 4])
