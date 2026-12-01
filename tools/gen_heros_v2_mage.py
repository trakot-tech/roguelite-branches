#!/usr/bin/env python3
"""Recompose le Mage à partir des poses V1 et des accents textiles ImageGen."""

import argparse
import re

from PIL import Image, ImageDraw

from gen_sprites import ROOT, build_mage, knee_of

HEROES = ROOT / "art/heroes"
CONTROL = ROOT / "docs/controles/heros_v2_planche.png"
SIZE = (96, 64)
PX, PY = 48, 56
NEAREST = Image.Resampling.NEAREST
OUT = "#17131f"
SKIN = ("#815345", "#bb8061", "#e3b58b")
CLOTH = ("#51404a", "#86614f", "#ba9170")
BOOT = ("#322b38", "#51424a", "#806353")
BLUE = ("#253677", "#394fc5", "#7d9af5")
STEEL = ("#5d718b", "#aebed2", "#edf5fb")
BRASS = ("#6d5449", "#ab8c69", "#e4c7a0")
AURA = ("#547ca2", "#96cee2", "#d9f5f6")
PROJECTILE_ORIGIN = (10, -17)
PALETTE = {OUT, *SKIN, *CLOTH, *BOOT, *BLUE, *STEEL, *BRASS, *AURA}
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
    colors = (BOOT, CLOTH)[not far]
    c.line([hip, knee, (x, y - 2)], colors[0], 4)
    c.line([hip, knee, (x, y - 4)], colors[1], 2)
    if not far:
        c.dot(round(knee[0]) + 1, knee[1], colors[2])
    c.poly([(x - 1, y - 4), (x + 1, y - 4), (x + 1, y - 2),
            (x + 3, y - 1), (x + 3, y), (x - 2, y)], BOOT[1 if far else 2])
    c.line([(x - 2, y), (x + 3, y)], BOOT[0])
    if not far:
        c.dot(x + 1, y - 3, BRASS[1])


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


def mage_head(c, x, y, tip, hurt):
    tx, ty = tip
    c.poly([(x+tx,y+ty),(x-3,y-1),(x+1,y-1),(x+4,y+1),
            (x+4,y+7),(x+2,y+9),(x-4,y+9),(x-5,y+6),(x-5,y+2)], BLUE[0])
    c.poly([(x+tx,y+ty),(x-3,y),(x+1,y-1),(x+4,y+1),
            (x+1,y+2),(x-2,y+4),(x-4,y+6),(x-4,y+2)], BLUE[1])
    c.line([(x-3,y),(x+1,y),(x+3,y+1)], BLUE[2])
    c.poly([(x+1,y+3),(x+3,y+2),(x+3,y+4),(x+4,y+5),
            (x+3,y+6),(x+1,y+7),(x,y+5)], SKIN[1])
    c.line([(x,y+3),(x-1,y+6),(x+1,y+8)], BLUE[2])
    c.dot(x+2,y+4,OUT)
    c.dot(x+3,y+5, SKIN[0] if hurt else SKIN[2])
    c.line([(x+1,y+7),(x+2,y+9)], STEEL[1])


