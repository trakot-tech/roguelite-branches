extends RefCounted

const MIN_FRAMES := 120
const MIN_EFFECT_FRAMES := 30
# Non-régression sur le runner GitHub sans GPU : maxima observés + 25 %, arrondis au ms supérieur.
const MAX_P95_MS := 65.0
const MAX_P99_MS := 87.0
## Processeurs GitHub lents, mesurés sur du code inchangé (maxima 80,9 / 104,7 ms, + 25 %). Voir docs/v2/V2_0_TESTS_INSTABLES.md.
## Tout autre processeur, connu ou non, garde les limites strictes ci-dessus.
const SLOW_CPUS: Array[String] = ["EPYC 7763", "8370C"]
const SLOW_MAX_P95_MS := 102.0
const SLOW_MAX_P99_MS := 131.0

var frames := PackedFloat64Array()
var effects := PackedFloat64Array()
## Nom du processeur ; vide = limites strictes. Renseigné par la mesure réelle, jamais par les tests de bornes.
var cpu: String = ""


static func is_slow_cpu(cpu_name: String) -> bool:
	for slow: String in SLOW_CPUS:
		if cpu_name.contains(slow):
			return true
	return false


func add_frame(ms: float, effect: bool) -> void:
	frames.append(ms)
	if effect:
		effects.append(ms)


static func percentile(samples: PackedFloat64Array, fraction: float) -> float:
	if samples.is_empty():
		return -1.0
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[ceili(sorted.size() * fraction) - 1]


func result() -> Dictionary:
	var slow := is_slow_cpu(cpu)
	var max_p95: float = SLOW_MAX_P95_MS if slow else MAX_P95_MS
	var max_p99: float = SLOW_MAX_P99_MS if slow else MAX_P99_MS
	var p95 := percentile(frames, 0.95)
	var p99 := percentile(frames, 0.99)
	var effect_p95 := percentile(effects, 0.95)
	var effect_p99 := percentile(effects, 0.99)
	return {"frames": frames.size(), "effect_frames": effects.size(),
		"p95_ms": p95, "p99_ms": p99, "effect_p95_ms": effect_p95, "effect_p99_ms": effect_p99,
		"ok": frames.size() >= MIN_FRAMES and effects.size() >= MIN_EFFECT_FRAMES
			and maxf(p95, effect_p95) <= max_p95 and maxf(p99, effect_p99) <= max_p99}
