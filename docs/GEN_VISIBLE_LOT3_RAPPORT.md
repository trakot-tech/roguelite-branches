# Génération visible · Lot 3 · Crêtes et carte du monde

Les nouvelles expéditions solo ouvrent les Crêtes au Refuge et depuis la sortie des Puits. Le trajet des Crêtes franchit les remparts, la corniche et le bastion du Souverain. À la sortie, le passage physique ramène au Refuge même quand aucun départ n’est proposé sur la carte.

La victoire dans la cave révèle la liaison vers les Puits. Le départ exige la victoire sur le Souverain, le passage à la salle de sortie et des Puits encore inexplorés ou non terminés. La carte conserve le trajet et les biomes achevés dans la même expédition. La Forêt et le boss final restent à venir en solo public. La coop garde le parcours historique.

Le champ facultatif `public_cretes` fixe les destinations au début de l’expédition. Les reprises des Puits antérieures à ce lot gardent leurs destinations jusqu’au retour. La reprise reste au dernier seuil franchi et conserve la victoire de la cave au retour aux remparts et celle du Souverain à la sortie du bastion.

La suite `suite_gen_visible_lot3.gd` couvre les seuils dans les deux sens, la reprise après chacune des victoires, le bouton de la route secrète et le refus de revisiter les Crêtes après les Puits. La suite de terrain des Crêtes vérifie la corniche dans les deux sens avec `ReachSim`. Le parcours direct fait l’objet d’un cas robot dédié.

La case `puits_publics` de **Captures en jeu** lance aussi les Crêtes sur Linux et Web. Les graines 51803 et 2 sont jouées par le Sabreur et le Mage, en direct et par la cave. Le résumé indique les résultats, la durée et la mémoire par cas. La commande Linux réutilise `--fumee-puits --fumee-cretes` et accepte `--fumee-detour` pour la cave.

Les contrôles locaux couvrent le diff et les fichiers Python, JSON et YAML. L’exécution de Godot et des robots est réservée à GitHub Actions.
