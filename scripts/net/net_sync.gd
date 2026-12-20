class_name NetSync
extends Node
## Coop en ligne à deux joueurs, HÔTE AUTORITAIRE (ENet, API multijoueur haut niveau de Godot).
##
## Hôte  : simule tout (héros, ennemis, projectiles, dégâts, mort, réanimation, victoire).
##         Reçoit les intentions de l'invité et diffuse 60 fois par seconde un instantané de
##         l'état visible (non fiable, ordonné : seul le plus récent compte). Bannière et résultats
##         de rencontre partent à part, en fiable, uniquement quand ils changent.
## Invité : n'exécute AUCUNE simulation de jeu. Il envoie ses intentions et affiche l'instantané.
##          Une divergence de simulation est donc impossible par construction ; le coût est une
##          latence d'entrée ≈ un aller-retour réseau (pas de prédiction locale en J2) [P].
## Intentions : non fiables et ordonnées, avec numéro de séquence. Les appuis (« fronts ») sont
##          transmis comme COMPTEURS cumulés : un paquet perdu ne fait perdre aucun appui.
## Solo   : ce nœud reste inactif, le jeu fonctionne exactement comme avant.
##
## Nœud enfant de l'arène, au même chemin sur les deux instances (requis par les RPC).

signal guest_joined(slot: int)
signal guest_left(slot: int)
signal guest_returned(slot: int)
signal joined(slot: int)
signal join_refused(reason: String)
signal connection_failed
signal server_lost

enum Mode { SOLO, HOST, CLIENT }

const ENTITY_GROUP: StringName = Combat.NET_ENTITY_GROUP
const DEFAULT_PORT: int = 24570
const HOST_SLOT: int = 1
const GUEST_SLOT: int = 2
## Place conservée pour l'invité déconnecté (même jeton) avant d'être libérée [T].
const RESERVE_TIME: float = 120.0
# Version de jeu, distincte de l'enveloppe RPC servant à annoncer un refus.
const PROTOCOL: int = 12
const VERSION_REFUSAL_PREFIX := "Version incompatible ("
const VERSION_UPDATE_HINT := "Mettez le jeu à jour : les deux joueurs doivent avoir la même version."
const VERSION_NOTICE_SECONDS := 8.0
const REFUSE_DELAY: float = 0.3
## Deux places ENet : la seconde permet de refuser poliment (RPC) et de reprendre sa place
## pendant que l'ancienne connexion n'a pas encore expiré.
const MAX_ENET_PEERS: int = 2
## Un pair qui ne demande pas à rejoindre dans ce délai est déconnecté (anti-squat).
const HANDSHAKE_TIMEOUT_MS: int = 3000
## Sans intention reçue depuis ce délai, le héros de l'invité est mis au neutre (coupure brutale).
const INPUT_STALE_MS: int = 250
## Les paquets ENet/instantanés peuvent survivre à la perte de toutes les commandes.
## Au-delà de ce silence d'ACK (hors portes/chargement/secours), on libère le transport,
## pas la place : le même jeton peut reprendre avec des séquences remises à zéro.
const INPUT_ACK_TIMEOUT_MS: int = 3000
## Après plusieurs instantanés au même ACK (ou sans premier ACK), limiter
## l'avance spéculative du client sans interrompre l'envoi de ses commandes.
const PREDICTION_ACK_SILENCE_MS: int = 160
## Sans instantané depuis ce délai, l'invité considère l'hôte perdu.
const SNAPSHOT_STALE_MS: int = 3000
## Détection de coupure ENet (ms) : plus courte que le défaut (~30 s).
const PEER_TIMEOUT_MIN_MS: int = 2000
const PEER_TIMEOUT_MAX_MS: int = 5000
const TOKEN_MIN: int = 8
const TOKEN_MAX: int = 64
## Indices du paquet d'intention : [move, aim.x, aim.y, maintiens, 10 fronts cumulés (HeroIntent.edges), séquence].
const INPUT_EDGES: int = 4
const INPUT_SEQ: int = INPUT_EDGES + HeroIntent.EDGE_COUNT
const INPUT_SIZE: int = INPUT_SEQ + 1
## Extension facultative après accord implicite de l'hôte (décor reçu dans les métadonnées).
const AMBER_TAP_FRAMES: int = 30
## Pas du héros invité simulés au plus par image chez l'hôte (rattrapage après un à-coup).
const MAX_INPUT_QUEUE: int = 3
## Retard maximal (intentions en attente) avant fusion des plus anciennes.
const MAX_INPUT_BACKLOG: int = 6
## Paquets perdus comblés au plus (au-delà : simple saut de séquence).
const MAX_GAP_FILL: int = 3
## Saut de séquence maximal accepté (au-delà : paquet forgé ou corrompu).
const MAX_SEQ_JUMP: int = 600
## Au-delà (1,5 s sans accusé), les plus anciennes intentions sont oubliées : rejeu borné.
const MAX_PREDICTION_HISTORY: int = 90
## Écart au-delà duquel la correction est franche (pas de glissement visuel).
const SNAP_DISTANCE: float = 48.0

var mode: Mode = Mode.SOLO
var arena: TestArena
## Joueur local : 1 = hôte (ou solo), 2 = invité (0 tant que l'hôte n'a pas accepté).
var local_slot: int = HOST_SLOT
## Invité : intention envoyée à l'hôte. Lue au clavier/manette sauf si un test l'écrit.
var local_intent := HeroIntent.new()
var use_device_input: bool = true
## Vrai après la fin d'une session invitée (déconnexion) : l'arène ne redevient pas « solo ».
var client_session_ended: bool = false

var snapshots_sent: int = 0
var snapshots_received: int = 0
var inputs_received: int = 0
var refusals: int = 0
var inputs_gated: int = 0
var last_snapshot_tick: int = -1
var last_snapshot_bytes: int = 0
var max_snapshot_bytes: int = 0
var snapshot_bytes_total: int = 0
## Octets émis sur le fil (compression et en-têtes ENet compris).
var wire_bytes_sent: int = 0
var _sampled_bytes: int = 0
var _sampled_count: int = 0
## Plus gros instantané envoyé juste après un changement de secteur.
var transition_max_bytes: int = 0
## Invité : aller-retour lissé (ms) et échantillons récents.
var rtt_ms: float = 0.0
var rtt_samples: Array[float] = []
## Conditions réseau simulées (tests).
var sim_latency_ms: int = 0
var sim_loss: float = 0.0
var sim_dropped: int = 0
var _sim_rng := RandomNumberGenerator.new()
var _outbox: Array = []
var _sent_times: Dictionary = {}
var _first_snapshot_ms: int = 0
var _last_sent_sector_version: int = -1

var _peer: ENetMultiplayerPeer
var _sent_clan_roster := false
var _guest_peer: int = 0
var _guest_token: String = ""
var _guest_coop_capable: bool = false
var _guest_esprit_capable: bool = false
var _guest_final_capable: bool = false
var _guest_organica_capable: bool = false
var _guest_organica_split_capable: bool = false
var _guest_organica_mirror_capable: bool = false
# Barrière fiable : le client ferme ses écritures avant que le seuil
# n'autorise la séparation. La file durable de l'hôte reste l'unique source.
const SPLIT_REWARD_FENCE_TIMEOUT_MS: int = 2500
var _split_fence_seq: int = 0
var _split_fence_peer: int = 0
var _split_fence_ack: bool = false
var _split_fence_until: int = 0
var _client_split_fence_seq: int = 0
var _client_split_rewards_frozen: bool = false
var test_split_frozen_receives: int = 0
var test_profile_reward_acks: Dictionary = {}
var guest_faucheuse_unlocked: bool = false
var guest_techniques: Array[StringName] = []
## V2.5 : talents, voie et arme de l'invité (un résumé par héros, revalidé ici) ; récompenses en attente pour lui.
var guest_progress: Dictionary = {}
## La place active annonce la capacité nécessaire aux gains hors salles.
var _guest_durable_legacy_gains: bool = false
## Capacité facultative annoncée avec le registre de clans en protocole 5.
var guest_regional_loot: bool = false
var _guest_earned: Array[StringName] = []
var _reserve_left: float = -1.0
# Horloge monotone indépendante du compteur historique, suspendu hors Refuge.
var _cb16_guest_absent_since_ms: int = -1
var _pending_peers: Dictionary = {}
var _pending_join_options: Dictionary = {}
var _remote_intent := HeroIntent.new()
var _last_input_ms: int = 0
var _input_ack_clock_ms: int = 0
var _input_silenced: bool = false
var _last_seq: int = -1
var _last_amber_tap: int = -1
var _amber_tap_seq: int = -1
var _amber_tap_visit: int = -1
## File des intentions reçues (hôte) et dernière intention appliquée (accusé envoyé à l'invité).
var _input_queue: Array[PackedFloat32Array] = []
## Pas du héros invité encore autorisés (seau de jetons, voir la boucle hôte).
var _step_tokens: int = 1
## Diagnostic côté hôte : intentions fusionnées sans pas, pas comblés, images sans pas (famine).
var inputs_merged: int = 0
var steps_gap_filled: int = 0
var starved_frames: int = 0
var _last_applied_seq: int = -1
## Prédiction (invité) : intentions envoyées non encore accusées.
var prediction_enabled: bool = true
var _history: Array = []
var prediction_corrections: int = 0
var prediction_snaps: int = 0
## Recette des chefs : marqueurs cumulatifs, transmis uniquement dans ce scénario.
var test_prediction_probe: bool = false
var test_input_gaps: int = 0
var _probe_last_disruptions: int = 0
var _probe_last_ack: int = -1
var test_regular_samples: int = 0
var test_disrupted_corrections: int = 0
var correction_total: float = 0.0
var correction_max: float = 0.0
## Diagnostic : champs de l'état de mouvement qui différaient entre la prédiction et l'hôte
## pour la même intention accusée (indice du champ → nombre de fois).
var divergent_fields: Dictionary = {}
var replayed_steps: int = 0
var _last_counts: Array[int] = NetSync.zero_counts()
var _tick: int = 0
var _next_net_id: int = 1
var _travel_request_id: int = 0
var _last_travel_request: int = 0
var _sent_meta_hash: int = 0
## Hôte : dernière visite dont l'invité a confirmé que SA carte est prête. Sur un secteur généré, ses commandes sont
## ignorées tant que la confirmation ne vise pas la visite en cours (aucun déplacement pendant son chargement).
var _guest_ready_visit: int = -1
## TESTS : version de protocole annoncée par l'invité (0 = la vraie).
var test_protocol: int = 0
## TESTS : l'invité envoie ses commandes même en chargement (vérifie le filtre côté hôte).
var test_leak_input: bool = false
# Invité
var _client_entities: Dictionary = {}
var _client_parked_block_beasts: Dictionary = {}
var _join_token: String = ""
var _join_hero: StringName = &"mage"
var _seq: int = 0
var _edge_counts: Array[int] = NetSync.zero_counts()
var _last_snapshot_ms: int = 0
var _prediction_ack: int = -1
var _prediction_ack_clock_ms: int = 0
var client_rescue_frozen: bool = false
var _rescue_roster_peer: int = 0
var _rescue_roster: Dictionary = {}
var test_rescue_map_ack_delay_ms: int = 0
var _server_lost_emitted: bool = false


func _ready() -> void:
	# Avant les héros : l'hôte recopie l'intention reçue, l'invité envoie la sienne.
	process_physics_priority = Combat.PRIORITY_BOT - 5
	var pump := NetSnapshotPump.new()
	pump.net = self
	add_child(pump)


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


func guest_connected() -> bool:
	return _guest_peer != 0


func reserve_left() -> float:
	return _reserve_left


static func is_valid_token(token: String) -> bool:
	if token.length() < TOKEN_MIN or token.length() > TOKEN_MAX:
		return false
	for c: String in token:
		if not (c.is_valid_identifier() or c.is_valid_int() or c == "-"):
			return false
	return true


