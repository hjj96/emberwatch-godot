extends SceneTree
## Exercise the same movement, camera and placement paths as a live run.
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _mouse(code: MouseButton, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = code
	event.shift_pressed = shift
	event.position = root.get_visible_rect().get_center()
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var cam: Camera3D = g.cam
	var initial := cam.size
	var center: Vector2 = g.aim_pixel()
	_check(cam.projection==Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(initial,10.9),"default scale")
	_check(is_equal_approx(rad_to_deg(g.pitch),32.0),"default tilt")
	var before := cam.unproject_position(g.actor.global_position)
	var start: Vector2 = g.position_xz
	for i in 20:
		g.tick(.025,Vector2.LEFT)
		g._update_view(.025)
	_check(start.distance_to(g.position_xz)>2.0 and before.distance_to(cam.unproject_position(g.actor.global_position))<.5,"camera lost the walking hero")
	g.position_xz = Vector2(-4,7.8)
	g.yaw = .035
	g._update_view(.025,true)
	var aim: Vector2 = g.build.aim_point()
	_check(aim.distance_to(Vector2(-4,4))<.4,"central construction target")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	g._update_view(.025)
	_check(cam.size>initial and aim.distance_to(g.build.aim_point())<.01,"zoom shifted the reticle")
	_key(KEY_3)
	var selected: String = g.build.selected
	var old_rotation: float = g.build.rotation_index
	var zoom: float = g.distance
	_mouse(MOUSE_BUTTON_WHEEL_UP,true)
	_check(not selected.is_empty() and g.build.rotation_index!=old_rotation and g.distance==zoom,"wheel priority during placement")
	_key(KEY_V)
	_check(cam.projection==Camera3D.PROJECTION_PERSPECTIVE and g.build.selected==selected,"switch lost the construction preview")
	g.pitch = .45
	_key(KEY_V)
	_check(cam.projection==Camera3D.PROJECTION_ORTHOGONAL and aim.distance_to(g.build.aim_point())<.01,"return to overhead aim")
	_mouse(MOUSE_BUTTON_LEFT)
	_check(g.build.records.size()==1,"overhead placement failed")
	if g.build.records.size()==1:
		var tower: Dictionary = g.build.records.values()[0]
		_check(Vector2(tower.x,tower.z).distance_to(aim)<.4,"built away from reticle")
	_key(KEY_ESCAPE)
	_key(KEY_V)
	_check(paused and cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"camera switched through pause")
	_key(KEY_ESCAPE)
	_key(KEY_V)
	_check(is_equal_approx(g.pitch,.45),"perspective pitch not remembered")
	_key(KEY_V)
	# At the shallowest tilt and widest zoom the camera can be farther
	# away than the terrain ray's entire 22 metre sampling interval.
	g.pitch = .18
	g.distance = 11.0
	g._update_view(.025,true)
	var distant: Vector2 = g.build.aim_point(center,true)
	_check(distant.is_finite() and distant.distance_to(g.position_xz)>10.0,"shallow terrain ray")
	g.distance = 4.5
	g._update_view(.025,true)
	_check(distant.distance_to(g.build.aim_point(center,true))<.01,"ground aim changed between scale limits")
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("FRONTIER CAMERA errors=",errors)
	quit(0 if errors==0 else 1)
