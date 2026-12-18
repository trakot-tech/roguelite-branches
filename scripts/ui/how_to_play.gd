class_name HowToPlay
extends RefCounted
## Page « Comment jouer » (J7), adaptée à l'appareil utilisé (clavier ou manette).
## Accessible depuis le menu principal et le menu de pause.


const ROUTE := "Depuis le Refuge, explorez les Puits oubliés, les Crêtes brisées et la Forêt engloutie. Battez le Geôlier, le Souverain et l’Esprit dans la même expédition pour ouvrir la Retenue et affronter le Veilleur."
const HEROES := "Commencez avec le Sabreur au katana ou le Mage à distance. La Faucheuse combat à la faux : essayez-la à l’entraînement ou débloquez-la par sa quête pour la choisir au Refuge."


static func platform_text(web: bool) -> String:
	if web:
		return "Navigateur : solo uniquement. L’essai Organica se lance depuis le menu et a sa propre sauvegarde."
	return "PC : jouez en solo ou en coop à deux. Un joueur héberge et l’autre rejoint par IP. Pour partir ensemble, soyez tous les deux debout à la même porte ou au même repère."


## Le focus reste sur les boutons fixes ; seules les lignes d'aide défilent.
static func reading_pane(height: float) -> ScrollContainer:
	var pane := ScrollContainer.new()
	pane.name = &"HowToReadingPane"
	pane.custom_minimum_size.y = height
	pane.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.follow_focus = false
	return pane


static func scroll_input(pane: ScrollContainer, event: InputEvent) -> bool:
	var direction := 0
	if event.is_action_pressed(&"ui_up", true):
		direction = -1
	elif event.is_action_pressed(&"ui_down", true):
		direction = 1
	if direction == 0:
		return false
	pane.scroll_vertical += direction * 32
	return true


static func text(hero: Hero = null, web: bool = OS.has_feature("web")) -> String:
	var lines: Array[String] = []
	lines.append(ROUTE)
	lines.append(HEROES)
	lines.append(platform_text(web))
	lines.append("")
	if InputHints.using_pad:
		lines.append("MANETTE : stick ou croix pour bouger · %s saut (bas + %s : descendre d'une plateforme) · %s attaque (maintenir avec le Mage : tir continu) · %s attaque de zone (recharge) · %s esquive · %s maintenir : %s · %s : pause (au Refuge, « Changer de héros »)." % [
			InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"attack"), InputRemap.pad_text(&"zone"),
			InputRemap.pad_text(&"dodge"), InputRemap.pad_text(&"interact"),
			"prendre, boire" if web else "prendre, boire, relever", InputRemap.pad_name(JOY_BUTTON_START)])
	elif InputRemap.is_custom():
		lines.append("CLAVIER (commandes personnalisées) : " + Hud.help_text().replace("\n", " · "))
	else:
		lines.append("CLAVIER : flèches ou ZQSD pour bouger · Espace saut (bas + Espace : descendre) · J ou X attaque (maintenir avec le Mage : tir continu) · K ou C attaque de zone (recharge) · L, V ou Maj esquive · E maintenir : %s · Échap : pause · Tab : changer de héros au refuge · F1 : aide · F11 : plein écran." % ("prendre, boire" if web else "prendre, boire, relever"))
	lines.append("")
	lines.append("COMBAT : quand un ennemi annonce un coup, esquivez ou sortez de sa zone d’attaque. Un bouclier signale une garde : contournez l’ennemi ou brisez sa garde.")
	lines.append("SABREUR : %s attaque lourde (maintenir : coup chargé ; en l'air : plongeon ; brise les gardes) · %s défense juste avant un coup de face : rien n'est perdu, et au tout début de la défense une riposte s'ouvre (attaquez aussitôt) · %s technique rapide (percée) · %s ultime." % [
		InputHints.key(&"heavy"), InputHints.key(&"guard"), InputHints.key(&"tech"), InputHints.key(&"ultimate")])
	lines.append("MAGE : visée au stick droit, sinon visée automatique de l'ennemi le plus proche devant lui · %s tir lourd (maintenir : tir chargé ; en l'air : explosion plongeante ; brise les gardes) · %s bouclier de tous les côtés, arrête un coup (au tout début : renvoie les tirs et le prochain tir est chargé) · esquive = téléportation courte · %s éclats · %s pluie d'étoiles." % [
		InputHints.key(&"heavy"), InputHints.key(&"guard"), InputHints.key(&"tech"), InputHints.key(&"ultimate")])
	lines.append("FAUCHEUSE : la pointe de la faux frappe plus fort. Essayez sa garde et ses attaques spéciales à l’entraînement.")
	lines.append("BESTIAIRE : certaines créatures empoisonnent, brûlent ou ralentissent (points colorés au-dessus du héros). Scarabées et chevaliers se protègent de face : contournez-les ou brisez leur garde avec l’attaque lourde.")
	lines.append("PROGRESSION : chaque victoire donne XP, or et parfois essence. Au refuge, menu Pause → Progression : talents (un point par niveau), voie (débloquée par un défi, une par expédition), arme (essence). Après chaque secteur de route, choisissez une amélioration parmi trois (perdue au retour). Si l'équipe tombe, la moitié de l'or de l'expédition est perdue.")
	lines.append("CAMPS : quand deux communautés s’affrontent au carrefour, votre premier coup volontaire décide du camp soutenu. Ne frapper personne est aussi un choix.")
	lines.append("SOIN : une source par route (vasque verte), une seule fois par héros : %s pour boire (25 %% des PV)." % (InputHints.key(&"interact") + " maintenu"))
	lines.append("RÉCOMPENSES : reliques et techniques d'expédition sur les piédestaux et dans les trouvailles ; elles sont perdues au retour au refuge.")
	if not web:
		lines.append("COOP : un héros à terre peut être relevé par son partenaire (%s maintenu à côté de lui)." % InputHints.key(&"interact"))
	var finisher := finisher_line(hero)
	if not finisher.is_empty():
		lines.append(finisher)
	return "\n".join(lines)


## Ne pas promettre ce coup hors essai ni avant l'activation d'une voie.
static func finisher_line(hero: Hero) -> String:
	if hero == null or hero.data == null or not is_instance_valid(hero.kit):
		return ""
	var enabled := false
	var path := &""
	if hero.kit is SabreurKit:
		enabled = SabreurKit.pilot_p04 and SabreurKit.pilot_b04
	elif hero.kit is FaucheuseKit:
		enabled = FaucheuseKit.pilot_p04 and FaucheuseKit.pilot_b04
	elif hero.kit is MageKit:
		enabled = MageKit.pilot_p04 and MageKit.pilot_b04
		path = (hero.kit as MageKit).active_path(hero)
	if not hero.kit is MageKit:
		path = ProgressDefs.active_path_of(hero)
	if not enabled or path == &"":
		return ""
	return "COUP FINAL : au sol, enchaîne trois appuis brefs sur %s, puis un appui bref sur %s. Il part aussi vite qu’une lourde normale et fait les mêmes dégâts ; sa pose, son son et son effet le distinguent." % [
		InputHints.key(&"attack"), InputHints.key(&"heavy")]