# --- Connexion -------------------------------------------------------------

func host(port: int = DEFAULT_PORT, bind_ip: String = "*") -> Error:
	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip(bind_ip)
	var err := _peer.create_server(port, MAX_ENET_PEERS)
	if err != OK:
		_peer = null
		return err
	_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = _peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	mode = Mode.HOST
	local_slot = HOST_SLOT
	return OK


func join(address: String, port: int, token: String, hero_id: StringName) -> Error:
	# L'identifiant de pair du client est tiré du générateur aléatoire global : sans
	# initialisation, deux lancements identiques obtiennent le MÊME identifiant (constaté en test),
	# ce qui fait confondre une relance avec l'ancienne connexion.
	randomize()
	client_reset_prediction()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		_peer = null
		return err
	_shorten_timeout(1)
	_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)  # identique des deux côtés
	multiplayer.multiplayer_peer = _peer
	last_snapshot_tick = -1
	_client_split_fence_seq = 0
	_client_split_rewards_frozen = false
	if _client_parked_block_beasts.is_empty():
		_client_entities.clear()
	else:
		client_clear_entities()
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	mode = Mode.CLIENT
	local_slot = 0
	_join_token = token
	_join_hero = hero_id
	return OK


func close() -> void:
	client_reset_prediction()
	if arena != null and arena.hero_for_slot(GUEST_SLOT) != null:
		arena.hero_for_slot(GUEST_SLOT).input_driven = false  # repasse en simulation normale
	if mode == Mode.CLIENT:
		client_session_ended = true
	if _peer != null:
		_peer.close()
	_peer = null
	# Les envois retardés appartiennent à cette connexion, jamais à la suivante.
	_outbox.clear()
	# Un pair « hors ligne » plutôt que null : get_unique_id()/autorité restent valides.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.SOLO


func _exit_tree() -> void:
	if mode != Mode.SOLO:
		close()


func _shorten_timeout(peer_id: int) -> void:
	if _peer == null:
		return
	var p := _peer.get_peer(peer_id)
	if p != null:
		p.set_timeout(32, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)


func _on_peer_connected(id: int) -> void:
	print("NetSync : pair %d connecté" % id)
	# L'invité doit d'abord demander à rejoindre (version, jeton, héros) dans le délai imparti.
	_pending_peers[id] = Time.get_ticks_msec()
	_shorten_timeout(id)


func _on_peer_disconnected(id: int) -> void:
	print("NetSync : pair %d déconnecté (invité actuel %d)" % [id, _guest_peer])
	_pending_peers.erase(id)
	_pending_join_options.erase(id)
	if id != _guest_peer:
		return
	_guest_peer = 0
	_finish_rescue_roster(false)
	_split_fence_peer = 0
	_split_fence_ack = false
	_reserve_left = RESERVE_TIME
	_cb16_guest_absent_since_ms = Time.get_ticks_msec()
	if arena.coop_biomes_active:
		_guest_ready_visit = -1
		_reset_input_tracking()
	arena.set_guest_absent(true)
	guest_left.emit(GUEST_SLOT)


func expire_coop_rescue_join() -> void:
	if not is_host() or _guest_peer == 0:
		return
	var peer := _guest_peer
	_rpc_join_refused.rpc_id(peer, arena.COOP_RESCUE_EXPIRED)
	_on_peer_disconnected(peer)
	_disconnect_later(peer)


# Extension facultative de l'enveloppe fiable existante. Ne change ni la
# table RPC ni le protocole des clients ordinaires ou des hôtes plus anciens.
const G04_MODE_QUERY := "p04_g04_mode_query"
const G04_MODE_REPLY := "p04_g04_mode_reply"
const G04_LEGACY_WAIT_S := 1.0
var _g04_wait_mode := false
var test_omit_g04_mode_offer := false


func _on_connected_to_server() -> void:
	if not P04Troncon.duo_requested(arena.net_config):
		_send_join_request()
		return
	_g04_wait_mode = true
	_rpc_zz_clan_roster.rpc_id(1, {G04_MODE_QUERY: 1})
	get_tree().create_timer(G04_LEGACY_WAIT_S).timeout.connect(func() -> void:
		_choose_g04_mode("native"))


func _choose_g04_mode(mode_name: String) -> void:
	if not _g04_wait_mode or not is_client() or _peer == null or local_slot != 0:
		return
	_g04_wait_mode = false
	_join_token = arena.select_g04_client_identity(mode_name == "pilot")
	if _join_token.is_empty():
		# La négociation était anonyme ; n'envoyer ni demande de place ni catalogue.
		MainMenu.suppress_direct_launch_once = true
		join_refused.emit(MainMenu.TOKEN_WRITE_REFUSAL)
		if is_client():
			close()
		return
	_send_join_request()


func _send_join_request() -> void:
	var techniques := _join_techniques()
	var options := _join_options()
	var protocol: int = PROTOCOL if test_protocol == 0 else test_protocol
	var send := func() -> void:
		# Même canal fiable : l'hôte reçoit les options avant la demande historique.
		if not options.is_empty():
			_rpc_zz_clan_roster.rpc_id(1, {"join_options": options})
		_rpc_request_join.rpc_id(1, protocol, _join_token, _join_hero, techniques)
	if arena.net_config.get("coop_biomes_trial", false):
		_emit(send, false)
	else:
		send.call()


func _join_techniques() -> Array[StringName]:
	if arena.profile != null:
		return arena.profile.techniques.duplicate()
	return []


var _guest_organica_block := false

func guest_supports_organica_block() -> bool:
	return guest_connected() and _guest_organica_block


func _join_options() -> Dictionary:
	if test_omit_coop_capability:
		return {}
	var options := {"coop_v4": true, "durable_legacy_gains": true, "boss_esprit": true, "boss_final": true, "boss_veilleur": true, "organica": true,
		"faucheuse_unlocked": arena.profile != null and arena.profile.faucheuse_unlocked()}
	if arena.net_config.get(OrganicaBlockWire.KEY, false) == true:
		options[OrganicaBlockWire.KEY] = OrganicaBlockWire.VERSION
	if P04Troncon.duo_requested(arena.net_config):
		options[P04Troncon.DUO_WIRE] = P04Troncon.duo_signature()
	if arena.net_config.get("organica_split_trial", false) == true:
		options["organica_split"] = true
		options["organica_split_reward_fence"] = true
		options["organica_mirror"] = arena.net_config.get("organica_mirror_trial", false) == true
	return options


func _on_connection_failed() -> void:
	mode = Mode.SOLO
	connection_failed.emit()


func _on_server_disconnected() -> void:
	_emit_server_lost()


func _emit_server_lost() -> void:
	if _server_lost_emitted:
		return
	_server_lost_emitted = true
	server_lost.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_zz_clan_roster(roster: Dictionary) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not is_host():
		var selection: Variant = roster.get(G04_MODE_REPLY)
		if peer == 1 and selection is String and selection in ["native", "pilot"]:
			_choose_g04_mode(selection)
		return
	if roster.has(G04_MODE_QUERY):
		var version: Variant = roster[G04_MODE_QUERY]
		if not test_omit_g04_mode_offer and _pending_peers.has(peer) and version is int and version == 1:
			var selected := "pilot" if P04Troncon.duo_requested(arena.net_config) else "native"
			_rpc_zz_clan_roster.rpc_id(peer, {G04_MODE_REPLY: selected})
		return
	if roster.has("join_options"):
		var options: Variant = roster.get("join_options", {})
		if _pending_peers.has(peer) and options is Dictionary:
			_pending_join_options[peer] = {
				"coop_v4": options.get("coop_v4", false) == true,
				"durable_legacy_gains": options.get("durable_legacy_gains", false) == true,
				"boss_esprit": options.get("boss_esprit", false) == true,
				"boss_veilleur": options.get("boss_veilleur", false) == true,
				"organica": options.get("organica", false) == true,
				"organica_split": options.get("organica_split", false) == true,
				"organica_split_reward_fence": options.get("organica_split_reward_fence", false) == true,
				"organica_mirror": options.get("organica_mirror", false) == true,
				"faucheuse_unlocked": options.get("faucheuse_unlocked", null),
			}
			if OrganicaBlockWire.compatible(options.get(OrganicaBlockWire.KEY)):
				_pending_join_options[peer][OrganicaBlockWire.KEY] = OrganicaBlockWire.VERSION
			var g04: Variant = options.get(P04Troncon.DUO_WIRE)
			if P04Troncon.duo_requested(arena.net_config) and g04 is String and g04.length() <= 80:
				_pending_join_options[peer][P04Troncon.DUO_WIRE] = g04
		return
	if _guest_peer != 0 and peer == _guest_peer:
		if roster.has("organica_split_reward_ready"):
			var seq: Variant = roster["organica_split_reward_ready"]
			if peer == _split_fence_peer and seq is int and seq == _split_fence_seq:
				_split_fence_ack = true
			return
		if roster.has("coop_reward_ack"):
			var ids: Variant = roster.get("coop_reward_ack", [])
			if ids is Array and ids.size() <= COOP_REWARD_BATCH:
				_ack_coop_profile_rewards(coop_reward_recipient(GUEST_SLOT), ids)
			return
		if arena.coop_rescue_waiting():
			_rescue_roster_peer = peer
			_rescue_roster = roster.duplicate(true)
			return  # le registre de clan peut réécrire la reprise ; différer jusqu'au dégel
		_apply_peer_roster(roster)


func _apply_peer_roster(roster: Dictionary) -> void:
	guest_regional_loot = roster.get("regional_loot", false) == true
	arena.accept_guest_roster(roster)


func _finish_rescue_roster(apply: bool) -> void:
	var roster := _rescue_roster
	var peer := _rescue_roster_peer
	_rescue_roster = {}
	_rescue_roster_peer = 0
	if apply and peer != 0 and peer == _guest_peer:
		_apply_peer_roster(roster)


