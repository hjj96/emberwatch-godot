extends SceneTree
## Render fresh transparent icons from the same dressed rigs used on Frontier.
## godot --path . --script res://tools/bake_forge_icons.gd
## Requires a graphical renderer. By default writes to user://forge-icons.
## Append -- <folder> to choose a different directory. Review before copying.
const MOTION = preload("res://scenes/forge_motion.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const SIZE := 468
const INSET := 31
const SUPERSAMPLE := 3
const KINDS := ["turret","catapult","cannon"]
var stage := SubViewport.new()
var artillery := preload("res://assets/artillery-v430.glb").instantiate()

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size()>1:
		push_error("Run with a graphical renderer and optionally pass -- <folder>")
		_finish(1)
		return
	var folder := ProjectSettings.globalize_path("user://forge-icons" if args.is_empty() else args[0])
	# Refuse the entire batch before writing a single file if a previous
	# set, even an incomplete one, exists in the destination.
	for id in range(1,MOTION.PARTS.LAST_TOWER+1):
		var path := folder.path_join("%d.webp"%id)
		if FileAccess.file_exists(path):
			push_error("Output already exists. Choose a new folder to keep " + path)
			_finish(1)
			return
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		push_error("Cannot create " + folder)
		_finish(1)
		return
	_studio()
	for id in range(1,MOTION.PARTS.LAST_TOWER+1):
		var tower := _mount(id)
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var shot := stage.get_texture().get_image()
		tower.free()
		var rect := shot.get_used_rect()
		if not rect.has_area() or not Rect2i(Vector2i.ONE,stage.size-Vector2i.ONE*2).encloses(rect):
			push_error("Empty or clipped rig #%d" % id)
			_finish(1)
			return
		# Fit the true silhouette. Projecting an AABB wastes space around
		# asymmetric bows, forked lightning rods and the curled tentacle.
		var part := shot.get_region(rect)
		var scale := float(SIZE - 2*INSET)/maxi(rect.size.x,rect.size.y)
		var size := Vector2i((Vector2(rect.size)*scale).round())
		part.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		var icon := Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGBA8)
		icon.blit_rect(part,Rect2i(Vector2i.ZERO,size),(Vector2i.ONE*SIZE-size)/2)
		icon.fix_alpha_edges()
		if icon.save_webp(folder.path_join("%d.webp"%id),false)!=OK:
			push_error("Could not save icon #%d" % id)
			_finish(1)
			return
	print("Rendered ",MOTION.PARTS.LAST_TOWER," forge icons in ",folder)
	_finish(0)

func _finish(code: int) -> void:
	artillery.free()
	stage.free()
	quit(code)

func _studio() -> void:
	stage.size = Vector2i.ONE * SIZE * SUPERSAMPLE
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.8
	var focus := Vector3.UP*(1.3+PLATFORM.HEIGHT*.5)
	camera.position = focus + Vector3(0,6.6,12.0)
	camera.look_at(focus)
	camera.current = true
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color.TRANSPARENT
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c2d6f1")
	sky.ambient_light_energy = .41
	camera.environment = sky
	_light(Vector3(-48,-35,0),Color("fff0d4"),.83,true)
	_light(Vector3(-22,132,0),Color("addcff"),.6,false)

func _light(angles: Vector3,tone: Color,power: float,shadows: bool) -> void:
	var lamp := DirectionalLight3D.new()
	stage.add_child(lamp)
	lamp.rotation_degrees = angles
	lamp.light_color = tone
	lamp.light_energy = power
	lamp.shadow_enabled = shadows
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.directional_shadow_max_distance = 20.0
	lamp.shadow_opacity = .68

func _mount(id: int) -> Node3D:
	var tower: Node3D
	var row := {"forge_id":id,"ammo":6}
	if id<=3:
		row.type = KINDS[id-1]
		tower = artillery.find_child("Artillery_"+row.type+"*",true,false).duplicate(0)
		for branch in ["power","control"]:
			tower.find_child("Upgrade_"+branch+"*",true,false).hide()
		# Legacy translucent ground shadows extend below the raised platform.
		for part: MeshInstance3D in tower.find_children("*","MeshInstance3D",true,false):
			var paint := part.get_active_material(0) as StandardMaterial3D
			if paint and paint.transparency: part.hide()
	else:
		tower = load("res://assets/forge/preview/%d.glb"%id).instantiate()
		tower.scale = Vector3.ONE*.88
	stage.add_child(tower)
	tower.position.y = PLATFORM.HEIGHT
	tower.rotation.y = PI-.56 if id >= MOTION.PARTS.FIRST_JOINTED else -2.14
	PLATFORM.attach(tower)
	row.node = tower
	MOTION.fit(row)
	return tower
