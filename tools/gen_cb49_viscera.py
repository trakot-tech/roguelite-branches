#!/usr/bin/env python3
"""Original pixel clusters for CB49 (64×40 cells; authored at output resolution)."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "art/environment/organica/cb49_viscera.png"
W, H = 64, 40
sheet = Image.new("RGBA", (W*4,H*4))
INK = ("#1e111e","#321423","#471b2d","#602337","#773048",
       "#994254","#b05c65","#c57a78")
def cell(i, paint, *args):
    im = Image.new("RGBA", (W,H))
    paint(ImageDraw.Draw(im), *args)
    sheet.paste(im, ((i % 4)*W,(i // 4)*H))

def profile(draw, pattern, variant):
    # Lobe profiles placed by hand along the surface. The actual y=0 remains continuous.
    p = [(x*4, h) for x,h in enumerate(pattern)]
    draw.polygon([(0,0),(63,0)]+[(min(63,x),y) for x,y in reversed(p)], fill=INK[1])
    draw.polygon([(0,0),(63,0)]+[(min(63,x),max(2,y-2)) for x,y in reversed(p)], fill=INK[3])
    draw.polygon([(0,0),(63,0)]+[(min(63,x),max(1,y//2)) for x,y in reversed(p)], fill=INK[4])
    for cx,cy,r in [(8,4,4),(27,6,6),(44,4,5),(56,3,3)]:
        cx = (cx + variant*4)%59 + 1
        bore = min(cy,pattern[cx//4]-3)
        if bore > 1:
            draw.ellipse((cx-r,bore,cx+r,bore+3), fill=INK[2])
            draw.line([(cx-r,bore+1),(cx,bore),(cx+r-2,bore)],fill=INK[1])
            draw.line([(cx-r+1,bore+3),(cx+1,bore+4)], fill=INK[5])
    for x,y,l in [(2,1,7),(14,2,4),(21,1,7),(33,3,3),(38,1,9),(53,2,4),(60,1,3)]:
        x = (x + 3*variant)%61
        draw.line([(x,y),(min(63,x+l),y)], fill=INK[5])
    for i,(x,y) in enumerate([(7,4),(14,6),(18,4),(22,7),(31,5),(36,9),(41,4),(46,7),(49,5),(54,6),(58,4)]):
        depth=pattern[x//4]
        if y+2 < depth:
            if i%3==0:
                draw.line([(x-2,y),(x,y+1),(x+1,y+1)], fill=INK[6])
            else:
                draw.line([(x,y),(x+1,y+1),(x+1,y+2)], fill=INK[2])

def flesh(draw):
    draw.rectangle((0,0,63,39),fill=INK[1])
    for y in range(0,40,8):
        for x in range(-10,65,16):
            p=x+(y*3)%9
            draw.line([(p,y+2),(p+6,y),(p+12,y+1),(p+16,y+3)],fill=INK[2],width=2)
            draw.line([(p+2,y+2),(p+5,y+1),(p+7,y+1)],fill=INK[3])
            draw.point((p+12,y+3),fill=INK[4])

def veil(draw, variant, shift=0):
    # Petals and torn stretched membranes; silhouette deliberately asymmetric.
    points = [(1,3),(8,1),(17,4),(29,0),(42,3),(55,1),(63,5),(56,11),
              (49,14+shift),(43,23+shift),(37,24+shift),(33,18+shift),(27,28+shift),
              (22,20+shift),(16,19),(10,12),(4,9)]
    pal = ("#201022","#2c1429","#391a2f","#49203a","#532742") if variant == 0 else (
           "#2b1224","#3d192f","#542137","#672b45","#80354d")
    draw.polygon(points, fill=pal[0])
    draw.polygon([(4,4),(18,5),(28,2),(43,5),(55,3),(58,5),(50,11),
                  (43,18+shift),(38,20+shift),(32,13),(27,22+shift),(21,16),(13,9)], fill=pal[1])
    for i,(x,y) in enumerate([(8,6),(13,7),(20,9),(29,4),(34,6),(40,7),(47,5),(53,6)]):
        reach= 5+(i%4)*2+shift//2
        draw.line([(x-2,y),(x,y+2),(x+3,y+reach),(x+2,y+reach+2)],fill=pal[2],width=2)
        draw.line([(x,y+1),(x+1,y+3),(x+2,y+4)],fill=pal[3])
        if i%3==0:
            draw.line([(x+2,y+6),(x+3,y+7)],fill=pal[4])
    for x,y in [(8,8),(20,12),(25,12),(41,14),(46,11)]:
        draw.point((x,y),fill=pal[4])

def tendon(draw, phase):
    sag = (0,2,5,3)[phase]
    draw.line([(0,0),(63,0)],fill=INK[3],width=2)
    draw.polygon([(0,0),(9,2),(23,3),(41,2),(55,3),(63,0),(59,6),(53,7),
                  (44,8+sag),(36,12+sag),(27,11+sag),(17,7+sag),(9,6)],fill=INK[2])
    draw.line([(0,2),(10,4),(20,4),(28,8+sag),(36,9+sag),(45,6+sag),(56,4),(63,1)],
              fill=INK[4],width=2)
    draw.line([(2,1),(12,3),(19,3),(24,5+sag),(31,6+sag)],fill=INK[5])
    draw.line([(29,11+sag),(34,11+sag),(40,9+sag),(45,7+sag),(55,5)],fill=INK[5])
    for x,y in [(3,1),(16,2),(50,2),(60,1)]:
        draw.line([(x,y),(x+2,y)],fill=INK[5])

def vessel(draw, offset):
    route = [(2,11),(12,9),(20,13),(27,12),(34,16),(40,16),(46,20),(55,18),(61,15)]
    draw.line(route,fill="#34162b",width=4)
    draw.line(route,fill="#652d49",width=2)
    draw.line([(12,9),(16,5),(21,4),(24,2)], fill="#582740",width=2)
    draw.line([(34,16),(34,21),(40,25)],fill="#582740",width=2)
    for x,y in ([(13,9),(16,10),(19,12)] if offset == 0 else [(43,18),(46,20),(49,19)]):
        draw.line([(x,y),(x+2,y)],fill="#8d4862")

for i,shape in enumerate([
    [5,7,10,9,13,16,15,12,8,7,5,8,11,10,8,6,5],
    [5,6,11,16,19,18,14,9,6,7,10,13,15,12,9,7,5],
    [5,9,12,10,7,8,13,15,12,10,7,6,8,12,15,8,5],
]):
    cell(i, profile, shape, i)
cell(3,flesh)
for i in range(4):
    cell(4+i, tendon, i)
cell(8, veil, 0)
cell(9, veil, 1)
for i,shift in enumerate((0,2,5,3)):
    cell(10+i,veil,1,shift)
cell(14,vessel,0)
cell(15,vessel,1)
OUT.parent.mkdir(parents=True, exist_ok=True)
sheet.save(OUT, optimize=False)
