extends RefCounted
## Portail scellé de la Forêt (port du prototype de GPT de Bobby, handoff 2026-12-17 : bourg_portail_ferme.gd) et grille
## scellée des Crêtes (même vocabulaire : bois cerclé de fer, pierre, lanterne). `c` est le CanvasItem qui dessine (type
## Object pour que la prévisualisation hors moteur puisse fournir un faux canevas). Le décor immobile (static_*) se dessine
## une fois ; les lanternes (lamps_*) seules sont animées.
const CENTER_X := 1876.0
const APPROACH_X := 1829.0
const ROAD_Y := 300.0
const ROCHE: Texture2D = preload("res://art/refuge/puits_roche_recadre.png")
## Origine du recadrage de puits_roche_recadre.png dans la planche d'origine de 640 × 1870 (532, 560).
const ROCHE_ORIGINE := Vector2(532.0, 560.0)
## Grille des Crêtes : milieu de l'entre-deux des maisons (x) et sol de la voie haute (y).
const CRETES_X := 218.0
const CRETES_Y := 184.0

static func rect(c: Object, p: Vector2, x: float, y: float, w: float, h: float, ink: String) -> void:
	c.draw_rect(Rect2(p + Vector2(x,y), Vector2(w,h)),Color(ink))

static func shape(c: Object, p: Vector2, pts: Array[Vector2], ink: String) -> void:
	var a:=PackedVector2Array()
	for q: Vector2 in pts: a.append(p+q)
	c.draw_colored_polygon(a,Color(ink))

static func segment(c: Object, p: Vector2, from: Vector2, to: Vector2, ink: String, width: float = 1.0) -> void:
	c.draw_line(p+from,p+to,Color(ink),width,false)

static func approach(c: Object,p:Vector2) -> void:
	# La rambarde suit le bord arrière de la rue, sans couper le chemin.
	for i:int in range(90):
		var x:float=float(-163+(i*53)%229)
		var y:float=float((i*37)%9-1)
		var inks:Array[String]=["#69585b","#544551","#795d57","#5b5150"]
		rect(c,p,x,y,1+(i*3)%7,1,inks[i%4])
	for j:int in range(7):
		var x:float=-158.+float(j)*13.
		segment(c,p,Vector2(x,-7),Vector2(x+13.,-7.+float(j%2)),"#302630",3.)
		segment(c,p,Vector2(x,-14.),Vector2(x+13.,-13.),"#42303a",5.)
		segment(c,p,Vector2(x,-15.),Vector2(x+13.,-14.),"#866351",1.)
		rect(c,p,x-1.,-18.,3.,15.,"#31252d")
		rect(c,p,x-1.,-17.,1.,12.,"#a17a5d")
		rect(c,p,x-2.,-19.,4.,1.,"#746557")
		rect(c,p,x-3.,-4.,5.,1.,"#443942")
		if j in [0,2,3,6]:
			for k:int in range(5):
				segment(c,p,Vector2(x-3.+k*1.6,-2.),Vector2(x-4.+k*2.,-5.-float((k*3)%5)),"#555342" if k%2==0 else "#69614a")

static func lantern(c: Object,p:Vector2,x:float,y:float,time:float) -> void:
	var q:=p+Vector2(x,y)
	var flicker:=posmod(floori(time*9.0+x*.14),3)
	c.draw_circle(q+Vector2(0,1),12.0,Color(1.0,.62,.32,.045+.012*float(flicker)),true,-1.,false)
	c.draw_circle(q+Vector2(0,1),8.0,Color(1.0,.50,.23,.09+.013*float(flicker)),true,-1.,false)
	segment(c,q,Vector2(-7,5),Vector2(-6,-9),"#392b33",2.0)
	segment(c,q,Vector2(-6,-9),Vector2(1,-11),"#957063",1.0)
	rect(c,q,-5,-5,9,10,"#272034")
	rect(c,q,-4,-4,7,8,"#9f5739")
	rect(c,q,-2,-3,4,6,"#d98c4c")
	rect(c,q,-1,-1-float(flicker%2),2,3+flicker%2,"#ffdf97")
	rect(c,q,-5,-6,9,2,"#926959")
	rect(c,q,-5,4,9,2,"#593940")

