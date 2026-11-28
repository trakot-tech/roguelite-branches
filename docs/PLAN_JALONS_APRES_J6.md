# Réévaluation du plan des jalons après J6 (2026-11-21)

Base : plan J0 (`00_AUDIT_ET_PLAN_JALON0.md`, renuméroté le 2026-11-20), lots du cahier (`05`), critères de
livraison de la première version (`01` §fin, `05` §5). **Aucun nouveau jalon n'est commencé.**

## 1. Ce qui est réellement terminé (validé techniquement, essais humains en attente)
| Jalon / lot | Contenu livré | Preuves automatiques |
|---|---|---|
| J1 (lot 1) | Combat solo Sabreur / Mage, esquive, zone à recharge, télégraphes, ennemis de base, boss brouillon | suites J1-a/J1-b, équilibrage solo |
| J2 (lot 2) | Coop en ligne hôte/invité, PV individuels, réanimation risquée, déconnexion / reconnexion / perte de l'hôte | 4 scénarios à 2 instances |
| J3 (lot 3, part.) | Refuge à 2 sorties, routes A/B distinctes, convergence, repaire fixe, validateur d'accessibilité, transitions de groupe | suite J3, scénarios 5–8 |
| J4 (lots 2 + 4) | Prédiction de l'invité ; conflit causal des deux communautés, camp par premier engagement, mémoire durable | suites J4, scénarios 8–10, conflict_report |
| J5 (lots 3 + 5, part.) | Deux chefs alternatifs (camp adverse), terrain générique destructible, reliques 5 emplacements, techniques, butin individuel, synergies coop | suites J5, scénarios 11–14, chief_report |
| **J6 (lot 5 fin + lot 6 part.)** | Surnaturel (intro garantie A/B, phénomène réutilisable, cycles bornés imprévisibles) ; sauvegarde au refuge ; reprise après panne au début du dernier secteur ; issues distinctes ; **boucle complète** ; fermeture volontaire = abandon confirmé, pause ; deux camps accessibles depuis A et B | suites J6 + stabilisation, 12 boucles complètes, scénarios 15–17 |

**Ce qui était prévu pour J7 et est déjà fait (intégré à J6)** : introduction surnaturelle garantie sur toutes les
routes (T-01, T-08, T-10, R-14…R-16, G3), cycles bornés et non provocables (T-19, R-17 côté validateur), reconnexion
de l'invité dans une session reprise. **Reste du J7 initial** : le polissage (mise en scène, UX, sons, pixel art
final validé, accessibilité, performances sur matériel cible).

## 2. Ce qui manque encore pour la première version jouable du cahier
**Exigences [V] non couvertes**
- **Soins rares** (Q123A) : il n'existe AUCUNE source de soin en expédition (seulement la réanimation et la relève
  après victoire). Règles à définir ([O] : quantités, limites par combat).
- **Gains partiellement conservables après une défaite** (01 §8) : règles jamais définies ; aujourd'hui seuls les
  déblocages permanents (techniques) restent, tout objet d'expédition est perdu.
- **Ennemis capables d'aide mutuelle** (lot 1, Q146B) : les ennemis de base agissent seuls.
- **Profil par joueur** (03 §F) : un seul monde (celui de l'hôte) ; pas de profil propre à l'invité.
- **Présentation** (critère de livraison 9) : pixel art lisible — visuels toujours géométriques ; direction
  artistique, grille et animations non validées ; **aucun son**.
- **Accessibilité / contrôles** (lot 6) : pas de remappage, pas d'options (taille du texte, secousses, daltonisme).
- **Réseau réel** : LAN et Internet (NAT, latence réelle) jamais testés.

**À juger par des humains avant d'ajouter du contenu** (`TESTS_HUMAINS_RESTANTS.md`) : ressenti du combat, parité
Mage/Sabreur (écart ×1,45 face aux Crêtes chez les bots), difficulté des chefs en coop après correction, lisibilité
du phénomène, clarté du bilan, durée d'une expédition (50–130 s chez les bots), envie de recommencer.

**Reporté sur décision du joueur** : cycles surnaturels durables sur plusieurs expéditions (piste conservée).
**Hors V1 (cahier)** : régions 2+, autres paliers, boss final, successeurs de chefs, 4 joueurs, coop locale.

## 3. Prochain jalon pertinent (proposition, non commencé)
**J7 — « Version jouable par un humain » (polissage ciblé + exigences [V] manquantes à faible coût)**, dans cet ordre :
1. **Retour des essais humains** sur la version PC fournie (corriger d'abord ce qui bloque ou frustre).
2. **Soins rares** et **règle des gains partiels après défaite** — à faire arbitrer avant implémentation (propositions
   chiffrées [T]).
3. **Lisibilité et UX** : écran-titre/menu clair, options (volume, plein écran, taille du texte, remappage), bilan
   d'expédition plus lisible, indications minimales sans tutoriel envahissant.
4. **Sons placeholders** (impacts, télégraphes, affleurement) — sans direction sonore définitive.
5. **Aide mutuelle des ennemis de base** (comportement simple : couvrir un allié, encercler).
6. **Réseau réel** : session LAN puis Internet accompagnée.

En parallèle, mais avec **validation spécifique** : direction artistique (grille, silhouettes, animations) avant tout
pack de sprites définitifs.

Variante si les essais humains révèlent un problème de fond (ressenti du combat, parité, rythme) : un jalon
« J7 = corrections d'après essais » avant tout polissage.
