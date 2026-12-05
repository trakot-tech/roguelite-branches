#!/usr/bin/env python3
"""Extrait la Faucheuse de la référence V3 04 et exporte ses planches de jeu."""
import argparse
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
import re

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/v3/References/04_faucheuse_pixel_art.png"
LIVE = ROOT / "art/heroes/faucheuse"
CONTROL = ROOT / "docs/controles/heros_v3_faucheuse.png"
CELL = (96, 64)
PIVOT = (48, 56)
NEAREST = Image.Resampling.NEAREST
OUTLINE = "#151827"
PALETTE = tuple(
    tuple(bytes.fromhex(value)) for value in (
        "1D2133 2B3047 3B4361 505D88 6B7EAE 91A3D2 "
        "263746 304B5B 356D89 458FB3 58B9DD 82DCF2 B5F2FB E3FAFF "
        "3B3541 52444A 705B59 968082 BAA7A2 D9CDC2 F3E8D8"
    ).split()
)


POSE_SOURCE = ROOT / "art/heroes/_sources/faucheuse/poses_v4.png"
POSE_NAMES = ("reap_up", "reap_down", "reap_dash_exit", "scythe_sweep")
# Centre du bassin dans la source et hauteur de la silhouette dans la case.
# Les deux formes gardent la ligne d'appui des animations V3.
POSE_LAYOUT = (
    ((227, 44), (662, 31), (1093, 25), (1524, 33)),
    ((216, 43), (661, 31), (1090, 27), (1522, 33)),
    ((224, 45), (659, 32), (1090, 26), (1523, 34)),
    ((215, 44), (655, 32), (1085, 28), (1522, 34)),
)


@dataclass(frozen=True)
class Pose:
    box: tuple[int, int, int, int]
    anchor: tuple[int, int]
    scale: float


def strip(top, bottom, scale, poses):
    """Les ancres source suivent le bassin et la ligne de sol de la pose."""
    return tuple(Pose((left, top, right, bottom), (x, y), scale)
                 for left, right, x, y in poses)


IDLE = strip(42, 105, .55, (
    (781, 865, 811, 102), (879, 966, 912, 102),
    (979, 1060, 1009, 102), (1074, 1155, 1104, 102),
))
RUN = strip(111, 160, .66, (
    (790, 873, 822, 159), (894, 982, 923, 159), (995, 1082, 1027, 159),
    (1095, 1183, 1136, 159), (1207, 1299, 1241, 159),
))
AIR = strip(165, 219, .63, (
    (797, 881, 827, 215), (900, 976, 925, 215),
    (998, 1076, 1028, 211), (1103, 1167, 1128, 215),
    (1201, 1260, 1230, 213),
))
CUT = strip(227, 275, .66, (
    (793, 846, 824, 273), (872, 938, 902, 273), (956, 1027, 990, 273),
    (1047, 1107, 1073, 273), (1128, 1196, 1155, 273), (1214, 1296, 1246, 273),
))
HEAVY = strip(282, 327, .67, (
    (792, 854, 819, 326), (896, 973, 930, 326),
    (995, 1074, 1031, 326), (1093, 1203, 1128, 326),
))
LANTERN = strip(335, 391, .55, ((790, 864, 816, 386), (894, 976, 927, 386)))
AWAKE = strip(455, 524, .52, (
    (744, 839, 790, 521), (856, 955, 902, 521),
    (969, 1066, 1015, 521), (1079, 1172, 1125, 521),
))
AWAKE_RUN = strip(529, 583, .62, (
    (745, 840, 797, 579), (855, 950, 908, 579), (970, 1074, 1029, 579),
    (1098, 1212, 1162, 579), (1233, 1349, 1291, 579),
))
AWAKE_CUT = strip(589, 651, .58, (
    (759, 840, 790, 647), (859, 952, 899, 647),
    (972, 1067, 1011, 647), (1070, 1158, 1120, 646),
))
AWAKE_HEAVY = strip(660, 717, .60, (
    (753, 842, 793, 713), (875, 973, 923, 713),
    (991, 1083, 1025, 713), (1100, 1214, 1130, 713),
))
HURT = Pose((22, 807, 82, 868), (58, 865), .55)
DODGE = strip(815, 867, .65, ((158, 228, 190, 862), (231, 308, 265, 862)))
DOWN = Pose((476, 830, 555, 866), (521, 866), .60)
LAND = Pose((397, 820, 459, 870), (424, 866), .56)


