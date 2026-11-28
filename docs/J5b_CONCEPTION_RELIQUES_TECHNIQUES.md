# J5-b — Reliques, techniques et progression temporaire (conception provisoire)

Statut : **[P]**. Contenu exact des objets, noms, chiffres : **[T]/[O]**. Références : cahier 01 §5,
03 §E, 04 §5, 07 (P1 butin, P1 nombre de slots).

## Deux systèmes distincts
| | Reliques | Techniques |
|---|---|---|
| Nature | Objets passifs/conditionnels qui **transforment** des actions existantes (cadence, touches, portée, trajectoire, élément, réactions, effets conditionnels) | **Variantes de capacité** du héros (une nouvelle façon d'utiliser sa capacité de zone) |
| Durée | Pour l'expédition seulement (perdues au retour au refuge) | Équipée pour l'expédition seulement ; le kit de départ reste le kit standard |
| Permanence | Aucune | Le **catalogue** des techniques débloquées est permanent (possibilités, pas puissance brute) |
| Emplacements | **5 [T]** par héros ; remplacer détruit l'ancienne, **confirmation explicite** | 1 technique de zone active à la fois (remplacement libre, l'ancienne retourne au catalogue) |
| Source | Récompenses de combats importants (tirage sans protection contre la malchance) | Récompenses de run tirées parmi les techniques **débloquées** |

## Butin
- **Par joueur** : chaque héros a sa propre récompense (comme les trouvailles) ; l'autre ne la voit pas
  ramassable. Victoire créditée aussi au joueur à terre (règle existante).
- **Combats importants [P]** : sortie de chaque secteur de route nettoyé (A1/B1) et défaite du chef.
  Pas après chaque ennemi (pas de farming).
- **Tirage** : RNG de l'hôte, graine d'expédition, **aucune correction de malchance** ; seuls les objets
  utilisables par ce héros sont éligibles (proposition pour le point [O] d'éligibilité) ; pas de doublon
  d'une relique déjà portée.
- **Choix** : un piédestal propose UNE relique (ou une technique) ; on la prend en s'y tenant. Si les
  5 emplacements sont pleins, un panneau demande quelle relique **détruire** (puis confirmation) ou de
  laisser l'objet. Pas de stock, pas de vente.

## Garde-fous
- Aucune chaîne infinie : un effet déclenché ne peut pas en redéclencher un autre au-delà d'une
  profondeur de 1 (drapeau `derived` sur les coups secondaires) et de N déclenchements par seconde.
- Toutes les décisions (tirage, effets, dégâts) sur l'hôte ; l'invité reçoit des identifiants.
- Pas de bonus permanent de puissance : rien n'est conservé d'une expédition à l'autre, sauf le
  catalogue des techniques débloquées.

## Contenu prototype (formes temporaires)
Reliques universelles : Écho de frappe (toutes les 4 touches, petite onde différée), Fer lesté (force
d'impact +1 sur la zone et recul accru), Braise captive (les coups appliquent l'état « brûlure »),
Sang-froid (sous 30 % PV, recharge de zone accélérée), Pas de vent (l'esquive laisse une courte traînée
qui repousse les projectiles ennemis). Sabreur : **Lame rémanente** (le coup final du combo laisse une
coupe différée au même endroit). Mage : **Grimoire des réactions** (un trait sur une cible en état
élémentaire déclenche une réaction locale, une fois par état).
Techniques : Sabreur — Taillade montante (zone verticale qui projette les ennemis vers le haut) ;
Mage — Prison de givre (zone qui ralentit au lieu d'exploser). Débloquées au catalogue la première fois
qu'on vainc respectivement le chef du Puits / le chef des Crêtes [P].

## Décisions ouvertes signalées
- Éligibilité exacte des objets non utilisables : proposition « jamais tirés » ([O] au cahier).
- Fréquence des récompenses et nombre d'emplacements : 5 [T] à éprouver en jeu (3/4/5).
- Table d'éléments et réactions : seulement « brûlure » en prototype ; table complète [O].