# --- RPC invité → hôte -----------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_join(protocol: int, token: String, hero_id: StringName, techniques: Variant) -> void:
	if not is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	# L’accord initial a déjà consommé les capacités du pair. Un doublon
	# fiable ne doit ni recommencer son chargement, ni l’expulser.
	if peer != 0 and peer == _guest_peer:
		return
	# Résoudre avant une poignée de main parvenue juste après l’échéance.
	if arena.coop_rescue_waiting():
		var was_unready := _guest_peer == peer and _guest_gated()
		arena._tick_coop_rescue()
		if was_unready and _guest_peer != peer:
			return  # ce pair vient d’être clôturé
	print("NetSync : demande de connexion du pair %d (invité actuel %d, réserve %.1f s)" % [peer, _guest_peer, _reserve_left])
	_pending_peers.erase(peer)
	var options: Dictionary = _pending_join_options.get(peer, {})
	_pending_join_options.erase(peer)
	# Compatibilité avec l'annonce intégrée des premiers clients V4.
	var capable: bool = options.get("coop_v4", false) == true \
		or (techniques is Dictionary and techniques.get("coop_v4", false) == true)
	var esprit_capable: bool = options.get("boss_esprit", false) == true
	var final_capable: bool = options.get("boss_veilleur", false) == true
	# Relecture GPT de Floz (11/12) : capacité facultative, même protocole ; seules les salles d'Organica l'exigent.
	var organica_capable: bool = options.get("organica", false) == true
	var split_capable: bool = organica_capable and options.get("organica_split", false) == true \
		and options.get("organica_split_reward_fence", false) == true
	var mirror_capable: bool = split_capable and options.get("organica_mirror", false) == true
	var refusal: String = ""
	if protocol != PROTOCOL:
		refusal = "%sjeu hôte : protocole %d, invité : %d). %s" % [
			VERSION_REFUSAL_PREFIX, PROTOCOL, protocol, VERSION_UPDATE_HINT]
		_show_host_version_refusal(protocol)
	elif P04Troncon.duo_requested(arena.net_config) and (options.get(P04Troncon.DUO_WIRE, "") == ""
			or options[P04Troncon.DUO_WIRE] != P04Troncon.duo_signature()):
		refusal = P04Troncon.DUO_REFUSAL
	elif arena.coop_biomes_active and not capable:
		refusal = "Cette expédition nécessite la capacité coop V4. Mettez le jeu de l’invité à jour."
	elif arena.coop_biomes_active and not esprit_capable:
		refusal = "Cette expédition V4 inclut le nouveau combat de l’Esprit. Mettez le jeu de l’invité à jour."
	elif arena.coop_biomes_active and arena.encounter == BiomeLayout.FINAL_ROOM and not final_capable:
		refusal = "La Retenue nécessite une mise à jour du jeu de l’invité."
	elif arena.coop_biomes_active and arena.in_organica_rooms() and not organica_capable:
		refusal = "Organica nécessite une mise à jour du jeu de l’invité."
	elif arena.organica_block_mount != null and not OrganicaBlockWire.compatible(options.get(OrganicaBlockWire.KEY)):
		refusal = "Organica bloc : l’invité doit activer le même essai."
	elif not is_valid_token(token):
		refusal = "Jeton invalide"
	elif arena.organica_split_checkpoint_protected() and token != _guest_token:
		refusal = "Place réservée au joueur déconnecté"
	elif arena.organica_mirror_active() and not mirror_capable:
		refusal = "La place réservée nécessite l’option d’essai du passage invité."
	elif arena.organica_split_checkpoint_protected() and not split_capable:
		refusal = "La place réservée nécessite l’option d’essai de séparation."
	elif _guest_peer != 0 and token != _guest_token:
		refusal = "Partie complète"
	elif _guest_peer == 0 and _reserve_left >= 0.0 and token != _guest_token:
		refusal = "Place réservée au joueur déconnecté"
	if refusal != "":
		refusals += 1
		if arena.coop_biomes_active:
			_emit(func() -> void:
				_rpc_join_refused.rpc_id(peer, refusal)
				_disconnect_later(peer), false)
		else:
			_rpc_join_refused.rpc_id(peer, refusal)
			_disconnect_later(peer)
		return
	_guest_durable_legacy_gains = options.get("durable_legacy_gains", false) == true
	_guest_coop_capable = capable
	_guest_esprit_capable = esprit_capable
	_guest_final_capable = final_capable
	_guest_organica_capable = organica_capable
	_guest_organica_block = OrganicaBlockWire.compatible(options.get(OrganicaBlockWire.KEY))
	arena.block_guest_rejoining()
	_guest_organica_split_capable = split_capable
	_guest_organica_mirror_capable = mirror_capable
	guest_regional_loot = false
	guest_techniques = PlayerProfile.network_techniques(techniques.get("techniques", []) if techniques is Dictionary else techniques)
	_apply_guest_join_options(options, token == _guest_token)
	for id: StringName in _guest_earned:
		if not guest_techniques.has(id):
			guest_techniques.append(id)
	var returning: bool = false
	if _guest_peer != 0:
		# Même jeton alors que l'ancienne connexion n'a pas encore expiré (plantage, Wi-Fi) :
		# la nouvelle connexion reprend la place, l'ancienne est fermée.
		var old: int = _guest_peer
		_split_fence_peer = 0
		_split_fence_ack = false
		_guest_peer = 0
		_disconnect_later(old)
		returning = true
	elif _reserve_left >= 0.0:
		_reserve_left = -1.0
		arena.set_guest_absent(false)
		returning = true
	_guest_peer = peer
	_cb16_guest_absent_since_ms = -1
	_guest_ready_visit = -1  # nouveau pair : sa carte doit être confirmée
	_reset_input_tracking()
	if returning:
		if not arena.coop_rescue_waiting():
			arena._enforce_hero_locks()
		guest_returned.emit(GUEST_SLOT)
	else:
		arena.forget_organica_guest_state()
		_guest_token = token
		if arena.coop_biomes_active and arena.encounter == SectorDefs.START:
			for restored_id: StringName in arena._cb16_exit_preserved_techniques(token):
				if not _guest_earned.has(restored_id):
					_guest_earned.append(restored_id)
				if not guest_techniques.has(restored_id):
					guest_techniques.append(restored_id)
		guest_progress.clear()
		arena.spawn_guest(_guest_starting_hero(hero_id))
		guest_joined.emit(GUEST_SLOT)
	_accept_guest(peer)


func _apply_guest_join_options(options: Dictionary, same_place: bool) -> void:
	var unlocked: Variant = options.get("faucheuse_unlocked", null)
	if unlocked is bool:
		guest_faucheuse_unlocked = unlocked
	elif not same_place:
		guest_faucheuse_unlocked = false


func _guest_starting_hero(hero_id: StringName) -> StringName:
	if hero_id == &"sabreur" or (hero_id == &"faucheuse" and guest_faucheuse_unlocked):
		return hero_id
	return &"mage"


## Une version ancienne peut finir le parcours historique avec son partenaire.
## Au Refuge, la place reste réservée au même jeton pendant la mise à jour.
func require_coop_biomes_guest() -> void:
	if not guest_connected() or (_guest_coop_capable and _guest_esprit_capable):
		return
	var peer: int = _guest_peer
	var reason: String = "Les nouveaux départs nécessitent la capacité coop V4. Mettez le jeu à jour et reconnectez-vous."
	if _guest_coop_capable:
		reason = "Les départs V4 incluent le nouveau combat de l’Esprit. Mettez le jeu à jour et reconnectez-vous."
	_rpc_join_refused.rpc_id(peer, reason)
	_on_peer_disconnected(peer)
	_disconnect_later(peer)


func guest_supports_final() -> bool:
	return guest_connected() and _guest_final_capable


## L'invité sait reconstruire les salles d'Organica (capacité annoncée à la connexion).
func guest_supports_organica() -> bool:
	return guest_connected() and _guest_organica_capable


func guest_supports_organica_mirror() -> bool:
	return guest_supports_organica_split() and _guest_organica_mirror_capable


func guest_supports_organica_split() -> bool:
	return guest_connected() and _guest_organica_split_capable


func begin_organica_reward_fence() -> void:
	if not guest_supports_organica_split() or _split_fence_peer == _guest_peer:
		return
	_split_fence_seq += 1
	_split_fence_peer = _guest_peer
	_split_fence_ack = false
	_split_fence_until = Time.get_ticks_msec() + SPLIT_REWARD_FENCE_TIMEOUT_MS
	_rpc_guest_rewards.rpc_id(_split_fence_peer, {"organica_split_reward_fence": [_split_fence_seq, true]})


func organica_reward_fence_ready() -> bool:
	return _split_fence_peer != 0 and _split_fence_peer == _guest_peer and _split_fence_ack


func organica_reward_fence_expired() -> bool:
	return _split_fence_peer != 0 and not _split_fence_ack and Time.get_ticks_msec() >= _split_fence_until


func end_organica_reward_fence() -> void:
	var peer := _split_fence_peer
	_split_fence_peer = 0
	_split_fence_ack = false
	if peer == 0 or peer != _guest_peer:
		return
	_rpc_guest_rewards.rpc_id(peer, {"organica_split_reward_fence": [_split_fence_seq, false]})
	_coop_reward_retry_ms = 0
	_send_guest_earned()
	_flush_guest_rewards()


func _client_set_organica_reward_fence(value: Variant) -> void:
	if not arena.net_config.get("organica_split_trial", false) or not value is Array or value.size() != 2:
		return
	var seq: Variant = value[0]
	var hold: Variant = value[1]
	if not seq is int or not hold is bool or seq <= 0 or seq < _client_split_fence_seq:
		return
	if seq == _client_split_fence_seq and hold:
		return  # ne rouvre jamais un gel que cette séquence a déjà levé
	_client_split_fence_seq = seq
	_client_split_rewards_frozen = hold
	if hold:
		_emit(func() -> void: _rpc_zz_clan_roster.rpc_id(1, {"organica_split_reward_ready": seq}), false)


func _accept_guest(peer: int) -> void:
	if arena.coop_biomes_active and is_instance_valid(arena.biome_merchant):
		arena.biome_merchant.reset_hold(GUEST_SLOT)
	_last_travel_request = 0
	arena._coop_travel_reply = {}
	if not arena._coop_travel_pending.is_empty():
		arena._cancel_coop_travel("La place de l’invité a changé.")
	_rpc_join_accepted.rpc_id(peer, GUEST_SLOT)
	if arena.organica_split_checkpoint_protected():
		# Une nouvelle instance repart sans gel local ; le même canal fiable
		# ferme ses écritures avant tout nouvel envoi de gains.
		_split_fence_peer = 0
		begin_organica_reward_fence()
	_send_guest_earned()
	_flush_guest_rewards()
	_sent_meta_hash = 0  # renvoyer les méta-données au nouvel invité


## Les gains suivent la place réservée, même si le client est absent à la victoire.
func grant_guest_techniques(ids: Array[StringName]) -> void:
	if not is_host() or _guest_token.is_empty() or ids.is_empty():
		return
	for id: StringName in ids:
		if not _guest_earned.has(id):
			_guest_earned.append(id)
		if not guest_techniques.has(id):
			guest_techniques.append(id)
	_send_guest_earned()


func _send_guest_earned() -> void:
	if (_guest_peer != 0 and _split_fence_peer == 0 and not arena.organica_split_checkpoint_protected()
			and not arena.coop_rescue_waiting() and not _guest_earned.is_empty()):
		_rpc_guest_earned.rpc_id(_guest_peer, _guest_earned)


## Reprise après panne de l'hôte (J6) : la place de l'invité de la session interrompue lui est
## réservée (même mécanisme qu'une déconnexion) ; il la retrouve avec son jeton.
func reserve_for(token: String, earned: Variant = null) -> void:
	_guest_token = token
	_guest_earned = PlayerProfile.network_techniques(earned)
	_reserve_left = RESERVE_TIME
	# Après redémarrage, repartir d'une durée complète (pas d'horloge réseau persistée).
	_cb16_guest_absent_since_ms = Time.get_ticks_msec() if is_valid_token(token) else -1


func cb16_guest_absent_ms() -> int:
	if not is_host() or _guest_peer != 0 or _reserve_left < 0.0 or _cb16_guest_absent_since_ms < 0:
		return -1
	return Time.get_ticks_msec() - _cb16_guest_absent_since_ms


func _clear_reserved_guest() -> void:
	_guest_token = ""
	_reserve_left = -1.0
	_cb16_guest_absent_since_ms = -1
	_guest_earned.clear()
	guest_techniques.clear()
	guest_progress.clear()
	guest_regional_loot = false
	guest_faucheuse_unlocked = false
	arena.remove_guest()


func cb16_release_refuge_reservation(expected: String) -> bool:
	if not is_host() or arena.encounter != SectorDefs.START or arena.coop_rescue_waiting() \
			or _guest_peer != 0 or not is_valid_token(expected) or _guest_token != expected:
		return false
	_clear_reserved_guest()
	return true


func _disconnect_later(peer: int) -> void:
	get_tree().create_timer(REFUSE_DELAY).timeout.connect(func() -> void:
		if _peer != null and multiplayer.get_peers().has(peer):
			_peer.disconnect_peer(peer))


func _reset_input_tracking() -> void:
	_remote_intent = HeroIntent.new()
	_last_seq = -1
	_last_amber_tap = -1
	_last_applied_seq = -1
	_step_tokens = 1
	_input_queue.clear()
	_last_counts = zero_counts()
	_last_input_ms = Time.get_ticks_msec()
	_input_ack_clock_ms = _last_input_ms
	_input_silenced = false


## Uniquement le pair qui occupe encore la place ; le même chemin que la vraie
## déconnexion garde le corps, le jeton et les gains pour une reprise normale.
func _disconnect_stalled_input() -> void:
	var peer := _guest_peer
	if peer == 0:
		return
	_on_peer_disconnected(peer)
	if _peer != null and multiplayer.get_peers().has(peer):
		_peer.disconnect_peer(peer)


