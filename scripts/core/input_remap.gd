class_name InputRemap
extends RefCounted
## Remappage des commandes (unité 6). Clavier : touches PHYSIQUES (WASD = ZQSD sur AZERTY) ;
## manette : boutons. Seules les différences avec les commandes par défaut du projet sont conservées
## (dans user://reglages.cfg, via GameSettings) : un fichier sans ces clés = commandes par défaut.
## Un conflit n'est jamais laissé tel quel : les deux actions ÉCHANGENT leurs commandes (aucune action
## ne se retrouve sans touche), sauf si la commande est réservée (menus, pause, déplacement manette…).

## Actions remappables : id, libellé, remappable à la manette (le déplacement manette reste stick/croix).
const ACTIONS: Array[Dictionary] = [
	{"id": &"move_left", "label": "Aller à gauche", "pad": false},
	{"id": &"move_right", "label": "Aller à droite", "pad": false},
	{"id": &"move_up", "label": "Haut (échelle, viser)", "pad": false},
	{"id": &"move_down", "label": "Bas (descendre)", "pad": false},
	{"id": &"jump", "label": "Saut", "pad": true},
	{"id": &"attack", "label": "Attaque", "pad": true},
	{"id": &"zone", "label": "Technique puissante (zone)", "pad": true},
	{"id": &"dodge", "label": "Esquive", "pad": true},
	{"id": &"heavy", "label": "Attaque lourde", "pad": true},
	{"id": &"guard", "label": "Défense", "pad": true},
	{"id": &"tech", "label": "Technique rapide", "pad": true},
	{"id": &"ultimate", "label": "Ultime", "pad": true},
	{"id": &"voie", "label": "Compétence de voie (Faucheuse)", "pad": true},
	{"id": &"interact", "label": "Interagir", "pad": true},
	{"id": &"swap_hero", "label": "Changer de héros", "pad": false},
]
## Actions ajoutées après la V1 (V2.2, puis « voie » en V3.4b) : un fichier de réglages plus ancien ne les connaît pas. Si leur commande y sert déjà,
## c'est la nouvelle action qui prend une commande libre (les choix du joueur ne changent pas).
const V2_2_IDS: Array[StringName] = [&"heavy", &"guard", &"tech", &"ultimate", &"voie"]
const FREE_KEYS: Array[int] = [KEY_U, KEY_I, KEY_O, KEY_P, KEY_F, KEY_G, KEY_H, KEY_N, KEY_B, KEY_M, KEY_Y, KEY_T, KEY_R]
const FREE_PAD: Array[int] = [PAD_LT, PAD_RT, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_LEFT_SHOULDER,
	JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_B, JOY_BUTTON_A]
## Commandes qu'on ne peut pas attribuer : menus, pause, aide, plein écran, touches de test 1-4.
const RESERVED_KEYS: Array[int] = [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F1, KEY_F11, KEY_1, KEY_2, KEY_3, KEY_4]
const RESERVED_PAD: Array[int] = [JOY_BUTTON_START, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
## Partages autorisés avec les actions de menu `ui_*` (contextes distincts : jeu / menu) : seulement ceux-ci.
## Tout autre code déjà porté par une action `ui_*` est refusé (capture, échange et chargement).
const UI_SHARED_KEYS: Array[int] = [KEY_SPACE, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]
## X et Y : portés par des actions ui_* internes de Godot que le jeu n'utilise pas, alors que ce sont nos boutons d'attaque.
const UI_SHARED_PAD: Array[int] = [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]
const KEY_CODE_MAX: int = 0x40FFFF
const PAD_BUTTON_MAX: int = 21
## Gâchettes (axes) : codes hors de la plage des boutons, enregistrés comme eux. Une ancienne version du jeu les ignore.
const PAD_LT: int = 1004
const PAD_RT: int = 1005
const PAD_AXIS_BASE: int = 1000
## Zone morte des sticks (déplacement) et course minimale d'une gâchette pour déclencher une action.
const STICK_DEADZONE: float = 0.15
const TRIGGER_THRESHOLD: float = 0.4
const PAD_LABELS: Dictionary = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Select", JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "Clic stick G",
	JOY_BUTTON_RIGHT_STICK: "Clic stick D", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "Croix haut", JOY_BUTTON_DPAD_DOWN: "Croix bas", JOY_BUTTON_DPAD_LEFT: "Croix gauche",
	JOY_BUTTON_DPAD_RIGHT: "Croix droite", PAD_LT: "LT", PAD_RT: "RT",
}
## Mêmes boutons, noms PlayStation (DualSense PS5 / DualShock 4) : Godot les numérote comme une manette Xbox.
const PAD_LABELS_PS: Dictionary = {
	JOY_BUTTON_A: "Croix", JOY_BUTTON_B: "Rond", JOY_BUTTON_X: "Carré", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_BACK: "Create", JOY_BUTTON_START: "Options", JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
	JOY_BUTTON_DPAD_UP: "Flèche haut", JOY_BUTTON_DPAD_DOWN: "Flèche bas", JOY_BUTTON_DPAD_LEFT: "Flèche gauche",
	JOY_BUTTON_DPAD_RIGHT: "Flèche droite", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_TOUCHPAD: "Pavé tactile",
	PAD_LT: "L2", PAD_RT: "R2",
}
const KEY_LABELS: Dictionary = {
	KEY_SPACE: "Espace", KEY_ESCAPE: "Échap", KEY_TAB: "Tab", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_LEFT: "Gauche", KEY_RIGHT: "Droite", KEY_UP: "Haut", KEY_DOWN: "Bas", KEY_ENTER: "Entrée",
	KEY_BACKSPACE: "Retour arr.", KEY_CAPSLOCK: "Verr. maj",
}

