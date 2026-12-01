# Recette candidate

Commit **`41b818522c783049d21b0dcceeec48d357dc4856`**

Sources acceptées (0) · aucune
Sources d’un autre commit écartées · 0

Chaque ligne rapporte un résultat observé de portée limitée à l’assertion citée.
Un tiret indique une donnée absente. La matrice ne prononce aucun verdict global.
Priorités et suites humaines dans le [rapport](RECETTE_RAPPORT.md).

## T-01

Action · Nouvelle sauvegarde, premier départ

Attendu · Région 1 imposée ; aucun cycle surnaturel actif ; conflit visible sans dialogue de choix

Aucune preuve fournie pour ce commit.

## T-02

Action · Premier conflit, joueurs n'attaquent personne

Attendu · Assaillants remportent le pillage ; chef des défenseurs devient boss adverse selon règle d'engagement

Aucune preuve fournie pour ce commit.

## T-03

Action · Joueurs attaquent assaillants

Attendu · Alignement défenseurs, chef assaillants comme boss, indépendamment du résultat final du pillage

Aucune preuve fournie pour ce commit.

## T-04

Action · Joueurs attaquent défenseurs

Attendu · Alignement assaillants, chef défenseurs comme boss

Aucune preuve fournie pour ce commit.

## T-05

Action · Joueurs attaquent assaillants puis fuient

Attendu · Camp engagé reste défenseurs ; si les assaillants gagnent quand même, ce résultat n'efface pas la mémoire de l'agression

Aucune preuve fournie pour ce commit.

## T-06

Action · Deux joueurs attaquent quasi simultanément factions opposées

Attendu · Arbitrage déterministe de l'hôte, un seul camp et un seul boss, actions physiques cohérentes

Aucune preuve fournie pour ce commit.

## T-07

Action · Attaques d'un boss contre obstacle résistant/faible

Attendu · Bris suivant propriétés d'impact/résistance ; aucune entrée impossible après destruction

Aucune preuve fournie pour ce commit.

## T-08

Action · Défaite avant premier boss, nouveau départ

Attendu · Pas de manifestation surnaturelle prématurée ; échec comptabilisé séparément

Aucune preuve fournie pour ce commit.

## T-09

Action · Premier boss battu, version limitée

Attendu · Activation retour refuge ; `palier franchi` oui ; `expédition complète réussie` non

Aucune preuve fournie pour ce commit.

## T-10

Action · Première victoire de palier puis prochain départ

Attendu · Manifestation d'introduction garantie sur route, indépendamment du camp/boss choisi

Aucune preuve fournie pour ce commit.

## T-11

Action · Nouvelle expédition après première victoire

Attendu · Nouveau conflit entre factions avec états de ressources/relations et chefs réutilisables

Aucune preuve fournie pour ce commit.

## T-12

Action · Le survivant tue le boss après mort de son partenaire

Attendu · Victoire et récompenses collectives complètes, sans double attribution ni bonus caché

Aucune preuve fournie pour ce commit.

## T-13

Action · Solo Sabreur / solo Mage

Attendu · Chacun peut atteindre et vaincre l'un ou l'autre boss et franchir tous obstacles essentiels

Aucune preuve fournie pour ce commit.

## T-14

Action · Récompense RNG et cinq slots pleins

Attendu · Aucun antimalchance ; remplacement uniquement volontaire ; ancien objet effectivement supprimé

Aucune preuve fournie pour ce commit.

## T-15

Action · Coopération à deux, combo élémentaire et attaques simultanées

Attendu · Réaction identique sur hôte/invité ; pas de cascade infinie ni divergence de dégâts

Aucune preuve fournie pour ce commit.

## T-16

Action · Perte temporaire de connexion de l'invité

Attendu · Reconnexion à la session active et récupération identité/inventaire cohérents

Aucune preuve fournie pour ce commit.

## T-17

Action · Crash hôte pendant un secteur

Attendu · Reprise au début du dernier secteur sauvegardé ; pas d'objets du futur ni de progression dupliquée

Aucune preuve fournie pour ce commit.

## T-18

Action · Fin de run et nouveau départ

Attendu · Destructions ordinaires restaurées ; mémoire et conséquences majeures du conflit conservées

Aucune preuve fournie pour ce commit.

## T-19

Action · Cycle régional tardif modifie routes/ennemis

Attendu · Ne rend pas le boss ou la conclusion de palier inaccessibles ; ne peut pas être provoqué volontairement

Aucune preuve fournie pour ce commit.

## T-20

Action · Boss avec VFX intenses en coop

Attendu · Silhouettes, PV, esquives et télégraphes lisibles ; performance conforme à la cible matériel à décider

Aucune preuve fournie pour ce commit.

## R-01

Action · Nouvelle sauvegarde, joueur au refuge

