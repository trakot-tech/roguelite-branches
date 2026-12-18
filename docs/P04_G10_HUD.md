# P04 G10 · lisibilité du HUD, tranche 1

Base : `3116c86a78a03f7768db324ec558bce5adc41f0d`. Godot 4.7.2, affichage X11 natif rendu par Mesa. Le point d’entrée est la véritable arène de test du boss provisoire : la recette installe un état de combat stable, et ne cherche pas à mesurer le ressenti du combat.

## Échantillon

[Inventaire avec dimensions, empreintes et mesures des contrôles](media_p04_g10/mesures.json) : **27 captures sans option**, à 640×360, 1280×720 et 1920×1080 pour chaque héros dans chacune des vues solo, hôte et invité. Les tailles sont celles de la fenêtre X11 capturée après rendu, sans rééchantillonnage d’une image. Les deux vues du duo proviennent de vrais processus reliés par ENet, sur la même visite : PV 80+65 et étiquettes des deux personnages concordent après inversion du point de vue. Le ping n’apparaît que chez l’invité, volontairement.

Quatre captures complémentaires comparent le grand texte avant et après correction. **31 PNG, 2 008 522 octets** au total. Les profils éphémères font varier les noms entre lancements ; ils concordent au sein d’une paire. Hors des deux cas ci-dessous, pas d’autre panneau coupé ni écart de PV ou d’identité entre les pairs sur cet échantillon. Ce n’est pas une validation ergonomique sur tous les écrans, ni pour chaque phase de boss.

## Défauts constatés et corrections

1. **Le nom du boss provisoire est affiché deux fois** : comme titre du secteur et comme légende de la barre, [visible en solo](media_p04_g10/solo_sabreur_x1.png). Si les deux titres sont égaux, l’essai retire uniquement le doublon du titre de secteur. Le nom, la phase et la barre du boss restent en place. Voir [avant](media_p04_g10/avant_hote_faucheuse_x1.png) et [après](media_p04_g10/apres_hote_faucheuse_x1.png).
2. **La confirmation de destruction d’une relique est sous le cadre en grand texte**, avec cinq emplacements occupés et une relique sélectionnée. Le bas du panneau descend à y=427 [hôte Faucheuse](media_p04_g10/avant_hote_faucheuse_x1.png) et à y=400 [invité Mage](media_p04_g10/avant_invite_mage_x1.png), pour une fenêtre logique de 360 px. Seulement si le panneau ne tient pas, l’essai masque les descriptions longues et garde la nouvelle offre, la relique à détruire, le choix Haut/Bas et la mention de confirmation définitive. La police n’est pas réduite. Le bas revient à y=307 [hôte](media_p04_g10/apres_hote_faucheuse_x1.png) et y=280 [invité](media_p04_g10/apres_invite_mage_x1.png). Le bouton et les règles de sélection et d’achat ne changent pas.

Les corrections restent désactivées par défaut. L’essai natif s’active avec `--p04-g10-hud` après `--` sur chaque appareil intéressé ; il est ignoré sur le Web et dans les essais Organica. Aucun écran de menu ni parcours du Refuge n’a été modifié. Les pistes de focus en pause et en progression restent à tester séparément, sans conclusion visuelle ici.

## Rejouer

Godot, deux écrans X11 de test distincts de 1920×1080 minimum pour le duo, ImageMagick et Python 3. Utiliser des écrans dédiés à la recette (par exemple deux affichages Xvfb). La capture cible uniquement l’identifiant de fenêtre Godot, pas le bureau.

```bash
G10_HOTE_DISPLAY=:81 tools/run_p04_g10_captures.sh solo sabreur - /tmp/g10
G10_HOTE_DISPLAY=:81 G10_INVITE_DISPLAY=:82 tools/run_p04_g10_captures.sh host sabreur mage /tmp/g10
G10_HOTE_DISPLAY=:81 G10_INVITE_DISPLAY=:82 tools/run_p04_g10_captures.sh host mage faucheuse /tmp/g10
G10_HOTE_DISPLAY=:81 G10_INVITE_DISPLAY=:82 tools/run_p04_g10_captures.sh host faucheuse sabreur /tmp/g10
G10_FIX=1 G10_HOTE_DISPLAY=:81 G10_INVITE_DISPLAY=:82 tools/run_p04_g10_captures.sh host faucheuse mage /tmp/g10 true
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_p04_g10_hud.gd
```

Le test ciblé injecte un événement **croix bas** réel via l’API d’entrée Godot puis observe le changement de sélection et l’absence de destruction. Les tests de manette sont simulés ; aucun essai de manette physique n’est revendiqué. La suite historique des menus, également simulée, reste verte.
