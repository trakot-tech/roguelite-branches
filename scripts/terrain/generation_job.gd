class_name GenerationJob
extends RefCounted
## Génération d'un secteur par TRANCHES (J8-b unité 6) : exactement la recherche de
## SectorGenerator.generate + SectorBuilder.build, découpée pour tenir dans le budget d'une image
## (données pures, sans fil ni nœud : fonctionne tel quel dans le navigateur).
## Le temps ne choisit JAMAIS la carte : seuls la graine, la version et le plafond d'essais comptent ;
## le budget par image ne fait que répartir le même calcul dans le temps. Résultat strictement
## identique à SectorBuilder.build(id, graine) (vérifié par tests/test_gen_job.gd).
##   var job := SectorBuilder.job(id, graine)
##   while not job.step(4000): await get_tree().process_frame   # 4 ms par image
##   var def := job.result()

var id: StringName
var seed_value: int
var _base: Dictionary
var _plan: Dictionary
var _gen: SectorGenerator
var _attempt: int = 0
var _res: Dictionary = {}
var _v: SectorValidator
var _last: Dictionary = {}
var _done: bool = false
var _result: Dictionary = {}
var _validating: bool = false
var _pheno_pending: bool = false
var _pheno: Dictionary = {}
## Prépare aussi l'habillage (TerrainSkin, hors de l'arbre) : le chargement du secteur n'a plus qu'à l'insérer.
var with_skin: bool = false
var _skin: TerrainSkin
var _skin_busy: bool = false
## Microsecondes consommées au total (mesure, pas décision).
var spent_usec: int = 0
## Plus longue étape insécable observée (mesure : l'à-coup le plus long d'une image).
var max_slice_usec: int = 0
## Idem par étape (diagnostic des à-coups) : « tentative », « validation:<étape> », « habillage ».
var slice_max: Dictionary = {}


func _init(p_id: StringName, p_seed: int) -> void:
	id = p_id
	seed_value = p_seed
	_base = SectorDefs.SECTORS[id]
	_plan = SectorPlans.PLANS[_base["generated"]]
	_gen = SectorGenerator.new(_plan)


## Tâche pour une définition DÉJÀ prête (réservoir de cartes) : seul l'habillage reste à préparer par tranches.
static func for_def(p_id: StringName, def: Dictionary) -> GenerationJob:
	var j := GenerationJob.new(p_id, int(def["gen"]["s"]))
	j._result = def
	j.with_skin = true
	j._skin = TerrainSkin.new()
	j._skin.build_begin(def["terrain"])
	j._skin_busy = true
	return j


func is_done() -> bool:
	return _done


## Définition terminée (valide seulement quand step() a renvoyé true).
func result() -> Dictionary:
	return _result


## Travaille au plus `budget_usec` (une étape indivisible peut dépasser). true quand c'est fini.
func step(budget_usec: int) -> bool:
	if _done:
		return true
	var t0: int = Time.get_ticks_usec()
	var deadline: int = t0 + budget_usec
	while not _done:
		var ti: int = Time.get_ticks_usec()
		var label: String = "tentative"
		if _skin_busy:
			label = "habillage"
		elif _pheno_pending:
			label = "phénomène"
		elif _validating:
			label = "validation:%d" % _v._st
		if _skin_busy:
			if _skin.build_step(deadline):
				_skin_busy = false
				_done = true
		elif _pheno_pending:
			_step_phenomena()
		elif _validating:
			if _v.run_step(deadline - Time.get_ticks_usec()):
				_validating = false
				_end_validation()
		else:
			_next_attempt()
		var now: int = Time.get_ticks_usec()
		max_slice_usec = maxi(max_slice_usec, now - ti)
		slice_max[label] = maxi(int(slice_max.get(label, 0)), now - ti)
		if not _done and now >= deadline:
			break
	spent_usec += Time.get_ticks_usec() - t0
	return _done


func _next_attempt() -> void:
	if _attempt >= _gen.try_count():
		_finish_failed()
		return
	var t: Vector2i = _gen.try_at(seed_value, _attempt)
	_res = _gen.generate_attempt(t.x, t.y)
	_attempt += 1
	if _res.is_empty():
		return
	_res["attempts"] = _attempt
	_v = SectorValidator.new(_res["grid"], _res["spawns"])
	_v.solid_masses_only = SectorGenerator.SOLID_MASSES and _plan.has("sculpt")
	_v.zones.assign(_res.get("zones", []))
	_v.min_loops = int(_plan.get("min_loops", 0))
	_v.run_begin()
	_validating = true


func _end_validation() -> void:
	var report: Dictionary = _v.report
	_res["report"] = report
	_res["validator"] = _v
	_last = _res
	if (report["errors"] as Array).is_empty():
		_res["ok"] = true
		# Définition sans tracés du phénomène ; ils suivent à la tranche suivante (même résultat que build()).
		_result = SectorBuilder.finish(id, _base, _res, _plan, false)
		_pheno = SectorBuilder.phenomena_begin(id, _result, _res)
		_pheno_pending = true


func _step_phenomena() -> void:
	if not SectorBuilder.phenomena_step(_result, _pheno):
		return
	_pheno_pending = false
	if with_skin and _result.has("terrain"):
		_skin = TerrainSkin.new()
		_skin.build_begin(_result["terrain"])
		_skin_busy = true
	else:
		_done = true


func _finish_failed() -> void:
	_result = SectorBuilder.fallback_def(id, seed_value)
	_done = true


## Habillage préparé (usage unique : le nœud passe à l'appelant) ; null si absent ou inachevé.
func take_skin() -> TerrainSkin:
	if not _done or _skin_busy:
		return null
	var sk := _skin
	_skin = null
	return sk


## Libère l'habillage préparé et jamais utilisé (nœud hors de l'arbre : pas de ramasse-miettes).
func discard() -> void:
	if _skin != null and is_instance_valid(_skin):
		_skin.free()
	_skin = null
