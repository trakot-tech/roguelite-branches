extends Node
## Tests J1-a. Lancer : godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn
## Code de sortie 0 = tous les tests passent.

const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/training_dummy.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FLOOR_Y: float = 320.0

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	Bestiary.enabled = false  # suites V1 : rencontres d'origine ; la suite du bestiaire le réactive
	await _run_all()
	print("RESULTAT : %d ok, %d echec(s)" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func check(condition: bool, label: String, contexte: Dictionary = {}) -> void:
	if not contexte.is_empty():
		label += "\tRECETTE " + JSON.stringify(contexte)
	if condition:
		_passed += 1
		print("  ok    ", label)
	else:
		_failed += 1
		printerr("  ECHEC ", label)


func _run_all() -> void:
	# Parcours des Puits (17/12) : les suites historiques déroulent l'ancien plan (Entrée, Cachot, Descente, Antre, Sortie).
	# Seule suite_parcours_cloisons.gd force le parcours réel (carte « Cloisons ») sur ses arènes.
	TestArena.historical_puits_default = true
	# Lancement ciblé d'une seule suite : ... test_runner.tscn -- --only=res://tests/suite_j8b_u7.gd
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			await _suite(arg.substr(7))
			return
	test_display_settings()
	test_input_map()
	test_cooldown()
	test_health()
	await test_jump(SABREUR)
	await test_jump(MAGE)
	await test_sabreur_combo()
	await _suite("res://tests/suite_cb_20261217_07.gd")
	await test_sabreur_air_attack()
	await test_sabreur_zone_cooldown()
	await test_mage_projectile()
	await _suite("res://tests/suite_cb_20261217_02.gd")
	await test_mage_zone_telegraph()
	await test_mage_moves_while_casting()
	await _suite("res://tests/suite_cb_20261217_05.gd")
	await test_dodge_iframes(SABREUR)
	await test_dodge_iframes(MAGE)
	await test_mage_air_blink_up()
	await _suite("res://tests/suite_cb_20261217_06.gd")
	print("--- J1-b ---")
	await (preload("res://tests/suite_j1b.gd").new()).run(self)
	print("--- J2 (hors reseau) ---")
	await (preload("res://tests/suite_j2.gd").new()).run(self)
	print("--- J3 (hors reseau) ---")
	await (preload("res://tests/suite_j3.gd").new()).run(self)
	print("--- J4 (hors reseau) ---")
	await (preload("res://tests/suite_j4.gd").new()).run(self)
	print("--- J5-a (chefs, repaire, terrain generique) ---")
	await (preload("res://tests/suite_j5a.gd").new()).run(self)
	print("--- J5-b (reliques, techniques, butin) ---")
	await (preload("res://tests/suite_j5b.gd").new()).run(self)
	print("--- J5-c (synergies Sabreur / Mage) ---")
	await (preload("res://tests/suite_j5c.gd").new()).run(self)
	print("--- J5 final (non-regression des 3 defauts) ---")
	await (preload("res://tests/suite_j5_final.gd").new()).run(self)
	print("--- J6 (surnaturel, sauvegarde, reprise) ---")
	await _suite("res://tests/suite_j6.gd")
	print("--- J6 stabilisation (fermeture volontaire, camps depuis A et B) ---")
	await _suite("res://tests/suite_j6_stab.gd")
	print("--- J7 (version testable par un humain) ---")
	await _suite("res://tests/suite_j7.gd")
	print("--- V1 (mandat autonome : version Web, completions T-xx) ---")
	await _suite("res://tests/suite_v1.gd")
	print("--- J8-b unite 6 (generation par tranches, plafond d'essais, repli) ---")
	await _suite("res://tests/suite_j8b_gen.gd")
	print("--- J8-b unite 6b (reservoir de cartes prevalidees) ---")
	await _suite("res://tests/suite_j8b_pool.gd")
	print("--- J8-b unite 4 (mode de carte epingle, reprise reelle) ---")
	await _suite("res://tests/suite_j8b_resume.gd")
	print("--- J8-b unite 7 (fond peint J8, sites fixes habilles : avant/apres) ---")
	await _suite("res://tests/suite_j8b_u7.gd")
	print("--- J8-b unite 7b (montagne creusee : aucune plateforme flottante, b1 en profondeur) ---")
	await _suite("res://tests/suite_j8b_u7b.gd")
	print("--- J8-b unites 8 a 10 (sites creuses : refuge, carrefour, repaire) ---")
	await _suite("res://tests/suite_j8b_u8_u10.gd")
	print("--- J8-b unite 11 (atlas peint, fond de caverne) ---")
	await _suite("res://tests/suite_j8b_u11.gd")
	print("--- J8-b unite 12 (interrupteur Terrain du menu, recette humaine) ---")
	await _suite("res://tests/suite_j8b_u12.gd")
	print("--- Manette PS5 (noms PlayStation) ---")
	await _suite("res://tests/suite_manette_ps.gd")
	print("--- PNJ (sprites, placement, repliques, conversation) ---")
	await _suite("res://tests/suite_pnj.gd")
	print("--- Debut guide (etapes au vrai geste, J7 et J8, coop, passage) ---")
	await _suite("res://tests/suite_debut_guide.gd")
	await _suite("res://tests/suite_cb24_help_scroll.gd")
	await _suite("res://tests/suite_cb28_progression_oracle.gd")
	await _suite("res://tests/suite_cb24_help_movement.gd")
	await _suite("res://tests/suite_cb24_guide_input.gd")
	print("--- Decors places automatiquement (J7 et J8) ---")
	await _suite("res://tests/suite_decor.gd")
	print("--- Puits Cloisons (donnees, geometrie, arene) ---")
	await _suite("res://tests/suite_puits_cloisons.gd")
	print("--- Parcours Refuge, Puits Cloisons, Foret (graphe, seuils, reprise) ---")
	await _suite("res://tests/suite_parcours_cloisons.gd")
	print("--- Première expédition : cloche, traversée, Charognard ---")
	await _suite("res://tests/suite_expedition_cloche.gd")
	await _suite("res://tests/suite_expedition_debut.gd")
	await _suite("res://tests/suite_expedition_combat_continu.gd")
	await _suite("res://tests/suite_charognard_trois_heros.gd")
	print("--- Polices pixel (glyphes, tailles entieres, dialogues) ---")
	await _suite("res://tests/suite_polices.gd")
	print("--- Progression permanente de l’invité ---")
	await _suite("res://tests/suite_invite_profil.gd")
	print("--- Repère de la Vanne et introduction surnaturelle ---")
	await _suite("res://tests/suite_repere_intro.gd")
	print("--- Maitrise temporaire par usage ---")
	await _suite("res://tests/suite_maitrise.gd")
	print("--- Parcours web (pilote inactif par defaut) ---")
	await _suite("res://tests/suite_parcours_web.gd")
	print("--- HUD combat (coop, reliques, accessibilité, fond) ---")
	await _suite("res://tests/suite_hud_combat.gd")
	print("--- Mystere facultatif de la ligne d’ambre ---")
	await _suite("res://tests/suite_mystere.gd")
	print("--- Membres de clans ---")
	await _suite("res://tests/suite_clans.gd")
	print("--- Factions (témoins, rapports et territoire) ---")
	await _suite("res://tests/suite_factions.gd")
	print("--- Butin regional ---")
	await _suite("res://tests/suite_butin.gd")
	print("--- Cycles et mysteres (brume, filet d'avant) ---")
	await _suite("res://tests/suite_cycles.gd")
	print("--- Finition visuelle ---")
	await _suite("res://tests/suite_finition.gd")
	print("--- Recette candidate ---")
	await _suite("res://tests/suite_recette.gd")
	print("--- Décors de la brume ---")
	await _suite("res://tests/suite_brume_decors.gd")
	print("--- Preuves automatiques (manette PS5 : mappage des actions, pilote du Mage, fumée exportée) ---")
	await _suite("res://tests/suite_preuves_auto.gd")
	print("--- Équilibrage du bot Mage contre les Crêtes ---")
	await _suite("res://tests/suite_equilibrage.gd")
	print("--- Arbitrages délégués ---")
	await _suite("res://tests/suite_arbitrages.gd")
	print("--- Manette V2 ---")
	await _suite("res://tests/suite_manette_v2.gd")
	await _suite("res://tests/suite_manette_menus.gd")
	await _suite("res://tests/suite_cb22_menu_copy.gd")
	await _suite("res://tests/suite_cb22_finisher_help.gd")
	print("--- Sabreur V2 ---")
	await _suite("res://tests/suite_sabreur_v2.gd")
	print("--- Mage V2 ---")
	await _suite("res://tests/suite_mage_v2.gd")
	print("--- Bestiaire V2 ---")
	await _suite("res://tests/suite_bestiaire.gd")
	print("--- Progression V2 ---")
	await _suite("res://tests/suite_progression_v2.gd")
	print("--- P04 G09 (migration explicite, sans effet sur le jeu) ---")
	await _suite("res://tests/suite_p04_g09_profile_migration.gd")
	await _suite("res://tests/suite_p04_g09_runtime.gd")
	await _suite("res://tests/suite_cb13_preserve_g09.gd")
	print("--- Faucheuse V3 ---")
	await _suite("res://tests/suite_faucheuse.gd")
	print("--- Masque des voies de la Faucheuse ---")
	await _suite("res://tests/suite_faucheuse_voies.gd")
	print("--- Juice (gel et secousse) ---")
	await _suite("res://tests/suite_juice.gd")
	print("--- Murmure V3.5 ---")
	await _suite("res://tests/suite_murmure.gd")
	print("--- Autel des branches ---")
	await _suite("res://tests/suite_autel.gd")
	print("--- Refonte V4 : socle sans conflit ---")
	await _suite("res://tests/suite_v4_socle.gd")
	print("--- V4 (graphe du monde et déroulé) ---")
	await _suite("res://tests/suite_v4_graphe.gd")
	print("--- Refonte V4 : première tranche (les Puits) ---")
	await _suite("res://tests/suite_v4_tranche.gd")
	print("--- Refonte V4 : reliques ---")
	await _suite("res://tests/suite_v4_reliques.gd")
	print("--- Refonte V4 : autels ---")
	await _suite("res://tests/suite_v4_autels.gd")
	print("--- Refonte V4 : quête de la Faucheuse ---")
	await _suite("res://tests/suite_v4_quete.gd")
	print("--- Refonte V4 : mini-boss des Puits ---")
	await _suite("res://tests/suite_v4_miniboss.gd")
	print("--- Refonte V4 : faune des biomes ---")
	await _suite("res://tests/suite_v4_faune.gd")
	print("--- Refonte V4 : plan du refuge ---")
	await _suite("res://tests/suite_v4_refuge.gd")
	print("--- Refonte V4 : autels en jeu ---")
	await _suite("res://tests/suite_v4_autels_jeu.gd")
	print("--- Refonte V4 : commandes de combat ---")
	await _suite("res://tests/suite_combat_commandes.gd")
	print("--- Refonte V4 : esquive parfaite ---")
	await _suite("res://tests/suite_combat_esquive.gd")
	await _suite("res://tests/suite_corde.gd")
	print("--- Refonte V4 : retour du mannequin ---")
	await _suite("res://tests/suite_combat_mannequin.gd")
	await _suite("res://tests/suite_cb_20261217_04.gd")
	print("--- Génération V4 : plan minimal des Puits ---")
	await _suite("res://tests/suite_gen_plan.gd")
	print("--- Génération V4 : définitions chargeables des Puits ---")
	await _suite("res://tests/suite_gen_chargement.gd")
	print("--- Génération V4 : reprise et format ---")
	await _suite("res://tests/suite_gen_reprise.gd")
	print("--- Génération V4 : parcours des Puits ---")
	await _suite("res://tests/suite_gen_parcours.gd")
	print("--- Génération V4 : tirage et repli des Puits ---")
	await _suite("res://tests/suite_gen_tirage.gd")
	print("--- Génération V4 : détour, retour et raccourci ---")
	await _suite("res://tests/suite_gen_retours.gd")
	print("--- Génération V4 : carte locale des Puits ---")
	await _suite("res://tests/suite_gen_carte_locale.gd")
	print("--- Génération V4 : téléporteurs des Puits ---")
	await _suite("res://tests/suite_gen_teleporteurs.gd")
	print("--- Génération V4 : premier secret des Puits ---")
	await _suite("res://tests/suite_gen_secret.gd")
	print("--- Génération V4 : halte d’autel des Puits ---")
	await _suite("res://tests/suite_gen_autel.gd")
	print("--- Génération V4 : marchand de soins des Puits ---")
	await _suite("res://tests/suite_gen_soins.gd")
	print("--- Génération V4 : boutique de reliques des Puits ---")
	await _suite("res://tests/suite_gen_boutique_reliques.gd")
	print("--- Génération V4 : mesure des Puits ---")
	await _suite("res://tests/suite_gen_mesures.gd")
	print("--- Génération V4 : plan des Crêtes ---")
	await _suite("res://tests/suite_gen_cretes.gd")
	print("--- Génération V4 : plan de la Forêt ---")
	await _suite("res://tests/suite_gen_foret.gd")
	print("--- Génération V4 : trois départs au Refuge ---")
	await _suite("res://tests/suite_gen_departs.gd")
	print("--- Génération V4 : destinations après boss ---")
	await _suite("res://tests/suite_gen_destinations.gd")
	print("--- Génération V4 : condition de route secrète ---")
	await _suite("res://tests/suite_gen_route_secrete.gd")
	print("--- Refonte V4 : mini-boss des Crêtes ---")
	await _suite("res://tests/suite_v4_miniboss_cretes.gd")
	print("--- Refonte V4 : mini-boss de la Forêt ---")
	await _suite("res://tests/suite_v4_miniboss_foret.gd")
	print("--- Génération V4 : âmes des Crêtes et de la Forêt ---")
	await _suite("res://tests/suite_gen_ames.gd")
	print("--- Refonte V4 : montage de la mesure solo du Geôlier ---")
	await _suite("res://tests/suite_geolier_mesure.gd")
	print("--- Refonte V4 : Geôlier, salle de test, phases, poses et enchaînements ---")
	await _suite("res://tests/suite_geolier.gd")
	print("--- Refonte V4 : cadence des animations du Geôlier ---")
	await _suite("res://tests/suite_geolier_animations.gd")
	print("--- Refonte V4 : activation du Geôlier en expédition ---")
	await _suite("res://tests/suite_geolier_activation.gd")
	print("--- Refonte V4 : réglage du Geôlier ---")
	await _suite("res://tests/suite_geolier_reglage.gd")
	print("--- Refonte V4 : grille retardée du Geôlier à distance ---")
	await _suite("res://tests/suite_geolier_distance.gd")
	print("--- Geôlier : approche des robots depuis le Carrefour ---")
	await _suite("res://tests/suite_geolier_ci.gd")
	print("--- Robot du Mage : sortie de grille contre un pilier ---")
	await _suite("res://tests/suite_robot_mur.gd")
	await _suite("res://tests/suite_corruption_lot1.gd")
	await _suite("res://tests/suite_corruption_lot2.gd")
	await _suite("res://tests/suite_corruption_lot3.gd")
	await _suite("res://tests/suite_corruption_lot4.gd")
	await _suite("res://tests/suite_combat_sabreur.gd")
	await _suite("res://tests/suite_combat_mage.gd")
	await _suite("res://tests/suite_combat_faucheuse.gd")
	await _suite("res://tests/suite_combat_bonus_esquive.gd")
	await _suite("res://tests/suite_combat_parade.gd")
	await _suite("res://tests/suite_combat_parade_boss.gd")
	await _suite("res://tests/suite_combat_charge.gd")
	await _suite("res://tests/suite_combat_ultime.gd")
	await _suite("res://tests/suite_combat_ultime_sabreur.gd")
	await _suite("res://tests/suite_combat_ultime_mage.gd")
	await _suite("res://tests/suite_combat_ultime_faucheuse.gd")
	await _suite("res://tests/suite_combat_choix.gd")
	await _suite("res://tests/suite_combat_etat.gd")
	await _suite("res://tests/suite_poses_sabreur.gd")
	await _suite("res://tests/suite_poses_mage.gd")
	await _suite("res://tests/suite_poses_faucheuse.gd")
	await _suite("res://tests/suite_gen_visible_lot1.gd")
	await _suite("res://tests/suite_gen_visible_correctifs.gd")
	await _suite("res://tests/suite_combat_mage_esquive.gd")
	await _suite("res://tests/suite_gen_visible_lot2.gd")
	await _suite("res://tests/suite_tests_reseau_fiables.gd")
	await _suite("res://tests/suite_puits_descente_blocage.gd")
	await _suite("res://tests/suite_puits_robots_second_passage.gd")
	await _suite("res://tests/suite_puits_reprise_web.gd")
	await _suite("res://tests/suite_gen_visible_lot3.gd")
	await _suite("res://tests/suite_cretes_robots.gd")
	await _suite("res://tests/suite_cretes_arrivees.gd")
	await _suite("res://tests/suite_gen_visible_lot4.gd")
	await _suite("res://tests/suite_coop_biomes_lot1.gd")
	await _suite("res://tests/suite_coop_biomes_lot2.gd")
	await _suite("res://tests/suite_coop_biomes_lot3.gd")
	await _suite("res://tests/suite_coop_biomes_lot4.gd")
	await _suite("res://tests/suite_coop_biomes_lot5.gd")
	await _suite("res://tests/suite_coop_biomes_geometrie.gd")
	await _suite("res://tests/suite_coop_biomes_lot6.gd")
	await _suite("res://tests/suite_coop_biomes_lot7.gd")
	await _suite("res://tests/suite_coop_biomes_relecture.gd")
	await _suite("res://tests/suite_coop_rescue.gd")
	await _suite("res://tests/suite_coop_biomes_ci.gd")
	await _suite("res://tests/suite_coop_biomes_reprise_arme.gd")
	await _suite("res://tests/suite_coop_biomes_ci_reseau.gd")
	await _suite("res://tests/suite_coop_biomes_ci4.gd")
	await _suite("res://tests/suite_souverain_lot1.gd")
	await _suite("res://tests/suite_esprit_lot1.gd")
	await _suite("res://tests/suite_final_lot1.gd")
	await _suite("res://tests/suite_final_lot2.gd")
	await _suite("res://tests/suite_final_lot3.gd")
	await _suite("res://tests/suite_final_lot6.gd")
	await _suite("res://tests/suite_souverain_fuite.gd")
	await _suite("res://tests/suite_final_lot5.gd")
	await _suite("res://tests/suite_souverain_lot2.gd")
	await _suite("res://tests/suite_esprit_lot2.gd")
	await _suite("res://tests/suite_final_lot4.gd")
	await _suite("res://tests/suite_final_lot7.gd")
	await _suite("res://tests/suite_organica_lot1.gd")
	print("--- Organica, lot 2 (graphe orienté) ---")
	await _suite("res://tests/suite_organica_lot2.gd")
	print("--- Organica, lot 3 (terrain et contraction) ---")
	await _suite("res://tests/suite_organica_lot3.gd")
	print("--- Organica, grille continue (données uniquement) ---")
	await _suite("res://tests/suite_organica_grid_layout.gd")
	await _suite("res://tests/suite_organica_block_stream.gd")
	await _suite("res://tests/suite_organica_block_mount.gd")
	await _suite("res://tests/suite_organica_grid_terrain.gd")
	await _suite("res://tests/suite_organica_block_wire.gd")
	await _suite("res://tests/suite_organica_minimap.gd")
	print("--- Organica, lot 4 (reprises et carte mémoire) ---")
	await _suite("res://tests/suite_organica_lot4.gd")
	print("--- Organica, lot 6 (hostilité et premier cœur) ---")
	await _suite("res://tests/suite_organica_lot6.gd")
	print("--- Organica, lot 7 (les 6 autres cœurs) ---")
	await _suite("res://tests/suite_organica_lot7.gd")
	await _suite("res://tests/suite_cb45_organica_heart_art.gd")
	print("--- Organica, lot 8 (mutations et serviteurs) ---")
	await _suite("res://tests/suite_organica_lot8.gd")
	print("--- Organica, lot 9 (espèces en combat) ---")
	await _suite("res://tests/suite_organica_lot9.gd")
	print("--- Organica, H-4 (monstres dans les salles) ---")
	await _suite("res://tests/suite_organica_h4.gd")
	print("--- Organica, lot 10 (Cœur primordial) ---")
	await _suite("res://tests/suite_organica_lot10.gd")
	print("--- Organica, lot 11 (Ver originel) ---")
	await _suite("res://tests/suite_organica_lot11.gd")
	await _suite("res://tests/suite_cb45_organica_fate_art.gd")
	await _suite("res://tests/suite_organica_worm_boss.gd")
	print("--- Organica, lot 13 (combat à trois et sorties) ---")
	await _suite("res://tests/suite_organica_lot13.gd")
	print("--- Organica, lot 14 (reliques) ---")
	await _suite("res://tests/suite_organica_lot14.gd")
	print("--- Organica, lot 16 (Chambre des Jumeaux) ---")
	await _suite("res://tests/suite_organica_lot16.gd")
	await _suite("res://tests/suite_organica_choix0812.gd")
	await _suite("res://tests/suite_organica_h9.gd")
	await _suite("res://tests/suite_organica_web_preview.gd")
	await _suite("res://tests/suite_organica_room_bench.gd")
	await _suite("res://tests/suite_organica_coeur_blesse.gd")
	await _suite("res://tests/suite_p04_b00_trace.gd")
	await _suite("res://tests/suite_cb15_b6_inputs.gd")
	await _suite("res://tests/suite_cb15_b5_hook.gd")
	await _suite("res://tests/suite_p04_b02_sabreur.gd")
	await _suite("res://tests/suite_gf_m03_pas.gd")
	await _suite("res://tests/suite_gf_m02_tampon.gd")
	await _suite("res://tests/suite_essai_web.gd")
	await _suite("res://tests/suite_production04_preview.gd")
	await _suite("res://tests/suite_p04_b03_faucheuse_mage.gd")
	await _suite("res://tests/suite_cb_20261217_03.gd")
	await _suite("res://tests/suite_p04_g01_releve.gd")
	await _suite("res://tests/suite_p04_g03_economie.gd")
	await _suite("res://tests/suite_coffre_libre.gd")
	await _suite("res://tests/suite_p04_g04_troncon.gd")
	await _suite("res://tests/suite_p04_g04_live.gd")
	await _suite("res://tests/suite_p04_g04_launch.gd")
	await _suite("res://tests/suite_g02_poulie.gd")
	await _suite("res://tests/suite_p04_b05_pression.gd")
	await _suite("res://tests/suite_cb21_p1_beast_contact.gd")
	await _suite("res://tests/suite_cb21_pressure_queue.gd")
	await _suite("res://tests/suite_cb23_pressure_tickets.gd")
	await _suite("res://tests/suite_p04_g05_poulie.gd")
	await _suite("res://tests/suite_p04_g07_climat.gd")
	await _suite("res://tests/suite_p04_g07_reperes.gd")
	await _suite("res://tests/suite_cb13_selective_profile.gd")
	await _suite("res://tests/suite_p04_g08_factions.gd")
	await _suite("res://tests/suite_p04_g08_accueil.gd")
	await _suite("res://tests/suite_p04_b04_voies.gd")
	await _suite("res://tests/suite_p04_b03_mage.gd")
	await _suite("res://tests/suite_cb18_b3_input_queue.gd")
	await _suite("res://tests/suite_cb18_b4_defense.gd")
	await _suite("res://tests/suite_cb20_b4_mage_impact.gd")
	await _suite("res://tests/suite_ci_reseau.gd")
	await _suite("res://tests/suite_cb12_safe_data.gd")
	await _suite("res://tests/suite_cb12_save_visibility.gd")
	await _suite("res://tests/suite_cb12_release_fixtures.gd")
	await _suite("res://tests/suite_cb19_f1_murmure.gd")
	await _suite("res://tests/suite_cb19_f3_organica_bounds.gd")
	await _suite("res://tests/suite_cb23_remap_robuste.gd")
	await _suite("res://tests/suite_organica_porte_bouton.gd")
	await _suite("res://tests/suite_organica_bloc_bench.gd")
	await _suite("res://tests/suite_cb30_remote_silence.gd")
	await _suite("res://tests/suite_cb32_g09_recovery.gd")
	await _suite("res://tests/suite_organica_block_camera.gd")
	await _suite("res://tests/suite_cb37_organica_block_recovery_model.gd")
	await _suite("res://tests/suite_cb37_organica_room_authority.gd")
	await _suite("res://tests/suite_cb38_organica_heart_departure.gd")
	await _suite("res://tests/suite_cb38_organica_corridors.gd")
	await _suite("res://tests/suite_cb38_organica_portal.gd")
	await _suite("res://tests/suite_cb39_organica_portal_minimap.gd")
	await _suite("res://tests/suite_cb39_organica_portal_placement.gd")
	await _suite("res://tests/suite_cb39_organica_terrain_delta.gd")
	await _suite("res://tests/suite_cb40_organica_fates.gd")
	await _suite("res://tests/suite_cb40_organica_recovery_anchor.gd")
	await _suite("res://tests/suite_cb40_organica_replica_retention.gd")
	await _suite("res://tests/suite_cb41_organica_heart_scars.gd")
	await _suite("res://tests/suite_cb41_organica_camera_cache.gd")
	await _suite("res://tests/suite_cb41_organica_occupancy_cache.gd")
	await _suite("res://tests/suite_cb43_organica_terrain_art.gd")
	await _suite("res://tests/suite_cb43_organica_heart_sprite.gd")
	await _suite("res://tests/suite_cb43_organica_ambience.gd")
	await _suite("res://tests/suite_cb45_organica_passages.gd")
	await _suite("res://tests/suite_cb46_organica_habillage.gd")
	await _suite("res://tests/suite_cb47_organica_membrane.gd")
	await _suite("res://tests/suite_cb44_organica_beast_atlas.gd")
	await _suite("res://tests/suite_refuge_backdrop.gd")
	print("--- E4 (PNJ du Refuge : halo, bulles d'ambiance, forgeronne) ---")
	await _suite("res://tests/suite_refuge_pnj.gd")
	await _suite("res://tests/suite_refuge_titre.gd")
	await _suite("res://tests/suite_refuge_bourg.gd")


# --- Aides ----------------------------------------------------------------

func _make_world() -> Node2D:
	var world := Node2D.new()
	add_child(world)
	var floor_body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4000, 40)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	floor_body.add_child(collision)
	floor_body.position = Vector2(1000, FLOOR_Y + 20)
	world.add_child(floor_body)
	return world


