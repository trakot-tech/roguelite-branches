#!/usr/bin/env python3
"""Détoure les planches ImageGen et aligne les poses du Souverain sur leurs appuis."""
import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art/enemies/_sources"
DEST = ROOT / "art/enemies/boss_cretes"
CELL = 80
# Ordre des animations dans SpriteCatalog. Chaque pose indique ses limites source
# et l'axe du bassin, indépendant de l'allonge de la lance.
COMBAT_ROWS = (
    (0, 400, ((0, 313, 151), (313, 637, 440), (637, 952, 757), (952, 1254, 1055))),
    (400, 800, ((0, 305, 146), (305, 658, 420), (658, 952, 752), (952, 1254, 1055))),
    (800, 1254, ((0, 325, 150), (325, 643, 460), (643, 960, 743), (960, 1254, 1065))),
)
COMBAT_LAYOUT = (
    (0, (0,)), (0, (1,)), (0, (2,)), (0, (3,)),
    (1, (0,)), (1, (1,)), (1, (2,)), (1, (3,)),
    (2, (0, 1)), (2, (2,)), (2, (3,)),
)
RETREAT_CELLS = ((0, 543, 212), (543, 1086, 780), (1086, 1629, 1345), (1629, 2172, 1910))


def place(sheet, source, box, axis, scale, row, column, flip=False):
    pose = source.crop(box)
    alpha = pose.getchannel("A").point(lambda value: 255 if value >= 220 else 0)
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError(f"Pose vide : {row}, {column}")
    if bounds[0] == 0 or bounds[2] == pose.width or bounds[1] == 0 or bounds[3] == pose.height:
        raise ValueError(f"Pose coupée dans la source : {row}, {column}")
    pose.putalpha(alpha)
    pose = pose.crop(bounds).resize(
        (round((bounds[2] - bounds[0]) * scale), round((bounds[3] - bounds[1]) * scale)),
        Image.Resampling.NEAREST,
    )
    left = CELL // 2 + round((box[0] + bounds[0] - axis) * scale)
    if flip:
        pose = pose.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        left = CELL - left - pose.width
    if left <= 0 or left + pose.width >= CELL or pose.height >= CELL:
        raise ValueError(f"Pose hors de sa case : {row}, {column}")
    sheet.alpha_composite(pose, (column * CELL + left, (row + 1) * CELL - pose.height))


def render():
    sheet = Image.new("RGBA", (2 * CELL, 14 * CELL))
    with Image.open(SOURCE / "souverain_combat.png") as combat, \
            Image.open(SOURCE / "souverain_retrait.png") as retreat:
        if combat.size != (1254, 1254) or retreat.size != (2172, 724):
            raise ValueError("Format inattendu pour les planches source")
        for row, (source_row, frames) in enumerate(COMBAT_LAYOUT):
            top, bottom, cells = COMBAT_ROWS[source_row]
            for column, frame in enumerate(frames):
                left, right, axis = cells[frame]
                place(sheet, combat, (left, top, right, bottom), axis, 38 / 250, row, column)
        for frame, (left, right, axis) in enumerate(RETREAT_CELLS):
            place(sheet, retreat, (left, 0, right, 724), axis, 38 / 395,
                  11 + min(frame, 2), max(frame - 2, 0), flip=frame >= 2)
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    return {"souverain_poses.png": sheet, "souverain_poses_mask.png": mask}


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
            image.save(path, optimize=True)


if __name__ == "__main__":
    main()
