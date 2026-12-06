extends RefCounted


func run(t: Node) -> void:
	var plans: Array[Dictionary] = [BiomeLayout.build_cretes(12345), BiomeLayout.build_foret(12345)]
	for plan: Dictionary in plans:
		for room_id: StringName in plan["rooms"]:
			var host_room := BiomeLayout.coop_room_def(room_id, plan)
			var guest_room := BiomeLayout.coop_room_def(room_id, plan)
			var geometry := BiomeLayout.coop_geometry(host_room)
			var guest_grid: TerrainGrid = guest_room["terrain"]
			guest_grid.back[0] = 1 if guest_grid.back[0] == 0 else 0
			var expected := MapPool.fingerprint(geometry)
			var differs := MapPool.fingerprint(BiomeLayout.coop_geometry(guest_room)) != expected
			var raw: Variant = MapPool.unpack(MapPool.pack(geometry), MapPool.NET_MAX_RAW)
			var applied := BiomeLayout.coop_apply_geometry(guest_room, raw, expected)
			t.check(differs and applied and MapPool.fingerprint(BiomeLayout.coop_geometry(guest_room)) == expected
				and BiomeLayout.coop_thresholds(guest_room) == BiomeLayout.coop_thresholds(host_room),
				"Coop V4 : %s conserve l’empreinte de l’hôte et ses seuils après transfert" % room_id)
