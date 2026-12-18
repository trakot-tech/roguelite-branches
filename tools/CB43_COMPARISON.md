# CB43 · trois paires Organica à 640 × 360 natifs

Les scènes 04/05/06 proviennent de CB42 : côté interdit de la valve,
côté autorisé, puis cœur réellement blessé (348/600 PV, une fissure
conservée après retour à pied). Le jeu reste la vraie arène et le vrai HUD. La provenance
résume les SHA-256 du moteur de jeu autour de la caméra et du scénario.

## Lancement avec un vrai affichage Linux

Extraire deux checkouts séparés, importer chacun avec Godot 4.7.2 avant de
lancer (une fois par checkout) ; les deux doivent posséder la scène CB42.
Le lanceur fait une copie jetable du projet importé, isole XDG et
n'écrit rien sur les checkouts. N'utiliser qu'un affichage/canal
graphique déjà autorisé où Godot peut rendre :

```sh
godot --headless --path /exact/before --editor --import
godot --headless --path /exact/after  --editor --import
python3 tools/run_cb43_comparison.py --before /exact/before --after /exact/after
```

Le lanceur met la surface logique et la fenêtre à 640×360. L'image provient
directement de la texture de la vraie racine après frame_post_draw ; taille,
contenu non uniforme et relecture PNG sont contrôlés, aucune mise à
l'échelle. Les six PNG et leurs légendes sont dans `/tmp/rb-cb43-pairs-*/`,
côtés `before` et `after`. Le résultat compare le seed, la visite,
la salle, la variante, les pieds, orientation, PV, jauge, carte, le zoom et
la transformation réellement utilisée par la caméra (tolérance 0,1 px
pour la pose/la translation uniquement). La caméra est fixée sur sa cible
physique naturelle sans délai de lissage au moment du cliché, pareil des
deux côtés. En cas d'état ou de caméra divergents, les images ne sont pas
marquées comparables. Pas de validation esthétique automatisée.

## Contrôle sans moteur de rendu

```sh
python3 tools/run_cb43_comparison.py --before /exact/before --after /exact/after --dry-run
```

Le même scénario joue (sans lecture GPU). `manifest.json` et `result.json`
attestent les états alignés, mais **aucun PNG n'est créé**. Le chemin Web
ne fait pas partie de cette recette native. Si l'affichage ou les binaires
Web locaux ne sont pas disponibles, ne pas annoncer de remplacement
graphique et ne pas désactiver les protections pour en obtenir un.
