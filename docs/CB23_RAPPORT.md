# CB-23 · Crédit d'esquive après refus B05

Une morsure pouvait être refusée au chevauchement, puis créditer une esquive à l'image suivante. Le contrôle d'esquive consulte désormais le refus mémorisé pour ce héros et cette attaque, côté hôte et avec B05 actif.

La suite CB21-P1 couvre deux images actives successives, avec B05 actif puis coupé. Elle conserve le scénario sans chevauchement évalué avant la sortie, qui doit créditer exactement une esquive dans les deux modes.

Contrôle statique effectué. Le rouge sur a1e09e7 et le vert après correctif restent à confirmer par la suite hors ligne de GitHub Actions.

## Non vérifié

- Godot n’a pas été lancé sur la VM : le nouveau test (2 images successives) sera prouvé par les tests GitHub.
- Pas d’essai en partie réelle à deux.
