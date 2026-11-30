class_name GuideBag
extends Node2D
## Début guidé, étape E7 (DEBUT_GUIDE.md) : sac lesté pendu à une potence, au sol du Refuge.
## Objet MÉCANIQUE (corde, poulie), rien de surnaturel : quand un héros guidé entre dans sa zone, le sac annonce son
## balancement avec le TÉLÉGRAPHE DE DANGER STANDARD (zone au sol qui se remplit, contour, « ! », hachures en aide
## daltonisme), puis balaie la zone. Toile : AUCUN dégât, une petite poussée seulement. Réarmé après 2 s.
## Hôte/solo : décide (déclenchement, touché, esquivé) ; invité : affichage seul (état porté par le pantin, entité
## « dummy »). Aucune collision : on le traverse, il ne gêne ni les sorties, ni les PNJ, ni les bots.

enum Phase { IDLE, WINDUP, ACTIVE, REST }

const PANTIN_GROUP: StringName = &"guide_pantin"
## Attaques de zone des deux héros (étape E6) ; le reste des coups compte comme attaque de base (E5).
const ZONE_ABILITIES: Array[StringName] = [&"sabreur_wave", &"sabreur_upcut", &"mage_burst", &"mage_frost"]
## Zone balayée (pieds du sac au milieu) et déclenchement : un héros guidé DANS la zone, au sol du sac.
const ZONE_HALF_W: float = 40.0
const ZONE_H: float = 34.0
## Préparation au moins égale à 0,6 s (comme un chef), coup, repos.
const WINDUP_TIME: float = 0.8
const ACTIVE_TIME: float = 0.25
const REST_TIME: float = 2.0
const PUSH := Vector2(150.0, -90.0)
## Après 3 essais ratés, l'étape est cochée quand même (guide).
const MAX_FAILS: int = 3

var phase: Phase = Phase.IDLE
var phase_time: float = 0.0
## Invité : affichage seul.
var remote: bool = false
## Joueurs (slots) dont le début guidé est actif : seuls eux déclenchent le sac (fourni par DebutGuide, hôte).
var needy_slots: Array[int] = []
## Résultats par joueur : esquives réussies, coups reçus.
var dodged: Dictionary = {}
var hit: Dictionary = {}
## Dernier événement (bulles de Vernelle sur les deux machines) : numéro, nature (windup / hit / dodged), joueur.
var event_seq: int = 0
var event_kind: String = ""
var event_slot: int = 0
var swing_dir: int = 1

var _armed_slots: Array[int] = []
var _hit_slots: Array[int] = []
var _sheet: Texture2D


static func is_zone_ability(id: StringName) -> bool:
	return ZONE_ABILITIES.has(id)


func _ready() -> void:
	_sheet = SectorDecor.prop("guide_bag")
	z_index = 1
	if not remote:
		add_to_group(Combat.THREAT_GROUP)
		process_physics_priority = Combat.PRIORITY_ENEMY


## Zone balayée en coordonnées du monde.
func zone_rect() -> Rect2:
	var p: Vector2 = global_position
	return Rect2(p.x - ZONE_HALF_W, p.y - ZONE_H, ZONE_HALF_W * 2.0, ZONE_H)


func windup_progress() -> float:
	return clampf(1.0 - phase_time / WINDUP_TIME, 0.0, 1.0) if phase == Phase.WINDUP else 0.0


func fails_of(slot: int) -> int:
	return int(hit.get(slot, 0))


func dodges_of(slot: int) -> int:
	return int(dodged.get(slot, 0))


func _hero_in_zone(h: Hero) -> bool:
	if h == null or h.absent or h.is_dead():
		return false
	var r := zone_rect()
	var feet: Vector2 = h.global_position
	return feet.x >= r.position.x - Hero.BODY_SIZE.x * 0.5 and feet.x <= r.end.x + Hero.BODY_SIZE.x * 0.5 \
		and feet.y > r.position.y and feet.y <= r.end.y + 2.0


func _heroes() -> Array[Hero]:
	var out: Array[Hero] = []
	for n: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := n as Hero
		if h != null and h.is_inside_tree():
			out.append(h)
	return out


func _physics_process(delta: float) -> void:
	if remote:
		return
	match phase:
		Phase.IDLE:
			_try_trigger()
		Phase.WINDUP:
			phase_time -= delta
			if phase_time <= 0.0:
				phase = Phase.ACTIVE
				phase_time = ACTIVE_TIME
				_sweep()  # impact au moment où le sac part : une esquive (invulnérable) ou une sortie de zone l'évite
		Phase.ACTIVE:
			phase_time -= delta
			if phase_time <= 0.0:
				for slot: int in _armed_slots:
					if not _hit_slots.has(slot):
						dodged[slot] = dodges_of(slot) + 1
						_event("dodged", slot)
				phase = Phase.REST
				phase_time = REST_TIME
		Phase.REST:
			phase_time -= delta
			if phase_time <= 0.0:
				phase = Phase.IDLE
	queue_redraw()


## Un héros guidé (étape pas encore acquise) entre dans la zone : le sac part, pour le PLUS PROCHE seulement (un seul
## héros armé par balayage ; l'autre attend le réarmement).
func _try_trigger() -> void:
	var best: Hero = null
	_armed_slots.clear()
	for h: Hero in _heroes():
		if not _eligible(h):
			continue
		if best == null or absf(h.global_position.x - global_position.x) < absf(best.global_position.x - global_position.x):
			best = h
	if best == null:
		return
	_armed_slots.append(best.player_slot)
	swing_dir = 1 if best.global_position.x >= global_position.x else -1
	_hit_slots.clear()
	phase = Phase.WINDUP
	phase_time = WINDUP_TIME
	_event("windup", best.player_slot)