## Intention de l'invité : non fiable et ordonnée (seule la plus récente compte).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(data: PackedFloat32Array) -> void:
	if not is_host() or multiplayer.get_remote_sender_id() != _guest_peer:
		return
	if arena.coop_biomes_active:
		if data.size() != INPUT_SIZE + 1 or not is_finite(data[INPUT_SIZE]) or int(data[INPUT_SIZE]) != arena.guest_view_visit():
			return
	elif data.size() != INPUT_SIZE and data.size() != INPUT_SIZE + 2:
		return
	var seq: int = int(data[INPUT_SEQ])
	# Séquence ancienne (doublon, retard) ou saut absurde (paquet forgé) : ignorée.
	if seq <= _last_seq or (_last_seq > 0 and seq > _last_seq + MAX_SEQ_JUMP):
		return
	_last_seq = seq
	if _guest_gated() or arena.coop_rescue_waiting():
		# Carte pas confirmée ou secours en cours : commandes ignorées (compteurs avancés : aucun front en retard).
		_discard_input_edges(data)
		inputs_gated += 1
		return
	inputs_received += 1
	_last_input_ms = Time.get_ticks_msec()
	# File d'attente : l'hôte applique UNE intention par image, comme l'invité qui la prédit
	# (sinon le rejeu de l'invité diverge dès que les paquets arrivent groupés).
	_input_queue.append(data)


## Les intentions déjà reçues appartiennent à l'ancienne carte. Garder la séquence
## et les compteurs de fronts, mais ne pas combler le saut de séquence à la reprise.
func host_begin_map_visit() -> void:
	_input_ack_clock_ms = Time.get_ticks_msec()
	_input_silenced = false
	if not _input_queue.is_empty():
		_discard_input_edges(_input_queue.back())
	_input_queue.clear()
	_remote_intent = HeroIntent.new()
	_last_applied_seq = -1
	if arena.coop_biomes_active:
		_guest_ready_visit = -1
		_last_counts = zero_counts()
		_last_input_ms = 0
		_step_tokens = 1


func client_begin_coop_visit() -> void:
	_edge_counts = zero_counts()
	local_intent.copy_from(HeroIntent.new())


func _discard_input_edges(data: PackedFloat32Array) -> void:
	for i: int in HeroIntent.EDGE_COUNT:
		if is_finite(data[INPUT_EDGES + i]):
			_last_counts[i] = maxi(_last_counts[i], int(data[INPUT_EDGES + i]))


## Hôte : attend la confirmation pour les visites de l'essai V4 et les cartes J8.
func _guest_gated() -> bool:
	return arena != null and (arena.coop_biomes_active or not arena.current_gen.is_empty()) and _guest_ready_visit != arena.guest_view_visit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_map_ready(visit: int) -> void:
	if is_host() and multiplayer.get_remote_sender_id() == _guest_peer \
			and (not arena.coop_biomes_active or visit == arena.guest_view_visit()):
		var first_confirmation: bool = _guest_ready_visit != visit
		_guest_ready_visit = visit
		if first_confirmation and visit == arena.guest_view_visit():
			# La carte vient seulement de devenir jouable. Donner une fenêtre entière au
			# premier ACK, même après un chargement long ou une pause du moteur.
			_input_ack_clock_ms = Time.get_ticks_msec()
		if first_confirmation and arena.coop_biomes_active and _guest_organica_capable and not arena.coop_rescue_waiting():
			arena.observe_organica_guest()


## Hôte : l'invité signale que son début guidé est actif (bit BIT_GUIDED de ses intentions, sans RPC nouveau).
func guest_guided() -> bool:
	return is_host() and guest_connected() and _remote_intent.guided


## Invité : la carte de cette visite est validée et posée.
func client_map_ready(visit: int) -> void:
	if test_rescue_map_ack_delay_ms > 0 and client_rescue_frozen and arena.net_config.has("net_test"):
		await get_tree().create_timer(test_rescue_map_ack_delay_ms / 1000.0).timeout
		if not is_client() or visit != arena._client_sector_version:
			return
	if is_client() and local_slot != 0:
		if arena.coop_biomes_active:
			_emit(func() -> void: _rpc_map_ready.rpc_id(1, visit), false)
		else:
			_rpc_map_ready.rpc_id(1, visit)


## Applique une intention reçue (maintiens + fronts déduits des compteurs cumulés).
func request_amber_exam(visit: int) -> void:
	if is_client() and not arena._client_loading:
		_amber_tap_seq = _seq + 1
		_amber_tap_visit = visit


func _apply_amber_tap(data: PackedFloat32Array, guest: Hero) -> void:
	if data.size() != INPUT_SIZE + 2 or not is_finite(data[INPUT_SIZE]) or not is_finite(data[INPUT_SIZE + 1]):
		return
	var tap: int = int(data[INPUT_SIZE])
	if tap <= _last_amber_tap or tap > int(data[INPUT_SEQ]) or int(data[INPUT_SEQ]) - tap >= AMBER_TAP_FRAMES:
		return
	_last_amber_tap = tap
	if int(data[INPUT_SIZE + 1]) == arena.sector_version:
		arena.examine_amber(guest)


func _apply_input_packet(data: PackedFloat32Array) -> void:
	_remote_intent.merge_packed(PackedFloat32Array([data[0], data[1], data[2], data[3]]))
	var edges: Array[bool] = []
	for i: int in HeroIntent.EDGE_COUNT:
		var c: int = int(data[INPUT_EDGES + i]) if is_finite(data[INPUT_EDGES + i]) else _last_counts[i]
		edges.append(c > _last_counts[i])
		_last_counts[i] = maxi(_last_counts[i], c)
	_remote_intent.add_edges(edges)
	_last_applied_seq = int(data[INPUT_SEQ])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_swap() -> void:
	if is_host() and multiplayer.get_remote_sender_id() == _guest_peer \
			and not (arena.coop_biomes_active and _guest_gated()) and not arena.coop_rescue_waiting():
		arena.swap_hero_for_slot(GUEST_SLOT)


func request_swap() -> void:
	if is_client() and local_slot != 0 and not (arena.coop_biomes_active and arena._client_loading):
		_rpc_request_swap.rpc_id(1)


# --- RPC hôte → invité -----------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_join_accepted(slot: int) -> void:
	local_slot = slot
	_sent_clan_roster = false
	_last_snapshot_ms = Time.get_ticks_msec()
	joined.emit(slot)
	send_progress_summary()


@rpc("authority", "call_remote", "reliable")
func _rpc_guest_earned(ids: Variant) -> void:
	if is_client() and local_slot == GUEST_SLOT and multiplayer.get_remote_sender_id() == 1:
		arena.save_guest_techniques(ids)


func _show_host_version_refusal(peer_protocol: int) -> void:
	# Avis local : aucun autre invité en partie ne reçoit le message.
	var message := "Invité incompatible (%d / %d). %s" % [peer_protocol, PROTOCOL, VERSION_UPDATE_HINT]
	var hud: Hud = arena.hud
	hud.local_notice = message
	get_tree().create_timer(VERSION_NOTICE_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(hud) and hud.local_notice == message:
			hud.local_notice = "")


@rpc("authority", "call_remote", "reliable")
func _rpc_join_refused(reason: String) -> void:
	if reason.begins_with(VERSION_REFUSAL_PREFIX):
		# L'hôte protocole 11 renvoie déjà ce préfixe par le même RPC.
		# Ne pas relancer automatiquement la connexion depuis un raccourci --join.
		MainMenu.suppress_direct_launch_once = true
		var separator := reason.find(").")
		if separator >= 0:
			reason = reason.substr(0, separator + 2) + " " + VERSION_UPDATE_HINT
	join_refused.emit(reason)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(snap: Dictionary) -> void:
	if not is_client() or local_slot == 0:
		return
	var tick: int = snap.get("t", 0)
	if tick <= last_snapshot_tick:
		return
	last_snapshot_tick = tick
	var rescue_frozen: bool = snap.get("rescue_frozen", false) == true
	if rescue_frozen != client_rescue_frozen:
		client_rescue_frozen = rescue_frozen
		client_reset_prediction()
		local_intent.copy_from(HeroIntent.new())
	snapshots_received += 1
	var now: int = Time.get_ticks_msec()
	_last_snapshot_ms = now
	# Aller-retour mesuré : envoi de l'intention n° « ack » → instantané qui l'a appliquée.
	var ack: int = snap.get("ack", -1)
	if _sent_times.has(ack):
		var sample: float = float(now - int(_sent_times[ack]))
		rtt_ms = sample if rtt_samples.is_empty() else lerpf(rtt_ms, sample, 0.1)
		rtt_samples.append(sample)
		if rtt_samples.size() > 600:
			rtt_samples.pop_front()
		for s: int in _sent_times.keys():
			if s <= ack:
				_sent_times.erase(s)
	arena.client_apply_snapshot(snap)


## Méta-données rares (bannière, résultats, consigne de passage, expédition) : fiables,
## envoyées seulement quand elles changent.
@rpc("authority", "call_remote", "reliable")
func _rpc_meta(m: Dictionary) -> void:
	if is_client():
		if not _sent_clan_roster and local_slot == GUEST_SLOT and m.get("clans") == true:
			_sent_clan_roster = true
			var roster: Dictionary = arena.profile.members.duplicate() if arena.profile != null else {}
			roster["regional_loot"] = true
			_rpc_zz_clan_roster.rpc_id(1, roster)
		arena.client_apply_meta(m)


# --- J8 : géométrie générée autoritaire ---------------------------------------------
## L'hôte fait autorité. L'invité charge la carte désignée par l'identité reçue dans l'instantané
## ({sector, version, index, empreinte} du réservoir, ou {plan, graine, tentative, empreinte, version}),
## et la vérifie. Si elle diverge (autre version, empreinte différente, calcul divergent), il reste EN
## CHARGEMENT (aucun passage jouable) et demande la GRILLE complète de l'hôte. Requête et réponse portent
## le secteur, le numéro de visite (sector_version) et l'identité complète : l'hôte ne répond qu'à une
## requête qui vise sa visite en cours, et l'invité ignore toute réponse d'une autre visite ou identité.
var grids_requested: int = 0
var grids_received: int = 0
## Hôte : requêtes refusées (visite ou identité périmée) ; invité : réponses ignorées (périmées ou invalides).
var grids_refused: int = 0
var grid_requests_accepted: int = 0  # hôte
var grids_ignored: int = 0
var grid_ignored_by: Dictionary = {}  # raison -> nombre : sector, visit, identity, idle, invalid
var test_omit_coop_capability: bool = false  # invité de test au protocole 11 sans annonce V4
## Hôte, TESTS : délai de la réponse (ms) ; falsification unique de l'identité de la 1re réponse.
var test_grid_delay_ms: int = 0
var test_grid_tamper_once: bool = false
## Hôte, TESTS : répond même si la visite a changé (réponse périmée) ; retient les instantanés jusqu'à l'échéance (ms ticks).
var test_stale_reply: bool = false
var _test_hold_snapshots_until: int = 0


func test_hold_snapshots(ms: int) -> void:
	_test_hold_snapshots_until = Time.get_ticks_msec() + ms


## Invité : un chargement local de carte (décodage, habillage) bloque l'image ; ce n'est pas un silence de l'hôte.
func note_local_stall() -> void:
	_last_snapshot_ms = Time.get_ticks_msec()


func note_ignored(reason: String) -> void:
	grids_ignored += 1
	grid_ignored_by[reason] = int(grid_ignored_by.get(reason, 0)) + 1


