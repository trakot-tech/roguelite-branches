# Première expédition : retour du jour au Refuge

Candidat à relire par Claude, pas une intégration publique. Essai **solo uniquement** sous
`--expedition-cabane`, désactivé par défaut. Sauvegarde d’essai indépendante.

- Le puits du Refuge est l’entrée. Maintenir Haut sur la corde pour sortir des Puits.
  La paroi latérale droite est pleine et le haut débouche à ciel ouvert. Avant le
  changement de secteur, les Puits montrent déjà le vrai fond de forêt, le sentier,
  les racines et la façade. Les deux secteurs reprennent le même décor dans deux
  repères alignés. Le héros reste à la corde avec sa vitesse de montée ; la
  caméra poursuit le mouvement, sans fondu. Le loup et le nouveau nom de zone
  ne se révèlent qu’au premier appui. La version normale ne change pas.
- Le sol de la lisière, le tronc, la façade et le fond de forêt sont des éléments séparés.
  L'intérieur ne change pas. L'entrée extérieure est centrée sur la seule porte visible de la nouvelle maison ; le sentier reste praticable.
- HUD de l’essai solo : vie cadrée avec trace de perte, pictos de recharge distincts, cartouche de lieu trois secondes.
  Les invites contextuelles restent actives ; l'aide détaillée est disponible à la demande.
  Le HUD des autres modes reste celui du jeu.
- À la lisière : retour au Refuge à gauche derrière les racines, cabane en bord de sentier à
  droite, sol praticable au-delà. Seule cette lisière est dans l’essai, pas la grande Forêt.
- Rat dans les Puits, loup contournable en Forêt, Charognard réservé à la cabane. Le sonneur
  reste un sprite séparé. La cloche reste suspendue et son halo apparaît après le combat, à portée.
- Sonner déclenche l’aube, ouvre le sentier et permet le retour de jour. Parler à Vernelle
  remplace l’ancienne bannière. Pas de modification des boss régionaux.

Branche de travail privée : `bobby/qa-recette-17-fixes`.
Recette Godot 4.8 : le Sabreur va du Refuge au fond des Cloisons, remonte par
les galeries, grimpe à la corde, bat le Charognard, sonne et revient, sans
replacer le héros. Le montage visuel est distinct de ce test de combat.
Pas encore de traversée complète avec les deux autres héros, de recette coop
ni de CI distante. Ce candidat n’est pas à transmettre à Claude sans validation.


Finition : la caméra raccorde la corde sans masque au-dessus, avec poussière et son
au premier appui réel, un son à la prise de corde. Le loup de l’essai marque un
répit de 0,40 s après l’appui, annonce au sol puis reprend son IA normale ; ni ses
dégâts ni ses zones d’impact ne changent. La capture native contient le son, et la
recette vérifie l’émission unique des deux nouveaux signaux. Elle ne couvre pas
le mix de la cloche et de l’aube ni les performances sur d’autres machines.

La passe suivante ne change ni la caméra ni la physique de la corde. Le sous-sol
des deux rives se mêle au schiste sur une bande irrégulière d'environ 140 px ;
la tranche horizontale de la lisière ne coupe plus la roche au début de la montée.
Le relief et la frontière physique n'ont pas changé.

La façade approuvée conserve son volume et son éclairage. Seuls les pixels de
l'ouverture du seuil ont changé : le vantail est rabattu vers l’intérieur.
L'entrée reste volontaire, avec la touche d’interaction au même seuil.
Après la victoire, « Sonner la cloche » apparaît jusqu’à 3,5 s hors de portée.
À portée, le halo jaune et l’invite d’interaction prennent le relais.
La sonnerie éteint les invites ; l’aube, le retour et la sauvegarde restent inchangés.

Côté intérieur, le bord gauche présente un passage ouvert : jambage, lumière
de la forêt au seuil, invite « Sortie de la cabane » uniquement à pied tout près.
On continue à sortir en marchant ; ni la cloche ni les limites n’ont changé.

