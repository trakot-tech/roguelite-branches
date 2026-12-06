# Final 5 — Le Veilleur en coop

L’hôte décide des coups, des touches, de la relève, de la défaite et des gains. La chute des deux héros prime sur la victoire avant l’écriture du reçu. Le Veilleur choisit le héros debout le moins visé et garde cette cible pendant le coup. Chaque annonce vérifie une issue pour les deux héros présents.

Le duo utilise les valeurs de TierBoss, avec 1 680 PV, un équilibre multiplié par 1,6 et 1,5 s de répit après un étourdissement. Au départ ou au retour de l’invité, les PV sont ajustés entre les coups en gardant la part restante à l’arrondi près et les seuils déjà franchis.

Le protocole reste à 11. L’invité reçoit la phase, le coup, le sens, les zones et le temps restant, y compris à la reconnexion. La cible transmise est facultative. Le voyage rapide est bloqué pendant le combat. Après la victoire, les deux héros connectés doivent être debout à la sortie. Si le partenaire reste absent, la clôture conserve son gain dans la file coop.

La suite hors réseau vérifie le changement d’équipe et les instantanés. Le scénario 63 compare les deux affichages à 80 ms par sens et 2 % de pertes. Il redémarre l’invité pendant un compte à rebours arrêté pour le test, puis vérifie la touche, la relève, la sortie commune et les deux gains. L’exécution Godot reste à faire sur GitHub.
