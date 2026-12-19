extends Node3D
## Cosmetic local-time Mjolnir cues. Flight collision, attack cadence and
## the global clock remain owned by the gameplay scripts.
const MAX_LINKS := 8
const MAX_BURSTS := 4
const STEP_M := .38
const FADE := .17
var trail: Array[Vector3]=[]
var links: Array[MeshInstance3D]=[]
var trail_stage := ""
var last_sample := -5.0
var live_bursts := []
var metal: StandardMaterial3D
var return_ink: StandardMaterial3D
var ember: StandardMaterial3D
var wedge: BoxMesh
var cue_tag := ""
var cue_start := -5.0

func make_visuals() -> void:
	if not links.is_empty(): return
	metal=_paint(Color("#ceeffb"))
	return_ink=_paint(Color("#60cfff"))
	ember=_paint(Color("#ffd09b"))
	wedge=BoxMesh.new()
	wedge.size=Vector3.ONE
	for i in MAX_LINKS:
		var inst:=_new_piece()
		inst.hide()
		links.append(inst)

func _paint(tone: Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=tone
	return mat

func _new_piece() -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=wedge
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _place(n: Node3D, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	n.position=a.lerp(b,.5)
	if a.distance_squared_to(b)<.00001: return
	n.look_at(b,Vector3.RIGHT if absf(a.direction_to(b).y)>.98 else Vector3.UP)
	n.scale=Vector3(width,depth,a.distance_to(b))

func sample(a: Vector3,b: Vector3,stage: String,now: float) -> void:
	if a.distance_squared_to(b)<.00001: return
	if trail_stage!=stage or trail.is_empty():
		trail.assign([a])
		trail_stage=stage
		last_sample=-5.0
	if trail.back().distance_to(b)>=STEP_M:
		trail.append(b)
		last_sample=now
		if trail.size()>MAX_LINKS+1: trail.pop_front()

func clear_path() -> void:
	trail.clear()
	trail_stage=""
	for inst in links: inst.hide()

func clear_cues() -> void:
	clear_path()
	cue_tag=""
	cue_start=-5.0
	for group: Node3D in live_bursts:
		if not is_instance_valid(group): continue
		group.hide()
		group.queue_free()
	live_bursts.clear()

func refresh(now: float) -> void:
	if now-last_sample>FADE:
		if not trail.is_empty(): clear_path()
		return
	for i in links.size():
		var inst:=links[i]
		var j:=trail.size()-i-1
		inst.visible=j>0
		if j<=0: continue
		var strength: float=(1.0-float(i)/MAX_LINKS)*(1.0-smoothstep(.04,FADE,now-last_sample))
		inst.material_override=return_ink if trail_stage=="back" else metal
		_place(inst,trail[j-1],trail[j],(.17 if trail_stage=="back" else .095)*strength,.032*strength)

func cue(tag: String, point: Vector3, heading: Vector3, now: float) -> void:
	cue_tag=tag
	cue_start=now
	if links.is_empty(): return
	while live_bursts.size()>=MAX_BURSTS:
		var stale: Node3D=live_bursts.pop_front()
		if is_instance_valid(stale): stale.queue_free()
	var group:=Node3D.new()
	add_child(group)
	live_bursts.append(group)
	var local:=heading.normalized() if not heading.is_zero_approx() else Vector3.FORWARD
	var accent:=return_ink if tag in ["catch","back"] else ember
	for i in (6 if tag in ["catch","melee"] else 4):
		var kick := local.rotated(Vector3.UP,(float(i)-2.5)*.57)*.22
		var from := point+kick*.22
		var to := point+kick+Vector3.UP*(.16+.08*float(i%3))
		var chip:=_new_piece()
		chip.reparent(group,false)
		chip.material_override=accent if i%2==0 else metal
		_place(chip,from,to,.055,.05)
		var drift:=create_tween().set_parallel(true)
		drift.tween_property(chip,"position",chip.position+kick*1.7+Vector3.UP*.13,.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		drift.tween_property(chip,"scale",Vector3.ZERO,.21)
	var dispose:=create_tween()
	dispose.tween_interval(.22)
	dispose.tween_callback(func():
		live_bursts.erase(group)
		if is_instance_valid(group): group.queue_free())

func pose_cue(now: float) -> float:
	var age:=now-cue_start
	if age<0.0 or age>.23 or cue_tag not in ["melee","catch"]: return 0.0
	return (1.0-smoothstep(0.0,.23,age))*sin(clampf(age/.055,0,1)*PI*.5)
