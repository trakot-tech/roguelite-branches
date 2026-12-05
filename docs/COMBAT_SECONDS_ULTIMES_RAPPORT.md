# Combat V4 · Lots 11a à 11c · Seconds ultimes

Le même appui lance l'ultime équipé par son identifiant sur l'hôte. Il consomme la jauge pleine et démarre les 20 s de recharge de base. Les trois nouveaux coups, y compris leurs coups fatals, sont exclus du crédit de jauge. Les identifiants historiques restent les valeurs par défaut.

| Héros | Identifiant du second ultime | Zone, contrôle et récupération |
|---|---|---|
| Sabreur | `coupe_de_precision` | Un rectangle de 124 × 20 px, de 6 à 130 px en avant, centré 15 px au-dessus des pieds. La coupe franchit le seuil d'équilibre de 20 du fantassin et l'étourdit 0,45 s hors phase d'attaque active, selon ses règles habituelles. Verrou du héros de 0,35 s. |
| Mage | `rayon_bref_oriente` | Un seul impact sur chaque cible dans une bande orientée de 16 px de large et jusqu'à 132 px. La visée hybride existante fournit la direction. Le décor et les plateformes arrêtent la bande sur toute sa largeur. Verrou de 0,35 s et effet de 0,20 s. |
| Faucheuse | `balayage_de_faux` | Un seul impact par cible dans un rayon de 72 px, centré 14 px au-dessus des pieds, avec un verrou de 0,40 s. Le coup utilise les multiplicateurs de Murmure, du Pacte et de la jauge d'âmes. Seule Légion lance le Dévoreur et arme ses deux doubles. L'Éveil conserve son bonus, son propre double sur les coups habituels et sa capacité de quatre places de serviteurs, contre deux hors Éveil à équipement de départ. |

## Puissance à équipement égal

Référence par cible survivante, avec équipement de départ, hors armure et dégâts secondaires.

- **Sabreur.** Tempête inflige 4 × 12 + 30 = 78 si toutes les lames touchent. La Coupe concentre 78 dans un impact frontal. Elle libère le Sabreur après 0,35 s au lieu de 0,80 + 0,25 = 1,05 s. Tempête couvre les deux côtés et accorde 0,90 s d'invulnérabilité.
- **Mage.** Les six étoiles infligent 6 × 14 = 84 sur une cible qui reste dans les six zones. Le Rayon inflige 84 immédiatement dans sa bande. La Pluie peut frapper une zone éloignée, couvre les déplacements entre impacts et accorde 0,40 s d'invulnérabilité.
- **Faucheuse.** Légion inflige 4 × 9 = 36 via les morsures à la cible la plus proche. Un combo complet sans tranchant extérieur pendant Légion ajoute 2 × (arrondi(9 × 0,40) + arrondi(10 × 0,40) + arrondi(13 × 0,40)) = 26 via les doubles de Légion, soit 62 dégâts additionnels. Le Balayage donne arrondi(8,8 × 7) = 62 immédiatement à chaque cible proche. En Éveil avec le même équipement, les morsures font 4 × 11 = 44 et les deux doubles de Légion du même combo ajoutent 2 × (4 + 5 + 7) = 32, soit 76. Le Balayage donne arrondi(8,8 × 7 × 1,30) = 80. Un combat prolongé où plusieurs combos touchent favorise Légion. Le regroupement des cibles autour de la Faucheuse favorise le Balayage.

## Coop et preuves

Le rejeu reproduit les verrous sans toucher les cibles. Le Rayon utilise les effets réseau existants du kit avec une extrémité facultative. L'invité dessine le segment reçu de l'hôte. Le changement de secteur efface rayon et explosions en attente. L'Éveil est conservé pendant les changements de secteur d'une même expédition.

Trois suites couvrent l'équipement par identifiant, la zone et le contrôle de la Coupe, le rejeu, la visée et l'arrêt du Rayon sur un mur, son état reçu par l'invité et son nettoyage, ainsi que l'indépendance du Balayage, de Légion et de l'Éveil. Elles sont inscrites au lanceur GitHub. Les chiffres ci-dessus sont calculés statiquement et les suites Godot restent à exécuter en CI.
