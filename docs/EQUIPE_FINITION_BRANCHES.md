# Équipe Finition | Branches

L’équipe Finition relit le jeu en mouvement, à sa taille et à sa vitesse réelles. Elle ne remplace ni les équipes de production, ni la validation de Claude. Elle travaille avec elles : un responsable produit chaque correction, un autre la vérifie sur le même commit. Le lot est livré sur la branche privée existante, sans fusion, publication ni CI payante.

## Rôles et partenaires

| Référent Finition | Travaille avec | Responsabilité |
| --- | --- | --- |
| Décor et raccords pixel art | Décor, level design | Matières, éclairage, bords et seuils ; lisibilité du chemin. |
| Mouvement et impact | Animation, caméra, Godot, bestiaire | Continuité du corps et des appuis, rythme et anticipation des ennemis. |
| Interface et accessibilité | HUD, game design | Hiérarchie des messages, pictos des vraies actions, contraste et commandes remappées. |
| Recette et son | QA, intégration, audio | Rejouer le parcours ; vérifier repères sonores et visuels, stabilité et régressions. |

À chaque passe : constat avec image/timing, correction délimitée, nouvelle traversée par les équipes croisées, verdict explicite. À 640 × 360 et vitesse normale, tester avec l’interface puis sans elle pour distinguer décor et guidage. Un test de gameplay vert ne valide pas le rendu.

## Premier audit : la lisière, candidat 4c9fb098

La remontée fonctionne et le héros reste accroché pendant le transfert. **Pas encore validé côté finition.**

1. **Raccord caméra et sol, prioritaire** : le corps et la corde restent cadrés mais le décor et l’éclairage changent d’une image à l’autre (vers 2,45 s dans le clip). Le suivi révèle une symétrie du sous-sol et un joint vertical. Produire un bord de schiste commun des deux côtés, qui accompagne le mouvement et masque la jonction sur quelques images, et un prolongement de berge asymétrique. Sans fondu plein écran ni changement des collisions ; pas de trou dessiné dans le sentier continu.
2. **Appui et premier loup** : travailler la main qui lâche, le pied qui se pose et une retombée discrète. Le loup clair et son grand rectangle jurent avec le décor. Lire le museau, les pattes et une anticipation visible avant la zone de danger ; donner le temps de reprendre la main. Ne pas supprimer l’indication utile ni faire reposer sa lisibilité sur le rouge seul.
3. **Ancrages** : intégrer les racines qui se rétractent dans le fût, donner à la fente des lèvres de schiste irrégulières et masquer le brin derrière la lèvre avant. Garder la façade, ajouter seuils, ombres de contact et lumière ambrée au sol ; vérifier les deux portes exactement aux zones d’interaction. Pas de modification de l’intérieur de la cabane.
4. **HUD solo** : perte de PV visible par forme/contraste, pictos des trois actions distincts et état prêt/recharge sans dépendre de la couleur. Afficher les glyphes selon les commandes au premier usage ou à la demande ; afficher le lieu une fois par vraie entrée avec une marge sûre. Préserver la cloche, les PNJ, les erreurs, les boss et l’aide manuelle. Ne pas changer le HUD global de Claude.
5. **Recette audiovisuelle** : l’export 4c9fb098 était muet ; l’audio reste non vérifié. Au prochain témoin avec audio, vérifier contact de mains, premier pas roche → terre, alerte du loup, ambiance et cloche sans rupture ni masquage sonore. Rejouer approche, montée, arrivée, combat, cloche et retour sur le même candidat ; le retour reste fermé avant l’aube. Comparer les temps d’image à réglages identiques, en distinguant les performances du jeu de celles de l’enregistreur.

Ce document consigne l’audit et les passes à réaliser, pas des corrections déjà intégrées.
