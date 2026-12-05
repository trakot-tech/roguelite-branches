# Combat V4 · Lot 6 · Bonus d’esquive parfaite

- **Sabreur** — Le prochain léger déclenche la riposte au katana existante pendant les 0,8 s qui suivent la confirmation. Parade et esquive partagent un seul contre disponible. La fenêtre expire aussi à la consommation ou sur un coup reçu.
- **Mage** — Pendant 0,45 s à compter de la confirmation, le prochain trait peut partir jusqu’à 0,10 s plus tôt. Cette avance couvre la moitié de la recharge de base et laisse une occasion de l’utiliser au sortir du dash. Le tir consomme l’avance, puis lance sa recharge ordinaire. Une action qui annule les enchaînements efface aussi l’avance.
- **Faucheuse** — La confirmation en expédition utilise le gain existant de 2 âmes, ou 4 avec Instinct des morts. Le crédit est immédiat et les âmes suivent ensuite le plafond, l’Éveil et les pertes ordinaires. L’entraînement conserve son compteur de parfaites sans créditer d’âmes.

L’hôte confirme et récompense une seule fois par esquive. Les améliorations d’esquive conservent leurs effets. En coop, le témoin de contre du Sabreur est transmis aux répliques et l’avance du Mage suit l’état de mouvement du héros prédit. La Faucheuse réutilise la jauge déjà répliquée. Les champs ajoutés sont facultatifs. Le protocole et la sauvegarde gardent leur format.

La suite `suite_combat_bonus_esquive.gd` couvre le crédit unique, la consommation et l’expiration, le témoin répliqué, la prédiction du Mage et les gains exacts de la Faucheuse. Exécution Godot réservée à GitHub Actions.
