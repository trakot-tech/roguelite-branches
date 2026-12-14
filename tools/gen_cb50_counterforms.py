#!/usr/bin/env python3
"""CB50: original raster counterforms. Coordinates are individual native pixels."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "art/environment/organica/cb50_counterforms.png"
W,H = 112,64
A = Image.new("RGBA",(W*4,H*4))
INK = ("#241421","#3c1b2b","#542739","#743849","#8b4655","#a46166","#ba7b77")

# The highlight, contact and exterior are different things. Knots are authored
# as native coordinates; the low part is a cavity/underfold, not a second ledge.
FLOORS = [
    [(0,2,17),(5,-1,22),(11,-9,29),(16,-14,31),(22,-12,28),(27,-6,25),
     (35,3,22),(42,1,25),(48,-5,30),(54,-8,26),(61,-4,20),(70,1,18),(79,3,20),
     (85,-4,24),(90,-3,19),(99,2,17),(111,0,17)],
    [(0,2,18),(9,2,20),(17,-4,24),(24,-6,26),(36,1,21),(43,3,25),(50,-5,31),
     (56,-12,33),(61,-16,34),(68,-13,28),(77,-6,24),(86,1,19),(92,-5,20),
     (100,-8,24),(105,-5,17),(111,0,17)],
    [(0,0,20),(6,-4,23),(14,-7,26),(20,-4,21),(28,3,23),(34,1,26),(43,-4,33),
     (52,-12,32),(59,-15,29),(64,-10,25),(69,-5,22),(75,-7,24),
     (82,-12,28),(88,-8,23),(95,1,17),(104,2,20),(111,0,19)],
]
WALLS = [
    [(0,2,19),(12,-4,20),(25,-11,28),(33,-16,29),(43,-12,24),(53,-6,23),(66,2,16),
     (74,5,21),(84,-1,30),(96,-8,28),(103,-5,23),(111,0,18)],
    [(0,0,19),(15,4,22),(24,-2,22),(36,-10,26),(47,-13,30),(53,-11,33),
     (64,-5,27),(72,-2,22),(82,5,16),(91,4,20),(105,-6,26),(111,0,18)],
    [(0,2,17),(10,-7,25),(18,-14,32),(27,-10,28),(36,-3,21),(52,5,18),
     (61,4,16),(72,-1,23),(79,-9,31),(89,-13,32),(97,-6,22),(111,0,18)]
]
def write(cell, fn, *args):
    im=Image.new("RGBA",(W,H)); d=ImageDraw.Draw(im); fn(d,*args)
    A.paste(im,((cell%4)*W,(cell//4)*H))

def smoothed(knots, column):
    # Rasterized eased joins turn the angular blocking into fleshy shoulders.
    out=[]
    for a,b in zip(knots,knots[1:]):
        for x in range(a[0],b[0]):
            t=(x-a[0])/(b[0]-a[0])
            u=t*t*(3-2*t)
            out.append((x,16+round(a[column]*(1-u)+b[column]*u)))
    out.append((knots[-1][0],16+knots[-1][column]))
    return out

def organic(d, knots, face):
    rim=smoothed(knots,1)
    valley=smoothed(knots,2)
    d.polygon(rim+valley[::-1],fill=INK[1])
    skin=[(x,y+2) for x,y in rim]
    flank=[(x,16+max(8,int((deep-16)*0.68))) for x,deep in valley]
    d.polygon(skin+flank[::-1], fill=INK[3])
    lip=[(x,16+int((top-16)*0.4)+9) for x,top in rim]
    d.polygon(skin+lip[::-1], fill=INK[4])
    # Isolated shapes and open wedge shadows; never an even border of scallops.
    for i,(x,top,deep) in enumerate(knots[1:-1],1):
        cx=x+(0 if i%2 else -3)
        cy=16+int((top+deep)*0.43)
        left=4+(i*3)%9
        if i%3 in (0,1):
            d.polygon([(cx-left,cy-3),(cx-2,cy-5),(cx+7,cy-1),
                       (cx+3,cy+4),(cx-3,cy+5),(cx-left+2,cy+2)],fill=INK[2])
            d.line([(cx-left+2,cy+1),(cx-1,cy+4),(cx+4,cy+3)], fill=INK[4])
        else:
            d.line([(x-7,cy-4),(x-3,cy),(x-1,cy+3),(x+2,cy+4)], fill=INK[2],width=2)
        if top <= -5 and i%2:
            yy=16+top+4
            d.line([(cx-3,yy+1),(cx+1,yy),(cx+4,yy+1)],fill=INK[5],width=2)
            d.line([(cx-1,yy),(cx+1,yy)],fill=INK[6])
        if i%3 != 1 and deep > 21:
            yy=16+deep-9
            d.line([(x-4,yy+1),(x,yy),(x+6,yy+4)],fill=INK[0])
            d.line([(x-2,yy+2),(x+3,yy+4)],fill=INK[2])
    if face == "down":
        # Tiny visibly compressed spots, kept at the authentic support height.
        for x,w in [(0,6),(15,4),(30,8),(52,5),(75,6),(92,5),(105,4)]:
            d.line([(x,16),(x+w,16)],fill=INK[5])
            d.line([(x+2,17),(x+w+1,17)],fill=INK[3])

def core(d):
    d.rectangle((0,0,111,63),fill=INK[1])
    # Interlocking diagonal clusters, not regular parallel dashes.
    for x,y,w,h in [(-9,6,40,25),(18,-8,35,28),(49,5,45,33),(84,-11,35,37),
                    (2,42,45,42),(40,49,39,26),(78,40,49,36),(95,17,26,29)]:
        path=[(x,y+3),(x+w//3,y),(x+w-5,y+5),(x+w,y+13),
              (x+w-9,y+h-5),(x+w//3,y+h),(x+4,y+h-8)]
        d.polygon(path,fill=INK[2])
        d.line(path[2:6],fill=INK[0],width=2)
        d.line([(x+4,y+4),(x+10,y+5),(x+15,y+2),(x+21,y+3)],fill=INK[3])
        d.line([(x+7,y+16),(x+10,y+13),(x+19,y+15)],fill=INK[3])
        d.line([(x+15,y+18),(x+19,y+21),(x+25,y+21)],fill=INK[1])

def platform(d, variation):
    # Fixed x=0..79 at contact; a heavy uneven flesh belly, anchored at both ends.
    down = (0,2,5,8,6,3)[variation]
    top=[(0,0),(79,0),(78,4),(73,8),(68,11),(60,14),(51,19+down//2),
         (43,24+down),(30,23+down),(25,18+down),(18,15),(12,11),(5,8),(0,3)]
    d.polygon(top,fill=INK[1])
    d.polygon([(0,1),(7,2),(22,2),(27,3),(46,2),(60,3),(79,1),(68,8),
               (52,15+down),(38,19+down),(28,17+down),(19,12),(7,7)],fill=INK[3])
    d.polygon([(11,5),(19,4),(27,8),(46,7),(54,10),(43,14+down),(34,15+down),(22,11)],fill=INK[2])
    d.line([(1,2),(10,4),(18,4),(23,6),(27,7),(38,7),(44,9),(56,7),(62,5),(77,2)], fill=INK[5], width=2)
    d.line([(7,8),(14,8),(20,13),(25,13),(33,18+down),(39,19+down),(48,16+down),(61,10),(74,4)],fill=INK[2],width=3)
    d.line([(14,11),(18,12),(24,16),(31,19+down),(40,21+down),(48,19+down),(55,16+down)],fill=INK[4],width=2)
    for x,w in [(2,5),(14,6),(26,4),(41,7),(56,6),(71,5)]:
        d.line([(x,0),(x+w,0)],fill=INK[5])
    d.line([(4,7),(9,8),(13,10)],fill=INK[4],width=2)
    d.line([(60,12),(66,9),(72,6)],fill=INK[4],width=2)

def hanging(d, variation):
    # x=0..63, rooted 8 px above the contour. Shade the hanging end, never a ledge.
    drop=(0,2,5,8,6,3)[variation]
    d.polygon([(0,0),(63,0),(62,10),(55,13),(51,20),(44,23),(38,27+drop),
               (31,28+drop),(25,24+drop),(19,14),(12,13),(6,9),(2,8)],fill=INK[1])
    d.polygon([(0,2),(19,3),(28,5),(42,2),(61,3),(52,11),(47,16),(40,18+drop),
               (35,24+drop),(28,23+drop),(23,17),(15,10),(8,7)],fill=INK[2])
    d.line([(7,4),(15,6),(20,9),(25,13),(28,19+drop),(34,22+drop)],fill=INK[3],width=3)
    d.line([(52,4),(47,7),(44,12),(39,15+drop),(35,18+drop)],fill=INK[3],width=2)
    d.line([(15,6),(20,9),(23,11)],fill=INK[4],width=2)
    d.line([(34,13+drop),(31,16+drop),(33,19+drop)],fill=INK[4])
    d.line([(20,12),(23,15),(25,16+drop)],fill=INK[1],width=2)

for i in range(3):
    write(i,organic,FLOORS[i],"down")
    write(3+i,organic,WALLS[i],"wall")
write(6,core)
for i in range(6):
    write(8+i,platform,i)

# An additional strip avoids overwriting the platform frames.
extra=Image.new("RGBA",(W*4,H*6))
extra.paste(A,(0,0))
for i in range(6):
    tile=Image.new("RGBA",(W,H))
    hanging(ImageDraw.Draw(tile),i)
    extra.paste(tile,((i%4)*W,(4+i//4)*H))
OUT.parent.mkdir(parents=True,exist_ok=True)
extra.save(OUT,optimize=False)