Vernelle explique le rôle de la cloche et la route par les Puits. L’ancienne
consigne permanente de départ a disparu du Refuge. Le jour est permanent à
partir de l’aube : aucune horloge n’est enregistrée dans le nouveau format.
Une ancienne sauvegarde valide de nuit après sonnerie recharge aussi de jour.
Les 12 plans de jour viennent du lot d’origine, même cadrage et mêmes
collisions ; les lanternes d’ornement se taisent, le feu de la forge reste.
Source : `7f1bff7f5c8e10edb19221a0cc319bd884ce4650`, lot
`handoff/2026-12-17/refuge-premiere-arrivee/art/jour_00..11.png`.

## Revue d’intégration EXP-01 (19 décembre)

Ce lot prépare la recette de l’ouverture normale de Branches, pas un écran de
sélection d’un essai. Le flag existant est **un outil de recette** : ce commit
ne remplace pas le démarrage ni la règle de sauvegarde proposée ci-dessous.
Claude pilote le report sur sa version et la coop ; aucun de ces changements
n’est validé par les tests isolés.

- Les trois suites figurent dans `tests/test_runner.gd` (parcours continu, état
  de la cloche, combat ciblé avec les trois héros). La preuve de combat en
  arène n’est pas une preuve de victoire dans la cabane.
- Le référentiel visuel indique l’origine des images de l’expédition et des
  plans du Refuge de jour. Le tintement est une synthèse reproductible sans
  échantillon tiers : `python3 tools/gen_expedition_cloche.py --check`.
- Exécuter également `python3 tools/gen_provenance_visuels.py --check`.
  La vérification d’inventaire et la recette Godot n’autorisent pas une
  publication automatique.

### Proposition pour la reprise des anciens mondes (à valider à l’intégration)

Un état explicite du monde de l’hôte indique si le jour a été rétabli.
Un monde créé par la nouvelle version démarre de nuit ; une sauvegarde
valide d’une ancienne version, avec progression confirmée par le monde ou
un point de reprise cohérent, ne rejoue ni l’introduction ni une récompense.
Un ancien profil sans progression de monde garde le départ normal de nuit.
Ne pas déduire le jour de l’XP globale d’un profil ni lire le fichier
d’essai pour migrer un vrai monde. Un état déjà enregistré prime toujours
sur les heuristiques. Vérifier deux profils distincts, reprise avant la
sonnerie et juste après, échec puis relance, reprise Web et reconnexion
invité pendant l’aube : le monde de l’hôte fait foi.
La sonnerie a lieu hors Refuge, alors que la sauvegarde « monde » est
normalement écrite au Refuge. Conserver une preuve durable de la sonnerie
dans la reprise avant le retour (ou une écriture atomique équivalente)
pour qu'une fermeture ou une mort à cet instant ne rétablisse pas la nuit.

### Poids du paquet de données Web

Mesure locale avec le préréglage Web, `--export-pack Web`, Godot
4.7.2.stable.official.ed1daf0bf, après réimport du tintement remplacé.
À projet identique, la présence des 21 fichiers image/son ajoute
2 344 740 octets au PCK (10 092 508 contre 7 747 768 octets), ou
2 329 771 octets après `gzip -nc` (9 711 001 contre 7 381 230).
Le témoin sans ces fichiers n'est pas jouable : c'est une mesure de coût
marginal, pas une comparaison entre deux versions publiables. HTML,
WASM, réseau, démarrage navigateur et export complet du SHA de Claude
ne sont pas mesurés ici.

### Recette locale 4.7.2

La traversée continue commence au Refuge et simule les commandes sans
déplacer artificiellement les héros. Les trois gagnent dans la vraie
cabane, sonnent manuellement, ressortent à gauche et enregistrent le jour.
Contacts / PV restants : Sabreur 6 / 89 ; Mage 20 / 100 ; Faucheuse 13 / 90.
La Faucheuse est testée avec un profil de recette dont le déblocage normal
est reproduit ; ce test ne la rend pas sélectionnable sur un profil neuf.
Les 850 pas de physique du premier segment sont un délai maximal du
pilote de test, pas une modification des vitesses ou du labyrinthe.
Le test d’état de la cloche couvre la réouverture de la sauvegarde isolée ;
ce n’est pas encore la validation d’un monde normal, du menu ou de la coop.
