class_name RelicDefs
extends RefCounted
## Catalogue PROVISOIRE des reliques (J5-b). Données seulement ; les effets sont dans RelicEffects.
## hero : &"" = universelle, sinon réservée à ce héros (seules les reliques utilisables sont tirées).
## Noms et valeurs [P]/[T]. Aucune n'est un simple « +X % dégâts ».

const SLOTS: int = 5  # [T] cahier : cinq emplacements, à éprouver en jeu (3/4/5)

const ALL: Dictionary = {
	&"echo_frappe": {"name": "Écho de frappe", "short": "Écho", "hero": &"",
		"desc": "Toutes les 4 touches (6 pour le trait du Mage), une petite onde frappe la cible un instant plus tard."},
	&"fer_leste": {"name": "Fer lesté", "short": "Fer", "hero": &"",
		"desc": "La zone gagne +1 de force d'impact (brise davantage de blocs) et étourdit brièvement les ennemis ordinaires."},
	&"braise_captive": {"name": "Braise captive", "short": "Braise", "hero": &"",
		"desc": "Les coups enflamment la cible (brûlure). Sans effet sur les créatures du feu."},
	&"sang_froid": {"name": "Sang-froid", "short": "Sang-fr.", "hero": &"",
		"desc": "Sous 30 % de PV, la zone se recharge moitié plus vite."},
	&"pas_de_vent": {"name": "Pas de vent", "short": "Vent", "hero": &"",
		"desc": "L'esquive dissipe les projectiles ennemis tout proches."},
	&"lame_remanente": {"name": "Lame rémanente", "short": "Lame rém.", "hero": &"sabreur",
		"desc": "Le coup final du combo laisse une coupe différée au même endroit."},
	&"grimoire_reactions": {"name": "Grimoire des réactions", "short": "Grimoire", "hero": &"mage",
		"desc": "Un trait sur une cible en état élémentaire déclenche une réaction locale (consomme l'état)."},
	&"sceau_cooperation": {"name": "Sceau de coopération", "short": "Sceau", "hero": &"",
		"desc": "Renforce les synergies entre héros ; seul, permet d'en déclencher une version atténuée."},
	# Reliques régionales proposées [P].
	&"sel_des_cretes": {"name": "Sel des Crêtes", "short": "Sel", "hero": &"sabreur",
		"desc": "Le coup final du combo ralentit brièvement les ennemis ordinaires par le givre."},
	&"lentille_du_puits": {"name": "Lentille du Puits", "short": "Lentille", "hero": &"mage",
		"desc": "La zone standard se forme 16 px plus loin dans la direction du Mage."},
}

## Ordre stable (identifiants compacts pour le réseau). Ajouter uniquement à la fin.
const ORDER: Array[StringName] = [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid",
	&"pas_de_vent", &"lame_remanente", &"grimoire_reactions", &"sceau_cooperation",
	&"sel_des_cretes", &"lentille_du_puits"]


static func usable_by(id: StringName, hero_id: StringName) -> bool:
	var h: StringName = ALL[id]["hero"]
	return h == &"" or h == hero_id


static func display_name(id: StringName) -> String:
	return ALL.get(id, {}).get("name", String(id))


static func short_name(id: StringName) -> String:
	return ALL.get(id, {}).get("short", String(id))


static func description(id: StringName) -> String:
	return ALL.get(id, {}).get("desc", "")
