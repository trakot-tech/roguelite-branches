# Rapport final consolidé — J5 (chefs de faction, reliques et techniques, synergies)

Date : 2026-11-21 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J5_2026-11-21/`.
Rapports intermédiaires : `J5a_RAPPORT.md`, `J5b_RAPPORT.md` · Conceptions : `J5a_CONCEPTION_BOSS.md`,
`J5b_CONCEPTION_RELIQUES_TECHNIQUES.md`. **J6 non commencé.** Formes temporaires, aucun sprite définitif.

## 1. Fonctionnalités effectivement implémentées
**J5-a — chefs et repaire.** Deux chefs alternatifs du palier 1 (jamais enchaînés) : Chef du Puits
(lourd : martèlement + onde, pierres en cloche dont une exactement sur la cible, charge arrêtée au premier
obstacle, retournement lent) et Chef des Crêtes (mobile, feu : bond refusé sans zone sûre, braises
temporaires qui couvent puis brûlent et ne piègent jamais contre un mur, lance arrêtée par un pilier).
Occupant = chef du camp opposé à l'équipe (actes au carrefour), même repaire, détails selon l'occupant.
Défaite = retraite non canonique ; le chef revient ; « Palier 1 franchi (contenu provisoire) », jamais
victoire de run. Propriétés génériques : blocs fragiles (force d'impact), sol brûlant temporaire,
immunités et résistances d'élément. Conflit : un seul coup ne décide pas la bataille ; héros perché menacé
(assaillants qui grimpent, pierres des défenseurs). Prédiction réseau : cause des corrections résiduelles
trouvée (rejeu hors du pas de physique) → 0 à 1 correction à 0/50/100 ms.

**J5-b — reliques, techniques, progression temporaire.** Deux systèmes distincts : reliques (5 emplacements
[T], perdues au retour au refuge, butin par joueur sans correction de malchance, remplacement par choix
explicite + confirmation) et techniques (variantes de zone, catalogue permanent débloqué par la 1re défaite
de chaque chef, équipées pour l'expédition). Sept reliques + le Sceau, deux techniques, états génériques
(brûlure, givre, marque, entaille), garde-fous (coups secondaires sans redéclenchement, plafond d'effets).

**J5-c — synergies dans les deux sens.** Mage → Sabreur (marque → détonation) ; Sabreur → Mage (entaille →
éclats). Un héros ne déclenche jamais ses propres états, sauf **seul** avec le Sceau (×0,5) : le solo reste
complet, la coop ajoute des interactions exclusives.

## 2. Les trois défauts importants corrigés (et leurs tests)
| Défaut | Correction | Tests de non-régression (vrais coups des héros) |
|---|---|---|
| **A. Coups secondaires et factions** | Attribution fiable : auteur (`source_slot`) + action d'origine (`DamageInfo.origin`) sur tout coup secondaire. Contre une communauté, un coup indirect n'est accepté que si l'équipe l'a déjà engagée par un coup **direct** : un effet indirect ne choisit jamais le camp et ne blesse ni un camp neutre ni un allié. Un état n'est consommé, et un étourdissement appliqué, que si l'effet porte. | Éclats près des deux camps, équipe indécise, arbitrage actif : aucun dégât, rien compté, aucun camp. Après un vrai premier coup : un vrai écho touche l'adversaire, jamais l'allié. Tir ami réel + brûlure : aucun dégât indirect (témoin hostile brûlé). Même image direct/indirect (injection, signalée). Attribution lue sur le coup réellement reçu. |
| **B. Prison de givre** | Pose aussi la marque (synergie préservée) ; 8 dégâts ; résistance générique des chefs : gel 40 % (1,2 s au lieu de 3 s), ralenti atténué — un chef gelé attaque toujours. | Gel + marque + détonation du Sabreur ; chacun des deux chefs, en solo et en coop : gel ≤ 1,2 s et télégraphe qui va jusqu'au coup. |
| **C. Changement de héros** | Audit ci-dessous ; limité au refuge et à l'arène de test ; équipement incompatible retiré (ni transfert ni doublon) ; PV arrondis à la baisse ; recharges conservées en proportion ; offre tirée pour un autre héros refusée (et signalée) ; recalage franc de la prédiction de l'invité si son héros change. | Refus sur la route et au repaire, accord au refuge et en test ; filtrage de l'équipement ; aucune PV ni recharge gagnée ; piédestal refusé ; **réseau** : RPC de l'invité refusé en expédition, accepté au refuge. |

Défauts supplémentaires trouvés par les deux revues finales et corrigés : **ennemi pouvant mourir deux
fois** (victoire prématurée — bloquant) ; copie « vulnérable ×1,5 » qui effaçait les drapeaux des coups ;
Sceau qui volait la synergie du partenaire en coop ; Braise + Grimoire (réaction quasi à chaque trait →
délai 1,5 s par cible) ; Fer lesté sans effet réel (→ étourdissement bref des ennemis ordinaires) ; Pas de
vent qui supprimait l'onde à sauter ; Grimoire inutile contre un chef immunisé au feu en solo (→ réagit à la
marque du Mage, seul) ; écho trop favorable au trait (→ toutes les 6 touches) ; télégraphe du bond vers une
surface étroite (+0,15 s) ; refus de changement de héros par défaut dans un secteur inconnu. Deux preuves
de test invalides (physique ou arbitrage gelés) ont été **réécrites** pour reproduire réellement la mécanique.

## 3. Audit : changement de héros
Le cahier ne prévoit nulle part de changer de héros en expédition ; il range le héros dans l'état de run
(`03 §F run_state : héros, PV, builds`). Le journal (J1-b/J2) le classait « outil de test ». Votre préférence
est donc cohérente avec les décisions existantes et a été appliquée **sans créer de règle nouvelle** : choix
au refuge (avant le départ), conservé pendant l'expédition, libre dans l'arène de test. Statut [P] — à
confirmer si un futur écran de sélection des héros est conçu.

## 4. Tests réellement exécutés (version finale)
| Commande | Résultat |
|---|---|
| `test_runner.tscn` (hors réseau, passe finale) | **479 ok / 0 échec** (370 vérifications J1–J4 conservées + 109 vérifications J5 : J5-a, J5-b, J5-c et non-régression finale des défauts corrigés) |
| `bash tools/run_net_tests.sh` — **14 scénarios, deux vraies instances Godot** | **Tout passe** : coop (27), déconnexion/intrus/reconnexion (10), perte de l'hôte, plantage + reprise (7), routes A et B (6+6), divergence (4), latence 0/50/100 ms + 2 % avec/sans prédiction (6 passes), conflit (9) et conflit 100 ms + 5 % (9), **deux chefs** (10) et chefs 100 ms + 3 % (10), **butin + synergie + changement de héros par RPC** (6) et idem 100 ms + 2 % (6) |
| `chief_report.tscn` (vrais combats, bots, 6 graines) | **0 échec de critère** : Sabreur et Mage battent chaque chef 6/6 ; coop 4/4 (attention équilibrée) ; héros perché ou sur pilier menacé toutes les 2,7–3,5 s |
| `conflict_report.tscn` | 120 batailles, 0 échec de règle |
| `balance_report.tscn` (solo) | CONFORME (×1,01 ; ×1,10) |
| Captures | `docs/media_j5a/` (12, chefs) ; `docs/media_j5bc/` (6, piédestaux, panneau de remplacement, marque, détonation, éclats, Prison sur un chef) |

Mesures réseau : prédiction 0 correction (0 et 50 ms), 1 de 1,3 px (100 ms + 2 %) ; trafic ~350–390 kbit/s
pendant les combats de chefs, ~510–540 kbit/s pendant la bataille du carrefour ; instantané max ~3,9 Ko.

## 5. Problèmes encore ouverts (aucun bloquant connu)
**Importants (équilibrage, à juger en jeu)**
- La coop contre le Chef des Crêtes est rapide (15 s contre 26–38 s en solo, bots, synergies actives) :
  pas encore « sac à PV », mais possiblement trop facile ; piste [T] : PV coop ×1,55 pour ce chef.
- Le Mage met ×1,45 plus de temps que le Sabreur contre le Chef des Crêtes (bots, sans reliques).
- Combats de chefs mesurés par bots **sans reliques** : le cahier demande aussi des comparaisons avec
  reliques (non faites).
- Héros « qui ne fait qu'esquiver » sur un pilier face aux Crêtes : 64 dégâts en 30 s (bot) ; esquive parfaite
  humaine non démontrée (télégraphe allongé de 0,15 s sur surface étroite).
**Mineurs**
- Le gel des chefs n'est testé qu'en coop locale (pas via ENet) ; l'arbitrage « même image » est testé par
  injection contrôlée (signalée comme telle).
- Données statiques (blocs, décor du repaire) envoyées à 60 Hz ; `_leap_clock` non répliqué (bots côté
  invité seulement).
- Une communauté hostile par rancune (sans engagement) n'est pas touchée par les effets indirects (cohérent,
  documenté). L'invité dont le changement de héros est refusé ne reçoit pas de message.
- Sceau de coopération faible en solo (+~2 DPS) ; le panneau de remplacement chevauche la bannière.

## 6. Conclusions des deux revues finales
- **Gameplay/équilibrage** : aucun bloquant ; règles impératives respectées ; 7 importants (dont drapeaux
  effacés sur chef sonné, vol du Sceau en coop, Mage contre les Crêtes, Fer lesté, Prison, coop rapide,
  pilier) → les cinq premiers corrigés, les deux derniers documentés ci-dessus.
- **Architecture/réseau/tests** : 1 bloquant de jeu (double mort) + 2 preuves de test invalides → corrigés et
  réécrits ; importants (contrôle indirect, attribution non lue, échappatoire du piédestal, cadence mesurée par
  sa propre méta, vue de l'invité, changement de héros chez l'invité) → corrigés ; restants mineurs listés §5.

## 7. Validations humaines encore nécessaires
Les deux chefs avec chaque héros (lisibilité des télégraphes, équité, durée) ; coop contre les chefs
(intérêt, facilité) ; héros sur pilier face au Chef des Crêtes ; piédestaux et panneau de remplacement ;
intérêt réel des reliques et techniques ; synergies (découvertes sans tutoriel, signes lisibles) ; solo
complet sans synergies ; réseau réel (LAN puis Internet). Liste détaillée : `TESTS_HUMAINS_RESTANTS.md`.
