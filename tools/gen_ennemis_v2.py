#!/usr/bin/env python3
"""Fabrique et contrôle les planches des ennemis et des communautés à partir de l'atlas de reprise."""

import argparse
import json
import re
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
ENEMIES = ROOT / "art/enemies"
PROPS = ROOT / "art/props"
CONTROL = ROOT / "docs/controles/ennemis_v2_planche.png"
NEAREST = Image.Resampling.NEAREST
# Fourrure, cuir, peau, os et fer. Le rouge et le jaune signalent le danger.
MATERIALS = (
    "#211b20", "#312829", "#403538", "#4d3e37", "#5a4940", "#6b5548",
    "#806757", "#977862", "#b28f72", "#c5a88a", "#d9c6a6", "#ebd9b7",
    "#423e40", "#585154", "#716867", "#8d8380", "#aaa29b",
)
DANGER = ("#d65535", "#ffba56", "#ffe192")
MATERIAL_RGB = {bytes.fromhex(color[1:]) for color in MATERIALS}
DANGER_RGB = {bytes.fromhex(color[1:]) for color in DANGER}


@dataclass(frozen=True)
class Pose:
    # Décalage de la tête, variation de hauteur, pas gauche/droit, main, outil.
    lean: int
    height: int
    stride: tuple[int, int]
    hand: tuple[int, int]
    tip: tuple[int, int]


POSES = {
    "grunt": {
        "idle": (Pose(0, 0, (0, 0), (6, -11), (11, -16)),
                 Pose(0, -1, (0, 0), (6, -10), (11, -15))),
        "walk": (Pose(0, 0, (-1, 0), (6, -11), (11, -15)),
                 Pose(1, 1, (2, -2), (5, -12), (10, -17)),
                 Pose(0, 0, (3, -3), (6, -10), (12, -14)),
                 Pose(1, 1, (0, -2), (6, -12), (11, -17))),
        "windup": (Pose(-1, -1, (-1, 0), (-3, -22), (-8, -27)),
                   Pose(-3, -2, (-2, -1), (-6, -23), (-12, -25))),
        "active": (Pose(2, 0, (1, 1), (12, -13), (23, -12)),
                   Pose(2, -1, (1, 1), (11, -12), (21, -7))),
        "recovery": (Pose(1, -1, (1, 1), (9, -8), (16, -14)),),
        "stagger": (Pose(-2, 1, (-2, -1), (3, -14), (-4, -15)),),
    },
    "lanceur": {
        "idle": (Pose(0, 0, (0, 0), (3, -13), (4, -8)),
                 Pose(0, -1, (0, 0), (3, -12), (4, -7))),
        "windup": (Pose(-1, 0, (0, 0), (-2, -23), (-6, -25)),
                   Pose(-2, 0, (-1, 0), (-3, -24), (-7, -27))),
        "active": (Pose(2, 0, (0, 1), (8, -21), (10, -19)),),
        "recovery": (Pose(1, -1, (0, 0), (6, -16), (7, -11)),),
        "stagger": (Pose(-2, 0, (0, -1), (1, -11), (-1, -7)),),
    },
}

# Polygones détourés dans la première rangée de l'atlas repris, en pixels source.
# On isole le corps et la main arrière. La main armée est animée à part.
SOURCE_BODY = {
    "grunt": ((28, 27), (253, 27), (253, 157), (216, 205), (226, 238),
              (215, 287), (277, 394), (277, 430), (20, 430), (20, 110)),
    "lanceur": ((418, 36), (591, 36), (591, 124), (567, 186), (550, 212),
                (559, 245), (639, 371), (639, 429), (388, 429), (388, 112)),
}
BODY_SIZE = {"grunt": (18, 27), "lanceur": (12, 29)}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def catalog(enemy):
    code = (ROOT / "scripts/visual/sprite_catalog.gd").read_text()
    block = code.split(f'&"{enemy}": {{', 1)[1].split("\n\t},", 1)[0]
    width, height, pivot_x, pivot_y = map(int, re.search(
        r'"frame": Vector2i\((\d+), (\d+)\), "pivot": Vector2i\((\d+), (\d+)\)',
        block,
    ).groups())
    rows = [(name, int(row), int(count)) for name, row, count in re.findall(
        r'&"(\w+)": \{"row": (\d+), "frames": (\d+)', block,
    )]
    return (width, height), (pivot_x, pivot_y), rows


