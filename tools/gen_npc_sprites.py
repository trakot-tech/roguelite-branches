#!/usr/bin/env python3
"""Produit et contrôle les PNG des deux lots à partir des sources ImageGen (Pillow)."""
import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
NPCS = ROOT / "art/npcs"
CONTROL = ROOT / "docs/controles/pnj_lot1_planche.png"
CONTROL_LOT2 = ROOT / "docs/controles/pnj_lot2_planche.png"
CELL = (96, 64)
PIVOT = (48, 56)
NEAREST = Image.Resampling.NEAREST
OUTLINE = "#17131A"
RESERVED = {"#309C80", "#68D2AE", "#4270D8", "#76A6FC"}

# Rangées, hauteur du corps, couleurs du brief retenues pour chaque personnage.
SPECS = {
    "vernelle": (
        (("idle", 6), ("talk", 4), ("cane_tap", 4), ("pull_rope", 4), ("walk", 6)),
        30,
        "6E5E4C 8A7660 A48E72 3F4048 565866 6E7080 4A3628 5A4232 765A44 "
        "8E644E B88A6E D0A486 8C8780 B8B2A8 D6D0C6 8A6A4A B08A68",
    ),
    "cabre": (
        (("idle", 6), ("talk", 4), ("notch", 6), ("walk", 6)),
        37,
        "4A382C 5E4636 7A5C46 2E241E 3E2E24 5A4232 2E2F33 3A3A40 4D4C59 "
        "5E3E30 7A5240 94684F 8C8780 8E8676 B8AE98 8A6A4A C8BCA4",
    ),
    "tracelin": (
        (("idle", 6), ("talk", 4), ("freeze", 4), ("walk", 6)),
        33,
        "3E3946 4E4858 655E70 7E7688 4A423C 5A5048 6E6458 D8D2C4 5A4232 "
        "8A6A4A 8C7060 A08470 C8A890 9C988E C8C4BC E2DED6",
    ),
    "lisandre": (
        (("idle", 6), ("talk", 4), ("arms_crossed", 4), ("inspect", 6)),
        32,
        "2D3A40 38484F 51646A 6A8088 464C56 5E6672 4E3A2C 6B4E3A 86644A "
        "6E7480 8890A0 B4BAC4 58544E 8C877E 7E5A46 A47A60 C49A7E",
    ),
    "neve": (
        (("idle", 6), ("talk", 4), ("scoff", 4), ("stand_up", 6)),
        22,
        "473E48 584E57 6E5F6C 8A7888 6E5E4C 8A7660 A48E72 3A302C 5E5048 "
        "9C9282 C8BCA4 4E4C44 8A8470 8E6450 B08060 D0A486 4D4C59",
    ),
}
LOT1 = ("vernelle", "cabre", "tracelin")
LOT2 = ("lisandre", "neve")
SLED = ("#17131A", "#5A4232", "#8A6A4A", "#8E8676", "#B8AE98")


def source(name):
    with Image.open(NPCS / "_sources" / f"{name}.png") as image:
        if image.info:
            raise ValueError(f"Source {name}: métadonnées PNG inattendues")
        return image.convert("RGBA")


def palette_for(name):
    return (OUTLINE, *("#" + value for value in SPECS[name][2].split()))


def mask_for(image):
    return image.getchannel("A").point(lambda alpha: 255 if alpha >= 192 else 0)


def largest_cluster(mask):
    """Écarte les résidus de détourage isolés après réduction."""
    width, height = mask.size
    points = {(x, y) for y in range(height) for x in range(width) if mask.getpixel((x, y))}
    largest = set()
    while points:
        cluster = {points.pop()}
        pending = list(cluster)
        while pending:
            x, y = pending.pop()
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1),
                           (-1, -1), (-1, 1), (1, -1), (1, 1)):
                neighbor = x + dx, y + dy
                if neighbor in points:
                    points.remove(neighbor)
                    cluster.add(neighbor)
                    pending.append(neighbor)
        if len(cluster) > len(largest):
            largest = cluster
    clean = Image.new("L", mask.size)
    for point in largest:
        clean.putpixel(point, 255)
    return clean


def quantize(image, colors):
    mask = largest_cluster(mask_for(image))
    rgb = [ImageColor.getrgb(color) for color in colors]
    palette = Image.new("P", (1, 1))
    palette.putpalette([channel for color in rgb for channel in color])
    quantized = image.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE)
    outline = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(3)))
    result = Image.new("RGBA", image.size)
    result.paste(quantized.convert("RGBA"), mask=mask)
    result.paste(ImageColor.getcolor(OUTLINE, "RGBA"), mask=outline)
    return result


