class_name HeroArt
extends RefCounted
## Choix de l'animation d'un héros à partir de son état (répliqué : state, facing, combo_step,
## velocity, effets du kit, technique). Aucune écriture dans le héros : l'image suit le jeu.

# Limites visuelles du contrat, sans verrou de contrôle.
const LAND_TIME := 0.08
const GET_UP_TIME := 0.25

const PALETTE = preload("res://scripts/visual/clan_palette.gdshader")
const VOIES = preload("res://scripts/visual/faucheuse_voies.gdshader")
const VOIE_NORMAL := 0.74
const VOIE_AWAKE := 1.0
## Liseré de contre-jour (1 px, bleu de lune) autour de la Faucheuse : sa robe noire se perdait devant les portes
## et les murs sombres de la nuit (retour du joueur, 18/12). Les autres héros n'en ont pas.
const FAUCHEUSE_RIM := Color(0.68, 0.78, 0.94, 0.7)
const NO_RIM := Color(0, 0, 0, 0)
const SKIN := [Color("#ffffff"), Color("#e3c2a8"), Color("#bb937c"), Color("#a07668")]
const HAIR := [Color("#ffffff"), Color("#c8c0a9"), Color("#bbd9ff"), Color("#edc2c1")]
const TEAL := [Color("#ffffff"), Color("#c4ffea"), Color("#eaffcf"), Color("#b5e0ff")]
const BLUE := [Color("#ffffff"), Color("#c6d9ff"), Color("#e8caff"), Color("#b9f4f8")]
const ACCENT := [Color("#ffffff"), Color("#c7dbaf"), Color("#bdd3ff"), Color("#d0b6ff")]

var _layer: Node2D
var _material: ShaderMaterial
var _voie_material: ShaderMaterial
var _member_key: Array = []
## Gel d'impact (Juice) : demande en attente (images), puis, une fois la pose choisie au dessin suivant, l'animation
## `_freeze_anim` reste à `_frozen_t` jusqu'à l'image physique `_freeze_until`.
var _freeze_pending: int = 0
var _freeze_until: int = -1
var _freeze_anim: StringName = &""
var _frozen_t: float = 0.0


## Demande un gel de `frames` images physiques (visuel seulement : le corps et les zones de coup continuent).
## La pose figée est celle choisie au prochain dessin : le contact arrive souvent avant que l'attaque ne verrouille
## sa pose (relecture de GPT de Floz, 18/12).
func freeze(frames: int) -> void:
	if frames > 0:
		_freeze_pending = maxi(_freeze_pending, frames)


## Applique le gel à la pose `a` au temps `t` ; renvoie le temps à dessiner. Le temps figé est rendu à l'animation
## même si aucun dessin n'a lieu pendant le gel (durée indépendante de la fréquence de rendu).
func _frozen_time(a: StringName, t: float) -> float:
	var now := Engine.get_physics_frames()
	if _freeze_pending > 0:
		if now < _freeze_until and a == _freeze_anim:
			_freeze_until = maxi(_freeze_until, now + _freeze_pending)
		else:
			_freeze_anim = a
			_frozen_t = t
			_freeze_until = now + _freeze_pending
		_freeze_pending = 0
	if _freeze_until < 0 or a != _freeze_anim:
		_freeze_until = -1
		return t
	var end_time: float = float(_freeze_until) / float(Engine.physics_ticks_per_second)
	if now < _freeze_until:
		animator.started = SpriteArt.now() - _frozen_t
		return _frozen_t
	# Gel terminé : l'animation repart de la pose figée à l'instant de fin du gel.
	animator.started = end_time - _frozen_t
	_freeze_until = -1
	return SpriteArt.now() - animator.started
var _frame: Array = []
## Dernière clé d'état visuel vue (effets ponctuels au changement).
var _vfx_key: StringName = &""
var animator := SpriteAnimator.new()
var _locked_anim: StringName = &""
var _lock_key: int = -1
var _pose: StringName = &""
var _pose_until: float = 0.0


func play_pose(pose: StringName, duration: float) -> void:
	_pose = pose
	_pose_until = SpriteArt.now() + duration


func _remaining() -> float:
	# Les personnages distants ont leur traitement désactivé ; leur horloge reste la même.
	return maxf(0.0, _pose_until - SpriteArt.now())