@lru_cache(maxsize=None)
def ink(red, green, blue):
    # Le fond bleu-noir oscille sous cette valeur dans les fenêtres retenues.
    if max(red, green, blue) < 40:
        return (0, 0, 0, 0)
    color = min(PALETTE, key=lambda swatch: (
        (red - swatch[0]) ** 2 + (green - swatch[1]) ** 2 + (blue - swatch[2]) ** 2
    ))
    return (*color, 255)


def cut(source, pose):
    left, top, right, bottom = pose.box
    scale = pose.scale
    sprite = source.crop(pose.box).resize(
        (round((right - left) * scale), round((bottom - top) * scale)), NEAREST
    )
    sprite.putdata([ink(*pixel[:3]) for pixel in getattr(Image.Image, "get_flattened_data", Image.Image.getdata)(sprite)])
    return sprite


@lru_cache(maxsize=None)
def pose_color(pixel):
    return min(PALETTE, key=lambda swatch: sum(
        (channel - value) ** 2 for channel, value in zip(pixel[:3], swatch)
    )) + (255,)


def combat_rows(source):
    columns = (0, 440, 880, 1320, source.width)
    lines = (0, 230, 447, 680, source.height)
    for form in range(2):
        for col, name in enumerate(POSE_NAMES):
            frames = []
            for row in (2 * form, 2 * form + 1):
                left = columns[col]
                part = source.crop((left, lines[row], columns[col + 1], lines[row + 1]))
                alpha = part.getchannel("A").point(lambda value: 255 if value >= 160 else 0)
                bounds = alpha.getbbox()
                if bounds is None:
                    raise ValueError(f"{name} : découpe source vide")
                part.putalpha(alpha)
                anchor, height = POSE_LAYOUT[row][col]
                scale = height / (bounds[3] - bounds[1])
                sprite = part.crop(bounds).resize((round((bounds[2] - bounds[0]) * scale), height), NEAREST)
                pixels = getattr(Image.Image, "get_flattened_data", Image.Image.getdata)(sprite)
                sprite.putdata([pose_color(pixel) if pixel[3] else (0, 0, 0, 0) for pixel in pixels])
                frame = Image.new("RGBA", CELL)
                frame.alpha_composite(sprite, (PIVOT[0] - round((anchor - left - bounds[0]) * scale),
                                               PIVOT[1] - height - 1))
                frames.append(frame)
            yield "awake_" + name if form else name, tuple(frames)


def place(source, pose, shift=(0, 0)):
    left, top, _, _ = pose.box
    x, y = pose.anchor
    frame = Image.new("RGBA", CELL)
    frame.alpha_composite(cut(source, pose), (
        PIVOT[0] - round((x - left) * pose.scale) + shift[0],
        PIVOT[1] - round((y - top) * pose.scale) + shift[1],
    ))
    return frame


def outlined(frame):
    # Le fond retiré emporte aussi les pixels les plus sombres des bords.
    # Leur restituer un contour d'un pixel, en conservant les trous de la cape.
    edge = Image.new("RGBA", CELL, OUTLINE)
    alpha = frame.getchannel("A")
    border = alpha
    for offset in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        shifted = Image.new("L", CELL)
        shifted.paste(alpha, offset)
        border = ImageChops.lighter(border, shifted)
    edge.putalpha(border)
    edge.alpha_composite(frame)
    return edge