func request_grid(sector: StringName, visit: int, gen: Dictionary) -> void:
	if is_client() and local_slot != 0:
		grids_requested += 1
		if arena.coop_biomes_active:
			_emit(func() -> void: _rpc_request_grid.rpc_id(1, String(sector), visit, gen), false)
		else:
			_rpc_request_grid.rpc_id(1, String(sector), visit, gen)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_grid(sector: String, visit: int, gen: Dictionary) -> void:
	if not is_host() or arena == null or arena.guest_view_identity().is_empty():
		return
	if String(arena.guest_view_identity().get("p", "")).begins_with("site:"):
		grids_refused += 1  # site fixe : l'invité reconstruit la grille lui-même (aucun enregistrement à envoyer)
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != _guest_peer or _guest_peer == 0:
		grids_refused += 1  # seul le pair invité ACTIF est servi (pas un ancien pair en cours de fermeture)
		return
	if not _grid_request_current(sector, visit, gen):
		grids_refused += 1  # visite ou identité périmée : l'invité recevra l'instantané de la visite courante
		return
	grid_requests_accepted += 1
	var reply_gen: Dictionary = arena.guest_view_identity().duplicate(true)
	if test_grid_tamper_once:
		test_grid_tamper_once = false
		if reply_gen.has("pool"):
			(reply_gen["pool"] as Dictionary)["fp"] = "falsifie"
		else:
			reply_gen["rf"] = "falsifie"
	var data: PackedByteArray
	if gen.get("p", "") == "coop_v4":
		data = MapPool.pack(BiomeLayout.coop_geometry(arena.guest_view_definition()))
	else:
		data = SectorBuilder.grid_bytes(arena.guest_view_definition())
	if test_grid_delay_ms > 0:
		await get_tree().create_timer(test_grid_delay_ms / 1000.0).timeout
	# Revérifié JUSTE avant l'envoi (le pair ou la visite ont pu changer pendant l'attente).
	if sender != _guest_peer or not multiplayer.get_peers().has(sender):
		grids_refused += 1
		return
	if not test_stale_reply and not _grid_request_current(sector, visit, gen):
		grids_refused += 1
		return
	_send_meta_if_changed(sender)  # la visite est annoncée avant la réponse, sur le même flux fiable
	_emit(func() -> void:
		if sender == _guest_peer and multiplayer.get_peers().has(sender):
			_rpc_receive_grid.rpc_id(sender, sector, visit, reply_gen, data), false)


func _grid_request_current(sector: String, visit: int, gen: Dictionary) -> bool:
	return String(arena.guest_view_sector()) == sector and arena.guest_view_visit() == visit and arena.guest_view_identity() == gen


@rpc("authority", "call_remote", "reliable")
func _rpc_receive_grid(sector: String, visit: int, gen: Dictionary, data: PackedByteArray) -> void:
	if not is_client() or arena == null:
		return
	grids_received += 1
	if data.size() > MapPool.NET_MAX_BLOB:
		note_ignored("oversize")
		return
	arena.client_receive_grid(StringName(sector), visit, gen, data)


# --- Conditions réseau simulées (TESTS UNIQUEMENT) --------------------------------

## Latence ajoutée (ms, un sens) et perte (0..1) sur les paquets sortants de CETTE instance.
## Les paquets fiables sont retardés mais jamais perdus. Ne remplace pas un vrai test Internet.
func set_simulated_conditions(latency_ms: int, loss: float, rng_seed: int = 12345) -> void:
	sim_latency_ms = maxi(latency_ms, 0)
	sim_loss = clampf(loss, 0.0, 0.9)
	_sim_rng.seed = rng_seed


func _emit(call: Callable, droppable: bool) -> void:
	if sim_latency_ms <= 0 and sim_loss <= 0.0:
		call.call()
		return
	if droppable and _sim_rng.randf() < sim_loss:
		sim_dropped += 1
		return
	_outbox.append([Time.get_ticks_msec() + sim_latency_ms, call])


func _flush_outbox() -> void:
	var now: int = Time.get_ticks_msec()
	while not _outbox.is_empty() and int(_outbox[0][0]) <= now:
		var entry: Array = _outbox.pop_front()
		if _peer != null:
			(entry[1] as Callable).call()


func _process(_delta: float) -> void:
	_flush_outbox()
	_collect_wire_stats()


## Mesures réseau pour les rapports et le HUD.
func stats() -> Dictionary:
	var sorted: Array = rtt_samples.duplicate()
	sorted.sort()
	var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else -1.0
	var avg: float = 0.0
	for s: float in sorted:
		avg += s
	avg = avg / sorted.size() if not sorted.is_empty() else -1.0
	return {"rtt_avg": avg, "rtt_p95": p95, "rtt_max": sorted[-1] if not sorted.is_empty() else -1.0,
		"snap_avg_bytes": float(_sampled_bytes) / maxf(_sampled_count, 1),
		"snap_max_bytes": max_snapshot_bytes, "transition_max_bytes": transition_max_bytes,
		"kbps_avg": wire_bytes_sent * 8.0 / 1000.0 / maxf((Time.get_ticks_msec() - _first_snapshot_ms) / 1000.0, 0.001) if snapshots_sent > 0 else 0.0,
		"wire_bytes": wire_bytes_sent,
		"snapshots_sent": snapshots_sent, "dropped": sim_dropped,
		"prediction": prediction_enabled, "corrections": prediction_corrections, "snaps": prediction_snaps,
		"regular_samples": test_regular_samples, "disrupted_corrections": test_disrupted_corrections,
		"correction_avg": correction_total / maxf(prediction_corrections, 1), "correction_max": correction_max,
		"replayed": replayed_steps, "merged": inputs_merged, "gap_filled": steps_gap_filled, "starved": starved_frames, "diverge": divergent_fields.duplicate()}


# --- Boucle -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if is_client():
		_apply_pending_reconcile()  # dans le pas de physique, avant la prédiction de cette image
	if is_host():
		_pump_coop_profile_rewards(now)
		for id: int in _pending_peers.keys():
			if now - int(_pending_peers[id]) > HANDSHAKE_TIMEOUT_MS:
				_pending_peers.erase(id)
				_pending_join_options.erase(id)
				if _peer != null:
					_peer.disconnect_peer(id)
		# La place qui possède l'or et les offres reste au même joueur jusqu'au Refuge.
		if _reserve_left >= 0.0 and not (arena.coop_biomes_active and arena.encounter != SectorDefs.START):
			_reserve_left -= delta
			if _reserve_left < 0.0:
				_clear_reserved_guest()
		# Le transport et la validation de place tournent ; ni pas de héros,
		# ni simulation d'entrée pendant le gel de la salle.
		if arena.coop_rescue_waiting():
			_input_ack_clock_ms = now
			return
		var input_gated := _guest_peer != 0 and _guest_gated()
		if input_gated:
			_input_ack_clock_ms = now  # le client n'envoie pas de commande en attendant sa carte
		var guest := arena.hero_for_slot(GUEST_SLOT)
		if guest != null and guest.absent:
			guest.input_driven = false
		elif guest != null:
			# Le héros de l'invité avance d'UN pas par intention reçue, au rythme de l'invité qui
			# prédit exactement ces pas (sinon la gigue réseau ajoute/retire des pas et la prédiction
			# diverge). Paquet perdu : prolonger les maintiens connus jusqu'au paquet suivant,
			# qui porte les fronts cumulés. Rafale : au plus MAX_INPUT_QUEUE pas par image ; au-delà d'un retard
			# de MAX_INPUT_BACKLOG, les plus anciennes sont fusionnées (aucun appui perdu, retard borné).
			var live: bool = not _input_queue.is_empty() or (_last_input_ms > 0 and now - _last_input_ms <= INPUT_STALE_MS)
			# Dès que la place est occupée, même avant le premier ACK de la visite,
			# ne pas laisser Hero avancer ou chuter sans commande. Seul le watchdog
			# est suspendu lorsque la confirmation de carte est encore attendue.
			var waiting_on_input: bool = not live and _guest_peer != 0
			guest.input_driven = live or waiting_on_input
			# Seau de jetons : +1 pas par image de l'hôte, réserve de MAX_INPUT_QUEUE ; impossible
			# d'accélérer le héros en envoyant plus d'intentions (ou des séquences « trouées »).
			_step_tokens = mini(_step_tokens + 1, MAX_INPUT_QUEUE)
			if live:
				_input_silenced = false
				var previous_ack := _last_applied_seq
				if _input_queue.is_empty():
					starved_frames += 1
				# Horloges d'autorité au temps hôte, même dans la grâce avant le neutre.
				if _input_queue.is_empty() and _guest_peer != 0:
					guest.tick_remote_input_silence(delta)
				else:
					guest.health.tick(delta)
				while _input_queue.size() > MAX_INPUT_BACKLOG:
					var discarded: PackedFloat32Array = _input_queue.pop_front()
					_apply_input_packet(discarded)
					_apply_amber_tap(discarded, guest)
					inputs_merged += 1
				while not _input_queue.is_empty() and _step_tokens > 0:
					var data: PackedFloat32Array = _input_queue.pop_front()
					var seq_delta: int = 1 if _last_applied_seq <= 0 else int(data[INPUT_SEQ]) - _last_applied_seq
					if test_prediction_probe and seq_delta > 1:
						test_input_gaps += 1
					var gap: int = clampi(seq_delta, 1, mini(MAX_GAP_FILL, _step_tokens))
					for i: int in range(1, gap):
						# Les fronts éventuellement fusionnés restent en attente du pas accusé.
						guest.intent.copy_from(_remote_intent)
						guest.intent.clear_edges()
						guest.step(delta)
					_apply_input_packet(data)
					guest.intent.copy_from(_remote_intent)
					guest.step(delta)
					guest.intent.clear_edges()
					_remote_intent.clear_edges()
					_apply_amber_tap(data, guest)
					_step_tokens -= gap
					steps_gap_filled += gap - 1
				if _last_applied_seq > previous_ack:
					_input_ack_clock_ms = now
			else:
				if _guest_peer != 0:
					_remote_intent = HeroIntent.new()
				guest.intent.copy_from(_remote_intent)
				_remote_intent.clear_edges()
				if waiting_on_input:
					# Interrompre la commande ET sa vitesse résiduelle sans appeler step().
					# Ne pas effacer l'impulsion d'un coup subi ou la vitesse verticale.
					if not _input_silenced and guest.state not in [Hero.State.HURT, Hero.State.DEAD]:
						guest.velocity.x = 0.0
					_input_silenced = true
					guest.tick_remote_input_silence(delta)
					if not input_gated and not arena.coop_rescue_waiting() and now - _input_ack_clock_ms >= INPUT_ACK_TIMEOUT_MS:
						_disconnect_stalled_input()
	elif is_client() and local_slot != 0 and _peer != null:
		if now - _last_snapshot_ms > SNAPSHOT_STALE_MS:
			_emit_server_lost()
			return
		if client_rescue_frozen:
			return  # pas d’entrée ni de prédiction sous le compte à rebours
		if use_device_input:
			local_intent.read_device()
		if arena._client_loading and not test_leak_input:
			local_intent.copy_from(HeroIntent.new())
			if arena.coop_biomes_active:
				return
		var sim := _send_input()
		_predict(sim, delta)


## Envoie l'intention de cette image et renvoie l'intention EXACTE que l'hôte appliquera
## (mêmes valeurs flottantes 32 bits, mêmes fronts) : c'est elle que l'invité prédit.
func _send_input() -> HeroIntent:
	var it := local_intent
	var edges: Array[bool] = it.edges()
	for i: int in HeroIntent.EDGE_COUNT:
		_edge_counts[i] += 1 if edges[i] else 0
	_seq += 1
	var holds: PackedFloat32Array = it.pack()
	var data := PackedFloat32Array([holds[0], holds[1], holds[2], float(int(holds[3]) & ~HeroIntent.EDGE_BITS)])
	for c: int in _edge_counts:
		data.append(float(c))
	data.append(float(_seq))
	if arena.coop_biomes_active:
		data.append(float(arena._client_sector_version))
	elif _amber_tap_seq >= 0 and _seq - _amber_tap_seq < AMBER_TAP_FRAMES \
			and _amber_tap_visit == arena._client_sector_version and not arena._client_loading:
		data.append(float(_amber_tap_seq))
		data.append(float(_amber_tap_visit))
	var sim := HeroIntent.new()
	sim.merge_packed(PackedFloat32Array([data[0], data[1], data[2], data[3]]))
	sim.add_edges(edges)
	_sent_times[_seq] = Time.get_ticks_msec()
	if _sent_times.size() > 512:
		_sent_times.erase(_sent_times.keys()[0])
	_emit(func() -> void: _rpc_input.rpc_id(1, data), true)
	_flush()
	it.clear_edges()
	return sim


