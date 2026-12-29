extends RefCounted
## Low 3D grass, batched in small tiles for perspective frustum culling.
const GROUND=preload("res://scenes/meadow_ground.gdshader")
const TIPS=preload("res://scenes/meadow_tips.gdshader")
const BRUSH=preload("res://assets/meadow/brush-field.png")
const EARTH=preload("res://assets/meadow/packed-earth.png")
const FRONTIER=preload("res://assets/meadow/frontier-coverage.png")
const FLOWERS=preload("res://scenes/meadow_flowers.gd")
const MAIN=preload("res://scenes/main_mode.gd")
const YARD_DENSITY := 5
const HEARTH_RADIUS := 4.15 * 1.5
const GRASS_START := HEARTH_RADIUS + 1.0
const SPAN := 208.0 # World extent of the imported ground and its coverage texture.
const TILE=16.0
const NEAR_LIMIT=53.0

static func _make_batch(mesh:ArrayMesh,transforms:Array[Transform3D])->MultiMeshInstance3D:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=mesh
	batch.instance_count=transforms.size()
	for i in transforms.size(): batch.set_instance_transform(i,transforms[i])
	var inst:=MultiMeshInstance3D.new()
	inst.multimesh=batch
	inst.extra_cull_margin=.26
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst

static func apply(root:Node3D,id:String)->void:
	var surface: MeshInstance3D
	for node in root.find_children("*","MeshInstance3D",true,false):
		if String(node.name).replace("_"," ")=="Stoneborn worn earth":
			surface=node
			break
	if not surface: return
	# Supersede the old pointed ground spikes, not flowers or gatherable resources.
	for group in root.find_children("*","Node3D",true,false):
		if String(group.name).replace("_"," ") in ["Connected field cover","Frontier living turf"]:
			group.hide()
	var span:=SPAN
	var coverage:Texture2D=FRONTIER
	var soil:=ShaderMaterial.new()
	soil.shader=GROUND
	soil.set_shader_parameter("brush",BRUSH)
	soil.set_shader_parameter("soil_detail",EARTH)
	soil.set_shader_parameter("coverage",coverage)
	soil.set_shader_parameter("span",span)
	soil.set_shader_parameter("hearth_radius",HEARTH_RADIUS)
	surface.material_override=soil
	preload("res://scenes/road_stones.gd").apply(root)
	var packed_root:=Node3D.new()
	packed_root.name="Meadow"
	root.add_child(packed_root)
	var mat:=ShaderMaterial.new()
	mat.shader=TIPS
	mat.set_shader_parameter("coverage",coverage)
	mat.set_shader_parameter("span",span)
	mat.set_shader_parameter("hearth_radius",HEARTH_RADIUS)
	var mesh:=_leaf_fan(mat)
	var samples:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
	if not samples: return
	var seeds:=samples.get_buffer(samples.get_length()).to_float32_array()
	var stream:=placements(root.get_parent(),seeds)
	FLOWERS.apply(root,_base)
	var groups:Dictionary={}
	for i in range(0,stream.size(),5):
		var pos:=Vector3(stream[i],stream[i+1],stream[i+2])
		var key:=Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
		if not groups.has(key):
			var entries:Array[Transform3D]=[]
			groups[key]=entries
		var scale_uniform:float=stream[i+4]
		var basis:=Basis(Vector3.UP,stream[i+3]).scaled(Vector3.ONE*scale_uniform)
		pos-=Vector3(key.x*TILE,0,key.y*TILE)
		groups[key].append(Transform3D(basis,pos))
	for key:Vector2i in groups:
		var inst:=_make_batch(mesh,groups[key])
		inst.name="Tufts_%d_%d"%[key.x,key.y]
		inst.position=Vector3(key.x*TILE,0,key.y*TILE)
		inst.visibility_range_end=NEAR_LIMIT
		packed_root.add_child(inst)

# The Frontier bake supplies the first half, including the visual mesh heights.
# Use a private seed so that a restart never reshuffles flowers or changes combat.
static var _layout := PackedFloat32Array()
static var _base := PackedFloat32Array()

