class_name FaucheuseKit
extends HeroKit
## V3.1 — la Faucheuse et Murmure, sa faux (cahier V3 §3). Valeurs [B] du cahier, à mesurer.
## Base = Sabreur : dégâts 110 %, vitesse d'attaque 110 %, portée de mêlée 150 %. Pas d'endurance ni de mana.
## Attaque : Moisson (3 coups 100/115/145 %). Lourde : Guillotine simple 180 % / chargée 260 % (brise la garde).
## Défense : Voile des morts (parade ; riposte parfaite 150 %). Rapide : Crochet funèbre (75 %, attire les petits
## ennemis, propulse vers les massifs). Interaction : Exécution d'un ennemi à 10 % de PV ou moins (jamais un chef).
## Tranchant extérieur : +25 % de dégâts sur ce que touche le dernier tiers de la lame.
## Invocation (technique puissante) et Légion spectrale (ultime) arrivent aux étapes V3.3.

## Attaque standard de référence : premier coup du Sabreur (8) × 110 %.
const STD: float = 8.8
const ATTACK_SPEED: float = 1.1
const REACH: float = 1.5
const COMBO: Array[Dictionary] = [
	{"pct": 1.0, "size": Vector2(45, 20), "lock": 0.20, "knockback": 40.0},
	{"pct": 1.15, "size": Vector2(48, 20), "lock": 0.20, "knockback": 40.0},
	{"pct": 1.45, "size": Vector2(57, 26), "lock": 0.30, "knockback": 160.0},
]
const COMBO_WINDOW: float = 0.45
## Production 04, lot B03 : essai des enchaînements CCCC et CTT de la Faucheuse de base. Coupé par défaut.
## Mêmes règles que l'essai du Sabreur ; les coefficients restent ceux de STD (rang, jauge, pacte appliqués une fois par _d).
static var pilot_p04: bool = false
const PILOT_COMBO: Array[Dictionary] = [
	{"pct": 1.0, "size": Vector2(45, 20), "lock": 12.0 / 60.0, "knockback": 40.0},
	{"pct": 1.15, "size": Vector2(48, 20), "lock": 12.0 / 60.0, "knockback": 40.0},
	{"pct": 1.0, "size": Vector2(48, 20), "lock": 13.0 / 60.0, "knockback": 40.0},
	{"pct": 1.45, "size": Vector2(57, 26), "lock": 18.0 / 60.0, "knockback": 160.0},
]
## H3 (2e Guillotine de CTT) : 12 images de préparation, coefficient 2,0 (dossier P04).
const PILOT_H3_WINDUP: float = 12.0 / 60.0
## P04 · B04 (essai, coupé par défaut, seulement avec pilot_p04) : T juste après CCC devient le finisseur F4,
## seulement si une voie de la Faucheuse est active. F4 = la Guillotine du jeu, préparée en 10 images.
## Sans voie, T reste une Guillotine libre. Aucun nouvel effet, aucun nouveau dégât.
static var pilot_b04: bool = false
const P04_HEAVY_TIMING := preload("res://scripts/heroes/p04_heavy_timing.gd")
const PILOT_H3_PCT: float = 2.0
## Game Feel V2 · M05 (essai, coupé par défaut, seulement avec pilot_p04) : petit pas de 3 px en avant au départ
## de la Guillotine non chargée, au sol. Même règle que le Sabreur (SabreurKit.step_forward) : arrêté par un mur, jamais au-dessus du vide.
static var pilot_m05: bool = false
const M05_HEAVY: float = 3.0
const GROUND_MOVE_FACTOR: float = 0.25
const AIR_HIT: Dictionary = {"pct": 1.15, "size": Vector2(51, 32), "lock": 0.22, "knockback": 60.0}
## Tranchant extérieur : le dernier tiers de la portée frappe plus fort.
const OUTER_SHARE: float = 1.0 / 3.0
const OUTER_BONUS: float = 0.25
## Guillotine : coup vertical, part au relâchement ; chargée après CHARGE_TIME ; part seule à CHARGE_MAX.
const HEAVY_WINDUP: float = 0.16
const CHARGE_TIME: float = 0.6
const CHARGE_MAX: float = 1.2
const CHARGE_MOVE_FACTOR: float = 0.3
const HEAVY_HIT: Dictionary = {"pct": 1.8, "size": Vector2(54, 40), "lock": 0.34, "knockback": 160.0}
const CHARGED_HIT: Dictionary = {"pct": 2.6, "size": Vector2(66, 48), "lock": 0.42, "knockback": 240.0}
const GUARD_BREAK: StringName = &"guard_break"
## En l'air, la Guillotine plonge (comme le Sabreur) : 180 % à l'arrivée.
const PLUNGE_SPEED: float = 380.0
const PLUNGE_DRIFT: float = 0.4
const PLUNGE_MAX: float = 2.0
const PLUNGE_HIT: Dictionary = {"pct": 1.8, "size": Vector2(72, 28), "lock": 0.26, "knockback": 140.0}
## Voile des morts : riposte parfaite 150 %.
const RIPOSTE_HIT: Dictionary = {"pct": 1.5, "size": Vector2(60, 26), "lock": 0.28, "knockback": 200.0}
## Crochet funèbre : chaîne vers l'avant ; petit ennemi attiré devant elle, ennemi massif = elle est propulsée vers lui.
const HOOK_RANGE: float = 150.0
const HOOK_HEIGHT: float = 26.0
const HOOK_PCT: float = 0.75
const HOOK_PULL_GAP: float = 26.0
const HOOK_DASH_SPEED: float = 460.0
const HOOK_DASH_MAX: float = 0.4
## Surface du corps à partir de laquelle un ennemi est « massif » (le crochet ne le déplace pas).
const MASSIVE_AREA: float = 560.0
## Exécution : seuil de PV, portée devant elle, verrou de l'animation.
const EXECUTE_THRESHOLD: float = 0.10
const EXECUTE_REACH := Vector2(62, 30)
const EXECUTE_LOCK: float = 0.35
const FX_TIME: float = 0.1
const BLADE_COLOR := Color(0.62, 0.9, 1.0)
const BONE_COLOR := Color(0.86, 0.82, 0.72)
const CLOTH_COLOR := Color(0.12, 0.12, 0.17)


static func dmg(pct: float) -> int:
	return roundi(STD * pct)


## Dégâts totaux d'un combo complet au sol, hors tranchant (tests et rapports).
static func combo_total() -> int:
	var total: int = 0
	for hit: Dictionary in PILOT_COMBO:
		total += dmg(hit["pct"])
	return total


## Effets visuels courts : {"rect": Rect2} / {"chain": Vector2 (bout, local)} / {"spark": bool}, + "t".
var _fx: Array[Dictionary] = []

## V3.2 — jauge d'âmes (états, Éveil) et doubles spectraux en attente (hôte).
var gauge := SoulGauge.new()
## Double spectral : reproduit 40 % du coup, 250 ms plus tard, au même endroit. Jamais de double d'un double.
const DOUBLE_SHARE: float = 0.40
const DOUBLE_DELAY: float = 0.25
var _echoes: Array[Dictionary] = []
var _last_awake: bool = false


func soul_gauge() -> SoulGauge:
	return gauge


## Nombre de doubles par coup : 0 normalement, 1 pendant l'Éveil, 2 pendant l'ultime, 3 avec les deux.
func double_count(hero: Hero) -> int:
	var n: int = (1 if gauge.awakened else 0) + (2 if ult_time > 0.0 else 0)
	if gauge.awakened and has_skill(hero, &"omnipresence"):
		n += 1  # Omniprésence : un double de plus pendant l'Éveil
	return n


## Hôte : appelé pour le joueur qui a porté le coup fatal (un seul crédit par ennemi).
func on_kill(hero: Hero, enemy: Enemy) -> void:
	var gain: float = SoulGauge.kill_gain(enemy)
	match enemy.killer_tag:
		&"servant":
			gain *= SERVANT_GAIN_BOOSTED if has_skill(hero, &"recolte_collective") else SERVANT_GAIN  # 75 % ou 50 %
			_stat(hero, &"servant_kills")
		&"double":
			_stat(hero, &"double_kills")
		BLAST_TAG:
			gain = 0.0  # une explosion ne rapporte pas d'âmes (pas de boucle)
	if enemy.killer_edge:
		_stat(hero, &"edge_kills")
	gauge.add(gain)
	if is_chief(enemy):
		if not Servant.of_slot(hero.get_tree(), hero.player_slot).is_empty():
			_stat(hero, &"chief_with_servant")
		if hero.health.hp < hero.health.max_hp * 0.2:
			_stat(hero, &"chief_low_hp")
		if hero.last_hurt_frame < enemy.born_frame:
			_stat(hero, &"chief_flawless")
	# Contagion écarlate : un ennemi qui meurt en saignant fait saigner ses voisins (une seule fois, pas en chaîne).
	# Pas après une explosion ; le saignement propagé garde son auteur ; un voisin qui saigne déjà n'est pas touché.
	if enemy.killer_tag != BLAST_TAG and has_skill(hero, &"contagion_ecarlate") and enemy.has_status(&"saignement") \
			and not bool(enemy.statuses[&"saignement"].get("spread", false)):
		var src: int = int(enemy.statuses[&"saignement"]["src"])
		var around := Rect2(enemy.global_position - Vector2(CONTAGION_RADIUS, CONTAGION_RADIUS + 12.0), Vector2(CONTAGION_RADIUS, CONTAGION_RADIUS) * 2.0)
		for e: Enemy in enemies_in(hero, around):
			if e != enemy and not e.has_status(&"saignement"):
				_bleed_from(src, e, true)


# --- V3.4 : voies et compétences ----------------------------------------------------------

const BLAST_TAG: StringName = &"blast"
const SERVANT_GAIN_BOOSTED: float = 0.75
const BLEED_TIME: float = 3.0
const BLEED_SHARE: float = 0.30
const CONTAGION_RADIUS: float = 60.0
const WAVE_PCT: float = 0.6
const WAVE_SIZE := Vector2(90, 20)
const BLAST_RADIUS: float = 50.0


## Compétence prise ET de la voie active (les talents des autres voies restent sans effet).
func has_skill(hero: Hero, id: StringName) -> bool:
	return ProgressDefs.active_skills(&"faucheuse", hero.progress_summary).has(id)


## Stade visuel : 0 Initiation, 1 Disciple, 2 Maîtrise, 3 Apogée.
func path_stage(hero: Hero) -> int:
	if hero.progress_summary.is_empty():
		return _remote_stage  # chez l'invité : stade reçu de l'hôte
	return ProgressDefs.stage_for(ProgressDefs.active_skills(&"faucheuse", hero.progress_summary).size())


func path_id(hero: Hero) -> StringName:
	if hero.progress_summary.is_empty():
		return _remote_path  # chez l'invité : voie reçue de l'hôte
	return StringName(str(hero.progress_summary.get("path", "")))


var _remote_path: StringName = &""
var _remote_stage: int = 0
var _net_hero: Hero