# --- Prédiction et réconciliation (invité) --------------------------------------------

## Héros prédit localement, ou null (prédiction désactivée, pas encore créé, absent, à terre…).
func predicted_hero() -> Hero:
	if not prediction_enabled or not is_client():
		return null
	var h := arena.local_hero()
	return h if h != null and h.predicted else null


func _predict(sim: HeroIntent, delta: float) -> void:
	var h := predicted_hero()
	if h == null or arena._client_loading:
		return  # carte de l'hôte pas encore validée : héros figé, rien à prédire
	var now := Time.get_ticks_msec()
	if _prediction_ack_clock_ms == 0:
		_prediction_ack_clock_ms = now
	if now - _prediction_ack_clock_ms >= PREDICTION_ACK_SILENCE_MS:
		# L'hôte ne rattrapera pas toutes les images perdues. Conserver l'historique déjà
		# prédit, mais cesser de l'allonger jusqu'à ce qu'un ACK neuf arrive. _send_input
		# continue de tourner : l'invité peut reprendre dès que sa liaison remarchera.
		return
	var entry: Array = [_seq, sim, []]
	_history.append(entry)
	if _history.size() > MAX_PREDICTION_HISTORY:
		_history.pop_front()
	h.intent.copy_from(sim)
	h.predict_step(delta)
	h.intent.clear_edges()
	entry[2] = h.movement_state()  # état prédit après cette intention (diagnostic de divergence)


## Réconciliation : repartir de l'état autoritaire (accusé = dernière intention appliquée par
## l'hôte), rejouer les intentions suivantes, et absorber l'écart dans un décalage visuel.
func reconcile(h: Hero, auth: Array, ack: int, hard_reset: bool, disruptions: int = -1) -> void:
	var sim_before: Vector2 = h.global_position
	var before: Vector2 = sim_before + h.visual_offset
	for e: Array in _history:
		if int(e[0]) == ack and not (e[2] as Array).is_empty():
			_note_divergence(e[2], auth)
			break
	while not _history.is_empty() and int(_history[0][0]) <= ack:
		_history.pop_front()
	h.set_movement_state(auth)
	h.refresh_floor()
	var dt: float = 1.0 / Engine.physics_ticks_per_second
	h.replaying = true
	for entry: Array in _history:
		h.intent.copy_from(entry[1])
		h.predict_step(dt)
		h.intent.clear_edges()
	h.replaying = false
	replayed_steps += _history.size()
	# correction = écart de la position SIMULÉE (la vraie erreur de prédiction) ; le décalage visuel
	# absorbe en plus ce qui reste d'un lissage précédent (sinon il serait recompté à chaque instantané).
	var correction: float = (sim_before - h.global_position).length()
	var error: Vector2 = before - h.global_position
	var disrupted: bool = disruptions > _probe_last_disruptions
	if disruptions >= 0:
		if not hard_reset and not disrupted and ack > _probe_last_ack:
			test_regular_samples += 1
		_probe_last_disruptions = disruptions
		_probe_last_ack = ack
	if hard_reset or correction > SNAP_DISTANCE:
		# Changement de secteur, réapparition, recul important : on recale franchement.
		h.visual_offset = Vector2.ZERO
		if not hard_reset:
			prediction_snaps += 1
	else:
		h.visual_offset = error
		if correction > 0.5:
			prediction_corrections += 1
			if disrupted:
				test_disrupted_corrections += 1
			correction_total += correction
			correction_max = maxf(correction_max, correction)


## Méta-données fiables (portent la visite `sv`) : toujours envoyées AVANT une réponse de grille de cette visite.
func _send_meta_if_changed(peer: int) -> void:
	var m: Dictionary = arena.meta()
	var mh: int = hash(m)
	if mh != _sent_meta_hash:
		_sent_meta_hash = mh
		_emit(func() -> void:
			if peer == _guest_peer and multiplayer.get_peers().has(peer):
				_rpc_meta.rpc_id(peer, m), false)


## Appelé après la simulation de la frame (NetSnapshotPump, priorité haute).
func send_snapshot() -> void:
	if not is_host() or _guest_peer == 0:
		return
	var peer: int = _guest_peer
	_send_meta_if_changed(peer)
	if Time.get_ticks_msec() < _test_hold_snapshots_until:
		return  # TESTS : instantanés retenus (la méta, fiable, part quand même)
	var snap := build_snapshot()
	# Un paquet retardé ne doit plus partir vers le pair qui vient de libérer la place.
	_emit(func() -> void:
		if peer == _guest_peer and multiplayer.get_peers().has(peer):
			_rpc_snapshot.rpc_id(peer, snap), true)
	_flush()
	if snapshots_sent == 0:
		_first_snapshot_ms = Time.get_ticks_msec()
	snapshots_sent += 1
	# Taille brute (avant compression ENet) : mesurée 1 fois sur 10, et à chaque changement de secteur.
	var transition: bool = int(snap["sv"]) != _last_sent_sector_version
	if transition or snapshots_sent % 10 == 1:
		last_snapshot_bytes = var_to_bytes(snap).size()
		_sampled_bytes += last_snapshot_bytes
		_sampled_count += 1
		max_snapshot_bytes = maxi(max_snapshot_bytes, last_snapshot_bytes)
	if transition:
		_last_sent_sector_version = int(snap["sv"])
		transition_max_bytes = maxi(transition_max_bytes, last_snapshot_bytes)


## Envoie immédiatement les paquets en attente (≈ une demi-trame de latence en moins).
func _flush() -> void:
	if _peer != null and _peer.host != null and sim_latency_ms <= 0:
		_peer.host.flush()


## Octets réellement émis sur le réseau (compressés, en-têtes ENet compris).
func _collect_wire_stats() -> void:
	if _peer != null and _peer.host != null:
		wire_bytes_sent += int(_peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))


func build_snapshot() -> Dictionary:
	_tick += 1
	var scoped: bool = arena.organica_split_active()
	var heroes: Array = []
	for slot: int in arena.heroes:
		var h := arena.hero_for_slot(slot)
		if h != null:
			heroes.append([slot, arena.guest_organica_split_host_view() if scoped and slot == HOST_SLOT else h.net_state()])
	var ents: Array = []
	for node: Node in get_tree().get_nodes_in_group(ENTITY_GROUP):
		if node.is_queued_for_deletion() or not arena.is_ancestor_of(node) \
				or (scoped and not arena.guest_organica_split_contains(node)):
			continue
		var id: int = node.get_meta(&"net_id", 0)
		if id == 0:
			id = _next_net_id
			_next_net_id += 1
			node.set_meta(&"net_id", id)
		ents.append([id, node.net_type(), node.net_state()])
	var snap_out: Dictionary = {"t": _tick, "e": arena.guest_view_sector(), "sv": arena.guest_view_visit(),
		"g": [] if arena.organica_mirror_active() else arena.gates_state(),
		"ack": _last_applied_seq, "h": heroes, "n": ents}
	# J8 : identité de génération du secteur (dans l instantané même : l invité l a au chargement).
	var generation := arena.guest_view_identity()
	if not generation.is_empty():
		snap_out["gen"] = generation
	if arena.coop_biomes_active:
		snap_out["coop_v4"] = true
		if arena.refuge_bourg:
			snap_out["bourg"] = true
		# Première expédition à deux : drapeaux posés AVANT le chargement de la carte chez l'invité.
		var cloche := arena.cloche_net_state()
		if not cloche.is_empty():
			snap_out["cl"] = cloche
		snap_out["vg"] = arena.coop_gates_state()
	var block := arena.organica_block_snapshot()
	if not block.is_empty():
		snap_out[OrganicaBlockWire.KEY] = block
	if arena.coop_rescue_waiting():
		snap_out["rescue_frozen"] = true
	if test_prediction_probe:
		snap_out["test_input_disruptions"] = test_input_gaps + inputs_merged
	return snap_out


# --- Entités côté invité ----------------------------------------------------

## Crée, met à jour et retire les entités affichées chez l'invité (jamais simulées).
func client_apply_entities(ents: Array, parent: Node) -> void:
	var seen: Dictionary = {}
	for entry: Array in ents:
		var id: int = entry[0]
		var type: StringName = entry[1]
		var state: Dictionary = entry[2]
		seen[id] = true
		var node: Node = _client_entities.get(id)
		var fresh: bool = node == null or not is_instance_valid(node)
		if fresh:
			node = _create_entity(type)
			if node == null:
				continue
			node.process_mode = Node.PROCESS_MODE_DISABLED
			node.set_meta(&"net_id", id)
			if node is EnemyProjectile or node is Breakable or node is Hazard or node is RewardPedestal or node is Imprint:
				node.apply_net_state(state)
			parent.add_child(node)
			_client_entities[id] = node
		var unparked: bool = _client_parked_block_beasts.erase(id)
		if unparked:
			if node.get_parent() != parent:
				node.reparent(parent, true)
			node.show()
		# Éclats de contact chez l'invité : les PV d'une cible baissent (l'hôte les pose au contact confirmé).
		# Pas à la création ni au retour d'une bête garée (une baisse de PV pendant son absence n'est pas un contact).
		var life: Health = node.get("health") if not fresh and not unparked and (node is Enemy or node is TrainingDummy) else null
		var hp_before: int = life.hp if life != null else -1
		node.apply_net_state(state)
		if life != null and hp_before > 0 and life.hp < hp_before:
			ImpactSparks.spawn(node as Node2D, hp_before - life.hp)
	for id: int in _client_entities.keys():
		if not seen.has(id):
			var gone: Node = _client_entities[id]
			_client_entities.erase(id)
			_client_parked_block_beasts.erase(id)
			if is_instance_valid(gone):
				gone.get_parent().remove_child(gone)
				gone.queue_free()


func client_entity_count(type: StringName = &"") -> int:
	var n: int = 0
	for node: Node in _client_entities.values():
		if is_instance_valid(node) and (type == &"" or node.net_type() == type):
			n += 1
	return n


## Appel après preuve du même bloc. Seules les bêtes à la fois déjà affichées
## et présentes avec le même ID/type dans l'instantané autoritaire sont conservées.
## Pendant le chargement, elles sont cachées hors du conteneur nettoyé du secteur.
func client_park_block_beasts(ents: Array, parking: Node2D) -> void:
	var types := {}
	for entry: Variant in ents:
		if entry is Array and entry.size() == 3 and entry[0] is int and entry[1] is StringName:
			types[entry[0]] = entry[1]
	_client_parked_block_beasts.clear()
	for id: int in _client_entities:
		var beast := _client_entities[id] as OrganicaBeast
		if not is_instance_valid(beast) or beast.is_queued_for_deletion() or beast.get_parent() == null \
				or types.get(id) != beast.net_type():
			continue
		beast.hide()
		if beast.get_parent() != parking:
			beast.reparent(parking, true)
		_client_parked_block_beasts[id] = true


func client_clear_entities(keep_parked_block_beasts: bool = false) -> void:
	for id: int in _client_entities.keys():
		if keep_parked_block_beasts and _client_parked_block_beasts.has(id):
			continue
		var node: Node = _client_entities[id]
		if is_instance_valid(node) and node.get_parent() != null:
			node.get_parent().remove_child(node)
			node.queue_free()
		_client_entities.erase(id)
		_client_parked_block_beasts.erase(id)


