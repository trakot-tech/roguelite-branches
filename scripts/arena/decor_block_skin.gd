class_name DecorBlockSkin
extends Node2D
## Habillage en tuiles d'un rectangle de collision (tuiles.png 48×16 : [0] dessus, [1] remplissage, [2] plateforme 16×8).
## Dessin seul : ne touche pas à la collision ; se cale sur le centre du corps (position locale = -taille/2).

var _tiles: Texture2D
var _rect: Rect2
var _one_way: bool = false


func setup(tiles: Texture2D, rect: Rect2, one_way: bool) -> void:
	_tiles = tiles
	_rect = rect
	_one_way = one_way
	position = -rect.size / 2.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var t: int = SectorDecor.TILE
	var w: float = _rect.size.x
	var h: float = _rect.size.y
	if _one_way:
		# Plateforme : huit premières lignes de la case, répétées ; dernière tuile recadrée.
		var ph: float = minf(h, SectorDecor.PLATFORM_H)
		var x: float = 0.0
		while x < w:
			var cw: float = minf(t, w - x)
			draw_texture_rect_region(_tiles, Rect2(x, 0, cw, ph), Rect2(2 * t, 0, cw, ph))
			x += t
		return
	var y: float = 0.0
	var row: int = 0
	while y < h:
		var ch: float = minf(t, h - y)
		var src_x: int = 0 if row == 0 else t
		var x: float = 0.0
		while x < w:
			var cw: float = minf(t, w - x)
			draw_texture_rect_region(_tiles, Rect2(x, y, cw, ch), Rect2(src_x, 0, cw, ch))
			x += t
		y += t
		row += 1