func _spawn_hero(world: Node2D, data: HeroData, x: float = 100.0) -> Hero:
	var hero: Hero = HERO_SCENE.instantiate()
	hero.use_device_input = false
	hero.data = data
	hero.position = Vector2(x, FLOOR_Y)
	world.add_child(hero)
	return hero


func _spawn_dummy(world: Node2D, x: float, y: float = FLOOR_Y) -> TrainingDummy:
	var dummy: TrainingDummy = DUMMY_SCENE.instantiate()
	dummy.position = Vector2(x, y)
	world.add_child(dummy)
	return dummy


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _cleanup(world: Node2D) -> void:
	# physics_frame seul ne garantit pas que queue_free a été traité.
	# Attendre la sortie de l'arbre empêche les héros de l'ancienne arène
	# de capter les récompenses et autres recherches par groupe du test suivant.
	if world.is_inside_tree():
		world.queue_free()
		await world.tree_exited
	else:
		world.queue_free()
	await _frames(1)


# --- Tests synchrones -----------------------------------------------------

func test_display_settings() -> void:
	check(ProjectSettings.get_setting("display/window/size/viewport_width") == 640, "affichage : largeur interne 640")
	check(ProjectSettings.get_setting("display/window/size/viewport_height") == 360, "affichage : hauteur interne 360")
	check(ProjectSettings.get_setting("display/window/stretch/mode") == "viewport", "affichage : stretch mode viewport")
	check(ProjectSettings.get_setting("display/window/stretch/scale_mode") == "integer", "affichage : echelle entiere")
	check(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter") == 0, "affichage : filtre nearest")


func test_input_map() -> void:
	for action: String in ["move_left", "move_right", "move_up", "move_down", "jump", "attack", "zone", "dodge", "interact"]:
		var events := InputMap.action_get_events(action) if InputMap.has_action(action) else []
		var has_key := events.any(func(e: InputEvent) -> bool: return e is InputEventKey)
		var has_pad := events.any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
		check(has_key and has_pad, "entrees : '%s' clavier + manette" % action)


func test_cooldown() -> void:
	var cd := Cooldown.new()
	check(cd.is_ready(), "recharge : prete au depart")
	cd.start(1.0)
	check(not cd.is_ready(), "recharge : bloquee apres start")
	cd.tick(0.6)
	check(not cd.is_ready() and is_equal_approx(cd.remaining, 0.4), "recharge : decompte partiel")
	cd.tick(0.5)
	check(cd.is_ready() and cd.remaining == 0.0, "recharge : prete, jamais negative")


func test_health() -> void:
	var h := Health.new()
	h.max_hp = 20
	add_child(h)
	var died_count: Array[int] = [0]
	h.died.connect(func() -> void: died_count[0] += 1)
	check(h.apply_damage(DamageInfo.make(5, &"t")) and h.hp == 15, "PV : degats appliques")
	h.grant_invulnerability(0.3)
	check(not h.apply_damage(DamageInfo.make(5, &"t")) and h.hp == 15, "PV : invulnerabilite bloque")
	h.tick(0.31)
	check(h.apply_damage(DamageInfo.make(50, &"t")) and h.hp == 0 and died_count[0] == 1, "PV : mort a 0, pas de negatif")
	check(not h.apply_damage(DamageInfo.make(5, &"t")) and died_count[0] == 1, "PV : pas de degats apres la mort")
	h.queue_free()


# --- Tests en simulation physique -----------------------------------------

func test_jump(data: HeroData) -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, data)
	await _frames(5)
	check(hero.is_on_floor(), "%s : au sol au depart" % data.display_name)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await _frames(15)
	check(hero.position.y < FLOOR_Y - 30.0, "%s : saut (hauteur %.0f px)" % [data.display_name, FLOOR_Y - hero.position.y])
	hero.intent.jump_held = false
	await _frames(70)
	check(hero.is_on_floor(), "%s : retombe au sol" % data.display_name)
	await _cleanup(world)


