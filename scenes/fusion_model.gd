extends SubViewport
## Inspect the actual weapon in an isolated world while Frontier is paused.
var model: Node3D
var camera := Camera3D.new()
var current := 0

func _ready() -> void:
	size = Vector2i(680,340)
	own_world_3d = true
	transparent_bg = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("e1ebff")
	camera.environment.ambient_light_energy = .54
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-33,0)
	sun.light_energy = 1.25
	add_child(sun)

func present(id: int) -> void:
	if current==id: return
	current = id
	if model: model.free()
	model = load("res://assets/forge/preview/%d.glb"%id).instantiate()
	add_child(model)
	preload("res://scenes/forge_trim.gd").preview(model,id)
	var bounds := AABB()
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.mesh and part.visible:
			bounds = bounds.merge(part.global_transform*part.get_aabb())
	var center := Vector3.UP*bounds.get_center().y
	camera.size = maxf(1.2,bounds.size.y*.94+Vector2(bounds.size.x,bounds.size.z).length()*.45)*1.14
	camera.position = center + Vector3(4,3,7)
	camera.look_at(center)
	model.rotation.y = -.85

func _process(delta: float) -> void:
	if model: model.rotate_y(delta*.32)
