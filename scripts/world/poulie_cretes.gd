class_name PoulieCretes
extends Node2D
## P04 · G02 : deux postes de contrepoids dans une salle des Crêtes. DÉCORATIF : aucune collision,
## aucun effet de jeu. Chaque poste a 4 crans (0 à 3) ; l'énigme est réglée quand les deux sont sur
## le cran cible. Le nœud ne décide rien : il émet `post_used` et l'hôte (test_arena) tranche.

signal post_used(slot: int, post: int)

const REACH: Vector2 = Vector2(44.0, 56.0)
const CRANS: int = 4
const TARGET: int = 2
const START_CRANS: Array[int] = [0, 3]

## Pieds des deux postes (gauche, droite).
var spots: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var crans: Array[int] = START_CRANS.duplicate()
## Vrai quand l'énigme est réglée dans cette visite (une seule fois).
var solved: bool = false
## Vrai quand le reçu est confirmé au monde : affichage réglé avec un repère gravé.
var confirmed: bool = false
## Actif seulement chez l'hôte (ou en solo) : il lit les touches et émet les demandes.
var authoritative: bool = false
## Fournit les héros présents (Array[Hero]).
var heroes_source: Callable = Callable()
var _held: Dictionary = {}


func setup(left: Vector2, right: Vector2, is_confirmed: bool) -> void:
	spots = [left, right]
	confirmed = is_confirmed
	if confirmed:
		solved = true
		crans = [TARGET, TARGET]
	z_index = -1
	queue_redraw()


func is_solved() -> bool:
	return crans[0] == TARGET and crans[1] == TARGET


## Indice du poste à portée du héros (-1 si aucun).
func post_in_reach(h: Hero) -> int:
	if h == null or h.absent or h.is_dead():
		return -1
	var best: int = -1
	var best_d: float = INF
	for i: int in 2:
		var d: Vector2 = (to_global(spots[i]) - h.global_position).abs()
		if d.x <= REACH.x and d.y <= REACH.y and d.x < best_d:
			best = i
			best_d = d.x
	return best


## Invité : recopie l'état décidé par l'hôte (crans, réglée, confirmée). Une valeur invalide est ignorée.
func show_state(d: Dictionary) -> void:
	var c: Variant = d.get("c")
	if not c is Array or (c as Array).size() != 2:
		return
	for v: Variant in c:
		if not (v is int) or int(v) < 0 or int(v) >= CRANS:
			return
	crans.assign(c)
	solved = d.get("s", false) == true
	confirmed = d.get("ok", false) == true
	queue_redraw()


## Tourne un poste d'un cran (retour au 0 après 3). Vrai si l'énigme vient d'être réglée.
func turn(post: int) -> bool:
	crans[post] = (crans[post] + 1) % CRANS
	queue_redraw()
	if is_solved() and not solved:
		solved = true
		return true
	return false


func _physics_process(_delta: float) -> void:
	if not authoritative or not heroes_source.is_valid() or confirmed:
		return
	var seen: Dictionary = {}
	for h: Hero in heroes_source.call():
		var slot: int = h.player_slot
		if h.absent or h.is_dead():
			continue  # sa touche est oubliée : à son retour, son premier appui compte
		seen[slot] = true
		var held: bool = h.intent.interact_held
		# La même touche relève un allié à terre : relever passe avant, aucun cran ne tourne.
		var reviving: bool = h.state == Hero.State.REVIVING or h.find_downed_ally() != null
		if held and not _held.get(slot, false) and not reviving:
			var post: int = post_in_reach(h)  # une seule fois par image
			if post >= 0:
				post_used.emit(slot, post)
		_held[slot] = held
	for slot: Variant in _held.keys():
		if not seen.has(slot):
			_held.erase(slot)


func _draw() -> void:
	for i: int in 2:
		var foot: Vector2 = spots[i]
		draw_rect(Rect2(foot + Vector2(-5, -34), Vector2(10, 34)), Color(0.36, 0.32, 0.28))
		# Contrepoids : plus il est bas, plus le cran est haut.
		var y: float = -30.0 + float(CRANS - 1 - crans[i]) * 8.0
		draw_rect(Rect2(foot + Vector2(-9, y), Vector2(18, 8)), Color(0.62, 0.58, 0.5))
		if confirmed:
			# Repère gravé : le contrepoids est réglé (simple décor).
			draw_line(foot + Vector2(-6, -8), foot + Vector2(6, -8), Color(0.9, 0.8, 0.45), 1.0)
