extends RefCounted
## Pure comparison of disposable recipe observations. No game state is changed.

const VALUE_KEYS := ["xp", "gold", "essence", "kills", "elites"]

static func compare(before: Dictionary, after: Dictionary, expected: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	for key: String in VALUE_KEYS:
		var delta: int = int(after.get(key, -1000000)) - int(before.get(key, 0))
		if delta != int(expected.get(key, 0)):
			problems.append("%s %+d (attendu %+d)" % [key, delta, int(expected.get(key, 0))])
	var old: Array = before.get("receipts", [])
	var now: Array = after.get("receipts", [])
	var added := now.filter(func(id: Variant) -> bool: return id not in old)
	if now.size() != old.size() + added.size() or not old.all(func(id: Variant) -> bool: return id in now):
		problems.append("un reçu antérieur a disparu")
	if added.size() != int(expected.get("count", 0)):
		problems.append("%d nouveaux reçus (attendu %d)" % [added.size(), int(expected.get("count", 0))])
	for id: Variant in expected.get("known", []):
		if id not in added:
			problems.append("reçu d’un événement attendu absent")
	return problems
