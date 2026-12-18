# Organica, lot 3 : placer les salles sur une grille continue

Base : `03979a05f7d9cab0c74ac99ccab2163fb6563af0`, générateur `OrganicaLayout` d'origine. Le placeur n'est appelé que par les tests. Les identifiants des salles existantes et l'ordre, les types, les extrémités et le sens des liens restent intacts.

## Pourquoi une cellule de couloir

Le générateur d'origine garde l'artère A–B et ajoute A–D puis D–B. Sur une grille orthogonale, chaque pas change la parité de x+y : le triangle ne peut pas contenir trois bords unitaires. Audit de l'ancien graphe : 1 000 triangles sur les graines 0–999 (894 subsistent même en retirant tous les liens qui touchent la sortie). Graine 0 : artère 5–7, détour 5–9–7, sortie 17.

Le placeur adopte les artères en premier, puis les détours. Lorsqu'un lien fermerait une boucle impaire, il devient deux bords ordinaires via une case de couloir ajoutée aux données. Dans le triangle, le lien direct reste ouvert et le détour forme les deux autres côtés du carré. Un couloir a une identité de plan, une graine dérivée, le drapeau `corridor`, le lien source, ni rencontre ni récompense. Raccourcis, valves, éventuel lien explicite de sortie : pas de bords physiques ajoutés. Une artère vers la salle de sortie reste une artère. La sortie externe existante n'est pas réinterprétée.

## Contrat de données pour le lot 4

- Appel pur : `OrganicaGridLayout.place(plan, run_seed)`. Hall à (0,0). Une cellule représente 512 × 208 px ; l'emprise est au plus 12 × 12 cellules (6 144 × 2 496 px).
- `rooms` contient les empreintes des salles, puis celles des couloirs. `links` garde tous les liens logiques dans l'ordre ; `path` indique les cellules consécutives du franchissement. Seuls ces bords explicites peuvent créer une ouverture. Deux salles qui se touchent sans lien restent séparées.
- La recherche est bornée et utilise des variantes dérivées de la même graine. Les derniers replis acceptent une deuxième cellule contiguë pour une salle ordinaire, jamais pour le hall ou un couloir. Un graphe hors contrat ou non plaçable rend `ok: false` avec un motif, pas un plan partiel.

## Recette moteur

Godot 4.7.2, suite enregistrée dans le lanceur hors ligne. Commande ciblée : `godot --headless --path . res://tests/test_runner.tscn -- --only=res://tests/suite_organica_grid_layout.gd`.

| Sur les graines 0–999 | Mesure |
| --- | ---: |
| Plans validés, rejoués deux fois | 1 000 / 1 000 |
| Chevauchements, traversées ordinaires non voisines ou mutations du plan d'entrée | 0 |
| Empreintes physiques distinctes autour du hall | 1 000 |
| Couloirs | 1 000, un par plan |
| Replis et salles à deux cellules sur ce corpus | 0 / 0 |
| Largeur et hauteur maximales (mesurées séparément) | 11 cellules chacune |
| Moyennes largeur / hauteur | 5,349 / 5,349 cellules |
| 14 650 pas orientés selon les liens source | gauche 3 647, droite 3 683, haut 3 641, bas 3 679 |
| Pas verticaux / vers la gauche | 50,0 % / 24,9 % |

Témoins hors corpus : repli forcé et répétable ; étoile à cinq branches qui exige un centre à deux cellules ; boucle de cinq qui reçoit un couloir sur le détour ; portails intacts ; neuf entrées invalides refusées explicitement.

## Non vérifié

Aucun terrain global ni aucune ouverture jouable n'est construit ici : continuité réelle de collision, portails en situation, caméra, minimap, performances, coop et reprise dans le futur bloc ne sont pas validés. Pas de changement de sauvegarde, de protocole ou de jeu. Le succès de 1 000 graines ne prouve pas qu'un futur générateur arbitraire sera plaçable.
