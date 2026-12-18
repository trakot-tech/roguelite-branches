from pathlib import Path
from xml.sax.saxutils import escape
# Native pixel-grid, editable vectors. Frames: accroche, appui A, intermédiaire,
# appui B, tenue statique, sortie. Invariants : x48 = corde, y56 = pivot.
D={
 'sabreur':{'o':'#171821','a':'#273443','b':'#42626b','c':'#658988','d':'#9bc7b5','s':'#b98465','h':'#383442','l':'#705a55','g':'#9a7359'},
 'mage':{'o':'#21191f','a':'#18313a','b':'#245962','c':'#35848a','d':'#e0ad5b','s':'#805341','h':'#e4d4d8','l':'#a399aa','g':'#f1cb80'},
 'faucheuse':{'o':'#121217','a':'#202128','b':'#393643','c':'#5a5363','d':'#6d6574','s':'#302a34','h':'#23222a','l':'#3e3a47','g':'#9a4a4b'}
}
W=576
DIR=Path('art/heroes/corde');DIR.mkdir(exist_ok=True)
def pts(v):return ' '.join(f'{x},{y}' for x,y in v)
for id,C in D.items():
 def assemble(kind):
  svg=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="64" viewBox="0 0 {W} 64" shape-rendering="crispEdges">']
  def p(c,*ps):
   color=C[c] if kind=='art' else ('#ffffff' if kind=='mask' else {'s':'#ff0000','h':'#00ff00','l':'#00ff00','a':'#0000ff','b':'#0000ff','c':'#0000ff','g':'#ffffff','d':'#ffffff'}.get(c,'#000000'))
   svg.append(f'<polygon fill="{color}" points="{pts(ps)}"/>')
  def box(c,x,y,w,h):p(c,(x,y),(x+w,y),(x+w,y+h),(x,y+h))
  for i,(high,low,leg_a,leg_b,bob) in enumerate([(30,42,49,53,0),(24,38,47,54,-1),(27,39,50,53,0),(37,24,51,46,1),(32,39,50,54,0),(35,30,44,55,-3)]):
   svg.append(f'<g transform="translate({96*i} 0)">')
   end=i==5
   x=7 if end else 0
   # Two bent legs; the shins oppose each other around the rope.
   p('o',(32+x,42),(42+x,43),(48,leg_b-2),(51,leg_b-2),(51,leg_b+3),(44,leg_b+4),(38+x,50),(30+x,47))
   p('b',(36+x,44),(40+x,45),(47,leg_b),(49,leg_b),(49,leg_b+2),(44,leg_b+1),(38+x,48))
   p('o',(34+x,44),(40+x,46),(37+x,51),(42+x,leg_a),(49,leg_a),(50,leg_a+4),(42+x,leg_a+5),(32+x,54),(30+x,51))
   p('a',(35+x,47),(38+x,47),(35+x,52),(43+x,leg_a+2),(48,leg_a+2),(48,leg_a+3),(43+x,leg_a+4),(33+x,54),(32+x,51))
   if id=='faucheuse':
    # The legs are suggested by two folds; no foot or skin exposed.
    p('o',(32+x,39),(42+x,39),(44,46),(46,leg_a+4),(44,55),(36,55),(30,56),(24,56),(27,53),(30,49))
    p('a',(34+x,41),(41+x,40),(43,46),(44,leg_a+3),(41,54),(36,53),(31,55),(27,55),(31,51))
    p('b',(34+x,45),(39+x,42),(40+x,45),(35,52),(31,54))
   else:
    # Split fabric follows the near hip, not the rope.
    p('o',(30+x,35+bob),(39+x,35+bob),(40+x,44),(34+x,50),(27+x,51),(29+x,46))
    p('b',(32+x,37+bob),(37+x,36+bob),(36+x,43),(33+x,47),(29+x,49))
    p('c',(32+x,39+bob),(34+x,38+bob),(33+x,43),(30+x,47))
   # Far arm runs up behind the shoulder.
   p('o',(35+x,29+bob),(41+x,29+bob),(44,low+1),(47,low-1),(51,low-1),(51,low+3),(45,low+5),(41,low+3),(36+x,35+bob))
   p('b',(37+x,30+bob),(40+x,31+bob),(44,low+3),(46,low+2),(46,low+3),(44,low+4),(40,low+2))
   box('s',47,low,3,3)
   # Shoulder and torso, leaning into the grip.
   p('o',(32+x,28+bob),(42+x,27+bob),(44+x,31+bob),(43+x,38+bob),(42+x,45+bob),(32+x,46+bob),(29+x,41+bob),(30+x,33+bob))
   p('a',(32+x,31+bob),(38+x,29+bob),(42+x,30+bob),(42+x,34+bob),(40+x,38+bob),(40+x,43+bob),(32+x,44+bob),(31+x,40+bob))
   p('b',(32+x,32+bob),(37+x,30+bob),(40+x,31+bob),(39+x,34+bob),(35+x,36+bob),(32+x,38+bob))
   p('c',(33+x,32+bob),(37+x,31+bob),(39+x,32+bob),(35+x,34+bob),(33+x,35+bob))
   if id!='faucheuse':
    p('g',(31+x,40+bob),(38+x,39+bob),(41+x,39+bob),(40+x,41+bob),(35+x,41+bob),(32+x,43+bob))
   # Head, same color cues as the upright characters; hood remains completely opaque.
   p('o',(30+x,24+bob),(31+x,19+bob),(35+x,16+bob),(42+x,16+bob),(45+x,19+bob),(45+x,25+bob),(43+x,27+bob),(38+x,29+bob),(32+x,27+bob))
   if id=='faucheuse':
    p('h',(31+x,23+bob),(33+x,19+bob),(36+x,17+bob),(41+x,17+bob),(44+x,20+bob),(44+x,27+bob),(39+x,28+bob),(34+x,27+bob))
    p('l',(32+x,23+bob),(34+x,19+bob),(38+x,18+bob),(41+x,18+bob),(37+x,20+bob),(35+x,24+bob))
    box('o',40+x,21+bob,4,6)
   else:
    p('s',(38+x,21+bob),(43+x,21+bob),(43+x,24+bob),(45+x,24+bob),(43+x,27+bob),(38+x,28+bob),(37+x,26+bob))
    p('h',(31+x,25+bob),(32+x,19+bob),(36+x,17+bob),(42+x,17+bob),(44+x,19+bob),(44+x,22+bob),(40+x,21+bob),(38+x,23+bob),(35+x,25+bob))
    box('l',34+x,19+bob,5,1)
    if id=='mage':
     p('h',(32+x,23+bob),(35+x,22+bob),(34+x,27+bob),(35+x,33+bob),(31+x,37+bob),(29+x,36+bob),(31+x,31+bob))
     box('g',42+x,23+bob,1,1)
    else:
     p('c',(31+x,23+bob),(36+x,22+bob),(36+x,24+bob),(29+x,26+bob),(25+x,30+bob),(24+x,28+bob))
   # Near arm with a grip at x48; offset changes independently of feet.
   p('o',(36+x,31+bob),(40+x,28+bob),(43,high+1),(47,high-1),(51,high-1),(51,high+3),(47,high+4),(43,high+4),(41+x,35+bob))
   p('c',(37+x,31+bob),(40+x,30+bob),(43,high+2),(47,high+1),(47,high+3),(43,high+3),(40+x,33+bob))
   box('s',47,high,3,3)
   if id!='faucheuse':box('g',47,high,1,1)
   svg.append('</g>')
  svg.append('</svg>')
  return '\n'.join(svg)+'\n'
 for k,sfx in [('art',''),('mask','_mask'),('regions','_regions')]:
  (DIR/f'{id}{sfx}.svg').write_text(assemble(k))
