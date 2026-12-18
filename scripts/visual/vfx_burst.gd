class_name VfxBurst
extends Node2D
## Lecture d'une planche d'effet de art/vfx (VfxCatalog, générée depuis PixelFX) : une fois, puis libération.
## Purement visuel et local (aucun état de jeu, aucun message réseau) ; « Secousses et flashs » atténue ou coupe.
## Bibliothèque et règles : docs/vfx/CATALOGUE_VFX.md.

## Recette : nombre d'effets réellement posés (désactivés exclus).
static var played: int = 0
static var _textures: Dictionary = {}

var _id: StringName = &""
var _t: float = 0.0
var _flip: bool = false
var _alpha: float = 1.0


## Pose l'effet `id` à `at` (coordonnées globales), retourné si `flip`. Rien si l'effet est inconnu ou les effets coupés.
static func play(parent: Node, id: StringName, at: Vector2, flip: bool = false, z: int = 20) -> VfxBurst:
	var scale_fx: float = GameSettings.effects_scale()
	if scale_fx <= 0.0 or parent == null or not parent.is_inside_tree() or not VfxCatalog.SHEETS.has(id):
		return null
	var fx := VfxBurst.new()
	fx._id = id
	fx._flip = flip
	fx._alpha = 1.0 if scale_fx >= 1.0 else 0.55
	fx.top_level = true
	fx.z_index = z
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(fx)
	fx.global_position = at.round()
	played += 1
	return fx


static func texture(id: StringName) -> Texture2D:
	if not _textures.has(id):
		var path: String = VfxCatalog.SHEETS[id]["tex"]
		_textures[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[id]


## Durée de l'effet en secondes.
static func duration(id: StringName) -> float:
	var s: Dictionary = VfxCatalog.SHEETS.get(id, {})
	return float(s.get("frames", 0)) / maxf(1.0, float(s.get("fps", 30)))


## Dessine l'image de `id` au temps `t` sur `ci` (pivot de l'effet posé en `at`, coordonnées locales de `ci`).
## Faux si l'effet est fini (sans `loop`) ou indisponible.
static func draw_frame(ci: CanvasItem, id: StringName, at: Vector2, t: float, flip: bool = false,
		tint: Color = Color.WHITE, loop: bool = false) -> bool:
	var s: Dictionary = VfxCatalog.SHEETS.get(id, {})
	if s.is_empty() or t < 0.0:
		return false
	var frames: int = s["frames"]
	var index: int = floori(t * float(s["fps"]))
	if loop:
		index = posmod(index, frames)
	elif index >= frames:
		return false
	var tex := texture(id)
	if tex == null:
		return false
	var size: Vector2i = s["frame"]
	var cols: int = s["columns"]
	var pivot: Vector2 = s["pivot"]
	var src := Rect2(Vector2((index % cols) * size.x, (index / cols) * size.y), Vector2(size))
	var dst := Rect2(at - pivot, Vector2(size))
	if flip:
		dst = Rect2(Vector2(at.x + pivot.x, at.y - pivot.y), Vector2(-size.x, size.y))
	ci.draw_texture_rect_region(tex, dst, src, tint)
	return true


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration(_id):
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	draw_frame(self, _id, Vector2.ZERO, _t, _flip, Color(1, 1, 1, _alpha))
