#!/usr/bin/env python3
"""Découpe les motifs ImageGen et les cale sur les rangées de la Faucheuse."""
import argparse
import re

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps

from gen_heros_v3_faucheuse import CELL, LIVE, NEAREST, ROOT, check_catalog

SOURCE = ROOT / "art/heroes/_sources/faucheuse/voies.png"
MASK = LIVE / "faucheuse_voie_mask.png"
CONTROL = ROOT / "docs/controles/faucheuse_voies.png"
# Chaque repère indique le centre des yeux, puis la fenêtre de Murmure (x, y, l, h).
# Une largeur négative retourne le motif verticalement et une lame absente laisse les yeux seuls.
# Les fenêtres sont en pixels dans la case, pas dans la planche.
POSES = {
    "idle": ((50, 31, 62, 13, -19, 20), (49, 31, 62, 13, -19, 21),
             (49, 31, 62, 13, -20, 22), (49, 31, 62, 13, -18, 19)),
    "run": ((55, 36, 64, 30, -10, 15), (56, 35, 66, 29, -9, 14),
            (53, 36, 62, 29, -14, 9), (50, 37, 57, 29, -17, 18),
            (50, 37, 61, 30, -18, 18), (55, 37, 65, 30, -9, 14)),
    "jump": ((52, 33, 63, 26, -15, 11),),
    "fall": ((46, 37, 56, 32, -13, 11),),
    "attack_1": ((49, 36, 57, 34, 15, 22), (46, 33, 48, 34, 22, 23),
                 (55, 38, 63, 34, -9, 20)),
    "attack_2": ((50, 37, 55, 39, 15, 17), (49, 36, 57, 34, 15, 22),
                 (42, 37, 48, 27, -10, 10)),
    "attack_3": ((49, 37, 56, 28, 22, 21), (40, 35, 48, 30, 40, 22),
                 (46, 33, 48, 34, 22, 23), (55, 38, 63, 34, -9, 20)),
    "air_attack": ((50, 33, 55, 35, 15, 17), (53, 39, 59, 42, -7, 12),
                   (50, 34, 62, 26, -15, 11)),
    "heavy": ((48, 29, 55, 13, -22, 17), (49, 35, 73, 15, 8, 41),
              (48, 36, 31, 43, -22, 10)),
    "dodge": ((60, 43, 62, 42, -8, 7), (54, 46, 66, 45, -8, 7)),
    "hurt": ((53, 34, 0, 0, 0, 0),),
    "downed": ((60, 45, 0, 0, 0, 0), (60, 45, 0, 0, 0, 0)),
    "reviving": ((56, 34, 0, 0, 0, 0), (53, 34, 0, 0, 0, 0)),
    "land": ((51, 35, 0, 0, 0, 0),),
    "get_up": ((54, 46, 66, 45, -8, 7), (53, 34, 0, 0, 0, 0)),
    "awake_idle": ((49, 32, 63, 12, -16, 23), (49, 33, 62, 12, -17, 24),
                   (49, 33, 61, 12, -18, 25), (49, 33, 62, 12, -16, 23)),
    "awake_run": ((51, 37, 62, 29, -11, 22), (53, 37, 63, 29, -10, 21),
                  (49, 36, 63, 29, -11, 21), (49, 35, 59, 29, -18, 16),
                  (49, 35, 63, 29, -16, 18), (52, 38, 62, 30, -10, 21)),
    "awake_attack": ((47, 34, 55, 28, 22, 23), (43, 36, 47, 38, 17, 15),
                     (52, 31, 60, 25, -16, 13)),
    "awake_heavy": ((49, 30, 55, 13, -22, 17), (49, 35, 73, 15, 8, 41),
                    (48, 36, 31, 43, -22, 10)),
    "reap_up": ((51, 27, 56, 10, -23, 16), (53, 28, 59, 12, -20, 16)),
    "reap_down": ((55, 28, 67, 41, 12, 14), (53, 28, 64, 42, 12, 13)),
    "reap_dash_exit": ((61, 35, 75, 35, -14, 14), (58, 33, 72, 34, -12, 13)),
    "scythe_sweep": ((53, 26, 73, 33, -13, 17), (52, 26, 70, 32, -12, 17)),
    "awake_reap_up": ((52, 27, 56, 10, -24, 16), (54, 27, 59, 11, -21, 17)),
    "awake_reap_down": ((55, 26, 67, 41, 13, 14), (54, 26, 66, 41, 12, 14)),
    "awake_reap_dash_exit": ((62, 33, 77, 35, -14, 15), (60, 32, 73, 34, -12, 15)),
    "awake_scythe_sweep": ((54, 25, 74, 32, -14, 18), (53, 25, 71, 32, -13, 17)),
}
# Repère de cape (relatif aux yeux), ajusté pour les poses horizontales.
CAPES = {
    "run": (-25, -1, 21, 12), "awake_run": (-28, -1, 23, 12),
    "jump": (-17, 2, 13, 17), "fall": (-15, 1, 12, 16),
    "dodge": (-28, -8, 23, 12), "downed": (-35, -6, 28, 12),
    "land": (-12, 0, 8, 19),
    "reap_dash_exit": (-36, -4, 25, 13), "awake_reap_dash_exit": (-39, -5, 28, 15),
}
PATHS = ("necromancienne", "moissonneuse", "revenante")


def motifs():
    with Image.open(SOURCE) as image:
        if image.mode != "RGBA" or image.width % 3 or image.height % 2:
            raise ValueError("Planche source attendue : 3 × 2 motifs détourés (RGBA)")
        width, height = image.width // 3, image.height // 2
        alpha = image.getchannel("A")
    # Supprimer les franges de détourage avant l'échantillonnage en pixels.
    alpha = alpha.point(lambda value: min(255, max(0, (value - 110) * 2)))
    result = []
    for row in range(2):
        for col in range(3):
            part = alpha.crop((col * width, row * height, (col + 1) * width, (row + 1) * height))
            result.append(part.crop(part.getbbox()))
    return result