func test_sabreur_combo() -> void:
	await _suite("res://tests/suite_cb_20261217_01.gd")


func test_sabreur_air_attack() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, SABREUR, 100.0)
	var dummy := _spawn_dummy(world, 125.0)
	await _frames(5)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await _frames(6)
	check(not hero.is_on_floor(), "Sabreur : en l'air avant l'attaque aerienne")
	hero.intent.attack_pressed = true
	await _frames(2)
	check(dummy.total_damage == 10, "Sabreur : attaque aerienne touche (degats %d)" % dummy.total_damage)
	await _cleanup(world)


func test_sabreur_zone_cooldown() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, SABREUR, 100.0)
	var behind := _spawn_dummy(world, 60.0)
	var front := _spawn_dummy(world, 140.0)
	await _frames(5)
	hero.intent.zone_pressed = true
	await _frames(2)
	check(behind.total_damage == SabreurKit.ZONE_DAMAGE and front.total_damage == SabreurKit.ZONE_DAMAGE, "Sabreur : onde tranchante touche devant et derriere")
	check(not hero.zone_cd.is_ready(), "Sabreur : zone en recharge")
	await _frames(20)
	hero.intent.zone_pressed = true
	await _frames(2)
	check(front.total_damage == SabreurKit.ZONE_DAMAGE, "Sabreur : zone refusee pendant la recharge")
	await _frames(230)
	hero.intent.zone_pressed = true
	await _frames(2)
	check(front.total_damage == SabreurKit.ZONE_DAMAGE, "Sabreur : zone encore refusee apres 4 s (recharge V2 : 5 s)")
	await _frames(60)
	hero.intent.zone_pressed = true
	await _frames(2)
	check(front.total_damage == 2 * SabreurKit.ZONE_DAMAGE, "Sabreur : zone disponible apres 5 s")
	await _cleanup(world)


