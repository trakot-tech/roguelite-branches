# Blocage de la Descente des Puits

**Diagnostic. La navigation du robot est en défaut.** Les données de la carte ne montrent aucun poste obligatoire inaccessible ni de verrou indépendant du combat. La vérification locale porte sur la géométrie et les règles. La réussite en jeu après correction reste à confirmer par la fumée Linux et Web.

## Graine 51803

À la première expédition, `SectorBuilder.draw_puits_descent` demande à `MapPool` la carte `a1_17`. `BiomeLayout` conserve sa grille et ses collisions, reprend l’arrivée en (44, 264) et place la porte vers l’Antre en (2284, −536). La graine impaire ne crée pas de salle secrète. La graine 2, qui réussissait la fumée, tire `a1_26` à la première expédition.

Les quatre postes de base de `a1_17` sont (1596, 16), (1236, 264), (788, 40) et (2132, −536). Aucun lanceur. La faune peut remplacer un fantassin par trois rats ou deux chauves-souris. Le contrôle a porté sur les 48 cartes et leurs graphes précalculés. L’arrivée rejoint chaque poste par des mouvements tolérants et chaque poste rejoint la porte. Deux décalages de rats commencent au-dessus d’une chute de 96 px sur `a1_27` et `a1_34`. Les appuis où ils retombent restent accessibles et reliés à la porte. La Descente publique reçoit le décompte des ennemis réellement instanciés. La dernière défaite ouvre la porte et enregistre le nettoyage. Le détour par la Réserve ne modifie aucun de ces éléments.

Les robots s’arrêtent sur des appuis praticables (bandes 6 pour le Mage et 80 pour le Sabreur). Avec la porte verrouillée, le robot traitait les coordonnées instantanées de l’ennemi comme un appui. Un volant ou un ennemi en l’air peut donner une cible hors graphe. Le repli consistait alors à marcher horizontalement vers sa coordonnée, même avec du relief entre les deux. La sélection par seule proximité horizontale pouvait aussi privilégier un autre étage. Les anciens journaux donnent le nombre d’ennemis restants et la position du héros. L’espèce et les coordonnées de la cible au moment de l’arrêt restent inconnues.

## Correctif et vérifications

Le robot de la Descente choisit désormais un appui atteignable à portée, avec ligne de vue, et se replie sur le poste d’origine si nécessaire. Il tient compte de la distance verticale, vise en hauteur avec le Mage et utilise le saut et la frappe orientée du Sabreur contre les volants. La suite couvre les 48 cartes, les postes et les décalages de meute, ainsi que deux cibles synthétiques hors graphe depuis les positions relevées. Le décodage indépendant des cartes et des graphes en Python a confirmé ces relations et les appuis de combat testés.

La fumée indique la source de `memory_bytes`. Sous Linux, c’est le RSS du processus. Sous Chromium, c’est le tas JavaScript, qui exclut le tas WebAssembly. Le pic RSS Chromium, mesuré séparément par le lanceur, reste disponible comme mesure de l’empreinte totale du navigateur pendant le test. Une mesure indisponible est représentée par `null`. La CI contrôle la présence des mesures pour les parcours réussis. En cas d’échec dans la Descente, le JSON indique aussi l’identité du terrain ainsi que les positions et les postes des survivants.

Godot n’a pas été lancé sur le serveur. La suite GDScript et le retour effectif au Refuge avec les deux héros, sur les deux exports, restent à vérifier en CI.

## Deuxième passage · 13 réussites sur 17

### Mage, graine 51803 · défaut du robot

Les trois échecs ont l’empreinte `7f0f0f9e66652477393af5299354ec3dbe50a707753a2c7f1b25fad67cab4ed9` de `a1_17`. Les neuf postes instanciés observés sur le Web correspondent à trois rats, deux chauves-souris, trois rats et un fantassin. Les quatre survivants Linux occupent des postes également présents sur le Web. Le détour n’explique aucun changement de terrain ou de composition. La graine fixe la génération. Le déplacement, le recul et les choix du robot dépendent de l’état du combat à chaque pas. Les journaux ne contiennent pas le premier pas où les trajectoires divergent. Le parcours Linux direct est passé, les deux parcours Web s’arrêtent au même endroit et Linux par la Réserve franchit ce premier groupe avant de bloquer plus loin.

- **Web, direct et Réserve.** À (601,53 ; 55,93), les pieds du rat le plus proche sont 16,00002 px plus haut. Le combat ordinaire du robot écarte une cible à plus de 16 px de hauteur. Sa branche de tir visé écarte aussi le rat, car son centre est à environ 3,5 px en hauteur de la bouche du Mage. La proximité d’un appui sélectionné et l’absence de tentative de tir expliquent « navigation » sans saut raté.
- **Linux, Réserve.** À (1457,61 ; 63,93), près du rat en (1480,60 ; 15,93), la ligne de vue entre la bouche et le centre du rat passe. Le projectile de rayon 4 px rencontre la corniche en (1480 ; 16). Le robot pouvait donc répéter « tir (visé) » sans toucher. Des appuis en hauteur à l’ouest offrent un tir dégagé.

