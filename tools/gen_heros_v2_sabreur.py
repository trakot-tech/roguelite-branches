#!/usr/bin/env python3
"""Recompose le Sabreur à partir des poses V1 et des accents textiles ImageGen."""

import argparse
import re

from PIL import Image, ImageDraw

from gen_sprites import Frame, ROOT, arc, build_sabreur, knee_of, vec

HEROES = ROOT / "art/heroes"
CONTROL = ROOT / "docs/controles/heros_v2_planche.png"
SIZE = (96, 64)
PX, PY = 48, 56
NEAREST = Image.Resampling.NEAREST
OUT = "#17131f"
SKIN = ("#815345", "#bb8061", "#e3b58b")
HAIR = ("#282639", "#443846", "#68505a")
CLOTH = ("#51404a", "#86614f", "#ba9170")
BOOT = ("#322b38", "#51424a", "#806353")
TEAL = ("#167767", "#24b595", "#9ae8cb")
STEEL = ("#5d718b", "#aebed2", "#edf5fb")
BRASS = ("#6d5449", "#ab8c69", "#e4c7a0")
AURA = ("#547ca2", "#96cee2", "#d9f5f6")
PALETTE = {OUT, *SKIN, *HAIR, *CLOTH, *BOOT, *TEAL, *STEEL, *BRASS, *AURA}
SOURCE = HEROES / "_sources/heros_concepts.png"


class Canvas:
    def __init__(self, origin=(PX, PY)):
        self.image = Image.new("RGBA", SIZE)
        self.draw = ImageDraw.Draw(self.image)
        self.x, self.y = origin

    def points(self, points):
        return [(self.x + round(x), self.y + round(y)) for x, y in points]

    def poly(self, points, color):
        self.draw.polygon(self.points(points), fill=color)

    def line(self, points, color, width=1):
        self.draw.line(self.points(points), fill=color, width=width)

    def dot(self, x, y, color):
        self.draw.point(self.points([(x, y)])[0], fill=color)

    def patch(self, patch, x, y):
        self.image.alpha_composite(patch, self.points([(x, y)])[0])


def outlined(image):
    alpha = image.getchannel("A")
    # Dilatation en croix, comme le contour des planches V1.
    rim = Image.new("L", SIZE)
    for x, y in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        rim.paste(255, (x, y, x + SIZE[0], y + SIZE[1]), alpha)
    result = Image.new("RGBA", SIZE)
    result.paste(OUT, (0, 0, *SIZE), rim)
    result.alpha_composite(image)
    return result


def boot(c, foot, knee, hip, far=False):
    x, y = foot
    colors = BOOT if far else CLOTH
    c.line([hip, knee, (x, y - 2)], colors[0], 4)
    c.line([hip, knee, (x, y - 4)], colors[1], 2)
    if not far:
        c.dot(round(knee[0]) + 1, knee[1], colors[2])
    c.poly([(x - 1, y - 4), (x + 1, y - 4), (x + 1, y - 2),
            (x + 3, y - 1), (x + 3, y), (x - 2, y)], BOOT[1 if far else 2])
    c.line([(x - 2, y), (x + 3, y)], BOOT[0])
    if not far:
        c.dot(x + 1, y - 3, BRASS[1])


def saber_head(c, x, y, scarf, hurt):
    c.poly([(x-4,y+3),(x-4,y+1),(x-2,y-1),(x+2,y-1),(x+4,y+1),
            (x+3,y+4),(x+4,y+5),(x+3,y+7),(x+1,y+8),(x-2,y+7)], HAIR[0])
    c.line([(x-3,y+2),(x-2,y),(x+1,y)], HAIR[1])
    c.dot(x-1,y,HAIR[2])
    c.poly([(x-1,y+3),(x+2,y+2),(x+3,y+3),(x+4,y+5),
            (x+3,y+5),(x+3,y+6),(x+1,y+7),(x-1,y+6)], SKIN[1])
    c.line([(x+1,y+3),(x+2,y+3),(x+3,y+5)], SKIN[2])
    c.dot(x-1,y+5,SKIN[0])
    c.dot(x+2,y+4,HAIR[0])
    c.dot(x+2,y+6, HAIR[0] if hurt else SKIN[0])
    wave = (2, 1, 3, 0, 4)[scarf]
    c.line([(x-3,y+3),(x-6,y+3),(x-9,y+wave)], TEAL[0], 2)
    c.line([(x-4,y+2),(x-6,y+2),(x-8,y+wave)], TEAL[1])
    c.line([(x-3,y+2),(x+3,y+1)], TEAL[1])
    c.line([(x-2,y+2),(x,y+2)], TEAL[2])


