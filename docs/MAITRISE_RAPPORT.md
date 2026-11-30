# Maîtrise temporaire par l’usage

## Constats et gravité

| Gravité | Constat | Référence |
| --- | --- | --- |
| Majeure · écart du cahier traité | Le Sabreur et le Mage ont chacun trois pistes à trois paliers. Une attaque ou une zone compte une seule fois, après un dégât accepté par un ennemi. Les tirs et les zones du Mage comptent à l’impact. | `scripts/progression/run_mastery.gd:4`, `scripts/combat/combat.gd:37`, `scripts/combat/projectile.gd:34`, `scripts/heroes/kits/mage_kit.gd:73` |
| Majeure · cycle de vie traité | Le retour au refuge remet les compteurs à zéro. Le changement de secteur les conserve. La reprise recharge les compteurs d’entrée par joueur, avec zéro par défaut pour les anciens instantanés. Le profil permanent reste sans maîtrise. | `scripts/arena/test_arena.gd:848`, `scripts/arena/test_arena.gd:1040`, `scripts/arena/test_arena.gd:1592` |
| Majeure · coop traitée | L’hôte compte les usages pour J1 et J2. L’invité lit ses compteurs dans l’état du héros local. Le champ facultatif `ma` conserve le protocole 4. Les compteurs reçus sont appliqués avant le rejeu de la prédiction. | `scripts/heroes/hero.gd:448`, `scripts/heroes/hero.gd:509`, `scripts/net/net_sync.gd:34`, `scripts/arena/test_arena.gd:1859` |
| Mineure · lisibilité à vérifier | Le HUD affiche le palier à côté des délais et une annonce de 2,2 s au franchissement. Les paliers connus au chargement apparaissent directement. | `scripts/ui/hud.gd:220`, `scripts/ui/hud.gd:248` |

## Réglages [D]

| Piste | Usages efficaces cumulés | Effet maximal au palier 3 |
| --- | --- | --- |
| Katana | 6 / 15 / 28 | +6 px vers l’avant, fenêtre de combo prolongée de 105 ms |
| Tir du Mage | 10 / 24 / 45 | +36 px/s, portée nominale conservée |
| Zone | 3 / 7 / 12 | Recharge réduite de 0,36 s |
| Esquive | 2 / 5 / 9 | Invulnérabilité prolongée de 0,06 s |

L’esquive est créditée une seule fois pendant le déplacement. Un coup de zone ennemi compte si l’esquive en bloque les dégâts ou si le volume de départ recoupait la zone au moment de sa résolution et que le héros en est sorti. Pour les projectiles et les attaques à cible unique, le crédit demande un contact bloqué. Les protections déjà actives au départ de l’esquive écartent le crédit. Voir `scripts/heroes/hero.gd:183`, `scripts/heroes/hero.gd:545` et `scripts/enemies/enemy.gd:243`.

## Vérification et recommandations

- Relecture statique des types, des appels aux classes existantes et des chemins de validation, de reprise et de prédiction. `git diff --check` passe. Godot et les suites sont restés à l’arrêt sur le serveur studio.
- En CI, lancer le workflow **Tests (hors ligne + réseau)** sous Godot 4.7.2. La suite est inscrite en fin de runner. Elle couvre les seuils et plafonds, les coups dans le vide ou bloqués, le multicible, les impacts différés, les esquives, la transition de secteur, la reprise, les anciens instantanés, le reset et les deux héros en coop hors ligne. `tests/test_runner.gd:101`, `tests/suite_maitrise.gd:14`, `.github/workflows/tests.yml:14`.
- Pour isoler la suite sur une machine de validation après import des ressources, utiliser `godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_maitrise.gd`.
- Vérifier en jeu le rythme d’obtention des paliers sur les deux routes et les chefs, ainsi que la lisibilité de la bannière avec le texte agrandi. La compilation, le rendu, la coop connectée et l’interopérabilité entre builds de versions différentes restent à vérifier.
