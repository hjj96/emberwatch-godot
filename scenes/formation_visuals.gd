extends Node3D
## The simulation owns the living slots. Each group borrows its leader's
## current pose, including casts and recoil, without any extra animation trees.
const PAINT = preload("res://scenes/bestiary/style/vellum.gdshader")
const FLASH = preload("res://scenes/hit_white.tres")
const FALL_TIME := .4
const MAX_FALLS := 100

# Godot does not attach Skeleton3D to a MultiMesh. The bestiary uses rigid
# islands (one weight per vertex). Fetch that bone's three affine rows from
# the pose atlas, then run the original vertex and fragment paint unchanged.
const SKIN := """
uniform sampler2D poses : filter_nearest, repeat_disable;
void vertex() {
	ivec2 cell = ivec2(int(BONE_INDICES.x)*3, int(INSTANCE_CUSTOM.x+.5));
	mat4 pose = mat4(texelFetch(poses,cell,0),
		texelFetch(poses,cell+ivec2(1,0),0),
		texelFetch(poses,cell+ivec2(2,0),0),vec4(0.,0.,0.,1.));
	VERTEX = (vec4(VERTEX,1.)*pose).xyz;
	NORMAL = normalize((vec4(NORMAL,0.)*pose).xyz);
"""

class Layer extends MultiMeshInstance3D:
	var transforms: Array[Transform3D] = []
	var rows := PackedInt32Array()
	var joints := PackedInt32Array()
	var binds: Array[Transform3D] = []

	func _init(mesh: Mesh, mask: int, skinned: bool) -> void:
		layers = mask
		lod_bias = .32
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = skinned
		multimesh.use_colors = skinned
		multimesh.mesh = mesh

	func flush() -> void:
		var buffer := multimesh
		var count := transforms.size()
		if count == 0 and buffer.visible_instance_count == 0: return
		var resize := count > buffer.instance_count
		if resize:
			buffer.instance_count = nearest_po2(maxi(count,16))
			# With custom data alone Compatibility reads its first four
			# components as the colour multiplier, blacking out row zero.
			if buffer.use_colors:
				for i in buffer.instance_count: buffer.set_instance_color(i,Color.WHITE)
		var activate := count > 0 and (resize or buffer.visible_instance_count <= 0)
		var skinned := buffer.use_custom_data
		for i in count:
			buffer.set_instance_transform(i,transforms[i])
			if skinned:
				buffer.set_instance_custom_data(i,Color(rows[i],0,0))
		buffer.visible_instance_count = count
		if activate: buffer.get_aabb()
		transforms.clear()
		rows.clear()

class Pose:
	var layers: Array[Layer] = []
	var local: Array[Transform3D] = []
	var bones: Array[Transform3D] = []
	var row := -1

	func piece(layer: Layer, world: Transform3D, pivot: Vector3) -> void:
		world.origin -= pivot
		layers.append(layer)
		local.append(world)

	func draw(frame: Transform3D) -> void:
		if row >= 0:
			var skin := layers[0]
			skin.transforms.append(frame * local[0])
			skin.rows.append(row)
			return
		for i in layers.size():
			layers[i].transforms.append(frame * local[i])

class Fall:
	var pose: Pose
	var time: float
	var start: Vector3
	var ground: float
	var axis: Vector3

var _battle: Node3D
var _layers := {}
var _shader := Shader.new()
var _palette: Image
var _texture := ImageTexture.new()
var _poses: Array[Pose] = []
var _falls: Array[Fall] = []
var _width := 0

func setup(battle: Node3D) -> void:
	_battle = battle
	top_level = true
	global_transform = Transform3D.IDENTITY
	_shader.code = PAINT.code.replace("void vertex() {",SKIN)

func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(_draw_groups)

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_draw_groups)

func _skinned(mesh: MeshInstance3D, rig: Skeleton3D) -> Layer:
	if _layers.has(mesh.mesh): return _layers[mesh.mesh]
	var layer := Layer.new(mesh.mesh,mesh.layers,true)
	var paint := mesh.mesh.surface_get_material(0).duplicate() as ShaderMaterial
	paint.shader = _shader
	paint.set_shader_parameter(&"poses",_texture)
	layer.material_override = paint
	for i in mesh.skin.get_bind_count():
		var joint := mesh.skin.get_bind_bone(i)
		if joint < 0: joint = rig.find_bone(mesh.skin.get_bind_name(i))
		layer.joints.append(joint)
		layer.binds.append(mesh.skin.get_bind_pose(i))
	_width = maxi(_width,layer.joints.size()*3)
	_layers[mesh.mesh] = layer
	add_child(layer)
	return layer

func _rigid(mesh: Mesh, source: GeometryInstance3D) -> Layer:
	if _layers.has(mesh): return _layers[mesh]
	var layer := Layer.new(mesh,source.layers,false)
	var paint := source.material_override
	if paint == FLASH:
		paint = source.get_meta(&"flash_previous") if source.has_meta(&"flash_previous") else null
	# The leader's expression texture is indexed by its own draw order.
	if paint is ShaderMaterial and paint.get_shader_parameter(&"in_crowd"):
		paint = paint.duplicate()
		paint.set_shader_parameter(&"in_crowd",false)
	layer.material_override = paint
	_layers[mesh] = layer
	add_child(layer)
	return layer