static func rock(c: Object,p:Vector2) -> void:
	# Les blocs montent derrière le jambage ; aucun panneau vertical isolé.
	shape(c,p,[Vector2(36,4),Vector2(39,-38),Vector2(47,-65),Vector2(52,-86),Vector2(65,-103),Vector2(71,-122),Vector2(87,-132),Vector2(103,-125),Vector2(110,-116),Vector2(126,-113),Vector2(136,-95),Vector2(149,-92),Vector2(173,-67),Vector2(188,-38),Vector2(211,-18),Vector2(226,0),Vector2(203,9),Vector2(90,8)],"#302d3c")
	shape(c,p,[Vector2(39,1),Vector2(42,-30),Vector2(51,-63),Vector2(59,-84),Vector2(74,-106),Vector2(83,-126),Vector2(98,-124),Vector2(100,-106),Vector2(89,-92),Vector2(97,-75),Vector2(89,-56),Vector2(70,-38),Vector2(68,-21),Vector2(62,-5)],"#534854")
	shape(c,p,[Vector2(51,-63),Vector2(58,-84),Vector2(74,-106),Vector2(83,-126),Vector2(97,-127),Vector2(90,-112),Vector2(79,-100),Vector2(80,-87),Vector2(65,-72)],"#67555a")
	shape(c,p,[Vector2(107,-110),Vector2(126,-111),Vector2(134,-96),Vector2(148,-91),Vector2(171,-68),Vector2(154,-73),Vector2(145,-64),Vector2(127,-72),Vector2(114,-67),Vector2(99,-77)],"#484654")
	shape(c,p,[Vector2(76,-35),Vector2(96,-47),Vector2(124,-53),Vector2(133,-57),Vector2(149,-41),Vector2(165,-37),Vector2(178,-22),Vector2(159,-28),Vector2(143,-16),Vector2(126,-18),Vector2(115,-9),Vector2(90,-13)],"#44414a")
	shape(c,p,[Vector2(61,1),Vector2(77,-16),Vector2(104,-17),Vector2(114,-10),Vector2(130,-14),Vector2(145,-11),Vector2(152,-3),Vector2(180,-3),Vector2(204,2),Vector2(197,8),Vector2(52,6)],"#393640")
	var crag:Array[Vector2]=[Vector2(39,1),Vector2(43,-30),Vector2(54,-73),Vector2(76,-110),Vector2(85,-127),Vector2(99,-127),Vector2(108,-113),Vector2(126,-110),Vector2(138,-91),Vector2(151,-86),Vector2(175,-56),Vector2(182,-37),Vector2(199,-17),Vector2(202,0),Vector2(191,3)]
	var geo:=PackedVector2Array()
	var uv:=PackedVector2Array()
	for q:Vector2 in crag:
		geo.append(p+q)
		uv.append(Vector2(536. - ROCHE_ORIGINE.x + (q.x - 39.) * .61, 564. - ROCHE_ORIGINE.y + (q.y + 127.) * 1.15) / ROCHE.get_size())
	c.draw_polygon(geo,PackedColorArray([Color(1.59,1.31,1.34,.73)]),uv,ROCHE)
	var cracks:Array[Vector2]=[Vector2(81,-118),Vector2(95,-87),Vector2(117,-80),Vector2(64,-73),Vector2(82,-54),Vector2(54,-32),Vector2(128,-45),Vector2(152,-32),Vector2(92,-20),Vector2(176,-18)]
	for q:Vector2 in cracks:
		segment(c,p,q,q+Vector2(9,-3),"#6c5a5c",1.)
		segment(c,p,q+Vector2(0,2),q+Vector2(13,-2),"#272833",2.)
		segment(c,p,q+Vector2(13,-2),q+Vector2(21,3),"#2c2936",1.)
	var rock_inks:Array[String]=["#57515d","#60515a","#3e3b48","#65565c","#4e4955","#5a4b54"]
	for i:int in range(112):
		var x:float=47.+float((i*71)%150)
		var max_height:=74.+x*.53 if x<83. else 132.-(x-83.)*.95
		var y:float=-float((i*47)%120)
		if y>-3. or y< -max_height+9. or (y<-75. and x<62.): continue
		var hi:float=1.+float(i%15==0)
		rect(c,p,x,y,1+float((i*7)%4),hi,rock_inks[i%6])
	for i:int in range(77):
		var x:float=57.+float((i*37)%148)
		var y:float=-float((i*17)%10)
		var moss:Array[String]=["#42473d","#535147","#5d5849","#353a38"]
		rect(c,p,x,y,2+(i%4),1,moss[i%4])

