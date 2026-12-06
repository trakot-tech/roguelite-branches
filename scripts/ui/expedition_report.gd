class_name ExpeditionReport
extends Control
## Bilan d'expédition affiché au refuge (victoire comme défaite). Présentation seule : aucune règle.
## Quatre blocs toujours dans le même ordre : ISSUE · GARDÉ · PERDU · MONDE.
## Polices internes >= 12 px, suivent « texte agrandi » ; validation clavier/manette (Entrée, Espace, A).

signal closed

const PANEL_POS: Vector2 = Vector2(20, 8)
const PANEL_SIZE: Vector2 = Vector2(600, 344)
const MARGIN: int = 8
const C_WIN: Color = Color(0.6, 1.0, 0.8)    # même vert que les consignes du HUD
const C_FAIL: Color = Color(1.0, 0.6, 0.5)   # même rouge doux que les erreurs du menu
const C_KEEP: Color = Color(0.6, 1.0, 0.8)
const C_LOST: Color = Color(1.0, 0.75, 0.45) # ambre des avertissements
const C_WORLD: Color = Color(0.75, 0.85, 1.0)
const C_TEXT: Color = Color(0.92, 0.92, 0.92)

var data: Dictionary = {}
var panel: PanelContainer
var labels: Array[Label] = []
var button: Button


## Construit les données du bilan (pur, testable). info : voir test_arena._expedition_summary.
static func build(reason: String, info: Dictionary) -> Dictionary:
	if reason == "hautcreux_intermediaire":
		var kept: String = "Équipement, or et améliorations."
		if info.get("new_retenue_note", false) == true:
			kept += "\nRelevé de la Retenue · à consulter auprès de Vernelle."
		return {"win": true, "title": "Hautcreux traversé · Bilan intermédiaire",
			"sub": "La sortie vers Organica est ouverte.", "kept": kept,
			"lost": "Rien.", "world": "L’expédition se poursuit."}
	var title: String
	var sub: String
	var win: bool = false
	match reason:
		WorldState.HAUTCREUX_TRAVERSE:
			win = true
			title = "Hautcreux traversé"
			sub = "Le Veilleur s’est immobilisé. L’eau passe vers l’aval."
		"fin_contenu":
			win = true
			title = "PALIER 1 FRANCHI"
			if info.get("public_final", false) == true:
				title = "EXPÉDITION PARTIELLE"
				sub = "Battez les trois boss de biome dans la même expédition pour ouvrir la Retenue."
			elif bool(info.get("biomes", false)):
				title = "FIN DU CONTENU DISPONIBLE"
				sub = "Boss des Puits vaincu. Ce n'est pas la fin du jeu : la suite arrive plus tard."
			else:
				sub = "Fin du contenu disponible : l'expédition n'est pas achevée. Merci d'avoir joué !" if bool(info.get("demo_end", true)) else "Le chef est vaincu. L'expédition n'est pas achevée."
		"echec":
			title = "EXPÉDITION ÉCHOUÉE"
			sub = "L'équipe est tombée : aucun palier franchi cette fois."
		"abandon":
			title = "EXPÉDITION ABANDONNÉE"
			sub = "Fermeture volontaire : comptée comme un échec." if bool(info.get("voluntary", false)) else "Interrompue par une panne : comptée comme un échec."
		_:
			title = "RETOUR AU REFUGE"
			sub = "Le chef n'a pas été vaincu : aucun palier franchi."
	var members_text: String = info.get("members_text", "")
	# Seules les chutes changent le membre : sur victoire ou retour, le même membre revient
	# (déjà dit par le titre) et la ligne en plus débordait du panneau en texte agrandi.
	if members_text != "" and not win and reason != "retour":
		sub = members_text + "\n" + sub
	var disc_new: int = int(info.get("new_discoveries", 0))
	var kept: String = "Le monde tel qu'il est maintenant · %d découverte(s)%s · %d technique(s) débloquée(s)%s" % [
		int(info.get("discoveries", 0)), (" (+%d nouvelle(s))" % disc_new) if disc_new > 0 else "",
		int(info.get("techniques", 0)), " (+1 nouvelle)" if bool(info.get("new_technique", false)) else ""]
	var lost: String = "Reliques et équipement d'expédition, technique équipée comprise."
	var camp: String = String(info.get("alignment", ""))
	var camp_text: String = "Camp soutenu : %s" % WorldState.faction_name(StringName(camp)) if camp != "" and camp != String(ConflictState.UNDECIDED) else "Aucun camp soutenu"
	var chief: String = String(info.get("chief_defeated", ""))
	var chief_text: String = "%s vaincu (il bat en retraite)" % _up(WorldState.chief_label(StringName(chief))) if chief != "" else "aucun chef vaincu"
	var world_text: String = "%s · %s\nRéserves d'eau : Puits %d · Crêtes %d" % [camp_text, chief_text, int(info.get("water_puits", 0)), int(info.get("water_cretes", 0))]
	if bool(info.get("biomes", false)):
		world_text = "Monde de la refonte (essai) : rien ne change d'une expédition à l'autre"
	if reason == WorldState.HAUTCREUX_TRAVERSE:
		var itinerary: Array = info.get("completed_biomes", [])
		var places: PackedStringArray = []
		for biome: Variant in itinerary:
			places.append(String(WorldGraph.biome(StringName(str(biome))).get("title", str(biome))))
		places.append("La Retenue")
		world_text = " → ".join(places)
		if info.get("new_retenue_note", false) == true:
			kept += "\nRelevé de la Retenue · à consulter auprès de Vernelle."
	return {"win": win, "title": title, "sub": sub, "kept": kept, "lost": lost, "world": world_text}