def atlas_cell(atlas, row_count, row, col):
    return atlas.crop((
        round(col * atlas.width / 6), round(row * atlas.height / row_count),
        round((col + 1) * atlas.width / 6), round((row + 1) * atlas.height / row_count),
    ))


def retouch(frame, name, animation, col):
    draw = ImageDraw.Draw(frame)
    outline = ImageColor.getrgb(OUTLINE)
    if name in ("vernelle", "tracelin"):
        # Les deux hampes sont trop fines pour survivre au contour automatique.
        ranges = {"vernelle": range(43, 55), "tracelin": range(26, 55)}
        for y in ranges[name]:
            candidates = [x for x in range(56 if name == "vernelle" else 57, 70)
                          if frame.getpixel((x, y))[:3] == outline]
            if candidates and (name == "tracelin" or y % 5 < 4):
                x = candidates[-1]
                color = "#8A6A4A" if y % 3 else "#5A4232"
                if name == "tracelin" and y % 4 == 1:
                    color = "#D8D2C4"
                draw.point((x, y), fill=color)

        if name == "tracelin":
            # Supprime le pixel de détourage au-dessus du crâne sur la pose de référence.
            if animation == "idle" and col == 0:
                draw.line((40, 22, 56, 22), fill=(0, 0, 0, 0))
            x = 60 + (0, 0, 0, 1, 1, 1)[col]
            if animation == "walk":
                x += (0, 0, 2, 3, 2, 1)[col]
            # Sommet de la règle à 40 px de la ligne de sol.
            draw.line((x, 16, x, 27), fill=OUTLINE)
            draw.line((x + 1, 17, x + 1, 27), fill="#8A6A4A")
            for y in (18, 22, 26):
                draw.point((x + 1, y), fill="#D8D2C4")
            if animation == "freeze" and col:
                for px, py in ((57, 42 + col), (59, 44 + col), (58, 47 + col))[:2 + (col == 3)]:
                    if frame.getpixel((px, py))[3] == 0:
                        draw.point((px, py), fill="#D8D2C4")
        else:
            if animation == "pull_rope":
                x, end = ((61, 30), (62, 33), (63, 30), (61, 30))[col]
                draw.line([(61, 0), (61, 11), (x + 1, 19), (x, end)],
                          fill=OUTLINE, width=3)
                draw.line([(61, 0), (61, 11), (x + 1, 19), (x, end)], fill="#8A6A4A")
                for y in range(3, 17, 4):
                    draw.point((61 if y < 12 else x + 1, y), fill="#A48E72")
            else:
                # Tête de canne et hampe, en retrait de la main avant.
                x = 59 + (1 if animation == "walk" and col in (1, 4, 5) else 0)
                end = 42
                if animation == "cane_tap" and col in (1, 2):
                    x, end = ((61, 39), (63, 36))[col - 1]
                draw.line([(x - 2, 23), (x, 23), (x + 1, 25), (x, end)],
                          fill=OUTLINE, width=3)
                draw.line([(x - 2, 23), (x, 23), (x + 1, 25), (x, end)], fill="#8A6A4A")
                foot = (x - 1, 55)
                if animation == "cane_tap":
                    foot = ((x - 1, 55), (x + 1, 52), (x + 3, 48), (x - 1, 55))[col]
                # Prolonge la hampe entre la prise et son point d'appui.
                grip = (x, end)
                draw.line((grip, foot), fill=OUTLINE, width=3)
                draw.line((grip, foot), fill="#8A6A4A")
                if animation != "cane_tap" or col in (0, 3):
                    draw.point(foot, fill="#5A4232")

    if name == "cabre":
        if animation != "notch" or col in (0, 5):
            # Éclats d'encoches sur la partie émergée du bâton.
            for y in range(21, 29, 3):
                hits = [x for x in range(33, 48) if frame.getpixel((x, y))[3]]
                if hits and hits[0] + 1 < hits[-1]:
                    draw.point((hits[0] + 1, y), fill="#C8BCA4")