static func booth(c: Object,p:Vector2) -> void:
	# Guérite en bois assise sur un socle en moellons, attachée au montant gauche.
	shape(c,p,[Vector2(-138,-3),Vector2(-138,-17),Vector2(-127,-22),Vector2(-57,-23),Vector2(-40,-20),Vector2(-38,1),Vector2(-127,5)],"#3a2f3c")
	shape(c,p,[Vector2(-135,0),Vector2(-132,-18),Vector2(-55,-20),Vector2(-45,-16),Vector2(-45,0)],"#655159")
	shape(c,p,[Vector2(-128,-22),Vector2(-128,-69),Vector2(-104,-87),Vector2(-67,-82),Vector2(-51,-67),Vector2(-49,-22)],"#3a2b36")
	for i:int in range(11):
		var x:float=-127.+float(i)*7.
		var y:float=-70.-float(mini(i,10-i)*2)
		var plank:Array[String]=["#685045","#72564a","#56413c","#755446","#5f4842"]
		rect(c,p,x,y,6.,-23.-y,plank[i%5])
		rect(c,p,x+1,y+1,1,-24.-y,"#3d2c32")
		for v:int in range(7):
			var yy:float=y+float((v*19+i*7)%int(-27-y))+2.
			rect(c,p,x+2+float(v%3),yy,1,1+v%3,"#876355" if v%4==0 else "#533c38")
	for y:float in [-17.,-11.,-5.]:
		for i:int in range(12):
			var x:float=-132.+i*7.0+(int(-y)%4)
			var stones:Array[String]=["#81665d","#6c535b","#766064","#56444f"]
			rect(c,p,x,y,6,4,stones[(i+int(-y))%4])
			rect(c,p,x,y,4,1,"#806764")
			rect(c,p,x+2,y+2,2,1,"#52424f")
	for x:float in [-129.,-108.,-71.,-55.]:
		segment(c,p,Vector2(x,-70),Vector2(x+1,-22),"#342832",5.)
		segment(c,p,Vector2(x-1,-65),Vector2(x,-23),"#95705b",1.)
	segment(c,p,Vector2(-130,-24),Vector2(-49,-24),"#362932",5.)
	segment(c,p,Vector2(-130,-26),Vector2(-49,-26),"#986e59",1.)
	segment(c,p,Vector2(-54,-61),Vector2(-72,-29),"#382a33",4.)
	segment(c,p,Vector2(-55,-58),Vector2(-71,-29),"#8c6451",1.)
	# Fenêtre, volets et rebord chauffé par la lampe intérieure.
	rect(c,p,-103,-62,26,23,"#362533")
	rect(c,p,-101,-59,22,18,"#966246")
	rect(c,p,-98,-56,16,13,"#604044")
	rect(c,p,-96,-55,12,10,"#ad6a48")
	rect(c,p,-94,-54,8,7,"#da9258")
	rect(c,p,-90,-56,2,13,"#49323a")
	rect(c,p,-98,-51,16,1,"#674034")
	rect(c,p,-103,-41,26,3,"#b38260")
	rect(c,p,-104,-38,28,2,"#604449")
	# Tuiles usées : deux pans et un bord irrégulier plutôt qu'un triangle plat.
	shape(c,p,[Vector2(-144,-68),Vector2(-118,-85),Vector2(-101,-100),Vector2(-93,-99),Vector2(-77,-86),Vector2(-52,-75),Vector2(-45,-65),Vector2(-61,-64),Vector2(-72,-70),Vector2(-95,-77),Vector2(-139,-63)],"#2d2534")
	shape(c,p,[Vector2(-144,-68),Vector2(-119,-86),Vector2(-101,-99),Vector2(-98,-95),Vector2(-119,-78),Vector2(-134,-65)],"#836059")
	shape(c,p,[Vector2(-132,-70),Vector2(-100,-97),Vector2(-93,-98),Vector2(-79,-85),Vector2(-51,-73),Vector2(-47,-67),Vector2(-62,-66),Vector2(-73,-72),Vector2(-96,-80),Vector2(-133,-65)],"#59414a")
	for i:int in range(6):
		var x:float=-107.+i*6.
		var y:float=-94.+i*3.
		segment(c,p,Vector2(x,y),Vector2(x+23,y+11),"#44323d",2.)
		segment(c,p,Vector2(x+1,y-1),Vector2(x+19,y+8),"#7e5756")
		for k:int in range(4):
			rect(c,p,x+k*5.,y+k*2.-2.,2.,1.,"#987061" if (k+i)%4==0 else "#654a53")
	segment(c,p,Vector2(-143,-66),Vector2(-97,-98),"#a07864",1.)
	segment(c,p,Vector2(-98,-97),Vector2(-48,-68),"#8e665c",1.)
	segment(c,p,Vector2(-61,-68),Vector2(-44,-66),"#a97b67",1.)

