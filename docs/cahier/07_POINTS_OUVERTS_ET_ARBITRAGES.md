# 07 — Points ouverts et arbitrages encadrés

Un cahier des charges honnête sépare ce qui doit être codé de ce qui doit être **testé ou validé après prototypage**. Aucun point ci-dessous n'autorise Claude à inventer une validation définitive.

| Priorité | Sujet | État actuel | Arbitrage opérationnel PROPOSÉ | Dépendance |
|---|---|---|---|---|
| P0 | Refuge = embranchement | [V] principe, [O] forme exacte | [P] deux sorties physiques vers deux itinéraires de la région 1 | vertical slice de parcours |
| P0 | Structure complète de run | [V] plusieurs routes/paliers/fin | [P] graphe orienté avec détours locaux, pas grand monde intégral libre | route test |
| P0 | Convergence première rencontre | [V] conflit garanti première run | [P] rencontre sur nœud commun, deux entrées spatiales | conception du niveau |
| P0 | Sélection camp malgré premières attaques simultanées | [V] premier engagement hostile d'équipe | [P] arbitrage par ordre déterministe d'événements validés par l'hôte, journalisé | réseau/faction |
| P0 | Boss récurrents | [V] même deux chefs à ce palier, pas de successeurs V1 | [P] leur défaite = mise hors combat/retraite, pas décès canonique | animations d'issue |
| P0 | Repaire et chemin obligatoire | [V] site fixe, secret, boss opposé | [P] même nœud `boss_site`, accès garantis depuis les deux routes | générateur/graph |
| P0 | Introduction surnaturelle et embranchement refuge | [V] apparition obligatoirement croisée lors de la run suivant la première victoire de palier | [P] une même introduction logique disponible sur tous les itinéraires autorisés (ou passage obligé après choix), jamais dupliquée | run graph |
| P1 | Répartition des deux routes | [O] contenu précis | [P] une route axée combat rapproché, une route axée portée/terrain ; variété vérifiable | ennemis/tilemap |
| P1 | Combien de ramifications | [O] | [T] deux sorties principales et un détour facultatif par route au premier jalon | coût production |
| P1 | Quantité de retour en arrière | [O] | [P] navigation locale libre, progression globale vers l'avant | level design |
| P1 | Transition coop | [O] | [P] franchissement d'une sortie importante quand les deux partenaires sont prêts ou regroupés | UX/network |
| P1 | Butin reliques et techniques | [V] RNG libre sans pity, [O] tables admissibles | [P] tirage dans les objets admissibles, sans reroll de chance ; élites donnent une table propre | data/test RNG |
| P1 | Nombre slots | [T] 5 | Tester 3/4/5 selon fréquence de remplacement et potentiel de synergies | combat economy |
| P1 | Kit Mage | [V] projectile/zone à CD/esquive ; [O] paramètres | [P] attaques ordinaires sans mana, coûts temporels comme le Sabreur | duel/solo test |
| P1 | Soin et réanimation | [V] soins rares, réanimation risquée | [O] durées, invulnérabilités, limites par combat | tests difficulté |
| P1 | Save host | [V/T] secours au début dernier secteur | [P] snapshot atomique et versionné à chaque transition de secteur | graph/serialization |
| P1 | Connexion online | [O] | Audit si réseau direct LAN/Internet suffit ; en cas de NAT difficile, solution appropriée sans promesse | réseau réel |
| P1 | Résolution pixel / grille | [O] | Choisir via prototype visuel après audit matériel et contrainte d'animations, sans recycler une résolution d'autre projet | art pipeline |
| P2 | Mystères, noms, peuples | [O] | Conserver placeholders neutres, bible créative séparée | écriture/art |
| P2 | Vrais paliers suivants, boss final, successeurs | [V] vision long terme, [O] contenus | Ne pas produire dans cette livraison | roadmap |
| P2 | Run génocide, coop locale, 4 joueurs | [O] futurs | Hors périmètre première version | backlog |

## Règle des décisions bloquantes
Claude peut proposer **une solution provisoire testable et réversible** à un point ouvert en la signalant [P], documenter son coût et l'essayer dans un prototype. Il ne doit pas transformer cela en règle de lore irréversible, de monétisation, de progression ou de contrôles définitifs.

## Questions différées plutôt que posées maintenant
1. Le refuge a-t-il deux sorties toujours visibles ou un accès secondaire à découvrir ? **Proposition : deux sorties visibles dès le départ pour tester sans friction.**
2. Les branches après la bataille sont-elles globalement orientées ou avec retours fréquents ? **Proposition : majoritairement vers l'avant.**
3. L'événement d'introduction doit-il être rejouable sur une nouvelle sauvegarde ? **Proposition : oui, une fois par monde/sauvegarde.**
4. Combien de secteurs dans chaque itinéraire ? **À dimensionner à partir de la qualité de combat et des assets disponibles**, pas par un nombre arbitraire.