func _capture(foe: Dictionary) -> Pose:
	var model: Node3D = foe.node
	var pivot := model.global_position
	var pose := Pose.new()
	if foe.has("bestiary"):
		var mesh: MeshInstance3D = model._mesh
		var rig: Skeleton3D = model.rig
		var layer := _skinned(mesh,rig)
		pose.piece(layer,mesh.global_transform,pivot)
		var joints := layer.joints
		var binds := layer.binds
		var bones := pose.bones
		bones.resize(joints.size())
		for i in joints.size():
			bones[i] = rig.get_bone_global_pose(joints[i]) * binds[i]
	elif model.has_meta(&"crowd_skin"):
		var skin = model.get_meta(&"crowd_skin")
		var joints: Array = model.get_meta(&"crowd_joints")
		for i in skin.meshes.size():
			var joint: Node3D = joints[skin.indices[i]]
			var layer := _rigid(skin.meshes[i].mesh,skin.instances[i])
			pose.piece(layer,joint.global_transform * skin.offsets[i],pivot)
	else:
		# Only the imported body. Danger zones, status rings and particles
		# added to a guardian or an individual legacy actor stay on its node.
		var body: Node3D = model.actor if foe.family=="guardian" else model
		if not body.has_meta(&"formation_meshes"):
			var parts: Array[MeshInstance3D] = []
			for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
				if part.mesh is ArrayMesh: parts.append(part)
			body.set_meta(&"formation_meshes",parts)
		for part: MeshInstance3D in body.get_meta(&"formation_meshes"):
			if part.is_visible_in_tree():
				pose.piece(_rigid(part.mesh,part),part.global_transform,pivot)
	return pose

func _register(pose: Pose) -> void:
	if pose.bones.is_empty(): return
	pose.row = _poses.size()
	_poses.append(pose)

func _upload() -> void:
	if _poses.is_empty(): return
	var resize := not _palette or _palette.get_width() < _width or _palette.get_height() < _poses.size()
	if resize:
		_palette = Image.create_empty(_width,nearest_po2(_poses.size()),false,Image.FORMAT_RGBAF)
	for pose in _poses:
		var row := pose.row
		var bones := pose.bones
		for i in bones.size():
			var bone := bones[i]
			var b := bone.basis
			var p := bone.origin
			_palette.set_pixel(i*3,row,Color(b.x.x,b.y.x,b.z.x,p.x))
			_palette.set_pixel(i*3+1,row,Color(b.x.y,b.y.y,b.z.y,p.y))
			_palette.set_pixel(i*3+2,row,Color(b.x.z,b.y.z,b.z.z,p.z))
	if resize: _texture.set_image(_palette)
	else: _texture.update(_palette)
	_poses.clear()

func _living(foe: Dictionary) -> void:
	var model: Node3D = foe.node
	if not model.is_visible_in_tree(): return
	var slots: PackedVector2Array = foe.formation
	var lead := model.global_position
	var anchor: Vector2 = foe.at
	var stride: float = foe.stride
	var beat: float = _battle.elapsed * 7.
	var game: Node3D = _battle.g
	var pose: Pose
	var lift := 0.
	for i in slots.size():
		var at := slots[i]
		if not _battle._in_view(Vector3(at.x,lead.y+.5,at.y)): continue
		if not pose:
			pose = _capture(foe)
			_register(pose)
			lift = lead.y - game.ground(anchor)
		var offset := at - anchor
		var centre := Vector3(lead.x+offset.x,game.ground(at)+lift,lead.z+offset.y)
		var phase := stride + i*2.4
		centre.y += .012 * sin(beat + phase)
		pose.draw(Transform3D(Basis(Vector3.UP,.09*sin(phase)),centre))

# A snapshot keeps a falling body independent even if its leader is freed on
# this exact hit. Never allocate out of view or keep a second animated rig.
func casualties(foe: Dictionary, at: Vector2) -> void:
	var model: Node3D = foe.node
	if not model.is_visible_in_tree() or not _battle._in_view(Vector3(at.x,model.global_position.y+.5,at.y)): return
	var fall := Fall.new()
	fall.pose = _capture(foe)
	fall.time = _battle.elapsed
	fall.ground = _battle.g.ground(at)
	var offset: Vector2 = at - foe.at
	var lead := model.global_position
	var lift: float = lead.y - _battle.g.ground(foe.at)
	fall.start = Vector3(lead.x+offset.x,fall.ground+lift,lead.z+offset.y)
	fall.axis = Vector3.RIGHT.rotated(Vector3.UP,at.x*2.6 + at.y*3.2)
	if _falls.size() >= MAX_FALLS: _falls.pop_front()
	_falls.append(fall)

func _draw_groups() -> void:
	if not _battle or not is_visible_in_tree(): return
	for foe: Dictionary in _battle.enemies:
		if foe.has("formation") and foe.hp > 0: _living(foe)
	for i in range(_falls.size()-1,-1,-1):
		var fall := _falls[i]
		var age: float = (_battle.elapsed - fall.time)/FALL_TIME
		if age < 0. or age >= 1.:
			_falls.remove_at(i)
			continue
		var tip := smoothstep(0.,.72,age)
		var sink := smoothstep(.55,1.,age)
		var centre := fall.start
		centre.y = lerpf(centre.y,fall.ground+.12,tip) - sink*.35
		var tilt := Basis(fall.axis,tip*1.48).scaled(Vector3.ONE*(1.-.98*sink))
		_register(fall.pose)
		fall.pose.draw(Transform3D(tilt,centre))
	_upload()
	for layer: Layer in _layers.values(): layer.flush()