Le robot du Mage emploie la même visée dans la Descente pour les tirs directs et pour chercher un appui. Il tient compte du changement d’orientation avant le tir, de la direction encodée par la commande et du rayon du projectile. Il écarte les appuis trop proches pour déclencher un déplacement et réutilise le suivi des PV pour cesser d’insister sur une cible. La nouvelle suite couvre les deux positions relevées. Le terrain et les appuis alternatifs ont été relus et contrôlés indépendamment en Python. Les chemins praticables, le passage du Mage Linux direct et les succès du Sabreur ne font apparaître aucun blocage de joueur.

### Sabreur, retour de la Réserve · défaut de reprise observé côté jeu Web

Les 18,38 s correspondent à l’arrivée au Cachot, avec l’entrée `from_reserve`, le coffre pris, 15 pièces et les PV intacts. Le premier JSON venait de l’arène en mémoire. Il ne prouvait aucune écriture. Au rechargement, le scénario a utilisé le bouton normal de reprise et le jeu a rouvert la Réserve à son arrivée (60 ; 264). Le dernier seuil disponible pour ce rechargement était donc celui de la Réserve.

Le chemin de jeu appelle bien `write_recovery` après le chargement du Cachot et la restauration des PV, avant de signaler la fin de la transition au robot. Le chemin de fichier est commun aux deux phases. Les anciennes traces ne donnent ni l’état du fichier principal ni l’usage éventuel du secours. Elles ne permettent pas de départager une écriture inaboutie dans `user://` et une persistance IndexedDB inaboutie. L’écriture vérifie désormais que le fichier final contient exactement le corps attendu, puis demande explicitement la synchronisation Web après le remplacement. Cette demande est asynchrone. [API Web de Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_javascriptbridge.html#class-javascriptbridge-method-force-fs-sync)

La nouvelle suite ouvre le coffre par son interaction, emprunte la porte de retour, relit le fichier principal puis relance le solo pour vérifier la position, les PV, les pièces, le coffre et l’identité du terrain. La fumée Chromium compare désormais le seuil relu par Godot, les octets du principal dans IndexedDB, puis l’état restauré après un rechargement réel. Ces contrôles distinguent une défaillance d’écriture, de persistance ou de restauration.

La syntaxe du lanceur Python et le diff ont été vérifiés. Godot n’a pas été lancé sur le serveur. Le verdict après correction sur les quatre cas reste à obtenir en CI.

## Troisième passage · 16 réussites sur 17

Le seul échec est le rechargement Web du Sabreur, graine 51803. Avant le rechargement, le principal de `user://` contenait `puits_cachot / from_reserve`, le coffre ouvert et 15 pièces. Son SHA-256 était `8782e577e99f52363d4804db54dae5bdd89449eb4fab9fed45ea334180066c91`. Après rechargement, le jeu a repris `puits_reserve / arrival`. Les 1,918 s de `reload_seconds` mesurent le rechargement et l’obtention du résultat, à partir de l’appel à `page.reload()`.

**Défaut avéré du robot.** Le prédicat `async` passé à `wait_for_function` renvoyait une promesse, que Playwright considérait immédiatement comme vraie. Même résolue à `false`, elle mettait fin à l’attente. Le robot pouvait donc recharger sans avoir observé le SHA-256 attendu dans IndexedDB. Le scénario utilise maintenant `page.evaluate` pour lire la valeur résolue et répète le contrôle jusqu’à avoir à la fois le bon SHA-256 dans IndexedDB et la confirmation du jeu. Le JSON conserve le résultat de ce contrôle et sa durée avant le rechargement. [Implémentation de Playwright](https://github.com/microsoft/playwright/blob/main/packages/playwright-core/src/server/frames.ts#L1496-L1534)

**Risque côté jeu.** Dans Godot 4.7.2, `force_fs_sync()` positionne un indicateur. Une prochaine itération démarre la synchronisation si aucune autre n’est en cours. Un départ de la page avant la fin peut donc ramener le joueur au seuil précédent. `SaveStore.read` lit le principal en premier et consulte le `.bak` seulement si le principal est inutilisable. Le secours ordinaire contient le principal précédent. Les traces ne distinguent pas un principal ancien d’un principal inutilisable suivi d’une lecture du secours. [Boucle Web de Godot 4.7.2](https://github.com/godotengine/godot/blob/4.7.2-stable/platform/web/os_web.cpp#L70-L85) · [Transaction IDBFS](https://github.com/emscripten-core/emscripten/blob/4.0.20/src/lib/libidbfs.js#L317-L336)

Le jeu attend de relire les octets exacts du nouveau principal dans une transaction IndexedDB terminée avant de journaliser le point comme écrit. Pendant l’attente, il demande au navigateur de confirmer la fermeture ou le rechargement de l’onglet. La protection dépend du navigateur et d’une interaction du joueur avec la page. Une fermeture forcée peut toujours interrompre la transaction. L’arène signale si la confirmation échoue ou n’arrive pas sous 10 s. Une nouvelle écriture remplace le contrôle précédent. La suite complémentaire vérifie la priorité du principal et le repli sur le secours. Le parcours de reprise réel reste à valider en CI Chromium.
