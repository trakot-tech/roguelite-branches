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
## V2.2 (protocole 6) : attaque lourde, défense, technique rapide, ultime. Un drapeau flottant 32 bits reste exact.
const BIT_HEAVY_PRESSED: int = 512
const BIT_HEAVY_HELD: int = 1024
const BIT_GUARD_PRESSED: int = 2048
const BIT_TECH_PRESSED: int = 4096
const BIT_ULTIMATE_PRESSED: int = 8192
## V3.4b : bouton de voie (compétences actives de la Faucheuse). Bit 22 : après la visée (bits 14 à 21),
## toujours exact dans un flottant 32 bits.
const BIT_VOIE_PRESSED: int = 1 << 22
## Haut + voie (compétence de rang 9) : un appui à part, décidé au moment de l'appui, pour que l'hôte lance la même
## compétence même si le paquet de l'appui est perdu ou fusionné (relecture ChatGPT V3.4b). 1 << 23 reste exact.
const BIT_VOIE_HAUT_PRESSED: int = 1 << 23
## Fronts (« pressed ») : à ne consommer qu'une fois côté hôte.
const EDGE_BITS: int = BIT_JUMP_PRESSED | BIT_ATTACK_PRESSED | BIT_ZONE_PRESSED | BIT_DODGE_PRESSED \
	| BIT_HEAVY_PRESSED | BIT_GUARD_PRESSED | BIT_TECH_PRESSED | BIT_ULTIMATE_PRESSED | BIT_VOIE_PRESSED | BIT_VOIE_HAUT_PRESSED
## Visée au second stick (V2.3), dans les bits 14 à 21 : 0 = stick au repos, 1 à 255 = direction (pas de 1,4°). L'hôte et la
## prédiction lisent la même valeur arrondie.
const AIM_SHIFT: int = 14
const AIM_STEPS: int = 255
## Nombre de fronts, dans l'ordre fixe de edges() (compteurs cumulés du paquet réseau).
const EDGE_COUNT: int = 10

var move: float = 0.0
var aim: Vector2 = Vector2.ZERO
var shoot: int = 0
var jump_pressed: bool = false
var jump_held: bool = false
var attack_pressed: bool = false
var attack_held: bool = false
var zone_pressed: bool = false
var dodge_pressed: bool = false
var heavy_pressed: bool = false
var heavy_held: bool = false
var guard_pressed: bool = false
var tech_pressed: bool = false
var ultimate_pressed: bool = false
var voie_pressed: bool = false
var voie_haut_pressed: bool = false
## Maintenir « interagir » près d'un allié à terre pour le relever.
var interact_held: bool = false
var talking: bool = false
var guided: bool = false


