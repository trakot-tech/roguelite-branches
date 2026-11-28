class_name SpriteArt
extends RefCounted
## Planches pixel art V1 (unité 9) : dessine une image de planche dans le _draw() d'un personnage.
## Purement visuel : aucune collision, zone de coup, durée ou logique de jeu n'en dépend.
## Repli : si la planche manque (ou SpriteArt.enabled = false), l'appelant garde son dessin
## géométrique d'origine (comparaison avant/après, sécurité).

## Interrupteur global (captures « avant », débogage). Les formes géométriques reviennent si faux.
static var enabled: bool = true
static var _cache: Dictionary = {}


## Horloge d'animation : pas de physique écoulés (déterministe avec --fixed-fps, identique hôte/invité).
static func now() -> float:
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


static func has_sheet(id: StringName) -> bool:
	return enabled and id != &"" and SpriteCatalog.SHEETS.has(id) and _texture(id, "tex") != null


static func _texture(id: StringName, key: String) -> Texture2D:
	var ck: String = "%s:%s" % [id, key]
	if _cache.has(ck):
		return _cache[ck]
	var path: String = SpriteCatalog.SHEETS[id][key]
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_cache[ck] = tex
	return tex


static func anim_info(id: StringName, anim: StringName) -> Dictionary:
	var anims: Dictionary = SpriteCatalog.SHEETS[id]["anims"]
	return anims.get(anim, anims[&"idle"])


static func has_anim(id: StringName, anim: StringName) -> bool:
	return SpriteCatalog.SHEETS.has(id) and (SpriteCatalog.SHEETS[id]["anims"] as Dictionary).has(anim)


## Image à afficher après `t` secondes d'animation (boucle, ou figée sur la dernière image).
static func frame_index(id: StringName, anim: StringName, t: float) -> int:
	var info: Dictionary = anim_info(id, anim)
	var n: int = info["frames"]
	var i: int = int(floor(maxf(t, 0.0) * float(info["fps"]) + 0.0001))
	return posmod(i, n) if info["loop"] else mini(i, n - 1)


## Rectangle de destination (repère du personnage, pieds en 0,0). Retournement : largeur négative ;
## Godot garde la position du coin et inverse la texture, d'où le coin à (pivot - largeur) pour une
## symétrie exacte autour de x = 0 (constaté sur capture : sans cela, décalage d'une largeur).
static func dest_rect(id: StringName, flip: bool) -> Rect2:
	var fs: Vector2i = SpriteCatalog.SHEETS[id]["frame"]
	var pv: Vector2i = SpriteCatalog.SHEETS[id]["pivot"]
	if flip:
		return Rect2(float(pv.x - fs.x), float(-pv.y), float(-fs.x), float(fs.y))
	return Rect2(float(-pv.x), float(-pv.y), float(fs.x), float(fs.y))


## Dessine l'image ; `overlay` (alpha > 0) superpose la silhouette blanche teintée (éclair, préparation).
static func draw(ci: CanvasItem, id: StringName, anim: StringName, t: float, flip: bool,
		tint: Color = Color.WHITE, overlay: Color = Color(1, 1, 1, 0)) -> bool:
	if not has_sheet(id):
		return false
	var sheet: Dictionary = SpriteCatalog.SHEETS[id]
	var info: Dictionary = anim_info(id, anim)
	var fs: Vector2i = sheet["frame"]
	var src := Rect2(float(frame_index(id, anim, t) * fs.x), float(int(info["row"]) * fs.y), float(fs.x), float(fs.y))
	var dst := dest_rect(id, flip)
	ci.draw_texture_rect_region(_texture(id, "tex"), dst, src, tint)
	if overlay.a > 0.0:
		var mask: Texture2D = _texture(id, "mask")
		if mask != null:
			ci.draw_texture_rect_region(mask, dst, src, overlay)
	return true
