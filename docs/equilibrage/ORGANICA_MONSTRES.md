# Équilibrage des monstres d'Organica (bilan du 07/12)

Écrit par Claude avec la commande `/jeu-equilibrage` de l'atelier. Tous les chiffres sont [D] délégués et [T] à tester en jeu.
Calcul : PV de base × bonus de stade (Originel ×1, Muté ×1,25, Abomination ×1,5) × facteur d'hostilité
(Dormance ×1, Irritation ×1,10, Agression ×1,25, Agonie ×1,45). Dégâts : × 1, 1,05, 1,15 ou 1,30 selon l'hostilité.
Chaque monstre est montré au stade le plus haut que permet chaque niveau d'hostilité.

| Espèce | PV Originel (Dormance) | PV Muté (Irritation) | PV Abomination (Agression) | Coup le plus fort (Dormance → Agression) | Coups pour mettre un héros à terre (100 PV) |
|---|---|---|---|---|---|
| Parasite rampant | 30 | 41 | 56 | 6 → 7 | 17 → 15 |
| Œil sentinelle | 34 | 47 | 64 | 10 → 12 | 10 → 9 |
| Gardien de chair | 70 | 96 | 131 | 14 → 16 | 8 → 7 |
| Sangsue abyssale | 40 | 55 | 75 | 7 → 8 | 15 → 13 |
| Anticorps | 32 | 44 | 60 | 7 → 8 | 15 → 13 |
| Gueule murale | 44 | 61 | 83 | 10 → 12 | 10 → 9 |
| Assimilé | 48 | 66 | 90 | 9 → 10 | 12 → 10 |
| Génitrice | 64 | 88 | 120 | 10 → 12 | 10 → 9 |
| Tisseur nerveux | 30 | 41 | 56 | 5 → 6 | 20 → 17 |
| Dévoreur cellulaire | 56 | 77 | 105 | 9 → 10 | 12 → 10 |

## Ce que montre le tableau
- **Le Gardien de chair est le plus solide.** Muté, son armure divise les dégâts par 2 hors de ses temps de reprise :
  ses 96 PV valent environ 190 PV si on frappe au mauvais moment. C'est voulu (contre-jeu : frapper après son coup),
  mais c'est le premier chiffre à surveiller en jeu.
- **Les monstres faibles restent faibles.** Le Tisseur et le Parasite ont 30 PV au départ et frappent peu :
  ils comptent surtout par leurs effets (liens, division).
- **Le pire cas tient dans la borne.** En Agonie, le coup du Gardien passe à 18 ; relié à un Tisseur (+20 %), il fait 21.
  Un héros de 100 PV tombe alors en 5 coups, ce qui est exactement la limite fixée (« au moins 5 coups »).
  Proposition [P] : si les essais montrent que c'est trop dur, baisser le bonus du Tisseur à +15 %.
- **Les cumuls à surveiller.** Une Génitrice en Abomination pond 3 rampants Mutés ; avec une Gueule en Abomination
  dans la même salle, le joueur peut recevoir beaucoup d'attaques annoncées en même temps.

## Bornes
Les bornes de `docs/equilibrage/bornes.json` couvrent les PV de base (10 à 120), les dégâts (3 à 20) et le temps
d'annonce des attaques (0,3 à 1,5 s). Toutes les valeurs actuelles sont dedans. Le vérificateur les contrôle à chaque modification.

## Non vérifié
- **Le temps pour tuer chaque monstre n'est pas calculé.** Il dépend des dégâts réels des héros (combos, reliques,
  ultimes), qui ne sont pas réunis dans un seul chiffre. Il faudra le mesurer avec le banc d'équilibrage des robots
  (`tests/equilibre_report.gd`) quand les salles d'Organica seront jouables (récit H-9).
- Aucun humain n'a encore combattu ces monstres. Le ressenti (trop dur, trop mou) reste entièrement à tester.
