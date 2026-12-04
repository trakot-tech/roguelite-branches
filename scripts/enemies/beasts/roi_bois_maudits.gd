class_name RoiBoisMaudits
extends CerfMaudit
## Mini-chef (V2.7) — le Roi des bois maudits : un cerf géant qui propage la corruption pendant le combat. Sous la
## moitié de ses PV, ses ondes partent en double et les créatures proches deviennent plus fortes (+15 % dégâts).

var _spread: bool = false


func _setup_species() -> void:
	super()
	species = &"roi_bois_maudits"
	max_hp = 340
	poise = 80
	body_size = Vector2(38, 34)
	body_color = Color(0.55, 0.5, 0.6)
	antlers.damage = 18
	charge.damage = 18


func _on_active_start(spec: AttackSpec) -> void:
	super(spec)
	if spec == wave and _spread:
		for dir: int in [-1, 1]:
			var p := EnemyProjectile.new()
			p.setup(&"wave", Vector2(dir * WAVE_SPEED * 0.7, 0), Vector2(12, 14),
				DamageInfo.make(roundi(wave.damage * damage_mult), wave.id, Vector2(dir * 120.0, -120.0), attack_element()), 2.0, true)
			p.threat_id = get_instance_id()
			get_parent().add_child(p)
			p.global_position = global_position + Vector2(-dir * 10.0, -7.0)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	var ok: bool = super(info, source)
	if ok and is_alive() and not _spread and health.hp <= health.max_hp / 2:
		_spread = true
		Sfx.play(&"alert", 0.5)
		for node: Node in get_tree().get_nodes_in_group(&"beasts"):
			var b := node as Beast
			if b != null and b != self and b.is_alive() and b.global_position.distance_to(global_position) < 320.0:
				b.damage_mult *= 1.15
	return ok


func _draw_species(col: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.25, 1.25))
	super(col)
	draw_set_transform(Vector2.ZERO)
	if _spread:
		draw_arc(Vector2(0, -20), 30.0, 0.0, TAU, 20, Color(0.6, 0.25, 0.8, 0.5), 2.0)
	draw_string(GameSettings.BODY_FONT, Vector2(-30, -body_size.y - 22.0), "Roi des bois maudits", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.85, 0.5))
