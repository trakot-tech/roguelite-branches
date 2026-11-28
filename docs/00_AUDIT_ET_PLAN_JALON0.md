# Jalon 0 — Audit factuel, traçabilité et plan (premier échange Claude Code)

Date : 2026-11-20. Référence : `docs/cahier/` (copie intégrale du dossier CAHIER_GODOT_ROGUELITE_BRANCHES_V1, lu dans l'ordre de `00_LIRE_EN_PREMIER.md`).
Statuts : [V] validé · [P] proposé · [T] à tester · [O] ouvert. Rien de ce document n'est [V] s'il n'est pas déjà [V] dans le cahier.

---

## 1. État factuel du projet

**Aucun dépôt du roguelite n'existe.** Constat sur `<dossier local du PC>\` :

| Élément | Constat |
|---|---|
| Projet roguelite | **Absent.** Aucun `project.godot` correspondant (ni Sabreur, ni Mage, ni refuge, ni factions). |
| Projets Godot présents | `heritage-1.0` (« HERITAGE 1.0 »), `teste` (« L'Héritage de la MI »), `nightclub-tycoon` + ~17 sauvegardes, `nightclub-empire`, `lumen-garden`, `pet-rescue-sort`, `tiny-worlds`. Tous hors périmètre. |
| Réutilisation | **Interdite** par le cahier (01 §1, 08 §C, R-23) : aucun asset, nom, lore, résolution (ex. 640×360) ni code d'un ancien projet. Aucun de ces projets n'a été ouvert au-delà de leur `config/name`. |
| Moteur | Godot **4.7.2.stable.official** disponible (binaire officiel Windows), vérifié par `--version`. Pas sur le PATH. |
| Versioning | Pas de Git dans le dossier racine (et CLAUDE.md : ne pas l'installer d'office). Rien à sauvegarder puisque rien n'existe ; la convention locale de copies `…_sauvegarde_avant_<jalon>_<date>/` sera appliquée avant chaque jalon. |
| Assets | Aucun. Le cahier n'en fournit aucun (04 §7). |
| Ce qui a été créé | Uniquement `roguelite-branches/docs/` (ce fichier + copie du cahier). **Aucun code, aucune scène, aucun `project.godot`.** |

Conclusion : on part d'une feuille blanche ; le jalon 0 « preuve que Godot ouvre le projet sans erreur » s'appliquera au squelette créé au jalon 1.

---

## 2. Matrice de traçabilité exigences ↔ composants envisagés ↔ tests

Les chemins sont **[P]** (noms conceptuels du cahier 03 §H, à confirmer à l'implémentation). Racine envisagée : `res://` = `roguelite-branches/`.

| # | Exigence (source) | Statut | Composants / scènes envisagés [P] | Tests |
|---|---|---|---|---|
| E1 | Sabreur katana : combo, zone à CD, dash, attaque aérienne (01 §4) | V / kit P | `scenes/heroes/hero.tscn`, `scripts/heroes/hero_controller.gd`, `data/heroes/sabreur.tres` | T-13, proto combat J1 |
| E2 | Mage grimoire : projectile, zone à CD, esquive magique, pas de mana pénalisant, mobile (01 §4) | V | même contrôleur + `data/heroes/mage.tres`, `scripts/combat/projectile.gd` | T-13, parité J1 |
| E3 | Modèle générique de capacité (déclencheur, hitbox, impact, élément, CD) (03 §E) | P | `scripts/combat/ability.gd` (Resource), `hitbox.gd`, `hurtbox.gd`, `damage_info.gd` | T-15 (plus tard) |
| E4 | Clavier + manette, actions communes (06 §4) | V / mapping P | InputMap : `move_*`, `jump`, `dodge`, `attack`, `zone`, `interact` | J1 manuel |
| E5 | Ennemi pédagogique + boss brouillon télégraphié (05 Lot 1) | P | `scenes/enemies/grunt.tscn`, `scenes/bosses/boss_draft.tscn` | J1, T-20 |
| E6 | Refuge = 1er embranchement, 2 sorties physiques, région 1 imposée (09 §3) | V / forme P | `scenes/refuge/refuge.tscn`, `scripts/run/route_gate.gd` | R-01…R-03, G0 |
| E7 | Graphe de secteurs orienté avant, convergence conflit, repaire fixe (09 §3-5) | P | `scripts/run/run_graph.gd` + `data/run/region1_graph.tres`, `sector_instance.gd`, `run_progress.gd` | G0, G1, R-05, validateur d'accessibilité |
| E8 | Conflit : assaillants gagnent sans intervention ; 1er acte hostile fixe le camp ; issue ≠ camp (03 §B) | V | `scripts/factions/encounter_director.gd`, `faction_state.gd`, `faction_memory.gd` | T-02…T-06, R-06…R-08, G2 |
| E9 | Boss = chef du camp **opposé**, jamais `owner_of(repaire)` (03 §B5) | V | `run_progress.boss_candidate()` | T-02…T-04, G2 |
| E10 | Destruction d'obstacles par propriétés génériques impact/résistance (01 §7) | V / P | `scripts/world/destructible.gd` | T-07, R-11 |
| E11 | Compteurs distincts : `tier_boss_defeats`, `completed_expeditions`, `prototype_content_end`, `supernatural_intro_seen` (03 §A) | P (imposé par V) | `scripts/persistence/world_state.gd` | T-09, R-13, R-22 |
| E12 | Pas de surnaturel en run 1 ; intro garantie à l'expédition suivant la 1re victoire, sur **toutes** les routes (09 §7) | V | `scripts/world/supernatural_intro.gd` + nœud commun ou équivalent par route | T-01, T-08, T-10, R-14…R-16, G3 |
| E13 | Reliques 5 slots, RNG sans pity, remplacement volontaire confirmé (01 §5) | V / 5 = T | `scripts/relics/relic_inventory.gd`, `data/relics/*.tres` | T-14, R-20 |
| E14 | Coop online 2 joueurs, hôte autoritaire, transitions de groupe (03 §F, §H) | V / méthode O | `scripts/net/session.gd`, `travel_coordinator.gd` | T-06, T-12, T-15, T-16, R-09, R-10, G4 |
| E15 | Sauvegarde au refuge, snapshot technique à l'entrée de secteur, pas de duplication (01 §8) | V / T | `scripts/persistence/profile.gd`, `run_state.gd`, `recovery_snapshot.gd` | T-17, T-18, R-12, R-18, R-19, G5 |
| E16 | Fin de contenu V1 = retour refuge **sans** « run réussie » (01 §2.6) | V | `run_progress` + UI de retour | T-09, R-13 |
| E17 | Lisibilité pixel art, télégraphes prioritaires (06) | V / résolution O | `ui/`, bible d'assets | T-20 |
| E18 | Originalité (aucune copie Absolum / ancien jeu) | V | revue | R-23 |

Outillage de test [P] : `tests/test_runner.tscn` lancé en headless (`--headless --path . res://tests/test_runner.tscn`, code de sortie 0 = OK), comme les autres projets du poste ; tests logiques purs (graphe, conflit, compteurs) d'abord, scénarios de jeu ensuite.

---

## 3. Plan incrémental (ordre imposé par 10 §« Ordre impératif »)

| Jalon | Contenu | Critère d'acceptation | Tests réels attendus |
|---|---|---|---|
| **J0** (fait) | Audit, traçabilité, plan | Ce document | — |
| **J1** | Squelette Godot 4.7 + prototype combat **solo** : Sabreur + Mage, 1 ennemi, 1 boss brouillon télégraphié, arène de test, clavier/manette. Graphismes **placeholders géométriques** (pas de sprite). | Les deux héros battent l'ennemi et le boss brouillon dans l'arène ; Mage non contraint à l'immobilité ; aucune erreur d'import ; tests unitaires capacités/CD/dégâts verts. | Import headless, test_runner headless, lancement réel + capture. Ressenti = validation **par toi** (non automatisable). |
| **J2** *(ex-J5, avancé le 2026-11-20)* | Coop en ligne 2 joueurs, hôte autoritaire : connexion hôte/invité, deux héros indépendants, PV individuels, mise à terre et réanimation risquée, ennemis synchronisés, victoire collective d'un survivant, crédit de victoire par joueur (fondation des récompenses individuelles), déconnexion/reconnexion de l'invité, perte de l'hôte gérée proprement. Solo intact. | T-12, T-16 ; tests à deux **vraies instances Godot** (loopback) : déplacements et attaques simultanés, dégâts, mort, réanimation, déconnexions | 2 instances locales en loopback |
| J3 *(ex-J2)* | Graphe : refuge à 2 sorties, routes A/B différenciées (≥1 différence de gameplay), convergence, repaire fixe ; validateur d'accessibilité ; transitions de secteur **solo et coop** (regroupement, itinéraire commun arbitré par l'hôte) | G0, G4 ; R-01…R-03, R-09, R-10 ; validateur refuse un graphe sans chemin vers `boss_site` | Tests logiques graphe + parcours A et B + transitions à 2 instances |
| J4 *(ex-J3)* | **Sous-lot réseau (ajouté le 2026-11-20)** : prédiction locale des déplacements de l'invité + réconciliation. Conflit causal + boss adverse (préparé, boss réels en J5) + mémoire, solo et coop (attaques simultanées sur factions opposées arbitrées par l'hôte) | T-02…T-06, R-06…R-08, G2 | Tests logiques EncounterDirector + scénarios scriptés + 2 instances |
| J5 *(ex-J4)* | Deux boss réels, destruction générique, reliques 5 slots, butin individuel, synergies coop Sabreur–Mage, compteurs de progression | T-07, T-09, T-13, T-14, T-15, R-11, R-13 | idem |
| J6 | Sauvegarde refuge, snapshot secteur, reprise hôte, non-régression auto | T-17, T-18, R-12, R-18, R-19, G5 | — |
| J7 | Intro surnaturelle garantie, cycles bornés, polissage | T-01, T-08, T-10, T-19, R-14…R-17, G3 | — |

Note d'architecture [P] : dès J1, les états de gameplay passent par des données sérialisables (ID, dictionnaires) et un point unique « autorité » (en solo = local). **Réorganisation du 2026-11-20 (décision du joueur)** : la coop passe de J5 à J2 pour éprouver le réseau tant que le projet est simple ; aucun contenu du plan n'est supprimé, seuls les jalons sont renumérotés (voir `JOURNAL_DECISIONS.md`). Les volets coop qui dépendent de systèmes ultérieurs (transitions de routes, factions, synergies/reliques, sauvegarde/reprise de l'hôte) restent dans leurs jalons.

### Risques P0

1. **Réseau tardif** : un combat solo écrit sans notion d'autorité devra être réécrit → atténuation ci-dessus ; test 2 instances dès J5 au plus tard.
2. **Routes décoratives** (12 §1) : A/B doivent différer en rencontre/risque/détour, vérifié en J2.
3. **Contournement du conflit/boss** : validateur de graphe automatisé dès J2.
4. **Fausse victoire finale** : compteurs séparés + test T-09/R-13 dès J4.
5. **Intro surnaturelle manquée sur une route** : nœud logique commun aux deux routes, test R-14/R-15.
6. **Parité Sabreur/Mage** non démontrable automatiquement : nécessite tes sessions de jeu ; je fournirai une arène de comparaison et des métriques (temps de kill, dégâts subis).
7. **Pixel art** : sans résolution/grille validées, aucun sprite produit ; placeholders seulement.
8. **Périmètre** : régions 2+, boss final, successeurs, 4 joueurs, coop locale = hors V1.

---

## 4. Première tâche ciblée et testable (proposée, non démarrée)

**J1-a — Squelette + contrôleur de héros solo.**
- Créer `roguelite-branches/project.godot` (Godot 4.7, rendu Compatibilité, filtre texture *Nearest* pour le pixel art).
- ~~Résolution 480×270~~ → **remplacée le 2026-11-20 par 640×360 [V]** (décision du joueur, voir `JOURNAL_DECISIONS.md`).
- InputMap clavier + manette (E4).
- `hero_controller.gd` commun (course, saut, dash/esquive) paramétré par une Resource héros ; Sabreur : combo 3 coups + coupe de zone à CD ; Mage : projectile + zone à CD + esquive magique. Valeurs **[T]**.
- Arène de test plate + plateformes, un mannequin d'entraînement.
- **Vérifications** : `--headless --import` sans erreur ; `tests/test_runner.tscn` (CD, application des dégâts, i-frames d'esquive) ; lancement réel avec capture.
- **Hors tâche** : ennemi IA, boss, réseau, graphe (J1-b, J1-c, puis J2).

---

## 5. Décisions ouvertes réellement bloquantes (courtes)

Aucune ne bloque J1 si les choix provisoires ci-dessus sont acceptés. À confirmer seulement :
1. **Emplacement / nom de dossier** : `project godot/roguelite-branches/` (nom neutre, le titre du jeu reste [O]).
2. **Résolution provisoire 480×270** pour le prototype (réversible).
3. Feu vert pour démarrer **J1-a**.

Non bloquants maintenant (traités plus tard, ne pas trancher en cachette) : méthode de connexion online (J5), ressource du conflit (J3, placeholder « réserve d'eau » [P]), nombre de slots (5 [T]), carte consultable, règles de vote coop, noms/DA.
