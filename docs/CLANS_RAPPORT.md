# Membres de clans — contre-expertise du 30/11

Référence [V] dans `docs/JOURNAL_DECISIONS.md`, dernière décision sur les héros.

| Constat | Gravité | Recommandation |
| --- | --- | --- |
| `scripts/arena/test_arena.gd:1507` capture les membres à terre lors de la défaite d'équipe. `scripts/arena/test_arena.gd:2018` enregistre leur chute et attribue la relève au Refuge. La victoire de palier et le retour conservent le membre. L'abandon garde son traitement statistique existant. | Élevée | Faire valider la relève après une défaite réelle, une reprise d'échec et une réanimation coop sur GitHub Actions. |
| `scripts/core/clan_member.gd:27` tire un prénom parmi 40 par clan, un trait parmi 12 et quatre indices de palette. `scripts/core/player_profile.gd:34` conserve les graines locales. `scripts/world/world_state.gd:325` conserve chaque chute avec nom, trait, expédition, secteur et identifiant de l'attaque fatale si disponible. | Élevée | Vérifier une migration depuis des sauvegardes antérieures et le rechargement d'un profil en retard sur le monde. |
| `scripts/net/net_sync.gd:34` déclare le protocole **4** dans ce dépôt. La version est conservée. L'hôte annonce la capacité dans les méta-données. L'invité lui transmet alors ses graines et reçoit ses relèves dans les méta-données fiables. `scripts/heroes/hero.gd:457` réplique la graine active avec l'état du héros. | Élevée | Vérifier en ENet l'hôte et l'invité avec deux profils distincts, puis une déconnexion au moment de la chute et une reconnexion. La compatibilité entre exécutables anciens et nouveaux reste à vérifier. |
| `scripts/visual/hero_art.gd:40` recolore peau, cheveux, tenue et accessoires sur un calque dédié. La palette conserve la sarcelle et le bleu roi. Le rendu reprend le cadre et le pivot du catalogue, avec le masque de silhouette pour les flashs. | Moyenne | Vérifier le shader dans les deux orientations, sur les animations de mise à terre et avec la prédiction. Contrôler la lisibilité à taille native. |
| `scripts/npc/npc_lines.gd:238` substitue les jetons en une passe. Huit répliques de Vernelle et Cabre sont ajoutées dans `data/narration/pnj.json:1043`. `scripts/heroes/hero.gd:745` et `scripts/ui/hud.gd:313` affichent les identités. | Moyenne | Relire en jeu l'accueil et les souvenirs au Refuge, puis contrôler le HUD et le bilan pour les deux joueurs en texte agrandi. |

## Contrat graphique

Pour une nouvelle planche, fournir un PNG de régions à côté de la texture avec le suffixe `_regions.png`, ou indiquer son chemin dans la clé facultative `regions` du catalogue. Le PNG partage la taille et la disposition de la planche. Rouge = peau, vert = cheveux, bleu = tenue, jaune = accessoires. Noir ou transparent = couleur d'origine. Le masque blanc historique sert toujours aux flashs. En l'absence de masque compatible, le sprite utilise sa palette d'origine.

`tools/gen_clan_regions.py` produisait les masques des planches V1. Depuis l'intégration des planches V2 (01/12), les masques viennent de `tools/gen_clan_regions_v2.py`, qui lit les palettes fermées de `tools/gen_heros_v2_*.py`. Les variantes d'accessoires et de coiffures qui changent la silhouette sont différées.

## Vérification

`tests/suite_clans.gd` est chargée à la fin de `tests/test_runner.gd:111`. Le workflow `.github/workflows/tests.yml` la jouera avec la suite hors ligne. Pour isoler les clans sur le runner après import des ressources, utiliser :

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_clans.gd
```

Godot et les suites n'ont pas été lancés. La compilation GDScript, le rendu et le réseau réel restent à vérifier.