def sleeve(c, shoulder, hand, textile, far=False):
    x, y = hand
    sx, sy = shoulder
    elbow = ((x + sx) / 2 - 1, (y + sy) / 2 + (2 if y >= sy else 0))
    c.line([shoulder, elbow, hand], textile[0], 5 if not far else 4)
    c.line([(sx, sy-1), (elbow[0], elbow[1]-1), (x,y-1)], textile[1], 2)
    if not far:
        c.line([(sx,sy-1),(elbow[0],elbow[1]-1)], textile[2])
        c.dot(x-1,y,BRASS[1])


def glove(c, hand):
    x, y = hand
    c.line([(x,y),(x+1,y)], SKIN[2])
    c.line([(x,y+1),(x+1,y+1)], SKIN[1])


def sword(c, hand, blade):
    x, y = hand[0]+0.5, hand[1]+0.5
    dx, dy = vec(blade[0], 1)
    length = blade[1]

    def point(d, s=0):
        return x + dx*d - dy*s, y + dy*d + dx*s

    c.line([point(-4), point(1)], BOOT[1], 2)
    c.poly([point(2,-1), point(length-3,-1), point(length), point(length-4,1), point(2,1)], STEEL[0])
    c.line([point(2),point(length)], STEEL[2])
    c.line([point(3,1),point(length-4,1)], STEEL[1])
    c.line([point(1,-2),point(1,2)], BRASS[1])
    c.dot(*point(1,-1),BRASS[2])


def sabreur(c, p, patch, name, index):
    y = p.get("hip", -12) + p.get("bob", 0)
    x = p.get("lean", 0)
    back = p.get("bf",(-3,-1))
    front = p.get("ff",(3,-1))
    if name == "run":
        # Contact, impulsion, passage, avec les deux jambes tour à tour au premier plan.
        back, front = [
            ((-7,-1),(6,-1)), ((-4,-4),(1,-1)), ((1,-7),(-4,-1)),
            ((6,-1),(-7,-1)), ((1,-1),(-4,-4)), ((-4,-1),(1,-7)),
        ][index]
    if "bhand" in p or name == "run":
        rear = p.get("bhand", [(-6,-16),(-5,-17),(-2,-20),(0,-20),(-3,-18),(-6,-16)][index % 6])
        sleeve(c,(x-2,y-9),rear,CLOTH,far=True)
        glove(c,rear)
    for foot, hip, key in ((back,(-1,y+1),"bk"),(front,(1,y+1),"fk")):
        knee = p.get(key, knee_of(hip, foot))
        boot(c, foot, knee, hip, key == "bk")
    c.poly([(x-3,y-11),(x+3,y-11),(x+4,y-8),(3,y),(4,y+4),
            (0,y+3),(-2,y+4),(-5+p.get("skirt",0),y+3),(-4,y-2),(x-5,y-8)], CLOTH[0])
    c.poly([(x-2,y-10),(x+3,y-10),(2,y-2),(-2,y),(-3,y-5)], CLOTH[1])
    c.line([(x+2,y-10),(x,y-7),(-2,y-4)], CLOTH[2])
    c.line([(x-4,y-8),(x-3,y-5),(-4,y-2)], BOOT[0])
    c.poly([(-3,y), (1,y), (3,y+3), (1,y+3), (0,y+1), (-2,y+3), (-4,y+3)], CLOTH[1])
    c.line([(-4,y-1),(2,y-1),(3,y)], BOOT[0])
    c.dot(1,y-1,BRASS[2])
    c.dot(-3,y+1,BRASS[1])
    # Sac de voyage et sangle, repris de la silhouette du concept.
    c.poly([(x-5,y-9),(x-7,y-8),(x-7,y-4),(x-6,y-2),(x-4,y-3),(x-4,y-8)], BOOT[0])
    c.line([(x-6,y-8),(x-6,y-5),(x-5,y-4)], BOOT[2])
    c.patch(patch, x-3, y-9)
    c.line([(x+2,y-9),(x,y-6),(-2,y-2)], BOOT[0])
    c.line([(x+2,y-9),(x,y-6)], BRASS[1])
    c.dot(-2,y-3,BRASS[2])
    saber_head(c,x+p.get("head_dx",0),y-18,p.get("scarf",0),p.get("ouch",False))
    hand = p.get("hand",(5,y-3))
    sleeve(c,(x+2,y-8),hand,CLOTH)
    if p.get("blade"):
        sword(c,hand,p["blade"])
    glove(c,hand)