func test_mage_projectile() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, MAGE, 100.0)
	var dummy := _spawn_dummy(world, 260.0)
	await _frames(5)
	hero.intent.attack_pressed = true
	await _frames(3)
	check(world.get_children().any(func(n: Node) -> bool: return n is Projectile), "Mage : projectile cree")
	await _frames(60)
	check(dummy.total_damage == MageKit.PROJ_DAMAGE, "Mage : projectile touche a distance (degats %d)" % dummy.total_damage)
	check(not world.get_children().any(func(n: Node) -> bool: return n is Projectile), "Mage : projectile detruit apres impact")
	await _cleanup(world)


func test_mage_zone_telegraph() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, MAGE, 100.0)
	var dummy := _spawn_dummy(world, 160.0)
	await _frames(5)
	hero.intent.zone_pressed = true
	await _frames(5)
	check(dummy.total_damage == 0, "Mage : zone telegraphiee (pas de degats immediats)")
	await _frames(15)
	check(dummy.total_damage == 20, "Mage : zone explose apres le delai (degats %d)" % dummy.total_damage)
	check(not hero.zone_cd.is_ready(), "Mage : zone en recharge")
	await _cleanup(world)


func test_mage_moves_while_casting() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, MAGE, 100.0)
	await _frames(5)
	var start_x: float = hero.position.x
	hero.intent.move = 1.0
	hero.intent.attack_held = true
	hero.intent.attack_pressed = true
	var projectiles_seen: int = 0
	for i: int in 30:
		await _frames(1)
		projectiles_seen = maxi(projectiles_seen, world.get_children().filter(func(n: Node) -> bool: return n is Projectile).size())
	check(hero.position.x - start_x > 40.0, "Mage : avance en tirant (%.0f px en 0,5 s)" % (hero.position.x - start_x))
	check(projectiles_seen >= 2, "Mage : tir maintenu (%d projectiles simultanes)" % projectiles_seen)
	await _cleanup(world)


