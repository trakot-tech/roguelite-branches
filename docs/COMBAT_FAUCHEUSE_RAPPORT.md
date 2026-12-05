# Combat V4 · Lot 5 — Enchaînement de la Faucheuse

Une Moisson au sol permet d’engager la Guillotine pendant la fenêtre de combo existante. Après une Guillotine liée, simple ou chargée, la Faucheuse a 0,45 s après la récupération pour placer le finisseur de Moisson au sol. Le lourd aérien conserve sa plongée.

Un nouvel appui sur léger dans les 0,45 s suivant la fin du Pas spectral déclenche une frappe qui reprend le profil aérien de Moisson. L’axe vertical tenu prend la priorité au-delà de 0,5 en valeur absolue. La frappe part sinon de face. Le tranchant extérieur occupe le dernier tiers sur l’axe choisi. Le Crochet et l’Exécution ferment la fenêtre et le Pas spectral conserve la réserve de double saut.

L’hôte résout la frappe et ses doubles. Les doubles rejouent la zone d’origine avec le tag `double` et leurs dégâts dérivés. La frappe source peut créditer la maîtrise une fois par activation et les doubles ne la recréditent pas. Les fenêtres actives utilisent le champ facultatif de mouvement déjà employé par les autres kits. Les sauvegardes et le protocole en vigueur gardent leur format.

La suite `suite_combat_faucheuse.gd` couvre la liaison courte et chargée, l’expiration, les trois secteurs de frappe, le maintien, le rejeu, le Crochet, l’Exécution, le double saut et le crédit de maîtrise. `git diff --check` passé. Exécution Godot réservée à GitHub Actions.
