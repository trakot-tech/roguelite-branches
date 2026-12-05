class_name BiomeMerchant
extends Node2D
## Marchand des salles solo. Stock, or, PV et reliques suivent le dernier seuil validé.

const PRICE: int = 15
const RELIC_PRICE: int = PRICE   # Un coffre de la Réserve finance un soin ou une relique.
const RELIC_OFFSET := Vector2(145, 0)
const REACH := Vector2(26, 20)

var _hold: float = 0.0
var _caption: Label
var _relic_caption: Label
var _relic_hold: float = 0.0
var _relic: StringName
var _relic_def: Dictionary


## Fige le tirage dès l’entrée, avant l’écriture du point de reprise.
func stock_relic(run: Dictionary, seed: int) -> void:
	var state := BiomeRoomState.edit(run, BiomeLayout.MERCHANT)
	if not state.has(BiomeRoomState.RELIC_OFFER):
		var pool: Array[String] = []
		for def: Dictionary in RelicStats.ALL:
			if BiomeRoomState.is_shop_relic(def):
				pool.append(String(def["id"]))
		if pool.is_empty():
			return
		pool.sort()
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		state[BiomeRoomState.RELIC_OFFER] = pool[rng.randi_range(0, pool.size() - 1)]
	_relic = StringName(state[BiomeRoomState.RELIC_OFFER])
	_relic_def = RelicStats.definition(_relic)


func _ready() -> void:
	var sprite := AnimatedSprite2D.new()
	sprite.centered = false
	sprite.offset = -NpcDefs.PIVOT
	sprite.sprite_frames = NpcDefs.build_frames(&"cabre")
	sprite.z_index = -1
	add_child(sprite)
	if sprite.sprite_frames != null:
		sprite.play(&"idle")
	_caption = _make_caption(Vector2.ZERO, "Cabre · Soins")
	if not _relic_def.is_empty():
		_relic_caption = _make_caption(RELIC_OFFSET, "Reliques")
		_relic_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _make_caption(offset: Vector2, value: String) -> Label:
	var label := Label.new()
	label.position = offset + Vector2(-125, -66)
	label.size.x = 250
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	label.text = value
	add_child(label)
	return label


func update_offer(hero: Hero, run: Dictionary, delta: float) -> void:
	_update_heal(hero, run, delta)
	if _relic_caption != null:
		_update_relic(hero, run, delta)


func _update_heal(hero: Hero, run: Dictionary, delta: float) -> void:
	var sold: bool = BiomeRoomState.read(run, BiomeLayout.MERCHANT).get(BiomeRoomState.HEAL_SOLD, false)
	var caption := "Cabre · Soin épuisé" if sold else "Cabre · Soins"
	if not sold and _in_reach(hero, global_position):
		var gold: int = run.get("biome_gold", 0)
		var hp: int = hero.health.hp
		var amount := mini(HealSource.heal_amount(hero.health.max_hp), hero.health.max_hp - hp)
		caption = "%d or · Solde %d" % [PRICE, gold]
		if amount <= 0:
			caption = "PV pleins · " + caption
		elif gold < PRICE:
			caption = "Or insuffisant · " + caption
		else:
			caption = "Maintenir %s · +%d PV\n%s" % [InputHints.key(&"interact"), amount, caption]
			if hero.intent.interact_held:
				_hold += delta
				if _hold >= HealSource.USE_TIME:
					# Transactions synchrones, sans signal avant la mise à jour des trois valeurs.
					run["biome_gold"] = gold - PRICE
					hero.health.hp = hp + amount
					BiomeRoomState.edit(run, BiomeLayout.MERCHANT)[BiomeRoomState.HEAL_SOLD] = true
					caption = "+%d PV · Soin épuisé\nSolde %d or" % [amount, gold - PRICE]
					Sfx.play(&"heal")
				_set_caption(_caption, caption)
				return
	_hold = 0.0
	_set_caption(_caption, caption)


func _update_relic(hero: Hero, run: Dictionary, delta: float) -> void:
	var state := BiomeRoomState.read(run, BiomeLayout.MERCHANT)
	var sold: bool = state.get(BiomeRoomState.RELIC_SOLD, false)
	var caption := "Relique vendue" if sold else "Reliques"
	if not sold and _in_reach(hero, global_position + RELIC_OFFSET):
		var gold: int = run.get("biome_gold", 0)
		var status := "Maintenir %s" % InputHints.key(&"interact")
		if hero.stat_relics.has(_relic):
			status = "Déjà équipée"
		elif hero.stat_relics.size() >= RelicDefs.SLOTS:
			status = "Inventaire plein"
		elif gold < RELIC_PRICE:
			status = "Or insuffisant"
		elif hero.intent.interact_held:
			_relic_hold += delta
			if _relic_hold >= RewardPedestal.TAKE_TIME and hero.add_stat_relic(_relic):
				run["biome_gold"] = gold - RELIC_PRICE
				state[BiomeRoomState.RELIC_SOLD] = true
				gold -= RELIC_PRICE
				status = "Achetée"
			_set_caption(_relic_caption, _relic_details(status, gold))
			return
		caption = _relic_details(status, gold)
	_relic_hold = 0.0
	_set_caption(_relic_caption, caption)


func _relic_details(status: String, gold: int) -> String:
	return "%s\n%s\n%d or · Solde %d\n%s" % [
		_relic_def["name"], _relic_def["desc"], RELIC_PRICE, gold, status]


func _in_reach(hero: Hero, point: Vector2) -> bool:
	if hero == null or hero.health == null or hero.absent or hero.is_dead() or hero.health.hp <= 0:
		return false
	var distance := (point - hero.global_position).abs()
	return distance.x <= REACH.x and distance.y <= REACH.y


func _set_caption(label: Label, value: String) -> void:
	if label != null:
		var font_size := GameSettings.font(12)
		if label.get_theme_font_size("font_size") != font_size:
			label.add_theme_font_size_override("font_size", font_size)
		if label.text != value:
			label.text = value