## Commandes par défaut (lues dans l'InputMap du projet, une seule fois) : id -> {"keys": [int], "pad": [int]}.
static var _defaults: Dictionary = {}
## Personnalisations : id -> {"keys": [int]} et/ou {"pad": [int]} (absent = défaut).
static var custom: Dictionary = {}
## Déplacement au stick droit (les menus restent au stick gauche et à la croix).
static var move_right_stick: bool = false


## Manette du joueur avant qu'il n'essaie un préréglage : id -> [codes]. Vide = rien à restaurer.
static var saved_pad: Dictionary = {}


static func _ensure_defaults() -> void:
	if not _defaults.is_empty():
		return
	for a: Dictionary in ACTIONS:
		var id: StringName = a["id"]
		var keys: Array[int] = []
		var pads: Array[int] = []
		for ev: InputEvent in InputMap.action_get_events(id):
			if ev is InputEventKey:
				keys.append(int((ev as InputEventKey).physical_keycode))
			elif ev is InputEventJoypadButton:
				pads.append(int((ev as InputEventJoypadButton).button_index))
			elif trigger_code(ev) != 0:
				pads.append(trigger_code(ev))
		_defaults[id] = {"keys": keys, "pad": pads}


static func default_keys(id: StringName) -> Array[int]:
	_ensure_defaults()
	var out: Array[int] = []
	out.assign((_defaults[id] as Dictionary)["keys"])
	return out


static func default_pad(id: StringName) -> Array[int]:
	_ensure_defaults()
	var out: Array[int] = []
	out.assign((_defaults[id] as Dictionary)["pad"])
	return out


static func keys_of(id: StringName) -> Array[int]:
	var c: Dictionary = custom.get(id, {})
	if c.has("keys"):
		var out: Array[int] = []
		out.assign(c["keys"])
		return out
	return default_keys(id)


static func pad_of(id: StringName) -> Array[int]:
	var c: Dictionary = custom.get(id, {})
	if c.has("pad"):
		var out: Array[int] = []
		out.assign(c["pad"])
		return out
	return default_pad(id)


## Comme keys_of, mais vide pour une action non remappable (ex. pause).
static func keys_of_safe(id: StringName) -> Array[int]:
	for a: Dictionary in ACTIONS:
		if a["id"] == id:
			return keys_of(id)
	return []


static func pad_remappable(id: StringName) -> bool:
	for a: Dictionary in ACTIONS:
		if a["id"] == id:
			return a["pad"]
	return false


static func label_of(id: StringName) -> String:
	for a: Dictionary in ACTIONS:
		if a["id"] == id:
			return a["label"]
	return String(id)


static func is_custom() -> bool:
	return not custom.is_empty()


## Code d'un événement de gâchette (LT/RT) ; 0 pour tout autre événement, sticks compris.
static func trigger_code(ev: InputEvent) -> int:
	if ev is InputEventJoypadMotion:
		var axis: int = int((ev as InputEventJoypadMotion).axis)
		if axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT:
			return PAD_AXIS_BASE + axis
	return 0


## Code utilisable : clavier = touche physique 1..KEY_CODE_MAX, manette = bouton 0..PAD_BUTTON_MAX.
static func valid_code(code: int, pad: bool) -> bool:
	return ((code >= 0 and code <= PAD_BUTTON_MAX) or code == PAD_LT or code == PAD_RT) if pad else (code >= 1 and code <= KEY_CODE_MAX)


