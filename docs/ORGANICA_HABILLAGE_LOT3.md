# Organica · lot 3 — chair moins répétitive, contraction et Agonie

Base f393b8ccd90c04154f0d69908eb2f219da3cb79e. Couche visuelle du grand bloc uniquement pour l'onde ; aucune règle, donnée de run, sauvegarde, collision, plateforme ou message réseau modifié.

## Corrections

- Sol et masse coupent les bandes répétitives avec des largeurs et des strates irrégulières. Quatre paires peintes existantes, trois matières de fond et traitements distincts des bords, coins gauche/droite et piliers étroits. Espacement calculé en coordonnées monde, sans RNG, horloge ou position de caméra ; les deux moitiés d'une paire continue se raccordent. Les variantes utilisent l'atlas d'origine, via des alternatives TileMap en cache, sans nouvelle texture ni mise à jour par image. L'atlas historique reste le repli.
- L'onde de contraction est déclenchée uniquement quand la variante réelle remplace le terrain d'une salle résidente, après les contrôles d'origine. Une onde mate suit les cellules dont le solide a changé, derrière les personnages, en 0,72 s avec enveloppe progressive. Un seul nœud par salle changée, au plus 54 petites marques, redessin à 30 Hz maximum. Pas d'animation au montage/retour tardif, à une annonce, à un changement de valve seul ou quand les effets sont désactivés.
- En Agonie, les artères changent d'épaisseur en deux poussées déphasées, la première plus large, puis repos. Pas de flash, d'audio requis ni de jauge. Les artères restent plus larges et la voûte garde ses os même avec effets coupés. Effets réduits : amplitude réduite.

## Vérifié

Godot 4.7.2 Linux ; suite inscrite au registre. 11 contrôles ciblés : vrais TileMap et contours, silhouettes raccordées, montages hôte/réplique identiques avant/après, aucune onde anticipée, expiration, reprise tardive, FX à zéro et profil de l'Agonie. Le contrôle arithmétique sur 1 664 paires exposées trouve 394 répétitions de banque à 64 cellules (23,7 % ; ce n'est pas une mesure de répétition visible). Anciens contrôles terrain CB39/CB43 et ambiance inchangés. Provenance vérifiée sur l'inventaire suivi ; aucun nouvel asset.

## Non vérifié

Contraste réel du rendu et bénéfice visuel sur les photos 01 et 06, amplitude du mouvement dans chaque thème de caméra, performance Web/Wasm et décalage d'animation entre deux machines réelles. Comparer les scènes de la graine 51803 à 640×360 en modes normal et réduit. Pilote boyaux : `res://tests/organica_bowel_pilot.tscn -- --organica-bloc --hero=sabreur --clean-pilot-framing` pour voir une vraie contraction avant l'escarmouche. Examiner aussi une vraie salle en Agonie, son coupé, puis effets réduits. Ces essais ne sont pas la preuve d'une publication.
