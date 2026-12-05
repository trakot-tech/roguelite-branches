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
            pose = source.crop((x, y, x + SOURCE_CELL, y + SOURCE_CELL))
            # Le fond généré reste semi-transparent, y compris derrière l'ombre au sol.
            alpha = pose.getchannel("A").point(lambda value: 255 if value >= 220 else 0)
            bounds = alpha.getbbox()
            if bounds is None:
                raise ValueError(f"Pose vide : {index}")
            pose.putalpha(alpha)
            pose = pose.crop(bounds).resize(
                (round((bounds[2] - bounds[0]) * SCALE), round((bounds[3] - bounds[1]) * SCALE)),
                Image.Resampling.NEAREST,
            )
            left = CELL // 2 + round((bounds[0] - axis) * SCALE)
            if left < 0 or left + pose.width > CELL or pose.height > CELL:
                raise ValueError(f"La pose {index} dépasse sa case")
            sheet.alpha_composite(pose, (left, (index + 1) * CELL - pose.height))
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    return {"geolier_sheet.png": sheet, "geolier_sheet_mask.png": mask}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, image in render().items():
        path = DEST / name
        if args.check:
            with Image.open(path) as existing:
                if existing.size != image.size or existing.mode != image.mode or existing.tobytes() != image.tobytes():
                    parser.exit(1, f"Planche à régénérer : {name}\n")
        else:
            image.save(path)


if __name__ == "__main__":
    main()