def read(path):
    with Image.open(path) as image:
        return image.copy()


def textile(source):
    # Revers de veste dans une grille de repérage de 420 px de large.
    box, size, colors = (82, 49, 114, 76), (6, 5), CLOTH + BOOT + BRASS
    scale = source.width / 420
    patch = source.crop(tuple(round(i * scale) for i in box)).resize(size, NEAREST)
    swatches = Image.new("P", (1, 1))
    rgb = [tuple(bytes.fromhex(color[1:])) for color in colors]
    swatches.putpalette([value for color in rgb + [rgb[-1]] * (256-len(rgb)) for value in color])
    indexed = patch.convert("RGB").quantize(palette=swatches, dither=Image.Dither.NONE)
    result = indexed.convert("RGBA")
    result.putalpha(patch.getchannel("A").point(lambda a: 255 if a >= 128 else 0))
    return result


def anchored(image):
    box = image.getbbox()
    result = Image.new("RGBA", SIZE)
    result.paste(image, (0, PY - box[3] - 1))
    return outlined(result)


def downed(patch, pose):
    # La tête tombe vers la gauche. Le deuxième dessin relève l’épaule d’un pixel.
    body = Canvas()
    sabreur(body, {"hand": (4, -16), "scarf": 4}, patch, "downed", 0)
    flat = body.image.crop(body.image.getbbox()).transpose(Image.Transpose.ROTATE_90)
    flat = flat.resize((flat.width, 10 + pose["breath"]), NEAREST)
    c = Canvas()
    c.poly([(-12, -4), (4, -5), (10, -3), (14, -1), (-10, -1)], CLOTH[0])
    c.patch(flat, -17, -flat.height)
    c.line([(-1, -2), (3, -2)], BOOT[1], 2)
    c.line([(4, -2), (19, -2)], STEEL[1])
    c.line([(4, -3), (17, -3)], STEEL[2])
    c.line([(4, -3), (4, -1)], BRASS[1])
    return anchored(c.image)


def render_pose(name, pose, index, patch):
    if name == "downed":
        return downed(patch, pose)
    c = Canvas()
    sabreur(c, pose, patch, name, index)
    frame = anchored(c.image)
    if "arc" in pose:
        trail = Frame(*SIZE, PX, PY)
        cx, cy, rx, ry, start, stop, width, _alpha = pose["arc"]
        if name == "air_attack":
            start = max(start, -40)  # Le trait ne déborde pas sous la ligne du pivot.
        base = (150, 206, 226) if index == 0 else (84, 124, 162)
        arc(trail, cx, cy, rx, ry, start, stop, width, 255, base)
        if index == 0:
            arc(trail, cx, cy, rx-2, ry-1, start+22, stop-22, 1, 255, (217, 245, 246))
        frame = Image.alpha_composite(trail.image(), frame)
    return frame


