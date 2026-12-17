extends Node2D
## Coupe du 17/12 : une seule salle et 16 liens physiques. Pilote solo sans écriture.
const TAILLE := preload("res://art/decor/puits_labyrinthe/puits_taille_v2.webp")
const FLAG: String = "puits_labyrinthe_trial"
const OUT: StringName = &"puits_corde_foret"
const F := Vector2(230,927)
const POOL := Vector2(320,510)
const TOP := Vector2(1860,-28)
const BASE := Vector2(1860,373)
const EXIT := Vector2(1940,-28)
const POINTS := {
	"F":Vector2(230,927),"A":Vector2(480,847),"B":Vector2(745,518),"C":Vector2(745,821),
	"D":Vector2(1125,358),"E":Vector2(1125,610),"G":Vector2(1125,802),"H":Vector2(1680,480),
	"I1":Vector2(520,297),"I2":Vector2(620,913),"I3":Vector2(1330,906),"R":Vector2(1860,373),
}
const EDGES := [
	["F","A",[Vector2(310,927),Vector2(350,927),Vector2(435,847)]],
	["A","B",[Vector2(515,800),Vector2(560,748),Vector2(609,748),Vector2(663,669),Vector2(702,589)]],
	["A","C",[Vector2(560,847),Vector2(656,847),Vector2(681,821)]],
	["B","D",[Vector2(824,456),Vector2(865,431),Vector2(935,431),Vector2(1008,387),Vector2(1055,358)]],
	["B","E",[Vector2(815,551),Vector2(878,578),Vector2(966,578),Vector2(1039,610)]],
	["C","E",[Vector2(812,776),Vector2(858,738),Vector2(910,738),Vector2(973,654),Vector2(1044,655)]],
	["C","G",[Vector2(825,821),Vector2(961,821),Vector2(1020,802)]],
	["D","E",[Vector2(1175,402),Vector2(1248,460),Vector2(1270,500),Vector2(1211,564)]],
	["D","H",[Vector2(1290,358),Vector2(1350,358),Vector2(1435,397),Vector2(1510,397),Vector2(1602,448)]],
	["E","G",[Vector2(1193,658),Vector2(1254,699),Vector2(1243,733),Vector2(1183,774)]],
	["E","H",[Vector2(1352,610),Vector2(1442,580),Vector2(1493,580),Vector2(1590,515)]],
	["G","H",[Vector2(1233,770),Vector2(1314,770),Vector2(1401,717),Vector2(1515,630),Vector2(1594,577),Vector2(1636,538)]],
	["H","R",[Vector2(1730,449),Vector2(1788,400),Vector2(1831,373)]],
	["B","I1",[Vector2(693,462),Vector2(649,412),Vector2(614,412),Vector2(564,330),Vector2(547,297)]],
	["C","I2",[Vector2(712,862),Vector2(664,913)]],
	["G","I3",[Vector2(1177,838),Vector2(1228,880),Vector2(1310,860),Vector2(1358,889),Vector2(1362,941),Vector2(1328,965)]],
]
const DROP := [Vector2(190,510),Vector2(150,520),Vector2(110,602),Vector2(116,710),Vector2(145,827),Vector2(184,891),F]
const SKY_SHAFT := [Vector2(320,-655),Vector2(321,-280),Vector2(313,90),Vector2(320,475),POOL]
var feet := Vector2(320,-650)
var phase := 0  # chute haute, vasque, faille gauche, galeries, corde, lisière
var velocity_y := 0.
var jump_y := 0.
var jump_v := 0.
var junction := "F"
var entered_from := ""
var decision_delay := 0.
var target := ""
var curve: Curve2D
var along := 0.
var forward := Vector2.RIGHT
var paths: Array[PackedVector2Array] = []
var former_axis := 0
var ripple := 0.
var glass := 0.
var reached_bottom := false
var reached_exit := false
var junction_trace: Array[String] = []

static func def(forest: StringName) -> Dictionary:
	return {
		"title":"Les Puits", "kind":"room", "route":"", "width":2136., "height":1770., "top":-730., "bottom":1040.,
		"tint":Color("#242b3e"),"entries":{"arrival":Vector2(320,-650)},
		"gates":[{"id":OUT,"rect":Rect2(1925,-94,165,83),"to":forest,"entry":"arrival",
			"requires_clear":false,"label":"Vers la Forêt","physical_trial":true}],
		"solid":[],"platforms":[],"hazards":[],"fragile":[],"grunts":[],"dummies":[],"lanceurs":[],
		"trouvailles":[],"sources":[],"boss":null,"puits_trial_map":true,
		"room_terrain":{"p":"site:puits_tresse","v":1,"c":1},
	}

