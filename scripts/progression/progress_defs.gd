class_name ProgressDefs
extends RefCounted
## V2.5 — catalogue de la progression permanente : niveaux, arbres de talents, voies (spécialisations), défis,
## stades d'arme, améliorations temporaires d'expédition. Données seulement ; les effets passent tous par
## HeroStats (un petit jeu de modificateurs). Principe du cahier : options horizontales d'abord, puissance
## permanente plafonnée (au plus +20 % de dégâts cumulés hors expédition). Valeurs [T].

## XP totale requise pour chaque niveau (niveau 1 = 0). Niveau maximal 10.
const LEVEL_XP: Array[int] = [0, 100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200]
const MAX_LEVEL: int = 10

## Effets : clés de HeroStats ; valeurs ADDITIONNÉES (multiplicateurs exprimés en écart : 0.1 = +10 %).
## Arbre : racine puis trois branches de trois nœuds ; un nœud exige le précédent de sa branche.
const TREES: Dictionary = {
	&"sabreur": [
		{"id": &"maitrise_katana", "label": "Maîtrise du katana", "cost": 1, "req": &"", "fx": {"power": 0.05}, "text": "+5 % dégâts"},
		{"id": &"combo_plus", "label": "Combo+", "cost": 1, "req": &"maitrise_katana", "fx": {"attack_speed": 0.1}, "text": "Coups et recharge de l'attaque 10 % plus rapides"},
		{"id": &"saignement", "label": "Saignement", "cost": 2, "req": &"combo_plus", "fx": {"bleed_chance": 0.25}, "text": "25 % des coups font saigner"},
		{"id": &"frenesie", "label": "Frénésie", "cost": 3, "req": &"saignement", "fx": {"kill_heal": 0.03, "attack_speed": 0.1}, "text": "Chaque victoire rend 3 % des PV ; +10 % vitesse"},
		{"id": &"parade_plus", "label": "Parade+", "cost": 1, "req": &"maitrise_katana", "fx": {"parry_window": 0.5}, "text": "Fenêtre de parade parfaite +50 %"},
		{"id": &"riposte_plus", "label": "Riposte", "cost": 2, "req": &"parade_plus", "fx": {"riposte_power": 0.5}, "text": "Riposte +50 % de dégâts"},
		{"id": &"contre_absolu", "label": "Contre absolu", "cost": 3, "req": &"riposte_plus", "fx": {"guard_cd": -0.3}, "text": "Défense revenue 30 % plus vite"},
		{"id": &"dash_plus", "label": "Dash+", "cost": 1, "req": &"maitrise_katana", "fx": {"dodge_reach": 0.25}, "text": "Esquive 25 % plus longue"},
		{"id": &"lame_fantome", "label": "Lame fantôme", "cost": 2, "req": &"dash_plus", "fx": {"dodge_strike": 1.0}, "text": "L'esquive blesse les ennemis traversés"},
		{"id": &"double_dash", "label": "Double dash", "cost": 3, "req": &"lame_fantome", "fx": {"dodge_charges": 1.0}, "text": "Deux esquives d'affilée"},
	],
	&"mage": [
		{"id": &"maitrise_grimoire", "label": "Maîtrise du grimoire", "cost": 1, "req": &"", "fx": {"power": 0.05}, "text": "+5 % dégâts"},
		{"id": &"trait_percant", "label": "Trait perçant", "cost": 1, "req": &"maitrise_grimoire", "fx": {"pierce": 1.0}, "text": "Les tirs traversent un ennemi"},
		{"id": &"cadence", "label": "Cadence", "cost": 2, "req": &"trait_percant", "fx": {"attack_speed": 0.15}, "text": "Tir 15 % plus rapide"},
		{"id": &"surcharge", "label": "Surcharge", "cost": 3, "req": &"cadence", "fx": {"kill_blast": 1.0}, "text": "Un ennemi vaincu explose"},
		{"id": &"bouclier_plus", "label": "Bouclier+", "cost": 1, "req": &"maitrise_grimoire", "fx": {"shield_time": 0.25}, "text": "Bouclier tenu 25 % plus longtemps"},
		{"id": &"renvoi", "label": "Renvoi", "cost": 2, "req": &"bouclier_plus", "fx": {"riposte_power": 0.5}, "text": "Tirs renvoyés et ripostes +50 %"},
		{"id": &"egide", "label": "Égide", "cost": 3, "req": &"renvoi", "fx": {"guard_cd": -0.3}, "text": "Bouclier revenu 30 % plus vite"},
		{"id": &"blink_plus", "label": "Téléportation+", "cost": 1, "req": &"maitrise_grimoire", "fx": {"dodge_reach": 0.25}, "text": "Téléportation 25 % plus longue"},
		{"id": &"sillage", "label": "Sillage", "cost": 2, "req": &"blink_plus", "fx": {"dodge_strike": 1.0}, "text": "La téléportation blesse les ennemis traversés"},
		{"id": &"double_blink", "label": "Double téléportation", "cost": 3, "req": &"sillage", "fx": {"dodge_charges": 1.0}, "text": "Deux téléportations d'affilée"},
	],
}

