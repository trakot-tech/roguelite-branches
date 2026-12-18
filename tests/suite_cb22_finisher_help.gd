extends RefCounted

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const PATHS: Array[StringName] = [&"duelliste", &"pyromancien", &"moissonneuse"]


func run(t: Node) -> void:
	var before := [SabreurKit.pilot_p04, SabreurKit.pilot_b04, MageKit.pilot_p04, MageKit.pilot_b04,
		FaucheuseKit.pilot_p04, FaucheuseKit.pilot_b04]
	var before_pad := InputHints.using_pad
	var world: Node2D = t._make_world()
	InputHints.using_pad = false
	for i: int in HEROES.size():
		var h: Hero = t._spawn_hero(world, HEROES[i])
		h.progress_summary = {"path": PATHS[i]}
		_flags(false, true)
		t.check(HowToPlay.finisher_line(h).is_empty(), "CB22 aide : second pilote seul ne promet pas le coup " + str(h.data.hero_id))
		_flags(true, false)
		t.check(HowToPlay.finisher_line(h).is_empty(), "CB22 aide : premier pilote seul ne promet pas le coup " + str(h.data.hero_id))
		_flags(true, true)
		var line := HowToPlay.finisher_line(h)
		t.check(line.contains("trois appuis brefs") and line.contains(InputHints.key(&"attack"))
			and line.contains(InputHints.key(&"heavy")) and HowToPlay.text(h).contains(line)
			and not HowToPlay.text().contains("COUP FINAL"), "CB22 aide : vrai coup final, texte contextualisé et touches correctes " + str(h.data.hero_id))
		h.progress_summary = {"path": PATHS[(i + 1) % PATHS.size()]}
		t.check(HowToPlay.finisher_line(h).is_empty(), "CB22 aide : voie d'un autre héros ignorée " + str(h.data.hero_id))
		h.progress_summary = {"path": PATHS[i]}
		InputHints.using_pad = true
		line = HowToPlay.finisher_line(h)
		t.check(line.contains(InputHints.key(&"attack")) and line.contains(InputHints.key(&"heavy")),
			"CB22 aide : touches manette adaptées " + str(h.data.hero_id))
		InputHints.using_pad = false
	InputHints.using_pad = before_pad
	SabreurKit.pilot_p04 = before[0]
	SabreurKit.pilot_b04 = before[1]
	MageKit.pilot_p04 = before[2]
	MageKit.pilot_b04 = before[3]
	FaucheuseKit.pilot_p04 = before[4]
	FaucheuseKit.pilot_b04 = before[5]
	await t._cleanup(world)


func _flags(p04: bool, b04: bool) -> void:
	SabreurKit.pilot_p04 = p04
	SabreurKit.pilot_b04 = b04
	MageKit.pilot_p04 = p04
	MageKit.pilot_b04 = b04
	FaucheuseKit.pilot_p04 = p04
	FaucheuseKit.pilot_b04 = b04
