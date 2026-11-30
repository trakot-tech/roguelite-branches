class_name DialogueBox
extends CanvasLayer
## Boîte de dialogue des PNJ, en bas de l'écran (640 × 360) : portrait 48 × 48, nom, 1 à 3 lignes, invite de suite.
## Elle ne cache jamais ceux qui parlent : si le PNJ ou le héros est dans la bande du bas (sol plat, caméra en butée),
## elle remonte juste au-dessus de leurs têtes (place_avoiding) ; le HUD masque alors ses consignes centrales.
## Locale à la machine du joueur qui parle (coop : chacun lit sur son écran ; rien ne se met en pause).
## Le texte est MESURÉ avec la vraie police à la taille courante (« texte agrandi » compris) : une ligne trop large
## est coupée aux espaces, et une boîte qui dépasserait 3 lignes est répartie sur plusieurs pages.

const PANEL_X: float = 8.0
const PANEL_W: float = 624.0
const BOTTOM_MARGIN: float = 6.0
const PAD: float = 8.0
const PORTRAIT: float = 48.0
const GAP: float = 10.0
const MAX_LINES: int = 3
## Haut de la zone libre (sous le bloc d'état du HUD) et écart avec les personnages.
const TOP_LIMIT: float = 44.0
const CLEARANCE: float = 6.0
const NAME_FONT: int = 12
const TEXT_FONT: int = 14
const HINT_FONT: int = 12
const BG := Color(0.07, 0.06, 0.08, 0.92)
const EDGE := Color("#D8D0C0")
const NAME_COLOR := Color(0.93, 0.86, 0.72)
const TEXT_COLOR := Color(0.94, 0.92, 0.88)

var speaker: String = ""
var pages: Array = []  # Array[Array[String]] : lignes affichées de chaque page
var page: int = 0
## Ordonnée du haut de la boîte (-1 : en bas de l'écran).
var _y: float = -1.0

var _panel: Panel
var _portrait: TextureRect
var _name: Label
var _text: Label
var _hint: Label


func _ready() -> void:
	layer = 4  # au-dessus du HUD, sous la pause
	_panel = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var frame := Panel.new()  # cadre du portrait
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.16, 0.14, 0.16)
	fsb.border_color = EDGE.darkened(0.35)
	fsb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", fsb)
	frame.position = Vector2(PAD - 1, PAD - 1)
	frame.size = Vector2(PORTRAIT + 2, PORTRAIT + 2)
	_panel.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(PAD, PAD)
	_portrait.size = Vector2(PORTRAIT, PORTRAIT)
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_panel.add_child(_portrait)
	_name = _label(NAME_COLOR)
	_name.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_text = _label(TEXT_COLOR)
	_hint = _label(EDGE)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	visible = false


