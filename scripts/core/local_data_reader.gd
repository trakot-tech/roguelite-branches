extends RefCounted
## Décode uniquement des valeurs inertes. Pas de VariantParser ni d'instanciation
## depuis les données d'un fichier. Le format historique var_to_str reste lisible.
const SAVE_LIMIT: int = 8 * 1024 * 1024
# Allocation additionnelle réservée au dictionnaire historique String -> true du profil.
const PROFILE_SAVE_LIMIT: int = 16 * 1024 * 1024
const PROFILE_READ_RECEIPTS: int = 128_000
const STRUCTURE_LIMIT_ERROR := "structure hors limites"
const RECEIPT_LIMIT_ERROR := "nombre de reçus hors limites"
const SETTINGS_LIMIT: int = 128 * 1024
const MAX_DEPTH: int = 32
const MAX_VALUES: int = 150_000

static func read_text(path: String, limit: int) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"error": "lecture impossible"}
	var size := f.get_length()
	if size > limit:
		return {"error": "taille hors limites"}
	var raw := f.get_buffer(size + 1)
	if raw.size() != size or raw.has(0):
		return {"error": "taille ou encodage hors limites"}
	var s := raw.get_string_from_utf8()
	if s.to_utf8_buffer() != raw:
		return {"error": "encodage non valide"}
	return {"text": s}


static func decode(text: String, limit: int = SAVE_LIMIT, profile_body: bool = false) -> Dictionary:
	if text.length() > limit:
		return {"error": "taille hors limites"}
	var parser := Cursor.new(text)
	parser.profile_body = profile_body
	if parser.data.size() > limit:
		return {"error": "taille hors limites"}
	var value: Variant = parser.value(0)
	parser.space()
	if not parser.error.is_empty() or parser.pos != parser.data.size():
		return {"error": parser.error if not parser.error.is_empty() else "données après la valeur"}
	return {"value": value}


## ConfigFile sert uniquement de conteneur construit localement après lecture.
static func settings(text: String) -> ConfigFile:
	if text.length() > SETTINGS_LIMIT:
		return null
	var p := Cursor.new(text)
	if p.data.size() > SETTINGS_LIMIT:
		return null
	var cfg := ConfigFile.new()
	var section := ""
	var entries := 0
	while true:
		p.space()
		if p.pos == p.data.size():
			return cfg
		if p.peek() in [35, 59]: # # ; commentaires
			p.line_end()
			continue
		if p.take(91):
			section = p.setting_id()
			if section.is_empty() or not p.take(93):
				return null
		else:
			var key := p.setting_id()
			if section.is_empty() or key.is_empty() or not p.take(61):
				return null
			var v: Variant = p.value(0)
			if not p.error.is_empty() or not _is_setting_value(v) or cfg.has_section_key(section, key):
				return null
			entries += 1
			if entries > 256:
				return null
			cfg.set_value(section, key, v)
		p.horizontal()
		if p.peek() in [35, 59]:
			p.line_end()
		elif p.peek() not in [-1, 10, 13]:
			return null
	return null


static func _is_setting_value(v: Variant) -> bool:
	if v is bool or v is int or v is float or v is String or v is StringName:
		return true
	return v is Array and v.size() <= 64 and v.all(func(x: Variant) -> bool: return x is int)


