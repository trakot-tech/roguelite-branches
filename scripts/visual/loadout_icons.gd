class_name LoadoutIcons
extends RefCounted
## Les identifiants de butin restent la seule donnée commune à l'interface et au réseau.

const SIZE := 16
const ROOT := "res://art/icons/loadout/"
static var _textures: Dictionary = {}


static func texture(id: StringName) -> Texture2D:
	if not _textures.has(id):
		var path := ROOT + String(id) + ".png"
		_textures[id] = load(path) if id != &"" and ResourceLoader.exists(path) else null
	return _textures[id]


static func badge(id: StringName) -> String:
	if texture(id) == null:
		return ""
	return "[img=16x16]%s%s.png[/img]\u00a0" % [ROOT, id]