static func _up(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func setup(report: Dictionary) -> void:
	data = report
	name = "ExpeditionReport"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.08, 0.11, 0.96)  # fond du menu principal
	style.border_color = C_WIN if bool(data["win"]) else C_FAIL
	style.set_border_width_all(2)
	style.set_content_margin_all(MARGIN)
	panel.add_theme_stylebox_override("panel", style)
	var carton: bool = data.get("carton", false)
	panel.position = Vector2(20, 116) if carton else PANEL_POS
	panel.custom_minimum_size = Vector2(600, 128) if carton else PANEL_SIZE
	panel.size = panel.custom_minimum_size
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	# Le bouton Continuer garde le focus et reste visible sous le contenu.
	var column := VBoxContainer.new()
	panel.add_child(column)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	scroll.add_child(box)
	var inner_w: float = PANEL_SIZE.x - 2.0 * MARGIN - 20.0
	var title := _label(box, data["title"], GameSettings.FONT_ENLARGED, C_WIN if bool(data["win"]) else C_FAIL, inner_w)
	title.add_theme_font_override("font", GameSettings.TITLE_FONT)
	if not carton:
		_label(box, data["sub"], 12, C_TEXT, inner_w)
		_label(box, "GARDÉ", 14, C_KEEP, inner_w, false)
		_label(box, data["kept"], 12, C_TEXT, inner_w)
		_label(box, "PERDU", 14, C_LOST, inner_w, false)
		_label(box, data["lost"], 12, C_TEXT, inner_w)
		_label(box, "MONDE", 14, C_WORLD, inner_w, false)
		_label(box, data["world"], 12, C_TEXT, inner_w)
	button = Button.new()
	button.text = "Continuer (Entrée / Espace / A)"
	button.add_theme_font_size_override("font_size", GameSettings.font(12))
	button.pressed.connect(close)
	column.add_child(button)
	button.grab_focus.call_deferred()


## scalable = false : la taille ne double pas en « texte agrandi » (en-têtes de section, déjà distingués par leur couleur).
func _label(parent: Control, text: String, size: int, color: Color, width: float, scalable: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", GameSettings.font(size, scalable))
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	parent.add_child(l)
	labels.append(l)
	return l


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	# Filet : si le bouton a perdu le focus, jump / interact / validation ferment aussi.
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("jump") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		close()
