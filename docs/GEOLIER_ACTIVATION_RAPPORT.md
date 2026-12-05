# Geôlier des Puits — activation du lot 6

Le Geôlier prend le poste des Puits dans le repaire du parcours actuel et dans la salle d’antre des biomes. Il reprend les limites de la salle chargée, les gradins, les piliers et la caisse. Dans le parcours communautaire, il porte l’étendard des Puits et le décor continue de refléter l’eau de cette faction. Dans les biomes, la chambre garde son décor sans enseignes communautaires.

L’hôte arbitre le combat et crédite la progression des héros qui y participent. La victoire ouvre la sortie et propose une Clef du Geôlier par héros, avec le tirage ordinaire en repli selon l’équipement. Le parcours communautaire conserve son franchissement de palier et son déblocage de technique. Les biomes conservent leur marqueur de victoire et le Ferrailleur garde l’attribution de l’âme. La salle d’essai garde son offre et son exclusion de la progression. Le chef des Crêtes et la rencontre `chef_puits` restent disponibles par leurs accès existants.

Le protocole passe de 9 à 10. L’hôte indique les versions en cas de refus et demande de mettre les deux jeux à la même version. L’étendard du Geôlier rejoint les champs facultatifs de son état réseau. Les reprises gardent leurs identifiants de secteur, de faction et de boss. Un repaire repris à l’entrée instancie son occupant actuel depuis ces données. Dans les salles persistantes, les indicateurs de victoire et les offres enregistrées suivent leur lecture habituelle.

## Couverture

- J5-a attend le Geôlier lorsque le conflit désigne les Puits et vérifie qu’il peut revenir après sa retraite. Les tests de coups de l’ancien chef continuent dans `chef_puits`.
- La tranche V4 attend le Geôlier dans le repaire des biomes sans salles. Le parcours des salles vérifie sa présence à la reprise de l’antre, puis la Clef unique et le retour effectif au Refuge.
- J6 compte aussi les reliques à bonus simple pour vérifier la prise de la Clef avant la panne et sa disparition à la reprise.
- La suite d’activation ouvre une reprise communautaire sans champ `flow`, vérifie l’occupant, les PV conservés, la progression, la récompense et la fermeture du point de reprise au Refuge.
- Le scénario réseau `chiefs` conserve les combats historiques de référence et couvre aussi le vrai repaire des Puits à deux instances. Il vérifie l’entité, les PV, les socles, la progression des deux profils et le retour au Refuge. La suite du Geôlier vérifie l’étendard répliqué et son défaut sur un ancien état. Le scénario de compatibilité ajoute l’invité en protocole 9.

`git diff --check`, la syntaxe du script de tests réseau et le contrôle de provenance visuelle ont été vérifiés localement. Les suites Godot, la coop à deux instances et le parcours Web restent à exécuter sur GitHub Actions.
