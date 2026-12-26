extends Node3D
## Presentation only. One 3D surface and one small unshadowed local light.
const ATMOSPHERE := preload("res://scenes/fort_atmosphere.gd")
const FIRE_SHADER := preload("res://scenes/hearth_life.gdshader")
const TREE_SHADER := preload("res://scenes/spruce_wind.gdshader")
const EMBERS := 18
const SIDES := 7
const HEIGHT_KEYS := [0.0,.13,.36,.58,.79,1.0]
const RADII := [.72,1.0,.83,.57,.30,.015]
const SHAPES := [
	# Local base x/z, height, radius, twist, phase, outer/inner colour channel.
	[Vector2(-.31,-.17),1.69,.34,-.03,.12,.0],
	[Vector2(.32,-.13),1.46,.32,.11,.44,.0],
	[Vector2(.06,.27),1.37,.37,-.15,.81,.0],
	[Vector2(-.06,.02),1.34,.31,.06,.65,.0],
	[Vector2(-.04,.26),1.01,.24,.17,.53,.58],
	[Vector2(.29,-.15),1.17,.23,-.09,.25,.58],
	[Vector2(-.30,-.20),1.02,.21,-.13,.92,.58],
]
var session: Node3D
var fire: MeshInstance3D
var glow: OmniLight3D
var ember_material: ShaderMaterial
var clock := 0.0
var strength := 1.0
var _absorption := 0.0
var old_fire: Node3D
var local_world: Environment
var last_dark := -1.0
const FIRE_GOLD := Color("#ffc183")
const FIRE_AMBER := Color("#ff9d59")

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
	glow=OmniLight3D.new()
	glow.name="EmberBounce"
	glow.position=Vector3(0,.89,0)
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
		glow.omni_attenuation=lerpf(1.7,1.77,dark)
		last_dark=dark
	glow.position=Vector3(.085*sin(clock*4.7),.89+.065*gust,.069*cos(clock*3.2))
	glow.light_color=FIRE_AMBER.lerp(FIRE_GOLD,gust)
	fire.visible=strength>.033
	glow.visible=fire.visible
	ember_material.set_shader_parameter("fire_clock",clock)
	ember_material.set_shader_parameter("vitality",strength)
	glow.light_energy=(light_beat+.85*_absorption)*strength*lerpf(1.10,2.38,dark)
	if _absorption>0.0:
		_absorption=maxf(0.0,_absorption-dt*3.6)
		ember_material.set_shader_parameter("absorption",_absorption)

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
				v.append(Vector3(base.x+ring.x+twist*u*u,.26+u*height,base.y+ring.y-twist*u*.42))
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
