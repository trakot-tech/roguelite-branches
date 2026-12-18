class_name Hero
extends CharacterBody2D
## Contrôleur commun des héros jouables (solo et coop).
## Paramètres : HeroData. Attaques : HeroKit. Entrée : HeroIntent (données) — lue au clavier/
## manette, écrite par un bot de test, ou reçue de l'invité par l'hôte en coop.
## En coop, seul l'hôte simule ; chez l'invité le héros n'est qu'un affichage (apply_net_state).
## « DEAD » = à terre : réanimable par un allié ; l'équipe perd quand tous sont à terre.
## Origine du nœud = pieds du personnage.

signal hero_changed(data: HeroData)
signal hurt(info: DamageInfo)
## Geste du héros (&"attack", &"heavy", &"dash") : vibrations du joueur local, y compris l'invité qui prédit.
signal gesture(id: StringName)
signal died
signal revived

const RunMastery = preload("res://scripts/progression/run_mastery.gd")

enum State { NORMAL, LOCKED, DODGE, HURT, DEAD, REVIVING }

## Réanimation risquée [V] : le releveur est immobile et sans attaque pendant REVIVE_TIME,
## un coup reçu l'interrompt et remet la jauge à zéro. Valeurs [T].
const REVIVE_RANGE: float = 30.0
const REVIVE_TIME: float = 2.0
const REVIVE_HP_RATIO: float = 0.3
const REVIVE_IFRAMES: float = 1.0

const ATTACK_BUFFER: float = 0.2
## Mage (décision du joueur, 18/12) : un 2e appui pendant la recharge n'est plus fusionné avec le 1er, il est gardé
## pour le tir suivant. Encodé dans _attack_buffer (déjà répliqué) : au-dessus de ATTACK_QUEUE_MARK = un tir en réserve.
const ATTACK_QUEUE_MARK: float = 0.3
const ATTACK_QUEUE_KEEP: float = 0.26
## Appui sur l'attaque lourde gardé en mémoire (cahier V2 §2).
const HEAVY_BUFFER: float = 0.12
## Action tenue par le kit pendant un verrou (V2.2) ; CHARGE = coup lourd armé, PLUNGE = attaque plongeante.
enum Act { NONE, CHARGE, PLUNGE, GUARD, QUICK, ULTIMATE }
enum B4Defense { GUARD, DODGE, ZONE, ULTIMATE }

const B4_PREPARATION: int = 10
const B4_MELEE_RECOVERY: int = 11
const B4_MAGE_RECOVERY: int = 8
const B4_REFUSED_TICKS: int = 7
var _b4_preparation: int = 0
var _b4_recovery: int = 0
var _b4_refused := Vector4i.ZERO
var _b4_bolt: WeakRef
var _b4_bolt_generation: int = 0
var _b4_mage_unlock_frame: int = -1
var _b4_predicted_flight: int = 0
## Parade (V2.2) : fenêtre parfaite du début, courte protection ensuite (attaque à plusieurs images), riposte offerte.
const PARRY_PERFECT: float = 0.15
const PARRY_TIME: float = 0.3
const PARRY_IFRAMES: float = 0.15
const PERFECT_IFRAMES: float = 0.3
const RIPOSTE_TIME: float = 0.8
const PARRY_STAGGER: float = 0.7
## Verrou « jusqu'à la fin de l'action » : le kit y met fin lui-même.
const ACT_LOCK: float = 9.0
## Invulnérabilité après un coup reçu (évite l'enchaînement de dégâts) [T].
const HURT_IFRAMES: float = 0.7
## Perte de contrôle après un coup [T].
const HURT_STUN: float = 0.25
## Durée pendant laquelle les plateformes sont ignorées après « bas + saut ».
const DROP_THROUGH_TIME: float = 0.2
## Sous ce facteur de déplacement, un verrou d'attaque interdit aussi le saut.
const JUMP_IN_LOCK_MIN_FACTOR: float = 0.5
const BODY_SIZE := Vector2(14, 30)

@export var data: HeroData
@export var use_device_input: bool = true
## Joueur qui contrôle ce héros (1 = hôte ou solo, 2 = invité).
@export var player_slot: int = 1

## Progression de la réanimation, portée par le héros À TERRE.
var revive_progress: float = 0.0
## Invité déconnecté : héros conservé hors jeu (ni ciblé, ni simulé) en attendant son retour.
var absent: bool = false
static var _NO_INTENT: HeroIntent = HeroIntent.new()
## Conversation avec un PNJ en cours (NpcTalk) : le héros ne bouge pas, ses commandes sont neutralisées.
var dialogue_lock: bool = false
## Étiquette « J1 / J2 » au-dessus de la tête (activée en coop).
var show_player_tag: bool = false
var _last_auth_state: State = State.NORMAL
var _revive_target: Hero

var intent := HeroIntent.new()
var state: State = State.NORMAL
## Corde (Puits Cloisons) : zone où les pieds peuvent grimper (vide = aucune corde dans la salle).
## Posée par l'arène au chargement de la salle, chez l'hôte comme chez l'invité.
var rope: Rect2 = Rect2()
## Sens de la sortie en haut de la corde (+1 : vers la droite).
var rope_exit_dir: int = 1
var on_rope: bool = false
var _net_rope_art: int = 0  # affichage du héros distant seulement
## Corde de la salle courante, posée par l'arène : vaut aussi pour un héros créé après le chargement (invité tardif).
static var sector_rope: Rect2 = Rect2()
var _rope_exit_time: float = 0.0
const ROPE_EXIT_TIME := 0.4
const ROPE_SPEED := 146.0
const ROPE_TOP_IMPULSE := 232.0
const ROPE_TOP_PUSH := 90.0
const ROPE_RELEASE_PUSH := 110.0
var facing: int = 1
var combo_step: int = 0
var primary_cd := Cooldown.new()
var zone_cd := Cooldown.new()
var dodge_cd := Cooldown.new()
var guard_cd := Cooldown.new()
var tech_cd := Cooldown.new()
var ultimate_cd := Cooldown.new()
const ULTIMATE_CHARGE_MAX: float = 100.0
## Décision [V] du 06/12 : jauge plus rapide, environ 6 ennemis ordinaires (au lieu de 10).
const ULTIMATE_CHARGE_PER_HP: float = 0.2
const ULTIMATE_KILL_BONUS: float = 4.0
const ULTIMATE_NAMES: Dictionary = {
	&"tempete_de_lames": "Tempête de lames",
	&"coupe_de_precision": "Coupe de précision",
	&"pluie_d_etoiles": "Pluie d’étoiles",
	&"rayon_bref_oriente": "Rayon bref orienté",
	&"legion_spectrale": "Légion spectrale",
	&"balayage_de_faux": "Balayage de faux",
}
var ultimate_charge: float = 0.0
var _ultimate_ready_count: int = 0
var _seen_ultimate_ready: int = -1
# L’interface de l’invité lit cet état même si le rejeu avance la simulation locale.
var _ultimate_view: Dictionary = {}
var ultimate_id: StringName = &"":
	set(id):
		if not is_instance_valid(kit):
			ultimate_id = &""
		elif kit.supports_ultimate(id):
			ultimate_id = id
		else:
			ultimate_id = kit.default_ultimate_id()
var kit: HeroKit

var _coyote: float = 0.0
var _jump_buffer: float = 0.0
var _attack_buffer: float = 0.0
## Game Feel V2 · M02 (essai SabreurKit.pilot_m02) : vrai si le coup léger en mémoire a été appuyé avant la lourde.
var _attack_first: bool = false
const B3_INPUT_TICKS := 12
const B3_PRIMARY := 1
const B3_HEAVY := 2
var _b3_inputs: Array[int] = []
var _b3_head_ticks: int = 0
var _b3_in_heavy: bool = false
# Le second appui promu ne peut pas repousser son échéance par répétition.
var _b3_promoted: bool = false
var _b3_dodge_c: bool = false
var _combo_window: float = 0.0
var _lock_time: float = 0.0
var _lock_move_factor: float = 1.0
var _dodge_time: float = 0.0
var _dodge_dir: Vector2 = Vector2.ZERO
const AIR_JUMP_FACTOR: float = 0.9
var _air_dodge_used: bool = false
## V3 : sauts en l'air déjà faits depuis le dernier appui au sol (double saut de la Faucheuse).
var _air_jumps_used: int = 0
## V3 : bouton d'interaction tenu à l'image précédente (l'exécution part à l'appui, pas en le tenant).
var _interact_was_held: bool = false
## V3 : destination d'une action qui déplace le héros (crochet vers un ennemi massif). Répliquée avec le mouvement,
## pour que l'invité qui prédit son héros rejoue la même propulsion que l'hôte.
var act_target: Vector2 = Vector2.INF
var _hurt_time: float = 0.0
var _drop_time: float = 0.0
var _heavy_buffer: float = 0.0
var act: Act = Act.NONE
var act_time: float = 0.0
## Temps restant pour lancer la riposte (après une parade parfaite).
var riposte_time: float = 0.0
## V2.4 — afflictions posées par les coups des monstres (élément du coup) : poison et brûlure blessent peu à peu
## sans étourdir (hôte et solo seulement) ; givre ralentit (prédit aussi chez l'invité : état de mouvement).
const AFFLICTION_PERIOD: float = 0.5
const AFFLICTIONS: Dictionary = {&"poison": {"time": 3.0, "damage": 2}, &"feu": {"time": 2.0, "damage": 3}}
const SLOW_TIME: float = 1.5
const SLOW_FACTOR: float = 0.6
var slow_time: float = 0.0
## V2.5 — modificateurs de progression (HeroStats) : talents, voie et arme (résumé du carnet du joueur), plus les
## améliorations de l'expédition en cours. Recalculés par refresh_stats().
## Événements qui comptent pour les défis (voies) : émis par l'hôte seulement.
signal progress_stat(stat: StringName)
var stats: Dictionary = HeroStats.empty()
var progress_summary: Dictionary = {}
## V3.4 : image physique de la dernière perte de PV (coup ou affliction) ; -1 = jamais.
var last_hurt_frame: int = -1
var run_upgrades: Array[StringName] = []
## Refonte : reliques à bonus simples (RelicStats) de l'expédition en cours, perdues au retour.
var stat_relics: Array[StringName] = []
## Esquives supplémentaires disponibles pendant la recharge (talent « double dash »).
## Stade d'arme reçu de l'hôte (vue invitée).
var _weapon_view: int = 0
var dodge_spare: int = 0
var _dodge_struck: Dictionary = {}
const DODGE_STRIKE_DAMAGE: int = 8
var afflictions: Dictionary = {}
var _affliction_clock: float = 0.0
# Mêmes horloges quand plusieurs pas d’entrées sont rattrapés dans une seule image hôte.
var _remote_affliction_frame: int = -1
var _remote_guard_frame: int = -1
var _affliction_view: int = 0
## Parades réussies, parfaites comptées à part : l'invité en déduit ses retours (son, éclat, vibration).
var parries: int = 0
var perfect_parries: int = 0
var _seen_parries: Array = []
## Juice : coups ayant touché (hôte/solo) et coup le plus marquant de la fenêtre récente (code stable de Juice.HITS),
## transmis à l'invité pour qu'il voie le même gel et sente sa secousse.
var juice_count: int = 0
var juice_last: int = 0
var juice_frame: int = -1000
var juice_sent: bool = false
## Invité : dernier compteur reçu ; -1 tant qu'aucun instantané (rien n'est rejoué au premier).
var _seen_juice: int = -1