class Cursor:
	var data: PackedByteArray
	var pos: int = 0
	var profile_body: bool = false
	var count: int = 0
	var error: String = ""

	const DATA_TYPES: Dictionary = {
		"Variant": TYPE_NIL, "bool": TYPE_BOOL, "int": TYPE_INT, "float": TYPE_FLOAT,
		"String": TYPE_STRING, "StringName": TYPE_STRING_NAME, "Array": TYPE_ARRAY,
		"Dictionary": TYPE_DICTIONARY, "Vector2": TYPE_VECTOR2, "Vector2i": TYPE_VECTOR2I,
		"Rect2": TYPE_RECT2, "Rect2i": TYPE_RECT2I, "Color": TYPE_COLOR,
	}
	const GEOMETRY: Dictionary = {"Vector2": 2, "Vector2i": 2, "Rect2": 4, "Rect2i": 4, "Color": 4}

	func _init(text: String) -> void:
		data = text.to_utf8_buffer()
		if data.size() >= 3 and data[0] == 239 and data[1] == 187 and data[2] == 191:
			pos = 3

	func peek() -> int:
		return data[pos] if pos < data.size() else -1

	func space() -> void:
		while pos < data.size():
			var c := data[pos]
			if c != 32 and c != 9 and c != 10 and c != 13:
				break
			pos += 1

	func horizontal() -> void:
		while pos < data.size() and (data[pos] == 32 or data[pos] == 9):
			pos += 1

	func line_end() -> void:
		while pos < data.size() and data[pos] != 10:
			pos += 1

	func take(c: int) -> bool:
		if peek() != c:
			return false
		pos += 1
		return true

	func fail(reason: String = "données mal formées") -> Variant:
		if error.is_empty():
			error = reason
		return null

	func byte_word(c: int) -> bool:
		return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or (c >= 48 and c <= 57)

	func word() -> String:
		var start := pos
		while byte_word(peek()):
			pos += 1
			if pos - start > 64:
				fail("identifiant hors limites")
				return ""
		return data.slice(start, pos).get_string_from_utf8()

	func setting_id() -> String:
		horizontal()
		var start := pos
		while byte_word(peek()) or peek() in [45, 46]:
			pos += 1
			if pos - start > 64:
				return ""
		var result := data.slice(start, pos).get_string_from_utf8()
		horizontal()
		return result

	func value(depth: int) -> Variant:
		count += 1
		if depth > MAX_DEPTH or count > MAX_VALUES:
			return fail(STRUCTURE_LIMIT_ERROR)
		space()
		var c := peek()
		match c:
			34:
				return string_value()
			38: # StringName
				pos += 1
				var s := string_value()
				return StringName(s) if error.is_empty() else null
			91:
				pos += 1
				return array_value(depth)
			123:
				pos += 1
				return dict_value(depth)
		if (c >= 48 and c <= 57) or c in [43, 45, 46]:
			return number()
		var name := word()
		match name:
			"null":
				return null
			"true":
				return true
			"false":
				return false
			"Array", "Dictionary":
				return typed_collection(name, depth)
		if GEOMETRY.has(name):
			return geometry(name)
		return fail("type non pris en charge" if not name.is_empty() else "données mal formées")

	func string_value() -> String:
		if not take(34):
			fail()
			return ""
		var start := pos
		var out := PackedByteArray()
		while pos < data.size():
			var c := data[pos]
			pos += 1
			if c == 34:
				if out.is_empty():
					return data.slice(start, pos - 1).get_string_from_utf8()
				out.append_array(data.slice(start, pos - 1))
				return out.get_string_from_utf8()
			if c == 0:
				break
			if c != 92:
				continue
			out.append_array(data.slice(start, pos - 1))
			var esc := peek()
			pos += 1
			match esc:
				34, 47, 92:
					out.append(esc)
				97: out.append(7)
				98: out.append(8)
				102: out.append(12)
				110: out.append(10)
				114: out.append(13)
				116: out.append(9)
				118: out.append(11)
				117:
					var scalar := hex_four()
					if scalar >= 0xD800 and scalar <= 0xDBFF:
						if not take(92) or not take(117):
							scalar = -1
						else:
							var low := hex_four()
							scalar = 0x10000 + (scalar - 0xD800) * 1024 + (low - 0xDC00) if low >= 0xDC00 and low <= 0xDFFF else -1
					if scalar <= 0 or (scalar >= 0xDC00 and scalar <= 0xDFFF):
						fail()
						return ""
					out.append_array(String.chr(scalar).to_utf8_buffer())
				_:
					fail("échappement non pris en charge")
					return ""
			start = pos
		fail()
		return ""

	func hex_four() -> int:
		var code := 0
		for i: int in 4:
			var c := peek()
			var n := c - 48 if c >= 48 and c <= 57 else (c | 32) - 87
			if not (c >= 48 and c <= 57) and not ((c | 32) >= 97 and (c | 32) <= 102):
				return -1
			code = code * 16 + n
			pos += 1
		return code

	func number() -> Variant:
		var start := pos
		while true:
			var c := peek()
			if not (c >= 48 and c <= 57) and c not in [43, 45, 46, 69, 101]:
				break
			pos += 1
			if pos - start > 64:
				return fail("nombre hors limites")
		var n := data.slice(start, pos).get_string_from_utf8()
		if n.is_valid_int():
			var i := int(n)
			var canon := n.trim_prefix("+")
			var negative := canon.begins_with("-")
			var digits := canon.trim_prefix("-").lstrip("0")
			if digits.is_empty():
				return 0
			if str(i) != ("-" + digits if negative else digits):
				return fail("entier hors limites")
			return i
		if n.is_valid_float():
			var f := float(n)
			if is_finite(f):
				return f
		return fail("nombre invalide")

	func array_value(depth: int) -> Array:
		var out: Array = []
		space()
		while not take(93):
			out.append(value(depth + 1))
			if not error.is_empty():
				return []
			space()
			if take(93):
				return out
			if not take(44):
				fail()
				return []
			space()
		return out

	func dict_value(depth: int) -> Dictionary:
		var out := {}
		space()
		while not take(125):
			var k: Variant = value(depth + 1)
			space()
			if not error.is_empty() or typeof(k) not in [TYPE_STRING, TYPE_STRING_NAME, TYPE_INT, TYPE_BOOL, TYPE_VECTOR2, TYPE_VECTOR2I] or out.has(k) or not take(58):
				fail("clé absente, répétée ou hors schéma")
				return {}
			space()
			var v: Variant
			if profile_body and depth == 0 and k is String and k == "coop_receipts" and take(123):
				v = profile_receipts()
			else:
				v = value(depth + 1)
			if not error.is_empty():
				return {}
			out[k] = v
			space()
			if take(125):
				return out
			if not take(44):
				fail()
				return {}
			space()
		return out

	# Même grammaire de chaînes inertes, sous-ensemble précis, aucun appel récursif :
	# les reçus racine ont leur propre budget, tous les autres champs gardent MAX_VALUES.
	func profile_receipts() -> Dictionary:
		var out := {}
		space()
		while not take(125):
			if out.size() >= PROFILE_READ_RECEIPTS:
				fail(RECEIPT_LIMIT_ERROR)
				return {}
			var k := string_value()
			space()
			if not error.is_empty() or k.is_empty() or k.length() > 128 or out.has(k) or not take(58):
				fail("reçu de profil non valide")
				return {}
			space()
			if word() != "true":
				fail("reçu de profil non valide")
				return {}
			out[k] = true
			space()
			if take(125):
				return out
			if not take(44):
				fail()
				return {}
			space()
		return out

	func typed_collection(name: String, depth: int) -> Variant:
		space()
		if not take(91):
			return fail()
		space()
		var kind: int = DATA_TYPES.get(word(), -1)
		var value_kind := TYPE_NIL
		space()
		if name == "Dictionary":
			if not take(44):
				return fail()
			space()
			value_kind = DATA_TYPES.get(word(), -1)
			space()
		if kind < 0 or value_kind < 0:
			return fail("type non pris en charge")
		if not take(93):
			return fail()
		space()
		if not take(40):
			return fail()
		var v: Variant = value(depth + 1)
		space()
		if not error.is_empty() or not take(41):
			return fail()
		if name == "Array" and v is Array:
			if kind == TYPE_NIL:
				return v
			var a: Array = Array([], kind, &"", null)
			for item: Variant in v:
				if typeof(item) != kind:
					return fail("élément de tableau hors schéma")
				a.append(item)
			return a
		if name == "Dictionary" and v is Dictionary:
			var d: Dictionary = Dictionary({}, kind, &"", null, value_kind, &"", null)
			for key: Variant in v:
				if (kind != TYPE_NIL and typeof(key) != kind) or (value_kind != TYPE_NIL and typeof(v[key]) != value_kind):
					return fail("entrée de dictionnaire hors schéma")
				d[key] = v[key]
			return d
		return fail("conteneur typé hors schéma")

	func geometry(name: String) -> Variant:
		space()
		if not take(40):
			return fail()
		var points: Array = []
		for i: int in int(GEOMETRY[name]):
			if i != 0 and not take(44):
				return fail()
			space()
			var n: Variant = number()
			if not error.is_empty():
				return null
			if name.ends_with("i") and (not n is int or n < -2147483648 or n > 2147483647):
				return fail("coordonnée hors limites")
			if not name.ends_with("i") and absf(float(n)) > 3.402823466e38:
				return fail("coordonnée hors limites")
			points.append(n)
			space()
		if not take(41):
			return fail()
		match name:
			"Vector2": return Vector2(points[0], points[1])
			"Vector2i": return Vector2i(points[0], points[1])
			"Rect2": return Rect2(points[0], points[1], points[2], points[3])
			"Rect2i": return Rect2i(points[0], points[1], points[2], points[3])
			"Color": return Color(points[0], points[1], points[2], points[3])
		return fail()
