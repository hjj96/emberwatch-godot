extends Node3D
## The coat uses the body's own triangles. Smoke alone needs emission points.
const SMOKE = preload("res://scenes/forge_smoke.gdshader")
const COAT = preload("res://scenes/forge_coat.gdshader")
const FLASH = preload("res://scenes/hit_flash.gd")
const PER_FOE := {&"smoke":4,&"mark":1,&"horns":1,&"sheep":1}
const CHAR := 1
const POISON := 2
const ICE := 4
var coats: Dictionary[int,ShaderMaterial] = {}
var affected := {}
const CONTACTS = preload("res://data/forge_contacts.json")
const DAMAGE = preload("res://scenes/damage_type.gd")
# Mesh-space contacts are shared. Only the current joint pose varies per actor.
class Mount:
	var joint := -1
	var bind := Transform3D.IDENTITY
	var points: Array[Transform3D] = []

var mounts: Dictionary[String,Mount] = {}
var world_to_batch := Transform3D.IDENTITY
var battle: Node3D
var batches: Dictionary[StringName,MultiMesh] = {}
# Count surfaces in one pass, sending each group of contacts directly to
# its MultiMesh. Allocate in blocks before writing: resizing clears transforms.
var used: Dictionary[StringName,int] = {}
var capacity := 64
var sheep := {}
var orb := SphereMesh.new()
var spike := CylinderMesh.new()
var surface: SurfaceTool
var paint := StandardMaterial3D.new()

func setup(siege: Node3D) -> void:
	battle = siege
	orb.radial_segments=7
	orb.rings=3
	spike.top_radius=0
	spike.bottom_radius=.5
	spike.height=1.0
	spike.radial_segments=5
	paint.vertex_color_use_as_albedo=true
	paint.roughness=.76
	for key in PER_FOE:
		var shape := MultiMesh.new()
		shape.transform_format=MultiMesh.TRANSFORM_3D
		shape.mesh=_shape(key)
		shape.use_colors=key==&"sheep"
		shape.use_custom_data=key==&"smoke"
		shape.instance_count=capacity*PER_FOE[key]
		shape.visible_instance_count=0
		var draw := MultiMeshInstance3D.new()
		draw.multimesh=shape
		draw.name=String(key).capitalize()
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key==&"sheep" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		batches[key]=shape
		used[key]=0

func _part(p: Vector3, size: Vector3, tint: Color, cone:=false, tilt:=0.0) -> void:
	var shape: PrimitiveMesh=spike if cone else orb
	var src:=shape.surface_get_arrays(0)
	var pos: PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var basis:=Basis(Vector3.BACK,tilt)*Basis.from_scale(size)
	for i in src[Mesh.ARRAY_INDEX]:
		surface.set_color(tint)
		surface.add_vertex(p+basis*pos[i])

