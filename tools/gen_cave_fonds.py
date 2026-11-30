#!/usr/bin/env python3
"""Convertit la planche ImageGen en quatre fonds de caverne raccordables."""
import argparse
from pathlib import Path
from statistics import mean

from PIL import Image, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
ENV = ROOT / "art/environment"
SOURCE = ENV / "_sources/cave_fonds.png"
PLACES = ("escarpement", "basses_terres", "carrefour", "repaire")
WIDTH, HEIGHT = 640, 360
OVERLAP = 64
WEIGHTS = (0.2126, 0.7152, 0.0722)


def luminance(rgb):
    return sum(channel * weight for channel, weight in zip(rgb, WEIGHTS))


def render(source, place):
    # Le premier bord prolonge le dernier : le fondu se fait sur une zone de recouvrement.
    panel = ImageOps.grayscale(source).resize((WIDTH + OVERLAP, HEIGHT), Image.Resampling.NEAREST)
    result = panel.crop((OVERLAP, 0, WIDTH + OVERLAP, HEIGHT))
    for x in range(OVERLAP):
        t = x / (OVERLAP - 1)
        t = t * t * (3 - 2 * t)
        for y in range(HEIGHT):
            last = panel.getpixel((WIDTH + x, y))
            first = panel.getpixel((x + 1, y))
            result.putpixel((WIDTH - OVERLAP + x, y), round(last + (first - last) * t))

    # Teinte des quatre cases BACK de l'atlas, légèrement désaturée.
    with Image.open(ENV / place / "terrain_j8.png") as atlas:
        back = atlas.crop((0, 16, 32, 24)).convert("RGB").resize((1, 1), Image.Resampling.BOX)
    rgb = back.getpixel((0, 0))
    offsets = [round((channel - luminance(rgb)) * 0.72) for channel in rgb]
    histogram = result.histogram()
    center = sum(value * count for value, count in enumerate(histogram)) / (WIDTH * HEIGHT)
    # 17 valeurs sombres, avec des paliers de 2 niveaux RVB et sans diffusion d'erreur.
    tones = [max(20, min(52, 36 + 2 * round((value - center) * 0.52 / 2))) for value in range(256)]
    return Image.merge("RGB", [result.point([tone + offset for tone in tones]) for offset in offsets])


def validate(place, image):
    if image.size != (WIDTH, HEIGHT) or image.mode != "RGB":
        raise SystemExit(f"{place}: dimensions ou opacité hors contrat")
    colors = image.getcolors(17)
    if colors is None:
        raise SystemExit(f"{place}: plus de 17 couleurs")
    average = sum(n * luminance(rgb) for n, rgb in colors) / (WIDTH * HEIGHT * 255)
    peak = max(luminance(rgb) for _, rgb in colors) / 255
    seam = mean(abs(luminance(image.getpixel((0, y))) -
                    luminance(image.getpixel((WIDTH - 1, y)))) for y in range(HEIGHT)) / 255
    if not (0.10 <= average <= 0.16 and peak <= 0.22 and seam <= 0.015):
        raise SystemExit(f"{place}: luminance ou raccord hors limites ({average:.3f}, {peak:.3f}, {seam:.3f})")
    print(f"{place}: moyenne {average:.3f}, pic {peak:.3f}, raccord {seam:.3f}")


def output(path, image, check):
    if check:
        if not path.is_file():
            raise SystemExit(f"Manquant : {path.relative_to(ROOT)}")
        with Image.open(path) as saved:
            if (saved.mode, saved.size, saved.tobytes()) != (image.mode, image.size, image.tobytes()):
                raise SystemExit(f"À régénérer : {path.relative_to(ROOT)}")
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="vérifie les PNG sans les réécrire")
    args = parser.parse_args()
    with Image.open(SOURCE) as source:
        half_w, half_h = source.width // 2, source.height // 2
        sheet = Image.new("RGB", (960, 4 * 198), "#17171b")
        draw = ImageDraw.Draw(sheet)
        for index, place in enumerate(PLACES):
            x, y = (index % 2) * half_w, (index // 2) * half_h
            panel = source.crop((x, y, x + half_w, y + half_h))
            image = render(panel, place)
            validate(place, image)
            output(ENV / place / "cave_far.png", image, args.check)
            tile = image.resize((320, 180), Image.Resampling.NEAREST)
            top = index * 198
            draw.text((8, top + 2), place, fill="#d8d3cf")
            for column in range(3):
                sheet.paste(tile, (column * 320, top + 18))
    output(ROOT / "docs/controles/fonds_planche.png", sheet, args.check)


if __name__ == "__main__":
    main()