## Statistiques de session (équilibrage, rapports de bots).
var damage_taken: int = 0
var hits_taken: int = 0
## Esquives parfaites constatées par la simulation, sur la durée de vie de ce héros.
var perfect_dodges: int = 0

@onready var health: Health = $Health
@onready var _body_collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	art.attach(self)
	add_to_group(&"heroes")
	hurt.connect(func(_i: DamageInfo) -> void: Sfx.play(&"hurt"))
	process_physics_priority = Combat.PRIORITY_HERO
	health.auto_tick = false
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	# Un appui sur l'angle d'une plateforme compte comme du sol : sinon le héros reste perché,
	# ne peut plus sauter et glisse lentement (constaté par les tests de parcours, J3).
	floor_max_angle = deg_to_rad(60.0)
	floor_snap_length = 4.0
	apply_data(data)


func apply_data(new_data: HeroData) -> void:
	if data != null and new_data != null and data.hero_id != new_data.hero_id:
		mastery.restore(null, false)
	_dodge_can_earn_mastery = false
	_dodge_can_count_perfect = false
	data = new_data
	if data == null:
		return
	refresh_stats()
	kit = HeroKit.create(data.kind)
	ultimate_id = data.ultimate_id
	health.max_hp = data.max_hp
	health.reset()
	primary_cd.reset()
	zone_cd.reset()
	dodge_cd.reset()
	guard_cd.reset()
	tech_cd.reset()
	ultimate_cd.reset()
	ultimate_charge = 0.0
	_reset_entrance_motion()
	hero_changed.emit(data)
	queue_redraw()


## Arrivée à un seuil avec le kit, les PV et les recharges de l'expédition.
func enter_biome_room(at: Vector2) -> void:
	global_position = at
	_cancel_revive()
	_reset_entrance_motion()
	_jump_buffer = 0.0
	_air_jumps_used = 0
	_air_dodge_used = false
	_dodge_can_earn_mastery = false
	_dodge_can_count_perfect = false
	intent.copy_from(HeroIntent.new())


func _reset_entrance_motion() -> void:
	_clear_b3_inputs()
	_b4_reset()
	state = State.NORMAL
	act = Act.NONE
	riposte_time = 0.0
	_heavy_buffer = 0.0
	art.play_pose(&"", 0.0)
	reset_combo()
	_lock_time = 0.0
	_attack_buffer = 0.0
	_hurt_time = 0.0
	velocity = Vector2.ZERO


## Change de personnage EN JEU sans aucun avantage : même proportion de PV, recharges en
## cours conservées, réanimation interrompue. (apply_data, lui, remet tout à neuf.)
func swap_data(new_data: HeroData) -> void:
	_cancel_revive()
	var ratio: float = float(health.hp) / float(maxi(health.max_hp, 1))
	# Recharges conservées EN PROPORTION (jamais remises à zéro par un changement de héros).
	var zone_frac: float = zone_cd.remaining / maxf(data.zone_cooldown, 0.001)
	var dodge_frac: float = dodge_cd.remaining / maxf(data.dodge_cooldown, 0.001)
	var primary_left: float = primary_cd.remaining
	var extra: Array[float] = extra_cooldowns()
	var inv: float = health.invulnerable_time
	apply_data(new_data)
	# Arrondi au désavantage du joueur : aucun PV gagné en changeant de héros.
	health.hp = clampi(floori(health.max_hp * ratio), 1, health.max_hp)
	health.invulnerable_time = inv
	zone_cd.start(data.zone_cooldown)
	zone_cd.remaining = clampf(zone_frac, 0.0, 1.0) * data.zone_cooldown
	dodge_cd.start(data.dodge_cooldown)
	dodge_cd.remaining = clampf(dodge_frac, 0.0, 1.0) * data.dodge_cooldown
	primary_cd.remaining = primary_left
	restore_extra_cooldowns(extra)
	# Équipement : reliques réservées à l'autre héros et technique incompatible retirées (pas de
	# transfert, pas de duplication : c'est le même équipement, filtré).
	loadout.strip_incompatible(data.hero_id)


## Remet le héros en jeu (arène de test) sans changer de personnage.
func revive(at: Vector2) -> void:
	global_position = at
	apply_data(data)


## Recharges V2 restantes [défense, technique rapide, ultime] : gardées au changement de héros ou de secteur.
func extra_cooldowns() -> Array[float]:
	return [guard_cd.remaining, tech_cd.remaining, ultimate_cd.remaining]


## Tolère une sauvegarde plus ancienne ou invalide (aucune recharge en cours).
func restore_extra_cooldowns(raw: Variant) -> void:
	var cds: Array[Cooldown] = [guard_cd, tech_cd, ultimate_cd]
	var full: Array[float] = [data.guard_cooldown, data.tech_cooldown, data.ultimate_cooldown]
	for i: int in cds.size():
		var left: float = 0.0
		if raw is Array and i < raw.size() and (raw[i] is float or raw[i] is int) and is_finite(float(raw[i])):
			left = clampf(float(raw[i]), 0.0, full[i])
		cds[i].start(full[i])
		cds[i].remaining = left


func is_dead() -> bool:
	return state == State.DEAD


## Relevé par un allié : PV partiels et courte invulnérabilité.
func revive_in_place(hp_ratio: float = REVIVE_HP_RATIO) -> void:
	health.hp = maxi(1, ceili(health.max_hp * hp_ratio))
	health.grant_invulnerability(REVIVE_IFRAMES)
	state = State.NORMAL
	revive_progress = 0.0
	velocity = Vector2.ZERO
	art.play_pose(&"get_up", HeroArt.GET_UP_TIME)
	revived.emit()


## Met le héros hors jeu (invité déconnecté) ou le remet en jeu. Son état est conservé.
func set_absent(value: bool) -> void:
	absent = value
	visible = not value
	if value:
		_dodge_can_count_perfect = false
		_cancel_revive()
		cancel_act()
		remove_from_group(&"heroes")
		collision_layer = 0
		process_mode = Node.PROCESS_MODE_DISABLED
		intent = HeroIntent.new()  # P04 · G06 : un joueur parti ne garde aucune commande (ni drapeau de conversation)
		# Relecture GPT de Bobby (11/12) : ni saut, ni coup, ni lourde gardés en mémoire pour son retour.
		_jump_buffer = 0.0
		_attack_buffer = 0.0
		_heavy_buffer = 0.0
		_attack_first = false
		_clear_b3_inputs()
	else:
		add_to_group(&"heroes")
		collision_layer = Combat.HERO_MASK
		process_mode = Node.PROCESS_MODE_INHERIT
		intent = HeroIntent.new()


func is_reviving() -> bool:
	return state == State.REVIVING


## Appelé par les attaques ennemies. Les i-frames (esquive ou après coup) annulent le coup.
func receive_hit(info: DamageInfo, source: Node) -> bool:
	if state == State.DEAD or absent:
		return false
	if is_instance_valid(source) and source is EnemyProjectile and source.is_queued_for_deletion():
		return false
	if act == Act.GUARD and try_parry(info, source):
		return true  # coup traité : il ne retouchera pas à l'image suivante
	var hp_before: int = health.hp
	if not health.apply_damage(info):
		if state == State.DODGE and health.is_invulnerable() \
				and info.amount > 0 and info.source_slot == 0 and is_instance_valid(source) \
				and (source is Enemy or source is EnemyProjectile):
			_confirm_evade()
		return false
	damage_taken += info.amount
	hits_taken += 1
	if health.hp < hp_before:
		last_hurt_frame = Engine.get_physics_frames()  # V3.4 : défi « sans être touchée »
	if not predicting:
		kit.on_hurt(self, hp_before - health.hp)  # PV réellement perdus
	_afflict(info.element)
	riposte_time = 0.0
	reset_combo()
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	_clear_b3_inputs()
	cancel_act()
	_cancel_revive()
	hurt.emit(info)
	if health.is_dead():
		_b4_reset()
		state = State.DEAD
		revive_progress = 0.0
		velocity = Vector2(info.knockback.x * 0.5, -120.0)
		fall_cause = info.ability_id if info.ability_id != &"" else &"chute de l'équipe"
		died.emit()
		return true
	health.grant_invulnerability(HURT_IFRAMES)
	state = State.HURT
	_hurt_time = HURT_STUN
	velocity = info.knockback
	return true


## Parade d'un coup hostile admissible. Seul le bouclier couvre tous les côtés.
## Une parfaite ouvre une riposte et étourdit l'ennemi ordinaire. Décidé par l'hôte.
func try_parry(info: DamageInfo, source: Node) -> bool:
	if predicting or predicted or not info.parryable or info.amount <= 0 or health.is_invulnerable():
		return false
	if not is_instance_valid(source) or not (source is Enemy or source is EnemyProjectile):
		return false
	var shot := source as EnemyProjectile
	if shot != null and not shot.can_be_parried():
		return false
	var from := source as Node2D
	var side: float = from.global_position.x - global_position.x
	if shot != null and absf(shot.velocity.x) > 1.0:
		side = -shot.velocity.x  # déjà sur le héros : sens de la trajectoire
	if not kit.guards_all_sides() and absf(side) > 2.0 and signf(side) != float(facing):
		return false
	var perfect: bool = act_time <= PARRY_PERFECT * (1.0 + float(stats[&"parry_window"])) + kit.perfect_guard_bonus(self)
	# La mise en file est immédiate, même si la libération attend la fin de la frame.
	if shot != null:
		shot.queue_free()
	health.grant_invulnerability(PERFECT_IFRAMES if perfect else PARRY_IFRAMES)
	parries += 1
	cancel_act()
	if perfect:
		perfect_parries += 1
		progress_stat.emit(&"perfect_guards")
		riposte_time = RIPOSTE_TIME
		if source is Enemy:
			(source as Enemy).parried.call_deferred(PARRY_STAGGER)  # après son pas : il utilise encore son attaque
		if shot != null and shot.reflectable:
			kit.deflect(self, shot)
	_parry_feedback(perfect)
	return true


func _parry_feedback(perfect: bool) -> void:
	_seen_parries = [parries, perfect_parries]
	kit.parry_fx(perfect)
	Sfx.play(&"parry", 1.4 if perfect else 1.0)
	gesture.emit(&"parry" if perfect else &"attack")


func _physics_process(delta: float) -> void:
	if predicted or input_driven:
		return  # invité : prédit par NetSync ; héros invité chez l'hôte : avancé d'un pas par intention reçue
	if use_device_input:
		intent.read_device()
	step(delta)
	intent.clear_edges()


# --- Prédiction locale (héros de l'invité, chez l'invité) --------------------------
## Le héros local de l'invité simule SON MOUVEMENT immédiatement (course, saut, esquive,
## verrous d'attaque) ; tout le reste (dégâts, PV, projectiles, collisions de combat,
## invulnérabilités, résultats) reste décidé par l'hôte. À chaque instantané, NetSync repart
## de l'état autoritaire, rejoue les intentions non encore appliquées par l'hôte et absorbe
## l'écart dans un décalage VISUEL qui s'estompe (aucune téléportation visible).

