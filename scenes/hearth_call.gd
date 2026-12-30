extends Node3D
## Зов очага. Simulation and effects share the siege clock, including pauses.
signal cast_started
signal cast_blocked

const MAIN = preload("res://scenes/main_mode.gd")
const RADIUS := 12.0
const TRAVEL := .85
const AFTERGLOW := .55
const FIRST := 8

var g: Node3D
var charge := 0.0
var age := -1.0
var origin := Vector2.ZERO
# One front for impact tests, grass, glow and camera refraction. Its
# intensity falls off in place after reaching the final target.
var front:float:
	get: return RADIUS*clampf(age/TRAVEL,0.,1.)
var intensity:float:
	get: return 1.-smoothstep(TRAVEL,TRAVEL+AFTERGLOW,age) if age>=0. else 0.
var missed := 0.0
var _required := FIRST
var _earned := 0
var _observed := 0
var _struck := {}
var _power := 0
var _seal: ShaderMaterial
var _burst: ShaderMaterial
var _plumes: ShaderMaterial

func setup(game: Node3D) -> void:
	g=game
	reset()
	if DisplayServer.get_name()=="headless" or g.map_id!=MAIN.MAP_ID: return
	# Raised rings must follow the same terrain whether fired from
	# the level clearing or on a flank. Share one small height texture.
	var width:=int(g.data.meta.limit)*2+1
	var heights:=PackedFloat32Array(g.data.ground).to_byte_array()
	var relief:=ImageTexture.create_from_image(Image.create_from_data(width,width,false,Image.FORMAT_RF,heights))
	var plane := PlaneMesh.new()
	plane.size=Vector2.ONE*2.0
	plane.subdivide_depth=40
	plane.subdivide_width=40
	_seal=_layer(plane,preload("res://scenes/hearth_call.gdshader"))
	_burst=_layer(_embers(),preload("res://scenes/hearth_burst.gdshader"))
	_burst.render_priority=1
	_plumes=_layer(_plume_mesh(),preload("res://scenes/hearth_surge.gdshader"))
	_plumes.render_priority=-2
	_seal.render_priority=-3
	for material: ShaderMaterial in [_seal,_burst,_plumes]:
		material.set_shader_parameter("ground_heights",relief)
		material.set_shader_parameter("ground_width",float(width))
	for material: ShaderMaterial in [_seal,_plumes]:
		material.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))

func reset() -> void:
	hide()
	age=-1.0
	origin=Vector2.ZERO
	position=Vector3.ZERO
	missed=0.0
	charge=0.0
	_required=FIRST
	_earned=0
	_observed=g.arcade_horde.cleared_groups
	_struck.clear()

func _count_defeats() -> void:
	# award() already excludes lab units and the counter survives a wave change.
	var total: int=g.arcade_horde.cleared_groups
	if total<_observed:
		reset()
	elif total>_observed:
		_earned=mini(_required,_earned+total-_observed)
		_observed=total
		charge=float(_earned)/_required

func in_reach(foe: Dictionary, center: Vector2) -> bool:
	return foe.hp>0 and not foe.get("lab",false) and foe.at.distance_squared_to(center)<=RADIUS*RADIUS

func cast(from_hero := false) -> bool:
	if g.map_id!=MAIN.MAP_ID or g.siege.phase!="wave" or get_tree().paused: return false
	if not g.play_focused or g.hp<=0 or g.siege.fire<=0 or age>=0.0: return false
	_count_defeats()
	if charge<1.0: return false
	var center: Vector2=g.position_xz if from_hero else Vector2.ZERO
	if not g.siege.enemies.any(in_reach.bind(center)):
		missed=.8
		cast_blocked.emit()
		return false
	origin=center
	position=Vector3(center.x,g.ground(center),center.y)
	var stage:=clampi(g.siege.wave-1,0,11)
	_power=72+3*stage
	_required=20+2*stage
	_earned=0
	charge=0.0
	missed=0.0
	age=0.0
	_show_front()
	show()
	g.camp_life.absorb()
	cast_started.emit()
	return true

func tick(dt: float) -> void:
	if g.map_id!=MAIN.MAP_ID or g.siege.phase!="wave" or get_tree().paused: return
	_count_defeats()
	missed=maxf(0.0,missed-dt)
	if age<0.0: return
	var old_age:=age
	age+=dt
	if old_age<TRAVEL:
		_sweep(front)
		# Kills earn the usual experience, but cannot power another blast.
		_observed=g.arcade_horde.cleared_groups
	if age>=TRAVEL+AFTERGLOW:
		age=-1.0
		_struck.clear()
		hide()
	else:
		_show_front()

func _sweep(radius: float) -> void:
	# Called *before* siege.tick prunes the dead and starts planning motion.
	# Use the common damage entry for shields, boss phases, reactions and rewards.
	for foe: Dictionary in g.siege.enemies:
		if not in_reach(foe,origin) or _struck.has(foe.id): continue
		var distance: float=foe.at.distance_to(origin)
		if distance>radius: continue
		_struck[foe.id]=true
		var boss: bool=foe.threat==6 or foe.get("warlord",false) or foe.get("arcade_elite",false)
		var damage:=_power-roundi(20.0*smoothstep(3.0,RADIUS,distance))
		if boss: damage=mini(damage,maxi(1,floori(foe.max_hp*.05)))
		g.siege._damage(foe,damage*foe.get("initial_units",1),origin,not boss)

func _show_front() -> void:
	if not _seal: return
	var radius:=front
	var fade:=intensity
	for material: ShaderMaterial in [_seal,_burst,_plumes]:
		material.set_shader_parameter("radius",radius)
		material.set_shader_parameter("age",age)
		material.set_shader_parameter("intensity",fade)

func _layer(mesh: Mesh, shader: Shader) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=shader
	var layer:=MeshInstance3D.new()
	layer.mesh=mesh
	layer.material_override=material
	layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb=AABB(Vector3(-16,-9,-16),Vector3(32,24,32))
	add_child(layer)
	return material

func _embers() -> ArrayMesh:
	# Bake lanes once. Each triangle travels and curls in the vertex shader;
	# no spawning Nodes, tweens, or consuming random numbers from combat.
	var rng:=RandomNumberGenerator.new()
	rng.seed=1804
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	const LANES := 432
	for i in LANES:
		var angle:=TAU*(i+rng.randf())/LANES
		var lane:=Vector3(cos(angle),float(i%3),sin(angle))
		var seed_pair:=Vector2(rng.randf(),rng.randf())
		for uv: Vector2 in [Vector2(-1,0),Vector2(1,0),Vector2(0,1)]:
			mesh.set_uv(uv)
			mesh.set_uv2(seed_pair)
			mesh.add_vertex(lane)
	return mesh.commit()


# Three sets of wind-blown curls at different distances behind the pressure
# front. The first eight columns start on the inlaid points of the hearth.
func _plume_mesh() -> ArrayMesh:
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 72:
		var seed_pair:=Vector2(fposmod(i*.618034,1.),fposmod(i*.373113,1.))
		var angle:=TAU*i/8 if i<8 else TAU*(i-8+seed_pair.x*.67)/64
		var lane:=Vector3(cos(angle),0. if i<8 else 1.+i%3,sin(angle))
		for uv: Vector2 in [Vector2.ZERO,Vector2.DOWN,Vector2.RIGHT,
				Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			mesh.set_uv(uv)
			mesh.set_uv2(seed_pair)
			mesh.add_vertex(lane)
	return mesh.commit()
