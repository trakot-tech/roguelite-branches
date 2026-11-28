# 13 — Glossaire, états et frontières entre systèmes

La liste ci-dessous définit **des concepts**, pas des noms obligatoires de classes.

| Terme | Définition / invariant |
|---|---|
| **Refuge** | Hub persistant, normalement sûr, origine de chaque run et **premier embranchement**. |
| **Run / expédition** | Tentative commencée au départ du refuge ; peut finir par défaite, extraction exceptionnelle, fin de contenu V1, ou victoire contre le vrai boss final du jeu étendu. |
| **Région** | Territoire reconnaissable composé de secteurs et de plusieurs itinéraires ; la première est imposée au début. |
| **Route / embranchement** | Connexion choisie par déplacement et transition, avec conséquences de parcours ; ne confère pas automatiquement un bon build. |
| **Secteur** | Portion chargée/simulée avec entrées/sorties, ennemis, événements et état de sauvegarde technique. |
| **Palier** | Étape majeure de la run, conclue par un boss intermédiaire. Plusieurs paliers précèdent le vrai boss final. |
| **Boss du palier 1** | Chef du camp opposé aux héros ; un des deux chefs possibles ; repaire fixe, occupant variable. |
| **Boss final** | Adversaire ultime du jeu étendu, non développé en première version ; seul à valider une expédition réussie. |
| **Fin de contenu V1** | Retour spécial après boss du palier 1, **non** une victoire complète. |
| **Camp soutenu** | Règle de gameplay collective issue du premier acte hostile volontaire ou de l'inaction face au raid. |
| **Issue de bataille** | Résultat indépendant du camp soutenu ; une fuite peut laisser gagner l'autre camp. |
| **Relations et mémoire** | Conséquences persistantes selon actions observables ; pas de changement automatique d'affiliation par télépathie. |
| **Progression héros** | Contenus/capacités déblocables personnels ; techniques à retrouver durant la run ; maîtrise d'usage temporaire. |
| **Progression monde** | Relations, états de factions, accès, découvertes, indicateurs de manifestation ; partagée entre les joueurs d'un monde. |
| **Build temporaire** | Reliques, techniques trouvées, améliorations d'usage, états provisoires ; perdu ou réinitialisé selon fin de run. |
| **Intro surnaturelle** | Événement unique garanti à la première expédition suivant la première victoire de palier, sur toute route ; distinct d'un cycle. |
| **Cycle régional** | Événement ultérieur imprévisible et non manipulable volontairement, avec effets à exploiter. |
| **Sauvegarde normale** | Au refuge / entre expéditions ; ne pas exposer un chargement volontaire de secteur. |
| **Secours technique** | Snapshot cohérent au début du dernier secteur traversé, pour perte de l'hôte. |

## Contre-exemples à ne jamais implémenter
- Gagner le premier boss → `expedition_completed=true` : **FAUX**.
- Choisir la route B → région 2 dès la première run : **FAUX** si région 1 initialement obligatoire.
- Refuser de combattre via bouton « ne pas intervenir » : **FAUX** ; l'inaction est vécue dans le monde.
- Joueur frappe les assaillants puis fuit → alliance forcée avec les assaillants : **FAUX** ; la bataille peut être perdue sans inverser le camp soutenu.
- Un boss de palier tombe définitivement et renaît sans raison à chaque run : **FAUX** ; utiliser une issue temporaire [P] ou reporter mort définitive à un contenu futur.
- Un cycle activable à la demande : **FAUX**.
- Deux sorties refuge décoratives qui rejoignent la même première salle sans rencontre distincte : **FAUX** par rapport à la promesse du joueur.