## Héros prédit (chez l'invité) : son _physics_process ne fait rien, NetSync le pilote.
var predicted: bool = false
## Chez l'hôte : le héros de l'invité n'avance que d'un pas par intention reçue (rythme de l'invité).
var input_driven: bool = false
## État « au sol » transmis par l'hôte avec le mouvement (réconciliation).
var _auth_on_floor: bool = true
## Slot de l'invité (= NetSync.GUEST_SLOT, recopié pour éviter un cycle de chargement hero ↔ NetSync).
const GUEST_SLOT_ID: int = 2

## Équipement temporaire de l'expédition (reliques, technique), tenu par l'hôte (J5-b).
var loadout := Loadout.new()
var mastery := RunMastery.new()
## Activée uniquement dans les secteurs d'expédition, hors refuge.
var mastery_active: bool = false
var _dodge_can_earn_mastery: bool = false
var _dodge_can_count_perfect: bool = false
var _dodge_origin_rect: Rect2
## Compteur de touches (relique Écho de frappe).
var echo_count: int = 0
## Effets différés en attente (hôte) : {"t", "kind", "pos"}.
var _deferred: Array[Dictionary] = []
var _deferred_window: Array[float] = []
var _clock_fx: float = 0.0
## Vrai pendant un pas de prédiction : les kits n'infligent ni ne créent rien.
var predicting: bool = false
## Vrai pendant le rejeu de réconciliation : pas d'effets visuels en double.
var replaying: bool = false
## Écart d'affichage absorbé lors d'une correction ; décroît vers zéro.
var visual_offset: Vector2 = Vector2.ZERO
const VISUAL_OFFSET_DECAY: float = 0.08
## Planche pixel art (unité 9, visuel seulement) ; vrai pendant _draw si le sprite a été dessiné
## (les kits omettent alors leurs armes géométriques).
var member: Dictionary = {}
var show_member_tag: bool = false
var fall_cause: StringName = &"chute de l'équipe"
var art := HeroArt.new()


func member_label() -> String:
	return data.display_name if member.is_empty() else ClanMember.label(member)
var sprite_drawn: bool = false


## Un pas de simulation de mouvement seul (prédiction ou rejeu).
func predict_step(delta: float) -> void:
	predicting = true
	step(delta)
	predicting = false


## État de mouvement complet (position, vitesse, timers, verrous, recharges) : tout ce qui
## influence le prochain pas. Identique côté hôte et invité pour un rejeu exact.
func movement_state() -> Array:
	var movement: Array = [global_position, velocity, facing, state, _coyote, _jump_buffer, _attack_buffer,
		_combo_window, combo_step, _lock_time, _lock_move_factor, _dodge_time, _dodge_dir,
		_air_dodge_used, _hurt_time, _drop_time, primary_cd.remaining, zone_cd.remaining,
		dodge_cd.remaining, collision_mask, is_on_floor(), _heavy_buffer, act, act_time,
		guard_cd.remaining, tech_cd.remaining, ultimate_cd.remaining, riposte_time, slow_time, dodge_spare, _air_jumps_used,
		act_target, _interact_was_held]
	if is_instance_valid(kit):
		var links: Dictionary = kit.link_state()
		var b4 := _b4_links()
		if not b4.is_empty():
			links["b4_heavy"] = b4
		if ultimate_charge >= ULTIMATE_CHARGE_MAX:
			links["ult_full"] = true
		if _attack_first:
			links["m02_af"] = true
		if _b3_input_on() and (not _b3_inputs.is_empty() or _b3_in_heavy):
			links["b3_input"] = [_b3_inputs.duplicate(), _b3_head_ticks, _b3_in_heavy, _b3_promoted]
		if _b3_input_on() and _b3_dodge_c:
			links["b3_dodge_c"] = true
		if on_rope:
			links["rope"] = true
		if _rope_exit_time > 0.0:
			links["rope_exit"] = _rope_exit_time
		if not links.is_empty():
			movement.append(links)
	return movement


func set_movement_state(m: Array) -> void:
	global_position = m[0]
	velocity = m[1]
	facing = m[2]
	state = int(m[3]) as State
	_coyote = m[4]
	_jump_buffer = m[5]
	_attack_buffer = m[6]
	_combo_window = m[7]
	combo_step = m[8]
	_lock_time = m[9]
	_lock_move_factor = m[10]
	_dodge_time = m[11]
	_dodge_dir = m[12]
	_air_dodge_used = m[13]
	_hurt_time = m[14]
	_drop_time = m[15]
	primary_cd.remaining = m[16]
	zone_cd.remaining = m[17]
	dodge_cd.remaining = m[18]
	collision_mask = m[19]
	_auth_on_floor = bool(m[20]) if m.size() > 20 else true
	if m.size() > 23:
		_heavy_buffer = m[21]
		act = int(m[22]) as Act
		act_time = m[23]
	if m.size() > 27:
		guard_cd.remaining = m[24]
		tech_cd.remaining = m[25]
		ultimate_cd.remaining = m[26]
		riposte_time = m[27]
	if m.size() > 28:
		slow_time = m[28]
	if m.size() > 29:
		dodge_spare = int(m[29])
	if m.size() > 30:
		_air_jumps_used = int(m[30])
	if m.size() > 32:
		act_target = m[31]
		_interact_was_held = bool(m[32])
	if is_instance_valid(kit):
		var payload: Variant = m[33] if m.size() > 33 else null
		var links: Dictionary = payload if payload is Dictionary else {}
		_attack_first = links.get("m02_af", false) == true
		on_rope = links.get("rope", false) == true
		var exit_left: Variant = links.get("rope_exit", 0.0)
		_rope_exit_time = float(exit_left) if exit_left is float or exit_left is int else 0.0
		_restore_b3_inputs(links.get("b3_input"))
		_b3_dodge_c = _b3_input_on() and links.get("b3_dodge_c", false) == true
		_b4_restore_links(links.get("b4_heavy"))
		kit.restore_links(links)
		if predicted:
			# Seul le seuil influe sur le mouvement prédit. Les anciens états l'omettent.
			var full: Variant = links.get("ult_full", false)
			ultimate_charge = ULTIMATE_CHARGE_MAX if full is bool and bool(full) else 0.0


## Après un déplacement direct : recalcule « au sol » SANS bouger, d'après ce que dit l'hôte
## (sinon un héros que l'hôte voit en l'air serait recollé au sol par l'accroche, et inversement).
func refresh_floor() -> void:
	var v := velocity
	var p := global_position
	var snap := floor_snap_length
	if _auth_on_floor:
		velocity = Vector2(0, 60)  # 1 px vers le bas : trouve le sol sous les pieds
	else:
		velocity = Vector2.ZERO
		floor_snap_length = 0.0
	move_and_slide()
	global_position = p
	velocity = v
	floor_snap_length = snap


func _process(delta: float) -> void:
	if visual_offset != Vector2.ZERO:
		visual_offset = visual_offset.lerp(Vector2.ZERO, 1.0 - exp(-delta / VISUAL_OFFSET_DECAY))
		if visual_offset.length() < 0.25:
			visual_offset = Vector2.ZERO
		queue_redraw()


## Image hôte SANS pas autorisé pour l’invité présent : remplace health.tick(delta).
## Ne traite ni intention, ni gravité, ni attaque. Les protections/dégâts actifs suivent
## le temps hôte même lorsque le prochain paquet n’est pas encore arrivé.
func tick_remote_input_silence(delta: float) -> void:
	if not input_driven or absent or data == null or predicted or predicting or replaying:
		return
	health.tick(delta)
	_tick_authoritative_afflictions(delta)
	if act == Act.GUARD:
		if state == State.DEAD:
			cancel_act()
		else:
			_tick_guard_act(delta)


func _tick_guard_act(delta: float) -> void:
	if input_driven and not predicted and not predicting and not replaying:
		var frame := Engine.get_physics_frames()
		if _remote_guard_frame == frame:
			return
		_remote_guard_frame = frame
	kit.tick_act(self, delta)


func step(delta: float) -> void:
	if data == null:
		return
	if dialogue_lock or intent.talking:
		_freeze_for_dialogue()
	# Invulnérabilité au temps de l'hôte (héros invité : NetSync la décompte à chaque image) ;
	# en rejeu, PV et invulnérabilité viennent de l'hôte.
	if not input_driven and not replaying:
		health.tick(delta)
	primary_cd.tick(delta)
	zone_cd.tick(delta)
	dodge_cd.tick(delta)
	guard_cd.tick(delta)
	tech_cd.tick(delta)
	var charging: bool = not ultimate_cd.is_ready()
	ultimate_cd.tick(delta)
	if charging and ultimate_ready() and not predicting and not predicted and not replaying:
		_signal_ultimate_ready()
	if not replaying:
		kit.tick(self, delta)  # effets visuels : pas vieillis par le rejeu
	# Sang-froid (relique) : sous 30 % PV, la zone se recharge moitié plus vite. Prédit aussi chez
	# l'invité (équipement et PV répliqués) : même recharge des deux côtés.
	if loadout.has(&"sang_froid") and health.hp * 10 < health.max_hp * 3:
		zone_cd.tick(delta * 0.5)
	if not predicting and not replaying:
		_tick_deferred(delta)
	_tick_timers(delta)  # les verrous et tampons de mouvement avancent aussi en prédiction et en rejeu

	if is_on_floor():
		_coyote = data.coyote_time
		_air_dodge_used = false
		_air_jumps_used = 0
	if intent.jump_pressed:
		_jump_buffer = data.jump_buffer
	var m02: bool = _m02_on()
	var b3: bool = _b3_input_on()
	if b3:
		_sample_b3_inputs()
	else:
		if intent.attack_pressed or (intent.attack_held and kit.allows_hold_fire()):
			if m02 and intent.attack_pressed and _heavy_buffer <= 0.0:
				_attack_first = true
			if kit is MageKit and intent.attack_pressed and _attack_buffer > 0.0:
				_attack_buffer = ATTACK_QUEUE_MARK + ATTACK_BUFFER  # 2e appui avant le tir : gardé en réserve
			else:
				_attack_buffer = maxf(_attack_buffer, ATTACK_BUFFER) if kit is MageKit else ATTACK_BUFFER
			# Les contacts de la chaîne normale du Sabreur sont différés.
			# Un front pendant une ouverture légère doit survivre jusqu'à
			# la fin de son verrou, sans allonger les fenêtres des autres kits.
			if kit is SabreurKit and not SabreurKit.pilot_p04 and intent.attack_pressed:
				_attack_buffer = (kit as SabreurKit).reprise_buffer(self, delta, _attack_buffer)
		if intent.heavy_pressed:
			if m02 and _attack_buffer <= 0.0:
				_attack_first = false
			_heavy_buffer = ATTACK_BUFFER if m02 else HEAVY_BUFFER

	if _rope_step(delta):
		pass  # sur la corde : ni attaque, ni esquive, ni gravité
	elif state == State.DEAD or state == State.HURT:
		_process_passive(delta)
	elif state == State.DODGE:
		_process_dodge(delta)
	elif state == State.REVIVING:
		_process_reviving(delta)
	else:
		var interact_tap: bool = intent.interact_held and not _interact_was_held
		if state == State.NORMAL and interact_tap and kit.can_execute(self) and kit.execute(self):
			_clear_b3_inputs()  # V3 : B exécute un ennemi achevable ; sinon B garde son rôle habituel
		elif state == State.NORMAL and intent.interact_held and absf(intent.move) <= 0.5 and try_start_revive():
			_clear_b3_inputs()
		elif intent.dodge_pressed and try_dodge():
			_clear_b3_inputs()
		elif intent.guard_pressed and try_guard():
			_clear_b3_inputs()
		elif intent.ultimate_pressed and try_ultimate():
			_clear_b3_inputs()
		elif intent.tech_pressed and try_tech():
			_clear_b3_inputs()
		elif (intent.voie_pressed or intent.voie_haut_pressed) and try_voie(intent.voie_haut_pressed):
			_clear_b3_inputs()
		elif intent.zone_pressed and try_zone():
			_clear_b3_inputs()
		elif b3:
			_dispatch_b3_attack()
		elif _heavy_buffer > 0.0 and state == State.NORMAL and not (m02 and _attack_first and _attack_buffer > 0.0) \
				and kit.heavy(self):
			_heavy_buffer = 0.0
		elif _attack_buffer > 0.0 and try_primary():
			# Réserve du Mage : le tir suivant part dès la fin de la recharge (0,2 s), d'où une marge d'une image et demie.
			_attack_buffer = ATTACK_QUEUE_KEEP if _attack_buffer > ATTACK_QUEUE_MARK else 0.0
		if state != State.DODGE and state != State.REVIVING:
			_process_move(delta)
			if act == Act.GUARD:
				_tick_guard_act(delta)
			elif act != Act.NONE:
				_b4_try_timed_act(delta)
	var touchdown := not is_on_floor() and velocity.y > 0.0
	move_and_slide()
	if not predicting and not replaying:
		if state != State.NORMAL or velocity.y < 0.0:
			art.play_pose(&"", 0.0)
		elif touchdown and is_on_floor() and art.pose_snapshot() >= 0:
			art.play_pose(&"land", HeroArt.LAND_TIME)
	_interact_was_held = intent.interact_held
	if _b4_preparation > 0 or _b4_recovery > 0 or _b4_refused != Vector4i.ZERO or _b4_predicted_flight > 0:
		_b4_finish_step()
	queue_redraw()


