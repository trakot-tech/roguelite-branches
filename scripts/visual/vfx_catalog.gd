class_name VfxCatalog
extends RefCounted
## Planches d'effets générées par tools/vfx/bake_pixelfx.mjs (PixelFX 0.3.1, MIT : voir THIRD_PARTY_LICENSES.txt).
## Ne pas modifier à la main : changer tools/vfx/pixelfx_branches.json puis régénérer. Catalogue : docs/vfx/CATALOGUE_VFX.md.

const SHEETS: Dictionary = {
	&"sab_hit": {"tex": "res://art/vfx/sab_hit.png", "frame": Vector2i(113, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(26, 55)},  # impacts/hit-spark
	&"sab_crit": {"tex": "res://art/vfx/sab_crit.png", "frame": Vector2i(159, 116), "columns": 5, "frames": 22, "fps": 30, "pivot": Vector2(63, 89)},  # impacts/crit-hit
	&"sab_slam": {"tex": "res://art/vfx/sab_slam.png", "frame": Vector2i(135, 42), "columns": 3, "frames": 27, "fps": 30, "pivot": Vector2(69, 28)},  # impacts/heavy-landing
	&"mage_hit": {"tex": "res://art/vfx/mage_hit.png", "frame": Vector2i(113, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(26, 55)},  # impacts/hit-spark
	&"mage_burst": {"tex": "res://art/vfx/mage_burst.png", "frame": Vector2i(162, 142), "columns": 5, "frames": 25, "fps": 30, "pivot": Vector2(86, 118)},  # arcane/mana-burst
	&"mage_charge": {"tex": "res://art/vfx/mage_charge.png", "frame": Vector2i(103, 78), "columns": 5, "frames": 31, "fps": 30, "pivot": Vector2(44, 74)},  # arcane/spell-charge
	&"fau_hit": {"tex": "res://art/vfx/fau_hit.png", "frame": Vector2i(112, 66), "columns": 3, "frames": 14, "fps": 30, "pivot": Vector2(25, 55)},  # impacts/hit-spark
	&"fau_crit": {"tex": "res://art/vfx/fau_crit.png", "frame": Vector2i(159, 116), "columns": 5, "frames": 22, "fps": 30, "pivot": Vector2(63, 89)},  # impacts/crit-hit
	&"fau_poof": {"tex": "res://art/vfx/fau_poof.png", "frame": Vector2i(82, 71), "columns": 5, "frames": 23, "fps": 30, "pivot": Vector2(37, 62)},  # spawn/poof
}