func _label(color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_constant_override("line_spacing", 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = false
	_panel.add_child(l)
	return l


func is_open() -> bool:
	return visible


## Police réellement utilisée par le texte (thème par défaut du projet).
func text_font() -> Font:
	return _text.get_theme_font("font")


func text_size() -> int:
	return GameSettings.font(TEXT_FONT)


func line_height() -> float:
	return text_font().get_height(text_size())


## Largeur disponible pour le texte.
func text_width() -> float:
	return PANEL_W - PAD * 2.0 - PORTRAIT - GAP


func panel_height() -> float:
	var name_h: float = GameSettings.TITLE_FONT.get_height(GameSettings.font(NAME_FONT))
	return maxf(PAD + name_h + 2.0 + MAX_LINES * line_height() + PAD, PORTRAIT + PAD * 2.0)


func bottom_y() -> float:
	return 360.0 - BOTTOM_MARGIN - panel_height()


func panel_rect() -> Rect2:
	var h: float = panel_height()
	return Rect2(PANEL_X, _y if _y >= 0.0 else bottom_y(), PANEL_W, h)


## Place la boîte en bas, sauf si elle couvrirait l'un des rectangles (écran) des personnages qui parlent :
## alors juste au-dessus d'eux (ou en dessous s'il n'y a pas la place au-dessus).
func place_avoiding(rects: Array[Rect2]) -> void:
	var h: float = panel_height()
	var y: float = bottom_y()
	if not rects.is_empty():
		var u: Rect2 = rects[0]
		for r: Rect2 in rects:
			u = u.merge(r)
		if Rect2(PANEL_X, y, PANEL_W, h).intersects(u):
			var above: float = u.position.y - CLEARANCE - h
			var below: float = u.end.y + CLEARANCE
			if above >= TOP_LIMIT:
				y = above
			elif below + h <= 360.0 - BOTTOM_MARGIN:
				y = below
	if not is_equal_approx(y, _y):
		_y = y
		if _panel != null:
			_layout()


func is_raised() -> bool:
	return _y >= 0.0 and _y < bottom_y() - 0.5


## Largeur d'une ligne avec la police et la taille courantes (contour compris).
func measure(line: String) -> float:
	return text_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size()).x + 4.0


## Coupe une ligne trop large aux espaces (jamais au milieu d'un mot, sauf mot plus large que la boîte).
func wrap_line(line: String) -> Array[String]:
	var out: Array[String] = []
	if measure(line) <= text_width():
		out.append(line)
		return out
	var cur: String = ""
	for word: String in line.split(" ", false):
		var cand: String = word if cur == "" else cur + " " + word
		if cur != "" and measure(cand) > text_width():
			out.append(cur)
			cur = word
		else:
			cur = cand
	if cur != "":
		out.append(cur)
	return out


## Boîtes (texte avec \n) -> pages d'au plus MAX_LINES lignes mesurées.
func paginate(boxes: Array[String]) -> Array:
	var out: Array = []
	for b: String in boxes:
		var lines: Array[String] = []
		for raw: String in b.split("\n"):
			lines.append_array(wrap_line(raw))
		var i: int = 0
		while i < lines.size():
			out.append(lines.slice(i, i + MAX_LINES))
			i += MAX_LINES
	return out


func open(p_speaker: String, portrait_tex: Texture2D, boxes: Array[String]) -> void:
	speaker = p_speaker
	_portrait.texture = portrait_tex
	pages = paginate(boxes)
	page = 0
	_y = -1.0
	visible = not pages.is_empty()
	_layout()
	_refresh()


## Page suivante ; false s'il n'y en a plus (la boîte doit alors se fermer).
func advance() -> bool:
	if page + 1 >= pages.size():
		return false
	page += 1
	_refresh()
	return true


func close() -> void:
	visible = false
	pages = []
	page = 0


func current_lines() -> Array:
	return pages[page] if page < pages.size() else []


func is_last_page() -> bool:
	return page >= pages.size() - 1


func _layout() -> void:
	var r := panel_rect()
	_panel.position = r.position
	_panel.size = r.size
	var tx: float = PAD + PORTRAIT + GAP
	var name_h: float = GameSettings.TITLE_FONT.get_height(GameSettings.font(NAME_FONT))
	_name.add_theme_font_size_override("font_size", GameSettings.font(NAME_FONT))
	_name.position = Vector2(tx, PAD - 3.0)
	_name.size = Vector2(text_width() * 0.5, name_h)
	_hint.add_theme_font_size_override("font_size", GameSettings.font(HINT_FONT))
	_hint.position = Vector2(tx + text_width() * 0.5, PAD - 3.0)
	_hint.size = Vector2(text_width() * 0.5, name_h)
	_text.add_theme_font_size_override("font_size", text_size())
	_text.position = Vector2(tx, PAD - 3.0 + name_h + 2.0)
	_text.size = Vector2(text_width(), MAX_LINES * line_height())


func _refresh() -> void:
	_name.text = speaker
	_text.text = "\n".join(current_lines())
	var k: String = InputHints.key(&"interact")
	_hint.text = ("%s : fermer" % k) if is_last_page() else ("%s : suite" % k)
