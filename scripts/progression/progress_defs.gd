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
	&"faucheuse": [  # V3.4 : 10 compétences par voie, 1 point chacune, dans l'ordre ; actives seulement si leur voie est choisie
		{"id": &"serviteurs_renforces", "label": "Serviteurs renforcés", "cost": 1, "req": &"", "path": &"necromancienne", "rank": 1, "fx": {}, "text": "+20 % PV des serviteurs"},
		{"id": &"fureur_des_morts", "label": "Fureur des morts", "cost": 1, "req": &"serviteurs_renforces", "path": &"necromancienne", "rank": 2, "fx": {}, "text": "+15 % dégâts des serviteurs"},
		{"id": &"recolte_collective", "label": "Récolte collective", "cost": 1, "req": &"fureur_des_morts", "path": &"necromancienne", "rank": 3, "fx": {}, "text": "Ennemi achevé par un serviteur : 75 % des âmes au lieu de 50 %"},
		{"id": &"lien_funeraire", "label": "Lien funéraire", "cost": 1, "req": &"recolte_collective", "path": &"necromancienne", "rank": 4, "fx": {}, "text": "Serviteur tué par un ennemi : +3 âmes"},
		{"id": &"explosion_cadaverique", "label": "Explosion cadavérique", "cost": 1, "req": &"lien_funeraire", "path": &"necromancienne", "rank": 5, "fx": {}, "text": "Serviteur tué : explosion (100 % de l'attaque de base)"},
		{"id": &"resurrection_superieure", "label": "Résurrection supérieure", "cost": 1, "req": &"explosion_cadaverique", "path": &"necromancienne", "rank": 6, "fx": {}, "text": "Élites et mini-chefs relevés : +15 % PV et dégâts"},
		{"id": &"armee_eternelle", "label": "Armée éternelle", "cost": 1, "req": &"resurrection_superieure", "path": &"necromancienne", "rank": 7, "fx": {}, "text": "+1 place de serviteur"},
		{"id": &"prison_des_ames", "label": "Prison des âmes", "cost": 1, "req": &"armee_eternelle", "path": &"necromancienne", "rank": 8, "fx": {}, "text": "Garder l'esprit d'un chef pour le relever (effet à venir)"},
		{"id": &"rituel_funeraire", "label": "Rituel funéraire", "cost": 1, "req": &"prison_des_ames", "path": &"necromancienne", "rank": 9, "fx": {}, "text": "Bouton de voie : soigne les serviteurs de 30 %, +20 % de dégâts pendant 6 s"},
		{"id": &"souveraine_des_morts", "label": "Souveraine des morts", "cost": 1, "req": &"rituel_funeraire", "path": &"necromancienne", "rank": 10, "fx": {}, "text": "Pendant l'Éveil : +25 % dégâts des serviteurs"},
		{"id": &"lame_sanguinaire", "label": "Lame sanguinaire", "cost": 1, "req": &"", "path": &"moissonneuse", "rank": 1, "fx": {}, "text": "Les coups font saigner : 30 % de l'attaque de base en 3 s"},
		{"id": &"tranchant_ecarlate", "label": "Tranchant écarlate", "cost": 1, "req": &"lame_sanguinaire", "path": &"moissonneuse", "rank": 2, "fx": {}, "text": "Tranchant extérieur : +40 % au lieu de +25 %"},
		{"id": &"soif_de_sang", "label": "Soif de sang", "cost": 1, "req": &"tranchant_ecarlate", "path": &"moissonneuse", "rank": 3, "fx": {}, "text": "Une exécution soigne 3 % des PV max"},
		{"id": &"festin_des_ames", "label": "Festin des âmes", "cost": 1, "req": &"soif_de_sang", "path": &"moissonneuse", "rank": 4, "fx": {}, "text": "Une exécution rapporte +5 âmes"},
		{"id": &"guillotine_sanglante", "label": "Guillotine sanglante", "cost": 1, "req": &"festin_des_ames", "path": &"moissonneuse", "rank": 5, "fx": {}, "text": "Attaque lourde : onde de sang devant soi"},
		{"id": &"execution_impitoyable", "label": "Exécution impitoyable", "cost": 1, "req": &"guillotine_sanglante", "path": &"moissonneuse", "rank": 6, "fx": {}, "text": "Exécution possible sous 15 % des PV au lieu de 10 %"},
		{"id": &"contagion_ecarlate", "label": "Contagion écarlate", "cost": 1, "req": &"execution_impitoyable", "path": &"moissonneuse", "rank": 7, "fx": {}, "text": "Un ennemi qui meurt en saignant fait saigner ses voisins"},
		{"id": &"tempete_de_sang", "label": "Tempête de sang", "cost": 1, "req": &"contagion_ecarlate", "path": &"moissonneuse", "rank": 8, "fx": {}, "text": "Bouton de voie : 3 tours de faux autour d'elle (60 % chacun)"},
		{"id": &"pacte_sanguinaire", "label": "Pacte sanguinaire", "cost": 1, "req": &"tempete_de_sang", "path": &"moissonneuse", "rank": 9, "fx": {}, "text": "Haut + bouton de voie : sacrifie 10 % des PV, +35 % de dégâts pendant 8 s"},
		{"id": &"carnage_absolu", "label": "Carnage absolu", "cost": 1, "req": &"pacte_sanguinaire", "path": &"moissonneuse", "rank": 10, "fx": {}, "text": "Exécution pendant l'Éveil : explosion (150 % de l'attaque de base)"},
		{"id": &"corps_spectral", "label": "Corps spectral", "cost": 1, "req": &"", "path": &"revenante", "rank": 1, "fx": {}, "text": "+10 % de vitesse de déplacement"},
		{"id": &"ame_resistante", "label": "Âme résistante", "cost": 1, "req": &"corps_spectral", "path": &"revenante", "rank": 2, "fx": {}, "text": "-25 % d'âmes perdues quand on est touchée"},
		{"id": &"instinct_des_morts", "label": "Instinct des morts", "cost": 1, "req": &"ame_resistante", "path": &"revenante", "rank": 3, "fx": {}, "text": "Esquive parfaite : +4 âmes au lieu de 2"},
		{"id": &"echo_renforce", "label": "Écho renforcé", "cost": 1, "req": &"instinct_des_morts", "path": &"revenante", "rank": 4, "fx": {}, "text": "Les doubles font 55 % des dégâts au lieu de 40 %"},
		{"id": &"pas_de_l_abime", "label": "Pas de l'Abîme", "cost": 1, "req": &"echo_renforce", "path": &"revenante", "rank": 5, "fx": {}, "text": "Pas spectral rechargé en 0,5 s"},
		{"id": &"crochet_fantomatique", "label": "Crochet fantomatique", "cost": 1, "req": &"pas_de_l_abime", "path": &"revenante", "rank": 6, "fx": {}, "text": "Portée du Crochet +35 %"},
		{"id": &"voile_intangible", "label": "Voile intangible", "cost": 1, "req": &"crochet_fantomatique", "path": &"revenante", "rank": 7, "fx": {}, "text": "Défense parfaite : fenêtre +50 ms"},
		{"id": &"permutation_spectrale", "label": "Permutation spectrale", "cost": 1, "req": &"voile_intangible", "path": &"revenante", "rank": 8, "fx": {}, "text": "Bouton de voie : laisse un double ; 2e appui : elle échange sa place avec lui"},
		{"id": &"traversee_des_mondes", "label": "Traversée des mondes", "cost": 1, "req": &"permutation_spectrale", "path": &"revenante", "rank": 9, "fx": {}, "text": "Haut + bouton de voie : traverse les ennemis devant elle (90 %)"},
		{"id": &"omnipresence", "label": "Omniprésence", "cost": 1, "req": &"traversee_des_mondes", "path": &"revenante", "rank": 10, "fx": {}, "text": "Pendant l'Éveil : un double de plus"},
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
	# V3.4 — Faucheuse : un des trois défis suffit à ouvrir la voie [D] ; "challenge" = le premier (affichage court).
	&"necromancienne": {"hero": &"faucheuse", "label": "Nécromancienne", "fx": {}, "color": Color(0.35, 0.95, 0.85),
		"text": "Reine des morts : serviteurs", "challenge": {"stat": &"raises", "goal": 100, "text": "Relever 100 monstres"},
		"challenges": [{"stat": &"raises", "goal": 100, "text": "Relever 100 monstres"},
			{"stat": &"servant_kills", "goal": 200, "text": "200 ennemis achevés par des serviteurs"},
			{"stat": &"chief_with_servant", "goal": 1, "text": "Vaincre un chef ou mini-chef avec un serviteur en vie"}]},
	&"moissonneuse": {"hero": &"faucheuse", "label": "Moissonneuse écarlate", "fx": {}, "color": Color(0.95, 0.2, 0.25),
		"text": "Déesse du carnage : saignement, exécutions", "challenge": {"stat": &"executions", "goal": 100, "text": "Réussir 100 exécutions"},
		"challenges": [{"stat": &"executions", "goal": 100, "text": "Réussir 100 exécutions"},
			{"stat": &"edge_kills", "goal": 200, "text": "200 ennemis achevés au tranchant extérieur"},
			{"stat": &"chief_low_hp", "goal": 1, "text": "Vaincre un chef ou mini-chef sous 20 % de PV"}]},
	&"revenante": {"hero": &"faucheuse", "label": "Revenante", "fx": {}, "color": Color(0.7, 0.4, 1.0),
		"text": "Spectre de l'Abîme : esquives, doubles", "challenge": {"stat": &"perfect_dodges", "goal": 100, "text": "Réussir 100 esquives parfaites"},
		"challenges": [{"stat": &"perfect_dodges", "goal": 100, "text": "Réussir 100 esquives parfaites"},
			{"stat": &"double_kills", "goal": 100, "text": "100 ennemis achevés par des doubles"},
			{"stat": &"chief_flawless", "goal": 1, "text": "Vaincre un chef ou mini-chef sans être touchée"}]},
}

