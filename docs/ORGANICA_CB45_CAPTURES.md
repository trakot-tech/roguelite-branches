# Organica : preuves visuelles des effets et des dépouilles

Sur le lot A + CB44 + C + B intégré dans d9f8e725fbe993b140bb2bc7f2052fcd071fe285.
Le banc ne modifie aucun script de jeu. Le sol, la caméra, le héros et le HUD sont ceux de la vraie arène ; les positions de départ et les variants sont montés pour la capture, sans prétendre être un parcours complet de la campagne.

- Scène `res://tests/organica_bloc_shots.tscn` ; ajouter `--organica-effects-shots` et un `--out=` distinct. Mode original inchangé sans ce paramètre, hormis le retrait temporaire de l’invulnérabilité visuelle pendant les clichés. La protection de la scène (10 s) déclenche l’alpha 0,55 dans HeroArt ; l’horloge, l’état, les PV et les positions sont vérifiés avant reprise.
- 01/02 : vraie flaque créée par le Cœur corrosif à une position choisie pour le cadre, même rectangle avant/pendant activation par son compteur normal. 03/04 : vrai coup lancé avec la réception de son annonce puis activation normale, rectangles identiques. 05/06 : vraie mort d’un Parasite et relève du même identifiant (espèce/stade conservés). Le placement n’est pas une preuve de génération naturelle de ces événements.
- En local : ajouter `--dry-run-bloc-shots` avec Godot headless. Vérifie les états, pas le framebuffer. Attendre la recette graphique avant d’utiliser les images comme validation du rendu. Pas de nouvelle ressource d’art et pas de sol retouché dans ce patch.
