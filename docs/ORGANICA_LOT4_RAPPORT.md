# Organica, lot 4 — Reprises et carte mémoire

L’essai enregistre un seuil Organica dans `organica.sav` avec SaveStore. La reprise vérifie le plan et les variantes à partir de la graine et des reçus, reconstruit les collisions et contrôle les appuis. Une contraction écrit ensemble le cœur détruit, son reçu, la variante retenue, les liens et les positions sûres. Une annonce sauvegardée peut reprendre avant son application. Le secours relit le seuil précédent en entier si le principal est corrompu ou invalide.

Chaque place garde les salles et les seuils qu’elle a vus, ses marqueurs et le dernier état des cœurs observés. La carte cache les liens vers les salles inconnues. Après une contraction, une valve déjà dessinée garde sa dernière flèche avec un « ? » jusqu’à ce que le joueur revoie son seuil. Le rendu utilise BiomeMap. Le parcours public et le réseau restent inchangés.

La suite MAP-01 et REG-02 couvre l’aller-retour, les falsifications, les reprises avant et après contraction, le secours et les observations séparées. Elle reste à exécuter sur GitHub. Le seuil utilise le contrôle IndexedDB de SaveStore. Sa confirmation et le rechargement en navigateur restent à vérifier.
