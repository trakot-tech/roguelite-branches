# Combat V4 · Lot 7 · Parade sélective

`DamageInfo.parryable` permet d’exclure un coup et suit ses copies. Les ondes et le décor sont toujours imparables. Le Sabreur et la Faucheuse parent de face, selon la provenance du coup ou la trajectoire horizontale du tir. Le bouclier du Mage couvre tous les côtés. Les coups non marqués gardent les règles historiques hors ondes.

Sur l’hôte, une parade normale ou parfaite consomme le projectile avant les effets de parade et arrête sa recherche de cibles. Une parfaite ouvre la riposte existante. Seul le Mage crée un tir de retour sur une parfaite quand `EnemyProjectile.reflectable` l’autorise. L’ancien comportement de renvoi reste le défaut des tirs parables. Le retour reprend le circuit existant d’attribution et porte la place du Mage qui a paré.

Les boss restent à traiter au lot 8. La sauvegarde et les instantanés réseau gardent leur format.

La suite `suite_combat_parade.gd` couvre les directions, les coups exclus, le décor, les ondes, les deux fenêtres de parade, la prédiction et une collision avec deux Mages superposés. Exécution Godot réservée à GitHub Actions.