## Millisecondes restantes : positives à l'atterrissage, négatives au relevé.
func pose_snapshot() -> int:
	var ms := roundi(_remaining() * 1000.0)
	return -ms if _pose == &"get_up" else ms


func apply_pose_snapshot(ms: int) -> void:
	if ms != 0:
		var limit := GET_UP_TIME if ms < 0 else LAND_TIME
		play_pose(&"get_up" if ms < 0 else &"land", minf(absf(float(ms)) / 1000.0, limit))


func attach(hero: Hero) -> void:
	_layer = Node2D.new()
	_layer.show_behind_parent = true
	_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.hide()
	_material = ShaderMaterial.new()
	_material.shader = PALETTE
	_layer.material = _material
	_layer.draw.connect(_draw_layer)
	hero.add_child(_layer)


func _draw_layer() -> void:
	if not _frame.is_empty():
		SpriteArt.draw(_layer, _frame[0], _frame[1], _frame[2], _frame[3], _frame[4])


## Dessine le héros ; faux si aucune planche (le héros garde alors ses formes géométriques).
func draw(hero: Hero) -> bool:
	if hero.data == null:
		if _layer != null:
			_layer.hide()
		return false
	var base_id: StringName = hero.data.hero_id
	var id: StringName = base_id
	if not SpriteArt.has_sheet(id):
		if _layer != null:
			_layer.hide()
		return false
	var key_before: int = _lock_key
	var a: StringName = pick(hero)
	if a in [&"rope_up", &"rope_down", &"rope_hold", &"rope_exit"]:
		var rope_id := StringName(String(base_id) + "_corde")
		if SpriteArt.has_sheet(rope_id):
			id = rope_id
		else:
			a = &"idle"
	var salto: bool = a == &"reprise_salto"
	if salto:
		a = &"air_attack"
	var restart: bool = hero.state == Hero.State.LOCKED and _lock_key != key_before
	var t: float = animator.time_in(a, SpriteArt.now(), restart)
	t = _frozen_time(a, t)
	if a == &"rope_down":
		t = float(3 - posmod(floori(t * 9.0), 4)) / 9.0
	if hero.act == Hero.Act.CHARGE or hero.act == Hero.Act.GUARD:
		t = 0.0  # katana levé, en attente
	if a == &"land" or a == &"get_up":
		t = (LAND_TIME if a == &"land" else GET_UP_TIME) - _remaining()
	var tint := Color.WHITE
	var overlay := Color(1, 1, 1, 0)
	if hero.state == Hero.State.HURT:
		overlay = Color(1, 1, 1, 0.7 * GameSettings.effects_scale())  # blanc (jamais la couleur des télégraphes)
	elif hero.state != Hero.State.DEAD and hero.health.is_invulnerable():
		tint = Color(1, 1, 1, 0.55)
		overlay = Color(1, 1, 1, 0.25 * GameSettings.effects_scale())
	var facing: int = hero.facing
	if hero.state == Hero.State.LOCKED and hero.kit != null:
		facing = hero.kit.locked_pose_facing(facing)
	var flip := facing < 0
	# Pivot visuel au torse : ne déplace ni le corps physique ni les zones de contact.
	var angle: float = TAU * clampf((hero.act_time - 0.065) / 0.34, 0.0, 1.0) * facing if salto else 0.0
	var pivot := Vector2(0, -19)
	var rotation_offset := pivot - pivot.rotated(angle)
	_draw_vfx(hero, rotation_offset)
	var lift: Vector2 = hero.kit.art_lift(hero) if hero.kit != null else Vector2.ZERO
	var shadow: float = hero.kit.art_shadow(hero) if hero.kit != null else 0.0
	if shadow > 0.0:
		# Ombre au sol (pas du suaire de la Faucheuse) : même image, noire, à la place du corps.
		hero.draw_set_transform(rotation_offset, angle)
		SpriteArt.draw_flash(hero, id, SpriteArt.dest_rect(id, flip), SpriteArt.frame_source(id, a, t), Color(0.03, 0.02, 0.05, shadow))
		hero.draw_set_transform(Vector2.ZERO)
	rotation_offset += lift
	if _layer == null:
		return _draw_direct(hero, id, a, t, flip, tint, overlay, rotation_offset, angle)
	var voie := _prepare_voie(hero) if id == &"faucheuse" else false
	var mask := SpriteArt.region_mask(id) if not voie and not hero.member.is_empty() else null
	var rim_only: bool = not voie and mask == null and base_id == &"faucheuse"
	if not voie and mask == null and not rim_only:
		_layer.hide()
		return _draw_direct(hero, id, a, t, flip, tint, overlay, rotation_offset, angle)
	_layer.material = _voie_material if voie else _material
	if rim_only:
		var rim_key := [id, &"rim"]
		if rim_key != _member_key:
			_member_key = rim_key
			_material.set_shader_parameter("has_regions", false)
			_material.set_shader_parameter("rim", FAUCHEUSE_RIM)
	elif mask != null:
		var key := [id, hero.member["seed"]]
		if key != _member_key:
			_member_key = key
			_material.set_shader_parameter("has_regions", true)
			_material.set_shader_parameter("regions", mask)
			_material.set_shader_parameter("skin", SKIN[hero.member["skin"]])
			_material.set_shader_parameter("hair", HAIR[hero.member["hair"]])
			_material.set_shader_parameter("cloth", (TEAL if base_id == &"sabreur" else BLUE)[hero.member["cloth"]])
			_material.set_shader_parameter("accent", ACCENT[hero.member["accent"]])
			_material.set_shader_parameter("rim", FAUCHEUSE_RIM if base_id == &"faucheuse" else NO_RIM)
	_frame = [id, a, t, flip, tint]
	_layer.position = hero.visual_offset + rotation_offset
	_layer.rotation = angle
	_layer.show()
	_layer.queue_redraw()
	hero.draw_set_transform(rotation_offset, angle)
	SpriteArt.draw_flash(hero, id, SpriteArt.dest_rect(id, flip), SpriteArt.frame_source(id, a, t), overlay)
	hero.draw_set_transform(Vector2.ZERO)
	return true


