class_name OrganicaBeast
extends Beast
## Base des monstres d'Organica (lot 9). Le stade de mutation (lot 8) et
## l'hostilité sont fixés avant l'entrée dans la scène.

## Bonus de PV par stade : Originel +0 %, Muté +25 %, Abomination +50 %.
const STAGE_HP: Array[float] = [1.0, 1.25, 1.5]

var monster_id: int = -1
## Clé de l'espèce dans le registre (OrganicaBestiary.SPECIES), posée par OrganicaPopulation.create.
var kind: StringName = &""
## Faux pour les petits (division, ponte) : pas de cadavre à manger ni à relever.
var corpse_on_death: bool = true
## Registre de l'expédition (posé par OrganicaRoomSpawner) : le cadavre lui dit s'il est relevé ou mangé.
var registry: OrganicaBestiary
var stage: int = OrganicaBestiary.ORIGINEL
var hostility: StringName = OrganicaHostility.DORMANCE
## Actions du déclencheur de l'espèce faites pendant ce combat. La salle les transmet
## au registre des monstres (OrganicaBestiary.record), qui décide de la mutation.
var actions: int = 0
## Répit à l'entrée d'une salle (secondes) : le monstre ne bouge pas et n'attaque pas.
## Un coup reçu le réveille aussitôt. Réglé par OrganicaRoomSpawner.
var grace: float = 0.0

signal acted(id: int, amount: int)


## Deux nœuds sont dans la même salle chargée s'ils ont le même parent (BUG-13) :
## un monstre n'agit jamais sur un monstre ou un cadavre d'une autre salle, même tout proche.
static func same_room(a: Node, b: Node) -> bool:
	return a != null and b != null and a.get_parent() == b.get_parent()


## À appeler avant add_child. Refuse un stade ou un niveau inconnu.
func configure(new_stage: int, level: StringName, id: int = -1) -> bool:
	if new_stage < OrganicaBestiary.ORIGINEL or new_stage > OrganicaBestiary.ABOMINATION:
		return false
	if OrganicaHostility.rank(level) < 0:
		return false
	stage = new_stage
	hostility = level
	monster_id = id
	return true


func _ready() -> void:
	var factors: Vector2 = OrganicaHostility.monster_scale(hostility)
	max_hp = maxi(1, roundi(max_hp * factors.x * STAGE_HP[stage]))
	super()
	damage_mult *= factors.y


## À la mort, laisse un cadavre (une seule fois) que les Dévoreurs peuvent manger.
func _die() -> void:
	var first_death: bool = phase != Phase.DEAD
	super()
	if first_death and leaves_corpse():
		var parent := get_parent()
		if parent != null:
			var corpse := OrganicaCorpse.new()
			corpse.species = species
			corpse.stage = stage
			corpse.monster_id = monster_id
			corpse.token = get_instance_id()
			corpse.registry = registry
			corpse.position = position
			parent.add_child.call_deferred(corpse)


## Partie à 2 : l'invité reçoit le stade (pour le dessin et les règles qui en dépendent).
## Les dégâts sont calculés chez l'hôte : l'invité n'a pas besoin des facteurs d'hostilité.
func net_state() -> Dictionary:
	var s := super()
	s["sg"] = stage
	return s


func apply_net_state(s: Dictionary) -> void:
	var received: Variant = s.get("sg", stage)
	if received is int and received >= OrganicaBestiary.ORIGINEL and received <= OrganicaBestiary.ABOMINATION:
		stage = received
	super(s)


## Le monstre vient de faire une action de son déclencheur.
## Pendant le répit, seul le temps passe (et la gravité) : aucune décision, aucune attaque.
func step(delta: float) -> void:
	if grace > 0.0 and phase != Phase.DEAD:
		# Frappé pendant le répit : il se réveille.
		if _flash > 0.0:
			grace = 0.0
		else:
			grace -= delta
			health.tick(delta)
			velocity.x = 0.0
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
			move_and_slide()
			return
	super(delta)


func act(amount: int = 1) -> void:
	if amount <= 0 or not is_alive():
		return
	actions += amount
	acted.emit(monster_id, amount)


func leaves_corpse() -> bool:
	return corpse_on_death


## Affichage pilote, exclusivement les quatre planches présentes.
static var _pilot_textures: Dictionary = {}


func draw_body_art() -> bool:
	var key: StringName = kind if kind != &"" else ( &"parasite" if species == &"rampant" else species)
	if not SpriteArt.enabled or key not in [&"parasite", &"gardien", &"anticorps", &"sangsue"]:
		return super()
	if not _pilot_textures.has(key):
		var path := "res://art/enemies/organica/%s.png" % key
		_pilot_textures[key] = ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
	var tex: Texture2D = _pilot_textures[key]
	if tex == null or tex.get_size() != Vector2(512, 192):
		return super()
	var time := SpriteArt.now()
	var walking := phase == Phase.IDLE and absf(velocity.x) >= 5.0
	var effect := GameSettings.effects_scale()
	var column := (4 if walking else 0) + posmod(floori(time * (8.0 if walking else 4.0)), 4)
	if phase == Phase.DEAD or (not walking and effect <= 0.0):
		column = 0
	_anim_xf = _anim_transform()
	draw_set_transform_matrix(_anim_xf)
	var size := 0.64 if key == &"parasite" and body_size.is_equal_approx(Vector2(10,7)) else 1.0
	var tint := Color.WHITE if not intangible else Color(1.0,1.0,1.0,0.35)
	var dest := Rect2(-32.0 * size, -58.0 * size, float(facing) * 64.0 * size, 64.0 * size)
	draw_texture_rect_region(tex, dest, Rect2(column * 64, clampi(stage, 0, 2) * 64, 64, 64), tint, false, true)
	if phase != Phase.DEAD and _flash > 0.0 and effect > 0.0:
		draw_rect(Rect2(Vector2(-body_size.x * 0.5, -body_size.y), body_size).grow(1.0),
			GameSettings.flash_color(body_color), false, 1.0)
	_draw_pilot_live_cue()
	super._draw_variant()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_corruption_sign()
	return true


func _draw_pilot_live_cue() -> void:
	pass


## Signe du stade, commun aux 10 espèces : 2 pics d'os quand il est Muté ;
## 4 pics et un contour violet en Abomination. On lit le danger d'un coup d'œil.
func _draw_variant() -> void:
	super()
	if stage == OrganicaBestiary.ORIGINEL or phase == Phase.DEAD:
		return
	var half: float = body_size.x / 2.0
	var top: float = -body_size.y
	var spikes: int = 2 if stage == OrganicaBestiary.MUTE else 4
	for index: int in range(spikes):
		var x: float = -half + body_size.x * (index + 1) / float(spikes + 1)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 2.0, top), Vector2(x + 2.0, top),
			Vector2(x, top - 4.0 - stage * 2.0)]), Color("#e6d9bd"))
	if stage == OrganicaBestiary.ABOMINATION:
		draw_rect(Rect2(-half - 1.0, top - 1.0, body_size.x + 2.0, body_size.y + 2.0), Color("#9272d1"), false, 1.0)
