extends RefCounted
## [D] 10/12 (Conseil) : un cœur d'Organica quitté garde ses blessures ; s'il a été frappé pendant la visite, il en guérit la moitié.
## Pour le détruire, il faut donc lui retirer au moins la moitié de sa vie en une seule visite.

const MAX_HP: int = 400


func run(t: Node) -> void:
	var state := OrganicaState.begin(424242)
	var room: int = _heart_room(state)
	t.check(room >= 0, "Cœur blessé : la graine de test a bien un cœur debout")
	if room < 0:
		return
	t.check(state.heart_hp(room, MAX_HP) == MAX_HP, "Cœur blessé : sans blessure, il revient à pleine vie")
	state.set_heart_wound(room, 200, MAX_HP)
	t.check(state.heart_hp(room, MAX_HP) == 300,
		"Cœur blessé : quitté à 200/400, il revient à 300 (moitié de la blessure guérie) (%d)" % state.heart_hp(room, MAX_HP))
	state.set_heart_wound(room, 300, MAX_HP)
	state.set_heart_wound(room, 300, MAX_HP)
	state.set_heart_wound(room, 300, MAX_HP)
	t.check(state.heart_hp(room, MAX_HP) == 300,
		"Cœur blessé : entrer et sortir 3 fois sans le frapper ne le soigne pas (%d)" % state.heart_hp(room, MAX_HP))
	var fresh := OrganicaState.begin(424242)
	fresh.set_heart_wound(room, 280, MAX_HP)
	t.check(fresh.heart_hp(room, MAX_HP) == 340,
		"Cœur blessé : frappé de 30 %%, il revient avec 15 %% de blessure (%d)" % fresh.heart_hp(room, MAX_HP))
	t.check(OrganicaHeart.scar_tier(400, 400) == 0 and OrganicaHeart.scar_tier(300, 400) == 1
		and OrganicaHeart.scar_tier(150, 400) == 2 and OrganicaHeart.scar_tier(100, 400) == 3,
		"Cœur blessé : une fissure visible par palier franchi (75, 50, 25 % de vie)")
	state.set_heart_wound(room, 1, MAX_HP)
	t.check(state.heart_hp(room, MAX_HP) >= 1 and state.heart_hp(room, MAX_HP) <= MAX_HP,
		"Cœur blessé : toujours entre 1 PV et sa vie maximale")
	# 50 allers-retours à 150 dégâts par visite (moins de la moitié) : il ne meurt jamais.
	var hp: int = MAX_HP
	var never_dies: bool = true
	for visit: int in 50:
		hp = state.heart_hp(room, MAX_HP) - 150
		if hp <= 0:
			never_dies = false
			break
		state.set_heart_wound(room, hp, MAX_HP)
	t.check(never_dies, "Cœur blessé : sortir et revenir sans le battre en une visite ne suffit pas à le tuer")
	var saved: Dictionary = state.to_dict()
	var again: OrganicaState = OrganicaState.from_dict(saved)
	t.check(again != null and again.heart_hp(room, MAX_HP) == state.heart_hp(room, MAX_HP),
		"Cœur blessé : la reprise garde la même blessure")
	var old: Dictionary = saved.duplicate(true)
	old.erase("heart_wounds")
	var restored: OrganicaState = OrganicaState.from_dict(old)
	t.check(restored != null and restored.heart_hp(room, MAX_HP) == MAX_HP,
		"Cœur blessé : une ancienne sauvegarde sans blessures reste valide (cœur à pleine vie)")
	var bad: Dictionary = saved.duplicate(true)
	bad["heart_wounds"] = {room: 1000}
	var wrong_room: Dictionary = saved.duplicate(true)
	wrong_room["heart_wounds"] = {9999: 10}
	t.check(OrganicaState.from_dict(bad) == null and OrganicaState.from_dict(wrong_room) == null,
		"Cœur blessé : une blessure impossible (1000 ‰ ou salle sans cœur) est refusée")
	state.announce_contraction(room)
	t.check(not state.to_dict()["heart_wounds"].has(room) and state.heart_hp(room, MAX_HP) == MAX_HP,
		"Cœur blessé : un cœur détruit n'a plus de blessure gardée")


func _heart_room(state: OrganicaState) -> int:
	for room_id: int in 64:
		if state.standing_heart(room_id) != &"":
			return room_id
	return -1
