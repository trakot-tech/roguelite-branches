extends RefCounted

# A foreground inlet below the road. World-space shore and drawn waves:
# no extra parallax, collision or hole through the path.
const SHOREFX := [Vector2(103,339), Vector2(141,341), Vector2(217,340), Vector2(279,344), Vector2(336,350)]
const RIPPLE := [Color("#314c61"), Color("#3c5669"), Color("#496475"), Color("#5b7080")]

static func draw_inlet(c: Node2D, art: Texture2D, left: float, t: float) -> void:
	if left > 426.0:
		return
	var o := Vector2(-left,0.0)
	# Bandes de deux pixels suivant la rive sous la rue.
	for x in range(int(left), 398, 2):
		var bank := maxf(0.0, x - 304.0)
		var top := roundf(328.0 + 2.0 * sin(x * .05) + bank * .32)
		var deep := minf(360.0, roundf(340.0 + bank * .24))
		c.draw_rect(Rect2(x - left, top, 2, deep - top), Color("#1a3043"))
		c.draw_rect(Rect2(x - left, deep, 2, 360 - deep), Color("#21394c"))
	for i in range(13):
		var wx := float(i*27-11)
		var y := 326.0 + floorf(float(i%4)*.69) + maxf(0.0, wx-258.0)*.145
		var p := o + Vector2(wx,roundf(y))
		var sample := float(193+(i*29)%109)
		c.draw_texture_rect_region(art, Rect2(p-Vector2(0,5), Vector2(30,8)), Rect2(sample,317.0,30,8),Color(.51,.57,.70))
		c.draw_line(p+Vector2(0,3),p+Vector2(11+i%6,3),Color("#354a5c"),1.0)
		if i % 2 == 0:
			c.draw_line(p+Vector2(6,4),p+Vector2(15+i%3,4),Color("#262f40"),1.0)
	for i in range(64):
		var wx := float((i*73+17)%385)
		var y := float(333+(i*13)%26)
		if y < 333.0 + maxf(0.0,wx-265.0)*.219 or wx > 385.0-maxf(0.0,359.0-y)*2.8:
			continue
		var phase := t*(1.0+float(i%7)*.14)+float(i)*1.41
		var speed := 1.0+float(i%4)*.6
		var x := roundf(wx+speed*sin(phase*.79))
		var n := 2+int(roundf(3.0+3.0*sin(phase)))
		var ink: Color = RIPPLE[i%4]
		ink.a = .25+.59*pow(.5+.5*sin(phase+2.0),2.0)
		c.draw_rect(Rect2(o+Vector2(x,y),Vector2(n,1)),ink)
	# A broken, irregular stone return joins the dark ground to the water.
	# Each rock samples the existing talus art, so this is not a flat wedge.
	for q: Vector4 in [Vector4(310,331,28,12),Vector4(334,334,30,17),Vector4(359,333,28,20),Vector4(380,337,29,25),Vector4(405,338,23,27)]:
		var p := o + Vector2(q.x,q.y)
		var source := Vector2(401.0 + fposmod(q.x, 70.0), 239.0)
		for row in range(int(q.w)):
			var inset := maxf(0.0, 5.0 - row) + maxf(0.0, row - q.w * .65)
			var start := Vector2(roundf(inset), row)
			var size := Vector2(q.z - 2.0 * start.x, 1)
			c.draw_texture_rect_region(art, Rect2(p + start, size), Rect2(source + start, size), Color(.49,.57,.72))
		c.draw_line(p+Vector2(1,q.w*.63),p+Vector2(q.z*.39,q.w-1),Color("#49616e9d"),1.0)
	# Broken edging under the bank moves, but a bright line never traces it.
	for j in range(27):
		var wx := float(j*12+4)
		var uy := 332.0 + fposmod(float(j)*1.13,3.8) + maxf(0.0,wx-260.0)*.20
		var sway := sin(t*(2.1+.1*(j%3))+j*1.76)
		var base := o+Vector2(roundf(wx+sway*1.5),roundf(uy))
		c.draw_rect(Rect2(base,Vector2(2.0+j%5,1.0)),Color(.50,.66,.72,.24+.19*sway))
	# Broken reflections, much dimmer than actual lamps; not floating sprites.
	for i in range(SHOREFX.size()):
		var p: Vector2 = SHOREFX[i]
		var phase := sin(t*(4.6+i*.37)+i*2.7)
		for j in range(4):
			var length := roundf(3.0+float(j)*1.8+1.6*sin(t*3.1+i+j))
			var x := roundf(p.x+sin(t*3.9+j*1.3+i)*3.2)
			c.draw_rect(Rect2(o+Vector2(x,p.y+j*4),Vector2(length,1)),Color(.63,.51,.36,(.22 + .16*phase)*(1.0-float(j)*.19)))
