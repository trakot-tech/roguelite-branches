# Refuge R2 · Écran titre

R1 rétablie depuis la livraison locale `8dfa8c9`. Les deux prototypes ont été lus sans fusion. Le logo apparaît en 0,4 s. Un appui ouvre la présentation de première visite ou le menu avec son focus habituel. Sans effets, le titre est fixe et le départ immédiat. Les tests, lancements directs et modes de développement conservent leur parcours.

« Jouer en solo » rapproche le décor en 1,6 s de l’origine 287 à 400, centrée sur x = 720. Le zoom local passe de 0,94 à 1. Un fondu assure la transition vers les cartons éventuels ou l’arène existante. Aucune transformation du héros ni de la caméra en jeu. Le repère vient du prototype, le raccord avec la géométrie de l’arène reste à vérifier visuellement.

Contrôles locaux statiques réussis sur la provenance, les ressources R1 et la conservation des constructeurs de boutons. Dans GitHub Actions, vérifier les scripts du refuge puis la suite hors ligne, notamment le titre, le menu et le guide. Aucune exécution moteur locale.

## Non vérifié

- Compilation, tests du menu et du titre : seulement sur GitHub Actions.
- Rendu et fluidité du zoom, Web et manette : pas de capture ni d’essai humain.
