extends Node3D
## Visual-only wildlife. Authored pockets stay off the build pad and out of paths.
## Scans anchors at 4 Hz, animates only 6 wings + 16 drifting details in two batches.
const WINGS := preload("res://scenes/map_life_wing.gdshader")
const BUTTERFLIES := 6
const MOTES := 16
const BUILD_CLEAR := 18.5
const ACQUIRE := 14.0
const RELEASE := 17.0
const SHADE := 1
const WATER := 2

# x/z: sunny margins and shelter behind trees, not a random scatter across the lawn.
# The same starting clearings connect both maps; the Frontier goes farther out.
const COMMON := [
	["sunny west",Vector2(-19,12),2,0],
	["sunny east",Vector2(20,14),1,0],
	["northern clearing",Vector2(15,-26),1,0],
	["woodland shade",Vector2(-23,4),5,SHADE],
	["moss hollow",Vector2(-10,30),1,0],
	["woodland north",Vector2(-22,-17),5,SHADE],
]
const FRONTIER := [
	["upper ford",Vector2(37.8,64.0),7,WATER],
	["shallow reeds",Vector2(32.4,74.9),8,WATER],
	["mill meadow",Vector2(44,55),2,0],
	["ridge overlook",Vector2(34,-45),1,0],
	["old west stand",Vector2(-45,-21),6,SHADE],
	["western trail",Vector2(-57,23),1,0],
	["far eastern edge",Vector2(59,25),2,0],
	["southern cut",Vector2(-9,55),6,SHADE],
	["creek other bank",Vector2(51,67),1,0],
	["far southern shelf",Vector2(-38,49),2,0],
]

var game: Node3D
var spots: Array[Dictionary] = []
var nearby: Array[Dictionary] = []
var wings: MultiMeshInstance3D
var motes: MultiMeshInstance3D
var wing_material: ShaderMaterial
var refresh_left := 0.0

func setup(live: Node3D) -> void:
	game=live
	# Useful in headless tests too, but do not animate on headless-only/replay screens.
	for entry in COMMON: _anchor(entry)
	if game.map_id=="frontier":
		for entry in FRONTIER: _anchor(entry)
	wings=_batch("Butterflies",_wing_mesh(),BUTTERFLIES,true)
	motes=_batch("Pollen and midges",_mote_mesh(),MOTES,false)
	update_life(0.0)
	set_process(DisplayServer.get_name()!="headless")

func _anchor(entry: Array) -> void:
	var kind: int=entry[3]
	var point: Vector2=entry[1]
	if kind!=WATER:
		var usable:=false
		for nudge in [Vector2.ZERO,Vector2(1.7,-.6),Vector2(-1.6,.7),Vector2(.6,2.0),Vector2(.5,-2.0)]:
			var p: Vector2=point+nudge
			if p.length()<BUILD_CLEAR or game._surface(p,game.data.wet)>=.10: continue
			if game._blocked(p,p,.6,.77,"",false): continue
			var clear_ring:=true
			for i in 8:
				var q:=p+Vector2.RIGHT.rotated(i*TAU/8.0)*1.25
				if game._blocked(q,q,.65,.16,"",false): clear_ring=false
			if not clear_ring: continue
			point=p
			usable=true
			break
		if not usable: return
	elif game._surface(point,game.data.wet)<.35:
		return
	spots.append({"name":entry[0],"at":point,"height":game.ground(point),
		"count":entry[2],"kind":kind,"seed":fposmod(point.x*.217-point.y*.387,1.0)})

func _batch(title: String, mesh: Mesh, budget: int, custom: bool) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=not custom
	mm.use_custom_data=custom
	mm.mesh=mesh
	mm.instance_count=budget
	mm.visible_instance_count=0
	var visual:=MultiMeshInstance3D.new()
	visual.name=title
	visual.multimesh=mm
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return visual

func _process(dt: float) -> void:
	if game.updating and game.play_focused: update_life(dt)

func update_life(dt: float) -> void:
	var at: Vector2=game.position_xz
	refresh_left-=dt
	if refresh_left<=0.0:
		_choose(at)
		refresh_left=.25
	var butterflies:=0
	var grains:=0
	if not nearby.is_empty():
		var t: float=game.now
		for spot in nearby:
			var kind: int=spot.kind
			if kind==0:
				for index in mini(int(spot.count),BUTTERFLIES-butterflies):
					_set_butterfly(butterflies,spot,index,t)
					butterflies+=1
			else:
				for index in mini(int(spot.count),MOTES-grains):
					_set_speck(grains,spot,index,t)
					grains+=1
		if butterflies>0: wing_material.set_shader_parameter("life_time",t)
	wings.multimesh.visible_instance_count=butterflies
	motes.multimesh.visible_instance_count=grains

func _choose(at: Vector2) -> void:
	var wanted: Array[Dictionary]=[]
	# In the overhead demo there is no close look at small wildlife.
	if not game.tactical_siege():
		for spot in spots:
			var radius:=RELEASE if nearby.has(spot) else ACQUIRE
			if at.distance_squared_to(spot.at)<radius*radius: wanted.append(spot)
		wanted.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			return at.distance_squared_to(a.at)<at.distance_squared_to(b.at))
	nearby=wanted

func _flight(t: float, phase: float, rate: float, wide: float) -> Vector2:
	var s:=t*rate+phase
	return Vector2((.70*cos(s)+.28*sin(2.0*s+.75))*wide,
		(.54*sin(.90*s)+.32*sin(1.83*s+1.10))*wide)

func _wing_seed(spot: Dictionary, index: int) -> float:
	return fposmod(float(spot.seed)+index*.397,1.0)