static func edge_points(e: Array, from: String="") -> PackedVector2Array:
	var pts:=PackedVector2Array([POINTS[e[0]]])
	for p: Vector2 in e[2]:pts.append(p)
	pts.append(POINTS[e[1]])
	if from==e[1]:pts.reverse()
	return pts

func _ready() -> void:
	z_index=-1
	for e: Array in EDGES:paths.append(edge_points(e))
	queue_redraw()

func select_edge(aim:Vector2) -> void:
	var chosen:Array=[]
	var score:float=-INF
	for e:Array in EDGES:
		if junction!=e[0] and junction!=e[1]:continue
		var candidate: String=e[1] if junction==e[0] else e[0]
		var pts:=edge_points(e,junction)
		var heading:=(pts[1]-pts[0]).normalized()
		var value:=heading.dot(aim)
		# Without a new direction, favour onward travel over repeating the same segment.
		if candidate==entered_from and value<.91:value-=.35
		if value>score and value>.16:
			score=value
			chosen=e
	if not chosen.is_empty():take_edge(chosen)

func take_edge(e:Array) -> void:
	var pts:=edge_points(e,junction)
	curve=Curve2D.new()
	curve.bake_interval=3.
	for p:Vector2 in pts:curve.add_point(p)
	along=0.
	target=e[1] if junction==e[0] else e[0]
	forward=(pts[1]-pts[0]).normalized()

func tick(dt:float,axis:float,vertical:float,jump:bool) -> void:
	glass+=dt
	decision_delay=maxf(0.,decision_delay-dt)
	ripple=maxf(0.,ripple-dt)
	if phase==0:
		velocity_y=minf(790.,velocity_y+780.*dt)
		feet.x=clampf(feet.x+axis*24.*dt,305.,339.)
		feet.y=minf(POOL.y,feet.y+velocity_y*dt)
		if feet.y>=POOL.y:
			velocity_y=0.
			phase=1
			ripple=.7
	elif phase==1:
		if jump and is_zero_approx(jump_y):jump_v=-246.
		feet.x=clampf(feet.x+axis*164.*dt,185. if jump_v!=0. else 192.,373.)
		tick_jump(dt)
		if feet.x<190. and jump_y<-.1:
			phase=2
			curve=Curve2D.new()
			curve.add_point(feet+Vector2(0.,jump_y))
			for i:int in range(1,DROP.size()):curve.add_point(DROP[i])
			along=0.
			jump_v=0.
			jump_y=0.
	elif phase==2:
		velocity_y=minf(620.,velocity_y+530.*dt)
		along=minf(curve.get_baked_length(),along+(155.+velocity_y)*dt)
		feet=curve.sample_baked(along)
		if along>=curve.get_baked_length():
			feet=F
			reached_bottom=true
			phase=3
			curve=null
			junction_trace.append("F")
	elif phase==3:
		if junction=="R" and curve==null and vertical<-.4:
			jump_y=0.
			jump_v=0.
			phase=4
			return
		var aim:=Vector2(axis,vertical)
		if aim.length()>.3:
			aim=aim.normalized()
			if curve==null and decision_delay<=0.:select_edge(aim)
			if curve!=null:
				var sgn:=1.
				# At an actual reversal, backtrack on this same physical edge. A lacet
				# does not flip the route simply because its interior bends west.
				if aim.dot(forward)<-.72:sgn=-1.
				var length:=curve.get_baked_length()
				along=clampf(along+dt*186.*sgn,0.,length)
				feet=curve.sample_baked(along)
				if along>=length:
					entered_from=junction
					junction=target
					junction_trace.append(junction)
					curve=null
					decision_delay=.10
				elif along<=0. and sgn<0.:
					entered_from=target
					curve=null
					decision_delay=.10
		if jump and is_zero_approx(jump_y):jump_v=-211.
		tick_jump(dt)
	elif phase==4:
		if vertical>.4 and feet.y>=BASE.y:
			phase=3
			return
		feet.y=clampf(feet.y+vertical*151.*dt,TOP.y,BASE.y)
		if feet.y<=TOP.y:phase=5
	elif phase==5:
		feet.x=clampf(feet.x+axis*157.*dt,TOP.x,2070.)
		reached_exit=reached_bottom and feet.x>=EXIT.x
	queue_redraw()