static func placements(game: Node, seeds: PackedFloat32Array) -> PackedFloat32Array:
	if not _layout.is_empty(): return _layout
	var mask := FRONTIER.get_image()
	if mask.is_compressed(): mask.decompress()
	var rng := RandomNumberGenerator.new()
	rng.seed = 931826
	var portals := PackedVector2Array()
	for gate in game.data.meta.portals:
		portals.append(Vector2(gate.x,gate.z))
	var paired := PackedFloat32Array()
	for i in range(0,seeds.size(),5):
		var at := Vector2(seeds[i],seeds[i+2])
		var altitude := seeds[i+1]
		if at.length_squared() < GRASS_START*GRASS_START:
			# Move the old inner ring onto the lawn beyond the larger fire apron.
			at=at.normalized()*rng.randf_range(GRASS_START+.45,GRASS_START+1.9)
			altitude=game.ground(at)
		var delta := Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.43,.75)
		var angle := seeds[i+3]+rng.randf_range(.75,2.4)
		var size := seeds[i+4]*rng.randf_range(.77,1.0)
		if maxf(absf(at.x),absf(at.y))>MAIN.MAP_LIMIT: continue
		if not _clear(at,mask,game,portals): continue
		_base.append_array(PackedFloat32Array([at.x,altitude,at.y,seeds[i+3],seeds[i+4]]))
		var next := at
		for trial in 18:
			if _clear(at+delta,mask,game,portals):
				next=at+delta
				break
			delta=delta.rotated(2.4)
			if trial%6==5: delta*=.55
		# Follow the slope, retaining the local offset of the rendered terrain.
		var bias := clampf(altitude-game.ground(at),-.04,.04)
		paired.append_array(PackedFloat32Array([next.x,game.ground(next)+bias,next.y,angle,size]))
	_base.append_array(paired)
	_layout=_base.duplicate()
	# Grow small fans of low grass only inside the playable circle. Keep the
	# original sample list for the wildflowers so they don't also multiply.
	var radius2 := MAIN.HERO_RADIUS*MAIN.HERO_RADIUS
	for i in range(0,_base.size(),5):
		var at := Vector2(_base[i],_base[i+2])
		if at.distance_squared_to(game.camp_center)>radius2: continue
		var bias := clampf(_base[i+1]-game.ground(at),-.04,.04)
		var angle := rng.randf()*TAU
		for tuft in YARD_DENSITY-1:
			var delta := Vector2.from_angle(angle+tuft*TAU/(YARD_DENSITY-1))*rng.randf_range(.24,.59)
			for trial in 24:
				var p := at+delta
				if p.distance_squared_to(game.camp_center)<=radius2 and _clear(p,mask,game,portals):
					var size := _base[i+4]*rng.randf_range(.76,1.0)
					if maxf(absf(p.x),absf(p.y))<10.: size=minf(.86,size)
					_layout.append_array(PackedFloat32Array([p.x,game.ground(p)+bias,p.y,rng.randf()*TAU,size]))
					break
				delta=delta.rotated(2.4)
				if trial%6==5: delta*=.5
	return _layout

# The imported coverage keeps its original scale when the playable field
# is cropped. Use the same texel for grass and the minimap's underlay.
static func coverage_pixel(world: Vector2, size: Vector2i) -> Vector2i:
	return Vector2i((world/SPAN+Vector2.ONE*.5)*Vector2(size))

static func _clear(p: Vector2, mask: Image, game: Node, portals: PackedVector2Array) -> bool:
	if maxf(absf(p.x),absf(p.y))>MAIN.MAP_LIMIT: return false
	if p.length_squared()<GRASS_START*GRASS_START: return false
	var tex := coverage_pixel(p,mask.get_size())
	var zone := mask.get_pixelv(tex)
	if zone.g<.354 or zone.b>.03 or game._surface(p,game.data.wet)>.06: return false
	for gate in portals:
		if p.distance_squared_to(gate)<4.2*4.2: return false
	return true

static func _leaf_fan(mat:Material)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	# Broad, rounded tips lean out in four directions. Keep 16 triangles per group.
	for spec in [[Vector2(-.21,-.055),2.89,.322,.48,.137],
			[Vector2(-.055,.052),.86,.365,.41,.145],
			[Vector2(.16,.05),-.50,.311,.46,.136],
			[Vector2(.05,-.10),-1.79,.290,.45,.124]]:
		var base:Vector2=spec[0]
		var along:=Vector2.from_angle(float(spec[1]))
		var across:=Vector2(-along.y,along.x)
		var height:float=spec[2]
		var reach:float=spec[3]
		var width:float=spec[4]
		var a:=base-across*width*.61
		var b:=base+across*width*.59
		var mid:=base+along*reach*.52
		var c:=mid+across*width*.70
		var d:=mid-across*width*.76
		var e:=base+along*reach+across*width*.19
		var f:=base+along*reach*.92-across*width*.15
		var verts: Array[Vector3]=[Vector3(a.x,-.075,a.y),Vector3(b.x,-.075,b.y),Vector3(c.x,height*.59,c.y),
			Vector3(d.x,height*.61,d.y),Vector3(e.x,height,e.y),Vector3(f.x,height*.96,f.y)]
		for j in [0,1,2,0,2,3,3,2,4,3,4,5]:
			var p:Vector3=verts[j]
			st.set_uv(Vector2(.5 if j==4 or j==5 else .18 if j==1 or j==2 else .85,clampf(p.y/height,0,1)))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	st.index()
	return st.commit()