func path_color(hero: Hero) -> Color:
	var p := path_id(hero)
	return ProgressDefs.PATHS[p].get("color", BLADE_COLOR) if ProgressDefs.PATHS.has(p) else BLADE_COLOR


## Compteur de défi, crédité par l'hôte au joueur de ce héros (l'invité le reçoit par le réseau).
func _stat(hero: Hero, stat: StringName) -> void:
	if not hero.predicting and not hero.predicted:
		hero.progress_stat.emit(stat)


## Lame sanguinaire : 30 % de l'attaque de base en 3 s ; se renouvelle sans se cumuler.
func _bleed(hero: Hero, e: Enemy, spread: bool) -> void:
	_bleed_from(hero.player_slot, e, spread)


func _bleed_from(slot: int, e: Enemy, spread: bool) -> void:
	var ticks: float = BLEED_TIME / Enemy.BURN_PERIOD
	# +0,01 s : le 6e battement tombe avant la fin de l'état.
	e.apply_status(&"saignement", BLEED_TIME + 0.01, slot, {"dmg": STD * BLEED_SHARE / ticks, "spread": spread})


## Explosion (Explosion cadavérique, Carnage absolu) : dégâts sans âmes, ne déclenche rien d'autre.
func _blast(hero: Hero, at: Vector2, pct: float) -> void:
	var info := DamageInfo.from_player(hero.player_slot, roundi(STD * pct), &"faucheuse_explosion")
	info.tag = BLAST_TAG
	info.derived = true
	Combat.hit_circle(hero, at + Vector2(0, -12), BLAST_RADIUS, info, Combat.ENEMY_MASK)
	_fx.append({"blast": at - hero.global_position, "t": FX_TIME * 3.0})


## Serviteur achevé par un ENNEMI (jamais au renvoi, en fin de salle ou dans le vide) : Lien funéraire, Explosion cadavérique.
func on_servant_slain(hero: Hero, s: Servant) -> void:
	if has_skill(hero, &"lien_funeraire"):
		gauge.add(3.0)
	if has_skill(hero, &"explosion_cadaverique"):
		_blast(hero, s.global_position, 1.0)


## Multiplicateur de dégâts des serviteurs (Fureur des morts, Souveraine des morts pendant l'Éveil).
func servant_damage_mult(hero: Hero) -> float:
	var m: float = 1.0
	if has_skill(hero, &"fureur_des_morts"):
		m += 0.15
	if gauge.awakened and has_skill(hero, &"souveraine_des_morts"):
		m += 0.25
	if _ritual_time > 0.0:
		m += RITUAL_BONUS  # V3.4b : Rituel funéraire
	return m


static func is_chief(e: Enemy) -> bool:
	return is_main_boss(e) or (e is Beast and Bestiary.MINIBOSSES.has((e as Beast).species))


func perfect_guard_bonus(hero: Hero) -> float:
	return 0.05 if has_skill(hero, &"voile_intangible") else 0.0


func dodge_cooldown(hero: Hero, base: float) -> float:
	return 0.5 if has_skill(hero, &"pas_de_l_abime") else base


# --- V3.3 : Invocation des morts (bouton de zone) -----------------------------------------

const RAISE_REACH: float = 140.0
const SERVANT_GAIN: float = 0.5
const BASE_PLACES: int = 2
const AWAKE_PLACES: int = 4


## Places de serviteurs : 2, ou 4 pendant l'Éveil.
func capacity(hero: Hero) -> int:
	return (AWAKE_PLACES if gauge.awakened else BASE_PLACES) + (1 if has_skill(hero, &"armee_eternelle") else 0)


func places_used(hero: Hero) -> int:
	var n: int = 0
	for s: Servant in Servant.of_slot(hero.get_tree(), hero.player_slot):
		n += Servant.places(s.cat)
	return n


## Relève le cadavre le plus proche (sans dépenser d'âmes). Refusé sans cadavre ou sans place libre :
## la recharge n'est alors pas consommée.
func zone(hero: Hero) -> bool:
	if places_used(hero) >= capacity(hero):
		return false
	if hero.predicting:
		# Invité : même décision que l'hôte d'après les cadavres reçus ; l'hôte consomme le cadavre.
		if not _near_corpse(hero):
			return false
		hero.lock(0.25, 0.0)
		return true
	var corpse := Servant.take_corpse(hero.global_position, RAISE_REACH)
	if corpse.is_empty():
		return false
	var s := Servant.new()
	s.configure(corpse, hero.player_slot)
	s.owner_hero = hero
	var hp_mult: float = 1.0
	if has_skill(hero, &"serviteurs_renforces"):
		hp_mult += 0.20
	if has_skill(hero, &"resurrection_superieure") and s.cat in [Servant.Cat.ELITE, Servant.Cat.MINIBOSS]:
		hp_mult += 0.15
		s.base_mult = 1.15  # +15 % dégâts aussi
	s.max_hp = maxi(1, roundi(s.max_hp * hp_mult))
	s.position = corpse["pos"]
	s.facing = hero.facing
	var parent: Node = corpse.get("parent") as Node if is_instance_valid(corpse.get("parent")) else hero.get_parent()
	parent.add_child(s)  # avec les ennemis de la salle : il disparaît avec elle
	_stat(hero, &"raises")
	if not hero.replaying:
		_fx.append({"raise": corpse["pos"] - hero.global_position, "t": FX_TIME * 4.0})
		Sfx.play(&"charged", 0.6)
	hero.lock(0.25, 0.0)
	return true


## Points des cadavres relevables : liste de l'hôte, ou copie reçue par l'invité.
var _remote_corpses: Array = []


func _corpse_points(hero: Hero) -> Array:
	if hero.predicting or hero.predicted:
		return _remote_corpses
	var out: Array = []
	for c: Dictionary in Servant.live_corpses():
		out.append(c["pos"])
	return out


func _near_corpse(hero: Hero) -> bool:
	for p: Variant in _corpse_points(hero):
		if (p as Vector2).distance_to(hero.global_position) <= RAISE_REACH:
			return true
	return false


## Perte de l'Éveil : les serviteurs en trop disparaissent (les plus récents d'abord).
func _trim_servants(hero: Hero) -> void:
	var mine := Servant.of_slot(hero.get_tree(), hero.player_slot)
	var extra: int = places_used(hero) - capacity(hero)
	var i: int = mine.size() - 1
	while extra > 0 and i >= 0:
		extra -= Servant.places(mine[i].cat)
		mine[i].dismiss()
		i -= 1


# --- V3.3 : Légion spectrale (ultime) et Dévoreur ------------------------------------------

const ULT_TIME: float = 6.0
## Le Dévoreur mord 4 fois pendant l'ultime : 4 × 100 % = 400 % de l'attaque standard au total.
const DEVOUR_BITES: int = 4
const DEVOUR_PCT: float = 1.0
const DEVOUR_REACH: float = 180.0
const SWEEP_ID: StringName = &"balayage_de_faux"
const SWEEP_RADIUS: float = 72.0
const SWEEP_PCT: float = 7.0
const SWEEP_LOCK: float = 0.4
const ATTACK_POSES: Array[StringName] = [&"reap_up", &"reap_down", &"reap_dash_exit", &"scythe_sweep",
	&"fau_recall_empty", &"fau_recall_catch", &"fau_tornado0", &"fau_tornado1", &"fau_tornado2", &"fau_tornado3", &"fau_tornado4", &"fau_tornado5"
]
var ult_time: float = 0.0
var _bites_left: int = 0
var _bite_cd: float = 0.0


func default_ultimate_id() -> StringName:
	return &"legion_spectrale"


func supports_ultimate(id: StringName) -> bool:
	return id == SWEEP_ID or super.supports_ultimate(id)


func launch_ultimate(hero: Hero, id: StringName) -> bool:
	if id != SWEEP_ID:
		return super.launch_ultimate(hero, id)
	hero.lock(SWEEP_LOCK, 0.0, &"scythe_sweep")
	if hero.predicting or hero.predicted or hero.replaying or not hero.multiplayer.is_server():
		return true
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, SWEEP_PCT), &"faucheuse_sweep")
	Combat.hit_circle(hero, hero.global_position + Vector2(0.0, -14.0), SWEEP_RADIUS, info)
	_fx.append({"sweep": true, "t": FX_TIME * 2.0})
	return true


func ultimate(hero: Hero) -> bool:
	hero.lock(0.3, 0.0)
	if hero.predicting:
		return true
	ult_time = ULT_TIME
	_bites_left = DEVOUR_BITES
	_bite_cd = 0.4
	if not hero.replaying and not hero.predicting:
		Sfx.play(&"charged", 0.5)
	return true


## Le Dévoreur n'attaque que pendant l'ultime : il mord l'ennemi le plus proche à portée.
func _tick_devourer(hero: Hero, delta: float) -> void:
	if ult_time <= 0.0:
		return
	ult_time = maxf(0.0, ult_time - delta)
	_bite_cd -= delta
	if _bites_left <= 0 or _bite_cd > 0.0 or hero.predicted or hero.predicting:
		return
	var best: Enemy = null
	var best_d: float = DEVOUR_REACH
	for n: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if not Combat.same_world(hero, e) or not e.is_alive():
			continue
		var d: float = e.global_position.distance_to(hero.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		return
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, DEVOUR_PCT), &"faucheuse_devoreur", Vector2(hero.facing * 120.0, -60.0))
	info.tag = &"devoreur"
	if not best.receive_hit(info, hero):
		_bite_cd = 0.2  # refusée (cible intangible…) : la morsure n'est pas perdue
		return
	_bites_left -= 1
	_bite_cd = (ULT_TIME - 0.8) / DEVOUR_BITES
	_fx.append({"bite": best.global_position - hero.global_position, "t": FX_TIME * 2.0})


func on_hurt(hero: Hero, amount: int) -> void:
	gauge.lose_for_damage(amount, hero.health.max_hp, 0.75 if has_skill(hero, &"ame_resistante") else 1.0)


func on_perfect_dodge(hero: Hero) -> void:
	gauge.add(4.0 if has_skill(hero, &"instinct_des_morts") else SoulGauge.GAIN_PERFECT_DODGE)
	_stat(hero, &"perfect_dodges")


func reset_run(hero: Hero) -> void:
	set_locked_pose(&"")
	clear_links(hero)
	gauge.reset()
	_echoes.clear()
	ult_time = 0.0
	_bites_left = 0
	_voie_cd.clear()
	_ritual_time = 0.0
	pact_time = 0.0
	_clear_voie()


func clear_pending() -> void:
	set_locked_pose(&"")
	clear_links()
	_echoes.clear()
	ult_time = 0.0  # le Dévoreur ne mord pas dans la salle suivante
	_bites_left = 0
	_fx.clear()
	_clear_voie()


## Changement de salle : le double de Permutation et la Tempête restent dans l'ancienne salle (recharges et bonus gardés).
func _clear_voie() -> void:
	_storm_left = 0
	_anchor = Vector2.INF
	_anchor_time = 0.0


