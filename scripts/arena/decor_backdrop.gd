class_name DecorBackdrop
extends Node2D
## Fond à deux couches, défilement horizontal aligné au pixel (facteurs 0,15 et 0,45).
## far : collé à l'écran en vertical (couvre toute la vue pendant l'ascension) ;
## mid : ancré au monde en vertical (bas de l'image = y 360), jamais répété verticalement.

const FAR_SCALE: float = 0.15
const MID_SCALE: float = 0.45
const VIEW_W: int = 640
const VIEW_H: int = 360

## J8 : prolongement du calque mid sous y 360 (px) : la dernière rangée de l'image est étirée vers le bas, pour que
## son bord n'apparaisse jamais dans un ciel qui descend sous le sol de référence (fosses ouvertes). 0 = J7.
var extend_down: float = 0.0
var _mid_ext: Array[Sprite2D] = []
var _camera: Camera2D
var _far: Array[Sprite2D] = []
var _mid: Array[Sprite2D] = []


func setup(camera: Camera2D, far: Texture2D, mid: Texture2D, far_mod: Color, mid_mod: Color) -> void:
	_camera = camera
	z_index = -20
	for i: int in 2:
		_far.append(_layer(far, far_mod, 0))
		_mid.append(_layer(mid, mid_mod, 1))


## Active le prolongement vers le bas (J8) : bande d'un pixel de haut étirée sur `px` pixels sous chaque copie de mid.
func set_extend_down(px: float) -> void:
	extend_down = maxf(px, 0.0)
	for e: Sprite2D in _mid_ext:
		e.queue_free()
	_mid_ext.clear()
	if extend_down <= 0.0 or _mid.is_empty():
		return
	for m: Sprite2D in _mid:
		var e := Sprite2D.new()
		e.texture = m.texture
		e.centered = false
		e.region_enabled = true
		e.region_rect = Rect2(0, m.texture.get_height() - 1, m.texture.get_width(), 1)
		e.scale = Vector2(1.0, extend_down)
		e.modulate = m.modulate
		e.z_index = m.z_index
		e.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(e)
		_mid_ext.append(e)
	update_layers()


func _layer(tex: Texture2D, mod: Color, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.modulate = mod
	s.z_index = z  # relatif au fond : mid devant far
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(s)
	return s


func _process(_delta: float) -> void:
	update_layers()


func update_layers() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var center: Vector2 = _camera.get_screen_center_position()
	var left: int = roundi(center.x - VIEW_W / 2.0)
	var top: int = roundi(center.y - VIEW_H / 2.0)
	_place(_far, left, FAR_SCALE, top)
	_place(_mid, left, MID_SCALE, 0)
	for i: int in _mid_ext.size():
		_mid_ext[i].position = _mid[i].position + Vector2(0, VIEW_H)


## Origine du calque = left * (1 - s) ; on dessine les deux copies qui couvrent [left, left + 640].
func _place(sprites: Array[Sprite2D], left: int, scale_x: float, y: int) -> void:
	var origin: int = roundi(left * (1.0 - scale_x))
	var k0: int = floori(float(left - origin) / VIEW_W)
	for i: int in sprites.size():
		sprites[i].position = Vector2(origin + (k0 + i) * VIEW_W, y)
