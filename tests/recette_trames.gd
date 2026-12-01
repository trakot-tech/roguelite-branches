extends RefCounted

const MIN_FRAMES := 120
const MIN_EFFECT_FRAMES := 30
# Non-régression sur le runner GitHub sans GPU : maxima observés + 25 %, arrondis au ms supérieur.
const MAX_P95_MS := 65.0
const MAX_P99_MS := 87.0

var frames := PackedFloat64Array()
var effects := PackedFloat64Array()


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
	var p95 := percentile(frames, 0.95)
	var p99 := percentile(frames, 0.99)
	var effect_p95 := percentile(effects, 0.95)
	var effect_p99 := percentile(effects, 0.99)
	return {"frames": frames.size(), "effect_frames": effects.size(),
		"p95_ms": p95, "p99_ms": p99, "effect_p95_ms": effect_p95, "effect_p99_ms": effect_p99,
		"ok": frames.size() >= MIN_FRAMES and effects.size() >= MIN_EFFECT_FRAMES
			and maxf(p95, effect_p95) <= MAX_P95_MS and maxf(p99, effect_p99) <= MAX_P99_MS}
