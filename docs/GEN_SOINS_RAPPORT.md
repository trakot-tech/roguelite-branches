# Lot 11 — Marchand de soins des Puits

Le plan expérimental V6 ajoute au Cachot un seuil vers une halte calme. Cabre y propose un soin unique par expédition. Maintenir « interagir » à proximité échange 15 or d’expédition, la valeur du coffre de la Réserve, contre le soin existant de 25 % des PV max, plafonné aux PV manquants. Le retour au Cachot reste libre.

Le paiement, les PV et le stock suivent ensemble le dernier point d’entrée. Une panne avant le seuil suivant restaure les trois valeurs d’entrée. Les plans V1 à V5 gardent leur tracé et le mode salles réutilise son dossier de sauvegarde suffixé `_salles`.

La suite `suite_gen_soins.gd` couvre le trajet publié, la compatibilité V5, les seuils de la halte, le refus par manque d’or ou à PV pleins, le paiement avec le coffre, les tentatives répétées et la reprise avant et après le prochain seuil. Elle vérifie aussi le rejet d’un stock ou d’un solde mal typé. Exécution Godot prévue sur GitHub Actions.
