extends Node3D
## Зов очага. Simulation and both effects share the siege clock, including pauses.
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
var missed := 0.0
var _required := FIRST
var _earned := 0
var _observed := 0
var _struck := {}
var _power := 0
var _seal: ShaderMaterial
var _burst: ShaderMaterial

func setup(game: Node3D) -> void:
	g=game
	reset()
	if DisplayServer.get_name()=="headless" or g.map_id!=MAIN.MAP_ID: return
	# Frontier's central 30 m clearing is level. Draw above the road stones
	# with the depth test intact so troops and fortifications stay legible.
	var plane := PlaneMesh.new()
	plane.size=Vector2.ONE*2.0
	_seal=_layer(plane,preload("res://scenes/hearth_call.gdshader"))
	_burst=_layer(_embers(),preload("res://scenes/hearth_burst.gdshader"))
	_burst.render_priority=1

func reset() -> void:
	hide()
	age=-1.0
	missed=0.0
	charge=0.0
	_required=FIRST
	_earned=0
	_observed=g.arcade_horde.total_kills
	_struck.clear()

func _count_defeats() -> void:
	# award() already excludes lab units and the counter survives a wave change.
	var total: int=g.arcade_horde.total_kills
	if total<_observed:
		reset()
	elif total>_observed:
		_earned=mini(_required,_earned+total-_observed)
		_observed=total
		charge=float(_earned)/_required

func _eligible(foe: Dictionary) -> bool:
	return foe.hp>0 and not foe.get("lab",false) and foe.at.length_squared()<=RADIUS*RADIUS

func cast() -> bool:
	if g.map_id!=MAIN.MAP_ID or g.siege.phase!="wave" or get_tree().paused: return false
	if not g.play_focused or g.hp<=0 or g.siege.fire<=0 or age>=0.0: return false
	_count_defeats()
	if charge<1.0: return false
	if not g.siege.enemies.any(_eligible):
		missed=.8
		cast_blocked.emit()
		return false
	var stage:=clampi(g.siege.wave-1,0,11)
	_power=72+3*stage
	_required=20+2*stage
	_earned=0
	charge=0.0
	missed=0.0
	age=0.0
	_show_front(0.0)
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
	var radius:=RADIUS*minf(1.0,age/TRAVEL)
	if old_age<TRAVEL:
		_sweep(radius)
		# Kills earn the usual coins and experience, but cannot power another blast.
		_observed=g.arcade_horde.total_kills
	if age>=TRAVEL+AFTERGLOW:
		age=-1.0
		_struck.clear()
		hide()
	else:
		_show_front(radius)

func _sweep(radius: float) -> void:
	# Called *before* siege.tick prunes the dead and starts planning motion.
	# Use the common damage entry for shields, boss phases, reactions and rewards.
	for foe: Dictionary in g.siege.enemies:
		if not _eligible(foe) or _struck.has(foe.id): continue
		var distance: float=foe.at.length()
		if distance>radius: continue
		_struck[foe.id]=true
		var boss: bool=foe.threat==6 or foe.get("warlord",false) or foe.get("arcade_elite",false)
		var damage:=_power-roundi(20.0*smoothstep(3.0,RADIUS,distance))
		if boss: damage=mini(damage,maxi(1,floori(foe.max_hp*.05)))
		g.siege._damage(foe,damage,Vector2.ZERO,not boss)

func _show_front(radius: float) -> void:
	if not _seal: return
	var fade:=1.0-smoothstep(TRAVEL,TRAVEL+AFTERGLOW,age)
	for material: ShaderMaterial in [_seal,_burst]:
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
	layer.custom_aabb=AABB(Vector3(-16,-1,-16),Vector3(32,7,32))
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
