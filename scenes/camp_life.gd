extends Node3D
## Presentation only. Two solid surfaces, one transparent batch and one local light.
const MASONRY := preload("res://scenes/hearth_masonry.gd")
const BED_SHADER := preload("res://scenes/hearth_masonry.gdshader")
const PLUME_SHADER := preload("res://scenes/hearth_plume.gdshader")
const ATMOSPHERE := preload("res://scenes/fort_atmosphere.gd")
const FIRE_SHADER := preload("res://scenes/hearth_life.gdshader")
const TREE_SHADER := preload("res://scenes/spruce_wind.gdshader")
const EMBERS := 18
const SIDES := 7
const HEIGHT_KEYS := [0.0,.13,.36,.58,.79,1.0]
const RADII := [.75,1.0,.83,.51,.24,.009]
const SHAPES := [
	# Local base x/z, height, radius, twist, phase, outer/inner colour channel.
	[Vector2(-.08,-.09),2.13,.37,-.08,.12,.0],
	[Vector2(-.37,-.13),1.43,.234,.14,.44,.0],
	[Vector2(.34,-.14),1.63,.24,-.14,.81,.0],
	[Vector2(.21,.32),1.10,.21,.08,.65,.0],
	[Vector2(-.07,.38),1.44,.242,.085,.53,.58],
	[Vector2(.46,.13),.96,.21,-.19,.25,.36],
	[Vector2(-.44,.21),.88,.18,-.08,.92,.31],
]
var session: Node3D
var fire: MeshInstance3D
var glow: OmniLight3D
var ember_material: ShaderMaterial
var _stones: ShaderMaterial
var _materials: Array[ShaderMaterial] = []
var clock := 0.0
var strength := 1.0
var _absorption := 0.0
var old_fire: Node3D
var local_world: Environment
var last_dark := -1.0
const FIRE_GOLD := Color("#ffae56")
const FIRE_AMBER := Color("#ff7b28")

func setup(live: Node3D) -> void:
	session=live
	local_world=live.get_world_3d().environment
	old_fire=live.terrain.find_child("Hearth*living*tongues*",true,false)
	if not is_instance_valid(old_fire): return
	global_position=old_fire.global_position
	old_fire.hide()
	fire=MeshInstance3D.new()
	fire.name="LivingHearth"
	fire.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.custom_aabb=AABB(Vector3(-2.2,-.20,-2.2),Vector3(4.4,4.0,4.4))
	fire.mesh=_flames()
	ember_material=ShaderMaterial.new()
	ember_material.shader=FIRE_SHADER
	fire.material_override=ember_material
	add_child(fire)
	var bed := old_fire.get_parent_node_3d()
	# Retire the baked floating sparks, keeping the old stones, logs and scorch mark.
	for part in bed.get_children():
		if part is MeshInstance3D:
			var bounds: AABB = part.transform * part.get_aabb()
			if bounds.position.y > .5 and bounds.size.length() < .12:
				part.hide()
	_stones=_detail(bed, "RunestoneCircle", MASONRY.new().build(), BED_SHADER)
	_materials = [
		ember_material,
		_stones,
		_detail(fire, "Plume", _plume(), PLUME_SHADER),
	]
	for material:ShaderMaterial in [ember_material,_materials[2]]:
		material.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))
	glow=OmniLight3D.new()
	glow.name="EmberBounce"
	glow.light_specular=.16
	glow.shadow_enabled=false
	add_child(glow)
	_process(0.0)

func absorb() -> void:
	# A simultaneous group of arrivals gives one pulse, without stacking lights.
	_absorption = 1.0

func _process(dt: float) -> void:
	if not is_instance_valid(fire): return
	clock+=dt
	var hp: float=float(session.siege.fire) if is_instance_valid(session.siege) else 300.0
	var target:=smoothstep(0.0,185.0,hp)
	strength=lerpf(strength,target,1.0-exp(-dt*(6.0 if target<strength else 3.4)))
	var dark := ATMOSPHERE.night_weight(local_world)
	var gust := .5+.5*sin(clock*3.1+.4)
	var light_beat := .90+.13*sin(clock*7.7)+.041*sin(clock*15.0+.83)+.039*sin(clock*4.2-1.6)
	if not is_equal_approx(dark,last_dark):
		glow.omni_range=lerpf(3.9,6.1,dark)
		glow.omni_attenuation=lerpf(1.06,.94,dark)
		last_dark=dark
	glow.position=Vector3(.085*sin(clock*4.7),1.14+.09*gust,.069*cos(clock*3.2))
	glow.light_color=FIRE_AMBER.lerp(FIRE_GOLD,gust)
	fire.visible=strength>.033
	glow.visible=fire.visible
	for material in _materials:
		material.set_shader_parameter("fire_clock",clock)
		material.set_shader_parameter("vitality",strength)
	_stones.set_shader_parameter("charge",session.hearth_call.charge)
	glow.light_energy=(light_beat+.85*_absorption)*strength*lerpf(1.55,4.78,dark)
	if _absorption>0.0:
		_absorption=maxf(0.0,_absorption-dt*3.6)
		for material in _materials:
			material.set_shader_parameter("absorption",_absorption)

func _detail(parent: Node3D, label: String, mesh: ArrayMesh, shader: Shader) -> ShaderMaterial:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shader == PLUME_SHADER:
		instance.custom_aabb = AABB(Vector3(-2,-1,-2), Vector3(5,7,4))
	var material := ShaderMaterial.new()
	material.shader = shader
	instance.material_override = material
	parent.add_child(instance)
	return material

