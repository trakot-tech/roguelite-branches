#!/usr/bin/env python3
"""Détoure et découpe la planche ImageGen du Geôlier en cases du catalogue."""
import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art/enemies/_sources/geolier.png"
DEST = ROOT / "art/enemies/geolier"
CELL = 64
SOURCE_CELL = 362
# Axe du corps, mesuré dans chaque case source, indépendamment de l'allonge des outils.
BODY_AXES = (172, 173, 174, 178, 169, 178, 163, 159, 151, 155, 140, 143)
SCALE = 45 / 285


def render():
    sheet = Image.new("RGBA", (CELL, CELL * len(BODY_AXES)))
    with Image.open(SOURCE) as source:
        if source.size != (4 * SOURCE_CELL, 3 * SOURCE_CELL) or source.mode != "RGBA":
            raise ValueError("Format inattendu pour la planche source")
        for index, axis in enumerate(BODY_AXES):
            x = index % 4 * SOURCE_CELL
            y = index // 4 * SOURCE_CELL
            place(sheet, source, (x, y, x + SOURCE_CELL, y + SOURCE_CELL),
                  x + axis, SCALE, index, 0)
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    return {"geolier_sheet.png": sheet, "geolier_sheet_mask.png": mask}


def place(sheet, source, box, axis, scale, row, column):
    pose = source.crop(box)
    # Le seuil retire le halo semi-transparent généré autour des silhouettes.
    alpha = pose.getchannel("A").point(lambda value: 255 if value >= 220 else 0)
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError(f"Pose vide : {row}, {column}")
    pose.putalpha(alpha)
    pose = pose.crop(bounds).resize(
        (round((bounds[2] - bounds[0]) * scale), round((bounds[3] - bounds[1]) * scale)),
        Image.Resampling.NEAREST,
    )
    left = CELL // 2 + round((box[0] + bounds[0] - axis) * scale)
    if left < 0 or left + pose.width > CELL or pose.height > CELL:
        raise ValueError(f"La pose {row}, {column} dépasse sa case")
    sheet.alpha_composite(pose, (column * CELL + left, (row + 1) * CELL - pose.height))


def render_animations():
    # Chaque entrée décrit les limites horizontales des cases générées puis les
    # axes des corps. Certains rangs ImageGen contiennent cinq poses, d'autres quatre.
    source_rows = (
        (0, 220, (0, 220, 443, 661, 887), (104, 329, 541, 773)),
        (220, 443, (0, 220, 443, 661, 887), (105, 331, 547, 771)),
        (443, 670, (0, 174, 348, 512, 718, 887), (88, 252, 438, 600, 796)),
        (670, 895, (0, 174, 348, 523, 714, 887), (82, 260, 440, 611, 803)),
        (895, 1116, (0, 174, 346, 524, 714, 887), (86, 260, 432, 616, 802)),
        (1116, 1340, (0, 176, 348, 525, 715, 887), (88, 276, 443, 624, 802)),
        (1340, 1550, (0, 241, 445, 681, 887), (108, 310, 545, 759)),
        (1550, 1774, (0, 229, 443, 663, 887), (83, 320, 531, 753)),
    )
    # Ordre des rangées du catalogue. Les coups ont chacun annonce, impact et retour.
    layout = [
        (1, (0, 1, 2, 3)), (0, (0, 1, 2, 3)),
        *((row, frames) for row in range(2, 6) for frames in ((0, 1, 2), (3,), (4,))),
        (6, (0, 1)), (6, (2,)), (6, (3,)),
        (8, (0, 1)), (7, (1,)), (7, (2,)), (8, (2, 3)),
    ]
    sheet = Image.new("RGBA", (4 * CELL, len(layout) * CELL))
    with Image.open(SOURCE.with_name("geolier_animations.png")) as main, \
            Image.open(SOURCE.with_name("geolier_transition.png")) as transition:
        if main.size != (887, 1774) or transition.size != (2172, 724):
            raise ValueError("Format inattendu pour les sources d'animation")
        for row, (source_row, frames) in enumerate(layout):
            source = main
            scale = 45 / 180
            if source_row == 8:
                source = transition
                scale = 45 / 465
                top, bottom = 0, 724
                cuts = (0, 543, 1086, 1629, 2172)
                axes = (222, 741, 1330, 1870)
            else:
                top, bottom, cuts, axes = source_rows[source_row]
            for column, frame in enumerate(frames):
                box = (cuts[frame], top, cuts[frame + 1], bottom)
                place(sheet, source, box, axes[frame], scale, row, column)
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    return {"geolier_animations.png": sheet, "geolier_animations_mask.png": mask}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, image in (render() | render_animations()).items():
        path = DEST / name
        if args.check:
            with Image.open(path) as existing:
                if existing.size != image.size or existing.mode != image.mode or existing.tobytes() != image.tobytes():
                    parser.exit(1, f"Planche à régénérer : {name}\n")
        else:
            image.save(path)


if __name__ == "__main__":
    main()
