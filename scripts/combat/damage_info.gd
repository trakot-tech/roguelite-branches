class_name DamageInfo
extends RefCounted
## Description sérialisable d'un coup (pas de référence d'objet requise pour le résultat).

var amount: int = 0
var ability_id: StringName = &""
var knockback: Vector2 = Vector2.ZERO
## Élément du coup. Table d'éléments [O] : vide tant qu'elle n'est pas validée.
var element: StringName = &""
## Joueur à l'origine du coup (1 = hôte, 2 = invité ; 0 = ennemi/environnement).
## Fondation pour l'attribution des dégâts et les futures synergies coop (marques, combos).
var source_slot: int = 0
## Coup SECONDAIRE produit par un effet (relique, réaction, synergie) : il ne redéclenche aucun
## effet (garde-fou contre les chaînes infinies, profondeur 1) [P].
var derived: bool = false
## Étiquette libre lue par les effets (ex. &"finisher" : coup final du combo du Sabreur).
var tag: StringName = &""
## Action d'origine d'un coup secondaire (ex. &"mage_bolt" pour un éclat, &"sabreur_slash" pour
## un écho) : attribution fiable à l'auteur (source_slot) ET à son action.
var origin: StringName = &""
## V3.4 : coup porté par le tranchant extérieur de la faux (défi de la Moissonneuse).
var edge: bool = false
## Autorisation pour une source hostile admissible. Les anciens coups gardent leur règle.
var parryable: bool = true
## Contact précis pour le retour d'impact (Juice) : finitions et accents des combos (vide : valeur de ability_id).
var juice: StringName = &""


static func make(p_amount: int, p_ability_id: StringName, p_knockback: Vector2 = Vector2.ZERO, p_element: StringName = &"") -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = p_amount
	info.ability_id = p_ability_id
	info.knockback = p_knockback
	info.element = p_element
	return info


## Même chose, attribué à un joueur.
static func from_player(slot: int, p_amount: int, p_ability_id: StringName, p_knockback: Vector2 = Vector2.ZERO) -> DamageInfo:
	var info := make(p_amount, p_ability_id, p_knockback)
	info.source_slot = slot
	return info


## Éligibilité à la jauge, indépendante des règles de déclenchement des effets de combat.
func charges_ultimate() -> bool:
	if source_slot <= 0 or derived or tag == &"double" or tag == &"servant":
		return false
	match ability_id:
		&"sabreur_ultimate", &"mage_star", &"faucheuse_devoreur", &"mage_deflect", &"esquive_offensive":
			return false
		&"sabreur_precision", &"mage_beam", &"faucheuse_sweep":
			return false
	return true


## Copie fidèle (tous les drapeaux : auteur, action d'origine, coup secondaire, étiquette).
func copy() -> DamageInfo:
	var c := DamageInfo.new()
	c.amount = amount
	c.ability_id = ability_id
	c.knockback = knockback
	c.element = element
	c.source_slot = source_slot
	c.derived = derived
	c.tag = tag
	c.origin = origin
	c.edge = edge
	c.parryable = parryable
	c.juice = juice
	return c
