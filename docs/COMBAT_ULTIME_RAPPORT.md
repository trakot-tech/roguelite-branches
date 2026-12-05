# Combat V4 · Lot 10 · Activation de l’ultime

L’appui existant lance l’ultime équipé si la jauge atteint 100 et que la recharge est prête. Le kit confirme le lancement avant la dépense et le crédit unique de défi. La recharge conserve sa base de 20 s et les modificateurs existants. La jauge se remplit aussi pendant la recharge. Le signal « prêt » demande les deux conditions.

Les identifiants par défaut sont `tempete_de_lames`, `pluie_d_etoiles` et `legion_spectrale`. Le kit valide l’identifiant fourni par les données du héros ou par une affectation en jeu. Une valeur vide, inconnue ou d’un autre héros équipe l’ultime historique.

L’hôte reçoit l’appui de l’invité par le circuit existant et tranche selon sa jauge. Un champ facultatif indique seulement si la jauge est pleine dans l’instantané de mouvement du héros prédit. Le rejeu rétablit ce seuil et simule le verrou et la recharge sans effet de combat ni crédit. La valeur détaillée et l’identifiant équipé ne sont pas transmis dans ce lot.

Une Tempête annulée avant sa première lame ne touche pas. Les étoiles programmées dès le lancement et la Légion déjà invoquée suivent le cycle de vie de leurs kits. L’annulation d’une action ne rembourse ni la jauge ni la recharge.

## Estimation de la cadence

Le code donne les valeurs suivantes à équipement de départ, sur une cible à 60 PV comme le fantassin.

| Héros | Attaque primaire | Pour retirer 60 PV | Cadence continue issue des verrous |
|---|---|---|---|
| Sabreur | Combo de 8 + 9 + 16 = 33 | Deux combos | 2 × (0,20 + 0,20 + 0,30) = 1,40 s |
| Mage | Trait à 6, recharge de 0,20 s | Dix traits | 10 × 0,20 = 2,00 s, hors trajet du tir |
| Faucheuse | Combo de 9 + 10 + 13 = 32, sans tranchant extérieur | Deux combos | 2 × (0,20 + 0,20 + 0,30) / 1,1 = 1,27 s |

Ces durées comptent le cycle complet, récupération finale comprise. L’hypothèse de combat ordinaire est de 2,4 à 3 s par fantassin en moyenne, en comptant les approches, repositionnements, frappes manquées et esquives. Cela correspond à 20–25 PV effectifs par seconde. À 0,125 point par PV réellement retiré et 2,5 points par élimination admissible, un fantassin rapporte 60 × 0,125 + 2,5 = 10 points. Dix fantassins remplissent donc la jauge en 24–30 s sous cette hypothèse. Les attaques de zone, la garde et le partage des coups fatals en duo font varier cette durée. Il s’agit d’une estimation statique à vérifier en jeu.

La suite cible les deux conditions de lancement, le refus du kit, les replis d’identifiant, le crédit de défi, l’annulation de la Tempête et la persistance des étoiles. La suite Faucheuse passe par le lancement équipé. Les suites Godot sont prévues pour GitHub Actions.