## Voies : une seule active par expédition, choisie au refuge ; débloquée par son défi (cumulé, jamais perdu).
const PATHS: Dictionary = {
	&"berserker": {"hero": &"sabreur", "label": "Berserker", "fx": {"bleed_chance": 0.2, "kill_heal": 0.04, "attack_speed": 0.1},
		"text": "Saignement, vitesse, vol de vie", "challenge": {"stat": &"kills", "goal": 60, "text": "Vaincre 60 ennemis avec le Sabreur"}},
	&"duelliste": {"hero": &"sabreur", "label": "Duelliste", "fx": {"parry_window": 0.4, "riposte_power": 0.4, "crit": 0.1},
		"text": "Parade, riposte, coups critiques", "challenge": {"stat": &"perfect_guards", "goal": 15, "text": "Réussir 15 parades parfaites"}},
	&"ombre": {"hero": &"sabreur", "label": "Ombre", "fx": {"dodge_reach": 0.2, "dodge_strike": 1.0, "back_power": 0.3},
		"text": "Esquive offensive, coups dans le dos", "challenge": {"stat": &"dodges", "goal": 40, "text": "Esquiver 40 attaques"}},
	&"pyromancien": {"hero": &"mage", "label": "Pyromancien", "fx": {"burn_chance": 0.3, "kill_blast": 1.0},
		"text": "Brûlure, explosions", "challenge": {"stat": &"kills", "goal": 60, "text": "Vaincre 60 ennemis avec le Mage"}},
	&"cryomancien": {"hero": &"mage", "label": "Cryomancien", "fx": {"frost_chance": 0.3, "shield_time": 0.25},
		"text": "Gel, contrôle", "challenge": {"stat": &"perfect_guards", "goal": 15, "text": "Réussir 15 boucliers parfaits"}},
	&"arcaniste": {"hero": &"mage", "label": "Arcaniste", "fx": {"cooldowns": -0.15, "pierce": 1.0},
		"text": "Projectiles, recharges", "challenge": {"stat": &"ultimates", "goal": 12, "text": "Lancer 12 ultimes"}},
}

## Stades d'arme : déblocage permanent avec des fragments d'essence ; chaque stade ajoute une propriété.
const WEAPON_STAGES: Array[Dictionary] = [
	{"label": "Originel", "cost": 0, "fx": {}, "text": "L'arme de départ"},
	{"label": "Éveillé", "cost": 20, "fx": {"power": 0.05}, "text": "+5 % dégâts"},
	{"label": "Ascendant", "cost": 50, "fx": {"power": 0.05, "guard_power": 0.3}, "text": "+5 % dégâts, +30 % contre les gardes"},
	{"label": "Légendaire", "cost": 100, "fx": {"power": 0.05, "crit": 0.08}, "text": "+5 % dégâts, coups critiques"},
]
const WEAPON_NAMES: Dictionary = {&"sabreur": "Katana", &"mage": "Grimoire"}

