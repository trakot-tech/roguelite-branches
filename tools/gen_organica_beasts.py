#!/usr/bin/env python3
from pathlib import Path
from PIL import Image
import argparse
parser=argparse.ArgumentParser(description="Exporter le bestiaire Organica aux pixels natifs.")
path=Path(__file__).resolve().parents[1]/"art/enemies/organica"
parser.add_argument("--sources", type=Path, default=path / "_sources")
parser.add_argument("--output", type=Path, default=path)
parser.add_argument("--raw", type=Path, help="optionnel, triptyques ImageGen originaux à convertir en sources natives")
opt=parser.parse_args()
out=opt.output; out.mkdir(parents=True,exist_ok=True)
native=opt.sources; native.mkdir(parents=True,exist_ok=True)
N=Image.Resampling.NEAREST; B=Image.Resampling.BOX
SHAPES={
"parasite":((18,11),(18,16),(24,17)), "gardien":((27,29),(31,31),(36,34)),
"anticorps":((17,17),(19,20),(22,22)), "sangsue":((23,10),(24,15),(28,17)),
"oeil":((14,16),(20,17),(25,20)), "gueule":((21,18),(23,20),(29,23)),
"assimile":((17,25),(19,26),(25,29)), "genitrice":((28,19),(31,22),(35,26)),
"tisseur":((13,16),(16,19),(22,22)), "devoreur":((24,18),(27,21),(31,24)),
}

def split(im):
    a=im.getchannel('A')
    w,h=im.size
    cuts=[0]
    for i in (1,2):
        center=w*i//3
        def weight(x): return sum(px>=144 for px in a.crop((x,0,x+1,h)).getdata())
        rad=w//7
        edge=min(range(center-rad,center+rad),key=lambda x:(weight(x),abs(x-center)))
        assert weight(edge)<6,(edge,weight(edge))
        cuts.append(edge)
    cuts.append(w)
    result=[]
    for l,r in zip(cuts,cuts[1:]):
        p=im.crop((l,0,r,h)); result.append(p.crop(p.getchannel('A').point(lambda x:255 if x>=144 else 0).getbbox()))
    return result

def reduce_native(rgba, size):
    im=rgba.resize(size,B)
    alpha=im.getchannel("A").point(lambda x:255 if x>=95 else 0)
    rgb=im.convert("RGB").point([min(i,168) for i in range(256)]+[min(i,153) for i in range(256)]+[min(i,170) for i in range(256)])
    rgb=rgb.quantize(22,dither=Image.Dither.NONE).convert("RGBA")
    result=Image.new("RGBA",size)
    result.paste(rgb,mask=alpha)
    return result.crop(result.getbbox())

if opt.raw:
    for kind,dims in SHAPES.items():
        p=Image.open(opt.raw / (kind+".png")).convert("RGBA")
        strip=Image.new("RGBA",(192,64))
        for i,(piece,size) in enumerate(zip(split(p),dims)):
            im=reduce_native(piece,size)
            strip.alpha_composite(im,(i*64+(64-im.width)//2,59-im.height))
        strip.save(native/(kind+".png"),optimize=True)

# Four native-pixel poses per lane. Originel shifts less at rest; effort
# grows with state. Ground anchor never moves.
for kind in SHAPES:
    cuts=Image.open(native/(kind+'.png')).convert('RGBA')
    atlas=Image.new('RGBA',(512,192))
    for stage in range(3):
        q=cuts.crop((stage*64,0,stage*64+64,64))
        q=q.crop(q.getbbox()); bw,bh=q.size
        for frame in range(8):
            idx=frame % 4
            if frame < 4:
                dh=(0,0,1,0)[idx] if stage<2 else (0,1,2,1)[idx]
                dw=(0,1,1,0)[idx] if stage>0 else 0
                pose=q.resize((bw+dw,bh+dh),N)
            elif kind in ('sangsue','gueule','oeil'):
                pose=q.resize((bw+(0,2,0,-1)[idx],bh+(0,-1,1,0)[idx]),N)
            else:
                stride=(0,2,0,-2)[idx]
                pose=Image.new('RGBA',(bw+8,bh))
                for y in range(bh):
                    t=y/max(1,bh-1)
                    if t<.58: pose.paste(q.crop((0,y,bw,y+1)),(4+round(stride*(.58-t)),y))
                    else:
                        x=bw//2; dx=round(stride*(t-.46)*2)
                        pose.alpha_composite(q.crop((0,y,x,y+1)),(4+dx,y))
                        pose.alpha_composite(q.crop((x,y,bw,y+1)),(4+x-dx,y))
            atlas.alpha_composite(pose,(frame*64+(64-pose.width)//2,stage*64+59-pose.getbbox()[3]))
    atlas.save(out/(kind+'.png'),optimize=True)
