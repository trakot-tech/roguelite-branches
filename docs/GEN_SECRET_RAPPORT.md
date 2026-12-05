# Génération V4 — Premier secret des Puits

Dans les nouvelles expéditions solo des salles expérimentales, une graine de monde paire ajoute un cachot secret au plan. Sur le gradin ouest du Cachot, le bloc fissuré utilise l’habillage existant. Un cliquetis de chaînes synthétisé se joue une fois par visite quand le héros approche du mur intact. Le seuil apparaît après un impact de force 1, que les zones du Sabreur et du Mage peuvent produire. Le repère et le rayon sont dans `BiomeLayout`, le son dans `Sfx`.

Le Ferrailleur est installé sur le sol continu du cachot secret. Le passage de retour reste ouvert pendant le combat et débouche sur le gradin bas du Cachot. La carte révèle le détour à sa première visite. La descente garde ses ennemis ordinaires et le Geôlier verrouille toujours la sortie.

Le plan V4 fige le détour à partir de la graine. Le mur et la défaite du Ferrailleur utilisent l’état de visite enregistré au prochain point d’entrée. L’âme est conservée dès la victoire dans le profil, une fois par profil. Les reprises V1 à V3 gardent leur placement d’origine du Ferrailleur, le dossier expérimental reste suffixé `_salles` et le protocole reste à 5.

`suite_gen_secret.gd` couvre les deux graines, le seuil masqué, l’indice, l’impact, le retour avant et après combat, la reprise, l’âme unique et la compatibilité V3. Les suites du parcours et des retours vérifient le tracé principal V4. Exécution Godot attendue sur GitHub Actions.
