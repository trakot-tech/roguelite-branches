# Geôlier des Puits — Lot 2

Dans `geolier_test`, le Geôlier libère son contrepoids à 380 PV ou moins, entre deux coups. La libération annonce la phase dans la barre du boss et ne fait aucun dégât. Le verrou conserve ses caractéristiques. La double chute annonce ses colonnes de 48 px pendant 1,20 s et inflige 18 dégâts. La traîne annonce une bande de 120 × 36 px pendant 1,10 s et inflige 20 dégâts. Les deux impacts durent 0,10 s. Le boss récupère 0,90 s, ou 1,40 s après la traîne, puis attend au moins 0,50 s.

La seconde colonne se place à 80 px de la première, vers l’extérieur du côté visé. Il reste 32 px entre les colonnes. La seconde disparaît si elle excède les limites de la salle ou condamne la sortie sondée. La sélection écarte les coups qui ne laissent aucune issue vérifiée, en tenant compte des murs, des gradins et des obstacles encore solides. Les deux colonnes partagent le registre des touches.

La suite vérifie le seuil et l’enchaînement, les temps de repos, les dégâts et les contours fixes, le passage à pied aux deux murs et près des trois obstacles, et le saut au-dessus de la traîne. Elle vérifie aussi le choix de la traîne quand des obstacles condamnent la sortie à pied. Vérification locale avec `git diff --check`. Exécution Godot réservée à GitHub Actions.
