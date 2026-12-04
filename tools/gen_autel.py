#!/usr/bin/env python3
"""Détoure et cadre le sprite de l'autel dans la case de SpriteCatalog."""
from pathlib import Path
import re

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PROPS = ROOT / "art/props"


def main():
    catalog = (ROOT / "scripts/visual/sprite_catalog.gd").read_text()
    altar = catalog.split("const BRANCH_ALTAR := {", 1)[1].split("}", 1)[0]
    frame, pivot = (
        tuple(map(int, pair))
        for pair in re.findall(r"Vector2i\((\d+), (\d+)\)", altar)
    )
    with Image.open(PROPS / "_sources/autel_branches.png") as original:
        sprite = original.convert("RGBA")
    alpha = sprite.getchannel("A")
    bounds = alpha.point(lambda value: 255 if value >= 64 else 0).getbbox()
    if bounds is None:
        raise ValueError("Planche sans silhouette opaque")
    sprite = sprite.crop(bounds)
    sprite.thumbnail((frame[0] - 2, frame[1] - 2), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", frame)
    canvas.alpha_composite(sprite, (pivot[0] - sprite.width // 2, pivot[1] - sprite.height))
    canvas.save(PROPS / "autel_branches.png")


if __name__ == "__main__":
    main()