def sprite(name, piece, animation, col, height):
    mask = mask_for(piece)
    left, top, right, _ = mask.getbbox()
    # Zone des bottes. La canne ou le bâton peut dépasser à droite.
    body_right = round(piece.width * {"vernelle": .59, "cabre": .79, "tracelin": .57}[name])
    if name == "cabre" and animation == "notch":
        body_right = round(piece.width * .71)
    band = mask.crop((0, round(piece.height * .72), body_right, piece.height))
    feet_left, _, feet_right, feet_bottom = band.getbbox()
    ground = feet_bottom + round(piece.height * .72)
    head_top = top
    if name == "vernelle" and animation == "pull_rope":
        head_top = mask.crop((0, 0, round(piece.width * .63), piece.height)).getbbox()[1]
    if name == "tracelin":
        head_top = mask.crop((0, 0, round(piece.width * .55), piece.height)).getbbox()[1]

    scale = height / (ground - head_top)
    # Le bord inférieur exclusif de la dernière rangée opaque est y=56.
    anchor = (feet_left + feet_right) / 2
    origin = (round(PIVOT[0] - (anchor - left) * scale),
              round(PIVOT[1] - (ground - top) * scale))
    cropped = piece.crop((left, top, right, ground))
    size = (round(cropped.width * scale), PIVOT[1] - origin[1])
    pixels = quantize(cropped.resize(size, NEAREST), palette_for(name))

    frame = Image.new("RGBA", CELL)
    frame.paste(pixels, origin)
    # Compense la disparition occasionnelle de la semelle lors de l'échantillonnage.
    foot_left = max(0, round(PIVOT[0] + (feet_left - anchor) * scale))
    foot_right = min(CELL[0], round(PIVOT[0] + (feet_right - anchor) * scale))
    sole = frame.crop((foot_left, 48, foot_right, PIVOT[1]))
    sole_bottom = sole.getbbox()[3] + 48
    if sole_bottom < PIVOT[1]:
        frame.paste(sole.crop((0, sole_bottom - 49, sole.width, sole_bottom - 48)),
                    (foot_left, PIVOT[1] - 1))
    retouch(frame, name, animation, col)
    return frame


def prepare_lot2_colors(image, name):
    """Ramène les matières générées vers les rampes sourdes du brief."""
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, alpha = pixels[x, y]
            if alpha < 192:
                continue
            color = None
            if name == "neve":
                if 12 <= r - b < 65 and 5 <= b - g < 45 and y < image.height * .45:
                    color = ("#473E48" if r < 100 else "#584E57" if r < 128 else
                             "#6E5F6C" if r < 154 else "#8A7888")
                elif r > 125 and 16 < r - g and g - b > 12:
                    color = "#8E6450" if r < 150 else "#B08060" if r < 200 else "#D0A486"
                elif max(r, g, b) - min(r, g, b) < 28 and 53 < r < 135:
                    color = "#4E4C44" if r < 80 else "#8A8470"
            elif y < image.height * .23 and b > g > r and g - r >= 8:
                color = ("#2D3A40" if g < 63 else "#38484F" if g < 88 else
                         "#51646A" if g < 100 else "#6A8088")
            elif r > 120 and r - g > 18 and g - b > 7:
                color = "#7E5A46" if r < 160 else "#A47A60" if r < 205 else "#C49A7E"
            if color:
                pixels[x, y] = (*ImageColor.getrgb(color), alpha)
    return image


