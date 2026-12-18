# CB42 · Captures du vrai grand bloc d’Organica

Base de travail : `82dac247506553f34ac5ce1117edac5f0c8096f2`. La scène `res://tests/organica_bloc_shots.tscn` instancie la vraie arène et son HUD avec la configuration Organica Bloc existante, sur une graine fixe (51803) et un dossier de sauvegarde jetable inédit. Elle ne modifie aucun fichier du jeu lui-même. Pour stabiliser le cadrage du cœur, la deuxième partie redémarre le même monde jetable à la même graine.

## Déclenchement par l’intégrateur

Workflow **Captures en jeu** (`.github/workflows/captures.yml`), sur le candidat intégré :
- `scene=res://tests/organica_bloc_shots.tscn` ; `args=--organica-bloc` ; options Puits et Retenue à `false`.
- Le workflow fournit `--out=$PWD/out/shots`, Xvfb 1280×720 et OpenGL logiciel. La scène relit chaque vrai PNG à **1280×720** avant d’écrire `out/shots/legendes.json`. Si le viewport dessinait à la résolution logique de 640×360, la sortie est agrandie par deux au plus proche voisin. Aucun décor, jauge ni mini-carte de remplacement.
- Récupérer l’artefact **captures**. Vérifier `CB42_RESULT` dans le journal (**`ok:true`, `mode:png`**), les sept PNG obligatoires et le JSON de légendes, puis ouvrir effectivement les images. Le résultat vert du workflow seul n’est pas une preuve : son pipe vers `tail` peut masquer le code de sortie. **Ne pas** ajouter `--dry-run-bloc-shots` au workflow.

## Ce que la simulation native a vérifié

| Plan | État observé avant la demande de capture |
| --- | --- |
| 01–02 | Salle réelle 0, puis franchissement à pied vers 11. Même corps, même monde physique et même montage, mini-carte passée de 0 à 11. Bord visible dans les deux cadres selon Camera2D. |
| 03 | Raccourci 3→14, jauge à 50 % par vrai maintien, pas de changement de visite. |
| 04–05 | Côté 9→7 interdit avec son panneau et sans invite ; côté 7→9 ouvert avec l’invite. |
| 06 | Vrai coup puis aller-retour à pied 11→0→11. Le cœur revient à 348/600 PV, une fissure conservée ; la pose de composition vient après le retour. |
| 07 | Raccourci et valve réellement franchis. Le HUD confirme deux anneaux pour le raccourci et les deux extrémités orientées de la valve. |
| 08 | Deux vrais héros dans la même salle, chacun sur un appui. Mise en place locale, pas une session ENet. |

En Linux/Godot 4.7.2, `--headless --fixed-fps 60 res://tests/organica_bloc_shots.tscn -- --dry-run-bloc-shots` a validé **8/8 étapes** sans créer d’image ni de manifeste. Sans le mode de simulation, headless est refusé avec code 1 au lieu de produire des PNG factices. En mode graphique la scène arrête aussi l’exécution après un délai maximal, y compris si aucun rendu n’arrive.

**Non vérifié :** aucun PNG n’a été produit ou regardé sur cet environnement sans écran compatible ; raccords HUD/visuels et lisibilité des fissures dans l’image réelle restent à vérifier. Aucun workflow n’a été lancé, aucun artefact n’est annoncé et rien n’a été publié.