def stamp(channel, motif, x, y, width, height):
    shape = motif.resize((abs(width), height), NEAREST)
    if width < 0:
        shape = ImageOps.flip(shape)
    layer = Image.new("L", CELL)
    layer.paste(shape, (x, y))
    return ImageChops.lighter(channel, layer)


def frame_mask(frame, name, pose, patterns):
    hood, hem, edge, eyes, rune, sparks = patterns
    x, y, bx, by, bw, bh = pose
    dx, dy, cw, ch = CAPES.get(name, (-16, 3, 10, 20))
    if name == "get_up" and bw:
        dx, dy, cw, ch = CAPES["dodge"]
    blank = Image.new("L", CELL)
    silhouette = frame.getchannel("A")
    trim = stamp(blank, hood, x - 8, y - 9, 11, 8)
    trim = stamp(trim, hem, x + dx, y + dy, cw, ch)
    trim = ImageChops.multiply(trim, silhouette)

    light = stamp(blank, eyes, x - 2, y - 1, 4, 3)
    glyphs = stamp(blank, rune, x + dx + cw // 2 - 1, y + dy + 3, 6, min(11, ch - 3))
    glyphs = ImageChops.multiply(glyphs, silhouette)
    if bw:
        blade = stamp(blank, edge, bx, by, bw, bh)
        # Garder le tracé sur le métal spectral et éviter le manche et les sillages sombres.
        red, green, blue, _ = frame.split()
        ice = ImageChops.subtract(blue, red).point(lambda value: 255 if value >= 55 else 0)
        bright = green.point(lambda value: 255 if value >= 107 else 0)
        blade = ImageChops.multiply(blade.filter(ImageFilter.MaxFilter(3)), ImageChops.darker(ice, bright))
        light = ImageChops.lighter(light, blade)
        outside = stamp(blank, sparks, bx + abs(bw) - 3, max(1, by - 3), 9, 10)
        glyphs = ImageChops.lighter(glyphs, ImageChops.multiply(outside, ImageOps.invert(silhouette)))
    light = ImageChops.multiply(light, silhouette)
    return Image.merge("RGB", (trim, light, glyphs))


def palette():
    progress = next((ROOT / "scripts").rglob("progress_defs.gd")).read_text()
    for path in PATHS:
        label, rgb = re.search(
            rf'&"{path}": .*?"label": "([^"]+)".*?"color": Color\(([^)]+)\)', progress
        ).groups()
        yield label, tuple(float(value) for value in rgb.split(","))


def control(sheet, mask):
    width, height = CELL
    background = "#292f3e"
    preview = Image.new("RGB", (width * 8, height * 6 * 2 + 92), background)
    draw = ImageDraw.Draw(preview)
    font = ImageFont.truetype(ROOT / "art/fonts/taille_deau_texte.ttf", 16)
    draw.text((12, 7), "Faucheuse · normal / éveillé", font=font, fill="white")
    for stage, label in enumerate(("Initiation", "Disciple", "Maîtrise", "Apogée")):
        draw.text((stage * width * 2 + 14, 30), label, font=font, fill="white")
    for path_row, (label, rgb) in enumerate(palette()):
        top = 52 + path_row * (height * 4 + 12)
        draw.text((12, top), label, font=font, fill="white")
        for awake, row in enumerate((0, 15)):
            box = (0, row * height, width, (row + 1) * height)
            base = sheet.crop(box)
            channels = mask.crop(box).split()
            # Même mélange que le matériau de jeu, avec le fond de contrôle sous la pose.
            ink = Image.new("L", CELL)
            color = tuple(round(255 * (value + (1 - value) * 0.18 * awake)) for value in rgb)
            for stage in range(4):
                if stage:
                    ink = ImageChops.lighter(ink, channels[stage - 1])
                layer = Image.new("RGBA", CELL, color)
                layer.putalpha(ink.point(lambda value: round(value * (1.0 if awake else 0.74))))
                pose = Image.alpha_composite(base, layer).resize((width * 2, height * 2), NEAREST)
                preview.paste(pose, (stage * width * 2, top + 16 + awake * height * 2), pose)
    return preview


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare les exports sans les réécrire")
    args = parser.parse_args()
    check_catalog(tuple(POSES.items()))
    patterns = motifs()
    with Image.open(LIVE / "faucheuse_sheet.png") as original:
        sheet = original.convert("RGBA")
    width, height = CELL
    if sheet.size != (max(map(len, POSES.values())) * width, len(POSES) * height):
        raise ValueError("Dimensions incompatibles avec les repères")
    mask = Image.new("RGB", sheet.size)
    for row, (name, poses) in enumerate(POSES.items()):
        for col, pose in enumerate(poses):
            x, y = col * width, row * height
            frame = sheet.crop((x, y, x + width, y + height))
            layer = frame_mask(frame, name, pose, patterns)
            if not all(channel.getbbox() for channel in layer.split()):
                raise ValueError(f"{name}[{col}] : zone sans pixels")
            mask.paste(layer, (x, y))
    for path, expected in ((MASK, mask), (CONTROL, control(sheet, mask))):
        if args.check:
            with Image.open(path) as actual:
                if actual.mode != expected.mode or actual.size != expected.size or actual.tobytes() != expected.tobytes():
                    raise ValueError(f"Export divergent : {path.relative_to(ROOT)}")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            expected.save(path)
    print(f"Faucheuse · {sum(map(len, POSES.values()))} poses · 24 variantes de contrôle")


if __name__ == "__main__":
    main()
