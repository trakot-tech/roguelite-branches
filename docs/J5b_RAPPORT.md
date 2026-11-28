# Rapport intermédiaire J5-b — reliques, techniques, progression temporaire

Date : 2026-11-21 · Conception : `docs/J5b_CONCEPTION_RELIQUES_TECHNIQUES.md`. Formes temporaires.

## 1. Réalisé
- **Deux systèmes distincts.** *Reliques* (`RelicDefs`, `Loadout`, `RelicEffects`) : passives ou
  conditionnelles, **5 emplacements [T]** par héros, perdues au retour au refuge. *Techniques*
  (`TechniqueDefs`) : variantes de la capacité de zone ; **catalogue permanent** de techniques
  débloquées (`WorldState.techniques_unlocked`, sauvegardable) ; équipées pour l'expédition seulement ;
  le kit de départ reste standard.
- **Butin individuel** après chaque combat important (secteur de route nettoyé, chef vaincu) : un
  piédestal par joueur (l'autre ne peut pas le prendre), offre tirée par l'hôte, **sans correction de
  malchance**, seulement des objets utilisables par ce héros et non déjà portés [proposition pour le
  point [O]]. Technique proposée (30 %) seulement si débloquée.
- **Remplacement confirmé** : emplacements pleins → haut/bas choisit explicitement la relique à
  DÉTRUIRE, maintenir E confirme ; sans choix, rien n'est remplacé ; s'éloigner annule. Bannière
  « J1 : relique X — Y détruite ». Panneau d'aide affiché au joueur concerné.
- **Reliques prototypes** (aucune n'est un « +X % dégâts ») : Écho de frappe (onde différée toutes les
  4 touches), Fer lesté (force d'impact +1, recul accru — agit sur les blocs fragiles génériques),
  Braise captive (état brûlure, sans effet sur une créature immunisée au feu), Sang-froid (sous 30 % PV,
  recharge de zone accélérée), Pas de vent (l'esquive dissipe les projectiles proches), Lame rémanente
  (Sabreur : coupe différée sur le coup final), Grimoire des réactions (Mage : un trait sur une cible en
  état élémentaire déclenche une réaction et consomme l'état), Sceau de coopération (pour J5-c).
- **Techniques** : Taillade montante (Sabreur, zone verticale qui soulève les ennemis — les chefs
  résistent), Prison de givre (Mage, zone qui gèle au lieu d'exploser : déplacements et attaques ralentis
  3 s). Débloquées par la première défaite du chef du Puits / des Crêtes [P].
- **États génériques des ennemis** (brûlure, givre, marque, entaille) avec immunités d'élément,
  répliqués pour l'affichage. Geler une unité de faction compte comme un engagement (pas de soutien
  « sans prendre parti »).
- **Garde-fous** : coups secondaires `derived` (aucun redéclenchement, profondeur 1), au plus 6 effets
  différés par héros et par seconde ; tout est décidé par l'hôte (rien en prédiction).
- **Réseau** : équipement transmis en indices compacts dans l'état du héros ; piédestaux répliqués.

## 2. Tests
`test_runner.tscn` : **440 ok / 0 échec** (412 existants + 28 J5-b). Les effets sont vérifiés par de
**vrais coups des héros** (combo, onde, trait, esquive) sur des ennemis réels, et le piédestal par les
intentions du joueur (rester dessus, haut/bas, maintenir E).

## 3. Limites / validations humaines
Intérêt et lisibilité des reliques, fréquence des récompenses, 5 emplacements (3/4/5 à éprouver),
clarté du panneau de remplacement, attrait des techniques. Équilibrage des chefs mesuré SANS reliques
(rapport J5-a) : avec des reliques, les combats sont plus courts (non mesuré en détail).