## Commande interdite : liste réservée, ou portée par une action `ui_*` sans partage autorisé.
static func is_reserved(code: int, pad: bool) -> bool:
	if code in (RESERVED_PAD if pad else RESERVED_KEYS):
		return true
	if code in (UI_SHARED_PAD if pad else UI_SHARED_KEYS):
		return false
	for action: StringName in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(action):
			if pad and ev is InputEventJoypadButton and int((ev as InputEventJoypadButton).button_index) == code:
				return true
			if not pad and ev is InputEventKey and int((ev as InputEventKey).physical_keycode) == code:
				return true
	return false


## Action (autre que `id`) qui utilise déjà cette commande ; &"" si libre ; &"reserved" si interdite.
static func conflict(id: StringName, code: int, pad: bool) -> StringName:
	_ensure_defaults()
	if not valid_code(code, pad) or is_reserved(code, pad):
		return &"reserved"
	for a: Dictionary in ACTIONS:
		var other: StringName = a["id"]
		if other == id:
			continue
		if code in (pad_of(other) if pad else keys_of(other)):
			if pad and not pad_remappable(other):
				return &"reserved"
			return other
	return &""


## Attribue la commande. Résultat : {"ok": bool, "swapped": StringName, "error": String}.
static func rebind(id: StringName, code: int, pad: bool) -> Dictionary:
	_ensure_defaults()
	if pad and not pad_remappable(id):
		return {"ok": false, "swapped": &"", "error": "Cette commande n'est pas modifiable à la manette."}
	var c: StringName = conflict(id, code, pad)
	if c == &"reserved":
		return {"ok": false, "swapped": &"", "error": "%s est réservé(e) ou invalide (menus, pause ou déplacement)." % (pad_name(code) if pad else key_name(code))}
	var mine: Array[int] = pad_of(id) if pad else keys_of(id)
	if c != &"":
		# Échange : l'autre action reçoit les commandes que celle-ci abandonne.
		var theirs: Array[int] = pad_of(c) if pad else keys_of(c)
		var give: Array[int] = []
		for m: int in mine:
			if m != code:
				give.append(m)
		if give.is_empty():
			give.append(mine[0] if not mine.is_empty() else code)
		var rest: Array[int] = []
		for th: int in theirs:
			if th != code:
				rest.append(th)
		for g: int in give:
			if g not in rest:
				rest.append(g)
		_store(c, rest, pad)
	_store(id, [code] as Array[int], pad)
	apply()
	return {"ok": true, "swapped": c, "error": ""}


static func _store(id: StringName, values: Array[int], pad: bool) -> void:
	var slot: String = "pad" if pad else "keys"
	var base: Array[int] = default_pad(id) if pad else default_keys(id)
	var c: Dictionary = custom.get(id, {})
	if values == base:
		c.erase(slot)
	else:
		c[slot] = values
	if c.is_empty():
		custom.erase(id)
	else:
		custom[id] = c


static func reset_all() -> void:
	custom.clear()
	move_right_stick = false
	apply()


static func _pad_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for a: Dictionary in ACTIONS:
		if a["pad"]:
			out.append(a["id"])
	return out


## Boutons d'un préréglage (action absente = bouton par défaut du projet). &"perso" : boutons mémorisés.
static func preset_pad(preset: StringName, id: StringName) -> Array[int]:
	var out: Array[int] = []
	if preset == &"perso":
		out.assign(saved_pad.get(id, default_pad(id)))
	elif PadPresets.MAPS.has(preset) and (PadPresets.MAPS[preset] as Dictionary).has(id):
		out.append(int(PadPresets.MAPS[preset][id]))
	else:
		out = default_pad(id)
	return out


static func current_preset() -> StringName:
	for p: StringName in PadPresets.ORDER:
		var same: bool = true
		for id: StringName in _pad_ids():
			same = same and preset_pad(p, id) == pad_of(id)
		if same:
			return p
	return &"perso"


## Applique un préréglage de manette ; le clavier et le stick choisi ne changent pas.
static func use_preset(preset: StringName) -> void:
	if current_preset() == &"perso" and preset != &"perso":
		saved_pad.clear()
		for id: StringName in _pad_ids():
			saved_pad[id] = pad_of(id)
	for id: StringName in _pad_ids():
		_store(id, preset_pad(preset, id), true)
	apply()


static func next_preset() -> StringName:
	var list: Array[StringName] = PadPresets.ORDER.duplicate()
	if not saved_pad.is_empty() or current_preset() == &"perso":
		list.append(&"perso")
	return list[(list.find(current_preset()) + 1) % list.size()]


