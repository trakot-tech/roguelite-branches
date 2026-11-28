# Rapport intermédiaire J5-a — chefs de faction, repaire, intégration au conflit

Date : 2026-11-21 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J5_2026-11-21/`.
Conception : `docs/J5a_CONCEPTION_BOSS.md` (relue par un agent « conception de boss » avant codage).
Formes temporaires, aucun sprite définitif. Noms et éléments : provisoires [P]/[O].

## 1. Réalisé
**Deux chefs alternatifs du palier 1** (jamais enchaînés) — base commune `TierBoss` :
| | Chef du Puits (défenseurs) | Chef des Crêtes (assaillants) |
|---|---|---|
| Style | Lourd, lent, 760 PV, se retourne lentement (dos ouvert ~0,45 s) | Mobile, 640 PV, immunisé au feu |
| Attaques | Martèlement + onde au sol (à sauter ; 2 côtés en phase 2) ; Jet de pierres (une pierre exactement sur la cible, salve de 3/5 avec un trou ≥ 30 px contre un héros perché) ; Charge du bélier (s'arrête au premier obstacle : brise un pilier fragile, ou sonné 1,4 s et vulnérable ×1,5 contre un mur plein) | Bond ardent (sur la surface de la cible, plateformes comprises ; refusé s'il ne laisse pas d'endroit sûr ; second bond en phase 2/coop) ; Traînée de braises (≤ 200 px, sol brûlant 3 s / 4 s, qui couve 0,5 s avant de brûler, jamais posée jusqu'à un mur où le héros serait piégé ; 1 s de fenêtre après) ; Lance de feu (estoc long, arrêté par un pilier qui couvre — une fois) |
| Contre-jeu | Sauter l'onde, frapper dans le dos, attirer la charge contre un mur, se mettre en hauteur (il lance alors des pierres) | Quitter la marque, frapper à la réception, jouer en hauteur pendant les braises, se cacher derrière un pilier contre la lance |

Communs : télégraphes ≥ 0,7 s, délai ≥ 0,5 s entre attaques en toutes conditions, pas de nouvelle
attaque tant que ses ondes/pierres volent, attention partagée en coop (cible la moins visée), PV ×1,4
seulement en coop (recalculés si l'invité part ou revient), fenêtre coop (chef sonné vulnérable).
**Défaite non canonique** : le chef met un genou à terre et « bat en retraite » ; « Palier 1 franchi
(contenu provisoire) », retour au refuge ouvert, jamais victoire de run ; défaite mémorisée par chef
dans le monde (sa communauté perd un peu de force) ; **le même chef revient** aux expéditions suivantes.

**Repaire** : même lieu ; occupant = chef du camp **opposé** à l'équipe (actes au carrefour), jamais
« qui tient le territoire » ; détails selon l'occupant (étendards, jarres = eau réelle de sa communauté) ;
plateforme haute atteignable au saut par les deux héros, 2 piliers fragiles sautables, 1 caisse.

**Propriétés génériques du terrain** (pas réservées aux chefs) : blocs fragiles à résistance
(`Combat.impact` ; les zones des héros brisent la caisse de résistance 1) ; sol brûlant temporaire
(même système que les ronces, élément, délai d'allumage, immunités `element_immunities`) ; recul des
dangers de sol vers l'extérieur (défaut pré-existant corrigé : on était repoussé DANS les ronces).

**Points à surveiller demandés** :
- *Un coup ≠ victoire* : un seul coup engage l'équipe mais ne décide pas la bataille (test : camp
  défenseurs, assaillants vainqueurs). Les combattants ne poursuivent un héros que s'il est proche ou
  vient de les frapper (un coup ne détourne plus toute la troupe).
- *Héros perché* : les assaillants (mobiles) sautent vers lui ; les défenseurs lancent une pierre en
  cloche télégraphiée. Identités conservées, un seul rôle à distance.
- *Corrections résiduelles de la prédiction (7–10 px)* : **cause trouvée et corrigée**. (1) la mesure
  recomptait le lissage en cours ; (2) surtout, la réconciliation rejouait la physique **hors du pas de
  physique** (dans le gestionnaire réseau). Réconciliation désormais différée dans le pas de physique :
  **0 correction à 0 et 50 ms, 1 seule (1,3 px) à 100 ms + 2 % de pertes** (deux vraies instances).
- *Trafic des chefs* : ~340–380 kbit/s, instantané max ~2,6 Ko (moins que la bataille du carrefour).

## 2. Tests exécutés
| Commande | Résultat |
|---|---|
| `test_runner.tscn` (hors réseau) | **412 ok / 0 échec** (370 existants conservés + 42 J5-a) |
| `chief_report.tscn` (vrais combats, bots, 6 graines) → `docs/J5a_COMBATS_CHEFS.md` | **0 échec de critère** : chaque héros bat chaque chef 6/6 ; durées Sabreur/Mage ×1,07 (Puits) et ×1,45 (Crêtes) ; coop 4/4 et attention équilibrée ; héros perché ou sur un pilier menacé toutes les 2,7–3,5 s (comptage strict) |
| `conflict_report.tscn` | 120 batailles, 0 échec de règle (sans intervention, assaillants vainqueurs) |
| `balance_report.tscn` (solo, boss provisoire) | CONFORME, inchangé (×1,01 ; ×1,10) |
| Deux vraies instances (12 scénarios) | 10 scénarios J2–J4 : tout passe ; chefs : vaincus à deux, piliers/décor/sol brûlant répliqués ; critères affinés après revue puis repassés : voir rapport final J5 |
| `chief_shots.tscn` | 12 captures `docs/media_j5a/` |

## 3. Défauts trouvés et corrigés pendant J5-a
Bond + sol brûlant pouvant forcer un coup ; plateforme haute réservée au Mage ; Sabreur pénalisé par la
traînée (chef abrité dans ses braises, braises posées sous le héros) ; chef des Crêtes **inerte** face à un
héros sur une plateforme étroite (anti-répétition) ; héros acculé piégé dans le feu ; **charge partant dans
le mauvais sens** (retournement appliqué avant le calcul) ; attention coop figée après un étourdissement ;
chef vaincu dessiné debout ; ronces repoussant vers l'intérieur ; bot de test qui reculait dans les ronces ;
**blocs fragiles sans collision chez l'invité** (corps désactivé) ; pierres ne visant jamais un héros perché
immobile ; bond pouvant passer sous le sol ; mode coop figé ; bonus partagé entre cibles ; tests trop
généreux (mesure de pression, chemin de réconciliation non exercé).

## 4. Revues spécialisées
- *Conception de boss* (avant codage) : 2 bloquants + 6 importants → tous intégrés (voir conception).
- *Architecture/réseau/équité* (après codage) : 1 bloquant + 4 importants → tous corrigés et couverts par
  des tests ; mineurs corrigés sauf : données statiques (blocs, décor) envoyées à 60 Hz (coût faible,
  piste : méta-données) ; `_leap_clock` non répliqué (seuls les bots côté invité).

## 5. Limites / validations humaines
Ressenti, lisibilité et difficulté réelle des deux chefs ; durée des télégraphes ; intérêt de la coop ;
lisibilité des braises qui couvent ; clarté de la retraite. Bots ≠ humains. Latence simulée ≠ Internet.
