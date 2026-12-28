extends RefCounted
## Record the active weapon edge in world space. Only the fast forward
## stroke writes samples. Recovery leaves the arc hanging for a few frames.
const EDGE := Vector3(0,.551,-.624)
const LIFE := .158
const STEP := 1.0/180.0
const MAX_POINTS := 64
const T = preload("res://scenes/hero/techniques.gd")
const SMITH = preload("res://scenes/hero/smith.gd")
const COPPER := Color("#eb7025")
const AMBER := Color("#ffb438")
const LIGHT := Color("#fff9d8")

var hand: Node3D
var blade: Node3D
var axe: Node3D
var weapon:=T.AXE
var tip:=EDGE
var spin:=false
var edge_local: Vector3
var points := PackedVector3Array()
var spans := PackedFloat32Array()
var started := -INF
var previous := -INF
var frame: Transform3D

# The imported axe floats 35 cm in front of the fist. Seat the shaft
# inside the hand, preserving PalmR for repair tools and Mjölnir.
static func setup_grip(actor: Node3D) -> void:
	var tool:=actor.find_child("Floating axe*",true,false) as Node3D
	if tool: tool.position=Vector3(-.055,-.047,-.098)

func setup(actor: Node3D) -> void:
	hand=actor.find_child("HandR",true,false) as Node3D
	blade=actor.find_child("Floating axe*",true,false) as Node3D
	axe=blade
	if hand and blade:
		edge_local=hand.to_local(blade.to_global(EDGE))*hand.scale

func _select(id:int) -> void:
	clear()
	weapon=id
	blade=axe if id==T.AXE else hand.get_node_or_null(["","Blade","Spear","Maul"][id]) as Node3D
	tip=EDGE if id==T.AXE else SMITH.TIPS[id]
	if blade: edge_local=hand.to_local(blade.to_global(tip))*hand.scale

func clear() -> void:
	points.clear()
	spans.clear()
	started=-INF
	previous=-INF

func _append(point: Vector3) -> void:
	var dist:=0.0 if points.is_empty() else points[-1].distance_to(point)
	if points.size()>0 and dist<.008: return
	if points.size()>=MAX_POINTS:
		points.remove_at(0)
		spans.remove_at(0)
	points.append(point)
	spans.append(dist if spans.is_empty() else spans[-1]+dist)

func sample(time: float, motion: RefCounted, style: StringName) -> bool:
	if not is_instance_valid(hand): return false
	if weapon!=motion.weapon: _select(motion.weapon)
	spin=weapon==T.SWORD and motion.chain_step==2
	if not is_instance_valid(blade) or not blade.is_visible_in_tree():
		clear()
		return false
	var parent:=hand.get_parent_node_3d().global_transform
	if started!=motion.strike_from or time<previous or frame.origin.distance_squared_to(parent.origin)>6.25:
		clear()
		started=motion.strike_from
	if time<=previous: return points.size()>1
	var contact: float=motion.strike_contact
	var wind:=.74 if style==&"overhead" else .58 if style==&"rising" else .51
	if spin: wind=.45
	elif weapon==T.SPEAR: wind=.66
	var start:=lerpf(started,contact,wind)
	var stop:=lerpf(contact,motion.strike_end,.55 if spin else .115 if weapon==T.SPEAR else .17 if style==&"overhead" else .20)
	var a:=maxf(previous,start)
	var b:=minf(time,stop)
	if b>=a and previous<stop:
		# Even at 30 Hz the chop can cross more than a metre in one frame.
		# Sub-sample its authored keys under the interpolated parent transform,
		# carrying through any additive offsets such as a mid-air tuck.
		var live: Array=motion.strike_pose(time).get("pose",[])
		if live.size()>9:
			var base_rot:=hand.rotation-Vector3(live[2],live[3],live[4])
			var base_pos:=hand.position-Vector3(live[9],live[5],live[6])
			var steps:=clampi(ceili((b-a)/STEP),1,MAX_POINTS-1)
			for i in range(0 if points.is_empty() else 1,steps+1):
				var t:=lerpf(a,b,float(i)/steps)
				if i==steps and time<=stop:
					_append(blade.to_global(tip))
					continue
				var key: Array=motion.strike_pose(t).pose
				var root:=parent if previous==-INF else frame.interpolate_with(parent,inverse_lerp(previous,time,t))
				var wrist:=Basis.from_euler(base_rot+Vector3(key[2],key[3],key[4]),hand.rotation_order)
				_append(root*(base_pos+Vector3(key[9],key[5],key[6])+wrist*edge_local))
	frame=parent
	previous=time
	return points.size()>1

func draw(fx: Node3D, camera: Camera3D, style: StringName, age: float) -> void:
	var heavy:=style==&"overhead"
	var upper:=style==&"rising"
	var width:=.54 if heavy else .39 if upper else .43
	if weapon==T.SPEAR: width=.246 if not heavy else .33
	elif weapon==T.MAUL: width=.68 if heavy else .59
	elif spin: width=.52
	var fade:=(1.0-smoothstep(.094 if spin else .058,LIFE,age))*smoothstep(0,.68,spans[-1])
	var tail:=smoothstep(.045 if spin else .007,.16,age)*.92
	var rim:=AMBER if not heavy else Color("#ff9438")
	var ink:=COPPER
	if weapon!=T.AXE:
		rim=T.TINT[weapon]
		ink=T.DARK[weapon]
	var last_edge:=Vector3.ZERO
	var last_width:=Vector3.ZERO
	var last_alpha:=0.0
	var last_u:=0.0
	for i in points.size():
		var p:=points[i]
		var tangent:=points[min(i+1,points.size()-1)]-points[max(i-1,0)]
		var normal:=tangent.cross(p.direction_to(camera.global_position)).normalized()
		if normal.dot(last_width)<0.0: normal=-normal
		var u:=clampf(inverse_lerp(tail,1.,(spans[i]-spans[0])/(spans[-1]-spans[0])),0.,1.)
		var shape:=sin(PI*u)*.82+u*.16
		var w:=normal*width*shape
		var alpha:=fade*smoothstep(0,.24,u)*(1.-smoothstep(.86,1.,u)*.5)
		if i>0 and u>0.:
			# Broad coloured wash, a white-hot bevel, and a separate narrow
			# filament. Their tips close back onto the real blade.
			fx._quad(last_edge-last_width*.73,p-w*.73,p,last_edge,
				Color(ink,0),Color(ink,0),Color(rim,alpha*.94),Color(rim,last_alpha*.94))
			fx._quad(last_edge,p,p+w*.22,last_edge+last_width*.22,
				Color(LIGHT,last_alpha),Color(LIGHT,alpha),Color(rim,alpha*.82),Color(rim,last_alpha*.82))
			if u>.14 and last_u<.84:
				var lane:=.52 if upper else -.88
				var line:=.116 if heavy else .072
				fx._quad(last_edge+last_width*lane,p+w*lane,p+w*(lane+line),last_edge+last_width*(lane+line),
					Color(rim,last_alpha*.46),Color(rim,alpha*.46),Color(LIGHT,alpha*.74),Color(LIGHT,last_alpha*.74))
		last_width=w
		last_edge=p
		last_alpha=alpha
		last_u=u
