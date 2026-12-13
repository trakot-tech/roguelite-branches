# Relecture CB-23 — Remappage et témoin de pression

- Les panneaux Options et Commandes affichent les échecs d'enregistrement. Le fichier temporaire est vérifié avant le renommage. Sous Windows, où Godot peut supprimer la destination avant de renommer, le fichier précédent reste disponible en secours pendant le remplacement.
- Une capture ouverte à la manette ignore les autres manettes et s'annule à la déconnexion de celle qui l'a ouverte.
- Le témoin « même côté » vérifie aussi l'écart minimal entre impacts.

Vérification sur GitHub Actions avec les suites `suite_cb23_remap_robuste.gd` et `suite_p04_b05_pression.gd`. La nouvelle suite simule l'échec d'écriture et la déconnexion. Godot n'a pas été exécuté localement.

## Non vérifié

- Godot n’a pas été lancé sur la VM : les tests ajoutés seront prouvés par la CI GitHub.
- Pas d’essai avec une vraie manette débranchée, ni dans un navigateur (écriture du fichier de réglages sur le Web).
