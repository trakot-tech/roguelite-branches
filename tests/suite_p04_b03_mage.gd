extends RefCounted
## [D] 11/12 Conseil · P04 B03/B04, Mage (essai, interrupteurs MageKit.pilot_p04 et pilot_b04) :
## C1 à C4 comptent les tirs vraiment partis après un nouvel appui ; le 4e tir (C4) a le rayon 5 ;
## blocage et recharge inchangés. F4 (T juste après CCC, avec une voie du Mage) = tir lourd préparé comme la lourde libre.

const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var p04: bool = MageKit.pilot_p04
	var b04: bool = MageKit.pilot_b04
	MageKit.pilot_p04 = false
	MageKit.pilot_b04 = false
	var off: Array = await _shots(func(h: Hero) -> void: await _taps(h, 4))
	t.check(off.size() == 6 and _radii(off) == [4.0, 4.0, 4.0, 4.0, 4.0, 4.0],
		"Mage · interrupteur coupé : six tirs ordinaires en quatre appuis (rayon 4) %s" % [_radii(off)])
	MageKit.pilot_p04 = true
	var rhythm: Array = await _shots(func(h: Hero) -> void: await _taps(h, 4))
	t.check(rhythm.size() == 4 and _radii(rhythm) == [4.0, 4.0, 4.0, 5.0] and _all_bolts(rhythm),
		"Mage · C1 à C4 au rythme de la recharge : 4 tirs ordinaires, le 4e au rayon 5 %s" % [_radii(rhythm)])
	t.check(_gaps(rhythm).size() == 3 and _gaps(off).size() == 5,
		"Mage · le pilote garde trois intervalles sur quatre tirs ; le canon en a cinq %s / %s" % [_gaps(rhythm), _gaps(off)])
	var held: Array = await _shots(func(h: Hero) -> void: await _hold(h, 70))
	t.check(held.size() >= 4 and not _radii(held).has(5.0),
		"Mage · tir maintenu sans nouvel appui : jamais de C4 (%d tirs) %s" % [held.size(), _radii(held)])
	var mash: Array = await _shots(func(h: Hero) -> void: await _mash(h, 60))
	t.check(mash.size() >= 4 and _radii(mash)[3] == 5.0,
		"Mage · appui à chaque image : le 4e tir est C4 %s" % [_radii(mash)])
	var paused: Array = await _shots(func(h: Hero) -> void:
		await _taps(h, 2)
		await t._frames(60)
		await _taps(h, 2))
	t.check(paused.size() == 4 and not _radii(paused).has(5.0),
		"Mage · une pause d'une seconde casse le combo : pas de C4 %s" % [_radii(paused)])

	# F4 : T juste après CCC. Sans voie ou avec la voie d'un autre héros, tir lourd normal.
	MageKit.pilot_b04 = true
	var f4: int = await _heavy_delay(&"pyromancien")
	var none: int = await _heavy_delay(&"")
	var other: int = await _heavy_delay(&"duelliste")
	MageKit.pilot_b04 = false
	var flag_off: int = await _heavy_delay(&"pyromancien")
	t.check(none == flag_off and other == flag_off and flag_off >= 0,
		"Mage · sans voie, avec une autre voie ou interrupteur coupé : tir lourd normal (%d images)" % flag_off)
	t.check(f4 == flag_off and f4 >= 0,
		"Mage · F4 avec une voie du Mage : le tir lourd part à la même image que la lourde libre (%d, normal : %d)" % [f4, flag_off])
	# H3 : C, T lié, puis T pendant le retour = tir lourd préparé en 12 images (essai) ; 10 sans l'essai.
	MageKit.pilot_p04 = false
	var h3_off: int = await _ctt_delay()
	MageKit.pilot_p04 = true
	var h3_on: int = await _ctt_delay()
	t.check(h3_off < 0 and h3_on >= 12 and h3_on <= 13,
		"Mage · CTT : le pilote garde H3 à 12 images (%d) ; le canon ne lance pas un projectile sur le second T (%d)" % [h3_on, h3_off])
	# Relecture GPT de Bobby (11/12) : l'état copié chez l'invité garde « retour ouvert par un tir lourd lié ».
	var carried: Array = await _ctt_links()
	t.check(carried == [true, false, true],
		"Mage · CTT : l'état réseau garde le retour après tir lourd lié, et le rend chez l'invité %s" % [carried])
	MageKit.pilot_p04 = p04
	MageKit.pilot_b04 = b04


## C puis T lié : [l'état copié le note, un kit neuf ne l'a pas, il l'a après relecture de l'état].
func _ctt_links() -> Array:
	var out: Array = []
	await _shots(func(h: Hero) -> void:
		await _taps(h, 1)
		while h.state != Hero.State.NORMAL or h.act != Hero.Act.NONE:
			await t.get_tree().physics_frame
		h.intent.heavy_pressed = true
		h.intent.heavy_held = true
		await t.get_tree().physics_frame
		h.intent.heavy_pressed = false
		h.intent.heavy_held = false
		while h.act != Hero.Act.NONE:
			await t.get_tree().physics_frame
		var kit := h.kit as MageKit
		var links: Dictionary = kit.link_state()
		out.append(links.get("rfh", false) == true)
		kit._return_from_heavy = false  # comme un kit neuf chez l'invité
		out.append(kit._return_from_heavy)
		kit.restore_links(links)
		out.append(kit._return_from_heavy))
	return out