## Registre des entités répliquées : type réseau → scène (chemin) ou script.
## Tout nouveau type d'entité DOIT être ajouté ici (vérifié par test : un type inconnu chez
## l'invité serait invisible pour lui).
const ENTITY_REGISTRY: Dictionary = {
	&"grunt": "res://scenes/enemies/grunt.tscn",
	&"boss": "res://scenes/enemies/boss_draft.tscn",
	&"lanceur": "res://scenes/enemies/lanceur.tscn",
	&"cabane_predateur": "res://scenes/enemies/cabane_predateur.tscn",
	&"loup": "res://scripts/enemies/beasts/loup.gd",
	&"sanglier": "res://scripts/enemies/beasts/sanglier.gd",
	&"rat_geant": "res://scripts/enemies/beasts/rat_geant.gd",
	&"chauve_souris": "res://scripts/enemies/beasts/chauve_souris.gd",
	&"araignee": "res://scripts/enemies/beasts/araignee.gd",
	&"scarabee": "res://scripts/enemies/beasts/scarabee.gd",
	&"cerf_maudit": "res://scripts/enemies/beasts/cerf_maudit.gd",
	&"parasite": "res://scripts/enemies/beasts/parasite.gd",
	&"chevalier_dechu": "res://scripts/enemies/beasts/chevalier_dechu.gd",
	&"spectre_abyssal": "res://scripts/enemies/beasts/spectre_abyssal.gd",
	&"patriarche": "res://scripts/enemies/beasts/patriarche.gd",
	&"reine_profondeurs": "res://scripts/enemies/beasts/reine_profondeurs.gd",
	&"roi_bois_maudits": "res://scripts/enemies/beasts/roi_bois_maudits.gd",
	&"chevalier_sans_ame": "res://scripts/enemies/beasts/chevalier_sans_ame.gd",
	&"dummy": "res://scenes/enemies/training_dummy.tscn",
	&"proj": "res://scripts/combat/projectile.gd",
	&"eproj": "res://scripts/combat/enemy_projectile.gd",
	&"trouvaille": "res://scripts/world/trouvaille.gd",
	&"faction_unit": "res://scripts/world/faction_unit.gd",
	&"servant": "res://scripts/heroes/servant.gd",
	&"reserve": "res://scripts/world/water_reserve.gd",
	&"breakable": "res://scripts/world/breakable.gd",
	&"hazard": "res://scripts/world/hazard.gd",
	&"lair_decor": "res://scripts/world/lair_decor.gd",
	&"boss_puits": "res://scripts/enemies/boss_puits.gd",
	&"boss_cretes": "res://scripts/enemies/boss_cretes.gd",
	&"geolier": "res://scripts/enemies/geolier.gd",
	&"boss_esprit": "res://scripts/enemies/boss_esprit.gd",
	&"boss_veilleur": "res://scripts/enemies/boss_final.gd",
	&"pedestal": "res://scripts/world/reward_pedestal.gd",
	&"fx_flash": "res://scripts/world/fx_flash.gd",
	&"imprint": "res://scripts/world/imprint.gd",
	&"heal_source": "res://scripts/world/heal_source.gd",
	&"npc": "res://scripts/npc/npc_actor.gd",
	# Organica (récit H-5) : les 10 espèces et les cœurs.
	&"rampant": "res://scripts/enemies/organica/organica_crawler.gd",
	&"oeil": "res://scripts/enemies/organica/organica_eye.gd",
	&"gardien": "res://scripts/enemies/organica/organica_guardian.gd",
	&"sangsue": "res://scripts/enemies/organica/organica_leech.gd",
	&"anticorps": "res://scripts/enemies/organica/organica_antibody.gd",
	&"gueule": "res://scripts/enemies/organica/organica_maw.gd",
	&"assimile": "res://scripts/enemies/organica/organica_assimilated.gd",
	&"genitrice": "res://scripts/enemies/organica/organica_brooder.gd",
	&"tisseur": "res://scripts/enemies/organica/organica_weaver.gd",
	&"devoreur": "res://scripts/enemies/organica/organica_devourer.gd",
	&"organica_heart": "res://scripts/enemies/organica_heart.gd",
	&"organica_primordial": "res://scripts/enemies/organica_primordial.gd",
	&"organica_worm": "res://scripts/enemies/organica_worm_boss.gd",
}


func _create_entity(type: StringName) -> Node:
	if not ENTITY_REGISTRY.has(type):
		push_error("NetSync : type d'entité inconnu %s (absent d'ENTITY_REGISTRY)" % type)
		return null
	var res: Resource = load(ENTITY_REGISTRY[type])
	if res is PackedScene:
		return (res as PackedScene).instantiate()
	return (res as GDScript).new()


func _note_divergence(mine: Array, auth: Array) -> void:
	for k: int in mini(mine.size(), auth.size()):
		var a: Variant = mine[k]
		var b: Variant = auth[k]
		var differs: bool = false
		if a is Vector2:
			differs = (a as Vector2).distance_to(b) > 0.05
		elif a is float:
			differs = absf(float(a) - float(b)) > 0.001
		else:
			differs = a != b
		if differs:
			divergent_fields[k] = int(divergent_fields.get(k, 0)) + 1


## Réconciliation différée : l'instantané arrive pendant le traitement réseau (hors pas de
## physique) ; le rejeu des intentions doit se faire DANS le pas de physique, comme chez l'hôte
## (sinon les déplacements rejoués divergent légèrement de ceux de l'hôte). On ne garde que
## le plus récent ; un rechargement/une création (recalage franc) n'est jamais perdu.
var _pending_reconcile: Array = []


## Le prochain état autoritaire initialise le héros dans la nouvelle carte.
func client_reset_prediction() -> void:
	_pending_reconcile.clear()
	_history.clear()
	_prediction_ack = -1
	_prediction_ack_clock_ms = 0


func queue_reconcile(h: Hero, auth: Array, ack: int, hard_reset: bool, disruptions: int = -1) -> void:
	var hard: bool = hard_reset or (not _pending_reconcile.is_empty() and bool(_pending_reconcile[3]))
	_pending_reconcile = [h, auth, ack, hard, disruptions]


func _apply_pending_reconcile() -> void:
	if _pending_reconcile.is_empty():
		return
	var p: Array = _pending_reconcile
	_pending_reconcile = []
	if is_instance_valid(p[0]) and (p[0] as Hero).predicted:
		var ack: int = p[2]
		if ack > _prediction_ack:
			_prediction_ack = ack
			_prediction_ack_clock_ms = Time.get_ticks_msec()
		reconcile(p[0], p[1], ack, p[3], p[4])


## Adresses IPv4 LOCALES (réseau domestique) de cette machine, pour l'hôte (J7). Ce ne sont PAS des
## adresses publiques : par Internet, il faut l'adresse publique de la box et un port ouvert.
static func local_ipv4() -> Array[String]:
	var out: Array[String] = []
	for a: String in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		var p := a.split(".")
		var b: int = int(p[1])
		if a.begins_with("10.") or a.begins_with("192.168.") or (a.begins_with("172.") and b >= 16 and b <= 31):
			out.append(a)
	# Ordre : réseau domestique d'abord (192.168.x, puis 10.x) ; en dernier les plages souvent prises
	# par des cartes virtuelles (192.168.56.x de VirtualBox, 172.16-31.x de Docker/WSL/Hyper-V).
	out.sort_custom(func(x: String, y: String) -> bool: return _ip_rank(x) < _ip_rank(y))
	return out


static func _ip_rank(a: String) -> int:
	if a.begins_with("192.168.56."):
		return 3
	if a.begins_with("192.168."):
		return 0
	if a.begins_with("10."):
		return 1
	return 2


# --- Progression V2.5 -----------------------------------------------------------

## Invité : envoie à l'hôte ce qui change le combat de ses héros (talents, voie, arme).
func send_progress_summary(altar: Dictionary = {}) -> void:
	if is_client() and local_slot == GUEST_SLOT and arena != null:
		var summaries: Dictionary = arena.progress_summaries()
		if not altar.is_empty():
			summaries["altar"] = altar
		_rpc_guest_progress.rpc_id(1, summaries)


## Même flux fiable que la progression. Les anciens hôtes ignorent la clé facultative.
func request_ultimate(id: StringName, clan: StringName, visit: int) -> void:
	if is_client() and local_slot == GUEST_SLOT:
		var summaries: Dictionary = arena.progress_summaries()
		summaries["ultimate"] = {"id": id, "clan": clan, "visit": visit}
		_emit(func() -> void: _rpc_guest_progress.rpc_id(1, summaries), false)


## Intention facultative sur le flux fiable existant, sans nouveau numéro de RPC.
func request_coop_travel(world_travel: bool, destination: StringName, visit: int) -> void:
	if not is_client() or local_slot != GUEST_SLOT or not arena.coop_biomes_active:
		return
	_travel_request_id += 1
	var request := {"travel": {"world": world_travel, "destination": String(destination),
		"visit": visit, "id": _travel_request_id}}
	_emit(func() -> void: _rpc_guest_progress.rpc_id(1, request), false)


func reply_block_zone(visit: int, revision: int, digest: String) -> void:
	if is_client() and local_slot == GUEST_SLOT:
		var ready := {"visit": visit, "revision": revision, "hash": digest}
		_emit(func() -> void: _rpc_guest_progress.rpc_id(1, {"block_ready": ready}), false)


func reply_coop_travel(serial: int, visit: int, ready: bool) -> void:
	if not is_client() or local_slot != GUEST_SLOT or not arena.coop_biomes_active:
		return
	var response := {"travel_check": {"id": serial, "visit": visit, "ready": ready}}
	_emit(func() -> void: _rpc_guest_progress.rpc_id(1, response), false)


func _receive_coop_travel(raw: Variant) -> void:
	if not arena.coop_biomes_active or not raw is Dictionary:
		return
	var request_id: Variant = raw.get("id", 0)
	var visit: Variant = raw.get("visit", -1)
	var destination: Variant = raw.get("destination", "")
	var world_travel: Variant = raw.get("world", null)
	if not request_id is int or request_id <= _last_travel_request or not visit is int \
			or not destination is String or destination.length() > 64 or not world_travel is bool:
		return
	_last_travel_request = request_id
	var reason := arena.arbitrate_coop_travel(world_travel, StringName(destination), visit)
	if not reason.is_empty():
		arena._coop_travel_reply = {"visit": arena.sector_version, "reason": reason, "id": request_id}


@rpc("any_peer", "call_remote", "reliable")
func _rpc_guest_progress(raw: Variant) -> void:
	if not is_host() or multiplayer.get_remote_sender_id() != _guest_peer:
		return
	if arena.coop_rescue_waiting() and raw is Dictionary and (raw.has("travel") or raw.has("travel_check")):
		return
	if raw is Dictionary and raw.has("block_ready"):
		arena.confirm_block_zone(raw["block_ready"])
		return
	if raw is Dictionary and raw.has("travel"):
		_receive_coop_travel(raw.get("travel", {}))
		return
	if raw is Dictionary and raw.has("travel_check"):
		var response: Variant = raw.get("travel_check", {})
		if arena.coop_biomes_active and response is Dictionary:
			var serial: Variant = response.get("id", -1)
			var visit: Variant = response.get("visit", -1)
			var ready: Variant = response.get("ready", null)
			if serial is int and visit is int and ready is bool:
				arena.confirm_coop_travel(serial, visit, ready)
		return
	if raw is Dictionary and raw.has("ultimate"):
		if arena.coop_rescue_waiting() or (arena.coop_biomes_active and _guest_gated()):
			return
		var choice: Variant = raw.get("ultimate", {})
		if choice is Dictionary:
			var id: Variant = choice.get("id", &"")
			var clan: Variant = choice.get("clan", &"")
			var visit: Variant = choice.get("visit", -1)
			if (id is String or id is StringName) and (clan is String or clan is StringName) and visit is int:
				arena.equip_ultimate_for_slot(GUEST_SLOT, StringName(id), StringName(clan), visit)
		return
	var summaries := sanitize_summaries(raw)
	var altar: Variant = raw.get("altar", null) if raw is Dictionary else null
	var faucheuse: Dictionary = summaries.get(BranchAltar.HERO, {})
	if altar is Dictionary:
		if arena.coop_rescue_waiting() or (arena.coop_biomes_active and _guest_gated()):
			return
		arena.arbitrate_branch_altar(altar, faucheuse)
		return
	if arena.encounter != SectorDefs.START and guest_progress.has(BranchAltar.HERO):
		# En expédition, seul un accord de l'autel peut changer la voie déjà appliquée.
		summaries[BranchAltar.HERO] = guest_progress[BranchAltar.HERO]
	guest_progress = summaries
	arena.mark_progress_dirty()


