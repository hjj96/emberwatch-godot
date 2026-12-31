extends SceneTree
## Exercise the same movement, camera and placement paths as a live run.
const EXPECTED_SCALE := .56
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

func _zoom_after(g: Node3D, frames: int) -> float:
	for i in frames: g._update_camera(.025,false)
	return g.cam.size

func _check_projection(g: Node3D) -> void:
	var camera: Camera3D = g.cam
	var center: Vector2 = g.aim_pixel()
	var reticle: Vector2 = g.build.aim_point()
	var ortho := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	var size := camera.size
	var fov := camera.fov
	# Compare actual screen-space positions at two depths with the original lens.
	for depth in [6., 12.]:
		var point := camera.to_global(Vector3(1.7, 1.1, -depth))
		var pixel := camera.unproject_position(point)
		if ortho: camera.size = 13.5
		else: camera.fov = 55.
		var original := camera.unproject_position(point)
		_check(pixel.distance_to(center.lerp(original, EXPECTED_SCALE)) < .01, "world scale at depth "+str(depth))
		_check(reticle.distance_to(g.build.aim_point()) < .01, "projection moved the placement ray")
		camera.size = size
		camera.fov = fov

func _check_encounter(g: Node3D, initial: float) -> void:
	# Only advance the camera. The encounter must not feed back into combat.
	var enemies: Array = g.siege.enemies
	var count := enemies.size()
	var aim: Vector2 = g.build.aim_point()
	for i in 6:
		enemies.append({"hp":10,"at":g.position_xz+Vector2(30,i)})
	_check(is_equal_approx(_zoom_after(g,10),initial),"distant spawns widened the camera")
	for i in 6: enemies[count+i].at=g.position_xz+Vector2(4,i)
	_check(_zoom_after(g,4)<initial*1.08,"threat zoom snapped on")
	var crowd := _zoom_after(g,55)
	_check(crowd>initial*1.18,"close pack did not widen the camera")
	enemies.resize(count)
	g.arcade_horde.warlord.boss={"at":g.position_xz+Vector2.UP*8.0,"hp":1000}
	var boss := _zoom_after(g,55)
	_check(boss>crowd+.5 and boss<initial*1.31,"warlord framing")
	g.arcade_horde.warlord.boss={}
	_check(aim.distance_to(g.build.aim_point())<.01,"encounter zoom shifted aim")
	_check(_zoom_after(g,10)>initial*1.12,"camera snapped in after combat")
	_check(absf(_zoom_after(g,130)-initial)<.01,"camera did not settle after combat")

func _check_volley(g: Node3D, initial: float) -> void:
	# Test a real orthographic projection while keeping enemy simulation
	# paused. The same shot must fit on screen without moving the reticle.
	var tower: Vector2 = g.position_xz + Vector2(4,0)
	var aim: Vector2 = g.position_xz + Vector2(15,0)
	var goal := Vector3(aim.x,g.ground(aim)+.8,aim.y)
	var frame := root.get_visible_rect()
	var ray: Vector2 = g.build.aim_point()
	_check(frame.has_point(g.cam.unproject_position(goal)),"15 m target should already fit in the wider view")
	var bolts: Array = g.siege.arcade_volley.bolts
	bolts.append({"from":tower,"goal":goal})
	var first := _zoom_after(g,3)
	_check(first<initial*1.1,"volley snapped to full zoom")
	var wide := _zoom_after(g,60)
	_check(wide>initial and frame.has_point(g.cam.unproject_position(goal)),"bolt target still outside frame")
	_check(ray.distance_to(g.build.aim_point())<.01,"volley moved the reticle")
	bolts.clear()
	_check(_zoom_after(g,16)>wide-.05,"camera pulsed between shots")
	g.now+=2
	_check(absf(_zoom_after(g,150)-initial)<.01,"camera did not settle after volley")
	var heavy: Array = g.siege.heavy.in_flight
	heavy.append({"src":Vector3(tower.x,2,tower.y),"aim":g.position_xz+Vector2(36,0)})
	var limit := _zoom_after(g,70)
	_check(limit>wide and limit<=initial*1.39,"extreme range made hero too small")
	# A player zooming in deliberately must retain the old close-up even
	# when an artillery shot calls for the widest view.
	var original_distance: float = g.distance
	g.distance = 4.5
	_check(absf(_zoom_after(g,40)-6.37/EXPECTED_SCALE)<.01,"manual close-up lost to automatic framing")
	_check(ray.distance_to(g.build.aim_point())<.01,"manual close-up shifted aim")
	g.distance = original_distance
	heavy.clear()
	g.now+=2
	var spells: Array = g.battle_forge.combat.pending
	spells.append({"origin":g.position_xz+Vector2(31,0),"aim":g.position_xz+Vector2(33,0)})
	_check(absf(_zoom_after(g,150)-initial)<.01,"remote fight pulled the camera")
	spells[0].origin=tower
	_check(_zoom_after(g,50)>initial*1.25,"forge projectile not framed")
	spells.clear()
	g.now+=2
	_zoom_after(g,150)
	print("VOLLEY CAMERA rest=%.2f opening=%.2f firing=%.2f limit=%.2f" % [initial,first,wide,limit])

func _check_jump(g: Node3D) -> void:
	var at_rest: float = g.cam.position.y
	var rise := 0.0
	var jump := 0.0
	g.jump()
	for i in 36:
		g.tick(.025,Vector2.ZERO)
		g._update_view(.025)
		jump=maxf(jump,g.air)
		rise=maxf(rise,absf(g.cam.position.y-at_rest))
	_check(jump>1.5 and rise<.28 and is_zero_approx(g.air),"camera followed the full jump arc")