## +1 âme par coup accepté sur un chef (Moisson, Guillotine, Crochet…), au plus une fois par seconde ; pas pour un double.
func on_hit_landed(hero: Hero, enemy: Enemy, info: DamageInfo) -> void:
	if is_main_boss(enemy) and info.tag != &"double" and not info.derived:
		gauge.boss_hit()
	# Lame sanguinaire : coup ACCEPTÉ de la faux (pas une explosion, pas le saignement lui-même).
	if info.tag != BLAST_TAG and info.origin != &"saignement" and enemy.is_alive() and has_skill(hero, &"lame_sanguinaire"):
		_bleed(hero, enemy, false)


func move_mult(hero: Hero) -> float:
	return 1.0 + gauge.bonus("move") + (0.10 if has_skill(hero, &"corps_spectral") else 0.0)


## Le rang de Murmure et l'état de la jauge multiplient indépendamment les dégâts de base.
func _d(hero: Hero, pct: float) -> int:
	var rank: Dictionary = ProgressDefs.MURMURE_STAGES[hero.weapon_stage()]
	var pact: float = PACT_BONUS if pact_time > 0.0 else 0.0  # V3.4b : Pacte sanguinaire
	return roundi(STD * pct * (1.0 + float(rank["damage"])) * (1.0 + gauge.bonus("damage")) * (1.0 + pact))


## Vitesse d'attaque : base ×1,1, puis bonus d'état.
func _speed() -> float:
	return ATTACK_SPEED * (1.0 + gauge.bonus("speed"))


## Le rang de Murmure et l'état de la jauge allongent horizontalement les zones des coups de faux.
func _reach(hero: Hero, size: Vector2) -> Vector2:
	var rank: Dictionary = ProgressDefs.MURMURE_STAGES[hero.weapon_stage()]
	return Vector2(size.x * (1.0 + float(rank["reach"])) * (1.0 + gauge.bonus("reach")), size.y)


# --- Moisson -----------------------------------------------------------------------

var _linked_heavy: bool = false
var _return_window: float = 0.0
var _dash_exit_window: float = 0.0
var _pilot_ct_window: float = 0.0
var _pilot_h3: bool = false
var _pilot_f4: bool = false
enum RepriseScythe { NONE, TORNADO, RECALL }
const REPRISE_TORNADO_RADIUS: float = 62.0
const REPRISE_RETURN_TIME: float = 17.0 / 60.0
var _reprise_mode: int = RepriseScythe.NONE
var _reprise_ct: float = 0.0
var _recall_from := Vector2.ZERO
var _recall_to := Vector2.ZERO
var _recall_live: bool = false
var _recall_seen: Dictionary = {}
## Juice déjà joué pour le rappel en cours.
var _recall_juiced: bool = false
## CTT (mandat des neuf combos, 18/12) : le 2e T est un « pas du suaire ». Pendant sa préparation, une ombre
## reste au sol et la silhouette réapparaît en l'air (sans images de bond), puis redescend d'un coup pour le
## balayage rasant. Purement visuel : corps, préparation, zone et dégâts de la Guillotine sont inchangés.
var _shroud: bool = false
const SHROUD_RISE := 0.2       # part de la préparation où l'ombre se forme avant la disparition
const SHROUD_FALL := 0.78      # début du retour rapide au sol
const SHROUD_LIFT := Vector2(10.0, -38.0)
## Préparation allongée du pas du suaire (décision du joueur, 18/12) : l'ombre au sol se lit (~0,2 s au lieu de 0,13).
const SHROUD_WINDUP: float = 0.26


func clear_links(hero: Hero = null) -> void:
	if is_instance_valid(hero):
		hero.reset_combo()
	_linked_heavy = false
	_return_window = 0.0
	_dash_exit_window = 0.0
	_pilot_ct_window = 0.0
	_pilot_h3 = false
	_pilot_f4 = false
	_reprise_mode = RepriseScythe.NONE
	_reprise_ct = 0.0
	_recall_live = false
	_recall_seen.clear()
	_recall_juiced = false
	_shroud = false


func open_dash_exit() -> void:
	_dash_exit_window = COMBO_WINDOW


func tick_links(_hero: Hero, delta: float) -> void:
	_return_window = maxf(0.0, _return_window - delta)
	_dash_exit_window = maxf(0.0, _dash_exit_window - delta)
	_pilot_ct_window = maxf(0.0, _pilot_ct_window - delta)
	_reprise_ct = maxf(0.0, _reprise_ct - delta)


func link_state() -> Dictionary:
	if not _linked_heavy and _return_window <= 0.0 and _dash_exit_window <= 0.0 and _pilot_ct_window <= 0.0 and not _pilot_h3 \
			and not _pilot_f4 and _reprise_mode == RepriseScythe.NONE and _reprise_ct <= 0.0 and not _shroud:
		return _store_pose({})
	var state := {"linked": _linked_heavy, "return": _return_window, "exit": _dash_exit_window}
	if _pilot_ct_window > 0.0 or _pilot_h3:
		state["ct"] = _pilot_ct_window
		state["h3"] = _pilot_h3
	if _pilot_f4:
		state["f4"] = true
	if _shroud:
		state["sh"] = true
	if _reprise_mode != RepriseScythe.NONE or _reprise_ct > 0.0:
		state["rsc"] = [_reprise_mode, roundi(_reprise_ct * 1000.0), _recall_live, _recall_from, _recall_to]
	return _store_pose(state)


func restore_links(state: Dictionary) -> void:
	_restore_pose(state, ATTACK_POSES)
	var linked: Variant = state.get("linked", false)
	var followup: Variant = state.get("return", 0.0)
	var dash_exit: Variant = state.get("exit", 0.0)
	_linked_heavy = linked if linked is bool else false
	_return_window = followup if followup is float else 0.0
	_dash_exit_window = dash_exit if dash_exit is float else 0.0
	var ct: Variant = state.get("ct", 0.0)
	var h3: Variant = state.get("h3", false)
	_pilot_ct_window = ct if ct is float else 0.0
	_pilot_h3 = h3 if h3 is bool else false
	_pilot_f4 = state.get("f4", false) == true
	_shroud = state.get("sh", false) == true
	_reprise_mode = RepriseScythe.NONE
	_reprise_ct = 0.0
	_recall_live = false
	var reprise: Variant = state.get("rsc", [])
	if reprise is Array and reprise.size() == 5:
		_reprise_mode = clampi(int(reprise[0]), RepriseScythe.NONE, RepriseScythe.RECALL)
		_reprise_ct = clampf(float(reprise[1]) / (1000.0 if reprise[1] is int else 1.0), 0.0, 1.0)
		_recall_live = reprise[2] == true and reprise[3] is Vector2 and reprise[4] is Vector2
		if _recall_live:
			_recall_from = reprise[3]
			_recall_to = reprise[4]


func primary(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	var dash_exit: bool = _dash_exit_window > 0.0 and hero.intent.attack_pressed
	var grounded: bool = hero.is_on_floor()
	var combo: Array[Dictionary] = PILOT_COMBO
	var step: int = combo.size() - 1 if _return_window > 0.0 else mini(hero.combo_step, combo.size() - 1)
	var hit: Dictionary = combo[step] if grounded and not dash_exit else AIR_HIT
	clear_links()
	var tier: int = hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
	var size: Vector2 = _reach(hero, hit["size"])
	size.x += 2.0 * tier
	var axis := Vector2(float(hero.facing), 0.0)
	var grip := Vector2(0.0, -15.0 if grounded else -10.0)
	var reach: float = size.x
	if dash_exit and absf(hero.intent.aim.y) > 0.5:
		axis = Vector2(0.0, signf(hero.intent.aim.y))
		size = Vector2(size.y, size.x)
	var center: Vector2 = grip + axis * (6.0 + reach / 2.0)
	var knockback := Vector2(hero.facing * float(hit["knockback"]), -20.0)
	if axis.y != 0.0:
		knockback = axis * float(hit["knockback"])
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, hit["pct"]), &"faucheuse_moisson", knockback)
	if grounded and not dash_exit and step == combo.size() - 1:
		info.tag = &"finisher"
	if grounded and not dash_exit:
		info.juice = StringName("fau_c%d" % (step + 1))
	_reap(hero, center, size, info, Hero.RunMastery.Track.PRIMARY, axis, grip)
	var pose: StringName = &""
	if axis.y < 0.0:
		pose = &"reap_up"
	elif axis.y > 0.0:
		pose = &"reap_down"
	elif dash_exit:
		pose = &"reap_dash_exit"
	var lock: float = float(hit["lock"]) / _speed()
	if grounded:
		hero.combo_step = 0 if dash_exit else step
		hero.lock(lock, GROUND_MOVE_FACTOR, pose)
		hero.advance_combo(lock + COMBO_WINDOW + 0.035 * tier, combo.size())
	else:
		hero.lock(lock, 1.0, pose)
		hero.reset_combo()
	if not hero.replaying:
		if not pilot_p04 and grounded and not dash_exit and GameSettings.effects_scale() > 0.0:
			_fx.append({"c": hero.global_position + grip, "j": hero.facing * (step + 1), "t": 0.19})
		elif pilot_p04 or not grounded or dash_exit:
			_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME, "arc": axis.y == 0.0, "attack_pose": dash_exit})
	return true


## Coup de faux : le dernier tiers de la portée, mesuré dans l'axe de frappe, frappe à +25 %.
func _reap(hero: Hero, center: Vector2, size: Vector2, info: DamageInfo, track: int, axis: Vector2, grip: Vector2) -> void:
	if hero.predicting or hero.replaying or hero.predicted:
		return
	var edge: float = (absf((center - grip).dot(axis)) + size.dot(axis.abs()) / 2.0) * (1.0 - OUTER_SHARE)
	var origin: Vector2 = hero.global_position + grip
	var at: Vector2 = hero.global_position + center
	_strike(hero, at, size, info, origin, edge, axis, track)
	# Le double conserve la position et l'axe du coup source, avec sa propre provenance.
	for i: int in double_count(hero):
		var echo := info.copy()
		echo.amount = maxi(1, roundi(info.amount * (0.55 if has_skill(hero, &"echo_renforce") else DOUBLE_SHARE)))
		echo.tag = &"double"
		echo.derived = true
		_echoes.append({"t": DOUBLE_DELAY * (i + 1), "at": at, "size": size, "info": echo, "origin": origin, "edge": edge, "axis": axis})


func _strike(hero: Hero, at: Vector2, size: Vector2, info: DamageInfo, origin: Vector2, edge: float, axis: Vector2, track: int = -1) -> void:
	var bonus: float = 0.40 if has_skill(hero, &"tranchant_ecarlate") else OUTER_BONUS
	Combat.hit_rect(hero, at, size, info, Combat.ENEMY_MASK, track,
		func(target: Object, base: DamageInfo) -> DamageInfo:
			if not is_instance_valid(target) or not (target is Node2D):
				return base
			var node := target as Node2D
			if (node.global_position - origin).dot(axis) < edge:
				return base
			var outer := base.copy()
			outer.amount = roundi(base.amount * (1.0 + bonus))
			outer.edge = true
			return outer)


