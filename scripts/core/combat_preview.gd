class_name CombatPreview
extends RefCounted

## Version navigateur d'essai (demande du joueur, 12/12) : allume les combos P04 et le Game Feel V2
## seulement dans le jeu Web, qui se joue seul. Le jeu sur PC, le jeu à 2 et les tests ne changent pas.
## Restent coupés : la préparation du coup léger (pilot_windup) et tous les essais d'Organica.


## 21/12 (remontée du joueur via GPT de Bobby) : les combos validés (CCCC, CTT, CCCT, chorégraphies de reprise) sont
## ceux du jeu par défaut, interrupteurs P04 coupés. Les allumer dans le navigateur remplaçait ces chorégraphies par
## l'ancien essai P04 : le navigateur joue maintenant exactement les combos du PC. Seule la pression des bêtes reste.
static func apply(is_web: bool = OS.has_feature("web")) -> bool:
	if not is_web:
		return false
	set_enabled(false)
	EnemyTactics.pressure_pilot = true
	return true


static func set_enabled(on: bool) -> void:
	# Combos CCCC / CTT et finisseur F4 des 3 héros.
	SabreurKit.pilot_p04 = on
	SabreurKit.pilot_b04 = on
	MageKit.pilot_p04 = on
	MageKit.pilot_b04 = on
	FaucheuseKit.pilot_p04 = on
	FaucheuseKit.pilot_b04 = on
	# Game Feel V2 : lourde gardée (M02), petit pas du Sabreur (M03) et de la Faucheuse (M05).
	SabreurKit.pilot_m02 = on
	SabreurKit.pilot_m03 = on
	FaucheuseKit.pilot_m05 = on
	# B05 / M06 : rat géant, loup et sanglier prennent leur tour et se placent en tenaille au lieu d'attendre.
	EnemyTactics.pressure_pilot = on
