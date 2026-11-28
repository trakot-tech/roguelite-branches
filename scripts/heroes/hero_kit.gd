class_name HeroKit
extends RefCounted
## Kit d'attaques propre à un héros. Le contrôleur Hero gère déplacement, verrous et recharges.


static func create(kind: HeroData.Kind) -> HeroKit:
	match kind:
		HeroData.Kind.MAGE:
			return MageKit.new()
		_:
			return SabreurKit.new()


## Attaque de base, gratuite. Retourne true si elle a été déclenchée.
func primary(_hero: Hero) -> bool:
	return false


## Attaque de zone ; la recharge est démarrée par Hero si true.
func zone(_hero: Hero) -> bool:
	return false


func dodge_direction(hero: Hero) -> Vector2:
	var x: float = hero.intent.move
	return Vector2(signf(x) if absf(x) > 0.2 else float(hero.facing), 0.0)


## Tir maintenu autorisé (bouton gardé enfoncé).
func allows_hold_fire() -> bool:
	return false


func tick(_hero: Hero, _delta: float) -> void:
	pass


## Dessin placeholder dans l'espace local du héros.
func draw(_hero: Hero) -> void:
	pass


## État visuel transmis à l'invité (effets, zones en attente). Pas de logique côté invité.
func net_state() -> Dictionary:
	return {}


func apply_net_state(_state: Dictionary) -> void:
	pass