## Joue `body` avec un Mage neuf et renvoie les tirs créés : [image du moteur, rayon, attaque].
func _shots(body: Callable, setup: Callable = Callable()) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	if setup.is_valid():
		setup.call(hero)
	await t._frames(5)
	hero.facing = 1
	var out: Array = []
	var seen: Dictionary = {}
	var watcher := func() -> void:
		for child: Node in world.get_children():
			if child is Projectile and not seen.has(child.get_instance_id()):
				seen[child.get_instance_id()] = true
				var p := child as Projectile
				out.append([Engine.get_physics_frames(), p.radius, String(p.info.ability_id)])
	t.get_tree().physics_frame.connect(watcher)
	await body.call(hero)
	await t._frames(20)
	t.get_tree().physics_frame.disconnect(watcher)
	await t._cleanup(world)
	return out


## Un appui (une image) chaque fois que le Mage peut vraiment tirer, `n` fois.
func _taps(h: Hero, n: int) -> void:
	for i: int in n:
		while h.primary_cd.remaining > 0.0 or h.state != Hero.State.NORMAL or h.act != Hero.Act.NONE:
			await t.get_tree().physics_frame
		h.intent.attack_pressed = true
		h.intent.attack_held = true
		await t.get_tree().physics_frame
		h.intent.attack_pressed = false
		h.intent.attack_held = false
		await t.get_tree().physics_frame


func _hold(h: Hero, frames: int) -> void:
	for i: int in frames:
		h.intent.attack_held = true
		h.intent.attack_pressed = i == 0
		await t.get_tree().physics_frame
	h.intent.attack_held = false


func _mash(h: Hero, frames: int) -> void:
	for i: int in frames:
		h.intent.attack_pressed = i % 2 == 0
		h.intent.attack_held = i % 2 == 0
		await t.get_tree().physics_frame
	h.intent.attack_pressed = false
	h.intent.attack_held = false


## CCC puis T (tapé) : images entre l'appui sur T et le départ du tir lourd ; -1 si aucun.
func _heavy_delay(path: StringName) -> int:
	var t_frame: Array = [-1]
	var shots: Array = await _shots(func(h: Hero) -> void:
		await _taps(h, 3)
		while h.state != Hero.State.NORMAL or h.act != Hero.Act.NONE:
			await t.get_tree().physics_frame
		t_frame[0] = Engine.get_physics_frames()
		h.intent.heavy_pressed = true
		h.intent.heavy_held = true
		await t.get_tree().physics_frame
		h.intent.heavy_pressed = false
		h.intent.heavy_held = false
		await t._frames(30),
		func(h: Hero) -> void:
			if path != &"":
				h.progress_summary["path"] = path)
	print("MAGETRACE voie=", path, " b04=", MageKit.pilot_b04, " ", JSON.stringify(shots))
	var heavy: Array = shots.filter(func(s: Array) -> bool: return s[2] == "mage_heavy")
	if heavy.is_empty() or t_frame[0] < 0:
		return -1
	return int(heavy[0][0]) - int(t_frame[0])


## C, T, T (tapés dès que possible) : images entre le 2e appui sur T et le départ du 2e tir lourd ; -1 si aucun.
func _ctt_delay() -> int:
	var t_frame: Array = [-1]
	var shots: Array = await _shots(func(h: Hero) -> void:
		await _taps(h, 1)
		for i: int in 2:
			while h.state != Hero.State.NORMAL or h.act != Hero.Act.NONE:
				await t.get_tree().physics_frame
			t_frame[0] = Engine.get_physics_frames()
			h.intent.heavy_pressed = true
			h.intent.heavy_held = true
			await t.get_tree().physics_frame
			h.intent.heavy_pressed = false
			h.intent.heavy_held = false
			await t.get_tree().physics_frame
		await t._frames(30))
	print("MAGETRACE CTT p04=", MageKit.pilot_p04, " ", JSON.stringify(shots))
	var heavy: Array = shots.filter(func(s: Array) -> bool: return s[2] == "mage_heavy")
	if heavy.size() < 2 or t_frame[0] < 0:
		return -1
	return int(heavy[1][0]) - int(t_frame[0])


func _radii(shots: Array) -> Array:
	return shots.map(func(s: Array) -> float: return float(s[1]))


func _gaps(shots: Array) -> Array:
	var out: Array = []
	for i: int in range(1, shots.size()):
		out.append(int(shots[i][0]) - int(shots[i - 1][0]))
	return out


func _all_bolts(shots: Array) -> bool:
	return shots.all(func(s: Array) -> bool: return s[2] == "mage_bolt")