func _plume() -> ArrayMesh:
	# The first quad is the warm halo. The other eight carry individual wisps.
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		batch.set_color(Color(float(i)/9.0, 0, 0))
		for p in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			batch.set_uv(p)
			batch.add_vertex(Vector3(p.x*2.0-1.0, p.y*2.0-1.0, 0))
	return batch.commit()

func _flames() -> ArrayMesh:
	# Baked geometry; packed channels carry GPU phase/seed/kind/height.
	var v:=PackedVector3Array()
	var c:=PackedColorArray()
	var indices:=PackedInt32Array()
	for data in SHAPES:
		var offset:=v.size()
		var base: Vector2=data[0]
		var height: float=data[1]
		var radius: float=data[2]
		var twist: float=data[3]
		var seed: float=data[4]
		var tier: float=data[5]
		for row in HEIGHT_KEYS.size():
			var u: float=HEIGHT_KEYS[row]
			for i in SIDES:
				var p:=float(i)*TAU/float(SIDES)+u*.8+seed
				var ring:=Vector2(cos(p),sin(p))*radius*float(RADII[row])
				v.append(Vector3(base.x+ring.x+twist*u*u,.44+u*height,base.y+ring.y-twist*u*.42))
				c.append(Color(seed,.5+.5*cos(p+seed*3.0),tier,u))
		for row in HEIGHT_KEYS.size()-1:
			for i in SIDES:
				var a:=offset+row*SIDES+i
				var b:=offset+row*SIDES+(i+1)%SIDES
				indices.append_array(PackedInt32Array([a,a+SIDES,b,b,a+SIDES,b+SIDES]))
	for i in EMBERS:
		var offset:=v.size()
		var phase:=fposmod(float(i)*.618033988,1.0)
		var lifetime:=float(i)/EMBERS
		var radius:=lerpf(.022,.048,phase)
		for point in [Vector3.UP*1.12,Vector3.DOWN,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]:
			v.append(point*radius)
			c.append(Color(phase,lifetime,1.0,1.0))
		for j in 4:
			var a:=offset+2+j
			var b:=offset+2+(j+1)%4
			indices.append_array(PackedInt32Array([offset,a,b,offset+1,b,a]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_COLOR]=c
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func forest_slots(resources: Dictionary,all_slots: Dictionary) -> Dictionary:
	var groups: Dictionary={}
	for id in resources:
		var tree: Dictionary=resources[id]
		if tree.type!="tree": continue
		var slot: Dictionary=all_slots.get(id,{})
		for part in slot.get("parts",[]):
			if not groups.has(part[0]): groups[part[0]]=[]
			# Shared phase for the same tree's trunk and boughs.
			groups[part[0]].append([int(part[1]),Vector2(tree.x,tree.z)])
	return groups

static func _wind_material(src: Material,vertex_tint: bool,batched: bool,cache: Dictionary) -> ShaderMaterial:
	var source := src as StandardMaterial3D
	if source==null or source.albedo_texture!=null: return null
	var color: Color=source.albedo_color
	var key: Array=[color,source.roughness,vertex_tint,batched]
	if cache.has(key): return cache[key]
	var out:=ShaderMaterial.new()
	out.shader=TREE_SHADER
	out.set_shader_parameter("bark_and_needles",color)
	out.set_shader_parameter("vertex_tint",vertex_tint)
	out.set_shader_parameter("wind_roughness",source.roughness)
	out.set_shader_parameter("batched",batched)
	cache[key]=out
	return out

static func sway_standing(meshes: Dictionary,resources: Dictionary,cache: Dictionary) -> void:
	for id in resources:
		if resources[id].type!="tree": continue
		var row: Node3D=meshes.get(id)
		if not is_instance_valid(row): continue
		for tree in row.find_children("*","MeshInstance3D",true,false):
			var mesh: Mesh=tree.mesh
			if not is_instance_valid(mesh) or mesh.get_surface_count()!=1 or mesh.get_aabb().size.y<2.0: continue
			var src: StandardMaterial3D=tree.get_active_material(0) as StandardMaterial3D
			if src==null: continue
			var wind:=_wind_material(src,src.vertex_color_use_as_albedo,false,cache)
			if not wind: continue
			tree.material_override=wind
			tree.extra_cull_margin=maxf(tree.extra_cull_margin,.26)
			tree.set_meta("spruce_wind",true)

static func sway_batched(node: MultiMeshInstance3D,parts: Array,live: Node3D,cache: Dictionary) -> void:
	if parts.is_empty(): return
	var multimesh: MultiMesh=node.multimesh
	if multimesh.mesh.get_surface_count()!=1: return
	# COLOR is the imported vertex colour even when native instances
	# don't supply a second tint. Frontier bark uses just COLOR_0.
	var painted:bool=multimesh.use_colors or bool(multimesh.mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_COLOR)
	var wind:=_wind_material(multimesh.mesh.surface_get_material(0),painted,true,cache)
	if not wind: return
	# Ensure non-resource decor is static even on renderers whose initial
	# custom value is undefined. Restore/fell touch transforms, never by ID here.
	for i in multimesh.instance_count: multimesh.set_instance_custom_data(i,Color(0,0,0,0))
	for part in parts:
		var xz: Vector2=part[1]
		var phase:=xz.dot(Vector2(.13,.18))
		multimesh.set_instance_custom_data(part[0],Color(live.ground(xz),5.35,phase,1.0))
	node.material_override=wind
	node.extra_cull_margin=maxf(node.extra_cull_margin,.26)
	node.set_meta("spruce_wind_parts",parts.size())
