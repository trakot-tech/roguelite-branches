#!/usr/bin/env python3
"""Découpe la source ImageGen détourée et aligne l'Esprit sur le tronc."""
import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art/enemies/_sources/esprit.png"
DEST = ROOT / "art/enemies/boss_esprit"
WIDTH, HEIGHT = 128, 80
SCALE = 1 / 3

# Limites des cases et axes des troncs dans la source compacte.
COLUMNS = (0, 208, 417, 641)
ROWS = (0, 201, 403, 614)
TRUNKS = ((108, 310, 515), (101, 312, 523), (104, 312, 525))


def render():
    sheet = Image.new("RGBA", (WIDTH, 9 * HEIGHT))
    with Image.open(SOURCE) as source:
        if source.size != (641, 614) or source.mode != "RGBA":
            raise ValueError("Format inattendu pour la planche source")
        for row, trunks in enumerate(TRUNKS):
            for column, trunk in enumerate(trunks):
                index = row * 3 + column
                left, right = COLUMNS[column:column + 2]
                pose = source.crop((left, ROWS[row], right, ROWS[row + 1]))
                alpha = pose.getchannel("A").point(lambda value: 255 if value >= 217 else 0)
                bounds = alpha.getbbox()
                if bounds is None:
                    raise ValueError(f"Pose vide : {index}")
                x0, y0, x1, y1 = bounds
                if x0 == 0 or y0 == 0 or x1 == pose.width or y1 == pose.height:
                    raise ValueError(f"Pose coupée dans la source : {index}")
                pose.putalpha(alpha)
                pose = pose.crop(bounds).resize(
                    (round((x1 - x0) * SCALE), round((y1 - y0) * SCALE)),
                    Image.Resampling.NEAREST,
                )
                x = WIDTH // 2 + round((left + x0 - trunk) * SCALE)
                if x <= 0 or x + pose.width >= WIDTH or pose.height >= HEIGHT:
                    raise ValueError(f"Pose hors de sa case : {index}")
                sheet.alpha_composite(pose, (x, (index + 1) * HEIGHT - pose.height))
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    return {"esprit_poses.png": sheet, "esprit_poses_mask.png": mask}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.check:
        DEST.mkdir(exist_ok=True)
    for name, image in render().items():
        path = DEST / name
        if args.check:
            with Image.open(path) as existing:
                if existing.size != image.size or existing.mode != image.mode or existing.tobytes() != image.tobytes():
                    parser.exit(1, f"Planche à régénérer : {name}\n")
        else:
            image.save(path, optimize=True)


if __name__ == "__main__":
    main()