## Corde : Haut pour l'attraper quand les pieds sont dans la zone, Haut/Bas pour grimper, Saut pour lâcher.
## Arrivé en haut, le héros est lancé vers la margelle (rope_exit_dir). Renvoie vrai tant qu'il grimpe.
func _rope_step(delta: float) -> bool:
	var zone: Rect2 = rope if rope.has_area() else sector_rope
	if _rope_exit_time > 0.0:
		# Élan de sortie maintenu jusqu'à la margelle, même avec Haut seul.
		_rope_exit_time = maxf(0.0, _rope_exit_time - delta)
		velocity.x = float(rope_exit_dir) * maxf(absf(velocity.x), ROPE_TOP_PUSH)
		if is_on_floor() and velocity.y >= 0.0:
			_rope_exit_time = 0.0
	if not zone.has_area() or state != State.NORMAL or dialogue_lock or intent.talking:
		on_rope = false
		return false
	var inside: bool = zone.grow(1.0).has_point(global_position)
	if not on_rope:
		if not inside or intent.aim.y > -0.5 or velocity.y < -1.0:
			return false
		on_rope = true
		_jump_buffer = 0.0
		_coyote = 0.0
	if not inside:
		on_rope = false
		return false
	global_position.x = zone.get_center().x
	if _jump_buffer > 0.0:
		on_rope = false
		_jump_buffer = 0.0
		var side: int = signi(int(signf(intent.move))) if absf(intent.move) > 0.2 else facing
		facing = side if side != 0 else facing
		velocity = Vector2(ROPE_RELEASE_PUSH * facing, -data.jump_velocity * 0.5)
		return true
	var climb: float = clampf(intent.aim.y, -1.0, 1.0)
	if absf(climb) < 0.3:
		climb = 0.0
	velocity = Vector2(0.0, climb * ROPE_SPEED)
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	if climb < 0.0 and global_position.y <= zone.position.y + 2.0:
		on_rope = false
		facing = rope_exit_dir
		velocity = Vector2(ROPE_TOP_PUSH * rope_exit_dir, -ROPE_TOP_IMPULSE)
		_rope_exit_time = ROPE_EXIT_TIME
	elif climb > 0.0 and is_on_floor():
		on_rope = false
	return true


## Conversation avec un PNJ : aucune commande ne passe (sauf le drapeau de conversation lui-même), tampons de saut et
## d'attaque vidés, arrêt net à l'horizontale (la gravité s'applique toujours). Même règle chez l'hôte, pour le héros
## de l'invité (drapeau reçu dans son intention), et dans la prédiction de l'invité.
func _freeze_for_dialogue() -> void:
	var flag: bool = intent.talking  # le drapeau reçu reste tel quel (jamais posé ici : il ne collerait plus)
	intent.copy_from(_NO_INTENT)
	intent.talking = flag
	_jump_buffer = 0.0
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	_clear_b3_inputs()
	cancel_act()
	velocity.x = 0.0


# --- Réanimation -----------------------------------------------------------

## Allié à terre le plus proche à portée, ou null.
func find_downed_ally() -> Hero:
	var best: Hero = null
	var best_d: float = REVIVE_RANGE
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var other := node as Hero
		if other == null or other == self or not other.is_dead() or other.get_world_2d() != get_world_2d():
			continue
		var d: float = other.global_position.distance_to(global_position)
		if d <= best_d:
			best_d = d
			best = other
	return best


func try_start_revive() -> bool:
	if not is_on_floor():
		return false
	var target := find_downed_ally()
	if target == null:
		return false
	cancel_act()
	_revive_target = target
	state = State.REVIVING
	_attack_buffer = 0.0
	return true


func _process_reviving(delta: float) -> void:
	velocity.x = 0.0
	velocity.y = minf(velocity.y + data.gravity * delta, data.max_fall_speed)
	var target := _revive_target
	var still_valid: bool = target != null and is_instance_valid(target) and target.is_dead() \
		and not target.absent and target.get_world_2d() == get_world_2d() \
		and target.global_position.distance_to(global_position) <= REVIVE_RANGE
	# Lâcher le bouton, bouger ou esquiver interrompt la réanimation (jauge remise à zéro).
	if not still_valid or not intent.interact_held or absf(intent.move) > 0.5 or intent.dodge_pressed:
		_cancel_revive()
		return
	if predicting:
		return  # prédiction : immobilisation locale seulement, la réanimation est décidée par l'hôte
	target.revive_progress += delta
	if target.revive_progress >= REVIVE_TIME:
		target.revive_in_place()
		_revive_target = null
		state = State.NORMAL


func _cancel_revive() -> void:
	if _revive_target != null and is_instance_valid(_revive_target) and not predicting:
		_revive_target.revive_progress = 0.0
	_revive_target = null
	if state == State.REVIVING:
		state = State.NORMAL


# --- État réseau (affichage chez l'invité) ---------------------------------

func rope_art_state() -> int:
	if on_rope:
		return 1
	if _rope_exit_time > 0.0:
		return 2
	return _net_rope_art


func net_state() -> Dictionary:
	var s := {
		"d": data.hero_id, "p": global_position, "v": velocity, "f": facing, "s": state,
		"hp": health.hp, "mhp": health.max_hp, "inv": health.invulnerable_time, "cs": combo_step,
		"zcd": zone_cd.remaining, "zd": zone_cd.duration, "dcd": dodge_cd.remaining,
		"rv": revive_progress, "ab": absent, "k": kit.net_state(), "lo": loadout.to_net(),
	}
	var rope_pose: int = rope_art_state()
	if rope_pose != 0:
		s["rp"] = rope_pose
	s["cds"] = extra_cooldowns()
	var ultimate := ultimate_snapshot()
	ultimate["ready_count"] = _ultimate_ready_count
	s["ult"] = ultimate
	s["par"] = [parries, perfect_parries]
	if juice_count > 0:
		s["jl"] = [juice_count, juice_last]
		juice_sent = true  # le prochain impact, même faible, remplace le code transmis
	if data.kind == HeroData.Kind.SABREUR and riposte_time > 0.0:
		s["riposte_ready"] = true
	if affliction_bits() != 0:
		s["af"] = affliction_bits()
	if not run_upgrades.is_empty():
		s["up"] = run_upgrades.duplicate()
	if not stat_relics.is_empty():
		s["stat_relics"] = stat_relics.duplicate()
	if weapon_stage() > 0:
		s["ws"] = weapon_stage()
	if act != Act.NONE:
		s["act"] = [act, act_time]
	var pose := art.pose_snapshot()
	if state == State.NORMAL and pose != 0:
		s["pose"] = pose
	if not member.is_empty():
		s["member_seed"] = member["seed"]
	if mastery_active:
		s["ma"] = mastery.snapshot()
	# État de mouvement complet : seulement pour le héros que l'invité prédit (instantanés plus légers).
	if player_slot == GUEST_SLOT_ID:
		s["mv"] = movement_state()
	return s