func _eligible(h: Hero) -> bool:
	return needy_slots.has(h.player_slot) and not h.dialogue_lock and not h.intent.talking and _hero_in_zone(h)


## Impact : le héros armé, s'il est TOUJOURS guidé (pas de « Passer le guide » entre-temps), encore dans la zone, sans
## esquive ni invulnérabilité, est poussé (aucun dégât).
func _sweep() -> void:
	for slot: int in _armed_slots.duplicate():
		if not needy_slots.has(slot):
			_armed_slots.erase(slot)  # plus guidé : ni poussée, ni résultat
	for h: Hero in _heroes():
		var slot: int = h.player_slot
		if not _armed_slots.has(slot) or _hit_slots.has(slot) or not _hero_in_zone(h):
			continue
		if h.is_dodging() or h.health.is_invulnerable():
			continue
		_hit_slots.append(slot)
		hit[slot] = fails_of(slot) + 1
		var dir: float = signf(h.global_position.x - global_position.x)
		if dir == 0.0:
			dir = float(swing_dir)
		h.velocity = Vector2(PUSH.x * dir, PUSH.y)
		_event("hit", slot)


## Place réattribuée : les résultats de ce joueur sont effacés.
func forget_slot(slot: int) -> void:
	dodged.erase(slot)
	hit.erase(slot)
	_armed_slots.erase(slot)
	_hit_slots.erase(slot)


func _event(kind: String, slot: int) -> void:
	event_seq += 1
	event_kind = kind
	event_slot = slot


## Télégraphe lisible par les bots et les tests (même forme que ceux des ennemis).
func get_threats() -> Array[Dictionary]:
	if phase != Phase.WINDUP:
		return []
	return [{"rect": zone_rect(), "time_to_hit": phase_time, "kind": &"guide_bag", "source": global_position,
		"velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()}]


# --- Réseau (porté par l'état du pantin) -------------------------------------------------------

func net_state() -> Dictionary:
	return {"o": position, "ph": int(phase), "t": phase_time, "d": dodged.duplicate(), "k": hit.duplicate(),
		"e": [event_seq, event_kind, event_slot], "sw": swing_dir}


func apply_net_state(s: Dictionary) -> void:
	position = s.get("o", position)
	phase = int(s.get("ph", 0)) as Phase
	phase_time = float(s.get("t", 0.0))
	dodged = (s.get("d", {}) as Dictionary).duplicate()
	hit = (s.get("k", {}) as Dictionary).duplicate()
	var e: Array = s.get("e", [0, "", 0])
	if e.size() == 3:
		event_seq = int(e[0])
		event_kind = String(e[1])
		event_slot = int(e[2])
	swing_dir = int(s.get("sw", 1))
	queue_redraw()


## Cases et ancre au sol définies dans art/props/GUIDE_MANIFEST.json.
const FRAME_SIZE := Vector2(96, 80)
const ANCHOR := Vector2(48, 80)


func _swing_frame() -> int:
	var backswing: int = 2 if swing_dir > 0 else 3
	match phase:
		Phase.WINDUP:
			if windup_progress() >= 0.5:
				return backswing
		Phase.ACTIVE:
			var angle: float = lerpf(-0.55, 0.9, 1.0 - phase_time / ACTIVE_TIME)
			if angle < -0.275:
				return backswing
			if angle >= 0.45:
				return 4 if swing_dir > 0 else 5
	return 1


func _draw() -> void:
	if _sheet != null:
		var dest := Rect2(-ANCHOR, FRAME_SIZE)
		draw_texture_rect_region(_sheet, dest, Rect2(Vector2.ZERO, FRAME_SIZE))
		var frame: int = _swing_frame()
		var origin := Vector2(frame % 3, floori(float(frame) / 3.0)) * FRAME_SIZE
		draw_texture_rect_region(_sheet, dest, Rect2(origin, FRAME_SIZE))
	_draw_telegraph()


## Télégraphe standard (mêmes couleurs, remplissage, contour et hachures que Enemy._draw_telegraphs).
func _draw_telegraph() -> void:
	var local := Rect2(Vector2(-ZONE_HALF_W, -ZONE_H), Vector2(ZONE_HALF_W * 2.0, ZONE_H))
	if phase == Phase.WINDUP:
		var p: float = windup_progress()
		draw_rect(local, Color(GameSettings.warn_color(), 0.12 + 0.25 * p))
		var fill := Rect2(local.position, Vector2(local.size.x * p, local.size.y))
		if swing_dir < 0:
			fill.position.x = local.end.x - fill.size.x
		draw_rect(fill, Color(GameSettings.warn_color(), 0.25))
		if GameSettings.colorblind_on():
			var col := Color(GameSettings.warn_edge(), 0.8)
			var x: float = 0.0
			while x < local.size.x + local.size.y:
				var a := Vector2(local.position.x + minf(x, local.size.x), local.position.y + maxf(x - local.size.x, 0.0))
				var b := Vector2(local.position.x + maxf(x - local.size.y, 0.0), local.position.y + minf(x, local.size.y))
				draw_line(a, b, col, 1.0)
				x += 6.0
		draw_rect(local, Color(GameSettings.warn_edge(), 0.95), false, 1.0)
		var ex := Vector2(0.0, -86.0)
		draw_rect(Rect2(ex + Vector2(-2, -8), Vector2(4, 7)), Color(1, 0.85, 0.2))
		draw_rect(Rect2(ex + Vector2(-2, 1), Vector2(4, 3)), Color(1, 0.85, 0.2))
	elif phase == Phase.ACTIVE:
		draw_rect(local, Color(1, 0.95, 0.85, 0.55))
		draw_rect(local, Color.WHITE, false, 1.0)