## Stades d'arme : déblocage permanent avec des fragments d'essence ; chaque stade ajoute une propriété.
const WEAPON_STAGES: Array[Dictionary] = [
	{"label": "Originel", "cost": 0, "fx": {}, "text": "L'arme de départ"},
	{"label": "Éveillé", "cost": 20, "fx": {"power": 0.05}, "text": "+5 % dégâts"},
	{"label": "Ascendant", "cost": 50, "fx": {"power": 0.05, "guard_power": 0.3}, "text": "+5 % dégâts, +30 % contre les gardes"},
	{"label": "Légendaire", "cost": 100, "fx": {"power": 0.05, "crit": 0.08}, "text": "+5 % dégâts, coups critiques"},
]
## Les bonus de Murmure sont des valeurs totales par rang, appliquées par le kit de la Faucheuse.
const MURMURE_STAGES: Array[Dictionary] = [
	{"label": "I · Originelle", "cost": 0, "damage": 0.0, "reach": 0.0, "text": "+0 % dégâts · +0 % portée"},
	{"label": "II · Éveillée", "cost": 20, "damage": 0.10, "reach": 0.05, "text": "+10 % dégâts · +5 % portée"},
	{"label": "III · Ascendante", "cost": 50, "damage": 0.20, "reach": 0.10, "text": "+20 % dégâts · +10 % portée"},
	{"label": "IV · Légendaire", "cost": 100, "damage": 0.35, "reach": 0.15, "text": "+35 % dégâts · +15 % portée"},
]
const WEAPON_NAMES: Dictionary = {&"sabreur": "Katana", &"mage": "Grimoire", &"faucheuse": "Murmure"}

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
	&"murmure_affutee": {"hero": &"faucheuse", "label": "Murmure affûtée", "fx": {"power": 0.15}, "text": "+15 % dégâts"},
	&"murmure_alerte": {"hero": &"faucheuse", "label": "Murmure alerte", "fx": {"attack_speed": 0.20}, "text": "Verrou de la Moisson réduit de 10 %"},
	&"murmure_insistante": {"hero": &"faucheuse", "label": "Murmure insistante", "fx": {"cooldowns": -0.10}, "text": "-10 % recharges des techniques"},
	&"pas_feutre": {"hero": &"faucheuse", "label": "Pas feutré", "fx": {"dodge_reach": 0.20}, "text": "+20 % distance de roulade"},
	&"voile_rapide": {"hero": &"faucheuse", "label": "Voile rapide", "fx": {"guard_cd": -0.15}, "text": "-15 % recharge du Voile"},
	&"murmure_givree": {"hero": &"faucheuse", "label": "Murmure givrée", "fx": {"frost_chance": 0.25}, "text": "25 % des coups ralentissent la cible"},
}
const UPGRADES_PER_RUN: int = 6
const UPGRADE_ORDER: Array[StringName] = [&"lame_aceree", &"vampirique", &"fulgurante", &"fantome", &"sanglante", &"destructrice",
	&"pages_ardentes", &"pages_glaciales", &"pages_accelerees", &"pages_neant", &"pages_explosives", &"pages_protectrices",
	&"murmure_affutee", &"murmure_alerte", &"murmure_insistante", &"pas_feutre", &"voile_rapide", &"murmure_givree"]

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


