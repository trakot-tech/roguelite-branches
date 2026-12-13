# Silence des commandes en duo

- Après le premier accusé en jeu, un silence de commandes met l'intention au neutre après 250 ms. La vitesse horizontale **de commande** est arrêtée sans pas supplémentaire de héros sous le même accusé. Une impulsion de dégâts n'est pas effacée ; aucun pas de chute, de déplacement ou de recul n'est ajouté pendant la courte pause.
- Si aucun accusé de jeu n'avance pendant 3 secondes et que la carte est disponible, l'hôte ferme l'ancien transport. Il garde la place et les gains selon la réservation habituelle. Le même invité peut se reconnecter avec son jeton et une nouvelle suite de commandes. Ce délai ne court pas pendant la confirmation de carte ou le secours.
- L'invulnérabilité, la fin de la garde active et le poison/la brûlure suivent les images de l'hôte, même sans commande. Les pas de rattrapage ne vieillissent pas ces effets deux fois dans la même image. Cela ne relance ni attaque ni mouvement.
- Un nouveau jeton natif n'est utilisé qu'après écriture, fermeture, installation du fichier et relecture. En cas d'échec, le jeu prévient au lieu de rejoindre avec un jeton qui serait perdu à la relance. Le pilote G04 peut ouvrir sa négociation anonyme pour détecter le mode, mais n'envoie pas de demande d'admission si le jeton ne peut pas être enregistré.

Recettes ciblées Linux après import Godot (données jetables) :

- `bash tools/run_cb30_crash.sh` : scénario 4, invitation réelle interrompue par arrêt brutal et processus relancé.
- `python3 tools/run_cb30_watchdog.py` : connexion maintenue assez longtemps pour recevoir des instantanés alors que les nouvelles commandes ne sont pas acceptées, arrêt borné, puis vrai retour du même invité. La confirmation de carte est retenue par le banc de test avant le cas de coupure.
- `python3 tools/run_cb30_tokens.py` : relance, refus d'écriture et négociation G04.
- `godot --headless --path . res://tests/test_runner.tscn -- --only=res://tests/suite_cb30_remote_silence.gd` : garde, afflictions et mort en l'air sans mouvement.

Pas de changement du protocole, du format de sauvegarde ou de la simulation Web. Les recettes locales ne remplacent pas une validation Windows ou une recette commune complète.
