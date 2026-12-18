# Organica · A : relief des boyaux et repères des seuils

Base 72d10c6cf5c17f9c13b1f54f007774f0d2cdf751. Lot autonome, sans dépendance au code du pilote et sans bêtes incluses. Le bestiaire CB44 remplace séparément l'Anticorps en losange, la Génitrice à trois points et le Gardien en bloc beige ; ce ne sont pas des accessoires à masquer.

- Atlas 64×32 : 4 banques de paires, 4 rangées (lèvre haute, remplissage, vrai dessous de plafond, plateforme), creux transparents de 1 à 2 px **à l'intérieur** de l'appui immobile, bords de paire raccordés. Matières en grands plis plutôt qu’en damier. Royaumes voisins gardés à l’identique, atlas précédent en secours.
- Fonds parallaxés assourdis par rapport au premier pilote, marge pour le rouge d'alerte. Double battement, petite onde et pulsations locales sans déplacement du bord ni flash. Test de contraste visuel encore nécessaire.
- Quatre formes distinctes : cadre oblique ouvert à droite pour la valve, suture sans ouverture au côté interdit, deux pointes basses et petite veine pour le raccourci (miroir sur l'autre extrémité), cadre plus vertical mat clair pour la sortie. Pose aux pieds du seuil réel ; aucun repère sur les liaisons ordinaires. Texte de valve court, taille adaptée au réglage de lisibilité ; aucune invite ajoutée côté interdit.
- La scène de preuve garde carte, télégraphes, position et visite. Option de capture propre : masque uniquement l’aide des touches et opacifie le vrai héros après gel ; restitue sa protection et l’aide avant reprise. La branche de jeu normale ne change pas.

## Vérifié

Godot 4.7.2, import Linux. 4/4 contrôles portée/maintien/positions, repères, dessous et dessus des vrais appuis, checksum et corps de collision identiques à terrain égal. Sélecteur stable séparément sur 33 280 paires ; pas d’oscillation de tuile. En dry-run à 640 × 360 : véritable destruction, contraction et inversion après 37 images de maintien, puis coup réel et télégraphe réellement dans le cadre. Aide masquée, alpha modèle à 1, visite/position/PV inchangés et durée d'invulnérabilité restaurée dans les deux scènes. Provenance --check vérifiée sur l’inventaire d’art de la base exacte complété de ces assets.

## Non vérifié

Aucun PNG de cette version produit ici. Rendre sous affichage graphique autorisé : workflow **Captures en jeu**, scène res://tests/organica_bowel_pilot.tscn, args --organica-bloc --hero=sabreur --clean-pilot-framing. clean-framing/ doit être nouveau. Examiner les deux PNG 640×360 et le result.json, la séparation des surfaces, le contraste en combat, le marquage de la valve oblique, et que la silhouette réellement rendue est opaque. Raccourcis et sortie ont un contrôle de placement indépendant ; leur rendu en vraie traversée reste requis. Rien publié. Éviter de rejouer le premier pilote et préférer ce lot autonome.