func _check_partner_disconnect(g: Node3D) -> void:
	g.yaw = 0.0
	g.pitch = 1.15
	g.distance = 5.75
	_key(KEY_F2)
	g.crew.at = g.position_xz+Vector2.UP*11.0
	g._update_view(.025,true)
	_key(KEY_2)
	var selected: String = g.build.selected
	var frame := root.get_visible_rect()
	var hero: Vector3 = g.actor.global_position
	_check(g.crew.local_player and selected=="wall" and frame.has_point(g.cam.unproject_position(hero)),
		"disconnect check must start with the hero in frame and a wall selected")

	_key(KEY_F2)
	var hero_stayed_in_frame := true
	for i in 80:
		g._update_camera(.025,false)
		hero_stayed_in_frame = hero_stayed_in_frame and frame.has_point(g.cam.unproject_position(hero))
	_check(not g.crew.local_player and g.build.selected==selected,"disconnect cancelled construction")
	_check(hero_stayed_in_frame,"disconnect during construction moved the hero out of frame")
	_mouse(MOUSE_BUTTON_RIGHT)

func _check_wheel(g: Node3D) -> void:
	var forge: Node = g.battle_forge
	forge.clear_hand()
	forge.grant_card(1,forge.HOTKEYS.size())
	var zoom: float = g.distance
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	_check(forge.page==0 and is_equal_approx(g.distance,zoom),"one page must not change Shift into zoom")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(g.distance>zoom and forge.page==0,"one page should allow unmodified zoom out")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(g.distance,zoom),"wheel up did not return to the original zoom")
	forge.grant_card(2)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(forge.page==0 and g.distance>zoom,"ninth card stole zoom")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	_check(forge.page==1 and is_equal_approx(g.distance,zoom),"Shift + wheel should turn pages")
	for i in 16: _mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(forge.page==1 and is_equal_approx(g.distance,12.65),"wheel down zoom limit or page leak")
	for i in 16: _mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(forge.page==1 and is_equal_approx(g.distance,4.5),"wheel up zoom limit or page leak")
	forge.grant_card(3,7)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	_check(forge.page_count()==2 and forge.page==0 and is_equal_approx(g.distance,4.5),"sixteen cards wrap to page 1")
	forge.grant_card(3)
	_mouse(MOUSE_BUTTON_WHEEL_UP,true)
	_check(forge.page_count()==3 and forge.page==2 and is_equal_approx(g.distance,4.5),"seventeen cards wrap to page 3")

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
	_check(cam.projection==Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(initial,13.5/EXPECTED_SCALE),"default scale")
	_check_projection(g)
	_check(is_equal_approx(rad_to_deg(g.pitch),32.0),"default tilt")
	_check_encounter(g,initial)
	_check_volley(g,initial)
	_check_jump(g)
	var before := (cam.unproject_position(g.actor.global_position)-center)*cam.size
	var start: Vector2 = g.position_xz
	for i in 20:
		g.tick(.025,Vector2.LEFT)
		g._update_view(.025)
	var walking := cam.size
	var after := (cam.unproject_position(g.actor.global_position)-center)*walking
	_check(start.distance_to(g.position_xz)>2.0 and before.distance_to(after)/walking<.5,"camera lost the walking hero")
	_check(walking>initial*1.06,"walking zoom")
	for i in 26:
		g.tick(.025,Vector2.RIGHT,true)
		g._update_view(.025)
	var sprint := cam.size
	_check(sprint>walking+.45 and sprint<initial*1.23,"sprint zoom")
	for i in 16:
		g.tick(.025,Vector2.ZERO)
		g._update_view(.025)
	_check(cam.size<sprint and cam.size>initial*1.06,"stop should ease the zoom in")
	_check(absf(_zoom_after(g,120)-initial)<.01,"resting zoom")
	print("CAMERA idle=%.2f walk=%.2f sprint=%.2f" % [initial,walking,sprint])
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
	var settled := _zoom_after(g,24)
	g.stride_speed=12.0
	_check(absf(_zoom_after(g,40)-settled)<.01 and aim.distance_to(g.build.aim_point())<.01,"build preview zoomed with movement")
	g.stride_speed=0.0
	_key(KEY_F2)
	g.crew.at=g.position_xz+Vector2.RIGHT*7.0
	_check(_zoom_after(g,40)>settled+1.5 and aim.distance_to(g.build.aim_point())<.01,"partner steered the build ghost")
	_key(KEY_F2)
	_key(KEY_V)
	_check(cam.projection==Camera3D.PROJECTION_PERSPECTIVE and g.build.selected==selected,"switch lost the construction preview")
	_check_projection(g)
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
	g.distance = g.MAX_DISTANCE
	g._update_view(.025,true)
	var distant: Vector2 = g.build.aim_point(center,true)
	_check(distant.is_finite() and distant.distance_to(g.position_xz)>10.0,"shallow terrain ray")
	g.distance = 4.5
	g._update_view(.025,true)
	_check(distant.distance_to(g.build.aim_point(center,true))<.01,"ground aim changed between scale limits")
	_check_partner_disconnect(g)
	_check_wheel(g)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("FRONTIER CAMERA errors=",errors)
	quit(0 if errors==0 else 1)
