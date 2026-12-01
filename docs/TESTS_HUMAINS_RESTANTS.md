# Tests humains restant à effectuer

> **01/12 [V] « Je ne teste pas, fais ce qui doit être fait »** : les tests humains sont remplacés par des preuves automatiques
> (`docs/PREUVES_AUTO_RAPPORT.md`) : parité par bots (`docs/EQUILIBRE_AUTO.md`, workflow « Équilibre (bots) »), parcours web
> du Mage et du Sabreur (workflow « Parcours web complet »), coop avec latence 80/150 ms par sens et 2-5 % de pertes avec coupure
> et reprise (`tools/run_net_tests.sh`, scénarios 39-41), fumée des exports PC (workflow « Versions PC ») et mappage de la
> manette PS5 (`tests/suite_manette_ps_mappage.gd`). Les cases ci-dessous restent des questions de RESSENTI que aucune preuve
> automatique ne tranche : elles ne bloquent plus rien.

Mise à jour : 2026-11-22 (fin de J7). Fiche courte pour une séance : FICHE_TEST_HUMAIN.md. Aucun de ces points n'a été joué par un humain. Les tests
automatisés (bots, deux instances en boucle locale, latence simulée) ne les remplacent pas.

## Prise en main (depuis J1)
- [ ] Clavier (ZQSD/AZERTY et flèches) et manette, pour les deux héros.
- [ ] Sensation du saut (66 px), de l'esquive, du recul après coup, de la descente des plateformes.
- [ ] Tir en mitraillage du Mage : compréhensible, agréable ?
- [ ] Plein écran 1080p / 1440p / 4K : netteté, lisibilité du texte.

## Combat et difficulté (depuis J1-b)
- [ ] Lisibilité des télégraphes (ennemi de base, boss provisoire, lanceur).
- [ ] Difficulté réelle : télégraphes trop longs ou trop courts ? invulnérabilités trop généreuses ?
- [ ] Parité Sabreur / Mage ressentie (les statistiques de bots ne prouvent rien).

## Coopération (depuis J2)
- [ ] Partie sur deux PC en réseau local, puis par Internet (NAT, latence réelle).
- [ ] Latence des commandes de l'invité : jouable ? À partir de quel ping devient-elle gênante ?
      Mesures automatiques (boucle locale, latence simulée) : ~45–65 ms sans latence ajoutée,
      ~150–190 ms à 50 ms par sens, ~250–275 ms à 100 ms par sens (commande → mouvement affiché).
- [ ] Réanimation : durée, risque, intérêt ; réanimations répétées.
- [ ] Boss en coop : répartition des attaques juste ? salve en cloche lisible ?
- [ ] Menu héberger / rejoindre par IP, messages d'erreur.

## Refuge et routes (J3)
- [ ] Le refuge se lit-il comme un CHOIX de route (deux sorties visibles et différentes) ?
- [ ] Route A (verticale, corps à corps) et route B (horizontale, tirs + ronces) : réellement
      différentes à jouer ? une est-elle nettement plus facile ?
- [ ] Les détours (alcôve de A, chemin haut de B) donnent-ils envie d'explorer ?
- [ ] Sauts de la route A : confortables pour un joueur (validés par calcul avec marge, pas joués).
- [ ] Ronces : lisibles, punition juste ?
- [ ] Passage de groupe aux sorties (tenir 0,6 s ensemble) : clair ? frustrant ?
- [ ] Consigne « J1 attend à la sortie… » et « Relevez J2 avant de partir » : comprises ?
- [ ] Carrefour : les deux arrivées (haute pour A, basse pour B) donnent-elles le sentiment de converger ?
- [ ] Retour provisoire après le boss : compris comme « fin du contenu actuel » et non comme une victoire finale ?
- [ ] Échec d'équipe → retour au refuge : juste, ou trop sévère pour un prototype ?

## Réactivité de l'invité (J4)
- [ ] Prédiction locale : déplacements, saut et esquive de l'invité réactifs sur un VRAI réseau
      (LAN puis Internet) ? Mesures automatiques (boucle locale, latence simulée, 2 % de pertes) :
      commande → mouvement affiché ≈ 32–35 ms quelle que soit la latence (contre ~150 ms à 50 ms
      et ~250 ms à 100 ms par sens sans prédiction).
- [ ] Petites corrections visibles (glissements) quand l'invité est touché, repoussé, ou en pleine
      mêlée ? Gênantes ? (lissage 0,08 s ; recalage franc au-delà de 48 px).
- [ ] Attaque de l'invité : l'animation part tout de suite mais le coup est validé par l'hôte —
      décalage perceptible entre l'animation et les dégâts affichés ?
- [ ] Comparer avec `--no-predict` sur la même connexion.

