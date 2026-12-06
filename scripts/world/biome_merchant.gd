class_name BiomeMerchant
extends Node2D
## Marchand des salles de biome. Stock, or, PV et reliques suivent le dernier seuil validé.

const PRICE: int = 15
const RELIC_PRICE: int = PRICE   # Un coffre de la Réserve finance un soin ou une relique.
const RELIC_OFFSET := Vector2(145, 0)
const REACH := Vector2(26, 20)

var _holds: Dictionary = {}
var _caption: Label
var _relic_caption: Label
var _relic_holds: Dictionary = {}


## Fige le tirage dès l’entrée, avant l’écriture du point de reprise.
func stock_relic(run: Dictionary, seed: int, slot: int = NetSync.HOST_SLOT, individual: bool = false) -> void:
	var state := BiomeRoomState.shop(run, slot, individual, true)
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
	_relic_caption = _make_caption(RELIC_OFFSET, "Reliques")
	_relic_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_relic_caption.hide()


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


func update_offer(hero: Hero, run: Dictionary, delta: float, individual: bool = false,
		display: bool = true, authoritative: bool = true, confirmed_gold: int = 0) -> void:
	if not is_instance_valid(hero):
		return
	var slot: int = hero.player_slot
	var stock := BiomeRoomState.shop(run, slot, individual)
	var gold: int = int(run.get("biome_gold", 0))
	if individual:
		gold = BiomeRoomState.coop_gold(run, slot) if authoritative else confirmed_gold
	_update_heal(hero, run, stock, gold, delta, individual, display, authoritative)
	var relic := StringName(stock.get(BiomeRoomState.RELIC_OFFER, ""))
	if display:
		_relic_caption.visible = relic != &""
	if relic != &"":
		_update_relic(hero, run, stock, relic, gold, delta, individual, display, authoritative)


func _update_heal(hero: Hero, run: Dictionary, stock: Dictionary, gold: int, delta: float,
		individual: bool, display: bool, authoritative: bool) -> void:
	var slot: int = hero.player_slot
	var sold: bool = stock.get(BiomeRoomState.HEAL_SOLD, false)
	var caption := "Cabre · Soin épuisé" if sold else "Cabre · Soins"
	var held: float = 0.0
	if not sold and _in_reach(hero, global_position):
		var hp: int = hero.health.hp
		var amount := mini(HealSource.heal_amount(hero.health.max_hp), hero.health.max_hp - hp)
		caption = "%d or · Solde %d" % [PRICE, gold]
		if amount <= 0:
			caption = "PV pleins · " + caption
		elif gold < PRICE:
			caption = "Or insuffisant · " + caption
		else:
			caption = "Maintenir %s · +%d PV\n%s" % [InputHints.key(&"interact"), amount, caption]
			if authoritative and hero.intent.interact_held:
				held = float(_holds.get(slot, 0.0)) + delta
				if held >= HealSource.USE_TIME:
					_debit(run, slot, PRICE, individual)
					hero.health.hp = hp + amount
					BiomeRoomState.shop(run, slot, individual, true)[BiomeRoomState.HEAL_SOLD] = true
					caption = "+%d PV · Soin épuisé\nSolde %d or" % [amount, gold - PRICE]
					held = 0.0
					if display:
						Sfx.play(&"heal")
	_holds[slot] = held
	if display:
		_set_caption(_caption, caption)


func _update_relic(hero: Hero, run: Dictionary, stock: Dictionary, relic: StringName, gold: int,
		delta: float, individual: bool, display: bool, authoritative: bool) -> void:
	var slot: int = hero.player_slot
	var sold: bool = stock.get(BiomeRoomState.RELIC_SOLD, false)
	var caption := "Relique vendue" if sold else "Reliques"
	var held: float = 0.0
	if not sold and _in_reach(hero, global_position + RELIC_OFFSET):
		var status := "Maintenir %s" % InputHints.key(&"interact")
		if hero.stat_relics.has(relic):
			status = "Déjà équipée"
		elif hero.stat_relics.size() >= RelicDefs.SLOTS:
			status = "Inventaire plein"
		elif gold < RELIC_PRICE:
			status = "Or insuffisant"
		elif authoritative and hero.intent.interact_held:
			held = float(_relic_holds.get(slot, 0.0)) + delta
			if held >= RewardPedestal.TAKE_TIME and hero.add_stat_relic(relic):
				_debit(run, slot, RELIC_PRICE, individual)
				stock[BiomeRoomState.RELIC_SOLD] = true
				gold -= RELIC_PRICE
				status = "Achetée"
				held = 0.0
		if display:
			var def := RelicStats.definition(relic)
			caption = "%s\n%s\n%d or · Solde %d\n%s" % [
				def["name"], def["desc"], RELIC_PRICE, gold, status]
	_relic_holds[slot] = held
	if display:
		_set_caption(_relic_caption, caption)


func reset_hold(slot: int) -> void:
	_holds.erase(slot)
	_relic_holds.erase(slot)


func _debit(run: Dictionary, slot: int, price: int, individual: bool) -> void:
	if individual:
		BiomeRoomState.add_coop_gold(run, slot, -price)
	else:
		run["biome_gold"] = int(run.get("biome_gold", 0)) - price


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
