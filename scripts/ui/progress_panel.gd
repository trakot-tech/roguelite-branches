class_name ProgressPanel
extends VBoxContainer
## V2.5 — écran « Progression » du refuge (menu Pause) : niveau, talents, voie, arme du héros joué.
## Tout se fait au clavier ou à la manette (liste de boutons, focus visible, « Retour » en bas).
## Les règles (coût, prérequis, défis, essence) sont dans ProgressBook : ce panneau ne fait qu'appeler.

signal closed

var arena: TestArena
var _info: Label
var _list: VBoxContainer
var _back: Button
## Dernier bouton activé : il garde le focus après la reconstruction de la liste.
var _focus_key: String = ""


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", GameSettings.font(11))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(480, 0)
	add_child(_info)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	add_child(_list)
	_back = Button.new()
	_back.text = "Retour"
	_back.add_theme_font_size_override("font_size", GameSettings.font(12))
	_back.pressed.connect(func() -> void: closed.emit())
	add_child(_back)


func open() -> void:
	_focus_key = ""
	refresh()
	focus_first()


func focus_first() -> void:
	for c: Node in _list.get_children():
		if c is Button:
			(c as Button).grab_focus()
			return
	_back.grab_focus()


func _book() -> Dictionary:
	return arena.profile.progress if arena != null and arena.profile != null else {}


func _hero_id() -> StringName:
	var h: Hero = arena.local_hero() if arena != null else null
	return h.data.hero_id if h != null and h.data != null else &"sabreur"


func refresh() -> void:
	for c: Node in _list.get_children():
		c.queue_free()
	var book := _book()
	if book.is_empty():
		_info.text = "Progression indisponible (pas de profil de joueur)."
		return
	var h := _hero_id()
	var hr := ProgressBook.hero(book, h)
	var lv: int = ProgressBook.level(book, h)
	var next_xp: String = "niveau maximal" if lv >= ProgressDefs.MAX_LEVEL else "%d / %d XP" % [int(hr["xp"]), ProgressDefs.LEVEL_XP[lv]]
	_info.text = "%s — niveau %d (%s) · points libres : %d\nOr : %d · Essence : %d\nLes talents et l'arme restent acquis ; la voie se choisit avant chaque expédition." % [
		{&"sabreur": "Sabreur", &"mage": "Mage", &"faucheuse": "Faucheuse"}.get(h, String(h)), lv, next_xp, ProgressBook.free_points(book, h), int(book["gold"]), int(book["essence"])]
	_section("TALENTS")
	for n: Dictionary in ProgressDefs.TREES[h]:
		var block := ProgressBook.node_block(book, h, n["id"])
		var state: String = "✔" if block == "acquis" else ("prendre" if block == "" else block)
		_button("node:" + String(n["id"]), "%s (%d) — %s  [%s]" % [n["label"], int(n["cost"]), n["text"], state], block == "",
			func() -> void: _act(ProgressBook.unlock_node(book, h, n["id"])))
	_button("reset", "Remettre les talents à zéro (gratuit)", not (hr["nodes"] as Array).is_empty(),
		func() -> void:
			ProgressBook.reset_nodes(book, h)
			_act(true))
	_section("VOIE (une par expédition)")
	_button("path:", "Aucune voie%s" % ("  [active]" if hr["path"] == &"" else ""), hr["path"] != &"",
		func() -> void: _act(ProgressBook.choose_path(book, h, &"")))
	for p: StringName in ProgressDefs.paths_of(h):
		var d: Dictionary = ProgressDefs.PATHS[p]
		var open_: bool = (hr["paths"] as Array).has(p)
		var parts: PackedStringArray = []
		for ch: Dictionary in ProgressDefs.challenges_of(p):
			parts.append("%s (%d / %d)" % [ch["text"], mini(int(hr["stats"].get(ch["stat"], 0)), int(ch["goal"])), int(ch["goal"])])
		var chs: String = ("un défi au choix : " if parts.size() > 1 else "défi : ") + " · ".join(parts)
		var status: String = ("[active] · " if hr["path"] == p else ("choisir · " if open_ else "")) + chs
		_button("path:" + String(p), "%s — %s  [%s]" % [d["label"], d["text"], status], open_ and hr["path"] != p,
			func() -> void: _act(ProgressBook.choose_path(book, h, p)))
	_section(ProgressDefs.WEAPON_NAMES[h] if h == &"faucheuse" else "ARME")
	var w: int = int(hr["weapon"])
	var stages := ProgressDefs.weapon_stages(h)
	var stage: Dictionary = stages[w]
	var cost := ProgressBook.weapon_cost(book, h)
	var line: String = "%s %s — %s" % [ProgressDefs.WEAPON_NAMES[h], stage["label"], stage["text"]]
	if h == &"faucheuse":
		for i: int in stages.size():
			var rank: Dictionary = stages[i]
			_section("%s — %s%s" % [rank["label"], rank["text"], "  [rang actuel]" if i == w else ""])
		if cost >= 0:
			_button("weapon", "Acheter le rang %s  [%d essence]" % [stages[w + 1]["label"], cost], int(book["essence"]) >= cost,
				func() -> void: _act(ProgressBook.upgrade_weapon(book, h)))
	elif cost < 0:
		_button("weapon", line + "  [stade final]", false, func() -> void: pass)
	else:
		var nxt: Dictionary = stages[w + 1]
		_button("weapon", line + "\n→ %s : %s  [%d essence]" % [nxt["label"], nxt["text"], cost], int(book["essence"]) >= cost,
			func() -> void: _act(ProgressBook.upgrade_weapon(book, h)))
	_restore_focus()


func _section(title: String) -> void:
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", GameSettings.font(11))
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.45))
	_list.add_child(l)


func _button(key: String, text: String, enabled: bool, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", GameSettings.font(10))
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL  # même grisé, on peut le lire en le parcourant
	b.set_meta(&"key", key)
	b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	b.pressed.connect(func() -> void:
		_focus_key = key
		action.call())
	_list.add_child(b)


func _act(ok: bool) -> void:
	if ok:
		Sfx.play(&"reward")
		arena.progress_changed()
	refresh()


func _restore_focus() -> void:
	if _focus_key == "":
		return
	for c: Node in _list.get_children():
		if c is Button and String(c.get_meta(&"key", "")) == _focus_key and not c.is_queued_for_deletion():
			(c as Button).grab_focus()
			return
	focus_first()