func _draw_direct(hero: Hero, id: StringName, anim: StringName, time: float, flip: bool,
		tint: Color, overlay: Color, offset: Vector2, angle: float) -> bool:
	hero.draw_set_transform(offset, angle)
	var ok := SpriteArt.draw(hero, id, anim, time, flip, tint, overlay)
	hero.draw_set_transform(Vector2.ZERO)
	return ok


## Prépare le matériau de voie à partir du même état local ou répliqué que le kit.
func _prepare_voie(hero: Hero) -> bool:
	var kit := hero.kit as FaucheuseKit
	if kit == null or ProgressDefs.PATHS.get(kit.path_id(hero), {}).get("hero") != &"faucheuse":
		return false
	var stage := kit.path_stage(hero)
	if stage <= 0:
		return false
	if _voie_material == null:
		var mask := SpriteArt.voie_mask()
		if mask == null:
			return false
		_voie_material = ShaderMaterial.new()
		_voie_material.shader = VOIES
		_voie_material.set_shader_parameter("voie_mask", mask)
		_voie_material.set_shader_parameter("rim", FAUCHEUSE_RIM)
	var awake := kit.gauge.awakened
	var color := kit.path_color(hero).lightened(0.18) if awake else kit.path_color(hero)
	_voie_material.set_shader_parameter("stage", stage)
	_voie_material.set_shader_parameter("voie_color", color)
	_voie_material.set_shader_parameter("intensity", VOIE_AWAKE if awake else VOIE_NORMAL)
	return true


## Faucheuse éveillée (V3.2) : mêmes choix, version « éveillée » de la planche quand elle existe.
const AWAKE_ANIMS: Dictionary = {&"idle": &"awake_idle", &"run": &"awake_run", &"attack_1": &"awake_attack",
	&"attack_2": &"awake_attack", &"attack_3": &"awake_attack", &"heavy": &"awake_heavy",
	&"reap_up": &"awake_reap_up", &"reap_down": &"awake_reap_down",
	&"reap_dash_exit": &"awake_reap_dash_exit", &"scythe_sweep": &"awake_scythe_sweep"}


func pick(hero: Hero) -> StringName:
	var a: StringName = _pick_base(hero)
	var g: SoulGauge = hero.kit.soul_gauge() if hero.kit != null else null
	if g != null and g.awakened and AWAKE_ANIMS.has(a):
		return AWAKE_ANIMS[a]
	return a


