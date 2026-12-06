#!/usr/bin/env python3
"""Monte les sources ImageGen détourées du Veilleur et de la Retenue."""
import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ENEMIES = ROOT / "art/enemies"
SOURCE = ENEMIES / "_sources"
DEST = ENEMIES / "boss_final"
WIDTH, HEIGHT = 128, 80
COLUMNS = (0, 209, 430, 630)
ROWS = (0, 244, 410, 624)
# Axes du bassin dans les neuf poses, avant réduction.
AXES = ((103, 312, 523), (96, 266, 521), (96, 300, 515))


def place_pose(sheet, source, box, axis, scale, row):
    pose = source.crop(box)
    bounds = pose.getbbox()
    if bounds is None:
        raise ValueError(f"Pose vide : {row}")
    left, top, right, bottom = bounds
    if left == 0 or top == 0 or right == pose.width or bottom == pose.height:
        raise ValueError(f"Pose coupée dans la source : {row}")
    pose = pose.crop(bounds).resize(
        (round((right - left) * scale), round((bottom - top) * scale)),
        Image.Resampling.NEAREST,
    )
    x = WIDTH // 2 + round((box[0] + left - axis) * scale)
    if x <= 0 or x + pose.width >= WIDTH or pose.height >= HEIGHT:
        raise ValueError(f"Pose hors de sa case : {row}")
    sheet.alpha_composite(pose, (x, (row + 1) * HEIGHT - pose.height))


def render():
    sheet = Image.new("RGBA", (WIDTH, 10 * HEIGHT))
    with Image.open(SOURCE / "veilleur.png") as original:
        source = original.convert("RGBA")
    with Image.open(SOURCE / "retenue.png") as original:
        room_source = original.convert("RGBA")
    for row, axes in enumerate(AXES):
        for column, axis in enumerate(axes):
            box = (COLUMNS[column], ROWS[row], COLUMNS[column + 1], ROWS[row + 1])
            place_pose(sheet, source, box, axis, 0.35, row * 3 + column)
    place_pose(sheet, room_source, (0, 264, 532, 532), 261, 0.20, 9)
    mask = Image.new("RGBA", sheet.size, "white")
    mask.putalpha(sheet.getchannel("A"))
    # Seul le panneau central change entre les deux états du mur.
    closed = room_source.crop((0, 0, 532, 248))
    opened = closed.copy()
    opened.paste(room_source.crop((750, 126, 848, 241)), (218, 126))
    room = Image.new("RGBA", (closed.width, 2 * closed.height))
    room.paste(closed, (0, 0))
    room.paste(opened, (0, closed.height))
    return {"veilleur_poses.png": sheet, "veilleur_poses_mask.png": mask, "retenue.png": room}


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
                if existing.size != image.size or existing.convert("RGBA").tobytes() != image.tobytes():
                    parser.exit(1, f"Image à régénérer : {name}\n")
        else:
            image.save(path, optimize=True)


if __name__ == "__main__":
    main()
