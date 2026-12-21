class_name TestArena
extends Node2D

const P04_PREVIEW := preload("res://scripts/core/production04_preview.gd")
const G09 = preload("res://scripts/progression/p04_g09_profile_migration.gd")
## Monde de jeu du prototype : expédition (refuge → route A ou B → carrefour → repaire) et
## rencontres de test (touches 1/2/3). Solo, ou coop en ligne à deux (hôte autoritaire, NetSync).
## Géométrie placeholder construite en code depuis SectorDefs (validée par RunGraph).
##
## Règles d'équipe : PV individuels ; un héros à 0 PV est à terre (réanimable) ; l'équipe échoue
## quand tous les présents sont à terre ; une victoire est créditée à chaque joueur de l'équipe.
## Expédition : on change de secteur en se tenant dans une sortie physique, TOUTE l'équipe
## présente, debout [P] ; aucune sortie gratuite vers le refuge en cours de route ; échec d'équipe
## → retour au refuge ; victoire au repaire → ouverture du retour provisoire (pas une run réussie).

signal encounter_cleared(encounter: StringName)
## Résultat d'une rencontre : {"enc", "result" ("victory"/"defeat"), "slots": crédités}.
signal encounter_outcome(outcome: Dictionary)
## Changement de secteur effectué (hôte/solo) : (secteur, entrée).
signal sector_entered(sector: StringName, entry: String)
## Mesure facultative après l'écriture du point de reprise.
signal sector_travel_measured(destination: StringName, entry: String, ok: bool, milliseconds: float)
## Réponse de préparation reçue et corrélée à la visite active.
signal coop_travel_checked(serial: int, visit: int, ready: bool)
signal coop_travel_cancelled(serial: int, visit: int, disconnected: bool)

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/training_dummy.tscn")
## Mannequin d'entraînement du Refuge (recul, pause d'impact, éclats, son ; GPT de Bobby, CB-20261217-04).
const REFUGE_DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/refuge_training_dummy.tscn")
const REFUGE_BACKDROP: Script = preload("res://scripts/visual/refuge_backdrop.gd")
## Recette interne, désactivée par défaut. Ne pas réutiliser les sauvegardes de la partie normale.
var expedition_cloche_essai := false
## Posé par le menu : la première expédition est le début normal de la partie solo (décision du joueur, 19/12).
var expedition_cloche_jeu := false
var _cabane: ExpeditionCloche
var _expedition_approach: Beast
var _expedition_rope_arrival := false
var _expedition_arrival_title := ""
var _expedition_wolf_grace := 0.0
var _expedition_gripped := false
const EXPEDITION_FINISH := preload("res://scripts/visual/expedition_rope_finish.gd")
const EXPEDITION_HUD := preload("res://scripts/ui/expedition_cloche_hud.gd")
var _expedition_fx: Node2D
var _expedition_camera_splice := Vector2.ZERO
var _expedition_guest_camera_visit := -1
var _expedition_guest_camera_pixel := Vector2.ZERO
var _expedition_camera_elapsed := 0.0
const EXPEDITION_CAMERA_SETTLE := 0.80
const EXPEDITION_RAT_FEET := Vector2(1210, 866)
const EXPEDITION_WOLF_FEET := Vector2(215, ExpeditionCloche.FLOOR_Y)
var _cloche_jour := false
var _cloche_save_path := ""
var _cloche_ever_rang := false
var _cloche_saved := false

func _cloche_restore() -> void:
	var record := ExpeditionCloche.read_day(_cloche_save_path)
	if not record.is_empty():
		_cloche_ever_rang = true
		_cloche_jour = true
		_cloche_saved = true

## Premier lancement d'un dossier de partie sous la première expédition : un ancien monde avancé garde le jour,
## un monde neuf reçoit son témoin de nuit (une mort ou une expédition ratée ne lèvera jamais le jour seule).
func _cloche_first_start() -> void:
	if not expedition_cloche_jeu or _cloche_save_path.is_empty() or _cloche_jour or not _cloche_essai_actif():
		return
	var dir := _cloche_save_path.get_base_dir()
	if FileAccess.file_exists(dir.path_join(ExpeditionCloche.NIGHT_FILE)):
		return
	if _world_from_file and (world.expeditions_completed > 0 or world.tier_boss_defeats > 0):
		_cloche_ever_rang = true
		_cloche_jour = true
		_cloche_checkpoint()
	else:
		SaveStore.write(dir.path_join(ExpeditionCloche.NIGHT_FILE), ExpeditionCloche.NIGHT_KIND, {"version": 1})


func _cloche_checkpoint() -> void:
	if not _cloche_ever_rang or _cloche_save_path.is_empty() or _cloche_saved:
		return
	if ExpeditionCloche.save_day(_cloche_save_path):
		_cloche_saved = true
	elif is_instance_valid(hud):
		hud.banner = "La cloche a sonné, mais l’état de l’essai n’a pas pu être sauvegardé."


## Vrai pendant la première expédition (solo, ou à deux côté hôte et côté invité d'après l'instantané).
func _cloche_essai_actif() -> bool:
	if net.is_client():
		return _cloche_remote_active
	if not expedition_cloche_essai:
		return false
	if net.is_host():
		return expedition_cloche_jeu and coop_biomes_active
	return heroes.size() == 1

## Jeu à deux : drapeaux reçus de l'hôte (actif, jour).
var _cloche_remote_active := false
const ROPE_RETURN_HINT := "Le retour attend toute l'équipe."

## Côté hôte : [actif, jour, état de la cabane] ; vide hors expédition.
func cloche_net_state() -> Array:
	if net.is_client() or not _cloche_essai_actif():
		return []
	var out: Array = [1, 1 if _cloche_jour else 0]
	if encounter == BiomeLayout.FORET_ENTRY and is_instance_valid(_cabane):
		out.append(_cabane.net_state())
	return out

## Côté invité, avant tout chargement de carte (même ordre que le drapeau « bourg »).
func _cloche_apply_flags(state: Variant) -> void:
	var arr: Array = state if state is Array else []
	_cloche_remote_active = arr.size() >= 2 and int(arr[0]) == 1
	if _cloche_remote_active:
		_cloche_jour = int(arr[1]) == 1

var _coop_bell_objective_started := false
var _coop_bell_objective_left := 0.0

## Présentation locale de l'état autoritaire existant. L'invite de portée reste indépendante.
func _update_coop_bell_objective(delta: float) -> void:
	var waiting := (net.is_host() or net.is_client()) and _cloche_essai_actif() \
		and encounter == BiomeLayout.FORET_ENTRY and not _client_loading and is_instance_valid(_cabane) \
		and _cabane.phase == ExpeditionCloche.Phase.CLOCHE and _cabane.rang == 0
	if not waiting:
		_coop_bell_objective_started = false
		_coop_bell_objective_left = 0.0
		hud.show_coop_bell_objective(0.0)
		return
	if not _coop_bell_objective_started:
		_coop_bell_objective_started = true
		_coop_bell_objective_left = ExpeditionCloche.BELL_OBJECTIVE_SECONDS
	else:
		_coop_bell_objective_left = maxf(0.0, _coop_bell_objective_left - delta)
	var me := local_hero()
	var show := _cabane.interior and is_instance_valid(me) and not me.is_dead() and not me.absent \
		and not _cabane.bell_available(me.global_position)
	hud.show_coop_bell_objective(minf(1.0, _coop_bell_objective_left * 3.0) if show else 0.0)


func _cloche_apply_remote(state: Variant) -> void:
	var arr: Array = state if state is Array else []
	if arr.size() < 3 or not arr[2] is Array or encounter != BiomeLayout.FORET_ENTRY or _client_loading:
		return
	if not is_instance_valid(_cabane):
		_mount_cabane_view()  # l'invité monte le décor dès que l'hôte annonce la cabane (acteurs par l'instantané)
	var h := local_hero()
	_cabane.apply_net_state(arr[2], h.global_position if h != null else Vector2(INF, INF))
	for node: Node in actors.get_children():
		if node is CabanePredateur:
			(node as CanvasItem).visible = _cabane.interior
	gate_hint = _cabane.prompt_for(h.global_position) if h != null else ""

func _cloche_step(delta: float) -> bool:
	if not _cloche_essai_actif():
		return false
	if net.is_client():
		return encounter == BiomeLayout.FORET_ENTRY and is_instance_valid(_cabane)
	if net.is_host():
		return _cloche_team_step(delta)
	var expedition_hud := hud as EXPEDITION_HUD
	if expedition_hud != null:
		expedition_hud.bell_objective_alpha = 0.0
	if encounter != BiomeLayout.FORET_ENTRY or not is_instance_valid(_cabane):
		return false
	var h := local_hero()
	if h != null and not h.is_dead():
		_expedition_wolf_grace = maxf(0.0, _expedition_wolf_grace - delta)
		if _expedition_rope_arrival and not h.on_rope and h._rope_exit_time <= 0.0 and h.is_on_floor():
			_expedition_rope_arrival = false
			hud.encounter_name = _expedition_arrival_title
			h.rope = Rect2()
			_expedition_wolf_grace = 0.40
			Sfx.play(&"expedition_rope_land")
			if is_instance_valid(_expedition_fx):
				_expedition_fx.set("landing_world", h.global_position)
				_expedition_fx.set("dust", 0.16)
		var leave := _cabane.advance(delta, h.global_position, h.intent.interact_held)
		if is_instance_valid(_expedition_approach):
			_expedition_approach.visible = not _cabane.interior and not _expedition_rope_arrival
			_expedition_approach.set_physics_process(not _cabane.interior)
			_expedition_approach.set_meta(&"cloche_loup_attend",
				_expedition_rope_arrival or _expedition_wolf_grace > 0.0)
			# Le loup reste de son côté du seuil même si le joueur recule vers la cabane.
			_expedition_approach.global_position.x = minf(ExpeditionCloche.LOUP_STOP_X, _expedition_approach.global_position.x)
		gate_hint = _cabane.prompt_for(h.global_position)
		if expedition_hud != null:
			expedition_hud.bell_objective_alpha = _cabane.bell_objective_alpha()
		if _cabane.rang > 0 and not _cloche_ever_rang:
			_cloche_ever_rang = true
			_cloche_checkpoint() # sauvegarde immédiate, même si on ferme pendant l’aube
		if _cabane.phase == ExpeditionCloche.Phase.JOUR:
			_cloche_jour = true
		if leave:
			_travel_to_sector.call_deferred(SectorDefs.START, "home")
	return true

## Jeu à deux (hôte) : la cabane avance pour toute l'équipe ; une seule pièce partagée, retour ensemble.
func _cloche_team_step(delta: float) -> bool:
	if encounter != BiomeLayout.FORET_ENTRY or not is_instance_valid(_cabane):
		return false
	var visitors: Array = []
	var team := present_heroes()
	for h: Hero in team:
		if not h.is_dead():
			visitors.append([h.player_slot, h.global_position, h.intent.interact_held])
	var me := local_hero()
	var result := _cabane.team_advance(delta, visitors, me.global_position if me != null else Vector2(INF, INF))
	if result["enter"]:
		for h: Hero in team:
			if _cabane.to_local(h.global_position).x < ExpeditionCloche.LEFT_OUT_X \
					or _cabane.to_local(h.global_position).x > ExpeditionCloche.DOOR_OUT_X \
					or not _cabane.door_available(h.global_position):
				_cloche_move_hero(h, _cabane.inside_feet())
	elif int(result["exit_side"]) != 0:
		var side: int = result["exit_side"]
		for h: Hero in team:
			var local_x := _cabane.to_local(h.global_position).x
			if local_x >= ExpeditionCloche.LEFT_OUT_X and local_x <= ExpeditionCloche.DOOR_OUT_X:
				_cloche_move_hero(h, _cabane.outside_feet(side))
	if is_instance_valid(_cabane.foe):
		_cabane.foe.visible = _cabane.interior
	if is_instance_valid(_expedition_approach):
		_expedition_approach.set_physics_process(not _cabane.interior)
		_expedition_approach.visible = not _cabane.interior
		_expedition_approach.global_position.x = minf(ExpeditionCloche.LOUP_STOP_X, _expedition_approach.global_position.x)
	gate_hint = _cabane.prompt_for(me.global_position) if me != null else ""
	if _cabane.rang > 0 and not _cloche_ever_rang:
		_cloche_ever_rang = true
		_cloche_checkpoint()
	if _cabane.phase == ExpeditionCloche.Phase.JOUR:
		_cloche_jour = true
	if result["leave"] and not _coop_gate_in_progress and (_coop_team_ready() or _coop_c1_guest_absent()):
		_cloche_team_return.call_deferred()
	elif result["some_leave"]:
		gate_hint = ROPE_RETURN_HINT
	return true

func _mount_cabane_view() -> void:
	_cabane = ExpeditionCloche.new()
	_cabane.name = "ExpeditionCloche"
	_cabane.position.x = ExpeditionCloche.CABANE_SHIFT
	level.add_child(_cabane)
	_mount_expedition_fissure(EXPEDITION_SPLICE_FORET_ANCHOR, false)
	_cabane.bind_forest_views(level)

func _cloche_move_hero(h: Hero, feet: Vector2) -> void:
	h.global_position = feet
	h.velocity = Vector2.ZERO

func _cloche_team_return() -> void:
	if _coop_gate_in_progress or encounter != BiomeLayout.FORET_ENTRY:
		return
	_coop_gate_in_progress = true
	for gate: SectorGate in gates:
		gate.hold = 0.0
	_travel_to_sector(SectorDefs.START, "home")
	_coop_gate_in_progress = false

## Prolonge seulement le témoin solo : le pied du massif reste sur le même sol.
## La vraie carte / son identité réseau ne sont pas remplacées.
func _expedition_road_beyond_cabane(def: Dictionary) -> void:
	var old: TerrainGrid = def.get("terrain")
	if old == null or old.width < 5:
		return
	var forest := TerrainGrid.new(old.width + 26, old.height)
	forest.style = old.style
	forest.origin = old.origin
	for x: int in forest.width - 2:
		var from_x := mini(x, old.width - 3)
		for y: int in old.height:
			var src := y * old.width + from_x
			var dst := y * forest.width + x
			forest.cells[dst] = old.cells[src]
			forest.back[dst] = old.back[src]
			forest.mat[dst] = old.mat[src]
			forest.supports[dst] = old.supports[src]
	var size := forest.size_px()
	var walls := forest.merged_rects(TerrainGrid.SOLID)
	walls.append(Rect2(0, -64, size.x, 64))
	def["terrain"] = forest
	def["solid"] = walls
	def["width"] = size.x


const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/enemies/boss_draft.tscn")
const LANCEUR_SCENE: PackedScene = preload("res://scenes/enemies/lanceur.tscn")
const MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
## Lieu d'habillage du secteur courant (&"" = ancien rendu en rectangles teintés).
var _decor_place: StringName = &""
## J8-b u7 : en J8, les sites fixes (refuge, carrefour, repaire) sont habillés par TerrainSkin (grille visuelle).
## Faux = fonds et tuiles peints J7 (repli). Sans effet hors generated_routes.
var site_skin_enabled: bool = false  # [D] 29/11 ; u11 : réévalué avec l'atlas peint, reste faux (planches moins riches que les tuiles J7, voir docs/J8B_U11_RAPPORT.md)
var _site_grids: Dictionary = {}
## J8-b u8-10 : en J8, les sites fixes (refuge, carrefour, repaire et rencontres des chefs) sont CREUSÉS dans la montagne
## (SiteDug : grille d'auteur, collisions venues de la grille, aucune plateforme flottante). Faux = rectangles J7
## (puis, si `site_skin_enabled`, l'habillage visuel de l'unité 7). Sans effet hors generated_routes.
var dug_sites_enabled: bool = true
## Brume des filets (MistDefs) : planifiée à chaque départ ; un test peut la couper pour isoler un autre système.
var mist_cycles_enabled: bool = true

const GROUND_COLOR := Color(0.27, 0.29, 0.38)
const PLATFORM_COLOR := Color(0.4, 0.43, 0.55)
const RESPAWN_DELAY: float = 1.5
const BACK_TO_MENU_DELAY: float = 2.5
const GUEST_SPAWN_OFFSET := Vector2(24, 0)
const G08_WELCOME_RADIUS := 52.0  # le placement automatique des deux héros reste hors portée
const REJOIN_IFRAMES: float = 1.5
const REJOIN_PROTECTION_COOLDOWN: float = 30.0
## Délai minimal entre deux changements de héros (outil de test, sans avantage).
const SWAP_COOLDOWN_MS: int = 1000
const CAMERA_OFFSET := Vector2(0, -40)
const ENCOUNTER_ORDER: Array[StringName] = [&"training", &"grunts", &"boss"]
## Alias conservé pour les tests existants.
const ENCOUNTERS: Dictionary = SectorDefs.SECTORS
## Résultats conservés (et répliqués) : les plus récents seulement.
const MAX_OUTCOMES: int = 20

@export var start_encounter: StringName = &"training"
## Désactivé par les tests et rapports (une équipe à terre le reste).
@export var auto_respawn: bool = true
@export var boss_seed: int = 1
## Gardé jusqu'à la sortie de l'arène, après les écritures de fin de session.
var save_session_lease: SaveSessionLease
var g09_profile_result: G09.Result = G09.Result.OFF
var g09_profile_notice: String = ""
var _g09_attempts: Dictionary = {}
## Dossier des sauvegardes (J6). Vide = aucune écriture disque (tests, outils) ; le menu fournit
## « user://save ». Monde écrit au refuge ; point de reprise technique à l'entrée des secteurs.
@export var save_dir: String = ""
## Profil du joueur local (unité 7) : fichier séparé du monde, voisin du dossier de sauvegarde.
var profile: PlayerProfile = null
var profile_path: String = ""
var guest_members: Dictionary = {}
var _guest_roster_received: bool = false
var _guest_profile_dirty: bool = false
## V2.5 : or gagné par le joueur local pendant l'expédition (la moitié est perdue si l'équipe tombe).
## V2.8 — essence donnée à chaque joueur quand une horde corrompue est vaincue.
const HORDE_ESSENCE: int = 5
var _run_gold: int = 0
## V2.5 : talents à réappliquer aux héros (carnet modifié, résumé de l'invité reçu, héros changé).
var _progress_dirty: bool = true
var _guest_successions: Dictionary = {}
var _fallen_this_run: Array[Dictionary] = []
var _clan_report: Dictionary = {}
var _seen_clan_report: String = ""
var _latest_fallen_name: String = ""
var _world_from_file: bool = false
## Dernier problème de sauvegarde (échec ou avertissement), montré au joueur tant qu'une écriture complète n'a pas réussi.
var _save_alert: String = ""
var _startup_save_notices: Array[String] = []
## Vrai si le profil est à jour ET écrit/relu : condition pour effacer une reprise « périmée ».
var _profile_synced: bool = false

## Texte de la première manifestation : effets visibles, origine jamais expliquée [V].
## (Revue J6 : purement sensoriel et mécanique — aucune provenance suggérée.)
const INTRO_TEXT: String = "Des contours pâles se densifient… certains appuis changent de consistance."

## Configuration fournie par le menu avant l'entrée dans l'arbre :
## {"mode": "solo"|"host"|"client", "port", "address", "hero", "token", "bind"}.
var net_config: Dictionary = {}
## V3 : partie lancée depuis « Essayer la Faucheuse » (config héros = faucheuse en mode développeur).
var faucheuse_trial: bool = false
## Une seule salle active par arène. Les propriétés historiques restent des
## accès à ce contexte pour ne changer ni NetSync, ni la reprise, ni le pilote.
var _room_context := ArenaRoomContext.new()
var encounter: StringName:
	get: return _room_context.sector
	set(value): _room_context.sector = value
## Incrémenté à chaque chargement de secteur (même secteur rejoué) : l'invité recharge alors.
var sector_version: int:
	get: return _room_context.visit
	set(value): _room_context.visit = value
## J8 : routes A et B GÉNÉRÉES (terrain sculpté). Désactivé par défaut : les tests historiques
## gardent la géométrie J7 ; le menu l'active pour le jeu réel ; l'invité suit toujours l'hôte.
var generated_routes: bool = false
## Refonte V4 (essai, solo) : les expéditions suivent le NOUVEAU déroulé (Refuge → Puits → boss du biome), sans
## communautés. Choisi au menu ; faux par défaut et dans tous les tests historiques.
var biome_mode: bool = false
## Refuge « bourg » (RefugeBourg : 2560 px, heure bleue, puits) à la place de l'ancien Refuge de 960 px. Faux par défaut et dans les
## tests historiques ; le menu l'active avec le mode biomes (solo, hôte) ; l'invité suit l'hôte (clé « bourg » de l'instantané).
var refuge_bourg: bool = false
## Vrai quand la carte affichée est le Refuge bourg (lu par le HUD pour l'invite de départ).
static var refuge_bourg_active: bool = false
var coop_biomes_active: bool = false
var _new_coop_biomes: bool = false
var _coop_sector_profile_rewards: Dictionary = {}
var _coop_threshold_rewards: Dictionary = {}
var _coop_reward_closure_saved: bool = false
var _coop_profile_reward_serial: int = 0
var _coop_gate_in_progress: bool = false
var _coop_map_travel: bool = false
var _coop_travel_serial: int = 0
var _coop_travel_pending: Dictionary = {}
var _coop_travel_room: Dictionary = {}
var _coop_checked_travel: int = 0
var _coop_prepared_arrival: Dictionary = {}
var _coop_client_maps: Dictionary = {}
const ORGANICA_MINIMAP_REFRESH_MS := 120
var _organica_minimap_next_ms: int = 0
var _organica_minimap_sector: StringName = &""
var _organica_minimap_loading := false
var _organica_minimap_seed: Variant = null
var _organica_minimap_layout: Dictionary = {}
var _coop_travel_reply: Dictionary = {}
const COOP_TRAVEL_RADIUS: float = 24.0
const COOP_TRAVEL_TIMEOUT_MS: int = 5000
var _coop_pending_room: Dictionary = {}
var _coop_plan_blocked: bool = false
var coop_client_fingerprint: String = ""
var test_coop_plan_difference: bool = false
var test_hold_organica_travel_reply: bool = false
var test_hold_g04_travel_reply: bool = false
var test_refuse_organica_commit_load: bool = false
## Biome de départ jouable de la tranche et son boss (WorldGraph).
const BIOME_START: StringName = &"biome_puits"
## Refonte : hausse de la corruption au premier nettoyage de chaque secteur de route.
const RUN_CORRUPTION_STEP: int = 15
const RUN_CORRUPTION_MAX: int = 100
const CORRUPTION_ROUTE_GOLD: int = 5
const CORRUPTION_PAID: String = "corruption_paid"
const ROUTE_ENCOUNTERS: String = "route_encounters"
## Refonte : sortie physique du refuge vers chaque biome de départ (WorldGraph.starts(), même ordre).
## La troisième (Forêt) n'existe pas dans l'ancien refuge : elle est ajoutée au sol, entre les deux autres.
const BIOME_EXITS: Array[StringName] = [&"exit_a", &"exit_b", &"exit_c"]
## Parcours des Puits (17/12) : une seule grande carte « Cloisons », entrée par la chute depuis le Refuge, sortie par la
## corde vers la Forêt. ROUTE_AUTO = parcours réel, sauf essais réseau, fumée d'export et tests (plan historique).
const ROUTE_AUTO: int = 0
const ROUTE_CLOISONS: int = 1
const ROUTE_HISTORIQUE: int = -1
## Les suites de tests de l'ancien plan des Puits (test_runner.gd) le posent à vrai ; la suite du nouveau parcours force
## `cloisons_route = ROUTE_CLOISONS` sur son arène.
static var historical_puits_default: bool = false
var cloisons_route: int = ROUTE_AUTO
var _cloisons_refused_visit: int = -1
const FOREST_GATE: Dictionary = {"id": &"exit_c", "rect": Rect2(600, 260, 40, 60), "to": &"b1", "entry": "from_refuge",
	"label": "", "requires_clear": true}
## J8-b u6b : quand generated_routes est vrai, la carte d'un secteur généré vient par défaut du RÉSERVOIR de
## cartes prévalidées (MapPool : lecture + habillage, jamais de génération ni de validation). Faux = le générateur
## (option PC / outils). Sans réservoir livré, le générateur sert aussi.
var use_pool: bool = true
## J8-b u4 : mode de carte ÉPINGLÉ pour l'expédition en cours (run["map_mode"] = "j8"|"j7", fixé au départ du refuge
## d'après generated_routes, ou à la reprise d'après la sauvegarde) : changer le réglage en cours d'expédition ne
## change rien avant la prochaine expédition.
## Avertissement de reprise visible (carte introuvable, périmée) : affiché dans la bannière de reprise.
var _resume_warning: String = ""
## Définition du secteur courant quand il est généré (sinon vide : définition statique).
var _current_def: Dictionary:
	get: return _room_context.definition
	set(value): _room_context.definition = value
## Identité de génération du secteur courant {p, s, a, c, v} (instantanés, reprise).
var current_gen: Dictionary:
	get: return _room_context.generation
	set(value): _room_context.generation = value
## Invité : identité reçue de l'hôte pour le secteur à charger ; grille reçue en repli.
var _client_gen: Dictionary = {}
var _client_grid: PackedByteArray = PackedByteArray()
## Invité : la carte de l'hôte n'est pas encore validée -> CHARGEMENT (aucun terrain, aucun passage jouable,
## héros figés), jamais une géométrie J7 provisoire. Définition issue de la grille déjà validée à la réception.
var _client_loading: bool = false
var _client_grid_def: Dictionary = {}
var _client_wait: float = 0.0
var _client_reload_pending: bool = false
## TESTS : l'invité refuse sa carte locale (divergence forcée) et réclame la grille de l'hôte.
var test_reject_local_map: bool = false
const GRID_RETRY_S: float = 1.5
## Attente maximale de la carte de l'hôte, par visite ; au-delà : erreur claire, réessayer ou quitter.
var client_load_timeout_s: float = 10.0
var _client_load_elapsed: float = 0.0
var client_load_failed: bool = false
## TESTS : décalage de la version locale des sites creusés (invité d'une autre version que l'hôte).
var test_site_version_shift: int = 0
## Dernière visite ANNONCÉE par l'hôte sur le flux fiable (méta) : une réponse d'une visite plus ancienne est ignorée.
var _client_announced_visit: int = -1
## Reprise : identité de génération à reconstruire telle quelle.
var _forced_gen: Dictionary = {}
## Cache des secteurs générés de l'expédition {"id|graine": def} (un retour au même secteur, une
## défaite d'équipe rejouée : même géométrie, aucune nouvelle génération).
var _gen_cache: Dictionary = {}
var terrain_skin: TerrainSkin:
	get: return _room_context.terrain_skin
	set(value): _room_context.terrain_skin = value
var boss: BossDraft
## Chef de faction présent au repaire (J5-a), sinon null.
var tier_boss: TierBoss
## Tirages de butin (hôte), graine dérivée de l'expédition et du secteur.
const LOOT_WEIGHTS = preload("res://data/loot/sector_weights.gd")
var loot_rng := RandomNumberGenerator.new()
## Héros par joueur (1 = hôte/solo, 2 = invité).
var heroes: Dictionary = {}
var local_slot: int = 1
var outcomes: Array[Dictionary] = []
var gates: Array[SectorGate]:
	get: return _room_context.gates
	set(value): _room_context.gates = value
## Sélection de porte facultative pour un pilote de recette.
var smoke_gate_filter: Callable
## Expédition en cours : route choisie, secteurs traversés, trouvailles par joueur.
## Préparé pour la sauvegarde/reprise (J6) : uniquement des données sérialisables.
var run: Dictionary = {"route": "", "path": [], "trouvailles": {}}
## Consigne de passage affichée (ex. « J1 attend J2 à la sortie »).
var gate_hint: String = ""
## Monde persistant (communautés, rapports, jalons), tenu par l'hôte/solo ; sauvegarde disque = J6.
var world: WorldState = WorldState.new()
## Épisode du conflit de l'expédition en cours (données d'expédition, null hors expédition).
var conflict: ConflictState
## Refonte en 3 biomes (V4) : expédition du NOUVEAU déroulé, sans communautés ni conflit. Faux dans l'ancien
## déroulé, où c'est l'épisode du conflit qui marque l'expédition en cours.
var biome_run: bool = false
## Parcours des salles des Puits, réservé à la refonte solo.
var biome_rooms_enabled: bool = false
## H-9 (essai, solo) : les salles d'Organica sont jouables depuis la salle d'attente.
## Faux par défaut : rien ne change pour le jeu public tant que ce n'est pas validé.
var organica_rooms: bool = false
## Préparation de séparation sans installation. Réservée au banc développeur.
var organica_split_staging: bool = false
## Essai réseau distinct, à un seul passage. Démarrage explicite hôte + invité.
var organica_split_trial: bool = false
var organica_mirror_trial: bool = false
var _organica_split_mover_slot: int = 0
var _organica_mirror_identity: Dictionary = {}
var _organica_mirror_banner: String = ""
## L'invité est physiquement de retour ; la visite commune n'est durable
## qu'après sa confirmation de carte. On ne traite pas cela comme un secours hôte.
var _organica_mirror_reunion_pending: bool = false
# Temps réel : ne pas solliciter la sauvegarde à chaque frame en cas de panne durable.
const ORGANICA_MIRROR_REUNION_RETRY_MS := 1000
var _organica_mirror_reunion_retry_at_ms: int = 0
const ORGANICA_MIRROR_REUNION_RETRY_HINT := "Reprise non enregistrée. Nouvel essai automatique ; le menu conserve le dernier seuil commun."
const ORGANICA_MIRROR_GUEST_DOWN_HINT := "Invité à terre dans l’autre salle. Reviens au menu principal, puis reprends au dernier seuil commun."
var _organica_split_destination: OrganicaSplitDestination
var _organica_split_pending: bool = false
var _organica_split_gate: StringName = &""
var _organica_split_holding_slot: int = 0
var _organica_split_hold: float = 0.0
var _organica_split_host_view: Dictionary = {}
var _organica_split_marked_viewport: bool = false
const ORGANICA_SPLIT_RETURN_BLOCKED := "Retour indisponible : un appui du seuil n’est plus sûr."
const ORGANICA_SPLIT_OFFLINE_HINT := "Invité déconnecté. Retour sans sauvegarder."
var _organica_split_return_pending: bool = false
var _organica_split_return_offline: bool = false
var _organica_object_hold: Dictionary = {}
var _organica_split_preserved_visit: int = -1
# Après le secours, la salle est commune mais pas encore la session : aucune
# progression persistante avant le retour confirmé de la place réservée.
var _organica_split_awaiting_guest: bool = false
var _organica_split_safe_exit_visit: int = -1
const ORGANICA_SPLIT_RECOVERY_WARNING := "La dernière reprise commune et les gains déjà enregistrés sont conservés. Les actions depuis ce seuil ne sont pas sauvegardées."
var _organica_split_original_hud_layer: int = 0
## Expédition d'Organica en cours (salles, monstres, cœurs). Recréée depuis la graine si besoin.
var organica: OrganicaState
var _organica_seed: int = 0
## Champ du parcours où la reprise garde l'expédition d'Organica.
const ORGANICA_FIELD: String = "organica"
## Version du rattachement du registre aux salles d'une expédition Organica.
const ORGANICA_STOCK_VERSION_FIELD: String = "organica_stock_version"
const ORGANICA_STOCK_PIN_FIELD: String = "organica_stock_pin"
var experimental_biomes: bool = false
const ROOM_CHEST_GOLD: int = 15
const ROOM_POST: StringName = &"biome_spawn_post"
const LEGACY_REWARD_POST := &"legacy_reward_post"
var _legacy_reward_spawn_ordinal: int = 0
var _room_won: bool = false
var _retenue_art: Sprite2D
var _final_pending: bool = false
var _final_web_write: bool = false
var _final_delay: float = -1.0
var _room_entry: String:
	get: return _room_context.entry
	set(value): _room_context.entry = value
## Refonte : mini-boss facultatif du secteur en cours (null s'il n'y en a pas).
var biome_miniboss: Beast = null
var _secret_hint_pending: bool = false
## Dernier tirage de faune d'un secteur de route (pour les tests).
var last_fauna: Dictionary = {}
var _route_corruption_target: bool = false
var _corruption_arrival: String = ""
var conflict_director: ConflictDirector
## Invité : dernier résumé du conflit reçu de l'hôte (affichage, tests).
var conflict_view: Dictionary = {}

var _respawn_timer: float = -1.0
var _remaining: int = 0
var _route_reward_elite: StringName = &""
## Rencontre déjà résolue (victoire ou défaite) : plus aucun autre résultat jusqu'au rechargement.
var _resolved: bool = false
var _last_rejoin_protection: float = -1000.0
var _last_swap_ms: Dictionary = {}
var _client_sector_version: int = -1
var _pending_meta: Dictionary = {}
## Phénomène surnaturel du secteur courant (hôte/solo), sinon null.
var imprint: Imprint
## Restauration d'un point de reprise en cours : le secteur rechargé n'est pas un nouveau passage.
var _restoring: bool = false
## Comment l'équipe revient au refuge : "fin_contenu", "echec", "abandon", "retour" (J6).
var _arrival_reason: String = ""
## Bannière à afficher à l'arrivée au refuge (bilan de l'expédition).
var _arrival_banner: String = ""
## Données structurées du même bilan (panneau ExpeditionReport).
var _arrival_report: Dictionary = {}
## Diagnostic des sauvegardes (tests, rapport) : dernières écritures et reprise effectuée.
var save_log: Array[String] = []
var _web_recovery_sector: StringName = &""
var _web_defeat_waiting: bool = false
var _web_defeat_main_written: bool = false
const WEB_DEFEAT_WAIT_HINT := "Défaite en cours d’enregistrement. Ne ferme pas encore l’onglet."
const WEB_DEFEAT_ERROR_HINT := "Défaite non confirmée par le navigateur : la reprise peut être antérieure."
var recovered_from: Dictionary = {}

@onready var hero: Hero = $Hero
var level: Node2D:
	get: return _room_context.level
	set(value): _room_context.level = value
var actors: Node2D:
	get: return _room_context.actors
	set(value): _room_context.actors = value
@onready var camera: Camera2D = $Camera2D
@onready var hud: Hud = $HUD
@onready var net: NetSync = $NetSync


## Menu de pause / confirmation de fermeture (stabilisation J6).
var pause_menu: PauseMenu
## PNJ : conversations du joueur local (boîte de dialogue locale, chaque machine la sienne).
var npc_talk: NpcTalk
var _g08_welcome: NpcActor
var branch_altar: BranchAltar
var biome_merchant: BiomeMerchant
var _client_coop_gold: Vector2i = Vector2i.ZERO
var _cb16_client_preserved_gold: int = -1
var _cb16_exit_closing: bool = false
var _cb16_exit_close_save_ok: bool = false
var _cb16_cached_owner: String = ""
var _cb16_cached_exit_gold: int = -1
var _weapon_altar_taken: bool = false
var _altar_request: int = 0
var _altar_reply: Dictionary = {}
var amber_marker: AmberMarker
var faction_post: FactionPost
## Piste du filet d'avant (MistMystery) : piquet du secteur ou filet du Refuge, sinon null.
var mist_marker: MistMarker
## Brume des filets (MistDefs) sur le secteur courant (rendu seul), sinon null.
var mist_veil: MistVeil
## Début guidé (DEBUT_GUIDE.md) : seulement en jeu réel (net_config["guide"], posé par le menu) ; null sinon (tests,
## scénarios réseau, bots).
var guide: DebutGuide
## Cause du camp de la dernière expédition (« engagement » / « inaction »), gardée en mémoire seulement (jamais
## sauvegardée) pour les répliques des PNJ ; après relance du jeu, NpcLines la déduit du monde.
var _last_conflict_cause: String = ""
## Tests : ne pas fermer réellement le jeu après un abandon volontaire confirmé.
var quit_after_abandon: bool = true


## Journal de session local (J7) : seulement en jeu réel (lancé depuis le menu), jamais en test.
var session_log: SessionLog
## Hôte en attente : adresse locale à communiquer (J7).
var host_line: String = ""
## Mode développeur (J7) : raccourcis d'arènes de test réservés à l'option de lancement --dev.
var dev_mode: bool = false


func session_note(text: String) -> void:
	if session_log != null:
		session_log.note(text)


func _enter_tree() -> void:
	var solo: bool = net_config.get("mode", "solo") == "solo"
	if not solo or not (expedition_cloche_essai or expedition_cloche_jeu or OS.get_cmdline_user_args().has("--expedition-cabane")):
		return
	# Partie déjà de jour : le HUD habituel du jeu.
	if expedition_cloche_jeu and ExpeditionCloche.day_at_start(String(net_config.get("save_dir", ""))):
		return
	var screen := $HUD as Hud
	var bound_hero := screen.hero
	screen.set_script(EXPEDITION_HUD)
	screen.hero = bound_hero


func _ready() -> void:
	Juice.reset()  # aucune secousse héritée d'une arène précédente
	_room_context.level = $Level
	_room_context.actors = $Actors
	Input.joy_connection_changed.connect(_on_joy_connection)
	dev_mode = bool(net_config.get("dev", false))
	add_child(Sfx.new())
	if not (net_config.get("mode") == "client" and P04Troncon.duo_requested(net_config)):
		_open_session_log_if_enabled()
	pause_menu = PauseMenu.new()
	pause_menu.arena = self
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_on_pause_closed)
	pause_menu.quit_confirmed.connect(confirm_voluntary_quit)
	pause_menu.menu_confirmed.connect(confirm_return_to_menu)
	npc_talk = NpcTalk.new()
	npc_talk.arena = self
	add_child(npc_talk)
	# Jeu réel (clé posée par le menu) : le guide local suit net_config["guide"] ; même désactivé (--no-guide), l'hôte
	# garde l'arbitrage du pantin et du sac pour un invité débutant.
	if net_config.has("guide"):
		guide = DebutGuide.new()
		guide.arena = self
		guide.local_enabled = bool(net_config["guide"])
		add_child(guide)
		npc_talk.guide = guide
	# La fermeture de la fenêtre passe par la confirmation (sauf instance de test sans fenêtre).
	if not net_config.has("net_test"):
		get_tree().auto_accept_quit = false
	hud.p04_readability_trial = not OS.has_feature("web") and not organica_rooms \
		and net_config.get("p04_g10_hud", false) == true
	production04_profile_active = P04_PREVIEW.apply(self)
	net.arena = self
	hero.player_slot = NetSync.HOST_SLOT
	heroes[NetSync.HOST_SLOT] = hero
	hero.died.connect(_on_hero_died)
	hero.progress_stat.connect(_on_progress_stat.bind(hero))
	var mode: String = net_config.get("mode", "solo")
	if OS.get_cmdline_user_args().has("--expedition-cabane") and mode == "solo":
		expedition_cloche_essai = true
		net_config["save_dir"] = ""  # jamais d’écriture dans la partie normale
		_cloche_save_path = ExpeditionCloche.SAVE_PATH
	if mode in ["solo", "host"] and expedition_cloche_jeu and not expedition_cloche_essai:
		expedition_cloche_essai = true
		var game_dir := String(net_config.get("save_dir", ""))
		_cloche_save_path = "" if game_dir.is_empty() else game_dir.path_join(ExpeditionCloche.WORLD_FILE)
	if mode in ["solo", "host"] and expedition_cloche_essai:
		# Chemin jetable distinct pour la seule recette automatisée (le jeu normal garde son dossier de partie).
		if net_config.has("net_test") and not expedition_cloche_jeu:
			_cloche_save_path = String(net_config.get("test_cloche_path", ""))
		_cloche_restore()

	# Lot 5 : la salle du Geôlier s'ouvre aussi à l'hôte en mode développeur (essai à deux).
	if start_encounter == SectorDefs.GEOLIER_TEST and (not dev_mode or mode == "client"):
		start_encounter = SectorDefs.START
	var chosen: HeroData = hero_data_by_id(net_config.get("hero", &""))
	faucheuse_trial = StringName(String(net_config.get("hero", ""))) == &"faucheuse"
	if chosen != null and mode != "client":
		hero.data = chosen
		hero.apply_data(chosen)
	if start_encounter == SectorDefs.GEOLIER_TEST:
		save_dir = ""
	elif net_config.has("save_dir"):
		save_dir = net_config["save_dir"]
	profile = PlayerProfile.new()
	var test_profile: Variant = net_config.get("test_profile", {})
	if net_config.has("net_test") and test_profile is Dictionary and not test_profile.is_empty():
		profile = PlayerProfile.from_dict(test_profile)
	profile_path = net_config.get("coop_profile_path", "")
	if not profile_path.is_empty() and not (mode == "client" and P04Troncon.duo_requested(net_config)):
		profile = _load_local_profile(profile_path, {})
	# Invité : le profil (catalogue personnel + membres de clan) est chargé dans _start_client.
	if mode != "client":
		hero.member = profile.member_for(hero.data.hero_id) if save_dir == "" else {}
	var close_rooms := bool(net_config.get("close_room_recovery", false))
	match mode:
		"host":
			if not close_rooms:
				_start_host()
		"client":
			_start_client()
	_new_coop_biomes = mode == "host" and (net_config.get("coop_biomes", false)
		or net_config.get("coop_biomes_trial", false))
	coop_biomes_active = net.is_host() and _new_coop_biomes
	if _new_coop_biomes:
		biome_mode = coop_biomes_active
	net.prediction_enabled = bool(net_config.get("predict", true))
	if net_config.has("lag") or net_config.has("loss"):
		net.set_simulated_conditions(int(net_config.get("lag", 0)), float(net_config.get("loss", 0.0)))
	# Le monde et sa reprise restent ceux de l'hôte (locaux à la simulation).
	if save_dir != "" and mode != "client":
		_load_world_only()
		_cloche_first_start()
		var path := SaveStore.recovery_path(save_dir)
		var snap := _read_startup_recovery(path, mode)
		var recovery_read_problem := SaveStore.last_error
		var position_check := _block_recovery_inspect(snap)
		if position_check.get("status") == "blocked":
			net.close()
			_organica_web_back_to_menu(position_check["reason"])
			return
		if snap.is_empty() and not SaveStore.recovery_exists(save_dir):
			SaveStore.retire_orphaned_defeat(path, SaveStore.world_path(save_dir))
		if _is_organica_web_trial():
			_load_profile()
			_open_organica_web_recovery(snap, path)
			return
		if _new_coop_biomes and (_is_coop_recovery(snap) or (snap.is_empty() and SaveStore.recovery_exists(save_dir))):
			var read_problem := SaveStore.last_error
			if not snap.is_empty():
				read_problem = recovery_problem(snap)
				if read_problem not in ["", "perime"]:
					var backup := SaveStore.apply_recovery_defeat(path, SaveStore.read(path + ".bak", "reprise"))
					if not backup.is_empty() and _is_coop_recovery(backup) and recovery_problem(backup) == "":
						snap = backup
						read_problem = ""
						_resume_warning = "Copie de secours de la reprise relue."
				elif read_problem == "" and SaveStore.last_error != "":
					_resume_warning = "Copie de secours de la reprise relue."
			if read_problem not in ["", "perime"]:
				# Conserver les fichiers pour diagnostic, même si on retourne au Refuge.
				save_dir = ""
				_assign_member(hero)
				_note_save_problem("Point de reprise coop inutilisable (%s)." % read_problem)
				load_sector(start_encounter)
				return
		var problem: String = "" if snap.is_empty() else _recovery_header_problem(snap)
		if snap.has("biome_layout") and problem not in ["", "perime"]:
			if close_rooms:
				_room_switch_failed.call_deferred(problem)
				return
			# Un format indisponible reste sur disque pour une session compatible.
			profile = PlayerProfile.from_dict(SaveStore.read(PlayerProfile.path_for(save_dir), PlayerProfile.KIND))
			_assign_member(hero)
			_merge_profile_into_world()
			save_dir = ""
			_note_save_problem("Reprise conservée (%s). Session sans sauvegarde." % problem)
			load_sector(start_encounter)
			return
		_load_profile()
		if snap.is_empty() and SaveStore.recovery_exists(save_dir) and mode == "solo":
			_discard_invalid_recovery(recovery_read_problem)
			return
		if mode == "host":
			net.load_coop_reward_outbox(profile_path)
		if not snap.is_empty() and not snap.has("biome_layout"):
			problem = recovery_problem(snap)  # ancien format : même calcul qu'avant, profil déjà relu
		if not snap.is_empty():
			if problem == "perime":
				if _final_confirmed(snap["run"]) and not WorldGraph.extended_enabled(snap["run"]):
					_arrival_banner = "Hautcreux traversé"
					for closure: Dictionary in world.expedition_log:
						if closure.get("expedition", -1) != snap["run"].get("expedition", 0):
							continue
						var summary := closure.duplicate()
						summary["discoveries"] = world.discoveries.size()
						summary["techniques"] = world.techniques_unlocked.size()
						_arrival_report = ExpeditionReport.build(WorldState.HAUTCREUX_TRAVERSE, summary)
						break
				# Une expédition close peut encore avoir des gains à transférer dans la file.
				var rewards_saved := _recover_coop_threshold_rewards(snap)
				_coop_reward_closure_saved = _profile_synced and not rewards_saved
				if _profile_synced and rewards_saved:
					# Une reprise périmée peut être ancienne : sa graine n'est pas encore validée ici (relecture GPT de Floz).
					var closed_seed: Variant = (snap["world"] as Dictionary).get("world_seed") if snap.get("world") is Dictionary else null
					_clear_closed_recovery(snap["run"], int(closed_seed) if closed_seed is int else world.world_seed)
					save_log.append("reprise périmée ignorée")
				else:
					save_log.append("reprise périmée CONSERVÉE : profil ou gains en attente")
			elif problem != "":
				_discard_invalid_recovery(problem)
				return
			elif snap.has("biome_layout"):
				_open_room_recovery(snap, String(net_config.get("recovery", "abandon")) == "resume")
				return
			elif bool(snap.get("failed", false)):
				# L'équipe était à terre au moment de la panne : la reprise ne peut pas effacer l'échec.
				abandon_recovery(snap, _terminal_recovery_reason(snap))
				return
			elif String(net_config.get("recovery", "abandon")) == "resume":
				restore_recovery(snap)
				return
			else:
				abandon_recovery(snap)
				return
	if close_rooms and mode == "host":
		_start_host()
	if save_dir.is_empty() and mode == "host":
		net.load_coop_reward_outbox(profile_path)
	load_sector(start_encounter)


## Lecture d'entrée compatible avec la priorité du principal, du secours et de la défaite.
## Les cas coop et les modes d'essai gardent leurs propres règles de reprise.
func _read_startup_recovery(path: String, mode: String) -> Dictionary:
	var raw := SaveStore.read(path, "reprise")
	var read_error := SaveStore.last_error
	var snap := SaveStore.apply_recovery_defeat(path, raw)
	if mode != "solo" or _is_organica_web_trial():
		SaveStore.last_error = read_error
		return snap
	if not snap.is_empty() and read_error != "":
		_startup_save_notice("Copie de secours de la reprise relue.")
	# Un seuil décodable mais invalidé par le gameplay garde son issue historique.
	# Seule la lecture du fichier, ci-dessus, autorise le secours.
	SaveStore.last_error = read_error
	return snap


const ORGANICA_WEB_SAVE_DIR := "user://organica_web"
const ORGANICA_WEB_RUN_FLAG := "organica_web_preview"


func _is_organica_web_trial() -> bool:
	return not dev_mode and save_dir == net_config.get("save_dir", "") and MainMenu.is_organica_web_launch(net_config)


var organica_block_mount: OrganicaBlockMount
var _block_camera := OrganicaBlockCamera.new()
var _block_slot_rooms: Dictionary = {}
var _block_seen_corridors: Dictionary = {}
# Un couloir technique compte pour la caméra/carte, pas comme rencontre sauvegardable.
var _block_last_authored: Dictionary = {}
const BLOCK_ROOM_MARGIN := 7.0
const BLOCK_MAP_FIELD := "organica_block_chart"
const BLOCK_ACTIVE_HEART_FIELD := "organica_block_active_heart"
const BLOCK_AUTO_CHECKPOINT_MS := 1500
var _organica_habillage: OrganicaAmbience
var _block_checkpoint_due := false
var _block_checkpoint_attempts := 0
var _block_checkpoint_last_auto_ms := -BLOCK_AUTO_CHECKPOINT_MS
var _block_heart_occupants: Array[int] = []
var _block_occupancy_key := Vector2i(-2, -2)
var _block_occupancy_cache: Array[int] = []


const BLOCK_RECOVERY_UNSAFE := "Aucun point debout sûr dans la reprise du bloc Organica. La sauvegarde est conservée."

var _block_wire_sector: StringName = &""
var _block_wire_state: Dictionary = {}
var _block_revision := 0
var _block_ack_revision := -1
var _block_client_revision := -1
var _block_sent_ack := -1
var _block_frontier_state := Vector3i(-2, -2, -2)


func _is_organica_block_trial() -> bool:
	return net_config.get(OrganicaBlockWire.KEY, false) == true and (_is_organica_web_trial() or coop_biomes_active)


func _mount_organica_block(id: int) -> bool:
	if not _is_organica_block_trial() or id < 0:
		_clear_organica_block()
		return false
	if _is_remote_view():
		var bootstrap: Dictionary = _client_gen.get(OrganicaBlockWire.KEY, {})
		if bootstrap.is_empty():
			_clear_organica_block()
			return false
		return _accept_block_mount(bootstrap, 0)
	if organica_block_mount != null and not is_same(organica_block_mount.model, organica):
		_clear_organica_block()
	if organica_block_mount == null:
		var mount := OrganicaBlockMount.new()
		if not mount.setup(organica):
			mount.free()
			return false
		add_child(mount)
		organica_block_mount = mount
		if net.mode == NetSync.Mode.SOLO and MainMenu.is_organica_sprite_pilot(net_config) \
				and world.world_seed == OrganicaBlockMount.FLESH_PILOT_WORLD_SEED:
			mount.set_sprite_pilot_enabled(true)
		elif not OS.has_feature("web") and net.mode == NetSync.Mode.SOLO and world.world_seed == OrganicaBlockMount.FLESH_PILOT_WORLD_SEED \
				and OS.get_cmdline_user_args().has("--organica-flesh-pilot"):
			mount.set_flesh_pilot_enabled(true)
		_block_seen_corridors = _block_read_corridors(run.get(BLOCK_MAP_FIELD), mount)
		if not organica.bestiary.monster_fate_changed.is_connected(_on_block_bestiary_fate):
			organica.bestiary.monster_fate_changed.connect(_on_block_bestiary_fate)
	_block_commit_heart_occupation([id])
	if not organica_block_mount.show_room(id):
		return false
	_block_camera.reanchor()
	_block_slot_rooms = {NetSync.HOST_SLOT: id, NetSync.GUEST_SLOT: id}
	_block_last_authored = _block_slot_rooms.duplicate()
	if coop_biomes_active:
		_block_wire_sector = encounter
		_publish_block_zone(id, true)
	return true


func _accept_block_mount(spec: Dictionary, revision: int) -> bool:
	if not is_instance_valid(organica_block_mount):
		var seed: Variant = spec.get("seed")
		if not seed is int:
			return false
		var mount := OrganicaBlockMount.new()
		if not mount.setup_replica(seed):
			mount.free()
			return false
		add_child(mount)
		organica_block_mount = mount
	if not organica_block_mount.mount_replica(spec):
		return false
	_block_client_revision = revision
	_block_wire_state = spec
	_block_record_room(NetSync.HOST_SLOT, int(spec["focus"]))
	if _block_room_for_slot(NetSync.GUEST_SLOT) not in organica_block_mount.zone_ids():
		_block_slot_rooms[NetSync.GUEST_SLOT] = int(spec["focus"])
	return true


func _publish_block_zone(focus: int, new_visit: bool = false) -> void:
	_block_wire_state = OrganicaBlockWire.descriptor(organica, organica_block_mount.layout, focus)
	_block_revision = 0 if new_visit else _block_revision + 1
	_block_ack_revision = -1
	_block_frontier_state = Vector3i(-2, -2, -2)
	_update_block_frontier()


func _update_block_frontier() -> void:
	if not is_instance_valid(organica_block_mount) or not coop_biomes_active:
		return
	var mount := organica_block_mount
	var client := _is_remote_view()
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	var partner := _block_room_for_slot(NetSync.GUEST_SLOT) if is_instance_valid(guest) and not guest.absent else -1
	var waiting := not client and net.guest_connected() and (net._guest_gated() or _block_ack_revision != _block_revision)
	var focus := mount.stream.focus()
	var state := Vector3i(focus, partner, int(waiting))
	if state != _block_frontier_state:
		_block_frontier_state = state
		mount.set_frontier(focus, partner, waiting)
		if not client:
			mount.simulate_rooms(_block_room_for_slot(NetSync.HOST_SLOT), partner)


func organica_block_snapshot() -> Dictionary:
	if not coop_biomes_active or _block_wire_state.is_empty() or _block_wire_sector == &"":
		return {}
	var packet := {"revision": _block_revision, "host_room": _block_room_for_slot(NetSync.HOST_SLOT),
		"guest_room": _block_room_for_slot(NetSync.GUEST_SLOT)}
	if _block_ack_revision != _block_revision:
		packet["zone"] = _block_wire_state
	return packet


func block_guest_rejoining() -> void:
	_block_ack_revision = -1


func confirm_block_zone(raw: Variant) -> void:
	if _block_wire_state.is_empty() or not raw is Dictionary:
		return
	var visit: Variant = raw.get("visit")
	var revision: Variant = raw.get("revision")
	var digest: Variant = raw.get("hash")
	if visit is int and revision is int and digest is String and digest.length() == 64 \
			and visit == sector_version and revision == _block_revision and digest == _block_wire_state.get("hash"):
		_block_ack_revision = _block_revision


func cb35c_recipe_wire() -> Dictionary:
	var remote := _is_remote_view()
	return {"e": encounter if remote else guest_view_sector(),
		"sv": _client_sector_version if remote else sector_version,
		"rev": -1 if organica_block_mount == null else (_block_client_revision if remote else _block_revision),
		"ready": not _client_loading if remote else (not net._guest_gated() and
			(organica_block_mount == null or _block_ack_revision == _block_revision))}


## Mise en place de la recette native seulement : deux processus ENet, avant
## la mesure. Aucun déplacement de secours après remise de la fixture.
func cb35c_recipe_stage(seed: int, block: bool) -> Dictionary:
	if DisplayServer.get_name() != "headless" or not OS.get_cmdline_user_args().has("--cb35c-role=host") \
			or not net.is_host() or not block or not _is_organica_block_trial():
		return {}
	world.world_seed = seed
	run["expedition"] = 1
	run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	run["biome"] = String(WorldGraph.ORGANICA_ID)
	run["boss_id"] = String(WorldGraph.FINAL_ID)
	biome_run = true
	var model := organica_state()
	var layout := OrganicaGridLayout.place(OrganicaLayout.generate(model.run_seed()), model.run_seed())
	for record: Dictionary in layout.get("links", []):
		var path: Array = record["path"]
		if path.size() != 2 or path[0].y != path[1].y:
			continue
		var from: int = record["from"]
		var to: int = record["to"]
		var direction := float(path[1].x - path[0].x)
		load_sector(StringName("organica_%d" % from), "arrival")
		if organica_block_mount == null:
			return {}
		var origin := OrganicaGridTerrain.cell_origin(path[0])
		for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
			var h := hero_for_slot(slot)
			h.global_position = origin + Vector2(448.0 if direction > 0 else 64.0, 159.5)
			h.velocity = Vector2.ZERO
			h.health.grant_invulnerability(INF)
			h.use_device_input = false
		return {"from": from, "to": to, "direction": direction}
	return {}


## Les raccords ordinaires sont des bords physiques, jamais des portes.
func _block_portal_kind(room: int, gate_def: Dictionary) -> StringName:
	var destination: StringName = gate_def.get("to", &"")
	if destination == &"sortie":
		return &"exit"
	var dest := _organica_room_id(destination)
	for link: Dictionary in organica_block_mount.layout["links"]:
		var kind := StringName(link["kind"])
		if kind in [&"shortcut", &"valve", &"exit"] and room in [link["from"], link["to"]] \
				and dest in [link["from"], link["to"]]:
			return kind
	return &""


func _block_gate_data(room: int, original: Dictionary, offset: Vector2, other_room: bool = false) -> Dictionary:
	var kind := _block_portal_kind(room, original)
	if kind == &"":
		return {}
	var gate_def := original.duplicate()
	var world_rect: Rect2 = gate_def["rect"]
	world_rect.position += offset
	gate_def["rect"] = world_rect
	gate_def["block_room"] = room
	gate_def["block_portal"] = kind
	if kind == &"shortcut":
		gate_def["block_art_mirror"] = room > _organica_room_id(original.get("to", &""))
	if other_room:
		gate_def["id"] = StringName("bloc_%d_%s" % [room, String(gate_def["id"])])
	match kind:
		&"shortcut": gate_def["label"] = "Raccourci"
		&"valve": gate_def["label"] = "Valve · sens autorisé"
		&"exit": gate_def["label"] = "Sortie d’essai"
	return gate_def


var _block_other_gates: Array[SectorGate] = []
var _block_other_labels: Array[Label] = []
var _block_other_room := -1


func _block_drop_other_portals() -> void:
	for gate: SectorGate in _block_other_gates:
		gates.erase(gate)
		if is_instance_valid(gate):
			gate.get_parent().remove_child(gate)
			gate.queue_free()
	for label: Label in _block_other_labels:
		if is_instance_valid(label):
			label.get_parent().remove_child(label)
			label.queue_free()
	_block_other_gates.clear()
	_block_other_labels.clear()
	_block_other_room = -1


func _block_valve_label(feet: Vector2, parent: Node, in_block: bool) -> Label:
	var valve_label := Label.new()
	valve_label.text = "⊣ Valve · sens interdit" if in_block else "Valve fermée"
	valve_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	valve_label.position = feet + Vector2(-36, -44)
	valve_label.add_theme_font_size_override("font_size", GameSettings.font(11))
	if in_block:
		var texture := SectorDecor.texture(&"organica", "bowel_shut")
		if texture != null and texture.get_size() == Vector2(48,64):
			valve_label.text = "Valve · interdit"
			var font_size := 17 if GameSettings.text_scale() > 1.0 else 9
			var width := valve_label.get_theme_font("font").get_string_size(valve_label.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
			valve_label.position = feet + Vector2(roundf(-width * 0.5), -53)
			valve_label.add_theme_font_size_override("font_size", font_size)
			valve_label.add_theme_constant_override("outline_size", 2)
			valve_label.add_theme_color_override("font_outline_color", Color("#160d17"))
			var marker := Sprite2D.new()
			marker.name = "ValveBowelShut"
			marker.texture = texture
			marker.position = feet - valve_label.position + Vector2(0,-31)
			marker.z_index = -11
			marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			valve_label.add_child(marker)
	parent.add_child(valve_label)
	return valve_label


func _block_room_definition_for_portals(room: int) -> Dictionary:
	if organica_block_mount == null or room < 0:
		return {}
	var mount := organica_block_mount
	if not _is_remote_view():
		return mount.model.room_definition(room)
	var variants: Dictionary = _block_wire_state.get("variants", {})
	if not variants.has(room):
		return {}
	return _organica_replica_room(StringName("organica_%d" % room),
		{"seed": _block_wire_state["seed"], "variant": variants[room],
			"reverse": _client_gen.get("organica_map", {}).get("reverse", false)}, {})


## Chaque place peut rencontrer un portail dans sa propre salle, tant que sa
## salle fait partie de la zone commune. Le contrôle de passage demeure hôte.
func _block_sync_other_portals() -> void:
	var mount := organica_block_mount
	var other := _block_room_for_slot(NetSync.GUEST_SLOT)
	if not coop_biomes_active or mount == null or other == _block_room_for_slot(NetSync.HOST_SLOT) \
			or other not in mount.zone_ids() or mount.layout["rooms"][other]["corridor"]:
		_block_drop_other_portals()
		return
	if other == _block_other_room:
		return
	_block_drop_other_portals()
	_block_other_room = other
	var def := _block_room_definition_for_portals(other)
	var offset := mount.stream.origin(other)
	for g: Dictionary in def.get("gates", []):
		var data := _block_gate_data(other, g, offset, true)
		if data.is_empty():
			continue
		var gate := SectorGate.new()
		gate.setup(data)
		mount.add_child(gate)
		_block_other_gates.append(gate)
		gates.append(gate)
	for feet: Vector2 in def.get("organica_closed_valves", []):
		_block_other_labels.append(_block_valve_label(feet + offset, mount, true))


func _block_gate_holder_room_valid(gate: SectorGate, h: Hero) -> bool:
	return not gate.data.has("block_room") or _block_room_for_slot(h.player_slot) == int(gate.data["block_room"])


func _block_heart(room: int, def: Dictionary) -> void:
	var zone := organica_block_mount.zone_actors(room)
	for child: Node in zone.get_children():
		if child is OrganicaHeart:
			if child.is_alive():
				_organica_heart_ref = weakref(child)
				_organica_heart_room = room
			return
	if not def.is_empty():
		_spawn_organica_heart(room, def)


## Une seule attribution par place, calculée côté hôte. Tant qu’un pied reste
## sur la couture, conserver la salle précédente (y compris autour d'un angle).
func _block_room_for_slot(slot: int) -> int:
	return int(_block_slot_rooms.get(slot, -1))


func _block_stable_room(h: Hero, previous: int) -> int:
	var probe := h.global_position + Vector2(0, -2)
	var stream := organica_block_mount.stream
	var proposed := stream.room_at(probe)
	if proposed == previous or proposed < 0:
		return previous
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if stream.room_at(probe + offset * BLOCK_ROOM_MARGIN) == previous:
			return previous
	return proposed


func _block_read_corridors(saved: Variant, mount: OrganicaBlockMount) -> Dictionary:
	if not saved is Dictionary or mount.model == null or saved.get("seed") != mount.model.run_seed():
		return {}
	var slots: Variant = saved.get("slots")
	if not slots is Dictionary:
		return {}
	var accepted := {}
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var raw: Variant = slots.get(slot)
		if not raw is Dictionary:
			continue
		var seen := {}
		for id: Variant in raw:
			if id is int and id >= 0 and id < mount.layout["rooms"].size() \
					and mount.layout["rooms"][id]["corridor"] and raw[id] == true:
				seen[id] = true
		accepted[slot] = seen
	return accepted


func _block_write_corridors() -> void:
	if not _is_remote_view() and organica_block_mount != null and organica_block_mount.model != null \
			and run.get("biome") == String(WorldGraph.ORGANICA_ID):
		run[BLOCK_MAP_FIELD] = {"seed": organica_block_mount.model.run_seed(), "slots": _block_seen_corridors.duplicate(true)}


## La place réservée reste dans sa salle sans transport. La paire ordonnée
## tient dans une valeur ; ne créer de liste qu'au changement d'occupation.
## Ne jamais muter l’ancienne vue : le soin la compare à la nouvelle.
func _block_occupied_with(next_host: int = -1, next_guest: int = -1) -> Array[int]:
	var first := -1
	var second := -1
	if hero_for_slot(NetSync.HOST_SLOT) != null:
		first = next_host if next_host >= 0 else _block_room_for_slot(NetSync.HOST_SLOT)
	if hero_for_slot(NetSync.GUEST_SLOT) != null:
		second = next_guest if next_guest >= 0 else _block_room_for_slot(NetSync.GUEST_SLOT)
	var key := Vector2i(first, second)
	if key == _block_occupancy_key:
		return _block_occupancy_cache
	_block_occupancy_key = key
	var occupied: Array[int] = []
	if first >= 0:
		occupied.append(first)
	if second >= 0 and second != first:
		occupied.append(second)
	_block_occupancy_cache = occupied
	return occupied


func _block_commit_heart_occupation(next: Array[int]) -> void:
	if next == _block_heart_occupants:
		return
	if is_instance_valid(organica_block_mount) and not _is_remote_view():
		if organica_block_mount.commit_heart_departures(_block_heart_occupants, next):
			_queue_block_checkpoint()
		_block_heart_occupants = next


func _on_block_bestiary_fate(_monster: int, _previous: StringName, _current: StringName) -> void:
	_queue_block_checkpoint()


## Les transitions et la mort d’un monstre peuvent tomber dans la même frame.
## Une seule photographie autoritaire après stabilisation évite un I/O par tick.
func _queue_block_checkpoint() -> void:
	if _restoring or _is_remote_view() or not is_instance_valid(organica_block_mount) or save_dir == "":
		return
	if not _block_checkpoint_due:
		_block_checkpoint_due = true
		_block_checkpoint_attempts = 0
		_flush_block_checkpoint.call_deferred()


func _flush_block_checkpoint() -> void:
	if not _block_checkpoint_due:
		return
	if not _block_checkpoint_exit() or _restoring:
		_block_checkpoint_due = false
		return # la défaite et le secours gardent leur propre point de reprise
	var now := Time.get_ticks_msec()
	if now - _block_checkpoint_last_auto_ms < BLOCK_AUTO_CHECKPOINT_MS:
		return # la dernière demande utile reste en attente jusqu’à l’échéance
	_block_checkpoint_last_auto_ms = now # même une tentative refusée ne doit pas marteler le disque
	_block_checkpoint_due = false
	if write_recovery(_room_entry):
		_block_checkpoint_attempts = 0
		return
	_block_checkpoint_attempts += 1
	# Un appui provisoirement impossible laisse l’ancien seuil ; réessayer
	# brièvement sans boucler en continu sur un disque refusé.
	if _block_checkpoint_attempts < 3:
		_block_checkpoint_due = true


func _block_record_room(slot: int, id: int) -> void:
	_block_slot_rooms[slot] = id
	if not organica_block_mount.layout["rooms"][id]["corridor"]:
		_block_last_authored[slot] = id
	else:
		var visited: Dictionary = _block_seen_corridors.get(slot, {})
		visited[id] = true
		_block_seen_corridors[slot] = visited
		_block_write_corridors()


## Une place déconnectée garde son corps et son jeton. Garder aussi ses pieds
## si sa salle reste résidente ; sinon réserver un autre appui sans lui attribuer
## de découverte. Un partenaire connecté en attente d'accusé n'est jamais déplacé.
func _block_absent_guest_anchor(next: int, host: Hero) -> Dictionary:
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if guest == null:
		return {}
	var mount := organica_block_mount
	var future := mount.stream.zone_for(next)
	var current := _block_room_for_slot(NetSync.GUEST_SLOT)
	var checkpoint_room := current
	if mount.model.room_definition(current).is_empty():
		checkpoint_room = int(_block_last_authored.get(NetSync.GUEST_SLOT, -1))
	if current in future and checkpoint_room in future:
		return {}
	if not guest.absent:
		return {"blocked": true}
	future.erase(next)
	future.push_front(next)
	for room: int in future:
		if room not in mount.zone_ids() or mount.model.room_definition(room).is_empty():
			continue
		var point := mount.recovery_foot(room, guest.global_position, host.global_position)
		if point.is_finite():
			return {"room": room, "foot": point}
	return {"blocked": true}


func _step_organica_block(h: Hero, pump_checkpoint: bool = true) -> void:
	if not is_instance_valid(organica_block_mount):
		return
	if _is_remote_view():
		_update_block_frontier()
		return  # la carte invitée consomme uniquement la salle décidée par l’hôte
	var mount := organica_block_mount
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	var second_changed := false
	if coop_biomes_active and is_instance_valid(guest) and not guest.absent and not guest.is_dead() \
			and not net._guest_gated():
		var second := _block_stable_room(guest, _block_room_for_slot(NetSync.GUEST_SLOT))
		if second in mount.zone_ids() and second != _block_room_for_slot(NetSync.GUEST_SLOT):
			_block_record_room(NetSync.GUEST_SLOT, second)
			_block_observe_guest()
			_block_heart(second, mount.model.room_definition(second))
			second_changed = true
	_update_block_frontier()
	var next := -1
	if h != null and not h.is_dead() and not h.absent:
		next = _block_stable_room(h, _block_room_for_slot(NetSync.HOST_SLOT))
		if next not in mount.zone_ids() or next == _block_room_for_slot(NetSync.HOST_SLOT):
			next = -1
		if next >= 0 and coop_biomes_active and net.guest_connected():
			var partner := _block_frontier_state.y
			if _block_frontier_state.z != 0 or partner < 0 or partner not in mount.stream.zone_for(next):
				next = -1
	var reservation := {}
	if next >= 0 and coop_biomes_active and not net.guest_connected():
		reservation = _block_absent_guest_anchor(next, h)
		if reservation.get("blocked", false):
			next = -1
	_block_commit_heart_occupation(_block_occupied_with(next, int(reservation.get("room", -1))))
	if next >= 0 and mount.show_room(next):
		if reservation.has("room") and is_instance_valid(guest):
			guest.enter_biome_room(reservation["foot"])
			_block_record_room(NetSync.GUEST_SLOT, reservation["room"])
		_block_record_room(NetSync.HOST_SLOT, next)
		if coop_biomes_active:
			_publish_block_zone(next)
		_block_display_focus(next, true)
		_queue_block_checkpoint()
	elif second_changed:
		_block_sync_other_portals()
		_queue_block_checkpoint()
	if pump_checkpoint and _block_checkpoint_due \
			and Time.get_ticks_msec() - _block_checkpoint_last_auto_ms >= BLOCK_AUTO_CHECKPOINT_MS:
		_flush_block_checkpoint()


func _block_display_focus(next: int, record_visit: bool) -> void:
	_block_drop_other_portals()
	var mount := organica_block_mount
	for child: Node in level.get_children():
		if child == _organica_habillage:
			continue # Le décor suit la caméra, pas l’identité de la salle résidente.
		level.remove_child(child)
		child.queue_free()
	gates.clear()
	gate_hint = ""
	var client := _is_remote_view()
	var logical := StringName("organica_%d" % next)
	var def := mount.model.room_definition(next) if not client else _organica_replica_room(logical,
		{"seed": _block_wire_state["seed"], "variant": _block_wire_state["variants"][next],
			"reverse": _client_gen.get("organica_map", {}).get("reverse", false)}, {})
	if def.is_empty():
		# Le courant identifie la case réellement occupée, pas la dernière
		# rencontre. Le couloir n’a ni portail, ni butin, ni état de rencontre.
		if not client:
			encounter = logical
		_room_entry = "arrival"
		_current_def = {"title": "Organica · Couloir", "kind": "corridor", "gates": []}
		terrain_skin = mount.primary_skin(next)
		if is_instance_valid(terrain_skin):
			level.position = mount.stream.origin(next)
			actors.position = level.position
		branch_altar = null
		hud.encounter_name = _current_def["title"]
		_block_sync_other_portals()
		_update_organica_minimap(true)
		return
	if not client:
		encounter = logical
	_room_entry = "arrival"
	_current_def = def
	terrain_skin = mount.primary_skin(next)
	var offset := mount.stream.origin(next)
	level.position = offset
	actors.position = offset
	if record_visit:
		var visited: Dictionary = run.get("rooms_visited", {})
		visited[String(encounter)] = true
		run["rooms_visited"] = visited
		run["path"].append(String(encounter))
	for g: Dictionary in def.get("gates", []):
		var gate_def := _block_gate_data(next, _biome_gate(encounter, g), offset)
		if gate_def.is_empty():
			continue
		var gate := SectorGate.new()
		gate.position = -offset
		gate.setup(gate_def)
		level.add_child(gate)
		gates.append(gate)
	for feet: Vector2 in def.get("organica_closed_valves", []):
		_block_valve_label(feet, level, true)
	_block_sync_other_portals()
	hud.encounter_name = def["title"]
	if not client:
		_block_heart(next, def)
		_observe_organica_room(NetSync.HOST_SLOT)
		if coop_biomes_active:
			_block_observe_guest()
	_update_organica_minimap(true)


func _clear_organica_block() -> void:
	_block_drop_other_portals()
	_block_commit_heart_occupation([])
	_block_write_corridors()
	_block_camera.leave()
	_block_slot_rooms.clear()
	_block_seen_corridors.clear()
	_block_last_authored.clear()
	_block_checkpoint_due = false
	_block_checkpoint_attempts = 0
	_block_heart_occupants = []
	_block_occupancy_cache = []
	_block_occupancy_key = Vector2i(-2, -2)
	if is_instance_valid(organica_block_mount):
		organica_block_mount.clear()
		remove_child(organica_block_mount)
		organica_block_mount.queue_free()
	organica_block_mount = null
	_block_wire_sector = &""
	_block_wire_state = {}
	_block_ack_revision = -1
	_block_client_revision = -1
	_block_sent_ack = -1
	_block_frontier_state = Vector3i(-2, -2, -2)


func _block_observe_guest() -> void:
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if guest == null or guest.absent or not net.guest_supports_organica_block() or net._guest_gated():
		return
	var id := _block_room_for_slot(NetSync.GUEST_SLOT)
	var def := organica.room_definition(id)
	if not def.is_empty():
		var links: Array[int] = []
		links.assign(def.get("organica_visible_links", []))
		var before := organica.observed_memory(OrganicaState.MAP_GUEST_SLOT)
		if organica.observe(OrganicaState.MAP_GUEST_SLOT, id, links) \
				and before != organica.observed_memory(OrganicaState.MAP_GUEST_SLOT):
			_queue_block_checkpoint()


func _is_p04_g04_trial() -> bool:
	return save_dir == P04Troncon.save_dir() and P04Troncon.requested(net_config)


func _open_organica_web_recovery(snap: Dictionary, path: String) -> void:
	if snap.is_empty() and not SaveStore.recovery_exists(save_dir):
		_start_organica_web_trial()
		return
	var problem := _organica_web_recovery_problem(snap)
	if problem not in ["", "perime"]:
		var backup := SaveStore.apply_recovery_defeat(path, SaveStore._read_one(path + ".bak", "reprise"))
		if _organica_web_recovery_problem(backup) == "":
			snap = backup
			problem = ""
	if problem == "":
		if snap.get("failed", false) == true:
			abandon_recovery(snap, _terminal_recovery_reason(snap))
		else:
			_restore_sector_recovery(snap, BiomeLayout.ORGANICA_WAITING)
			_retire_organica_web_replaced_defeat()
		return
	if problem == "perime":
		_clear_closed_recovery(snap["run"], world.world_seed)
		if SaveStore.recovery_exists(save_dir):
			_organica_web_back_to_menu("Impossible de réinitialiser la reprise de l’essai Organica.")
			return
		_start_organica_web_trial("Ancienne reprise écartée. Nouvel essai : franchis la porte.")
		return
	await _archive_organica_web_recovery(path, problem)


var _organica_archive_waiting: bool = false


func _organica_web_recovery_problem(snap: Dictionary) -> String:
	var tagged: bool = (snap.get("run") is Dictionary and snap["run"].get(ORGANICA_WEB_RUN_FLAG) == true
		and snap.get("sector") == BiomeLayout.ORGANICA_WAITING and snap.has("biome_layout") and not _is_coop_recovery(snap))
	return recovery_problem(snap) if tagged else "format étranger ou illisible"


func _archive_organica_web_recovery(path: String, problem: String) -> void:
	var archive := SaveStore.prepare_organica_archive(path)
	if archive.is_empty():
		_organica_web_back_to_menu("Archive impossible. La reprise de l’essai Organica est conservée.")
		return
	var before := hero.process_mode
	var status := SaveStore.organica_archive_status(archive)
	if status == "pending":
		_organica_archive_waiting = true
		hero.process_mode = Node.PROCESS_MODE_DISABLED
		hud.banner = "Vérification de l’archive de l’essai Organica. Garde cet onglet ouvert."
		while status == "pending":
			await get_tree().create_timer(0.10, true).timeout
			status = SaveStore.organica_archive_status(archive)
		hero.process_mode = before
		_organica_archive_waiting = false
	if status != "confirmed":
		SaveStore.cancel_web_recovery_check(archive["key"])
		_organica_web_back_to_menu("Archive non confirmée par le navigateur. La reprise de l’essai Organica est conservée.")
		return
	if not SaveStore.retire_archived_organica_recovery(path, archive):
		_organica_web_back_to_menu("Retrait de la reprise impossible. Aucun nouvel essai lancé.")
		return
	# Une archive ne prouve pas une clôture : garder le reçu terminal indépendant.
	save_log.append("reprise de l’essai Organica archivée : " + problem)
	_start_organica_web_trial("Ancienne reprise archivée. Nouvel essai : franchis la porte.")


func _start_organica_web_trial(message: String = "") -> void:
	# La préparation normale clôt l’éventuel essai précédent et crée un seul nouvel identifiant.
	# Ne pas remplacer un reçu terminal si la clôture du monde n’a pas pu être sauvegardée.
	if not _track_run(SectorDefs.START, ENCOUNTERS[SectorDefs.START]):
		_organica_web_back_to_menu("Sauvegarde de l’essai impossible. La reprise précédente est conservée.")
		return
	hero.revive(hero.global_position)
	run["biome"] = String(WorldGraph.ORGANICA_ID)
	run["boss_id"] = String(WorldGraph.FINAL_ID)
	run[ORGANICA_WEB_RUN_FLAG] = true
	run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	run[WorldGraph.FINAL_ACCESS] = true  # active le format étendu, sans créditer de victoire
	if not _travel_to_sector(BiomeLayout.ORGANICA_WAITING, "arrival"):
		_organica_web_back_to_menu("Organica n’a pas pu être ouverte. Réessaie depuis le menu.")
	else:
		_retire_organica_web_replaced_defeat()
		if message != "" and _save_alert == "":
			hud.banner = message


func _retire_organica_web_replaced_defeat() -> void:
	if OS.has_feature("web"):
		SaveStore.retire_orphaned_defeat(SaveStore.recovery_path(save_dir), SaveStore.world_path(save_dir),
			String(run.get(SaveStore.DEFEAT_RUN_ID, "")))


func _organica_web_back_to_menu(message: String) -> void:
	MainMenu.last_message = message
	MainMenu.suppress_direct_launch_once = true
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func _room_switch_failed(problem: String) -> void:
	MainMenu.last_message = "Impossible de clore l’expédition (%s)." % problem
	net.close()
	get_tree().change_scene_to_file(MENU_SCENE)


func _start_host() -> void:
	var err := net.host(int(net_config.get("port", NetSync.DEFAULT_PORT)), String(net_config.get("bind", "*")))
	if err != OK:
		hud.banner = "Impossible d'héberger (port occupé ?)"
		return
	hero.show_player_tag = true
	# J7 : adresse à communiquer au partenaire (réseau LOCAL), distincte de l'adresse publique.
	var ips: Array[String] = NetSync.local_ipv4()
	var shown: Array[String] = ips.slice(0, 2)
	host_line = "Adresse LOCALE à donner au partenaire : %s · port %d\n(Par Internet : adresse publique et port ouvert, non testé)" % [" ou ".join(shown) if not shown.is_empty() else "introuvable", int(net_config.get("port", NetSync.DEFAULT_PORT))]
	# L'aide des commandes ne doit pas recouvrir cette information.
	if hud.is_help_visible():
		hud.toggle_help()
	session_note("hébergement (port %d) — adresse locale non journalisée" % int(net_config.get("port", NetSync.DEFAULT_PORT)))
	net.guest_left.connect(func(_s: int) -> void:
		hud.banner = "Invité déconnecté — sa place est gardée"
		if is_instance_valid(tier_boss) and tier_boss is Geolier:
			(tier_boss as Geolier).leave_team())
	net.guest_returned.connect(func(_s: int) -> void:
		_coop_c1_rejoin_visit = sector_version
		hud.banner = "Invité de retour")
	net.guest_joined.connect(func(_s: int) -> void: hud.banner = "")


func _start_client() -> void:
	# L'invité n'exécute aucune simulation : tous les héros sont de simples affichages.
	_make_display_only(hero)
	local_slot = NetSync.GUEST_SLOT
	Trouvaille.local_slot = local_slot
	HealSource.local_slot = local_slot
	RewardPedestal.local_slot = local_slot
	if not P04Troncon.duo_requested(net_config):
		_load_client_profile()
	var token: String = net_config.get("token", "")
	var err := net.join(String(net_config.get("address", "127.0.0.1")), int(net_config.get("port", NetSync.DEFAULT_PORT)), token, net_config.get("hero", &"mage"))
	hud.banner = "Connexion à l'hôte…" if err == OK else "Connexion impossible"
	net.joined.connect(func(_s: int) -> void: hud.banner = "")
	net.join_refused.connect(func(reason: String) -> void:
		if reason == P04Troncon.DUO_REFUSAL:
			MainMenu.suppress_direct_launch_once = true
		_leave_with_message(reason if reason == MainMenu.TOKEN_WRITE_REFUSAL else "Refusé : %s" % reason))
	net.connection_failed.connect(func() -> void: _leave_with_message("Hôte injoignable"))
	net.server_lost.connect(func() -> void: _leave_with_message("Connexion à l'hôte perdue"))


func _open_session_log_if_enabled() -> void:
	if net_config.has("mode") and not net_config.has("net_test") and not bool(net_config.get("no_journal", false)):
		session_log = SessionLog.new()
		add_child(session_log)
		session_log.open("Mode : %s ; héros choisi : %s%s" % [net_config.get("mode", "?"), net_config.get("hero", "?"), " ; mode développeur" if dev_mode else ""])
		sector_entered.connect(func(id: StringName, _e: String) -> void:
			var title: String = ENCOUNTERS[id]["title"] if ENCOUNTERS.has(id) else sector_def()["title"]
			session_log.sector(String(id), title))
		encounter_outcome.connect(func(o: Dictionary) -> void: session_log.note("issue de la rencontre %s : %s" % [o["enc"], "victoire" if o["result"] == "victory" else "équipe à terre"]))
		if String(net_config.get("mode", "")) != "client":
			_watch_local_hero(hero)
		GameSettings.ensure_loaded()
		if not GameSettings.help_at_start and hud.is_help_visible():
			hud.toggle_help()


func _load_client_profile() -> void:
	if save_dir != "":
		profile_path = PlayerProfile.path_for(save_dir)
		var local_save := SaveStore.read(SaveStore.world_path(save_dir), "monde")
		var local_world: Variant = local_save.get("world", {})
		profile = _load_local_profile(profile_path, local_world if local_world is Dictionary else {})
		if profile.ensure_members() or profile.origin != "relu":
			_save_guest_profile()
	elif not profile_path.is_empty() and (profile.ensure_members() or profile.origin != "relu"):
		_save_guest_profile()
	profile.ensure_members()
	_refresh_guest_profile_notice()


func _refresh_guest_profile_notice() -> void:
	var notice := g09_profile_notice
	if not notice.is_empty():
		pass
	elif profile.archive_blocked:
		if profile.read_problem.begins_with(SaveStore.PROFILE_BUDGET_ERROR):
			notice = "Profil invité trop volumineux pour être relu ici. Le fichier d’origine est conservé ; cette session ne peut pas enregistrer le profil."
		else:
			notice = "Profil invité : copie de sécurité impossible. Le fichier d’origine est conservé ; cette session ne peut pas enregistrer le profil."
	elif profile.origin == "secours":
		notice = "Profil invité chargé depuis sa copie de secours."
	elif profile.origin == "illisible":
		notice = "Profil invité illisible : fichier archivé. Un profil de remplacement est utilisé."
	if notice != hud.profile_notice and not notice.is_empty():
		save_log.append("ALERTE : " + notice)
	hud.profile_notice = notice


## Le transport a choisi le mode avant l'envoi du jeton et du catalogue.
func select_g04_client_identity(trial: bool) -> String:
	var dir := P04Troncon.duo_dir("client") if trial else ""
	var token_path: String = dir.path_join("jeton.txt") if trial \
		else net_config.get("g04_native_token_path", MainMenu.TOKEN_PATH)
	var token: String = net_config.get("token", "")
	if token.is_empty():
		token = MainMenu.resolve_guest_token(token_path, net_config.has("net_test"))
	# Aucun profil n'est migré ou créé pour cette admission si le jeton est inutilisable.
	if token.is_empty():
		return ""
	if trial:
		save_dir = ""
		net_config["save_dir"] = ""
		profile_path = dir.path_join("profil_coop_v4.sav")
		net_config["coop_profile_path"] = profile_path
		if is_instance_valid(guide):
			guide.local_enabled = false
	else:
		net_config.erase(P04Troncon.FLAG)
		_open_session_log_if_enabled()
	if not profile_path.is_empty() and save_dir == "":
		profile = _load_local_profile(profile_path, {})
	_load_client_profile()
	net_config["token"] = token
	return token

func save_guest_techniques(ids: Variant) -> void:
	if profile_path.is_empty() or profile == null or profile.archive_blocked:
		return
	var next := PlayerProfile.from_dict(profile.to_dict())
	if next.add_techniques(PlayerProfile.network_techniques(ids)) == 0:
		return
	if not _save_profile_version(next):
		_note_save_problem("SAUVEGARDE DU PROFIL ÉCHOUÉE (%s)" % SaveStore.last_error)
		return
	profile = next
	if SaveStore.last_warning != "":
		_note_save_problem("Attention : " + SaveStore.last_warning)


func _leave_with_message(text: String) -> void:
	hud.banner = text
	net.close()
	_cancel_guest_camera_wait()
	if net_config.get("stay_on_disconnect", false):
		return
	get_tree().create_timer(BACK_TO_MENU_DELAY).timeout.connect(func() -> void:
		if is_inside_tree():
			MainMenu.last_message = text
			get_tree().change_scene_to_file(MENU_SCENE))


## Raccord de corde de l'invité : ne jamais laisser le héros caché ni la caméra figée (relecture Floz, 20/12).
func _cancel_guest_camera_wait() -> void:
	if _expedition_guest_camera_visit < 0:
		return
	_expedition_guest_camera_visit = -1
	var h := local_hero()
	if is_instance_valid(h):
		h.show()


static func hero_data_by_id(id: StringName) -> HeroData:
	match id:
		&"sabreur":
			return SABREUR
		&"mage":
			return MAGE
		&"faucheuse":
			return FAUCHEUSE
	return null


func hero_for_slot(slot: int) -> Hero:
	var h: Hero = heroes.get(slot)
	return h if h != null and is_instance_valid(h) else null


func local_hero() -> Hero:
	return hero_for_slot(local_slot)


## Héros présents (non déconnectés).
func present_heroes() -> Array[Hero]:
	var out: Array[Hero] = []
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h != null and not h.absent:
			out.append(h)
	return out


## Vrai si les secteurs générés de l'expédition courante sont des cartes J8 (mode épinglé, sinon le réglage).
func map_mode_j8() -> bool:
	var m: String = String(run.get("map_mode", ""))
	if m != "":
		return m == "j8"
	return generated_routes


func sector_def() -> Dictionary:
	if not _current_def.is_empty():
		return _current_def
	return ENCOUNTERS.get(encounter, ENCOUNTERS[SectorDefs.START])


## J8 : définition générée du secteur `id` (hôte/solo : génération validée, mise en cache ; reprise :
## reconstruction de la tentative enregistrée ; invité : reconstruction de la tentative de l'hôte,
## ou grille reçue). Renvoie la définition statique si le secteur n'est pas généré ici.
func _generated_def(id: StringName) -> Dictionary:
	if _is_remote_view():
		return _client_generated_def(id)
	if not map_mode_j8():
		_forced_gen = {}
		return ENCOUNTERS[id]
	if not _forced_gen.is_empty():
		var fg: Dictionary = _forced_gen
		_forced_gen = {}
		if fg.has("pool"):
			# Reprise avec identité de réservoir : exactement la même carte (version et empreinte vérifiées).
			var pd: Dictionary = MapPool.load_identity(fg["pool"]) if fg["pool"] is Dictionary else {}
			if not pd.is_empty() and StringName(String((fg["pool"] as Dictionary).get("sector", ""))) == id:
				_gen_cache[_cache_key(id, int((pd["gen"]["pool"] as Dictionary)["index"]))] = pd
				return pd
			push_warning("Reprise : carte du réservoir %s introuvable ou changée : secteur J7" % [fg["pool"]])
			_resume_fallback("carte du réservoir introuvable ou changée (version ou empreinte)")
			return ENCOUNTERS[id]
		var rb2: Dictionary = SectorBuilder.rebuild(id, fg) if String(fg.get("p", "")) == String(SectorDefs.SECTORS[id]["generated"]) else {}
		if not rb2.is_empty():
			return SectorBuilder.complete(id, rb2)
		_resume_fallback("carte générée non reconstruisible")
		return ENCOUNTERS[id]
	if _restoring:
		# Reprise sans identité de carte (ancienne sauvegarde) : le secteur repris reste J7.
		return ENCOUNTERS[id]
	var seed_value := SectorBuilder.sector_seed(world.world_seed, int(run.get("expedition", world.expeditions_started)), id)
	var key: String = "%s|%d" % [id, seed_value]
	if _gen_cache.has(key):
		return _gen_cache[key]  # définition fournie d'avance (outils, tests)
	var pool_index: int = pool_index_for(id)
	if pool_index >= 0:
		key = _cache_key(id, pool_index)
		if _pregen.has(key):
			_finish_pregen(key)
		if not _gen_cache.has(key):
			var pdef := MapPool.load_def(id, pool_index)
			if pdef.is_empty():
				push_warning("Réservoir : carte %s/%d illisible : secteur J7" % [id, pool_index])
				return ENCOUNTERS[id]
			_gen_cache[key] = pdef
		return _gen_cache[key]
	if not _gen_cache.has(key):
		if _pregen.has(key):
			# Génération anticipée en cours : on la termine ici (même carte que la synchrone).
			_finish_pregen(key)
		else:
			_gen_cache[key] = SectorBuilder.build(id, seed_value)
	return _gen_cache[key]


## Invité : la carte de l'hôte pour `id`. L'hôte fait autorité : identité du réservoir (version + empreinte
## vérifiées, puis empreinte de grille), sinon reconstruction de la tentative ; si rien ne concorde, ou si
## l'identité reçue est celle d'une carte absente d'ici, CHARGEMENT jusqu'à la grille de l'hôte.
func _client_generated_def(id: StringName) -> Dictionary:
	_client_loading = false
	client_load_failed = false
	if _client_gen.is_empty() or String(_client_gen.get("p", "")) != String(SectorDefs.SECTORS[id]["generated"]):
		return ENCOUNTERS[id]  # l'hôte joue ce secteur en J7 (pas d'identité de génération)
	if not test_reject_local_map:
		var local := _client_local_map(id)
		if not local.is_empty():
			return local
	if not _client_grid_def.is_empty():
		var ready: Dictionary = _client_grid_def
		_client_grid_def = {}
		return ready
	if not _client_grid.is_empty():
		var fromg := SectorBuilder.from_grid_bytes(id, _client_gen, _client_grid)
		if not fromg.is_empty():
			return fromg
		_client_grid = PackedByteArray()
	_client_loading = true
	_client_load_elapsed = 0.0
	client_load_failed = false
	_client_request_grid()
	return ENCOUNTERS[id]


func _client_local_map(id: StringName) -> Dictionary:
	var ident: Dictionary = MapPool.identity(_client_gen)
	if not ident.is_empty():
		var d := MapPool.load_identity(ident)
		if d.is_empty() or StringName(String(ident.get("sector", ""))) != id:
			return {}
		if String((d["gen"] as Dictionary).get("c", "")) != String(_client_gen.get("c", "")):
			return {}  # même fichier, empreinte de grille différente : on ne croit que l'hôte
		return d
	# Hors réservoir (générateur, option PC) : la reconstruction locale ne couvre ni les placements ni le phénomène
	# de l'hôte ; l'invité prend toujours son enregistrement complet (empreinte `rf` annoncée).
	return {}


## J8-b u8-10 : définition CREUSÉE d'un site fixe, ou {} (le site reste celui de J7).
## Hôte/solo : le refuge suit le réglage courant (c'est lui qui épingle le mode de l'expédition) ; les autres lieux
## suivent le mode épinglé. Reprise : seulement si la reprise porte l'identité de ce site (empreinte vérifiée), sinon
## le site repris reste J7 (ancienne reprise) ou, si la carte a changé, J7 avec alerte explicite.
## Invité : la carte de l'hôte fait foi ; la grille est reconstruite ici et son empreinte vérifiée (carte fixe, rien à demander).
func _site_def(id: StringName) -> Dictionary:
	if _is_remote_view():
		return _client_site_def(id)
	var forced: Dictionary = {}
	if not _forced_gen.is_empty() and String(_forced_gen.get("p", "")).begins_with("site:"):
		forced = _forced_gen
		_forced_gen = {}
	if _restoring or not forced.is_empty():
		if forced.is_empty():
			return {}  # reprise sans identité de site : le secteur repris reste J7
		var rd: Dictionary = SiteDug.def(id)
		var rg: Dictionary = rd["gen"]
		if String(forced.get("p", "")) != String(rg["p"]) or String(forced.get("c", "")) != String(rg["c"]) or int(forced.get("v", -1)) != int(rg["v"]):
			_resume_fallback("carte du site %s changée (version ou empreinte)" % id)
			return {}
		return rd
	var j8: bool = generated_routes if id == SectorDefs.START else map_mode_j8()
	if not j8:
		return {}
	return SiteDug.def(id)


## Invité : le site creusé de l'hôte, reconstruit localement. {} si l'hôte joue ce site en J7 (pas d'identité).
## Si l'identité annoncée ne correspond pas à la grille locale (autre version) : erreur claire, aucun terrain jouable.
func _client_site_def(id: StringName) -> Dictionary:
	if _client_gen.is_empty() or not String(_client_gen.get("p", "")).begins_with("site:"):
		return {}
	var local: Dictionary = SiteDug.def(id)
	var lg: Dictionary = local["gen"]
	if String(_client_gen.get("p", "")) == String(lg["p"]) and String(_client_gen.get("c", "")) == String(lg["c"]) and int(_client_gen.get("v", -1)) == int(lg["v"]) + test_site_version_shift:
		return local
	_client_loading = true
	client_load_failed = true
	_client_load_elapsed = 0.0
	return {}


func _failed_keys(retry: bool) -> String:
	var ok: String = InputRemap.pad_name(JOY_BUTTON_A) if InputHints.using_pad else "R"
	var quit: String = InputRemap.pad_name(JOY_BUTTON_B) if InputHints.using_pad else "Échap"
	return ("[%s] Réessayer    " % ok if retry else "") + "[%s] Quitter" % quit


## Réessayer après un délai dépassé : nouvelle attente complète pour la visite courante.
func client_retry_load() -> void:
	if not _client_loading or _coop_plan_blocked:
		return
	client_load_failed = false
	_client_load_elapsed = 0.0
	hud.banner = "Chargement de la carte de l'hôte…"
	_client_request_grid()


func _client_request_grid() -> void:
	_client_wait = 0.0
	if String(_client_gen.get("p", "")).begins_with("site:"):
		return  # site fixe : pas de grille à demander (reconstruction locale ou erreur de version)
	net.request_grid(encounter, _client_sector_version, _client_gen)


## Invité en chargement : héros figés (pas de chute dans le vide), bannière d'attente.
func _client_freeze_heroes() -> void:
	for h: Hero in heroes.values():
		if is_instance_valid(h) and h.predicted:
			h.process_mode = Node.PROCESS_MODE_DISABLED


func _client_thaw_heroes() -> void:
	for h: Hero in heroes.values():
		if is_instance_valid(h) and h.predicted:
			h.process_mode = Node.PROCESS_MODE_INHERIT


## Reprise : la carte enregistrée est inutilisable, le secteur repris est joué en J7 ; message VISIBLE, jamais de plantage.
func _resume_fallback(reason: String) -> void:
	_resume_warning = "Carte de la reprise inutilisable (%s) : secteur repris en géométrie J7" % reason
	save_log.append("ALERTE : " + _resume_warning)
	run["map_mode"] = "j7"


## Identité de la carte du secteur courant {sector, version, index, fp} (reprise, coop) ; {} si elle ne vient pas du réservoir.
func map_identity() -> Dictionary:
	return MapPool.identity(current_gen)


func _finish_pregen(key: String) -> void:
	var job: GenerationJob = _pregen[key]
	while not job.step(1 << 60):
		pass
	_pregen_done(key, job)
	_pregen_queue.erase(key)


## Index de la carte du réservoir pour le secteur `id` à l'expédition courante ; -1 si le réservoir n'est
## pas utilisé (option générateur, ou aucun réservoir livré pour cette route).
func pool_index_for(id: StringName) -> int:
	if not use_pool or not SectorBuilder.is_generated(id):
		return -1
	var plan_id: StringName = SectorDefs.SECTORS[id]["generated"]
	if not MapPool.has_pool(plan_id):
		return -1
	return MapPool.pick(world.world_seed, int(run.get("expedition", world.expeditions_started)), plan_id)


## Clé de cache d'un secteur généré à l'expédition courante (réservoir : version + index ; générateur : graine).
func _cache_key(id: StringName, pool_index: int) -> String:
	if pool_index >= 0:
		return "pool|%s|%d|%d" % [id, MapPool.manifest().pool_version, pool_index]
	return "%s|%d" % [id, SectorBuilder.sector_seed(world.world_seed, int(run.get("expedition", world.expeditions_started)), id)]


## Génération ANTICIPÉE (solo/hôte) : au refuge, les deux routes générées sont calculées par tranches
## pendant que l'équipe prépare le départ (données pures, sans fil : valable dans le navigateur).
## Même carte que la génération synchrone (même graine, même suite d'essais) ; si l'équipe arrive
## avant la fin, _generated_def termine le travail restant. Rien n'est choisi selon le temps.
const PREGEN_BUDGET_USEC: int = 8000
var _pregen: Dictionary = {}
var _pregen_queue: Array[String] = []


func prefetch_routes() -> void:
	if not map_mode_j8() or _is_remote_view():
		return
	var wanted: Array[String] = []
	for id: StringName in SectorDefs.SECTORS:
		if SectorBuilder.is_generated(id):
			wanted.append(_cache_key(id, pool_index_for(id)))
	# Les cartes des expéditions passées ne reviennent plus (mémoire : un graphe de navigation pèse des Mo).
	if _gen_cache.size() > 4:
		for old: String in _gen_cache.keys():
			if not wanted.has(old):
				_gen_cache.erase(old)
		var live: Dictionary = {}
		for d: Dictionary in _gen_cache.values():
			if d.has("terrain"):
				live[(d["terrain"] as TerrainGrid).get_instance_id()] = true
		for gid: int in _ready_skins.keys():
			if not live.has(gid):
				var stale: TerrainSkin = _ready_skins[gid]
				if is_instance_valid(stale) and not stale.is_inside_tree():
					stale.free()
				_ready_skins.erase(gid)
	for id: StringName in SectorDefs.SECTORS:
		if not SectorBuilder.is_generated(id):
			continue
		var seed_value := SectorBuilder.sector_seed(world.world_seed, int(run.get("expedition", world.expeditions_started)), id)
		var pidx: int = pool_index_for(id)
		var key: String = _cache_key(id, pidx)
		if _gen_cache.has(key) or _pregen.has(key) or _gen_cache.has("%s|%d" % [id, seed_value]):
			continue
		if pidx >= 0:
			# Réservoir : décodage immédiat (quelques ms), habillage préparé par tranches comme avant.
			var pdef := MapPool.load_def(id, pidx)
			if pdef.is_empty():
				continue
			_gen_cache[key] = pdef
			_pregen[key] = GenerationJob.for_def(id, pdef)
			_pregen_queue.append(key)
			continue
		var job := SectorBuilder.job(id, seed_value)
		job.with_skin = true
		_pregen[key] = job
		_pregen_queue.append(key)


func _step_pregen() -> void:
	if _pregen_queue.is_empty():
		return
	var key: String = _pregen_queue[0]
	var job: GenerationJob = _pregen[key]
	if job.step(PREGEN_BUDGET_USEC):
		_pregen_done(key, job)
		_pregen_queue.pop_front()


func _pregen_done(key: String, job: GenerationJob) -> void:
	_gen_cache[key] = job.result()
	_pregen.erase(key)
	var sk := job.take_skin()
	if sk != null:
		_ready_skins[(job.result()["terrain"] as TerrainGrid).get_instance_id()] = sk


## Habillages préparés hors de l'arbre, par grille (usage unique, voir GenerationJob.with_skin).
var _ready_skins: Dictionary = {}


func _free_pregen() -> void:
	for sk: TerrainSkin in _ready_skins.values():
		if is_instance_valid(sk) and not sk.is_inside_tree():
			sk.free()
	_ready_skins.clear()
	for job: GenerationJob in _pregen.values():
		job.discard()
	_pregen.clear()


## Graphe de navigation du secteur généré courant (bots de test) : celui de la validation, ou
## recalculé une fois (secteur reconstruit sans validation).
func nav_sim() -> ReachSim:
	if _current_def.is_empty() or not _current_def.has("terrain"):
		return null
	if not _current_def.has("nav"):
		# Carte du réservoir : graphe précalculé s'il est présent (outils, tests : hors export) ; sinon recalculé.
		var nav := MapPool.load_nav(_current_def)
		if not nav.is_empty():
			_current_def["nav"] = nav["sim"]
			_current_def["nav_main_plan"] = nav["main_plan"]
		else:
			var sim := ReachSim.new(_current_def.get("nav_terrain", _current_def["terrain"]))
			sim.build()
			_current_def["nav"] = sim
	return _current_def["nav"]


## Profondeur (px) sous `ref_y` jusqu'à la dernière cellule d'air à ciel ouvert de la grille (0 si aucune).
func _sky_depth_below(grid: TerrainGrid, ref_y: float) -> float:
	var low: float = ref_y
	for y: int in range(maxi(0, int((ref_y - grid.origin.y) / TerrainGrid.CELL) - 1), grid.height):
		var row_has: bool = false
		for x: int in grid.width:
			if grid.cells[y * grid.width + x] == TerrainGrid.AIR and grid.back[y * grid.width + x] == TerrainGrid.BACK_SKY:
				row_has = true
				break
		if row_has:
			low = maxf(low, grid.origin.y + (y + 1) * TerrainGrid.CELL)
	return low - ref_y


## Grille visuelle d'un site fixe (mémorisée : la définition ne change pas).
func _site_grid(id: StringName, def: Dictionary) -> TerrainGrid:
	if not _site_grids.has(id):
		_site_grids[id] = SiteGrid.build(id, def)
	return _site_grids[id]


func gate_by_id(id: StringName) -> SectorGate:
	for g: SectorGate in gates:
		if g.id() == id:
			return g
	return null


# --- Secteurs -------------------------------------------------------------------

## Compatibilité : rencontres de test et anciens appels.
func load_encounter(id: StringName) -> void:
	load_sector(id)


## Charge un secteur. Hôte/solo : géométrie, sorties, ennemis, et équipe placée à l'entrée.
## Invité : géométrie, sorties et dangers seulement (le reste arrive par les instantanés).
func load_sector(id: StringName, entry: String = "", verified_room: Dictionary = {},
		versioned_block_resume: bool = false) -> void:
	if coop_rescue_waiting():
		return
	if organica_split_checkpoint_protected():
		return  # seul le retour dédié au contexte conservé peut terminer la séparation
	var geolier_test: bool = id == SectorDefs.GEOLIER_TEST
	# Lot 5 : hôte en mode développeur ; l'invité suit la salle choisie par l'hôte.
	if geolier_test and ((not dev_mode and not net.is_client()) \
			or (_is_expedition_sector() and encounter != SectorDefs.START)):
		return
	if id == BiomeLayout.FINAL_ROOM and not _is_remote_view() and not _final_run_valid(run):
		return
	if id == BiomeLayout.ORGANICA_WAITING and not _is_remote_view() and not _organica_waiting_valid(run):
		return
	var room: Dictionary = verified_room
	# Puits « Cloisons » : carte unique des Puits (entrée par la chute du Refuge, sortie par la corde vers la Forêt).
	var cloisons: bool = id == PuitsCloisons.ID  # données fixes : l’invité construit la même carte que l’hôte
	if cloisons:
		room = PuitsCloisons.def()
		if room.is_empty():
			return
	var trial_guest_room: bool = _is_remote_view() and coop_biomes_active and not ENCOUNTERS.has(id)
	if not ENCOUNTERS.has(id) and not trial_guest_room and not cloisons:
		if not biome_run or not (_solo_biome_rooms() or coop_biomes_active):
			return
		if id == BiomeLayout.SECRET and not BiomeRoomState.secret_open(run):
			return
		if _coop_map_travel:
			var identity: Dictionary = _coop_travel_pending.get("identity", {})
			if identity.get("params", {}) != _coop_plan_params() or identity.get("room", "") != String(id) \
					or identity.get("entry", "") != entry:
				return
			room = _coop_travel_room
		elif coop_biomes_active and organica_rooms_on() and _organica_room_id(id) >= 0:
			room = _organica_room(id)
		elif coop_biomes_active:
			var plan := BiomeLayout.coop_plan(_coop_plan_params())
			if not plan.is_empty():
				room = BiomeLayout.coop_room_def(id, plan)
				if id == BiomeLayout.ORGANICA_WAITING and not room.is_empty():
					room = _with_organica_door(room)
		else:
			var regional_plan := BiomeLayout.regional_plan(StringName(run.get("biome", "")), world.world_seed)
			if regional_plan.is_empty():
				var descent: Dictionary = run.get("puits_descent", {})
				if descent.is_empty():
					descent = SectorBuilder.draw_puits_descent(world.world_seed, int(run["expedition"]))
				room = BiomeLayout.room_def(id, descent, _layout_has_returns(), _layout_has_secret(),
					_layout_has_altar(), _layout_has_merchant(), run.get(P04Troncon.RUN_FIELD, "") == P04Troncon.PILOT_ID)
				if not room.is_empty():
					run["puits_descent"] = descent
			elif _organica_room_id(id) >= 0:
				room = _organica_room(id)
			else:
				room = BiomeLayout.regional_room_def(id, regional_plan)
				if id == BiomeLayout.ORGANICA_WAITING and not room.is_empty():
					room = _with_organica_door(room)
		if room.is_empty():
			hud.banner = "Terrain des Puits indisponible." if run.get("biome", "") == String(BiomeLayout.PUITS) else "Salle du biome indisponible."
			return
	if coop_biomes_active and _coop_gate_in_progress:
		if room.is_empty() and id != SectorDefs.START:
			return
		var target_def: Dictionary = room if not room.is_empty() else ENCOUNTERS[SectorDefs.START]
		var entries: Dictionary = target_def.get("entries", {})
		var arrival: Variant = entries.get(entry, null)
		if not arrival is Vector2 or not arrival.is_finite():
			return
		if _coop_map_travel and not BiomeLayout.coop_travel_foot_valid(target_def, arrival):
			return
		if _coop_map_travel and _coop_travel_pending.has("organica_gate") and test_refuse_organica_commit_load:
			test_refuse_organica_commit_load = false
			return  # recette : échec du chargeur après accord, avant toute modification de scène
	# Juste avant de muter la scène : vérifier la même grille, variante et
	# cellule que le flux monte, en plus de la définition historique du seuil.
	var block_target := _organica_room_id(id)
	if not _is_remote_view() and _is_organica_block_trial() and block_target >= 0 \
			and not (versioned_block_resume and _restoring):
		var entries: Dictionary = room.get("entries", {})
		var actual_entry: String = entry if entries.has(entry) else (String(entries.keys()[0]) if not entries.is_empty() else "")
		var intended: Variant = entries.get(actual_entry)
		if not intended is Vector2 or not OrganicaBlockPortal.valid(organica, block_target, intended):
			hud.banner = "Seuil du bloc Organica sans appui sûr. Le passage est conservé."
			return
	# L'équipe quitte le carrefour (sortie, échec) avant la fin de la bataille : elle se termine sans elle.
	if conflict_director != null:
		conflict_director.resolve_offscreen()
		conflict_director = null
	if not _coop_map_travel and not _coop_travel_pending.is_empty():
		_clear_coop_travel()
	if coop_biomes_active and net.is_host():
		if id != SectorDefs.START or _arrival_reason not in ["echec", "abandon"]:
			_merge_coop_threshold_rewards(_coop_sector_profile_rewards)
		if save_dir.is_empty() and net.queue_coop_profile_rewards(_coop_threshold_rewards):
			_coop_threshold_rewards.clear()
		_coop_sector_profile_rewards.clear()
		_coop_profile_reward_serial = 0
	if id != SectorDefs.START:
		_coop_reward_closure_saved = false
	if id == SectorDefs.START and _new_coop_biomes and not _is_remote_view() and not coop_biomes_active:
		if net.is_host():
			net.require_coop_biomes_guest()
		coop_biomes_active = net.is_host() or bool(net_config.get("close_room_recovery", false))
		biome_mode = coop_biomes_active
	encounter = id
	_route_corruption_target = false
	_corruption_arrival = ""
	_route_reward_elite = &""
	sector_version += 1
	_legacy_reward_spawn_ordinal = 0
	if not _is_remote_view():
		_enforce_hero_locks()
	_current_def = {}
	current_gen = {}
	_client_loading = false
	var def: Dictionary = room if not room.is_empty() else ENCOUNTERS.get(id, ENCOUNTERS[SectorDefs.START])
	if trial_guest_room and room.is_empty():
		_client_loading = true
		client_load_failed = _coop_plan_blocked
		_client_load_elapsed = 0.0
	if not room.is_empty():
		_current_def = room
	elif geolier_test:
		def = SiteDug.def(SectorDefs.LAIR)
		for key: String in ["title", "kind", "entries", "gates"]:
			def[key] = ENCOUNTERS[id][key]
		_current_def = def
	elif SectorBuilder.is_generated(id):
		var gdef := _generated_def(id)
		if gdef.has("terrain"):
			def = gdef
			_current_def = gdef
			current_gen = gdef["gen"]
			if not current_gen.has("pool") and not current_gen.has("rf"):
				current_gen["rf"] = SectorBuilder.record_fingerprint(gdef)  # empreinte d'enregistrement annoncée à l'invité
	elif dug_sites_enabled and SiteDug.has_site(id):
		var sdef := _site_def(id)
		if not sdef.is_empty():
			def = sdef
			_current_def = sdef
			current_gen = (sdef["gen"] as Dictionary).duplicate()
	# Refuge « bourg » : carte de 2560 px (RefugeBourg), mêmes données pour l'hôte, le solo et l'invité.
	var bourg: bool = id == SectorDefs.START and refuge_bourg and room.is_empty() and not geolier_test and not _client_loading
	refuge_bourg_active = bourg
	if bourg:
		def = RefugeBourg.def()
		_current_def = def
		current_gen = {}
	var intro_cabane := id == BiomeLayout.FORET_ENTRY and _cloche_essai_actif() and not _cloche_jour
	# Identité réseau = salle d'origine : l'invité la reconstruit puis applique le même aménagement de l'expédition.
	var identity_def := def
	if intro_cabane:
		def = def.duplicate(true)
		_current_def = def
		def["entries"]["arrival"] = Vector2(ExpeditionCloche.FISSURE_X, ExpeditionCloche.FLOOR_Y)
		def["gates"] = [] # l’expédition tutorielle ne lance pas un boss régional
		_expedition_road_beyond_cabane(def)
	if not _client_loading and (entry == "" or not def["entries"].has(entry)):
		entry = SectorDefs.default_entry(id) if room.is_empty() else (def["entries"] as Dictionary).keys()[0]
	if cloisons and coop_biomes_active:
		current_gen = _client_gen if trial_guest_room else PuitsCloisons.identity(entry)
	elif not room.is_empty() and coop_biomes_active:
		current_gen = _client_gen if trial_guest_room else _coop_room_identity(id, entry, identity_def)
	if net.is_host() and (coop_biomes_active or not current_gen.is_empty()):
		net.host_begin_map_visit()
	_room_entry = "" if room.is_empty() else entry
	if id == BiomeLayout.FINAL_ROOM and not _is_remote_view() and not run.has("final_flow"):
		run["final_flow"] = _new_final_flow().to_dict()
	var returns := _room_returns()
	var room_state := BiomeRoomState.read(run, id) if returns else {}
	if not room.is_empty() and not _restoring and not trial_guest_room and not cloisons:
		var visited: Dictionary = run.get("rooms_visited", {})
		visited[String(id)] = true
		run["rooms_visited"] = visited
		run["path"].append(String(id))
	# Retirer de l'arbre tout de suite : un ancien nœud ne doit plus simuler, ni être vu
	# par les groupes (HUD, bot), ni décompter la nouvelle rencontre.
	var old: Array[Node] = []
	old.append_array(level.get_children())
	# Hôte comme invité : aucun acteur ne survit à un changement de secteur (l'invité recrée les
	# siens depuis l'instantané suivant).
	if _is_remote_view():
		net.client_clear_entities(_client_gen.has(OrganicaBlockWire.KEY))
	old.append_array(actors.get_children())
	for child: Node in get_children():
		if child is Projectile or child is EnemyProjectile:
			old.append(child)
	for child: Node in old:
		child.get_parent().remove_child(child)
		child.queue_free()
	_block_drop_other_portals()
	gates.clear()
	boss = null
	tier_boss = null
	_retenue_art = null
	imprint = null
	amber_marker = null
	poulie = null
	if not _poulie_crossing:
		_poulie_pending = {}  # visite quittée sans passer par un seuil : le reçu non écrit est perdu
	branch_altar = null
	biome_merchant = null
	_weapon_altar_taken = id == BiomeLayout.ALTAR and room_state.get(BiomeRoomState.ALTAR_TAKEN, false)
	biome_miniboss = null
	_secret_hint_pending = false
	faction_post = null
	mist_marker = null
	mist_veil = null
	climate_layer = null
	_resolved = false
	_room_won = false
	_final_pending = false
	_final_web_write = false
	_final_delay = -1.0
	gate_hint = ""
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if is_instance_valid(h) and is_instance_valid(h.kit):
			h.kit.clear_pending()
	if _is_remote_view() and _client_loading:
		# Carte de l'hôte pas encore validée : rien de jouable (ni terrain, ni sorties, ni J7 provisoire).
		terrain_skin = null
		_current_def = {}
		current_gen = {}
		_client_freeze_heroes()
		hud.encounter_name = def["title"]
		hud.banner = "Chargement de la carte de l'hôte…"
		if _coop_plan_blocked:
			hud.banner = "Plan du biome incompatible. Relancez l’essai ou mettez les deux jeux à la même version.\n%s" % _failed_keys(false)
		elif client_load_failed:
			hud.banner = "Carte de ce lieu différente de celle de l'hôte (versions du jeu différentes).\n%s" % _failed_keys(false)
		return
	if _is_remote_view():
		_client_thaw_heroes()
	var block_room := _organica_room_id(id)
	var in_block := _mount_organica_block(block_room)
	var block_offset := organica_block_mount.stream.origin(block_room) if in_block else Vector2.ZERO
	# Legacy per-sector decorations stay local; gates have explicit world rectangles.
	level.position = block_offset
	actors.position = block_offset
	var width: float = def["width"]
	var height: float = def["height"]
	var top: float = def.get("top", 360.0 - height)
	var bottom: float = def.get("bottom", 360.0)
	var terrain: TerrainGrid = def.get("terrain")
	terrain_skin = null
	# J8-b u7 : site fixe habillé en terrain — grille VISUELLE distincte ; collisions, cadre, bornes caméra,
	# sorties et placements restent ceux de la définition J7 (aucun rectangle coloré, aucune tuile par bloc).
	var site_grid: TerrainGrid = null
	if generated_routes and terrain == null and site_skin_enabled and not bourg and SiteGrid.has_site(id):
		site_grid = _site_grid(id, def)
	var skinned: bool = terrain != null or site_grid != null
	_organica_habillage = null
	if block_room >= 0 or id == BiomeLayout.ORGANICA_WAITING:
		_organica_habillage = OrganicaAmbience.mount_art(level, camera)
	if in_block:
		terrain_skin = organica_block_mount.primary_skin(block_room)
	elif skinned:
		var skin_grid: TerrainGrid = terrain if terrain != null else site_grid
		# J8 : terrain sculpté — habillage TileMapLayer séparé ; collisions par rectangles fusionnés
		# (cadre compris), sans rectangles colorés.
		var ready_id: int = skin_grid.get_instance_id()
		if _ready_skins.has(ready_id):
			# Habillage déjà préparé pendant la génération anticipée : on l'insère, c'est tout.
			terrain_skin = _ready_skins[ready_id]
			_ready_skins.erase(ready_id)
			level.add_child(terrain_skin)
		else:
			terrain_skin = TerrainSkin.new()
			level.add_child(terrain_skin)
			terrain_skin.build(skin_grid, _organica_room_id(id) >= 0 or id == BiomeLayout.ORGANICA_WAITING)
		# Fond peint du lieu s'il existe (comme J7) ; sinon le dégradé et les silhouettes de TerrainSkin restent.
		var decor_id: StringName = SectorDefs.LAIR if geolier_test else id
		if not room.is_empty() and run.get("biome", "") == String(BiomeLayout.PUITS):
			decor_id = &"a1" if id == BiomeLayout.DESCENTE else SectorDefs.LAIR
		var place: StringName = SectorDecor.place_for(decor_id)
		_decor_place = &""
		if _organica_habillage == null and SectorDecor.has_place(place):
			var painted := SectorDecor.make_backdrop(place, camera)
			if painted != null:
				# Horizon au sol de référence (y 360), comme J7 ; si du ciel descend plus bas (fosses ouvertes), le bas de
				# mid est prolongé : son bord n'est jamais visible.
				(painted as DecorBackdrop).set_extend_down(_sky_depth_below(skin_grid, 360.0))
				painted.name = "Backdrop"
				terrain_skin.use_painted_backdrop(painted)
				_decor_place = place  # obstacles destructibles : même lieu que le fond
	elif cloisons:
		_decor_place = &""
		var cloison_decor := PuitsCloisonsDecor.new()
		cloison_decor.set("rock_exit", _expedition_rock_exit())
		level.add_child(cloison_decor)
		if _expedition_rock_exit():
			_mount_expedition_fissure(EXPEDITION_SPLICE_PUITS_ANCHOR, true)
	elif bourg:
		_decor_place = &""
		var backdrop: Node2D = REFUGE_BACKDROP.new()
		if _cloche_essai_actif():
			backdrop.name = "ExpeditionRefugeCiel"
			if _cloche_jour:
				backdrop.set("expedition_lumiere", 1.0)
		level.add_child(backdrop)
	elif _organica_habillage == null:
		_add_backdrop(width, height, def["tint"], id)
	if not bourg and not in_block and _organica_habillage == null:
		# Ambiance légère du biome (gouttes, spores, vent) : décor seul, derrière les acteurs.
		BiomeAmbience.mount(level, StringName(String(run.get("biome", ""))), Rect2(0.0, top, width, bottom - top), hash(id))
	if not in_block:
		for rect: Rect2 in def["solid"]:
			_add_block(rect, false, not skinned)
		for rect: Rect2 in def["platforms"]:
			_add_block(rect, true, not skinned)
	if cloisons:
		var solid_segments: Array = def["segments"]
		_add_cloisons_body(_expedition_open_shaft_segments(solid_segments) if _expedition_rock_exit() else solid_segments)
	if bourg:
		RefugeBourg.build(level, self)
	if terrain == null:
		_add_block(Rect2(-16, 360 - height - 200, 16, height + 200), false, false)  # murs du cadre : hors champ, invisibles
		_add_block(Rect2(width, 360 - height - 200, 16, height + 200), false, false)
	for r: Rect2 in def["hazards"]:
		var hz := Hazard.new()
		hz.setup(r, not _is_remote_view())
		level.add_child(hz)
	var gate_defs: Array = (def["gates"] as Array).duplicate()
	if id == SectorDefs.START and biome_mode and not bourg:
		gate_defs.append(FOREST_GATE)
	for g: Dictionary in gate_defs:
		var gate := SectorGate.new()
		var gate_def := _biome_gate(id, g)
		if in_block:
			gate_def = _block_gate_data(block_room, gate_def, block_offset)
			if gate_def.is_empty():
				gate.free()
				continue
			gate.position = -block_offset
		gate.setup(gate_def)
		if trial_guest_room:
			gate.is_open = false
			gate.visible = gate.id() != BiomeLayout.SECRET_GATE
		elif gate.id() == BiomeLayout.SECRET_GATE:
			gate.is_open = BiomeRoomState.secret_open(run)
			gate.visible = gate.is_open
			_secret_hint_pending = not gate.is_open
		if returns and not trial_guest_room:
			if g.get("shortcut_locked", false):
				gate.is_open = run.get(BiomeRoomState.SHORTCUT_FIELD, false)
			elif g["requires_clear"]:
				gate.is_open = room_state.get("cleared", false)
		level.add_child(gate)
		gates.append(gate)
	# L'invité quitte le chargeur avant les acteurs autoritaires. Le sens
	# interdit fait partie du seuil monté, dès la première réplique.
	if in_block:
		for feet: Vector2 in def.get("organica_closed_valves", []):
			_block_valve_label(feet, level, true)
	if id == BiomeLayout.FINAL_ROOM:
		_add_retenue_art()
	if SectorDecor.SECTOR_PLACE.has(id) and not bourg:
		level.add_child(DecorDresser.build(id, def, map_identity()))
	if id == BiomeLayout.CRETES_RAMPARTS:
		_attach_poulie_for_room(def)
	if id == &"a1":
		var point := AmberMarker.placement(id, def)
		if NpcPlacer.valid(point):
			var discreet := AmberMarker.discreet_rubbing(point)
			if discreet != null:
				level.add_child(discreet)
	camera.limit_left = 0
	camera.limit_top = int(top)
	camera.limit_right = int(width)
	camera.limit_bottom = int(bottom)
	if in_block:
		var bounds: Rect2i = organica_block_mount.layout["bounds"]
		var unit := OrganicaGridLayout.CELL_SIZE
		camera.limit_left = bounds.position.x * unit.x
		camera.limit_top = bounds.position.y * unit.y
		camera.limit_right = bounds.end.x * unit.x
		camera.limit_bottom = bounds.end.y * unit.y
	if bourg:
		camera.limit_left = int(RefugeBourg.CAMERA_LEFT)  # même origine que le décor peint
	hud.encounter_name = def["title"]
	if coop_biomes_active and not room.is_empty():
		_add_coop_travel_marker(def)
	if coop_biomes_active and id == BiomeLayout.MERCHANT and def.has("merchant"):
		_spawn_biome_merchant(def["merchant"])
	# Corde des Puits Cloisons : posée pour chaque héros (hôte et invité), retirée ailleurs ; la corde de salle
	# (statique) sert aussi aux héros créés après le chargement (invité qui arrive en cours de salle).
	Hero.sector_rope = PuitsCloisons.ROPE if cloisons else Rect2()
	for rope_slot: int in heroes:
		var climber := hero_for_slot(rope_slot)
		if climber != null:
			climber.rope = Rect2()
			climber.rope_exit_dir = 1
			climber.on_rope = false
	if _is_remote_view():
		if _expedition_guest_camera_visit == _client_sector_version and id == BiomeLayout.FORET_ENTRY:
			camera.global_position = EXPEDITION_SPLICE_FORET_ANCHOR + CAMERA_OFFSET
			camera.reset_smoothing()
			camera.force_update_scroll()
		_client_coop_gold = Vector2i.ZERO
		hud.banner = ""  # la bannière du nouveau secteur arrive par les méta-données
		_apply_pending_meta()
		net.client_map_ready(_client_sector_version)  # carte validée et posée : l'hôte peut appliquer mes commandes
		return  # L'invité reçoit ennemis et positions par les instantanés.
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h != null:
			h.mastery_active = id != SectorDefs.START and _is_expedition_sector()
			if id == SectorDefs.START and is_instance_valid(h.kit):
				h.kit.reset_run(h)  # V3.2 : chaque expédition repart avec une jauge d'âmes vide
	Servant.clear_corpses()  # V3.3 : les cadavres ne suivent pas d'une salle à l'autre
	if not _restoring and room.is_empty():
		_track_run(id, def)
	for pos: Vector2 in def["dummies"]:
		_spawn(REFUGE_DUMMY_SCENE if def.get("bourg", false) else DUMMY_SCENE, pos)
	if intro_cabane:
		_mount_cabane_view()
		if not _is_remote_view():  # chez l'invité, le Charognard et le loup arrivent par l'instantané
			_cabane.mount_predator(actors)
			_expedition_approach = _spawn_expedition_mob(&"loup", EXPEDITION_WOLF_FEET)
	elif id == PuitsCloisons.ID and _cloche_essai_actif() and not _cloche_jour and not _is_remote_view():
		_spawn_expedition_mob(&"rat_geant", EXPEDITION_RAT_FEET)
	_remaining = 0
	# Brume des filets : mêmes postes, même nombre ; les lanceurs se terrent, des rôdeurs myopes sortent.
	var misty: bool = misty_here()
	var inhabitants: Dictionary = MistDefs.spawns(def, misty)
	if id == BiomeLayout.CRETES_CAVE and (_solo_biome_rooms() or coop_biomes_active) and biome_run \
			and not WorldGraph.has_secret_victory(run, WorldGraph.CRETES_SECRET_BOSS):
		_spawn_cretes_secret_boss()
	if def["kind"] == "route" and not inhabitants["lanceurs"].is_empty():
		_route_reward_elite = &"lanceur"
	# Refonte : le mini-boss facultatif prend un poste AVANT la faune (indépendant du réglage du bestiaire).
	if id == BiomeLayout.SECRET and not BiomeRoomState.defeated(room_state, BiomeLayout.SECRET_POST):
		_spawn_biome_miniboss(BiomeLayout.SECRET_POST)
		if biome_miniboss != null:
			biome_miniboss.set_meta(ROOM_POST, BiomeLayout.SECRET_POST)
	if room.has("miniboss_post"):
		var regional_post: Vector2 = room["miniboss_post"]
		if not BiomeRoomState.defeated(room_state, regional_post):
			_spawn_biome_miniboss(regional_post)
			if biome_miniboss != null:
				biome_miniboss.set_meta(ROOM_POST, regional_post)
	if biome_run and def["kind"] == "route" and not (inhabitants["grunts"] as Array).is_empty() \
			and (room.is_empty() or not _layout_uses_secret_rule()):
		var mini_post: Vector2 = (inhabitants["grunts"] as Array).pop_back()
		if not returns or not BiomeRoomState.defeated(room_state, mini_post):
			_spawn_biome_miniboss(mini_post)
			if returns and biome_miniboss != null:
				biome_miniboss.set_meta(ROOM_POST, mini_post)
	# V2.4 : une partie des postes de fantassins accueille les espèces du bestiaire (palier de la profondeur).
	if def["kind"] == "route" and Bestiary.active():
		var depth: int = maxi(1, (run.get("path", []) as Array).size() - 1) if room.is_empty() else 1
		var taint: int = 0 if biome_run else world.corruption_of(String(def["route"]))
		var fauna_seed: int = hash([world.world_seed, int(run.get("expedition", 0)), depth, String(id)])
		var fauna: Dictionary
		if biome_run:
			fauna = _biome_route_encounter(id, inhabitants["grunts"], depth, fauna_seed, room.is_empty())
		else:
			fauna = Bestiary.compose(inhabitants["grunts"], Bestiary.tier_for(depth, taint), fauna_seed, taint)
			if bool(fauna.get("horde", false)):
				hud.banner = "Horde corrompue ! Essence en prime si le secteur est nettoyé"
				run["horde_sector"] = String(id)
			elif hud.banner == "":
				hud.banner = "Région %s (corruption %d)" % [WorldState.corruption_stage(taint), taint]
			if room.is_empty():
				_add_route_miniboss(fauna, depth, taint)
		last_fauna = fauna  # lu par les tests : ce que le tirage a décidé pour ce secteur
		inhabitants["grunts"] = fauna["grunts"]
		for b: Dictionary in fauna["beasts"]:
			var marked := bool(b.get("corruption_target", false))
			_route_corruption_target = _route_corruption_target or marked
			if returns and BiomeRoomState.defeated(room_state, b["pos"]):
				continue
			var beast: Beast = Bestiary.create(b["kind"], int(b["variant"]))
			beast.corruption_target = marked
			if beast.corruption_target:
				_corruption_arrival = "Corruption · %s" % beast.corruption_element_label()
				if not _route_gold_paid():
					if coop_biomes_active:
						_corruption_arrival += " · %d or à partager au nettoyage" % CORRUPTION_ROUTE_GOLD
					else:
						_corruption_arrival += " · +%d or au nettoyage" % CORRUPTION_ROUTE_GOLD
			beast.position = b["pos"]
			if returns:
				beast.set_meta(ROOM_POST, beast.position)
			actors.add_child(beast)
			_bind_enemy_defeat(beast)
			_remaining += 1
	for pos: Vector2 in inhabitants["grunts"]:
		if returns and BiomeRoomState.defeated(room_state, pos):
			continue
		var grunt: Enemy = _spawn(GRUNT_SCENE, pos)
		if returns:
			grunt.set_meta(ROOM_POST, pos)
		(grunt as Grunt).detect_scale = MistDefs.detect_scale(misty)
		_bind_enemy_defeat(grunt)
		_remaining += 1
	for pos: Vector2 in inhabitants["lanceurs"]:
		if returns and BiomeRoomState.defeated(room_state, pos):
			continue
		var l: Enemy = _spawn(LANCEUR_SCENE, pos)
		if returns:
			l.set_meta(ROOM_POST, pos)
		_bind_enemy_defeat(l)
		_remaining += 1
	for pos: Vector2 in def["trouvailles"]:
		var t := Trouvaille.new()
		t.position = pos
		actors.add_child(t)
		t.collected.connect(_on_trouvaille.bind(pos))
	# J7 : soin rare (une source par itinéraire, une utilisation par héros).
	for pos: Vector2 in def.get("sources", []):
		var src := HealSource.new()
		src.position = pos
		actors.add_child(src)
		src.used.connect(_on_heal_used)
	for fr: Dictionary in def.get("fragile", []):
		var block_rect: Rect2 = fr["rect"]
		if block_rect in room_state.get("broken", []):
			continue
		var blk := Breakable.new()
		blk.setup(block_rect, int(fr["res"]))
		actors.add_child(blk)
		if returns:
			blk.broken.connect(_on_room_block_broken)
	if def["boss"] != null and not room_state.get("cleared", false):
		if geolier_test or bool(def.get("tier_boss", false)):
			_spawn_tier_boss(def)
			if returns and tier_boss != null:
				tier_boss.set_meta(ROOM_POST, tier_boss.position)
		else:
			var b: BossDraft = BOSS_SCENE.instantiate()
			b.rng_seed = boss_seed
			b.position = def["boss"]
			actors.add_child(b)
			_bind_enemy_defeat(b)
			boss = b
			_remaining += 1
	if returns:
		_restore_room_rewards(def, room_state)
	if id == BiomeLayout.ALTAR:
		var point: Vector2 = def["altar"]
		_show_branch_altar(point)
		if coop_biomes_active:
			_stock_coop_altar_weapons(point, room_state)
		elif not _weapon_altar_taken and not room_state.has("offers"):
			_offer_altar_weapons(point, [])
	if id == BiomeLayout.MERCHANT and not coop_biomes_active:
		_spawn_biome_merchant(def["merchant"])
	if bool(def.get("conflict", false)):
		_start_conflict_episode()
		_show_faction_post(conflict.plan.get("post_owner", world.carrefour_owner()))
	if def["kind"] == "lair" and room.is_empty():
		hud.encounter_name = _lair_title(def["title"])
	if id == SectorDefs.CONVERGENCE:
		_spawn_intro_at_convergence(entry, def["entries"][entry])
	else:
		_spawn_phenomenon(id)
	if biome_run and id == SectorDefs.START and not _is_remote_view():
		_spawn_npcs(id, def)
	var organica_room: int = _organica_room_id(id)
	if organica_room >= 0 and not in_block:
		for feet: Vector2 in def.get("organica_closed_valves", []):
			_block_valve_label(feet, level, false)
	if organica_room >= 0 and organica != null and not _is_remote_view():
		if not in_block:
			OrganicaRoomSpawner.spawn_room(organica, organica_room, actors)
			_spawn_organica_heart(organica_room, def)
		else:
			_block_heart(organica_room, def)
	if not biome_run:  # PNJ, relevé d'ambre et filet : quêtes de l'ancien monde (communautés)
		_spawn_npcs(id, def)
		_spawn_amber(id, def)
		_spawn_mist_marker(id, def)
	_sync_mist_veil()
	_sync_climate(id)
	var keep_expedition: bool = id == BiomeLayout.ORGANICA_WAITING or _organica_room_id(id) >= 0 \
		or (coop_biomes_active and (_coop_gate_in_progress or _restoring) and id != SectorDefs.START)
	_place_team(def["entries"][entry] + block_offset, keep_expedition)
	if organica_room >= 0 and not _is_remote_view():
		_observe_organica_room(NetSync.HOST_SLOT)
	camera.reset_smoothing()
	hud.banner = GuideTexts.text("brume.arrivee") if misty else _corruption_arrival
	if id == SectorDefs.START and _arrival_banner != "":
		hud.banner = _arrival_banner
		_arrival_banner = ""
		if not _arrival_report.is_empty() and not _is_remote_view() and not _coop_rescue_leaving_to_menu:
			hud.show_report(_arrival_report)
		_arrival_report = {}
	if _save_alert != "":
		hud.banner = (hud.banner + "\n" if hud.banner != "" else "") + _save_alert
	if id == SectorDefs.START:
		prefetch_routes()
	elif id == BiomeLayout.FINAL_ROOM and _final_confirmed(run):
		_final_delay = 0.0
	elif id == BiomeLayout.ORGANICA_WAITING:
		hud.banner = "Essai solo : franchis la porte vers Organica." if _is_organica_web_trial() else "La suite d’Organica est en préparation."
	_show_startup_save_notices()
	sector_entered.emit(id, entry)


func _spawn_biome_merchant(point: Vector2) -> void:
	biome_merchant = BiomeMerchant.new()
	biome_merchant.position = point
	if not _is_remote_view():
		var seed := SectorBuilder.sector_seed(world.world_seed, int(run.get("expedition", 0)), encounter)
		biome_merchant.stock_relic(run, seed, NetSync.HOST_SLOT, coop_biomes_active)
		if coop_biomes_active:
			biome_merchant.stock_relic(run, hash([seed, NetSync.GUEST_SLOT]), NetSync.GUEST_SLOT, true)
	actors.add_child(biome_merchant)


func _route_gold_paid() -> bool:
	var key := _biome_route_key(encounter)
	if coop_biomes_active:
		return BiomeRoomState.coop_receipt(run, key) != Vector2i.ZERO
	return _corruption_paid().has(key)


## Solde et part du nettoyage pour la place du joueur, calculés par l’hôte.
func coop_gold_view(slot: int) -> Vector2i:
	if _is_remote_view():
		return _client_coop_gold
	var parts := BiomeRoomState.coop_receipt(run, _biome_route_key(encounter))
	var share: int = parts.x if slot == NetSync.HOST_SLOT else parts.y
	return Vector2i(BiomeRoomState.coop_gold(run, slot), share)


func _biome_route_key(id: StringName) -> String:
	return "%s/%s" % [String(run.get("biome", "")), id]


func _corruption_paid() -> Dictionary:
	var paid: Variant = run.get(CORRUPTION_PAID, {})
	return paid if paid is Dictionary else {}


## La composition entière est épinglée, y compris si aucun poste n'a changé.
func _biome_route_encounter(id: StringName, spots: Array, depth: int, seed_value: int, classic_route: bool) -> Dictionary:
	var biome := StringName(String(run.get("biome", "")))
	var key := _biome_route_key(id)
	var records_value: Variant = run.get(ROUTE_ENCOUNTERS, {})
	var records: Dictionary = records_value if records_value is Dictionary else {}
	var pinned: Variant = records.get(key, {})
	if pinned is Dictionary and pinned.get("grunts", null) is Array and pinned.get("beasts", null) is Array:
		return pinned.duplicate(true)
	var fauna := BiomeFauna.compose(biome, spots, depth, seed_value)
	if classic_route:
		_add_route_miniboss(fauna, depth, 0)
	# Une ancienne reprise a déjà vu son secteur courant, et son chemin connaît les visites précédentes.
	var path: Array = run.get("path", [])
	if not _restoring and path.count(String(id)) <= 1 and run_corruption() >= RUN_CORRUPTION_STEP:
		BiomeFauna.convert_one(biome, fauna["beasts"], seed_value)
	records[key] = fauna.duplicate(true)
	run[ROUTE_ENCOUNTERS] = records
	return fauna


## Mini-chef historique, au dernier poste restant des routes hors plan des salles.
func _add_route_miniboss(fauna: Dictionary, depth: int, taint: int) -> void:
	var grunts: Array = fauna["grunts"]
	if depth < 2 or bool(run.get("miniboss_done", false)) or grunts.is_empty():
		return
	var seed_value: int = hash([world.world_seed, int(run.get("expedition", 0)), depth, "mini"])
	var mb := Bestiary.pick_miniboss(Bestiary.tier_for(depth, taint), seed_value)
	if mb != &"":
		run["miniboss_done"] = true
		fauna["beasts"].append({"kind": mb, "pos": grunts.pop_back(), "variant": Beast.Variant.NORMAL})


func _show_faction_post(owner: Variant) -> void:
	if not (owner is String or owner is StringName) or not WorldState.FACTIONS.has(owner):
		return
	if faction_post == null:
		faction_post = FactionPost.new()
		faction_post.position = Vector2(365, ConflictDirector.GROUND_Y)
		level.add_child(faction_post)
	faction_post.faction = StringName(owner)
	faction_post.queue_redraw()


func _spawn_amber(id: StringName, def: Dictionary) -> void:
	if amber_marker != null:
		return
	var site := world.amber_site(id)
	if site == 0:
		return
	var point := AmberMarker.placement(id, def)
	if NpcPlacer.valid(point):
		_show_amber({"p": point, "site": site, "ready": world.can_examine_amber(site),
			"open": site == WorldState.AMBER_STONE and (world.amber_progress & WorldState.AMBER_STONE) != 0})


func _show_amber(state: Dictionary) -> void:
	var new_marker := amber_marker == null
	if new_marker:
		amber_marker = AmberMarker.new()
	amber_marker.position = state["p"]
	amber_marker.site = state["site"]
	amber_marker.examinable = state.get("ready", false)
	amber_marker.opened = state.get("open", false)
	if new_marker:
		level.add_child(amber_marker)


func _spawn_branch_altar() -> void:
	var reserved: Array = [] if biome_run else NpcPlacer.placements(encounter, sector_def(), _tracelin_route()).values()
	for node: Node in actors.get_children():
		if node is RewardPedestal:
			reserved.append(node.position)
	for marker: Node2D in [amber_marker, mist_marker]:
		if marker != null:
			reserved.append(marker.position)
	var def: Dictionary = sector_def()
	var point: Vector2 = BranchAltar.placement(def, reserved)
	if biome_run and not gates.is_empty() and not NpcPlacer.valid(point):
		var foot: Vector2 = RunGraph.gate_foot(gates[0].data)
		point = NpcPlacer.find_spot(def, foot.x, foot.y, 0.0, float(def["width"]), reserved,
			INF, NpcPlacer.ENTRY_MARGIN, false)
	if NpcPlacer.valid(point):
		_show_branch_altar(point)
		if biome_run and net.mode == NetSync.Mode.SOLO:
			_offer_altar_weapons(point, reserved)


func _stock_coop_altar_weapons(point: Vector2, state: Dictionary) -> void:
	if not net.is_host():
		return
	if state.get(BiomeRoomState.ALTAR_TAKEN, false):
		BiomeRoomState.record_altar_take(state, NetSync.HOST_SLOT)
	var reserved: Array = []
	for child: Node in actors.get_children():
		if is_instance_valid(child) and child is RewardPedestal:
			reserved.append(child.position)
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		if not BiomeRoomState.altar_taken(state, slot) and not _has_altar_weapon_offer(slot):
			_offer_altar_weapons(point, reserved, slot, 1)


func _has_altar_weapon_offer(slot: int) -> bool:
	for child: Node in actors.get_children():
		if is_instance_valid(child) and child is RewardPedestal and child.offer_kind == &"arme" \
				and child.owner_slot == slot and child.active and not child.is_taken:
			return true
	return false


func _offer_altar_weapons(point: Vector2, reserved: Array, slot: int = NetSync.HOST_SLOT, count: int = 3) -> void:
	var h: Hero = hero_for_slot(slot)
	if _coop_c1_reward_excluded(slot) or h == null or h.data == null:
		return
	var biome := StringName(String(run.get("biome", "")))
	var seed: int = hash([world.world_seed, int(run.get("expedition", 0)), String(encounter), String(biome), "autel"])
	if slot == NetSync.GUEST_SLOT:
		seed = hash([seed, slot])
	var offers: Array[StringName] = WeaponUpgrades.offer(h.data.hero_id, biome, h.loadout.weapon_upgrades, seed, count)
	var def: Dictionary = sector_def()
	if not reserved.has(point):
		reserved.append(point)
	# Espacer les socles et l'autel sur du sol plein, en cherchant d'abord vers l'intérieur.
	var inward: float = -1.0 if point.x > float(def["width"]) / 2.0 else 1.0
	for i: int in offers.size():
		var preferred_x: float = point.x + inward * NpcPlacer.NPC_SPACING * (i + 1)
		var spot: Vector2 = NpcPlacer.find_spot(def, preferred_x, point.y, point.x - 240.0,
			point.x + 240.0, reserved, BranchAltar.REACH.y, NpcPlacer.ENTRY_MARGIN, false)
		if not NpcPlacer.valid(spot):
			# Si la halte est étroite, son propre appui peut porter un socle unique.
			if i == 0:
				_add_reward(slot, {"kind": &"arme", "id": offers[i]}, point)
			break
		_add_reward(slot, {"kind": &"arme", "id": offers[i]}, spot)
		reserved.append(spot)


func _show_branch_altar(point: Vector2) -> void:
	if branch_altar == null:
		branch_altar = BranchAltar.new()
		branch_altar.position = point
		level.add_child(branch_altar)


func _altar_next() -> StringName:
	var h := local_hero()
	if profile == null or h == null or h.data == null or h.data.hero_id != BranchAltar.HERO:
		return &""
	var record := ProgressBook.hero(profile.progress, BranchAltar.HERO)
	return BranchAltar.next_path(record["path"], record["paths"])


func _altar_can_use(h: Hero) -> bool:
	return branch_altar != null and branch_altar.in_reach(h) and npc_talk.can_start(h) \
		and h.state == Hero.State.NORMAL and not h.dialogue_lock and not h.intent.talking


func request_branch_altar(h: Hero) -> bool:
	if branch_altar == null or not branch_altar.in_reach(h):
		return false
	if not _altar_can_use(h):
		return true
	if encounter == BiomeLayout.ALTAR or h.data == null or h.data.hero_id != BranchAltar.HERO:
		if biome_run:
			var already_taken: bool = _weapon_altar_taken
			if coop_biomes_active:
				already_taken = BiomeRoomState.altar_taken(BiomeRoomState.read(run, encounter), h.player_slot)
			hud.banner = "Amélioration d'arme déjà prise." if already_taken else "Les améliorations d'arme se prennent sur les socles."
		else:
			hud.banner = "L'autel répond seulement à la Faucheuse."
		return true
	var next := _altar_next()
	if next == &"":
		hud.banner = "Aucune autre voie débloquée."
	elif _is_remote_view():
		if _altar_request == 0:
			_altar_request = randi_range(1, 2147483647)
			net.send_progress_summary({"id": _altar_request, "visit": _client_sector_version, "path": next})
	elif ProgressBook.choose_path(profile.progress, BranchAltar.HERO, next):
		_progress_dirty = true
		_save_altar_path(next)
		net.send_progress_summary()
		_sync_progress()
		hud.banner = "Voie active · %s" % ProgressDefs.PATHS[next]["label"]
	return true


## Le résumé expose les voies du profil invité. La position et la visite sont celles de l'hôte.
func arbitrate_branch_altar(request: Dictionary, summary: Dictionary) -> void:
	var id: Variant = request.get("id")
	if not id is int or id <= 0 or id == _altar_reply.get("id"):
		return
	_altar_reply = {"id": id}
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if request.get("visit") != sector_version or _respawn_timer >= 0.0 or not _altar_can_use(guest) \
			or guest.data == null or guest.data.hero_id != BranchAltar.HERO:
		return
	var current: Dictionary = net.guest_progress.get(BranchAltar.HERO, {})
	if current.is_empty():
		return
	var next := BranchAltar.next_path(current["path"], summary.get("paths", []))
	if next == &"" or request.get("path") != next:
		return
	var updated := current.duplicate()
	updated["path"] = next
	net.guest_progress[BranchAltar.HERO] = updated
	_progress_dirty = true
	_sync_progress()
	_altar_reply["path"] = next


func _apply_altar_reply(raw: Variant) -> void:
	if _altar_request == 0 or not raw is Dictionary or raw.get("id") != _altar_request:
		return
	_altar_request = 0
	var path := StringName(str(raw.get("path", "")))
	if profile != null and path != &"" and ProgressBook.choose_path(profile.progress, BranchAltar.HERO, path):
		_progress_dirty = true
		_save_altar_path(path)


## Invite d'examen commune aux deux pistes (ambre d'abord, puis piquet) : même appui court, même paquet réseau.
func amber_invite(h: Hero) -> String:
	if _amber_in_reach(h) or _mist_in_reach(h):
		return GuideTexts.shown("mystere.examiner")
	return ""


func _amber_in_reach(h: Hero) -> bool:
	return amber_marker != null and amber_marker.examinable and amber_marker.in_reach(h)


func _mist_in_reach(h: Hero) -> bool:
	return mist_marker != null and mist_marker.examinable and mist_marker.in_reach(h)


func request_amber_exam(h: Hero) -> void:
	if amber_invite(h) == "":
		return
	if _is_remote_view():
		net.request_amber_exam(_client_sector_version)
	else:
		examine_amber(h)


## Seul l'hôte change le monde. Un tap retardé doit encore viser la visite et le décor à portée.
func examine_amber(h: Hero) -> bool:
	if _is_remote_view() or _respawn_timer >= 0.0 or amber_invite(h) == "" \
			or not npc_talk.can_start(h) or h.dialogue_lock or h.intent.talking or (h == local_hero() and npc_talk._blocked()):
		return false
	if not _amber_in_reach(h):
		return _examine_mist()
	if not world.examine_amber(encounter):
		return false
	var site: int = amber_marker.site
	amber_marker.examinable = false
	var key: String = {WorldState.AMBER_PIPE: "conduite", WorldState.AMBER_RUBBING: "releve",
		WorldState.AMBER_STONE: "niche"}[site]
	hud.banner = GuideTexts.text("mystere." + key)
	if site == WorldState.AMBER_STONE:
		amber_marker.opened = true
	_save_amber_progress()
	return true


## Enrichir la reprise de la route et le point du Refuge sans recompter le départ.
func _save_amber_progress() -> void:
	if save_dir == "":
		return
	var progress := world.amber_progress
	if encounter != SectorDefs.START:
		_patch_recovery(func(s: Dictionary) -> void: s["world"]["amber_progress"] = progress)
	var path := SaveStore.world_path(save_dir)
	var saved := SaveStore.read(path, "monde")
	if saved.get("world") is Dictionary:
		saved["world"]["amber_progress"] = progress
		if SaveStore.write(path, "monde", saved):
			if encounter == SectorDefs.START:
				_save_profile()
			return
	_note_save_problem("RELEVÉ D’AMBRE : SAUVEGARDE DU MONDE ÉCHOUÉE")


# --- Brume des filets et piste du filet d'avant (CYCLES_RAPPORT.md) ---------------------

## La brume tient-elle le secteur courant ? Hôte/solo : seulement pendant une expédition ; invité : plan reçu.
func misty_here() -> bool:
	if not _is_remote_view() and (conflict == null or conflict.detached or not SectorDefs.is_run_sector(encounter)):
		return false
	return MistDefs.in_run(run, encounter)


## P04 · G07 : région de la météo de décor pour ce secteur ("" = aucune).
func climate_region(id: StringName) -> StringName:
	if id == SectorDefs.START:
		return &"refuge"
	if id == BiomeLayout.FINAL_ROOM:
		return &"boss_final"
	return StringName(run.get("biome", ""))


## P04 · G07, lot 1 : le héros de CE joueur, sur place, appuie sur l'action -> repère observé dans
## SON carnet (hôte et invité, chacun sur sa machine, chacun dans son profil ; rien sur le réseau).
## La première fois près d'un repère inconnu, et sans ennemi proche, une invite montre la touche (une fois par profil).
func _step_landmarks() -> void:
	# Le message local est aussi utilisé hors G07 pour le crédit confirmé.
	if _landmark_notice_left > 0.0:
		_landmark_notice_left -= get_physics_process_delta_time()
		if _landmark_notice_left <= 0.0:
			hud.local_notice = ""
	if not p04_landmarks or profile == null:
		return
	var h := local_hero()
	# Chez l'invité, l'intention du héros n'est pas toujours remplie (prédiction coupée) : on lit sa manette.
	var held: bool = Input.is_action_pressed("interact") if _is_remote_view() or h == null else h.intent.interact_held
	# Relecture GPT de Floz : mort, absence, pause ou chargement -> on suit la touche sans rien noter,
	# pour qu'une touche gardée enfoncée ne compte jamais comme un nouvel appui à la reprise.
	var paused: bool = pause_menu != null and pause_menu.visible
	if h == null or h.is_dead() or h.absent or paused or _client_loading:
		_landmark_was_held = held
		return
	landmark_step(h, landmarks_near(h, climate_region(encounter), sector_def().get("sources", [])), held)


## Cœur du lot 1, séparé pour les tests : un NOUVEL appui sur place -> observé (un maintien commencé ailleurs
## ne compte pas) ; sinon invite une fois par profil. Messages locaux seulement (relecture GPT de Floz, 11/12) :
## la bannière est envoyée à l'autre joueur, le carnet ne doit rien lui montrer.
func landmark_step(h: Hero, near: Array[StringName], held: bool) -> void:
	var pressed: bool = held and not _landmark_was_held
	_landmark_was_held = held
	for poi: StringName in near:
		if Carnet.state(profile.carnet, poi) != Carnet.UNKNOWN:
			continue
		if pressed:
			if Carnet.observe(profile.carnet, poi):
				_landmark_notice("Carnet : %s, observé." % Carnet.title(poi))
				_save_landmark_profile()
		elif not held and _landmark_safe(h) and profile.mark_hint(Carnet.HINT_FIRST_POI):
			_landmark_notice(InputHints.fill(Carnet.HINT_FIRST_POI_TEXT))
			_save_landmark_profile()


## P04 · G07, lot 2 : page « Carnet » de la pause (seulement avec l'essai, et un profil).
func can_view_carnet() -> bool:
	return p04_landmarks and profile != null


func carnet_text() -> String:
	return Carnet.page(profile.carnet if profile != null else {})


func _landmark_notice(text: String) -> void:
	hud.local_notice = text
	_landmark_notice_left = LANDMARK_NOTICE_TIME


## Repères à portée du héros (posés sur la poulie des Crêtes, les vasques de la Forêt).
func landmarks_near(h: Hero, region: StringName, sources: Array) -> Array[StringName]:
	var found: Array[StringName] = []
	for poi: StringName in Carnet.LANDMARKS:
		var spec: Dictionary = Carnet.LANDMARKS[poi]
		if spec["region"] != region:
			continue
		match spec["anchor"]:
			&"poulie":
				if is_instance_valid(poulie) and poulie.post_in_reach(h) >= 0:
					found.append(poi)
			&"source":
				for pos: Variant in sources:
					if pos is Vector2 and h.global_position.distance_to(pos) <= LANDMARK_RADIUS:
						found.append(poi)
						break
	return found


func _landmark_safe(h: Hero) -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e != null and e.is_alive() and e.global_position.distance_to(h.global_position) < LANDMARK_SAFE_RADIUS:
			return false
	return true


## Une écriture locale en pleine expédition ne doit jamais rendre durables les gains
## que la reprise de seuil rejouera. Partir du profil brut conserve aussi les champs inconnus.
func _read_selective_profile() -> Dictionary:
	var persisted := SaveStore.read(profile_path, PlayerProfile.KIND)
	if not persisted.is_empty() and SaveStore.last_error == "":
		return persisted
	if SaveStore.last_error == "absent" and not FileAccess.file_exists(profile_path) \
			and not FileAccess.file_exists(profile_path + ".bak") and not DirAccess.dir_exists_absolute(profile_path) \
			and not DirAccess.dir_exists_absolute(profile_path + ".bak"):
		return PlayerProfile.new().to_dict()
	# Ne pas transformer une relecture de secours ou un diagnostic d'illisibilité en écrasement.
	return {}


## La protection appartient au profil actif. Une projection relue ou un clone
## ne doit jamais pouvoir la contourner.
func _profile_write_blocked() -> bool:
	if profile == null or not profile.archive_blocked:
		return false
	SaveStore.last_error = g09_profile_notice if not g09_profile_notice.is_empty() else (
		profile.read_problem if profile.read_problem.begins_with(SaveStore.PROFILE_BUDGET_ERROR)
		else "copie de sécurité impossible ; fichier de profil d’origine conservé")
	return true


func _save_profile_version(candidate: PlayerProfile) -> bool:
	return not _profile_write_blocked() and candidate.save(profile_path)


func _write_profile_record(persisted: Dictionary, terminal: bool = false, keep_previous: bool = true) -> bool:
	return not _profile_write_blocked() and SaveStore.write(profile_path, PlayerProfile.KIND, persisted, terminal, keep_previous)


func _write_selective_profile(persisted: Dictionary, context: String) -> void:
	if persisted.is_empty():
		save_log.append("échec écriture " + context + " : profil principal indisponible")
	elif not _write_profile_record(persisted, false, false):
		save_log.append("échec écriture " + context + " : " + SaveStore.last_error)


## Le carnet et les invites restent personnels, au-delà d'une interruption d'expédition.
func _save_landmark_profile() -> void:
	if profile == null or profile_path == "":
		return
	var persisted := _read_selective_profile()
	if not persisted.is_empty():
		var carnet := Carnet.sanitize(persisted.get("carnet", {}))
		for poi: StringName in Carnet.LANDMARKS:
			var current := Carnet.state(profile.carnet, poi)
			if Carnet.STATES.find(current) > Carnet.STATES.find(Carnet.state(carnet, poi)):
				carnet[String(poi)] = String(current)
		if not carnet.is_empty():
			persisted["carnet"] = carnet
		var hints: Variant = persisted.get("hints_seen", [])
		var merged: Array = hints.duplicate() if hints is Array else []
		for hint: String in profile.hints_seen:
			if not merged.has(hint):
				merged.append(hint)
		if not merged.is_empty():
			persisted["hints_seen"] = merged
	_write_selective_profile(persisted, "du carnet")


## L'autel ne persiste que la voie choisie, y compris si cette seule voie vient d'être débloquée.
## Le lecteur ordinaire invalide une voie active qui n'est pas dans la liste des voies acquises.
func _save_altar_path(path: StringName) -> void:
	if profile == null or profile_path == "":
		return
	var current := ProgressBook.hero(profile.progress, BranchAltar.HERO)
	if not current.get("paths", []).has(path) or not ProgressDefs.paths_of(BranchAltar.HERO).has(path):
		return
	var persisted := _read_selective_profile()
	if not persisted.is_empty():
		var book: Variant = persisted.get("progress", {})
		var heroes_book: Variant = book.get("heroes", {}) if book is Dictionary else null
		var hero_book: Variant = heroes_book.get(BranchAltar.HERO, {}) if heroes_book is Dictionary else null
		var unlocked: Variant = hero_book.get("paths", []) if hero_book is Dictionary else null
		if not unlocked is Array:
			save_log.append("échec écriture de la voie : progression relue inutilisable")
			return
		var unlocked_paths: Array = unlocked.duplicate()
		if not unlocked_paths.has(path):
			unlocked_paths.append(path)
		hero_book["path"] = path
		hero_book["paths"] = unlocked_paths
		heroes_book[BranchAltar.HERO] = hero_book
		book["heroes"] = heroes_book
		persisted["progress"] = book
	_write_selective_profile(persisted, "de la voie")


## P04 · G07 : pose la météo de décor (jamais avec la brume, qui a déjà son propre voile).
func _sync_climate(id: StringName) -> void:
	if not p04_climate or climate_layer != null or mist_veil != null:
		return
	var d: Dictionary = sector_def()
	var top: float = d.get("top", 360.0 - float(d.get("height", 360.0)))
	var grid: TerrainGrid = d.get("terrain")
	var ox: float = grid.origin.x if grid != null else 0.0
	var rect := Rect2(ox, top, float(d.get("width", 640.0)), float(d.get("bottom", 360.0)) - top)
	var layer := ClimateLayer.new()
	var seed_value: int = SectorBuilder.sector_seed(world.world_seed, int(run.get("expedition", world.expeditions_started)), id)
	if not layer.setup(climate_region(id), seed_value, rect):
		layer.free()
		return
	climate_layer = layer
	level.add_child(layer)


## Pose ou retire le voile (rendu) selon le plan ; l'invité l'appelle à chaque méta de la visite.
func _sync_mist_veil() -> void:
	var want: bool = misty_here()
	if want and mist_veil == null:
		mist_veil = MistVeil.new()
		var d: Dictionary = sector_def()
		var top: float = d.get("top", 360.0 - float(d["height"]))
		var ox: float = 0.0
		var grid: TerrainGrid = d.get("terrain")
		if grid != null:
			ox = grid.origin.x
		mist_veil.area = Rect2(ox, top, float(d["width"]), float(d.get("bottom", 360.0)) - top)
		mist_veil.imprint = imprint
		level.add_child(mist_veil)
	elif not want and mist_veil != null:
		mist_veil.queue_free()
		mist_veil = null


func _spawn_mist_marker(id: StringName, def: Dictionary) -> void:
	if mist_marker != null or def["kind"] == "test":
		return
	var site := MistMystery.site(id)
	if site == 0 or (site == MistMystery.NET and not MistMystery.trial_done(world.mist_progress)):
		return
	var point := MistMarker.placement(id, def)
	if NpcPlacer.valid(point):
		_show_mist_marker({"p": point, "site": site, "ready": MistMystery.examinable(world.mist_progress, id),
			"done": MistMystery.trial_done(world.mist_progress)})


func _show_mist_marker(state: Dictionary) -> void:
	var fresh := mist_marker == null
	if fresh:
		mist_marker = MistMarker.new()
	mist_marker.position = state["p"]
	mist_marker.site = int(state["site"])
	mist_marker.examinable = bool(state.get("ready", false))
	mist_marker.done = bool(state.get("done", false))
	if fresh:
		level.add_child(mist_marker)


## Examen autoritaire d'un piquet (appelé par examine_amber après ses gardes : hôte seul, héros disponible).
func _examine_mist() -> bool:
	if mist_marker == null:
		return false
	var res: Dictionary = MistMystery.examine(world.mist_progress, encounter, misty_here())
	if String(res["key"]) == "":
		return false
	hud.banner = GuideTexts.text("filet." + String(res["key"]))
	if not bool(res["changed"]):
		return true
	world.mist_progress = int(res["progress"])
	mist_marker.examinable = MistMystery.examinable(world.mist_progress, encounter)
	mist_marker.done = MistMystery.trial_done(world.mist_progress)
	_save_mist_progress()
	return true


## Même chemin que le relevé d'ambre : reprise de la route et sauvegarde du monde, sans recompter le départ.
func _save_mist_progress() -> void:
	if save_dir == "":
		return
	var progress := world.mist_progress
	if encounter != SectorDefs.START:
		_patch_recovery(func(s: Dictionary) -> void: s["world"]["mist_progress"] = progress)
	var path := SaveStore.world_path(save_dir)
	var saved := SaveStore.read(path, "monde")
	if saved.get("world") is Dictionary:
		saved["world"]["mist_progress"] = progress
		if SaveStore.write(path, "monde", saved):
			return
	_note_save_problem("FILET : SAUVEGARDE DU MONDE ÉCHOUÉE")


## PNJ du secteur (PNJ.md) : Vernelle, Cabre (et Tracelin avant le surnaturel) au refuge, Nève à l'entrée de la route A,
## Lisandre à l'entrée de la route B ; Tracelin, une fois le surnaturel vu, à l'entrée de la route qui porte une
## manifestation. Pieds sur un sol réel (NpcPlacer), répliques de la visite choisies ici (hôte/solo) d'après le monde.
func _spawn_npcs(id: StringName, def: Dictionary) -> void:
	if def["kind"] == "test":
		return
	if id == SectorDefs.START and def.get("bourg", false) == true:
		var ctx0: Dictionary = NpcLines.context(world, {"coop": heroes.size() >= 2, "cause": _last_conflict_cause})
		var bourg_npcs: Dictionary = RefugeBourg.spawn_npcs(actors, int(ctx0["echecs"]))
		if bourg_npcs.has(&"vernelle") and biome_run and _g08_refuge_welcome_enabled():
			_g08_welcome = bourg_npcs[&"vernelle"]
		return
	var places: Dictionary = NpcPlacer.placements(id, def, _tracelin_route())
	if places.is_empty():
		return
	var ctx: Dictionary = NpcLines.context(world, {"coop": heroes.size() >= 2, "cause": _last_conflict_cause})
	var look_x: float = (def["entries"] as Dictionary).values()[0].x
	for npc: StringName in places:
		if biome_run and npc != &"vernelle":
			continue
		var feet: Vector2 = places[npc]
		var main: String = "vernelle.retenue.accueil" if biome_run else NpcLines.pick_main(npc, ctx)
		var reps: Array[String] = []
		if biome_run:
			reps.append(main)
		else:
			reps = NpcLines.pick_repeats(npc, ctx, main,
				hash([world.world_seed, int(run.get("expedition", world.expeditions_started)), String(npc)]))
		var a := NpcActor.new()
		a.setup(npc, feet, 1 if look_x > feet.x else -1, main, reps, int(ctx["echecs"]))
		if NpcDefs.DEFS[npc].has("wander"):
			var span: Vector2 = NpcPlacer.walk_span(def, feet, float(NpcDefs.DEFS[npc]["wander"]), places.values())
			a.wander_min = span.x
			a.wander_max = span.y
		actors.add_child(a)
		if npc == &"vernelle" and id == SectorDefs.START and biome_run and _g08_refuge_welcome_enabled():
			_g08_welcome = a


## Commutateur natif de recette : ni navigateur, ni vue invitée, ni essai Organica.
func _g08_refuge_welcome_enabled() -> bool:
	return not _is_remote_view() and not OS.has_feature("web") \
		and not bool(net_config.get("organica_trial", false)) \
		and not bool(net_config.get("organica_split_trial", false)) \
		and not bool(net_config.get("organica_mirror_trial", false)) \
		and (OS.get_cmdline_user_args().has("--p04-g08-accueil") or bool(net_config.get("p04_g08_accueil", false)))


## Un geste non verbal au poste d'accueil natif, une fois par visite et seulement à l'approche.
## L'animation de Vernelle est déjà transmise par l'instantané du PNJ ; aucun état de réseau/sauvegarde neuf.
func _step_g08_welcome() -> void:
	if not is_instance_valid(_g08_welcome) or _g08_welcome.get_parent() != actors:
		_g08_welcome = null
		return
	for h: Hero in present_heroes():
		if not h.is_dead() and not h.dialogue_lock \
				and h.global_position.distance_squared_to(_g08_welcome.global_position) <= G08_WELCOME_RADIUS * G08_WELCOME_RADIUS \
				and _g08_welcome.play_refuge_welcome(h.global_position.x):
			_g08_welcome = null
			return


## Où se tient Tracelin (&"" = refuge) : au refuge tant que le surnaturel n'a pas été vu ; ensuite à l'entrée de la
## route qui porte une manifestation pour l'expédition (les deux à l'introduction : choix par la parité de l'expédition).
func _tracelin_route() -> StringName:
	if not world.supernatural_intro_seen:
		return &""
	var plan: Dictionary = run.get("phenomena", {})
	var has_a: bool = plan.has(&"a1") or plan.has("a1")
	var has_b: bool = plan.has(&"b1") or plan.has("b1")
	if has_a and has_b:
		return &"a1" if int(run.get("expedition", 0)) % 2 == 0 else &"b1"
	if has_a:
		return &"a1"
	if has_b:
		return &"b1"
	return &""


## Phénomène surnaturel prévu pour ce secteur par le plan de l'expédition (jamais à la première
## expédition, jamais hors expédition). L'introduction attend l'équipe dans la zone ; un cycle
## ordinaire suit ses propres durées.
func _spawn_phenomenon(id: StringName) -> void:
	# J8 : sur un secteur généré, les tracés J7 (rectangles du secteur écrit à la main) ne valent
	# plus ; on utilise les tracés calculés et validés avec la génération (voir PhenomenonPlanner).
	if not _current_def.is_empty() and not (_current_def.get("phenomena", {}) as Dictionary).is_empty():
		_spawn_generated_phenomenon(id)
		return
	if not _current_def.is_empty():
		return
	var plan: Dictionary = run.get("phenomena", {})
	if not plan.has(id) or conflict == null or conflict.detached or not SectorDefs.is_run_sector(id):
		return
	var layout_id: StringName = plan[id]
	if not PhenomenaDefs.has_layout(layout_id):
		return  # donnée invalide : jamais de plantage (invariant 7)
	var is_intro: bool = bool(run.get("supernatural_intro", false)) and PhenomenaDefs.intro_plan().get(id, &"") == layout_id \
		and not world.supernatural_intro_seen
	var imp := Imprint.new()
	imp.setup(layout_id, is_intro, hash([world.world_seed, int(run.get("expedition", 0)), String(id), sector_version]))
	# Déjà observée dans cette expédition (reprise après panne) : jamais comptée ni annoncée deux fois.
	imp.already_witnessed = (run.get("phenomena_seen", []) as Array).has(String(id))
	actors.add_child(imp)
	imp.first_surfacing.connect(_on_first_surfacing)
	imprint = imp
	# Trace : une récompense individuelle accessible seulement pendant un affleurement.
	var trace: Variant = imp.layout.get("trace")
	if trace != null:
		loot_rng.seed = hash([world.expeditions_started, String(id), sector_version, "trace"])
		_spawn_rewards(trace, false)


## J8 : même logique que _spawn_phenomenon (introduction, cycles, trace), avec le tracé calculé
## pour la géométrie générée (« intro » pour l'introduction, « alt » pour un cycle ordinaire).
func _spawn_generated_phenomenon(id: StringName) -> void:
	var plan: Dictionary = run.get("phenomena", {})
	if not plan.has(id) or conflict == null or conflict.detached or not SectorDefs.is_run_sector(id):
		return
	var layout_id: StringName = plan[id]
	var lays: Dictionary = _current_def["phenomena"]
	var kind: String = "intro" if String(layout_id).ends_with("_intro") else "alt"
	if not lays.has(kind):
		kind = lays.keys()[0]
	var is_intro: bool = bool(run.get("supernatural_intro", false)) and PhenomenaDefs.intro_plan().get(id, &"") == layout_id \
		and not world.supernatural_intro_seen
	var imp := Imprint.new()
	imp.setup_custom(layout_id, lays[kind], is_intro, hash([world.world_seed, int(run.get("expedition", 0)), String(id), sector_version]))
	imp.already_witnessed = (run.get("phenomena_seen", []) as Array).has(String(id))
	actors.add_child(imp)
	imp.first_surfacing.connect(_on_first_surfacing)
	imprint = imp
	var trace: Variant = imp.layout.get("trace")
	if trace != null:
		loot_rng.seed = hash([world.expeditions_started, String(id), sector_version, "trace"])
		_spawn_rewards(trace, false)


## Si l'équipe a dépassé la zone de sa route, l'empreinte affleure à son arrivée au carrefour.
## Ce tracé visuel préserve les gradins et les appuis de la bataille.
func _spawn_intro_at_convergence(entry: String, feet: Vector2) -> void:
	if conflict == null or conflict.detached or world.supernatural_intro_seen \
			or not bool(run.get("supernatural_intro", false)):
		return
	var route: StringName = &"a1" if entry == "from_a" else &"b1"
	var plan: Dictionary = run.get("phenomena", {})
	var layout_id: StringName = PhenomenaDefs.intro_plan()[route]
	if plan.get(route, &"") != layout_id:
		return
	var toward_center: float = 1.0 if entry == "from_a" else -1.0
	var center := feet + Vector2(54.0 * toward_center, -42.0)
	var layout := {
		"zone": Rect2(center - Vector2(64, 56), Vector2(128, 112)),
		"ghosts": [Rect2(center - Vector2(42, 3), Vector2(84, 6)),
			Rect2(center + Vector2(-24, -32), Vector2(48, 6))],
		"fading": [], "visual_only": true,
	}
	var imp := Imprint.new()
	imp.setup_custom(layout_id, layout, true, hash([world.world_seed, run["expedition"], entry]))
	actors.add_child(imp)
	imp.first_surfacing.connect(_on_first_surfacing)
	imprint = imp


func _on_first_surfacing(imp: Imprint) -> void:
	world.record_phenomenon_witnessed(encounter, imp.layout_id, imp.intro)
	var seen: Array = run.get("phenomena_seen", [])
	seen.append(String(encounter))
	run["phenomena_seen"] = seen
	if imp.intro:
		run["supernatural_intro_seen"] = true
		hud.banner = INTRO_TEXT if not imp.layout.get("visual_only", false) \
			else "Des contours pâles se densifient… une autre forme du lieu apparaît."
	# Revue J6 : ce CONSTAT (pas un objet ni un succès) est reporté dans le point de reprise, pour
	# qu'une panne puis un abandon ne fasse jamais rejouer l'introduction.
	var flags: Dictionary = {"supernatural_intro_seen": world.supernatural_intro_seen, "supernatural_intro_pending": world.supernatural_intro_pending,
		"phenomena_witnessed": world.phenomena_witnessed, "witness_log": world.witness_log.duplicate(true)}
	_spawn_amber(encounter, sector_def())
	var seen_now: Array = (run["phenomena_seen"] as Array).duplicate()
	_patch_recovery(func(s: Dictionary) -> void:
		for k: String in flags:
			s["world"][k] = flags[k]
		s["run"]["phenomena_seen"] = seen_now
		if imp.intro:
			s["run"]["supernatural_intro_seen"] = true)


## Plateformes praticables maintenant (bots de test, outils) : le phénomène en tient compte.
func effective_def() -> Dictionary:
	var d: Dictionary = sector_def()
	if imprint != null and is_instance_valid(imprint):
		return imprint.effective_def(d)
	return d


## Suivi de l'expédition : départ du refuge = nouvelle expédition.
func _track_run(id: StringName, def: Dictionary) -> bool:
	if def["kind"] == "test":
		return true
	if id == SectorDefs.START:
		_end_expedition()
		# Sauvegarde NORMALE : le monde entre deux expéditions (avant la préparation de la suivante,
		# qui est déterministe : relancer le jeu au refuge redonne exactement la même expédition).
		var rewards_saved: bool = _coop_threshold_rewards.is_empty() \
			or net.queue_coop_profile_rewards(_coop_threshold_rewards)
		if rewards_saved:
			_coop_threshold_rewards.clear()
		var rewards_recoverable := rewards_saved or _patch_coop_threshold_rewards()
		var both_saved: bool = rewards_recoverable and _save_world()
		if _cb16_exit_closing:
			_cb16_exit_close_save_ok = both_saved and rewards_saved
		if save_dir != "" and both_saved and rewards_saved:
			_clear_closed_recovery(run, world.world_seed)
		_coop_reward_closure_saved = save_dir != "" and both_saved and not rewards_saved
		if not rewards_saved and save_dir != "":
			_note_save_problem("GAINS COOP EN ATTENTE — point de reprise conservé.")
		if bool(net_config.get("close_room_recovery", false)):
			net_config.erase("close_room_recovery")
			if not both_saved or (not rewards_saved and net_config.get("mode", "solo") != "host"):
				_room_switch_failed.call_deferred(_save_alert if not _save_alert.is_empty() else SaveStore.last_error)
			elif net_config.get("mode", "solo") == "host" and not net.is_host():
				_start_host()
				coop_biomes_active = net.is_host() and _new_coop_biomes
				if _new_coop_biomes:
					biome_mode = coop_biomes_active
		var start: Dictionary = world.begin_expedition()
		# Progression TEMPORAIRE : reliques, technique et maîtrise sont perdues au retour au refuge.
		for slot: int in heroes:
			var hh := hero_for_slot(slot)
			if hh != null:
				hh.loadout.clear()
				hh.mastery.restore(null, false)
				hh.echo_count = 0
				hh.run_upgrades.clear()  # V2.5 : améliorations d'expédition perdues au retour
				hh.stat_relics.clear()  # refonte : reliques à bonus simples perdues aussi
				hh.refresh_stats()
		_run_gold = 0
		conflict = ConflictState.new()
		conflict.setup(start["conflict"])
		# Brume des filets : cycle tardif tiré de la graine du monde (MistDefs), avant le choix de la route.
		var mist_plan: Array = []
		if mist_cycles_enabled:
			mist_plan.assign(MistDefs.plan(world.world_seed, int(start["expedition"]), world.tier_boss_defeats,
				MistMystery.awaiting_trial(world.mist_progress)))
		# supernatural_intro : jamais vrai à la première expédition ; vrai à celle qui suit la
		# première victoire de palier (et aux suivantes tant qu'elle n'a pas réellement eu lieu).
		# phenomena : manifestations prévues par secteur (introduction sur les deux routes, puis cycles).
		run = {"route": "", "path": [String(id)], "trouvailles": {}, "expedition": start["expedition"],
			"supernatural_intro": start["supernatural_intro"], "boss_faction": "",
			"phenomena": start["phenomena"], "phenomena_seen": [], "techniques_before": world.techniques_unlocked.size(),
			"map_mode": "j8" if generated_routes else "j7", "brume": mist_plan,
			SaveStore.DEFEAT_RUN_ID: SaveStore.new_defeat_run_id()}
		if coop_biomes_active and net.is_host():
			_coop_reward_expedition()
		if biome_mode:
			# Nouveau déroulé : pas d'épisode de conflit, pas de brume des filets ni de manifestation.
			conflict = null
			biome_run = true
			run["biome"] = String(BIOME_START)
			# Les reprises restaurent leurs champs, sans appliquer les ouvertures du Refuge.
			if _solo_biome_rooms():
				run["public_cretes"] = true
				run["public_foret"] = true
				run[WorldGraph.FINAL_ACCESS] = true
				if net_config.get("organica_trial", false) == true:
					run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
			elif coop_biomes_active:
				run[WorldGraph.FINAL_ACCESS] = true
				if organica_rooms:
					run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
			run["brume"] = []
			run["phenomena"] = {}
			run["supernatural_intro"] = false
			run["boss_id"] = String(WorldGraph.biome(BIOME_START)["boss_id"])
			run["corruption"] = 0  # décision du joueur (04/12) : la corruption repart de zéro à chaque expédition
		return both_saved and rewards_saved
	run["path"].append(String(id))
	if def["route"] != "":
		run["route"] = def["route"]
	return true


## Une expédition est-elle vraiment en cours (hôte ou solo) ? Ancien déroulé : un épisode de conflit attaché
## au monde. Nouveau déroulé (V4) : `biome_run`. Un épisode « détaché » (secteur chargé à part) ne compte pas.
func expedition_live() -> bool:
	return biome_run or (conflict != null and not conflict.detached)


## Fin de l'expédition précédente (retour au refuge, quelle qu'en soit l'issue) : un épisode jamais
## atteint se déroule hors présence ; puis consommation / regain des communautés (ancien déroulé seulement).
func _end_expedition() -> void:
	if conflict == null and not biome_run:
		return
	if conflict != null and not conflict.resolved:
		ConflictDirector.resolve_unwitnessed(conflict)
		_on_conflict_resolved(conflict)
	if expedition_live():
		if conflict != null:
			conflict.settle_knowledge(world)
			_last_conflict_cause = conflict.alignment_cause
		if not biome_run:
			world.end_expedition()  # eau et forces des communautés : ancien déroulé seulement
		if profile != null:
			profile.count_expedition(PlayerProfile.expedition_key(world.world_seed, int(run.get("expedition", world.expeditions_started))))
		var reason: String = _arrival_reason if _arrival_reason != "" else "retour"
		var walked: String = String(run.get("route", ""))  # V2.6 : corruption de la région traversée
		if not biome_run:  # refonte : aucune modification durable des biomes (décision du joueur du 04/12)
			world.shift_corruption(walked, WorldState.CORRUPTION_STEP_VISIT + (WorldState.CORRUPTION_STEP_FAIL if reason == "echec" else 0))
			if String(run.get("chief_defeated", "")) != "":
				world.shift_corruption(walked, WorldState.CORRUPTION_STEP_CHIEF)
		if reason == "echec" and profile != null and _run_gold > 0:
			ProgressBook.lose_run_gold(profile.progress, _run_gold)  # V2.5 : la moitié de l'or de l'expédition
		_run_gold = 0
		var members_text := _close_clan_expedition(reason)
		var tech_before: int = int(run.get("techniques_before", world.techniques_unlocked.size()))
		var closure := {"route": run.get("route", ""), "boss_faction": run.get("boss_faction", ""),
			"chief_defeated": run.get("chief_defeated", ""), "phenomena_seen": run.get("phenomena_seen", []).duplicate(),
			"alignment": conflict.alignment if conflict != null else &"", "volontaire": _voluntary_quit}
		if run.has(SaveStore.DEFEAT_RUN_ID):
			closure[SaveStore.DEFEAT_RUN_ID] = run[SaveStore.DEFEAT_RUN_ID]
		if run.has("profile_rewards"):
			closure["profile_rewards"] = run["profile_rewards"]
		var new_retenue_note: bool = false
		if WorldGraph.extended_enabled(run) and _final_confirmed(run):
			_record_extended_retenue_note()
		if reason == WorldState.HAUTCREUX_TRAVERSE:
			closure["completed_biomes"] = run.get("completed_biomes", [])
			closure["path"] = run.get("path", [])
			new_retenue_note = not profile.retenue_note
			closure["new_retenue_note"] = new_retenue_note
			profile.retenue_note = true
			if new_retenue_note and world.record_discovery("releve_retenue"):
				var discoveries: Array = run.get("new_discoveries", [])
				discoveries.append("releve_retenue")
				run["new_discoveries"] = discoveries
		world.record_expedition_end(reason, closure)
		_arrival_banner = _expedition_report(reason, world.techniques_unlocked.size() > tech_before)
		_arrival_report = ExpeditionReport.build(reason, {"members_text": members_text, "voluntary": _voluntary_quit, "new_technique": world.techniques_unlocked.size() > tech_before,
			"new_discoveries": (run.get("new_discoveries", []) as Array).size(), "discoveries": world.discoveries.size(),
			"techniques": world.techniques_unlocked.size(), "alignment": String(conflict.alignment) if conflict != null else "", "chief_defeated": String(run.get("chief_defeated", "")),
			"water_puits": world.water(WorldState.PUITS), "water_cretes": world.water(WorldState.CRETES), "biomes": biome_run,
			"completed_biomes": run.get("completed_biomes", []), "new_retenue_note": new_retenue_note,
			"public_final": WorldGraph.final_enabled(run)})
		_clan_report = {"id": PlayerProfile.expedition_key(world.world_seed, world.expeditions_started),
			"report": _arrival_report}
		session_note("fin d'expédition n°%d : %s — %s" % [world.expeditions_started, reason, _arrival_banner])
	_arrival_reason = ""
	conflict = null
	biome_run = false


## Bilan affiché au refuge. Trois notions jamais confondues [V] : « palier franchi », « fin du
## contenu disponible » (retour provisoire) et « expédition complète réussie » (jamais en V1).
func _expedition_report(reason: String, new_technique: bool) -> String:
	match reason:
		WorldState.HAUTCREUX_TRAVERSE:
			return "Hautcreux traversé"
		"fin_contenu":
			if biome_run:
				if WorldGraph.final_enabled(run):
					return "Retour au Refuge — expédition partielle. Trois boss de biome ouvrent la Retenue."
				return "FIN DU CONTENU DISPONIBLE — retour au Refuge. Le boss final est à venir."
			# Revue UX J7 : annoncer clairement la fin de la démo (sans fausse victoire finale).
			var text: String = "FIN DE LA DÉMO — Palier 1 franchi · fin du contenu disponible (expédition non achevée)"
			if new_technique:
				text += " · +1 technique"
			return text + "\nMerci ! Vous pouvez repartir (le monde a changé) ou remplir la fiche de test."
		"echec":
			return "Expédition échouée — retour au refuge\nConservés : monde, découvertes, techniques débloquées · Perdus : reliques, technique équipée"
		"abandon":
			return "Expédition abandonnée (fermeture volontaire) — comptée comme un échec" if _voluntary_quit else "Expédition interrompue par une panne, abandonnée — comptée comme un échec"
	return ""


## Carrefour : la bataille est déjà en cours à l'arrivée de l'équipe (aucun choix proposé).
func _start_conflict_episode() -> void:
	if conflict == null:
		# Secteur chargé directement (tests, outil) : épisode hors expédition.
		conflict = ConflictState.new()
		conflict.setup(world.plan_conflict())
		conflict.detached = true  # jamais persisté dans le monde
	if conflict.resolved:
		return
	conflict_director = ConflictDirector.new()
	actors.add_child(conflict_director)
	conflict_director.resolved.connect(_on_conflict_resolved)
	conflict_director.engaged.connect(_on_conflict_engaged)
	conflict_director.start(conflict, actors, sector_def().get("conflict_layout", {}))


## Bascule « indécis → camp » rendue observable : le camp adverse se retourne contre l'équipe.
func _on_conflict_engaged(state: ConflictState) -> void:
	run["boss_faction"] = String(state.boss_faction())
	hud.banner = "Les %s vous prennent pour cible" % WorldState.faction_name(WorldState.opposing(state.alignment))
	session_note("camp choisi par le premier coup : soutien des %s (chef adverse : %s)" % [WorldState.faction_name(state.alignment), WorldState.chief_label(state.boss_faction())])


## Issue de l'épisode (sur place ou hors présence) : conséquences persistantes appliquées une fois.
func _on_conflict_resolved(state: ConflictState) -> void:
	if not state.detached:
		world.apply_conflict(state.result())
		state.applied_knowledge = state.knowledge.duplicate(true)
	run["boss_faction"] = String(state.boss_faction())
	if state.resolved_where == "battle" and encounter == SectorDefs.CONVERGENCE:
		if state.winner == state.attacker:
			hud.banner = "Les %s emportent l'eau des %s" % [WorldState.faction_name(state.attacker), WorldState.faction_name(state.defender)]
		else:
			hud.banner = "Les %s repoussent le pillage" % WorldState.faction_name(state.defender)


## Refonte V4 : sorties réorientées dans le nouveau déroulé (copie modifiée, l'ancienne définition reste intacte).
## Les portes du Refuge suivent la disponibilité du mode courant.
## Le déroulé sans salles conserve le trajet des Puits via a1 et le repaire.
func _biome_gate(id: StringName, g: Dictionary) -> Dictionary:
	var to_refuge_soon: bool = id == SectorDefs.START and biome_mode
	if not to_refuge_soon and not (biome_run and id != SectorDefs.START):
		return g
	var out: Dictionary = g.duplicate(true)
	var gid := StringName(String(g["id"]))
	if id == SectorDefs.START and gid in BIOME_EXITS:
		# Le graphe du monde décide : biome jouable = sortie ouverte ; sinon fermée et annoncée « à venir ».
		var biome: StringName = WorldGraph.starts()[BIOME_EXITS.find(gid)]
		var title: String = WorldGraph.biome(biome)["title"]
		# Les portes sont posées avant que _track_run initialise la nouvelle expédition.
		var opens_rooms: bool = _solo_biome_rooms() or coop_biomes_active
		var room_start := _biome_start_room(biome) if opens_rooms else &""
		if refuge_bourg_active and gid != &"exit_a" and opens_rooms and cloisons_route_on():
			# Refuge bourg (décision du 17/12) : au départ, la seule sortie est le puits ; Crêtes et Forêt restent
			# fermées (on rejoint la Forêt par la corde des Puits, les Crêtes depuis la Forêt).
			out["label"] = "%s · fermé" % title
			out["closed_label"] = out["label"]
			out["requires_clear"] = true
		elif WorldGraph.destination_available(biome, opens_rooms and experimental_biomes, opens_rooms, opens_rooms):
			out["label"] = "%s%s" % [title, " ↑" if gid == &"exit_a" else ""]
			out["requires_clear"] = false
			if room_start != &"":
				out["to"] = room_start
				out["entry"] = _biome_arrival_entry(room_start)
		else:
			out["label"] = "%s (à venir)" % title
			out["closed_label"] = out["label"]
			out["requires_clear"] = true  # fermée : contenu pas encore jouable
		out["biome"] = biome
	elif id == BiomeLayout.FINAL_ROOM and gid == BiomeLayout.FINAL_EXIT and WorldGraph.extended_enabled(run):
		out["to"] = WorldGraph.retenue_exit(run)
		out["entry"] = "arrival"
		out["label"] = "→ Organica"
	elif id == &"a1" and gid == &"a1_exit":
		out["to"] = SectorDefs.LAIR
		out["entry"] = "from_carrefour"
		out["label"] = "→ Antre du boss"
	elif id == SectorDefs.LAIR and gid == &"lair_return":
		out["label"] = "Refuge (fin du contenu disponible)"
	return out


## L'occupant du repaire est choisi par l'allégeance au carrefour.
func _lair_title(base: String) -> String:
	if biome_run:
		return "Antre — boss des %s" % WorldGraph.biome(StringName(String(run.get("biome", BIOME_START))))["title"].trim_prefix("Les ")
	var bf: String = String(run.get("boss_faction", ""))
	if bf == "":
		return base
	return "Repaire — %s" % WorldState.chief_label(StringName(bf))


func _spawn_tier_boss(def: Dictionary) -> void:
	var geolier_test: bool = encounter == SectorDefs.GEOLIER_TEST
	var bf := StringName(String(def.get("chief", run.get("boss_faction", ""))))
	if bf == &"" or (biome_run and not def.has("chief")):
		bf = WorldState.PUITS
	var b: TierBoss
	if geolier_test or encounter == BiomeLayout.BOSS or (encounter == SectorDefs.LAIR and bf == WorldState.PUITS):
		var geolier := Geolier.new()
		geolier.room_width = def["width"]
		geolier.ceiling_y = def.get("top", 360.0 - float(def["height"]))
		var spawn: Vector2 = def["boss"]
		geolier.floor_y = spawn.y
		if not geolier_test:
			geolier.faction = WorldState.PUITS
			geolier.show_banner = not biome_run
		b = geolier
	elif encounter == BiomeLayout.FORET_BOSS:
		var esprit := BossEsprit.new()
		esprit.room_width = def["width"]
		esprit.ceiling_y = def.get("top", 0.0)
		b = esprit
	elif encounter == BiomeLayout.FINAL_ROOM:
		b = BossVeilleur.new()
	else:
		b = BossPuits.new() if bf == WorldState.PUITS else BossCretes.new()
	b.rng_seed = boss_seed
	b.position = def["boss"]
	if biome_run and not geolier_test:
		if encounter == BiomeLayout.CRETES_BOSS and is_instance_valid(b) and b is BossCretes:
			b.title_override = "Le Souverain"
			(b as BossCretes).enable_souverain()
		b.show_banner = false
	actors.add_child(b)
	b.setup_team(present_heroes().size())
	_bind_enemy_defeat(b)
	tier_boss = b
	_remaining += 1
	if biome_run or geolier_test:
		return  # pas de décor de communauté dans les salles des biomes ni dans l'essai
	var decor := LairDecor.new()
	decor.setup(bf, world.water(bf), def["width"])
	actors.add_child(decor)


## Trouvaille (J7) : une vraie récompense de découverte, par les systèmes existants.
## - Pour CELUI qui la ramasse : une offre individuelle (relique ou technique débloquée) apparaît sur
##   place, à prendre par choix explicite (règles du butin J5-b, sans correction de malchance).
## - Pour le monde : la première découverte de ce lieu est mémorisée (« découverte importante »,
##   conservée même après un échec). Aucune puissance permanente.
func _on_trouvaille(slot: int, pos: Vector2) -> void:
	var t: Dictionary = run["trouvailles"]
	t[slot] = int(t.get(slot, 0)) + 1
	Sfx.play(&"pickup")
	var first: bool = false
	var place: String = "%s:%d,%d" % [encounter, int(pos.x), int(pos.y)]
	var new_places: Array = run.get("new_discoveries", [])
	if not _is_remote_view() and SectorDefs.is_run_sector(encounter) and expedition_live():
		first = world.record_discovery(place)
		if first:
			new_places.append(place)
			run["new_discoveries"] = new_places
			# Découverte = constat durable : reportée dans le point de reprise (une panne puis un
			# abandon ne doit pas l'effacer, revue J7).
			var discs: Array = world.discoveries.duplicate()
			_patch_recovery(func(s: Dictionary) -> void:
				s["world"]["discoveries"] = discs
				s["run"]["new_discoveries"] = new_places.duplicate())
	var h := hero_for_slot(slot)
	if h == null or _is_remote_view():
		return
	# Récompense à chaque expédition (souhait du joueur : une vraie utilité). Le volume total du butin
	# est un point ouvert à arbitrer (revue J7 : emplacements rarement pleins avant le chef).
	loot_rng.seed = hash([world.expeditions_started, String(encounter), sector_version, "trouvaille", slot])
	var offer: Dictionary = roll_offer(h)
	if not offer.is_empty():
		_add_reward(slot, offer, pos + Vector2(14.0 * (slot - 1), 0))
	var what: String = "une récompense se révèle" if not offer.is_empty() else "rien de plus à prendre"
	hud.banner = "J%d : trouvaille — %s%s" % [slot, what, " (nouvelle découverte)" if first else ""]
	session_note("trouvaille J%d en %s%s" % [slot, encounter, " (nouvelle découverte)" if first else ""])


## Soin rare utilisé (une fois par héros et par source).
func _on_heal_used(slot: int, healed: int) -> void:
	hud.banner = "J%d : source — +%d PV (une seule fois)" % [slot, healed]
	session_note("soin J%d : +%d PV en %s" % [slot, healed, encounter])


## Replace toute l'équipe à un point d'entrée, avec l'état courant lors d'un passage intérieur en coop V4.
## Les héros absents (invité déconnecté) suivent aussi : à leur retour, ils sont dans le bon secteur.
func _place_team(at: Vector2, keep_expedition: bool = false) -> void:
	_respawn_timer = -1.0
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h != null:
			h.show_member_tag = encounter == SectorDefs.START
			if keep_expedition:
				# Les héros ne se bloquent pas entre eux. Le seuil vérifié convient aux deux.
				h.enter_biome_room(at)
			else:
				h.revive(at + GUEST_SPAWN_OFFSET * (slot - 1))


## Passage d'un secteur à l'autre : l'équipe garde ses PV (pas de soin en changeant de branche).
func _take_gate(gate: SectorGate, voluntary_solo_exit: bool = false, holder_slot: int = 0) -> void:
	if _is_organica_web_trial() and encounter == SectorDefs.START:
		gate_hint = "Pour relancer l’essai, reviens au menu et choisis « Essayer Organica »."
		gate.hold = 0.0
		return
	if _organica_mirror_reunion_pending or not is_instance_valid(gate) or net == null:
		return
	if gate.data.has("block_room"):
		var holder := hero_for_slot(holder_slot)
		if not is_instance_valid(holder) or not _block_gate_holder_room_valid(gate, holder) \
				or gate.hold < 1.0 or not gate.contains(holder) or holder.is_dead() or holder.absent:
			gate.hold = 0.0
			return
		if coop_biomes_active and not _coop_team_ready():
			gate_hint = "Le portail attend le partenaire."
			gate.hold = 0.0
			return
	var destination: StringName = gate.data["to"]
	var biome: StringName = gate.data.get("biome", &"")
	if encounter == SectorDefs.START and biome != &"" and not gate.is_open:
		return
	# La sortie d'essai d'une salle d'Organica ramène à la salle d'attente.
	var organica_return: bool = destination == &"sortie" and _organica_room_id(encounter) >= 0
	if organica_return:
		destination = BiomeLayout.ORGANICA_WAITING
	var organica_exit: bool = destination == BiomeLayout.ORGANICA_WAITING and not organica_return
	if organica_exit and (encounter != BiomeLayout.FINAL_ROOM or not WorldGraph.extended_enabled(run)
			or not _final_confirmed(run) or _final_delay >= 0.0 or is_instance_valid(hud.report_panel)
			or gate.hold < 1.0):
		return
	var final_exit: bool = encounter == BiomeLayout.FINAL_ROOM and destination == SectorDefs.START
	if final_exit and (not coop_biomes_active or _final_delay >= 0.0 \
			or is_instance_valid(hud.final_carton) or not _final_confirmed(run)):
		return
	var starts_rooms := encounter == SectorDefs.START and _biome_start_room(biome) == destination and biome != &""
	if starts_rooms or _room_entry != "":
		if not gate.is_open or not gates.has(gate) or not (_solo_biome_rooms() or coop_biomes_active):
			return
	if coop_biomes_active:
		if _coop_gate_in_progress or not gates.has(gate) or not gate.visible or not gate.is_open or gate.hold < 1.0:
			return
		var absent := _coop_c1_guest_absent()
		if absent:
			if not _coop_c1_internal_gate(gate) and not (voluntary_solo_exit and _cb16_exit_gate_ready(gate)):
				gate_hint = COOP_C1_EXIT_HINT
				gate.hold = 0.0
				return
			var host := hero_for_slot(NetSync.HOST_SLOT)
			if not is_instance_valid(host) or host.absent or host.is_dead() or not gate.contains(host):
				return
		elif not _coop_gate_team_at_threshold(gate, holder_slot):
			return
		if not (starts_rooms or _room_entry != ""):
			return
		if _is_organica_block_trial() and _organica_room_id(destination) >= 0 and not net.guest_supports_organica_block():
			hud.banner = "Organica bloc : les deux joueurs doivent activer le même essai."
			return
		# Relecture GPT de Floz (11/12) : un invité d'une version sans Organica ne saurait pas bâtir la salle.
		if (_organica_room_id(destination) >= 0 or destination == BiomeLayout.ORGANICA_WAITING) \
				and not net.guest_supports_organica():
			hud.banner = "Organica nécessite une mise à jour du jeu de l’invité."
			return
		if organica_rooms_on() and not organica_exit \
				and (_organica_room_id(destination) >= 0 or organica_return):
			_prepare_organica_gate(gate, destination, String(gate.data["entry"]), holder_slot)
			return
		if _g04_pinned() and (encounter == BiomeLayout.DESCENTE or destination == BiomeLayout.DESCENTE):
			_prepare_g04_gate(gate, destination, String(gate.data["entry"]))
			return
		_coop_gate_in_progress = true
		for previous_gate: SectorGate in gates:
			previous_gate.hold = 0.0
	if final_exit:
		_return_from_final()
		_coop_gate_in_progress = false
		return
	# Relecture GPT de Bobby (11/12) : la contraction n'est faite qu'une fois le passage accepté
	# (porte ouverte, équipe prête), plus quand une porte fermée refuse le joueur.
	# Relecture GPT de Floz (11/12) : si le chargement refuse l'arrivée, la contraction est annulée.
	var organica_before: Dictionary = {}
	var contraction_receipt: Dictionary = {}
	if organica_rooms_on() and _organica_room_id(destination) >= 0:
		if organica != null and not coop_biomes_active and not _is_organica_block_trial():
			organica_before = organica.to_dict()
		contraction_receipt = _organica_contract(destination, gate.data["entry"])
	var previous_reason: String = _arrival_reason
	if destination == SectorDefs.START:
		# Retour par le dispositif provisoire après le chef : fin du contenu disponible.
		_arrival_reason = "fin_contenu" if String(run.get("chief_defeated", "")) != "" \
			or String(run.get("biome_boss_defeated", "")) != "" else "retour"
	var opens_shortcut := _room_returns() and encounter == BiomeLayout.SHORTCUT_FROM and gate.id() == BiomeLayout.SHORTCUT
	var travelled: bool
	if organica_exit:
		var previous := run.duplicate(true)
		run["biome"] = String(WorldGraph.ORGANICA_ID)
		for key: String in [BiomeRoomState.FIELD, "rooms_visited", "room_rewards"]:
			run.erase(key)
		travelled = _travel_to_sector(destination, gate.data["entry"])
		if not travelled:
			run = previous
	elif starts_rooms and destination == PuitsCloisons.ID:
		travelled = _enter_puits_by_fall(true)
	else:
		travelled = _travel_to_sector(destination, gate.data["entry"], starts_rooms, opens_shortcut)
	if not travelled and not organica_before.is_empty():
		organica = OrganicaState.from_dict(organica_before)
	if not travelled and organica != null and not contraction_receipt.is_empty():
		organica.rollback_duo_contraction(contraction_receipt)
	if coop_biomes_active and not travelled:
		_arrival_reason = previous_reason
	_coop_gate_in_progress = false


## Première salle du parcours réel d'un biome : les Puits démarrent dans la carte « Cloisons ».
func cloisons_route_on() -> bool:
	if cloisons_route != ROUTE_AUTO:
		return cloisons_route == ROUTE_CLOISONS
	return not (historical_puits_default or net_config.has("net_test") or net_config.get("fumee", false) == true \
		or net_config.has("fumee_puits"))


func _biome_start_room(biome: StringName) -> StringName:
	return WorldGraph.route_start(biome, cloisons_route_on())


func _biome_arrival_entry(room: StringName) -> String:
	return PuitsCloisons.ENTRY_CHUTE_NAME if room == PuitsCloisons.ID else "arrival"


## Entrée UNIQUE dans les Puits « Cloisons » : la porte (provisoire) du Refuge l'appelle, le futur trou dans le sol du
## Refuge l'appellera aussi. L'équipe arrive en haut du conduit (vitesse de chute non conservée) et tombe jusqu'à l'eau.
## `from_gate` : la porte a déjà validé le passage (et posé l'accord coop).
func _enter_puits_by_fall(from_gate: bool = false) -> bool:
	if _is_organica_web_trial():
		# Comme les autres sorties du Refuge pendant l'essai : pas de vrai départ par le puits.
		gate_hint = "Pour relancer l’essai, reviens au menu et choisis « Essayer Organica »."
		return false
	if not from_gate:
		if encounter != SectorDefs.START or _is_remote_view() or not biome_mode \
				or not (_solo_biome_rooms() or coop_biomes_active) or not cloisons_route_on():
			return false
		if coop_biomes_active and (_coop_gate_in_progress or not _coop_team_ready()):
			return false
	var own_handshake: bool = not from_gate and coop_biomes_active
	if own_handshake:
		_coop_gate_in_progress = true
		for gate: SectorGate in gates:
			gate.hold = 0.0
	# Continuité de la chute (retour du joueur, 18/12) : chaque héros garde son élan vertical, son sens et son écart
	# dans l'ouverture du puits ; à l'arrivée il continue de tomber dans le gouffre au lieu d'apparaître immobile.
	var fall_motion: Dictionary = {}
	for slot: int in heroes:
		var faller := hero_for_slot(slot)
		if faller != null:
			fall_motion[slot] = [maxf(faller.velocity.y, FALL_ARRIVAL_SPEED), faller.facing,
				clampf(faller.global_position.x - RefugeBourg.WELL_X, -FALL_ARRIVAL_SPREAD, FALL_ARRIVAL_SPREAD)]
	var travelled := _travel_to_sector(PuitsCloisons.ID, PuitsCloisons.ENTRY_CHUTE_NAME, true)
	if travelled:
		for slot: int in fall_motion:
			var landed := hero_for_slot(slot)
			if landed != null and not landed.is_dead():
				var motion: Array = fall_motion[slot]
				landed.global_position.x = PuitsCloisons.ENTRY_CHUTE.x + float(motion[2])
				landed.velocity = Vector2(0.0, float(motion[0]))
				landed.facing = int(motion[1])
		camera.reset_smoothing()
	if own_handshake:
		_coop_gate_in_progress = false
	return travelled


## Vitesse de chute minimale gardée en arrivant dans les Puits-Cloisons, et écart horizontal maximal conservé
## depuis le centre du puits (l'ouverture fait 46 px ; le gouffre d'arrivée est plus large).
const FALL_ARRIVAL_SPEED: float = 140.0
const FALL_ARRIVAL_SPREAD: float = 12.0


const ROPE_WAIT_HINT: String = "La corde attend toute l'équipe."

const EXPEDITION_ROPE_SPLICE_Y := 194.0
const EXPEDITION_ROPE_FOREST := Rect2(110, 292, 12, 34)
const EXPEDITION_SPLICE_PUITS_ANCHOR := Vector2(PuitsCloisons.ROPE_X, EXPEDITION_ROPE_SPLICE_Y + 2.0)
const EXPEDITION_SPLICE_FORET_ANCHOR := Vector2(116.0, ExpeditionCloche.FLOOR_Y)


func _mount_expedition_fissure(anchor: Vector2, preview: bool) -> void:
	var script_path := "res://scripts/visual/expedition_fissure.gd"
	if not ResourceLoader.exists(script_path):
		return
	var fissure := (load(script_path) as GDScript).new() as Node2D
	if preview and not ("puits_preview" in fissure):
		fissure.free() # décor historique en attente de son pendant avant raccord
		return
	if "puits_preview" in fissure:
		fissure.set("puits_preview", preview)
	fissure.name = "LisiereFissure"
	fissure.position = anchor
	level.add_child(fissure)

## Simule l’ouverture de la cheminée sans toucher à la géométrie des Puits ordinaires.
func _expedition_open_shaft_segments(segments: Array) -> Array:
	var result: Array = []
	for row: Array in segments:
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		if (a == Vector2(2250, 188) and b == Vector2(2380, 188)) \
				or (a == Vector2(2380, 188) and b == Vector2(2380, 120)) \
				or (a == Vector2(2380, 120) and b == Vector2(2263, 120)) \
				or (a == Vector2(2263, 48) and b == Vector2(2193, 48)):
			continue
		result.append(row)
	# Jouable : le côté droit du conduit se ferme, la montée et la gueule vers le ciel restent libres.
	result.append([Vector2(2250, 188), Vector2(2263, 120), Vector2(-68, -13).normalized()])
	result.append([Vector2(2193, 0), Vector2(2193, 48), Vector2.RIGHT])
	result.append([Vector2(2263, 48), Vector2(2263, 0), Vector2.LEFT])
	return result


func _expedition_rock_exit() -> bool:
	return _cloche_essai_actif() and not _cloche_jour

## Seuil physique de la corde : toute l'équipe présente, debout dans le seuil, part pour la Forêt (aucune touche).
func _cloisons_threshold_step() -> bool:
	if encounter != PuitsCloisons.ID or _is_remote_view() or _cloisons_refused_visit == sector_version:
		return false
	var team := present_heroes()
	if team.is_empty():
		return false
	var inside: int = 0
	for h: Hero in team:
		# Expédition de la cloche : on change de carte sans lâcher la corde, en haut de la montée.
		var in_exit := h.on_rope and h.intent.aim.y < -0.5 and h.global_position.y <= EXPEDITION_ROPE_SPLICE_Y \
			and absf(h.global_position.x - PuitsCloisons.ROPE_X) < 2.0 \
			if _expedition_rock_exit() else PuitsCloisons.in_foret_threshold(h.global_position)
		if not h.is_dead() and in_exit:
			inside += 1
	if inside == 0:
		if gate_hint == ROPE_WAIT_HINT:
			gate_hint = ""
		return false
	# Règle de coupure (C1) comme aux autres seuils : l'hôte n'attend pas un invité décroché.
	if inside < team.size() or (coop_biomes_active and (_coop_gate_in_progress
			or (not _coop_team_ready() and not _coop_c1_guest_absent()))):
		gate_hint = ROPE_WAIT_HINT  # jamais un seuil muet
		return false
	gate_hint = ""
	var carry_rope := _expedition_rock_exit()
	var me := local_hero()
	var before_pixel := me.get_global_transform_with_canvas().origin if carry_rope and me != null else Vector2.ZERO
	# Chaque grimpeur garde sa place sur la corde (à deux : l'équipe entière, déjà en haut).
	var carried: Array = []
	for h: Hero in team:
		carried.append([h, h.global_position, h.velocity])
	var before_title := hud.encounter_name
	if carry_rope and _enter_foret_by_rope():
		for entry: Array in carried:
			var grimpeur: Hero = entry[0]
			if not is_instance_valid(grimpeur):
				continue
			grimpeur.global_position = (entry[1] as Vector2) - EXPEDITION_SPLICE_PUITS_ANCHOR + EXPEDITION_SPLICE_FORET_ANCHOR
			grimpeur.velocity = entry[2]
			grimpeur.rope = EXPEDITION_ROPE_FOREST
			grimpeur.on_rope = true
			grimpeur.rope_exit_dir = 1
		var climber := me
		if climber != null:
			_expedition_rope_arrival = true
			_expedition_arrival_title = hud.encounter_name
			hud.encounter_name = before_title
			if is_instance_valid(_expedition_approach):
				_expedition_approach.visible = false
				_expedition_approach.set_meta(&"cloche_loup_attend", true)
			# Rebaser le secteur sans bouger le repère du corps à l’écran.
			camera.global_position = climber.global_position + CAMERA_OFFSET
			camera.reset_smoothing()
			camera.force_update_scroll()
			_expedition_camera_splice = (climber.get_global_transform_with_canvas().origin - before_pixel).round()
			_expedition_camera_elapsed = 0.0
			camera.offset = _expedition_camera_splice
			camera.force_update_scroll()
	elif not carry_rope:
		_enter_foret_by_rope()
	return true


## Sortie des Puits : le biome est « traversé » (aucun boss à vaincre), l'expédition continue dans la Forêt.
func _enter_foret_by_rope() -> bool:
	var completed: Array = (run.get("completed_biomes", []) as Array).duplicate()
	if String(BiomeLayout.FORET) in completed:
		hud.banner = ("Le passage ne mène qu’à des lieux déjà traversés." if _expedition_rock_exit()
			else "La corde ne mène plus qu'à des lieux déjà traversés.")
		_cloisons_refused_visit = sector_version
		return false
	var previous := run.duplicate(true)
	if String(BiomeLayout.PUITS) not in completed:
		completed.append(String(BiomeLayout.PUITS))
	run["completed_biomes"] = completed
	for key: String in ["biome_boss_defeated", BiomeRoomState.FIELD, BiomeRoomState.SHORTCUT_FIELD,
			"rooms_visited", "room_rewards", "puits_descent", "puits_layout_version", ORGANICA_STOCK_VERSION_FIELD,
			P04Troncon.RUN_FIELD, PuitsCloisons.RUN_FIELD]:
		run.erase(key)
	if coop_biomes_active:
		_coop_gate_in_progress = true
		for gate: SectorGate in gates:
			gate.hold = 0.0
	var travelled := _travel_to_sector(WorldGraph.room_start(BiomeLayout.FORET), "arrival", true)
	if coop_biomes_active:
		_coop_gate_in_progress = false
	if not travelled:
		# Échec passager (chargement, poignée de main) : pas de verrou définitif, l'équipe peut retenter.
		run = previous
	return travelled


func _travel_to_sector(destination: StringName, entry: String, starts_rooms: bool = false,
		opens_shortcut: bool = false) -> bool:
	var started := Time.get_ticks_usec() if not sector_travel_measured.get_connections().is_empty() else 0
	var keep: Dictionary = {}
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h != null:
			keep[slot] = {"hp": h.health.hp, "z": h.zone_cd.remaining, "d": h.dodge_cd.remaining, "cds": h.extra_cooldowns(),
				"hero": h.data.hero_id, "ultimate": h.ultimate_snapshot()}
	var previous_biome: String = String(run.get("biome", BIOME_START))
	var previous_boss: String = String(run.get("boss_id", ""))
	if starts_rooms:
		for biome: StringName in WorldGraph.destinations():
			if _biome_start_room(biome) == destination:
				run["biome"] = String(biome)
				run["boss_id"] = String(WorldGraph.biome(biome)["boss_id"])
				break
		if destination == PuitsCloisons.ID:
			run[PuitsCloisons.RUN_FIELD] = PuitsCloisons.CLOISONS_VERSION
		if destination == BiomeLayout.ENTRY:
			run["puits_layout_version"] = BiomeLayout.MERCHANT_VERSION
			if (_solo_biome_rooms() and _is_p04_g04_trial()) or _is_g04_duo_host():
				run[P04Troncon.RUN_FIELD] = P04Troncon.PILOT_ID
			if _coop_map_travel:
				var identity: Dictionary = _coop_travel_pending.get("identity", {})
				var params: Dictionary = identity.get("params", {})
				run["puits_descent"] = params.get("descent", {})
			elif coop_biomes_active:
				run["puits_descent"] = SectorBuilder.draw_puits_descent(world.world_seed, int(run["expedition"]))
	var previous_sector: StringName = encounter
	var departing_run: Dictionary = run  # un retour au Refuge remplace `run` : rien à reporter dans le nouveau
	var departing_offers: Dictionary = {}
	var organica_hall_return: bool = destination == BiomeLayout.ORGANICA_WAITING and _organica_room_id(previous_sector) >= 0
	if not starts_rooms and (destination != BiomeLayout.ORGANICA_WAITING or organica_hall_return) and _room_returns():
		departing_offers = _collect_room_offers()
	var previous_version := sector_version
	_poulie_crossing = true
	load_sector(destination, entry)
	if sector_version == previous_version and (starts_rooms or destination == BiomeLayout.ENTRY or _room_entry != ""):
		_poulie_crossing = false
		if starts_rooms:
			run.erase("puits_layout_version")
			run.erase(PuitsCloisons.RUN_FIELD)
			if destination == BiomeLayout.ENTRY and (_is_p04_g04_trial() or _is_g04_duo_host()):
				run.erase(P04Troncon.RUN_FIELD)
			if coop_biomes_active:
				run.erase("puits_descent")
			run["biome"] = previous_biome
			run["boss_id"] = previous_boss
		if started > 0:
			sector_travel_measured.emit(destination, entry, false, (Time.get_ticks_usec() - started) / 1000.0)
		return false
	if not departing_offers.is_empty() and sector_version != previous_version and is_same(departing_run, run):
		_commit_room_offers(previous_sector, departing_offers)
	if opens_shortcut:
		run[BiomeRoomState.SHORTCUT_FIELD] = true
		var shortcut := gate_by_id(BiomeLayout.SHORTCUT)
		if shortcut != null:
			shortcut.is_open = true
	for slot: int in keep:
		var h := hero_for_slot(slot)
		if h != null:
			h.health.hp = clampi(int(keep[slot]["hp"]), 1, h.health.max_hp)
			h.zone_cd.remaining = keep[slot]["z"]
			h.dodge_cd.remaining = keep[slot]["d"]
			h.restore_extra_cooldowns(keep[slot]["cds"])
			if h.data.hero_id == keep[slot]["hero"]:
				h.restore_ultimate(keep[slot]["ultimate"])
				if encounter == SectorDefs.START:
					h.ultimate_charge = 0.0
	if WorldGraph.destinations().any(can_travel_world_map):
		hud.banner = "Consultez la carte du monde dans la pause pour choisir la suite."
	# Entrée validée d'un secteur d'expédition = point de reprise technique cohérent.
	write_recovery(entry)
	_poulie_pending = {}  # le seuil est passé : écrit (et confirmé) ou perdu, jamais gardé pour le suivant
	_poulie_crossing = false
	if started > 0:
		sector_travel_measured.emit(destination, entry, true, (Time.get_ticks_usec() - started) / 1000.0)
	return true


## Salles d'Organica jouables : essai solo, parcours étendu seulement.
func organica_rooms_on() -> bool:
	return organica_rooms and (_solo_biome_rooms() or (coop_biomes_active and net.is_host())) and WorldGraph.extended_enabled(run) \
		and run.get("biome", "") == String(WorldGraph.ORGANICA_ID)


## Le groupe est dans Organica (salle d'attente ou salles) : un invité doit savoir les bâtir.
func in_organica_rooms() -> bool:
	return encounter == BiomeLayout.ORGANICA_WAITING or _organica_room_id(encounter) >= 0


## Numéro de salle d'Organica d'un secteur (« organica_3 » -> 3), ou -1.
static func _organica_room_id(id: StringName) -> int:
	var text := String(id)
	if not text.begins_with("organica_"):
		return -1
	var tail := text.trim_prefix("organica_")
	return int(tail) if tail.is_valid_int() else -1


## L'expédition d'Organica de cette partie : même graine pour la même expédition.
func organica_state() -> OrganicaState:
	var wanted: int = hash([world.world_seed, int(run.get("expedition", 0)), "organica"])
	if organica == null or _organica_seed != wanted:
		organica = null
		# Reprise : l'expédition sauvegardée, si elle est valide et de cette partie.
		var saved: Variant = run.get(ORGANICA_FIELD, null)
		if saved is Dictionary:
			var restored := OrganicaState.from_dict(saved)
			if restored != null and restored.run_seed() == wanted:
				organica = restored
			else:
				save_log.append("expédition d'Organica sauvegardée refusée : nouveau tirage")
		if organica == null:
			organica = OrganicaState.begin(wanted)
		_organica_seed = wanted
	return organica


## Avant une sauvegarde : les monstres encore en jeu donnent leurs blessures au registre.
## Cœur d'Organica en jeu (WeakRef) et sa salle, pour garder sa blessure à la sauvegarde.
var _organica_heart_ref: WeakRef = null
var _organica_heart_room: int = -1


func _keep_organica_wounds() -> void:
	var heart := _organica_heart_ref.get_ref() as OrganicaHeart if _organica_heart_ref != null else null
	if organica_block_mount == null and is_instance_valid(heart) and heart.is_alive():
		organica.set_heart_wound(_organica_heart_room, heart.health.hp, heart.health.max_hp)
	for id: int in organica.live:
		var beast := (organica.live[id] as WeakRef).get_ref() as OrganicaBeast
		if is_instance_valid(beast) and beast.is_alive():
			organica.bestiary.set_wound(id, beast.health.hp, beast.health.max_hp)


## Organica dans le point de reprise (H-9 étape 3). [D] Une reprise repart de la salle
## d'attente : les salles d'Organica sont tirées au hasard, et la reprise ne sait vérifier
## que des salles fixes. L'expédition (monstres tués, blessures) est gardée telle quelle.
func _organica_recovery(snap: Dictionary) -> void:
	if run.get("biome", "") != String(WorldGraph.ORGANICA_ID):
		return
	if organica != null:
		_keep_organica_wounds()
		snap["run"][ORGANICA_FIELD] = organica.to_dict()
		if organica_block_mount != null:
			snap["run"][BLOCK_MAP_FIELD] = {"seed": organica.run_seed(), "slots": _block_seen_corridors.duplicate(true)}
			snap["run"][BLOCK_ACTIVE_HEART_FIELD] = {"seed": organica.run_seed(),
				"rooms": organica_block_mount.active_heart_hp(_block_occupied_with())}
		else:
			snap["run"].erase(BLOCK_ACTIVE_HEART_FIELD)
		_stamp_organica_room_stock(snap["run"], organica)
	if _organica_room_id(encounter) < 0:
		return
	snap["sector"] = BiomeLayout.ORGANICA_WAITING
	snap["entry"] = "arrival"


func _block_recovery_inspect(snap: Dictionary) -> Dictionary:
	if not snap.has(OrganicaBlockRecovery.FIELD):
		return OrganicaBlockRecovery.inspect(snap, false, 0)
	if not _is_organica_block_trial():
		return OrganicaBlockRecovery.inspect(snap, false, 0)
	var saved_run: Variant = snap.get("run")
	var saved_world: Variant = snap.get("world")
	var seed: Variant = saved_world.get("world_seed") if saved_world is Dictionary else null
	var model := _validated_saved_organica(saved_run, seed) if saved_run is Dictionary and seed is int else null
	if model == null or snap.get("sector") != BiomeLayout.ORGANICA_WAITING:
		return {"status": "blocked", "reason": OrganicaBlockRecovery.INCOMPATIBLE}
	var checked := OrganicaBlockRecovery.inspect(snap, true, model.to_dict()["plan"]["rooms"].size())
	if checked.get("status") != "ok":
		return checked
	var stream := OrganicaBlockStream.new()
	if not stream.setup(OrganicaGridLayout.place(OrganicaLayout.generate(model.run_seed()), model.run_seed())):
		return {"status": "blocked", "reason": OrganicaBlockRecovery.INCOMPATIBLE}
	if _block_recovery_focus(stream, checked["slots"]) < 0:
		return {"status": "blocked", "reason": OrganicaBlockRecovery.INCOMPATIBLE}
	return checked


## Les deux salles peuvent être reliées par un couloir résident plutôt que par
## une couture directe. Remonter le même ensemble sans modifier leurs repères.
static func _block_recovery_focus(stream: OrganicaBlockStream, slots: Dictionary) -> int:
	var first: int = slots[NetSync.HOST_SLOT]["room"]
	if not slots.has(NetSync.GUEST_SLOT):
		return first
	var second: int = slots[NetSync.GUEST_SLOT]["room"]
	var near := stream.zone_for(first)
	if second in near:
		return first
	for candidate: int in near:
		if second in stream.zone_for(candidate):
			return candidate
	return -1


func _block_recovery_record(snap: Dictionary) -> bool:
	var mount := organica_block_mount
	if not is_instance_valid(mount):
		return true
	var slots := {}
	var avoid := Vector2.INF
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		if not snap["heroes"].has(slot):
			continue
		var h := hero_for_slot(slot)
		var room := _block_room_for_slot(slot)
		if mount.model.room_definition(room).is_empty():
			room = int(_block_last_authored.get(slot, -1))
		if room < 0 or room not in mount.zone_ids():
			return false
		var foot := mount.recovery_foot(room, h.global_position, avoid)
		if not foot.is_finite():
			return false
		if slot == NetSync.HOST_SLOT:
			avoid = foot
		slots[slot] = {"room": room, "feet": foot - mount.stream.origin(room)}
	if not slots.has(NetSync.HOST_SLOT) or _block_recovery_focus(mount.stream, slots) < 0:
		return false
	return OrganicaBlockRecovery.stamp(snap, _is_organica_block_trial(), not _is_remote_view(),
		mount.model.to_dict()["plan"]["rooms"].size(), slots)


func _restore_block_recovery(checked: Dictionary) -> bool:
	var mount := organica_block_mount
	if not is_instance_valid(mount) or mount.model == null:
		return false
	var slots: Dictionary = checked["slots"]
	var focus := _block_recovery_focus(mount.stream, slots)
	if focus < 0 or (mount.stream.focus() != focus and not mount.show_room(focus)):
		return false
	var positions := {}
	var avoid := Vector2.INF
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		if not slots.has(slot):
			continue
		if hero_for_slot(slot) == null:
			return false
		var placed := OrganicaBlockRecovery.choose_safe(checked, slot, func(id: int, local_feet: Vector2) -> Vector2:
			return mount.recovery_foot(id, local_feet + mount.stream.origin(id), avoid))
		if not placed.is_finite():
			return false
		positions[slot] = placed
		if slot == NetSync.HOST_SLOT:
			avoid = placed
	for slot: int in positions:
		var h := hero_for_slot(slot)
		h.enter_biome_room(positions[slot])
		_block_record_room(slot, slots[slot]["room"])
		# La place absente ne découvre pas son appui de secours avant la
		# confirmation de la carte par l’invité reconnecté.
	_block_heart_occupants = _block_occupied_with()
	for id: int in _block_heart_occupants:
		_block_heart(id, mount.model.room_definition(id))
	var saved_hearts: Variant = run.get(BLOCK_ACTIVE_HEART_FIELD)
	if saved_hearts is Dictionary and saved_hearts.get("seed") == mount.model.run_seed() and saved_hearts.get("rooms") is Dictionary:
		mount.restore_active_heart_hp(_block_heart_occupants, saved_hearts["rooms"])
	_block_camera.reanchor()
	_block_sync_other_portals()
	if coop_biomes_active and _block_wire_state.get("focus", -1) != focus:
		_publish_block_zone(focus)
	_update_block_frontier()
	_update_organica_minimap(true)
	return true


func _organica_room(id: StringName) -> Dictionary:
	if not organica_rooms_on():
		return {}
	var state := organica_state()
	return state.room_definition(_organica_room_id(id)).duplicate() if state != null else {}


func _spawn_organica_heart(room_id: int, def: Dictionary, guest_actors: Node2D = null) -> OrganicaHeart:
	var kind: StringName = organica.standing_heart(room_id)
	if kind == &"" or organica.pending_contraction() != -1:
		return null
	var heart := OrganicaHeart.new()
	var borrowed: Array[StringName] = []
	if kind == &"mutant":
		borrowed = OrganicaHeart.mutant_traits(organica.run_seed())
	if not heart.configure(kind, organica.hostility(), borrowed):
		heart.free()
		return null
	var spots: Array[Vector2] = OrganicaRoomSpawner.standing_spots(def, 1)
	if spots.is_empty():
		heart.free()
		return null
	heart.position = spots[0]
	# Relecture GPT de Floz (11/12) : les annonces du cœur suivent la vraie salle (512 px, voûte pleine
	# jusqu'à 8 cases sous le haut) au lieu des réglages de l'Esprit (640 px, rayons partant du plafond).
	heart.room_width = float(def.get("width", heart.room_width))
	heart.ceiling_y = float(def.get("top", 0.0)) + 64.0
	if organica_block_mount != null:
		var origin := organica_block_mount.stream.origin(room_id)
		if origin.is_finite():
			heart.room_left = origin.x
			heart.ceiling_y += origin.y
	var mirror := guest_actors != null
	var block_scoped := not mirror and organica_block_mount != null
	heart.block_visible_scars = block_scoped
	heart.organica_beat_art = true
	heart.defeated.connect(func(_enemy: Enemy) -> void:
		var text: String = organica.announce_contraction(room_id)
		if not text.is_empty():
			if mirror:
				_organica_mirror_banner = text
				if net.guest_connected() and not net._guest_gated():
					organica.observe_heart_destruction(OrganicaState.MAP_GUEST_SLOT, room_id)
			else:
				hud.banner = text
				_record_organica_heart_witnesses(room_id)
				if block_scoped:
					_queue_block_checkpoint())
	var parent := guest_actors if mirror else actors
	if not mirror and organica_block_mount != null and organica_block_mount.zone_actors(room_id) != null:
		parent = organica_block_mount.zone_actors(room_id)
	parent.add_child(heart)
	# Le cœur blessé revient avec les blessures du modèle de la salle.
	heart.health.hp = organica.heart_hp(room_id, heart.health.max_hp)
	if mirror:
		if heart.health.hp < heart.health.max_hp:
			_organica_mirror_banner = "Le cœur porte encore ses blessures, à moitié refermées."
	else:
		if heart.health.hp < heart.health.max_hp:
			hud.banner = "Le cœur porte encore ses blessures, à moitié refermées."
		_organica_heart_ref = weakref(heart)
		_organica_heart_room = room_id
	heart.tree_exiting.connect(func() -> void:
		if not block_scoped and heart.is_alive():
			organica.set_heart_wound(room_id, heart.health.hp, heart.health.max_hp))
	return heart


## H-18 : la contraction annoncée se fait au passage d'une porte, quand le héros n'est
## dans aucune salle : il arrive à l'entrée de la salle suivante, déjà transformée.
## Si elle est impossible (arrivée pas sûre), elle reste en attente pour la porte suivante.
func _organica_contract(destination: StringName, entry: String) -> Dictionary:
	if organica == null or organica.pending_contraction() == -1:
		return {}
	var room_id: int = _organica_room_id(destination)
	if room_id < 0:
		return {}
	var feet: Variant = organica.room_definition(room_id).get("entries", {}).get(entry, null)
	if not feet is Vector2:
		return {}
	var positions := {OrganicaState.MAP_HOST_SLOT: {"room": room_id, "feet": feet}}
	if coop_biomes_active:
		# Lot 1 : le seuil commun existant a déjà vérifié que les deux héros traversent.
		positions[OrganicaState.MAP_GUEST_SLOT] = {"room": room_id, "feet": feet}
	if _is_organica_block_trial():
		var mounted := organica.stage_duo_contraction(positions)
		var candidate_foot: Variant = organica.room_definition(room_id).get("entries", {}).get(entry)
		if not mounted.is_empty() and (not candidate_foot is Vector2 or candidate_foot != feet
				or not OrganicaBlockPortal.valid(organica, room_id, candidate_foot)
				or (organica_block_mount != null and not organica_block_mount.can_apply_terrain_variant_changes())):
			organica.rollback_duo_contraction(mounted)
			mounted = {}
		if mounted.is_empty():
			save_log.append("contraction d'Organica reportée : arrivée non sûre sur le bloc")
		return mounted
	if coop_biomes_active:
		var receipt := organica.stage_duo_contraction(positions)
		if receipt.is_empty():
			save_log.append("contraction d'Organica reportée : salle occupée ou arrivée non sûre")
		return receipt
	if not organica.apply_pending(positions):
		save_log.append("contraction d'Organica reportée : arrivée pas sûre dans la salle %d" % room_id)
	return {}


## La salle d'attente reçoit une porte vers l'entrée d'Organica (essai solo seulement).
func _with_organica_door(def: Dictionary) -> Dictionary:
	if not organica_rooms_on():
		return def
	var state := organica_state()
	if state == null:
		return def
	return _add_organica_entry(def, state.entry_room())


static func _add_organica_entry(def: Dictionary, entry_room: int) -> Dictionary:
	var feet := Vector2(304, 280)
	def["gates"].append({"id": &"organica_entree", "rect": Rect2(feet - Vector2(20, 60), Vector2(40, 60)),
		"to": StringName("organica_%d" % entry_room), "entry": "arrival", "label": "Organica →",
		"requires_clear": false, "shortcut_locked": false, "closed_label": ""})
	def["room_terrain"]["c"] = SiteDug.identity_checksum(def["terrain"], def)
	return def


func _solo_biome_rooms() -> bool:
	return biome_rooms_enabled and net != null and net.mode == NetSync.Mode.SOLO


## Les reprises sans ce champ conservent les destinations publiques des Puits du lot 1.
func public_cretes_enabled() -> bool:
	return _solo_biome_rooms() and run.get("public_cretes", false) == true


## Une reprise des Puits ou des Crêtes antérieure au lot 4 garde ses destinations.
func public_foret_enabled() -> bool:
	return _solo_biome_rooms() and run.get("public_foret", false) == true


func can_view_world_map() -> bool:
	if encounter == PuitsCloisons.ID:
		return false  # une seule carte, sans sortie par la carte du monde : on part par la corde
	return (_solo_biome_rooms() and biome_run or coop_biomes_active) \
		and not _client_loading and (encounter == SectorDefs.START or _room_entry != "")


func world_map_context() -> Dictionary:
	if not can_view_world_map():
		return {}
	if coop_biomes_active and _is_remote_view():
		return _coop_client_maps.get("world", {})
	if encounter == SectorDefs.START:
		return {WorldGraph.FINAL_ACCESS: WorldGraph.final_enabled(run)}
	var biome: Variant = run.get("biome", "")
	var defeated: Variant = run.get("biome_boss_defeated", "")
	if WorldGraph.final_enabled(run) and biome is String and StringName(biome) in WorldGraph.starts() \
			and not _source_boss_cleared(StringName(biome)):
		defeated = ""
	return {
		"biome_id": biome,
		"defeated_boss_id": defeated,
		WorldGraph.SECRET_VICTORIES: run.get(WorldGraph.SECRET_VICTORIES, []),
		"completed_biomes": run.get("completed_biomes", []),
		WorldGraph.FINAL_ACCESS: WorldGraph.final_enabled(run),
	}


func can_travel_world_map(destination: StringName) -> bool:
	if not can_view_world_map() or _room_entry.is_empty():
		return false
	if coop_biomes_active and _is_remote_view():
		return destination in _coop_client_maps.get("world_destinations", [])
	var source := WorldGraph.exit_biome(encounter)
	if source == &"":
		return false
	if coop_biomes_active:
		return WorldGraph.can_travel(source, destination, world_map_context(), true)
	var h := local_hero()
	return is_instance_valid(h) and not h.is_dead() \
		and WorldGraph.can_travel(source, destination, world_map_context(), experimental_biomes,
			public_cretes_enabled(), public_foret_enabled())


func _source_boss_cleared(source: StringName) -> bool:
	var boss_room: StringName = {
		BiomeLayout.PUITS: BiomeLayout.BOSS,
		BiomeLayout.CRETES: BiomeLayout.CRETES_BOSS,
		BiomeLayout.FORET: BiomeLayout.FORET_BOSS,
	}.get(source, &"")
	return boss_room != &"" and BiomeRoomState.read(run, boss_room).get("cleared", false) == true


func travel_world_map(destination: StringName) -> bool:
	if coop_biomes_active:
		return _request_coop_travel(true, destination)
	return _travel_world_map(destination)


func _travel_world_map(destination: StringName) -> bool:
	if not can_travel_world_map(destination):
		return false
	var previous := run.duplicate(true)
	var completed: Array = run.get("completed_biomes", [])
	completed.append(run["biome"])
	run["completed_biomes"] = completed
	for key: String in ["biome_boss_defeated", BiomeRoomState.FIELD, BiomeRoomState.SHORTCUT_FIELD,
			"rooms_visited", "room_rewards", "puits_descent", "puits_layout_version", ORGANICA_STOCK_VERSION_FIELD,
			P04Troncon.RUN_FIELD, PuitsCloisons.RUN_FIELD]:
		run.erase(key)
	var arrival_room := _biome_start_room(destination)
	if not _travel_to_sector(arrival_room, _biome_arrival_entry(arrival_room), true):
		run = previous
		return false
	return true


## La carte personnelle ne concerne que l’essai Organica. L’invité ne crée pas de modèle.
func organica_chart_view() -> Dictionary:
	if _is_remote_view():
		return _coop_client_maps.get("organica_chart", {}) if in_organica_rooms() and not _client_loading else {}
	if not in_organica_rooms() or not organica_rooms_on() or organica == null:
		return {}
	return organica.chart(OrganicaState.MAP_HOST_SLOT,
		_block_room_for_slot(NetSync.HOST_SLOT) if organica_block_mount != null else _organica_room_id(encounter))


## L'hôte projette sa mémoire ; l'invité ne lit que son chart déjà reçu et
## la graine du pin de sa propre salle. Aucun champ réseau ni mémoire partagée.
func _update_organica_minimap(force: bool = false) -> void:
	var remote := _is_remote_view()
	var pin: Variant = _client_gen.get("organica_map", null) if remote else null
	var active := in_organica_rooms() and (coop_biomes_active and pin is Dictionary if remote else organica_rooms_on())
	if not active:
		_organica_minimap_sector = &""
		hud.set_organica_minimap(false, {})
		return
	var now := Time.get_ticks_msec()
	if not force and _organica_minimap_sector == encounter and _organica_minimap_loading == _client_loading \
			and now < _organica_minimap_next_ms:
		return
	_organica_minimap_sector = encounter
	_organica_minimap_loading = _client_loading
	_organica_minimap_next_ms = now + ORGANICA_MINIMAP_REFRESH_MS
	var seed: Variant = pin.get("seed", null) if remote else (organica.run_seed() if organica != null else null)
	if _client_loading or not seed is int:
		hud.set_organica_minimap(true, {})
		return
	if _organica_minimap_seed != seed:
		_organica_minimap_seed = seed
		_organica_minimap_layout = OrganicaMinimapProjection.layout_for_seed(seed)
	var chart := organica_chart_view()
	var current := _block_room_for_slot(local_slot) if organica_block_mount != null else _organica_room_id(encounter)
	var seen: Dictionary = chart.get("rooms", {})
	if organica_block_mount != null:
		chart = chart.duplicate()
		var local_corridors: Dictionary = _block_seen_corridors.get(local_slot, {}).duplicate()
		var remembered: Variant = chart.get("block_corridors")
		if remote and remembered is Dictionary:
			local_corridors.merge(remembered, true)
		chart["block_corridors"] = local_corridors
		chart["current"] = current if seen.has(current) or local_corridors.has(current) else -1
	elif int(chart.get("current", -1)) != current:
		# Une méta retardée ne doit pas marquer l'ancienne salle comme actuelle.
		chart = chart.duplicate()
		chart["current"] = current if seen.has(current) else -1
	var visible_links: Array = []
	if current >= 0 and seen.has(current):
		if organica_block_mount != null and not remote and organica != null:
			visible_links = organica.room_definition(current).get("organica_visible_links", [])
		elif organica_block_mount == null or current == _block_room_for_slot(NetSync.HOST_SLOT):
			visible_links = sector_def().get("organica_visible_links", [])
	hud.set_organica_minimap(true, OrganicaMinimapProjection.project(_organica_minimap_layout, chart, visible_links,
		organica_block_mount != null))


func _observe_organica_room(slot: int) -> bool:
	var room_id := _block_room_for_slot(slot) if organica_block_mount != null else _organica_room_id(encounter)
	var h := hero_for_slot(slot)
	if room_id < 0 or _is_remote_view() or not organica_rooms_on() or organica == null \
			or h == null or h.absent:
		return false
	var links: Array[int] = []
	var definition := organica.room_definition(room_id) if organica_block_mount != null else sector_def()
	if definition.is_empty():
		return false
	links.assign(definition.get("organica_visible_links", []))
	var map_slot: int = OrganicaState.MAP_GUEST_SLOT if slot == NetSync.GUEST_SLOT else OrganicaState.MAP_HOST_SLOT
	if coop_biomes_active:
		var feet: Variant = sector_def().get("entries", {}).get(_room_entry)
		if feet is Vector2:
			organica.set_safe_position(map_slot, room_id, feet)
	return organica.observe(map_slot, room_id, links)


func _record_organica_heart_witnesses(room_id: int) -> void:
	if not organica_rooms_on() or organica == null:
		return
	if organica_block_mount != null:
		for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
			var h := hero_for_slot(slot)
			if _block_room_for_slot(slot) == room_id and is_instance_valid(h) and not h.absent \
					and (slot == NetSync.HOST_SLOT or (net.guest_connected() and not net._guest_gated())):
				organica.observe_heart_destruction(OrganicaState.MAP_HOST_SLOT if slot == NetSync.HOST_SLOT else OrganicaState.MAP_GUEST_SLOT, room_id)
		return
	if _organica_room_id(encounter) != room_id:
		return
	var local := hero_for_slot(NetSync.HOST_SLOT)
	if local != null and not local.absent:
		organica.observe_heart_destruction(OrganicaState.MAP_HOST_SLOT, room_id)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if coop_biomes_active and not organica_mirror_active() and guest != null and not guest.absent \
			and net.guest_connected() and not net._guest_gated():
		organica.observe_heart_destruction(OrganicaState.MAP_GUEST_SLOT, room_id)


## Appelé lorsque le pair autorisé a confirmé la visite. La carte vivante peut évoluer,
## mais la sauvegarde doit rester une photographie de l'arrivée, jamais du combat en cours.
func observe_organica_guest() -> void:
	if organica_block_mount != null and coop_biomes_active and not _is_remote_view():
		_block_observe_guest()
		return
	if organica_mirror_active():
		var ctx := _organica_split_destination.context
		var links: Array[int] = []
		links.assign(ctx.definition.get("organica_visible_links", []))
		organica.observe(OrganicaState.MAP_GUEST_SLOT, _organica_room_id(ctx.sector), links)
		return
	_release_organica_recovery_if_ready()
	# La carte a déjà été confirmée avant de séparer cette visite. Une
	# reconnexion ne constitue pas un nouvel accès au seuil (secours inclus).
	if organica == null or sector_version == _organica_split_preserved_visit:
		return
	var slot: int = OrganicaState.MAP_GUEST_SLOT
	var memory := organica.observed_memory(slot)
	var anchor := organica.safe_position(slot)
	if not _observe_organica_room(NetSync.GUEST_SLOT):
		return
	if memory == organica.observed_memory(slot) and anchor == organica.safe_position(slot):
		return
	_complete_organica_guest_checkpoint()


func _complete_organica_guest_checkpoint() -> void:
	if save_dir.is_empty() or not net.is_host() or _room_entry.is_empty():
		return
	var path := SaveStore.recovery_path(save_dir)
	var snap := SaveStore.read(path, "reprise")
	if snap.get("sector") != BiomeLayout.ORGANICA_WAITING or snap.get("sector_version") != sector_version \
			or snap.get("guest_token") != net._guest_token:
		return
	var saved_run: Dictionary = snap.get("run", {})
	var data: Variant = saved_run.get(ORGANICA_FIELD)
	if not data is Dictionary or data.get("seed") != organica.run_seed():
		return

	var slot: int = OrganicaState.MAP_GUEST_SLOT
	var room_id := _organica_room_id(encounter)
	var saved_state := OrganicaState.from_dict(data)
	if saved_state == null:
		return
	var def := saved_state.room_definition(room_id)
	var feet: Variant = def.get("entries", {}).get(_room_entry)
	if not feet is Vector2:
		return
	var links: Array[int] = []
	links.assign(def.get("organica_visible_links", []))
	var old_memory := saved_state.observed_memory(slot)
	var old_anchor := saved_state.safe_position(slot)
	if not saved_state.observe(slot, room_id, links) or not saved_state.set_safe_position(slot, room_id, feet):
		return
	var memory := saved_state.observed_memory(slot)
	var anchor := saved_state.safe_position(slot)
	if memory == old_memory and anchor == old_anchor:
		return

	# Ne toucher ni aux héros, ni aux blessures, ni au terrain, ni aux reçus de la photo d'entrée.
	var memories: Dictionary = data.get("memory", {})
	memories[slot] = memory
	data["memory"] = memories
	var positions: Dictionary = data.get("positions", {})
	positions[slot] = anchor
	data["positions"] = positions
	if not SaveStore.write(path, "reprise", snap, true):
		save_log.append("observation Organica non enregistrée : " + SaveStore.last_error)
		_note_save_problem("CARTE DE REPRISE NON ENREGISTRÉE (%s)" % SaveStore.last_error)


func forget_organica_guest_state() -> void:
	_block_seen_corridors.erase(NetSync.GUEST_SLOT)
	if organica_block_mount != null:
		_block_write_corridors()
	elif run.get(BLOCK_MAP_FIELD) is Dictionary and run[BLOCK_MAP_FIELD].get("slots") is Dictionary:
		run[BLOCK_MAP_FIELD]["slots"].erase(NetSync.GUEST_SLOT)
	if organica != null:
		organica.forget_chart(OrganicaState.MAP_GUEST_SLOT)
		organica.forget_guest_position()


func can_view_biome_map() -> bool:
	if encounter == PuitsCloisons.ID:
		return false  # pas de plan de salles : une seule carte
	if in_organica_rooms():
		if _is_remote_view() and not _client_loading and _coop_client_maps.has("organica_chart"):
			return true
		if not _is_remote_view() and organica_rooms_on() and organica != null:
			return true
	if coop_biomes_active:
		return not _client_loading and _room_entry != ""
	return _solo_biome_rooms() and biome_run and _room_entry != "" \
		and run.get("biome", "") in [String(BiomeLayout.PUITS), String(BiomeLayout.FORET)]


func biome_map_chart() -> Dictionary:
	if not can_view_biome_map():
		return {}
	if coop_biomes_active:
		if _is_remote_view():
			return _coop_client_maps.get("local", {})
		var coop_plan := BiomeLayout.coop_plan(_coop_plan_params())
		return {} if coop_plan.is_empty() else BiomeMap.revealed(coop_plan, run, encounter)
	var plan := BiomeLayout.regional_plan(StringName(run.get("biome", "")), world.world_seed)
	if plan.is_empty():
		plan = BiomeLayout.build_puits(run.get("puits_descent", {}), _room_returns(),
			_layout_has_secret(), int(run.get("puits_layout_version", 0)))
	return BiomeMap.revealed(plan, run, encounter)


## Accès aux bornes limité au plan qui conserve l'état des salles revisitées.
func biome_teleport_stations() -> Array[StringName]:
	if coop_biomes_active and _is_remote_view():
		var known: Array[StringName] = []
		known.assign(_coop_client_maps.get("stations", []))
		return known
	if not can_view_biome_map() or not _room_returns():
		return []
	return BiomeRoomState.discovered_stations(run)


func biome_teleport_destination() -> StringName:
	if coop_biomes_active and _is_remote_view():
		return _coop_client_maps.get("local_destination", &"")
	var stations := biome_teleport_stations()
	if stations.size() != 2 or encounter not in stations or _remaining != 0 \
			or (coop_biomes_active and is_instance_valid(biome_miniboss) and biome_miniboss.is_alive()):
		return &""
	if not coop_biomes_active:
		var h := local_hero()
		if not is_instance_valid(h) or h.is_dead():
			return &""
	return stations[1] if encounter == stations[0] else stations[0]


func teleport_in_biome(destination: StringName) -> bool:
	if coop_biomes_active:
		return _request_coop_travel(false, destination)
	if destination == &"" or destination != biome_teleport_destination():
		return false
	if run.get("biome", "") == String(BiomeLayout.FORET):
		var plan := BiomeLayout.regional_plan(BiomeLayout.FORET, world.world_seed)
		var room := BiomeLayout.regional_room_def(destination, plan)
		var station: Dictionary = room.get("travel_station", {})
		var entry: String = station.get("entry", "")
		return not entry.is_empty() and _travel_to_sector(destination, entry)
	return _travel_to_sector(destination, "arrival")


## Les options du graphe et les découvertes de la visite viennent de l'hôte.
func coop_maps() -> Dictionary:
	if _is_remote_view():
		return _coop_client_maps
	var destinations: Array[StringName] = []
	for destination: StringName in WorldGraph.destinations():
		if can_travel_world_map(destination):
			destinations.append(destination)
	var maps := {"world": world_map_context(), "world_destinations": destinations,
		"local": biome_map_chart(), "stations": biome_teleport_stations(),
		"local_destination": biome_teleport_destination()}
	if in_organica_rooms() and organica_rooms_on() and organica != null:
		maps["local"] = {}
		var room := _block_room_for_slot(NetSync.GUEST_SLOT) if organica_block_mount != null else _organica_room_id(encounter)
		var chart := organica.chart(OrganicaState.MAP_GUEST_SLOT, room)
		if organica_block_mount != null:
			chart["block_corridors"] = _block_seen_corridors.get(NetSync.GUEST_SLOT, {}).duplicate()
		maps["organica_chart"] = chart
		maps["organica_art_rank"] = OrganicaHostility.rank(organica.hostility())
	return maps


func coop_travel_visit() -> int:
	return _client_sector_version if _is_remote_view() else sector_version


func _coop_travel_marker(def: Dictionary, world_travel: bool) -> Vector2:
	var entries: Dictionary = def.get("entries", {})
	if world_travel:
		match encounter:
			BiomeLayout.EXIT: return entries.get("arrival", Vector2.INF)
			BiomeLayout.CRETES_EXIT: return entries.get(String(BiomeLayout.CRETES_BOSS), Vector2.INF)
			BiomeLayout.FORET_EXIT: return entries.get(String(BiomeLayout.FORET_BOSS), Vector2.INF)
		return Vector2.INF
	var station := BiomeLayout.coop_station_entry(encounter, def)
	return entries.get(station, Vector2.INF)


func _add_coop_travel_marker(def: Dictionary) -> void:
	var world_travel: bool = WorldGraph.exit_biome(encounter) != &""
	var foot := _coop_travel_marker(def, world_travel)
	if not foot.is_finite():
		return
	var label := Label.new()
	label.text = "Départ vers le monde" if world_travel else "Repère de voyage"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", GameSettings.font(11))
	label.size.x = 160.0
	label.position = foot + Vector2(-80.0, -50.0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_child(label)


## La pause se referme au changement de visite après la vérification des deux pairs.
func _request_coop_travel(world_travel: bool, destination: StringName) -> bool:
	if _is_remote_view():
		if not _client_loading and _client_announced_visit <= _client_sector_version:
			net.request_coop_travel(world_travel, destination, _client_sector_version)
			if pause_menu.visible:
				pause_menu.show_travel_error("Vérification de la salle d’arrivée…")
		return false
	var reason := arbitrate_coop_travel(world_travel, destination, sector_version)
	if not reason.is_empty():
		_show_coop_travel_error(reason)
	elif pause_menu.visible:
		pause_menu.show_travel_error("Vérification de la salle d’arrivée…")
	return false


func _show_coop_travel_error(reason: String) -> void:
	hud.banner = reason
	if pause_menu.visible:
		pause_menu.show_travel_error(reason)


## Vérifie la demande sur l'hôte avant et après la préparation de l'invité.
func _coop_travel_refusal(world_travel: bool, destination: StringName, visit: int) -> String:
	if organica_mirror_active():
		return "Le voyage commun est indisponible pendant l’essai séparé."
	if not coop_biomes_active or not net.is_host() or _coop_gate_in_progress or visit != sector_version:
		return "Cette demande de voyage a expiré."
	if not _coop_team_ready():
		return COOP_C1_EXIT_HINT if _coop_c1_guest_absent() else "Le voyage attend que les deux héros soient connectés et prêts."
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if not is_instance_valid(host) or not is_instance_valid(guest) or host.is_dead() or guest.is_dead():
		return "Relevez le héros à terre avant de voyager."
	if _remaining != 0 or (is_instance_valid(biome_miniboss) and biome_miniboss.is_alive()):
		return "Terminez le combat avant de voyager."
	if world_travel:
		if destination == WorldGraph.FINAL_ID and not net.guest_supports_final():
			return "Le départ vers la Retenue nécessite une mise à jour du jeu de l’invité."
		if not can_travel_world_map(destination):
			return "Cette destination est verrouillée."
	elif destination == &"" or destination != biome_teleport_destination():
		return "Ce voyage rapide est indisponible."
	var foot := _coop_travel_marker(sector_def(), world_travel)
	if not foot.is_finite() or host.global_position.distance_to(foot) > COOP_TRAVEL_RADIUS \
			or guest.global_position.distance_to(foot) > COOP_TRAVEL_RADIUS:
		return "Réunissez les deux héros au repère de départ."
	return ""


## Prépare l'arrivée sans toucher à la visite ni à l'état de départ.
func arbitrate_coop_travel(world_travel: bool, destination: StringName, visit: int) -> String:
	var reason := _coop_travel_refusal(world_travel, destination, visit)
	if not reason.is_empty():
		return reason
	if not _coop_travel_pending.is_empty():
		return "Un voyage est déjà en cours de vérification."
	if world_travel and _biome_start_room(destination) == PuitsCloisons.ID:
		return "Les Puits ne se rejoignent plus par la carte du monde à deux."
	var params := _coop_plan_params(destination if world_travel else &"")
	var plan := BiomeLayout.coop_plan(params)
	var room_id := WorldGraph.room_start(destination) if world_travel else destination
	var room := {} if plan.is_empty() else BiomeLayout.coop_room_def(room_id, plan)
	var entry := "arrival" if world_travel else BiomeLayout.coop_station_entry(room_id, room)
	var entries: Dictionary = room.get("entries", {})
	var foot: Variant = entries.get(entry, null)
	if not foot is Vector2 or not BiomeLayout.coop_travel_foot_valid(room, foot):
		return "Chargement impossible. Les deux héros restent au départ."
	var identity := _coop_room_identity(room_id, entry, room, params)
	var geometry := MapPool.pack(BiomeLayout.coop_geometry(room))
	_coop_travel_serial += 1
	_coop_travel_room = room
	_coop_travel_pending = {"id": _coop_travel_serial, "visit": visit, "world": world_travel,
		"destination": destination, "identity": identity, "geometry": geometry,
		"deadline": Time.get_ticks_msec() + COOP_TRAVEL_TIMEOUT_MS}
	return ""


## Ne fait que préparer les données du seuil intérieur sous l'hôte. Les
## applications de la visite et du réseau restent sur le chemin commun actuel.
func preview_organica_split(gate: SectorGate, moving_slot: int) -> OrganicaSplitStaging:
	if not dev_mode or not organica_split_staging or not organica_rooms_on() \
			or not _coop_team_ready() or not net.guest_supports_organica() or not _coop_travel_pending.is_empty():
		return null
	if not is_instance_valid(gate) or not gates.has(gate) or not gate.visible or not gate.is_open \
			or moving_slot not in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		return null
	var stationary: int = NetSync.GUEST_SLOT if moving_slot == NetSync.HOST_SLOT else NetSync.HOST_SLOT
	var mover := hero_for_slot(moving_slot)
	var staying := hero_for_slot(stationary)
	if not is_instance_valid(mover) or not is_instance_valid(staying) \
			or mover.is_dead() or staying.is_dead() or not gate.contains(mover) or gate.contains(staying):
		return null
	var slot: int = OrganicaState.MAP_HOST_SLOT if moving_slot == NetSync.HOST_SLOT else OrganicaState.MAP_GUEST_SLOT
	var target: StringName = gate.data["to"]
	return OrganicaSplitStaging.build(_room_context, organica, _organica_room_id(encounter),
		_organica_room_id(target), String(gate.data["entry"]), slot)


func organica_split_active() -> bool:
	return is_instance_valid(_organica_split_destination)


## Ne pas confondre emplacement physique et possibilité de clore le seuil.
func organica_split_checkpoint_protected() -> bool:
	return _organica_split_awaiting_guest or organica_split_active()


func _organica_split_quit_preserves_checkpoint() -> bool:
	# La carte peut être confirmée pendant que l’hôte lit la confirmation.
	# La promesse d’une sortie sûre vaut jusqu’au prochain seuil commun.
	return organica_split_checkpoint_protected() or _organica_split_safe_exit_visit == sector_version


func _release_organica_recovery_if_ready() -> void:
	if not _organica_split_awaiting_guest or sector_version != _organica_split_preserved_visit \
			or not _coop_team_ready():
		return
	var host := hero_for_slot(NetSync.HOST_SLOT)
	if host.is_dead():
		return  # la confirmation du menu reste protégée si l’hôte est à terre
	if _organica_mirror_reunion_pending:
		if hero_for_slot(NetSync.GUEST_SLOT).is_dead() or not net.organica_reward_fence_ready() \
				or (_organica_mirror_reunion_retry_at_ms > 0 and Time.get_ticks_msec() < _organica_mirror_reunion_retry_at_ms):
			return
		# Un seul succès par réunion ; conserver le gel et le seuil antérieur jusqu'à ce succès.
		if not save_dir.is_empty() and not write_recovery(_room_entry, true):
			_organica_mirror_reunion_retry_at_ms = Time.get_ticks_msec() + ORGANICA_MIRROR_REUNION_RETRY_MS
			hud.banner = ORGANICA_MIRROR_REUNION_RETRY_HINT
			return
		if hud.banner == ORGANICA_MIRROR_REUNION_RETRY_HINT:
			hud.banner = ""
		if _organica_mirror_reunion_retry_at_ms > 0:
			if _save_alert.begins_with("POINT DE REPRISE NON ENREGISTRÉ ("):
				_save_alert = ""  # ne pas propager l'échec transitoire au prochain seuil
			# Si la confirmation sûre est déjà affichée, lui donner le seuil
			# qui vient d'être écrit plutôt que la transformer en abandon.
			if not save_dir.is_empty() and pause_menu != null and pause_menu.confirms_checkpoint_exit():
				_organica_split_safe_exit_visit = sector_version
		_organica_mirror_reunion_retry_at_ms = 0
		_organica_mirror_reunion_pending = false
	_organica_split_awaiting_guest = false
	net.end_organica_reward_fence()



## Vue de l'invité : le héros absent conserve sa dernière représentation de la
## salle d'origine, invisible. Aucune position ni équipement de l'autre salle.
func guest_organica_split_host_view() -> Dictionary:
	return _organica_split_host_view


func organica_mirror_active() -> bool:
	return _organica_split_mover_slot == NetSync.GUEST_SLOT and organica_split_active()


# Les partitions du réseau ne modifient jamais la visite ni la scène de l’hôte.
func guest_view_sector() -> StringName:
	if _block_wire_sector != &"":
		return _block_wire_sector
	return _organica_split_destination.context.sector if organica_mirror_active() else encounter


func guest_view_visit() -> int:
	return _organica_split_destination.context.visit if organica_mirror_active() else sector_version


func guest_view_identity() -> Dictionary:
	return _organica_mirror_identity if organica_mirror_active() else current_gen


func guest_view_definition() -> Dictionary:
	return _organica_split_destination.context.definition if organica_mirror_active() else sector_def()


func guest_organica_split_contains(node: Node) -> bool:
	var root := _organica_split_destination.context.level if organica_mirror_active() else level
	return node is Node2D and node.get_world_2d() == root.get_world_2d()


func _organica_split_solo_gate(gate: SectorGate) -> bool:
	return dev_mode and organica_split_trial and organica_rooms_on() and net.guest_supports_organica_split() \
		and not _organica_split_pending and _organica_room_id(encounter) >= 0 \
		and _organica_room_id(gate.data["to"]) >= 0 and organica != null \
		and _organica_room_id(encounter) != organica.final_room() \
		and _organica_room_id(gate.data["to"]) != organica.final_room() \
		and _organica_split_round_trip(gate, false)


func _organica_split_round_trip(gate: SectorGate, validate_foot: bool = true) -> bool:
	var target := organica.room_definition(_organica_room_id(gate.data["to"]))
	var source := organica.room_definition(_organica_room_id(encounter))
	for back: Dictionary in target.get("gates", []):
		if back.get("to") == encounter and not back.get("requires_clear", false):
			var foot: Variant = source.get("entries", {}).get(back.get("entry", ""))
			return foot is Vector2 and BiomeLayout.coop_travel_foot_valid(source, foot) \
				and (not validate_foot or OrganicaTerrain.can_exit(source, foot))
	return false


func _reset_organica_split_hold(unfreeze: bool = true) -> void:
	if unfreeze and _organica_split_gate != &"" and not _organica_split_awaiting_guest:
		net.end_organica_reward_fence()
	_organica_split_gate = &""
	_organica_split_holding_slot = 0
	_organica_split_hold = 0.0


func _commit_organica_split(gate_id: StringName, visit: int, moving_slot: int) -> void:
	_organica_split_pending = false
	_reset_organica_split_hold(false)
	var gate := gate_by_id(gate_id)
	if organica_split_active():
		return
	var mirror := moving_slot == NetSync.GUEST_SLOT
	var mover := hero_for_slot(moving_slot)
	var staying := hero_for_slot(NetSync.HOST_SLOT if mirror else NetSync.GUEST_SLOT)
	if visit != sector_version or not is_instance_valid(gate) or not gate.is_open or not gate.visible \
			or not _organica_split_solo_gate(gate) or not _coop_team_ready() or not net.organica_reward_fence_ready() \
			or (mirror and not (organica_mirror_trial and net.guest_supports_organica_mirror())) \
			or mover.is_dead() or staying.is_dead() or not gate.contains(mover) or gate.contains(staying) \
			or not _organica_action_available(mover, actors):
		net.end_organica_reward_fence()
		return
	var before := organica_split_staging
	organica_split_staging = true
	var stage := preview_organica_split(gate, moving_slot)
	organica_split_staging = before
	if stage == null or not stage.retains_current_source(_room_context, organica) \
			or not _organica_split_round_trip(gate):
		net.end_organica_reward_fence()
		return
	var view := staying.net_state() if mirror else mover.net_state()
	if mirror:
		view["p"] = Vector2.ZERO  # jamais la position de l’hôte hors de la salle de l’invité
	view["ab"] = true
	view["v"] = Vector2.ZERO
	var destination := OrganicaSplitDestination.new()
	add_child(destination)
	if not destination.mount(stage, organica, mover, not mirror):
		destination.queue_free()
		net.end_organica_reward_fence()
		return
	_organica_split_destination = destination
	_organica_split_mover_slot = moving_slot
	_organica_split_preserved_visit = visit
	_organica_split_return_offline = false
	_organica_split_host_view = view
	if not get_viewport().has_meta(&"organica_bench_target_world"):
		get_viewport().set_meta(&"organica_bench_target_world", true)
		_organica_split_marked_viewport = true
	for actor: Node in actors.get_children():
		if actor is Enemy:
			actor._isolated_target_world = true
	for old_gate: SectorGate in gates:
		old_gate.hold = 0.0
	if mirror:
		var ctx := destination.context
		_organica_mirror_identity = _coop_room_identity(ctx.sector, ctx.entry, ctx.definition)
		_organica_mirror_banner = ""
		_spawn_organica_heart(_organica_room_id(ctx.sector), ctx.definition, ctx.actors)
		net.host_begin_map_visit() # invalide les commandes de l’ancienne salle, pas la visite hôte
		return
	gate_hint = ""
	_organica_split_original_hud_layer = hud.layer
	hud.layer = maxi(hud.layer, 2)
	hud.encounter_name = String(destination.context.definition["title"])


## Le joueur resté dans la salle conserve son appui et sa position
## instantanée. Seul le voyageur est replacé au pied du seuil réciproque.
func _organica_split_return_foot(destination: OrganicaSplitDestination, staying: Hero,
		map_slot: int = OrganicaState.MAP_GUEST_SLOT) -> Vector2:
	if organica == null or destination.retained != _room_context or not is_instance_valid(staying) \
			or staying.get_world_2d() != level.get_world_2d() or not is_instance_valid(destination.return_gate):
		return Vector2.INF
	var room_id := _organica_room_id(encounter)
	var room := organica.room_definition(room_id)
	var entry: String = destination.return_gate.data.get("entry", "")
	var foot: Variant = room.get("entries", {}).get(entry)
	var anchor := organica.safe_position(map_slot)
	var staying_foot: Variant = anchor.get("feet")
	if anchor.get("room", -1) != room_id or not staying_foot is Vector2 \
			or not OrganicaTerrain.can_exit(room, staying_foot) or not foot is Vector2 \
			or not BiomeLayout.coop_travel_foot_valid(room, foot) or not OrganicaTerrain.can_exit(room, foot):
		return Vector2.INF
	return foot


## Ne jamais assimiler un invité en train de charger à un invité absent.
func _organica_split_can_return_offline() -> bool:
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	return net.is_host() and not net.guest_connected() and is_instance_valid(guest) and guest.absent


func _process_organica_split_return(delta: float) -> void:
	var destination := _organica_split_destination
	var gate := destination.return_gate
	if not is_instance_valid(gate) or _organica_split_return_pending:
		return
	var offline := _organica_split_can_return_offline()
	if offline != _organica_split_return_offline:
		gate.hold = 0.0  # aucun crédit de maintien de l’autre mode
		_organica_split_return_offline = offline
	var host := hero_for_slot(NetSync.HOST_SLOT)
	if (not offline and not _coop_team_ready()) or not destination.contains_return(host) \
			or not _organica_action_available(host, destination.context.actors):
		gate_hint = ""
		gate.hold = 0.0
		gate.request_visual_redraw()
		return
	gate_hint = ""
	if gate.step_action_hold([host], delta) != 0:
		_organica_split_return_pending = true
		_commit_organica_split_return.call_deferred(destination, sector_version, offline)


func _commit_organica_split_return(destination: OrganicaSplitDestination, visit: int, offline: bool) -> void:
	_organica_split_return_pending = false
	if not is_instance_valid(destination) or destination != _organica_split_destination or visit != sector_version:
		return
	# La présence et le mode sont revérifiés dans le commit différé. Si la
	# place a changé entre-temps, le maintien doit recommencer.
	var still_ready := _organica_split_can_return_offline() if offline else _coop_team_ready()
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if not still_ready or not destination.contains_return(host) \
			or not _organica_action_available(host, destination.context.actors):
		destination.return_gate.hold = 0.0
		return
	var foot := _organica_split_return_foot(destination, guest)
	if not foot.is_finite() or not organica.set_safe_position(OrganicaState.MAP_HOST_SLOT, _organica_room_id(encounter), foot):
		destination.return_gate.hold = 0.0
		hud.banner = ORGANICA_SPLIT_RETURN_BLOCKED
		return

	# Ne pas recharger ni annoncer une nouvelle visite à l'invité. Détruire
	# seulement le monde qu'on quitte, avant de photographier ses blessures.
	destination.release_traveller(host, self, foot)
	destination.free()
	_organica_split_awaiting_guest = offline
	if offline:
		_organica_split_safe_exit_visit = visit
	_clear_organica_split_mount()
	hud.layer = _organica_split_original_hud_layer
	hud.encounter_name = String(_room_context.definition.get("title", ""))
	if hud.banner == ORGANICA_SPLIT_RETURN_BLOCKED:
		hud.banner = ""
	camera.global_position = foot + host.visual_offset + CAMERA_OFFSET
	camera.reset_smoothing()
	gate_hint = ""
	if offline:
		hud.banner = "Retour au seuil commun. Reprise et gains en attente du retour de l’invité."
	else:
		# Le format de reprise habituel d'Organica reste celui du hall commun.
		write_recovery(_room_entry)
	net.end_organica_reward_fence()


func _clear_organica_split_mount() -> void:
	_organica_split_destination = null
	_organica_split_mover_slot = 0
	_organica_split_host_view = {}  # ne pas vider un instantané ENet déjà en attente
	if _organica_split_marked_viewport:
		get_viewport().remove_meta(&"organica_bench_target_world")
		_organica_split_marked_viewport = false
		for actor: Node in actors.get_children():
			if actor is Enemy:
				actor._isolated_target_world = false
	_organica_mirror_identity = {}  # ne pas muter le dictionnaire des anciens paquets
	_organica_mirror_banner = ""


func _process_organica_mirror_return(delta: float) -> void:
	var destination := _organica_split_destination
	var gate := destination.return_gate
	if not is_instance_valid(gate) or _organica_split_return_pending:
		return
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if not _coop_team_ready() or host.is_dead() or not destination.contains_return(guest) \
			or not _organica_action_available(guest, destination.context.actors):
		gate.hold = 0.0
		gate.request_visual_redraw()
		return
	if gate.step_action_hold([guest], delta) != 0:
		_organica_split_return_pending = true
		_commit_organica_mirror_return.call_deferred(destination, sector_version)


func _commit_organica_mirror_return(destination: OrganicaSplitDestination, visit: int) -> void:
	_organica_split_return_pending = false
	if not organica_mirror_active() or destination != _organica_split_destination or visit != sector_version:
		return
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if not _coop_team_ready() or host.is_dead() or not destination.contains_return(guest) \
			or not _organica_action_available(guest, destination.context.actors):
		destination.return_gate.hold = 0.0
		return
	var foot := _organica_split_return_foot(destination, host, OrganicaState.MAP_HOST_SLOT)
	if not foot.is_finite() or not organica.set_safe_position(OrganicaState.MAP_GUEST_SLOT, _organica_room_id(encounter), foot):
		destination.return_gate.hold = 0.0
		_organica_mirror_banner = ORGANICA_SPLIT_RETURN_BLOCKED
		return

	# Aucune reconstruction ni téléportation sur l’hôte. Après deux vues
	# (origine V, invité V+1), la pièce commune devient logiquement V+2.
	# La copie d’origine de l’invité ne peut pas revenir à V.
	var joined_visit := destination.context.visit + 1
	destination.release_traveller(guest, self, foot)
	destination.free()
	_clear_organica_split_mount()
	sector_version = joined_visit
	_room_context.visit = joined_visit
	_organica_split_preserved_visit = joined_visit
	_organica_split_awaiting_guest = true
	_organica_mirror_reunion_pending = true
	_organica_mirror_reunion_retry_at_ms = 0
	net.host_begin_map_visit()


## Réutilise la préparation fiable V4 : la simulation reste dans la salle d'origine
## pendant que l'invité reconstruit le candidat. Aucun appui ni reçu ne sont alors validés.
func _prepare_organica_gate(gate: SectorGate, destination: StringName, entry: String, holder_slot: int = 0) -> void:
	if not _coop_travel_pending.is_empty() or organica == null:
		return
	gate.hold = 0.0
	var candidate := _organica_gate_candidate(destination, entry)
	organica.rollback_duo_contraction(candidate.get("receipt", {}))
	var identity: Dictionary = candidate.get("identity", {})
	if identity.is_empty():
		_show_coop_travel_error("Chargement impossible. Les deux héros restent au départ.")
		return
	var room: Dictionary = candidate["room"]
	_coop_travel_serial += 1
	_coop_travel_room = room
	_coop_travel_pending = {"id": _coop_travel_serial, "visit": sector_version,
		"organica_gate": gate.id(), "holder_slot": holder_slot, "destination": destination, "identity": identity,
		"geometry": MapPool.pack(BiomeLayout.coop_geometry(room)),
		"deadline": Time.get_ticks_msec() + COOP_TRAVEL_TIMEOUT_MS}


func _organica_gate_candidate(destination: StringName, entry: String) -> Dictionary:
	var receipt: Dictionary = {}
	var room: Dictionary = {}
	if _organica_room_id(destination) >= 0:
		receipt = _organica_contract(destination, entry)
		room = _organica_room(destination)
	elif destination == BiomeLayout.ORGANICA_WAITING:
		var plan := BiomeLayout.coop_plan(_coop_plan_params())
		if not plan.is_empty():
			room = _with_organica_door(BiomeLayout.coop_room_def(destination, plan))
	var foot: Variant = room.get("entries", {}).get(entry)
	var identity: Dictionary = {}
	var target := _organica_room_id(destination)
	var permitted := foot is Vector2 and BiomeLayout.coop_travel_foot_valid(room, foot)
	if permitted and _is_organica_block_trial() and target >= 0:
		permitted = OrganicaBlockPortal.valid(organica, target, foot)
	if permitted:
		identity = _coop_room_identity(destination, entry, room)
	return {"receipt": receipt, "room": room, "identity": identity}


func _commit_prepared_organica_gate() -> void:
	var gate := gate_by_id(_coop_travel_pending["organica_gate"])
	var destination: StringName = _coop_travel_pending["destination"]
	var identity: Dictionary = _coop_travel_pending["identity"]
	var entry: String = identity["entry"]
	if not is_instance_valid(gate) or not gate.is_open or not gate.visible or not _coop_team_ready() \
			or not net.guest_supports_organica() or not organica_rooms_on() or organica == null \
			or (gate.data["to"] != destination and not (gate.data["to"] == &"sortie" and destination == BiomeLayout.ORGANICA_WAITING)) \
			or gate.data["entry"] != entry \
			or not _coop_gate_team_at_threshold(gate, int(_coop_travel_pending.get("holder_slot", 0))):
		_cancel_coop_travel("Le seuil a changé ou les deux héros ne sont plus prêts.")
		return
	var candidate := _organica_gate_candidate(destination, entry)
	var receipt: Dictionary = candidate["receipt"]
	if candidate["identity"] != identity:
		organica.rollback_duo_contraction(receipt)
		_cancel_coop_travel("La destination a changé avant validation.")
		return
	_coop_travel_room = candidate["room"]
	_coop_gate_in_progress = true
	_coop_map_travel = true
	var travelled := _travel_to_sector(destination, entry)
	_coop_map_travel = false
	_coop_gate_in_progress = false
	_clear_coop_travel()
	if not travelled:
		organica.rollback_duo_contraction(receipt)
		_show_coop_travel_error("Chargement impossible. Les deux héros restent au départ.")


func _is_g04_duo_host() -> bool:
	return net.is_host() and P04Troncon.duo_requested(net_config) and save_dir == P04Troncon.duo_dir("host")


func _g04_pinned() -> bool:
	return _is_g04_duo_host() and run.get("biome") == String(BiomeLayout.PUITS) \
		and run.get(P04Troncon.RUN_FIELD) == P04Troncon.PILOT_ID


func _prepare_g04_gate(gate: SectorGate, destination: StringName, entry: String) -> void:
	if not _coop_travel_pending.is_empty():
		return
	gate.hold = 0.0
	var params := _coop_plan_params()
	var plan := BiomeLayout.coop_plan(params)
	var room := {} if plan.is_empty() else BiomeLayout.coop_room_def(destination, plan)
	var foot: Variant = room.get("entries", {}).get(entry)
	if not foot is Vector2 or not BiomeLayout.coop_travel_foot_valid(room, foot):
		_show_coop_travel_error("Chargement impossible. Les deux héros restent au départ.")
		return
	_coop_travel_serial += 1
	_coop_travel_room = room
	_coop_travel_pending = {"id": _coop_travel_serial, "visit": sector_version,
		"g04_gate": gate.id(), "destination": destination,
		"identity": _coop_room_identity(destination, entry, room, params),
		"deadline": Time.get_ticks_msec() + COOP_TRAVEL_TIMEOUT_MS}


func _commit_g04_gate() -> void:
	var gate := gate_by_id(_coop_travel_pending["g04_gate"])
	var destination: StringName = _coop_travel_pending["destination"]
	var identity: Dictionary = _coop_travel_pending["identity"]
	var entry: String = identity["entry"]
	if not _g04_pinned() or not is_instance_valid(gate) or not gate.is_open or not gate.visible \
			or not _coop_team_ready() or gate.data["to"] != destination or gate.data["entry"] != entry \
			or not gate.contains_standing_pair(hero_for_slot(NetSync.HOST_SLOT), hero_for_slot(NetSync.GUEST_SLOT)):
		_cancel_coop_travel("Le seuil a changé ou les deux héros ne sont plus prêts.")
		return
	_coop_gate_in_progress = true
	_coop_map_travel = true
	var travelled := _travel_to_sector(destination, entry)
	_coop_map_travel = false
	_coop_gate_in_progress = false
	_clear_coop_travel()
	if not travelled:
		_show_coop_travel_error("Chargement impossible. Les deux héros restent au départ.")


func _clear_coop_travel() -> void:
	_coop_travel_pending = {}
	_coop_travel_room = {}


func _cancel_coop_travel(reason: String, disconnected: bool = false) -> void:
	var serial: int = _coop_travel_pending.get("id", -1)
	var visit: int = _coop_travel_pending.get("visit", -1)
	_clear_coop_travel()
	_show_coop_travel_error("Voyage annulé. " + reason)
	if serial > 0:
		coop_travel_cancelled.emit(serial, visit, disconnected)


func confirm_coop_travel(serial: int, visit: int, ready: bool) -> void:
	if not net.is_host() or _coop_travel_pending.get("id", -1) != serial \
			or _coop_travel_pending.get("visit", -1) != visit or sector_version != visit:
		return
	coop_travel_checked.emit(serial, visit, ready)
	if not ready or Time.get_ticks_msec() >= int(_coop_travel_pending.get("deadline", 0)):
		_cancel_coop_travel("Chargement impossible. Les deux héros restent au départ.")
		return
	if _coop_travel_pending.has("g04_gate"):
		_commit_g04_gate()
		return
	if _coop_travel_pending.has("organica_gate"):
		_commit_prepared_organica_gate()
		return
	var world_travel: bool = _coop_travel_pending.get("world", false)
	var destination: StringName = _coop_travel_pending.get("destination", &"")
	var reason := _coop_travel_refusal(world_travel, destination, visit)
	if not reason.is_empty():
		_cancel_coop_travel(reason)
		return
	var previous := run.duplicate(true)
	_coop_gate_in_progress = true
	_coop_map_travel = true
	var identity: Dictionary = _coop_travel_pending.get("identity", {})
	var travelled := _travel_world_map(destination) if world_travel \
		else _travel_to_sector(destination, String(identity.get("entry", "")))
	_coop_map_travel = false
	_coop_gate_in_progress = false
	_clear_coop_travel()
	if not travelled:
		run = previous
		_show_coop_travel_error("Chargement impossible. Les deux héros restent au départ.")


func _room_returns() -> bool:
	return _room_entry != "" and (_layout_has_returns()
		or run.get("biome", "") in [String(BiomeLayout.CRETES), String(BiomeLayout.FORET),
			String(WorldGraph.FINAL_ID), String(WorldGraph.ORGANICA_ID)])


func _layout_has_returns() -> bool:
	return run.get("puits_layout_version", -1) in BiomeLayout.RETURN_VERSIONS


func _layout_has_secret() -> bool:
	return _layout_uses_secret_rule() and BiomeLayout.has_secret(world.world_seed)


func _layout_uses_secret_rule() -> bool:
	return run.get("puits_layout_version", -1) in BiomeLayout.SECRET_VERSIONS


func _layout_has_altar() -> bool:
	var version: Variant = run.get("puits_layout_version", -1)
	return version is int and version in BiomeLayout.ALTAR_VERSIONS


func _layout_has_merchant() -> bool:
	var version: Variant = run.get("puits_layout_version", -1)
	return version is int and version == BiomeLayout.MERCHANT_VERSION


func _remember_room_offers() -> void:
	_commit_room_offers(encounter, _collect_room_offers())


func _collect_room_offers() -> Dictionary:
	var offers: Array[Dictionary] = []
	for child: Node in actors.get_children():
		var p := child as RewardPedestal
		if p != null and p.active and not p.is_taken and p.offer_kind != &"coffre":
			var offer := {"kind": p.offer_kind, "id": p.offer_id, "pos": p.position}
			if coop_biomes_active:
				offer["slot"] = p.owner_slot
			offers.append(offer)
	var captured := {"offers": offers}
	if branch_altar != null:
		captured["altar"] = branch_altar.position
	return captured


func _commit_room_offers(sector: StringName, captured: Dictionary) -> void:
	var state := BiomeRoomState.edit(run, sector)
	state.merge(captured, true)


func _restore_room_rewards(def: Dictionary, state: Dictionary) -> void:
	for offer: Dictionary in state.get("offers", []):
		var slot: int = offer.get("slot", NetSync.HOST_SLOT) if coop_biomes_active else NetSync.HOST_SLOT
		if coop_biomes_active and encounter == BiomeLayout.ALTAR and offer["kind"] == &"arme":
			# Les anciennes reprises peuvent contenir plusieurs choix pour l’hôte.
			if BiomeRoomState.altar_taken(state, slot) or _has_altar_weapon_offer(slot):
				continue
		_add_reward(slot, offer, offer["pos"])
	if state.has("altar"):
		_show_branch_altar(state["altar"])
	if def.has("chest") and not state.get("chest_taken", false):
		var chest := RewardPedestal.new()
		chest.setup(RewardPedestal.FREE_SLOT if coop_biomes_active else NetSync.HOST_SLOT, &"coffre", &"")
		chest.position = def["chest"]
		actors.add_child(chest)
		chest.taken.connect(_on_room_chest_taken)


func _on_room_chest_taken(slot: int, _kind: StringName, _id: StringName, _destroyed: StringName) -> void:
	var state := BiomeRoomState.edit(run, encounter)
	if state.get("chest_taken", false):
		return
	state["chest_taken"] = true
	if coop_biomes_active:
		BiomeRoomState.add_coop_gold(run, slot, ROOM_CHEST_GOLD)
	else:
		run["biome_gold"] = int(run.get("biome_gold", 0)) + ROOM_CHEST_GOLD
	hud.banner = ("J%d · " % slot if coop_biomes_active else "") + "Coffre de la réserve · +%d or d’expédition" % ROOM_CHEST_GOLD


func _on_room_block_broken(block: Breakable) -> void:
	var state := BiomeRoomState.edit(run, encounter)
	var broken: Array = state.get_or_add("broken", [])
	broken.append(block.rect)
	var secret_gate := gate_by_id(BiomeLayout.SECRET_GATE)
	if secret_gate != null and block.rect == BiomeLayout.SECRET_WALL:
		secret_gate.is_open = true
		secret_gate.show()
		secret_gate.request_visual_redraw()
		_secret_hint_pending = false


func _record_room_enemy_defeat(enemy: Enemy) -> void:
	if _room_returns() and enemy.has_meta(ROOM_POST):
		BiomeRoomState.record_defeat(BiomeRoomState.edit(run, encounter), enemy.get_meta(ROOM_POST))


## Demande du joueur local (touche ou menu pause) ; l'hôte décide pour l'invité.
func ask_swap_hero() -> void:
	if _is_remote_view():
		net.request_swap()
	else:
		swap_hero()


func ask_equip_ultimate(id: StringName) -> void:
	var h := local_hero()
	if encounter != SectorDefs.START or h == null:
		return
	if _is_remote_view():
		net.request_ultimate(id, h.data.hero_id, _client_sector_version)
	else:
		equip_ultimate_for_slot(local_slot, id, h.data.hero_id, sector_version)


func equip_ultimate_for_slot(slot: int, id: StringName, clan: StringName, visit: int) -> bool:
	if _is_remote_view() or encounter != SectorDefs.START or visit != sector_version:
		return false
	var h := hero_for_slot(slot)
	if h == null or h.absent or h.is_dead() or h.data.hero_id != clan or not is_instance_valid(h.kit):
		return false
	if not h.kit.supports_ultimate(id):
		return false
	h.ultimate_id = id
	return true


func swap_hero() -> bool:
	return swap_hero_for_slot(local_slot)


## Le héros se choisit au refuge et se garde pendant l'expédition (le cahier range le héros dans
## l'état de run ; le changement libre est un outil de test, journal J1-b/J2). Autorisé seulement
## au refuge (choix avant le départ) et dans les rencontres de test.
## V3 : la Faucheuse n'est jouable que dans les secteurs d'essai tant que la quête n'est pas gagnée (décision du créateur).
func faucheuse_allowed(slot: int = NetSync.HOST_SLOT) -> bool:
	if slot == NetSync.GUEST_SLOT and net != null and net.is_host():
		return net.guest_faucheuse_unlocked
	# Mode essai : seulement si la partie a été lancée pour essayer la Faucheuse (les autres essais gardent Sabreur ↔ Mage).
	if faucheuse_trial and ENCOUNTERS.has(encounter) and String(ENCOUNTERS[encounter]["kind"]) == "test":
		return true
	return profile != null and profile.faucheuse_unlocked()


## Héros suivant au changement : Sabreur → Mage → Faucheuse (si permise) → Sabreur.
func next_hero(current: HeroData, slot: int = NetSync.HOST_SLOT) -> HeroData:
	if current == SABREUR:
		return MAGE
	if current == MAGE and faucheuse_allowed(slot):
		return FAUCHEUSE
	return SABREUR


## En quittant un secteur d'essai : une Faucheuse non débloquée redevient Sabreur.
func _enforce_hero_locks() -> void:
	for h: Hero in heroes.values():
		if is_instance_valid(h) and h.data == FAUCHEUSE and not faucheuse_allowed(h.player_slot):
			h.swap_data(SABREUR)
			_assign_member(h)


func can_swap_here() -> bool:
	if not ENCOUNTERS.has(encounter):
		return false  # secteur inconnu : refus par défaut
	var kind: String = ENCOUNTERS[encounter]["kind"]
	return kind == "test" or kind == "hub"


## Changement de héros : impossible à terre (pas une résurrection), refusé en expédition, sans
## soin ni recharge offerts, et l'équipement incompatible avec le nouveau héros est retiré.
func swap_hero_for_slot(slot: int) -> bool:
	var h := hero_for_slot(slot)
	if h == null or h.state != Hero.State.NORMAL or h.absent:
		return false
	if not can_swap_here():
		if slot == local_slot:
			hud.banner = "Héros choisi au refuge : pas de changement pendant l'expédition"
		return false
	var now: int = Time.get_ticks_msec()
	if now - int(_last_swap_ms.get(slot, -100000)) < SWAP_COOLDOWN_MS:
		return false
	_last_swap_ms[slot] = now
	h.swap_data(next_hero(h.data, slot))
	_assign_member(h)
	return true


# --- Équipe et sorties (hôte ou solo) ------------------------------------------

func _physics_process(delta: float) -> void:
	_sync_progress()
	_step_landmarks()
	if _g08_welcome != null:
		_step_g08_welcome()
	if _is_remote_view():
		if is_instance_valid(biome_merchant) and not _client_loading:
			biome_merchant.update_offer(local_hero(), run, delta, true, true, false, _client_coop_gold.x)
		if _client_loading and not client_load_failed:
			_client_wait += delta
			_client_load_elapsed += delta
			if _client_load_elapsed >= client_load_timeout_s:
				client_load_failed = true
				hud.banner = "Carte de l'hôte indisponible (délai de %d s dépassé).\n%s" % [int(client_load_timeout_s), _failed_keys(true)]
			elif _client_wait >= GRID_RETRY_S:
				_client_request_grid()  # réponse perdue ou ignorée : on redemande pour la visite courante
		return
	if encounter == BiomeLayout.FINAL_ROOM and (_final_pending or _final_confirmed(run)):
		_step_final_victory(delta)
		return
	if _respawn_timer >= 0.0:
		_respawn_timer -= delta
		if _respawn_timer < 0.0:
			if _web_defeat_waiting:
				_respawn_timer = 0.0  # ne pas clore le monde ni annuler la vérification en cours
				return
			if _is_expedition_sector():
				# Échec de l'expédition : retour au refuge (aucune récompense de victoire).
				_arrival_reason = "echec"
				if _is_organica_web_trial():
					_start_organica_web_trial("Défaite enregistrée. Nouvel essai : franchis la porte.")
				else:
					load_sector(SectorDefs.START)  # bilan d'échec affiché par le refuge
			else:
				# Rencontre de test : rejouée entière (ennemis compris).
				load_sector(encounter)
		return
	if _secret_hint_pending:
		_update_secret_hint()
	if in_organica_rooms() and is_instance_valid(biome_merchant):
		for h: Hero in present_heroes():
			_organica_action_available(h, actors)
	if is_instance_valid(biome_merchant):
		biome_merchant.update_offer(local_hero(), run, delta, coop_biomes_active)
		if coop_biomes_active and net.guest_connected() and not net._guest_gated():
			biome_merchant.update_offer(hero_for_slot(NetSync.GUEST_SLOT), run, delta, true, false)
	if not _cloche_step(delta):
		_process_gates(delta)


func _update_secret_hint() -> void:
	var h := local_hero()
	if _secret_hint_pending and h != null and not h.is_dead() \
			and h.global_position.distance_to(BiomeLayout.SECRET_HINT_POINT) <= BiomeLayout.SECRET_HINT_RADIUS:
		_secret_hint_pending = false
		Sfx.play(&"puits_chains")


func _coop_team_ready() -> bool:
	if not net.is_host() or not net.guest_connected() or net._guest_gated():
		return false
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	return host != null and guest != null and not host.absent and not guest.absent


## Pendant une vraie coupure V4, on n'assimile jamais le chargement de carte à une absence.
## Les essais spéciaux, le Refuge et la Retenue gardent leur arbitrage.
func _coop_c1_scope() -> bool:
	return coop_biomes_active and net.is_host() and not _room_entry.is_empty() \
		and not organica_rooms_on() and not _is_g04_duo_host() and not coop_rescue_waiting() \
		and StringName(run.get("biome", "")) in [BiomeLayout.PUITS, BiomeLayout.CRETES, BiomeLayout.FORET]


func _coop_c1_guest_absent() -> bool:
	if not _coop_c1_scope() or net.guest_connected():
		return false
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	return is_instance_valid(guest) and guest.absent

func _coop_c1_internal_gate(gate: SectorGate) -> bool:
	if not _coop_c1_guest_absent() or not gates.has(gate):
		return false
	var biome := StringName(run.get("biome", ""))
	var destination: StringName = gate.data.get("to", &"")
	var plan := BiomeLayout.regional_plan(biome, world.world_seed)
	if biome == BiomeLayout.PUITS:
		plan = BiomeLayout.build_puits(run.get("puits_descent", {}), _room_returns(), _layout_has_secret(),
			int(run.get("puits_layout_version", 0)))
	var rooms: Dictionary = plan.get("rooms", {})
	return destination != encounter and rooms.has(encounter) and rooms.has(destination)


var _coop_c1_rejoin_visit: int = -1
const COOP_C1_EXIT_HINT := "Ton partenaire est absent : les sorties du biome et les voyages rapides sont bloqués."


const CB16_WALLET_KIND := "avoir_coop_sortie_v4"
const CB16_EXIT_MIN_MS := int(NetSync.RESERVE_TIME * 1000.0)


func _cb16_exit_gate_candidate(gate: SectorGate) -> bool:
	if OS.has_feature("web") or not _coop_c1_guest_absent() or _coop_gate_in_progress \
			or not _coop_travel_pending.is_empty() or not is_instance_valid(gate) or not gates.has(gate) \
			or not gate.is_open or not gate.visible or gate.data.get("to") != SectorDefs.START:
		return false
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var entries: Dictionary = ENCOUNTERS[SectorDefs.START].get("entries", {})
	return is_instance_valid(host) and not host.absent and not host.is_dead() and gate.contains(host) \
		and entries.get(gate.data.get("entry", "")) is Vector2


func _cb16_exit_gate_ready(gate: SectorGate) -> bool:
	# La réentrée synchrone dans _take_gate arrive avant que _coop_gate_in_progress soit posé.
	return _cb16_exit_gate_candidate(gate) and net.cb16_guest_absent_ms() >= CB16_EXIT_MIN_MS


func _cb16_exit_gate_hint(gate: SectorGate) -> String:
	if not _cb16_exit_gate_candidate(gate):
		return COOP_C1_EXIT_HINT
	var elapsed := net.cb16_guest_absent_ms()
	if elapsed < 0:
		return COOP_C1_EXIT_HINT
	if elapsed < CB16_EXIT_MIN_MS:
		return "%s Continuer seul dans %d s." % [COOP_C1_EXIT_HINT, ceili(float(CB16_EXIT_MIN_MS - elapsed) / 1000.0)]
	return "%s · Continuer seul : retourner au Refuge et libérer la place." % InputHints.key(&"interact")


func _cb16_exit_wallet_path(token: String) -> String:
	if save_dir.is_empty() or not NetSync.is_valid_token(token):
		return ""
	return save_dir.path_join("avoir_sortie_%s.sav" % token.sha256_text())


func _cb16_validate_wallet(payload: Dictionary, owner: String) -> bool:
	if payload.get("owner") != owner or not payload.get("holds") is Dictionary:
		return false
	for key: Variant in payload["holds"]:
		var hold: Variant = payload["holds"][key]
		if not key is String or key.is_empty() or not SaveStore._defeat_run_id_valid(key) or not hold is Dictionary \
				or not hold.get("gold") is int or hold["gold"] < 0 or not hold.get("expedition") is int \
				or hold["expedition"] < 0 or not hold.get("techniques") is Array:
			return false
	return true


func _cb16_read_wallet(token: String) -> Dictionary:
	var path := _cb16_exit_wallet_path(token)
	if path.is_empty():
		return {}
	return SaveStore.read(path, CB16_WALLET_KIND, _cb16_validate_wallet.bind(token.sha256_text()))


func _cb16_save_wallet(token: String) -> bool:
	var path := _cb16_exit_wallet_path(token)
	var expedition: Variant = run.get("expedition")
	var key: Variant = run.get(SaveStore.DEFEAT_RUN_ID)
	if path.is_empty() or not key is String or key.is_empty() or not SaveStore._defeat_run_id_valid(key) or not expedition is int or expedition < 0:
		return false
	var owner := token.sha256_text()
	var payload: Dictionary = {"owner": owner, "holds": {}}
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
		payload = _cb16_read_wallet(token)
		# Une éventuelle copie plus ancienne ne permet pas de confirmer tous les avoirs.
		if payload.is_empty() or not SaveStore.last_error.is_empty():
			return false
	var gold := BiomeRoomState.coop_gold(run, NetSync.GUEST_SLOT)
	payload["holds"][key] = {"gold": gold, "expedition": expedition, "techniques": net._guest_earned.duplicate()}
	var verify := _cb16_validate_wallet.bind(owner)
	return verify.call(payload) and SaveStore.write(path, CB16_WALLET_KIND, payload, false, true, verify) \
		and _cb16_read_wallet(token) == payload and SaveStore.last_error.is_empty()


func _cb16_exit_guest_gold() -> int:
	var token: String = net._guest_token
	if not net.guest_connected() or not NetSync.is_valid_token(token):
		return -1
	var owner := token.sha256_text()
	if owner != _cb16_cached_owner:
		_cb16_cached_owner = owner
		_cb16_cached_exit_gold = -1
		var newest: int = -1
		var payload := _cb16_read_wallet(token)
		for hold: Dictionary in payload.get("holds", {}).values():
			if hold["expedition"] >= newest:
				newest = hold["expedition"]
				_cb16_cached_exit_gold = hold["gold"]
	return _cb16_cached_exit_gold


func _cb16_exit_preserved_techniques(token: String) -> Array[StringName]:
	var techniques: Array[StringName] = []
	for hold: Dictionary in _cb16_read_wallet(token).get("holds", {}).values():
		for id: StringName in PlayerProfile.network_techniques(hold["techniques"]):
			if not techniques.has(id):
				techniques.append(id)
	return techniques


func _cb16_exit_confirm() -> bool:
	for gate: SectorGate in gates:
		if not _cb16_exit_gate_ready(gate):
			continue
		var owner: String = net._guest_token
		if not _cb16_save_wallet(owner):
			hud.banner = "Impossible de conserver l’or du partenaire. La place reste réservée."
			return true
		_cb16_cached_owner = ""
		_cb16_exit_close_save_ok = false
		_cb16_exit_closing = true
		gate.hold = 1.0  # uniquement ce choix volontaire, après contrôle de la vraie porte
		_take_gate(gate, true)
		_cb16_exit_closing = false
		if encounter == SectorDefs.START:
			if _cb16_exit_close_save_ok and net.cb16_release_refuge_reservation(owner):
				hud.banner = "Retour au Refuge : place libérée, avoir de ton partenaire conservé."
			else:
				hud.banner = "Retour au Refuge : sauvegarde à vérifier, place encore réservée."
		elif is_instance_valid(gate):
			gate.hold = 0.0
		return true
	return false


func _coop_c1_reward_excluded(slot: int) -> bool:
	return slot == NetSync.GUEST_SLOT and (_coop_c1_guest_absent() \
		or (_coop_c1_scope() and net.guest_connected() and net._guest_gated() \
			and _coop_c1_rejoin_visit == sector_version))


## Passage de groupe : toute l'équipe présente, debout, dans la même sortie ouverte.
func _coop_gate_team_at_threshold(gate: SectorGate, holder_slot: int) -> bool:
	if not _coop_team_ready():
		return false
	var host := hero_for_slot(NetSync.HOST_SLOT)
	var guest := hero_for_slot(NetSync.GUEST_SLOT)
	if holder_slot == 0:
		return gate.contains_standing_pair(host, guest)
	var holder := hero_for_slot(holder_slot)
	return is_instance_valid(holder) and not host.is_dead() and not guest.is_dead() and gate.contains(holder) \
		and _block_gate_holder_room_valid(gate, holder)


func _organica_object_in_reach(h: Hero, room_actors: Node) -> bool:
	if room_actors == actors:
		if is_instance_valid(branch_altar) and branch_altar.in_reach(h):
			return true
		if is_instance_valid(biome_merchant):
			var stock := BiomeRoomState.shop(run, h.player_slot, coop_biomes_active)
			if not stock.get(BiomeRoomState.HEAL_SOLD, false) and biome_merchant._in_reach(h, biome_merchant.global_position):
				return true
			if not stock.get(BiomeRoomState.RELIC_SOLD, false) and stock.get(BiomeRoomState.RELIC_OFFER, "") != "" \
					and biome_merchant._in_reach(h, biome_merchant.global_position + BiomeMerchant.RELIC_OFFSET):
				return true
	if is_instance_valid(room_actors):
		for node: Node in room_actors.get_children():
			if node is HealSource and node.active and not node.used_by.has(h.player_slot) and node.is_on_it(h):
				return true
			if node is RewardPedestal and not node.is_taken and node.owner_slot in [RewardPedestal.FREE_SLOT, h.player_slot] and node.is_on_it(h):
				return true
	return false


func _organica_action_available(h: Hero, room_actors: Node) -> bool:
	if not is_instance_valid(h) or h.absent or h.is_dead() or not h.intent.interact_held:
		return false
	# L’objet garde l’appui jusqu’au relâchement, même après sa consommation.
	if _organica_object_in_reach(h, room_actors) or (organica_block_mount != null and room_actors != actors
			and _organica_object_in_reach(h, actors)):
		_organica_object_hold[h.player_slot] = true
	return not _organica_object_hold.has(h.player_slot) and not h.dialogue_lock and not h.intent.talking


func _organica_gate_invite(h: Hero) -> String:
	if not in_organica_rooms() or not is_instance_valid(h) or h.absent or h.is_dead() or _client_loading:
		return ""
	var room_actors: Node = _block_action_actors(h)
	var room_gates: Array[SectorGate] = gates
	if organica_split_active():
		if organica_mirror_active():
			return ""
		room_actors = _organica_split_destination.context.actors
		room_gates = [_organica_split_destination.return_gate]
	if _organica_object_hold.has(h.player_slot) or _organica_object_in_reach(h, room_actors) \
			or (organica_block_mount != null and room_actors != actors and _organica_object_in_reach(h, actors)):
		return ""
	for gate: SectorGate in room_gates:
		if is_instance_valid(gate) and gate.visible and gate.is_open and gate.contains(h) \
				and _block_gate_holder_room_valid(gate, h):
			var action := "passer"
			match gate.data.get("block_portal", &""):
				&"shortcut": action = "prendre le raccourci"
				&"valve": action = "franchir la valve"
				&"exit": action = "sortir"
			var invite := InputHints.hold(&"interact", action)
			return "%s · %s" % [invite, ORGANICA_SPLIT_OFFLINE_HINT] if _organica_split_return_offline else invite
	return ""


func _block_action_actors(h: Hero) -> Node:
	if organica_block_mount != null:
		var resident := organica_block_mount.zone_actors(_block_room_for_slot(h.player_slot))
		if is_instance_valid(resident):
			return resident
	return actors


func _process_gates(delta: float) -> void:
	if in_organica_rooms():
		for slot: int in heroes:
			var h := hero_for_slot(slot)
			if h == null or h.absent or not h.intent.interact_held:
				_organica_object_hold.erase(slot)
	else:
		_organica_object_hold.clear()
	if _organica_split_awaiting_guest:
		_release_organica_recovery_if_ready()
	if _organica_mirror_reunion_pending:
		gate_hint = ""
		for gate: SectorGate in gates:
			if gate.hold > 0.0:
				gate.hold = 0.0
				gate.request_visual_redraw()
		return
	if organica_split_active():
		if organica_mirror_active():
			_process_organica_mirror_return(delta)
		else:
			_process_organica_split_return(delta)
		return
	if _organica_split_pending:
		return
	if coop_biomes_active and (_coop_gate_in_progress or _coop_travel_pending.has("organica_gate")
			or _coop_travel_pending.has("g04_gate") or (not _coop_team_ready() and not _coop_c1_guest_absent())):
		gate_hint = ""
		_reset_organica_split_hold()
		for gate: SectorGate in gates:
			gate.hold = 0.0
		return
	if encounter == PuitsCloisons.ID and _expedition_rock_exit():
		var climber := local_hero()
		var gripping := climber != null and climber.on_rope
		if gripping and not _expedition_gripped:
			Sfx.play(&"expedition_rope_grip")
		_expedition_gripped = gripping
	if _cloisons_threshold_step():
		return
	var organica_gate := in_organica_rooms()
	var split_gate_seen: bool = false
	var team := present_heroes()
	var action_holders: Array[Hero] = []
	if organica_gate:
		action_holders = team.filter(func(h: Hero) -> bool: return _organica_action_available(h, _block_action_actors(h)))
	var down: Array[Hero] = team.filter(func(h: Hero) -> bool: return h.is_dead())
	var hint: String = ""
	for gate: SectorGate in gates:
		if smoke_gate_filter.is_valid() and not smoke_gate_filter.call(gate.id()):
			gate.hold = 0.0
			continue
		var inside: Array[Hero] = team.filter(func(h: Hero) -> bool:
			return gate.contains(h) and not h.is_dead() and _block_gate_holder_room_valid(gate, h))
		if not gate.is_open or inside.is_empty() or ((organica_gate or coop_biomes_active) and not gate.visible):
			gate.hold = 0.0
			continue
		if gate.data.has("block_room") and coop_biomes_active and not _coop_team_ready():
			hint = "Le portail attend le partenaire."
			gate.hold = 0.0
			continue
		if _coop_c1_guest_absent() and not _coop_c1_internal_gate(gate):
			hint = _cb16_exit_gate_hint(gate)
			gate.hold = 0.0
			continue
		if not down.is_empty():
			hint = "Relevez J%d avant de partir" % down[0].player_slot
			gate.hold = 0.0
			continue
		if inside.size() < team.size():
			var mover := inside[0].player_slot
			var can_split := mover == NetSync.HOST_SLOT or (organica_mirror_trial and net.guest_supports_organica_mirror())
			if organica_gate and not action_holders.has(inside[0]):
				gate.hold = 0.0
				continue
			if not split_gate_seen and can_split and _organica_split_solo_gate(gate):
				split_gate_seen = true
				gate.hold = 0.0
				# Le remplissage de cet essai n'est pas celui de la porte invitée.
				if _organica_split_gate != gate.id() or _organica_split_holding_slot != mover:
					_reset_organica_split_hold()
					_organica_split_gate = gate.id()
					_organica_split_holding_slot = mover
				_organica_split_hold += delta
				if _organica_split_hold >= SectorGate.HOLD_TIME - 0.000001:
					if net.organica_reward_fence_expired():
						_reset_organica_split_hold()
						continue
					net.begin_organica_reward_fence()
					if net.organica_reward_fence_ready():
						_organica_split_pending = true
						_commit_organica_split.call_deferred(gate.id(), sector_version, mover)
						return
				continue
			if not organica_gate:
				var waiting: int = inside[0].player_slot
				var label: String = gate.data["label"]
				hint = "J%d attend à la sortie — l'équipe part ensemble" % waiting if label.is_empty() \
					else "J%d attend à la sortie « %s » — l'équipe part ensemble" % [waiting, label]
				gate.hold = 0.0
				continue
		if organica_gate:
			var holding: Array[Hero] = inside.filter(func(h: Hero) -> bool: return action_holders.has(h))
			var holder := gate.step_action_hold(holding, delta)
			if holder != 0:
				gate_hint = ""
				_reset_organica_split_hold()
				_take_gate(gate, false, holder)
				if is_instance_valid(gate):
					gate.hold = 0.0
				return
			continue
		gate.hold += delta / SectorGate.HOLD_TIME
		gate.request_visual_redraw()
		if gate.hold >= 1.0:
			gate_hint = ""
			_reset_organica_split_hold()
			_take_gate(gate)
			return
	if not split_gate_seen and _organica_split_gate != &"":
		_reset_organica_split_hold()
	gate_hint = hint


# La cheminée est réellement ouverte ; aucun masque ne doit bâcher son ciel.
func _expedition_finish_frame(h: Hero, dt: float) -> void:
	if not expedition_cloche_essai or h == null:
		return
	if _expedition_rope_arrival and not is_instance_valid(_expedition_fx):
		var overlay := CanvasLayer.new()
		overlay.layer = 0
		add_child(overlay)
		_expedition_fx = EXPEDITION_FINISH.new()
		overlay.add_child(_expedition_fx)
	if is_instance_valid(_expedition_fx):
		var was_active := _expedition_fx.visible
		var dust := maxf(0.0, float(_expedition_fx.get("dust")) - dt)
		_expedition_fx.set("dust", dust)
		_expedition_fx.visible = dust > 0.0
		if _expedition_fx.visible or was_active:
			_expedition_fx.queue_redraw()


func _process(_delta: float) -> void:
	if is_instance_valid(_organica_habillage) and _organica_habillage.is_inside_tree():
		if _is_remote_view():
			_organica_habillage.show_rank(_coop_client_maps.get("organica_art_rank", 0))
		elif organica != null:
			_organica_habillage.show_rank(OrganicaHostility.rank(organica.hostility()))
	_update_retenue_art()
	_update_organica_minimap()
	_update_coop_bell_objective(_delta)
	if not _coop_travel_pending.is_empty():
		if not net.guest_connected():
			_cancel_coop_travel("Le partenaire s’est déconnecté.", true)
		elif Time.get_ticks_msec() >= int(_coop_travel_pending.get("deadline", 0)):
			_cancel_coop_travel("Chargement impossible. Les deux héros restent au départ.")
	if _web_recovery_sector != &"":
		_check_web_recovery()
	if _web_defeat_waiting:
		_check_web_defeat()
	if OS.has_feature("web"):
		SaveStore.pump_closed_defeat_purges()
	_step_pregen()
	var h := local_hero()
	_step_organica_block(h)
	if h != _rumble_hero:
		_bind_rumble(h)
	Juice.local_hero = h
	# Pas de secousse dans un bloc Organica : son cadrage borné ne doit jamais dévoiler le vide (relecture Floz, 18/12).
	var shake_offset: Vector2 = Juice.camera_offset(_delta)
	camera.offset = shake_offset if organica_block_mount == null else Vector2.ZERO
	if h != null and _expedition_guest_camera_visit < 0:
		var desired := h.global_position + h.visual_offset + CAMERA_OFFSET
		if organica_block_mount == null or not _block_camera.update(camera, desired, organica_block_mount, _delta):
			camera.global_position = desired
	if _expedition_camera_splice != Vector2.ZERO:
		_expedition_camera_elapsed += _delta
		var amount := smoothstep(0.0, EXPEDITION_CAMERA_SETTLE, _expedition_camera_elapsed) \
			if encounter == BiomeLayout.FORET_ENTRY else 1.0
		camera.offset += (_expedition_camera_splice * (1.0 - amount)).round()  # la secousse (Juice) reste additionnée
		if amount >= 1.0:
			_expedition_camera_splice = Vector2.ZERO
	_expedition_finish_frame(h, _delta)
	if amber_marker != null:
		amber_marker.prompt = amber_invite(h) if _amber_in_reach(h) else ""
		if amber_marker.prompt != "" and (npc_talk.is_open() or npc_talk._blocked() or npc_talk.nearest_npc(h) != null):
			amber_marker.prompt = ""
	if mist_marker != null:
		mist_marker.prompt = amber_invite(h) if _mist_in_reach(h) and not _amber_in_reach(h) else ""
		if mist_marker.prompt != "" and (npc_talk.is_open() or npc_talk._blocked() or npc_talk.nearest_npc(h) != null):
			mist_marker.prompt = ""
	if branch_altar != null:
		var caption: String = "Autel d'armes" if biome_run else "Autel des branches"
		if encounter != BiomeLayout.ALTAR \
				and (not biome_run or (h != null and h.data != null and h.data.hero_id == BranchAltar.HERO)) \
				and branch_altar.in_reach(h) and not npc_talk.is_open() and not npc_talk._blocked():
			var next := _altar_next()
			var action: String = ProgressDefs.PATHS[next]["label"] if next != &"" else "examiner"
			caption = "%s · %s" % [InputHints.key(&"interact"), action]
		branch_altar.set_caption(caption)
	hud.hero = h
	hud.partner = null if organica_mirror_active() else hero_for_slot(
		NetSync.GUEST_SLOT if local_slot == NetSync.HOST_SLOT else NetSync.HOST_SLOT)
	hud.gate_hint = gate_hint if gate_hint != "" or host_line == "" or net.guest_connected() else host_line
	if hud.gate_hint.is_empty():
		hud.gate_hint = _organica_gate_invite(h)
	hud.run_info = run
	hud.corruption_text = ""
	if (biome_run or (_is_remote_view() and run.has("biome"))) and sector_def().get("kind", "") == "route":
		hud.corruption_text = "Corruption %d/%d" % [run_corruption(), RUN_CORRUPTION_MAX]
	if coop_biomes_active and encounter != SectorDefs.START and not _client_loading:
		var wallet := coop_gold_view(local_slot)
		var gold_text := "Or d’expédition %d" % wallet.x
		if wallet.y > 0:
			gold_text += " · Votre part du nettoyage +%d" % wallet.y
		hud.corruption_text += ("\n" if hud.corruption_text != "" else "") + gold_text
	if _is_remote_view() and encounter == SectorDefs.START and not _client_loading and _cb16_client_preserved_gold >= 0:
		hud.corruption_text = "Or conservé de la dernière expédition quittée : %d (non dépensable ici)" % _cb16_client_preserved_gold
	hud.ping_ms = net.rtt_ms if net.is_client() else -1.0
	for g: SectorGate in gates:
		g.request_visual_redraw()


func _offer_organica_recovery_menu() -> void:
	var host := hero_for_slot(NetSync.HOST_SLOT)
	if not organica_split_checkpoint_protected() or host == null or not host.is_dead():
		return
	_open_pause(false)
	pause_menu.open_menu_confirmation()


func _on_hero_died(defeat_text: String = "Équipe à terre") -> void:
	if coop_rescue_waiting():
		return
	if organica_split_checkpoint_protected():
		var host := hero_for_slot(NetSync.HOST_SLOT)
		if host != null and host.is_dead():
			hud.banner = "Hôte à terre : reviens au menu pour reprendre au dernier seuil commun."
			_offer_organica_recovery_menu.call_deferred()
		elif organica_mirror_active() or _organica_mirror_reunion_pending:
			var guest := hero_for_slot(NetSync.GUEST_SLOT)
			if guest != null and guest.is_dead():
				hud.banner = ORGANICA_MIRROR_GUEST_DOWN_HINT
				_organica_mirror_banner = "Tu es à terre dans une salle séparée. L’hôte peut reprendre au dernier seuil commun."
		else:
			hud.banner = "Héros à terre dans l’essai séparé. Le dernier seuil commun est conservé."
		return
	if (_resolved and not _room_won) or _is_remote_view() or (encounter == BiomeLayout.FINAL_ROOM and _final_confirmed(run)):
		return
	for h: Hero in present_heroes():
		if not h.is_dead():
			return  # Il reste quelqu'un debout : réanimation possible.
	hud.banner = defeat_text
	_final_pending = false
	Sfx.play(&"defeat")
	_room_won = false
	_record_outcome("defeat")
	# Revue J6 : tuer le jeu pendant « Équipe à terre » ne doit pas effacer l'échec.
	if _is_expedition_sector() and encounter != SectorDefs.START:
		_fallen_this_run.clear()
		for h: Hero in heroes.values():
			if h.is_dead() and not h.member.is_empty():
				var entry := h.member.duplicate()
				entry.merge({"slot": h.player_slot, "expedition": world.expeditions_started,
					"sector": String(encounter), "cause": String(h.fall_cause)}, true)
				_fallen_this_run.append(entry)
		_patch_recovery(func(s: Dictionary) -> void:
			s["failed"] = true
			s["fallen_this_run"] = _fallen_this_run.duplicate(true), true)
	if auto_respawn:
		_respawn_timer = RESPAWN_DELAY


## Rencontre d'essai : réemploie le combat du Ferrailleur dans la cave des remparts.
func _spawn_cretes_secret_boss() -> void:
	var guardian := Bestiary.create(&"mini_boss_puits")
	if guardian == null:
		return
	guardian.position = Vector2(360, 336)  # Sol plein de la deuxième terrasse de la cave.
	guardian.defeated.connect(_on_cretes_secret_boss_defeated)
	actors.add_child(guardian)


func _on_cretes_secret_boss_defeated(enemy: Enemy) -> void:
	if not (_solo_biome_rooms() or (coop_biomes_active and net.is_host())) or not biome_run or encounter != BiomeLayout.CRETES_CAVE \
			or not is_instance_valid(enemy) or enemy.get_parent() != actors or enemy.is_queued_for_deletion():
		return
	var victories: Variant = run.get(WorldGraph.SECRET_VICTORIES, [])
	if not victories is Array:
		victories = []
	if WorldGraph.has_secret_victory(run, WorldGraph.CRETES_SECRET_BOSS):
		return
	victories.append(String(WorldGraph.CRETES_SECRET_BOSS))
	run[WorldGraph.SECRET_VICTORIES] = victories
	if coop_biomes_active and net.is_host():
		_award_kill(enemy)
	hud.banner = "Une route secrète apparaît sur la carte du monde."


## Refonte : mini-boss FACULTATIF du biome. Il ne compte pas pour ouvrir la sortie (on peut l'éviter).
## Le vaincre donne l'âme de ce biome pour la quête de la Faucheuse (une seule fois par profil).
func _spawn_biome_miniboss(pos: Vector2) -> void:
	var biome := StringName(String(run.get("biome", "")))
	var kind: StringName = WorldGraph.biome(biome).get("mini_boss_id", &"")
	if kind == &"" or not ResourceLoader.exists(Bestiary.script_path(kind)):
		return
	var mb: Beast = Bestiary.create(kind)
	if mb == null:
		return
	mb.position = pos
	actors.add_child(mb)
	mb.defeated.connect(_on_biome_miniboss_defeated.bind(biome, kind))
	biome_miniboss = mb
	hud.banner = "Un mini-boss facultatif garde ce secteur : une âme pour la quête de la Faucheuse"


func _on_biome_miniboss_defeated(enemy: Enemy, biome: StringName, kind: StringName) -> void:
	_record_room_enemy_defeat(enemy)
	biome_miniboss = null
	Sfx.play(&"victory")
	if coop_biomes_active and net.is_host():
		_award_kill(enemy)
		var last_slot := enemy.last_hero_hit_slot
		# Un projectile lancé avant la coupure peut finir le mini-boss après
		# le départ ; la place réservée n'est pas une présence au moment du gain.
		if last_slot == NetSync.GUEST_SLOT and (not net.guest_connected() or _coop_c1_reward_excluded(last_slot)):
			return
		var recipient := net.coop_reward_recipient(last_slot)
		if not recipient.is_empty():
			var id := "%s:%s:ame:%s" % [_coop_reward_expedition(), last_slot, biome]
			var batch := {recipient: {id: {"soul_biome": biome, "soul_boss": kind}}}
			if not net.queue_coop_profile_rewards(batch):
				_merge_coop_threshold_rewards(batch)
				_patch_coop_threshold_rewards()
		return
	var fresh: bool = profile != null and profile.record_soul(biome, kind)
	var saved := true
	if fresh and profile_path != "":
		# L’âme survit immédiatement. Les gains du combat suivent l’état des ennemis
		# au seuil suivant, puis rejoignent le profil lors de la clôture.
		var persisted := SaveStore.read(profile_path, PlayerProfile.KIND)
		if persisted.is_empty():
			saved = false
		else:
			persisted["reaper_quest"] = profile.reaper_quest.duplicate(true)
			saved = _write_profile_record(persisted, true) and SaveStore.last_warning == ""
	var n: int = profile.souls_count() if profile != null else 0
	hud.banner = ("Âme gagnée pour la quête de la Faucheuse (%d/3)" % n) if fresh else "Mini-boss vaincu (âme déjà gagnée)"
	if not saved:
		# L'âme reste en mémoire et sera réécrite à la prochaine sauvegarde du profil (fin d'expédition).
		hud.banner += "\nAttention : le profil n'a pas pu être écrit, nouvel essai au retour au refuge"
	session_note("mini-boss %s vaincu (%s)" % [kind, "nouvelle âme" if fresh else "âme déjà gagnée"])


## Le poste identifie l'ennemi créé par le chargement, pas sa position mouvante
## au moment de la mort. L'ordinal distingue aussi deux mêmes corps superposés.
func _bind_enemy_defeat(enemy: Enemy) -> void:
	if net.is_host() and not biome_run:
		enemy.set_meta(LEGACY_REWARD_POST,
			"%s:%d:%s" % [enemy.net_type(), _legacy_reward_spawn_ordinal, var_to_str(enemy.position)])
		_legacy_reward_spawn_ordinal += 1
	enemy.defeated.connect(_on_enemy_defeated)


func _on_enemy_defeated(enemy: Enemy) -> void:
	if not enemy.is_inside_tree() or enemy.get_parent() != actors:
		return
	_record_room_enemy_defeat(enemy)
	if encounter not in [SectorDefs.GEOLIER_TEST, BiomeLayout.FINAL_ROOM]:
		_award_kill(enemy)
	Servant.register_corpse(enemy)  # V3.3 : la Faucheuse pourra le relever
	_remaining -= 1
	# Une rencontre déjà perdue ne peut plus être gagnée (ex. zone du Mage qui explose après le wipe).
	if _remaining > 0 or _resolved:
		return
	if encounter == BiomeLayout.FINAL_ROOM:
		if is_instance_valid(enemy) and enemy is BossVeilleur and enemy == tier_boss:
			(tier_boss as BossVeilleur)._zones.clear()
			_final_pending = true
		return
	# Victoire d'équipe : les héros à terre sont relevés et chacun est crédité.
	for h: Hero in present_heroes():
		if h.is_dead():
			h.revive_in_place()
	_room_won = _room_entry != ""
	if _room_returns():
		BiomeRoomState.edit(run, encounter)["cleared"] = true
	var kind: String = sector_def()["kind"]
	var corruption_gain := Vector2i.ZERO
	if kind == "route" and biome_run:
		corruption_gain = _credit_route_corruption()
	var outcome := _record_outcome("victory")
	var names: Array[String] = []
	for slot: int in outcome["slots"]:
		names.append("J%d" % slot)
	for g: SectorGate in gates:
		if g.data["requires_clear"]:
			g.is_open = true
	if kind == "lair" and biome_run:
		# Nouveau déroulé : boss du biome vaincu. Aucun palier, aucune communauté, aucune technique de chef.
		Sfx.play(&"victory")
		run["biome_boss_defeated"] = String(run.get("boss_id", ""))
		session_note("boss du biome vaincu (%s)" % String(run.get("biome", "")))
		match encounter:
			BiomeLayout.BOSS: hud.banner = "Geôlier vaincu ! La sortie des Puits est ouverte"
			BiomeLayout.CRETES_BOSS: hud.banner = "Souverain vaincu ! La sortie des Crêtes est ouverte"
			BiomeLayout.FORET_BOSS: hud.banner = "Esprit vaincu ! La sortie de la Forêt est ouverte"
			_: hud.banner = "Boss vaincu ! Fin du contenu disponible — le retour au refuge est ouvert"
		_spawn_boss_relics(StringName(String(run.get("boss_id", ""))), Vector2(70 + 60, 320))
	elif kind == "lair":
		world.record_tier_boss_victory()
		Sfx.play(&"victory")
		session_note("chef vaincu (%s) — palier 1 franchi" % String(run.get("boss_faction", "")))
		var who: String = "le chef"
		if enemy is TierBoss:
			var tb := enemy as TierBoss
			world.record_chief_defeat(tb.faction)
			if NetSync.GUEST_SLOT in outcome["slots"]:
				# La victoire débloque la technique pour chaque joueur crédité, même si
				# l’hôte possédait déjà celle de ce chef.
				net.grant_guest_techniques(TechniqueDefs.unlocked_by_chief(tb.faction))
			run["chief_defeated"] = String(tb.faction)
			who = "le " + WorldState.chief_label(tb.faction)
		# Défaite non canonique (retraite) ; fin du contenu actuel : palier franchi, retour
		# provisoire — JAMAIS « expédition réussie ».
		hud.banner = "Palier 1 franchi (provisoire) — %s bat en retraite, retour ouvert" % who
		if enemy is Geolier:
			_spawn_boss_relics(&"boss_geolier", Vector2(130, 320))
		else:
			_spawn_rewards(Vector2(130, 320))  # récompenses individuelles du chef des Crêtes
	elif kind == "test":
		if encounter == SectorDefs.GEOLIER_TEST:
			_spawn_boss_relics(&"boss_geolier", Vector2(130, 320))
		hud.banner = "Victoire d'équipe (%s) — 1 / 2 / 3 pour recommencer" % " + ".join(names) if heroes.size() > 1 else "Rencontre terminée — 1 / 2 / 3 pour recommencer"
	else:
		hud.banner = "Secteur dégagé"
		if corruption_gain.x > 0:
			hud.banner += " · Corruption +%d" % corruption_gain.x
		if corruption_gain.y > 0 and not coop_biomes_active:
			hud.banner += " · +%d or d’expédition" % corruption_gain.y
		if kind == "route" and not gates.is_empty():
			# Combat important (secteur de route nettoyé) : une récompense par joueur, près de la sortie.
			var foot := RunGraph.gate_foot(gates[0].data)
			var anchor := foot + Vector2(-50.0 if foot.x > float(sector_def()["width"]) / 2.0 else 50.0, 0)
			if encounter == BiomeLayout.DESCENTE or coop_biomes_active:
				var def: Dictionary = sector_def()
				var spot := NpcPlacer.find_spot(def, anchor.x, foot.y, 0.0, float(def["width"]), [],
					INF, NpcPlacer.ENTRY_MARGIN, false)
				anchor = spot if NpcPlacer.valid(spot) else foot
			_spawn_rewards(anchor, true, _route_reward_elite)
			_offer_upgrades(foot + Vector2(-110.0 if foot.x > float(sector_def()["width"]) / 2.0 else 110.0, 0))
			if (encounter != BiomeLayout.DESCENTE or not _layout_has_altar()) \
					and not (coop_biomes_active and encounter == BiomeLayout.CACHOT):
				_spawn_branch_altar()
			if String(run.get("horde_sector", "")) == String(encounter):
				run["horde_sector"] = ""
				hud.banner = "Horde vaincue : +%d essence" % HORDE_ESSENCE
				for slot: int in heroes.keys():
					var hh := hero_for_slot(slot)
					if hh != null and hh.data != null:
						award(slot, hh.data.hero_id, 0, 0, HORDE_ESSENCE, {}, "horde")
	encounter_cleared.emit(encounter)


func _final_encounter_id(state: Dictionary) -> StringName:
	var number: Variant = state.get("expedition", 0)
	return StringName("retenue:%d" % (number if number is int else 0))


func _final_confirmed(state: Dictionary) -> bool:
	if not state.has("final_flow"):
		return false
	var flow := RunFlow.from_dict(state.get("final_flow", {}))
	var receipt: Dictionary = flow.to_dict()
	var id := _final_encounter_id(state)
	var expected: RunFlow.State = RunFlow.State.HAUTCREUX_FRANCHI if WorldGraph.extended_enabled(state) \
		else RunFlow.State.VICTOIRE_FINALE
	return flow.state == expected and receipt.get("boss_id", "") == String(WorldGraph.FINAL_ID) \
		and receipt.get("encounter_id", "") == String(id) and String(id) in receipt.get("credited_encounters", [])


func _final_guest_rewards() -> Dictionary:
	if not coop_biomes_active or not net.is_host() or not heroes.has(NetSync.GUEST_SLOT):
		return {}
	var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
	if recipient.is_empty():
		return {}
	var receipt := "%s:retenue" % _coop_reward_expedition()
	return {recipient: {receipt: {"retenue_note": true}}}


func _new_final_flow() -> RunFlow:
	var flow := RunFlow.new()
	flow.prepare()
	flow.explore()
	flow.enter_boss(WorldGraph.FINAL_ID, _final_encounter_id(run))
	return flow


func _confirm_final_victory() -> bool:
	if encounter != BiomeLayout.FINAL_ROOM or not _final_pending or _final_confirmed(run):
		return false
	var flow := RunFlow.from_dict(run.get("final_flow", {}))
	if flow.state == RunFlow.State.REFUGE:
		flow = _new_final_flow()
	var id := _final_encounter_id(run)
	if not (flow.defeat_boss(id, WorldGraph.extended_enabled(run)) and flow.credit_reward(id)):
		return false
	var final_flow: Dictionary = flow.to_dict()
	var guest_rewards := _final_guest_rewards()
	if not save_dir.is_empty():
		var path := SaveStore.recovery_path(save_dir)
		if not _final_web_write:
			var snap := SaveStore.read(path, "reprise")
			if snap.get("failed", false) == true or snap.get("sector", "") != encounter \
					or snap.get("sector_version", 0) != sector_version or not snap.has("biome_layout"):
				_note_save_problem("Victoire en attente. Le point de reprise de la Retenue est indisponible.")
				return false
			if WorldGraph.extended_enabled(run):
				snap["run"] = run.duplicate(true)
				snap["run"]["biome_boss_defeated"] = String(WorldGraph.FINAL_ID)
				BiomeRoomState.edit(snap["run"], encounter)["cleared"] = true
				snap["world"] = world.to_dict()
				for slot: int in heroes:
					var h := hero_for_slot(slot)
					if is_instance_valid(h) and not h.is_dead():
						snap["heroes"][slot] = hero_snapshot(h)
			snap["run"]["final_flow"] = final_flow
			var pending: Dictionary = snap.get_or_add("coop_threshold_rewards", {})
			for recipient: String in guest_rewards:
				var batch: Dictionary = pending.get_or_add(recipient, {})
				batch.merge(guest_rewards[recipient])
			if not SaveStore.write(path, "reprise", snap, true):
				_note_save_problem("Victoire en attente. Le point de reprise n’a pas pu être écrit.")
				return false
			if SaveStore.last_warning != "":
				_note_save_problem(SaveStore.last_warning)
			_final_web_write = OS.has_feature("web") and save_dir.begins_with("user://")
		if _final_web_write:
			var status := SaveStore.web_recovery_status(path)
			if status == "pending":
				return false
			_final_web_write = false
			if status != "confirmed":
				_note_save_problem("Victoire en attente de confirmation du navigateur.")
				return false
	run["final_flow"] = final_flow
	run["biome_boss_defeated"] = String(WorldGraph.FINAL_ID)
	_merge_coop_threshold_rewards(guest_rewards)
	_final_pending = false
	_room_won = true
	BiomeRoomState.edit(run, encounter)["cleared"] = true
	if not coop_biomes_active:
		for h: Hero in present_heroes():
			if h.is_dead():
				h.revive_in_place()
	_record_outcome("victory")
	for gate: SectorGate in gates:
		gate.is_open = true
	Sfx.play(&"victory")
	hud.banner = "Le Veilleur s’est immobilisé. L’eau passe vers l’aval."
	_final_delay = 2.0
	encounter_cleared.emit(encounter)
	return true


func _record_extended_retenue_note() -> void:
	profile.retenue_note = true
	world.record_discovery("releve_retenue")
	if profile_path.is_empty():
		return
	# Le reçu permet de réparer la note sans enregistrer les gains temporaires du profil.
	var stored: Dictionary = SaveStore.read(profile_path, PlayerProfile.KIND)
	if not stored.is_empty() and stored.get("retenue_note", false) != true:
		stored["retenue_note"] = true
		if not _write_profile_record(stored, true):
			_note_save_problem("Relevé de la Retenue en attente dans le point de reprise.")


func _step_final_victory(delta: float) -> void:
	if _final_pending:
		var team := present_heroes()
		if not team.any(func(h: Hero) -> bool: return not h.is_dead()):
			_on_hero_died()
			return
		_final_delay -= delta
		if _final_delay <= 0.0 and not _confirm_final_victory():
			_final_delay = 0.5
		return
	if _final_delay < 0.0:
		if WorldGraph.extended_enabled(run):
			if not is_instance_valid(hud.report_panel):
				_process_gates(delta)
			return
		if coop_biomes_active and not is_instance_valid(hud.final_carton):
			if net.guest_connected():
				_process_gates(delta)
			else:
				_return_from_final()
		return
	_final_delay -= delta
	if _final_delay > 0.0:
		return
	_final_delay = -1.0
	if WorldGraph.extended_enabled(run):
		var new_note: bool = not profile.retenue_note
		hud.banner = "Empruntez la sortie vers Organica."
		_record_extended_retenue_note()
		hud.show_report(ExpeditionReport.build("hautcreux_intermediaire", {"new_retenue_note": new_note}))
		return
	if not profile.retenue_note:
		var carton := hud.show_final_carton()
		if not coop_biomes_active:
			carton.closed.connect(func() -> void: _return_from_final.call_deferred(), CONNECT_ONE_SHOT)
	elif not coop_biomes_active:
		_return_from_final()


func _return_from_final() -> void:
	if encounter != BiomeLayout.FINAL_ROOM or WorldGraph.extended_enabled(run) or not _final_confirmed(run):
		return
	if coop_biomes_active and net.guest_connected() and not _coop_gate_in_progress:
		return
	_arrival_reason = WorldState.HAUTCREUX_TRAVERSE
	load_sector(SectorDefs.START, "home")


func run_corruption() -> int:
	var score: Variant = run.get("corruption", 0)
	return clampi(score, 0, RUN_CORRUPTION_MAX) if score is int else 0


## Renvoie les points de corruption et les pièces crédités par le nettoyage.
func _credit_route_corruption() -> Vector2i:
	if _is_remote_view():
		return Vector2i.ZERO
	var cleared_value: Variant = run.get("corruption_cleared", {})
	var cleared: Dictionary = cleared_value if cleared_value is Dictionary else {}
	var sector := String(encounter)
	var first_clear := not cleared.has(sector)
	var paid := _corruption_paid()
	var reward_key := _biome_route_key(encounter)
	var gold := CORRUPTION_ROUTE_GOLD if _route_corruption_target and not _route_gold_paid() else 0
	var host_only := _coop_c1_reward_excluded(NetSync.GUEST_SLOT)
	if not first_clear and gold == 0:
		return Vector2i.ZERO
	var previous := run_corruption()
	var total := previous
	if first_clear:
		cleared[sector] = true
		run["corruption_cleared"] = cleared
		total = mini(previous + RUN_CORRUPTION_STEP, RUN_CORRUPTION_MAX)
		run["corruption"] = total
	if gold > 0:
		if coop_biomes_active:
			BiomeRoomState.credit_coop_clear(run, reward_key, gold, host_only)
		else:
			paid[reward_key] = true
			run[CORRUPTION_PAID] = paid
			run["biome_gold"] = int(run.get("biome_gold", 0)) + gold
	# Le point d'entrée conserve sa géométrie, ses achats et son or ordinaire.
	# Le reçu et son delta d'or sont enregistrés dans la même écriture.
	_patch_recovery(func(snap: Dictionary) -> void:
		var saved_sector: Variant = snap.get("sector", "")
		var saved_version: Variant = snap.get("sector_version", -1)
		var saved_run: Variant = snap.get("run", {})
		var expedition: Variant = run.get("expedition", 0)
		if (recovery_flow(snap) == "biomes" and (saved_sector is String or saved_sector is StringName) and
				StringName(saved_sector) == encounter and saved_version is int and
				saved_version == sector_version and saved_run is Dictionary):
			var saved_expedition: Variant = saved_run.get("expedition", -1)
			if saved_expedition is not int or expedition is not int or saved_expedition != expedition:
				return
			saved_run["corruption"] = total
			saved_run["corruption_cleared"] = cleared.duplicate()
			if gold > 0:
				if coop_biomes_active:
					BiomeRoomState.credit_coop_clear(saved_run, reward_key, gold, host_only)
					return
				var saved_paid: Variant = saved_run.get(CORRUPTION_PAID, {})
				if saved_paid is Dictionary and saved_paid.has(reward_key):
					return
				var saved_gold: Variant = saved_run.get("biome_gold", 0)
				saved_run["biome_gold"] = (saved_gold if saved_gold is int else 0) + gold
				saved_run[CORRUPTION_PAID] = paid.duplicate(), false, coop_biomes_active and gold > 0)
	return Vector2i(total - previous, gold)


## Récompenses INDIVIDUELLES d'un combat important (J5-b) : un piédestal par joueur, offre tirée
## par l'hôte (graine d'expédition), sans correction de malchance ; seuls les objets utilisables
## par ce héros et non déjà portés sont éligibles (proposition pour le point [O] du cahier).
func _spawn_rewards(anchor: Vector2, reseed: bool = true, elite: StringName = &"") -> void:
	if _is_remote_view():
		return
	if reseed:
		loot_rng.seed = hash([world.expeditions_started, String(encounter), sector_version])
	var slots: Array = heroes.keys()
	slots.sort()
	var i: int = 0
	for slot: int in slots:
		var h := hero_for_slot(slot)
		if _coop_c1_reward_excluded(slot) or h == null:
			continue
		var offer := roll_offer(h, elite)
		if offer.is_empty():
			continue
		_add_reward(slot, offer, anchor + Vector2(-30.0 * i, 0))
		i += 1


## Refonte : chaque joueur reçoit la relique propre au boss vaincu (RelicStats, champ boss_id).
## Sans relique pour ce boss (ou déjà portée), on retombe sur le tirage ordinaire.
func _spawn_boss_relics(boss_id: StringName, anchor: Vector2) -> void:
	if _is_remote_view():
		return
	var relic: StringName = &""
	for def: Dictionary in RelicStats.ALL:
		if def.get("boss_id", &"") == boss_id:
			relic = def["id"]
	var slots: Array = heroes.keys()
	slots.sort()
	var i: int = 0
	for slot: int in slots:
		var h := hero_for_slot(slot)
		if _coop_c1_reward_excluded(slot) or h == null:
			continue
		var offer: Dictionary = {"kind": &"bonus", "id": relic}
		if relic == &"" or h.stat_relics.has(relic) or h.stat_relics.size() >= RelicDefs.SLOTS:
			offer = roll_offer(h)
		if offer.is_empty():
			continue
		_add_reward(slot, offer, anchor + Vector2(-30.0 * i, 0))
		i += 1


func _add_reward(slot: int, offer: Dictionary, pos: Vector2) -> void:
	var p := RewardPedestal.new()
	p.setup(slot, offer["kind"], offer["id"])
	p.position = pos
	p.can_grant = _can_grant_altar_weapon if p.offer_kind == &"arme" else _can_grant_reward
	actors.add_child(p)
	p.taken.connect(_on_reward_taken)


func _can_grant_altar_weapon(h: Hero, _id: StringName, _replace_slot: int) -> bool:
	if not is_instance_valid(h) or not biome_run:
		return false
	if coop_biomes_active:
		return net.is_host() and encounter == BiomeLayout.ALTAR and not h.absent \
			and (h.player_slot == NetSync.HOST_SLOT or (net.guest_connected() and not net._guest_gated())) \
			and not BiomeRoomState.altar_taken(BiomeRoomState.read(run, encounter), h.player_slot)
	return net.mode == NetSync.Mode.SOLO and h.player_slot == NetSync.HOST_SLOT and not _weapon_altar_taken


func _legacy_loot_guest(h: Hero) -> bool:
	return net.is_host() and h.player_slot == NetSync.GUEST_SLOT and not net.guest_regional_loot


func _can_grant_reward(h: Hero, id: StringName, replace_slot: int) -> bool:
	if not _legacy_loot_guest(h):
		return true
	# Un ancien client saute les indices inconnus. Lors d'une reprise avec ce client,
	# ses indices affichés peuvent différer de ceux de l'hôte.
	if replace_slot >= 0:
		for equipped: StringName in h.loadout.relics:
			if LOOT_WEIGHTS.REGIONAL.has(equipped):
				return false
	return not LOOT_WEIGHTS.REGIONAL.has(id)


## Tirage d'une offre pour un héros : technique débloquée (30 %) ou relique éligible.
func roll_offer(h: Hero, elite: StringName = &"") -> Dictionary:
	if _is_remote_view():
		return {}
	var techs: Array[StringName] = []
	var legacy_guest := _legacy_loot_guest(h)
	var catalogue := net.guest_techniques if net.is_host() and h.player_slot == NetSync.GUEST_SLOT else world.techniques_unlocked
	for t: StringName in catalogue:
		if TechniqueDefs.ALL[t]["hero"] == h.data.hero_id and h.loadout.technique != t:
			techs.append(t)
	# Revue J6 : jamais deux offres identiques en attente pour le même joueur dans le secteur
	# (ex. trace de l'empreinte puis récompense de nettoyage) — la seconde serait inutilisable.
	var pending: Array[StringName] = []
	for n: Node in actors.get_children():
		var p := n as RewardPedestal
		if p != null and p.owner_slot == h.player_slot and not p.is_taken and not p.is_queued_for_deletion():
			pending.append(p.offer_id)
	techs.assign(techs.filter(func(x: StringName) -> bool: return not pending.has(x)))
	if biome_run:
		return _roll_biome_offer(h, techs, pending)
	var relics: Array[StringName] = []
	var cumulative: Array[int] = []
	var total: int = 0
	for r: StringName in RelicDefs.ORDER:
		if legacy_guest and LOOT_WEIGHTS.REGIONAL.has(r):
			continue
		var weight: int = LOOT_WEIGHTS.weight(encounter, r, elite)
		if weight > 0 and RelicDefs.usable_by(r, h.data.hero_id) and not h.loadout.has(r) and not pending.has(r):
			total += weight
			relics.append(r)
			cumulative.append(total)
	var roll: float = loot_rng.randf()
	if not techs.is_empty() and (relics.is_empty() or roll < 0.3):
		return {"kind": &"technique", "id": techs[loot_rng.randi_range(0, techs.size() - 1)]}
	if relics.is_empty():
		return {}
	var ticket: int = loot_rng.randi_range(0, total - 1)
	for i: int in relics.size():
		if ticket < cumulative[i]:
			return {"kind": &"relic", "id": relics[i]}
	return {}


## Refonte : technique (30 %) ou relique à bonus simple commune, sans rareté ni poids régionaux.
## Les reliques de boss (boss_id) sont réservées à la victoire sur ce boss.
func _roll_biome_offer(h: Hero, techs: Array[StringName], pending: Array[StringName]) -> Dictionary:
	var pool: Array[StringName] = []
	for def: Dictionary in RelicStats.ALL:
		var id: StringName = def["id"]
		if def.has("boss_id") or h.stat_relics.has(id) or pending.has(id):
			continue
		if def["hero"] == &"" or def["hero"] == h.data.hero_id:
			pool.append(id)
	if h.stat_relics.size() >= RelicDefs.SLOTS:
		pool.clear()
	var roll: float = loot_rng.randf()
	if not techs.is_empty() and (pool.is_empty() or roll < 0.3):
		return {"kind": &"technique", "id": techs[loot_rng.randi_range(0, techs.size() - 1)]}
	if pool.is_empty():
		return {}
	return {"kind": &"bonus", "id": pool[loot_rng.randi_range(0, pool.size() - 1)]}


func _on_reward_taken(slot: int, kind: StringName, id: StringName, destroyed: StringName) -> void:
	if guide != null:
		guide.note_reward_taken(slot)
	if kind == &"arme":
		if coop_biomes_active:
			BiomeRoomState.record_altar_take(BiomeRoomState.edit(run, encounter), slot)
		else:
			_weapon_altar_taken = true
			if encounter == BiomeLayout.ALTAR:
				var state := BiomeRoomState.edit(run, encounter)
				state[BiomeRoomState.ALTAR_TAKEN] = true
				state["offers"] = []
		for node: Node in actors.get_children():
			var p := node as RewardPedestal
			if p != null and p.offer_kind == &"arme" and not p.is_taken \
					and (not coop_biomes_active or p.owner_slot == slot):
				p.active = false
				p.queue_free()
		if coop_biomes_active:
			write_recovery(_room_entry)
		var upgrade: Dictionary = WeaponUpgrades.ALL[id]
		hud.banner = "%s — %s" % [upgrade["name"], upgrade["desc"]]
		session_note("amélioration d'arme J%d : %s" % [slot, id])
		return
	if kind == &"bonus":
		var rdef: Dictionary = RelicStats.definition(id)
		hud.banner = "J%d : relique « %s » — %s" % [slot, rdef.get("name", id), rdef.get("desc", "")]
		session_note("relique simple J%d : %s" % [slot, id])
		return
	if kind == &"upgrade":
		_close_upgrade_offer(slot)
		hud.banner = "J%d : amélioration « %s » pour cette expédition" % [slot, ProgressDefs.UPGRADES[id]["label"]]
		session_note("amélioration J%d : %s" % [slot, id])
		return
	var what: String = ("technique " + TechniqueDefs.display_name(id)) if kind == &"technique" else ("relique " + RelicDefs.display_name(id))
	hud.banner = "J%d : %s%s" % [slot, what, (" — %s détruite" % RelicDefs.display_name(destroyed)) if destroyed != &"" else ""]
	session_note("récompense J%d : %s%s" % [slot, what, (" (remplace %s)" % RelicDefs.display_name(destroyed)) if destroyed != &"" else ""])


## Crédit de résultat par joueur : base des futures récompenses individuelles.
## Un joueur à terre ou déconnecté (place réservée) au moment de la victoire est crédité.
func _record_outcome(result: String) -> Dictionary:
	var slots: Array[int] = []
	for slot: int in heroes:
		if hero_for_slot(slot) != null:
			slots.append(slot)
	slots.sort()
	var outcome := {"enc": encounter, "result": result, "slots": slots}
	_resolved = true
	outcomes.append(outcome)
	if outcomes.size() > MAX_OUTCOMES:
		outcomes.pop_front()
	encounter_outcome.emit(outcome)
	return outcome


# --- Sauvegardes (J6) ---------------------------------------------------------------

func _g09_result_for(path: String) -> G09.Result:
	return G09.prepare_native(path, net_config.get("p04_g09", false) == true, save_session_lease)


func _g09_failure_notice(status: G09.Result) -> String:
	var why := ""
	match status:
		G09.Result.UNREADABLE: why = "profil principal illisible ou manquant"
		G09.Result.UNSUPPORTED: why = "version ou ancien rang non reconnu"
		G09.Result.BACKUP_FAILED: why = "impossible de vérifier la copie de sécurité"
		G09.Result.WRITE_FAILED: why = "écriture du nouveau profil impossible"
		G09.Result.LOCK_REQUIRED: why = "verrou de profil indisponible"
	if why.is_empty():
		return ""
	return "Migration G09 reportée : %s. Profil conservé ; pas d’écriture de profil pendant cette partie." % why


## Tous les sites ci-dessous chargent le profil local ; l'hôte ne reçoit que
## le catalogue et les reçus de l'invité, jamais son chemin ni son fichier.
func _load_local_profile(path: String, local_world: Dictionary) -> PlayerProfile:
	if not _g09_attempts.has(path):
		_g09_attempts[path] = _g09_result_for(path)
	g09_profile_result = int(_g09_attempts[path]) as G09.Result
	g09_profile_notice = _g09_failure_notice(g09_profile_result)
	return PlayerProfile.load_or_migrate(path, local_world, not g09_profile_notice.is_empty())


## Profil du joueur local (unité 7) : fichier séparé. Absent : créé depuis le monde relu (migration
## sans perte). Ses techniques sont ajoutées au monde chargé (catalogue personnel conservé d'un monde
## à l'autre). Jamais chez l'invité (son monde est celui de l'hôte).
func _load_profile() -> void:
	profile_path = net_config.get("coop_profile_path", PlayerProfile.path_for(save_dir))
	profile = _load_local_profile(profile_path, world.to_dict() if _world_from_file else {})
	if not g09_profile_notice.is_empty():
		hud.profile_notice = g09_profile_notice
		_startup_save_notice(g09_profile_notice)
	elif profile.archive_blocked:
		_startup_save_notice("Profil : copie de sécurité impossible. Le fichier d’origine est conservé et ne sera pas remplacé.")
	elif profile.origin == "secours":
		_startup_save_notice("Profil chargé depuis sa copie de secours.")
	elif profile.origin == "illisible":
		_startup_save_notice("Profil illisible : fichier archivé. Un profil de remplacement utilise les données disponibles du monde.")
	# Réparation après une panne entre les deux écritures : le monde relu est fusionné dans le profil.
	var repaired: bool = profile.ensure_members()
	if _world_from_file and profile.origin in ["relu", "secours"]:
		repaired = profile.absorb_world(world.to_dict()) or repaired
	repaired = profile.reconcile_members(world) or repaired
	_assign_member(hero)
	_latest_fallen_name = "" if world.fallen_members.is_empty() else String(world.fallen_members[-1].get("name", ""))
	_merge_profile_into_world()
	save_log.append("profil %s%s" % [profile.origin, " (réparé depuis le monde)" if repaired else ""])
	_profile_synced = true
	if profile.origin != "relu" or repaired:
		_profile_synced = _save_profile_version(profile)
		if not _profile_synced and not profile.archive_blocked:
			_note_save_problem("Profil non enregistré (%s)" % SaveStore.last_error)
		elif SaveStore.last_warning != "":
			_note_save_problem("Attention : " + SaveStore.last_warning)


## Union profil -> monde (sans doublon). À refaire après TOUT remplacement du monde (reprise, abandon).
func _merge_profile_into_world() -> void:
	if profile == null:
		return
	for tech: StringName in profile.techniques:
		if not world.techniques_unlocked.has(tech):
			world.techniques_unlocked.append(tech)


## Profil <- monde (techniques débloquées pendant l'expédition), écrit avec la sauvegarde du monde.
func _save_profile() -> bool:
	if profile == null or profile_path == "" or _is_remote_view():
		return true
	profile.add_techniques(world.techniques_unlocked)
	var ok: bool = _save_profile_version(profile)
	save_log.append("profil écrit" if ok else "échec écriture profil : " + SaveStore.last_error)
	if not ok:
		_note_save_problem("SAUVEGARDE DU PROFIL ÉCHOUÉE (%s)" % SaveStore.last_error)
	elif SaveStore.last_warning != "":
		_note_save_problem("Attention : " + SaveStore.last_warning)
	return ok


func _load_world_only() -> void:
	_world_from_file = false
	var path: String = SaveStore.world_path(save_dir)
	var d := SaveStore.read(path, "monde")
	if not d.is_empty():
		world = WorldState.from_dict(d.get("world", {}))
		_world_from_file = true
		save_log.append("monde relu (%s)" % (SaveStore.last_error if SaveStore.last_error != "" else "ok"))
		return
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".illisible")
		hud.banner = "Sauvegarde illisible (%s) : nouveau monde — fichier mis de côté" % SaveStore.last_error
		save_log.append("monde illisible : " + SaveStore.last_error)
	world = WorldState.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	world.world_seed = OrganicaBlockMount.FLESH_PILOT_WORLD_SEED if MainMenu.is_organica_sprite_pilot(net_config) else rng.randi()


func _startup_save_notice(text: String) -> void:
	if not _startup_save_notices.has(text):
		_startup_save_notices.append(text)
		save_log.append("ALERTE : " + text)


func _show_startup_save_notices() -> void:
	for text: String in _startup_save_notices:
		if not hud.banner.contains(text):
			hud.banner += ("\n" if hud.banner != "" else "") + text


## Rend un problème de sauvegarde VISIBLE (bannière du HUD, y compris à l'arrivée au refuge).
func _note_save_problem(text: String) -> void:
	_save_alert = text
	save_log.append("ALERTE : " + text)
	if hud != null:
		hud.banner = text


## Vrai si le monde ET le profil sont écrits (la reprise technique ne s'efface qu'alors).
func _save_world() -> bool:
	if organica_split_checkpoint_protected():
		return false
	if save_dir == "" or _is_remote_view():
		return true
	var closing_rooms := run.has("rooms_visited")
	var ok := SaveStore.write(SaveStore.world_path(save_dir), "monde",
		{"world": world.to_dict(), "saved_at": Time.get_datetime_string_from_system()}, closing_rooms)
	save_log.append("monde écrit" if ok else "échec écriture monde : " + SaveStore.last_error)
	if not ok:
		_note_save_problem("SAUVEGARDE DU MONDE ÉCHOUÉE (%s)" % SaveStore.last_error)
	elif SaveStore.last_warning != "":
		_note_save_problem("Attention : " + SaveStore.last_warning)
	else:
		_save_alert = ""
	# Après la clôture d’une visite de salles, un profil écrit seul rendrait
	# les gains rejouables depuis une reprise que le monde n’a pas encore clôturée.
	if not ok and closing_rooms:
		return false
	var pok: bool = _save_profile()
	return ok and pok


## État d'un héros à l'entrée du secteur (identifiants, jamais d'objets).
func hero_snapshot(h: Hero) -> Dictionary:
	var snapshot: Dictionary = {"hero": h.data.hero_id, "hp": h.health.hp, "z": h.zone_cd.remaining, "d": h.dodge_cd.remaining, "cds": h.extra_cooldowns(),
		"relics": h.loadout.relics.duplicate(), "bonus": h.stat_relics.duplicate(), "tech": h.loadout.technique, "echo": h.echo_count,
		"mastery": h.mastery.snapshot(), "zd": h.zone_cd.duration, "member_seed": h.member.get("seed", -1),
		"souls": h.kit.soul_gauge().snapshot() if h.kit != null and h.kit.soul_gauge() != null else [],
		"ultimate": h.ultimate_snapshot()}
	if biome_run and not h.loadout.weapon_upgrades.is_empty():
		snapshot["weapon_upgrades"] = h.loadout.weapon_upgrades.duplicate()
	if _room_returns() and not h.run_upgrades.is_empty():
		snapshot["run_upgrades"] = h.run_upgrades.duplicate()
	return snapshot


## Applique un état de héros sauvegardé. Données inconnues ou incompatibles ignorées (jamais de
## plantage) ; PV bornés ; aucune relique en double ; équipement réservé à l'autre héros retiré.
func apply_hero_snapshot(h: Hero, s: Dictionary) -> void:
	var data := hero_data_by_id(StringName(String(s.get("hero", ""))))
	if data != null and data != h.data:
		h.data = data
		h.apply_data(data)
	_assign_member(h)
	if h.player_slot == NetSync.GUEST_SLOT:
		var restored := ClanMember.read(h.data.hero_id, s.get("member_seed"))
		if not restored.is_empty():
			h.member = world.living_member(restored)
			guest_members[h.data.hero_id] = h.member["seed"]
	h.loadout.clear()
	var saved_relics: Variant = s.get("relics", [])  # revue ChatGPT : une valeur non tableau ne fait plus planter
	for r: Variant in (saved_relics if saved_relics is Array else []):
		var id := StringName(String(r))
		if RelicDefs.ORDER.has(id) and RelicDefs.usable_by(id, h.data.hero_id):
			h.loadout.add(id)
	var weapons: Variant = s.get("weapon_upgrades", [])
	if biome_run and (net.mode == NetSync.Mode.SOLO or coop_biomes_active) and weapons is Array:
		for upgrade: Variant in weapons:
			if upgrade is String or upgrade is StringName:
				h.loadout.add_weapon_upgrade(StringName(upgrade), h.data.hero_id)
	if _room_returns():
		h.run_upgrades.clear()
		var perks: Variant = s.get("run_upgrades", [])
		if perks is Array:
			for perk: Variant in perks:
				if perk is String or perk is StringName:
					h.add_run_upgrade(StringName(perk))
	h.stat_relics.clear()
	var bonus: Variant = s.get("bonus", [])  # champ facultatif : les anciennes reprises n'en ont pas
	if bonus is Array:
		for b: Variant in bonus:
			if b is String or b is StringName:
				h.add_stat_relic(StringName(b))
	h.refresh_stats()
	var tech := StringName(String(s.get("tech", "")))
	if TechniqueDefs.ALL.has(tech) and TechniqueDefs.ALL[tech]["hero"] == h.data.hero_id:
		h.loadout.technique = tech
	h.health.hp = clampi(int(s.get("hp", h.health.max_hp)), 1, h.health.max_hp)
	h.zone_cd.remaining = maxf(float(s.get("z", 0.0)), 0.0)
	h.dodge_cd.remaining = maxf(float(s.get("d", 0.0)), 0.0)
	h.restore_extra_cooldowns(s.get("cds", []))
	h.restore_ultimate(s.get("ultimate", {}))
	h.echo_count = maxi(int(s.get("echo", 0)), 0)
	h.mastery.restore(s.get("mastery"), h.data.kind == HeroData.Kind.MAGE)
	var souls: Variant = s.get("souls", [])
	if souls is Array and h.kit != null and h.kit.soul_gauge() != null:
		h.kit.soul_gauge().restore(souls)  # champ facultatif : les anciennes reprises n'en ont pas
	h.zone_cd.duration = clampf(float(s.get("zd", h.data.zone_cooldown)), 0.0, h.data.zone_cooldown)


## Point de reprise technique à l'entrée d'un secteur d'expédition (hôte/solo seulement) :
## monde, épisode du conflit, route et chemin, inventaires — tous à CET instant.
func write_recovery(entry: String, confirm_mirror_reunion: bool = false) -> bool:
	var confirmed := confirm_mirror_reunion and _organica_mirror_reunion_pending \
		and _organica_split_awaiting_guest and not organica_split_active() \
		and sector_version == _organica_split_preserved_visit and _coop_team_ready()
	if organica_split_checkpoint_protected() and not confirmed:
		return false  # la dernière reprise commune reste la référence
	if save_dir == "" or _is_remote_view() or not _is_expedition_sector() or encounter == SectorDefs.START:
		return false
	if not expedition_live():
		return false
	if _room_returns() and (organica_block_mount == null or not organica.room_definition(_block_room_for_slot(NetSync.HOST_SLOT)).is_empty()):
		_remember_room_offers()
	var hs: Dictionary = {}
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h != null:
			hs[slot] = hero_snapshot(h)
	var snap: Dictionary = {"sector": encounter, "entry": entry, "sector_version": sector_version,
		"world": world.to_dict(), "conflict": conflict.to_dict() if conflict != null else {}, "run": run.duplicate(true), "heroes": hs,
		"flow": "biomes" if biome_run else "communautes",
		"guest_token": net._guest_token, "guest_earned": net._guest_earned.duplicate(), "mode": String(net_config.get("mode", "solo")),
		"saved_at": Time.get_datetime_string_from_system(), "gen": current_gen.duplicate()}
	if net.is_host() and hs.has(NetSync.GUEST_SLOT):
		snap["guest_faucheuse_unlocked"] = net.guest_faucheuse_unlocked
	if _room_entry != "":
		snap["entry"] = _room_entry
		_organica_recovery(snap)
		if not _block_recovery_record(snap):
			_note_save_problem("Point de reprise du bloc indisponible : aucune position commune sûre. L’ancien seuil est conservé.")
			return false
		var plan := BiomeLayout.regional_plan(StringName(run["biome"]), world.world_seed)
		if encounter == PuitsCloisons.ID:
			# Reprise toujours au sol (dans l'eau de la cuvette), jamais à l'entrée en l'air du conduit.
			snap["entry"] = PuitsCloisons.ENTRY_EAU_NAME
			snap["biome_layout"] = PuitsCloisons.checkpoint(world.world_seed, coop_biomes_active)
			if coop_biomes_active and not _coop_threshold_rewards.is_empty():
				snap["coop_threshold_rewards"] = _coop_threshold_rewards.duplicate(true)
		elif coop_biomes_active:
			snap["biome_layout"] = current_gen.duplicate(true)
			if organica_rooms_on() and snap["sector"] == BiomeLayout.ORGANICA_WAITING:
				var waiting_room := _with_organica_door(BiomeLayout.regional_room_def(BiomeLayout.ORGANICA_WAITING, plan))
				snap["biome_layout"] = _coop_room_identity(BiomeLayout.ORGANICA_WAITING, snap["entry"], waiting_room)
				snap["gen"] = snap["biome_layout"].duplicate(true)
			if not _coop_threshold_rewards.is_empty():
				snap["coop_threshold_rewards"] = _coop_threshold_rewards.duplicate(true)
		elif plan.is_empty():
			snap["biome_layout"] = BiomeLayout.checkpoint(world.world_seed, encounter, _room_entry,
				sector_def(), run["puits_descent"], _room_returns(), _layout_has_secret(),
				int(run.get("puits_layout_version", 0)))
		elif run["biome"] == String(WorldGraph.ORGANICA_ID):
			# Toujours la salle d'attente sans sa porte d'essai : c'est elle que la reprise vérifie.
			var waiting := BiomeLayout.regional_room_def(BiomeLayout.ORGANICA_WAITING, plan)
			snap["biome_layout"] = BiomeLayout.room_checkpoint(world.world_seed, BiomeLayout.ORGANICA_WAITING,
				snap["entry"], waiting, plan)
		else:
			snap["biome_layout"] = BiomeLayout.room_checkpoint(world.world_seed, encounter, _room_entry, sector_def(), plan)
	# P04 · G02 : le reçu en attente est écrit avec le seuil, dans la même opération, puis confirmé seulement si elle réussit.
	# Relecture GPT de Bobby (11/12) : un reçu encore en attente d'accusé du navigateur est recopié dans
	# ce nouveau point de reprise, sinon cette écriture (qui remplace l'attente) l'effacerait.
	var waiting: WorldState = _poulie_web_candidate
	var candidate: WorldState = null
	if waiting != null:
		candidate = WorldState.from_dict(world.to_dict())
		candidate.memory_merge(waiting.world_memory)
	if p04_world_memory and _poulie_crossing and not _poulie_pending.is_empty():
		if candidate == null:
			candidate = WorldState.from_dict(world.to_dict())
		candidate.memory_merge({WorldMemory.ANCHOR_POULIE: _poulie_pending})
	if candidate != null:
		snap["world"] = candidate.to_dict()
	var ok := SaveStore.write(SaveStore.recovery_path(save_dir), "reprise", snap, coop_biomes_active)
	_poulie_web_candidate = waiting if not ok else null  # écriture ratée : l'ancienne attente reste
	if candidate != null and ok:
		if web_save_wait and save_dir.begins_with("user://"):
			_poulie_web_candidate = candidate
		else:
			world.memory_merge(candidate.world_memory)
	if not ok:
		save_log.append("échec écriture reprise : " + SaveStore.last_error)
		_note_save_problem("POINT DE REPRISE NON ENREGISTRÉ (%s)" % SaveStore.last_error)
	elif coop_biomes_active and SaveStore.last_warning != "":
		_note_save_problem("SECOURS DE REPRISE NON ENREGISTRÉ (%s)" % SaveStore.last_warning)
	elif OS.has_feature("web") and save_dir.begins_with("user://"):
		_web_recovery_sector = encounter
	else:
		save_log.append("reprise écrite : %s" % encounter)
	if ok and organica_block_mount != null:
		_block_checkpoint_due = false
		_block_checkpoint_attempts = 0
	if ok and coop_biomes_active and net.queue_coop_profile_rewards(_coop_threshold_rewards):
		_coop_threshold_rewards.clear()
	return ok


func _check_web_recovery() -> void:
	var status := SaveStore.web_recovery_status(SaveStore.recovery_path(save_dir))
	if status == "pending":
		return
	if status == "confirmed":
		save_log.append("reprise écrite : %s" % _web_recovery_sector)
		if _poulie_web_candidate != null:
			world.memory_merge(_poulie_web_candidate.world_memory)
	elif status != "superseded":
		_note_save_problem("POINT DE REPRISE NON CONFIRMÉ PAR LE NAVIGATEUR")
	_poulie_web_candidate = null  # confirmé (fusionné ci-dessus) ou échoué (reçu perdu)
	_web_recovery_sector = &""


func _track_web_defeat(main_written: bool) -> void:
	_web_defeat_main_written = main_written
	_web_defeat_waiting = true
	_note_save_problem(WEB_DEFEAT_WAIT_HINT)
	_check_web_defeat()


func _check_web_defeat() -> void:
	var path := SaveStore.recovery_path(save_dir)
	var principal := SaveStore.web_recovery_status(path) if _web_defeat_main_written else ""
	var receipt := SaveStore.web_recovery_status(path + ".defaite")
	if principal != "confirmed" and receipt != "confirmed":
		if principal == "pending" or receipt == "pending":
			if receipt != "pending":
				SaveStore.retry_web_defeat_sync()
			return
		_note_save_problem(WEB_DEFEAT_ERROR_HINT)
	else:
		save_log.append("défaite confirmée par le navigateur")
		if _save_alert == WEB_DEFEAT_WAIT_HINT:
			_save_alert = ""
		if hud.banner == WEB_DEFEAT_WAIT_HINT:
			hud.banner = "Équipe à terre"
	_web_defeat_waiting = false


func _clear_closed_recovery(closed_run: Dictionary, world_seed: int) -> void:
	var path := SaveStore.recovery_path(save_dir)
	SaveStore.clear(path)
	var expedition: Variant = closed_run.get("expedition")
	var run_id: Variant = closed_run.get(SaveStore.DEFEAT_RUN_ID, "")
	if expedition is int and run_id is String:
		SaveStore.retire_closed_defeat(path, SaveStore.world_path(save_dir), world_seed, expedition, run_id)


## Déroulé d'une reprise : « communautes » (champ absent = ancienne reprise) ou « biomes » ; "" = valeur inconnue.
static func recovery_flow(snap: Dictionary) -> String:
	var f: Variant = snap.get("flow", "communautes")
	if f is String and f in ["communautes", "biomes"]:
		return f
	return ""


## Reprise après une panne de l'hôte : début du dernier secteur, état complet de cette entrée.
## L'invité retrouve sa place (et son héros, ses reliques) en se reconnectant avec son jeton.
func restore_recovery(snap: Dictionary) -> void:
	if snap.has("biome_layout"):
		var problem := _recovery_header_problem(snap)
		if problem == "":
			_open_room_recovery(snap, true)
		elif problem != "perime":
			_note_save_problem("Reprise conservée (%s)." % problem)
		return
	var sector := StringName(String(snap.get("sector", "")))
	if not ENCOUNTERS.has(sector) or not SectorDefs.is_run_sector(sector) or sector == SectorDefs.START:
		abandon_recovery(snap)
		return
	_restore_sector_recovery(snap, sector)


func _restore_sector_recovery(snap: Dictionary, sector: StringName) -> void:
	world = _world_from_recovery(snap)
	_merge_profile_into_world()
	biome_run = recovery_flow(snap) == "biomes"  # anciennes reprises : ancien déroulé
	if net.is_host():
		coop_biomes_active = _is_coop_recovery(snap)
		biome_mode = coop_biomes_active
	if biome_run:
		biome_mode = true  # l'expédition suivante reste dans le nouveau déroulé
	conflict = null if biome_run or (snap.get("conflict", {}) as Dictionary).is_empty() else ConflictState.from_dict(snap["conflict"])
	run = (snap.get("run", {}) as Dictionary).duplicate(true)
	_restore_profile_rewards()
	if biome_run:
		run["corruption"] = run_corruption()
	var pin: Dictionary = snap.get("biome_layout", {})
	if run.get("biome", "") == String(BiomeLayout.PUITS) \
			and pin.get("version", -1) == BiomeLayout.LEGACY_VERSION:
		run["puits_descent"] = MapPool.identity(BiomeLayout.descent_def({}))
	if not run.has("map_mode"):
		# Ancienne reprise : une expédition qui n'a enregistré aucune carte générée reste J7 jusqu'à sa fin.
		run["map_mode"] = "j8" if not (snap.get("gen", {}) as Dictionary).is_empty() else "j7"
	sector_version = int(snap.get("sector_version", 1)) - 1
	var hs: Dictionary = snap.get("heroes", {})
	if hs.has(NetSync.HOST_SLOT):
		apply_hero_snapshot(hero, hs[NetSync.HOST_SLOT])
	# Invité de la session interrompue : héros recréé, absent, place réservée à SON jeton.
	if hs.has(NetSync.GUEST_SLOT) and net.is_host() and NetSync.is_valid_token(String(snap.get("guest_token", ""))):
		var guest_id := StringName(String(hs[NetSync.GUEST_SLOT].get("hero", "mage")))
		# Une ancienne reprise peut déjà contenir une Faucheuse sans ce champ.
		net.guest_faucheuse_unlocked = snap.get("guest_faucheuse_unlocked", guest_id == &"faucheuse") == true
		var g := spawn_guest(guest_id)
		apply_hero_snapshot(g, hs[NetSync.GUEST_SLOT])
		net.reserve_for(String(snap["guest_token"]), snap.get("guest_earned", []))
		g.set_absent(true)
		_guest_roster_received = false
	elif hs.has(NetSync.GUEST_SLOT) and bool(net_config.get("local_guest", false)):
		# Tests hors réseau : deuxième héros local (aucune connexion à réserver).
		apply_hero_snapshot(spawn_guest(StringName(String(hs[NetSync.GUEST_SLOT].get("hero", "mage")))), hs[NetSync.GUEST_SLOT])
	# J8 : même géométrie qu'avant la panne (tentative enregistrée, reconstruite sans revalider).
	_forced_gen = {} if _is_coop_recovery(snap) else (snap.get("gen", {}) as Dictionary).duplicate()
	if sector == BiomeLayout.FINAL_ROOM and _final_confirmed(run) and not WorldGraph.extended_enabled(run):
		_arrival_reason = WorldState.HAUTCREUX_TRAVERSE
		load_sector(SectorDefs.START, "home")
		return
	_restoring = true
	var position_check := _block_recovery_inspect(snap)
	if position_check.get("status") == "ok":
		var slots: Dictionary = position_check["slots"]
		var room: int = slots[NetSync.HOST_SLOT]["room"]
		load_sector(StringName("organica_%d" % room), "arrival", {}, true)
		if _restore_block_recovery(position_check):
			sector = encounter
		else:
			_restoring = false
			net.close()
			_organica_web_back_to_menu(BLOCK_RECOVERY_UNSAFE)
			return
	else:
		load_sector(sector, String(snap.get("entry", "")))
	_restoring = false
	for slot: int in hs:
		var h := hero_for_slot(slot)
		if h != null:
			apply_hero_snapshot(h, hs[slot])
	recovered_from = {"sector": sector, "entry": snap.get("entry", ""), "saved_at": snap.get("saved_at", "")}
	var title: String = sector_def()["title"] if snap.has("biome_layout") else ENCOUNTERS[sector]["title"]
	hud.banner = ("Reprise : position sûre dans « %s »" if position_check.get("status") == "ok"
		else "Reprise technique : début du secteur « %s »") % title
	if _corruption_arrival != "":
		hud.banner += " · " + _corruption_arrival
	if _resume_warning != "":
		hud.banner += "\n" + _resume_warning
		_resume_warning = ""
	if sector == BiomeLayout.ORGANICA_WAITING and not _is_organica_web_trial():
		_record_extended_retenue_note()
	_show_startup_save_notices()
	save_log.append("reprise restaurée : %s" % sector)
	_enforce_hero_locks()  # une reprise ne rend jamais une Faucheuse non débloquée


func _world_from_recovery(snap: Dictionary) -> WorldState:
	var resumed := WorldState.from_dict(snap.get("world", {}))
	if resumed.world_seed == world.world_seed:
		# Le relevé est monotone et peut avoir été écrit au Refuge après ce point de reprise.
		var merged := resumed.to_dict()
		merged["amber_progress"] = resumed.amber_progress | world.amber_progress
		merged["mist_progress"] = resumed.mist_progress | world.mist_progress
		merged["fallen_members"].append_array(world.fallen_members)
		var rebuilt := WorldState.from_dict(merged)
		rebuilt.memory_merge(world.world_memory)  # P04 · G02 : le registre ne baisse jamais
		return rebuilt
	return resumed


func _restore_profile_rewards() -> void:
	var key := PlayerProfile.expedition_key(world.world_seed, int(run.get("expedition", world.expeditions_started)))
	if not profile.counted.has(key):
		profile.apply_expedition_rewards(run.get("profile_rewards", []))


## Reprise refusée : l'expédition interrompue compte comme un ÉCHEC, avec ses conséquences (le
## monde du point de reprise, l'épisode résolu hors présence). Jamais un moyen d'effacer une
## expédition qui tourne mal. `reason` = "echec" si l'équipe était déjà à terre.
static func _terminal_recovery_reason(snap: Dictionary) -> String:
	return "abandon" if snap.get("rescue_abandon") == true else "echec"


func abandon_recovery(snap: Dictionary, reason: String = "abandon") -> void:
	world = _world_from_recovery(snap)
	_merge_profile_into_world()
	biome_run = recovery_flow(snap) == "biomes"
	if not bool(net_config.get("close_room_recovery", false)):
		biome_mode = biome_mode or biome_run
	conflict = null if biome_run or (snap.get("conflict", {}) as Dictionary).is_empty() else ConflictState.from_dict(snap["conflict"])
	run = (snap["run"] as Dictionary).duplicate(true)
	_restore_profile_rewards()
	if reason == "echec":
		_fallen_this_run.assign(WorldState._dicts(snap.get("fallen_this_run")))
		if _fallen_this_run.is_empty():
			var snapshots: Dictionary = snap.get("heroes", {})
			if snapshots.has(NetSync.HOST_SLOT):
				apply_hero_snapshot(hero, snapshots[NetSync.HOST_SLOT])
			var entry := hero.member.duplicate()
			entry.merge({"slot": NetSync.HOST_SLOT, "expedition": world.expeditions_started,
				"sector": String(snap["sector"]), "cause": "chute de l'équipe"}, true)
			_fallen_this_run.append(entry)
	_arrival_reason = reason
	if snap.get("rescue_abandon") == true and reason == "abandon":
		_voluntary_quit = true
	save_log.append("reprise abandonnée (%s)" % reason)
	if _is_organica_web_trial():
		_start_organica_web_trial("Essai précédent terminé. Nouvel essai : franchis la porte.")
	else:
		load_sector(SectorDefs.START)


## Point de reprise utilisable ? "" = oui ; "perime" = expédition déjà conclue au refuge ; sinon
## description du défaut (données manquantes ou de mauvais type : jamais de plantage).
func recovery_problem(snap: Dictionary) -> String:
	var problem := _recovery_header_problem(snap)
	if problem == "" and snap.has("biome_layout") and not bool(snap.get("failed", false)):
		return _room_recovery_problem(snap)
	return problem


func _recovery_header_problem(snap: Dictionary) -> String:
	var position_check := _block_recovery_inspect(snap)
	if position_check.get("status") == "blocked":
		return position_check["reason"]
	for key: String in ["world", "conflict", "run", "heroes"]:
		if not (snap.get(key, null) is Dictionary):
			return "donnée « %s » manquante ou invalide" % key
	var sector: Variant = snap.get("sector", "")
	var room_format: bool = snap.has("biome_layout")
	if room_format and not snap.get("failed", false) is bool:
		return "état de défaite invalide"
	if not (sector is StringName or sector is String):
		return "secteur invalide"
	var id := StringName(sector)
	if not room_format and (not ENCOUNTERS.has(id) or not SectorDefs.is_run_sector(id) or id == SectorDefs.START):
		return "secteur invalide"
	var flow: String = recovery_flow(snap)
	if flow == "":
		return "déroulé inconnu"
	var close_rooms := room_format and bool(net_config.get("close_room_recovery", false))
	var coop := _is_coop_recovery(snap)
	var saved_run: Dictionary = snap["run"]
	if saved_run.has(P04Troncon.RUN_FIELD) and (saved_run[P04Troncon.RUN_FIELD] != P04Troncon.PILOT_ID
			or not room_format or (not _is_g04_duo_host() if coop else not _is_p04_g04_trial())):
		return "reprise réservée au tronçon G04"
	if saved_run.has(WorldGraph.EXTENDED_FIELD) and (not WorldGraph.extended_enabled(saved_run)
			or (coop and not organica_rooms) or not room_format):
		return "version du parcours étendu indisponible"
	if coop and ((not coop_biomes_active and not close_rooms) or flow != "biomes" or snap.get("mode", "") != "host"):
		return "reprise réservée à l’hôte coop"
	if room_format and not coop and not _solo_biome_rooms() and not close_rooms:
		return "salles des biomes indisponibles"
	if room_format and not coop and (flow != "biomes" or not snap.get("mode", "solo") is String
			or snap.get("mode", "solo") != "solo"):
		return "reprise de salle réservée au solo sans communautés"
	if flow == "biomes" and not coop and String(net_config.get("mode", "solo")) != "solo" and not close_rooms:
		return "reprise sans communautés : solo seulement"
	if flow == "biomes":
		# Nouveau déroulé : jamais d'épisode de conflit, jamais le carrefour des communautés.
		if not (snap["conflict"] as Dictionary).is_empty():
			return "épisode du conflit dans une reprise sans communautés"
		if StringName(String(sector)) == SectorDefs.CONVERGENCE:
			return "carrefour dans une reprise sans communautés"
	elif not ConflictState.is_valid_dict(snap["conflict"]):
		return "épisode du conflit invalide"
	for slot: Variant in snap["heroes"]:
		if not (slot is int) or not (snap["heroes"][slot] is Dictionary):
			return "état de héros invalide"
	if coop:
		var pending: Variant = snap.get("coop_threshold_rewards", {})
		if not pending is Dictionary:
			return "gains en attente invalides"
		for recipient: Variant in pending:
			if not recipient is String or not pending[recipient] is Dictionary:
				return "gains en attente invalides"
	if coop:
		var token: Variant = snap.get("guest_token", "")
		var place_valid: bool = snap["heroes"].has(NetSync.GUEST_SLOT) and token is String and NetSync.is_valid_token(token)
		# Une place libérée n'empêche pas la reprise versionnée de l'hôte.
		# Un jeton orphelin et toutes les anciennes reprises restent refusés.
		var lone_block: bool = position_check.get("status", "") == "ok" and not snap["heroes"].has(NetSync.GUEST_SLOT) \
			and token is String and token == ""
		if (not snap["heroes"].has(NetSync.HOST_SLOT) or not (place_valid or lone_block)
				or not snap.get("sector_version", 0) is int or int(snap.get("sector_version", 0)) < 1):
			return "places ou visite coop invalides"
	var exp_id: int = int(snap["run"].get("expedition", 0)) if (snap["run"].get("expedition", 0) is int) else 0
	for e: Dictionary in world.expedition_log:
		if int(e.get("expedition", -1)) == exp_id and exp_id > 0 \
				and (not e.has(SaveStore.DEFEAT_RUN_ID) \
					or SaveStore.same_defeat_run(e[SaveStore.DEFEAT_RUN_ID], saved_run.get(SaveStore.DEFEAT_RUN_ID, ""))):
			return "perime"
	if room_format and (exp_id <= 0 or not snap["world"].get("expeditions_started") is int
			or snap["world"].get("expeditions_started") != exp_id
			or not snap["world"].get("world_seed") is int
			or (_world_from_file and snap["world"]["world_seed"] != world.world_seed)):
		return "identité de l’expédition invalide"
	return ""


## Une défaite déjà acquise prévaut même si le plan ou le terrain a changé.
func _open_room_recovery(snap: Dictionary, resume: bool) -> void:
	_recover_coop_threshold_rewards(snap)
	if snap.get("sector", "") == BiomeLayout.FINAL_ROOM and snap.get("failed", false) != true \
			and not WorldGraph.extended_enabled(snap["run"]) \
			and _final_run_valid(snap["run"]) and _final_confirmed(snap["run"]):
		_restore_sector_recovery(snap, BiomeLayout.FINAL_ROOM)
		return
	if bool(net_config.get("close_room_recovery", false)):
		var failed: bool = snap.get("failed", false)
		_voluntary_quit = not failed
		abandon_recovery(snap, _terminal_recovery_reason(snap) if failed else "abandon")
		return
	if snap.get("failed", false) == true:
		abandon_recovery(snap, _terminal_recovery_reason(snap))
		return
	var problem := _room_recovery_problem(snap)
	if problem != "" and String(net_config.get("mode", "")) == "solo":
		_discard_invalid_recovery(problem)
		return
	if not resume or problem != "":
		abandon_recovery(snap)
		if problem != "":
			hud.banner += "\nPoint de reprise inutilisable (%s) : expédition comptée comme abandonnée" % problem
			save_log.append("reprise de salle inutilisable : " + problem)
		return
	if _is_coop_recovery(snap) and _resume_warning != "":
		var path := SaveStore.recovery_path(save_dir)
		if not SaveStore.write(path, "reprise", snap, true, false):
			_resume_warning += "\nImpossible de réparer le fichier principal."
	_restore_sector_recovery(snap, StringName(snap["sector"]))


func _room_recovery_problem(snap: Dictionary) -> String:
	var pin: Variant = snap["biome_layout"]
	var seed: int = snap["world"]["world_seed"]
	var id := StringName(snap["sector"])
	var entry: Variant = snap.get("entry", null)
	var saved_run: Dictionary = snap["run"]
	if id == PuitsCloisons.ID:
		return _cloisons_recovery_problem(pin, entry, saved_run, seed, _is_coop_recovery(snap))
	if _is_coop_recovery(snap):
		return _coop_recovery_layout_problem(id, entry, pin, saved_run, seed)
	# Types vérifiés d'abord : comparer un texte à un nombre est une erreur en GDScript (CI 47497874004).
	if not pin is Dictionary or not pin.get("seed") is int or not pin.get("version") is int \
			or pin.get("seed") != seed or not saved_run.get("biome") is String:
		return "graine ou plan du biome incompatible"
	var biome := StringName(saved_run["biome"])
	if biome != BiomeLayout.PUITS:
		return _regional_recovery_problem(biome, seed, id, entry, pin, saved_run)
	var version: int = pin["version"]
	var descent: Variant = saved_run.get("puits_descent", {})
	var returns: bool = version in BiomeLayout.RETURN_VERSIONS
	var altar := version in BiomeLayout.ALTAR_VERSIONS
	var merchant := version == BiomeLayout.MERCHANT_VERSION
	var secret := version in BiomeLayout.SECRET_VERSIONS and BiomeLayout.has_secret(seed)
	if not descent is Dictionary or not ((version == BiomeLayout.LEGACY_VERSION and descent.is_empty())
			or ((version == BiomeLayout.VERSION or returns) and not descent.is_empty())):
		return "version ou sélection du plan des Puits incompatible"
	if not saved_run.get("puits_layout_version", 0) is int \
			or saved_run.get("puits_layout_version", 0) != (version if returns else 0):
		return "version de la visite des Puits incompatible"
	var plan := BiomeLayout.build_puits(descent, returns, secret, int(version))
	if returns and not BiomeRoomState.valid(saved_run, plan["rooms"]):
		return "état de visite des Puits invalide"
	if not pin.get("fingerprint") is String or pin.get("fingerprint") != BiomeLayout.fingerprint(plan):
		return "empreinte du plan des Puits incompatible"
	var pilot: bool = saved_run.get(P04Troncon.RUN_FIELD, "") == P04Troncon.PILOT_ID
	var def := BiomeLayout.room_def(id, descent, returns, secret, altar, merchant, pilot)
	if def.is_empty() or (id != BiomeLayout.DESCENTE and BiomeLayout.descent_def(descent).is_empty()):
		return "terrain des Puits indisponible ou incompatible"
	if not entry is String or not def["entries"].has(entry):
		return "salle ou arrivée inconnue"
	if id == BiomeLayout.SECRET and not BiomeRoomState.secret_open(saved_run):
		return "accès au cachot secret fermé"
	if not pin.get("room") is String or not pin.get("entry") is String \
			or not pin.get("terrain") is Dictionary or not pin.get("arrival") is Vector2:
		return "identité de salle invalide"
	var terrain_pin: Dictionary = pin["terrain"]
	var expected_terrain: Dictionary = def["room_terrain"]
	for field: Variant in expected_terrain:
		if typeof(terrain_pin.get(field)) != typeof(expected_terrain[field]):
			return "identité de salle invalide"
	if pin != BiomeLayout.checkpoint(seed, id, entry, def, descent, returns, secret, version):
		return "identité de la salle, de son arrivée ou de son terrain incompatible"
	return _room_progress_problem(saved_run)


## Reprise dans les Puits « Cloisons » : même plan (version, empreinte), arrivée au sol, historique de biomes valide.
func _cloisons_recovery_problem(pin: Variant, entry: Variant, saved_run: Dictionary, seed: int, coop: bool) -> String:
	if not pin is Dictionary or not pin.get("seed") is int or pin.get("seed") != seed:
		return "graine ou plan du biome incompatible"
	if not pin.get("version") is int or pin.get("version") != PuitsCloisons.CLOISONS_VERSION \
			or not saved_run.get(PuitsCloisons.RUN_FIELD, -1) is int \
			or saved_run.get(PuitsCloisons.RUN_FIELD, -1) != PuitsCloisons.CLOISONS_VERSION:
		return "version du plan des Puits incompatible"
	if not saved_run.get("biome", "") is String or saved_run.get("biome", "") != String(BiomeLayout.PUITS) \
			or PuitsCloisons.def().is_empty():
		return "terrain des Puits indisponible ou incompatible"
	if not entry is String or entry != PuitsCloisons.ENTRY_EAU_NAME \
			or not PuitsCloisons.resting_on_floor(PuitsCloisons.ENTRY_EAU):
		return "arrivée des Puits non posée au sol"
	if pin != PuitsCloisons.checkpoint(seed, coop):
		return "identité de la salle, de son arrivée ou de son terrain incompatible"
	return _room_progress_problem(saved_run)


static func _is_coop_recovery(snap: Dictionary) -> bool:
	var pin: Variant = snap.get("biome_layout", {})
	return pin is Dictionary and pin.get("p", "") == "coop_v4"


func _coop_recovery_layout_problem(id: StringName, entry: Variant, pin: Dictionary,
		saved_run: Dictionary, seed: int) -> String:
	var biome: Variant = saved_run.get("biome", "")
	if not biome is String or not entry is String:
		return "biome ou seuil invalide"
	var params := _coop_saved_plan_params(StringName(biome), seed, saved_run)
	if StringName(biome) == BiomeLayout.PUITS:
		var descent: Variant = params.get("descent", {})
		if not descent is Dictionary or descent.is_empty() or BiomeLayout.descent_def(descent).is_empty() \
				or not params.get("version", -1) is int:
			return "sélection du plan des Puits incompatible"
	var plan := BiomeLayout.coop_plan(params)
	if plan.is_empty():
		return "plan ou état des salles incompatible"
	var restored := _validated_saved_organica(saved_run, seed)
	if StringName(biome) == WorldGraph.ORGANICA_ID and saved_run.has(ORGANICA_FIELD) and restored == null:
		return "expédition Organica incompatible"
	if not _valid_recovery_room_states(saved_run, plan["rooms"], restored):
		return "plan ou état des salles incompatible"
	if id == BiomeLayout.SECRET and not BiomeRoomState.secret_open(saved_run):
		return "accès au cachot secret fermé"
	var room := BiomeLayout.coop_room_def(id, plan)
	var entries: Dictionary = room.get("entries", {})
	var expected: Dictionary
	if id == BiomeLayout.ORGANICA_WAITING and restored != null:
		if saved_run.has("organica_worm"):
			var worm := OrganicaWorm.from_dict(saved_run["organica_worm"])
			if worm == null or worm.heart_total != restored.heart_total():
				return "Ver d’Organica incompatible"
		room = _add_organica_entry(room, restored.entry_room())
		if not entries.has(entry):
			return "seuil Organica inconnu"
		expected = _coop_room_identity(id, entry, room, params)
		expected["organica_map"] = restored.room_pin(-1)
	elif entries.has(entry):
		expected = _coop_room_identity(id, entry, room, params)
	if expected.is_empty() or pin != expected:
		return "empreinte du plan, du seuil ou du terrain incompatible"
	return _room_progress_problem(saved_run)


## Les checkpoints Organica reprennent au hall, mais leurs offres sont indexées
## par les salles de l'expédition sauvegardée, et non par le plan régional fixe.
static func _validated_saved_organica(saved_run: Dictionary, seed: int) -> OrganicaState:
	if saved_run.get("biome") != String(WorldGraph.ORGANICA_ID):
		return null
	var data: Variant = saved_run.get(ORGANICA_FIELD)
	var expedition: Variant = saved_run.get("expedition", 0)
	if not data is Dictionary or not expedition is int:
		return null
	var restored := OrganicaState.from_dict(data)
	return restored if restored != null and restored.run_seed() == hash([seed, expedition, "organica"]) else null


## L'identité accompagne le registre : déplacer uniquement ses salles d'une
## expédition à l'autre ne doit pas faire revivre des offres d'un ancien run.
## Ce marquage détecte le déplacement de l'identité avec le registre, pas la
## greffe d'une offre sous une identité locale. Sans version ni marques, le
## chemin de reprise historique reste volontairement compatible. Ce n'est
## ni une signature du contenu ni une preuve de provenance du butin.
static func _organica_room_stock_pin(saved_run: Dictionary, state: OrganicaState) -> Dictionary:
	return {"expedition": saved_run.get("expedition", 0), "seed": state.run_seed()}


static func _stamp_organica_room_stock(saved_run: Dictionary, state: OrganicaState) -> void:
	saved_run[ORGANICA_STOCK_VERSION_FIELD] = 1
	var rooms: Dictionary = saved_run.get(BiomeRoomState.FIELD, {})
	for key: String in rooms:
		if _organica_room_id(StringName(key)) >= 0:
			rooms[key][ORGANICA_STOCK_PIN_FIELD] = _organica_room_stock_pin(saved_run, state)


static func _valid_recovery_room_states(saved_run: Dictionary, regional_rooms: Dictionary,
		restored: OrganicaState) -> bool:
	if restored == null:
		return BiomeRoomState.valid(saved_run, regional_rooms)
	var states: Variant = saved_run.get(BiomeRoomState.FIELD, {})
	if not states is Dictionary:
		return false
	var version: Variant = saved_run.get(ORGANICA_STOCK_VERSION_FIELD, 0)
	if not version is int or (saved_run.has(ORGANICA_STOCK_VERSION_FIELD) and version != 1):
		return false
	var expected := _organica_room_stock_pin(saved_run, restored)
	var allowed := regional_rooms.duplicate()
	for key: Variant in states:
		if not key is String:
			return false
		var room_id := _organica_room_id(StringName(key))
		if room_id >= 0 and key == "organica_%d" % room_id and not restored.room_definition(room_id).is_empty():
			var stock: Variant = states[key]
			if not stock is Dictionary:
				return false
			# Les sauvegardes d'avant le marquage restent lisibles ; dès la
			# prochaine écriture, tout état intérieur porte son identité.
			if version == 1 or stock.has(ORGANICA_STOCK_PIN_FIELD):
				var pin: Variant = stock.get(ORGANICA_STOCK_PIN_FIELD)
				if not pin is Dictionary or not pin.get("expedition") is int or not pin.get("seed") is int or pin != expected:
					return false
			allowed[StringName(key)] = &"organica"
	return BiomeRoomState.valid(saved_run, allowed)


func _regional_recovery_problem(biome: StringName, seed: int, id: StringName, entry: Variant,
		pin: Dictionary, saved_run: Dictionary) -> String:
	var plan := BiomeLayout.regional_plan(biome, seed)
	if plan.is_empty() or pin["version"] != plan["version"]:
		return "plan du biome incompatible"
	var boss_id: Variant = saved_run.get("boss_id")
	var defeated: Variant = saved_run.get("biome_boss_defeated", "")
	var expected_boss: StringName = WorldGraph.FINAL_ID if biome == WorldGraph.ORGANICA_ID \
		else WorldGraph.biome(biome).get("boss_id", &"")
	if not boss_id is String or boss_id != String(expected_boss) \
			or not defeated is String or defeated not in ["", boss_id]:
		return "identité du boss incompatible"
	var restored := _validated_saved_organica(saved_run, seed)
	if biome == WorldGraph.ORGANICA_ID and saved_run.has(ORGANICA_FIELD) and restored == null:
		return "expédition Organica incompatible"
	if not _valid_recovery_room_states(saved_run, plan["rooms"], restored):
		return "état de visite du biome invalide"
	var def := BiomeLayout.regional_room_def(id, plan)
	if def.is_empty() or not entry is String or not def["entries"].has(entry):
		return "salle ou arrivée inconnue"
	if not pin.get("fingerprint") is String or not pin.get("room") is String \
			or not pin.get("entry") is String or not pin.get("arrival") is Vector2 or not pin.get("terrain") is Dictionary:
		return "identité de salle invalide"
	var terrain: Dictionary = pin["terrain"]
	for field: Variant in def["room_terrain"]:
		if typeof(terrain.get(field)) != typeof(def["room_terrain"][field]):
			return "identité de terrain invalide"
	if pin != BiomeLayout.room_checkpoint(seed, id, entry, def, plan):
		return "identité de la salle, de son arrivée ou de son terrain incompatible"
	return _room_progress_problem(saved_run)


static func _final_run_valid(state: Dictionary) -> bool:
	var biome: Variant = state.get("biome", "")
	var boss_id: Variant = state.get("boss_id", "")
	return biome is String and boss_id is String and biome == String(WorldGraph.FINAL_ID) \
		and boss_id == String(WorldGraph.FINAL_ID) \
		and WorldGraph.valid_final_progress(state.get("completed_biomes", []), WorldGraph.FINAL_ID, state)


func _organica_waiting_valid(state: Dictionary) -> bool:
	if state.has(ORGANICA_WEB_RUN_FLAG):
		return (_is_organica_web_trial() and state.get(ORGANICA_WEB_RUN_FLAG) == true
			and state.get("biome") == String(WorldGraph.ORGANICA_ID)
			and state.get("boss_id") == String(WorldGraph.FINAL_ID) and WorldGraph.extended_enabled(state)
			and state.get("completed_biomes", []) == [] and not state.has("final_flow"))
	return state.get("biome", "") == String(WorldGraph.ORGANICA_ID) \
		and state.get("boss_id", "") == String(WorldGraph.FINAL_ID) \
		and WorldGraph.extended_enabled(state) and _final_confirmed(state) \
		and WorldGraph.valid_final_progress(state.get("completed_biomes", []), WorldGraph.FINAL_ID, state)


func _room_progress_problem(saved_run: Dictionary) -> String:
	var biome := StringName(saved_run["biome"])
	var completed: Variant = saved_run.get("completed_biomes", [])
	if not saved_run.get(WorldGraph.FINAL_ACCESS, false) is bool:
		return "règle d’accès à la Retenue invalide"
	if biome == WorldGraph.FINAL_ID and not _final_run_valid(saved_run):
		return "accès à la Retenue invalide"
	if biome == WorldGraph.ORGANICA_ID:
		if not _organica_waiting_valid(saved_run):
			return "seuil d’Organica invalide"
	elif not WorldGraph.valid_completed_biomes(completed, biome) or (WorldGraph.final_enabled(saved_run)
			and not WorldGraph.valid_final_progress(completed, biome, saved_run)):
		return "historique des biomes invalide"
	for key: String in ["rooms_visited", "room_rewards"]:
		if not saved_run.get(key, {}) is Dictionary:
			return "état de salle invalide"
	var visited: Dictionary = saved_run.get("rooms_visited", {})
	for room: Variant in visited:
		if not room is String or not visited[room] is bool:
			return "état de salle invalide"
	var gold: Variant = saved_run.get("biome_gold", 0)
	if not gold is int or gold < 0 or not BiomeRoomState.valid_coop_economy(saved_run):
		return "or temporaire invalide"
	return ""


## Point de reprise inutilisable : on ne peut ni le reprendre ni rejouer l'épisode ; l'expédition
## est comptée comme abandonnée sur le monde de la dernière sauvegarde normale.
func _discard_invalid_recovery(problem: String) -> void:
	var path := SaveStore.recovery_path(save_dir)
	var originals: Array[String] = []
	for candidate: String in [path, path + ".bak"]:
		if FileAccess.file_exists(candidate):
			originals.append(candidate)
	# Copier tous les originaux avant d'en retirer un seul. Ne pas effacer le reçu de
	# défaite ni les fichiers temporaires : ils ne font pas partie de cette décision.
	for candidate: String in originals:
		if PlayerProfile.archive_unreadable(candidate).is_empty():
			_startup_save_notice("Point de reprise illisible (%s). Copie impossible : fichiers conservés, session sans sauvegarde." % problem)
			_protect_damaged_recovery()
			return
	for candidate: String in originals:
		if DirAccess.remove_absolute(candidate) != OK:
			_startup_save_notice("Point de reprise illisible (%s). Archive créée, mais retrait du fichier impossible : session sans sauvegarde." % problem)
			_protect_damaged_recovery()
			return
	world.expeditions_started += 1
	world.end_expedition()
	world.record_expedition_end("abandon", {"note": "point de reprise illisible : " + problem})
	_startup_save_notice("Point de reprise illisible (%s), archivé : expédition comptée comme abandonnée." % problem)
	load_sector(start_encounter)


func _protect_damaged_recovery() -> void:
	save_dir = ""
	profile_path = ""
	_profile_synced = false
	profile.archive_blocked = true
	load_sector(start_encounter)


func _recovery_matches_live_expedition(snap: Dictionary) -> bool:
	var saved_run: Variant = snap.get("run")
	var saved_world: Variant = snap.get("world")
	var expedition: Variant = run.get("expedition")
	return saved_run is Dictionary and saved_world is Dictionary and expedition is int and expedition > 0 \
		and saved_run.get("expedition") is int and saved_run["expedition"] == expedition \
		and SaveStore.same_defeat_run(saved_run.get(SaveStore.DEFEAT_RUN_ID, ""), run.get(SaveStore.DEFEAT_RUN_ID, "")) \
		and saved_world.get("world_seed") is int and saved_world["world_seed"] == world.world_seed


## Une défaite n'étiquette que le seuil de cette visite. Pour une salle
## intérieure d'Organica, ce seuil est sérialisé sous l'identité du hall.
func _terminal_room_recovery_matches(snap: Dictionary) -> bool:
	var saved_sector: Variant = snap.get("sector", "")
	var saved_version: Variant = snap.get("sector_version", -1)
	if not snap.has("biome_layout") or not _recovery_matches_live_expedition(snap) \
			or not (saved_sector is String or saved_sector is StringName) \
			or not saved_version is int or saved_version != sector_version:
		return false
	if StringName(saved_sector) == encounter:
		return true
	if StringName(saved_sector) != BiomeLayout.ORGANICA_WAITING or snap.get("entry") != "arrival" \
			or _organica_room_id(encounter) < 0 or not organica_rooms_on() or organica == null:
		return false
	var saved_run: Dictionary = snap["run"]
	if saved_run.get("biome") != String(WorldGraph.ORGANICA_ID):
		return false
	var saved_organica: Variant = saved_run.get(ORGANICA_FIELD)
	return saved_organica is Dictionary and saved_organica.get("seed") == organica.run_seed()


## Réécrit une partie du point de reprise (sans toucher à l'instant d'entrée du secteur).
func _patch_recovery(patch: Callable, terminal_defeat: bool = false, durable_gold: bool = false,
		terminal_reason: String = "echec") -> void:
	if save_dir == "" or _is_remote_view() or organica_split_checkpoint_protected():
		return
	var path: String = SaveStore.recovery_path(save_dir)
	var fallback := false
	var web_terminal := terminal_defeat and OS.has_feature("web") and path.begins_with("user://")
	if terminal_defeat:
		# D'abord le reçu : le fichier principal peut être inutilisable, ou
		# garder un secours antérieur à la défaite et à la visite en cours.
		fallback = SaveStore.record_recovery_defeat(path, world.world_seed,
			int(run.get("expedition", 0)), _fallen_this_run, run.get(SaveStore.DEFEAT_RUN_ID, ""), terminal_reason)
	var snap := SaveStore.read(path, "reprise")
	if terminal_defeat and (not _recovery_matches_live_expedition(snap) \
			or (_room_entry != "" and not _terminal_room_recovery_matches(snap))):
		# Ne pas réécrire un seuil différent. Le reçu n'affecte que l'expédition terminée.
		if not fallback and web_terminal:
			_track_web_defeat(false)
		elif not fallback and not snap.is_empty():
			_note_save_problem("Défaite non enregistrée : seuil de reprise différent ou indisponible.")
		return
	if snap.is_empty():
		return
	patch.call(snap)
	if terminal_defeat:
		var ok := SaveStore.write(path, "reprise", snap, true)
		if not fallback and web_terminal:
			_track_web_defeat(ok)
		elif not fallback and (not ok or SaveStore.last_warning != ""):
			_note_save_problem("Échec de l’enregistrement de la défaite (%s)" %
				(SaveStore.last_error if SaveStore.last_error != "" else SaveStore.last_warning))
	elif durable_gold or coop_biomes_active:
		if not SaveStore.write(path, "reprise", snap, true) or SaveStore.last_warning != "":
			_note_save_problem("Échec de la mise à jour de la reprise coop (%s)" %
				(SaveStore.last_error if SaveStore.last_error != "" else SaveStore.last_warning))
	else:
		SaveStore.write(path, "reprise", snap)


# --- Membres de clans -------------------------------------------------------

func clan_fallen_name() -> String:
	return _latest_fallen_name if _latest_fallen_name != "" else "le membre tombé"


func _assign_member(h: Hero) -> void:
	var clan: StringName = h.data.hero_id
	if h.player_slot == NetSync.HOST_SLOT:
		h.member = profile.member_for(clan)
		return
	if not guest_members.has(clan):
		guest_members[clan] = ClanMember.fresh(clan)["seed"]
	h.member = world.living_member(ClanMember.read(clan, guest_members[clan]))
	guest_members[clan] = h.member["seed"]


func accept_guest_roster(roster: Dictionary) -> void:
	var h := hero_for_slot(NetSync.GUEST_SLOT)
	if h == null or _guest_roster_received:
		return
	_guest_roster_received = true
	var restored_member: bool = coop_biomes_active and _room_entry != "" and not recovered_from.is_empty() \
		and not h.member.is_empty()
	for clan: StringName in ClanMember.CLANS:
		if restored_member and clan == h.data.hero_id:
			continue
		var supplied := ClanMember.read(clan, roster.get(clan))
		if supplied.is_empty():
			continue
		var living := world.living_member(supplied)
		guest_members[clan] = living["seed"]
		_remember_guest_successor(supplied, living)
	_assign_member(h)
	for entry: Dictionary in _fallen_this_run:
		if entry["slot"] == NetSync.GUEST_SLOT:
			entry.merge(h.member, true)
	# Le membre est aussi conservé si l'hôte tombe en panne après la connexion.
	_patch_recovery(func(s: Dictionary) -> void:
		var snapshots: Dictionary = s.get("heroes", {})
		if snapshots.has(NetSync.GUEST_SLOT):
			snapshots[NetSync.GUEST_SLOT]["member_seed"] = h.member["seed"]
		if bool(s.get("failed", false)):
			s["fallen_this_run"] = _fallen_this_run.duplicate(true)
	)


## P04 · G01 (essai, coupé par défaut) : après un retour vivant, chaque clan présent confie la
## prochaine expédition à un nouveau membre. Ce n'est pas une chute : aucune tombe, rien dans la
## liste des disparus. La progression reste celle du profil et de la classe. Une reprise ne passe
## jamais par ici (pas de nouvelle graine). Après une chute, la relève normale suffit : pas de 2e rotation.
## La Faucheuse n'est pas un clan : ce lot ne la touche pas.
var production04_profile_active: bool = false
var p04_fresh_rotation: bool = false

## P04 · G02 (essai, coupé par défaut) : poulie des Crêtes (2 postes de contrepoids) et reçu écrit au
## seuil, dans la même opération que la sauvegarde native. Résultat décoratif : aucune collision
## changée, aucune récompense, pas de rejeu. Coupé = jeu strictement inchangé.
var p04_world_memory: bool = false
## P04 · G07 (essai, coupé par défaut) : météo de décor de la région (ClimateLayer), purement visuelle.
var p04_climate: bool = false
## P04 · G07, lot 1 (essai, coupé par défaut) : repères posés sur des objets du jeu et carnet personnel.
var p04_landmarks: bool = false
const LANDMARK_RADIUS: float = 28.0
const LANDMARK_SAFE_RADIUS: float = 160.0
const LANDMARK_NOTICE_TIME: float = 4.0
var _landmark_was_held: bool = false
var _landmark_notice_left: float = 0.0
var climate_layer: ClimateLayer
var poulie: PoulieCretes = null
## Reçu résolu mais pas encore écrit (mémoire seulement, perdu si l'écriture échoue : contrat P04 A.3).
var _poulie_pending: Dictionary = {}
## Vrai entre le départ d'un changement de secteur et l'écriture du seuil qui suit.
var _poulie_crossing: bool = false
## Web : écriture du seuil acceptée mais pas encore confirmée par le navigateur ; fusionnée au monde seulement sur « confirmed ».
var _poulie_web_candidate: WorldState = null
## Navigateur : un reçu n'est confirmé qu'après l'accusé d'IndexedDB (les tests peuvent l'allumer hors navigateur).
var web_save_wait: bool = OS.has_feature("web")


## Pose les deux postes (hôte, invité ou solo : seul l'hôte les active).
func _attach_poulie(left: Vector2, right: Vector2) -> PoulieCretes:
	var node := PoulieCretes.new()
	node.setup(left, right, world.world_memory.has(WorldMemory.ANCHOR_POULIE))
	node.authoritative = not _is_remote_view()
	node.heroes_source = present_heroes
	var visit: int = sector_version  # lue une seule fois, à la pose : la liaison garde cette visite
	node.post_used.connect(func(slot: int, post: int) -> void: poulie_request(slot, post, visit))
	level.add_child(node)
	poulie = node
	return node


## Place les postes dans la salle à partir de l'entrée ; sans emplacement valide, aucune poulie.
func _attach_poulie_for_room(def: Dictionary) -> void:
	if not p04_world_memory:
		return
	var entries: Dictionary = def.get("entries", {})
	if entries.is_empty() or not entries.values()[0] is Vector2:
		return
	var foot: Vector2 = entries.values()[0]
	var left := NpcPlacer.find_spot(def, foot.x + 180.0, foot.y, foot.x + 90.0, foot.x + 260.0, [], 48.0, 28.0, false)
	var right := NpcPlacer.find_spot(def, foot.x + 330.0, foot.y, foot.x + 270.0, foot.x + 420.0, [], 48.0, 28.0, false)
	if NpcPlacer.valid(left) and NpcPlacer.valid(right):
		_attach_poulie(left, right)


## Demande d'un joueur (l'invité n'envoie que sa demande ; l'hôte décide seul). "" = acceptée, sinon la raison du refus.
## Un seul changement par visite : une fois réglée, toute autre demande est refusée.
func poulie_request(slot: int, post: int, visit: int) -> String:
	if not p04_world_memory or poulie == null or _is_remote_view():
		return "inactif"
	if visit != sector_version:
		return "visite"
	if poulie.solved:
		return "deja_regle"
	var h := hero_for_slot(slot)
	if h == null or h.absent or h.is_dead():
		return "heros"
	if post < 0 or post > 1 or poulie.post_in_reach(h) != post:
		return "portee"
	if poulie.turn(post) and _poulie_pending.is_empty():
		_poulie_pending = WorldMemory.receipt_entry(int(run.get("expedition", 0)), sector_version)
	return ""


func _rotate_living_members(sentences: Array[String]) -> void:
	for h: Hero in present_heroes():
		var clan: StringName = h.data.hero_id
		if h.member.is_empty() or not ClanMember.CLANS.has(clan):
			continue
		var next: Dictionary = world.living_member(ClanMember.successor(h.member))
		if h.player_slot == NetSync.HOST_SLOT:
			profile.members[clan] = next["seed"]
		else:
			guest_members[clan] = next["seed"]
			_remember_guest_successor(h.member, next)
		sentences.append("%s passe le relais à %s." % [ClanMember.label(h.member), ClanMember.label(next)])
		_assign_member(h)


func _remember_guest_successor(previous: Dictionary, living: Dictionary) -> void:
	if previous["seed"] == living["seed"]:
		return
	var clan: StringName = previous["clan"]
	var chain: Dictionary = _guest_successions.get(clan, {})
	chain[previous["seed"]] = living["seed"]
	_guest_successions[clan] = chain


func _apply_guest_successions(raw: Variant) -> void:
	if profile == null or not raw is Dictionary:
		return
	var changed := false
	for clan: StringName in ClanMember.CLANS:
		var chain: Variant = raw.get(clan)
		if not chain is Dictionary:
			continue
		var current: int = profile.member_for(clan)["seed"]
		for i: int in chain.size():
			var next := ClanMember.read(clan, chain.get(current))
			if next.is_empty() or next["seed"] == current:
				break
			current = next["seed"]
		if current != profile.members[clan]:
			profile.members[clan] = current
			changed = true
	if changed or _guest_profile_dirty:
		_save_guest_profile()


func _save_guest_profile() -> void:
	if profile_path == "":
		return
	_guest_profile_dirty = not _save_profile_version(profile)
	if _guest_profile_dirty:
		_note_save_problem("PROFIL INVITÉ NON ENREGISTRÉ (%s)" % SaveStore.last_error)
	else:
		_save_alert = ""


func _close_clan_expedition(reason: String) -> String:
	var sentences: Array[String] = []
	if reason == "echec":
		for entry: Dictionary in _fallen_this_run:
			if not world.remember_fallen(entry):
				continue
			var label := ClanMember.label(entry)
			var place: String = ENCOUNTERS.get(StringName(entry["sector"]), {}).get("title", "lieu inconnu")
			if StringName(entry["sector"]) == SectorDefs.CONVERGENCE:
				sentences.append("%s est tombé au Carrefour." % label if not String(entry["trait"]).begins_with("la ")
					else "%s est tombée au Carrefour." % label)
			else:
				sentences.append("%s — chute : %s" % [label, place])
			var clan: StringName = entry["clan"]
			var living := world.living_member(entry)
			var slot: int = entry["slot"]
			if slot == NetSync.GUEST_SLOT and guest_members.get(clan) == entry["seed"]:
				guest_members[clan] = living["seed"]
				_remember_guest_successor(entry, living)
		profile.reconcile_members(world)
		for h: Hero in heroes.values():
			_assign_member(h)
	elif reason in ["fin_contenu", "retour"]:
		for h: Hero in present_heroes():
			if not h.member.is_empty():
				sentences.append(ClanMember.label(h.member) + (" revient après la victoire de palier." if reason == "fin_contenu" else " revient au refuge."))
	if p04_fresh_rotation and reason != "echec":
		_rotate_living_members(sentences)
	_fallen_this_run.clear()
	_latest_fallen_name = "" if world.fallen_members.is_empty() else String(world.fallen_members[-1].get("name", ""))
	return "\n".join(sentences)


# --- Invité (gérés par l'hôte) ------------------------------------------------

func spawn_guest(hero_id: StringName) -> Hero:
	var h: Hero = HERO_SCENE.instantiate()
	h.player_slot = NetSync.GUEST_SLOT
	h.use_device_input = false
	h.data = hero_data_by_id(hero_id) if hero_data_by_id(hero_id) != null else MAGE
	h.show_player_tag = true
	h.show_member_tag = encounter == SectorDefs.START
	h.mastery_active = ENCOUNTERS.has(encounter) and encounter != SectorDefs.START and SectorDefs.is_run_sector(encounter)
	add_child(h)
	h.died.connect(_on_hero_died)
	h.progress_stat.connect(_on_progress_stat.bind(h))
	heroes[NetSync.GUEST_SLOT] = h
	_assign_member(h)
	if guide != null:
		guide.forget_slot(NetSync.GUEST_SLOT)  # nouvel invité : aucun geste hérité de l'ancien J2
	hero.show_player_tag = true
	var host_hero := hero_for_slot(NetSync.HOST_SLOT)
	if host_hero != null or not ENCOUNTERS.has(encounter):
		# Reprise : aucun secteur encore chargé, l'équipe sera placée à l'entrée par load_sector.
		h.global_position = (host_hero.global_position if host_hero != null else Vector2.ZERO) + GUEST_SPAWN_OFFSET
	else:
		h.global_position = sector_def()["entries"][SectorDefs.default_entry(encounter)] + GUEST_SPAWN_OFFSET
	return h


# Essai désactivé : pause de simulation dédiée à cette visite, jamais la pause
# solo. Seuls réseau et HUD continuent ; aucun compteur de réservation utilisé.
const COOP_RESCUE_WINDOW_MS := 60_000
const COOP_RESCUE_COUNTDOWN_MS := 3_000
const COOP_RESCUE_EXPIRED := "Ton partenaire n’est pas revenu à temps"
var _coop_rescue_used_visit: int = -1
var _coop_rescue_deadline_ms: int = -1
var _coop_rescue_countdown_until: int = -1
var _coop_rescue_countdown_peer: int = 0
var _coop_rescue_net_mode: ProcessMode
var _coop_rescue_hud_mode: ProcessMode
var _coop_rescue_leaving_to_menu: bool = false


func coop_rescue_waiting() -> bool:
	return _coop_rescue_deadline_ms >= 0


func _try_coop_rescue(guest: Hero) -> bool:
	var tree := get_tree()
	if (not net_config.get("coop_rescue_trial", false) or not net_config.get("coop_biomes_trial", false)
			or not coop_biomes_active or not net.is_host()
			or tree == null or tree.paused or _coop_rescue_used_visit == sector_version
			or _resolved or _room_won or _final_pending or organica_split_checkpoint_protected()
			or encounter == SectorDefs.START or not expedition_live()
			or (encounter == BiomeLayout.FINAL_ROOM and _final_confirmed(run))):
		return false
	var host := hero_for_slot(NetSync.HOST_SLOT)
	if host == null or not host.is_dead() or guest.absent or guest.is_dead():
		return false
	_coop_rescue_used_visit = sector_version
	_coop_rescue_deadline_ms = Time.get_ticks_msec() + COOP_RESCUE_WINDOW_MS
	_coop_rescue_net_mode = net.process_mode
	_coop_rescue_hud_mode = hud.process_mode
	# La pause du SceneTree fige aussi les serveurs physiques, contrairement à
	# un simple retour de _physics_process (insuffisant pour projectiles/dangers).
	net.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.process_frame.connect(_tick_coop_rescue)
	if pause_menu != null and pause_menu.visible:
		pause_menu.close() # le secours prend le focus, sans arrêter la fenêtre
	hud.rescue_abandon_confirmed.connect(_abandon_coop_rescue)
	hud.rescue_menu_requested.connect(_open_coop_rescue_menu)
	_set_rescue_banner("Partenaire déconnecté – attente 1:00")
	tree.paused = true
	return true


func _end_coop_rescue(returned: bool = false) -> void:
	if not coop_rescue_waiting():
		return
	_coop_rescue_deadline_ms = -1
	_coop_rescue_countdown_until = -1
	_coop_rescue_countdown_peer = 0
	# Le profil du dernier pair est connu. Fixer son héros tant que la simulation
	# est encore en pause : le premier instantané et les premières commandes concordent.
	if returned:
		_enforce_hero_locks()
	var tree := get_tree()
	if tree != null:
		if tree.process_frame.is_connected(_tick_coop_rescue):
			tree.process_frame.disconnect(_tick_coop_rescue)
		tree.paused = false
	net.process_mode = _coop_rescue_net_mode
	hud.process_mode = _coop_rescue_hud_mode
	if hud.rescue_abandon_confirmed.is_connected(_abandon_coop_rescue):
		hud.rescue_abandon_confirmed.disconnect(_abandon_coop_rescue)
	if hud.rescue_menu_requested.is_connected(_open_coop_rescue_menu):
		hud.rescue_menu_requested.disconnect(_open_coop_rescue_menu)
	hud.hide_rescue_panel()
	hud.banner = ""
	net._finish_rescue_roster(returned)


func _open_coop_rescue_menu() -> void:
	if coop_rescue_waiting() and not pause_menu.visible:
		_open_pause(false)
		pause_menu.open_menu_confirmation()


func _set_rescue_banner(message: String) -> void:
	hud.banner = message  # l'invité reçoit la même consigne via la méta fiable
	hud.show_rescue_panel(message)


func _abandon_coop_rescue() -> void:
	if not coop_rescue_waiting() or not quit_is_abandon():
		return
	_end_coop_rescue()  # le second signal ne peut plus clore la même expédition
	_write_rescue_abandon()
	_arrival_reason = "abandon"
	_voluntary_quit = true
	load_sector(SectorDefs.START)


func _write_rescue_abandon() -> void:
	# La voie indépendante doit être durable AVANT la clôture du monde. Si
	# monde.sav ne passe pas, la relance clôture l’abandon sans inventer une chute.
	_patch_recovery(func(s: Dictionary) -> void:
		s["failed"] = true
		s["rescue_abandon"] = true, true, false, "abandon")


func _tick_coop_rescue() -> void:
	if not coop_rescue_waiting():
		return
	var now := Time.get_ticks_msec()
	var ready := _coop_team_ready()
	if _coop_rescue_countdown_until >= 0:
		# Une nouvelle génération de pair ou une autre coupure ne prolonge
		# pas l'échéance initiale. Un nouvel ACK doit prouver la carte.
		if not ready or net._guest_peer != _coop_rescue_countdown_peer:
			_coop_rescue_countdown_until = -1
			_coop_rescue_countdown_peer = 0
		else:
			var countdown_left := _coop_rescue_countdown_until - now
			if countdown_left <= 0:
				_end_coop_rescue(true)
				if net.guest_supports_organica():
					observe_organica_guest()
				net._send_guest_earned()
				net._flush_guest_rewards()
			else:
				_set_rescue_banner("Reprise dans %d" % ceili(countdown_left / 1000.0))
			return
	var left := _coop_rescue_deadline_ms - now
	if left <= 0:
		# Un pair présent sur le transport mais sans carte confirmée ne
		# compte pas comme un héros debout lors du verdict.
		net.expire_coop_rescue_join()
		_end_coop_rescue()
		_on_hero_died(COOP_RESCUE_EXPIRED)
	elif ready:
		_coop_rescue_countdown_peer = net._guest_peer
		_coop_rescue_countdown_until = now + COOP_RESCUE_COUNTDOWN_MS
		_set_rescue_banner("Reprise dans 3")
	else:
		var seconds := ceili(left / 1000.0)
		var status := "Partenaire déconnecté – attente" if not net.guest_connected() else "Vérification de la carte"
		_set_rescue_banner("%s %d:%02d" % [status, floori(seconds / 60.0), seconds % 60])


func set_guest_absent(value: bool) -> void:
	var h := hero_for_slot(NetSync.GUEST_SLOT)
	if h == null:
		return
	# La décision voit l’état debout/à terre AVANT set_absent.
	if value:
		_try_coop_rescue(h)
	h.set_absent(value)
	if not value and coop_rescue_waiting():
		return  # conserver le gel et remplacer la protection de retour par le 3-2-1
	if value and coop_biomes_active:
		_organica_object_hold.erase(NetSync.GUEST_SLOT)
		_reset_organica_split_hold()
		if organica_split_active() and is_instance_valid(_organica_split_destination.return_gate):
			_organica_split_destination.return_gate.hold = 0.0
		for gate: SectorGate in gates:
			gate.hold = 0.0
		if not _coop_travel_pending.is_empty():
			_cancel_coop_travel("Le partenaire s’est déconnecté.", true)
	if value and is_instance_valid(biome_merchant):
		biome_merchant.reset_hold(NetSync.GUEST_SLOT)
	if not value:
		# Retour à l'endroit exact du départ (corps à terre compris) : une déconnexion ne
		# doit ni téléporter vers l'hôte, ni rapprocher un allié à relever.
		# Courte protection [P], au plus une fois par REJOIN_PROTECTION_COOLDOWN.
		var now: float = Time.get_ticks_msec() / 1000.0
		if not h.is_dead() and now - _last_rejoin_protection >= REJOIN_PROTECTION_COOLDOWN:
			h.health.grant_invulnerability(REJOIN_IFRAMES)
			_last_rejoin_protection = now
	else:
		_on_hero_died()  # Si l'hôte était seul debout… et à terre, l'équipe a perdu.


func remove_guest() -> void:
	var h := hero_for_slot(NetSync.GUEST_SLOT)
	heroes.erase(NetSync.GUEST_SLOT)
	guest_members.clear()
	_guest_successions.clear()
	_altar_reply.clear()
	_guest_roster_received = false
	if guide != null:
		guide.forget_slot(NetSync.GUEST_SLOT)  # place libérée (réservation expirée)
	if h != null:
		h.queue_free()


# --- Données pour l'invité --------------------------------------------------------

func _coop_plan_params(next_biome: StringName = &"") -> Dictionary:
	var biome := StringName(String(run.get("biome", ""))) if next_biome == &"" else next_biome
	var params := _coop_saved_plan_params(biome, world.world_seed, run)
	if biome == BiomeLayout.PUITS and next_biome != &"":
		params["version"] = BiomeLayout.MERCHANT_VERSION
		params["descent"] = SectorBuilder.draw_puits_descent(world.world_seed, int(run["expedition"]))
		if _is_g04_duo_host():
			params[P04Troncon.DUO_WIRE] = P04Troncon.duo_signature()
	return params


static func _coop_saved_plan_params(biome: StringName, seed: int, state: Dictionary) -> Dictionary:
	var params := {"biome": String(biome), "seed": seed}
	if biome == BiomeLayout.PUITS:
		params["version"] = state.get("puits_layout_version", -1)
		params["descent"] = state.get("puits_descent", {})
		if state.get(P04Troncon.RUN_FIELD) == P04Troncon.PILOT_ID:
			params[P04Troncon.DUO_WIRE] = P04Troncon.duo_signature()
	else:
		var plan := BiomeLayout.regional_plan(biome, seed)
		params["version"] = plan.get("version", -1)
		params["passage"] = plan.get("passage", -1)
	return params


func _coop_room_identity(id: StringName, entry: String, def: Dictionary, params: Dictionary = {}) -> Dictionary:
	if params.is_empty():
		params = _coop_plan_params()
	var identity := {"p": "coop_v4", "params": params, "room": String(id), "entry": entry,
		"arrival": def["entries"][entry], "plan": BiomeLayout.fingerprint(BiomeLayout.coop_plan(params)),
		"thresholds": BiomeLayout.coop_thresholds(def), "terrain": def["room_terrain"],
		"geometry": MapPool.fingerprint(BiomeLayout.coop_geometry(def))}

	if organica_rooms_on() and StringName(params["biome"]) == WorldGraph.ORGANICA_ID:
		var state := organica_state()
		identity["organica_map"] = state.room_pin(_organica_room_id(id))
		var focus := _organica_room_id(id)
		if _is_organica_block_trial() and focus >= 0:
			var layout := OrganicaGridLayout.place(OrganicaLayout.generate(state.run_seed()), state.run_seed())
			var spec := OrganicaBlockWire.descriptor(state, layout, focus)
			if not spec.is_empty():
				identity[OrganicaBlockWire.KEY] = spec
	return identity


## Vérifie le contrat de salle avant d'accepter sa géométrie locale ou autoritaire.
func _coop_room_from_identity(id: StringName, identity: Dictionary) -> Dictionary:
	var params: Dictionary = identity.get("params", {})
	var plan := BiomeLayout.coop_plan(params)
	if plan.is_empty():
		return {}
	if test_coop_plan_difference:
		var connections: Array = plan["connections"]
		if connections.is_empty():
			# Le plan de référence global d'Organica ne contient que le hall.
			(plan["rooms"] as Dictionary).clear()
		else:
			connections.pop_back()
	if identity.get("p", "") != "coop_v4" or identity.get("room", "") != String(id) \
			or BiomeLayout.fingerprint(plan) != identity.get("plan", ""):
		return {}
	var room := BiomeLayout.coop_room_def(id, plan)
	if identity.has(OrganicaBlockWire.KEY):
		var block: Variant = identity[OrganicaBlockWire.KEY]
		if net_config.get(OrganicaBlockWire.KEY, false) != true or not block is Dictionary or not block.get("seed") is int:
			return {}
		var layout := OrganicaGridLayout.place(OrganicaLayout.generate(block["seed"]), block["seed"])
		if block.get("focus") != _organica_room_id(id) or not OrganicaBlockWire.verify(layout, block):
			return {}
	if identity.has("organica_map"):
		if plan["biome_id"] != WorldGraph.ORGANICA_ID:
			return {}
		room = _organica_replica_room(id, identity["organica_map"], room)
	var entries: Dictionary = room.get("entries", {})
	var entry: String = identity.get("entry", "")
	if room.is_empty() or not entries.has(entry) or entries[entry] != identity.get("arrival", null) \
			or BiomeLayout.coop_thresholds(room) != identity.get("thresholds", ""):
		return {}
	if params.has(P04Troncon.DUO_WIRE):
		if not P04Troncon.duo_requested(net_config) or room["room_terrain"] != identity.get("terrain", {}):
			return {}
	room["room_terrain"] = identity.get("terrain", {})
	if test_reject_local_map:
		var grid: TerrainGrid = room["terrain"]
		grid = grid.duplicate_grid()
		grid.back[0] = 1 if grid.back[0] == 0 else 0
		room["terrain"] = grid
	if params.has(P04Troncon.DUO_WIRE) and MapPool.fingerprint(BiomeLayout.coop_geometry(room)) != identity.get("geometry", ""):
		return {}
	return room


static func _organica_replica_room(id: StringName, pin: Variant, waiting: Dictionary) -> Dictionary:
	if not pin is Dictionary or not pin.get("seed") is int or not pin.get("reverse") is bool:
		return {}
	var plan := OrganicaLayout.generate(pin["seed"])
	if id == BiomeLayout.ORGANICA_WAITING:
		return _add_organica_entry(waiting, plan["entry"]) if not waiting.is_empty() else {}
	var number := _organica_room_id(id)
	var variant: Variant = pin.get("variant")
	if number < 0 or number >= plan["rooms"].size() or not variant is int or variant not in [0, 1, 2, 3]:
		return {}
	if pin["reverse"]:
		OrganicaTerrain.reverse_valve(plan)
	return BiomeLayout.organica_room_def(number, plan, OrganicaTerrain._carve(variant), variant)


func _client_load_coop_room(id: StringName) -> void:
	var room: Dictionary
	if _coop_prepared_arrival.get("visit", -1) == _client_sector_version \
			and _coop_prepared_arrival.get("identity", {}) == _client_gen:
		room = _coop_prepared_arrival.get("room", {})
	else:
		room = _coop_room_from_identity(id, _client_gen)
	_coop_prepared_arrival = {}
	_coop_plan_blocked = room.is_empty()
	if not _coop_plan_blocked:
		coop_client_fingerprint = _client_gen.get("plan", "")
		var params: Dictionary = _client_gen.get("params", {})
		run["biome"] = params.get("biome", "")
		if MapPool.fingerprint(BiomeLayout.coop_geometry(room)) == _client_gen.get("geometry", ""):
			load_sector(id, String(_client_gen.get("entry", "")), room)
			return
		_coop_pending_room = room
	load_sector(id)
	if not _coop_plan_blocked:
		_client_request_grid()


func _client_check_coop_travel(preview: Dictionary) -> void:
	var serial: int = preview.get("id", 0)
	if serial <= _coop_checked_travel:
		return
	_coop_checked_travel = serial
	if preview.has("g04_gate") and (preview.get("visit", -1) != _client_sector_version or test_hold_g04_travel_reply):
		return
	if test_hold_organica_travel_reply and preview.has("organica_gate"):
		return  # recette : client qui disparaît avant de répondre
	var identity: Dictionary = preview.get("identity", {})
	var id := StringName(String(identity.get("room", "")))
	var room := _coop_room_from_identity(id, identity)
	if not room.is_empty() and MapPool.fingerprint(BiomeLayout.coop_geometry(room)) != identity.get("geometry", ""):
		var bytes: PackedByteArray = preview.get("geometry", PackedByteArray())
		if bytes.size() > MapPool.NET_MAX_BLOB or not BiomeLayout.coop_apply_geometry(room,
				MapPool.unpack(bytes, MapPool.NET_MAX_RAW), String(identity.get("geometry", ""))):
			room = {}
	var foot: Variant = identity.get("arrival", null)
	var ready: bool = not room.is_empty() and foot is Vector2 and BiomeLayout.coop_travel_foot_valid(room, foot)
	if ready:
		_coop_prepared_arrival = {"visit": _client_sector_version + 1, "identity": identity, "room": room}
	net.reply_coop_travel(serial, _client_sector_version, ready)


func coop_gates_state() -> Dictionary:
	var state := {}
	var active_gates := _organica_split_destination.context.gates if organica_mirror_active() else gates
	for gate: SectorGate in active_gates:
		state[String(gate.id())] = [gate.is_open, snappedf(gate.hold, 0.01), gate.visible]
	return state


## État des sorties (ouverture, progression du passage), dans l'ordre du secteur.
func gates_state() -> Array:
	var out: Array = []
	for g: SectorGate in gates:
		out.append([g.is_open, snappedf(g.hold, 0.01)])
	return out


## Méta-données rares (envoyées en fiable par l'hôte quand elles changent).
func meta() -> Dictionary:
	var data := {"sv": guest_view_visit(), "b": hud.banner, "o": outcomes.duplicate(true), "hint": gate_hint, "run": run.duplicate(true),
		"cf": conflict.summary() if conflict != null else {}, "clans": true}
	if coop_biomes_active:
		data["coop_maps"] = coop_maps()
		data["coop_gold"] = coop_gold_view(NetSync.GUEST_SLOT)
		if encounter == SectorDefs.START:
			data["cb16_preserved_gold"] = _cb16_exit_guest_gold()
		if not _coop_travel_pending.is_empty():
			var preview := _coop_travel_pending.duplicate()
			preview.erase("deadline")
			preview.erase("holder_slot")
			data["coop_travel_preview"] = preview
		if _coop_travel_reply.get("visit", -1) == sector_version:
			data["coop_travel_reply"] = _coop_travel_reply
	(data["run"] as Dictionary).erase(ROUTE_ENCOUNTERS)
	(data["run"] as Dictionary).erase(CORRUPTION_PAID)
	(data["run"] as Dictionary).erase(BiomeRoomState.COOP_WALLET)
	# Après reprise, run peut encore contenir tout le modèle de sauvegarde (les deux cartes).
	(data["run"] as Dictionary).erase(ORGANICA_FIELD)
	(data["run"] as Dictionary).erase(BLOCK_MAP_FIELD)
	(data["run"] as Dictionary).erase(BLOCK_ACTIVE_HEART_FIELD)
	if organica_mirror_active():
		var maps: Dictionary = data["coop_maps"]
		maps["world_destinations"] = []
		maps["stations"] = []
		maps["local_destination"] = &""
		maps["organica_chart"] = organica.chart(OrganicaState.MAP_GUEST_SLOT,
			_organica_room_id(guest_view_sector()))
		data["b"] = _organica_mirror_banner
		data["hint"] = "Reste sur la porte de retour pour retrouver l’hôte."
		data["o"] = []
		data["cf"] = {}
		data.erase("coop_travel_preview")
		data.erase("coop_travel_reply")
		return data  # aucune méta de décor ni de trajet propre à la salle de l’hôte
	if not _guest_successions.is_empty():
		data["clan_successions"] = _guest_successions.duplicate(true)
	if not _clan_report.is_empty() and encounter == SectorDefs.START:
		data["clan_report"] = _clan_report
	if _latest_fallen_name != "":
		data["clan_fallen"] = _latest_fallen_name
	if amber_marker != null:
		data["amber"] = {"p": amber_marker.position, "site": amber_marker.site,
			"ready": amber_marker.examinable, "open": amber_marker.opened}
	if faction_post != null:
		data["post_owner"] = faction_post.faction
	if mist_marker != null:
		data["piquet"] = mist_marker.state()
	if branch_altar != null:
		data["altar"] = branch_altar.position
	if not _altar_reply.is_empty():
		data["altar_reply"] = _altar_reply.duplicate()
	if poulie != null:
		data["poulie"] = {"c": poulie.crans.duplicate(), "s": poulie.solved, "ok": poulie.confirmed}
	return data


func client_apply_snapshot(snap: Dictionary) -> void:
	if coop_biomes_active and int(snap.get("sv", 0)) < _client_announced_visit:
		return
	var reloaded: bool = _client_reload_pending
	_client_reload_pending = false
	if snap["e"] != encounter or int(snap.get("sv", 0)) != _client_sector_version:
		var next_visit := int(snap.get("sv", 0))
		var climber := local_hero()
		_cancel_guest_camera_wait()  # une visite différente annule la présentation en attente
		if (encounter == PuitsCloisons.ID and snap["e"] == BiomeLayout.FORET_ENTRY
				and _cloche_remote_active and not _client_loading and is_instance_valid(climber)):
			_expedition_guest_camera_pixel = climber.get_global_transform_with_canvas() * climber.visual_offset
			_expedition_guest_camera_visit = next_visit
			climber.hide()  # n'affiche jamais des pieds des Puits dans le repère Forêt
		var g: Dictionary = snap.get("gen", {})
		var next_block: Variant = g.get(OrganicaBlockWire.KEY)
		var keep_beasts: bool = (organica_block_mount != null and net_config.get(OrganicaBlockWire.KEY, false) == true
			and next_block is Dictionary and next_block.get("seed") == _block_wire_state.get("seed")
			and OrganicaBlockWire.verify(organica_block_mount.layout, next_block))
		if keep_beasts:
			net.client_park_block_beasts(snap["n"], self)
		_clear_organica_block()
		net.client_reset_prediction()
		_client_sector_version = int(snap.get("sv", 0))
		if g != _client_gen:
			_client_grid = PackedByteArray()
		_client_gen = g
		net.client_clear_entities(keep_beasts)
		_client_grid_def = {}
		coop_biomes_active = snap.get("coop_v4", false) == true
		if coop_biomes_active:
			biome_mode = true
		refuge_bourg = coop_biomes_active and snap.get("bourg", false) == true
		_cloche_apply_flags(snap.get("cl", []) if coop_biomes_active else [])
		_coop_pending_room = {}
		_coop_client_maps = {}
		_coop_plan_blocked = false
		coop_client_fingerprint = ""
		if coop_biomes_active:
			client_load_failed = false
			net.client_begin_coop_visit()
		if coop_biomes_active and not ENCOUNTERS.has(snap["e"]) and StringName(snap["e"]) != PuitsCloisons.ID:
			_client_load_coop_room(snap["e"])
		else:
			load_sector(snap["e"])
		net.note_local_stall()
		reloaded = true
		# Journal de l'invité : changements de secteur aussi (les dégâts y sont regroupés).
		if session_log != null and ENCOUNTERS.has(snap["e"]):
			session_log.sector(String(snap["e"]), ENCOUNTERS[snap["e"]]["title"])
	if coop_biomes_active:
		_cloche_apply_flags(snap.get("cl", []))
		_cloche_apply_remote(snap.get("cl", []))
	if snap.has(OrganicaBlockWire.KEY):
		var packet: Variant = snap[OrganicaBlockWire.KEY]
		if net_config.get(OrganicaBlockWire.KEY, false) != true or not packet is Dictionary \
				or not packet.get("revision") is int or organica_block_mount == null:
			return
		var revision: int = packet["revision"]
		if revision < _block_client_revision or _client_loading:
			return
		if revision != _block_client_revision:
			var remote_zone: Variant = packet.get("zone")
			if not remote_zone is Dictionary or not _accept_block_mount(remote_zone, revision):
				hud.banner = "Organica bloc : preuve de zone différente. Rejoins de nouveau le groupe."
				return
			var shown: Variant = packet.get("host_room", remote_zone["focus"])
			if not shown is int or shown not in organica_block_mount.zone_ids():
				shown = remote_zone["focus"]
			_block_record_room(NetSync.HOST_SLOT, shown)
			_block_display_focus(shown, false)
		elif packet.has("zone") and (not packet["zone"] is Dictionary or packet["zone"].get("hash") != _block_wire_state.get("hash")):
			return
		var guest_room: Variant = packet.get("guest_room", -1)
		if guest_room is int and guest_room in organica_block_mount.zone_ids():
			_block_record_room(NetSync.GUEST_SLOT, guest_room)
			_block_sync_other_portals()
			hud.encounter_name = "Organica · Couloir" if organica_block_mount.layout["rooms"][guest_room]["corridor"] \
				else "Organica · Salle %d" % guest_room
		if _block_sent_ack != revision:
			_block_sent_ack = revision
			net.reply_block_zone(_client_sector_version, revision, _block_wire_state.get("hash", ""))
	var gs: Array = snap.get("g", [])
	if coop_biomes_active:
		var gate_states: Dictionary = snap.get("vg", {})
		for gate: SectorGate in gates:
			var state: Array = gate_states.get(String(gate.id()), [])
			if state.size() == 3:
				gate.is_open = state[0]
				gate.hold = state[1]
				gate.visible = state[2]
	else:
		for i: int in mini(gs.size(), gates.size()):
			gates[i].is_open = gs[i][0]
			gates[i].hold = gs[i][1]
	var seen: Dictionary = {}
	for entry: Array in snap["h"]:
		var slot: int = entry[0]
		seen[slot] = true
		var h := hero_for_slot(slot)
		var created: bool = false
		if h == null:
			h = HERO_SCENE.instantiate()
			h.player_slot = slot
			h.data = hero_data_by_id(entry[1]["d"])
			add_child(h)
			_make_display_only(h)
			heroes[slot] = h
			created = true
		# Héros local de l'invité : prédit (mouvement seul), les autres restent de simples affichages.
		var local_predicted: bool = slot == local_slot and net.prediction_enabled and not net.client_rescue_frozen
		if local_predicted and not h.predicted:
			_make_predicted(h)
			created = true
		elif not local_predicted and h.predicted:
			h.predicted = false
			_make_display_only(h)
		if slot == local_slot:
			_watch_local_hero(h)
		h.show_player_tag = true
		h.show_member_tag = encounter == SectorDefs.START
		# Héros changé (au refuge) : l'historique de prédiction ne vaut plus -> recalage franc.
		var swapped: bool = h.data != null and h.data.hero_id != entry[1]["d"]
		h.apply_net_state(entry[1], hero_data_by_id)
		if (_expedition_guest_camera_visit == _client_sector_version and slot == local_slot
				and encounter == BiomeLayout.FORET_ENTRY and not _client_loading):
			var feet: Variant = entry[1].get("p")
			if feet is Vector2 and feet.is_finite():
				# L'instantané porte déjà la position dans le nouveau repère. Ne pas afficher
				# un pas de rendu avec les coordonnées des Puits avant la réconciliation.
				_expedition_guest_camera_visit = -1
				h.global_position = feet
				h.visual_offset = Vector2.ZERO
				h.show()
				camera.global_position = h.global_position + CAMERA_OFFSET
				camera.reset_smoothing()
				camera.force_update_scroll()
				if absf(feet.x - EXPEDITION_SPLICE_FORET_ANCHOR.x) < 48.0:
					_expedition_camera_splice = (h.get_global_transform_with_canvas().origin - _expedition_guest_camera_pixel).round()
					_expedition_camera_elapsed = 0.0
					camera.offset += _expedition_camera_splice
					camera.force_update_scroll()
		if _client_loading:
			if h.predicted:
				h.process_mode = Node.PROCESS_MODE_DISABLED
			_client_reload_pending = _client_reload_pending or reloaded
		elif h.predicted and entry[1].has("mv"):
			net.queue_reconcile(h, entry[1]["mv"], int(snap.get("ack", -1)), reloaded or created or swapped,
				int(snap.get("test_input_disruptions", -1)))
	for slot: int in heroes.keys():
		if not seen.has(slot) and slot != NetSync.HOST_SLOT:
			var stale := hero_for_slot(slot)
			if stale != null:
				stale.queue_free()
			heroes.erase(slot)
	if not (coop_biomes_active and _client_loading):
		net.client_apply_entities(snap["n"], actors)


## J8 : grille autoritaire reçue de l'hôte (repli quand la carte locale diverge). Acceptée seulement si elle
## vise le secteur, la VISITE et l'identité complète en cours, et si sa grille correspond à l'empreinte de
## l'hôte ; sinon ignorée (l'invité reste en chargement et redemande).
func client_receive_grid(sector: StringName, visit: int, gen: Dictionary, data: PackedByteArray) -> void:
	if sector != encounter:
		net.note_ignored("sector")
		return
	if visit != _client_sector_version:
		net.note_ignored("visit")  # réponse tardive : une autre visite de ce secteur
		return
	if visit < _client_announced_visit:
		net.note_ignored("announced")  # l'hôte a déjà annoncé (fiable) une visite plus récente
		return
	if gen != _client_gen:
		net.note_ignored("identity")
		return
	if not _client_loading:
		net.note_ignored("idle")
		return
	if gen.get("p", "") == "coop_v4":
		if _coop_plan_blocked or _coop_pending_room.is_empty():
			net.note_ignored("plan")
			return
		var raw: Variant = MapPool.unpack(data, MapPool.NET_MAX_RAW)
		if not BiomeLayout.coop_apply_geometry(_coop_pending_room, raw, String(gen.get("geometry", ""))):
			net.note_ignored("invalid")
			return
		var room := _coop_pending_room
		_coop_pending_room = {}
		_client_reload_pending = true
		client_load_failed = false
		load_sector(sector, String(gen.get("entry", "")), room)
		net.note_local_stall()
		return
	var def := SectorBuilder.from_grid_bytes(sector, gen, data)
	if def.is_empty():
		net.note_ignored("invalid")
		return
	_client_grid = data
	_client_grid_def = def
	_client_reload_pending = true
	net.client_clear_entities()
	load_sector(encounter)
	net.note_local_stall()


## Bannière, résultats, consigne de passage et état d'expédition (fiables, quand ils changent).
## Méta et instantanés voyagent sur des canaux différents : une méta d'un secteur que l'invité
## n'a pas encore chargé est mise en attente, puis appliquée au chargement de ce secteur.
func client_apply_meta(m: Dictionary) -> void:
	_apply_altar_reply(m.get("altar_reply"))
	_apply_guest_successions(m.get("clan_successions"))
	_client_announced_visit = maxi(_client_announced_visit, int(m.get("sv", -1)))
	var visit: int = int(m.get("sv", -1))
	if coop_biomes_active and visit < _client_sector_version:
		return
	if visit > _client_sector_version or (visit == _client_sector_version and _client_loading):
		_pending_meta = m
		return
	_apply_meta_now(m)


func _apply_pending_meta() -> void:
	if not _pending_meta.is_empty() and int(_pending_meta.get("sv", -1)) <= _client_sector_version:
		var m: Dictionary = _pending_meta
		_pending_meta = {}
		if not coop_biomes_active or int(m.get("sv", -1)) == _client_sector_version:
			_apply_meta_now(m)


func _apply_meta_now(m: Dictionary) -> void:
	if encounter == SectorDefs.CONVERGENCE and int(m.get("sv", -1)) == _client_sector_version and not _client_loading:
		_show_faction_post(m.get("post_owner"))
	_latest_fallen_name = String(m.get("clan_fallen", ""))
	var clan_report: Variant = m.get("clan_report")
	if encounter == SectorDefs.START and clan_report is Dictionary and clan_report.get("id", "") != _seen_clan_report:
		_seen_clan_report = clan_report["id"]
		hud.show_report(clan_report["report"])
	if int(m.get("sv", -1)) == _client_sector_version and not _client_loading and m.get("amber") is Dictionary:
		_show_amber(m["amber"])
	if int(m.get("sv", -1)) == _client_sector_version and not _client_loading and m.get("piquet") is Dictionary:
		_show_mist_marker(m["piquet"])
	if int(m.get("sv", -1)) == _client_sector_version and not _client_loading and m.get("altar") is Vector2:
		_show_branch_altar(m["altar"])
	if int(m.get("sv", -1)) == _client_sector_version and not _client_loading and m.get("poulie") is Dictionary and poulie != null:
		poulie.show_state(m["poulie"])
	hud.banner = m.get("b", "")
	if _save_alert != "":
		hud.banner += ("\n" if hud.banner != "" else "") + _save_alert
	outcomes.assign(m.get("o", []))
	gate_hint = m.get("hint", "")
	run = m.get("run", run)
	if coop_biomes_active:
		_coop_client_maps = m.get("coop_maps", {})
		var wallet: Variant = m.get("coop_gold", Vector2i.ZERO)
		_client_coop_gold = wallet if wallet is Vector2i else Vector2i.ZERO
		var saved_gold: Variant = m.get("cb16_preserved_gold", -1)
		_cb16_client_preserved_gold = saved_gold if saved_gold is int else -1
		var preview: Dictionary = m.get("coop_travel_preview", {})
		if preview.is_empty():
			_coop_prepared_arrival = {}
		else:
			_client_check_coop_travel(preview)
		var reply: Dictionary = m.get("coop_travel_reply", {})
		if not reply.is_empty() and reply != _coop_travel_reply:
			_coop_travel_reply = reply
			_show_coop_travel_error(reply.get("reason", "Voyage indisponible."))
		elif hud.banner.begins_with("Chargement impossible") or hud.banner.begins_with("Voyage annulé"):
			if pause_menu.visible:
				pause_menu.show_travel_error(hud.banner)
	conflict_view = m.get("cf", {})
	if int(m.get("sv", -1)) == _client_sector_version and not _client_loading:
		_sync_mist_veil()
	if ENCOUNTERS.has(encounter) and ENCOUNTERS[encounter]["kind"] == "lair":
		hud.encounter_name = _lair_title(ENCOUNTERS[encounter]["title"])


func _make_display_only(h: Hero) -> void:
	h.use_device_input = false
	h.process_mode = Node.PROCESS_MODE_DISABLED


## Héros local de l'invité : présent dans la physique pour simuler SON mouvement, piloté par
## NetSync (prédiction/réconciliation) ; jamais de combat local.
func _make_predicted(h: Hero) -> void:
	h.use_device_input = false
	h.predicted = true
	h.process_mode = Node.PROCESS_MODE_INHERIT


# --- Entrées ------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Rumble.stop()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		request_quit()


# --- Pause et fermeture volontaire (stabilisation J6) ------------------------------

## Expédition en cours qu'une fermeture volontaire ferait abandonner (hôte ou solo seulement).
func _is_expedition_sector() -> bool:
	return _room_entry != "" or SectorDefs.is_run_sector(encounter)


func quit_is_abandon() -> bool:
	if _block_checkpoint_exit() or _is_organica_web_trial() or _organica_split_quit_preserves_checkpoint():
		return false
	return not _is_remote_view() and expedition_live() \
		and _is_expedition_sector() and encounter != SectorDefs.START and not _final_web_write \
		and (WorldGraph.extended_enabled(run) or not _final_confirmed(run))


func pause_stops_world() -> bool:
	return not net.is_host() and not _is_remote_view()


func quit_effect() -> StringName:
	if _block_checkpoint_exit() or _organica_web_checkpoint_exit() or _organica_split_quit_preserves_checkpoint():
		return &"checkpoint"
	return &"abandon" if quit_is_abandon() else &"leave"


func _organica_web_checkpoint_exit() -> bool:
	return _is_organica_web_trial() and in_organica_rooms() and run.get(ORGANICA_WEB_RUN_FLAG) == true


func _block_checkpoint_exit() -> bool:
	return is_instance_valid(organica_block_mount) and not _is_remote_view() and not save_dir.is_empty() \
		and expedition_live() and _respawn_timer < 0.0 and not hero.is_dead() and not coop_rescue_waiting()


var _block_exit_pending := false


func _save_block_checkpoint_exit() -> bool:
	if _block_exit_pending:
		return false
	if not _block_checkpoint_exit():
		return true
	_step_organica_block(hero, false)
	if not write_recovery(_room_entry):
		if pause_menu != null:
			pause_menu.open(true) # le bouton d’origine masque la boîte avant d’émettre
			pause_menu.say("Impossible d’enregistrer une position sûre. La partie reste ouverte et l’ancienne reprise est conservée.")
		return false
	if not OS.has_feature("web") or not save_dir.begins_with("user://"):
		return true
	# Ne pas fermer le moteur tant que l’IndexedDB n’a pas confirmé le nouveau point.
	_block_exit_pending = true
	pause_menu.open(true)
	pause_menu.say("Enregistrement dans le navigateur. Garde cet onglet ouvert.")
	var path := SaveStore.recovery_path(save_dir)
	var status := SaveStore.web_recovery_status(path)
	while status == "pending":
		await get_tree().create_timer(0.10, true).timeout
		status = SaveStore.web_recovery_status(path)
	_block_exit_pending = false
	if not pause_menu.visible or not pause_menu.confirming:
		return false # la personne a annulé pendant l’attente
	if status != "confirmed":
		pause_menu.open(true)
		pause_menu.say("Le navigateur n’a pas confirmé la sauvegarde. Réessaie ou reprends la partie.")
		return false
	pause_menu.hide()
	return true


func quit_warning() -> String:
	if _block_checkpoint_exit():
		return "Ta salle et une position sûre sont enregistrées avant de quitter. Dans un couloir, la reprise garde la dernière salle."
	if _organica_web_checkpoint_exit():
		return ("Le dernier seuil enregistré de l’essai reste à part. Relance « Essayer Organica » pour reprendre. "
			+ "Les actions depuis ce seuil ne sont pas toutes conservées.")
	if _organica_split_quit_preserves_checkpoint():
		return ORGANICA_SPLIT_RECOVERY_WARNING
	if quit_is_abandon():
		return "Quitter maintenant ABANDONNE l'expédition : elle comptera comme un échec (conséquences du conflit appliquées, reliques et objets de l'expédition perdus). Le monde sera sauvegardé. Une simple pause, elle, ne compte jamais comme un abandon."
	if _is_remote_view():
		return "Vous quittez la partie de l'hôte. Votre place vous reste réservée environ 2 minutes ; l'expédition de l'hôte continue."
	return "Le monde est déjà sauvegardé (refuge ou arène de test)."


## Échap / Start : ouvre ou ferme la pause. Croix de la fenêtre : demande de fermeture.
func toggle_pause() -> void:
	if pause_menu.visible:
		pause_menu.close()
	else:
		_open_pause(false)


func request_quit() -> void:
	_open_pause(true)


## Héros dont les gestes font vibrer la manette : celui du joueur local, jamais l'autre joueur.
var _rumble_hero: Hero


func _bind_rumble(h: Hero) -> void:
	if _rumble_hero != null and is_instance_valid(_rumble_hero):
		_rumble_hero.gesture.disconnect(_on_local_gesture)
		_rumble_hero.hurt.disconnect(_on_local_hurt)
	_rumble_hero = h
	if h != null:
		h.gesture.connect(_on_local_gesture)
		h.hurt.connect(_on_local_hurt)


func _on_local_gesture(id: StringName) -> void:
	if not pause_menu.visible:
		Rumble.play(id)


func _on_local_hurt(_info: DamageInfo) -> void:
	_on_local_gesture(&"hurt")


## La pause actuelle vient d'une manette débranchée : elle se ferme seule au rebranchement.
var _pad_lost: bool = false


## Manette utilisée débranchée : pause (coop : le menu s'ouvre, le monde continue, comme une pause ordinaire). Au
## rebranchement, la partie reprend, sauf si le joueur a ouvert un autre écran ou déjà repris au clavier.
func _on_joy_connection(device: int, connected: bool) -> void:
	if connected:
		if _pad_lost:
			InputHints.last_pad = device
			InputHints.using_pad = true
			var waiting: bool = pause_menu.visible and pause_menu.on_main_page()
			_pad_lost = false
			if waiting:
				pause_menu.close()
		return
	if device != InputHints.last_pad:
		return
	Rumble.stop()
	if not InputHints.using_pad:
		return
	InputHints.last_pad = -1
	if pause_menu.visible:
		return
	_pad_lost = true
	_open_pause(false)
	pause_menu.say("Manette débranchée. Rebranchez-la pour reprendre, ou continuez au clavier.")


func _open_pause(ask_quit: bool) -> void:
	if _organica_archive_waiting:
		return
	Rumble.stop()
	pause_menu.open(ask_quit)
	if pause_stops_world():
		get_tree().paused = true
	_set_local_controls(false)


func _on_pause_closed() -> void:
	_pad_lost = false
	if not coop_rescue_waiting():
		get_tree().paused = false  # Annuler ne déverrouille pas le délai de secours.
	else:
		hud.focus_rescue_panel()
	# Revue J7 : rendre les commandes un court instant APRÈS la fermeture (B ferme la pause et sert
	# aussi à l'esquive : sans ce délai, la même pression déclencherait une esquive).
	get_tree().create_timer(0.15, true).timeout.connect(func() -> void:
		if is_inside_tree() and not pause_menu.visible:
			_set_local_controls(true))


## Pendant le menu, les commandes du joueur local ne pilotent plus son héros (coop : le monde continue).
func _set_local_controls(enabled: bool) -> void:
	if _is_remote_view():
		net.use_device_input = enabled
		if not enabled:
			net.local_intent.copy_from(HeroIntent.new())
		return
	var h := hero_for_slot(NetSync.HOST_SLOT)
	if h != null and net_config.has("mode"):
		h.use_device_input = enabled
		if not enabled:
			h.intent = HeroIntent.new()


## Fermeture confirmée. Expédition en cours (hôte/solo) : ABANDON — l'expédition compte comme un
## échec, ses conséquences sont appliquées et le monde est sauvegardé au refuge, le point de reprise
## effacé ; aucun PV ni objet n'est rendu. Ailleurs : fermeture simple. Puis le jeu se ferme.
func confirm_voluntary_quit() -> void:
	if not await _save_block_checkpoint_exit():
		return
	var rescue_abandon := coop_rescue_waiting()
	_end_coop_rescue()
	get_tree().paused = false
	if quit_is_abandon():
		if rescue_abandon:
			_write_rescue_abandon()
		_arrival_reason = "echec" if not rescue_abandon and not _fallen_this_run.is_empty() else "abandon"
		_voluntary_quit = _arrival_reason == "abandon"
		load_sector(SectorDefs.START)
		save_log.append("abandon volontaire (fermeture confirmée)")
	if session_log != null:
		session_log.close("fermeture par le joueur")
	if _is_remote_view():
		net.close()
	if quit_after_abandon:
		get_tree().quit()


## Retour au menu principal (même règle d'abandon que pour quitter ; l'hôte ferme sa session).
func confirm_return_to_menu() -> void:
	var saved_block := _block_checkpoint_exit()
	if not await _save_block_checkpoint_exit():
		return
	var rescue_abandon := coop_rescue_waiting()
	_end_coop_rescue()
	get_tree().paused = false
	var protected_exit := _organica_split_quit_preserves_checkpoint()
	if quit_is_abandon():
		if rescue_abandon:
			_write_rescue_abandon()
		_arrival_reason = "echec" if not rescue_abandon and not _fallen_this_run.is_empty() else "abandon"
		_voluntary_quit = _arrival_reason == "abandon"
		_coop_rescue_leaving_to_menu = rescue_abandon and quit_after_abandon
		load_sector(SectorDefs.START)
		_coop_rescue_leaving_to_menu = false
		save_log.append("abandon volontaire (retour au menu)")
	if session_log != null:
		session_log.close("retour au menu")
	net.close()
	if quit_after_abandon:
		if protected_exit:
			MainMenu.suppress_direct_launch_once = true
			MainMenu.last_message = "Dernier seuil commun d’Organica conservé."
		elif rescue_abandon:
			MainMenu.suppress_direct_launch_once = true
		elif saved_block:
			MainMenu.suppress_direct_launch_once = true
			MainMenu.last_message = "Salle et position sûre enregistrées dans le bloc Organica."
		elif _organica_web_checkpoint_exit():
			MainMenu.last_message = "Pour retrouver le dernier seuil enregistré, choisis « Essayer Organica »."
		get_tree().change_scene_to_file(MENU_SCENE)
		queue_free()


var _voluntary_quit: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if client_load_failed and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_R:
			client_retry_load()
			get_viewport().set_input_as_handled()
			return
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			request_quit()
			get_viewport().set_input_as_handled()
			return
	if client_load_failed and event is InputEventJoypadButton and (pause_menu == null or not pause_menu.visible):
		if event.is_action_pressed("ui_accept"):
			client_retry_load()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			request_quit()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if pause_menu != null and pause_menu.visible:
		return
	if event.is_action_pressed("interact") and _cb16_exit_confirm():
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("swap_hero"):
		ask_swap_hero()
	elif _is_remote_view():
		return
	elif (not dev_mode or SectorDefs.is_run_sector(encounter)) and (event.is_action_pressed("encounter_1") or event.is_action_pressed("encounter_2") \
			or event.is_action_pressed("encounter_3") or event.is_action_pressed("encounter_next")):
		# Revue J6 : raccourcis de TEST inactifs pendant une expédition (ils permettaient de
		# quitter un échec ou une expédition sans conséquence).
		return
	elif event.is_action_pressed("encounter_1"):
		load_sector(&"training")
	elif event.is_action_pressed("encounter_2"):
		load_sector(&"grunts")
	elif event.is_action_pressed("encounter_3"):
		load_sector(&"boss")
	elif event.is_action_pressed("encounter_next"):
		var i: int = ENCOUNTER_ORDER.find(encounter)
		load_sector(ENCOUNTER_ORDER[(i + 1) % ENCOUNTER_ORDER.size()])
	else:
		return
	get_viewport().set_input_as_handled()


# --- Construction -------------------------------------------------------------

## Ces postes ne comptent ni pour le nettoyage d’une salle, ni pour un verrou ou une victoire de boss.
func _spawn_expedition_mob(species: StringName, feet: Vector2) -> Beast:
	var mob := Bestiary.create(species)
	mob.position = feet
	mob.set_meta(&"cloche_faune_essai", true)
	actors.add_child(mob)
	return mob


func _spawn(scene: PackedScene, pos: Vector2) -> Node2D:
	var node: Node2D = scene.instantiate()
	node.position = pos
	actors.add_child(node)
	return node


## Lieu d'habillage courant (&"" = ancien rendu) : lu par les éléments de décor (obstacles destructibles).
func decor_place() -> StringName:
	return _decor_place


func _add_block(rect: Rect2, one_way: bool, visual_rect: bool = true) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = one_way
	body.add_child(collision)
	var skin: Node2D = SectorDecor.make_block_skin(_decor_place, rect, one_way) if visual_rect and _decor_place != &"" else null
	if skin != null:
		body.add_child(skin)
	elif visual_rect:
		var visual := ColorRect.new()
		visual.color = PLATFORM_COLOR if one_way else GROUND_COLOR
		visual.size = rect.size
		visual.position = -rect.size / 2.0
		body.add_child(visual)
	# Repérable par rectangle : le phénomène surnaturel peut effacer une plateforme du présent.
	body.set_meta(&"rect", rect)
	body.add_to_group(&"terrain_blocks")
	level.add_child(body)


## Puits « Cloisons » : UN corps statique, un SegmentShape2D par face de la coupe, couche monde.
func _add_cloisons_body(segments: Array) -> void:
	var body := StaticBody2D.new()
	body.name = "CloisonsBody"
	body.collision_layer = Combat.WORLD_MASK
	body.collision_mask = 0
	for item: Variant in segments:
		var row: Array = item
		var shape := SegmentShape2D.new()
		shape.a = row[0]
		shape.b = row[1]
		var collision := CollisionShape2D.new()
		collision.shape = shape
		body.add_child(collision)
	level.add_child(body)


func _add_retenue_art() -> void:
	var path: String = "res://art/enemies/boss_final/retenue.png"
	if not SpriteArt.enabled or not ResourceLoader.exists(path):
		return
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return
	_retenue_art = Sprite2D.new()
	_retenue_art.name = "ConduitesRetenue"
	_retenue_art.texture = texture
	_retenue_art.vframes = 2
	_retenue_art.position = Vector2(320, 155)
	_retenue_art.z_index = -9
	_retenue_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	level.add_child(_retenue_art)


func _update_retenue_art() -> void:
	if not is_instance_valid(_retenue_art) or _retenue_art.frame == 1:
		return
	# La réplique du Veilleur arrive dans Actors avec la même phase DEAD.
	if _is_remote_view():
		for actor: Node in actors.get_children():
			if is_instance_valid(actor) and actor is BossVeilleur and actor.phase == Enemy.Phase.DEAD:
				_retenue_art.frame = 1
				return
	elif is_instance_valid(tier_boss) and tier_boss.phase == Enemy.Phase.DEAD:
		_retenue_art.frame = 1
		return
	if _final_confirmed(run):
		_retenue_art.frame = 1


## Fond teinté par secteur : chaque lieu reste reconnaissable (géographie cohérente).
func _add_backdrop(width: float, height: float, tint: Color, sector: StringName = &"") -> void:
	_decor_place = &""
	if sector != &"":
		var place := SectorDecor.place_for(sector)
		var parallax: Node2D = SectorDecor.make_backdrop(place, camera) if SectorDecor.has_place(place) else null
		if parallax != null:
			parallax.name = "Backdrop"
			_decor_place = place
			level.add_child(parallax)
			return
	var top: float = 360.0 - height
	var sky := ColorRect.new()
	sky.color = tint.darkened(0.35)
	sky.position = Vector2(-16, top - 40)
	sky.size = Vector2(width + 32, height + 80)
	sky.z_index = -20
	level.add_child(sky)
	var count: int = int(width / 150.0) + 1
	for i: int in count:
		var r := ColorRect.new()
		r.color = tint
		r.size = Vector2(90 + (i * 37) % 70, 120 + (i * 53) % 110 + (height - 360.0) * 0.6)
		r.position = Vector2(i * 150 + 20, 320 - r.size.y)
		r.z_index = -10
		level.add_child(r)


## Vue distante : instance invitée (connectée ou dont la session vient de se terminer).
## Elle ne simule rien et ne peut pas faire apparaître d'ennemis.
func _is_remote_view() -> bool:
	return net.is_client() or net.client_session_ended


func _exit_tree() -> void:
	_cloche_checkpoint()
	if coop_rescue_waiting() and get_tree().process_frame.is_connected(_tick_coop_rescue):
		get_tree().process_frame.disconnect(_tick_coop_rescue)
	if _organica_split_marked_viewport and get_viewport() != null:
		get_viewport().remove_meta(&"organica_bench_target_world")
	if Input.joy_connection_changed.is_connected(_on_joy_connection):
		Input.joy_connection_changed.disconnect(_on_joy_connection)
	_free_pregen()
	# Hors de l'arène (menu), la fenêtre se ferme normalement.
	if get_tree() != null:
		get_tree().auto_accept_quit = true
		get_tree().paused = false
	if save_session_lease != null:
		save_session_lease.release()
		save_session_lease = null


## Journal de session : dégâts subis par le joueur LOCAL (par source), chutes et relèves.
func _watch_local_hero(h: Hero) -> void:
	if session_log == null or h == null or h.has_meta(&"journal"):
		return
	h.set_meta(&"journal", true)
	h.hurt.connect(func(info: DamageInfo) -> void: session_log.damage(info.amount, String(info.ability_id)))
	h.died.connect(func() -> void: session_log.note("le joueur local est à terre (%s)" % encounter))
	h.revived.connect(func() -> void: session_log.note("le joueur local est relevé"))


# --- Progression V2.5 (talents, voies, arme, récompenses, améliorations d'expédition) --------------

## Résumés de combat du joueur local (un par héros), envoyés à l'hôte par l'invité.
func progress_summaries() -> Dictionary:
	var out: Dictionary = {}
	if profile == null:
		return out
	for h: StringName in ProgressDefs.TREES:
		out[h] = ProgressBook.combat_summary(profile.progress, h)
		if h == BranchAltar.HERO:
			out[h]["paths"] = ProgressBook.hero(profile.progress, h)["paths"].duplicate()
	return out


func mark_progress_dirty() -> void:
	_progress_dirty = true


## Réapplique talents, voie et arme au héros de chaque joueur (le sien : son profil ; l'invité, chez l'hôte : son résumé).
func _sync_progress() -> void:
	for slot: int in heroes:
		var h := hero_for_slot(slot)
		if h == null or h.data == null:
			continue
		if not _progress_dirty and StringName(h.get_meta(&"prog_for", &"")) == h.data.hero_id:
			continue
		var summary: Dictionary = {}
		if slot == local_slot and profile != null:
			summary = ProgressBook.combat_summary(profile.progress, h.data.hero_id)
		elif net.is_host() and slot == NetSync.GUEST_SLOT:
			summary = net.guest_progress.get(h.data.hero_id, {})
		var kit := h.kit as FaucheuseKit
		var had_army := kit != null and kit.has_skill(h, &"armee_eternelle")
		h.progress_summary = summary
		h.refresh_stats()
		if had_army and not _is_remote_view() and not kit.has_skill(h, &"armee_eternelle"):
			kit._trim_servants(h)
		h.set_meta(&"prog_for", h.data.hero_id)
	_progress_dirty = false


## Poids d'une victoire : celui de la créature (fantassin = 1), doublé pour une élite ; chefs à part.
static func kill_threat(enemy: Enemy) -> float:
	if enemy is FactionUnit:
		return 0.0
	if enemy is BossDraft or enemy is BossEsprit:
		return 4.0
	if enemy is TierBoss:
		return 6.0
	if enemy is Beast:
		var b := enemy as Beast
		return Bestiary.threat_of(b.species) * (2.0 if b.variant == Beast.Variant.ELITE else 1.0)
	return 1.0


## Récompenses d'une victoire (hôte) : chaque joueur qui a frappé la créature dans les 10 dernières secondes
## (participation réelle : aucune récompense pour une mort sans lui, V2.6).
func _award_kill(enemy: Enemy) -> void:
	if _is_remote_view() or not is_instance_valid(enemy):
		return
	if coop_biomes_active:
		if enemy.has_meta(&"coop_kill_awarded"):
			return
		enemy.set_meta(&"coop_kill_awarded", true)
	var threat: float = kill_threat(enemy)
	if threat <= 0.0:
		return
	var is_mini: bool = enemy is Beast and Bestiary.MINIBOSSES.has((enemy as Beast).species)
	var elite: bool = is_mini or enemy is TierBoss or enemy is BossDraft or (enemy is Beast and (enemy as Beast).variant == Beast.Variant.ELITE)
	var essence: int = ProgressDefs.ESSENCE_CHIEF if (is_mini or enemy is TierBoss or enemy is BossDraft) else (ProgressDefs.ESSENCE_ELITE if elite else 0)
	# V3.2 : âmes pour le dernier héros à avoir frappé (une seule attribution par élimination).
	var killer: int = enemy.last_hero_hit_slot if coop_biomes_active else enemy.killer_slot
	var kh := hero_for_slot(killer) if killer > 0 else null
	if kh != null and kh.kit != null:
		kh.kit.on_kill(kh, enemy)
	for slot: Variant in enemy.last_hit_by:
		if enemy._clock - float(enemy.last_hit_by[slot]) > 10.0:
			continue
		var h := hero_for_slot(int(slot))
		if h == null or h.data == null:
			continue
		var st: Dictionary = {&"kills": 1}
		if elite:
			st[&"elites"] = 1
		var post: String = enemy.get_meta(LEGACY_REWARD_POST, "")
		award(int(slot), h.data.hero_id, roundi(threat * ProgressDefs.XP_PER_THREAT),
			roundi(threat * ProgressDefs.GOLD_PER_THREAT), essence, st, ("kill:" + post) if not post.is_empty() else "")


func _on_progress_stat(stat: StringName, h: Hero) -> void:
	if not _is_remote_view() and h.data != null:
		award(h.player_slot, h.data.hero_id, 0, 0, 0, {stat: 1})


## Donne XP, or, essence et compteurs de défis à un joueur : le local dans son profil, l'invité par le réseau.
func award(slot: int, hero_id: StringName, xp: int, gold: int, essence: int, st: Dictionary, legacy_event: String = "") -> void:
	# Revue ChatGPT (lot 5) : la salle d'essai du Geôlier ne touche à aucun profil (hôte ni invité).
	if encounter == SectorDefs.GEOLIER_TEST or _coop_c1_reward_excluded(slot):
		return
	if coop_biomes_active and _room_entry != "" and gold > 0:
		BiomeRoomState.add_coop_gold(run, slot, gold)
		gold = 0
	if coop_biomes_active and net.is_host() and _room_entry != "":
		var recipient := net.coop_reward_recipient(slot)
		if not recipient.is_empty() and (xp > 0 or essence > 0 or not st.is_empty()):
			_coop_profile_reward_serial += 1
			var id := "%s:%d:%d:%d" % [_coop_reward_expedition(), slot, sector_version, _coop_profile_reward_serial]
			var batch: Dictionary = _coop_sector_profile_rewards.get_or_add(recipient, {})
			batch[id] = {"hero": hero_id, "xp": xp, "essence": essence, "stats": st.duplicate()}
		return
	if slot == local_slot:
		if profile == null:
			return
		var level_before: int = ProgressBook.level(profile.progress, hero_id)
		if _room_entry != "" and gold > 0:
			run["biome_gold"] = int(run.get("biome_gold", 0)) + gold
			gold = 0
		if _room_entry != "" and (xp > 0 or essence > 0 or not st.is_empty()):
			var rewards: Array = run.get("profile_rewards", [])
			rewards.append({"hero": hero_id, "xp": xp, "essence": essence, "stats": st.duplicate()})
			run["profile_rewards"] = rewards
		var opened := ProgressBook.add_rewards(profile.progress, hero_id, xp, gold, essence, st)
		_run_gold += gold
		if ProgressBook.level(profile.progress, hero_id) > level_before:
			hud.banner = "Niveau %d atteint : un point de talent à placer au refuge" % ProgressBook.level(profile.progress, hero_id)
		for p: StringName in opened:
			hud.banner = "Voie débloquée : %s (à choisir au refuge)" % ProgressDefs.PATHS[p]["label"]
	elif slot == NetSync.GUEST_SLOT and net.is_host():
		var identity := ""
		if not legacy_event.is_empty() and not biome_run and expedition_live():
			var run_id: String = str(run.get(SaveStore.DEFEAT_RUN_ID, ""))
			# Les anciennes reprises sans nonce ont encore une graine et un n° d'expédition persistés.
			identity = JSON.stringify([str(world.world_seed), run.get("expedition", 0), run_id, String(encounter), legacy_event]).sha256_text()
		if not net.queue_guest_rewards(hero_id, xp, gold, essence, st, identity):
			const ERROR := "GAINS DE L’INVITÉ NON SAUVEGARDÉS : laissez le jeu ouvert."
			if _save_alert != ERROR:
				_note_save_problem(ERROR)


func _merge_coop_threshold_rewards(staged: Dictionary) -> void:
	for recipient: String in staged:
		var pending: Dictionary = _coop_threshold_rewards.get_or_add(recipient, {})
		pending.merge(staged[recipient])


func _recover_coop_threshold_rewards(snap: Dictionary) -> bool:
	if not _is_coop_recovery(snap):
		return true
	var pending: Dictionary = snap.get("coop_threshold_rewards", {})
	if net.queue_coop_profile_rewards(pending):
		return true
	_merge_coop_threshold_rewards(pending)
	return false


func _patch_coop_threshold_rewards() -> bool:
	if save_dir.is_empty() or organica_split_checkpoint_protected():
		return false
	var path := SaveStore.recovery_path(save_dir)
	var snap := SaveStore.read(path, "reprise")
	if not _is_coop_recovery(snap):
		return false
	var pending: Dictionary = snap.get_or_add("coop_threshold_rewards", {})
	for recipient: String in _coop_threshold_rewards:
		var batch: Dictionary = pending.get_or_add(recipient, {})
		batch.merge(_coop_threshold_rewards[recipient])
	return SaveStore.write(path, "reprise", snap, true)


func finish_coop_reward_closure() -> void:
	if _coop_reward_closure_saved and encounter == SectorDefs.START and not save_dir.is_empty():
		var saved := SaveStore.read(SaveStore.recovery_path(save_dir), "reprise")
		if saved.get("run") is Dictionary and saved.get("world") is Dictionary \
				and saved["world"].get("world_seed") is int:
			_clear_closed_recovery(saved["run"], saved["world"]["world_seed"])
		else:
			SaveStore.clear(SaveStore.recovery_path(save_dir))
		_coop_threshold_rewards.clear()
		_coop_reward_closure_saved = false


## L'identité survit aux revisites dans le déroulé et au renvoi dans la file de l'hôte.
func _coop_reward_expedition() -> String:
	if not run.has("coop_reward_expedition"):
		run["coop_reward_expedition"] = Crypto.new().generate_random_bytes(16).hex_encode()
	return String(run.get("coop_reward_expedition", ""))


func commit_coop_profile_rewards(batch: Dictionary) -> Array[String]:
	if profile == null:
		return []
	var had_note: bool = profile.retenue_note
	var legacy_notices: Array[Dictionary] = []
	var confirmed := profile.commit_coop_rewards(profile_path, batch, legacy_notices)
	if profile.last_coop_reward_cap:
		var notice := "Profil : plafond des reçus coop atteint. Les nouveaux gains restent chez l’hôte."
		if hud.profile_notice != notice:
			hud.profile_notice = notice
			save_log.append("ALERTE : " + notice)
	if _is_remote_view():
		# La bannière principale est répliquée par l'hôte. Un gain privé confirmé
		# ne doit pas être effacé à la prochaine méta réseau.
		for notice: Dictionary in legacy_notices:
			if int(notice["level"]) > 0:
				_landmark_notice("Niveau %d atteint : un point de talent à placer au refuge" % notice["level"])
			for path_id: StringName in notice["paths"]:
				_landmark_notice("Voie débloquée : %s (à choisir au refuge)" % ProgressDefs.PATHS[path_id]["label"])
	if _is_remote_view() and not had_note and profile.retenue_note:
		hud.show_final_carton()
	if confirmed.is_empty() and not batch.is_empty() and not profile_path.is_empty():
		_note_save_problem("SAUVEGARDE DU PROFIL ÉCHOUÉE (%s)" % SaveStore.last_error)
	return confirmed


## Invité : récompenses reçues de l'hôte, ajoutées à SON profil.
func save_guest_rewards(raw: Variant) -> void:
	if profile == null or not raw is Dictionary:
		return
	for k: Variant in raw:
		var hero_id := StringName(str(k))
		var r: Variant = raw[k]
		if not ProgressDefs.TREES.has(hero_id) or not r is Dictionary:
			continue
		var level_before: int = ProgressBook.level(profile.progress, hero_id)
		var opened := ProgressBook.add_rewards(profile.progress, hero_id, clampi(int(r.get("xp", 0)), 0, 5000),
			clampi(int(r.get("gold", 0)), 0, 5000), clampi(int(r.get("essence", 0)), 0, 500), r.get("stats", {}) if r.get("stats", {}) is Dictionary else {})
		if ProgressBook.level(profile.progress, hero_id) > level_before:
			hud.banner = "Niveau %d atteint : un point de talent à placer au refuge" % ProgressBook.level(profile.progress, hero_id)
		for p: StringName in opened:
			hud.banner = "Voie débloquée : %s (à choisir au refuge)" % ProgressDefs.PATHS[p]["label"]
	if profile_path != "":
		_guest_profile_dirty = not _save_profile_version(profile)


## Carnet modifié au refuge (talent, voie, arme) : sauvegardé, réappliqué, et transmis à l'hôte par l'invité.
func progress_changed() -> void:
	_progress_dirty = true
	if profile != null and profile_path != "":
		if not _save_profile_version(profile):
			_note_save_problem("SAUVEGARDE DU PROFIL ÉCHOUÉE (%s)" % SaveStore.last_error)
	net.send_progress_summary()


## Après un secteur de route vaincu : trois améliorations au choix par joueur (en prendre une retire les autres).
func _offer_upgrades(anchor: Vector2) -> void:
	if _is_remote_view():
		return
	# Tirage à part : le butin V1 (loot_rng) garde exactement la même suite.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.world_seed, world.expeditions_started, String(encounter), "ameliorations"])
	var slots: Array = heroes.keys()
	slots.sort()
	var row: int = 0
	for slot: int in slots:
		var h := hero_for_slot(slot)
		if _coop_c1_reward_excluded(slot) or h == null or h.data == null or h.run_upgrades.size() >= ProgressDefs.UPGRADES_PER_RUN:
			continue
		var pool: Array[StringName] = []
		pool.assign(ProgressDefs.upgrades_of(h.data.hero_id).filter(func(u: StringName) -> bool: return not h.run_upgrades.has(u)))
		for i: int in mini(3, pool.size()):
			var k: int = rng.randi() % pool.size()
			var p := RewardPedestal.new()
			p.setup(slot, &"upgrade", pool[k])
			pool.remove_at(k)
			p.position = anchor + Vector2((i - 1) * 26.0, -34.0 * row)
			p.can_grant = _can_grant_reward
			actors.add_child(p)
			p.taken.connect(_on_reward_taken)
		row += 1


func _close_upgrade_offer(slot: int) -> void:
	for n: Node in actors.get_children():
		var p := n as RewardPedestal
		if p != null and p.owner_slot == slot and p.offer_kind == &"upgrade" and not p.is_taken:
			p.queue_free()