static func pier(c: Object,p:Vector2,x:float) -> void:
	rect(c,p,x-3,-82,20,85,"#2b252f")
	rect(c,p,x,-84,15,84,"#67535b")
	rect(c,p,x+10,-84,5,84,"#443642")
	rect(c,p,x+1,-85,3,80,"#7d6467")
	for i:int in range(11):
		var y:float=-80.+i*7.0
		var split:float=3.+float(i*5%7)
		rect(c,p,x,y,15,1,"#322a39")
		rect(c,p,x+1,y+1,split,1,"#927268" if i%3==0 else "#766370")
		rect(c,p,x+split+2,y+2,1,5,"#483a46")
		rect(c,p,x+4.,y+4,3+(i%3),1,"#574856")
		rect(c,p,x+9.,y-2,2,1,"#866965")
	rect(c,p,x-4,-86,23,5,"#473745")
	rect(c,p,x-3,-88,21,3,"#97766b")
	rect(c,p,x-2,-89,19,1,"#aa826e")
	rect(c,p,x-3,-5,21,6,"#493b45")
	rect(c,p,x-2,-6,18,1,"#8d6a64")

static func door(c: Object,p:Vector2) -> void:
	# Arc maçonné à double rang, et deux vantaux dans le même encadrement.
	shape(c,p,[Vector2(-45,0),Vector2(-45,-71),Vector2(-36,-85),Vector2(-22,-94),Vector2(-8,-100),Vector2(8,-100),Vector2(25,-94),Vector2(39,-83),Vector2(45,-70),Vector2(45,0)],"#2a2330")
	shape(c,p,[Vector2(-43,-3),Vector2(-43,-72),Vector2(-35,-84),Vector2(-21,-92),Vector2(-7,-98),Vector2(8,-98),Vector2(24,-92),Vector2(37,-82),Vector2(43,-70),Vector2(43,-3)],"#745d66")
	shape(c,p,[Vector2(-40,-2),Vector2(-40,-69),Vector2(-33,-81),Vector2(-20,-88),Vector2(-7,-93),Vector2(7,-94),Vector2(22,-88),Vector2(35,-78),Vector2(39,-68),Vector2(39,-2)],"#624e59")
	shape(c,p,[Vector2(-36,-1),Vector2(-36,-68),Vector2(-29,-78),Vector2(-17,-85),Vector2(-6,-89),Vector2(7,-89),Vector2(20,-84),Vector2(33,-74),Vector2(36,-66),Vector2(36,-1)],"#251c29")
	var tops:Array[int]=[-66,-73,-77,-80,-83,-85,-87,-87,-87,-85,-83,-79,-75,-71]
	var timber:Array[String]=["#66443f","#745043","#684640","#55363b","#62403d","#7c5243","#5e3d3c"]
	for i:int in range(14):
		var x:float=-35.+float(i)*5.
		var y:float=float(tops[i])
		rect(c,p,x,y,5,-2.-y,timber[(i*3)%7])
		rect(c,p,x,y,1,-2.-y,"#3e2a36")
		rect(c,p,x+1.,y,3.,1.,"#a06c54")
		for j:int in range(11):
			var dy:float=y+2.+float((j*37+i*23)%int(-y-7))
			rect(c,p,x+1+float(j%3),dy,1.,2.+float((j*i)%4),"#936550" if j%4==0 else "#513438")
	for side:float in [-1.,1.]:
		segment(c,p,Vector2(33.*side,-7),Vector2(2.*side,-53),"#362832",7.)
		segment(c,p,Vector2(33.*side,-10),Vector2(3.*side,-54),"#8b5e4d",2.)
		segment(c,p,Vector2(32.*side,-11),Vector2(5.*side,-53),"#a17256",1.)
		for y:float in [-63.,-21.]:
			var x:float=-35. if side<0. else 10.
			rect(c,p,x,y,25,5,"#2e2836")
			rect(c,p,x+1,y,24,1,"#75616c")
			for off:float in [4.,11.,20.]:
				rect(c,p,x+off,y+2,2,2,"#9a8180")
				rect(c,p,x+off+1,y+3,1,1,"#6b545f")
	rect(c,p,-1,-86,2,84,"#271f30")
	rect(c,p,-14,-44,28,5,"#2e2535")
	rect(c,p,-12,-44,24,1,"#ae8b74")
	rect(c,p,-5,-48,10,14,"#57404a")
	rect(c,p,-4,-43,8,8,"#b18558")
	rect(c,p,-3,-42,6,1,"#deae73")
	rect(c,p,0,-40,1,3,"#422b32")
	for a:Vector2 in [Vector2(-38,-81),Vector2(-26,-90),Vector2(-12,-96),Vector2(6,-98),Vector2(21,-93),Vector2(34,-85),Vector2(42,-76)]:
		segment(c,p,a,a+Vector2(-signf(a.x)*3.,5.),"#473744")
		rect(c,p,a.x+2,a.y+1,3,1,"#a88577")
		rect(c,p,a.x+1,a.y+2,2,1,"#8d6e6e")
	pier(c,p,-51.)
	pier(c,p,36.)
	# Traverse haute et seuil incrusté, tous deux jointés aux piles.
	rect(c,p,-42,-6,84,5,"#382b3a")
	rect(c,p,-44,-1,88,3,"#3e303a")
	rect(c,p,-43,0,85,1,"#80605a")
	rect(c,p,-45,2,91,1,"#5b4950")
	for i:int in range(11): rect(c,p,-44.+i*8.,2.,3.,1.,"#75605f")