## Applique l'état reçu de l'hôte. `data_lookup` résout l'identifiant de héros en HeroData.
## Héros prédit : le mouvement n'est PAS appliqué ici (NetSync le réconcilie), seulement
## ce que l'hôte décide seul (PV, invulnérabilité, réanimation, absence, personnage).
func apply_net_state(s: Dictionary, data_lookup: Callable) -> void:
	if data == null or data.hero_id != s["d"]:
		apply_data(data_lookup.call(s["d"]))
	var seed_value: Variant = s.get("member_seed")
	if seed_value != member.get("seed") or data.hero_id != member.get("clan"):
		member = ClanMember.read(data.hero_id, seed_value)
	var old_state: State = _last_auth_state
	var old_hp: int = health.hp
	_last_auth_state = int(s["s"]) as State
	if not predicted:
		global_position = s["p"]
		velocity = s["v"]
		facing = s["f"]
		state = _last_auth_state
		var rp: Variant = s.get("rp", 0)
		_net_rope_art = clampi(int(rp), 0, 2) if rp is int else 0
		var held: Variant = s.get("act")
		act = int(held[0]) as Act if held is Array else Act.NONE
		act_time = float(held[1]) if held is Array else 0.0
		restore_extra_cooldowns(s.get("cds"))
		if data.kind == HeroData.Kind.SABREUR:
			var riposte_ready: Variant = s.get("riposte_ready", false)
			riposte_time = RIPOSTE_TIME if riposte_ready is bool and riposte_ready else 0.0
	_apply_net_ultimate(s)
	_affliction_view = int(s.get("af", 0))
	_weapon_view = clampi(int(s.get("ws", 0)), 0, ProgressDefs.weapon_stages(data.hero_id if data != null else &"").size() - 1)
	var stats_changed := _apply_net_stat_relics(s.get("stat_relics", []))
	var ups: Variant = s.get("up", [])
	if ups is Array and str(ups) != str(run_upgrades):
		run_upgrades.clear()
		for u: Variant in ups:
			if ProgressDefs.UPGRADES.has(StringName(str(u))) and run_upgrades.size() < ProgressDefs.UPGRADES_PER_RUN:
				run_upgrades.append(StringName(str(u)))
		stats_changed = true
	if stats_changed:
		refresh_stats()
	var seen: Variant = s.get("par")
	if seen is Array and seen.size() == 2:
		if not _seen_parries.is_empty() and int(seen[0]) > int(_seen_parries[0]):
			var was: int = int(_seen_parries[1])
			parries = int(seen[0])
			perfect_parries = int(seen[1])
			_parry_feedback(perfect_parries > was)
		_seen_parries = [int(seen[0]), int(seen[1])]
	var jl: Variant = s.get("jl")
	var landed_count: int = int(jl[0]) if jl is Array and jl.size() == 2 else 0
	if _seen_juice >= 0 and landed_count > _seen_juice:
		Juice.replay(self, int(jl[1]))
	_seen_juice = landed_count
	health.hp = s["hp"]
	# Mêmes signaux que chez l'hôte, pour les futurs retours visuels/sonores de l'invité.
	if health.hp < old_hp:
		hurt.emit(DamageInfo.make(old_hp - health.hp, &"net"))
	if _last_auth_state == State.DEAD and old_state != State.DEAD:
		died.emit()
	elif old_state == State.DEAD and _last_auth_state != State.DEAD:
		if not s.has("pose") and _last_auth_state == State.NORMAL and float(s["inv"]) > 0.0:
			art.play_pose(&"get_up", minf(HeroArt.GET_UP_TIME, float(s["inv"])))
		revived.emit()
	if _last_auth_state == State.NORMAL:
		art.apply_pose_snapshot(int(s.get("pose", 0)))
	else:
		art.play_pose(&"", 0.0)
	health.max_hp = s["mhp"]
	health.invulnerable_time = s["inv"]
	if not predicted:
		combo_step = s["cs"]
		zone_cd.remaining = s["zcd"]
		dodge_cd.remaining = s["dcd"]
	zone_cd.duration = s["zd"]
	revive_progress = s["rv"]
	if s.has("lo"):
		loadout.from_net(s["lo"])
	var counters: Variant = s.get("ma")
	mastery_active = counters is Array and not counters.is_empty()
	mastery.restore(counters, data.kind == HeroData.Kind.MAGE)
	if bool(s["ab"]) != absent:
		absent = s["ab"]
		visible = not absent
	# Le Sabreur prédit garde ses effets locaux et reçoit la Coupe confirmée par l'hôte.
	if predicted and is_instance_valid(kit) and kit is SabreurKit:
		(kit as SabreurKit).apply_net_precision_fx(s["k"])
	else:
		kit.apply_net_state(s["k"])
	queue_redraw()


# --- Actions -------------------------------------------------------------

func record_mastery(track: int) -> void:
	if mastery_active and not absent and not predicted and not predicting and not replaying:
		mastery.record(track, data.kind == HeroData.Kind.MAGE)


func mastery_tier(track: int) -> int:
	return mastery.tier(track, data.kind == HeroData.Kind.MAGE) if mastery_active else 0


func try_primary() -> bool:
	if state != State.NORMAL:
		return false
	var strafing: bool = intent.attack_held and kit.allows_hold_fire() and not intent.attack_pressed
	var aimed: Vector2 = intent.shoot_dir() if kit.uses_aim() else Vector2.ZERO
	if absf(aimed.x) > 0.1:
		facing = 1 if aimed.x > 0.0 else -1
	elif absf(intent.move) > 0.2 and not strafing:
		facing = 1 if intent.move > 0.0 else -1
	var ok: bool = kit.primary(self)
	var quick: float = float(stats[&"attack_speed"])
	if ok and quick > 0.0:
		primary_cd.remaining *= 1.0 - quick
		if state == State.LOCKED:
			_lock_time *= 1.0 - quick * 0.5
	if ok and not replaying:
		gesture.emit(&"attack")
	if ok and not predicting and data.kind != HeroData.Kind.MAGE:
		Sfx.play(&"swing", 1.0)
	return ok


## Technique rapide ou ultime en cours : seule l'esquive peut l'interrompre.
func committed() -> bool:
	return act == Act.QUICK or act == Act.ULTIMATE


## Technique rapide : recharge à l'appui, perdue si elle est interrompue (comme l'ultime).
func try_tech() -> bool:
	if _b4_on() and _b4_recovery_locked():
		return false
	if committed() or not tech_cd.is_ready():
		return false
	cancel_act()
	if not kit.tech(self):
		return false
	tech_cd.start(data.tech_cooldown * cd_factor())
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	if not replaying:
		gesture.emit(&"heavy")
	if not predicting:
		Sfx.play(&"swing", 1.3)
	return true


## V3.4b — bouton de voie (compétences actives de la Faucheuse) : le kit gère ses propres recharges.
func try_voie(high: bool = false) -> bool:
	if _b4_on() and _b4_recovery_locked():
		return false
	if committed():
		return false
	if not kit.voie(self, high):
		return false
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	if not replaying:
		gesture.emit(&"heavy")
	return true


## Appelé par la résolution autoritaire d'un coup admissible sur un ennemi.
func credit_ultimate_charge(removed_hp: int, killed: bool) -> void:
	if removed_hp <= 0 or predicting or predicted or replaying:
		return
	var was_full: bool = ultimate_charge >= ULTIMATE_CHARGE_MAX
	var bonus: float = ULTIMATE_KILL_BONUS if killed else 0.0
	ultimate_charge = minf(ULTIMATE_CHARGE_MAX, ultimate_charge + removed_hp * ULTIMATE_CHARGE_PER_HP + bonus)
	if not was_full and ultimate_ready():
		_signal_ultimate_ready()


func ultimate_choices() -> Array[StringName]:
	var choices: Array[StringName] = []
	if is_instance_valid(kit):
		for id: StringName in ULTIMATE_NAMES:
			if kit.supports_ultimate(id):
				choices.append(id)
	return choices


static func ultimate_name(id: StringName) -> String:
	return ULTIMATE_NAMES.get(id, "Ultime")


func ultimate_snapshot() -> Dictionary:
	return {"id": ultimate_id, "charge": ultimate_charge, "remaining": ultimate_cd.remaining}


func _restore_ultimate_charge(raw: Variant) -> float:
	if (raw is float or raw is int) and is_finite(float(raw)):
		return clampf(float(raw), 0.0, ULTIMATE_CHARGE_MAX)
	return 0.0


func restore_ultimate(raw: Variant) -> void:
	var saved: Dictionary = raw if raw is Dictionary else {}
	var id: Variant = saved.get("id", &"")
	ultimate_id = StringName(id) if id is String or id is StringName else &""
	ultimate_charge = _restore_ultimate_charge(saved.get("charge", 0.0))
	# Les anciennes reprises et vues distantes fournissaient déjà la recharge dans « cds ».
	var left: Variant = saved.get("remaining", null)
	if (left is float or left is int) and is_finite(float(left)):
		ultimate_cd.remaining = maxf(float(left), 0.0)


func displayed_ultimate() -> Dictionary:
	return _ultimate_view if not _ultimate_view.is_empty() else ultimate_snapshot()


func _signal_ultimate_ready() -> void:
	_ultimate_ready_count += 1
	gesture.emit(&"ultimate_ready")


func _apply_net_ultimate(s: Dictionary) -> void:
	var payload: Variant = s.get("ult", null)
	var fields: Dictionary = payload if payload is Dictionary else {}
	var cds: Variant = s.get("cds", [])
	var legacy_cd: Variant = cds[2] if cds is Array and cds.size() > 2 else 0.0
	if not fields.has("remaining"):
		fields = fields.duplicate()
		fields["remaining"] = legacy_cd
	restore_ultimate(fields)
	_ultimate_view = ultimate_snapshot()
	var count: Variant = fields.get("ready_count", -1)
	if count is int and count >= 0:
		if _seen_ultimate_ready >= 0 and count > _seen_ultimate_ready and ultimate_ready():
			gesture.emit(&"ultimate_ready")
		_seen_ultimate_ready = count


func ultimate_ready() -> bool:
	return ultimate_charge >= ULTIMATE_CHARGE_MAX and ultimate_cd.is_ready()


func try_ultimate() -> bool:
	if _b4_blocks_defense(B4Defense.ULTIMATE):
		return false
	# La prédiction dépense sa copie du seuil plein, restaurée à chaque réconciliation.
	if ((predicted or replaying) and not predicting) or not is_instance_valid(kit):
		return false
	if state not in [State.NORMAL, State.LOCKED] or committed() or not ultimate_ready():
		return false
	cancel_act()
	if not kit.launch_ultimate(self, ultimate_id):
		return false
	ultimate_charge = 0.0
	ultimate_cd.start(data.ultimate_cooldown * cd_factor())
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	if not predicting and not predicted and not replaying:
		progress_stat.emit(&"ultimates")
		Sfx.play(&"charged", 0.6)
	if not replaying:
		gesture.emit(&"ultimate")
	return true


## La défense peut annuler le verrou d'une attaque, comme l'esquive. La recharge part à l'appui.
func try_guard() -> bool:
	if _b4_blocks_defense(B4Defense.GUARD):
		return false
	if committed() or not guard_cd.is_ready():
		return false
	cancel_act()
	if not kit.guard(self):
		return false
	guard_cd.start(data.guard_cooldown * maxf(0.3, cd_factor() + float(stats[&"guard_cd"])))
	_attack_buffer = 0.0
	_heavy_buffer = 0.0
	if not replaying:
		Sfx.play(&"dodge", 0.7)
	return true


## La zone peut annuler le verrou d'une attaque de base, pas une esquive.
func try_zone() -> bool:
	if _b4_blocks_defense(B4Defense.ZONE):
		return false
	if state == State.DODGE or committed() or not zone_cd.is_ready():
		return false
	# Le palier éventuellement gagné par cette zone s'applique à la prochaine.
	var cooldown: float = data.zone_cooldown - 0.12 * mastery_tier(RunMastery.Track.ZONE)
	cancel_act()
	if not kit.zone(self):
		return false
	zone_cd.start(maxf(cooldown * cd_factor(), 0.0))
	if not replaying:
		gesture.emit(&"heavy")
	if not predicting:
		Sfx.play(&"swing", 0.7)
	return true


