extends RefCounted
## Input for the opt-in Frontier player. The game handles aim, movement,
## collisions, placement, interrupts, melee and spending the selected cards.
const VIDEO = preload("res://scenes/video_options.gd")
const STEP := .5
const CLEARANCE := .395
var g: Node3D
var keys := {}
var held := false
var grid := AStarGrid2D.new()
var layout := {}
var path := PackedVector2Array()
var destination := Vector2.INF

func _init(session: Node3D) -> void:
	g = session
	grid.region = Rect2i(-26,-26,53,53)
	grid.cell_size = Vector2.ONE*STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()

func key(code: Key, shift := false) -> void:
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.shift_pressed = shift
		ev.pressed = down
		g.get_viewport().push_input(ev,true)

func mouse(button: MouseButton, down := true, shift := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.shift_pressed = shift
	ev.position = g.aim_pixel()
	ev.pressed = down
	if button == MOUSE_BUTTON_LEFT: held = down
	if down: g._unhandled_input(ev)
	else: g._input(ev)

func release() -> void:
	if held: mouse(MOUSE_BUTTON_LEFT,false)

func walk(vector := Vector2.ZERO, run := false) -> void:
	var local := Vector2.ZERO
	if not vector.is_zero_approx():
		# A free ray can round to an obstructed WASD direction at a
		# corner. Test the actual key combinations before committing.
		var angle: float = vector.angle()+g.yaw
		var nearest := roundi(angle/(PI*.25))
		var score := -INF
		var origin: Vector2 = g.position_xz
		for offset in [0,-1,1,-2,2]:
			var candidate := Vector2.RIGHT.rotated((nearest+offset)*PI*.25)
			var step: Vector2 = candidate.rotated(-g.yaw)
			var alignment := step.dot(vector)
			if alignment <= score: continue
			if not clear(origin,origin+step*(.64 if run else .46)): continue
			local = candidate
			score = alignment
			if offset == 0: break
	var pressed := [local.x > .38,local.x < -.38,local.y < -.38,local.y > .38,run]
	var codes := [KEY_D,KEY_A,KEY_W,KEY_S,KEY_SHIFT]
	for i in codes.size():
		var code: Key = codes[i]
		if keys.get(code,false) == pressed[i]: continue
		keys[code] = pressed[i]
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed[i]
		Input.parse_input_event(ev)
	Input.flush_buffered_events()

func look(yaw: float, pitch: float, dt: float) -> bool:
	var dx := angle_difference(g.yaw,yaw)
	var dy := pitch - float(g.pitch)
	if maxf(absf(dx),absf(dy)) < .008: return true
	var turn := clampf(dx,-2.85*dt,2.85*dt)
	var tilt := clampf(dy,-1.15*dt,1.15*dt)
	if DisplayServer.get_name() == "headless":
		# The dummy display has no captured mouse. Apply the same angular
		# delta for the headless test, leaving the normal aim ray intact.
		g.yaw += turn
		g.pitch += tilt
	else:
		var motion := InputEventMouseMotion.new()
		var sign_y := -1 if VIDEO.invert_y else 1
		motion.relative = Vector2(-turn/.003,tilt*sign_y/.0028) / (VIDEO.sensitivity*.01)
		g._unhandled_input(motion)
	return false

func face(site: Vector2, height: float, dt: float) -> bool:
	var delta: Vector2 = site-g.position_xz
	var drop: float = 2.35+g.ground(g.position_xz)-g.ground(site)-height
	return look(-Vector2.UP.angle_to(delta),clampf(atan2(drop,delta.length()),.2,1.13),dt)

func clear(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1,ceili(a.distance_to(b)/.24))
	var last := a
	for i in range(1,n+1):
		var p := a.lerp(b,float(i)/n)
		if g._blocked(last,p,0.0,CLEARANCE): return false
		last = p
	return true

func _cell(at: Vector2) -> Vector2i:
	var p := Vector2i((at/STEP).round()).clamp(grid.region.position,grid.region.end-Vector2i.ONE)
	if not grid.is_point_solid(p): return p
	var best := INF
	var choice := p
	for x in range(-3,4):
		for y in range(-3,4):
			var cell := p+Vector2i(x,y)
			if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): continue
			var d := at.distance_squared_to(grid.get_point_position(cell))
			if d < best:
				choice = cell
				best = d
	return choice

func _route(at: Vector2, goal: Vector2) -> void:
	var live := {}
	for row: Dictionary in g.build.records.values():
		if row.hp > 0: live[row.id] = true
	if live != layout or layout.is_empty():
		layout = live
		for y in range(grid.region.position.y,grid.region.end.y):
			for x in range(grid.region.position.x,grid.region.end.x):
				var cell := Vector2i(x,y)
				var p := grid.get_point_position(cell)
				grid.set_point_solid(cell,g._blocked(p,p,0.0,CLEARANCE,"",false))
	destination = goal
	path = grid.get_point_path(_cell(at),_cell(goal))

func towards(goal: Vector2) -> Vector2:
	var at: Vector2 = g.position_xz
	if clear(at,goal):
		path.clear()
		return at.direction_to(goal)
	if path.is_empty() or goal.distance_to(destination)>.55: _route(at,goal)
	for i in range(path.size()-1,-1,-1):
		if at.distance_to(path[i]) < .22 or not clear(at,path[i]): continue
		return at.direction_to(path[i])
	path.clear()
	return Vector2.ZERO