func _riposte(hero: Hero) -> bool:
	hero.riposte_time = 0.0
	hero.reset_combo()
	var size: Vector2 = RIPOSTE_HIT["size"]
	_end_act(hero, RIPOSTE_HIT, Vector2(hero.facing * (4.0 + size.x / 2.0), -15.0), DamageInfo.from_player(hero.player_slot,
		_d(hero, RIPOSTE_HIT["pct"]), &"faucheuse_riposte", Vector2(hero.facing * float(RIPOSTE_HIT["knockback"]), -40.0)))
	return true


# --- Guillotine ----------------------------------------------------------------------

func heavy(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	if not pilot_p04 and hero.is_on_floor():
		var recall: bool = hero.combo_window_open() and hero.combo_step == 3 and _reprise_ct <= 0.0
		var standalone: bool = not hero.combo_window_open() and _reprise_ct <= 0.0
		if recall or standalone:
			clear_links(hero)
			hero.begin_act(Hero.Act.CHARGE, 0.0)
			_reprise_mode = RepriseScythe.RECALL if recall else RepriseScythe.TORNADO
			set_locked_pose(&"scythe_sweep", hero.facing)
			return true
	var linked: bool = hero.combo_window_open()
	var shroud: bool = not pilot_p04 and _reprise_ct > 0.0 and hero.is_on_floor()
	var h3: bool = pilot_p04 and _pilot_ct_window > 0.0
	var f4: bool = pilot_p04 and pilot_b04 and linked and hero.combo_step == 3 and _return_window <= 0.0 \
		and ProgressDefs.active_path_of(hero) != &""
	if pilot_p04:
		# Essai P04 : seul C→T (H2) ouvre le retour lié et H3 ; après CC ou CCC, T est une Guillotine libre.
		linked = linked and hero.combo_step == 1 and _return_window <= 0.0
	clear_links()
	if hero.is_on_floor():
		if absf(hero.intent.move) > 0.2:
			hero.facing = 1 if hero.intent.move > 0.0 else -1
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
		_linked_heavy = linked and not h3
		_pilot_h3 = h3
		_pilot_f4 = f4
		_shroud = shroud
	else:
		hero.begin_act(Hero.Act.PLUNGE, PLUNGE_DRIFT)
	return true


func _guillotine(hero: Hero, charged: bool) -> void:
	var hit: Dictionary = CHARGED_HIT if charged else HEAVY_HIT
	var finish: bool = pilot_p04 and pilot_b04 and _pilot_f4 and not charged
	if pilot_m05 and pilot_p04 and not charged:
		SabreurKit.step_forward(hero, M05_HEAVY)
	if _pilot_h3 and not charged:
		hit = HEAVY_HIT.duplicate()
		hit["pct"] = PILOT_H3_PCT
	var size: Vector2 = hit["size"]
	var center := Vector2(hero.facing * (4.0 + size.x / 2.0), -size.y / 2.0)
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, hit["pct"]), &"faucheuse_guillotine_chargee" if charged else &"faucheuse_guillotine",
		Vector2(hero.facing * float(hit["knockback"]), -40.0))
	if (_pilot_h3 or _shroud) and not charged:
		info.juice = &"fau_ctt2"  # 2e Guillotine du CTT : balayage rasant final
	_shroud = false
	var linked: bool = _linked_heavy
	var recovery: float = P04_HEAVY_TIMING.recovery_seconds() if pilot_p04 and pilot_b04 and not _pilot_h3 and not charged \
		else float(hit["lock"]) / _speed()
	_end_act(hero, hit, center, info, GUARD_BREAK, recovery, finish, 5 if linked else 6)
	if finish and not hero.replaying and GameSettings.effects_scale() > 0.0:
		_fx.append({"spark": false, "t": FX_TIME})
	if linked:
		_return_window = recovery + COMBO_WINDOW
		if not pilot_p04 and not charged:
			_reprise_ct = _return_window
		if pilot_p04 and not charged:
			_pilot_ct_window = _return_window
	_blood_wave(hero, size.x)


## Guillotine sanglante : toute attaque lourde (Guillotine simple, chargée, plongée) lance une onde de sang au sol, devant.
func _blood_wave(hero: Hero, blade: float) -> void:
	if not has_skill(hero, &"guillotine_sanglante") or hero.predicting:
		return
	var wc := hero.global_position + Vector2(hero.facing * (blade + WAVE_SIZE.x / 2.0), -WAVE_SIZE.y / 2.0)
	var wave := DamageInfo.from_player(hero.player_slot, roundi(STD * WAVE_PCT), &"faucheuse_onde", Vector2(hero.facing * 80.0, -20.0))
	wave.derived = true
	Combat.hit_rect(hero, wc, WAVE_SIZE, wave, Combat.ENEMY_MASK)
	if not hero.replaying:
		_fx.append({"wave": Rect2(wc - hero.global_position - WAVE_SIZE / 2.0, WAVE_SIZE), "t": FX_TIME * 2.0})


func _plunge_impact(hero: Hero) -> void:
	var size: Vector2 = PLUNGE_HIT["size"]
	_end_act(hero, PLUNGE_HIT, Vector2(0, -size.y / 2.0), DamageInfo.from_player(hero.player_slot, _d(hero, PLUNGE_HIT["pct"]),
		&"faucheuse_plongee", Vector2(hero.facing * float(PLUNGE_HIT["knockback"]), -80.0)))
	_blood_wave(hero, size.x / 2.0)


func _end_act(hero: Hero, hit: Dictionary, center: Vector2, info: DamageInfo, tag: StringName = GUARD_BREAK,
		recovery: float = -1.0, finish: bool = false, draw_cut: int = 0) -> void:
	var size: Vector2 = _reach(hero, hit["size"])
	center.x *= size.x / maxf(1.0, (hit["size"] as Vector2).x)
	info.tag = tag
	hero.cancel_act()
	hero.lock(recovery if recovery >= 0.0 else float(hit["lock"]) / _speed(), 0.0,
		&"scythe_sweep" if finish else &"")
	_reap(hero, center, size, info, Hero.RunMastery.Track.PRIMARY, Vector2(hero.facing, 0), Vector2.ZERO)
	if not hero.replaying:
		if not pilot_p04 and draw_cut > 0:
			if GameSettings.effects_scale() > 0.0:
				_fx.append({"c": hero.global_position + Vector2(hero.facing * 12.0, -13),
					"j": hero.facing * draw_cut, "t": 0.24})
		else:
			_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME * 1.5})
		if tag == GUARD_BREAK:
			hero.gesture.emit(&"heavy")
	if not hero.predicting:
		Sfx.play(&"break" if finish else &"swing", 0.7)


# --- Voile des morts, Crochet funèbre --------------------------------------------------

