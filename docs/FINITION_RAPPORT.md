# Finition visuelle

| Gravité | Constat | Vérification recommandée |
|---|---|---|
| Moyenne | Sabreur et Mage ont chacun un atterrissage d’une image (80 ms) et un relevé de deux images (250 ms). Les poses gardent les cadres 96 × 64 et le pivot (48, 56). L’atterrissage part au contact du sol et le relevé quand l’allié rend le contrôle. Une action de combat reste prioritaire. Collisions, verrous et valeurs d’équilibrage conservés. [Sabreur, rangées 14–15](../scripts/visual/sprite_catalog.gd#L25) · [Mage, rangées 10–11](../scripts/visual/sprite_catalog.gd#L43) · [Durées visuelles](../scripts/visual/hero_art.gd#L7) · [Relève](../scripts/heroes/hero.gd#L156) · [Contact](../scripts/heroes/hero.gd#L387) · [Priorités](../scripts/visual/hero_art.gd#L113) | Observer l’appui sur les gradins, le redressement et l’enchaînement immédiat avec saut ou attaque, des deux côtés. |
| Moyenne | Huit reliques et trois techniques ont chacune une icône RGBA de 16 × 16. L’inventaire du HUD et le comparatif de remplacement conservent les noms, descriptions et commandes. Le piédestal montre le nom près de l’icône quand son destinataire s’y tient. [Inventaire](../scripts/ui/hud.gd#L446) · [Comparatif](../scripts/ui/hud.gd#L461) · [Piédestal](../scripts/world/reward_pedestal.gd#L145) | Vérifier les 5 slots remplis, le texte agrandi et les offres côte à côte en duo. Juger le contraste des pictogrammes et des télégraphes en combat intense (T-20). |
| Moyenne, validation en attente | L’hôte choisit la pose et peut envoyer sa durée restante dans le champ facultatif `pose`. Le protocole reste à 5. Avec un hôte ancien, l’invité peut déduire le relevé du retour depuis l’état à terre. L’atterrissage dédié requiert un hôte mis à jour en coop. Les sauvegardes conservent leur format. [Émission](../scripts/heroes/hero.gd#L465) · [Lecture](../scripts/heroes/hero.gd#L488) · [Protocole](../scripts/net/net_sync.gd#L34) · [Reprise](../scripts/arena/test_arena.gd#L1831) | Faire tourner les suites hors ligne et réseau sur GitHub Actions. Observer en duo la synchronisation du relevé et la lisibilité à taille réelle. |

Les trois cels du Sabreur viennent de la [source du relais](../art/heroes/_sources/finition.png). Ceux du Mage viennent d’une [nouvelle source ImageGen](../art/heroes/_sources/mage/finition.png), générée avec la [locomotion du Mage V3](../art/heroes/_sources/mage/locomotion.png) comme référence. Le fond vert a été converti en transparence avant la découpe. Le cadrage indique une hauteur de 24 px à l’atterrissage, puis de 27 et 31 px au relevé. Le générateur reprend la découpe par rectangle, l’ancrage, la réduction au plus proche voisin et la palette du Mage V3. Les deux masques de clan sont générés par teinte et filtre majoritaire. La comparaison avec la base main confirme que toutes les anciennes rangées des deux planches et de leurs quatre masques sont identiques pixel pour pixel. Les onze icônes sont identiques aux PNG du relais. [Cadrage du Mage](../art/heroes/_sources/mage/cadrage.json#L12) · [Découpe du Mage](../tools/gen_heros_v3_mage.py#L64) · [Masques V3](../tools/gen_clan_regions_v3.py#L72)

La [planche de contrôle](controles/finition_planche.png) montre les poses à ×1 et ×2 et les icônes à ×1 et ×3. La [suite finition](../tests/suite_finition.gd#L7) couvre les poses, les masques, la copie hors ligne des états hôte/invité, les anciens instantanés, l’inventaire et le tirage à graine fixe. Elle est branchée en [fin de lanceur](../tests/test_runner.gd#L119). Godot et les suites restent à lancer sur GitHub Actions. L’import en moteur, les retours à la ligne du HUD et la lisibilité en mouvement restent à vérifier.

## Reproduction avec Python et Pillow

```sh
python3 tools/gen_heros_v3_mage.py
python3 tools/gen_clan_regions_v3.py sabreur mage
python3 tools/gen_finition.py
python3 tools/gen_heros_v3_mage.py --check
python3 tools/gen_heros_v3_sabreur.py --check
```

Les deux contrôles passent. La lecture statique du catalogue et des PNG confirme l’occupation de chaque case, les appuis à y = 56 pour les nouvelles poses et les durées exactes de 80 et 250 ms, égales aux fenêtres visuelles.

## Prompt ImageGen du Mage

> Create one 1536x1024 source atlas with exactly 3 separate side-view pixel-art game sprite cels in one horizontal row, centers around x=256,768,1280 and same ground baseline. Match the attached Mage V3 locomotion character precisely: right facing, same distinct long floppy indigo mage cap with pale blue band, same proportions, dark outline, long brown hair, blue coat with pale blue trim, dark brown boots, short brown staff with blue-grey metal cap. First cel: landing impact in a deep crouch on both boots, bent knees, forward lean while still gripping staff. Second cel: beginning to get up from a fall, one knee on ground, one foot planted, torso leaned, using the staff for support. Third cel: getting up through a half-standing position, knees slightly bent, staff held in front, matching the idle pose as next frame. Keep identical character scale and proportions throughout, different heights due solely to the poses, three complete uncropped silhouettes with large gaps. Pure flat bright chroma green #00ff00 backdrop for keying, no floor, dust, shadows, text, gradients or other objects.
