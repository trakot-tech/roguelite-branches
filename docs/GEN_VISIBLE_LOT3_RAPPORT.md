# Génération visible · Lot 3 · Crêtes et carte du monde

Les nouvelles expéditions solo ouvrent les Crêtes au Refuge et depuis la sortie des Puits. Le trajet des Crêtes franchit les remparts, la corniche et le bastion du Souverain. À la sortie, le passage physique ramène au Refuge même quand aucun départ n’est proposé sur la carte.

La victoire dans la cave révèle la liaison vers les Puits. Le départ exige la victoire sur le Souverain, le passage à la salle de sortie et des Puits encore inexplorés ou non terminés. La carte conserve le trajet et les biomes achevés dans la même expédition. La Forêt et le boss final restent à venir en solo public. La coop garde le parcours historique.

Le champ facultatif `public_cretes` fixe les destinations au début de l’expédition. Les reprises des Puits antérieures à ce lot gardent leurs destinations jusqu’au retour. La reprise reste au dernier seuil franchi et conserve la victoire de la cave au retour aux remparts et celle du Souverain à la sortie du bastion.

La suite `suite_gen_visible_lot3.gd` couvre les seuils dans les deux sens, la reprise après chacune des victoires, le bouton de la route secrète et le refus de revisiter les Crêtes après les Puits. La suite de terrain des Crêtes vérifie la corniche dans les deux sens avec `ReachSim`. Le parcours direct fait l’objet d’un cas robot dédié.

La case `puits_publics` de **Captures en jeu** lance aussi les Crêtes sur Linux et Web. Les graines 51803 et 2 sont jouées par le Sabreur et le Mage, en direct et par la cave. Le résumé indique les résultats, la durée et la mémoire par cas. La commande Linux réutilise `--fumee-puits --fumee-cretes` et accepte `--fumee-detour` pour la cave.

Les contrôles locaux couvrent le diff et les fichiers Python, JSON et YAML. L’exécution de Godot et des robots est réservée à GitHub Actions.

## Premier passage des robots sur les Crêtes

**Diagnostic (a), le robot déclenchait une porte hors trajet.** Les Puits passent 17/17 et les Crêtes échouent 16/16, avec les mêmes transitions sur Linux et Web. Les JSON de la graine 2 montrent que la corniche mène bien au bastion, puis que le robot reprend la porte inverse vers la corniche. Par la cave, il revient bien aux remparts, puis se tient assez longtemps dans la porte de la cave pour y retourner. Ces deux portes sont des retours prévus. La porte du bastion vers la sortie est raccordée et exige la victoire sur le Souverain. La sortie comporte un seuil physique vers le Refuge.

La recette des Crêtes limite le déclenchement au seuil que le robot vise et suspend les passages pendant le combat de la cave. Le seuil visé doit toujours être ouvert et le héros doit rester dans sa zone pendant la durée normale. Les joueurs conservent les retours du graphe.

La suite `suite_cretes_robots.gd` déroule les deux trajets jusqu’au bilan du Refuge avec le plan du robot et les transitions de l’arène. Elle place le héros aux seuils et résout les combats de façon déterministe. Elle vérifie que le robot peut stationner sur les portes de retour qui ont causé les échecs, que le Souverain verrouille la sortie jusqu’à sa défaite et que la liaison secrète est proposée après la sortie uniquement si la cave a été vaincue. Le déplacement et les combats autonomes restent couverts par la recette Linux et Web, à rejouer en CI.

## Relecture des deux échecs de la suite hors ligne

- **Guetteur.** L’ouverture volontaire des Crêtes rend l’ancien statut « à venir » caduc. Le test exige maintenant un biome jouable et vérifie toujours que le graphe référence `mini_boss_cretes`. Les vérifications d’exclusion des tirages ordinaires et du combat sont conservées.
- **Reprise publique des Puits.** Le test retirait `public_cretes` du principal, puis corrompait ce fichier. Le secours contenait la version précédente, avec `public_cretes` à vrai, car chaque écriture sauvegarde le principal précédent. Le montage écrit maintenant deux fois la reprise ancienne et vérifie le contenu relu après corruption. Le test exige une reprise effective sans le champ et vérifie que le même état après le Geôlier ouvre les Crêtes pour une nouvelle expédition et les garde fermées pour l’ancienne. La lecture du jeu traite déjà l’absence du champ comme une fermeture.

Dans les six salles des Crêtes, chaque arrivée est à au moins 48 px horizontalement du centre du seuil le plus proche. Les zones de déclenchement ont une demi-largeur de 22 px, marge comprise. Un héros immobile à son point d’arrivée reste donc hors des seuils. La suite `suite_cretes_arrivees.gd` vérifie chaque arrivée contre tous les seuils avec `SectorGate.contains`, y compris celui du Refuge depuis la sortie. Elle couvre les deux profils de la corniche et la galerie de repli.

Contrôles locaux effectués sur les coordonnées et le diff. Exécution Godot en CI à confirmer.
