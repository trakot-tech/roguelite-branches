extends TestArena
## Instrumentation du banc, montée sur l'instance de la scène habituelle.

var passage: Dictionary = {}
var nav_first_ms: float = 0.0
var nav_hits: int = 0


func _travel_to_sector(destination: StringName, entry: String, starts_rooms: bool = false,
		opens_shortcut: bool = false) -> bool:
	var start := Time.get_ticks_usec()
	var h := local_hero()
	var sample := {"hp": h.health.hp if h != null and h.health != null else 0,
		"gold": int(run.get("biome_gold", 0)), "nav_ms": nav_first_ms, "nav_hits": nav_hits}
	var ok := super._travel_to_sector(destination, entry, starts_rooms, opens_shortcut)
	sample["ms"] = (Time.get_ticks_usec() - start) / 1000.0
	sample["ok"] = ok
	passage = sample
	if ok:
		if h != null:
			sample["arrival"] = [h.global_position.x, h.global_position.y]
		nav_first_ms = 0.0
		nav_hits = 0
	return ok


func nav_sim() -> ReachSim:
	if _current_def.has("nav"):
		nav_hits += 1
		return super.nav_sim()
	var start := Time.get_ticks_usec()
	var sim := super.nav_sim()
	if sim != null:
		nav_first_ms += (Time.get_ticks_usec() - start) / 1000.0
	return sim
