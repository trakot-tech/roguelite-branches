# Équilibrage du bot du Mage contre les Crêtes

## Constats et gravité

- **Élevée pour la preuve de parité.** Sur 20 graines en chambre creusée, le cas Crêtes avec reliques dépasse les deux seuils (18,8 s contre 31,1 s, soit ×1,65, et 16 PV perdus contre 49, soit environ ×3,1). Les trois autres cas sont dans les tolérances. Voir `docs/PREUVES_AUTO_RAPPORT.md:6`.
- **Asymétrie du kit.** Le banc donne Écho de frappe, Braise captive et Fer lesté aux deux héros, puis Lame rémanente au Sabreur et Grimoire des réactions au Mage (`tests/equilibre_report.gd:24`). Les Crêtes refusent la brûlure (`scripts/enemies/boss_cretes.gd:57`, `scripts/enemies/enemy.gd:147`) et Fer lesté exclut les chefs. Lame rémanente reste déclenchable sur un finisseur, et Écho demande quatre touches ordinaires ou six pour un trait du Mage (`scripts/progression/relic_effects.gd:64`). Le Grimoire peut encore consommer la marque posée par une zone du Mage solo, avec un trait (`scripts/progression/synergies.gd:46`, `scripts/progression/relic_effects.gd:49`). Le chef pondère aussi davantage la lance entre 60 et 120 px (`scripts/enemies/boss_cretes.gd:97`). La contribution respective de ces mécanismes aux écarts reste à mesurer.
- **Défaut du bot confirmé par lecture.** Son test de zone se faisait sur la distance horizontale dans la branche de tir. Il pouvait ignorer une occasion en repli ou gâcher la recharge dos au chef, notamment après une esquive. Le héros traite la zone avant le tir qui permet de le retourner (`scripts/heroes/hero.gd:379`, `scripts/heroes/hero.gd:549`).

## Réglage [D] délégué

Le bot du Mage solo avec Grimoire et zone de base vérifie l’orientation et l’intersection avec le corps du chef des Crêtes avant de lancer sa zone (`scripts/ai/hero_bot.gd:825`). Il écarte les phases actives, pendant lesquelles le bond et la charge déplacent le chef, et conserve la priorité existante de la défense. Une fois orienté, il maintient le tir pour exploiter la marque. La trajectoire reste une estimation à vitesse constante jusqu’à l’explosion.

Le centre reprend le sort existant (60 px devant, 14 px au-dessus des pieds, plus 16 px avec la Lentille du Puits). Le rayon de 36 px et le délai de 0,18 s viennent aussi du kit (`scripts/heroes/kits/mage_kit.gd:13`, `scripts/heroes/kits/mage_kit.gd:55`). L’intention de mouvement de 0,25 reprend celle du tir normal du bot et dépasse le seuil de 0,2 qui tourne le Mage. Ces valeurs servent au pilotage. Les statistiques de jeu, les kits du banc, les tolérances, le réseau et les sauvegardes sont conservés.

## Preuve attendue

La suite hors ligne `tests/suite_equilibrage.gd` couvre le cas sans reliques, le retournement, la zone suivie du tir et l’absence de lancement sur une cible trop haute ou en attaque active. Sur la révision intégrant le diff, lancer **Équilibre (bots)** avec `graines=20` et `strict=oui`. Contrôler les quatre cas dans `equilibre-auto` et les compteurs de zones et de réactions touchées dans `equilibre.log`. Si l’écart persiste, comparer ces compteurs aux mêmes graines sur la révision de référence avant de régler une relique.

`git diff --check` a été exécuté. La suite Godot, la fréquence réelle des réactions et le résultat strict restent à vérifier sur GitHub Actions.
