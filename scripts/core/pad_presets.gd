class_name PadPresets
extends RefCounted
## Préréglages de manette du cahier V2 (§7). « zone » = technique puissante, « tech » = technique rapide.
## Ultime : un bouton à lui (clic du stick droit) plutôt que LB+RB. Une combinaison déclencherait aussi la défense et
## l'esquive, ou les retarderait. « classique » = commandes V1, plus LT défense, RT lourde, L3 rapide, R3 ultime.

const ORDER: Array[StringName] = [&"classique", &"equilibree", &"action", &"souls"]
const LABELS: Dictionary = {
	&"classique": "Classique", &"equilibree": "Équilibrée", &"action": "Action", &"souls": "Souls", &"perso": "Personnalisée",
}
const MAPS: Dictionary = {
	&"equilibree": {
		&"jump": JOY_BUTTON_A, &"attack": JOY_BUTTON_X, &"interact": JOY_BUTTON_B,
		&"dodge": JOY_BUTTON_RIGHT_SHOULDER, &"zone": InputRemap.PAD_LT,
		&"heavy": JOY_BUTTON_Y, &"guard": JOY_BUTTON_LEFT_SHOULDER, &"tech": InputRemap.PAD_RT, &"ultimate": JOY_BUTTON_RIGHT_STICK,
	},
	&"action": {
		&"jump": JOY_BUTTON_A, &"attack": JOY_BUTTON_X, &"interact": JOY_BUTTON_RIGHT_SHOULDER,
		&"dodge": JOY_BUTTON_B, &"zone": InputRemap.PAD_LT,
		&"heavy": JOY_BUTTON_Y, &"guard": JOY_BUTTON_LEFT_SHOULDER, &"tech": InputRemap.PAD_RT, &"ultimate": JOY_BUTTON_RIGHT_STICK,
	},
	&"souls": {
		&"jump": JOY_BUTTON_A, &"attack": JOY_BUTTON_RIGHT_SHOULDER, &"interact": JOY_BUTTON_B,
		&"dodge": InputRemap.PAD_LT, &"zone": JOY_BUTTON_Y,
		&"heavy": InputRemap.PAD_RT, &"guard": JOY_BUTTON_LEFT_SHOULDER, &"tech": JOY_BUTTON_X, &"ultimate": JOY_BUTTON_RIGHT_STICK,
	},
}
