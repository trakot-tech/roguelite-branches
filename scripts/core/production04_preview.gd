class_name Production04Preview
extends RefCounted

## Seul point d'allumage de la candidate Web. Ne donne pas d'autorisation de publication.
## Couper la branche candidate ne modifie pas les réglages de l'essai combat existant.
const ENABLED: bool = true
const SAVE_DIR := "user://production04_web_candidate"
const KEY := "production04_web_candidate"
const INCLUDE_G10 := true


static func available(is_web: bool = OS.has_feature("web"),
		requested: String = ParcoursWeb.url_param("production04")) -> bool:
	return ENABLED and is_web and requested == "1"


static func configure(cfg: Dictionary, is_web: bool = OS.has_feature("web"),
		requested: String = ParcoursWeb.url_param("production04")) -> bool:
	if not available(is_web, requested) or cfg.get(KEY, false) != true 			or cfg.get("mode") != "solo" or cfg.get("organica_web_trial", false) 			or cfg.get("organica_trial", false) or cfg.get("dev", false) or cfg.has("encounter") 			or cfg.get(P04Troncon.FLAG, false) or cfg.has("net_test"):
		cfg.erase(KEY)
		return false
	var path := SAVE_DIR
	var smoke: Variant = cfg.get("fumee_puits")
	var smoke_path := String(cfg.get("save_dir", ""))
	if smoke is Dictionary and smoke_path.begins_with("user://fumee_puits_"):
		path = smoke_path
	cfg.merge({"save_dir": path, "recovery": "resume", "biomes": true, "biome_rooms": true,
		"resolved_room_dir": true, "guide": false, "no_journal": true}, true)
	return true


static func apply(arena, is_web: bool = OS.has_feature("web"),
		requested: String = ParcoursWeb.url_param("production04")) -> bool:
	var cfg: Dictionary = arena.net_config
	if not available(is_web, requested) or not cfg.get(KEY, false) == true 			or cfg.get("mode") != "solo" or arena.organica_rooms or cfg.get("organica_web_trial", false):
		return false
	var path := String(cfg.get("save_dir", ""))
	if path != SAVE_DIR and not (cfg.has("fumee_puits") and path.begins_with("user://fumee_puits_")):
		return false
	CombatPreview.set_enabled(true)
	if INCLUDE_G10:
		arena.hud.p04_readability_trial = true
	return true


static func applied_flags(arena) -> Dictionary:
	return {
		"sabreur_p04": SabreurKit.pilot_p04, "sabreur_b04": SabreurKit.pilot_b04,
		"sabreur_m02": SabreurKit.pilot_m02, "sabreur_m03": SabreurKit.pilot_m03,
		"mage_p04": MageKit.pilot_p04, "mage_b04": MageKit.pilot_b04,
		"faucheuse_p04": FaucheuseKit.pilot_p04, "faucheuse_b04": FaucheuseKit.pilot_b04,
		"faucheuse_m05": FaucheuseKit.pilot_m05, "pression": EnemyTactics.pressure_pilot,
		"hud_g10": arena.hud.p04_readability_trial,
	}