func _shape(key: StringName) -> Mesh:
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var pale:=Color("#fff3cd")
	var wool:=Color("#f5ead5")
	var dark:=Color("#382b33")
	match key:
		&"sheep":
			_part(Vector3(0,.64,0),Vector3(.96,.84,1.20),wool)
			_part(Vector3(0,.76,-.55),Vector3(.60,.59,.56),dark)
			_part(Vector3(0,1.02,-.48),Vector3(.65,.32,.5),pale)
			_part(Vector3(0,.66,.61),Vector3.ONE*.28,pale)
			for side in [-1,1]:
				for end in [-1,1]:
					_part(Vector3(side*.24,.25,end*.30),Vector3(.20,.51,.21),dark)
				_part(Vector3(side*.32,.86,-.51),Vector3(.27,.15,.17),dark,false,.32*side)
				_part(Vector3(side*.119,.81,-.797),Vector3(.102,.12,.08),Color.WHITE)
				_part(Vector3(side*.119,.81,-.835),Vector3.ONE*.058,dark)
		&"horns":
			for side in [-1,1]:
				_part(Vector3(side*.36,.02,0),Vector3(.24,.57,.24),Color("#ffcc64"),true,-side*.61)
				_part(Vector3(side*.23,-.16,0),Vector3(.32,.23,.32),Color("#7e4124"))
		&"mark":
			_part(Vector3(0,.06,0),Vector3(.59,.43,.59),Color("#ff582d"),true,PI)
			_part(Vector3(0,.32,0),Vector3(.42,.18,.42),pale)
		&"smoke":
			# One depth-tested strip. The vertex shader faces its width towards
			# the camera and keeps the lower edge anchored to the body.
			for uv: Vector2 in [Vector2.ZERO,Vector2.DOWN,Vector2.RIGHT,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
				surface.set_uv(uv)
				surface.add_vertex(Vector3(uv.x-.5,uv.y,uv.y*.19))
	var material: Material = paint
	if key==&"smoke":
		var smoke := ShaderMaterial.new()
		smoke.shader = SMOKE
		material = smoke
	elif key==&"mark":
		var marker := paint.duplicate() as StandardMaterial3D
		marker.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		marker.cull_mode=BaseMaterial3D.CULL_DISABLED
		material=marker
	surface.set_material(material)
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	if key==&"smoke": mesh.custom_aabb = AABB(Vector3(-.6,-.2,-.4),Vector3(1.2,1.7,1.2))
	surface=null
	return mesh

func _sheep_pose(model: Node3D, stride: float) -> Transform3D:
	var pos := model.position + Vector3.UP*.104*absf(sin(stride))
	return Transform3D(Basis(Vector3.UP,model.rotation.y),pos)

func _coat(model: Node3D, foe: Dictionary, bits: int) -> void:
	if model.has_meta(&"crowd_skin"):
		model.get_meta(&"crowd_skin").set_coat(model,bits)
		return
	if bits and not coats.has(bits):
		var mat := ShaderMaterial.new()
		mat.shader = COAT
		mat.set_shader_parameter(&"status",bits)
		coats[bits] = mat
	# Never recolour an instanced species resource or a boss attack marker.
	if not model.has_meta(&"coat_parts"):
		var parts: Array[MeshInstance3D] = []
		if foe.has("bestiary"):
			parts.append(model._mesh)
		else:
			var body: Node3D = model.actor if foe.family=="guardian" else model
			for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
				if FLASH.tintable(part): parts.append(part)
		model.set_meta(&"coat_parts",parts)
	for part: MeshInstance3D in model.get_meta(&"coat_parts"):
		if is_instance_valid(part) and (not part.material_overlay or part.material_overlay in coats.values()):
			part.material_overlay = coats.get(bits)

func _clear_inactive(t: float) -> void:
	for key in affected.keys():
		var foe: Dictionary = affected[key]
		if not is_instance_valid(foe.node) or foe.hp<=0 or battle.phase!="wave" or (
				foe.get("forge_burn",0)<=t and foe.get("forge_poison",0)<=t and
				foe.get("forge_ice",0)<=t and foe.get("forge_shell",0)<=t):
			if is_instance_valid(foe.node): _coat(foe.node,foe,0)
			foe.erase("coat_mask")
			affected.erase(key)

func _exit_tree() -> void:
	for foe: Dictionary in affected.values():
		if is_instance_valid(foe.node): _coat(foe.node,foe,0)
		foe.erase("coat_mask")
	affected.clear()

func _process(_dt:float) -> void:
	world_to_batch = global_transform.affine_inverse()
	var t:float=battle.elapsed
	for key in used: used[key] = 0
	if battle.enemies.size() > capacity:
		capacity = ceili(battle.enemies.size()/64.0)*64
		for key in PER_FOE:
			var group: MultiMesh = batches[key]
			group.instance_count = capacity * PER_FOE[key]
	_clear_inactive(t)
	for key in sheep.keys():
		var victim:Dictionary=sheep[key]
		if not is_instance_valid(victim.node) or victim.hp<=0 or float(victim.get("forge_sheep",0))<=t or battle.phase!="wave":
			if is_instance_valid(victim.node): victim.node.show()
			sheep.erase(key)
	if battle.phase=="wave":
		for foe in battle.enemies:
			if foe.hp<=0: continue
			var bits := 0
			if foe.get("forge_burn",0)>t: bits |= CHAR
			if foe.get("forge_poison",0)>t: bits |= POISON
			if foe.get("forge_ice",0)>t or foe.get("forge_shell",0)>t: bits |= ICE
			if bits:
				var mask := 0 if foe.node.has_meta(&"flash_until") and not foe.node.has_meta(&"crowd_skin") else bits
				if foe.get("coat_mask",-1)!=mask:
					affected[foe.node.get_instance_id()] = foe
					_coat(foe.node,foe,mask)
					foe.coat_mask=mask
				if bits & CHAR: _smoke_on(foe,t)
			if foe.has("forge_sheep") and foe.forge_sheep>t:
				var model:Node3D=foe.node
				if model.visible:
					sheep[model.get_instance_id()]=foe
					model.hide()
				var body := _sheep_pose(model,foe.stride)
				batches.sheep.set_instance_transform(used.sheep,body)
				var tint := Color.WHITE
				if bits & CHAR: tint *= Color("645855")
				if bits & POISON: tint *= Color("a2ed4f")
				if bits & ICE: tint *= Color("86d6ff")
				batches.sheep.set_instance_color(used.sheep,tint)
				used.sheep += 1
			if foe.get("forge_horns",0)>t or foe.get("forge_mark",0)>t:
				_markers(foe,t)
	for key in batches:
		var mesh: MultiMesh = batches[key]
		if mesh.visible_instance_count != used[key]: mesh.visible_instance_count = used[key]

# The points in forge_contacts.json come from tools/bake_status_contacts.gd.
# Map each point through the same bind and pose transforms as its body mesh.
func _mount(id: String, model: Node3D) -> Mount:
	if mounts.has(id): return mounts[id]
	var mount := Mount.new()
	var profile: Array = CONTACTS.data[id]
	var joint: String = profile[0]
	if not joint.is_empty():
		mount.joint = model.rig.find_bone(joint)
		var skin: Skin = model._mesh.skin
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == joint:
				mount.bind = skin.get_bind_pose(i)
				break
	var span := float(profile[1])*.001
	var values: Array = profile[2]
	for k in range(0,values.size(),6):
		var point := Vector3(values[k],values[k+1],values[k+2])*.001
		var normal := Vector3(values[k+3],0,values[k+5]).normalized()
		if normal.is_zero_approx(): normal = Vector3.BACK
		var axes := Basis(Vector3.UP.cross(normal),Vector3.UP,normal)
		mount.points.append(Transform3D(axes.scaled(Vector3.ONE*span),point))
	mounts[id] = mount
	return mount

func _smoke_on(foe: Dictionary, t: float) -> void:
	var model: Node3D = foe.node
	var id: String = foe.get("bestiary",foe.family)
	var pose := model.transform
	if foe.get("forge_sheep",0)>t:
		id = "sheep"
		pose = _sheep_pose(model,foe.stride)
	elif not foe.has("bestiary"):
		if foe.parts.has("BodyPivot"):
			id = "orc"
			pose = world_to_batch * (foe.parts.BodyPivot[0] as Node3D).global_transform
		elif foe.has("skeleton_rig"):
			pose = world_to_batch * foe.skeleton_rig.chest.global_transform * foe.skeleton_rig.bind_to_body
		elif id == "guardian":
			if not model.has_meta(&"status_torso"):
				model.set_meta(&"status_torso",model.actor.find_child("Ancient slate torso*",true,false))
			pose = world_to_batch * (model.get_meta(&"status_torso") as Node3D).global_transform
	var mount := _mount(id,model)
	if mount.joint>=0:
		var rig: Skeleton3D = model.rig
		pose = world_to_batch * rig.global_transform * rig.get_bone_global_pose(mount.joint) * mount.bind
	var phase := float(foe.march_id)*2.39996
	var smoke: MultiMesh = batches.smoke
	var index: int = used.smoke
	for point: Transform3D in mount.points:
		var frame := pose*point
		var height := 1.50+.14*sin(phase+t*3.1)
		frame.basis.y = Vector3.UP*frame.basis.y.length()*height + frame.basis.x*(.19*sin(phase+t*3.1))
		smoke.set_instance_transform(index,frame)
		smoke.set_instance_custom_data(index,Color(fposmod(t*.79+phase,1.0),0,0))
		phase += 2.26
		index += 1
	used.smoke = index

func _markers(foe: Dictionary,t: float) -> void:
	var model: Node3D = foe.node
	var height := 1.17 if foe.get("forge_sheep",0)>t else DAMAGE.crown(foe)
	if foe.get("forge_horns",0)>t:
		batches.horns.set_instance_transform(used.horns,Transform3D(Basis(Vector3.UP,model.rotation.y),model.position+Vector3.UP*height))
		used.horns += 1
	if foe.get("forge_mark",0)>t:
		var rise := height+.36+.07*sin(t*6+float(foe.march_id))
		batches.mark.set_instance_transform(used.mark,Transform3D(Basis.IDENTITY,model.position+Vector3.UP*rise))
		used.mark += 1
