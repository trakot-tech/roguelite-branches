#!/usr/bin/env python3
"""Original native-pixel paint for the single CB51 one-way tendon."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "art/environment/organica/cb51_tendon_detail.png"
W,H=80,36
A=Image.new("RGBA",(W*4,H))
PAL=("#211322","#32182b","#4d2438","#622b40","#77354a","#944556","#ae6169","#c37a79","#d9948a")

def curve(p0,p1,p2,n=20):
    result=[]
    for i in range(n+1):
        t=i/n; u=1-t
        result.append((round(u*u*p0[0]+2*u*t*p1[0]+t*t*p2[0]),
                       round(u*u*p0[1]+2*u*t*p1[1]+t*t*p2[1])))
    return result

def path(origin,*segments):
    out=[origin]
    for control,end in segments:
        out+=curve(out[-1],control,end,24)[1:]
    return out

def paint(motion):
    im=Image.new("RGBA",(W,H)); d=ImageDraw.Draw(im)
    # Keep the entire walkable surface and both roots identical in all poses.
    rim=[(0,0),(79,0),(79,5)]
    # Broad, unequal lobes. Deformation increases away from the contact and joins.
    wall=path((79,5),((75,6),(71,9)),((63,12),(62,17)),((57,24+motion),(50,24+motion)),
              ((44,23+motion),(42,23+motion)),((36,28+motion),(26,26+motion)),
              ((19,25+motion),(16,19)),((11,12),(6,9)),((3,7),(0,6)))
    d.polygon(rim+wall,fill=PAL[0])
    belly=path((1,2),((31,0),(42,2)),((61,3),(79,1)),((74,7),(71,8)),
               ((62,11),(60,16)),((52,25+motion),(43,20+motion)),
               ((31,29+motion),(21,21+motion)),((16,17),(14,14)),((7,8),(1,5)),((0,3),(1,2)))
    d.polygon(belly,fill=PAL[3])
    # Rear fold first, then the main swollen lobe overlapping it.
    rear=path((44,3),((64,-1),(76,3)),((71,9),(64,12)),((59,22+motion),(50,20+motion)),
              ((44,18+motion),(41,13)),((40,9),(44,3)))
    d.polygon(rear,fill=PAL[4])
    d.line(path((75,4),((66,7),(63,10)),((60,15),(55,18+motion)),((49,19+motion),(45,15))),
           fill=PAL[2],width=2)
    d.line(path((65,6),((61,8),(59,12)),((56,16+motion),(52,16+motion))),fill=PAL[5],width=2)
    # Occlusion: a continuous soft shadow only inside the pocket under the fold.
    overlap=path((4,3),((15,5),(21,6)),((30,5),(38,6)),((45,7),(46,13)),
                 ((43,19+motion),(37,23+motion)),((22,25+motion),(14,15)),((10,7),(4,3)))
    d.polygon(overlap,fill=PAL[1])
    foreground=path((4,2),((12,4),(20,5)),((30,4),(38,4)),((45,5),(45,11)),
                    ((42,19+motion),(35,21+motion)),((26,23+motion),(18,16)),
                    ((12,11),(9,6)),((5,5),(4,2)))
    d.polygon(foreground,fill=PAL[5])
    d.polygon(path((8,4),((18,8),(25,7)),((37,4),(42,9)),((39,11),(34,13+motion)),
                   ((26,16+motion),(19,12)),((12,10),(8,4))),fill=PAL[6])
    d.line(path((17,13),((27,22+motion),(37,19+motion)),((42,16+motion),(44,12))),fill=PAL[4],width=2)
    # Fibres follow the convex front in groups (mixed lengths and start heights).
    fibres=[((12,6),(16,12),(20,13)),((16,6),(21,13),(25,15+motion)),
        ((21,6),(25,12),(29,15+motion)),((26,6),(29,11),(34,13+motion)),
        ((34,6),(36,9),(38,11+motion)),((22,16),(27,19+motion),(31,19+motion)),
        ((53,5),(51,9),(49,12)),((68,5),(60,9),(57,13+motion)),((64,6),(59,11),(56,12+motion))]
    for i,(p,c,q) in enumerate(fibres):
        d.line(curve(p,c,q,12),fill=PAL[3] if i in (0,3,5,8) else PAL[4],width=1)
    # Single branching vein set into the tissue, then sparse wet light on crests.
    bif=(49,12+motion)
    d.line(path((37,14+motion),((42,12),(46,13+motion)),((48,13+motion),bif),((56,11),(65,9))),
           fill=PAL[2],width=2)
    d.line(path(bif,((51,16+motion),(52,17+motion)),((56,18+motion),(58,17+motion))),fill=PAL[2])
    d.line(path((55,11+motion//2),((58,8),(60,7))),fill=PAL[2])
    d.line([(46,12+motion),(48,12+motion),(49,11+motion)],fill=PAL[5])
    for coords in [[(13,6),(15,7),(16,7)],[(22,8),(23,8)],[(32,6),(34,6),(35,7)],
                   [(52,7),(53,7)],[(58,11+motion),(60,10+motion)],[(26,18+motion),(27,18+motion)]]:
        d.line(coords,fill=PAL[7])
    for pt in [(15,7),(33,6),(59,10+motion)]:
        d.point(pt,fill=PAL[8])
    # Last: locked, low-contrast contact with small separate highlights.
    d.line([(0,0),(79,0)],fill=PAL[3])
    d.line([(0,1),(79,1)],fill=PAL[4])
    for x,w in [(0,5),(10,4),(24,7),(43,4),(55,6),(73,4)]:
        d.line([(x,0),(x+w,0)],fill=PAL[5])
    return im

for i in range(4):
    A.paste(paint(i),(i*W,0))
OUT.parent.mkdir(parents=True,exist_ok=True)
A.save(OUT,optimize=False)
