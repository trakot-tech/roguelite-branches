class_name OrganicaCorpse
extends Node2D
## Cadavre laissé par un monstre d'Organica. Il reste 8 s, puis disparaît.
## Un Dévoreur peut le manger une seule fois. Purement passif : aucune collision.

const LIFE: float = 8.0
const FateArt := preload("res://scripts/visual/organica_fate_art.gd")
const MealTrace := preload("res://scripts/visual/organica_meal_trace.gd")

var species: StringName = &""
var stage: int = OrganicaBestiary.ORIGINEL
var monster_id: int = -1
## Jeton partagé avec la liste des cadavres relevables par la Faucheuse (Servant.corpses).
var token: int = 0
var registry: OrganicaBestiary
var eaten: bool = false
var _left: float = LIFE


func _ready() -> void:
	add_to_group(&"organica_corpses")
	z_index = -1


func _process(delta: float) -> void:
	age(delta)


## Avance le temps. Renvoie vrai tant que le cadavre est encore là.
func age(delta: float) -> bool:
	_left -= delta
	if _left <= 0.0 and not is_queued_for_deletion():
		queue_free()
		# Relecture GPT de Floz (11/12) : le corps disparu (8 s) ne reste pas relevable par la Faucheuse (10 s).
		if token != 0:
			Servant.forget_corpse(token)
		return false
	return true


## Le cadavre est mangé : il disparaît. Faux s'il l'avait déjà été.
func consume(_eater_id: int = -1) -> bool:
	if eaten or is_queued_for_deletion():
		return false
	eaten = true
	# Le repas du Dévoreur est déjà compté par son action (act) : ici, seulement le devenir du corps.
	if registry != null and monster_id >= 0:
		registry.mark_eaten(monster_id)
	_show_consumption()
	remove_from_group(&"organica_corpses")
	queue_free()
	if token != 0:
		Servant.forget_corpse(token)
	return true


func _show_consumption() -> void:
	if not is_inside_tree() or GameSettings.effects_scale() <= 0.0:
		return
	var atlas := FateArt.texture(species,stage)
	if atlas == null:
		return
	var trace := MealTrace.new()
	trace.name = "OrganicaMealTrace"
	trace.atlas = atlas
	trace.stage = stage
	trace.position = position
	trace.z_index = z_index
	trace.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_parent().add_child.call_deferred(trace)


## La Faucheuse a relevé ce cadavre : il disparaît et aucun Dévoreur ne peut plus le manger.
## Renvoie vrai si un cadavre a été retiré.
static func claim(parent: Node, wanted: int) -> bool:
	if parent == null or not parent.is_inside_tree() or wanted == 0:
		return false
	for node: Node in parent.get_tree().get_nodes_in_group(&"organica_corpses"):
		var corpse := node as OrganicaCorpse
		if corpse != null and corpse.token == wanted and not corpse.eaten:
			corpse.eaten = true
			corpse.remove_from_group(&"organica_corpses")
			corpse.queue_free()
			return true
	return false


func _draw() -> void:
	var atlas := FateArt.texture(species, stage)
	if atlas != null:
		# Une pose aplatie et ancrée aux mêmes pieds distingue le corps du
		# monstre, sans prolonger ni annoncer artificiellement sa disponibilité.
		FateArt.draw_pose(self, atlas, stage, 0, Vector2(1.0, 0.45), false, Color(0.82, 0.84, 0.91, 0.90))
		return
	draw_rect(Rect2(-8, -4, 16, 4), Color("#30151e"))
	draw_line(Vector2(-6, -4), Vector2(5, -6), Color("#89775d"), 1.0)