static func weapon_stages(hero: StringName) -> Array[Dictionary]:
	return MURMURE_STAGES if hero == &"faucheuse" else WEAPON_STAGES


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


## Voie active du héros, si elle est bien une voie de SA classe ; sinon &"" (aucune voie).
static func active_path_of(hero: Hero) -> StringName:
	var path := StringName(str(hero.progress_summary.get("path", "")))
	if hero.data == null or not PATHS.has(path) or PATHS[path].get("hero", &"") != hero.data.hero_id:
		return &""
	return path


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


## V3.4 — défis d'une voie (liste ; un seul pour les voies du Sabreur et du Mage).
static func challenges_of(path: StringName) -> Array:
	var d: Dictionary = PATHS.get(path, {})
	return d.get("challenges", [d["challenge"]] if d.has("challenge") else [])


## V3.4 — stades visuels d'après le nombre de compétences de la voie active : 0 Initiation, 3 Disciple, 6 Maîtrise, 10 Apogée.
const STAGE_STEPS: Array[int] = [0, 3, 6, 10]
const STAGE_NAMES: Array[String] = ["Initiation", "Disciple", "Maîtrise", "Apogée"]


static func stage_for(count: int) -> int:
	var st: int = 0
	for i: int in STAGE_STEPS.size():
		if count >= STAGE_STEPS[i]:
			st = i
	return st


## Compétences de la voie active parmi les talents (Faucheuse) ; les talents des autres héros n'ont pas de voie.
static func active_skills(hero: StringName, summary: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	var path := StringName(str(summary.get("path", "")))
	if path == &"":
		return out
	for id: Variant in summary.get("nodes", []):
		var n := node(hero, StringName(str(id)))
		if not n.is_empty() and n.get("path", &"") == path:
			out.append(n["id"])
	return out
