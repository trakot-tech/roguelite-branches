class_name BiomeMap
extends Control
## Carte schématique du biome courant. Le plan complet ne sert qu'à filtrer les visites.

const ROOMS: Dictionary = {
	BiomeLayout.FINAL_ROOM: [Vector2(250, 108), "La Retenue"],
	BiomeLayout.ENTRY: [Vector2(80, 36), "Entrée"],
	BiomeLayout.CACHOT: [Vector2(250, 36), "Cachot"],
	BiomeLayout.RESERVE: [Vector2(420, 36), "Réserve"],
	BiomeLayout.SECRET: [Vector2(80, 108), "Cachot secret"],
	BiomeLayout.MERCHANT: [Vector2(420, 108), "Halte de soins"],
	BiomeLayout.DESCENTE: [Vector2(250, 108), "Descente"],
	BiomeLayout.BOSS: [Vector2(250, 180), "Antre"],
	BiomeLayout.ALTAR: [Vector2(80, 180), "Halte d’autel"],
	BiomeLayout.EXIT: [Vector2(420, 180), "Sortie"],
	BiomeLayout.FORET_ENTRY: [Vector2(80, 36), "Lisière"],
	BiomeLayout.FORET_ROOTS: [Vector2(250, 36), "Chemin des racines"],
	BiomeLayout.FORET_GLADE: [Vector2(420, 36), "Clairière"],
	BiomeLayout.FORET_PASSAGE: [Vector2(250, 108), "Galerie"],
	BiomeLayout.FORET_BOSS: [Vector2(250, 180), "Grand arbre"],
	BiomeLayout.FORET_EXIT: [Vector2(420, 180), "Trouée"],
}
const ROOM_BOX := Vector2(156, 36)
const CURRENT_COLOR := Color("#ffe4a3")
const KNOWN_COLOR := Color("#bac7d4")

const CRETES_ROOMS: Dictionary = {
	BiomeLayout.CRETES_ENTRY: [Vector2(80, 36), "Porte des Crêtes"],
	BiomeLayout.CRETES_RAMPARTS: [Vector2(250, 36), "Remparts"],
	BiomeLayout.CRETES_CAVE: [Vector2(420, 36), "Cave"],
	BiomeLayout.CRETES_PASSAGE: [Vector2(250, 108), "Corniche"],
	BiomeLayout.CRETES_BOSS: [Vector2(250, 180), "Bastion"],
	BiomeLayout.CRETES_EXIT: [Vector2(420, 180), "Sortie"],
}

var chart: Dictionary = {}
var _stations: Array[StringName] = []


static func revealed(plan: Dictionary, run: Dictionary, current: StringName) -> Dictionary:
	var visited: Dictionary = run.get("rooms_visited", {})
	var rooms: Array[StringName] = []
	for id: StringName in plan["rooms"]:
		if id == current or visited.get(String(id), false) == true:
			rooms.append(id)

	var links: Array[Array] = []
	var shortcut: Array = plan.get("shortcut", [])
	var shortcut_open: bool = run.get(BiomeRoomState.SHORTCUT_FIELD, false)
	for pair: Array in plan["connections"]:
		if pair[0] not in rooms or pair[1] not in rooms:
			continue
		if not shortcut_open and shortcut.size() == 2:
			var ends := [String(pair[0]), String(pair[1])]
			if shortcut == ends or shortcut == [ends[1], ends[0]]:
				continue
		links.append(pair)
	return {"current": current, "rooms": rooms, "connections": links}


func _init() -> void:
	custom_minimum_size = Vector2(500, 220)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_chart(data: Dictionary, stations: Array[StringName] = []) -> void:
	chart = data
	_stations = stations
	show()
	queue_redraw()


func _draw() -> void:
	var current: StringName = chart.get("current", &"")
	var layout: Dictionary = CRETES_ROOMS if CRETES_ROOMS.has(current) else ROOMS
	var offset := Vector2((size.x - custom_minimum_size.x) / 2.0, 0)
	for pair: Array in chart.get("connections", []):
		if layout.has(pair[0]) and layout.has(pair[1]):
			var start: Vector2 = offset + layout[pair[0]][0]
			var finish: Vector2 = offset + layout[pair[1]][0]
			if BiomeLayout.RESERVE in pair and BiomeLayout.BOSS in pair:
				# Le tracé contourne la Descente sans croiser l'axe principal.
				var antre: Vector2 = offset + ROOMS[BiomeLayout.BOSS][0]
				var reserve: Vector2 = offset + ROOMS[BiomeLayout.RESERVE][0]
				draw_polyline(PackedVector2Array([antre, offset + Vector2(335, 180),
					offset + Vector2(335, 88), offset + Vector2(420, 88), reserve]), KNOWN_COLOR, 2.0)
			elif BiomeLayout.ALTAR in pair:
				var altar: Vector2 = offset + ROOMS[BiomeLayout.ALTAR][0]
				var cachot: Vector2 = offset + ROOMS[BiomeLayout.CACHOT][0]
				draw_polyline(PackedVector2Array([cachot, offset + Vector2(165, 36),
					offset + Vector2(165, 180), altar]), KNOWN_COLOR, 2.0)
			else:
				draw_line(start, finish, KNOWN_COLOR, 2.0)
	var font := get_theme_default_font()
	var font_size := GameSettings.font(12)
	for id: StringName in chart.get("rooms", []):
		if not layout.has(id):
			continue
		var center: Vector2 = offset + layout[id][0]
		var label: String = layout[id][1]
		if id in _stations:
			label += " · Racines" if id in [BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_GLADE] else " · Borne"
		var color := CURRENT_COLOR if id == chart["current"] else KNOWN_COLOR
		var rect := Rect2(center - ROOM_BOX / 2.0, ROOM_BOX)
		draw_rect(rect, Color("#202b38"))
		draw_rect(rect, color, false, 2.0 if id == chart["current"] else 1.0)
		var baseline := center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, Vector2(rect.position.x + 4.0, baseline), label,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8.0, font_size, color)
