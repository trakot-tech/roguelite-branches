"""Bake the decorative cave slice from the exact game route, with no collision export."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
import re,random,math
import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter
base=Path(__file__).resolve().parents[1]
art=base/'art/decor/puits_labyrinthe'
src=(base/'scripts/run/puits_labyrinthe.gd').read_text()
rng=random.Random(74189)
W,H=2260,1910
OX,OY=75,795
def wp(x,y):return round(x)+OX,round(y)+OY
def xy(seq):return [(int(a),int(b)) for a,b in re.findall(r'Vector2\(\s*(-?\d+)\s*,\s*(-?\d+)\s*\)',seq)]
nodes={n:(int(x),int(y)) for n,x,y in re.findall(r'"([A-Z][0-9]?)":Vector2\((-?\d+),(-?\d+)\)',src.split('const POINTS')[1].split('const EDGES')[0])}
edges=[]
for a,b,raw in re.findall(r'\["([A-Z][0-9]?)","([A-Z][0-9]?)",\[([^\[\]]+)\]\]',src.split('const EDGES')[1].split('const DROP')[0]):
 edges.append([nodes[a]]+xy(raw)+[nodes[b]])
assert len(edges)==16 and len(nodes)==12
seq=lambda name:xy(src.split('const '+name+' := [')[1].split(']')[0])
mask=Image.new('L',(W,H),0); md=ImageDraw.Draw(mask)
def poly(d,pts,fill):d.polygon([wp(*p) for p in pts],fill=fill)
def ln(d,pts,fill,width=1):d.line([wp(*p) for p in pts],fill=fill,width=width)
def smooth(a,b,basek=1):
 t=abs(a-b)
 return max(1,math.ceil(t/basek))
def cut(path,width):
 for a,b in zip(path,path[1:]):
  steps=math.ceil(math.dist(a,b)/9)
  theta=math.atan2(b[1]-a[1],b[0]-a[0])
  dx,dy=-math.sin(theta),math.cos(theta)
  pos=[];neg=[]
  for k in range(steps+1):
   t=k/steps;x=a[0]+(b[0]-a[0])*t;y=a[1]+(b[1]-a[1])*t
   spread=math.sin(t*math.pi)**.64
   z=(7*math.sin(y*.027+x*.024)+4*math.cos(y*.11+x*.053))*spread
   p=width*.5+z;q=width*.5-z*.63
   pos.append((x+dx*p,y+dy*p));neg.append((x-dx*q,y-dy*q))
  poly(md,pos+neg[::-1],255)
 for x,y in path:poly(md,[(x+math.cos(i*math.tau/21)*(width/2+math.sin(i*3.1+y)*2),
  y+math.sin(i*math.tau/21)*(width/2+math.cos(i*4.2+x)*3)) for i in range(21)],255)
for j,edge in enumerate(edges):
 h=63 if j in [3,8,13] else 58 if j in [14,15] else 88 if j in [2,6,11] else 73
 for a,b in zip(edge,edge[1:]):
  steps=math.ceil(math.dist(a,b)/5)
  floor=[];roof=[]
  for k in range(steps+1):
   t=k/steps;x=a[0]+(b[0]-a[0])*t;y=a[1]+(b[1]-a[1])*t
   floor.append((x,y+1))
   roof.append((x,y-h+6*math.sin(x*.057+j*.4)+4*math.cos(x*.17+j)))
  poly(md,floor+roof[::-1],255)
cut([(320,-795)]+seq('SKY_SHAFT')+[(320,510)],85)
cut(seq('DROP')+[nodes["F"]],76)
# Keep the landing shelf visible at its exact height, and leave the right bank closed.
poly(md,[(185,513),(380,513),(380,482),(365,456),(331,431),(287,431),(215,456),(189,477)],255)
cut([nodes['R'],(1860,15),(1860,-42)],80)
sky_mask=Image.new('L',(W,H),0); sd=ImageDraw.Draw(sky_mask)
poly(sd,[(1810,-795),(2184,-795),(2184,-26),(1944,-26),(1921,-33),(1907,-29),(1895,-36),
 (1882,-31),(1876,-50),(1852,-55),(1845,-43),(1827,-28),(1814,-25),(1804,-37),
 (1807,-62),(1789,-77),(1790,-104),(1779,-125),(1792,-153),(1785,-182),(1795,-220),(1790,-270),(1810,-340)],255)
m=np.asarray(mask)>0
sm=np.asarray(sky_mask)>0
m=m|sm
# Reuse the authored slate at several physical scales rather than one blown-up plate.
srcrock=Image.open(art/'strates.webp').convert('RGB')
plate_path=art/'schiste.webp'
plate=Image.open(plate_path).convert('RGB') if plate_path.exists() else srcrock
# Shared non-repeating plates. Every frequency covers the room at once, so stretching
# never creates mirrored diamonds, and palettes separate the overlap without tiling.
stone=np.asarray(plate.resize((W,H),Image.Resampling.BICUBIC),dtype=np.float32)
medium=np.asarray(plate.transpose(Image.Transpose.ROTATE_180).resize((W,H),Image.Resampling.BICUBIC),dtype=np.float32)
grain=np.asarray(srcrock.resize((241,191),Image.Resampling.BILINEAR),dtype=np.float32)
grain=np.tile(grain,(11,10,1))[:H,:W]
y,x=np.indices((H,W),dtype=np.float32)
waves=np.sin((y+x*.34+15*np.sin(x*.014)+6*np.sin(x*.06))*.114)
stripes=np.clip((waves-.57)*2.,0,1)
seam=np.clip(np.sin((y+x*.52+5*np.sin(x*.032))*.43)**8,0,1)
dist=distance_transform_edt(~m).astype(np.float32)
inside=distance_transform_edt(m).astype(np.float32)
normal=np.roll(dist,-2,axis=0)-np.roll(dist,2,axis=0)
dusk=(1.+np.sin((x+y*.3)*.008))*.5
# Near-rock palette: earthy cold slate and a wide shaded lip, no uniform outline.
rock=stone*.62+medium*.11+grain*.14+np.array((10,12,16),dtype=np.float32)
rock+=((stripes*10.-seam*3.)[...,None])*np.array((.87,.93,1.1))
lip=np.exp(-dist/12.)*(.46+.33*np.sin(x*.16+y*.07)+.14*np.sin(y*.19))
rock+=lip[...,None]*np.array((29,27,24))*np.clip((normal+1.)*.67,.13,1.4)[...,None]
rock-=np.exp(-dist/5.)[...,None]*np.array((10,9,7))*np.clip(-normal*.5,0,1)[...,None]
# Recessed rock within the opening; no flat fill and no sharp false door markings.
back=stone*.14+medium*.31+grain*.10
back+=np.array((8,13,22))+(stripes*8.-seam*3.+dusk*6.)[...,None]*np.array((.56,.86,1.25))
back*=((.85+.14*np.tanh(inside/36.)))[...,None]
# Low galleries are damp, middle gallery amber, high calcite cool.
high=np.clip((OY+550-y)/270.,0,1)
low=np.clip((y-OY-685)/260.,0,1)
back+=high[...,None]*np.array((1.,4.,11.))+low[...,None]*np.array((-.5,8.,6.))
# A completely recessed geological rhythm. Narrow, softly graded background spurs.
spur=(.54+.46*np.sin(x*.021+.59*np.sin(y*.049)))**3
back-=spur[...,None]*np.array((4.,5.,6.))

rgb=np.where(m[...,None],back,rock)
def light(cx,cy,sx,sy,rgb_amt):
 xx,yy=wp(cx,cy)
 f=np.exp(-((x-xx)/sx)**2-((y-yy)/sy)**2)
 rgb[:]+=f[...,None]*np.array(rgb_amt)
light(1110,574,108,66,(45,25,13))
light(307,-625,75,124,(7,14,23))
light(760,782,122,85,(2,17,14))
light(1545,463,111,85,(13,12,5))
light(527,264,83,67,(7,18,24))
light(306,476,87,98,(5,18,24))
light(1903,-37,95,111,(10,23,26))
# Tone breaks kept broad enough to show on a phone.
rgb=np.clip(np.floor(rgb*.6667)*1.5,0,255).astype('uint8')
im=Image.fromarray(rgb)
# Open to the same wooded atmosphere at the lip rather than a rectangular insert.
woods=Image.open(art/'lisiere.webp').convert('RGB').resize((570,485),Image.Resampling.NEAREST)
surface=Image.new('RGB',(W,H),(17,26,38));surface.paste(woods,wp(1713,-496))
im.paste(surface,(0,0),sky_mask)
dec=ImageDraw.Draw(im)
# Articulated natural marks instead of graphic outlines. Outside the collision floor.
for j,edge in enumerate(edges):
 for a,b in zip(edge,edge[1:]):
  for k in range(max(1,math.ceil(math.dist(a,b)/17))):
   t=rng.random();qx=a[0]+(b[0]-a[0])*t;qy=a[1]+(b[1]-a[1])*t+rng.randrange(3,13)
   xx,yy=wp(qx,qy)
   if inside[yy,xx]>0 or not rng.random()>.45:continue
   c=im.getpixel((xx,yy))
   lift=rng.randrange(5,19)
   c=tuple(min(170,v+lift) for v in c)
   ln(dec,[(qx-1,qy),(qx+3,qy-1),(qx+rng.randrange(6,12),qy-3)],c,1)
# Make the visible stone thickness irregular at the near edges rather than a thin graphic
# outline: short broken tiles follow the exposure and only the nearest vertical mass.
for j,edge in enumerate(edges):
 for a,b in zip(edge,edge[1:]):
  for k in range(max(1,math.ceil(math.dist(a,b)/22))):
   t=rng.random();qx=a[0]+(b[0]-a[0])*t;qy=a[1]+(b[1]-a[1])*t+rng.randrange(6,23)
   xx,yy=wp(qx,qy)
   if inside[yy,xx]>0 or not rng.random()>.3:continue
   c=im.getpixel((xx,yy))
   lift=rng.randrange(5,13)
   patch=[(qx-6,qy-2),(qx+8,qy-7),(qx+rng.randrange(12,21),qy-6),
          (qx+9,qy+1),(qx-2,qy+5)]
   if all(inside[wp(*v)[1],wp(*v)[0]]==0 for v in patch):
    poly(dec,patch,tuple(min(170,v+lift) for v in c))
    ln(dec,patch[:3],tuple(min(170,v+lift+4) for v in c),1)
# Cut the useful lip with short facets into the rock, never into another gallery.
# Exact authored walking heights come from EDGES. No tall pixels above them.
rng_lip=random.Random(384)
for j,edge in enumerate(edges):
 for a,b in zip(edge,edge[1:]):
  dx=b[0]-a[0]
  if not dx:continue
  # Only the upper face of stone where the corridor actually has support.
  for qx in range(min(a[0],b[0]),max(a[0],b[0])+1):
   qy=round(a[1]+(b[1]-a[1])*(qx-a[0])/dx)+2
   nx,ny=wp(qx,qy)
   if not m[ny-3,nx] or m[ny,nx]:continue
   n=2+int(math.sin(qx*.052+j)**2*3)
   c=im.getpixel((nx,ny))
   lift=9+int(5*math.sin(qx*.11+j))
   for depth in range(n):
    if m[ny+depth,nx]:break
    k=max(2,lift-depth*3)
    dec.point((nx,ny+depth),tuple(min(170,v+k) for v in c))
  # Lower broken laminae in groups, no identical graphic outline.
  for qx in range(min(a[0],b[0])+9,max(a[0],b[0])-8,23):
   qx+=rng_lip.randrange(-4,5)
   qy=round(a[1]+(b[1]-a[1])*(qx-a[0])/dx)+rng_lip.randrange(7,15)
   facet=[(qx-6,qy+3),(qx+3,qy),(qx+11,qy+1),(qx+15,qy+3),(qx+6,qy+5)]
   if not all(not m[wp(*v)[1],wp(*v)[0]] for v in facet):continue
   c=im.getpixel(wp(qx,qy))
   poly(dec,facet,tuple(min(148,v+10) for v in c))
   ln(dec,facet[:3],tuple(min(154,v+16) for v in c))

# Rock landmark: a fractured streak of pale mineral, neither door nor machinery.
# Constrain it to the recessed wall and leave space around the moving character.
vein=Image.new('RGBA',(W,H)); vd=ImageDraw.Draw(vein)
trace=[(1082,550),(1096,550),(1104,555),(1113,553),(1131,563),
       (1135,571),(1152,573),(1163,583),(1178,584)]
poly(vd,[(1082,549),(1097,546),(1106,551),(1114,551),(1134,563),(1139,570),
 (1154,570),(1165,580),(1180,582),(1164,585),(1150,578),(1134,578),
 (1128,568),(1111,558),(1103,560),(1095,553)],(85,77,68,218))
ln(vd,trace,(152,139,112,227),2)
ln(vd,[(1094,552),(1105,562),(1107,570)],(104,95,85,200),2)
ln(vd,[(1114,555),(1119,560),(1124,575)],(124,111,91,212),1)
ln(vd,[(1141,575),(1147,581),(1148,589)],(117,106,88,215),1)
ln(vd,[(1095,549),(1104,554),(1113,552),(1127,561)],(179,161,125,203),1)
ln(vd,[(1134,569),(1137,572),(1151,573)],(173,156,117,185),1)
alpha=np.array(vein.getchannel('A'));alpha[(inside<5)|sm]=0
im.paste(vein.convert('RGB'),(0,0),Image.fromarray(alpha))
dec=ImageDraw.Draw(im)

# Water stains stay tied to the wash line along the basin; use short horizontal
# glints below the surface, and separate dark stratum under the dry right bank.
poly(dec,[(274,513),(288,515),(307,514),(324,517),(344,514),(355,512),(348,517),
 (325,521),(300,518),(279,518)],(48,72,78))
ln(dec,[(278,516),(301,517),(316,516)],(63,94,98),1)
ln(dec,[(327,518),(341,516),(350,516)],(63,90,96),1)
for xx,yy in [(371,507),(368,510),(365,512),(361,515)]:
 ln(dec,[(xx,yy),(xx-3,yy+1),(xx-7,yy+1)],(77,91,91),1)
# Calcite is a pale seam terminating INSIDE the closed stone wall, with a bright edge on the facets.
poly(dec,[(484,233),(501,231),(507,248),(516,259),(518,279),(523,295),
 (505,291),(502,275),(492,263),(497,251)],(71,97,103))
for a,b,c in [((483,235),(515,288),(121,148,151)),((489,244),(508,283),(92,125,133)),((494,251),(513,272),(139,164,162))]:
 ln(dec,[a,(a[0]+8,(a[1]+b[1])*.5),b],c,2)
for i in range(17):
 xx=489+rng.randrange(5,40); yy=287+rng.randrange(-7,10)
 if yy<301:
  poly(dec,[(xx,yy),(xx+4,yy-5),(xx+rng.randrange(6,12),yy-1),(xx+5,yy+1)],(88,121,125) if i%3 else (137,160,157))
# Margelle block texture, mineral blue roots and a visible anchor across the rope.
for xa,xb in [(1815,1842),(1878,1908)]:
 for ri in range(3):
  yy=-38-ri*6; dd=3 if ri%2 else 0
  poly(dec,[(xa+dd,yy),(xb-dd,yy),(xb-dd+2,yy-5),(xa+dd-1,yy-5)],
   [(111,121,127),(78,89,99),(123,136,135)][ri])
for root in [[(1815,-65),(1834,-55),(1844,-51),(1849,-34)],[(1914,-74),(1890,-61),(1883,-41),(1884,-30)],
 [(1917,-60),(1903,-52),(1897,-34)],[(1808,-46),(1824,-44),(1835,-30)]]:
 ln(dec,root,(54,49,49),5);ln(dec,root,(88,72,57),2)
ln(dec,[(1829,-56),(1889,-56)],(64,53,49),6)
ln(dec,[(1830,-58),(1884,-58)],(118,95,67),2)
poly(dec,[(1860,-60),(1863,-56),(1860,-51),(1857,-55)],(163,137,88))
im.save(art/'puits_taille_v2.webp',quality=80,method=6)