func guard(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	hero.begin_act(Hero.Act.GUARD, 0.3)
	return true


func parry_fx(perfect: bool) -> void:
	_fx.append({"spark": perfect, "t": FX_TIME * (2.0 if perfect else 1.0)})


## Massif : chefs, mini-chefs, et toute créature au corps assez grand.
static func is_massive(e: Enemy) -> bool:
	if e is TierBoss or e is BossDraft:
		return true
	if e is Beast and Bestiary.MINIBOSSES.has((e as Beast).species):
		return true
	return e.body_size.x * e.body_size.y >= MASSIVE_AREA


func tech(hero: Hero) -> bool:
	clear_links(hero)
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	var f: int = hero.facing
	var hook_range: float = HOOK_RANGE * (1.35 if has_skill(hero, &"crochet_fantomatique") else 1.0)
	var rect := Rect2(hero.global_position + Vector2(0.0 if f > 0 else -hook_range, -15.0 - HOOK_HEIGHT / 2.0), Vector2(hook_range, HOOK_HEIGHT))
	var target: Enemy = null
	var best: float = INF
	var origin := hero.global_position + Vector2(0, -15.0)
	for e: Enemy in enemies_in(hero, rect):
		var d: float = absf(e.global_position.x - hero.global_position.x)
		if d < best and _hook_wall(hero, origin, e.global_position + Vector2(0, -10.0)).is_empty():
			best = d
			target = e
	var tip := Vector2(f * hook_range, -15.0)
	hero.act_target = Vector2.INF
	if target != null:
		tip = target.global_position - hero.global_position + Vector2(0, -10)
		# Le client prédit uniquement le geste : l'acceptation et les déplacements
		# sont autoritaires, pour les petites cibles comme pour les massives.
		if not hero.predicting:
			var info := DamageInfo.from_player(hero.player_slot, _d(hero, HOOK_PCT), &"faucheuse_crochet", Vector2.ZERO)
			if target.receive_hit(info, hero) and target.is_alive():
				if is_massive(target):
					var dest_x := target.global_position.x - f * HOOK_PULL_GAP
					if _hook_path_clear(hero, dest_x - hero.global_position.x):
						hero.act_target = Vector2(dest_x, hero.global_position.y)
						hero.begin_act(Hero.Act.QUICK, 0.0)
				else:
					var dx := hero.global_position.x + f * HOOK_PULL_GAP - target.global_position.x
					if _hook_path_clear(target, dx):
						target.move_and_collide(Vector2(dx, 0), false, 0.03)
						target.velocity = Vector2.ZERO
	else:
		var wall := _hook_wall(hero, origin, hero.global_position + tip)
		if not wall.is_empty():
			tip = (wall["position"] as Vector2) - hero.global_position
	if hero.act != Hero.Act.QUICK or hero.act_target == Vector2.INF:
		hero.lock(0.2, 0.0)
	if not hero.replaying:
		_fx.append({"chain": tip, "t": FX_TIME * 2.5})
	return true


## Les ennemis et plates-formes traversables ne sont pas un mur pour la chaîne.
func _hook_wall(hero: Hero, from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, Combat.WORLD_MASK)
	query.hit_from_inside = true
	return hero.get_world_2d().direct_space_state.intersect_ray(query)


## Le corps teste le volume réel (y compris les petits obstacles sous la chaîne).
## Le trajet horizontal doit rester au niveau d'un appui, pas seulement ses extrémités.
func _hook_path_clear(body: CharacterBody2D, dx: float) -> bool:
	if body.test_move(body.global_transform, Vector2(dx, 0), null, 0.03):
		return false
	var space := body.get_world_2d().direct_space_state
	var start := body.global_position
	var samples := maxi(1, ceili(absf(dx) / 2.0))
	var query := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.DOWN, Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	for i: int in range(samples + 1):
		var foot := start + Vector2(dx * float(i) / float(samples), 0)
		query.from = foot + Vector2(0, -2.0)
		query.to = foot + Vector2(0, 4.0)
		var floor_hit := space.intersect_ray(query)
		if floor_hit.is_empty() or (floor_hit["normal"] as Vector2).dot(Vector2.UP) < 0.7:
			return false
	return true


func _tick_hook_dash(hero: Hero, delta: float) -> void:
	if hero.act_target == Vector2.INF or hero.act_time >= HOOK_DASH_MAX:
		hero.velocity = Vector2.ZERO
		hero.cancel_act()
		return
	var dx: float = hero.act_target.x - hero.global_position.x
	var step := clampf(dx, -HOOK_DASH_SPEED * delta, HOOK_DASH_SPEED * delta)
	if absf(dx) < 8.0 or delta <= 0.0 or not _hook_path_clear(hero, step):
		hero.velocity = Vector2.ZERO
		hero.cancel_act()
		return
	hero.velocity = Vector2(step / delta, 0.0)


func tick_act(hero: Hero, delta: float) -> void:
	var before: float = hero.act_time
	hero.act_time += delta
	if _reprise_mode != RepriseScythe.NONE and hero.act == Hero.Act.CHARGE:
		_tick_reprise_scythe(hero, before)
		return
	match hero.act:
		Hero.Act.GUARD:
			if hero.act_time >= Hero.PARRY_TIME:
				hero.cancel_act()
		Hero.Act.QUICK:
			_tick_hook_dash(hero, delta)
		Hero.Act.CHARGE:
			if not hero.is_on_floor():
				hero.cancel_act()
				return
			if before < CHARGE_TIME and hero.act_time >= CHARGE_TIME and not hero.replaying:
				Sfx.play(&"charged")
			var ready: bool = hero.act_time >= (PILOT_H3_WINDUP if _pilot_h3 else (SHROUD_WINDUP if _shroud else HEAVY_WINDUP))
			if pilot_p04 and pilot_b04:
				ready = P04_HEAVY_TIMING.elapsed_frames(hero.act_time) >= (
					P04_HEAVY_TIMING.FOLLOWUP_FRAMES if _pilot_h3 else P04_HEAVY_TIMING.WINDUP_FRAMES)
			if hero.act_time >= CHARGE_MAX or (ready and not hero.intent.heavy_held):
				_guillotine(hero, hero.act_time >= CHARGE_TIME)
		Hero.Act.PLUNGE:
			if hero.is_on_floor():
				_plunge_impact(hero)
			elif hero.act_time >= PLUNGE_MAX:
				hero.cancel_act()
			else:
				hero.velocity.y = PLUNGE_SPEED
		_:
			hero.cancel_act()


func _reprise_authority(hero: Hero) -> bool:
	return not hero.predicted and not hero.predicting and not hero.replaying and hero.multiplayer.is_server()


func _tick_reprise_scythe(hero: Hero, before: float) -> void:
	var elapsed: float = hero.act_time + 0.00001
	if _reprise_mode == RepriseScythe.TORNADO:
		set_locked_pose(StringName("fau_tornado%d" % posmod(floori(elapsed * 30.0), 6)), hero.facing)
		for frame: int in [6, 18]:
			var contact: float = float(frame) / 60.0
			if before + 0.00001 >= contact or elapsed < contact:
				continue
			if _reprise_authority(hero):
				var info := DamageInfo.from_player(hero.player_slot, _d(hero, 0.9), &"faucheuse_tornade")
				Combat.hit_circle(hero, hero.global_position + Vector2(0, -13), REPRISE_TORNADO_RADIUS, info,
					Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY if frame == 6 else -1)
				Sfx.play(&"swing", 0.85 if frame == 6 else 0.65)
			if not hero.replaying and GameSettings.effects_scale() > 0.0:
				_fx.append({"reprise_tornado": 1 if frame == 6 else 2, "t": 0.25})
		if elapsed >= 24.0 / 60.0:
			hero.cancel_act()
			hero.lock(0.15, 0.0, &"scythe_sweep")
		return
	const TELEPORT_AT: float = 2.0 / 60.0
	const FLIGHT_AT: float = 6.0 / 60.0
	if _reprise_authority(hero) and before + 0.00001 < TELEPORT_AT and elapsed >= TELEPORT_AT:
		var destination := _recall_destination(hero)
		if not destination.is_finite():
			hero.cancel_act()
			hero.lock(0.12, 0.0)
			return
		var origin := hero.global_position
		var sign_x: int = hero.facing
		hero.global_position = destination
		hero.velocity = Vector2.ZERO
		hero.facing = -sign_x
		_recall_from = origin + Vector2(sign_x * 14.0, -17)
		_recall_to = destination + Vector2(-sign_x * 10.0, -17)
		_recall_live = true
		_recall_seen.clear()
		_recall_juiced = false
		_fx.append({"reprise_recall": true, "from": _recall_from, "to": _recall_to,
			"t": REPRISE_RETURN_TIME + FLIGHT_AT - TELEPORT_AT})
		set_locked_pose(&"fau_recall_empty", hero.facing)
	if _recall_live and _reprise_authority(hero) and elapsed >= FLIGHT_AT:
		var travel := clampf((elapsed - FLIGHT_AT) / REPRISE_RETURN_TIME, 0.0, 1.0)
		var prev := clampf((before - FLIGHT_AT) / REPRISE_RETURN_TIME, 0.0, 1.0)
		_recall_contact(hero, _recall_from.lerp(_recall_to, prev), _recall_from.lerp(_recall_to, travel))
	if elapsed >= FLIGHT_AT + REPRISE_RETURN_TIME:
		hero.cancel_act()
		hero.lock(0.16, 0.0, &"fau_recall_catch")


func _recall_destination(hero: Hero) -> Vector2:
	if not hero.is_on_floor():
		return Vector2.INF
	var origin := hero.global_position
	var side: float = hero.facing
	var seek := Rect2(Vector2(origin.x if side > 0.0 else origin.x - 96.0, origin.y - 46.0), Vector2(96, 54))
	var target: Node2D = null
	var distance := 96.1
	for foe: Node2D in _recall_targets(hero, seek):
		var dx: float = (foe.global_position.x - origin.x) * side
		if dx > 0.0 and dx < distance and absf(foe.global_position.y - origin.y) <= 24.0:
			target = foe
			distance = dx
	if target == null:
		return Vector2.INF
	for gap: float in [104.0, 80.0, 56.0, 36.0]:
		var move := Vector2(side * (distance + gap), 0.0)
		if not hero.test_move(hero.global_transform, move) and floor_under(hero, hero.global_transform.translated(move)):
			return origin + move
	return Vector2.INF


func _recall_contact(hero: Hero, from: Vector2, to: Vector2) -> void:
	var rect := Rect2(Vector2(minf(from.x, to.x) - 13.0, from.y - 13.0), Vector2(absf(to.x - from.x) + 26.0, 26.0))
	for enemy: Node2D in _recall_targets(hero, rect):
		var id: int = enemy.get_instance_id()
		if _recall_seen.has(id):
			continue
		_recall_seen[id] = true
		var info := DamageInfo.from_player(hero.player_slot, _d(hero, 2.3), &"faucheuse_rappel",
			Vector2(signf(to.x - from.x) * 70.0, -20.0))
		info.tag = &"finisher"
		if enemy.call(&"receive_hit", info, hero) == true:
			hero.record_mastery(Hero.RunMastery.Track.PRIMARY)
			ImpactSparks.spawn(enemy, info.amount, int(signf(to.x - from.x)), hero)
			if not _recall_juiced:
				_recall_juiced = true  # un seul gel et une seule secousse par rappel, quel que soit le nombre de cibles
				Juice.landed(hero, info)
			Sfx.play(&"break", 0.82)


# --- Exécution (bouton d'interaction) ----------------------------------------------------

## Ennemis vivants dont le corps recoupe `rect`, d'après leur position et leur taille (et non par requête physique :
## chez l'invité, les corps répliqués sont hors de la simulation ; l'invité trouve ainsi les mêmes cibles que l'hôte).
## Cibles du rappel (CCCT) : ennemis vivants et mannequins d'entraînement (Refuge, arène d'essai), pour que le
## combo se joue aussi sur le mannequin (mandat des neuf combos, 18/12). Même lecture chez l'hôte et l'invité.
static func _recall_targets(hero: Hero, rect: Rect2) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e: Enemy in enemies_in(hero, rect):
		out.append(e)
	for node: Node in hero.get_tree().get_nodes_in_group(Combat.NET_ENTITY_GROUP):
		var dummy := node as TrainingDummy
		if dummy != null and Combat.same_world(hero, dummy) \
				and Rect2(dummy.global_position + Vector2(-8.0, -36.0), Vector2(16.0, 36.0)).intersects(rect):
			out.append(dummy)
	return out


static func enemies_in(hero: Hero, rect: Rect2) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if Combat.same_world(hero, e) and e.is_alive() and e.body_rect().intersects(rect):
			out.append(e)
	return out

## Seuil d'exécution (V3.4 : la Moissonneuse écarlate le porte à 15 %).
func execute_threshold(hero: Hero) -> float:
	return 0.15 if has_skill(hero, &"execution_impitoyable") else EXECUTE_THRESHOLD


## Jamais sur un chef de faction ni sur le chef d'essai (« boss principaux ») ; les mini-chefs, oui.
static func is_main_boss(e: Enemy) -> bool:
	return e is TierBoss or e is BossDraft


func execution_target(hero: Hero) -> Enemy:
	var f: int = hero.facing
	var rect := Rect2(hero.global_position + Vector2(0.0 if f > 0 else -EXECUTE_REACH.x, -EXECUTE_REACH.y), EXECUTE_REACH)
	var limit: float = execute_threshold(hero)
	var best: Enemy = null
	for e: Enemy in enemies_in(hero, rect):
		if is_main_boss(e) or e is FactionUnit or e.health.is_invulnerable():
			continue
		if e is Beast and (e as Beast).intangible:
			continue
		if float(e.health.hp) > float(e.health.max_hp) * limit:
			continue
		if best == null or absf(e.global_position.x - hero.global_position.x) < absf(best.global_position.x - hero.global_position.x):
			best = e
	return best


func can_execute(hero: Hero) -> bool:
	return execution_target(hero) != null


func execute(hero: Hero) -> bool:
	var e: Enemy = execution_target(hero)
	if e == null:
		return false
	if not hero.predicting:
		# Montant écrasant : une garde ou une carapace (x0,15) ne peut pas laisser la cible en vie.
		var info := DamageInfo.from_player(hero.player_slot, maxi(e.health.hp, e.health.max_hp) * 10, &"faucheuse_execution", Vector2(hero.facing * 60.0, -60.0))
		info.tag = &"execution"
		if not e.receive_hit(info, hero):
			return false  # coup refusé (cible devenue intouchable) : rien n'est consommé, B garde son rôle
		Sfx.play(&"break", 0.8)
		if not e.is_alive():  # mort confirmée : une seule fois par ennemi
			_stat(hero, &"executions")
			if has_skill(hero, &"soif_de_sang"):
				hero.health.hp = mini(hero.health.max_hp, hero.health.hp + maxi(1, roundi(hero.health.max_hp * 0.03)))
			if has_skill(hero, &"festin_des_ames"):
				gauge.add(5.0)
			if gauge.awakened and has_skill(hero, &"carnage_absolu"):
				_blast(hero, e.global_position, 1.5)
	hero.cancel_act()
	hero.reset_combo()
	hero.lock(EXECUTE_LOCK, 0.0)
	if not hero.replaying:
		_fx.append({"soul": e.global_position - hero.global_position, "t": FX_TIME * 4.0})
		hero.gesture.emit(&"heavy")
	return true


# --- V3.4b : compétences actives (bouton de voie) ---------------------------------------------
## Bouton « voie » seul = compétence de rang 8 de la voie active ; haut + voie = rang 9 (rang 8 si le 9 manque).
## Nécromancienne : la Prison des âmes (rang 8) n'a pas de bouton, le bouton lance donc le Rituel funéraire (rang 9).
## Chaque compétence a sa propre recharge, réduite par les bonus de recharge. Valeurs [B] à mesurer en V3.10.
## Coop : l'hôte décide et applique. L'invité prédit seulement le verrou (pas d'attaque fantôme pendant la compétence) ;
## position, PV et dégâts lui arrivent avec l'instantané suivant (prédiction complète des déplacements en V3.9).

const VOIE_CD: Dictionary = {
	&"rituel_funeraire": 18.0, &"tempete_de_sang": 10.0, &"pacte_sanguinaire": 20.0,
	&"permutation_spectrale": 8.0, &"traversee_des_mondes": 9.0,
}
const VOIE_SKILLS: Dictionary = {
	&"necromancienne": [&"rituel_funeraire", &"rituel_funeraire"],
	&"moissonneuse": [&"tempete_de_sang", &"pacte_sanguinaire"],
	&"revenante": [&"permutation_spectrale", &"traversee_des_mondes"],
}
## Rituel funéraire : +30 % des PV max de chaque serviteur, +20 % de dégâts des serviteurs pendant 6 s.
const RITUAL_HEAL: float = 0.30
const RITUAL_TIME: float = 6.0
const RITUAL_BONUS: float = 0.20
## Tempête de sang : 3 tours de faux autour d'elle, 60 % de l'attaque de base chacun.
const STORM_HITS: int = 3
const STORM_GAP: float = 0.2
const STORM_PCT: float = 0.6
const STORM_RADIUS: float = 56.0
## Pacte sanguinaire : coûte 10 % des PV max (jamais mortel), +35 % de dégâts pendant 8 s.
const PACT_COST: float = 0.10
const PACT_TIME: float = 8.0
const PACT_BONUS: float = 0.35
## Permutation spectrale : 1er appui = elle laisse un double sur place (4 s) ; 2e appui = elle échange sa place avec
## lui, et le double frappe (40 %) là où elle était.
const ANCHOR_TIME: float = 4.0
const ANCHOR_REARM: float = 0.4
const SWAP_PCT: float = 0.4
## Traversée des mondes : saut de 120 px au plus vers l'avant, à travers les ennemis (pas les murs), 90 % sur le trajet.
const CROSS_RANGE: float = 120.0
const CROSS_MIN: float = 24.0
const CROSS_STEP: float = 8.0
const CROSS_PCT: float = 0.9
const PATH_COLOR_BLOOD := Color(0.86, 0.16, 0.2)

var _voie_cd: Dictionary = {}
var _ritual_time: float = 0.0
var pact_time: float = 0.0
var _storm_left: int = 0
var _storm_t: float = 0.0
var _anchor: Vector2 = Vector2.INF
var _anchor_time: float = 0.0


## Compétence que lancerait le bouton de voie (high : haut + voie) ; &"" : aucune.
func voie_skill(hero: Hero, high: bool = false) -> StringName:
	var pair: Array = VOIE_SKILLS.get(path_id(hero), [])
	if pair.is_empty():
		return &""
	var first: StringName = pair[0]
	var second: StringName = pair[1]
	if high and has_skill(hero, second):
		return second
	return first if has_skill(hero, first) else &""


func voie_cooldown(id: StringName) -> float:
	return float(_voie_cd.get(id, 0.0))


## Bouton de voie. Refusé (rien n'est consommé) sans compétence, en recharge, ou si elle n'a pas d'effet possible.
func voie(hero: Hero, high: bool = false) -> bool:
	if hero.predicted:
		return false
	var id := voie_skill(hero, high)
	if id == &"" or voie_cooldown(id) > 0.0:
		return false
	if hero.predicting or hero.replaying:
		# Invité : même verrou que chez l'hôte, rien d'autre (voir en-tête).
		hero.lock(STORM_HITS * STORM_GAP if id == &"tempete_de_sang" else 0.2, 0.3 if id == &"tempete_de_sang" else 0.0)
		return true
	var ok: bool = false
	var cd: float = float(VOIE_CD[id]) * hero.cd_factor()
	match id:
		&"rituel_funeraire":
			ok = _ritual(hero)
		&"tempete_de_sang":
			ok = _storm(hero)
		&"pacte_sanguinaire":
			ok = _pact(hero)
		&"permutation_spectrale":
			if _anchor_time <= 0.0:
				ok = _plant_anchor(hero)
				cd = ANCHOR_REARM  # le 2e appui est l'échange : recharge complète à ce moment-là
			else:
				ok = _swap(hero)
		&"traversee_des_mondes":
			ok = _cross(hero)
	if ok:
		_voie_cd[id] = cd
		Sfx.play(&"charged", 0.7)
	return ok


func _ritual(hero: Hero) -> bool:
	var mine := Servant.of_slot(hero.get_tree(), hero.player_slot)
	if mine.is_empty():
		return false
	for sv: Servant in mine:
		sv.health.hp = mini(sv.health.max_hp, sv.health.hp + maxi(1, roundi(sv.health.max_hp * RITUAL_HEAL)))
		_fx.append({"raise": sv.global_position - hero.global_position, "t": FX_TIME * 4.0})
	_ritual_time = RITUAL_TIME
	hero.lock(0.3, 0.0)
	return true


func _storm(hero: Hero) -> bool:
	_storm_left = STORM_HITS
	_storm_t = 0.0
	hero.cancel_act()
	hero.reset_combo()
	hero.lock(STORM_HITS * STORM_GAP, 0.3)
	return true


func _tick_storm(hero: Hero, delta: float) -> void:
	if _storm_left <= 0:
		return
	_storm_t -= delta
	if _storm_t > 0.0:
		return
	_storm_t = STORM_GAP
	_storm_left -= 1
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, STORM_PCT), &"faucheuse_tempete", Vector2(hero.facing * 60.0, -30.0))
	Combat.hit_circle(hero, hero.global_position + Vector2(0, -14), STORM_RADIUS, info, Combat.ENEMY_MASK)
	_fx.append({"storm": true, "t": FX_TIME * 1.5})


