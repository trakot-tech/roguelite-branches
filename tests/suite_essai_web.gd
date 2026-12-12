extends RefCounted
## Version navigateur d'essai (CombatPreview) : combos et Game Feel allumés seulement dans le jeu Web.
## Hors Web (PC, jeu à 2, tests), rien ne change.

var t: Node


func run(runner: Node) -> void:
	t = runner
	var saved := _read()
	CombatPreview.set_enabled(false)
	var applied_desktop := CombatPreview.apply(false)
	t.check(not applied_desktop and _read().values().all(func(v: bool) -> bool: return not v),
		"Essai Web · hors navigateur, aucun interrupteur ne s'allume %s" % [_read()])
	var applied_web := CombatPreview.apply(true)
	t.check(applied_web and _read().values().all(func(v: bool) -> bool: return v),
		"Essai Web · dans le navigateur, combos et Game Feel sont allumés %s" % [_read()])
	t.check(not SabreurKit.pilot_windup, "Essai Web · la préparation du coup léger reste coupée")
	_write(saved)


func _read() -> Dictionary:
	return {
		"sabreur_p04": SabreurKit.pilot_p04, "sabreur_b04": SabreurKit.pilot_b04,
		"sabreur_m02": SabreurKit.pilot_m02, "sabreur_m03": SabreurKit.pilot_m03,
		"mage_p04": MageKit.pilot_p04, "mage_b04": MageKit.pilot_b04,
		"faucheuse_p04": FaucheuseKit.pilot_p04, "faucheuse_b04": FaucheuseKit.pilot_b04,
		"faucheuse_m05": FaucheuseKit.pilot_m05,
		"pression": EnemyTactics.pressure_pilot,
	}


func _write(v: Dictionary) -> void:
	SabreurKit.pilot_p04 = v["sabreur_p04"]
	SabreurKit.pilot_b04 = v["sabreur_b04"]
	SabreurKit.pilot_m02 = v["sabreur_m02"]
	SabreurKit.pilot_m03 = v["sabreur_m03"]
	MageKit.pilot_p04 = v["mage_p04"]
	MageKit.pilot_b04 = v["mage_b04"]
	FaucheuseKit.pilot_p04 = v["faucheuse_p04"]
	FaucheuseKit.pilot_b04 = v["faucheuse_b04"]
	FaucheuseKit.pilot_m05 = v["faucheuse_m05"]
	EnemyTactics.pressure_pilot = v["pression"]
