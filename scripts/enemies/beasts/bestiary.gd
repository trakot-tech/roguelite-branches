class_name Bestiary
extends RefCounted
## V2.4 — les dix espèces, leurs paliers et la composition des rencontres d'un secteur de route.
## Une partie des postes de fantassins V1 accueille un groupe d'une espèce du palier courant (même « poids »
## de menace : jamais plus dur qu'avant en nombre). Tirage reproductible (graine du monde, expédition, secteur).
## Paliers d'ambiance : 0 nature, 1 premières anomalies, 2 corruption, 3 indicible. Valeurs [T].

## Désactivé par les suites V1 et les scénarios réseau V1 (mesures comparables) ; actif en jeu.
static var enabled: bool = true

const DIR: String = "res://scripts/enemies/beasts/"
## threat : poids d'un individu (un fantassin V1 = 1) ; pack : taille du groupe [min, max].
const SPECIES: Dictionary = {
	&"loup": {"label": "Loup sauvage", "tier": 0, "threat": 0.6, "pack": [2, 3], "variants": [1, 2, 3, 4, 5]},
	&"sanglier": {"label": "Sanglier", "tier": 0, "threat": 1.0, "pack": [1, 1], "variants": [1, 2, 4, 5]},
	&"rat_geant": {"label": "Rat géant", "tier": 0, "threat": 0.3, "pack": [3, 5], "variants": [2, 5]},
	&"chauve_souris": {"label": "Chauve-souris", "tier": 0, "threat": 0.5, "pack": [1, 2], "variants": [3, 4]},
	&"araignee": {"label": "Araignée venimeuse", "tier": 1, "threat": 0.8, "pack": [1, 2], "variants": [1, 3, 5]},
	&"scarabee": {"label": "Scarabée cuirassé", "tier": 1, "threat": 1.0, "pack": [1, 1], "variants": [1, 2, 4]},
	&"cerf_maudit": {"label": "Cerf maudit", "tier": 2, "threat": 1.6, "pack": [1, 1], "variants": [1, 3, 5]},
	&"parasite": {"label": "Parasite du néant", "tier": 2, "threat": 0.5, "pack": [1, 1], "variants": [5]},
	&"chevalier_dechu": {"label": "Chevalier déchu", "tier": 2, "threat": 1.8, "pack": [1, 1], "variants": [1, 2, 5]},
	&"spectre_abyssal": {"label": "Spectre abyssal", "tier": 3, "threat": 1.5, "pack": [1, 1], "variants": [1, 3, 4]},
}
## Part des postes de fantassins confiés au bestiaire.
const CONVERT_SHARE: float = 0.6
const ELITE_CHANCE: float = 0.35
const ELEMENT_CHANCE_BASE: float = 0.08
const ELEMENT_CHANCE_PER_TIER: float = 0.08
const PACK_SPREAD: float = 20.0


static func active() -> bool:
	if not enabled:
		return false
	var args := OS.get_cmdline_user_args()
	if args.has("--bestiaire"):
		return true
	for a: String in args:
		if a.begins_with("--net-test"):
			return false
	return true


static func script_path(kind: StringName) -> String:
	return DIR + String(kind) + ".gd"


static func create(kind: StringName, variant: int = 0) -> Beast:
	var b: Beast = (load(script_path(kind)) as GDScript).new()
	b.set_variant(variant)
	return b


## Palier d'un secteur : profondeur dans l'expédition (1 = premier secteur de route), décalé par la corruption (V2.6).
static func tier_for(depth: int, shift: int = 0) -> int:
	return clampi(depth - 1 + shift, 0, 3)


static func species_for_tier(tier: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: StringName in SPECIES:
		if int(SPECIES[k]["tier"]) <= tier:
			out.append(k)
	return out


## Composition : {"grunts": postes restés aux fantassins, "beasts": [{kind, pos, variant}]}.
static func compose(grunt_spots: Array, tier: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var kept: Array = []
	var beasts: Array = []
	var pool := species_for_tier(tier)
	var elite_done: bool = false
	for i: int in grunt_spots.size():
		var pos: Vector2 = grunt_spots[i]
		# Toujours au moins un fantassin V1 dans un secteur qui en compte trois ou plus.
		var last_grunt: bool = kept.is_empty() and grunt_spots.size() >= 3 and i == grunt_spots.size() - 1
		if last_grunt or rng.randf() >= CONVERT_SHARE or pool.is_empty():
			kept.append(pos)
			continue
		var kind: StringName = _pick(pool, tier, rng)
		var sp: Dictionary = SPECIES[kind]
		var n: int = clampi(roundi(1.0 / float(sp["threat"])), int(sp["pack"][0]), int(sp["pack"][1]))
		for j: int in n:
			var v: int = 0
			var allowed: Array = sp["variants"]
			if not elite_done and tier >= 1 and allowed.has(1) and rng.randf() < ELITE_CHANCE:
				v = 1
				elite_done = true
			elif rng.randf() < ELEMENT_CHANCE_BASE + ELEMENT_CHANCE_PER_TIER * tier:
				var elems: Array = allowed.filter(func(x: int) -> bool: return x != 1)
				if not elems.is_empty():
					v = int(elems[rng.randi() % elems.size()])
			var off: float = (j - (n - 1) / 2.0) * PACK_SPREAD
			beasts.append({"kind": kind, "pos": pos + Vector2(off, 0), "variant": v})
	return {"grunts": kept, "beasts": beasts}


## Les espèces du palier courant sont plus probables (poids 3) que celles des paliers précédents (poids 1).
static func _pick(pool: Array[StringName], tier: int, rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	for k: StringName in pool:
		total += 3.0 if int(SPECIES[k]["tier"]) == tier else 1.0
	var r: float = rng.randf() * total
	for k: StringName in pool:
		r -= 3.0 if int(SPECIES[k]["tier"]) == tier else 1.0
		if r <= 0.0:
			return k
	return pool[pool.size() - 1]
