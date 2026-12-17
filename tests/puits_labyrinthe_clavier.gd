extends SceneTree
# Automation feeds actual key events, uses the regular Arena, HeroIntent and gates.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
var n:=0
var bad:=0
var ar: TestArena
func _initialize()->void:
	run.call_deferred()

func check(ok:bool,msg:String)->void:
	n+=1
	print(("PASS " if ok else "FAIL ")+msg)
	if not ok:bad+=1

func key(code:Key, down:bool)->void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func keys(codes:Array,down:bool)->void:
	for code:Key in codes:key(code,down)

func wait_frames(nframes:int)->void:
	for i:int in range(nframes):await physics_frame

func wait_until(condition:Callable, max_frames:int)->bool:
	for i:int in range(max_frames):
		if condition.call():return true
		await physics_frame
	return bool(condition.call())

func go(m:Variant, code:String, buttons:Array)->bool:
	keys(buttons,true)
	var ok:=await wait_until(func()->bool:return m.junction==code and m.curve==null,300)
	keys(buttons,false)
	await wait_frames(1)
	print("junction=",m.junction," target=",m.target," position=",m.feet)
	return ok

func shot(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with("--capture-dir="):
			var dir:=a.trim_prefix("--capture-dir=")
			DirAccess.make_dir_recursive_absolute(dir)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join(name+".png"))
			return

func run()->void:
	Input.use_accumulated_input=false
	ar=ARENA.instantiate()
	ar.start_encounter=SectorDefs.START
	ar.biome_mode=true
	ar.biome_rooms_enabled=true
	ar.experimental_biomes=true
	ar.net_config={"mode":"solo","save_dir":"","hero":&"sabreur","biomes":true,"biome_rooms":true,
		"net_test":true,"puits_labyrinthe_trial":true}
	root.add_child(ar)
	await wait_frames(12)
	var h:=ar.local_hero()
	h.use_device_input=true
	key(KEY_RIGHT,true)
	var near:=await wait_until(func()->bool:return h.global_position.x>=561.,85)
	check(near,"Keyboard walks from Refuge spawn to the well")
	key(KEY_SPACE,true)
	await wait_until(func()->bool:return h.global_position.x>=617. or ar.encounter==BiomeLayout.ENTRY,45)
	keys([KEY_SPACE,KEY_RIGHT],false)
	var arrived:=await wait_until(func()->bool:return ar.encounter==BiomeLayout.ENTRY,130)
	check(arrived,"Jump into Refuge well triggers actual Area passage")
	if not arrived:
		print("refuge feet=",h.global_position," intent=",h.intent.move," gates=",ar.gates.size())
		quit(1)
		return
	var m:Variant=h.get_meta(&"puits_trial_actor")
	check(await wait_until(func()->bool:return m.phase==1,160),"Falls to the basin")
	key(KEY_RIGHT,true)
	await wait_frames(52)
	key(KEY_RIGHT,false)
	check(m.phase==1 and m.feet.x<=373.,"Right wall stops keyboard movement")
	key(KEY_LEFT,true)
	await wait_frames(78)
	check(m.phase==1 and m.feet.x>=190.,"Walking left without jumping does not drop")
	key(KEY_SPACE,true)
	await wait_frames(7)
	key(KEY_SPACE,false)
	check(await wait_until(func()->bool:return m.phase==3 and m.junction=="F",150),"Space + Left reaches the bottom")
	key(KEY_LEFT,false)
	await wait_frames(1)
	check(await go(m,"A",[KEY_RIGHT]),"Mandatory bottom gallery to first junction")
	check(await go(m,"B",[KEY_RIGHT,KEY_UP]),"First junction: upper branch selected with keyboard")
	check(await go(m,"I1",[KEY_LEFT,KEY_UP]),"Calcite dead end is reachable")
	await shot("02-impasse")
	check(await go(m,"B",[KEY_RIGHT,KEY_DOWN]),"Turn around and find the same upper junction")
	check(await go(m,"E",[KEY_RIGHT,KEY_DOWN]),"Different exit leads to central junction")
	await shot("01-carrefour")
	check(await go(m,"H",[KEY_RIGHT]),"Take east gallery from the central junction")
	check(await go(m,"R",[KEY_RIGHT]),"Reach rope without changing maps")
	key(KEY_UP,true)
	check(await wait_until(func()->bool:return m.phase==5,300),"Up climbs the rope")
	key(KEY_UP,false)
	await shot("03-corde")
	key(KEY_RIGHT,true)
	check(await wait_until(func()->bool:return ar.encounter==BiomeLayout.FORET_ENTRY,95),"Cross the east edge into the real Forest room")
	key(KEY_RIGHT,false)
	await wait_frames(10)
	await shot("04-foret")
	print("PUITS_KEYBOARD_INPUT_TEST ",n-bad,"/",n)
	quit(0 if bad==0 else 1)
