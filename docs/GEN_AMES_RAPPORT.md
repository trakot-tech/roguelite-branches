# Âmes des Crêtes et de la Forêt

Le Guetteur des remparts et la Souche noyée apparaissent sur sol plein dans les salles expérimentales solo. Les seuils de ces salles restent utilisables pendant leurs combats. Chaque défaite est enregistrée par poste dans l’état de visite. L’âme est attribuée une fois par biome et suit l’écriture de profil existante, y compris son alerte d’échec.

Les versions, empreintes et champs de reprise sont conservés. Une ancienne reprise peut charger le nouvel occupant à sa prochaine visite si le poste est encore libre. Le Ferrailleur et les seuils du mode publié conservent leurs chemins existants.

La suite `suite_gen_ames.gd` franchit les seuils depuis le Refuge, vérifie les sorties pendant que les mini-boss vivent, les victoires persistées dans le profil et le point de reprise, leur absence à la revisite, le Sanctuaire à trois âmes et une seconde victoire dans une autre expédition. Exécution Godot réservée à GitHub Actions.