## Résumés reçus : seuls les talents valides et payables au niveau maximal, une voie du bon héros, une arme existante.
## Compteurs d'appuis à zéro, un par front de HeroIntent.edges() (10 depuis le bouton de voie, V3.4b).
static func zero_counts() -> Array[int]:
	var out: Array[int] = []
	out.resize(HeroIntent.EDGE_COUNT)
	out.fill(0)
	return out


static func sanitize_summaries(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not raw is Dictionary:
		return out
	var heroes: Dictionary = {}
	for h: StringName in ProgressDefs.TREES:
		var src: Variant = (raw as Dictionary).get(h, (raw as Dictionary).get(String(h), {}))
		if not src is Dictionary:
			continue
		var path: String = str(src.get("path", ""))
		var paths: Array = src["paths"].duplicate() if h == BranchAltar.HERO and src.get("paths") is Array else []
		if path != "":
			paths.append(path)  # les anciens résumés ne contiennent que la voie choisie
		heroes[h] = {"xp": ProgressDefs.LEVEL_XP[ProgressDefs.LEVEL_XP.size() - 1], "nodes": src.get("nodes", []),
			"paths": paths, "path": path, "weapon": src.get("weapon", 0)}
	var book := ProgressBook.sanitize({"heroes": heroes})
	for h: StringName in heroes:
		out[h] = ProgressBook.combat_summary(book, h)
		if h == BranchAltar.HERO:
			out[h]["paths"] = ProgressBook.hero(book, h)["paths"]
	return out


const COOP_REWARD_BATCH: int = 32
const COOP_REWARD_KIND: String = "gains_coop_v4"
var _coop_reward_outbox: Dictionary = {}
var _coop_reward_path: String = ""
var _coop_reward_dirty: bool = false
var _coop_reward_shadow: String = ""
var _coop_reward_unreadable: bool = false
var _coop_reward_retry_ms: int = 0
var test_hold_coop_reward_ack: bool = false
var test_coop_reward_deliveries: int = 0


func load_coop_reward_outbox(profile_path: String) -> void:
	if not profile_path.is_empty():
		_coop_reward_path = profile_path + ".gains"
		# Natif uniquement : le secours de panne est un instantané complet, jamais
		# une union avec l'ancien fichier (qui pourrait ressusciter des lots acquittés).
		var shadow := _coop_reward_path + ".shadow"
		if not OS.has_feature("web") and (FileAccess.file_exists(shadow) or FileAccess.file_exists(shadow + ".bak")):
			_coop_reward_shadow = shadow
		var source := _coop_reward_path if _coop_reward_shadow.is_empty() else _coop_reward_shadow
		var saved := SaveStore.read(source, COOP_REWARD_KIND)
		if not _coop_reward_shadow.is_empty() and not saved.get("pending") is Dictionary:
			_coop_reward_unreadable = true
			push_warning("File des gains de secours illisible : conservée sans écrasement.")
			return
		var pending: Variant = saved.get("pending", {})
		if pending is Dictionary:
			_coop_reward_outbox = pending


func coop_reward_recipient(slot: int) -> String:
	if slot == HOST_SLOT:
		return "host"
	return _guest_token.sha256_text() if slot == GUEST_SLOT and not _guest_token.is_empty() else ""


func queue_coop_profile_rewards(staged: Dictionary) -> bool:
	for recipient: String in staged:
		var pending: Dictionary = _coop_reward_outbox.get_or_add(recipient, {})
		var gains: Dictionary = staged.get(recipient, {})
		for id: Variant in gains:
			if not pending.has(id):
				pending[id] = gains[id]
				_coop_reward_dirty = true
	_coop_reward_retry_ms = 0
	return _save_coop_reward_outbox()


func _save_coop_reward_outbox() -> bool:
	if arena.coop_rescue_waiting():
		return false
	# La file durable et la distribution ne bougent pas durant la séparation.
	# Un lot reçu sous le gel client n’est ni écrit ni acquitté. Il reste
	# dans cette file et sera renvoyé après la réunion.
	if arena.organica_split_checkpoint_protected():
		return not _coop_reward_dirty
	if _coop_reward_dirty:
		# Une session sans dossier utilise la file en mémoire.
		_coop_reward_dirty = not _coop_reward_path.is_empty() and not _write_coop_reward_snapshot()
	return not _coop_reward_dirty


func _write_coop_reward_snapshot() -> bool:
	if _coop_reward_unreadable:
		return false
	var snapshot := {"pending": _coop_reward_outbox}
	if OS.has_feature("web"):
		return SaveStore.write(_coop_reward_path, COOP_REWARD_KIND, snapshot)
	if _coop_reward_shadow.is_empty():
		if SaveStore.write(_coop_reward_path, COOP_REWARD_KIND, snapshot):
			return true
		var shadow := _coop_reward_path + ".shadow"
		if not SaveStore.write(shadow, COOP_REWARD_KIND, snapshot):
			return false  # rien de nouveau n'est durable ; l'appelant garde le lot en mémoire
		_coop_reward_shadow = shadow
		return true
	# Une fois le secours en service, il reste prioritaire jusqu'à la confirmation
	# du fichier historique puis au retrait intégral des copies de secours.
	if not SaveStore.write(_coop_reward_shadow, COOP_REWARD_KIND, snapshot):
		return false
	if SaveStore.write(_coop_reward_path, COOP_REWARD_KIND, snapshot):
		var backup := _coop_reward_shadow + ".bak"
		if (not FileAccess.file_exists(backup) or DirAccess.remove_absolute(backup) == OK) \
				and DirAccess.remove_absolute(_coop_reward_shadow) == OK:
			_coop_reward_shadow = ""
	return true


func _coop_pending_batch(recipient: String, include_legacy: bool = true) -> Dictionary:
	var pending: Variant = _coop_reward_outbox.get(recipient, {})
	var batch: Dictionary = {}
	if pending is Dictionary:
		for id: Variant in pending:
			if id is String and id.begins_with("legacy:") and not include_legacy:
				continue  # un ancien client V4 ignorerait l'or mais pourrait acquitter le gain
			batch[id] = pending[id]
			if batch.size() >= COOP_REWARD_BATCH:
				break
	return batch


func _pump_coop_profile_rewards(now: int) -> void:
	if arena.coop_rescue_waiting():
		return
	if arena.organica_split_checkpoint_protected() or now < _coop_reward_retry_ms \
			or (_coop_reward_outbox.is_empty() and not _coop_reward_dirty):
		return
	_coop_reward_retry_ms = now + 1000
	if not _save_coop_reward_outbox():
		return
	arena.finish_coop_reward_closure()
	var local_batch := _coop_pending_batch("host")
	if not local_batch.is_empty():
		var local_ids := arena.commit_coop_profile_rewards(local_batch)
		if not local_ids.is_empty() and SaveStore.coop_profile_synced(arena.profile_path, local_ids):
			_ack_coop_profile_rewards("host", local_ids)
	if _guest_peer != 0 and _split_fence_peer == 0 and (arena.coop_biomes_active or _guest_durable_legacy_gains):
		var batch := _coop_pending_batch(coop_reward_recipient(GUEST_SLOT), _guest_durable_legacy_gains)
		if not batch.is_empty():
			var peer: int = _guest_peer
			_emit(func() -> void:
				if peer == _guest_peer and _split_fence_peer == 0 and not arena.organica_split_checkpoint_protected() \
						and not arena.coop_rescue_waiting():
					_rpc_guest_rewards.rpc_id(peer, {"coop_receipts_v4": batch}), false)


func _ack_coop_profile_rewards(recipient: String, ids: Array) -> void:
	if arena.coop_rescue_waiting():
		return
	if arena.organica_split_checkpoint_protected():
		return  # on redemande le reçu distinct à la réunion, sans réécrire .gains
	var pending: Variant = _coop_reward_outbox.get(recipient, {})
	if not pending is Dictionary:
		return
	for id: Variant in ids:
		if id is String and pending.erase(id):
			_coop_reward_dirty = true
	if pending.is_empty():
		_coop_reward_outbox.erase(recipient)
	_save_coop_reward_outbox()


func _receive_coop_profile_rewards(batch: Variant) -> void:
	if not batch is Dictionary or batch.size() > COOP_REWARD_BATCH:
		return
	if _client_split_rewards_frozen:
		if arena.net_config.has("net_test"):
			test_split_frozen_receives += 1
		return  # aucun ACK : l'hôte garde le lot durable et le renverra
	if arena.net_config.has("net_test"):
		test_coop_reward_deliveries += 1
	var ids := arena.commit_coop_profile_rewards(batch)
	# Sur Web, une écriture dans la FS et un reçu en mémoire ne sont pas
	# durables. Tant que le profil exact n'est pas confirmé, l'hôte renvoie le lot.
	if not ids.is_empty() and not test_hold_coop_reward_ack and SaveStore.coop_profile_synced(arena.profile_path, ids):
		_emit(func() -> void:
			if arena.net_config.has("net_test"):
				for id: String in ids:
					test_profile_reward_acks[id] = int(test_profile_reward_acks.get(id, 0)) + 1
			_rpc_zz_clan_roster.rpc_id(1, {"coop_reward_ack": ids}), false)


## Hôte : gains hors salles durables et réservés au jeton qui jouait à l'octroi.
## L'or des salles ne passe pas ici : il reste dans le portefeuille par place.
func queue_guest_rewards(hero_id: StringName, xp: int, gold: int, essence: int, stats: Dictionary, event_identity: String = "") -> bool:
	if not is_host() or not ProgressDefs.TREES.has(hero_id) or (xp <= 0 and gold <= 0 and essence <= 0 and stats.is_empty()):
		return true
	var recipient := coop_reward_recipient(GUEST_SLOT)
	if recipient.is_empty():
		return true
	# Le même événement restauré est confirmé à nouveau sans crédit ; les événements
	# sans ancre de reprise gardent un identifiant neuf comme en CB-14.
	var id := "legacy:" + (event_identity if not event_identity.is_empty() else Crypto.new().generate_random_bytes(16).hex_encode())
	return queue_coop_profile_rewards({recipient: {id: {"hero": hero_id, "xp": clampi(xp, 0, 5000),
		"legacy_gold": clampi(gold, 0, 5000), "essence": clampi(essence, 0, 500), "stats": stats.duplicate(true)}}})


func _flush_guest_rewards() -> void:
	# La pompe normale envoie seulement après la sauvegarde, jusqu'au reçu.
	_coop_reward_retry_ms = 0

@rpc("authority", "call_remote", "reliable")
func _rpc_guest_rewards(raw: Variant) -> void:
	if is_client() and local_slot == GUEST_SLOT and multiplayer.get_remote_sender_id() == 1:
		if raw is Dictionary and raw.has("organica_split_reward_fence"):
			_client_set_organica_reward_fence(raw["organica_split_reward_fence"])
		elif raw is Dictionary and raw.has("coop_receipts_v4"):
			_receive_coop_profile_rewards(raw.get("coop_receipts_v4", {}))
		else:
			arena.save_guest_rewards(raw)
