# Mesure solo du Geôlier

Le test réseau rapporte une victoire en 17–18 s pour deux HeroBot face au Geôlier à 1 064 PV. La mesure solo compare le Geôlier de `SectorDefs.GEOLIER_TEST` à `BossPuits` dans `chef_puits`. Le duo sert de repère historique. Le nombre de héros, le déroulé initial et le chronométrage diffèrent.

## Protocole

- 18 combats, soit deux boss × trois héros (Sabreur, Mage, Faucheuse) × trois graines (1, 2, 3). La même graine initialise le boss et le bruit de réaction du robot pour chaque paire.
- Une arène neuve à chaque essai, dans la géométrie creusée du repaire. Le héros part à plein de vie au point (440, 320), du côté du boss, après le pilier qui peut bloquer le robot. Le boss garde son point d’apparition et ses règles de combat habituels. Le profil reste en mémoire et le héros part avec son équipement de base.
- HeroBot attaque et se défend avec le délai de réaction standard de 0,25 s et son bruit de timing habituel. Les techniques et ultimes facultatifs du bot restent désactivés. La Faucheuse reprend l’approche du Sabreur avec ses propres attaques, tout en conservant la défense de HeroBot.
- La durée est comptée en pas de physique depuis le premier pas avec le robot jusqu’à la victoire de la rencontre, la mort du héros ou la limite de 150 s simulées. Les PV perdus sont l’écart entre les PV initiaux et finaux. Les coups reçus utilisent le compteur du héros, qui exclut les coups bloqués, esquivés et les dégâts périodiques. Les dégâts périodiques comptent dans la perte de PV.
- Une ligne `MESURE GEOLIER` par essai donne l’issue, les trois mesures et les PV restants du boss. Le bilan par héros et boss donne les victoires, les défaites, les délais atteints, la durée moyenne des victoires et les moyennes de PV perdus et de coups reçus sur tous les essais. Un délai atteint reste visible à part, avec les PV restants pour aider à repérer un bot bloqué.

## Lancement sur GitHub Actions

Après l’import Godot du projet, lancer sur un runner équipé de Godot 4.7, à la racine du dépôt.

```sh
godot --headless --path . --fixed-fps 60 res://tests/mesure_geolier.tscn
```

Le banc écrit ses résultats dans le journal du job et quitte avec un code non nul si une rencontre est mal montée. Les 18 essais peuvent totaliser jusqu’à 45 min **simulées**. Faute de temps mural vérifié sous deux minutes, le banc complet est séparé de la suite ordinaire, qui contrôle uniquement le montage des six combinaisons héros/boss.

## Cible proposée

Viser une durée moyenne de victoire de **60 à 120 s simulées en solo** par héros, avec des victoires pour les trois kits. Lire avec la durée les défaites, les délais atteints, la part de la barre de vie perdue et les coups reçus face au chef des Puits. Trois graines donnent un premier repère sur les robots et leur placement, à confirmer avant un arbitrage sur la difficulté pour les joueurs.

Si les victoires sont régulièrement sous 60 s avec peu de coups reçus, examiner d’abord la cadence des attaques et la longueur des fenêtres de punition, en conservant des annonces lisibles et des sorties accessibles. Si les robots rencontrent déjà un risque comparable au chef des Puits mais terminent trop vite, essayer ensuite une hausse modérée des PV. Rejouer les mêmes paires après chaque changement pour en isoler l’effet.
