extends SceneTree
# Native capture: set EMBERWATCH_LIGHT_CAPTURE and omit --headless.
const ATMOSPHERE := preload("res://scenes/fort_atmosphere.gd")
const HOST := preload("res://scenes/fort.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
		printerr(reason)

func run() -> void:
	check(ATMOSPHERE.shadow_size(Vector2i(1280,720),4096)==512,"720p shadow atlas")
	check(ATMOSPHERE.shadow_size(Vector2i(2433,1369),4096)==1024,"windowed shadow atlas")
	check(ATMOSPHERE.shadow_size(Vector2i(1024,1440),4096)==1024,"portrait shadow atlas")
	check(ATMOSPHERE.shadow_size(Vector2i(3840,2160),1024)==1024,"shadow project cap")
	var host: Node3D = HOST.instantiate()
	root.add_child(host)
	await process_frame
	var output := OS.get_environment("EMBERWATCH_LIGHT_CAPTURE")
	var begin := failures.size()
	var menu_shadows: float = host.sun.shadow_opacity
	host._open_live()
	var map:String=host.session.map_id
	var game: Node3D = host.session
	game.updating = false
	game.camp_life.set_process(false)
	var light: OmniLight3D = game.camp_life.glow
	var environment: Environment = host.viewport_lighting.environment
	var initial_fill := environment.ambient_light_energy
	check(is_equal_approx(host.sun.shadow_opacity,.79),map+": wrong daylight shadows")
	var sky := game.terrain.find_child("Clearing*sky", true, false) as MeshInstance3D
	check(sky and sky.material_override and is_equal_approx(sky.material_override.get_shader_parameter("sunset_amount"), .34),map+": sky tint missing")
	var shadows := 0
	for source in host.find_children("*","Light3D",true,false):
		if source.shadow_enabled: shadows += 1
	check(shadows==1 and not light.shadow_enabled,map+": unexpected shadow passes")
	check(environment.fog_enabled and environment.fog_mode==Environment.FOG_MODE_DEPTH and environment.fog_depth_begin>=44.0,map+": atmospheric fog invades clearing")
	var nodelimit: int = game.camp_life.get_child_count()
	var daylight := 0.0
	var mist := 0.0
	var day_range := 0.0
	for darkness in [0.0,.5,1.0,0.0]:
		# Probe the renderer with controlled ambient light, without advancing combat.
		environment.ambient_light_energy=lerpf(.66,.48,darkness)
		host.viewport_lighting._process(0.0)
		game.camp_life.clock=.57
		game.camp_life._process(0.0)
		if darkness==0.0 and daylight==0.0:
			daylight=light.light_energy
			day_range=light.omni_range
			mist=environment.fog_density
		elif darkness>0.0:
			check(light.light_energy>daylight and light.omni_range>day_range,map+": fire unchanged in darkness")
			check(environment.fog_density>mist and environment.fog_density<.43,map+": mist changed incorrectly")
		else:
			check(is_equal_approx(light.light_energy,daylight) and is_equal_approx(light.omni_range,day_range) and is_equal_approx(mist,environment.fog_density),map+": daylight state not restored")
	check(game.camp_life.get_child_count()==nodelimit and nodelimit==2,map+": lighting allocates new effect nodes")
	environment.ambient_light_energy = initial_fill
	host.viewport_lighting._process(0.0)
	if DisplayServer.get_name()!="headless":
		await check_orbit(game)
	if not output.is_empty() and DisplayServer.get_name()!="headless":
		await capture(host,game,map,output)
	host._leave_live()
	check(is_equal_approx(environment.ambient_light_energy,.66) and is_equal_approx(host.sun.shadow_opacity,menu_shadows),map+": menu lighting not restored")
	print("FORT_LIGHTING ",map," ok=",begin==failures.size()," shadows=",shadows," camp nodes=",nodelimit)
	await process_frame
	await host.menu.stop_music_for_exit()
	host.queue_free()
	for i in 12: await process_frame
	quit(0 if failures.is_empty() else 1)

func capture(host: Node3D, game: Node3D, map: String, output: String) -> void:
	var environment: Environment = host.viewport_lighting.environment
	var sun := host.find_children("*","DirectionalLight3D",false,false)[0] as DirectionalLight3D
	var shadow_opacity := sun.shadow_opacity
	var world_cam: Camera3D = host.cam
	var life: Node3D = game.camp_life
	var fire: Vector3 = life.global_position
	for night in [false,true]:
		if "--night-only" in OS.get_cmdline_user_args() and not night: continue
		environment.ambient_light_energy=.48 if night else .66
		environment.ambient_light_color=Color("#a8bfeb") if night else Color("#d6dfdd")
		sun.light_energy=.44 if night else .94
		sun.light_color=Color("#a6c5ff") if night else Color("#ffdfae")
		sun.rotation_degrees=Vector3(-36,-48,0) if night else Vector3(-49,-30,0)
		host.viewport_lighting._process(0.0)
		life.clock=.57
		life._process(0.0)
		for comparison in ["new","old"]:
			if comparison=="old":
				sun.shadow_opacity=1.0
				environment.fog_enabled=false
				life.glow.position=Vector3(0,.71,0)
				life.glow.omni_range=3.6
				life.glow.omni_attenuation=1.64
				life.glow.light_specular=.24
				life.glow.light_color=Color("#ffb268")
				var t: float=life.clock
				life.glow.light_energy=(.72+.17*sin(t*7.7)+.073*sin(t*17.0+.83)+.044*sin(t*4.2-1.6))*.88
			for view in ["hearth","forest"]:
				if "--hearth-only" in OS.get_cmdline_user_args() and view!="hearth": continue
				world_cam.position=fire+(Vector3(3.9,3.8,5.9) if view=="hearth" else Vector3(12.0,11.5,16.0))
				world_cam.look_at(fire+(Vector3(-.25,.78,-1.0) if view=="hearth" else Vector3(-8.0,2.4,-12.0)))
				world_cam.fov=57.0 if view=="hearth" else 61.0
				await process_frame
				await RenderingServer.frame_post_draw
				var path:=output.path_join("%s-%s-%s-%s.jpg"%[map,"night" if night else "day",comparison,view])
				check(root.get_texture().get_image().save_jpg(path,.94)==OK,map+": capture failed")
			environment.fog_enabled=true
			life.last_dark=-1.0
			sun.shadow_opacity=shadow_opacity
			life.glow.light_specular=.16

func ground_light() -> float:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var total := 0.0
	# Sample the clearing on both sides, away from the sky, fire and hero.
	for y in range(24,40):
		for x in range(8,56):
			if x>=26 and x<38: continue
			total += frame.get_pixel(x*frame.get_width()/64,y*frame.get_height()/48).get_luminance()
	return total / (16*36)

func check_orbit(game: Node3D) -> void:
	game.set_physics_process(false)
	game.set_process_unhandled_input(false)
	game.canvas.hide()
	game.position_xz = Vector2(-5,1)
	game.pitch = .256
	game.yaw = deg_to_rad(154)
	game._update_view(.016,true)
	var before := await ground_light()
	# Render the intermediate angles. Merely changing the final transform
	# cannot reproduce stale shadows from a previous camera direction.
	for step in 36:
		game.yaw = deg_to_rad(154+step*10)
		game._update_view(.016,true)
		await process_frame
	game.yaw = deg_to_rad(154)
	game._update_view(.016,true)
	var after := await ground_light()
	print("SUN ORBIT ",root.size," before=",before," after=",after)
	check(before>.1 and absf(before-after)<.012,"daylight changed on returning to the same view")
	game.canvas.show()