def poses_for(name, frames):
    if name == "air_attack":
        return [frames[0], dict(frames[1], hand=(7,-20), blade=(-45,22)), frames[2]]
    if name == "zone_wave":
        # L'onde touche dès la première image. La lame conserve la portée V1.
        return [frames[1], dict(frames[0], hand=(-6,-13), blade=(187,22))]
    if name == "zone_upcut":
        return [frames[1], dict(frames[0], hand=(5,-21), blade=(35,18))]
    if name == "reviving":
        return [frames[0], dict(frames[1], lean=frames[1]["lean"]+1)]
    if name == "dodge":
        return [frames[0], dict(frames[1], lean=frames[1]["lean"]-1)]
    return frames


def mask_for(sheet):
    alpha = sheet.getchannel("A")
    # Blanc aux pixels couverts, RGBA nul dans le vide, comme en V1.
    mask = Image.new("RGBA", sheet.size)
    mask.paste("white", (0, 0, *sheet.size), alpha)
    return mask


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_catalog(sid, metadata):
    catalog = (ROOT / "scripts/visual/sprite_catalog.gd").read_text()
    entry = catalog.split(f'&"{sid}": {{', 1)[1].split("\n\t},", 1)[0]
    dims = re.search(r'"frame": Vector2i\((\d+), (\d+)\), "pivot": Vector2i\((\d+), (\d+)\)', entry)
    require(dims and tuple(map(int,dims.groups())) == (*SIZE,PX,PY), f"{sid} : cadre/pivot du catalogue")
    rows = re.findall(r'&"(\w+)": \{"row": (\d+), "frames": (\d+),', entry)
    require(rows == [(name,str(i),str(n)) for i,(name,n) in enumerate(metadata)],
            f"{sid} : rangées du catalogue")


def render(builder, source):
    sid, _, _, anims = builder()
    metadata = [(name, len(frames)) for name,frames,*_ in anims]
    verify_catalog(sid, metadata)
    patch = textile(source)
    sheet = Image.new("RGBA",(SIZE[0]*6,SIZE[1]*len(anims)))
    for row,(name,frames,*_) in enumerate(anims):
        for col,pose in enumerate(poses_for(name,frames)):
            frame = render_pose(name, pose, col, patch)
            sheet.paste(frame, (col*SIZE[0],row*SIZE[1]))
    return sid, metadata, sheet


def verify_sheet(sid, meta, sheet, old, mask, old_mask):
    require(sheet.mode == mask.mode == "RGBA", f"{sid} : mode PNG")
    require(sheet.size == old.size == old_mask.size == mask.size, f"{sid} : dimensions V1")
    require(set(sheet.getchannel("A").tobytes()) <= {0,255}, f"{sid} : alpha")
    require(mask.tobytes() == mask_for(sheet).tobytes(), f"{sid} : silhouette blanche")
    colors = {tuple(bytes.fromhex(c[1:])) + (255,) for c in PALETTE} | {(0,0,0,0)}
    used = sheet.getcolors(len(colors))
    require(used is not None and {color for _, color in used} <= colors, f"{sid} : palette")
    for row,(name,count) in enumerate(meta):
        for col in range(6):
            x, y = col*SIZE[0], row*SIZE[1]
            cell = (x, y, x + SIZE[0], y + SIZE[1])
            tile = sheet.crop(cell).getchannel("A")
            bounds = tile.getbbox()
            label = f"{sid}/{name}[{col}]"
            require(bool(bounds) == (col < count), f"{label} : occupation")
            if bounds:
                support = tile.crop((0,PY-1,SIZE[0],PY)).getbbox()
                require(bounds[3] == PY and support and support[0] <= PX+8 and support[2] >= PX-8,
                        f"{label} : décalage du pivot")
                require(bounds[0] > 0 and bounds[1] > 0 and bounds[2] < SIZE[0],
                        f"{label} : cadre coupé")
                if name == "idle":
                    require(30 <= PY - bounds[1] <= 35, f"{label} : hauteur au repos")
                if name.startswith("attack_") or name == "air_attack":
                    old_bounds = old.crop(cell).getbbox()
                    require(abs(bounds[2] - old_bounds[2]) <= 1, f"{label} : portée avant")
                if name in ("zone_wave", "zone_upcut"):
                    # Les deux poses de zone ont été inversées pour montrer l’impact d’emblée.
                    old_x = (1 - col) * SIZE[0]
                    old_bounds = old.crop((old_x, y, old_x + SIZE[0], y + SIZE[1])).getbbox()
                    axis = (2, 0)[col] if name == "zone_wave" else (1, 2)[col]
                    require(abs(bounds[axis] - old_bounds[axis]) <= 1, f"{label} : portée de zone")


