# Refuge R1 · E1 et E2

Décor autonome à ajouter au canevas du monde derrière les acteurs, sans modification de l’Arena. Vue 640 × 360, zoom 1, origine horizontale bornée à 80–1920. Le nœud suit le centre réel de la caméra active. Pour couper eau, fumée et éclairage, régler `effects_enabled` à faux. Les poses, le logo et les sons restent disponibles sans lecture automatique.

Sources extraites par archive Git des deux prototypes du 17/12, sans fusion. Les 31 PNG proviennent de première arrivée, dont l’atlas correspond aux points lumineux. Les bandes de pixels remplacent les tracés polygonaux de la rive et des fumées. Conversion Vorbis des deux PCM mono 16 bits à 22 050 Hz.

Contrôles locaux réussis — identité et CRC des PNG, dimensions des 13 textures, 12 décalages distincts à droite, décodage des deux Ogg et inventaire de provenance. Compilation et suite moteur à confirmer sur GitHub Actions après import. Aucun rendu vérifié sur cette machine. Contrôler en particulier la rive à gauche et le raccord des cheminées en mouvement.

## Non vérifié

- Compilation et suite moteur : seulement sur GitHub Actions (aucun Godot du jeu sur la VM).
- Rendu à l’écran (rive à gauche, raccord des cheminées en mouvement) : pas de capture faite.
