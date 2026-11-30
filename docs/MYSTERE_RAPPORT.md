# La ligne d’ambre

| Gravité | Constat |
| --- | --- |
| Majeure · traité | Les deux pistes sont examinables à l’appui court. La conduite de B est une trace matérielle. Le relevé de Tracelin sur A apparaît après observation d’un affleurement, y compris pendant la visite où il devient visible. La présence de l’équipe est revérifiée au moment de l’affleurement. `scripts/world/world_state.gd:282`, `scripts/world/imprint.gd:169`, `scripts/arena/test_arena.gd:953` |
| Majeure · traité | Après les deux relevés, Vernelle rapproche les coudes au Refuge. Examiner la Pierre gravée ouvre la niche une fois et débloque l’Onde de conduite dans le catalogue permanent. Pour le Mage, la technique déplace la zone de 48 px vers l’avant et ramène ses dégâts de 20 à 12. La niche reste visible lors des prochains départs. Aucun passage obligatoire ne dépend du mystère. `data/narration/pnj.json:1021`, `scripts/world/world_state.gd:310`, `scripts/heroes/kits/mage_kit.gd:58`, `tests/suite_mystere.gd:79` |
| Majeure · à vérifier en CI | Les deux relevés et l’ouverture tiennent dans `amber_progress`, absent des anciens mondes et traité comme nul à la lecture. Le relevé est écrit dans le monde et dans le point de reprise lorsqu’il existe. Le retour au Refuge après ouverture conserve le même numéro de départ lors d’un redémarrage. `scripts/arena/test_arena.gd:971`, `scripts/arena/test_arena.gd:1768`, `scripts/world/world_state.gd:333`, `tests/suite_mystere.gd:116` |
| Majeure · à vérifier en duo | Le protocole garde le numéro 4. Les métadonnées fiables portent la clé facultative `amber`. Le paquet de commandes ajoute facultativement le numéro du tap et la visite pendant 30 images. L’hôte ignore les doublons et les visites périmées, puis contrôle la portée et l’état du héros. Le format de base s’applique à un invité ancien ou à un hôte qui n’annonce aucun décor d’ambre. Le catalogue de l’équipement ajoute la technique en fin d’ordre. La compatibilité entre versions distinctes reste à vérifier, notamment l’affichage de la nouvelle technique par un ancien invité. `scripts/arena/test_arena.gd:1900`, `scripts/net/net_sync.gd:434`, `scripts/net/net_sync.gd:735` |
| Mineure · rendu en jeu à vérifier | La conduite scintille sur quatre images en ambre sourd. Le relevé discret est passif et la gravure révélée le recouvre après observation. La Pierre coulisse en trois images avant de laisser voir la niche. Les formes d’origine servent de repli. `scripts/world/amber_marker.gd:111`, `scripts/world/decor_dresser.gd:53` |

## Vérification recommandée

- Comparer les états sur [la planche de contrôle](controles/ambre_planche.png), puis lancer `python3 tools/gen_ambre.py --check` avec Pillow. Vérifier la lisibilité et le placement lors des visites en jeu.
- Exécuter `tests/test_runner.tscn` sur GitHub Actions, puis cibler au besoin la suite avec `-- --only=res://tests/suite_mystere.gd`. Le test de fin de démo utilise les portes du jeu et simule le signal de défaite du chef. `tests/test_runner.gd:104`
- En J8 à deux, demander à l’invité d’examiner la conduite, de terminer une expédition et de relever la gravure après l’affleurement. Vérifier la même invite chez les deux joueurs, l’ouverture par l’invité et la niche après reconnexion. Refaire avec latence et perte. Si le joueur quitte la portée avant la validation de l’hôte, réessayer à l’arrêt.
- En Mage, équiper l’Onde obtenue à un piédestal et vérifier la portée, les dégâts et le télégraphe.

Le GDScript a été relu. Godot, les suites, la compilation, la coop réelle et le rendu restent à vérifier.
