# P04 G09 — Profil : premier lot de migration

## Portée

Rang et dépenses d’arme distincts dans une extension de profil versionnée, sans lire cette extension dans le gameplay. L’interrupteur est **coupé par défaut** : aucun chargement de partie, menu, mode coop ou Web ne l’appelle. Pas d’usure, de talent ou de relique ajouté ; les 48 candidats P04 restent hors périmètre.

Sous la clé `p04_g09`, version 1 : une entrée par héros (Sabreur, Mage, Faucheuse), avec `rank` = ancien stade acquis 0–3 et `historical_essence` = dépense historique 0/20/70/170. Ce relevé est ajouté **une seule fois**, sans débit, remboursement, avantage ni nouvelle formule appliquée au jeu. Les profils V1 sans carnet reçoivent une projection de rang 0 et restent sans carnet dans les données historiques. La version native du profil et les champs `progress` existants, les reçus duo, soldes, voies, techniques et déblocages ne sont pas modifiés. Le branchement de cette projection à la progression active et les décisions de compensation de gameplay relèvent d’un futur chantier explicitement validé.

## Essayer sur une copie (PC avec Godot, jeu fermé)

1. Copier physiquement un profil de recette dans un dossier détaché des données du jeu. Lui donner le nom `profil.g09-copie.sav`. Ne pas pointer vers un profil utilisé par le jeu.
2. Après l’import des ressources sur le poste de développement, lancer :

```sh
godot --headless --path . --script res://tools/migrate_p04_g09.gd -- \
  --p04-g09 --profil-copie=/chemin/separe/profil.g09-copie.sav
```

Sans `--p04-g09`, même si le chemin est fourni, aucun fichier n’est ouvert ni modifié. Avec activation, la deuxième passe renvoie `ALREADY` sans écriture. Si le principal est illisible, absent ou de version/rang inconnu, aucune migration et aucune substitution par la copie de secours native.

Le fichier préparé est relu avant le remplacement. L’original exact est conservé dans `.avant-g09` à côté de la copie ; le `.bak` natif n’est pas écrasé par G09. Si la copie d’avant G09 ne peut pas être écrite et vérifiée, le principal n’est pas remplacé.

## Retour et recette

Pour revenir octet pour octet, reprendre le fichier `.avant-g09`. L’ancien lecteur peut aussi ouvrir le nouveau principal avec la même progression et les mêmes droits ; **s’il l’enregistre**, il ignore puis retire l’extension qu’il ne connaît pas. Ne pas traiter cette réécriture comme une migration inverse sans perte de l’extension.

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- \
  --only=res://tests/suite_p04_g09_profile_migration.gd
```

Quatre fixtures synthétiques (neuf, avancé, historique, duo). Vérifications : OFF/second passage octet pour octet ; données brutes et historique de dépenses préservés ; ancien lecteur et copie de retour ; reçus rejoués sans gain ; refus des fichiers illisibles même avec un secours valide, des versions futures et des rangs hors format. Aucune sauvegarde de joueur utilisée.
