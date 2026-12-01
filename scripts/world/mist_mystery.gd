class_name MistMystery
extends RefCounted
## Piste « le filet d'avant » (nom de travail [P]) : indépendante de la ligne d'ambre (champ propre, aucun bit
## partagé, aucune condition croisée). Cohérente avec la bible : les Fontainiers ont taillé l'eau, les filets à
## brume nourrissent encore quelques bols ; Nève reprise les filets des Crêtes.
## - Indice 1 (Basses terres) : un piquet de pierre taillé, une rainure polie à hauteur de genou.
## - Indice 2 (Escarpement) : son jumeau, même usure, tourné vers l'autre rive.
##   Ordre libre ; chacun s'examine à l'appui court, une fois.
## - Expérience : les deux indices réunis, examiner un piquet PAR TEMPS DE BRUME. Sans brume, la rainure reste
##   sèche (aucune progression, aucune consigne). Le joueur doit faire le lien avec le temps qu'il fait.
## - Conséquence durable : un filet tendu sur le modèle des piquets apparaît au Refuge (décor), les piquets
##   portent un brin, Nève et Lisandre ont une réplique propre. Aucune puissance, aucun passage obligatoire.

const PEG_A: int = 1
const PEG_B: int = 2
const TRIAL: int = 4
const CLUES: int = PEG_A | PEG_B
## Filet du Refuge (décor de conséquence, jamais examinable).
const NET: int = 16


static func site(sector: StringName) -> int:
	match sector:
		&"a1":
			return PEG_A
		&"b1":
			return PEG_B
		SectorDefs.START:
			return NET
	return 0


static func clues_done(progress: int) -> bool:
	return (progress & CLUES) == CLUES


static func trial_done(progress: int) -> bool:
	return (progress & TRIAL) != 0


## Piste en attente de son expérience (sert à garantir une brume à intervalle borné).
static func awaiting_trial(progress: int) -> bool:
	return clues_done(progress) and not trial_done(progress)


## Le décor appelle-t-il un examen ? Indice pas encore relevé, ou indices réunis et expérience à faire.
static func examinable(progress: int, sector: StringName) -> bool:
	var s := site(sector)
	if s != PEG_A and s != PEG_B:
		return false
	if (progress & s) == 0:
		return true
	return awaiting_trial(progress)


## Résultat d'un examen autoritaire (hôte) : {"progress": nouveau champ, "key": texte à afficher, "changed": bool}.
## key : "piquet_b" / "piquet_a" (indice), "piquet_sec" (rainure sèche), "filet" (expérience réussie), "" (rien).
static func examine(progress: int, sector: StringName, misty: bool) -> Dictionary:
	var s := site(sector)
	if not examinable(progress, sector):
		return {"progress": progress, "key": "", "changed": false}
	if (progress & s) == 0:
		return {"progress": progress | s, "key": "piquet_b" if s == PEG_B else "piquet_a", "changed": true}
	if not misty:
		return {"progress": progress, "key": "piquet_sec", "changed": false}
	return {"progress": progress | TRIAL, "key": "filet", "changed": true}


## Lecture défensive (ancienne sauvegarde : champ absent -> 0 ; bits inconnus ignorés ; l'expérience n'est
## valable qu'avec ses deux indices).
static func sanitize(v: Variant) -> int:
	var p: int = maxi(int(v), 0) if (v is int or v is float) else 0
	p &= CLUES | TRIAL
	if (p & TRIAL) != 0 and not clues_done(p):
		p &= CLUES
	return p