## Améliorations temporaires (une expédition) : trois offres après chaque secteur de route vaincu.
const UPGRADES: Dictionary = {
	&"lame_aceree": {"hero": &"sabreur", "label": "Lame acérée", "fx": {"power": 0.15}, "text": "+15 % dégâts"},
	&"vampirique": {"hero": &"sabreur", "label": "Vampirique", "fx": {"kill_heal": 0.01}, "text": "1 % des PV par victoire"},
	&"fulgurante": {"hero": &"sabreur", "label": "Fulgurante", "fx": {"attack_speed": 0.15}, "text": "+15 % vitesse d'attaque"},
	&"fantome": {"hero": &"sabreur", "label": "Fantôme", "fx": {"dodge_strike": 1.0}, "text": "Esquive offensive"},
	&"sanglante": {"hero": &"sabreur", "label": "Sanglante", "fx": {"bleed_chance": 0.3}, "text": "Saignement"},
	&"destructrice": {"hero": &"sabreur", "label": "Destructrice", "fx": {"guard_power": 0.3}, "text": "+30 % contre les gardes"},
	&"pages_ardentes": {"hero": &"mage", "label": "Pages ardentes", "fx": {"burn_chance": 0.3}, "text": "Brûlure"},
	&"pages_glaciales": {"hero": &"mage", "label": "Pages glaciales", "fx": {"frost_chance": 0.3}, "text": "Ralentissement"},
	&"pages_accelerees": {"hero": &"mage", "label": "Pages accélérées", "fx": {"cooldowns": -0.15}, "text": "-15 % recharges"},
	&"pages_neant": {"hero": &"mage", "label": "Pages du néant", "fx": {"pierce": 1.0}, "text": "Traverse un ennemi de plus"},
	&"pages_explosives": {"hero": &"mage", "label": "Pages explosives", "fx": {"kill_blast": 1.0}, "text": "Explosion à la victoire"},
	&"pages_protectrices": {"hero": &"mage", "label": "Pages protectrices", "fx": {"shield_time": 0.25}, "text": "+25 % durée du bouclier"},
}
const UPGRADES_PER_RUN: int = 6
const UPGRADE_ORDER: Array[StringName] = [&"lame_aceree", &"vampirique", &"fulgurante", &"fantome", &"sanglante", &"destructrice",
	&"pages_ardentes", &"pages_glaciales", &"pages_accelerees", &"pages_neant", &"pages_explosives", &"pages_protectrices"]

## Récompenses par victoire (XP, or, essence) selon le poids de menace de la créature (fantassin = 1).
const XP_PER_THREAT: int = 10
const GOLD_PER_THREAT: int = 3
## Essence : rare, surtout sur les élites et les chefs.
const ESSENCE_ELITE: int = 3
const ESSENCE_CHIEF: int = 10
## Rareté conditionnelle d'un butin (cahier) : commun, inhabituel, rare, épique, légendaire.
const RARITY: Array[float] = [0.55, 0.25, 0.13, 0.06, 0.01]
## Au retour : l'or est gardé après une expédition réussie ; la moitié est perdue si l'équipe tombe.
const GOLD_KEPT_ON_WIPE: float = 0.5


static func level_for(xp: int) -> int:
	var lv: int = 1
	for i: int in LEVEL_XP.size():
		if xp >= LEVEL_XP[i]:
			lv = i + 1
	return mini(lv, MAX_LEVEL)


static func points_for(level: int) -> int:
	return clampi(level, 1, MAX_LEVEL)


static func node(hero: StringName, id: StringName) -> Dictionary:
	for n: Dictionary in TREES.get(hero, []):
		if n["id"] == id:
			return n
	return {}


static func paths_of(hero: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in PATHS:
		if PATHS[k]["hero"] == hero:
			out.append(k)
	return out


static func upgrades_of(hero: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in UPGRADE_ORDER:
		if UPGRADES[k]["hero"] == hero:
			out.append(k)
	return out