def mage(c, p, patch, name, index):
    y = -13 + p.get("bob",0) + p.get("drop",0)
    x = p.get("lean",0)
    sway = p.get("sway", 0)
    hem = p.get("hem",6)
    end = p.get("hem_y",-1)
    feet = p.get("feet",[(-3,-1),(3,-1)])
    if name == "run":
        feet = [[(-8,-2),(6,-1)],[(-7,-5),(2,-1)],[(1,-7),(-4,-1)],
                [(6,-1),(-8,-2)],[(2,-1),(-7,-5)],[(-4,-1),(1,-7)]][index]
        sway = (-2,-3,-2,-1,-3,-2)[index]
        end = (-3,-4,-5,-3,-4,-5)[index]
        hem = (6,5,5,6,5,5)[index]
    for i, foot in enumerate(feet):
        hip = (i*2-1,y)
        boot(c,foot,knee_of(hip,foot),hip,not i)
    if p.get("raise"):
        other = (x-5, y-15+index)
        sleeve(c,(x-2,y-7),other,BLUE,far=True)
        glove(c,other)
    left = sway-hem
    right = sway+hem-1
    c.poly([(x-3,y-9),(x+3,y-9),(x+4,y-6),(3,y),(right,end-2),
            (right-1,end),(left+1,end),(left,end-2),(-4,y),(x-5,y-6)], BLUE[0])
    c.poly([(x-2,y-8),(x+3,y-8),(2,y),(right,end-2),(right-2,end),
            (sway,end-1),(sway-2,end),(-4,y+1)],BLUE[1])
    c.line([(2,y+1),(right-2,end-3),(right-2,end-1)],BLUE[2])
    c.line([(-2,y+1),(sway-2,end-2),(sway-3,end-1)],BLUE[0])
    c.line([(left+1,end-1),(left+4,end-1)],BRASS[1])
    c.line([(sway+1,end-1),(right-2,end-1)],BRASS[1])
    c.line([(-4,y),(0,y+1),(3,y)],BRASS[0])
    c.dot(0,y+1,BRASS[2])
    c.line([(0,y+2),(-1,y+4)],BRASS[1])
    c.patch(patch,x-4,y-8)
    c.line([(x-4,y-6),(x-2,y-5),(x+1,y-5),(x+3,y-7)], BLUE[0])
    c.line([(x-4,y-7),(x-2,y-6),(x+1,y-6)], BLUE[2])
    c.dot(x-3,y-6,BRASS[2])
    mage_head(c,x+p.get("head_dx",0),y-17,p.get("tip",(-7,-1)),p.get("ouch",False))
    hand = p.get("hand",(6,-17))
    hx, hy = hand
    sleeve(c,(x+2,y-6),hand,BLUE)
    # L'ancrage remonte les poses de tir d'un pixel avant d'ajouter le contour.
    if name == "cast":
        tip = (PROJECTILE_ORIGIN[0], PROJECTILE_ORIGIN[1] + 1)
    elif p.get("glow"):
        tip = p["glow"][:2]
    else:
        tip = (hx+2,hy-5)
    tx, ty = tip
    c.line([(hx-1,hy+5),hand,tip],BRASS[0],2)
    c.line([hand,tip],BRASS[1])
    c.poly([(tx,ty-2),(tx+2,ty),(tx+1,ty+1),(tx-1,ty+1),(tx-2,ty)], AURA[0])
    c.line([(tx-1,ty),(tx,ty-1),(tx+1,ty)], AURA[1])
    c.dot(tx,ty,AURA[2])
    if name == "cast" and not index:
        c.dot(tx+3,ty,AURA[1])
        c.dot(tx,ty-2,AURA[2])
    glove(c,hand)


def read(path):
    with Image.open(path) as image:
        return image.copy()


def textile(source):
    # Coordonnées dans une grille de repérage de 420 px de large de la source.
    box, size, colors = (310, 62, 336, 84), (5, 4), BLUE + BRASS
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
    c = Canvas()
    breath = pose["breath"]
    c.poly([(4,-4),(11,-4),(14,-2),(14,-1),(7,-1)], BOOT[1])
    c.line([(10,-2),(13,-2)], BOOT[2])
    c.poly([(-10,-5-breath),(-3,-8-breath),(3,-7),(10,-5),(11,-2),
            (7,-1),(-7,-1),(-11,-3)], BLUE[0])
    c.poly([(-8,-5-breath),(-3,-7-breath),(4,-6),(9,-4),(6,-3),(-7,-3)], BLUE[1])
    c.line([(1,-6),(5,-4),(9,-4)], BLUE[2])
    c.line([(8,-4),(9,-2),(7,-2)], BRASS[1])
    c.patch(patch, -7, -7-breath)
    c.poly([(-20,-2),(-17,-5),(-15,-8),(-11,-9),(-8,-7),(-8,-3),(-12,-1),(-17,-1)], BLUE[0])
    c.line([(-19,-2),(-15,-6),(-12,-8),(-10,-7)], BLUE[1], 2)
    c.line([(-14,-7),(-11,-8),(-10,-6)], BLUE[2])
    c.line([(-12,-5),(-9,-5),(-9,-4)], SKIN[1])
    c.dot(-11,-5, OUT)
    c.line([(-4,-4-breath),(0,-3),(2,-2)], BLUE[1], 2)
    c.dot(2,-2, SKIN[2])
    c.line([(1,-1),(7,-1)], BRASS[1])
    c.dot(7,-2, AURA[1])
    return anchored(c.image)


