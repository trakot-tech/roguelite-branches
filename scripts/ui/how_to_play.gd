class_name HowToPlay
extends RefCounted
## Page « Comment jouer » (J7), adaptée à l'appareil utilisé (clavier ou manette).
## Accessible depuis le menu principal et le menu de pause.


static func text() -> String:
	var lines: Array[String] = []
	lines.append("BUT DE LA DÉMO : quitter le refuge par l'un des deux départs, traverser la route, le carrefour où deux communautés s'affrontent, puis vaincre le chef qui vous attend au repaire. Le retour au refuge marque la fin du contenu disponible.")
	lines.append("")
	if InputHints.using_pad:
		lines.append("MANETTE : stick ou croix pour bouger · %s saut (bas + %s : descendre d'une plateforme) · %s attaque (maintenir avec le Mage : tir continu) · %s attaque de zone (recharge) · %s esquive · %s maintenir : prendre, boire, relever · %s : pause · %s : changer de héros au refuge." % [
			InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"attack"), InputRemap.pad_text(&"zone"),
			InputRemap.pad_text(&"dodge"), InputRemap.pad_text(&"interact"), InputRemap.pad_name(JOY_BUTTON_START), InputRemap.pad_text(&"swap_hero")])
	elif InputRemap.is_custom():
		lines.append("CLAVIER (commandes personnalisées) : " + Hud.help_text().replace("\n", " · "))
	else:
		lines.append("CLAVIER : flèches ou ZQSD pour bouger · Espace saut (bas + Espace : descendre) · J ou X attaque (maintenir avec le Mage : tir continu) · K ou C attaque de zone (recharge) · L, V ou Maj esquive · E maintenir : prendre, boire, relever · Échap : pause · Tab : changer de héros au refuge · F1 : aide · F11 : plein écran.")
	lines.append("")
	lines.append("COMBAT : les ennemis annoncent leurs coups (zone qui se remplit, « ! » jaune) : esquivez ou sortez de la zone. Ils attendent leur tour, s'alertent (signal bleu) et peuvent se protéger (bouclier) : contournez-les.")
	lines.append("SABREUR : %s attaque lourde (maintenir : coup chargé ; en l'air : plongeon ; brise les gardes) · %s défense juste avant un coup de face : rien n'est perdu, et au tout début de la défense une riposte s'ouvre (attaquez aussitôt) · %s technique rapide (percée) · %s ultime." % [
		InputHints.key(&"heavy"), InputHints.key(&"guard"), InputHints.key(&"tech"), InputHints.key(&"ultimate")])
	lines.append("MAGE : visée au stick droit, sinon visée automatique de l'ennemi le plus proche devant lui · %s tir lourd (maintenir : tir chargé ; en l'air : explosion plongeante ; brise les gardes) · %s bouclier de tous les côtés, arrête un coup (au tout début : renvoie les tirs et le prochain tir est chargé) · esquive = téléportation courte · %s éclats · %s pluie d'étoiles." % [
		InputHints.key(&"heavy"), InputHints.key(&"guard"), InputHints.key(&"tech"), InputHints.key(&"ultimate")])
	lines.append("BESTIAIRE : dix espèces, plus étranges en profondeur et dans les régions corrompues. Chacune annonce ses coups ; certaines empoisonnent, brûlent ou ralentissent (points colorés au-dessus du héros). Scarabée et chevalier se protègent de face : contournez-les ou brisez la garde avec l'attaque lourde. Les créatures se chassent entre elles.")
	lines.append("PROGRESSION : chaque victoire donne XP, or et parfois essence. Au refuge, menu Pause → Progression : talents (un point par niveau), voie (débloquée par un défi, une par expédition), arme (essence). Après chaque secteur de route, choisissez une amélioration parmi trois (perdue au retour). Si l'équipe tombe, la moitié de l'or de l'expédition est perdue.")
	lines.append("CAMP : au carrefour, votre PREMIER coup volontaire décide du camp que vous soutenez ; ne frapper personne compte aussi. Le chef du camp adverse vous attendra au repaire.")
	lines.append("SOIN : une source par route (vasque verte), une seule fois par héros : %s pour boire (25 %% des PV)." % (InputHints.key(&"interact") + " maintenu"))
	lines.append("RÉCOMPENSES : reliques et techniques d'expédition sur les piédestaux et dans les trouvailles ; elles sont perdues au retour au refuge.")
	lines.append("COOP : un héros à terre peut être relevé par son partenaire (%s maintenu à côté de lui)." % InputHints.key(&"interact"))
	return "\n".join(lines)