## Portail de la Forêt, partie immobile : rambarde, rocher, guérite et porte à deux vantaux (fermée).
## Bout de la rue sans porte (18/12) : la rambarde et le rocher seuls ferment la rue à droite du puits.
static func static_bout_de_rue(c: Object) -> void:
	var p := Vector2(CENTER_X, ROAD_Y)
	approach(c, p)
	rock(c, p)


static func static_foret(c: Object) -> void:
	var p := Vector2(CENTER_X, ROAD_Y)
	approach(c, p)
	rock(c, p)
	booth(c, p)
	door(c, p)


## Portail de la Forêt, partie vivante : lanterne de la guérite et deux lanternes de la porte.
static func lamps_foret(c: Object, time: float) -> void:
	var p := Vector2(CENTER_X, ROAD_Y)
	lantern(c, p, -111.0, -43.0, time)
	lantern(c, p, -48.0, -54.0, time)
	lantern(c, p, 45.0, -54.0, time + .37)


## Grille scellée des Crêtes (bout de la voie haute, entre deux maisons peintes) : fond sombre, barreaux de fer,
## traverses rivetées, cadenas, jambages de bois et arc de pierre ; mêmes teintes que la porte de la Forêt.
static func static_cretes(c: Object) -> void:
	var p := Vector2(CRETES_X, CRETES_Y)
	# Passage derrière la grille : on n'y voit que du noir bleuté (les feuillages peints restent en arrière-plan).
	rect(c, p, -11, -54, 22, 52, "#14111d")
	rect(c, p, -11, -54, 22, 3, "#0d0b13")
	for i: int in range(6):
		rect(c, p, -9.0 + float((i * 5) % 17), -30.0 + float((i * 7) % 24), 2, 1, "#2a3a34")
	# Seuil de pierre.
	rect(c, p, -14, -3, 28, 4, "#382b3a")
	rect(c, p, -14, -3, 28, 1, "#80605a")
	rect(c, p, -13, 1, 26, 1, "#5b4950")
	for i: int in range(4):
		rect(c, p, -11.0 + i * 7.0, -1.0, 3, 1, "#75605f")
	# Barreaux : fer sombre, filet de lumière chaude sur le côté gauche.
	for i: int in range(6):
		var x: float = -9.0 + float(i) * 3.6
		x = roundf(x)
		rect(c, p, x, -53, 2, 51, "#362832")
		rect(c, p, x, -53, 1, 51, "#8b5e4d")
		rect(c, p, x - 1, -55, 3, 3, "#2e2836")
		rect(c, p, x, -55, 1, 1, "#9a8180")
	# Traverses de bois cerclées de fer (haut, milieu, bas) avec rivets.
	for y: float in [-47.0, -27.0, -9.0]:
		rect(c, p, -12, y, 24, 5, "#2e2836")
		rect(c, p, -12, y, 24, 1, "#75616c")
		for off: float in [-9.0, -2.0, 6.0]:
			rect(c, p, off, y + 2, 2, 2, "#9a8180")
			rect(c, p, off + 1, y + 3, 1, 1, "#6b545f")
	# Chaîne et cadenas au milieu de la traverse centrale.
	segment(c, p, Vector2(-11, -25), Vector2(-1, -20), "#362832", 2.0)
	segment(c, p, Vector2(11, -25), Vector2(1, -20), "#362832", 2.0)
	segment(c, p, Vector2(-11, -26), Vector2(-1, -21), "#a17256", 1.0)
	rect(c, p, -3, -22, 6, 7, "#57404a")
	rect(c, p, -2, -21, 4, 5, "#b18558")
	rect(c, p, -1, -20, 2, 1, "#deae73")
	rect(c, p, 0, -18, 1, 2, "#422b32")
	rect(c, p, -2, -25, 4, 3, "#2e2535")
	rect(c, p, -1, -25, 2, 1, "#ae8b74")
	# Jambages de bois (planches claires, bague de fer) contre les murs peints.
	for side: float in [-1.0, 1.0]:
		var x0: float = -15.0 if side < 0.0 else 12.0
		rect(c, p, x0, -62, 4, 63, "#31252d")
		rect(c, p, x0 + 1, -61, 2, 61, "#745043")
		rect(c, p, x0 + 1, -61, 1, 61, "#a17256")
		rect(c, p, x0 + 3, -61, 1, 61, "#3e2a36")
		for y: float in [-52.0, -30.0, -8.0]:
			rect(c, p, x0 - 1, y, 6, 2, "#342e37")
			rect(c, p, x0 - 1, y, 2, 1, "#a4a19b")
	# Arc de pierre à claveaux, surmonté d'une clé de voûte.
	shape(c, p, [Vector2(-17, -52), Vector2(-14, -61), Vector2(-7, -67), Vector2(0, -69), Vector2(7, -67), Vector2(14, -61), Vector2(17, -52), Vector2(17, -49), Vector2(-17, -49)], "#2a2330")
	shape(c, p, [Vector2(-15, -52), Vector2(-12, -60), Vector2(-6, -65), Vector2(0, -67), Vector2(6, -65), Vector2(12, -60), Vector2(15, -52), Vector2(15, -50), Vector2(-15, -50)], "#745d66")
	shape(c, p, [Vector2(-12, -52), Vector2(-9, -58), Vector2(-5, -62), Vector2(0, -64), Vector2(5, -62), Vector2(9, -58), Vector2(12, -52)], "#624e59")
	rect(c, p, -11, -52, 22, 2, "#251c29")
	for a: Vector2 in [Vector2(-14, -55), Vector2(-10, -61), Vector2(-5, -65), Vector2(1, -66), Vector2(6, -64), Vector2(11, -60)]:
		segment(c, p, a, a + Vector2(-signf(a.x) * 1.0, 3.0), "#473744")
		rect(c, p, a.x + 1, a.y, 2, 1, "#a88577")
	rect(c, p, -2, -69, 4, 5, "#97766b")
	rect(c, p, -1, -69, 2, 1, "#aa826e")
	rect(c, p, -1, -64, 2, 1, "#473744")
	# Mousse sur le seuil et l'arc.
	for i: int in range(9):
		var moss: Array[String] = ["#42473d", "#535147", "#5d5849", "#353a38"]
		rect(c, p, -13.0 + float((i * 37) % 26), -4.0 - float((i * 17) % 3), 2 + (i % 3), 1, moss[i % 4])


## Grille des Crêtes, partie vivante : lanterne suspendue au mur de gauche.
static func lamps_cretes(c: Object, time: float) -> void:
	var p := Vector2(CRETES_X, CRETES_Y)
	segment(c, p, Vector2(-27, -57), Vector2(-27, -51), "#392b33", 1.0)
	lantern(c, p, -27.0, -45.0, time + .71)
