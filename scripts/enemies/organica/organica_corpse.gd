class_name OrganicaCorpse
extends Node2D
## Cadavre laissé par un monstre d'Organica. Il reste 8 s, puis disparaît.
## Un Dévoreur peut le manger une seule fois. Purement passif : aucune collision.

const LIFE: float = 8.0

var species: StringName = &""
var stage: int = OrganicaBestiary.ORIGINEL
var monster_id: int = -1
## Jeton partagé avec la liste des cadavres relevables par la Faucheuse (Servant.corpses).
var token: int = 0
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
		return false
	return true


## Le cadavre est mangé : il disparaît. Faux s'il l'avait déjà été.
func consume() -> bool:
	if eaten or is_queued_for_deletion():
		return false
	eaten = true
	remove_from_group(&"organica_corpses")
	queue_free()
	if token != 0:
		Servant.forget_corpse(token)
	return true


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
	draw_rect(Rect2(-8, -4, 16, 4), Color("#30151e"))
	draw_line(Vector2(-6, -4), Vector2(5, -6), Color("#89775d"), 1.0)
