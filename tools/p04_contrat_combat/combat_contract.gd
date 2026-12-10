extends RefCounted
## Pure candidate helper. No gameplay, no scene, no network side effects.
## Compile/test in isolated project before copying functions into existing code.
static func resolve(prefix: String, button: String, specialized: bool) -> Dictionary:
	if not prefix in ["", "C", "CC", "CCC", "CT", "T"] or not button in ["C", "T"]:
		return {"error": "invalid_input"}
	if prefix.is_empty():
		return _decision("C1", "C") if button == "C" else _decision("T_NEUTRAL", "T")
	match prefix + button:
		"CC": return _decision("C2", "CC")
		"CT": return _decision("H2", "CT")
		"CCC": return _decision("C3", "CCC")
		"CCCC": return _decision("C4", "", "CCCC")
		"CTT": return _decision("H3", "", "CTT")
		"CCCT":
			if specialized:
				return _decision("F4", "", "CCCT")
	return _decision("C_TRANSITION" if button == "C" else "T_TRANSITION", "")

static func _decision(role: String, next_prefix: String, official: String = "") -> Dictionary:
	return {"role": role, "next_prefix": next_prefix, "official": official}

static func scaled(t: Dictionary, speed: float) -> Vector3i:
	if not is_finite(speed) or speed < 0.5 or speed > 3.0:
		return Vector3i.ZERO
	return Vector3i(maxi(1, floori(float(t["startup"]) / speed + 0.5)), maxi(1, floori(float(t["active"]) / speed + 0.5)), maxi(1, floori(float(t["recovery"]) / speed + 0.5)))

static func phase_at(elapsed: int, t: Vector3i) -> String:
	if elapsed < 0 or t.x <= 0 or t.y <= 0 or t.z <= 0:
		return "invalid"
	if elapsed < t.x: return "startup"
	if elapsed < t.x + t.y: return "active"
	if elapsed < t.x + t.y + t.z: return "recovery"
	return "ready"

static func voluntary_defense_allowed(elapsed: int, t: Vector3i, light: bool) -> bool:
	var phase := phase_at(elapsed, t)
	return phase == "ready" or (phase == "startup" and light) or (phase == "recovery" and (light or elapsed >= t.x + t.y + floori(float(t.z) / 2.0)))

static func impact_due(elapsed: int, t: Vector3i) -> bool:
	return t.x > 0 and elapsed == t.x

## Uses declared active intervals and actual covered hero slots. Never cancels an already announced attack.
static func pressure_admit(candidate: Dictionary, committed: Array, margin: int = 21) -> bool:
	if int(candidate["active_start"]) >= int(candidate["active_end"]) or candidate["slots"].is_empty(): return false
	for old: Dictionary in committed:
		var shares := false
		for slot: Variant in candidate["slots"]:
			if old["slots"].has(slot):
				shares = true
				break
		if shares and int(candidate["active_start"]) < int(old["active_end"]) + margin and int(old["active_start"]) < int(candidate["active_end"]) + margin:
			return false
	return true