## L'esquive peut annuler le verrou d'une attaque. Une seule esquive aérienne par saut.
func try_dodge() -> bool:
	if _b4_blocks_defense(B4Defense.DODGE):
		return false
	var spare: bool = false
	if not dodge_cd.is_ready():
		if dodge_spare <= 0 or state == State.DODGE:
			return false
		spare = true
	if not is_on_floor() and _air_dodge_used:
		return false
	var dir: Vector2 = kit.dodge_direction(self)
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0)
	if not is_on_floor():
		_air_dodge_used = true
	if absf(dir.x) > 0.01:
		facing = 1 if dir.x > 0.0 else -1
	cancel_act()
	_heavy_buffer = 0.0
	state = State.DODGE
	_dodge_time = data.dodge_duration
	_dodge_dir = dir
	if not replaying:
		gesture.emit(&"dash")
		Sfx.play(&"dodge")
	velocity = dir * data.dodge_speed * dodge_reach()
	_dodge_struck.clear()
	_dodge_can_earn_mastery = mastery_active and not predicted and not predicting and not health.is_invulnerable()
	_dodge_can_count_perfect = not predicted and not predicting and not replaying \
		and not absent and not health.is_invulnerable() and multiplayer.is_server()
	if _dodge_can_earn_mastery or _dodge_can_count_perfect:
		_dodge_origin_rect = _body_rect()
	health.grant_invulnerability(data.dodge_iframes + 0.02 * mastery_tier(RunMastery.Track.DODGE))
	if spare:
		dodge_spare -= 1
	else:
		dodge_cd.start(kit.dodge_cooldown(self, data.dodge_cooldown))
		dodge_spare = int(stats[&"dodge_charges"])
	_attack_buffer = 0.0
	if not predicting:
		RelicEffects.on_dodge(self)
	return true


## Appelé à la résolution d'un coup de mêlée de zone qui aurait touché au départ.
func check_melee_evade(rect: Rect2) -> void:
	if (_dodge_can_earn_mastery or _dodge_can_count_perfect) and state == State.DODGE \
			and _dodge_origin_rect.intersects(rect) \
			and not _body_rect().intersects(rect):
		_confirm_evade()


func _confirm_evade() -> void:
	if _dodge_can_count_perfect and not predicted and not predicting and not replaying \
			and not absent and not health.is_dead() and multiplayer.is_server():
		_dodge_can_count_perfect = false
		perfect_dodges += 1
		var earns_mastery: bool = _dodge_can_earn_mastery
		_dodge_can_earn_mastery = false
		# La Faucheuse conserve le gain d'âmes réservé aux esquives créditées en expédition.
		if earns_mastery or data.kind != HeroData.Kind.FAUCHEUSE:
			kit.on_perfect_dodge(self)
		if earns_mastery:
			progress_stat.emit(&"dodges")
			record_mastery(RunMastery.Track.DODGE)


func _body_rect() -> Rect2:
	var shape := _body_collision.shape as RectangleShape2D
	return Rect2(_body_collision.global_position - shape.size / 2.0, shape.size)


# B4 — autorisé uniquement sur le natif et sous les deux pilotes du kit.
# L'argument optionnel permet de couvrir le profil Web sans lui permettre de déroger à l'OS.
static func b4_heavy_enabled(kind: int, web_profile: bool = false) -> bool:
	if OS.has_feature("web") or web_profile:
		return false
	match kind:
		HeroData.Kind.SABREUR:
			return SabreurKit.pilot_p04 and SabreurKit.pilot_b04
		HeroData.Kind.MAGE:
			return MageKit.pilot_p04 and MageKit.pilot_b04
		HeroData.Kind.FAUCHEUSE:
			return FaucheuseKit.pilot_p04 and FaucheuseKit.pilot_b04
	return false


func _b4_on() -> bool:
	return data != null and b4_heavy_enabled(data.kind)


func _b4_blocks_defense(action: B4Defense) -> bool:
	if not _b4_on():
		return false
	var allowed_held := intent.heavy_held and action in [B4Defense.GUARD, B4Defense.DODGE]
	var blocked := _b4_recovery_locked() or (act == Act.CHARGE and (_b4_preparation > 0 or not allowed_held))
	if blocked:
		# Une mémoire bornée n'est pas une file. Aucun code ne rejoue cet appui.
		_b4_refused[action] = B4_REFUSED_TICKS
	return blocked


func _b4_recovery_locked() -> bool:
	return _b4_recovery > 0 or _b4_predicted_flight > 0 or _b4_live_bolt() != null \
		or _b4_mage_unlock_frame > Engine.get_physics_frames()


func _b4_live_bolt() -> Projectile:
	return _b4_bolt.get_ref() as Projectile if _b4_bolt != null else null


## Appelé au départ d'une lourde préparée du Mage. Aucun projectile n'est créé en prédiction.
func b4_start_mage_bolt(bolt: Projectile, lifetime: float) -> void:
	if not _b4_on() or not kit is MageKit:
		return
	(kit as MageKit).bind_b4_owner(self)
	b4_clear_mage_bolt()
	if bolt == null:
		# Borne locale conservative, remplacée par chaque instantané autoritaire.
		_b4_predicted_flight = ceili(lifetime * Engine.physics_ticks_per_second) + 2
		return
	_b4_bolt = weakref(bolt)
	bolt.flight_resolved.connect(_b4_mage_bolt_resolved.bind(_b4_bolt_generation), CONNECT_ONE_SHOT)
	bolt.tree_exiting.connect(_b4_mage_bolt_discarded.bind(_b4_bolt_generation), CONNECT_ONE_SHOT)


func b4_clear_mage_bolt() -> void:
	_b4_bolt_generation += 1
	_b4_bolt = null
	_b4_predicted_flight = 0
	_b4_mage_unlock_frame = -1
	if data != null and data.kind == HeroData.Kind.MAGE:
		_b4_recovery = 0


func _b4_mage_bolt_resolved(_hit: bool, generation: int) -> void:
	if generation != _b4_bolt_generation or _b4_bolt == null:
		return
	_b4_bolt = null
	if not is_dead() and _b4_on():
		# Le projectile tourne après Hero et NetSync. L'échéance absolue résiste
		# aussi aux multiples pas d'intentions réseau effectués dans la même image.
		_b4_mage_unlock_frame = Engine.get_physics_frames() + B4_MAGE_RECOVERY


func _b4_mage_bolt_discarded(generation: int) -> void:
	if generation == _b4_bolt_generation and _b4_bolt != null:
		# Retrait explicite avant résolution (changement de secteur, nettoyage).
		b4_clear_mage_bolt()


func _b4_try_timed_act(delta: float) -> void:
	var release := act == Act.CHARGE and _b4_on() and data.kind != HeroData.Kind.MAGE
	kit.tick_act(self, delta)
	# Un coup terminé quitte CHARGE et pose un verrou ; une annulation sans coup
	# (perte du sol) rend directement NORMAL. Pas de re-timing des effets du kit.
	if release and act == Act.NONE and state == State.LOCKED:
		_b4_recovery = B4_MELEE_RECOVERY


func _b4_finish_step() -> void:
	_b4_preparation = maxi(_b4_preparation - 1, 0)
	_b4_recovery = maxi(_b4_recovery - 1, 0)
	if _b4_predicted_flight > 0:
		_b4_predicted_flight -= 1
		if _b4_predicted_flight == 0:
			_b4_recovery = B4_MAGE_RECOVERY - 1
	for action: int in range(4):
		# Appui mémorisé sur son image et au plus six autres.
		_b4_refused[action] = maxi(_b4_refused[action] - 1, 0)


func _b4_reset() -> void:
	b4_clear_mage_bolt()
	_b4_preparation = 0
	_b4_recovery = 0
	_b4_refused = Vector4i.ZERO


func _b4_links() -> Array:
	if not _b4_on():
		return []
	var recovery := maxi(_b4_recovery, _b4_mage_unlock_frame - Engine.get_physics_frames() - 1)
	var bolt := _b4_live_bolt()
	var flight := maxi(1, ceili(bolt.lifetime * Engine.physics_ticks_per_second)) if bolt != null else _b4_predicted_flight
	if _b4_preparation > 0 or recovery > 0 or _b4_refused != Vector4i.ZERO or flight > 0:
		var result: Array = [_b4_preparation, recovery, _b4_refused]
		if flight > 0:
			result.append(flight)
		return result
	return []


func _b4_restore_links(raw: Variant) -> void:
	_b4_reset()
	if not _b4_on() or not raw is Array or not raw.size() in [3, 4]:
		return
	if not raw[0] is int or not raw[1] is int or not raw[2] is Vector4i:
		return
	_b4_preparation = clampi(raw[0], 0, B4_PREPARATION)
	_b4_recovery = clampi(raw[1], 0, B4_MELEE_RECOVERY)
	_b4_refused = (raw[2] as Vector4i).clamp(Vector4i.ZERO, Vector4i.ONE * B4_REFUSED_TICKS)
	if kit is MageKit:
		(kit as MageKit).bind_b4_owner(self)
		if raw.size() == 4 and raw[3] is int:
			_b4_predicted_flight = clampi(raw[3], 0, Engine.physics_ticks_per_second * 2)


## Appelé par le kit : immobilise partiellement le héros pendant une attaque.
func lock(duration: float, move_factor: float, pose: StringName = &"", pose_facing: int = 0) -> void:
	state = State.LOCKED
	_lock_time = duration
	_lock_move_factor = move_factor
	if is_instance_valid(kit):
		kit.set_locked_pose(pose, pose_facing)


## Début d'une action tenue : le kit la suit dans tick_act() jusqu'à lock() ou cancel_act().
func begin_act(id: Act, move_factor: float) -> void:
	if id == Act.CHARGE and _b4_on():
		_b4_preparation = B4_PREPARATION
	reset_combo()
	act = id
	act_time = 0.0
	lock(ACT_LOCK, move_factor)


## Abandonne l'action tenue, sans coup (esquive, coup reçu, dialogue…).
func cancel_act() -> void:
	if act == Act.CHARGE:
		_b4_preparation = 0
	if is_instance_valid(kit):
		kit.clear_links(self)
	if act == Act.NONE:
		return
	act = Act.NONE
	act_time = 0.0
	if state == State.LOCKED:
		state = State.NORMAL


func combo_window_open() -> bool:
	return _combo_window > 0.0


func advance_combo(window: float, length: int) -> void:
	combo_step = (combo_step + 1) % length
	_combo_window = window


func reset_combo() -> void:
	combo_step = 0
	_combo_window = 0.0


func is_dodging() -> bool:
	return state == State.DODGE


## Descente « bas + saut » à travers une plateforme traversable en cours (début guidé : étape « descendre »).
func is_dropping() -> bool:
	return _drop_time > 0.0


# --- Mouvement -----------------------------------------------------------

func _tick_timers(delta: float) -> void:
	if is_instance_valid(kit):
		kit.tick_links(self, delta)
	_coyote = maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_attack_buffer = maxf(_attack_buffer - delta, 0.0)
	_heavy_buffer = maxf(_heavy_buffer - delta, 0.0)
	if _combo_window > 0.0:
		_combo_window -= delta
		if _combo_window <= 0.0:
			combo_step = 0
	if state == State.LOCKED:
		_lock_time -= delta
		if _lock_time <= 0.0:
			state = State.NORMAL
			if is_instance_valid(kit):
				kit.set_locked_pose(&"")
	elif state == State.HURT:
		_hurt_time -= delta
		if _hurt_time <= 0.0:
			state = State.NORMAL
	riposte_time = maxf(riposte_time - delta, 0.0)
	slow_time = maxf(slow_time - delta, 0.0)
	_tick_authoritative_afflictions(delta)
	if _drop_time > 0.0:
		_drop_time -= delta
		if _drop_time <= 0.0:
			collision_mask |= Combat.PLATFORM_MASK


