# P04 G09 — Migration de profil au chargement

## Portée

Rang et dépenses d’arme distincts dans une extension de profil versionnée, sans lire cette extension dans le gameplay. La migration au chargement est **coupée par défaut**. Sur PC, lancer la candidate avec l’opt-in existant `--p04-g09` (après le séparateur `--` de Godot) ; sur le Web, seul le bouton de la candidate P04 autorisée (`?production04=1`) active la migration dans son dossier d’essai. L’essai Organica et le jeu Web ordinaire ne l’activent pas. Pas d’usure, de talent ou de relique ajouté ; les 48 candidats P04 restent hors périmètre.

## Chargement dans la candidate

- Sur PC, seules les écritures du profil local sont concernées et la migration exige le bail CB-29 de son dossier. L’hôte et l’invité ouvrent chacun leur fichier sur leur machine ; aucune donnée G09 n’est envoyée par le réseau. Un premier lancement sans original ni secours garde la création native normale ; un profil existant est inventorié à sa première ouverture éligible.
- Avant d’écrire le candidat, la copie exacte `.avant-g09` est créée et vérifiée. Le candidat temporaire est relu avant le remplacement. Une seconde ouverture réussie n’écrit rien **au titre de G09**. Les sauvegardes normales ultérieures conservent l’extension. Le `.bak` natif n’est pas écrit par la migration.
- Si la copie ou l’écriture est impossible, si l’original est illisible ou si la version/le rang sont inconnus, le jeu prévient et continue avec un profil chargé en mémoire sans écriture de profil pour cette partie. Le secours natif éventuellement lisible ne remplace jamais l’original dans ce chemin. Sur Windows, la remise utilise d’abord une copie d’origine écartée, relevable avec la copie `.avant-g09` si le système refuse la restauration.
- Sur le Web de la candidate, un verrou de migration est pris ; le principal dans IndexedDB doit correspondre aux octets lus localement et le secours est créé si besoin, validé, puis relu dans une nouvelle transaction. Ce secours est aussi recopié dans le montage local avant le remplacement. En cas d’indisponibilité des verrous ou de la persistance, le profil est protégé comme ci-dessus. L’accusé de persistance du **principal** après le remplacement et le comportement de deux onglets de jeu ne sont pas déclarés vérifiés.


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

Le test natif reprend les quatre cas, les octets OFF et ALREADY et les refus d’écriture, de format ou de bail. Le témoin à deux processus contrôle les dossiers distincts, le profil invité intact pendant que seul l’hôte tourne et les reçus de l’invité après admission. Le test Node exécute le même code de validation IndexedDB sous API simulée ; ce n’est pas un export Godot dans un navigateur.

## Non vérifié

Export Web candidat dans un navigateur réel, preuve de reprise après fermeture de l’onglet, coexistence d’onglets de jeu, exécutable Windows et panne d’alimentation pendant le remplacement non testés. Aucun usage de G09 dans le gameplay, aucune recette commune complète, aucune publication.