func _pact(hero: Hero) -> bool:
	var cost: int = maxi(1, roundi(hero.health.max_hp * PACT_COST))
	if hero.health.hp <= cost:
		return false  # jamais mortel : refusé si elle n'a pas assez de PV
	hero.health.hp -= cost  # sacrifice : pas un coup reçu (ni perte d'âmes, ni défi « sans être touchée » perdu)
	pact_time = PACT_TIME
	hero.lock(0.25, 0.0)
	return true


func _plant_anchor(hero: Hero) -> bool:
	if not hero.is_on_floor():
		return false  # le double reste au sol : l'échange ne ramène jamais au-dessus du vide
	_anchor = hero.global_position
	_anchor_time = ANCHOR_TIME
	return true


func _swap(hero: Hero) -> bool:
	var from := hero.global_position
	var to := _anchor
	_anchor = Vector2.INF
	_anchor_time = 0.0
	if not to.is_finite() or not floor_under(hero, Transform2D(0.0, to)):
		_voie_cd[&"permutation_spectrale"] = float(VOIE_CD[&"permutation_spectrale"]) * hero.cd_factor()
		return false  # sol disparu sous le double : il s'efface, recharge complète
	hero.cancel_act()
	hero.global_position = to
	hero.velocity = Vector2.ZERO
	hero.health.grant_invulnerability(0.2)
	# Le double prend la place qu'elle quitte et frappe (compté comme un coup de double).
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, SWAP_PCT), &"faucheuse_permutation", Vector2.ZERO)
	info.tag = &"double"
	Combat.hit_circle(hero, from + Vector2(0, -14), STORM_RADIUS, info, Combat.ENEMY_MASK)
	_fx.append({"echo": Rect2(from - to + Vector2(-10, -32), Vector2(20, 32)), "t": FX_TIME * 3.0})
	hero.lock(0.15, 0.0)
	return true


## Sol sous une position (contact par le dessous seulement, pas le flanc d'un mur).
func floor_under(hero: Hero, at: Transform2D) -> bool:
	var col := KinematicCollision2D.new()
	return hero.test_move(at, Vector2(0.0, 24.0), col) and col.get_normal().y < -0.5


## Distance de la Traversée (au sol seulement) : le plus loin possible sans traverser un mur ni finir au-dessus du vide.
func cross_distance(hero: Hero, f: int) -> float:
	if not hero.is_on_floor():
		return 0.0
	var xf := hero.global_transform
	var best: float = 0.0
	var d: float = CROSS_STEP
	while d <= CROSS_RANGE:
		if hero.test_move(xf, Vector2(f * d, 0.0)):
			break  # mur
		if floor_under(hero, xf.translated(Vector2(f * d, 0.0))):
			best = d
		d += CROSS_STEP
	return best


func _cross(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	var f: int = hero.facing
	var dist: float = cross_distance(hero, f)
	if dist < CROSS_MIN:
		return false
	var start := hero.global_position
	hero.cancel_act()
	hero.global_position = start + Vector2(f * dist, 0.0)
	hero.velocity = Vector2.ZERO
	hero.health.grant_invulnerability(0.25)
	var info := DamageInfo.from_player(hero.player_slot, _d(hero, CROSS_PCT), &"faucheuse_traversee", Vector2(f * 120.0, -40.0))
	Combat.hit_rect(hero, start + Vector2(f * dist / 2.0, -14.0), Vector2(dist + 20.0, 30.0), info, Combat.ENEMY_MASK)
	_fx.append({"cross": Vector2(-f * dist, 0.0), "t": FX_TIME * 3.0})
	hero.lock(0.2, 0.0)
	return true


func _tick_voie(hero: Hero, delta: float) -> void:
	for id: Variant in _voie_cd.keys():
		_voie_cd[id] = maxf(0.0, float(_voie_cd[id]) - delta)
	_ritual_time = maxf(0.0, _ritual_time - delta)
	pact_time = maxf(0.0, pact_time - delta)
	if _anchor_time > 0.0:
		_anchor_time = maxf(0.0, _anchor_time - delta)
		if _anchor_time <= 0.0:
			_anchor = Vector2.INF
			_voie_cd[&"permutation_spectrale"] = float(VOIE_CD[&"permutation_spectrale"]) * hero.cd_factor()  # double perdu sans échange
	if not hero.predicting and not hero.predicted:
		_tick_storm(hero, delta)


# --- Dessin et réseau ---------------------------------------------------------------------

func tick(hero: Hero, delta: float) -> void:
	_net_hero = hero
	var was_awake: bool = gauge.awakened
	gauge.tick(delta)
	_tick_devourer(hero, delta)
	_tick_voie(hero, delta)
	if not hero.predicted and not hero.predicting and places_used(hero) > capacity(hero):
		_trim_servants(hero)  # fin de l'Éveil, ou voie changée (Armée éternelle perdue)
	_last_awake = gauge.awakened
	if not hero.predicting and not hero.predicted and not hero.replaying and not _echoes.is_empty():
		for e: Dictionary in _echoes:
			e["t"] = float(e["t"]) - delta
		for e: Dictionary in _echoes.filter(func(x: Dictionary) -> bool: return float(x["t"]) <= 0.0):
			_strike(hero, e["at"], e["size"], e["info"], e["origin"], e["edge"], e["axis"])
			_fx.append({"echo": Rect2(e["at"] - hero.global_position - (e["size"] as Vector2) / 2.0, e["size"]), "t": FX_TIME})
		_echoes = _echoes.filter(func(x: Dictionary) -> bool: return float(x["t"]) > 0.0)
	if _fx.is_empty():
		return
	for fx: Dictionary in _fx:
		fx["t"] = float(fx["t"]) - delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return float(fx["t"]) > 0.0)


