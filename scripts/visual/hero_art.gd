class_name HeroArt
extends RefCounted
## Choix de l'animation d'un héros à partir de son état (répliqué : state, facing, combo_step,
## velocity, effets du kit, technique). Aucune écriture dans le héros : l'image suit le jeu.

var animator := SpriteAnimator.new()
var _locked_anim: StringName = &""
var _lock_key: int = -1


## Dessine le héros ; faux si aucune planche (le héros garde alors ses formes géométriques).
func draw(hero: Hero) -> bool:
	if hero.data == null:
		return false
	var id: StringName = hero.data.hero_id
	if not SpriteArt.has_sheet(id):
		return false
	var key_before: int = _lock_key
	var a: StringName = pick(hero)
	var restart: bool = hero.state == Hero.State.LOCKED and _lock_key != key_before
	var t: float = animator.time_in(a, SpriteArt.now(), restart)
	var tint := Color.WHITE
	var overlay := Color(1, 1, 1, 0)
	if hero.state == Hero.State.HURT:
		overlay = Color(1, 1, 1, 0.7 * GameSettings.effects_scale())  # blanc (jamais la couleur des télégraphes)
	elif hero.state != Hero.State.DEAD and hero.health.is_invulnerable():
		tint = Color(1, 1, 1, 0.55)
		overlay = Color(1, 1, 1, 0.25 * GameSettings.effects_scale())
	return SpriteArt.draw(hero, id, a, t, hero.facing < 0, tint, overlay)


func pick(hero: Hero) -> StringName:
	if hero.state != Hero.State.LOCKED:
		_locked_anim = &""
		_lock_key = -1
	match hero.state:
		Hero.State.DEAD:
			return &"downed"
		Hero.State.REVIVING:
			return &"reviving"
		Hero.State.HURT:
			return &"hurt"
		Hero.State.DODGE:
			return &"dodge"
		Hero.State.LOCKED:
			# Une action par verrou ; un nouveau coup du combo (combo_step change) relance l'image.
			var key: int = hero.combo_step
			if _locked_anim == &"" or key != _lock_key:
				_locked_anim = _action(hero)
				_lock_key = key
			return _locked_anim
	if _grounded(hero):
		return &"run" if absf(hero.velocity.x) > 15.0 else &"idle"
	return &"jump" if hero.velocity.y < 0.0 else &"fall"


static func _grounded(hero: Hero) -> bool:
	return hero.is_on_floor() or absf(hero.velocity.y) < 1.0


func _action(hero: Hero) -> StringName:
	var kit: HeroKit = hero.kit
	if kit is SabreurKit:
		for fx: Dictionary in kit.get("_fx"):
			if fx.has("radius"):
				return &"zone_wave"
			if fx.has("rect") and (fx["rect"] as Rect2).size == SabreurKit.UPCUT_SIZE:
				return &"zone_upcut"
		if not _grounded(hero):
			return &"air_attack"
		# advance_combo a déjà avancé combo_step : le coup joué est le précédent.
		return StringName("attack_%d" % (posmod(hero.combo_step - 1, SabreurKit.COMBO.size()) + 1))
	if kit is MageKit:
		# Explosion différée encore « fraîche » (< durée du verrou) : c'est l'incantation de zone.
		for b: Dictionary in kit.get("_pending"):
			if float(b["t"]) > MageKit.ZONE_DELAY - MageKit.ZONE_LOCK - 0.01:
				return &"zone_cast"
		return &"cast"
	return &"idle"