def fitted_pose(piece, name, height, seat=False):
    """Réduit la silhouette détourée et pose son appui sur la ligne de sol."""
    mask = largest_cluster(mask_for(piece))
    box = mask.getbbox()
    require(box is not None, f"{name}: pose source vide")
    left, top, right, bottom = box
    if seat:
        floor = mask_for(piece).crop((0, bottom - max(1, (bottom - top) // 7),
                                      piece.width, bottom))
        anchor = floor.getbbox()[0] + 5 * (bottom - top) / height
    else:
        support = mask.crop((left, bottom - max(1, (bottom - top) // 8), right, bottom))
        start, _, end, _ = support.getbbox()
        anchor = left + (start + end) / 2
    scale = height / (bottom - top)
    width = round((right - left) * scale)
    cropped = piece.crop(box)
    cropped.putalpha(mask.crop(box))
    native = prepare_lot2_colors(cropped.resize((width, height), NEAREST), name)
    pixels = quantize(native, palette_for(name))
    bounds = pixels.getbbox()
    x = round(PIVOT[0] - (anchor - left) * scale)
    frame = Image.new("RGBA", CELL)
    frame.paste(pixels, (x, PIVOT[1] - bounds[3]))
    return frame


def retouch_lisandre(frame, animation, col):
    draw = ImageDraw.Draw(frame)
    if animation == "inspect":
        # Conduite fixe et deux contacts du marteau sur le col.
        draw.rectangle((56, 49, 75, 55), fill=(0, 0, 0, 0))
        draw.polygon([(56, 50), (59, 50), (61, 52), (61, 55), (58, 55),
                      (58, 53), (56, 53)], "#58544E", OUTLINE)
        draw.line((57, 51, 59, 51), fill="#8C877E")
        draw.point((60, 53), fill="#8890A0")
        if col < 4:
            grip = ((53, 47), (51, 48), (52, 49), (54, 46))[col]
            head = ((56, 44), (56, 49), (57, 49), (56, 43))[col]
            draw.line((grip, head), fill=OUTLINE, width=3)
            draw.line((grip, head), fill="#6B4E3A")
            x, y = head
            draw.polygon([(x - 1, y - 2), (x + 2, y - 1), (x + 2, y + 1),
                          (x - 1, y + 1)], "#6E7480", OUTLINE)
            draw.line((x, y, x + 1, y), fill="#B4BAC4")
        return

    # La tranche du crible et ses pores sont lisibles sur la pose de repos.
    if animation == "idle" or animation == "talk":
        x, y = {
            "idle": ((52, 38), (53, 38), (53, 34), (53, 34), (54, 35), (53, 38)),
            "talk": ((52, 38), (53, 38), (53, 38), (52, 38)),
        }[animation][col]
        draw.polygon([(x - 2, y), (x, y - 2), (x + 2, y - 1), (x + 2, y + 1),
                      (x - 1, y + 2), (x - 2, y + 1)], "#8C877E", OUTLINE)
        draw.point((x, y), fill="#58544E")
        draw.point((x - 1, y + 2), fill="#A47A60")

    draw.line((45, 43, 45, 46), fill="#6E7480")
    draw.line((45, 43, 46, 43), fill="#B4BAC4")
    draw.line((47, 48, 49, 48), fill="#86644A")


def retouch_neve(frame, animation, col):
    draw = ImageDraw.Draw(frame)
    top = frame.getbbox()[1]
    hood = {(x, y) for y in range(top, top + 5) for x in range(42, 61)
            if frame.getpixel((x, y))[:3] in
            {(88, 78, 87), (110, 95, 108), (138, 120, 136)}}
    x, y = min(hood)
    draw.line([(x + 2, y), (x - 2, y + 1), (x - 4, y + 3)], fill=OUTLINE, width=3)
    draw.line([(x + 1, y), (x - 2, y + 1), (x - 4, y + 3)], fill="#6E5F6C")
    draw.line([(x + 2, y + 2), (x - 1, y + 3), (x - 4, y + 5)], fill=OUTLINE, width=3)
    draw.line([(x + 1, y + 2), (x - 1, y + 3), (x - 3, y + 5)], fill="#584E57")
    draw.point((x + 2, y), fill="#8A7888")
    draw.rectangle((0, 0, CELL[0] - 1, top - 1), fill=(0, 0, 0, 0))

    # La pierre garde la même emprise pendant que Nève se soulève.
    draw.polygon([(43, 53), (45, 51), (49, 51), (51, 52), (52, 55), (43, 55)],
                 "#4D4C59", OUTLINE)
    draw.line((45, 52, 48, 52), fill="#584E57")
    draw.line((44, 54, 47, 54), fill="#473E48")

    rising = animation == "stand_up"
    ankle_x, ankle_y = ((54, 53), (54, 53), (54, 53), (55, 53),
                        (55, 52), (60, 49))[col] if rising else (54, 53)
    draw.line((ankle_x, ankle_y, ankle_x + 2, ankle_y), fill="#C8BCA4")
    draw.line((ankle_x, ankle_y + 1, ankle_x + 2, ankle_y + 1), fill="#9C9282")
    if rising and col == 5:
        draw.line((55, 52, 55, 54), fill="#5E5048")
        draw.line((55, 54, 57, 54), fill="#3A302C")
        draw.point((56, 55), fill=OUTLINE)
    if not rising:
        hand_x, hand_y = {
            "idle": ((54, 46), (54, 46), (56, 45), (59, 44), (60, 44), (55, 46)),
            "talk": ((54, 46), (55, 45), (57, 44), (61, 43)),
            "scoff": ((54, 46), (54, 46), (54, 46), (54, 46)),
        }[animation][col]
        candidates = [(x, y) for y in range(hand_y - 2, hand_y + 4)
                      for x in range(hand_x - 5, hand_x + 1) if frame.getpixel((x, y))[3]]
        grip = min(candidates, key=lambda p: abs(p[0] - hand_x) + abs(p[1] - hand_y))
        draw.line((grip, (hand_x + 1, hand_y - 1)), fill=OUTLINE, width=2)
        draw.line((grip, (hand_x + 1, hand_y - 1)), fill="#A48E72")
        draw.point(grip, fill="#D0A486")


def lot2_sprite(name, atlas, row, animation, col, height):
    piece = atlas_cell(atlas, 4, row, col)
    if name == "lisandre":
        frame = fitted_pose(piece, name, 25 if animation == "inspect" else height)
        retouch_lisandre(frame, animation, col)
    else:
        rise_heights = (22, 22, 23, 25, 27, 28)
        frame = fitted_pose(piece, name, rise_heights[col] if animation == "stand_up" else height,
                            seat=True)
        retouch_neve(frame, animation, col)
    return frame


def isolated(name, size, colors, margins, character=None):
    original = source(name)
    cropped = original.crop(mask_for(original).getbbox())
    mx, my = margins
    cropped.thumbnail((size[0] - 2 * mx, size[1] - 2 * my), NEAREST)
    if character in LOT2:
        cropped = prepare_lot2_colors(cropped, character)
    pixels = quantize(cropped, colors)
    result = Image.new("RGBA", size)
    result.paste(pixels, ((size[0] - pixels.width) // 2, size[1] - my - pixels.height))
    return result


def build():
    images = {}
    for name, (rows, height, _) in SPECS.items():
        atlas = source(name)
        sheet = Image.new("RGBA", (6 * CELL[0], len(rows) * CELL[1]))
        for row, (animation, count) in enumerate(rows):
            for col in range(count):
                if name in LOT2:
                    frame = lot2_sprite(name, atlas, row, animation, col, height)
                    if row < 2 and (row or col):
                        support_y = 52 if name == "lisandre" else 51
                        frame.paste(sheet.crop((0, support_y, CELL[0], PIVOT[1])),
                                    (0, support_y))
                else:
                    piece = atlas_cell(atlas, len(rows), row, col)
                    frame = sprite(name, piece, animation, col, height)
                sheet.paste(frame, (col * CELL[0], row * CELL[1]))
        images[NPCS / name / f"{name}_sheet.png"] = sheet
        images[NPCS / name / f"{name}_portrait.png"] = isolated(
            f"{name}_portrait", (48, 48), palette_for(name), (1, 1), name)
    images[NPCS / "cabre/cabre_luge.png"] = isolated("cabre_luge", (64, 24), SLED, (1, 0))
    images[CONTROL] = control(images, LOT1, "refuge")
    images[CONTROL_LOT2] = control(images, (*LOT1, *LOT2), "carrefour")
    return images


def control(images, npcs, location):
    heroes = []
    for name in ("sabreur", "mage"):
        with Image.open(ROOT / f"art/heroes/{name}/{name}_sheet.png") as sheet:
            heroes.append(sheet.convert("RGBA").crop((0, 0, *CELL)))
    with Image.open(ROOT / f"art/environment/{location}/mid.png") as backdrop:
        if location == "refuge":
            rock = backdrop.convert("RGBA").crop((80, 224, 560, 360))
        else:
            rock = backdrop.convert("RGBA").crop((0, 224, 640, 360))
    panels = []
    for use_rock in (False, True):
        background = f"{location.capitalize()} / mid.png" if use_rock else "Aplat #222123"
        panel = Image.new("RGBA", rock.size, "#222123")
        if use_rock:
            panel.alpha_composite(rock)
        draw = ImageDraw.Draw(panel)
        draw.rectangle((0, 0, panel.width, 18), fill="#222123")
        draw.text((8, 4), background, fill="#D8D2C4")
        for index, name in enumerate((*npcs, "sabreur", "mage")):
            x = index * (rock.width // (len(npcs) + 2))
            if name in SPECS:
                idle = images[NPCS / name / f"{name}_sheet.png"].crop((0, 0, *CELL))
                portrait = images[NPCS / name / f"{name}_portrait.png"]
                panel.alpha_composite(portrait, (x + 24, 70))
            else:
                idle = heroes[index - len(npcs)]
            panel.alpha_composite(idle, (x, 14 + PIVOT[1] - idle.getbbox()[3]))
            draw.text((x + 48, 125), name, anchor="ms", fill="#D8D2C4",
                      stroke_width=1, stroke_fill="#222123")
        if location == "refuge":
            panel.alpha_composite(images[NPCS / "cabre/cabre_luge.png"], (400, 87))
            draw.text((432, 103), "Luge de Cabre", anchor="ms", fill="#D8D2C4",
                      stroke_width=1, stroke_fill="#222123")
        panels.append(panel)
    if location == "carrefour":
        result = Image.new("RGBA", (3 * rock.width, 6 * rock.height), "#222123")
        for index, panel in enumerate(panels):
            result.paste(panel.resize((3 * rock.width, 3 * rock.height), NEAREST),
                         (0, 3 * index * rock.height))
        return result
    result = Image.new("RGBA", (3 * rock.width, 7 * rock.height), "#222123")
    for index, panel in enumerate(panels):
        result.paste(panel, (rock.width // 2 + index * rock.width, 0))
        result.paste(panel.resize((3 * rock.width, 3 * rock.height), NEAREST),
                     (0, (1 + 3 * index) * rock.height))
    return result


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify(path, image, expected):
    label = path.relative_to(ROOT)
    require(image.mode == "RGBA" and image.size == expected.size, f"{label}: mode/dimensions")
    require(not image.info, f"{label}: métadonnées PNG inattendues")
    require(set(image.getchannel("A").tobytes()) <= {0, 255}, f"{label}: alpha non binaire")
    if path not in (CONTROL, CONTROL_LOT2):
        colors = SLED if path.stem.endswith("_luge") else palette_for(path.parent.name)
        allowed = {ImageColor.getrgb(color) for color in colors if color not in RESERVED}
        used = {pixel[:3] for _, pixel in image.getcolors(image.width * image.height) if pixel[3]}
        require(used <= allowed, f"{label}: couleur hors palette ou réservée")
        require(ImageColor.getrgb(OUTLINE) in used, f"{label}: contour absent")
    if path.stem.endswith("_sheet"):
        name = path.parent.name
        rows, height, _ = SPECS[name]
        for row, (animation, count) in enumerate(rows):
            for col in range(6):
                x, y = col * CELL[0], row * CELL[1]
                alpha = image.crop((x, y, x + CELL[0], y + CELL[1])).getchannel("A")
                where = f"{label} {animation}/{col + 1}"
                box = alpha.getbbox()
                if col >= count:
                    require(box is None, f"{where}: case inutilisée non vide")
                    continue
                require(box is not None and box[3] == PIVOT[1], f"{where}: ligne de sol")
                require(0 < box[0] < box[2] < CELL[0], f"{where}: sprite coupé")
                sole = alpha.crop((PIVOT[0] - 5, PIVOT[1] - 1, PIVOT[0] + 6, PIVOT[1]))
                require(sole.getbbox() is not None, f"{where}: appui hors du pivot")
                if name in LOT2:
                    require(20 <= box[0] and box[2] <= 77 and box[1] >= 8,
                            f"{where}: débord de la zone de dessin")
                    if row < 2:
                        support = (0, 52 if name == "lisandre" else 51, CELL[0], PIVOT[1])
                        reference = image.getchannel("A").crop(support)
                        require(alpha.crop(support).tobytes() == reference.tobytes(),
                                f"{where}: appui instable")
                if name == "neve" and animation == "stand_up" and col == count - 1:
                    require(box[3] - box[1] == 28, f"{where}: hauteur debout")
                if row == col == 0:
                    body_right = {"vernelle": 57, "cabre": 70, "tracelin": 57}.get(name, CELL[0])
                    body = alpha.crop((0, 0, body_right, CELL[1])).getbbox()
                    require(body[3] - body[1] == height, f"{where}: hauteur du corps")
    require(image.tobytes() == expected.tobytes(), f"{label}: diffère de la régénération")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Vérifie les PNG sans les réécrire.")
    args = parser.parse_args()
    for path, expected in build().items():
        if not args.check:
            path.parent.mkdir(parents=True, exist_ok=True)
            expected.save(path)
        with Image.open(path) as actual:
            verify(path, actual, expected)
        print(f"OK {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
