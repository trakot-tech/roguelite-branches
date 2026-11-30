extends RefCounted
## Trois compteurs par héros, transmis comme valeurs entières dans l'ordre ci-dessous.

enum Track { PRIMARY, ZONE, DODGE }

const TRACKS := [Track.PRIMARY, Track.ZONE, Track.DODGE]
const SABREUR_PRIMARY := [6, 15, 28]
const MAGE_PRIMARY := [10, 24, 45]
const ZONE := [3, 7, 12]
const DODGE := [2, 5, 9]

var _uses: Array[int] = [0, 0, 0]


func tier(track: int, mage: bool) -> int:
	var level: int = 0
	for threshold: int in _thresholds(track, mage):
		if _uses[track] >= threshold:
			level += 1
	return level


func record(track: int, mage: bool) -> void:
	_uses[track] = mini(_uses[track] + 1, int(_thresholds(track, mage).back()))


func snapshot() -> Array[int]:
	return _uses.duplicate()


func restore(raw: Variant, mage: bool) -> void:
	for track: int in TRACKS:
		var count: int = 0
		if raw is Array and track < raw.size() and raw[track] is int:
			count = clampi(int(raw[track]), 0, int(_thresholds(track, mage).back()))
		_uses[track] = count


func _thresholds(track: int, mage: bool) -> Array:
	match track:
		Track.PRIMARY:
			return MAGE_PRIMARY if mage else SABREUR_PRIMARY
		Track.ZONE:
			return ZONE
		_:
			return DODGE
