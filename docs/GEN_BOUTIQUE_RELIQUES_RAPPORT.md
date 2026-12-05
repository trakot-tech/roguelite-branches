# Lot 12 — Marchand de reliques des Puits

Dans la halte facultative de Cabre, le point « Reliques » affiche le nom, le bonus, le prix et le solde à l’approche du héros. L’offre est tirée dans le catalogue commun `RelicStats` à partir de la graine du monde et du numéro d’expédition. Les reliques de boss restent réservées à leurs récompenses. Un coffre de la Réserve couvre le prix, fixé à 15 or d’expédition comme le soin. Le maintien d’« interagir » remet la relique avant de débiter l’or et d’épuiser le stock. Un doublon ou un inventaire plein bloque l’achat.

La relique, le solde et le stock sont enregistrés ensemble au prochain seuil. Une reprise avant ce seuil restitue l’offre et le solde d’entrée. Le Refuge met fin aux effets temporaires de l’achat. Le stock utilise deux champs facultatifs dans l’état de visite V6. La halte reste réservée aux salles expérimentales solo, qui gardent le dossier suffixé `_salles`.

La suite `suite_gen_boutique_reliques.gd` couvre le trajet publié, le détour facultatif, le tirage reproductible, le paiement et les refus, le bonus équipé, la reprise avant et après le seuil, les états de stock mal formés, une reprise avec l’ancien stock de soins et la perte des gains au Refuge. Exécution Godot prévue sur GitHub Actions.
