extends RefCounted

const GLOW: Texture2D = preload("res://art/refuge/ambiance_glow.png")
const LIGHTS := [
	Vector3(137,145,0), Vector3(265,148,0), Vector3(320,144,1),
	Vector3(457,140,1), Vector3(526,136,1), Vector3(621,147,0),
	Vector3(703,246,1), Vector3(742,285,2), Vector3(801,264,4),
	Vector3(888,243,1), Vector3(1018,238,1), Vector3(1056,217,1),
	Vector3(1118,246,0), Vector3(1197,244,1), Vector3(1303,229,1),
	Vector3(1312,297,-1), Vector3(1437,183,0), Vector3(1426,251,0), Vector3(1496,248,1),
	Vector3(806,182,0), Vector3(880,180,0), Vector3(1026,185,0),
	Vector3(1159,164,0), Vector3(1493,187,0), Vector3(1530,248,0)
]
const CHIMNEYS := [Vector2(123,63),Vector2(250,66),Vector2(790,93),Vector2(1102,105),Vector2(1284,136),Vector2(1394,108)]
const LEAF_ORIGINS := [Vector2(203,158), Vector2(365,116), Vector2(405,36), Vector2(442,59), Vector2(598,161), Vector2(1552,252)]
const NOISE := [.15, .41, .70, .31, .87, .56, .26, .64, .48, .91, .53, .24, .58, .36, .76, .46, .22]

static func light_pulse(t: float, seed: int) -> float:
	var f := t * (4.1 + float(seed % 4) * .55) + seed * 1.27
	var i := floori(f)
	var a: float = NOISE[posmod(i + seed * 3, NOISE.size())]
	var b: float = NOISE[posmod(i + seed * 3 + 1, NOISE.size())]
	return lerpf(a, b, smoothstep(0.0,1.0, fposmod(f,1.0)))