func _pick_base(hero: Hero) -> StringName:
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
			var key: int = hero.combo_step + 100 * hero.act
			if hero.kit != null and hero.kit.locked_pose != &"":
				_locked_anim = &""
				_lock_key = key
				return hero.kit.locked_pose
			if _locked_anim == &"" or key != _lock_key:
				_locked_anim = _action(hero)
				_lock_key = key
			return _locked_anim
	var rope_state: int = hero.rope_art_state()
	if rope_state == 1:
		if hero.velocity.y < -1.0:
			return &"rope_up"
		if hero.velocity.y > 1.0:
			return &"rope_down"
		return &"rope_hold"
	if rope_state == 2:
		return &"rope_exit"
	if _grounded(hero):
		if _remaining() > 0.0:
			return _pose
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
		if hero.act == Hero.Act.PLUNGE:
			return &"air_attack"
		if hero.act == Hero.Act.ULTIMATE:
			return &"zone_wave"
		if hero.act == Hero.Act.QUICK:
			return &"attack_2"
		if hero.act == Hero.Act.GUARD:
			return &"attack_1"
		if hero.act == Hero.Act.CHARGE:
			return &"attack_3"
		if not _grounded(hero):
			return &"air_attack"
		# advance_combo a déjà avancé combo_step : le coup joué est le précédent.
		return _combo_anim(hero.combo_step, true, SabreurKit.PILOT_COMBO.size())
	if kit is MageKit:
		if hero.act == Hero.Act.PLUNGE or hero.act == Hero.Act.GUARD:
			return &"zone_cast"
		# Explosion différée encore « fraîche » (< durée du verrou) : c'est l'incantation de zone.
		for b: Dictionary in kit.get("_pending"):
			if float(b["t"]) > MageKit.ZONE_DELAY - MageKit.ZONE_LOCK - 0.01:
				return &"zone_cast"
		return &"cast"
	if kit is FaucheuseKit:
		# L'action en cours d'abord, puis l'effet le PLUS RÉCENT (un effet plus ancien, comme la chaîne du
		# Crochet qui dure un peu plus que son verrou, ne doit pas imposer sa pose au coup suivant).
		match hero.act:
			Hero.Act.CHARGE, Hero.Act.PLUNGE:
				return &"heavy"
			Hero.Act.QUICK:
				return &"attack_2"
			Hero.Act.GUARD:
				return &"attack_1"
		var fxs: Array = kit.get("_fx")
		if not fxs.is_empty():
			var fx: Dictionary = fxs.back()
			if fx.has("soul") or fx.has("raise") or (fx.has("rect") and not fx.has("arc")):
				return &"heavy"  # exécution, Guillotine, riposte, résurrection
			if fx.has("chain"):
				return &"attack_2"  # Crochet
		if not _grounded(hero):
			return &"air_attack"
		return _combo_anim(hero.combo_step, true, FaucheuseKit.PILOT_COMBO.size())
	return &"idle"


## Pose du coup de combo qui vient de partir (combo_step a déjà avancé). Essai P04 (4 coups) :
## 1, 2, 1, puis la pose du coup final (attack_3) pour le 4e coup seulement.
const PILOT_COMBO_ANIMS: Array[StringName] = [&"attack_1", &"attack_2", &"attack_1", &"attack_3"]


static func _combo_anim(step_after: int, pilot: bool, native_size: int) -> StringName:
	if pilot:
		return PILOT_COMBO_ANIMS[posmod(step_after - 1, PILOT_COMBO_ANIMS.size())]
	return StringName("attack_%d" % (posmod(step_after - 1, native_size) + 1))


## Effets de planche du kit (docs/vfx/CATALOGUE_VFX.md) : ponctuels au changement d'état, continus selon l'état.
func _draw_vfx(hero: Hero, offset: Vector2) -> void:
	if hero.kit == null:
		return
	var key: StringName = hero.kit.vfx_key(hero)
	if key != _vfx_key:
		var bursts: Array = hero.kit.vfx_on_change(hero, _vfx_key, key)
		_vfx_key = key
		var parent := hero.get_parent()
		for b: Array in bursts:
			(func() -> void: VfxBurst.play(parent, b[0], b[1], b[2])).call_deferred()
	var scale_fx: float = GameSettings.effects_scale()
	if scale_fx <= 0.0:
		return
	var tint := Color(1, 1, 1, 1.0 if scale_fx >= 1.0 else 0.55)
	for v: Array in hero.kit.art_vfx(hero):
		VfxBurst.draw_frame(hero, v[0], v[1] + offset, v[2], v[3], tint, v[4])