def render_pose(name, pose, index, patch):
    if name == "downed":
        return downed(patch, pose)
    c = Canvas()
    mage(c, pose, patch, name, index)
    frame = anchored(c.image)
    if name == "dodge":
        trail = Canvas()
        length = (7,4)[index]
        trail.line([(-8-length,-15),(-8,-15)], BLUE[0])
        trail.line([(-6-length,-11),(-6,-11)], BLUE[1])
        trail.line([(-10-length,-8),(-10,-8)], BLUE[0])
        frame = Image.alpha_composite(trail.image, frame)
    return frame


def poses_for(name, frames):
    if name == "cast":
        return [frames[0], dict(frames[1], lean=0, hand=(7,-17))]
    if name == "reviving":
        return [dict(frames[0], drop=6, lean=4, hem=9),
                dict(frames[1], drop=2, lean=2, hand=(7,-12), glow=(10,-13,2))]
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


def render(source):
    sid, _, _, anims = build_mage()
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
    require(old.getchannel("A").tobytes() == old_mask.getchannel("A").tobytes(),
            f"{sid} : alpha du masque V1")
    require(set(sheet.getchannel("A").tobytes()) <= {0,255}, f"{sid} : alpha")
    require(mask.tobytes() == mask_for(sheet).tobytes(), f"{sid} : silhouette blanche")
    colors = {tuple(bytes.fromhex(c[1:])) + (255,) for c in PALETTE} | {(0,0,0,0)}
    used = sheet.getcolors(len(colors))
    require(used is not None and {color for _, color in used} <= colors, f"{sid} : palette")
    for row,(name,count) in enumerate(meta):
        for col in range(6):
            x, y = col*SIZE[0], row*SIZE[1]
            cell = (x, y, x+SIZE[0], y+SIZE[1])
            frame = sheet.crop(cell)
            tile = frame.getchannel("A")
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
                if name in ("cast", "zone_cast"):
                    reference = old.crop(cell).getbbox()
                    require(abs(bounds[2] - reference[2]) <= 1, f"{label} : portée avant")
                if name == "cast":
                    origin = (PX + PROJECTILE_ORIGIN[0], PY + PROJECTILE_ORIGIN[1])
                    crystal = tuple(bytes.fromhex(AURA[2][1:])) + (255,)
                    require(frame.getpixel(origin) == crystal,
                            f"{label} : focalisateur à l’origine du projectile")


def review(sid, meta, old, new):
    # Deux colonnes de décors. Chaque animation occupe deux rangées V1/V2.
    flat = "#222123"
    environment = ROOT / "art/environment/carrefour"
    painted = read(environment / "far.png").convert("RGBA")
    painted.alpha_composite(read(environment / "mid.png").convert("RGBA"))
    width = SIZE[0]*6
    tile_w, tile_h = width, SIZE[1]
    panel_w = tile_w*3
    heading = 29
    stride = 2*tile_h*3 + heading
    height = heading*2 + len(meta)*stride
    result = Image.new("RGB",(2*(panel_w+12),height),flat)
    backdrop = painted.crop((0, (painted.height-tile_h)//2, tile_w,
                            (painted.height-tile_h)//2+tile_h))
    canvas = ImageDraw.Draw(result)
    canvas.text((12,6),"Aplat #222123", fill="white", font_size=17)
    canvas.text((panel_w+24,6),"Carrefour — decor peint",fill="white",font_size=17)
    y = heading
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
    sid, meta, sheet = render(read(SOURCE))
    name = f"{sid}_sheet"
    old = read(HEROES / "_v1" / f"{name}.png")
    old_mask = read(HEROES / "_v1" / f"{name}_mask.png")
    mask = mask_for(sheet)
    verify_sheet(sid, meta, sheet, old, mask, old_mask)
    exports = {
        HEROES / sid / f"{name}.png": sheet,
        HEROES / sid / f"{name}_mask.png": mask,
        CONTROL: review(sid, meta, old, sheet),
    }
    for path,expected in exports.items():
        if args.check:
            actual = read(path)
            require(actual.size == expected.size and actual.mode == expected.mode
                    and actual.tobytes() == expected.tobytes(), f"{path.relative_to(ROOT)} : export divergent")
        else:
            expected.save(path)
    print(f"{sid} : {sheet.width}×{sheet.height}, {len(meta)} rangées, {sum(n for _,n in meta)} images")
    print("Masques et planche de contrôle vérifiés." if args.check else "Exports régénérés.")


if __name__ == "__main__":
    main()
