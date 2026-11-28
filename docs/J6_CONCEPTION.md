# J6 — Conception : surnaturel, sauvegarde et reprise, première boucle complète

Date : 2026-11-21 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J6_2026-11-21/`.

## 0. Périmètre vérifié avant de commencer
- Plan initial (`00_AUDIT_ET_PLAN_JALON0.md`) : **J6** = sauvegarde au refuge, point de reprise par secteur, reprise de l'hôte (T-17, T-18, R-12, R-18, R-19, G5) ; **J7** = introduction surnaturelle garantie, cycles bornés (T-01, T-08, T-10, T-19, R-14…R-17, G3).
- Demande du joueur pour J6 : surnaturel (priorité 1) + sauvegarde/reprise (priorité 2) + boucle complète (priorité 3). **J6 et J7 du plan sont donc fusionnés à sa demande** (journal). Rien d'autre n'est entamé (pas de palier 2, pas de nouveau héros, pas de sprites définitifs).
- Exigences relues dans le cahier : 01 §6 (cycles imprévisibles, aucun phénomène en 1re expédition, présence croissante non calculable), §8 (sauvegarde entre expéditions, reprise exceptionnelle au début du dernier secteur [T]), critère de livraison (7) ; 03 §A (compteurs jamais fusionnés), §D (intro unique, inratable, avant toute bifurcation ; à tester : défaite avant boss, retour par panne…), §F (profil / monde / run), §G (invariants) ; 09 §4 et §7 ; 11 (R-12…R-19) ; 07 P0/P1.

## 1. Le phénomène « affleurement » (nom de travail [P])
**Loi unique, effets lisibles, origine tue.** Dans une zone d'un secteur, une *empreinte* du lieu — des contours qui n'appartiennent pas au présent — affleure par intermittence :
- ses structures deviennent des **appuis tangibles** (plateformes traversables par-dessous) ;
- certaines **plateformes du présent**, dans la zone, perdent leur consistance (on passe au travers) ;
- entre deux affleurements, l'empreinte reste visible en pointillés pâles, intangible.

Télégraphes : 1,0 s de montée (contours qui se densifient, plateformes du présent qui vacillent), 2,0 s de fin (clignotement qui s'accélère ; porté de 1,4 à 2,0 s après la revue : marge ≥ 40 px pour quitter la passerelle même gêné par un lanceur). Durées irrégulières tirées par l'hôte (affleurement 4,5–6,5 s, latence 3,5–5,5 s) [T]. Les ennemis et les héros subissent les mêmes propriétés (propriété du terrain, pas une règle réservée aux joueurs).

**Effet de jeu réel.** Exploration : une *trace* (récompense individuelle, règles de butin J5-b) n'est atteignable qu'en grimpant sur l'empreinte pendant un affleurement. Terrain : en route A, le palier haut du présent s'efface et l'empreinte offre d'autres appuis vers la sortie ; en route B, le chemin haut se rompt au milieu mais une passerelle de l'empreinte enjambe les ronces au ras du sol — l'itinéraire sûr change de nature pendant l'affleurement.

**Réutilisable.** `Imprint` (nœud générique) + `PhenomenaDefs` (dispositions par secteur : zone, structures, plateformes effacées, trace). Ajouter un secteur = ajouter une disposition, validée automatiquement.

**Garanties (validateur `RunGraph.validate_phenomenon`, testé) :** dans chaque état, toute sortie obligatoire reste atteignable sans ronces ; un changement d'état sous les pieds ne fait jamais retomber dans un danger ni dans une poche (une passerelle au-dessus de ronces n'est admise que si l'on peut en sortir à pied pendant le télégraphe) ; la trace n'est accessible que pendant un affleurement (sinon l'empreinte ne servirait à rien).

**Mystère.** Le seul texte est sensoriel et mécanique (« Des contours pâles se densifient… certains appuis changent de consistance. ») ; aucune provenance, ni « passé », ni « futur », ni lien avec les communautés, le refuge ou d'autres phénomènes (premier texte jugé trop explicite par la revue, remplacé). Un indice *passif* existe dès la 1re expédition dans la réserve d'eau (la surface semble se figer un instant en une ligne ambrée), sans aucun effet (Q168C) et avec une signature visuelle PROPRE, sans rapport avec l'affleurement (aucun lien suggéré entre mystères, Q162E).

**Nature du phénomène : [O].** Les mots « empreinte du lieu » sont une hypothèse de travail INTERNE [P], non canonique, utile pour concevoir des dispositions ; elle ne fixe ni son origine ni ses liens avec d'autres mystères.

## 2. Calendrier du surnaturel
| Situation | Résultat |
|---|---|
| 1re expédition, et toute expédition avant la 1re victoire de palier | aucun phénomène (plan vide) |
| Expédition suivant la 1re victoire | **introduction** posée sur le 1er secteur de la route A **et** de la route B (avant toute bifurcation) ; l'équipe n'en voit qu'une |
| Introduction « vue » | seulement quand l'affleurement se produit devant l'équipe (il attend qu'elle entre dans la zone) ; panne, échec ou abandon avant → toujours programmée |
| Ensuite | cycles ordinaires : graine du monde + n° d'expédition, tirés avant le choix de route ; 30 % → 75 % max par secteur éligible (routes A/B en V1) selon paliers et ancienneté ; deux dispositions par secteur |

Non provocable : le tirage dépend de la graine du monde et du numéro d'expédition, jamais de la route, du camp ni des combats ; relancer le jeu au refuge redonne la même expédition (sauvegarde écrite avant la préparation déterministe). Nuance (revue) : la PRÉSENCE moyenne croît avec le nombre d'expéditions, échecs compris — enchaîner les départs la fait monter lentement (bornée à 75 %). Piste [O] : l'indexer sur des états du monde plutôt que sur le compteur.

## 3. Sauvegarde et reprise
| Fichier | Quand | Contenu |
|---|---|---|
| `monde.sav` (normal) | à chaque arrivée au refuge, avant la préparation de l'expédition suivante | monde : communautés, rapports, historique, chefs vaincus, techniques débloquées, jalons, surnaturel, issues des expéditions |
| `reprise.sav` (technique) | à chaque entrée validée d'un secteur d'expédition (hôte) ; effacé au refuge | monde, épisode du conflit, route et chemin, n° de version du secteur, état de chaque joueur (héros, PV, recharges, reliques, technique), jeton de l'invité |

Format texte Godot (`var_to_str`, types conservés, aucun objet accepté) dans une enveloppe versionnée avec somme de contrôle ; écriture via fichier temporaire puis remplacement, version précédente en `.bak` relue si besoin ; données invalides bornées ou ignorées.

**Reprise** : relance au début du dernier secteur, tout à l'état de cette entrée (aucun objet « du futur », mêmes tirages de butin car même version de secteur). **Invité** : sa place lui est réservée (mécanisme de reconnexion J2) ; à son retour avec son jeton, il retrouve son héros, ses PV et ses reliques ; un autre joueur est refusé pendant la réserve. **Abandon** (ou lancer sans reprendre) : l'expédition compte comme un **échec**, avec ses conséquences (épisode résolu hors présence) — jamais un moyen d'effacer une expédition.

**Échec non effaçable (revue)** : dès que toute l'équipe est à terre, le point de reprise est marqué « échec » ; une panne ou une fermeture pendant le délai ne permet plus de reprendre : l'expédition compte comme un échec. Les raccourcis de test 1/2/3 sont inactifs en expédition. Un point de reprise **périmé** (expédition déjà conclue au refuge) est ignoré ; un point de reprise **illisible** compte l'expédition comme abandonnée, sans plantage. La découverte de l'introduction est reportée dans le point de reprise (constat, pas un objet) : elle n'est jamais rejouée après une panne.

**Point à arbitrer [O→P]** : une fermeture normale du jeu, équipe DEBOUT, en pleine expédition laisse le point de reprise (comme une panne). Proposition : la traiter comme une panne — on revient à l'entrée du secteur avec les mêmes tirages (même butin, même chef), ce qui permet seulement de rejouer le secteur en cours, sans gain matériel. Alternative stricte : la compter comme un abandon. À trancher par le joueur.

## 4. Issues distinctes
« Palier franchi » à la victoire contre le chef ; « fin du contenu disponible » au retour provisoire (compteur `content_end_returns`) ; échec ; abandon ; `expeditions_completed` jamais incrémenté en V1. Le bilan au refuge l'écrit en clair.