## Visée du Mage : toujours le stick qui ne sert pas au déplacement.
static func _apply_aim() -> void:
	for id: StringName in [&"aim_left", &"aim_right", &"aim_up", &"aim_down"]:
		for ev: InputEvent in InputMap.action_get_events(id):
			if ev is InputEventJoypadMotion:
				var m := ev.duplicate() as InputEventJoypadMotion
				m.axis = ((int(m.axis) % 2) + (0 if move_right_stick else 2)) as JoyAxis
				InputMap.action_erase_event(id, ev)
				InputMap.action_add_event(id, m)


## Reconstruit les événements de chaque action remappable d'après défauts + personnalisations.
static func apply() -> void:
	_ensure_defaults()
	_apply_aim()
	for a: Dictionary in ACTIONS:
		var id: StringName = a["id"]
		if not InputMap.has_action(id):
			continue
		var keep: Array[InputEvent] = []
		for ev: InputEvent in InputMap.action_get_events(id):
			if ev is InputEventKey:
				continue
			if a["pad"] and (ev is InputEventJoypadButton or trigger_code(ev) != 0):
				continue
			if ev is InputEventJoypadMotion and not a["pad"]:
				# Axes 0/1 = stick gauche, 2/3 = stick droit.
				var m := ev.duplicate() as InputEventJoypadMotion
				m.axis = ((int(m.axis) % 2) + (2 if move_right_stick else 0)) as JoyAxis
				ev = m
			keep.append(ev)
		InputMap.action_erase_events(id)
		InputMap.action_set_deadzone(id, TRIGGER_THRESHOLD if a["pad"] else STICK_DEADZONE)
		for code: int in keys_of(id):
			var k := InputEventKey.new()
			k.device = -1
			k.physical_keycode = code as Key
			InputMap.action_add_event(id, k)
		for ev: InputEvent in keep:
			InputMap.action_add_event(id, ev)
		if a["pad"]:
			for b: int in pad_of(id):
				if b >= PAD_AXIS_BASE:
					var t := InputEventJoypadMotion.new()
					t.device = -1
					t.axis = (b - PAD_AXIS_BASE) as JoyAxis
					t.axis_value = 1.0
					InputMap.action_add_event(id, t)
					continue
				var e := InputEventJoypadButton.new()
				e.device = -1
				e.button_index = b as JoyButton
				InputMap.action_add_event(id, e)


# --- Persistance (utilisée par GameSettings) ------------------------------------

static func to_cfg(cfg: ConfigFile) -> void:
	cfg.set_value("manette", "stick_deplacement", "droit" if move_right_stick else "gauche")
	for id: StringName in saved_pad:
		cfg.set_value("manette_perso", id, saved_pad[id])
	for id: StringName in custom:
		var c: Dictionary = custom[id]
		if c.has("keys"):
			cfg.set_value("commandes", "clavier_%s" % id, c["keys"])
		if c.has("pad"):
			cfg.set_value("commandes", "manette_%s" % id, c["pad"])


## Lecture tolérante : clés absentes ou invalides = commande par défaut. Une action ne reste jamais sans touche.
static func from_cfg(cfg: ConfigFile) -> void:
	custom.clear()
	move_right_stick = str(cfg.get_value("manette", "stick_deplacement", "gauche")) == "droit"
	_ensure_defaults()
	_read_saved_pad(cfg)
	for a: Dictionary in ACTIONS:
		var id: StringName = a["id"]
		for pad: bool in [false, true]:
			if pad and not a["pad"]:
				continue
			var key: String = "%s_%s" % ["manette" if pad else "clavier", id]
			if not cfg.has_section_key("commandes", key):
				continue
			var v: Variant = cfg.get_value("commandes", key)
			if not (v is Array) or (v as Array).is_empty():
				continue
			var vals: Array[int] = []
			var ok: bool = true
			for x: Variant in v:
				if not (x is int) or not valid_code(int(x), pad) or is_reserved(int(x), pad):
					ok = false
				elif int(x) not in vals:
					vals.append(int(x))
			if ok:
				_store(id, vals, pad)
	_place_new_actions(cfg)
	# Deux actions ne partagent pas une commande (fichier édité à la main) : retour aux défauts.
	for pad: bool in [false, true]:
		var seen: Array[int] = []
		var bad: bool = false
		for a: Dictionary in ACTIONS:
			if pad and not a["pad"]:
				continue
			for code: int in (pad_of(a["id"]) if pad else keys_of(a["id"])):
				if code in seen:
					bad = true
				seen.append(code)
		if bad:
			for a: Dictionary in ACTIONS:
				if custom.has(a["id"]):
					(custom[a["id"]] as Dictionary).erase("pad" if pad else "keys")
					if (custom[a["id"]] as Dictionary).is_empty():
						custom.erase(a["id"])