## Recul ou chute sans contrôle (coup reçu, mort).
func _process_passive(delta: float) -> void:
	var friction: float = data.ground_accel * (0.5 if state == State.HURT else 1.0)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	velocity.y = minf(velocity.y + data.gravity * delta, data.max_fall_speed)


## Debout sur une plateforme traversable ? (pas sur le décor plein)
func is_on_platform() -> bool:
	if not is_on_floor():
		return false
	for i: int in get_slide_collision_count():
		var col := get_slide_collision(i)
		var body := col.get_collider() as CollisionObject2D
		if body != null and col.get_normal().y < -0.5 and (body.collision_layer & Combat.PLATFORM_MASK) != 0:
			return true
	return false


func _process_move(delta: float) -> void:
	var move: float = clampf(intent.move, -1.0, 1.0)
	var factor: float = _lock_move_factor if state == State.LOCKED else 1.0
	if slow_time > 0.0:
		factor *= SLOW_FACTOR
	var accel: float = data.ground_accel if is_on_floor() else data.air_accel
	velocity.x = move_toward(velocity.x, move * data.run_speed * factor * kit.move_mult(self), accel * delta)
	# Tir en mitraillage [P] : un kit à tir maintenu garde son orientation tant que l'attaque est tenue.
	var strafing: bool = intent.attack_held and kit.allows_hold_fire()
	if state == State.NORMAL and absf(move) > 0.2 and not strafing:
		facing = 1 if move > 0.0 else -1

	var g: float = data.gravity
	if velocity.y > 0.0:
		g *= data.fall_gravity_mult
	elif velocity.y < 0.0 and not intent.jump_held:
		g *= data.low_jump_gravity_mult
	velocity.y = minf(velocity.y + g * delta, data.max_fall_speed)

	var can_jump: bool = state == State.NORMAL or _lock_move_factor >= JUMP_IN_LOCK_MIN_FACTOR
	# Bas + saut sur une plateforme traversable : descendre au lieu de sauter.
	if _jump_buffer > 0.0 and can_jump and intent.aim.y > 0.5 and is_on_platform():
		collision_mask &= ~Combat.PLATFORM_MASK
		_drop_time = DROP_THROUGH_TIME
		_jump_buffer = 0.0
		_coyote = 0.0
		velocity.y = maxf(velocity.y, 40.0)
		return
	if _jump_buffer > 0.0 and _coyote > 0.0 and can_jump:
		velocity.y = -data.jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
	elif _jump_buffer > 0.0 and can_jump and not is_on_floor() and _air_jumps_used < data.air_jumps:
		# V3 : double saut (un peu moins haut que le premier).
		velocity.y = -data.jump_velocity * AIR_JUMP_FACTOR
		_jump_buffer = 0.0
		_air_jumps_used += 1
		if not replaying:
			gesture.emit(&"jump")


func _process_dodge(delta: float) -> void:
	velocity = _dodge_dir * data.dodge_speed * dodge_reach()
	if float(stats[&"dodge_strike"]) > 0.0 and not predicting and not replaying:
		_dodge_strike()
	_dodge_time -= delta
	if _dodge_time <= 0.0:
		_dodge_can_count_perfect = false
		state = State.NORMAL
		if not dialogue_lock and not intent.talking and is_instance_valid(kit):
			kit.open_dash_exit()
		velocity = Vector2(_dodge_dir.x * data.run_speed, _dodge_dir.y * data.run_speed * 0.5)


# --- Visuel : planche pixel art (unité 9), formes géométriques en repli ------

