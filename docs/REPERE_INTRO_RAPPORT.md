# Repère de la Vanne et première manifestation

## Constats et gravité

- **Moyenne.** Le libellé de la porte révélait la destination. Le carrefour J7 et le carrefour creusé J8 présentent maintenant un tablier de vanne, un volant et une conduite de l’atlas existant. Ces trois sprites sont ancrés au seuil et suivent le même placement en solo et en coop. Le rectangle, la destination et le maintien de groupe restent ceux du passage d’origine. Voir `scripts/run/sector_defs.gd:91`, `scripts/terrain/site_dug.gd:233`, `scripts/world/sector_gate.gd:38` et `scripts/world/decor_dresser.gd:57`. Les libellés directionnels des autres portes ont également été épurés. L’empreinte du site J8 conserve le libellé historique dans son calcul de compatibilité (`scripts/terrain/site_dug.gd:97`).
- **Majeure.** L’entrée dans la zone lançait un délai qui suffisait à créditer l’introduction. L’hôte exige désormais un héros vivant et présent dans la marge de 320 × 180 px à l’affleurement. Si la zone est hors champ de toute l’équipe à la fin de la montée, l’empreinte revient en attente et peut recommencer. Le déclenchement initial conserve la zone exacte en J7 et la marge en J8. Voir `scripts/world/imprint.gd:146`.
- **Majeure.** Une équipe peut franchir la sortie avant une nouvelle tentative. L’introduction encore due dispose d’un rattrapage visuel près de l’arrivée de sa route au carrefour. Ce tracé n’altère aucun appui. L’hôte crédite l’observation une fois, la reporte dans la reprise et partage la bannière et l’état d’expédition via les métadonnées fiables du protocole 4. L’invité reçoit aussi la phase et le rendu en jeu par les instantanés existants. Un invité éloigné est informé par la bannière même si l’empreinte reste hors de sa caméra. Voir `scripts/arena/test_arena.gd:1013` et `scripts/net/net_sync.gd:797`.

## Vérification recommandée

- Lancer `tests/suite_repere_intro.gd` via le runner. La suite couvre les libellés, les sprites du seuil en J7 et J8, la traversée rapide, le duo séparé, le rattrapage et l’accès au chef pendant celui-ci.
- Vérifier aussi les suites J6 et J8b reprise, puis le scénario réseau surnaturel. Le test réseau laisse l’invité à l’entrée et contrôle le rendu répliqué, le texte et le crédit.
- En jeu, vérifier la lisibilité de la Vanne depuis les deux arrivées de chaque carrefour et le cadrage de la manifestation en coop. Le code estime l’exposition par la position des héros et la marge existante.

Relecture statique effectuée. Godot et les suites restent à exécuter sur GitHub Actions. La compilation GDScript, le rendu, la physique en jeu et le comportement réseau n’ont pas été vérifiés localement.
