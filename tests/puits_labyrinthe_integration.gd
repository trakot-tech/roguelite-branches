extends SceneTree

const ARENA := preload("res://scenes/arena/test_arena.tscn")
var errors:=0
var count:=0
func _initialize()->void:
	exercise.call_deferred()

func check(ok:bool,msg:String)->void:
	count+=1
	if not ok:
		errors+=1
		push_error(msg)

func move_edge(m:Variant, a:String,b:String)->bool:
	for e:Array in m.EDGES:
		if (e[0]==a and e[1]==b) or (e[1]==a and e[0]==b):
			m.take_edge(e)
			for i:int in range(600):
				var v:Vector2=m.forward
				m.tick(1./60.,v.x,v.y,false)
				if m.junction==b and m.curve==null:return true
	return false

func exercise()->void:
	var arena:TestArena = ARENA.instantiate()
	arena.start_encounter=SectorDefs.START
	arena.biome_mode=true
	arena.biome_rooms_enabled=true
	arena.experimental_biomes=true
	arena.net_config={"mode":"solo","save_dir":"","hero":&"sabreur","biomes":true,"biome_rooms":true,
		"net_test":true,"puits_labyrinthe_trial":true}
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	var hero:=arena.local_hero()
	hero.use_device_input=false
	check(arena.gate_by_id(&"exit_b")==null and arena.gate_by_id(&"exit_c")==null,"Only the physical well starts the trial")
	var g:=arena.gate_by_id(&"exit_a")
	check(is_instance_valid(g) and g.data.get("physical_trial",false),"Well uses the live Arena passage")
	if not is_instance_valid(g):quit(1);return
	hero.global_position=g.data["rect"].get_center()
	arena._process_gates(1./60.)
	check(arena.encounter==BiomeLayout.ENTRY and hero.has_meta(&"puits_trial_actor"),"Refuge -> continuous Puits through Arena")
	if not hero.has_meta(&"puits_trial_actor"):quit(1);return
	var m:Variant=hero.get_meta(&"puits_trial_actor")
	hero.health.hp=37
	for i:int in range(155):m.tick(1./60.,1.,0.,false)
	check(m.phase==1 and m.feet.x<=373. and not m.reached_bottom,"Water landing and solid right bank")
	for i:int in range(100):m.tick(1./60.,-1.,0.,false)
	check(m.phase==1 and m.feet.x>=190.,"A left walk alone cannot start the descent")
	for i:int in range(240):m.tick(1./60.,-1.,0.,i==0)
	check(m.phase==3 and m.junction=="F" and m.reached_bottom,"Left drop reaches mandatory bottom")
	var itinerary:=["F","A","B","I1","B","E","C","I2","C","G","I3","G","E","D","H","R"]
	for i:int in range(1,itinerary.size()):
		check(move_edge(m,itinerary[i-1],itinerary[i]),"Travel "+itinerary[i-1]+" → "+itinerary[i])
	if not OS.get_cmdline_user_args().is_empty() and DisplayServer.get_name()!="headless":
		var out:=OS.get_cmdline_user_args()[0].trim_prefix("--capture=")
		if out.is_absolute_path():
			var cam:=arena.camera
			arena.hud.visible=false
			cam.position_smoothing_enabled=false
			cam.enabled=false
			var overview:=Camera2D.new()
			root.add_child(overview)
			overview.position=Vector2(1030,145)
			overview.zoom=Vector2.ONE*.185
			overview.make_current()
			hero.position=Vector2(1125,720)
			# Actual game viewport and art, pulled back for the requested map.
			await process_frame
			await RenderingServer.frame_post_draw
			get_root().get_texture().get_image().save_png(out)
			overview.queue_free()
	for i:int in range(280):m.tick(1./60.,1. if i>245 else 0.,-1.,false)
	check(m.reached_exit and m.feet.x>1900.,"Rope physically reaches the eastern border")
	g=arena.gate_by_id(&"puits_corde_foret")
	check(is_instance_valid(g),"Physical Forest border exists")
	if is_instance_valid(g) and m.reached_exit:
		hero.global_position=m.feet
		arena._process_gates(1./60.)
	check(arena.encounter==BiomeLayout.FORET_ENTRY and not hero.has_meta(&"puits_trial_actor") and hero.health.hp==37,
		"Real Forest entry loaded with native hero and conserved HP")
	check(not arena.can_travel_world_map(BiomeLayout.FINAL_ROOM),"Trial cannot teleport from pause")
	var return_gate:=arena.gate_by_id(&"bois_bordure")
	check(is_instance_valid(return_gate) and return_gate.data["to"]==SectorDefs.START,"Forest left border returns directly to Refuge")
	if is_instance_valid(return_gate):
		hero.global_position=return_gate.data["rect"].get_center()
		arena._process_gates(1./60.)
	check(arena.encounter==SectorDefs.START,"Actual Forest-to-Refuge reload")
	print("PUITS_MAIN_ARENA_TEST ",count-errors,"/",count)
	quit(0 if errors==0 else 1)