Attendu · Plusieurs directions de départ possibles ; **deux itinéraires jouables distincts [P]** ; aucune route ne quitte prématurément la région 1.

Aucune preuve fournie pour ce commit.

## R-02

Action · Prendre route A depuis refuge

Attendu · Rencontres et/ou contraintes propres à A ; retour local possible ; progression jusqu'au conflit.

Aucune preuve fournie pour ce commit.

## R-03

Action · Prendre route B depuis refuge

Attendu · Contenu matériellement différent de A ; progression jusqu'au même conflit.

Aucune preuve fournie pour ce commit.

## R-04

Action · Première expédition, route A

Attendu · Conflit rencontré sans choix dialogué et sans surnaturel.

Aucune preuve fournie pour ce commit.

## R-05

Action · Première expédition, route B

Attendu · Même garantie que R-04 ; pas de contournement via branche.

Aucune preuve fournie pour ce commit.

## R-06

Action · Route A/B, aucune intervention

Attendu · Assaillants gagnent la bataille ; héros favorisent les assaillants ; boss choisi = chef des défenseurs.

Aucune preuve fournie pour ce commit.

## R-07

Action · Route A/B, première attaque sur assaillants

Attendu · Héros soutiennent défenseurs ; boss = chef des assaillants même si pillage gagne après retraite.

Aucune preuve fournie pour ce commit.

## R-08

Action · Route A/B, première attaque sur défenseurs

Attendu · Héros soutiennent assaillants ; boss = chef des défenseurs.

Aucune preuve fournie pour ce commit.

## R-09

Action · Coop : joueurs tentent des sorties différentes

Attendu · Aucune divergence de `RunGraph` ; pas de fantôme, joueur perdu ou duplication ; résolution d'équipe déterministe.

Aucune preuve fournie pour ce commit.

## R-10

Action · Coop : joueur explore détour, partenaire près de sortie

Attendu · Regroupement/transition non frustrants ; aucun téléportage incontrôlé ; état persistant partagé.

Aucune preuve fournie pour ce commit.

## R-11

Action · Collision d'attaque boss avec obstacle

Attendu · Destruction selon impact/résistance ; l'effet ne verrouille pas l'unique sortie.

Aucune preuve fournie pour ce commit.

## R-12

Action · Terrain détruit, nouvelle expédition

Attendu · Destruction ordinaire remise à zéro ; relations et événements persistants conservés.

Aucune preuve fournie pour ce commit.

## R-13

Action · Première victoire du boss de palier (A ou B)

Attendu · `tier_boss_defeated=true`, retour de fin de contenu V1 ; `expedition_completed=false`.

Aucune preuve fournie pour ce commit.

## R-14

Action · Nouveau départ après première victoire de palier, route A

Attendu · Manifestation surnaturelle d'introduction vue une fois sur A ; pas de cycle manipulé.

Aucune preuve fournie pour ce commit.

## R-15

Action · Même cas, nouvelle sauvegarde test, route B

Attendu · Manifestation surnaturelle d'introduction vue une fois sur B ; même loi, route distincte.

Aucune preuve fournie pour ce commit.

## R-16

Action · Aucune victoire du premier boss, enchaîner défaites

Attendu · Ne pas déclencher prématurément la première manifestation.

Aucune preuve fournie pour ce commit.

## R-17

Action · Routes modifiées par événement/cycle ultérieur

Attendu · Un chemin valide vers palier reste possible ; pas de secret facultatif requis pour solo.

Aucune preuve fournie pour ce commit.

## R-18

Action · Crash hôte en secteur après choix de route

Attendu · Reprise au début dernier secteur avec route, état, loot et progression cohérents ; pas de duplication.

Aucune preuve fournie pour ce commit.

## R-19

Action · Client rejoint/rejoint après coupure

Attendu · Même carte/secteur/route/boss/événements, inventaires propres à chacun.

Aucune preuve fournie pour ce commit.

## R-20

Action · Choix d'un détour à haut risque

Attendu · Différence observable de risque/découverte ; aucun avantage garanti sur la RNG des reliques.

Aucune preuve fournie pour ce commit.

## R-21

Action · Jeu étendu (test futur, pas V1)

Attendu · Boss palier 1 ouvre le palier suivant, pas le refuge comme conclusion définitive.

Hors V1.

## R-22

Action · Jeu étendu (test futur)

Attendu · Seul vrai boss final déclare `expedition_completed=true`.

Hors V1.

## R-23

Action · Vérification originale

Attendu · Aucun nom, carte, disposition de secteurs, sprite ou interface provenant d'Absolum ou de l'ancien jeu de l'utilisateur.

Inventaire disponible. Contrôle d’originalité à effectuer.

[Inventaire de provenance](PROVENANCE_VISUELS.md)
