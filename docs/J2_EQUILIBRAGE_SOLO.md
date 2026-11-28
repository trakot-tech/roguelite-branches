# Rapport d'équilibrage J1-b (bot, simulation)

Pilotage identique pour les deux héros (bot à réflexe humain simulé). 48 combats, graines [1, 2, 3, 4, 5, 6], délai max 240 s.

| Réflexe | Rencontre | Héros | Victoires | Temps moyen (s) | Dégâts subis moy. | Coups subis moy. | PV restants moy. |
|---|---|---|---|---|---|---|---|
| 0.25 s | grunts | Sabreur | 6/6 | 13.3 | 0.0 | 0.0 | 100 |
| 0.25 s | grunts | Mage | 6/6 | 13.4 | 0.0 | 0.0 | 100 |
| | | **rapport de temps** | | **x1.01** | | | |
| 0.25 s | boss | Sabreur | 6/6 | 30.4 | 12.0 | 1.0 | 88 |
| 0.25 s | boss | Mage | 6/6 | 33.4 | 0.0 | 0.0 | 100 |
| | | **rapport de temps** | | **x1.10** | | | |
| 0.40 s | grunts | Sabreur | 6/6 | 12.7 | 0.0 | 0.0 | 100 |
| 0.40 s | grunts | Mage | 6/6 | 13.4 | 0.0 | 0.0 | 100 |
| 0.40 s | boss | Sabreur | 6/6 | 27.3 | 5.0 | 0.5 | 95 |
| 0.40 s | boss | Mage | 6/6 | 33.9 | 0.0 | 0.0 | 100 |

Critères [P] : victoires >= 80 % au réflexe 0.25 s ; rapport de temps <= x1.5.
Résultat : CONFORME

Déterminisme (même graine, même pilotage → même résultat, rejoué dans le même processus ; la reproductibilité entre deux lancements n'est pas démontrée ici) : OUI

Limites : le bot n'est pas un humain (réflexe simulé, bruit de timing ±0,08 s, aucune erreur de manipulation). Le Mage est piloté à 70–160 px du boss : un joueur qui reste plus loin modifierait la fréquence des attaques à distance.
