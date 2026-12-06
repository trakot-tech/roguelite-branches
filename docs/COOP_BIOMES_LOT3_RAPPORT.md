# Biomes coop, lot 3 — Carte du monde et voyage rapide

L’essai `--coop-biomes-trial` affiche les mêmes destinations, salles visitées et repères sur les deux cartes. La cave des Crêtes révèle la liaison vers les Puits à la défaite du gardien. Le départ attend la victoire sur le Souverain et le regroupement à la sortie. Les deux repères des Puits ou de la Forêt doivent avoir été découverts avant tout voyage rapide.

L’hôte exige deux héros connectés, debout et à 24 px au plus du même repère. Il prépare la destination, avec sa géométrie autoritaire en repli, et attend que l’invité vérifie le plan, les seuils et le terrain. Il revérifie les conditions de départ avant le changement de visite. Le premier départ admissible réserve la préparation. Une demande répétée ou périmée ne relance rien. Un refus de chargement ou un délai dépassé laisse les deux héros au départ avec un message. L’arrivée vérifiée est hors des portes. Les intentions et confirmations passent dans le flux fiable existant du protocole 11. Le solo et la coop publique gardent leurs accès habituels.

- À 80 ms par sens et 2 % de pertes, les scénarios 50 et 51 comparent les deux cartes, révèlent puis empruntent la route Crêtes–Puits et vérifient les deux sens du voyage rapide des Puits et de la Forêt.
- À 150 ms et 5 % de pertes, le scénario 52 exerce les destinations concurrentes, le verrouillage, le combat, le refus de chargement, l’ancienne visite, le rejeu, la déconnexion et les arrivées hors seuil.
- La suite hors ligne construit ses repères et contrôle le regroupement, la réanimation requise, l’annulation du chargement et le rejet d’une ancienne confirmation. Les routes historiques sous latence restent dans le même lanceur réseau.

Les robots franchissent le Refuge et se rejoignent dans la clairière par leurs commandes. Les scénarios positionnent le duo sur des seuils intermédiaires et infligent des dégâts déterministes aux boss pour isoler le voyage dans le budget réseau. La suite réseau utilise la graine fixe du simulateur. La syntaxe du lanceur et le diff ont été vérifiés localement. Les suites Godot des lots 1 à 3 attendent leur confirmation en CI.
