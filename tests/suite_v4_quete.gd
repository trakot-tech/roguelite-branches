extends RefCounted


func run(t: Node) -> void:
	_check_progression(t)
	_check_invalid_data(t)


func _check_progression(t: Node) -> void:
	var quest: ReaperQuest = ReaperQuest.new()
	t.check(quest.souls_count() == 0 and not quest.sanctuary_open()
		and not quest.reaper_unlocked() and not quest.record_secret_boss(),
		"Quête V4 : départ verrouillé et victoire secrète refusée")
	t.check(not quest.record_miniboss(&"biome_puits", &"patriarche")
		and not quest.record_miniboss(&"biome_puits", &"mini_boss_foret")
		and not quest.record_miniboss(&"biome_inconnu", &"mini_boss_puits")
		and not quest.record_miniboss(&"biome_inconnu", &"")
		and quest.souls_count() == 0, "Quête V4 : mauvaises rencontres ignorées")

	var starts: Array[StringName] = WorldGraph.starts()
	t.check(starts.size() == 3 and ReaperQuest.MINIBOSS_BY_BIOME.size() == 3,
		"Quête V4 : une âme par biome de départ")
	for index: int in range(starts.size()):
		var biome_id: StringName = starts[index]
		var miniboss_id: StringName = WorldGraph.biome(biome_id).get("mini_boss_id", &"")
		t.check(quest.record_miniboss(biome_id, miniboss_id)
			and not quest.record_miniboss(biome_id, miniboss_id)
			and quest.souls_count() == index + 1, "Quête V4 : âme unique pour %s" % biome_id)
		t.check(quest.sanctuary_open() == (index == 2) and not quest.reaper_unlocked(),
			"Quête V4 : état après %d âme(s)" % (index + 1))

		# Chaque âme survit à la lecture d'un nouveau profil entre deux expéditions.
		var saved: Dictionary = quest.to_dict()
		quest = ReaperQuest.from_dict(saved)
		t.check(quest.to_dict() == saved, "Quête V4 : sauvegarde après %d âme(s)" % (index + 1))
		if index < 2:
			t.check(not quest.record_secret_boss(), "Quête V4 : victoire secrète encore refusée")

	t.check(quest.record_secret_boss() and quest.reaper_unlocked()
		and not quest.record_secret_boss(), "Quête V4 : déblocage à la première victoire secrète")
	var saved_victory: Dictionary = quest.to_dict()
	var restored: ReaperQuest = ReaperQuest.from_dict(JSON.parse_string(JSON.stringify(saved_victory)))
	t.check(restored.to_dict() == saved_victory and restored.reaper_unlocked(),
		"Quête V4 : victoire et âmes conservées après un aller-retour JSON")


func _check_invalid_data(t: Node) -> void:
	for data: Variant in [null, [], 42, {}, {"souls": "biome_puits", "secret_boss_defeated": true}]:
		var empty_quest: ReaperQuest = ReaperQuest.from_dict(data)
		t.check(empty_quest.souls_count() == 0 and not empty_quest.reaper_unlocked(),
			"Quête V4 : données absentes ou invalides tolérées")

	var damaged: ReaperQuest = ReaperQuest.from_dict({
		"version": [],
		"souls": {&"biome_puits": true, "biome_cretes": 1, "biome_foret": "true", "inconnu": true, 5: true},
		"secret_boss_defeated": true,
	})
	t.check(damaged.to_dict()["souls"] == {"biome_puits": true}
		and not damaged.sanctuary_open() and not damaged.reaper_unlocked(),
		"Quête V4 : âme valide conservée malgré les autres champs abîmés")

	var future_data: Dictionary = {
		"version": ReaperQuest.VERSION + 1,
		"souls": {"biome_puits": true, "biome_cretes": true, "biome_foret": true, "biome_futur": true},
		"secret_boss_defeated": true,
		"champ_futur": {},
	}
	var future: ReaperQuest = ReaperQuest.from_dict(future_data)
	t.check(future.souls_count() == 3 and future.sanctuary_open() and future.reaper_unlocked()
		and future.to_dict()["version"] == ReaperQuest.VERSION,
		"Quête V4 : les champs connus survivent à la lecture d'une version future")
	future_data["secret_boss_defeated"] = "true"
	t.check(not ReaperQuest.from_dict(future_data).reaper_unlocked(),
		"Quête V4 : seule une victoire booléenne débloque la Faucheuse")
