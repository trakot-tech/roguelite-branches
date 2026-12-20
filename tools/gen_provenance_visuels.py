#!/usr/bin/env python3
"""Inventorie chaque fichier sous art/, y compris les métadonnées et archives, et le son de la cloche."""
import argparse
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/PROVENANCE_VISUELS.md"
CC = "[CC BY 4.0](../art/LICENSE.md)"
IMAGEGEN = "Génération ChatGPT / ImageGen"
RULES = [
    (r"heroes/corde/(sabreur|mage|faucheuse)(_mask|_regions)?\.svg",
     "Pixel art vectoriel original, cadres sur la grille native et masques associés · tools/gen_cb18_corde.py"),
    (r"refuge/sol_raccord\.png", "Raccord généré à partir de refuge/physical.png (GPT de Bobby) → tools/gen_refuge_raccord_sol.gd"),
    (r"refuge/puits_roche_recadre\.png", "Génération ChatGPT (GPT de Bobby) pour Branches · handoff/2026-12-17 · recadrage 108 × 160 (532, 560) de puits_roche.png"),
    (r"refuge/day/jour_(0[0-9]|1[01])\.png",
     "Douze plans jour du Refuge repris à l’identique · 7f1bff7 · handoff/2026-12-17/refuge-premiere-arrivee/art/"),
    (r"expedition/cabane_facade\.png",
     "Façade créée pour Branches · 4c9fb09, b75dac2 · ouverture locale par ImageGen, recomposée dans la façade, ed1d550"),
    (r"expedition/cabane_sonneur\.png",
     "Décor intérieur de la cabane du sonneur créé pour Branches · 68f1db5"),
    (r"expedition/lisiere_(nuit\.webp|racine\.png)",
     "Fond nocturne et racine d’ancrage créés pour la sortie des Puits · e542ddb"),
    (r"expedition/lisiere_(sol\.webp|tronc\.png)",
     "Sol et tronc séparés pour le raccord de lisière de Branches · 4c9fb09"),
    (r"expedition/predateur/(charognard_atlas|sonneur)\.png",
     "Sprites distincts du Charognard et du sonneur, créés pour Branches · 68f1db5"),
    (r"refuge/.*", "Génération ChatGPT (GPT de Bobby) pour Branches · handoff/2026-12-17"),
    (r"decor/puits_cloisons/.*", "Génération ChatGPT (GPT de Bobby) pour Branches · handoff/2026-12-17"),
    (r"environment/organica/cb51_tendon_detail\.png", "Pixel art original : détail et animation du tendon CB51 → tools/gen_cb51_tendon_detail.py"),
    (r"environment/organica/cb50_counterforms\.png", "Pixel art original : silhouettes, contreformes et animation CB50 → tools/gen_cb50_counterforms.py"),
    (r"environment/organica/cb49_viscera\.png", "Pixel art original : planche CB49 dessinée à résolution native → tools/gen_cb49_viscera.py"),
    (r"enemies/organica/(_sources/)?(anticorps|assimile|devoreur|gardien|genitrice|gueule|oeil|parasite|sangsue|tisseur)\.png", IMAGEGEN + " → tools/gen_organica_beasts.py · docs/ORGANICA_HABILLAGE_LOT2.md"),
    (r"fonts/_sources/.*\.txt", "Grilles originales de la police Taille d’Eau · art/fonts/POLICES.md"),
    (r"fonts/taille_deau_(texte|titres)\.ttf", "Police Taille d’Eau · tools/gen_polices.py"),
    (r"environment/_sources/decor_.*\.json", "Recette de découpe · tools/gen_decor.py"),
    (r"heroes/mage/mage_sheet(_mask|_regions)?\.png",
     "Planches issues de la génération ChatGPT pour Branches : elfe noire et poses affinées, réassemblées et masquées · docs/ATLAS_MAGE_17_12.md"),
    (r"heroes/_sources/mage/cadrage\.json", "Recette de cadrage · tools/gen_heros_v3_mage.py"),
    (r"environment/_sources/(cave_fonds|mid_v2|refuge|carrefour|repaire|basses_terres|escarpement|title|j8_.*)\.png",
     IMAGEGEN + " · art/environment/STYLE.md, art/environment/TERRAIN_J8.md, tools/gen_cave_fonds.py"),
    (r"environment/_sources/decor_(basses_terres|carrefour|escarpement|refuge|repaire)\.png",
     "Planches de découpe · 49a7e17, tools/gen_decor.py · génération initiale à confirmer"),
    (r"environment/_sources/organica_(far|mid|heart)\.png", IMAGEGEN + " · docs/ORGANICA_HABILLAGE_LOT1.md"),
    (r"environment/organica/bowel_(far|mid|tiles|valve|shut|shortcut|exit)\.png", IMAGEGEN + " · préparation pixel art Organica · docs/ORGANICA_SURFACES_PASSAGES.md"),
    (r"environment/organica/heart\.png", IMAGEGEN + " → tools/gen_organica_art.py"),
    (r"environment/organica/hearts/(nerveux|blinde|corrosif|immunitaire|symbiotique|mutant|fx_acid|fx_nerve)\.png", IMAGEGEN + " · préparation pixel art Organica · docs/ORGANICA_COEURS_SECONDAIRES.md"),
    (r"environment/[^/]+/tiles\.png", "Dessin procédural · tools/gen_environment.py"),
    (r"environment/(title|[^/]+/(far|mid))\.png", IMAGEGEN + " → tools/gen_environment.py"),
    (r"environment/[^/]+/terrain_j8\.png", IMAGEGEN + " → tools/gen_terrain_atlas.py"),
    (r"environment/[^/]+/cave_far\.png", IMAGEGEN + " → tools/gen_cave_fonds.py"),
    (r"environment/[^/]+/decor\.(png|json)", "Planche et recette dans _sources → tools/gen_decor.py"),
    (r"npcs/(forgeronne|residente)/[^/]+\.png",
     "Génération ChatGPT (GPT de Bobby) pour Branches · handoff/2026-12-17 (décision du joueur du 17/12) → planches assemblées par tools/gen_npc_refuge.gd"),
    (r"npcs/_sources/[^/]+\.png", IMAGEGEN + " · art/npcs/NPCS.md"),
    (r"npcs/[^/]+/[^/]+\.png", IMAGEGEN + " → tools/gen_npc_sprites.py"),
    (r"heroes/_sources/finition\.png", IMAGEGEN + " · poses atterrissage/relevé → tools/gen_heros_v3_*.py (finition)"),
    (r"icons/loadout/[^/]+\.png", "Pixels posés un à un (12×12 dans 16×16) → tools/gen_finition.py"),
    (r"heroes/_sources/sabreur/poses_v4\.png", IMAGEGEN + " · docs/POSES_SABREUR_RAPPORT.md"),
    (r"heroes/_sources/mage/poses(_rayon)?_v4\.png", IMAGEGEN + " · docs/POSES_MAGE_RAPPORT.md"),
    (r"heroes/_sources/(heros_concepts|mage/[^/]+|sabreur/[^/]+)\.png", IMAGEGEN + " · 5c14699, 310104d, b08b2d2"),
    (r"heroes/_v1/.*\.png|enemies/_v1/.*\.png", "Archive du dessin procédural · tools/gen_sprites.py"),
    (r"heroes/_v2/[^/]+/[^/]+_regions\.png", "Masque de régions V2 · tools/gen_clan_regions_v2.py"),
    (r"heroes/sabreur/sabreur_sheet(_mask|_regions)?\.png",
     "Planches V3 conservées et 23 poses d’animatiques issues de la génération ChatGPT pour Branches, recalées et masquées · docs/ATLAS_SABREUR_17_12.md"),
    (r"heroes/[^/]+/[^/]+_regions\.png", "Masque de régions V3 · tools/gen_clan_regions_v3.py"),
    (r"heroes/_v2/mage/.*\.png", IMAGEGEN + " + V1 → tools/gen_heros_v2_mage.py"),
    (r"heroes/_v2/sabreur/.*\.png", IMAGEGEN + " + V1 → tools/gen_heros_v2_sabreur.py"),
    (r"heroes/mage/.*\.png", IMAGEGEN + " → tools/gen_heros_v3_mage.py"),
    (r"heroes/sabreur/.*\.png", IMAGEGEN + " → tools/gen_heros_v3_sabreur.py"),
    (r"heroes/_sources/faucheuse/poses_v4\.png", IMAGEGEN + " · docs/POSES_FAUCHEUSE_RAPPORT.md"),
    (r"heroes/_sources/faucheuse/voies\.png", IMAGEGEN + " · motifs détourés → tools/gen_faucheuse_voies.py"),
    (r"heroes/faucheuse/faucheuse_(sheet(_mask)?|voie_mask)\.png",
     "Génération ChatGPT pour Branches : robe noire, poses dérivées et faux séparée · docs/ATLAS_FAUCHEUSE_17_12.md"),
    (r"heroes/faucheuse/faucheuse_voie_mask\.png", IMAGEGEN + " · masque aligné par pose → tools/gen_faucheuse_voies.py"),
    (r"heroes/faucheuse/.*\.png", "Planche de référence V3 n° 04 (dossier du joueur) redessinée par ChatGPT/Codex + poses V4 ImageGen → tools/gen_heros_v3_faucheuse.py"),
    (r"enemies/_sources/(veilleur|retenue).png", IMAGEGEN + " · docs/FINAL_LOT4_RAPPORT.md"),
    (r"enemies/boss_final/(veilleur_poses(_mask)?|retenue).png", IMAGEGEN + " → tools/gen_final_sprites.py"),
    (r"enemies/_sources/esprit\.png", IMAGEGEN + " · docs/ESPRIT_LOT2_RAPPORT.md"),
    (r"enemies/boss_esprit/esprit_poses(_mask)?\.png", IMAGEGEN + " → tools/gen_esprit_sprites.py"),
    (r"enemies/_sources/souverain_(combat|retrait)\.png", IMAGEGEN + " · docs/SOUVERAIN_LOT2_RAPPORT.md"),
    (r"enemies/boss_cretes/souverain_poses(_mask)?\.png", IMAGEGEN + " → tools/gen_souverain_sprites.py"),
    (r"enemies/_sources/geolier\.png", IMAGEGEN + " · docs/GEOLIER_POSES_RAPPORT.md"),
    (r"enemies/geolier/geolier_sheet(_mask)?\.png", IMAGEGEN + " → tools/gen_geolier_sprites.py"),
    (r"enemies/_sources/geolier_(animations|transition)\.png", IMAGEGEN + " · docs/GEOLIER_ANIMATIONS_RAPPORT.md"),
    (r"enemies/geolier/geolier_animations(_mask)?\.png", IMAGEGEN + " → tools/gen_geolier_sprites.py"),
    (r"enemies/_sources/atlas\.png", IMAGEGEN + " · 5c14699"),
    (r"enemies/[^/]+/.*\.png", IMAGEGEN + " + V1 → tools/gen_ennemis_v2.py"),
    (r"props/_sources/autel_branches\.png", IMAGEGEN + " · docs/AUTEL_RAPPORT.md"),
    (r"props/autel_branches\.png", IMAGEGEN + " → tools/gen_autel.py"),
    (r"props/_sources/brume_(piquet|filet|voile)\.png", IMAGEGEN + " · docs/brume_decors_RAPPORT.md"),
    (r"props/brume_(decors|voile)\.png", IMAGEGEN + " → tools/gen_brume.py"),
    (r"props/_sources/atlas\.png", IMAGEGEN + " · art/environment/STYLE.md, 36f2c14"),
    (r"props/_sources/ambre\.png", "Planche source · tools/gen_ambre.py, b4bbdcc · génération initiale à confirmer"),
    (r"props/(ambre\.png|AMBRE_MANIFEST\.json)", "Planche source et dessin scripté → tools/gen_ambre.py"),
    (r"props/(guide_bag\.png|training_dummy\.png|GUIDE_MANIFEST\.json)",
     "Dessin du guide et manifeste · 49a7e17, art/props/GUIDE_MANIFEST.json · méthode à confirmer"),
    (r"props/(cretes|puits)_(carrier|defender|raider)\.png", IMAGEGEN + " + V1 → tools/gen_ennemis_v2.py"),
    (r"props/_v1/(cretes|puits)_(carrier|defender|raider)\.png", IMAGEGEN + " → tools/gen_props.py (archive)"),
    (r"props/(breakable_(basses_terres|carrefour|cracks|escarpement|repaire)|heal_icon|heal_source|lair_decor|lair_notch|reward_pedestal|sector_gate|water_reserve)\.png|props/MANIFEST\.json",
     IMAGEGEN + " → tools/gen_props.py"),
]


