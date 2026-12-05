# Génération visible — Lot 1, menu et reprises

« Jouer en solo » prépare désormais une nouvelle expédition dans les salles des Puits, dans le dossier habituel. Le Refuge et la carte du monde consultent la même disponibilité. Les Crêtes, la Forêt et le boss final sont à venir. Les cartons des Puits présentent le Refuge et la descente. Les cartons du parcours communautaire restent disponibles en coop et à la reprise de ce parcours.

Le champ de déroulé de la reprise garde son sens. Sans ce champ, la reprise suit les communautés. Une ancienne reprise V4 à `a1` garde son trajet vers l’antre. Une reprise de salle recharge le plan, son empreinte de terrain et son seuil d’origine. Le prochain départ du Refuge suit le choix du menu. Les anciens points de reprise restent lisibles.

L’essai isolé de la refonte reste accessible pour ses sauvegardes. L’argument `--biome-rooms` ouvre aussi les parcours expérimentaux et ajoute le suffixe `_salles` au dossier solo choisi. `--legacy-flow` demande les communautés en solo, indépendamment de `--legacy-routes`, qui choisit la géométrie. Le pilote Web A/B demande explicitement le parcours historique.

La première âme du Ferrailleur est sauvegardée immédiatement. Les XP, l’essence et les compteurs de défis suivent l’état des ennemis au seuil suivant. Les gains du secteur interrompu restent à retrouver en rejouant ce secteur. La défaite des salles reste prioritaire via le fichier de secours. À la clôture, le journal du monde contient les gains et est écrit avant le profil. Si une panne survient entre les deux écritures, le chargement répare le profil avec la clé d’expédition déjà utilisée pour son compteur.

La suite `suite_gen_visible_lot1.gd` passe par le lancement du menu avec des dossiers isolés. Elle couvre le profil V1 et l’ancien monde, les reprises communautés et `a1` sans champs facultatifs récents, la disponibilité publique, les cartons, le secours d’une salle et la défaite après panne. Les suites des Crêtes et de la Forêt activent explicitement les destinations expérimentales et gardent leurs assertions. Godot est réservé à GitHub Actions pour la validation de ces scénarios.

## Correctifs de la revue

« Héberger » et le lancement solo avec `?historique=1` proposent de reprendre les Puits ou de confirmer leur clôture avant de changer de déroulé. « Reprendre l’expédition » ouvre directement les salles, même avec le paramètre historique. Une défaite déjà acquise reste une défaite. « Nouveau monde » sécurise le profil et archive le dossier que le menu consulte, y compris avec `--biome-rooms`.

La suite `suite_gen_visible_correctifs.gd` crée ses mondes de test. Elle vérifie les deux choix de changement de mode, la première âme et les gains après un nouveau seuil, deux relectures d’une clôture partielle, et l’archivage du dossier suffixé. Hors navigateur, elle reproduit la demande historique avec le paramètre de déroulé transmis par le menu.

Le scénario `--fumee-puits` part du bouton « Jouer en solo » dans le menu du binaire Linux standard. Il suit les portes avec les commandes du robot, vérifie la victoire sur le Geôlier et exige le bilan `fin_contenu` au Refuge. Il est lancé dans `.github/workflows/release.yml`, dans la fumée privée et avant la publication PC. La suite rapide garde les tests de sauvegarde et de menu. La recette exportée et les suites Godot restent à exécuter sur GitHub Actions.