def scythe(source, awake):
    """Lame prélevée sur la pose de repos, avec un manche de 42 px."""
    box = (804, 460, 834, 505) if awake else (827, 44, 861, 85)
    blade = cut(source, Pose(box, (0, 0), .76))
    weapon = Image.new("RGBA", (30, 45))
    draw = ImageDraw.Draw(weapon)
    draw.line([(3, 44), (6, 32), (8, 20), (10, 4)], fill="#3B3541", width=3)
    draw.line([(3, 44), (6, 32), (8, 20), (10, 4)], fill="#968082")
    for x, y in ((4, 41), (6, 34), (7, 28), (8, 22), (9, 15)):
        draw.line((x - 1, y + 1, x + 1, y - 1), fill="#D9CDC2")
    weapon.alpha_composite(blade, (4, 0))
    return weapon


def hold(body, weapon, angle, grip):
    """Tourne Murmure autour d'un point du manche, puis l'aligne sur la main."""
    joint = (7, 25)
    layer = Image.new("RGBA", (96, 96))
    layer.alpha_composite(weapon, (48 - joint[0], 48 - joint[1]))
    layer = layer.rotate(angle, resample=NEAREST)
    body.alpha_composite(layer, (grip[0] - 48, grip[1] - 48))
    return body


def armed_idle(source, poses, awake):
    weapon = scythe(source, awake)
    idle = []
    for index, stance in enumerate(poses):
        left, top, _, bottom = stance.box
        x, _ = stance.anchor
        body = Pose((left, top, x + 12, bottom), stance.anchor, stance.scale)
        frame = hold(place(source, body), weapon, (8, 5, 3, 6)[index], (59, 34))
        if awake:
            # Deux reflets d'ivoire sur la pommette et la mâchoire,
            # sous l'œil bleu laissé par la référence.
            jaw_x = (49, 48, 48, 49)[index]
            draw = ImageDraw.Draw(frame)
            draw.line((jaw_x, 33, jaw_x + 2, 33), fill="#D9CDC2")
            draw.point((jaw_x + 1, 34), fill="#968082")
        idle.append(frame)
    return tuple(idle)


def guillotine(source, awake):
    weapon = scythe(source, awake)
    # La lame traverse le haut du cadre puis plonge devant la main.
    # Préserver le capuchon et l'appui, enlever l'ancienne lame à droite.
    stance = AWAKE[0] if awake else IDLE[0]
    left, top, _, bottom = stance.box
    x, _ = stance.anchor
    base = Pose((left, top, x + 12, bottom), stance.anchor, stance.scale)
    lowered = AWAKE_HEAVY[2] if awake else HEAVY[2]
    left, top, _, bottom = lowered.box
    x, _ = lowered.anchor
    crouch = Pose((left, top, x + 10, bottom), lowered.anchor, lowered.scale)
    charge = hold(place(source, base), weapon, 25, (56, 35))
    impact = hold(place(source, crouch), weapon, -115, (56, 33))
    recovery = hold(place(source, crouch, (0, 1)), weapon, -146, (56, 32))
    draw = ImageDraw.Draw(impact)
    # Sillage étroit, éteint dès le retour de la lame.
    draw.arc((55, 9, 82, 60), -59, 75, fill="#356D89", width=4 if awake else 3)
    draw.arc((58, 13, 80, 59), -51, 77, fill="#58B9DD", width=2)
    draw.arc((60, 24, 79, 57), -18, 83, fill="#B5F2FB")
    return charge, impact, recovery


