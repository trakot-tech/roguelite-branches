# V3.4b — Autel des branches

L'autel apparaît à la fin du combat sur l'Escarpement et dans les Basses terres. La Faucheuse voit la prochaine voie débloquée et l'active d'un appui court sur « interagir ». Les autres héros reçoivent un message au même geste.

Le changement actualise le résumé de combat et le profil. Les PV, le chargement, les talents acquis, la jauge et les recharges en cours restent tels quels. L'hôte applique les talents de la voie et retire immédiatement le surplus de serviteurs si Armée éternelle devient inactive. L'invité enregistre la voie après confirmation de l'hôte.

La quête de déblocage de la Faucheuse reste un prérequis du jeu normal. Sur cette base de code, son implémentation est prévue pour V3.6. La suite monte donc la Faucheuse directement dans l'arène de test.

Sprite produit avec le moteur ImageGen intégré, puis cadré avec Pillow par `tools/gen_autel.py`. Planche détourée dans `art/props/_sources/autel_branches.png`, sprite en jeu dans `art/props/autel_branches.png`.

Prompt ImageGen

> Stylized concept art, game asset. A single isolated original pixel-art branches altar, front side-view for a 2D underground action platformer, designed to read at 32 by 32 pixels. Flat grounded base of weathered slate, short carved basalt plinth, crown of three forked dark bronze branches with small muted jade, amber, and violet tips. Chunky intentional pixel clusters with warm highlights, dark charcoal edges, readable squat silhouette. Genuine transparent background, generous transparent margins, no ground or shadow beyond the base, no text, no glow spill, one single sprite.

La suite `tests/suite_autel.gd` couvre le déclenchement après combat, les anciens profils et résumés, le changement de voie, la conservation de l'état, le retrait du surplus et les contrôles d'arbitrage. Validation locale limitée à la provenance, à la génération PNG et aux contrôles statiques. L'exécution Godot et la validation réseau en conditions réelles relèvent de la CI.