## Conflit des communautés (J4)
- [ ] Première expédition, par A puis par B : la bataille se comprend-elle SANS texte (deux camps,
      une réserve d'eau, des porteurs qui fuient) ? Les deux arrivées donnent-elles des points de vue
      différents ?
- [ ] Le joueur comprend-il qu'il peut intervenir, et que frapper un camp revient à soutenir l'autre ?
      (aucun dialogue, aucun menu : c'est voulu.)
- [ ] Bascule « indécis → camp » : chevrons rouges / fanions verts et phrase « Les … vous prennent
      pour cible » suffisent-ils ?
- [ ] Durée de la bataille sans intervention (≈ 17 s) : assez longue pour la découvrir et agir ?
- [ ] Combattants qui ne visent jamais un héros indécis : crédible, ou trop « gentil » ?
- [ ] Coop : deux joueurs qui frappent des camps différents presque en même temps — résultat compris ?
- [ ] Repaire : le titre « Repaire — chef du … » est-il remarqué ? (boss réels en J5.)
- [ ] Expéditions successives : sent-on que le monde a changé (qui attaque, niveau de la réserve) ?

## Chefs de faction (J5-a)
- [ ] Chacun des deux chefs, en solo avec le Sabreur puis avec le Mage : lisibles ? justes ? trop longs ?
- [ ] Télégraphes (≥ 0,7 s) : assez longs sans être mous ? marques au sol et lignes de charge comprises ?
- [ ] Chef du Puits : l'attirer contre un mur (étourdissement) est-il découvrable sans explication ?
- [ ] Chef des Crêtes : les braises qui couvent (0,5 s) puis brûlent se lisent-elles ? le bond est-il juste ?
- [ ] Piliers fragiles : utiles comme couverture ? leur destruction se comprend-elle ?
- [ ] Coop contre les chefs : intéressante (attention partagée, chef sonné vulnérable) ou « sac à PV » ?
- [ ] Retraite du chef et « Palier 1 franchi (contenu provisoire) » : jamais compris comme une victoire finale ?
- [ ] Conflit : les assaillants qui grimpent / les pierres des défenseurs contre un héros perché : crédible ?

## Reliques, techniques, synergies (J5-b / J5-c)
- [ ] Piédestaux individuels : compris ? panneau de remplacement (haut/bas + maintenir E) clair et sûr ?
- [ ] Reliques : lesquelles changent vraiment la façon de jouer ? lesquelles sont inutiles ?
- [ ] 5 emplacements : trop ? trop peu ? (tester 3/4/5)
- [ ] Techniques (Taillade montante, Prison de givre) : attrayantes ? trop fortes contre les chefs ?
- [ ] Synergies marque → détonation et entaille → éclats : découvertes sans tutoriel ? signes visuels lisibles ?
- [ ] Le solo reste-t-il complet et satisfaisant sans les synergies ?

## Surnaturel : affleurement de l'empreinte (J6)
- [ ] Première manifestation : remarquée sans aide ? Comprend-on tout de suite ce qui change (appuis qui apparaissent, plateformes qui s'effacent) ?
- [ ] Mystère : le texte et les visuels intriguent-ils sans rien expliquer ? Rien ne paraît « révélé » ?
- [ ] Télégraphes (1,0 s avant l'affleurement, 2,0 s avant la fin) : suffisants pour ne pas se sentir piégé, en plein combat aussi ?
- [ ] Route B : passerelle au-dessus des ronces — a-t-on le temps d'en sortir quand elle clignote ?
- [ ] Trace (récompense) : envie d'aller la chercher ? Difficulté du saut sur l'empreinte ? Frustration si l'affleurement finit pendant la montée ?
- [ ] Cycles suivants : la fréquence (30 % à 75 % par route) paraît-elle imprévisible et pas envahissante ?
- [ ] Indice passif sur la réserve d'eau (ligne ambrée furtive) : perçu ? trop discret / trop visible ?
- [ ] En coop sur un vrai réseau : l'invité tient-il sur l'empreinte sans à-coups (mesuré : 0–1 correction en boucle locale) ?

## Sauvegarde, reprise, boucle complète (J6)
- [ ] Bilan au refuge : la différence « palier franchi » / « fin du contenu disponible » / « expédition non achevée » est-elle claire ?
- [ ] Fermer le jeu au refuge puis relancer : même monde, même expédition préparée.
- [ ] Panne réelle (fermer brutalement le processus de l'hôte) en pleine expédition, puis « Reprendre » : début du dernier secteur, inventaires cohérents ; l'invité retrouve sa place avec son jeton.
- [x] Décidé (joueur) : fermeture volontaire en expédition = abandon, avec avertissement annulable.
- [ ] Abandon après panne : le « compte comme un échec » est-il compris et accepté ?
- [ ] Boucle complète en solo (chaque héros) puis en coop : durée (bots : 50–110 s par expédition), rythme, envie de repartir.

## Stabilisation J6 (version PC `roguelite-branches_build_PC/`)
- [ ] Lancer « 1 - Jouer (menu).bat » : le jeu démarre sans installation ? Fenêtre, plein écran (F11), lisibilité.
- [ ] Pause (Échap / Start) : claire ? En coop, comprend-on que la partie continue ?
- [ ] Quitter pendant une expédition : l'avertissement « abandon = échec » est-il compris ? « Annuler » par défaut convient-il ?
- [ ] Croix de la fenêtre / Alt+F4 en expédition : même confirmation.
- [ ] Carrefour depuis la route B : le guetteur des défenseurs sur la passerelle est-il remarqué et compris ?
- [ ] Depuis chaque route : soutenir les défenseurs, soutenir les assaillants, ne pas intervenir — les trois paraissent-ils naturels ?
- [ ] Coop deux fenêtres sur le même PC (« 2 - Héberger » puis « 3 - Rejoindre »), puis deux PC en réseau local.

## Version testable (J7)
- [ ] Présentation au premier lancement : limites de la démo comprises (premier palier, provisoire, pas de boss final) ?
- [ ] Menu ENTIER à la manette, puis au clavier : héros, solo, coop, comment jouer, options, nouveau monde ; rien de bloquant ?
- [ ] Rejoindre sur deux PC : adresse LOCALE affichée chez l'hôte comprise ? Saisie une fois au clavier puis « dernière adresse » à la manette.
- [ ] Options : volume, son coupé, plein écran, texte agrandi (lisible, sans chevauchement ?), réglages conservés après relance.
- [ ] Invites : « Maintenir E » / « Maintenir LB » selon l'appareil ; jamais une touche fausse.
- [ ] Soin rare (vasque « + ») : trouvé ? rôle clair ? 25 % : trop, pas assez ? Une seule par expédition : trop rare ?
- [ ] Trouvailles : la récompense donne-t-elle envie d'explorer ? Butin total : trop généreux (emplacements jamais pleins) ?
- [ ] Ennemis en groupe : tour de rôle, alerte (signal bleu), garde (bouclier) remarqués et compris ? Situations injustes ?
- [ ] Sons provisoires : utiles, gênants, trop forts ? Masquent-ils un avertissement ?
- [ ] Fin de la démo et bilan d'échec (gardé / perdu) compris ?
- [ ] Journal de session : présent et lisible après la séance (dossier journal_sessions) ?

## Ajouts du mandat autonome (28/11/2026)
- **Visuels V1 (planche pixel art [D])** : lisibilité des deux héros et des ennemis en jeu (grunt et lanceur jugés petits/peu contrastés sur fond sombre), glissement de la course, captures dans `docs/media_v1/`.
- **Accessibilité** : remappage sur vraie manette et clavier AZERTY ; rendu de l'option daltonisme (jaune + hachures) jugé par un joueur daltonien si possible ; texte agrandi dans le panneau d'options en pause.
- **Version navigateur** : chargement, partie solo complète, sauvegarde après rechargement de la page.

## Recette du terrain creusé J8 (unité 12, 30/11/2026) — bloque la bascule du menu
Dans le menu principal, régler « Terrain : creusé (essai J8) » puis « Jouer en solo » (navigateur ou PC).
Le terrain classique reste le réglage par défaut tant que cette recette n'est pas faite.
- [ ] Route A × Sabreur : traversée jusqu'au Carrefour sans blocage (noter tout passage impossible, chute, ennemi coincé).
- [ ] Route A × Mage : idem, et noter si le Mage a au moins autant de sorties qu'en terrain classique.
- [ ] Route B × Sabreur : idem.
- [ ] Route B × Mage : idem.
- [ ] Aucune plateforme flottante visible (règle [V] du 29/11) ; corniches et voûtes rattachées à la roche.
- [ ] Lisibilité : héros, ennemis et télégraphes ressortent sur la roche peinte ; route A (ardoise bleue) assez contrastée ?
- [ ] Carrefour et Repaire creusés : fond de caverne agréable, rien ne gêne le combat.
- [ ] Repaire : difficulté des chefs (les bots y perdent ~2× plus de PV qu'au Repaire classique contre les Crêtes).
- [ ] Temps de chargement à l'entrée d'un secteur dans le navigateur (gênant ou non ?).
- [ ] Optionnel (PC, coop) : héberger avec le terrain creusé ; l'invité doit voir la même carte.

## Manette PS5 (30/11/2026)
Noms PlayStation affichés automatiquement quand une manette Sony est détectée (Options > « Noms des boutons de manette » pour forcer).
- [ ] PC (USB et Bluetooth) : manette reconnue, tous les boutons répondent, invites « Croix / Carré / L1 / Options ».
- [ ] Navigateur (Chrome ou Edge, puis Firefox) : manette reconnue après un premier appui, mêmes boutons.
- [ ] Menus entièrement navigables à la manette (menu, options, commandes, pause, bilan).
