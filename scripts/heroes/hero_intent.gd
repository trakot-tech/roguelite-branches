class_name HeroIntent
extends RefCounted
## Intention de jeu d'un héros pour une frame physique. Données pures : lisibles depuis
## les périphériques, injectables par un test ou un bot, et transmises à l'hôte en coop.

const BIT_JUMP_PRESSED: int = 1
const BIT_JUMP_HELD: int = 2
const BIT_ATTACK_PRESSED: int = 4
const BIT_ATTACK_HELD: int = 8
const BIT_ZONE_PRESSED: int = 16
const BIT_DODGE_PRESSED: int = 32
const BIT_INTERACT_HELD: int = 64
## En conversation avec un PNJ (maintenu tant que la boîte est ouverte) : la simulation, chez l'hôte comme dans la
## prédiction de l'invité, immobilise le héros (Hero.step). Protocole 4.
const BIT_TALKING: int = 128
## Début guidé actif pour ce joueur (DEBUT_GUIDE.md §6) : l'hôte arme le sac lesté du Refuge aussi pour l'invité
## débutant. Aucun effet sur la simulation ; un hôte d'une version sans guide ignore ce bit (protocole inchangé).
const BIT_GUIDED: int = 256
## Fronts (« pressed ») : à ne consommer qu'une fois côté hôte.
const EDGE_BITS: int = BIT_JUMP_PRESSED | BIT_ATTACK_PRESSED | BIT_ZONE_PRESSED | BIT_DODGE_PRESSED

var move: float = 0.0
var aim: Vector2 = Vector2.ZERO
var jump_pressed: bool = false
var jump_held: bool = false
var attack_pressed: bool = false
var attack_held: bool = false
var zone_pressed: bool = false
var dodge_pressed: bool = false
## Maintenir « interagir » près d'un allié à terre pour le relever.
var interact_held: bool = false
var talking: bool = false
var guided: bool = false


func read_device() -> void:
	move = Input.get_axis("move_left", "move_right")
	aim = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	jump_pressed = Input.is_action_just_pressed("jump")
	jump_held = Input.is_action_pressed("jump")
	attack_pressed = Input.is_action_just_pressed("attack")
	attack_held = Input.is_action_pressed("attack")
	zone_pressed = Input.is_action_just_pressed("zone")
	dodge_pressed = Input.is_action_just_pressed("dodge")
	interact_held = Input.is_action_pressed("interact")


## Les fronts (« pressed ») ne valent que pour une frame.
func clear_edges() -> void:
	jump_pressed = false
	attack_pressed = false
	zone_pressed = false
	dodge_pressed = false


func flags() -> int:
	var f: int = 0
	if jump_pressed: f |= BIT_JUMP_PRESSED
	if jump_held: f |= BIT_JUMP_HELD
	if attack_pressed: f |= BIT_ATTACK_PRESSED
	if attack_held: f |= BIT_ATTACK_HELD
	if zone_pressed: f |= BIT_ZONE_PRESSED
	if dodge_pressed: f |= BIT_DODGE_PRESSED
	if interact_held: f |= BIT_INTERACT_HELD
	if talking: f |= BIT_TALKING
	if guided: f |= BIT_GUIDED
	return f


## Forme compacte pour le réseau : [move, aim.x, aim.y, drapeaux].
func pack() -> PackedFloat32Array:
	return PackedFloat32Array([move, aim.x, aim.y, float(flags())])


## Applique un paquet. Les fronts reçus s'AJOUTENT aux fronts pas encore consommés
## (aucun appui perdu si plusieurs paquets arrivent entre deux pas de l'hôte).
func merge_packed(data: PackedFloat32Array) -> void:
	if data.size() < 4:
		return
	# Valeurs venant du réseau : NaN/infini neutralisés, puis bornées.
	move = clampf(_finite(data[0]), -1.0, 1.0)
	aim = Vector2(clampf(_finite(data[1]), -1.0, 1.0), clampf(_finite(data[2]), -1.0, 1.0))
	var f: int = int(_finite(data[3]))
	jump_held = (f & BIT_JUMP_HELD) != 0
	attack_held = (f & BIT_ATTACK_HELD) != 0
	interact_held = (f & BIT_INTERACT_HELD) != 0
	talking = (f & BIT_TALKING) != 0
	guided = (f & BIT_GUIDED) != 0
	jump_pressed = jump_pressed or (f & BIT_JUMP_PRESSED) != 0
	attack_pressed = attack_pressed or (f & BIT_ATTACK_PRESSED) != 0
	zone_pressed = zone_pressed or (f & BIT_ZONE_PRESSED) != 0
	dodge_pressed = dodge_pressed or (f & BIT_DODGE_PRESSED) != 0


static func _finite(x: float) -> float:
	return x if is_finite(x) else 0.0


func copy_from(other: HeroIntent) -> void:
	move = other.move
	aim = other.aim
	jump_pressed = other.jump_pressed
	jump_held = other.jump_held
	attack_pressed = other.attack_pressed
	attack_held = other.attack_held
	zone_pressed = other.zone_pressed
	dodge_pressed = other.dodge_pressed
	interact_held = other.interact_held
	talking = other.talking
	guided = other.guided