func read_device() -> void:
	move = Input.get_axis("move_left", "move_right")
	aim = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	shoot = encode_aim(Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down", 0.15))
	jump_pressed = Input.is_action_just_pressed("jump")
	jump_held = Input.is_action_pressed("jump")
	attack_pressed = Input.is_action_just_pressed("attack")
	attack_held = Input.is_action_pressed("attack")
	zone_pressed = Input.is_action_just_pressed("zone")
	dodge_pressed = Input.is_action_just_pressed("dodge")
	heavy_pressed = Input.is_action_just_pressed("heavy")
	heavy_held = Input.is_action_pressed("heavy")
	guard_pressed = Input.is_action_just_pressed("guard")
	tech_pressed = Input.is_action_just_pressed("tech")
	ultimate_pressed = Input.is_action_just_pressed("ultimate")
	var voie_now: bool = Input.is_action_just_pressed("voie")
	var up: bool = aim.y < -0.5
	voie_pressed = voie_now and not up
	voie_haut_pressed = voie_now and up
	interact_held = Input.is_action_pressed("interact")


static func encode_aim(v: Vector2) -> int:
	if not v.is_finite() or v.length() < 0.01:
		return 0
	return 1 + posmod(roundi(v.angle() / TAU * AIM_STEPS), AIM_STEPS)


## Direction visée au second stick, ou zéro s'il est au repos.
func shoot_dir() -> Vector2:
	return Vector2.ZERO if shoot <= 0 else Vector2.from_angle(TAU * float(shoot - 1) / AIM_STEPS)


## Les fronts (« pressed ») ne valent que pour une frame.
func clear_edges() -> void:
	jump_pressed = false
	attack_pressed = false
	zone_pressed = false
	dodge_pressed = false
	heavy_pressed = false
	guard_pressed = false
	tech_pressed = false
	ultimate_pressed = false
	voie_pressed = false
	voie_haut_pressed = false


## Fronts dans l'ordre du paquet réseau.
func edges() -> Array[bool]:
	return [jump_pressed, attack_pressed, zone_pressed, dodge_pressed, heavy_pressed, guard_pressed, tech_pressed, ultimate_pressed, voie_pressed, voie_haut_pressed]


## Ajoute des fronts (même ordre que edges()) à ceux pas encore consommés.
func add_edges(e: Array[bool]) -> void:
	jump_pressed = jump_pressed or e[0]
	attack_pressed = attack_pressed or e[1]
	zone_pressed = zone_pressed or e[2]
	dodge_pressed = dodge_pressed or e[3]
	heavy_pressed = heavy_pressed or e[4]
	guard_pressed = guard_pressed or e[5]
	tech_pressed = tech_pressed or e[6]
	ultimate_pressed = ultimate_pressed or e[7]
	voie_pressed = voie_pressed or e[8]
	voie_haut_pressed = voie_haut_pressed or e[9]


func flags() -> int:
	var f: int = 0
	if jump_pressed: f |= BIT_JUMP_PRESSED
	if jump_held: f |= BIT_JUMP_HELD
	if attack_pressed: f |= BIT_ATTACK_PRESSED
	if attack_held: f |= BIT_ATTACK_HELD
	if zone_pressed: f |= BIT_ZONE_PRESSED
	if dodge_pressed: f |= BIT_DODGE_PRESSED
	if heavy_pressed: f |= BIT_HEAVY_PRESSED
	if heavy_held: f |= BIT_HEAVY_HELD
	if guard_pressed: f |= BIT_GUARD_PRESSED
	if tech_pressed: f |= BIT_TECH_PRESSED
	if ultimate_pressed: f |= BIT_ULTIMATE_PRESSED
	if voie_pressed: f |= BIT_VOIE_PRESSED
	if voie_haut_pressed: f |= BIT_VOIE_HAUT_PRESSED
	if interact_held: f |= BIT_INTERACT_HELD
	if talking: f |= BIT_TALKING
	if guided: f |= BIT_GUIDED
	f |= clampi(shoot, 0, AIM_STEPS) << AIM_SHIFT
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
	heavy_held = (f & BIT_HEAVY_HELD) != 0
	interact_held = (f & BIT_INTERACT_HELD) != 0
	talking = (f & BIT_TALKING) != 0
	guided = (f & BIT_GUIDED) != 0
	shoot = (f >> AIM_SHIFT) & 0xFF
	add_edges([(f & BIT_JUMP_PRESSED) != 0, (f & BIT_ATTACK_PRESSED) != 0, (f & BIT_ZONE_PRESSED) != 0,
		(f & BIT_DODGE_PRESSED) != 0, (f & BIT_HEAVY_PRESSED) != 0, (f & BIT_GUARD_PRESSED) != 0,
		(f & BIT_TECH_PRESSED) != 0, (f & BIT_ULTIMATE_PRESSED) != 0, (f & BIT_VOIE_PRESSED) != 0,
		(f & BIT_VOIE_HAUT_PRESSED) != 0])


static func _finite(x: float) -> float:
	return x if is_finite(x) else 0.0


func copy_from(other: HeroIntent) -> void:
	move = other.move
	aim = other.aim
	shoot = other.shoot
	jump_pressed = other.jump_pressed
	jump_held = other.jump_held
	attack_pressed = other.attack_pressed
	attack_held = other.attack_held
	zone_pressed = other.zone_pressed
	dodge_pressed = other.dodge_pressed
	heavy_pressed = other.heavy_pressed
	heavy_held = other.heavy_held
	guard_pressed = other.guard_pressed
	tech_pressed = other.tech_pressed
	ultimate_pressed = other.ultimate_pressed
	voie_pressed = other.voie_pressed
	voie_haut_pressed = other.voie_haut_pressed
	interact_held = other.interact_held
	talking = other.talking
	guided = other.guided
