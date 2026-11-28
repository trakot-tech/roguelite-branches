class_name RouteRunner
extends Node
## Outil de TEST et de démonstration : fait parcourir une expédition complète à un ou deux bots
## (refuge → route A ou B → carrefour → repaire → retour au refuge), en donnant à chaque bot son
## plan secteur par secteur. Les bots naviguent, combattent et se relèvent eux-mêmes.

signal finished(success: bool)

@export var route: String = "A"
## Passer aussi par les détours (trouvailles) : vérifie physiquement leur accessibilité.
@export var take_detours: bool = true

var arena: TestArena
var bots: Array[HeroBot] = []
var done: bool = false
var visited: Array[String] = []
var _left_refuge: bool = false


func start(p_arena: TestArena, p_bots: Array[HeroBot]) -> void:
	arena = p_arena
	bots = p_bots
	for b: HeroBot in bots:
		b.nav_arena = arena
	arena.sector_entered.connect(_on_sector_entered)
	_on_sector_entered(arena.encounter, "")


func _on_sector_entered(sector: StringName, _entry: String) -> void:
	visited.append(String(sector))
	if sector == SectorDefs.START and _left_refuge and not done:
		done = true
		finished.emit(true)
		for b: HeroBot in bots:
			b.set_plan([], &"")
		return
	if sector != SectorDefs.START:
		_left_refuge = true
	var points: Array[Vector2] = []
	var gate: StringName = &""
	var def: Dictionary = arena.sector_def() if arena.encounter == sector else SectorDefs.SECTORS[sector]
	match def["kind"]:
		"hub":
			gate = &"exit_a" if route == "A" else &"exit_b"
		"route", "convergence", "lair":
			if take_detours:
				for t: Vector2 in def["trouvailles"]:
					points.append(t)
			if not def["gates"].is_empty():
				gate = def["gates"][0]["id"]
	for b: HeroBot in bots:
		b.set_plan(points, gate)