## Actions V2.2 absentes du fichier : leur commande par défaut si elle est libre, sinon une commande libre.
static func _place_new_actions(cfg: ConfigFile) -> void:
	for pad: bool in [false, true]:
		var missing: Array[StringName] = []
		for id: StringName in V2_2_IDS:
			if not cfg.has_section_key("commandes", "%s_%s" % ["manette" if pad else "clavier", id]):
				missing.append(id)
		# Manette : si les autres boutons forment un préréglage connu, l'action nouvelle prend son bouton dans ce
		# préréglage (ex. « voie » sur L3 en Équilibrée) et le préréglage reste reconnu.
		var preset: StringName = _preset_without(missing) if pad else &""
		for id: StringName in missing:
			var used: Array[int] = []
			for a: Dictionary in ACTIONS:
				if a["id"] != id and (a["pad"] or not pad):
					used.append_array(pad_of(a["id"]) if pad else keys_of(a["id"]))
			var codes: Array[int] = _free_codes(id, used, pad)
			if preset != &"":
				var from_preset := preset_pad(preset, id)
				if not from_preset.any(func(c: int) -> bool: return c in used):
					codes = from_preset
			_store(id, codes, pad)


## Préréglage reconnu sur les seules actions présentes dans le fichier ; &"" s'il n'y en a pas.
static func _preset_without(missing: Array[StringName]) -> StringName:
	for p: StringName in PadPresets.ORDER:
		var same: bool = true
		for id: StringName in _pad_ids():
			if id not in missing:
				same = same and preset_pad(p, id) == pad_of(id)
		if same:
			return p
	return &""


static func _free_codes(id: StringName, used: Array[int], pad: bool) -> Array[int]:
	var wanted: Array[int] = default_pad(id) if pad else default_keys(id)
	if not wanted.any(func(c: int) -> bool: return c in used):
		return wanted
	for c: int in (FREE_PAD if pad else FREE_KEYS):
		if c not in used and not is_reserved(c, pad):
			return [c]
	return wanted


## Boutons mémorisés (hors actions V2.2 absentes d'un ancien fichier) : tout ou rien (fichier modifié à la main : incomplet, invalide ou en double = ignoré).
static func _read_saved_pad(cfg: ConfigFile) -> void:
	saved_pad.clear()
	var found: Dictionary = {}
	var seen: Array[int] = []
	for id: StringName in _pad_ids():
		if not cfg.has_section_key("manette_perso", id):
			if id in V2_2_IDS:
				continue
			return
		var v: Variant = cfg.get_value("manette_perso", id)
		if not (v is Array) or (v as Array).is_empty():
			return
		var codes: Array[int] = []
		for x: Variant in v:
			if not (x is int) or not valid_code(int(x), true) or is_reserved(int(x), true) or int(x) in seen:
				return
			seen.append(int(x))
			codes.append(int(x))
		found[id] = codes
	for id: StringName in V2_2_IDS:
		if not found.has(id):
			var codes: Array[int] = _free_codes(id, seen, true)
			seen.append_array(codes)
			found[id] = codes
	saved_pad = found


# --- Libellés --------------------------------------------------------------------

static func key_name(code: int) -> String:
	if KEY_LABELS.has(code):
		return KEY_LABELS[code]
	var shown: int = code
	if DisplayServer.get_name() != "headless":
		var k: int = DisplayServer.keyboard_get_label_from_physical(code as Key)  # disposition réelle (AZERTY : Z, pas W)
		if k == 0:
			k = DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		if k != 0:
			shown = k
	var s: String = OS.get_keycode_string(shown as Key)
	return s if s != "" else "Touche %d" % code


static func pad_name(button: int) -> String:
	return (PAD_LABELS_PS if InputHints.playstation() else PAD_LABELS).get(button, "Bouton %d" % button)


static func keys_text(id: StringName) -> String:
	var names: Array[String] = []
	for c: int in keys_of(id):
		names.append(key_name(c))
	return " / ".join(names)


static func pad_text(id: StringName) -> String:
	if id == &"swap_hero":
		return "Menu pause"  # V2.1 : View est réservé à la carte
	if not pad_remappable(id):
		return "Stick / flèches" if InputHints.playstation() else "Stick / croix"
	var names: Array[String] = []
	for b: int in pad_of(id):
		names.append(pad_name(b))
	return " / ".join(names)
