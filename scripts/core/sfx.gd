class_name Sfx
extends Node
## Effets sonores PROVISOIRES (J7), entièrement synthétisés par le jeu au démarrage (aucun fichier
## audio, aucun asset tiers) : ondes simples, bruit, enveloppes courtes. Ils soulignent les actions
## sans masquer les avertissements visuels (avertissement discret, court, plus doux que les impacts).
## Un nœud par scène (menu, arène) — pas un autoload. Volume et coupure : GameSettings (bus principal).

const RATE: int = 22050
const VOICES: int = 10
## Intervalle minimal entre deux lectures du même son (évite la saturation en mêlée).
const MIN_GAP: float = 0.05

## Description des sons : [forme, fréquence départ, fréquence fin, durée s, volume, bruit 0..1]
const SPECS: Dictionary = {
	&"swing": ["noise_sweep", 900.0, 300.0, 0.09, 0.35, 0.8],
	&"parry": ["square", 880.0, 1320.0, 0.09, 0.3, 0.1],
	&"charged": ["sine", 440.0, 990.0, 0.08, 0.2, 0.0],
	&"hit": ["square", 220.0, 90.0, 0.08, 0.5, 0.35],
	&"hurt": ["square", 160.0, 70.0, 0.18, 0.4, 0.25],
	&"dodge": ["noise_sweep", 400.0, 1400.0, 0.12, 0.3, 0.9],
	&"warn": ["sine", 660.0, 880.0, 0.07, 0.18, 0.0],
	&"alert": ["sine", 520.0, 780.0, 0.10, 0.2, 0.0],
	&"reward": ["arp", 523.0, 1046.0, 0.32, 0.4, 0.0],
	&"pickup": ["arp", 660.0, 990.0, 0.18, 0.35, 0.0],
	&"heal": ["arp", 392.0, 784.0, 0.45, 0.35, 0.0],
	&"ui_move": ["sine", 700.0, 700.0, 0.03, 0.15, 0.0],
	&"ui_ok": ["sine", 520.0, 1040.0, 0.08, 0.25, 0.0],
	&"imprint": ["shimmer", 300.0, 600.0, 0.9, 0.22, 0.1],
	&"victory": ["arp", 392.0, 1568.0, 0.8, 0.4, 0.0],
	&"defeat": ["sine", 330.0, 110.0, 0.7, 0.35, 0.0],
	&"break": ["noise_sweep", 600.0, 120.0, 0.2, 0.45, 1.0],
	# V2.8 — cris du bestiaire (à la préparation d'une attaque) et mort d'une créature.
	&"growl": ["square", 140.0, 90.0, 0.22, 0.25, 0.5],
	&"squeak": ["square", 1200.0, 1600.0, 0.08, 0.18, 0.2],
	&"grunt": ["square", 110.0, 70.0, 0.2, 0.3, 0.6],
	&"screech": ["noise_sweep", 2400.0, 1600.0, 0.15, 0.2, 0.6],
	&"hiss": ["noise_sweep", 3000.0, 2500.0, 0.2, 0.18, 1.0],
	&"clack": ["square", 600.0, 400.0, 0.05, 0.25, 0.7],
	&"bellow": ["sine", 180.0, 120.0, 0.4, 0.3, 0.2],
	&"squelch": ["noise_sweep", 300.0, 150.0, 0.15, 0.25, 0.8],
	&"clang": ["square", 900.0, 700.0, 0.12, 0.25, 0.3],
	&"wail": ["shimmer", 500.0, 300.0, 0.5, 0.2, 0.1],
	&"howl": ["sine", 300.0, 600.0, 0.8, 0.3, 0.1],
	&"beast_die": ["noise_sweep", 500.0, 80.0, 0.3, 0.3, 0.6],
	# Finitions du 18/12 : impact lourd des finisseurs (≥ 24), mort d'un ennemi, changement de phase d'un chef.
	&"hit_heavy": ["square", 170.0, 50.0, 0.15, 0.55, 0.55],
	&"kill": ["noise_sweep", 900.0, 90.0, 0.24, 0.4, 0.75],
	&"phase": ["shimmer", 220.0, 660.0, 0.55, 0.35, 0.2],
}

const PUITS_CHAINS: Array = ["chains", 1460.0, 900.0, 0.56, 0.24, 0.22]

static var _instance: Sfx
## Compteur de lectures (tests : les sons sont réellement déclenchés, même sans carte son).
static var played: Dictionary = {}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last: Dictionary = {}
var _next: int = 0


func _ready() -> void:
	_instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for id: StringName in SPECS:
		_streams[id] = _synth(SPECS[id])


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


## Joue un son (sans effet si aucun nœud Sfx n'est présent, ex. tests sans scène).
static func play(id: StringName, pitch: float = 1.0) -> void:
	played[id] = int(played.get(id, 0)) + 1
	if _instance == null or not is_instance_valid(_instance):
		return
	_instance._play(id, pitch)


func _play(id: StringName, pitch: float) -> void:
	if id == &"puits_chains" and not _streams.has(id):
		_streams[id] = _synth(PUITS_CHAINS)
	if id == &"expedition_rope_grip" and not _streams.has(id):
		_streams[id] = _synth(["noise_sweep", 750.0, 115.0, 0.075, 0.13, 1.0])
	if id == &"expedition_rope_land" and not _streams.has(id):
		_streams[id] = _synth(["noise_sweep", 420.0, 95.0, 0.09, 0.19, 1.0])
	if not _streams.has(id):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	var gap: float = 0.08 if (id == &"hit" or id == &"swing") else MIN_GAP  # mêlée : pas de mitraille
	if now - float(_last.get(id, -1.0)) < gap:
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[id]
	p.pitch_scale = pitch
	p.play()


func _synth(spec: Array) -> AudioStreamWAV:
	var shape: String = spec[0]
	var f0: float = spec[1]
	var f1: float = spec[2]
	var dur: float = spec[3]
	var vol: float = spec[4]
	var noise: float = spec[5]
	var n: int = int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spec)
	var phase: float = 0.0
	var lp: float = 0.0
	for i: int in n:
		var t: float = float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		if shape == "arp":
			# Arpège montant en trois notes (récompense, soin) : f0, f0*1.25, f1.
			f = f0 if t < 0.33 else (f0 * 1.25 if t < 0.66 else f1)
		phase += TAU * f / RATE
		var s: float
		match shape:
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"noise_sweep":
				var w: float = rng.randf_range(-1.0, 1.0)
				var a: float = clampf(f / 2000.0, 0.05, 0.9)
				lp = lerpf(lp, w, a)
				s = lp
			"chains":
				var ring: float = pow(1.0 - fposmod(t * 3.0, 1.0), 6.0)
				s = (sin(phase) * 0.55 + sin(phase * 1.47) * 0.45) * ring
			"shimmer":
				s = sin(phase) * 0.6 + sin(phase * 2.01) * 0.3 * sin(t * 18.0)
			_:
				s = sin(phase)
		if noise > 0.0 and shape != "noise_sweep":
			s = lerpf(s, rng.randf_range(-1.0, 1.0), noise * 0.5)
		# Enveloppe : attaque très courte, décroissance.
		var env: float = minf(t * 40.0, 1.0) * pow(1.0 - t, 1.6)
		var v: int = int(clampf(s * env * vol, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
