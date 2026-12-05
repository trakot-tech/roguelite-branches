# Génération V4 · Lot 7 · Carte locale

Dans les salles expérimentales des Puits en solo, ouvrir Pause avec Échap ou Start,
puis choisir « Carte locale » avec la navigation habituelle du menu. « Retour »,
Échap ou le bouton d’annulation de la manette reviennent à la pause. La salle
courante est encadrée en doré et la simulation reste en pause.

Le schéma utilise les visites du point d’entrée et les connexions du plan de
l’expédition. Les deux salles d’une liaison doivent avoir été visitées. Le
raccourci entre l’antre et la réserve apparaît après son déverrouillage.
Une reprise sans historique de visites affiche au moins sa salle courante.
Le format et le dossier de sauvegarde existants suffisent.

La suite `suite_gen_carte_locale.gd` couvre la révélation par traversée, le secret
non visité, le raccourci verrouillé puis ouvert, la reprise sur disque, la navigation
clavier et manette et l’absence du bouton dans l’essai publié. Elle est enregistrée
en fin du lanceur. Vérification statique avec `git diff --check`. Exécution Godot
réservée à GitHub Actions.
