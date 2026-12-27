extends MultiMeshInstance3D
## A short history of real impacts. One shared draw, no colliders, timers or
## references to the original victim. All dates are on the siege clock.
const LENS = preload("res://scenes/frontier_lens.gd")
const LIMIT := 24
const PER_TICK := 8
enum Kind { STONE, FIRE, ICE, LIGHTNING, ACID, RIFT, RESONANCE }
const SECONDS := [1.32, 3.25, 2.64, 1.18, 2.36, 1.86, 1.24]
var history: Array[Dictionary] = []
var _siege: Node3D
var _stamp := -1.0
var _added := 0
var _last := -1.0

func setup(battle: Node3D) -> void:
	name="ImpactMarks"
	_siege=battle
	process_mode=PROCESS_MODE_ALWAYS
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pool:=MultiMesh.new()
	pool.transform_format=MultiMesh.TRANSFORM_3D
	pool.mesh=BoxMesh.new()
	pool.use_custom_data=true
	pool.instance_count=LIMIT
	pool.visible_instance_count=0
	multimesh=pool
	var ink:=ShaderMaterial.new()
	ink.shader=preload("res://scenes/impact_marks.gdshader")
	ink.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))
	ink.render_priority=-14
	material_override=ink
	reset()

func reset() -> void:
	set_process(false)
	history.clear()
	_stamp=-1.
	_last=-1.
	_added=0
	multimesh.visible_instance_count=0

func deposit(p: Vector3, kind: Kind, radius: float, major: bool) -> void:
	if LENS.quality!=LENS.Quality.CINEMA: return
	var t:float=_siege.elapsed
	if t!=_stamp:
		_stamp=t
		_added=0
	if _added>=PER_TICK: return
	if p.distance_squared_to(_siege.g.cam.global_position)>3600.: return
	var floor_p:Vector3=_siege._world(Vector2(p.x,p.z),0.)
	if p.y-floor_p.y>2.2: return
	var size:=clampf(radius*1.08+.43,.75,4.7 if major else 3.2)
	# Suppress duplicate contacts on the same target from beam and burst,
	# and keep an entire battery from repeatedly whitening the same ground.
	for i in range(history.size()-1,-1,-1):
		var other:=history[i]
		var distance:=floor_p.distance_squared_to(other.center)
		if other.kind!=kind or distance>pow(minf(size,other.radius)*.54,2): continue
		if t-other.start<.24 and other.radius>=size*.9: return
		history.remove_at(i)
		break
	if history.size()>=LIMIT: history.pop_front()
	var life:float=SECONDS[kind]*(1. if major or size>=1.8 else .66)
	history.append({"center":floor_p,"radius":size,"kind":kind,"start":t,"life":life,
		"seed":fposmod(p.x*.716+p.z*.329+t*.841,1.)})
	_added+=1
	_last=-1.
	set_process(true)

func _process(_dt: float) -> void:
	var t:float=_siege.elapsed
	if LENS.quality!=LENS.Quality.CINEMA or t<_last:
		reset()
		return
	if t==_last: return
	_last=t
	var n:=0
	for i in range(history.size()-1,-1,-1):
		var hit:=history[i]
		var age:float=(t-hit.start)/hit.life
		if age>=1.:
			history.remove_at(i)
			continue
		var r:float=hit.radius
		var axes:=Basis.from_scale(Vector3(2.*r,1.4,2.*r))
		multimesh.set_instance_transform(n,Transform3D(axes,hit.center))
		multimesh.set_instance_custom_data(n,Color(hit.kind/8.,age,hit.seed,1.))
		n+=1
	multimesh.visible_instance_count=n
	if n==0: set_process(false)