def source_body(atlas, enemy):
    polygon = SOURCE_BODY[enemy]
    xs, ys = zip(*polygon)
    left, top = min(xs), min(ys)
    body = atlas.crop((left, top, max(xs), max(ys)))
    stencil = Image.new("L", body.size)
    ImageDraw.Draw(stencil).polygon([(x - left, y - top) for x, y in polygon], fill=255)
    alpha = body.getchannel("A").point(lambda value: 255 if value >= 160 else 0)
    body.putalpha(ImageChops.multiply(alpha, stencil))
    return body.crop(body.getbbox())


def raster_body(source, size, materials=MATERIALS):
    body = source.resize(size, NEAREST)
    palette = Image.new("P", (1, 1))
    colors = list(bytes.fromhex("".join(color[1:] for color in materials)))
    palette.putpalette(colors + colors[:3] * (256 - len(materials)))
    rgb = body.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
    rgb.putalpha(body.getchannel("A"))
    return rgb


def draw_arm(frame, pivot, pose, enemy, animation):
    px, py = pivot
    hand = (px + pose.hand[0], py + pose.hand[1])
    tip = (px + pose.tip[0], py + pose.tip[1])
    shoulder = (px + 3 + pose.lean, py - 18 - pose.height)
    elbow = ((hand[0] + shoulder[0]) // 2, max(hand[1], shoulder[1]) + 3)
    draw = ImageDraw.Draw(frame)
    joints = (shoulder, elbow, hand)
    grunt = enemy == "grunt"
    draw.line(joints, fill=MATERIALS[0], width=5 if grunt else 4)
    draw.line(joints, fill=MATERIALS[7], width=3 if grunt else 2)
    draw.line((elbow, hand), fill=MATERIALS[4], width=2)
    x, y = hand
    if grunt:
        draw.line((hand, tip), fill=MATERIALS[0], width=4)
        draw.line((hand, tip), fill=MATERIALS[5], width=2)
        tx, ty = tip
        base = ((x + tx) // 2, (y + ty) // 2)
        # Masse ferrée biseautée, avec une arête lisible durant le recul.
        draw.line((base, tip), fill=MATERIALS[0], width=6)
        draw.line((base, tip), fill=MATERIALS[13], width=4)
        draw.line(((base[0], base[1] - 1), (tx, ty - 1)),
                  fill=DANGER[0] if animation == "windup" else MATERIALS[16])
        draw.point((tx, ty), fill=DANGER[2] if animation == "windup" else MATERIALS[14])
    else:
        draw.line((hand, tip), fill=MATERIALS[7])
        if animation != "active":
            tx, ty = tip
            draw.rectangle((tx - 1, ty - 1, tx + 1, ty + 1), fill=MATERIALS[0])
            draw.point(tip, fill=DANGER[1] if animation == "windup" else MATERIALS[16])
            if animation == "windup":
                draw.point((tx, ty - 1), fill=DANGER[2])
    draw.line(((x, y), (x, y + 1)), fill=MATERIALS[9])


def render_frame(source, enemy, size, pivot, pose, animation, old):
    width, base_height = BODY_SIZE[enemy]
    body = raster_body(source, (width, base_height + pose.height))
    detail = ImageDraw.Draw(body)
    eye_y = round((3 if enemy == "grunt" else 4) * body.height / base_height)
    if enemy == "grunt":
        detail.line(((12, eye_y - 1), (14, eye_y - 1)), fill=MATERIALS[10])
        detail.point((13, eye_y), fill=MATERIALS[0])
        detail.point((14, eye_y + 1), fill=MATERIALS[11])
    else:
        detail.point((8, eye_y - 1), fill=MATERIALS[0])
        detail.point((8, eye_y), fill=MATERIALS[9])
    px, py = pivot
    frame = Image.new("RGBA", size)
    # Déformation continue vers les épaules, puis déplacement indépendant des
    # deux appuis sous le genou. Le bord du sol reste à py dans chaque pose.
    for y in range(body.height):
        from_ground = body.height - y - 1
        left = px - width // 2 + round(pose.lean * min(1, from_ground / 18))
        strip = body.crop((0, y, width, y + 1))
        if from_ground >= 8:
            frame.alpha_composite(strip, (left, py - from_ground - 1))
        else:
            for start, end, step in ((0, width // 2, pose.stride[0]),
                                     (width // 2, width, pose.stride[1])):
                step = round(step * (8 - from_ground) / 8)
                frame.alpha_composite(strip.crop((start, 0, end, 1)),
                                      (left + start + step, py - from_ground - 1))

    # Filet d'un pixel sur la silhouette, sans déplacer la ligne d'appui.
    ink = outline_body(frame)
    draw_arm(ink, pivot, pose, enemy, animation)

    # La traînée du grunt garde exactement les pixels et la portée du V1.
    # Son alpha devient binaire comme celui de la silhouette.
    if enemy == "grunt" and animation == "active":
        sparks = Image.new("RGBA", size)
        for y in range(size[1]):
            for x in range(size[0]):
                a = old.getpixel((x, y))[3]
                if 0 < a < 255:
                    sparks.putpixel((x, y), (255, 186, 86, 255) if a >= 150
                                    else (214, 85, 53, 255))
        ink.alpha_composite(sparks)

    # Les limites historiques des poses préservent l'emprise visuelle et la
    # portée en avant. Lors de l'armé, l'outil reste dans le cadre historique.
    bounds = old.getbbox()
    result = Image.new("RGBA", size)
    result.paste(ink.crop(bounds), bounds[:2])
    return result


def silhouette(sheet):
    mask = Image.new("RGBA", sheet.size)
    mask.paste("white", (0, 0, *sheet.size), sheet.getchannel("A"))
    return mask


def build(atlas, enemy):
    size, pivot, rows = catalog(enemy)
    width, height = size
    filename = f"{enemy}_sheet.png"
    with Image.open(ENEMIES / "_v1" / enemy / filename) as previous:
        old = previous.copy()
    columns = max(count for _, _, count in rows)
    require(old.size == (width * columns, height * len(rows)), f"{enemy} : dimensions V1")
    require(list(POSES[enemy]) == [name for name, _, _ in rows], f"{enemy} : rangées")
    sheet = Image.new("RGBA", old.size)
    source = source_body(atlas, enemy)
    for expected_row, (name, row, count) in enumerate(rows):
        poses = POSES[enemy][name]
        require(row == expected_row and len(poses) == count, f"{enemy}/{name} : grille")
        for col in range(columns):
            origin = (col * width, row * height)
            box = (*origin, origin[0] + width, origin[1] + height)
            old_frame = old.crop(box)
            label = f"{enemy}/{name}/{col + 1}"
            require(bool(old_frame.getbbox()) == (col < count), f"{label} : occupation V1")
            if col >= count:
                continue
            frame = render_frame(source, enemy, size, pivot, poses[col], name, old_frame)
            alpha = frame.getchannel("A")
            require(set(alpha.tobytes()) == {0, 255}, f"{label} : alpha")
            rgba = frame.tobytes()
            colors = {rgba[i:i + 3] for i in range(0, len(rgba), 4) if rgba[i + 3]}
            require(colors <= MATERIAL_RGB | DANGER_RGB, f"{label} : palette")
            if name == "windup":
                require(colors & DANGER_RGB, f"{label} : signal de danger")
            elif not (enemy == "grunt" and name == "active"):
                require(not colors & DANGER_RGB, f"{label} : couleur de danger")
            px, py = pivot
            require(alpha.getbbox()[3] == py and
                    alpha.crop((px - 3, py - 1, px + 4, py)).getbbox(),
                    f"{label} : appui au pivot {pivot}")
            require(abs(alpha.getbbox()[1] - old_frame.getbbox()[1]) <= 3,
                    f"{label} : hauteur apparente")
            if name == "active":
                require(alpha.getbbox()[2] == old_frame.getbbox()[2], f"{label} : portée visuelle")
            sheet.paste(frame, origin)
    mask = silhouette(sheet)
    return old, sheet, mask


# Cellules de l'illustration de reprise. Le couvre-chef et les matières sont
# conservés au détourage, puis accentués sur la grille native.
ATLAS_CELLS = {
    "boss_puits": (2, 0), "boss_cretes": (3, 0),
    "puits_defender": (4, 0), "puits_raider": (0, 1), "puits_carrier": (1, 1),
    "cretes_defender": (2, 1), "cretes_raider": (3, 1), "cretes_carrier": (4, 1),
}
FACTION_CLOTH = {
    "puits": ("#28343b", "#384b54", "#49616d", "#617b85", "#899ea3"),
    "cretes": ("#392e3c", "#524052", "#6b536b", "#896d84", "#aa8ca1"),
}
STONE = ("#363940", "#51565f", "#696f76", "#8b9196", "#b2b4af")
BOSS_MOTION = {
    "idle": ((0, 0, 0), (0, -1, 0)),
    "walk": ((0, -2, 2), (1, -1, 0), (0, 2, -2), (1, 0, -1)),
    "windup": ((-10, -2, 2),),
    "active": ((7, -3, 2),),
    "stagger": ((-4, 0, 1),),
    "dead": ((9, 0, -3),),
}
UNIT_MOTION = ((0, 0, 0), (1, -2, 2), (0, 2, -2), (4, -1, 2))


def faction_source(atlas, key, carrying=True):
    col, row = ATLAS_CELLS[key]
    w, h = atlas.size
    cell = atlas.crop((col * w // 5, row * h // 2, (col + 1) * w // 5, (row + 1) * h // 2))
    alpha = cell.getchannel("A").point([0] * 220 + [255] * 36)
    cut = ImageDraw.Draw(alpha)
    if key == "boss_cretes":
        # La hampe d'Ivrène reste dessinée par le jeu.
        cut.polygon(((241, 238), (257, 187), (354, 185), (354, 300), (253, 279)), fill=0)
    if key.endswith("carrier") and not carrying:
        # Retirer la cruche tenue devant le corps. Le paquetage dorsal reste.
        edge = 216 if key.startswith("puits") else 221
        cut.polygon(((edge - 7, 177), (354, 163), (354, 308), (edge - 16, 300)), fill=0)
    cell.putalpha(alpha)
    return cell.crop(alpha.getbbox())


def outline_body(body):
    alpha = body.getchannel("A")
    edge = alpha.copy()
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        shifted = Image.new("L", body.size)
        shifted.paste(alpha, (dx, dy))
        edge = ImageChops.lighter(edge, shifted)
    ink = Image.new("RGBA", body.size, MATERIALS[0])
    ink.putalpha(edge)
    ink.alpha_composite(body)
    return ink


def animate_faction(source, key, size, pivot, old, motion, state):
    faction = key.split("_")[1] if key.startswith("boss") else key.split("_")[0]
    cloth = FACTION_CLOTH[faction]
    palette = MATERIALS + cloth + STONE
    left, top, right, bottom = old.getbbox()
    width, height = right - left, bottom - top
    lean, rear, front = motion
    px, py = pivot
    body = raster_body(source, (width, height), palette)
    detail = ImageDraw.Draw(body)
    # Reprise de la coiffe à la main pour préserver son identité à la taille de jeu.
    head = round(width * (0.46 if key == "boss_puits" else 0.53))
    if faction == "puits":
        detail.polygon(((head - 4, 6), (head - 4, 2), (head + 2, 1),
                        (head + 4, 3), (head + 4, 6)), fill=cloth[2], outline=cloth[0])
        detail.line((head - 3, 2, head + 2, 2), fill=cloth[4])
        detail.line((head - 3, 5, head + 4, 5), fill=cloth[3])
    else:
        detail.polygon(((head - 6, 1), (head - 2, 2), (head, 0),
                        (head + 4, 3), (head + 4, 6), (head + 1, 4),
                        (head - 3, 7), (head - 2, 4)),
                       fill=cloth[3], outline=cloth[0])
        detail.line((head - 5, 2, head - 1, 3), fill=cloth[4])
        detail.point((head + 1, 1), fill=cloth[4])
        # Pan de capuche et diagonale de corde, dans la continuité de la coiffe.
        shoulder = height * 2 // 5
        detail.polygon(((head - 3, 6), (head + 2, 9), (head + 2, shoulder),
                        (head - 4, shoulder + 1), (head - 5, shoulder - 2)),
                       fill=cloth[1], outline=cloth[0])
        detail.line((head - 3, 8, head - 4, shoulder - 1), fill=cloth[3])
        detail.line((head - 3, shoulder - 2, head + 1, shoulder - 4), fill=MATERIALS[9])
    if key == "boss_puits":
        # Trois plaques taillées à joints décalés sur le harnois.
        for x, y, w in ((7, 11, 14), (9, 17, 12), (11, 23, 9)):
            detail.polygon(((x, y + 2), (x + 3, y), (x + w, y),
                            (x + w - 1, y + 4), (x + 2, y + 5)),
                           fill=STONE[2], outline=STONE[0])
            detail.line((x + 3, y + 1, x + w - 2, y + 1), fill=STONE[4])
            detail.point((x + 3, y + 3), fill=STONE[1])

    # Cisaillement du buste et déplacement des appuis indépendants sous le genou.
    margin = 10
    posed = Image.new("RGBA", (width + margin * 2, height))
    knees = max(4, height // 4)
    for y in range(height):
        shift = round(lean * (1 - y / (height - 1)))
        if y < height - knees:
            posed.paste(body.crop((0, y, width, y + 1)), (margin + shift, y))
            continue
        for start, end, step in ((0, width // 2, rear), (width // 2, width, front)):
            foot = round(step * (y - height + knees + 1) / knees)
            posed.paste(body.crop((start, y, end, y + 1)), (margin + start + shift + foot, y))

    ink = outline_body(posed)
    sprite = ink.crop(ink.getbbox()).resize((width, height), NEAREST)
    frame = Image.new("RGBA", size)
    frame.paste(sprite, (left, top))
    draw = ImageDraw.Draw(frame)
    if key == "boss_puits" and state == "windup":
        # Bras libre haut et en retrait, distinct du bouclier planté devant.
        arm = ((px - 6, top + 16), (px - 14, top + 18), (px - 15, top + 9))
        draw.line(arm, fill=MATERIALS[0], width=6)
        draw.line(arm, fill=STONE[2], width=4)
        draw.line((px - 16, top + 8, px - 14, top + 8), fill=STONE[4], width=2)
    if key == "boss_cretes" and state != "dead":
        # Main avant au niveau de la lance moteur (y = -15).
        grip = px - 6 if state == "windup" else px + (6 if state == "active" else 4)
        shoulder = px - 3 if state == "windup" else px + 1
        arm = ((shoulder, py - 23), (grip - 2, py - 17), (grip, py - 15))
        draw.line(arm, fill=MATERIALS[0], width=3)
        draw.line(arm, fill=cloth[2], width=2)
        draw.point((grip, py - 16), fill=MATERIALS[10])
    if state == "windup":
        # Liseré de tension sur le bras en retrait. Les armes et zones sont
        # synchronisées par le rendu du jeu, indépendamment de ce détail.
        x, y = (px - 13, top + 11) if key == "boss_puits" else (px - 7, py - 17)
        draw.line((x - 3, y + 2, x, y - 2, x + 3, y - 3), fill=DANGER[0], width=2)
        draw.line((x - 2, y + 1, x, y - 1, x + 2, y - 2), fill=DANGER[1])
    elif key.endswith("raider") and state == "attaque":
        y = py - height // 2
        draw.line((px + 1, y + 1, right - 6, y, right - 2, y - 3), fill=MATERIALS[0], width=4)
        draw.line((px + 1, y + 1, right - 6, y, right - 2, y - 3), fill=MATERIALS[8], width=2)
        draw.line((right - 6, y, right - 1, y - 6, right - 1, y - 3), fill=STONE[4])
    elif key.endswith("defender") and state == "attaque":
        y = py - height // 2
        draw.polygon(((right - 8, y - 6), (right - 1, y - 3), (right - 2, y + 3),
                      (right - 6, y + 7), (right - 9, y + 4)),
                     fill=STONE[1], outline=MATERIALS[0])
        draw.line((right - 7, y - 5, right - 2, y - 3, right - 3, y + 3), fill=STONE[4])
        draw.point((right - 5, y), fill=STONE[3])
    elif state == "eau_transportée":
        y = py - 11
        draw.polygon(((right - 7, y - 3), (right - 4, y - 3), (right - 4, y - 1),
                      (right - 2, y + 1), (right - 3, y + 5), (right - 8, y + 5),
                      (right - 9, y + 1), (right - 7, y - 1)),
                     fill=MATERIALS[6], outline=MATERIALS[0])
        draw.line((right - 7, y, right - 4, y), fill=cloth[4])
        draw.line((right - 7, y + 2, right - 7, y + 3), fill=MATERIALS[10])

    # Un ourlet de botte conserve un appui proche du pivot dans les foulées.
    if not frame.getchannel("A").crop((px - 3, py - 1, px + 4, py)).getbbox():
        draw.line((px - 2, py - 1, px + 2, py - 1), fill=MATERIALS[0])
        draw.line((px - 2, py - 2, px + 2, py - 2), fill=MATERIALS[4])
    alpha = frame.getchannel("A")
    require(alpha.getbbox() == old.getbbox(), f"{key}/{state} : emprise V1 {alpha.getbbox()}")
    require(set(alpha.tobytes()) == {0, 255}, f"{key}/{state} : alpha")
    rgba = frame.tobytes()
    colors = {rgba[i:i + 3] for i in range(0, len(rgba), 4) if rgba[i + 3]}
    allowed = {bytes.fromhex(color[1:]) for color in palette}
    require(colors <= allowed | (DANGER_RGB if state == "windup" else set()),
            f"{key}/{state} : palette")
    require(bool(colors & DANGER_RGB) == (state == "windup"), f"{key}/{state} : télégraphe")
    require(alpha.getbbox()[3] == py and alpha.crop((px - 3, py - 1, px + 4, py)).getbbox(),
            f"{key}/{state} : pivot")
    return frame


def build_faction(atlas, key, prop):
    if prop:
        manifest = json.loads((PROPS / "MANIFEST.json").read_text())[key + ".png"]
        pivot = tuple(manifest["ancre"])
        boxes = [tuple(rect) for rect in manifest["découpage"]]
        names = manifest["états"]
        require(pivot == (16, 32) and boxes == [(32 * i, 0, 32, 32) for i in range(4)],
                f"{key} : découpage du moteur")
        final = "eau_transportée" if key.endswith("carrier") else "attaque"
        require(names == ["repos", "marche_A", "marche_B", final], f"{key} : états")
        path = PROPS / "_v1" / (key + ".png")
        expected_size = tuple(manifest["taille_png"])
        poses = [(name, 0, index, motion) for index, (name, motion) in
                 enumerate(zip(names, UNIT_MOTION))]
        columns = len(boxes)
        size = boxes[0][2:]
        rows = [("repos / marche A / marche B / " + final, 0, columns)]
    else:
        size, pivot, rows = catalog(key)
        require([name for name, _, _ in rows] == list(BOSS_MOTION), f"{key} : rangées")
        columns = max(count for _, _, count in rows)
        expected_size = (size[0] * columns, size[1] * len(rows))
        poses = []
        for index, (name, row, count) in enumerate(rows):
            require(index == row and count == len(BOSS_MOTION[name]), f"{key}/{name} : grille")
            poses.extend((name, row, col, motion) for col, motion in enumerate(BOSS_MOTION[name]))
        path = ENEMIES / "_v1" / key / f"{key}_sheet.png"

    with Image.open(path) as previous:
        old = previous.copy()
    require(old.size == expected_size and old.mode == "RGBA", f"{key} : dimensions / mode V1")
    sheet = Image.new("RGBA", old.size)
    source = faction_source(atlas, key, carrying=False)
    width, height = size
    for name, row, col, motion in poses:
        x, y = col * width, row * height
        frame = old.crop((x, y, x + width, y + height))
        require(frame.getbbox(), f"{key}/{name}/{col} : case V1 vide")
        art = faction_source(atlas, key) if name == "eau_transportée" else source
        sheet.paste(animate_faction(art, key, size, pivot, frame, motion, name), (x, y))
    for _, row, count in rows:
        box = (count * width, row * height, columns * width, (row + 1) * height)
        require(not old.crop(box).getbbox() and not sheet.crop(box).getbbox(), f"{key}/{row} : cases vides")
    return old, sheet, None if prop else silhouette(sheet), size, rows


def contact_sheet(results):
    scale = 3
    panel_width, header, padding = 1016, 22, 18
    total_height = sum(len(rows) * (height * scale + padding)
                       for _, _, _, (_, height), rows in results.values())
    board = Image.new("RGB", (2 * panel_width, header + total_height), "#222123")
    draw = ImageDraw.Draw(board)
    with Image.open(ROOT / "art/environment/carrefour/mid.png") as environment:
        painted = environment.convert("RGB")
    for panel, title in enumerate(("ROCHE #222123", "CARREFOUR / FOND PEINT")):
        draw.text((panel * panel_width + 12, 4), f"{title}     V1 > V2     x3", fill="#ebd9b7")
    y = header
    for enemy, (old, new, _, (width, height), rows) in results.items():
        line_height = height * scale + padding
        background = ImageOps.fit(painted, (panel_width, line_height), Image.Resampling.BICUBIC)
        for name, row, count in rows:
            for panel in range(2):
                start = panel * panel_width
                if panel:
                    board.paste(background, (start, y))
                draw.rectangle((start, y, start + panel_width - 1, y + 13), fill="#17131a")
                draw.text((start + 12, y), f"{enemy} / {name} / {count} images", fill="#ebd9b7")
                for col in range(count):
                    box = (col * width, row * height, (col + 1) * width, (row + 1) * height)
                    for version, sheet in enumerate((old, new)):
                        sprite = sheet.crop(box).resize((width * scale, height * scale), NEAREST)
                        x = start + 8 + col * 250 + version * 121 + 60 - width * scale // 2
                        board.paste(sprite, (x, y + line_height - height * scale - 3), sprite)
            y += line_height
    return board


def deliver(path, image, check):
    if check:
        with Image.open(path) as actual:
            require((actual.size, actual.mode, actual.tobytes()) ==
                    (image.size, image.mode, image.tobytes()), f"{path.relative_to(ROOT)} : différent")
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare sans écrire")
    args = parser.parse_args()
    with Image.open(ENEMIES / "_sources/atlas.png") as atlas:
        results = {}
        for enemy in POSES:
            size, _, rows = catalog(enemy)
            results[enemy] = (*build(atlas, enemy), size, rows)
        for key in ATLAS_CELLS:
            results[key] = build_faction(atlas, key, not key.startswith("boss"))
    for key, (_, sheet, mask, _, _) in results.items():
        if mask is None:
            deliver(PROPS / f"{key}.png", sheet, args.check)
        else:
            deliver(ENEMIES / key / f"{key}_sheet.png", sheet, args.check)
            deliver(ENEMIES / key / f"{key}_sheet_mask.png", mask, args.check)
    deliver(CONTROL, contact_sheet(results), args.check)
    print("10 planches, 4 masques et planche de contrôle validés.")


if __name__ == "__main__":
    main()
