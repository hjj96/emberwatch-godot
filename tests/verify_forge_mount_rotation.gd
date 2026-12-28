extends SceneTree
## Rotate real high and low mounts independently of targeting or attack timing.
## Set EMBERWATCH_CAPTURE_DIR in graphical runs to inspect all 95 at once.
const MOTION = preload("res://scenes/forge_motion.gd")
const PLAT = preload("res://scenes/forge_platform.gd")
var artillery: Node3D
var failures := 0

func _check(ok: bool, id: int, reason: String) -> void:
	if not ok:
		failures += 1
		push_error("#%d %s" % [id,reason])

func _initialize() -> void: _run.call_deferred()

func _row(id: int) -> Dictionary:
	var model: Node3D
	var row := {"ammo":6}
	if id<=3:
		row.type = ["turret","catapult","cannon"][id-1]
		model = artillery.find_child("Artillery_"+row.type+"*",true,false).duplicate(0)
		for part in model.find_children("Upgrade_*","Node3D",true,false): part.hide()
	else:
		row.forge_id = id
		model = load("res://assets/forge/preview/%d.glb" % id).instantiate()
		model.scale = Vector3.ONE*.88
	root.add_child(model)
	row.node = model
	return row

func _face_axis(rig: Dictionary) -> void:
	# The wolf and snake were sculpted at an angle to their bases. Measure
	# the two glowing eyes in the imported mesh, independently of the muzzle.
	var wolf: bool = rig.id == 65
	var face: MeshInstance3D = rig.Wolf if wolf else rig.Snake
	var glow: PackedVector3Array = face.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var eyes := [Vector2i(0,2),Vector2i(3,5)] if wolf else [Vector2i(32,48),Vector2i(0,16)]
	var centers := PackedVector3Array()
	for span: Vector2i in eyes:
		var box := AABB(glow[span.x*3],Vector3.ZERO)
		for i in range(span.x*3,span.y*3): box = box.expand(glow[i])
		centers.append(box.get_center())
	var across := (centers[0]-centers[1]).rotated(Vector3.UP,rig.bias)
	_check(across.x>0.0 and absf(across.z)<.02,rig.id,"face looking away from target")

func _verify(row: Dictionary, id: int) -> void:
	var model: Node3D = row.node
	model.rotation.y = .81
	model.position = Vector3(3.2,PLAT.HEIGHT,-5.7)
	var original := model.scale
	var platform := PLAT.attach(model)
	_check(model.scale.is_equal_approx(original*.7),id,"field scale")
	_check(platform.global_basis.get_scale().is_equal_approx(Vector3.ONE*.7),id,"base scale")
	_check(PLAT.attach(model) == platform and model.scale.is_equal_approx(original*.7),id,"scaled twice")
	var rig := MOTION.fit(row)
	if rig.get("id") != id:
		_check(false,id,"missing or incorrect rig")
		return
	MOTION.tick(row,2.3)
	var head: Node3D = rig.head
	var fixed := {}
	var mobile := {}
	var support := false
	var weapon: MeshInstance3D
	var point := Vector3.ZERO
	var rest := Vector3.ZERO
	var moving_floor := INF
	var inv := model.global_transform.affine_inverse()
	for part: GeometryInstance3D in model.find_children("*","GeometryInstance3D",true,false):
		if not part.is_visible_in_tree(): continue
		var turns := head.is_ancestor_of(part)
		if turns:
			mobile[part] = head.global_transform.affine_inverse()*part.global_transform
		else:
			fixed[part] = part.global_transform
		if not part is MeshInstance3D or part == platform: continue
		var local: Transform3D = inv*part.global_transform
		var bounds: AABB = local*part.get_aabb()
		if not turns:
			if bounds.position.y < .05 and bounds.end.y > .18: support = true
			continue
		moving_floor = minf(moving_floor,bounds.position.y)
		# An empty swivel or a few glowing sparks cannot pass for a weapon.
		var mesh: Mesh = part.mesh
		for surface in mesh.get_surface_count():
			var paint := mesh.surface_get_material(surface) as BaseMaterial3D
			if not paint or paint.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED: continue
			for vertex: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var p := local*vertex
				if p.y>.6 and Vector2(p.x,p.z).length()>.3:
					weapon = part
					point = vertex
					rest = p
					break
	_check(fixed.has(platform) and support,id,"no fixed platform and support")
	_check(moving_floor>.09,id,"the feet move with the weapon")
	_check(weapon!=null,id,"no solid moving weapon")
	if id in [1,18,20,31]:
		_check(fixed.has(model.get_node_or_null("TraverseSpindle")),id,"missing saddle pin")
	if id in [43,65]: _face_axis(rig)
	if id == 57:
		_check(mobile.has(rig.get("Crater")) and rig.Lava.mesh.get_surface_count()==2,id,"detached lava")
	# Turn through the seam, including a full return to the same bearing.
	for step in range(1,9):
		var angle := step * TAU / 8.0
		head.rotation.y = angle
		if weapon:
			var target := model.to_global(rest.rotated(Vector3.UP,angle))
			_check(weapon.to_global(point).distance_to(target)<.0001,id,"wrong weapon bearing")
		for part: Node3D in fixed:
			_check(part.global_transform.is_equal_approx(fixed[part]),id,"moving support "+part.name)
		for part: Node3D in mobile:
			var pose: Transform3D = head.global_transform * mobile[part]
			_check(part.global_transform.is_equal_approx(pose),id,"detached part "+part.name)

func _run() -> void:
	artillery = preload("res://assets/artillery-v430.glb").instantiate()
	var rows := []
	for id in range(1,MOTION.PARTS.LAST_TOWER+1):
		var row := _row(id)
		_verify(row,id)
		rows.append(row)
	var folder := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not failures and not folder.is_empty() and DisplayServer.get_name()!="headless":
		DirAccess.make_dir_recursive_absolute(folder)
		await _capture(rows,folder)
	for row in rows: row.node.free()
	artillery.free()
	print("Forge mounts: %d models, 8 headings, %d failures" % [rows.size(),failures])
	quit(1 if failures else 0)

func _capture(rows: Array, folder: String) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = maxf(54.6,36.0*root.size.x / root.size.y)
	root.add_child(cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("192934")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .84
	cam.environment = env
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-46,-32,0)
	light.light_energy = 1.4
	for pose in ["front","side","overhead"]:
		var top: bool = pose=="overhead"
		cam.position = Vector3(0,40,.01 if top else 30)
		cam.look_at(Vector3(0,1.56,0),Vector3.UP)
		for row: Dictionary in rows:
			var rig := MOTION.fit(row)
			var model: Node3D = row.node
			var index: int = rig.id-1
			model.position = Vector3((index%13-6)*4.2,PLAT.HEIGHT,(floorf(index/13.0)-3.5)*(4.2 if top else 5.19))
			model.rotation.y = 0.0
			rig.head.rotation.y = rig.bias + {"front":PI,"side":-PI*.5,"overhead":0}[pose]
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		_check(shot!=null and shot.save_png(folder.path_join("tower-bases-"+pose+".png"))==OK,0,"capture "+pose)
	cam.free()
	light.free()