def rows(source):
    def frames(*poses):
        return tuple(place(source, pose) for pose in poses)

    normal_heavy = guillotine(source, False)
    awake_heavy = guillotine(source, True)
    second_step = place(source, RUN[1], (-1, 1))
    awake_step = place(source, AWAKE_RUN[1], (-1, 1))
    downed = place(source, DOWN)
    downed_breath = downed.copy()
    cape = downed.crop((24, 33, 42, 48))
    downed_breath.paste((0, 0, 0, 0), (24, 33, 42, 48))
    downed_breath.alpha_composite(cape, (24, 34))
    return (
        ("idle", armed_idle(source, IDLE, False)),
        ("run", (*frames(*RUN), second_step)),
        ("jump", frames(AIR[1])),
        ("fall", frames(AIR[3])),
        ("attack_1", frames(CUT[2], CUT[3], CUT[1])),
        ("attack_2", frames(CUT[4], CUT[2], CUT[0])),
        ("attack_3", (place(source, CUT[5]), place(source, HEAVY[3], (-4, 0)),
                      *frames(CUT[3], CUT[1]))),
        ("air_attack", (place(source, CUT[4], (0, -4)),
                        place(source, AIR[4], (2, -3)), place(source, AIR[2], (0, -3)))),
        ("heavy", normal_heavy),
        ("dodge", frames(*DODGE)),
        ("hurt", frames(HURT)),
        ("downed", (downed, downed_breath)),
        ("reviving", frames(*LANTERN)),
        ("land", frames(LAND)),
        ("get_up", frames(DODGE[1], HURT)),
        ("awake_idle", armed_idle(source, AWAKE, True)),
        ("awake_run", (*frames(*AWAKE_RUN), awake_step)),
        ("awake_attack", frames(AWAKE_CUT[2], AWAKE_CUT[3], AWAKE_CUT[0])),
        ("awake_heavy", awake_heavy),
    )


def exports(animations):
    width, height = CELL
    sheet = Image.new("RGBA", (6 * width, len(animations) * height))
    review = Image.new("RGB", (sheet.width * 3, len(animations) * (3 * height + 23)), "#62646a")
    labels = ImageDraw.Draw(review)
    for row, (name, frames) in enumerate(animations):
        review_y = row * (3 * height + 23)
        labels.rectangle((0, review_y, review.width, review_y + 22), fill="#35373d")
        labels.text((10, review_y + 3), name, fill="white", font_size=16)
        for col, frame in enumerate(frames):
            frame = outlined(frame)
            box = frame.getbbox()
            if box is None or (box[0] == 0 or box[1] == 0 or box[2] == width or box[3] == height):
                raise ValueError(f"{name}[{col}] : pose vide ou au bord de la case ({box})")
            sheet.paste(frame, (col * width, row * height))
            zoom = frame.resize((width * 3, height * 3), NEAREST)
            review.paste(zoom, (col * width * 3, review_y + 23), zoom)
    mask = Image.new("RGBA", sheet.size)
    mask.paste("white", (0, 0, *sheet.size), sheet.getchannel("A"))
    return {
        LIVE / "faucheuse_sheet.png": sheet,
        LIVE / "faucheuse_sheet_mask.png": mask,
        CONTROL: review,
    }


def check_catalog(animations):
    catalog = (ROOT / "scripts/visual/sprite_catalog.gd").read_text()
    entry = catalog.split('&"faucheuse": {', 1)[1].split("\n\t},", 1)[0]
    expected = [(name, str(row), str(len(frames))) for row, (name, frames) in enumerate(animations)]
    if (f'"frame": Vector2i{CELL}, "pivot": Vector2i{PIVOT}' not in entry
            or re.findall(r'&"(\w+)": \{"row": (\d+), "frames": (\d+),', entry) != expected):
        raise ValueError("Grille ou animations différentes du catalogue Faucheuse")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare les exports sans les réécrire")
    args = parser.parse_args()
    with Image.open(SOURCE) as image:
        animations = rows(image.convert("RGBA"))
    with Image.open(POSE_SOURCE) as image:
        animations += tuple(combat_rows(image.convert("RGBA")))
    check_catalog(animations)
    for path, expected in exports(animations).items():
        if args.check:
            with Image.open(path) as actual:
                if (actual.size != expected.size or actual.mode != expected.mode
                        or ImageChops.difference(actual, expected).getbbox(alpha_only=False)):
                    raise ValueError(f"Export divergent : {path.relative_to(ROOT)}")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            expected.save(path)
    print(f"Faucheuse V3 · {len(animations)} lignes · {sum(len(frames) for _, frames in animations)} images")


if __name__ == "__main__":
    main()
