# Combat V4 · Lot 14 — Retour du mannequin

Chaque impact accepté affiche son montant au-dessus du mannequin en Taille d’eau Texte, à 12 px avec un contour sombre. Les chiffres montent pendant leur affichage de 0,6 s. Le déplacement est réduit ou supprimé selon le réglage d'effets. Le libellé sous les impacts donne le total des trois dernières secondes.

La suite `suite_combat_mannequin.gd` couvre le montant à l'impact, le mouvement en effets réduits, le refus d'un coup nul et l'expiration distincte des chiffres et du total. Un combo de la Faucheuse vérifie le cumul et l'absence de maîtrise, de charge d'âmes et de crédit de profil. Exécution Godot et contrôle visuel à 640 × 360 en attente de CI.
