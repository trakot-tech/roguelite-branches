#!/usr/bin/env python3
"""Produit et contrôle les accessoires de La ligne d'ambre avec Pillow."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
PROPS = ROOT / "art/props"
ENV = ROOT / "art/environment"
SOURCE = PROPS / "_sources/ambre.png"
NEAREST = Image.Resampling.NEAREST
SIZE = (224, 82)
# Nom, première case, ancre locale, nombre d'images, images/s, boucle.
LAYOUT = {
    "conduite_repos": ((0, 0, 40, 22), (20, 22), 1, 0, False),
    "conduite_scintillement": ((40, 0, 40, 22), (20, 22), 4, 4, True),
    "releve_discret": ((0, 22, 32, 24), (16, 24), 1, 0, False),
    "releve_revele": ((32, 22, 32, 24), (16, 24), 1, 0, False),
    "pierre_fermee": ((0, 46, 56, 36), (28, 36), 1, 0, False),
    "pierre_ouverture": ((56, 46, 56, 36), (28, 36), 3, 8, False),
    "pierre_ouverte": ((168, 46, 56, 36), (28, 36), 1, 0, False),
}
PIPE = "262721 353028 4a3829 564435 716451 86765f 67615d 786d63 91725a"
SLATE = "202631 252e39 33343e 42434b 4a515b 565d67 687676 85877e"
STONE = "2b2429 2f272d 433232 43383c 544343 5f4d47 785748 8f8273 6d6858"


def cut(source, row, size, palette):
    box = (0, row * source.height // 3, source.width, (row + 1) * source.height // 3)
    crop = source.crop(box)
    alpha = crop.getchannel("A").point(lambda level: 255 if level >= 128 else 0)
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError(f"Source vide à la rangée {row + 1}")
    crop = crop.crop(bounds).resize(size, NEAREST)
    colors = [tuple(bytes.fromhex(color)) for color in palette.split()]
    pixels = []
    rgba = crop.tobytes()
    for offset in range(0, len(rgba), 4):
        r, g, b, a = rgba[offset:offset + 4]
        if a < 128:
            pixels.append((0, 0, 0, 0))
        else:
            rgb = min(colors, key=lambda c: (r-c[0])**2 + (g-c[1])**2 + (b-c[2])**2)
            pixels.append((*rgb, 255))
    crop.putdata(pixels)
    return crop


def frames():
    with Image.open(SOURCE) as image:
        source = image.convert("RGBA")
    pipe = Image.new("RGBA", (40, 22))
    pipe.paste(cut(source, 0, (36, 14), PIPE), (2, 4))
    draw = ImageDraw.Draw(pipe)
    draw.line((5, 12, 27, 12), fill="#91725a")
    pipe_frames = []
    for start, color in ((6, "#9b7659"), (10, "#a47a60"), (15, "#ab8061"), (20, "#9b7659")):
        frame = pipe.copy()
        ImageDraw.Draw(frame).line((start, 12, start + 3, 12), fill=color)
        pipe_frames.append(frame)

    rubbing = Image.new("RGBA", (32, 24))
    rubbing.paste(cut(source, 1, (25, 19), SLATE), (4, 2))
    revealed = rubbing.copy()
    draw = ImageDraw.Draw(revealed)
    draw.line([(8, 17), (8, 13), (12, 9), (16, 8), (20, 9), (24, 13), (24, 17)],
              fill="#8c7060")
    for tick in [(16, 9, 16, 11), (12, 10, 13, 12), (20, 10, 19, 12), (9, 14, 11, 14),
                 (23, 14, 21, 14)]:
        draw.line(tick, fill="#a08470")

    stone = Image.new("RGBA", (56, 36))
    stone.paste(cut(source, 2, (54, 33), STONE), (1, 3))
    draw = ImageDraw.Draw(stone)
    draw.rectangle((16, 19, 40, 35), fill="#43383c")
    draw.rectangle((18, 21, 38, 34), fill="#5f4d47")
    draw.line((18, 21, 38, 21), fill="#785748")
    draw.line([(17, 18), (26, 18), (26, 19), (33, 19), (34, 18), (39, 18)], fill="#6d6858")
    # Inscription usée, 3 × 5 par lettre, avec un V ébréché.
    letters = {
        "V": ["101", "101", "101", "101", "010"],
        "E": ["111", "100", "110", "100", "111"],
        "R": ["110", "101", "110", "101", "101"],
        "N": ["101", "111", "111", "101", "101"],
        "L": ["100", "100", "100", "100", "111"],
    }
    for index, letter in enumerate("VERNELLE"):
        for y, row in enumerate(letters[letter]):
            for x, bit in enumerate(row):
                if bit == "1":
                    worn = (index, x, y) in ((0, 0, 0), (2, 1, 2), (7, 2, 4))
                    draw.point((13 + index * 4 + x, 10 + y), "#785748" if worn else "#8f8273")
    opening = []
    for lift in (3, 6, 9, 13):
        frame = stone.copy()
        draw = ImageDraw.Draw(frame)
        floor = 34
        top = floor - lift + 1
        draw.rectangle((18, top, 38, floor), fill="#2b2429")
        draw.line((18, top, 38, top), fill="#785748")
        if lift >= 6:
            draw.polygon([(26, 32), (27, 29), (30, 29), (32, 32), (30, 33), (26, 33)],
                         fill="#91725a")
            draw.line((28, 29, 30, 29), fill="#a98266")
            draw.point((30, 31), fill="#5c4035")
        draw.line((18, floor, 38, floor), fill="#5f4d47")
        opening.append(frame)

    return ([pipe], pipe_frames, [rubbing], [revealed], [stone], opening[:-1], opening[-1:])


def build():
    atlas = Image.new("RGBA", SIZE)
    entries = {}
    sequences = frames()
    for (name, (rect, anchor, count, fps, loop)), sequence in zip(LAYOUT.items(), sequences, strict=True):
        x, y, w, h = rect
        rectangles = []
        assert len(sequence) == count
        for i, frame in enumerate(sequence):
            assert frame.size == (w, h) and frame.getbbox()
            assert set(frame.getchannel("A").tobytes()) == {0, 255}
            atlas.paste(frame, (x + i * w, y))
            rectangles.append([x + i * w, y, w, h])
        entries[name] = dict(rect=rect, ancre=anchor, images=rectangles, cadence=fps, boucle=loop)
    manifest = dict(planche="res://art/props/ambre.png", taille=SIZE, unite_cadence="images/s",
                    source="_sources/ambre.png", elements=entries)
    return atlas, manifest


def control(atlas, manifest):
    out = Image.new("RGB", (796, 440), "#222123")
    draw = ImageDraw.Draw(out)
    rows = [
        ("BASSES TERRES   /   Conduite : repos, puis 4 images", "basses_terres",
         ("conduite_repos", "conduite_scintillement")),
        ("ESCARPEMENT   /   Releve : discret, puis revele", "escarpement",
         ("releve_discret", "releve_revele")),
        ("REFUGE   /   Pierre : fermee, 3 images, niche ouverte", "refuge",
         ("pierre_fermee", "pierre_ouverture", "pierre_ouverte")),
    ]
    for index, (label, place, names) in enumerate(rows):
        y = index * 146
        draw.text((12, y + 8), label + "   /   ×2", fill="#c8bca4")
        with Image.open(ENV / place / "far.png") as far, Image.open(ENV / place / "mid.png") as mid:
            bg = far.convert("RGBA")
            bg.alpha_composite(mid.convert("RGBA"))
        bg = bg.crop((70, 271, 456, 329)).resize((772, 116), NEAREST)
        out.paste(bg, (12, y + 22))
        column = 0
        for name in names:
            entry = manifest["elements"][name]
            for x, sy, w, h in entry["images"]:
                tile = atlas.crop((x, sy, x + w, sy + h)).resize((w * 2, h * 2), NEAREST)
                ax, ay = entry["ancre"]
                out.paste(tile, (75 + 154 * column - ax * 2, y + 120 - ay * 2), tile)
                column += 1
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare les livrables sans écrire.")
    args = parser.parse_args()

    atlas, manifest = build()
    files = {
        PROPS / "ambre.png": atlas,
        PROPS / "AMBRE_MANIFEST.json": json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        ROOT / "docs/controles/ambre_planche.png": control(atlas, manifest),
    }
    if args.check:
        model = (PROPS / "guide_bag.png.import").read_text()
        model_hash = hashlib.md5(b"res://art/props/guide_bag.png").hexdigest()
        digest = hashlib.md5(b"res://art/props/ambre.png").hexdigest()
        files[PROPS / "ambre.png.import"] = model.replace("guide_bag.png", "ambre.png").replace(model_hash, digest)
    for path, expected in files.items():
        if isinstance(expected, Image.Image):
            if args.check:
                with Image.open(path) as image:
                    matches = (image.mode == expected.mode and image.size == expected.size
                               and image.tobytes() == expected.tobytes())
            else:
                expected.save(path)
        elif args.check:
            matches = path.read_text() == expected
        else:
            path.write_text(expected)
        if args.check and not matches:
            parser.exit(1, f"Différent de la référence calculée : {path.relative_to(ROOT)}\n")
    if args.check:
        print("Planche, manifeste, contrôle et import conformes.")


if __name__ == "__main__":
    main()
