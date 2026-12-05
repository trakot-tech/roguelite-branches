# Génération V4 · Lot 3 · Reprise et format

Les points de reprise des salles des Puits enregistrent un bloc facultatif `biome_layout` avec la version, la graine du monde, l’empreinte canonique du plan, la salle, son point d’arrivée et l’identité de son terrain. Les PV, recharges et améliorations utilisent l’instantané du héros. L’or temporaire, les visites et les identifiants des gains pris suivent l’état d’expédition à la dernière entrée validée. Les portes et les récompenses propres aux salles seront raccordées dans les lots suivants.

L’enveloppe de sauvegarde et le protocole réseau gardent leur format actuel. Une reprise sans bloc suit son déroulé d’origine. Un fichier principal illisible utilise le secours habituel. Une défaite de salle enregistrée est aussi recopiée dans le secours. Une reprise lisible dont le plan ou le terrain a changé compte comme un abandon signalé. Si les salles sont indisponibles, le fichier de reprise est conservé et la session tourne sans écriture de sauvegarde.

La suite `suite_gen_reprise.gd` écrit des fichiers de test isolés et couvre les deux anciens déroulés, la reprise de salle depuis le secours, les incompatibilités d’identité et le décompte unique des issues. Vérification locale par `git diff --check`. Exécution Godot réservée à GitHub Actions.