def review(entries):
    # Deux colonnes de décors. Chaque animation occupe deux rangées V1/V2.
    flat = "#222123"
    painted = read(ROOT / "art/environment/carrefour/mid.png").convert("RGBA")
    width = SIZE[0]*6
    tile_w, tile_h = width, SIZE[1]
    panel_w = tile_w*3
    heading = 29
    stride = 2*tile_h*3 + heading
    height = heading*3 + sum(len(meta)*stride for _,meta,_,_ in entries)
    result = Image.new("RGB",(2*(panel_w+12),height),flat)
    backdrop = painted.crop((0, (painted.height-tile_h)//2, tile_w,
                            (painted.height-tile_h)//2+tile_h))
    canvas = ImageDraw.Draw(result)
    canvas.text((12,6),"Aplat #222123", fill="white", font_size=17)
    canvas.text((panel_w+24,6),"Carrefour — decor peint",fill="white",font_size=17)
    y = heading
    for sid,meta,old,new in entries:
        canvas.text((12,y+4),sid.capitalize(),fill="white",font_size=17)
        y += heading
        for row,(name,_) in enumerate(meta):
            for col,background in enumerate((None,backdrop)):
                x = 12 + col*(panel_w+12)
                canvas.text((x,y+4),f"{name}  /  V1 en haut, V2 en bas",
                            fill="white",font_size=15)
                for version,sheet in enumerate((old,new)):
                    panel = Image.new("RGBA",(tile_w,tile_h),flat)
                    if background:
                        panel.alpha_composite(background)
                    top = row*SIZE[1]
                    layer = sheet.crop((0, top, width, top+tile_h))
                    panel.alpha_composite(layer)
                    result.paste(panel.resize((panel_w,tile_h*3),NEAREST),
                                 (x,y+heading+version*tile_h*3))
            y += stride
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Contrôle sans réécriture")
    args = parser.parse_args()
    sid, meta, sheet = render(build_sabreur, read(SOURCE).convert("RGBA"))
    name = f"{sid}_sheet"
    old = read(HEROES / "_v1" / f"{name}.png")
    old_mask = read(HEROES / "_v1" / f"{name}_mask.png")
    mask = mask_for(sheet)
    verify_sheet(sid, meta, sheet, old, mask, old_mask)
    exports = {
        HEROES / sid / f"{name}.png": sheet,
        HEROES / sid / f"{name}_mask.png": mask,
        CONTROL: review([(sid, meta, old, sheet)]),
    }
    for path,expected in exports.items():
        if args.check:
            actual = read(path)
            require(actual.size == expected.size and actual.mode == expected.mode
                    and actual.tobytes() == expected.tobytes(), f"{path.relative_to(ROOT)} : export divergent")
        else:
            expected.save(path)
    print(f"{sid} : {sheet.width}×{sheet.height}, {len(meta)} rangées, {sum(n for _, n in meta)} images")
    print("Masques et planche de contrôle vérifiés." if args.check else "Exports régénérés.")


if __name__ == "__main__":
    main()
