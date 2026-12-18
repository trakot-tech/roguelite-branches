class_name HeroKit
extends RefCounted
## Kit d'attaques propre à un héros. Le contrôleur Hero gère déplacement, verrous et recharges.


## Pose réservée à l'affichage du verrou courant.
var locked_pose: StringName = &""
var _locked_pose_facing: int = 0


func set_locked_pose(pose: StringName, facing: int = 0) -> void:
	locked_pose = pose
	_locked_pose_facing = facing if pose != &"" else 0


func locked_pose_facing(fallback: int) -> int:
	return fallback if _locked_pose_facing == 0 else _locked_pose_facing


func _store_pose(state: Dictionary) -> Dictionary:
	if locked_pose != &"":
		state["attack_pose"] = locked_pose
		if _locked_pose_facing != 0:
			state["attack_pose_facing"] = _locked_pose_facing
	return state


func _restore_pose(state: Dictionary, allowed: Array[StringName]) -> void:
	var pose: Variant = state.get("attack_pose")
	var facing: Variant = state.get("attack_pose_facing")
	var pose_facing: int = clampi(facing, -1, 1) if facing is int else 0
	set_locked_pose(pose if pose is StringName and allowed.has(pose) else &"", pose_facing)


static func create(kind: HeroData.Kind) -> HeroKit:
	match kind:
		HeroData.Kind.MAGE:
			return MageKit.new()
		HeroData.Kind.FAUCHEUSE:
			return FaucheuseKit.new()
		_:
			return SabreurKit.new()


## Attaque de base, gratuite. Retourne true si elle a été déclenchée.
func primary(_hero: Hero) -> bool:
	return false


## Attaque de zone ; la recharge est démarrée par Hero si true.
func zone(_hero: Hero) -> bool:
	return false


## Attaque lourde (V2.2) : au sol ou en l'air. Retourne true si elle a commencé.
func heavy(_hero: Hero) -> bool:
	return false


## Défense (V2.2 Sabreur, V2.3 Mage). Retourne true si elle a commencé ; la recharge est démarrée par Hero.
func guard(_hero: Hero) -> bool:
	return false


## Technique rapide et ultime (V2.2 Sabreur, V2.3 Mage) ; recharges démarrées par Hero.
func tech(_hero: Hero) -> bool:
	return false


## V3.4b — bouton de voie (high : haut + voie) : seule la Faucheuse s'en sert. Retourne true si une compétence est partie.
func voie(_hero: Hero, _high: bool = false) -> bool:
	return false


func default_ultimate_id() -> StringName:
	return &""


func supports_ultimate(id: StringName) -> bool:
	return id != &"" and id == default_ultimate_id()


func launch_ultimate(hero: Hero, id: StringName) -> bool:
	return supports_ultimate(id) and ultimate(hero)


func ultimate(_hero: Hero) -> bool:
	return false


## Défense de tous les côtés (bouclier du Mage) ou de face seulement (parade du Sabreur).
func guards_all_sides() -> bool:
	return false


## Projectile ennemi arrêté par une défense parfaite (hôte et solo), juste avant sa disparition.
func deflect(_hero: Hero, _shot: EnemyProjectile) -> void:
	pass


## Éclat d'une parade réussie (visuel).
func parry_fx(_perfect: bool) -> void:
	pass


## Suite d'une action tenue (Hero.act). Aussi appelée en prédiction et en rejeu : aucun dégât dans ces cas.
func tick_act(hero: Hero, _delta: float) -> void:
	hero.cancel_act()


func dodge_direction(hero: Hero) -> Vector2:
	var x: float = hero.intent.move
	return Vector2(signf(x) if absf(x) > 0.2 else float(hero.facing), 0.0)


## Le second stick oriente les attaques.
func uses_aim() -> bool:
	return false


## Tir maintenu autorisé (bouton gardé enfoncé).
func allows_hold_fire() -> bool:
	return false


## Liaisons d'attaque simulées aussi pendant la prédiction et le rejeu.
func clear_links(_hero: Hero = null) -> void:
	pass


func open_dash_exit() -> void:
	pass


func tick_links(_hero: Hero, _delta: float) -> void:
	pass


func link_state() -> Dictionary:
	return {}


func restore_links(_state: Dictionary) -> void:
	pass


func tick(_hero: Hero, _delta: float) -> void:
	pass


## Dessin placeholder dans l'espace local du héros.
func draw(_hero: Hero) -> void:
	pass


## Décalage purement visuel du sprite du héros (ni corps physique ni zone de contact). Voir FaucheuseKit (CTT).
func art_lift(_hero: Hero) -> Vector2:
	return Vector2.ZERO


## Opacité d'une ombre du sprite laissée à la place du corps (0 = aucune), avec art_lift.
func art_shadow(_hero: Hero) -> float:
	return 0.0


## État visuel transmis à l'invité (effets, zones en attente). Pas de logique côté invité.
func net_state() -> Dictionary:
	return {}


func apply_net_state(_state: Dictionary) -> void:
	pass


## V3 — exécution (bouton d'interaction, Faucheuse) : vrai si une cible peut être achevée maintenant.
func can_execute(_hero: Hero) -> bool:
	return false


func execute(_hero: Hero) -> bool:
	return false


## V3.2 — jauge d'âmes (Faucheuse). Les autres héros n'en ont pas : null.
func soul_gauge() -> SoulGauge:
	return null


## Hôte : ce héros a achevé `enemy` (une seule attribution par élimination).
func on_kill(_hero: Hero, _enemy: Enemy) -> void:
	pass


## Hôte : ce héros vient de perdre `amount` PV.
func on_hurt(_hero: Hero, _amount: int) -> void:
	pass


## Hôte : un coup de ce héros vient d'être accepté par `enemy` (après garde, invulnérabilité…).
func on_hit_landed(_hero: Hero, _enemy: Enemy, _info: DamageInfo) -> void:
	pass


## Changement de secteur : les effets en attente (doubles spectraux) ne suivent pas le héros.
func clear_pending() -> void:
	pass


## Récompense d'une esquive parfaite confirmée par l'hôte (âmes réservées à l'expédition).
func on_perfect_dodge(_hero: Hero) -> void:
	pass


## Nouvelle expédition (retour au Refuge).
func reset_run(_hero: Hero) -> void:
	pass


## Multiplicateur de déplacement (bonus d'état de la Faucheuse).
func move_mult(_hero: Hero) -> float:
	return 1.0


## V3.4 — secondes ajoutées à la fenêtre de défense parfaite (Voile intangible).
func perfect_guard_bonus(_hero: Hero) -> float:
	return 0.0


## V3.4 — recharge d'esquive (Pas de l'Abîme la raccourcit).
func dodge_cooldown(_hero: Hero, base: float) -> float:
	return base


## Planches d'effets (VfxCatalog) dessinées sous le héros selon son état, à chaque image :
## [[id, position locale, temps dans l'effet, miroir, en boucle]]. Lu chez l'hôte comme chez l'invité.
func art_vfx(_hero: Hero) -> Array:
	return []


## Clé d'état visuel ; quand elle change, HeroArt pose les effets ponctuels rendus par vfx_on_change.
func vfx_key(_hero: Hero) -> StringName:
	return &""


## Effets ponctuels au changement d'état visuel : [[id, position globale, miroir]].
func vfx_on_change(_hero: Hero, _old: StringName, _new: StringName) -> Array:
	return []
