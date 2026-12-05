class_name HeroData
extends Resource
## Paramètres d'un héros jouable. Toutes les valeurs numériques sont [T] (prototype J1-a).

enum Kind { SABREUR, MAGE, FAUCHEUSE }

@export var hero_id: StringName = &""
@export var display_name: String = ""
@export var kind: Kind = Kind.SABREUR
@export var color: Color = Color.WHITE
@export var max_hp: int = 100

@export_group("Déplacement")
@export var run_speed: float = 130.0
@export var ground_accel: float = 1400.0
@export var air_accel: float = 1000.0
@export var gravity: float = 900.0
@export var fall_gravity_mult: float = 1.5
@export var low_jump_gravity_mult: float = 2.2
@export var max_fall_speed: float = 380.0
@export var jump_velocity: float = 345.0
@export var coyote_time: float = 0.1
@export var jump_buffer: float = 0.12
## V3 : sauts supplémentaires en l'air (Faucheuse : double saut).
@export var air_jumps: int = 0

@export_group("Esquive")
@export var dodge_speed: float = 340.0
@export var dodge_duration: float = 0.18
@export var dodge_iframes: float = 0.2
@export var dodge_cooldown: float = 0.5

@export_group("Capacités")
@export var zone_cooldown: float = 4.0
## V2 : défense (parade / bouclier), technique rapide, ultime.
@export var guard_cooldown: float = 1.5
@export var tech_cooldown: float = 3.0
@export var ultimate_cooldown: float = 20.0
@export var ultimate_id: StringName = &""
