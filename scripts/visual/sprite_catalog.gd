class_name SpriteCatalog
extends RefCounted
## Base générée par tools/gen_sprites.py. Planches live des héros maintenues par tools/gen_heros_v*.py.
## Planches pixel art V1 : cadre (taille), pivot (pieds, en pixels dans le cadre), animations.

const SHEETS: Dictionary = {
	&"sabreur": {
		"tex": "res://art/heroes/sabreur/sabreur_sheet.png", "mask": "res://art/heroes/sabreur/sabreur_sheet_mask.png",
		"frame": Vector2i(96, 64), "pivot": Vector2i(48, 56),
		"anims": {
			&"idle": {"row": 0, "frames": 4, "fps": 5.0, "loop": true},
			&"run": {"row": 1, "frames": 6, "fps": 14.0, "loop": true},
			&"jump": {"row": 2, "frames": 1, "fps": 1.0, "loop": false},
			&"fall": {"row": 3, "frames": 1, "fps": 1.0, "loop": true},
			&"attack_1": {"row": 4, "frames": 3, "fps": 15.0, "loop": false},
			&"attack_2": {"row": 5, "frames": 3, "fps": 15.0, "loop": false},
			&"attack_3": {"row": 6, "frames": 4, "fps": 13.4, "loop": false},
			&"air_attack": {"row": 7, "frames": 3, "fps": 13.7, "loop": false},
			&"zone_wave": {"row": 8, "frames": 2, "fps": 7.2, "loop": false},
			&"zone_upcut": {"row": 9, "frames": 2, "fps": 7.2, "loop": false},
			&"dodge": {"row": 10, "frames": 2, "fps": 11.2, "loop": false},
			&"hurt": {"row": 11, "frames": 1, "fps": 4.0, "loop": false},
			&"downed": {"row": 12, "frames": 2, "fps": 1.5, "loop": true},
			&"reviving": {"row": 13, "frames": 2, "fps": 3.0, "loop": true},
			&"land": {"row": 14, "frames": 1, "fps": 12.5, "loop": false},
			&"get_up": {"row": 15, "frames": 2, "fps": 8.0, "loop": false},
		},
	},
	&"mage": {
		"tex": "res://art/heroes/mage/mage_sheet.png", "mask": "res://art/heroes/mage/mage_sheet_mask.png",
		"frame": Vector2i(96, 64), "pivot": Vector2i(48, 56),
		"anims": {
			&"idle": {"row": 0, "frames": 4, "fps": 4.0, "loop": true},
			&"run": {"row": 1, "frames": 6, "fps": 13.0, "loop": true},
			&"jump": {"row": 2, "frames": 1, "fps": 1.0, "loop": false},
			&"fall": {"row": 3, "frames": 1, "fps": 1.0, "loop": true},
			&"cast": {"row": 4, "frames": 2, "fps": 25.0, "loop": false},
			&"zone_cast": {"row": 5, "frames": 2, "fps": 16.7, "loop": false},
			&"dodge": {"row": 6, "frames": 2, "fps": 13.4, "loop": false},
			&"hurt": {"row": 7, "frames": 1, "fps": 4.0, "loop": false},
			&"downed": {"row": 8, "frames": 2, "fps": 1.5, "loop": true},
			&"reviving": {"row": 9, "frames": 2, "fps": 3.0, "loop": true},
			&"land": {"row": 10, "frames": 1, "fps": 12.5, "loop": false},
			&"get_up": {"row": 11, "frames": 2, "fps": 8.0, "loop": false},
		},
	},
	&"grunt": {
		"tex": "res://art/enemies/grunt/grunt_sheet.png", "mask": "res://art/enemies/grunt/grunt_sheet_mask.png",
		"frame": Vector2i(80, 48), "pivot": Vector2i(40, 48),
		"anims": {
			&"idle": {"row": 0, "frames": 2, "fps": 2.5, "loop": true},
			&"walk": {"row": 1, "frames": 4, "fps": 8.0, "loop": true},
			&"windup": {"row": 2, "frames": 2, "fps": 4.0, "loop": false},
			&"active": {"row": 3, "frames": 2, "fps": 16.0, "loop": false},
			&"recovery": {"row": 4, "frames": 1, "fps": 1.0, "loop": false},
			&"stagger": {"row": 5, "frames": 1, "fps": 1.0, "loop": false},
		},
	},
	&"lanceur": {
		"tex": "res://art/enemies/lanceur/lanceur_sheet.png", "mask": "res://art/enemies/lanceur/lanceur_sheet_mask.png",
		"frame": Vector2i(48, 48), "pivot": Vector2i(24, 48),
		"anims": {
			&"idle": {"row": 0, "frames": 2, "fps": 2.0, "loop": true},
			&"windup": {"row": 1, "frames": 2, "fps": 3.0, "loop": false},
			&"active": {"row": 2, "frames": 1, "fps": 1.0, "loop": false},
			&"recovery": {"row": 3, "frames": 1, "fps": 1.0, "loop": false},
			&"stagger": {"row": 4, "frames": 1, "fps": 1.0, "loop": false},
		},
	},
	&"boss_puits": {
		"tex": "res://art/enemies/boss_puits/boss_puits_sheet.png", "mask": "res://art/enemies/boss_puits/boss_puits_sheet_mask.png",
		"frame": Vector2i(64, 64), "pivot": Vector2i(32, 64),
		"anims": {
			&"idle": {"row": 0, "frames": 2, "fps": 2.0, "loop": true},
			&"walk": {"row": 1, "frames": 4, "fps": 6.0, "loop": true},
			&"windup": {"row": 2, "frames": 1, "fps": 1.0, "loop": false},
			&"active": {"row": 3, "frames": 1, "fps": 1.0, "loop": false},
			&"stagger": {"row": 4, "frames": 1, "fps": 1.0, "loop": false},
			&"dead": {"row": 5, "frames": 1, "fps": 1.0, "loop": false},
		},
	},
	&"boss_cretes": {
		"tex": "res://art/enemies/boss_cretes/boss_cretes_sheet.png", "mask": "res://art/enemies/boss_cretes/boss_cretes_sheet_mask.png",
		"frame": Vector2i(48, 48), "pivot": Vector2i(24, 48),
		"anims": {
			&"idle": {"row": 0, "frames": 2, "fps": 2.0, "loop": true},
			&"walk": {"row": 1, "frames": 4, "fps": 8.0, "loop": true},
			&"windup": {"row": 2, "frames": 1, "fps": 1.0, "loop": false},
			&"active": {"row": 3, "frames": 1, "fps": 1.0, "loop": false},
			&"stagger": {"row": 4, "frames": 1, "fps": 1.0, "loop": false},
			&"dead": {"row": 5, "frames": 1, "fps": 1.0, "loop": false},
		},
	},
}