def provenance(rel):
    if rel.endswith(".import"):
        return f"Fiche d’import Godot de `{rel.removesuffix('.import')}`", "Métadonnées"
    if rel.endswith(".gdignore"):
        return "Marqueur Godot pour les planches sources", "Métadonnées"
    if rel.endswith(".md"):
        return "Documentation du dépôt", "Documentation"
    if re.fullmatch(r"vfx/[a-z_]+\.png", rel):
        return ("PixelFX 0.3.1 (patch-gg, commit 5294518), palettes et découpes de Branches → tools/vfx/bake_pixelfx.mjs",
                "MIT (© Patch ; parts © Hugo Duprez, © rehan-remade) · THIRD_PARTY_LICENSES.txt")
    for pattern, origin in RULES:
        if re.fullmatch(pattern, rel):
            return origin, CC if rel.endswith((".png", ".svg", ".webp", ".ttf", ".txt")) else "Métadonnées"
    return "Origine à documenter", CC if rel.endswith((".png", ".ttf")) else "À documenter"


def render():
    lines = ["# Provenance des visuels", "",
             "Inventaire généré par `tools/gen_provenance_visuels.py`.",
             "Crédit des visuels et des polices · **Roguelite Branches**.",
             "Les fiches techniques et les documents sont recensés pour assurer l’exhaustivité.",
             "Les mentions « à confirmer » signalent les étapes dont la provenance reste à vérifier.", "",
             "| Fichier | Origine | Licence ou type |", "| --- | --- | --- |"]
    unknown = []
    for path in sorted((ROOT / "art").rglob("*")):
        if path.is_file():
            rel = path.relative_to(ROOT / "art").as_posix()
            origin, license_or_type = provenance(rel)
            if origin == "Origine à documenter":
                unknown.append(f"art/{rel}")
            lines.append(f"| `art/{rel}` | {origin} | {license_or_type} |")
    lines.extend(["", "## Son de la cloche", "",
                  "Le tintement est une synthèse propre au projet ; la licence des images ne s’applique pas à l’audio.", "",
                  "| Fichier | Origine | Licence ou type |", "| --- | --- | --- |"])
    for filename, origin, kind in (
        ("expedition_cloche.wav",
         "Synthèse originale par résonances amorties · tools/gen_expedition_cloche.py · WAV mono, 24 kHz, 2,7 s",
         "Création du projet ; aucun échantillon tiers"),
        ("expedition_cloche.wav.import",
         "Fiche d’import Godot de `expedition_cloche.wav`", "Métadonnées"),
    ):
        rel = f"audio/{filename}"
        if not (ROOT / rel).is_file():
            unknown.append(rel)
        lines.append(f"| `{rel}` | {origin} | {kind} |")
    return "\n".join(lines) + "\n", unknown


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output, unknown = render()
    if args.check:
        if unknown:
            parser.exit(1, "Origines manquantes : " + ", ".join(unknown) + "\n")
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != output:
            parser.exit(1, "Inventaire à régénérer.\n")
    else:
        OUT.write_text(output, encoding="utf-8")


if __name__ == "__main__":
    main()