## Silhouette provisoire (V3.1, en attendant la planche V3.8) : capuche, cape déchirée, cheveux bleu glacier,
## Murmure environ 1,5 fois sa taille (manche de bois, lame spectrale, crâne au talon de la lame).
func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if ult_time > 0.0:
		# Légion spectrale : le Dévoreur plane au-dessus d'elle (gueule ouverte), offensif seulement pendant l'ultime.
		var dv := Vector2(-f * 14.0, -58.0)
		hero.draw_circle(dv, 13.0, Color(0.56, 0.85, 0.96, 0.25))
		hero.draw_arc(dv, 13.0, 0.0, TAU, 18, Color(BLADE_COLOR, 0.8), 2.0)
		hero.draw_rect(Rect2(dv + Vector2(-6, -3), Vector2(3, 3)), BLADE_COLOR)
		hero.draw_rect(Rect2(dv + Vector2(3, -3), Vector2(3, 3)), BLADE_COLOR)
	if hero.player_slot == RewardPedestal.local_slot:
		# Cadavres relevables à portée : une petite âme bleue au-dessus de chacun (invité : copie reçue de l'hôte).
		for p: Variant in _corpse_points(hero):
			var cp: Vector2 = (p as Vector2) - hero.global_position
			if cp.length() <= RAISE_REACH:
				hero.draw_circle(cp + Vector2(0, -8), 3.0, Color(BLADE_COLOR, 0.7))
	if gauge.awakened:
		# Éveil : aura bleu glacier qui respire autour d'elle (pas de minuterie : elle dure tant que la jauge tient).
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
		hero.draw_circle(Vector2(0, -16), 22.0 + 2.0 * pulse, Color(path_color(hero), 0.10 + 0.06 * pulse * GameSettings.effects_scale()))
	if _anchor.is_finite():
		# Double de Permutation qui attend l'échange : silhouette spectrale à sa place.
		var ap: Vector2 = _anchor - hero.global_position
		hero.draw_rect(Rect2(ap + Vector2(-7, -30), Vector2(14, 30)), Color(path_color(hero), 0.22))
		hero.draw_rect(Rect2(ap + Vector2(-7, -30), Vector2(14, 30)), Color(path_color(hero), 0.7), false, 1.0)
	if pact_time > 0.0:
		hero.draw_arc(Vector2(0, -16), 18.0, 0.0, TAU, 18, Color(PATH_COLOR_BLOOD, 0.45), 1.5)
	if not hero.sprite_drawn:
		hero.draw_colored_polygon(PackedVector2Array([Vector2(-8, 0), Vector2(8, 0), Vector2(6, -22), Vector2(0, -32), Vector2(-6, -22)]), CLOTH_COLOR)
		for k: int in 3:
			hero.draw_line(Vector2(-7 + k * 6, 0), Vector2(-9 + k * 6, 3), CLOTH_COLOR, 2.0)
		hero.draw_colored_polygon(PackedVector2Array([Vector2(-7, -21), Vector2(-6, -33), Vector2(1, -37), Vector2(7, -26), Vector2(5, -20)]), Color(0.06, 0.06, 0.09))
		if locked_pose != &"fau_recall_empty":
			var top := Vector2(f * 9, -42)
			hero.draw_line(Vector2(f * 5, 2), top, Color(0.42, 0.3, 0.2), 2.0)
			hero.draw_circle(top, 2.5, BONE_COLOR)
			var pts := PackedVector2Array()
			for i: int in 9:
				var a: float = lerpf(0.0, 1.9, i / 8.0)
				pts.append(top + Vector2(f * sin(a) * 20.0, -cos(a) * 9.0 + 6.0))
			hero.draw_polyline(pts, BLADE_COLOR, 2.0)
	if hero.act == Hero.Act.CHARGE and _reprise_mode == RepriseScythe.NONE and not _has_reprise_fx() and not _shroud:
		var ratio: float = clampf(hero.act_time / CHARGE_TIME, 0.0, 1.0)
		var full: bool = ratio >= 1.0
		hero.draw_arc(Vector2(0, -15), 20.0, -PI / 2.0, -PI / 2.0 + TAU * ratio, 24, Color(BLADE_COLOR, 1.0 if full else 0.6), 3.0 if full else 1.0)
	elif hero.act == Hero.Act.GUARD:
		var sharp: bool = hero.act_time <= Hero.PARRY_PERFECT
		hero.draw_circle(Vector2(0, -15), 17.0, Color(BLADE_COLOR, 0.25 if sharp else 0.12))
		hero.draw_arc(Vector2(0, -15), 17.0, 0.0, TAU, 20, Color(BLADE_COLOR, 0.9 if sharp else 0.4), 2.0)
	if hero.riposte_time > 0.0:
		hero.draw_arc(Vector2(0, -38), 3.0, 0.0, TAU, 8, BLADE_COLOR, 2.0)
	# Invite d'exécution : B au-dessus de l'ennemi achevable (local seulement).
	if hero.player_slot == RewardPedestal.local_slot and hero.state == Hero.State.NORMAL:
		var e: Enemy = execution_target(hero)
		if e != null:
			var at: Vector2 = e.global_position - hero.global_position + Vector2(-4, -e.body_size.y - 16.0)
			hero.draw_string(GameSettings.BODY_FONT, at, InputHints.key(&"interact"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BLADE_COLOR)
	var effects: float = GameSettings.effects_scale()
	# Petit reflet de bord uniquement lors du désarmement / rattrapage.
	# Pas de reprise de la faux sur le corps pendant le vol.
	if effects > 0.0 and locked_pose in [&"fau_recall_empty", &"fau_recall_catch"]:
		var rim := PackedVector2Array([Vector2(-7 * f, -5), Vector2(-4 * f, -15),
			Vector2(-6 * f, -24), Vector2(-4 * f, -32), Vector2(1 * f, -34)])
		hero.draw_polyline(rim, Color(0.65, 0.55, 0.69, effects * 0.50), 1.0, false)
	for fx: Dictionary in _fx:
		if fx.has("c"):
			var signed_profile: int = int(fx["j"])
			_draw_scythe_cut(hero, hero.to_local(fx["c"]), signf(signed_profile), absi(signed_profile),
				float(fx["t"]), effects)
			continue
		if fx.has("reprise_recall"):
			_draw_reprise_recall(hero, fx, effects)
		elif fx.has("reprise_tornado"):
			_draw_reprise_tornado(hero, float(fx["t"]), int(fx["reprise_tornado"]), effects)
		elif fx.has("spark"):
			var at := Vector2(f * 16.0, -17.0)
			var reach: float = 14.0 if fx["spark"] else 7.0
			for k: int in 6:
				hero.draw_line(at, at + Vector2.from_angle(TAU * k / 6.0) * reach, Color(BLADE_COLOR, 0.9), 2.0)
		elif fx.has("chain"):
			hero.draw_dashed_line(Vector2(f * 6, -15), fx["chain"], Color(0.75, 0.75, 0.8), 2.0, 4.0)
		elif fx.has("echo"):
			var er: Rect2 = fx["echo"]
			hero.draw_rect(er, Color(0.56, 0.85, 0.96, 0.18))
			hero.draw_rect(er, Color(0.56, 0.85, 0.96, 0.6), false, 1.0)
		elif fx.has("blast"):
			var bp2: Vector2 = fx["blast"] + Vector2(0, -12)
			var kb: float = float(fx["t"]) / (FX_TIME * 3.0)
			hero.draw_circle(bp2, BLAST_RADIUS * (1.0 - 0.5 * kb), Color(path_color(hero), 0.35 * kb))
		elif fx.has("wave"):
			var wr: Rect2 = fx["wave"]
			hero.draw_rect(wr, Color(0.95, 0.2, 0.25, 0.45))
		elif fx.has("raise"):
			# Cercle de résurrection au sol, là où le monstre se relève.
			var rp: Vector2 = fx["raise"]
			var k: float = float(fx["t"]) / (FX_TIME * 4.0)
			hero.draw_arc(rp + Vector2(0, -2), 14.0 + 8.0 * (1.0 - k), 0.0, TAU, 20, Color(BLADE_COLOR, 0.8 * k), 2.0)
		elif fx.has("bite"):
			# Morsure du Dévoreur : deux mâchoires spectrales qui se referment sur la cible.
			var bp: Vector2 = fx["bite"] + Vector2(0, -14)
			var o: float = 10.0 * float(fx["t"]) / (FX_TIME * 2.0)
			hero.draw_arc(bp + Vector2(0, -o), 12.0, PI * 0.15, PI * 0.85, 10, Color(BLADE_COLOR, 0.9), 3.0)
			hero.draw_arc(bp + Vector2(0, o), 12.0, PI * 1.15, PI * 1.85, 10, Color(BLADE_COLOR, 0.9), 3.0)
		elif fx.has("sweep"):
			if effects > 0.0:
				hero.draw_arc(Vector2(0.0, -14.0), SWEEP_RADIUS, 0.0, TAU, 32, Color(BLADE_COLOR, effects), 3.0)
		elif fx.has("storm"):
			var ks: float = float(fx["t"]) / (FX_TIME * 1.5)
			hero.draw_arc(Vector2(0, -14), STORM_RADIUS * (1.0 - 0.3 * ks), 0.0, TAU, 24, Color(PATH_COLOR_BLOOD, 0.8 * ks), 3.0)
		elif fx.has("cross"):
			hero.draw_line(Vector2(0, -16), (fx["cross"] as Vector2) + Vector2(0, -16), Color(path_color(hero), 0.8), 3.0)
		elif fx.has("soul"):
			var p: Vector2 = fx["soul"]
			hero.draw_circle(p + Vector2(0, -12.0 - (1.0 - float(fx["t"]) / (FX_TIME * 4.0)) * 20.0), 4.0, Color(BLADE_COLOR, 0.8))
		elif fx.has("rect"):
			var attack_effect: Variant = fx.get("attack_pose", false)
			var opacity: float = effects if attack_effect is bool and attack_effect else 1.0
			if opacity <= 0.0:
				continue
			var r: Rect2 = fx["rect"]
			if fx.get("arc", false):
				var c := Vector2(0, r.get_center().y)
				var mid: float = 0.0 if f > 0 else PI
				hero.draw_arc(c, r.size.x + 6.0, mid - 0.9, mid + 0.9, 14, Color(BLADE_COLOR, 0.8 * opacity), 3.0)
			else:
				# Arc de faux sur l'allonge du coup, jamais la zone de frappe en rectangle (retour du joueur, 18/12).
				var reach: float = maxf(absf(r.position.x), absf(r.end.x))
				var mid2: float = 0.0 if f > 0 else PI
				hero.draw_arc(Vector2(0, r.get_center().y), reach, mid2 - 0.9, mid2 + 0.9, 14, Color(BLADE_COLOR, 0.8 * opacity), 3.0)


func _has_reprise_fx() -> bool:
	return _fx.any(func(fx: Dictionary) -> bool: return fx.has("reprise_recall") or fx.has("reprise_tornado"))


func _draw_scythe_cut(hero: Hero, center: Vector2, d: float, profile: int, left: float, effects: float) -> void:
	var age: float = 1.0 - clampf(left / (0.24 if profile > 4 else 0.19), 0.0, 1.0)
	var a: float = effects * (1.0 - age)
	if a <= 0.0 or profile < 1 or profile > 6:
		return
	var edge := PackedVector2Array()
	var shade := PackedVector2Array()
	var ridge := PackedVector2Array()
	var size: Vector2 = [Vector2(35, 15), Vector2(38, 22), Vector2(45, 17), Vector2(56, 22),
		Vector2(51, 26), Vector2(62, 16)][profile - 1]
	var tilt: float = [-0.38, 0.58, -0.75, 0.25, 0.58, 0.12][profile - 1]
	var offset_y: float = 5.0 if profile == 6 else -3.0
	for i: int in range(25):
		var u: float = lerpf(0.52 * age, 1.0, i / 24.0)
		var phi: float = lerpf(-1.58, 1.32, u)
		var v := Vector2(cos(phi) * size.x, sin(phi) * size.y).rotated(tilt)
		v.x *= d
		var point := center + v + Vector2(0, offset_y)
		var width: float = pow(sin(PI * (float(i) / 24.0)), 1.25) * (4.0 if profile >= 4 else 2.7)
		var normal := v.normalized()
		edge.append(point)
		shade.append(point - normal * width)
		ridge.append(point - normal * 0.5)
	shade.reverse()
	edge.append_array(shade)
	hero.draw_colored_polygon(edge, Color(0.19, 0.012, 0.045, a * 0.90))
	hero.draw_polyline(ridge, Color(0.93, 0.17, 0.26, a), 1.0, false)
	if profile > 4:
		var low := center + Vector2(d * 10, 10)
		hero.draw_line(low - Vector2(d * 18 * age, 0), low + Vector2(d * 17 * age, 0),
			Color(0.28, 0.06, 0.13, a * 0.8), 2.0, false)


func _draw_reprise_recall(hero: Hero, fx: Dictionary, effects: float) -> void:
	var from: Vector2 = fx["from"]
	var to: Vector2 = fx["to"]
	var t: float = clampf(1.0 - float(fx["t"]) / REPRISE_RETURN_TIME, 0.0, 1.0)
	var pos: Vector2 = hero.to_local(from.lerp(to, t))
	var angle: float = TAU * 4.45 * t
	var tang := Vector2.from_angle(angle)
	var n := tang.orthogonal()
	if effects > 0.0:
		var ribbon := PackedVector2Array()
		for i: int in range(26):
			var old: float = maxf(0.0, t - float(25 - i) * 0.007)
			var p := hero.to_local(from.lerp(to, old))
			var prev_angle := TAU * 4.45 * old
			ribbon.append(p + Vector2.from_angle(prev_angle) * 18.0)
		hero.draw_polyline(ribbon, Color(0.30, 0.016, 0.06, effects * 0.75), 4.0, false)
		hero.draw_polyline(ribbon, Color(0.93, 0.13, 0.27, effects * 0.62), 1.0, false)
		var shade := hero.to_local(from)
		hero.draw_circle(shade + Vector2(0, 15), 6.0 + t * 9.0, Color(0.12, 0.006, 0.028, effects * (1.0 - t) * 0.66))
	# Une seule silhouette : le manche, la lame triangulée et un tranchant long effilé.
	hero.draw_line(pos - tang * 21, pos + tang * 15, Color(0.15, 0.045, 0.07), 3.0, false)
	hero.draw_line(pos - tang * 20, pos + tang * 15, Color(0.72, 0.36, 0.41), 1.0, false)
	var blade := PackedVector2Array()
	var inner := PackedVector2Array()
	for i: int in 15:
		var u: float = i / 14.0
		var p := pos + tang * (15.0 - 20.0 * u * u) + n * (24.0 * u)
		blade.append(p)
		inner.append(p - tang * sin(u * PI) * 5.0)
	var outline := blade.duplicate()
	inner.reverse()
	blade.append_array(inner)
	hero.draw_colored_polygon(blade, Color(0.32, 0.038, 0.09))
	hero.draw_polyline(outline, Color(1.0, 0.48, 0.56), 1.0, false)


func _draw_reprise_tornado(hero: Hero, remaining: float, turn: int, effects: float) -> void:
	var u := clampf(1.0 - remaining / 0.25, 0.0, 1.0)
	var alpha := effects * (1.0 - u)
	if alpha <= 0.0:
		return
	for i: int in range(4):
		var swirl := PackedVector2Array()
		for j: int in range(22):
			var t: float = float(j) / 21.0
			var phi: float = TAU * (t * 0.87 + u + float(i) * 0.20 + float(turn - 1) * 0.22)
			var r: float = lerpf(REPRISE_TORNADO_RADIUS * 0.74, REPRISE_TORNADO_RADIUS * 0.98, u) - 7.0 * i
			swirl.append(Vector2(cos(phi) * r, sin(phi) * (4.0 + i) - 1.0 - float(i) * 9.0 - 5.0 * t))
		# La chambre sombre laisse un vide lisible sur le buste. Les brins de sol
		# et les extérieurs restent nets ; traverser la silhouette ne doit pas l'effacer.
		for j: int in range(1, swirl.size()):
			var mid: Vector2 = swirl[j - 1].lerp(swirl[j], 0.5)
			var body_clear: float = smoothstep(7.0, 20.0, absf(mid.x)) if mid.y < -7.0 else 1.0
			var opacity: float = alpha * lerpf(0.18, 1.0, body_clear)
			hero.draw_line(swirl[j - 1], swirl[j], Color(0.25, 0.012, 0.05, opacity * 0.50), 3.0, false)
			hero.draw_line(swirl[j - 1], swirl[j], Color(0.90, 0.15 + 0.035 * i, 0.27,
				opacity * (0.78 if i == 0 else 0.54)), 1.0, false)
	for j: int in 10:
		var phi: float = float(j) * TAU / 10.0 + u * TAU
		var p := Vector2(cos(phi) * (32.0 + u * 22.0), sin(phi) * 5.0 - 16.0 * u)
		hero.draw_rect(Rect2(p, Vector2(2, 1)), Color(0.99, 0.42, 0.43, alpha * 0.7))


func net_state() -> Dictionary:
	var cp: Array = []
	for c: Dictionary in Servant.live_corpses():
		cp.append(c["pos"])
	var s := {"fx": _fx.duplicate(true), "sg": gauge.snapshot(), "ult": ult_time, "cp": cp}
	if not _voie_cd.is_empty() or pact_time > 0.0 or _anchor.is_finite():
		s["vc"] = _voie_cd.duplicate()  # V3.4b : recharges et effets de voie, pour l'affichage chez l'invité
		s["pt"] = pact_time
		s["an"] = _anchor
	if _net_hero != null and is_instance_valid(_net_hero) and path_id(_net_hero) != &"":
		s["pa"] = path_id(_net_hero)  # voie et stade, pour le dessin chez l'autre joueur
		s["st"] = path_stage(_net_hero)
	return _store_pose(s)


func apply_net_state(state: Dictionary) -> void:
	_restore_pose(state, ATTACK_POSES)
	_fx.assign(state.get("fx", []))
	if state.has("sg"):
		gauge.restore(state["sg"])
	ult_time = float(state.get("ult", 0.0))
	_remote_corpses = state.get("cp", [])
	_remote_path = StringName(str(state.get("pa", "")))
	_remote_stage = clampi(int(state.get("st", 0)), 0, 3)
	var vc: Variant = state.get("vc", {})
	_voie_cd.clear()
	if vc is Dictionary:
		for id: Variant in vc:
			if VOIE_CD.has(StringName(str(id))):
				_voie_cd[StringName(str(id))] = clampf(float(vc[id]), 0.0, 60.0)
	pact_time = clampf(float(state.get("pt", 0.0)), 0.0, PACT_TIME)
	var an: Variant = state.get("an", Vector2.INF)
	_anchor = Vector2.INF
	if an is Vector2:
		_anchor = an


## Préparation du pas du suaire, de 0 à 1 (−1 hors du CTT).
func _shroud_progress(hero: Hero) -> float:
	if not _shroud or hero.act != Hero.Act.CHARGE:
		return -1.0
	return hero.act_time / SHROUD_WINDUP


func art_lift(hero: Hero) -> Vector2:
	var p: float = _shroud_progress(hero)
	if p < SHROUD_RISE or p >= 1.0:
		return Vector2.ZERO
	var lift := Vector2(SHROUD_LIFT.x * hero.facing, SHROUD_LIFT.y)
	if p < SHROUD_FALL:
		return lift  # réapparition directe en l'air
	return lift * (1.0 - (p - SHROUD_FALL) / (1.0 - SHROUD_FALL))


## Opacité de l'ombre laissée au sol (0 = aucune) : silhouette noire du sprite à la place quittée.
func art_shadow(hero: Hero) -> float:
	var p: float = _shroud_progress(hero)
	if p < 0.0 or p >= 1.0:
		return 0.0
	return clampf(p / SHROUD_RISE, 0.0, 1.0) * (0.6 + 0.4 * GameSettings.effects_scale())


## Fumée rouge et noire où elle disparaît et réapparaît : pas du suaire (CTT) et rappel (CCCT).
func vfx_key(hero: Hero) -> StringName:
	if art_lift(hero) != Vector2.ZERO:
		return &"shroud"
	if locked_pose == &"fau_recall_empty":
		return &"recall"
	return &""


func vfx_on_change(hero: Hero, _old: StringName, new: StringName) -> Array:
	var flip: bool = hero.facing < 0
	if new == &"shroud":
		return [[&"fau_poof", hero.global_position, flip]]  # une seule fumée : là où elle disparaît
	if new == &"recall":
		var origin: Vector2 = _recall_from + Vector2(hero.facing * 14.0, 17.0) if _recall_live else hero.global_position
		return [[&"fau_poof", origin, flip], [&"fau_poof", hero.global_position, flip]]
	return []