func butterfly_transform(spot: Dictionary, index: int, t: float) -> Transform3D:
	var seed:=_wing_seed(spot,index)
	var phase:=seed*TAU
	var rate:=lerpf(.72,1.19,seed)
	var wide:=lerpf(1.00,1.34,seed)
	var here:=_flight(t,phase,rate,wide)
	var past:=_flight(t-.055,phase,rate,wide)
	var ahead:=_flight(t+.055,phase,rate,wide)
	var direction:=(ahead-past).normalized()
	var at: Vector2=spot.at+here
	var y: float=game.ground(at)+.83+.18*sin(t*1.65+phase)+.10*sin(t*6.70+phase*1.7)+index*.24
	var tilt:=clampf(past.direction_to(here).cross(here.direction_to(ahead))*1.9,-.35,.35)
	var basis:=Basis(Vector3.UP,atan2(-direction.x,-direction.y))
	basis=basis*Basis(Vector3.BACK,tilt)*Basis(Vector3.RIGHT,.15*sin(t*3.0+phase))
	var scale_factor:=lerpf(.86,1.0,seed)
	return Transform3D(basis.scaled(Vector3.ONE*scale_factor),Vector3(at.x,y,at.y))

func _set_butterfly(slot: int, spot: Dictionary, index: int, t: float) -> void:
	var seed:=_wing_seed(spot,index)
	wings.multimesh.set_instance_transform(slot,butterfly_transform(spot,index,t))
	wings.multimesh.set_instance_custom_data(slot,Color(seed,0.0 if index==0 and seed<.74 else 1.0,0.0,0.0))

func _set_speck(slot: int, spot: Dictionary, index: int, t: float) -> void:
	var phase:=fposmod(float(spot.seed)+index*.618033988,1.0)*TAU
	var water: bool=spot.kind==WATER
	var speed:=1.26 if water else .37
	var s:=t*speed+phase
	var spread:=.72 if water else 1.35
	var radial:=.41+.55*float(index)/maxf(1.0,float(spot.count)-1.0)
	var swing:=Vector2(cos(s)+sin(s*2.7)*.15,sin(s*.89+phase*.91)*.75)*spread*radial
	var at: Vector2=spot.at+swing
	var y: float=spot.height+(.44 if water else 1.38)+.18*sin(s*1.13+phase)+.10*sin(s*2.4)
	var size: float=(.019 if water else .036)*(.68+.32*cos(s*.94+phase)*cos(s*.94+phase))
	var tint:=Color("#8d9490") if water else Color("#bcaa79")
	var basis:=Basis(Vector3.UP,s).scaled(Vector3(size,size*.64,size))
	motes.multimesh.set_instance_transform(slot,Transform3D(basis,Vector3(at.x,y,at.y)))
	motes.multimesh.set_instance_color(slot,tint)

func _wing_mesh() -> ArrayMesh:
	# Two wing lobes per side. Scalloped trailing edge, billowed camber and colored hem.
	var brush:=SurfaceTool.new()
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		_lobe(brush,float(side),Vector2(.105,-.061),PackedVector2Array([
			Vector2(.013,-.064),Vector2(.084,-.157),Vector2(.153,-.193),Vector2(.235,-.181),
			Vector2(.278,-.126),Vector2(.266,-.059),Vector2(.215,-.003),Vector2(.130,.037),
			Vector2(.063,.050),Vector2(.018,.021)]))
		_lobe(brush,float(side),Vector2(.092,.066),PackedVector2Array([
			Vector2(.018,-.003),Vector2(.116,-.011),Vector2(.187,.018),Vector2(.214,.061),Vector2(.192,.118),
			Vector2(.143,.148),Vector2(.100,.146),Vector2(.044,.109),Vector2(.015,.057)]))
	_diamond(brush,Vector3(0,.01,0),Vector3(.020,.025,.139))
	_diamond(brush,Vector3(0,.012,-.122),Vector3(.023,.026,.032))
	for side in [-1,1]:
		_diamond(brush,Vector3(.032*side,.026,-.157),Vector3(.024,.006,.010))
	var mesh:=brush.commit()
	wing_material=ShaderMaterial.new()
	wing_material.shader=WINGS
	mesh.surface_set_material(0,wing_material)
	return mesh

func _lobe(brush: SurfaceTool, side: float, center: Vector2, rim: PackedVector2Array) -> void:
	for i in rim.size():
		var a:=rim[i]
		var b:=rim[(i+1)%rim.size()]
		var mid_a:=center.lerp(a,.76)
		var mid_b:=center.lerp(b,.76)
		for p in [center,mid_b,mid_a,mid_a,mid_b,b,mid_a,b,a]:
			var split: float=0.0 if p==center else .67 if p in [mid_a,mid_b] else 1.0
			brush.set_color(Color(split,0.0,1.0,1.0))
			brush.set_normal(Vector3.UP)
			brush.add_vertex(Vector3(p.x*side,.025*(1.0-split),p.y))

func _diamond(brush: SurfaceTool, mid: Vector3, extent: Vector3) -> void:
	var ring: Array[Vector3]=[Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]
	for i in ring.size():
		var a:=ring[i]
		var b:=ring[(i+1)%ring.size()]
		for p in [Vector3.UP,a,b,Vector3.DOWN,b,a]:
			brush.set_color(Color(0.0,0.0,0.0,1.0))
			brush.set_normal(p)
			brush.add_vertex(mid+p*extent)

func _mote_mesh() -> ArrayMesh:
	var brush:=SurfaceTool.new()
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	# No emit/additive blend; a speck cannot look like the gold pickup flash.
	_diamond(brush,Vector3.ZERO,Vector3.ONE)
	var mesh:=brush.commit()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1.0
	mesh.surface_set_material(0,mat)
	return mesh
