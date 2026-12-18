class_name VfxCatalog
extends RefCounted
## Planches d'effets générées par tools/vfx/bake_pixelfx.mjs (PixelFX 0.3.1, MIT : voir THIRD_PARTY_LICENSES.txt).
## Ne pas modifier à la main : changer tools/vfx/pixelfx_branches.json puis régénérer. Catalogue : docs/vfx/CATALOGUE_VFX.md.

const SHEETS: Dictionary = {
	&"sab_hit": {"tex": "res://art/vfx/sab_hit.png", "frame": Vector2i(113, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(26, 55)},  # impacts/hit-spark
	&"sab_crit": {"tex": "res://art/vfx/sab_crit.png", "frame": Vector2i(157, 108), "columns": 4, "frames": 20, "fps": 30, "pivot": Vector2(61, 82)},  # impacts/crit-hit
	&"sab_slam": {"tex": "res://art/vfx/sab_slam.png", "frame": Vector2i(135, 42), "columns": 3, "frames": 27, "fps": 30, "pivot": Vector2(69, 28)},  # impacts/heavy-landing
	&"mage_hit": {"tex": "res://art/vfx/mage_hit.png", "frame": Vector2i(113, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(26, 55)},  # impacts/hit-spark
	&"mage_burst": {"tex": "res://art/vfx/mage_burst.png", "frame": Vector2i(162, 142), "columns": 5, "frames": 23, "fps": 30, "pivot": Vector2(86, 118)},  # arcane/mana-burst
	&"mage_charge": {"tex": "res://art/vfx/mage_charge.png", "frame": Vector2i(103, 78), "columns": 5, "frames": 31, "fps": 30, "pivot": Vector2(44, 74)},  # arcane/spell-charge
	&"fau_hit": {"tex": "res://art/vfx/fau_hit.png", "frame": Vector2i(112, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(25, 55)},  # impacts/hit-spark
	&"fau_crit": {"tex": "res://art/vfx/fau_crit.png", "frame": Vector2i(157, 108), "columns": 4, "frames": 20, "fps": 30, "pivot": Vector2(61, 82)},  # impacts/crit-hit
	&"fau_poof": {"tex": "res://art/vfx/fau_poof.png", "frame": Vector2i(66, 66), "columns": 4, "frames": 11, "fps": 30, "pivot": Vector2(33, 57)},  # spawn/poof
	&"en_mort": {"tex": "res://art/vfx/en_mort.png", "frame": Vector2i(67, 66), "columns": 4, "frames": 12, "fps": 30, "pivot": Vector2(33, 57)},  # spawn/poof
	&"boss_mort": {"tex": "res://art/vfx/boss_mort.png", "frame": Vector2i(247, 235), "columns": 6, "frames": 29, "fps": 15, "pivot": Vector2(124, 198)},  # shadow/dark-explosion
	&"boss_phase": {"tex": "res://art/vfx/boss_phase.png", "frame": Vector2i(199, 186), "columns": 4, "frames": 12, "fps": 15, "pivot": Vector2(101, 93)},  # explosions/plasma-explosion
}
