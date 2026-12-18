# Suivi automatique du chantier

Le générateur lit la file ChatGPT, le journal du relais, les processus locaux,
les exécutions GitHub Actions et les dépôts Git locaux. Il écrit
`~/.local/state/rb-statut/courant.json` puis renouvelle le fichier
`a_synchroniser` si le contenu a changé. Claude peut transmettre le JSON à la page.

## Installation

Depuis la racine du dépôt, sur le serveur Linux avec Python 3.9 ou plus récent,
la base de fuseaux horaires du système, Git, `pgrep`, `ps` et `gh` authentifié
pour le dépôt de travail.

```sh
mkdir -p "$HOME/.local/bin"
ln -s "$PWD/tools/statut/rb_statut_auto.py" "$HOME/.local/bin/rb-statut-auto"
```

Ajouter dans la crontab du compte qui exécute le relais.

```cron
*/5 * * * * PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin" "$HOME/.local/bin/rb-statut-auto"
```

## Sources facultatives

- `estimations.json` contient des durées en minutes. Exemple
  `{"15_suivi": 25, "tests": 20, "captures": 2, "parcours web": 6}`.
  Le préfixe correspondant le plus long l'emporte.
- `claude_en_cours.json` contient une liste d'objets avec `id`, `libelle`,
  `debut` en millisecondes depuis l'époque Unix, `estimation_min` et `detail`.
  Claude retire l'entrée lorsque l'agent termine. Utiliser le nom du worktree
  ou de la branche comme identifiant si l'activité correspond à ce worktree.
- `cache_runs.json` conserve le dernier résumé trouvé dans le journal d'un run.
  Une collecte examine uniquement les cinq derniers runs de tests terminés.
  Chaque commande `gh` est limitée à 20 secondes. Une entrée vide ou nulle
  mémorise une tentative sans résumé. Supprimer l'entrée pour autoriser une
  nouvelle tentative si le journal était indisponible.

Ces fichiers se trouvent dans `~/.local/state/rb-statut/`.

## Vérification

```sh
python3 -B tools/statut/test_rb_statut_auto.py
```

Le test utilise un dossier temporaire et simule les commandes externes.
