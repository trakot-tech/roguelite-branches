# P04 G09 — Migration de profil au chargement

## Portée

Rang et dépenses d’arme distincts dans une extension de profil versionnée, sans lire cette extension dans le gameplay. La migration au chargement est **coupée par défaut**. Sur PC, lancer la candidate avec l’opt-in existant `--p04-g09` (après le séparateur `--` de Godot). G09 est désactivé sur le Web, y compris dans la candidate P04. Pas d’usure, de talent ou de relique ajouté ; les 48 candidats P04 restent hors périmètre.

## Chargement dans la candidate

- Sur PC, seules les écritures du profil local sont concernées et la migration exige le bail CB-29 de son dossier. L’hôte et l’invité ouvrent chacun leur fichier sur leur machine ; aucune donnée G09 n’est envoyée par le réseau. Un premier lancement sans original ni secours garde la création native normale ; un profil existant est inventorié à sa première ouverture éligible.
- Avant d’écrire le candidat, la copie exacte `.avant-g09` est créée et vérifiée. Le candidat temporaire est relu avant le remplacement. Le marqueur v1 est validé à partir de ses propres rangs et de leur barème historique. Un achat ultérieur peut modifier le rang courant sans invalider ce relevé. Les sauvegardes courantes conservent l’extension. G09 laisse le `.bak` natif intact.
- Au démarrage, sous le bail CB-29, un principal valide permet de retirer les temporaires de transaction et de reprendre la migration. Si le principal manque entre les renommages Windows, `.g09-original` est relu, comparé octet pour octet par empreinte à `.avant-g09`, puis remis en place avant une nouvelle tentative. Un profil déjà migré reste prioritaire s’il est lisible. Un principal absent avec des traces incohérentes, ou un principal illisible, bloque les écritures G09.
- En cas d’échec G09, le jeu prévient et charge le profil avec les écritures bloquées pour cette session. Le secours natif éventuellement lisible peut servir en mémoire. La confirmation « Archiver ce monde et en commencer un nouveau » utilise le même contrôle sous bail avant toute réécriture du profil. Sans l’option native, les chemins habituels restent actifs.
- Le Web n’exécute aucune transaction G09. Toute réactivation demande une relecture des octets exacts du principal dans IndexedDB avant le succès et avant la libération du verrou, ainsi qu’une exclusion couvrant les écritures de session entre onglets.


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

Recette du chargement réel (Linux natif, profils jetables) :

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn --   --only=res://tests/suite_p04_g09_runtime.gd
python3 tools/run_cb32_g09_pair.py
node tests/cb32_g09_web_backup_mock.cjs
```

La suite native reprend les quatre cas, les octets OFF et ALREADY et les refus d’écriture, de format ou de bail. Elle couvre aussi migration → achat → relance → sauvegarde → réception puis renvoi d’un lot, avec relecture de l’XP et du reçu sur disque. Le témoin à deux processus contrôle les dossiers distincts, le profil invité intact pendant que seul l’hôte tourne et les reçus de l’invité après admission.

`tests/suite_cb32_g09_recovery.gd`, inscrite à la fin du lanceur, prépare les états sur disque après interruption de la copie, publication de la copie, écriture partielle et publication du brouillon, écartement de l’original puis installation Windows avant nettoyage. Elle simule un refus d’écriture avant et après la copie permanente, vérifie les empreintes et rejoue la migration sous un nouveau bail. Elle vérifie aussi le refus d’archivage du menu sur principal corrompu et secours valide.

## Non vérifié

- Les suites GDScript et la recette à deux processus restent à exécuter sur GitHub Actions à partir de v2. Le test d’achat appelle le chemin de réception et de persistance du lot sans transport réseau. Les coupures sont des états de fichiers construits, et le disque plein est un refus injecté au point d’écriture. L’exécutable Windows, la panne d’alimentation et le comportement d’un volume réellement saturé restent à vérifier.
- Le test Node existant porte sur la copie de précaution sous API simulée. La confirmation du principal exact en IndexedDB, les fermetures d’onglet, le quota et l’exclusion entre deux sessions Web restent à vérifier. G09 reste désactivé sur le Web.
- Les anciens binaires en session mixte et le scénario hérité de perte du principal après un échec de mise à jour du `.bak` restent hors recette.
