extends SceneTree
## Exercise the same session twice, including the shared camera, sun and menu.
## Run with a window to check the actual screen pass underneath the card draft.
const LENS = preload("res://scenes/frontier_lens.gd")
const LIGHT = preload("res://scenes/frontier_light.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	if not ok:
		failures+=1
		push_error(why)

func _frame(label: String) -> Image:
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not dir.is_empty():
		_check(image.save_png(dir.path_join("frontier-"+label+".png"))==OK,"save "+label)
	return image

func _detail(image: Image) -> float:
	var contrast:=0.0
	for x in range(18,image.get_width()-20,7):
		for y in range(16,image.get_height()-18,7):
			contrast+=absf(image.get_pixel(x,y).get_luminance()-image.get_pixel(x+2,y).get_luminance())
	return contrast

func _run() -> void:
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	var sun: DirectionalLight3D=host.sun
	var env: Environment=host.viewport_lighting.environment
	var saved:={}
	for field in LIGHT.SUN_FIELDS: saved[field]=sun.get(field)
	for field in LIGHT.SKY_FIELDS: saved[field]=env.get(field)
	var far: float=host.cam.far
	LENS.quality=LENS.Quality.CINEMA
	host._open_live()
	var g: Node3D=host.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var light: RefCounted=g.arcade_horde.lighting
	var count:=g.get_child_count()
	_check(sun.directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL and host.cam.far<far,"default overhead shadow pass")
	var graphical:=DisplayServer.get_name()!="headless"
	for t in [0.,48.,96.,149.,LIGHT.PERIOD]:
		g.now=t
		g._update_view(.016,true)
		if t==0. or t==LIGHT.PERIOD:
			_check(is_equal_approx(env.ambient_light_energy,.66) and light.night==0.,"daylight wrap")
		elif t==96.:
			_check(is_equal_approx(env.ambient_light_energy,.48) and light.night==1.,"moonlight")
			_check(light.sky.get_shader_parameter("night_amount")==1.,"sky clock")
		else:
			_check(light.sunset>.7 and sun.light_color.r>sun.light_color.b,"horizon light")
		_check(g.get_child_count()==count,"new nodes on lighting tick")
		if graphical and t<LIGHT.PERIOD: await _frame(str(int(t)))
	var pitch:float=g.pitch
	g.pitch=.18
	g.distance=g.MAX_DISTANCE
	g._update_view(.016,true)
	var depth:float=-g.cam.to_local(g.actor.global_position).z
	_check(env.fog_depth_begin>depth+17.9,"fog covered the hero at shallow pitch")
	_check(is_equal_approx(env.fog_depth_end-env.fog_depth_begin,saved.fog_depth_end-saved.fog_depth_begin),"fog fade changed")
	if graphical and OS.has_environment("EMBERWATCH_CAPTURE_DIR"): await _frame("shallow")
	g._toggle_camera()
	g._update_view(.016,true)
	_check(is_equal_approx(host.cam.far,far),"far plane in perspective view")
	_check(env.fog_depth_begin==saved.fog_depth_begin and env.fog_depth_end==saved.fog_depth_end,"perspective fog")
	g._toggle_camera()
	g.pitch=pitch
	g.distance=g.DEFAULT_DISTANCE
	g._update_view(.016,true)
	if graphical:
		g.canvas.hide()
		var scene:=await _frame("scene")
		g.experience._credit(g.experience.required())
		g.experience.overlay.present()
		_check(paused,"draft must stop combat")
		g.lens._process(.25)
		var behind:=await _frame("blur")
		_check(g.lens.focus==1.0 and _detail(behind)<_detail(scene)*.65,"blur behind draft")
		g.canvas.show()
		await _frame("draft")
		LENS.quality=LENS.Quality.CLEAR
		await process_frame
		await process_frame
		_check(g.lens.visible and g.lens.focus==0.0,"clear setting while paused")
		LENS.quality=LENS.Quality.OFF
		await process_frame
		await process_frame
		_check(not g.lens.visible,"disable the entire pass")
		_check(g.now==LIGHT.PERIOD,"clock advanced through pause")
		paused=false
	host._leave_live()
	for field in LIGHT.SUN_FIELDS: _check(is_same_approx(sun.get(field),saved[field]),"sun restore "+str(field))
	for field in LIGHT.SKY_FIELDS: _check(env.get(field)==saved[field],"world restore "+str(field))
	_check(is_equal_approx(host.cam.far,far),"menu camera")
	await process_frame
	host._open_live()
	_check(host.session.arcade_horde.lighting.night==0.0,"new session starts in daylight")
	host._leave_live()
	await process_frame
	await host.menu.stop_music_for_exit()
	host.queue_free()
	await process_frame
	print("FRONTIER LIGHT graphical=",graphical," failures=",failures)
	quit(1 if failures>0 else 0)

func is_same_approx(a: Variant,b: Variant) -> bool:
	if a is Vector3: return a.is_equal_approx(b)
	return a==b