static func draw_painted_ambiance(c: Node2D, left: float, t: float, in_daylight: bool = false) -> void:
	for i in range(LIGHTS.size()):
		var mark: Vector3 = LIGHTS[i]
		if mark.z < 0 or (in_daylight and mark.z < 2):
			continue
		var p := Vector2(mark.x-left, mark.y)
		if p.x < -44.0 or p.x > 684.0:
			continue
		var slow := .5 + .5 * sin(t * (6.2 + .49*(i%4)) + float(i) * 2.37 + .31 * sin(t*2.9 + float(i)))
		var strength := clampf(.77*slow + .23*light_pulse(t*.9,i),0.,1.)
		var glow := (.23 + .77*strength) if mark.z > 0 else (.56 + .18*strength)
		c.draw_texture_rect_region(GLOW, Rect2(p - Vector2(44,42), Vector2(88,84)), Rect2(Vector2((i % 5) * 88, floori(i / 5.0) * 84),Vector2(88,84)), Color(1.0,1.0,1.0,glow))
		if mark.z == 1 or mark.z == 2:
			draw_flame(c,p,t,i,strength,mark.z == 2)
		if mark.z == 4:
			draw_flame(c,p+Vector2(-3,4),t,i,strength,true)
			draw_flame(c,p+Vector2(4,4),t,i+7,light_pulse(t,i+7),false)
		if mark.z >= 2:
			draw_embers(c,p,t,i)
		if mark.z == 2:
			for j in range(3):
				var spark := roundf(11.0 * sin(float(j) * 4.1 + i))
				box(c,p,Vector2(spark, 12+j*2),Vector2(2+j,1),"#554138")
				c.draw_rect(Rect2(p+Vector2(spark,12+j*2),Vector2(2+j,1)), Color(1.0,.62,.27,.25 * strength))
	# Slow only plume advection and gusts, not the lanterns, rainwater or camera.
	var smoke_time := t * .58
	for i in range(CHIMNEYS.size()):
		var p: Vector2 = CHIMNEYS[i] - Vector2(left,0)
		if p.x < -65.0 or p.x > 648.0:
			continue
		var draught := sin(smoke_time*2.7+i*2.1)
		c.draw_rect(Rect2(p+Vector2(-1,-2),Vector2(3,3)),Color(.63,.65,.75,.44+.06*draught))
		c.draw_rect(Rect2(p+Vector2(0,-5),Vector2(4,4)),Color(.72,.72,.81,.39+.08*draught))
		var rise := 54.0 + 1.8*float(i % 3)
		var drift := 58.0 + 5.0*float(i % 3)
		for j in range(12):
			var age := fposmod(smoke_time * (.60 + .017 * i) + .083333 * j + .17*i, 1.0)
			var birth := smoke_time - age/(.60 + .017*i)
			var gust := 8.0*sin(birth*3.1+i*2.0) + 4.0*sin(birth*5.7+i*.7)
			var curl := sin(age*8.0+i+j*.4)*age*3.5
			var q := p + Vector2(roundf(1.0+pow(age,1.42)*(drift+gust)+curl), roundf(-2.0-age*rise+sin(age*6.2+i)*age*3.4))
			var w := 5+floori(age*(20.0+3.0*sin(j*2.2+i)))
			var h := 4+floori(age*12.0)
			var a := lerpf(.53,.19,age)*smoothstep(0.0,.10,age)*(1.0-smoothstep(.70,1.0,age))
			var body := Color(.60,.62,.75,a)
			var rim := Color(.79,.77,.85,a*.54)
			c.draw_rect(Rect2(q, Vector2(w - 1, h)), body)
			c.draw_rect(Rect2(q + Vector2(-1, 1), Vector2(1, h - 2)), body)
			c.draw_line(q+Vector2(1,0),q+Vector2(w-3,0),rim,1.0)
			c.draw_line(q+Vector2(3,1),q+Vector2(w-3,1),Color(rim,.65*rim.a),1.0)

	for i in range(LEAF_ORIGINS.size()):
		var age := fposmod(t*.14+i*.239,1.0)
		if age > .72:
			continue
		var p: Vector2 = LEAF_ORIGINS[i] + Vector2(roundf(-left+age*39.0+3*sin(age*12.0+i)),roundf(age*49.0))
		var opacity := sin(PI*age/.72)*.75
		c.draw_rect(Rect2(p,Vector2(2,1)),Color(.75,.49,.30,opacity))
		c.draw_rect(Rect2(p+Vector2(roundf(sin(age*23)),1),Vector2.ONE),Color(.46,.29,.26,opacity))
	# Weak, broken highlights in the wheel ruts; never a bright animated floor stripe.
	for i in range(9):
		var wx: float = [187.,548.,676.,758.,934.,1078.,1173.,1323.,1493.][i]
		var y := 304 + i % 4 * 2
		var a := .07 + .22 * light_pulse(t*.67, i+30)
		c.draw_line(Vector2(wx-left,y),Vector2(wx-left+2+i%4,y),Color(.93,.68,.43,a),1.0)

static func draw_flame(c: Node2D, p: Vector2, t: float, seed: int, force: float, large: bool) -> void:
	var pose := posmod(floori(t * (6.2 + seed % 4 * .37) + seed * 3.14), 7)
	var lean: int = [-2,-1,0,1,2,1,-1][pose]
	var height := 3 + roundi(4.0*force) + (2 if large else 0)
	var root := p + Vector2(0, 1)
	var width := 5 if large else 3
	var alpha := .42 + force*.57
	c.draw_rect(Rect2(root + Vector2(-floorf(width/2.0), -2),Vector2(width,2)),Color(.99,.48,.12,alpha*.77))
	c.draw_rect(Rect2(root+Vector2(-1,-height+1),Vector2(3,height-1)),Color(1.0,.64,.20,alpha))
	c.draw_rect(Rect2(root+Vector2(lean,-height),Vector2(1,2)),Color(1.0,.76,.35,alpha))
	c.draw_rect(Rect2(root+Vector2(0,-3),Vector2(1,3)),Color(1.0,.88,.60,alpha))

static func draw_embers(c: Node2D, p: Vector2, t: float, seed: int) -> void:
	for j in range(8):
		var age := fposmod(t * (.48+.036*(j%3)) + j*.137 + seed*.231,1.0)
		var drift := (4.0+j%4*2.0)*age + sin(age*7.0+j)*age*3.0
		var q := p + Vector2(roundf(drift),roundf(-5.0-age*(14.0+j%4*4.0)))
		c.draw_rect(Rect2(q,Vector2.ONE), Color(.99,.63,.30,.71*pow(1.0-age,1.4)))


static func box(c: Node2D, p: Vector2, o: Vector2, size: Vector2, color: String) -> void:
	c.draw_rect(Rect2((p+o).round(),size),Color(color))