func _draw() -> void:
	draw_set_transform(visual_offset)  # écart de réconciliation absorbé visuellement
	if data == null:
		return
	var col: Color = data.color
	sprite_drawn = art.draw(self)
	var af: int = affliction_bits() if not predicted and process_mode != Node.PROCESS_MODE_DISABLED else _affliction_view
	if af != 0 and state != State.DEAD:
		var dots: Array[Color] = [Color(0.55, 0.9, 0.3), Color(1, 0.55, 0.15), Color(0.6, 0.9, 1.0)]
		var x: float = -8.0
		for i: int in 3:
			if af & (1 << i):
				draw_circle(Vector2(x, -40), 2.5, dots[i])
				x += 7.0
	if state == State.DEAD:
		if not sprite_drawn:
			draw_rect(Rect2(-BODY_SIZE.y / 2.0, -10, BODY_SIZE.y, 10), col.darkened(0.5))
		# Jauge de réanimation au-dessus du héros à terre (toujours visible : « à relever »).
		draw_rect(Rect2(-16, -22, 32, 6), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(-16, -22, 32, 6), Color(0.5, 1.0, 0.6, 0.8), false, 1.0)
		if revive_progress > 0.0:
			draw_rect(Rect2(-15, -21, 30.0 * clampf(revive_progress / REVIVE_TIME, 0.0, 1.0), 4), Color(0.5, 1.0, 0.6))
		if show_player_tag:
			draw_string(GameSettings.BODY_FONT, Vector2(-6, -26), "J%d" % player_slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))
		return
	if state == State.HURT:
		col = GameSettings.flash_color(col)  # jamais la couleur des télégraphes
	elif health.is_invulnerable():
		col = Color(col.lightened(0.55 * GameSettings.effects_scale()), 0.55)
	if not sprite_drawn:  # repli : formes géométriques d'origine
		var body := Rect2(-BODY_SIZE.x / 2.0, -BODY_SIZE.y, BODY_SIZE.x, BODY_SIZE.y)
		draw_rect(body, col)
		draw_rect(body, col.darkened(0.5), false, 1.0)
		# Bandeau des yeux : indique l'orientation.
		draw_rect(Rect2(-1 if facing > 0 else -6, -26, 7, 2), Color(0.1, 0.1, 0.12))
	# Numéro du joueur au-dessus de la tête (lisible en coop).
	if show_member_tag and not member.is_empty():
		var label := member_label()
		var width := GameSettings.BODY_FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string_outline(GameSettings.BODY_FONT, Vector2(-width * 0.5, -38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color("#101421"))
		draw_string(GameSettings.BODY_FONT, Vector2(-width * 0.5, -38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f0eee3"))
	elif show_player_tag:
		draw_string(GameSettings.BODY_FONT, Vector2(-4, -34), "J%d" % player_slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))
	_draw_combo_counter(-52.0 if show_member_tag and not member.is_empty() else -46.0)
	if state == State.REVIVING and _revive_target != null and is_instance_valid(_revive_target):
		# Le releveur voit aussi la progression (il ne regarde pas forcément le corps).
		var p: float = clampf(_revive_target.revive_progress / REVIVE_TIME, 0.0, 1.0)
		draw_rect(Rect2(-12, -46, 24, 4), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(-11, -45, 22.0 * p, 2), Color(0.5, 1.0, 0.6))
	_draw_weapon_stage()
	kit.draw(self)


## Stade de l'arme (V2.5) : 0 Originel … 3 Légendaire. Chez l'invité, celui reçu de l'hôte.
func weapon_stage() -> int:
	if process_mode == Node.PROCESS_MODE_DISABLED or (not progress_summary.has("weapon") and _weapon_view > 0):
		return _weapon_view
	return clampi(int(progress_summary.get("weapon", 0)), 0, ProgressDefs.weapon_stages(data.hero_id if data != null else &"").size() - 1)


## Évolution visuelle de l'arme (V2.8) : lueur à la main d'arme et étincelles qui tournent, plus nombreuses et plus
## chaudes à chaque stade (Éveillé bleu, Ascendant or, Légendaire pourpre et or). Discrète, jamais la couleur des dangers.
func _draw_weapon_stage() -> void:
	var stage: int = weapon_stage()
	if stage <= 0 or GameSettings.effects_scale() <= 0.0:
		return
	var tints: Array[Color] = [Color.WHITE, Color(0.55, 0.8, 1.0), Color(1.0, 0.85, 0.35), Color(0.85, 0.45, 1.0)]
	var c: Color = tints[stage]
	var hand := Vector2(facing * 9.0, -15.0)
	var now: float = SpriteArt.now()
	draw_circle(hand, 3.0 + stage, Color(c, 0.18 + 0.06 * sin(now * 4.0)))
	for i: int in stage * 2:
		var a: float = now * (2.0 + stage * 0.5) + TAU * float(i) / float(stage * 2)
		draw_circle(hand + Vector2(cos(a), sin(a)) * (5.0 + stage * 1.5), 1.0, Color(c, 0.85))


# --- Effets différés (reliques, synergies ; hôte) -----------------------------

## Programme un effet (coup secondaire) ; refusé au-delà du plafond par seconde (garde-fou).
func schedule_effect(delay: float, kind: StringName, pos: Vector2, origin: StringName = &"") -> bool:
	_deferred_window = _deferred_window.filter(func(t: float) -> bool: return _clock_fx - t < 1.0)
	if _deferred_window.size() >= RelicEffects.MAX_DEFERRED_PER_SECOND:
		return false
	_deferred_window.append(_clock_fx)
	_deferred.append({"t": delay, "kind": kind, "pos": pos, "origin": origin, "space": get_world_2d().space})
	if delay <= 0.0:
		_tick_deferred(0.0)
	return true


func _tick_deferred(delta: float) -> void:
	_clock_fx += delta
	if _deferred.is_empty():
		return
	var due: Array[Dictionary] = []
	for e: Dictionary in _deferred:
		e["t"] = float(e["t"]) - delta
		if float(e["t"]) <= 0.0:
			due.append(e)
	for e: Dictionary in due:
		_deferred.erase(e)
		if e["space"] == get_world_2d().space:
			RelicEffects.run_deferred(self, e["kind"], e["pos"], e.get("origin", &""))


# --- Afflictions (V2.4) -----------------------------------------------------

## Élément d'un coup reçu : poison ou feu (blessure lente), glace (ralenti). Les autres éléments ne font rien.
func _afflict(element: StringName) -> void:
	if element == &"glace":
		slow_time = SLOW_TIME
	elif AFFLICTIONS.has(element):
		afflictions[element] = float(AFFLICTIONS[element]["time"])


func _tick_authoritative_afflictions(delta: float) -> void:
	if predicting or replaying:
		return
	if input_driven and not predicted:
		var frame := Engine.get_physics_frames()
		if _remote_affliction_frame == frame:
			return
		_remote_affliction_frame = frame
	_tick_afflictions(delta)


func _tick_afflictions(delta: float) -> void:
	if afflictions.is_empty() or state == State.DEAD or absent:
		afflictions.clear()
		_affliction_clock = 0.0
		return
	_affliction_clock += delta
	var tick: bool = _affliction_clock >= AFFLICTION_PERIOD
	if tick:
		_affliction_clock -= AFFLICTION_PERIOD
	for id: StringName in afflictions.keys():
		afflictions[id] = float(afflictions[id]) - delta
		if tick and state != State.DEAD:
			_affliction_damage(int(AFFLICTIONS[id]["damage"]), id)
		if float(afflictions.get(id, 0.0)) <= 0.0:
			afflictions.erase(id)


## Blessure lente : pas d'étourdissement ni de recul, et l'invulnérabilité ne la bloque pas (sauf à terre).
func _affliction_damage(amount: int, id: StringName) -> void:
	if health.is_dead():
		return
	var info := DamageInfo.make(amount, id)
	health.hp = maxi(health.hp - amount, 0)
	damage_taken += amount
	last_hurt_frame = Engine.get_physics_frames()
	hurt.emit(info)
	if health.hp == 0:
		afflictions.clear()
		_b4_reset()
		state = State.DEAD
		revive_progress = 0.0
		velocity = Vector2(0.0, -120.0)
		fall_cause = id
		died.emit()


func affliction_bits() -> int:
	var b: int = 1 if afflictions.has(&"poison") else 0
	b |= 2 if afflictions.has(&"feu") else 0
	b |= 4 if slow_time > 0.0 else 0
	return b


# --- Progression (V2.5) -------------------------------------------------------

func refresh_stats() -> void:
	stats = HeroStats.compute(data.hero_id if data != null else &"", progress_summary, run_upgrades,
		RelicStats.totals(stat_relics) if not stat_relics.is_empty() else {})


func _apply_net_stat_relics(raw: Variant) -> bool:
	var confirmed: Array[StringName] = []
	if raw is Array:
		for value: Variant in raw:
			if confirmed.size() == RelicDefs.SLOTS:
				break
			if value is String or value is StringName:
				var id := StringName(value)
				if not RelicStats.definition(id).is_empty() and not confirmed.has(id):
					confirmed.append(id)
	if stat_relics == confirmed:
		return false
	stat_relics = confirmed
	return true


## Refonte : relique à bonus simple ; une seule fois chacune, RelicDefs.SLOTS au plus. Vrai si ajoutée.
func add_stat_relic(id: StringName) -> bool:
	var def: Dictionary = RelicStats.definition(id)
	if def.is_empty() or stat_relics.has(id) or stat_relics.size() >= RelicDefs.SLOTS:
		return false
	if data != null and def["hero"] != &"" and def["hero"] != data.hero_id:
		return false
	stat_relics.append(id)
	refresh_stats()
	return true


## Recharges des techniques : 1 = normal ; les talents et voies peuvent la réduire (plafonnée).
func cd_factor() -> float:
	return maxf(0.5, 1.0 + float(stats[&"cooldowns"]))


func dodge_reach() -> float:
	return 1.0 + float(stats[&"dodge_reach"])


## Améliore une seule fois par expédition chaque amélioration ; vrai si ajoutée.
func add_run_upgrade(id: StringName) -> bool:
	if not ProgressDefs.UPGRADES.has(id) or run_upgrades.has(id) or run_upgrades.size() >= ProgressDefs.UPGRADES_PER_RUN:
		return false
	if data != null and ProgressDefs.UPGRADES[id]["hero"] != data.hero_id:
		return false
	run_upgrades.append(id)
	refresh_stats()
	return true


## Esquive offensive (talent, voie ou amélioration) : chaque ennemi traversé est blessé une fois.
func _dodge_strike() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(BODY_SIZE.x + 12.0, BODY_SIZE.y)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.transform = Transform2D(0.0, global_position + Vector2(0, -BODY_SIZE.y / 2.0))
	q.collision_mask = Combat.ENEMY_MASK
	for r: Dictionary in get_world_2d().direct_space_state.intersect_shape(q, 8):
		var e := r.get("collider") as Enemy
		if e != null and e.is_alive() and not _dodge_struck.has(e):
			_dodge_struck[e] = true
			e.receive_hit(DamageInfo.from_player(player_slot, DODGE_STRIKE_DAMAGE, &"esquive_offensive"), self)


## M02 : extension à la Faucheuse dans B3, jamais au tir maintenu du Mage.
func _m02_on() -> bool:
	return SabreurKit.pilot_m02 and (kit is SabreurKit or (kit is FaucheuseKit and _b3_input_on()))


func _b3_input_on() -> bool:
	if kit is SabreurKit:
		return SabreurKit.pilot_p04 and SabreurKit.pilot_b04
	if kit is FaucheuseKit:
		return FaucheuseKit.pilot_p04 and FaucheuseKit.pilot_b04
	return kit is MageKit and MageKit.pilot_p04 and MageKit.pilot_b04


func _clear_b3_inputs() -> void:
	_b3_inputs.clear()
	_b3_head_ticks = 0
	_b3_in_heavy = false
	_b3_promoted = false
	_b3_dodge_c = false


func _restore_b3_inputs(raw: Variant) -> void:
	_clear_b3_inputs()
	if not _b3_input_on() or not raw is Array or raw.size() != 4:
		return
	var actions: Variant = raw[0]
	if not actions is Array or not raw[1] is int or not raw[2] is bool or not raw[3] is bool:
		return
	var max_pending := 1 if raw[2] else 2
	if actions.size() > max_pending or raw[1] < 0 or raw[1] > B3_INPUT_TICKS:
		return
	if actions.is_empty() != (raw[1] == 0) or (raw[3] and actions.is_empty()):
		return
	for kind: Variant in actions:
		if not kind is int or kind not in [B3_PRIMARY, B3_HEAVY]:
			return
	_b3_inputs.assign(actions)
	_b3_head_ticks = raw[1]
	_b3_in_heavy = raw[2]
	# CB18 envoyait déjà ce bit. Il ne suspend plus le temps en réception.
	_b3_promoted = raw[3]


func _sample_b3_inputs() -> void:
	if _b3_in_heavy and state == State.NORMAL and act not in [Act.CHARGE, Act.PLUNGE]:
		_b3_in_heavy = false
	if state not in [State.NORMAL, State.DODGE]:
		_b3_dodge_c = false
	# La tête avance à chaque pas réel, y compris si le coup précédent bloque
	# encore. Le second commence à vieillir dès le départ du premier.
	if not _b3_inputs.is_empty():
		_b3_head_ticks -= 1
		if _b3_head_ticks <= 0 or (kit is MageKit and _b3_inputs[0] == B3_HEAVY and _heavy_buffer <= 0.0):
			_b3_inputs.clear()
			_b3_head_ticks = 0
			_b3_promoted = false
		elif kit is MageKit and _heavy_buffer <= 0.0:
			# La lourde Mage utilise son budget natif même si elle attend derrière C.
			_b3_inputs.erase(B3_HEAVY)
	# De vrais fronts seulement ; C prioritaire en cas de simultanéité.
	if intent.attack_pressed:
		if state == State.DODGE:
			_b3_dodge_c = true
		else:
			_enqueue_b3_input(B3_PRIMARY)
	if intent.heavy_pressed:
		_enqueue_b3_input(B3_HEAVY)


func _enqueue_b3_input(kind: int) -> void:
	var capacity := 1 if _b3_in_heavy or act in [Act.CHARGE, Act.PLUNGE] else 2
	var mage_heavy := kind == B3_HEAVY and kit is MageKit
	# Le nouveau front du même bouton remplace son propre front en attente,
	# sauf un second appui déjà promu dont le délai ne peut pas repartir.
	if not _b3_inputs.is_empty() and _b3_inputs.back() == kind:
		if _b3_inputs.size() > 1 or not _b3_promoted:
			if mage_heavy:
				_heavy_buffer = HEAVY_BUFFER
			if _b3_inputs.size() == 1:
				_b3_head_ticks = B3_INPUT_TICKS
		return
	if _b3_inputs.size() >= capacity:
		return
	if mage_heavy:
		_heavy_buffer = HEAVY_BUFFER
	if _b3_inputs.is_empty():
		_b3_head_ticks = B3_INPUT_TICKS
	_b3_inputs.append(kind)


func _dispatch_b3_attack() -> void:
	if _b3_dodge_c:
		var exit_window := float(kit.link_state().get("exit", 0.0))
		if exit_window > 0.0 and state == State.NORMAL:
			var exit_ready := not (kit is MageKit and riposte_time <= 0.0 and not primary_cd.is_ready())
			if exit_ready:
				# Représenter le vrai front d'origine seulement le temps de résoudre
				# le coup de sortie natif. Le Mage lit ce front dans tick_links :
				# delta nul, donc aucun changement de cadence ni de durée de fenêtre.
				var current_edge := intent.attack_pressed
				intent.attack_pressed = true
				if kit is MageKit:
					kit.tick_links(self, 0.0)
				var started := try_primary()
				intent.attack_pressed = current_edge
				if started:
					_b3_dodge_c = false
					return
			# Un C indisponible ne doit pas gaspiller la fenêtre du premier T
			# en file. Sans ce T, le C garde sa réservation native inchangée.
			if _b3_inputs.is_empty() or _b3_inputs[0] != B3_HEAVY:
				return
		else:
			_b3_dodge_c = false
	if _b3_inputs.is_empty():
		# La cadence de tir maintenu reste celle du kit, sans front fictif
		# ni dernier tir mémorisé après le relâchement.
		if intent.attack_held and kit.allows_hold_fire():
			try_primary()
		return
	if state != State.NORMAL:
		return
	var kind := _b3_inputs[0]
	var started := try_primary() if kind == B3_PRIMARY else kit.heavy(self)
	if not started:
		return
	_b3_inputs.pop_front()
	_b3_head_ticks = 0 if _b3_inputs.is_empty() else B3_INPUT_TICKS
	_b3_in_heavy = kind == B3_HEAVY
	_b3_promoted = not _b3_inputs.is_empty()
	if _b3_in_heavy:
		# La lourde a pris la sortie, donc pas de C rétroactif après sa récupération.
		_b3_dodge_c = false
		if kit is MageKit:
			_heavy_buffer = 0.0


# --- Compteur de coups (décision du joueur, 18/12/2026) ------------------------
## Contacts enchaînés sans pause de plus de COMBO_GAP_MS ; affiché à partir de COMBO_SHOWN_FROM. Visuel seul :
## compté là où les éclats de contact sont posés (hôte : auteur du coup ; invité : héros le plus proche de la cible).
const COMBO_GAP_MS: int = 1200
const COMBO_SHOWN_FROM: int = 3
var combo_hits: int = 0
var _combo_last_ms: int = -100000


func note_combo_hit() -> void:
	var now: int = Time.get_ticks_msec()
	combo_hits = combo_hits + 1 if now - _combo_last_ms <= COMBO_GAP_MS else 1
	_combo_last_ms = now


## Nombre affiché (0 = rien) et opacité (s'efface pendant les 300 dernières ms).
func combo_display() -> Vector2:
	var since: int = Time.get_ticks_msec() - _combo_last_ms
	if combo_hits < COMBO_SHOWN_FROM or since > COMBO_GAP_MS:
		return Vector2.ZERO
	return Vector2(combo_hits, clampf(float(COMBO_GAP_MS - since) / 300.0, 0.0, 1.0))


func _draw_combo_counter(y: float) -> void:
	var shown := combo_display()
	if shown.x <= 0.0:
		return
	var text := "%d coups" % int(shown.x)
	var width := GameSettings.BODY_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	# Derrière le héros (côté opposé à son regard) : jamais sur la cible qu'il frappe ni sur ses chiffres.
	var at := Vector2(-width - 4.0 if facing > 0 else 4.0, y)
	draw_string_outline(GameSettings.BODY_FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0.06, 0.08, 0.13, shown.y))
	draw_string(GameSettings.BODY_FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.84, 0.45, shown.y))