func test_dodge_iframes(data: HeroData) -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, data, 100.0)
	await _frames(5)
	var start_x: float = hero.position.x
	hero.intent.dodge_pressed = true
	await _frames(2)
	check(hero.is_dodging() and hero.health.is_invulnerable(), "%s : esquive active et invulnerable" % data.display_name)
	check(not hero.health.apply_damage(DamageInfo.make(10, &"t")), "%s : degats ignores pendant l'esquive" % data.display_name)
	await _frames(30)
	check(not hero.is_dodging() and not hero.health.is_invulnerable(), "%s : fin d'esquive et d'invulnerabilite" % data.display_name)
	check(hero.position.x - start_x > 45.0, "%s : distance d'esquive %.0f px" % [data.display_name, hero.position.x - start_x])
	check(hero.health.apply_damage(DamageInfo.make(10, &"t")) and hero.health.hp == 90, "%s : vulnerable apres l'esquive" % data.display_name)
	await _cleanup(world)


func test_mage_air_blink_up() -> void:
	var world := _make_world()
	var hero := _spawn_hero(world, MAGE, 100.0)
	await _frames(5)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await _frames(8)
	var y_before: float = hero.position.y
	hero.intent.aim = Vector2(0, -1)
	hero.intent.dodge_pressed = true
	await _frames(6)
	check(hero.position.y < y_before - 30.0, "Mage : esquive magique orientable vers le haut")
	await _frames(8)
	check(not hero.is_dodging() and not hero.is_on_floor(), "Mage : esquive terminee, toujours en l'air")
	hero.dodge_cd.reset()  # isole la regle « une esquive aerienne » de la recharge
	hero.intent.dodge_pressed = true
	await _frames(2)
	check(not hero.is_dodging(), "Mage : une seule esquive aerienne par saut")
	await _frames(90)
	check(hero.is_on_floor(), "Mage : retombe au sol")
	hero.dodge_cd.reset()
	hero.intent.dodge_pressed = true
	await _frames(2)
	check(hero.is_dodging(), "Mage : esquive rechargee a l'atterrissage")
	await _cleanup(world)


## Charge une suite ; une suite qui ne compile pas compte comme un ÉCHEC (jamais un succès muet).
func _suite(path: String) -> void:
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		check(false, "Suite %s chargee (erreur de compilation)" % path)
		return
	var existing: Array[Node] = get_children()
	print("QA_SUITE_BEGIN ", path)
	await script.new().run(self)
	# Une suite ayant laissé un monde en vie doit échouer explicitement ;
	# on l'enlève ensuite pour ne pas rendre les autres résultats trompeurs.
	for child: Node in get_children():
		if existing.has(child) or not is_instance_valid(child):
			continue
		if not child.is_queued_for_deletion():
			check(false, "Suite %s : nœud de test non libéré (%s)" % [path, child.name])
			child.queue_free()
		if child.is_inside_tree():
			await child.tree_exited
	print("QA_SUITE_END ", path)
