# 12 — Revue croisée par disciplines de conception (méthodes de skills appliquées)

Cette revue mobilise **des checklists de compétences** (« skills ») déjà préparées, mais **n'affirme pas l'exécution de sous-agents Claude externes**. Les spécialistes ci-dessous sont des perspectives d'audit, pas des agents effectivement lancés.

| Axe / skill | Vérification faite | Verdict et résidu |
|---|---|---|
| Registre et contradictions | Boss du camp adverse remplace 174C, fin de palier distincte de fin de run, embranchement refuge n'ouvre pas régions hors scope | Cohérent, forme exacte du fork reste [P]. |
| Scénario émergent | Deux communautés autonomes, raid récurrent, inaction favorise attaquant, premier engagement équipe, boss adverse | Cohérent si le graphe n'efface pas la mémoire entre runs. |
| Worldbuilding | Réalités superposées, mémoires et mystères, manifestation seulement après victoire de palier | Cohérent si l'intro est garantie sur toutes routes et les cycles restent non pilotables. |
| Level design roguelite (NOUVEAU) | Refuge premier embranchement, routes distinctes, progression avant, boss final futur | Cohérent sous validateurs d'accessibilité et variation réelle des routes. |
| Héros/combat coop | Sabreur katana/Mage grimoire, parité de survie solo, zone cooldown, 2 joueurs host | Risque d'équilibre à tester, pas démontré. |
| Reliques et RNG | Cinq slots provisoires, récompenses aléatoires sans pity, réactions combo/élément | Boucles et performance à encadrer, pas de correction cachée. |
| Factions/boss | Repaire fixe, chef variable, deux boss réutilisés sans successeurs V1 | Proposer défaite non canonique pour éviter un paradoxe de résurrection. |
| Pixel art & UX | Routes reconnaissables, télégraphes visibles, héros de profil, UI sans faux succès final | Taille/grille/palette/animation finales ouvertes. |
| Réseau/sauvegardes | Hôte autoritaire, transitions groupe, snapshots de secteur | Risque technique élevé, tests intégration impératifs. |
| Prototype/validation | G0–G5, R-01–R-23 + tests préexistants | Critères définis ; **aucun test en moteur réellement exécuté**. |

## Risques P0 spécifiques à la nouvelle demande
1. **Branch choice = décoration** : si sorties A/B se jouent à l'identique, la promesse du refuge embranchement échoue. Chaque trajet doit modifier au moins rencontre, risque, détour ou opportunité perceptible.
2. **Branch choice = contournement** : ne pas éviter le conflit pédagogique et le boss obligatoire sur première run.
3. **Fausse victoire de run** : fin de premier palier ne doit pas activer les rewards/achievements du vrai boss final.
4. **Intro surnaturelle manquée** : après une première victoire de palier, l'introduction doit figurer sur **les deux sorties possibles** de la prochaine run, sans dépendre d'un hasard non garanti.
5. **Coop divergent** : si les joueurs franchissent deux routes différentes en même temps, l'hôte doit trancher une route commune sans briser les sauvegardes.
6. **Production excessive** : les routes ne requièrent pas deux régions entières, deux jeux de tilesets et deux boss par chemin ; des variations intelligentes d'une région suffisent.