func tick_jump(dt:float) -> void:
	if jump_y<0. or jump_v<0.:
		jump_v+=690.*dt
		jump_y=minf(0.,jump_y+jump_v*dt)
		if jump_y==0.:jump_v=0.

func move_native(hero: CharacterBody2D, dt:float, axis:float, vertical:float, jump:bool) -> void:
	var before:=hero.global_position
	tick(dt,axis,vertical,jump)
	hero.global_position=feet+Vector2(0.,jump_y)
	hero.velocity=(hero.global_position-before)/maxf(dt,.001)
	if absf(axis)>.1:hero.set("facing",signf(axis))

func _draw() -> void:
	var vp:=get_viewport_rect()
	var center:=get_viewport().get_camera_2d().get_screen_center_position() if get_viewport().get_camera_2d()!=null else feet
	var current_camera:=get_viewport().get_camera_2d()
	var coverage:=vp.size/current_camera.zoom if current_camera!=null else vp.size
	var region:=Rect2(center-coverage*.5-Vector2(40,40),coverage+Vector2(80,80))
	draw_rect(region,Color("#263043"))
	# Décor cuit à partir du même tracé que les appuis du pilote.
	draw_texture(TAILLE,Vector2(-75.,-795.))
	draw_colored_polygon(PackedVector2Array([Vector2(270,508),Vector2(285,503),Vector2(306,504),
		Vector2(334,502),Vector2(355,506),Vector2(364,509),Vector2(351,513),Vector2(285,513)]),
		Color("#345465"))
	for j:int in range(13):
		var wx:=274.+fposmod(float(j*17)+glass*(6.+float(j%3)),82.)
		draw_rect(Rect2(roundf(wx),506.+float(j%4),float(4+j%6),1.),
			Color(.47,.67,.71,.18+.07*sin(glass*2.+j)))
	if ripple>0.:draw_arc(POOL,maxf(3.,48.*(.7-ripple)),0.,TAU,20,Color(.62,.85,.96,ripple),1.)
	draw_line(TOP-Vector2(0.,27.),BASE,Color("#8b6446"),3.)
	draw_line(TOP-Vector2(1.,27.),BASE-Vector2(1.,0),Color("#c79a5a"),1.)
	for i:int in range(60):
		var y:float=TOP.y+float(i)*10.
		if y>=region.position.y and y<minf(region.end.y,BASE.y):draw_line(Vector2(TOP.x-2,y),Vector2(TOP.x+2,y-2.),Color("#67503d"),1.)
	for probe:Vector2 in [Vector2(355,377),Vector2(148,754),Vector2(976,554)]:
		if not region.grow(45.).has_point(probe):continue
		var falling:=fposmod(glass*.67+probe.x*.019,1.)
		var ph:=falling*falling
		var shade:=.38*minf(1.,8.*(1.-falling))
		draw_rect(Rect2(roundf(probe.x),roundf(probe.y+ph*31.),1.,2.+floorf(ph*2.)),
			Color(.54,.77,.78,shade))
	for raw:Vector2 in [Vector2(465,812),Vector2(727,484),Vector2(1106,568),
		Vector2(1115,772),Vector2(1664,450),Vector2(1840,349)]:
		var p:Vector2=raw
		if not region.grow(40.).has_point(p):continue
		var flick:float=.77+.10*sin(glass*8.6+p.x)+.05*sin(glass*14.1)
		draw_line(p-Vector2(12.,15.),p-Vector2(1.,11.),Color("#493b39"),3.)
		draw_line(p-Vector2(1.,11.),p+Vector2(1.,-2.),Color("#786250"),1.)
		draw_circle(p,13.,Color(.92,.56,.27,.035*flick))
		draw_rect(Rect2(p-Vector2(3,3),Vector2(7,7)),Color("#433437"))
		draw_rect(Rect2(p-Vector2(2,1),Vector2(4,4)),Color("#d18a4d"))
		draw_rect(Rect2(p-Vector2(0,2.+floorf(flick)),Vector2(2,4)),Color("#ffdb91"))
