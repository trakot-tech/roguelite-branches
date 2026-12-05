# Tirage et repli des Puits (génération V4, lot 5)

Le parcours expérimental conserve son axe d’entrée, de cachot, de descente, d’antre et de sortie. La descente utilise les cartes prévalidées du réservoir `a1`. Le tirage dépend de la graine du monde et du numéro d’expédition. Une carte illisible fait essayer la suivante, dans la limite de trois cartes. Le repli réemploie le terrain creusé du repaire avec deux postes pour conserver le combat obligatoire et le Ferrailleur facultatif.

L’identité du terrain sélectionné participe à l’empreinte du plan V2 et est conservée dès la première salle. Une reprise recharge le terrain épinglé ou suit l’abandon signalé. Les reprises de salles V1 conservent la carte d’indice 0. Le réglage expérimental reste désactivé par défaut. Le dossier `_salles`, le parcours historique, l’essai publié et le protocole coop gardent leur fonctionnement actuel.

La suite `suite_gen_tirage.gd` vérifie la reproductibilité, les variantes de terrain, les échecs forcés et l’accessibilité des postes de combat et de la porte du repli. La suite de reprise couvre le format V1, le terrain tiré et le repli épinglé. Exécution Godot réservée à GitHub Actions.
