extends RefCounted
## World-space strokes appended to the same depth-tested surface as the axe.
## Keep references to the cue, not a second clock: time fields move contact.
const MELEE = preload("res://scenes/enemy_melee.gd")
const SOCKET = preload("res://scenes/bestiary/melee_socket.gd")
const MAX_TRACKED := 40
const MAX_VISIBLE := 12
const RANGE_SQ := 30.0 * 30.0
const LIFE := .175
const EDGE := Color("#fff1c8")
const GLOW := Color("#ff9855")
const WAKE := Color("#e35234",0.0)

var pending: Array[Dictionary] = []
var visible: Array[Dictionary] = []

func clear() -> void:
	pending.clear()
	visible.clear()

func track(foe: Dictionary, order: Dictionary, key: String, hero: Vector2) -> void:
	var distance := hero.distance_squared_to(foe.at)
	if distance > RANGE_SQ: return
	# Sorted only on a new swing. A crowd at the wall can't displace a
	# closer swing at the hero, even when they all attack in one frame.
	var index := pending.size()
	while index > 0 and distance < float(pending[index-1].distance): index -= 1
	if index >= MAX_TRACKED: return
	if pending.size() >= MAX_TRACKED: pending.pop_back()
	var skin := foe.has("bestiary")
	var blade: bool = not skin and order.get("armed",false) and foe.parts.has("HandR")
	var pair: bool = not skin and (foe.family == "brute" or (foe.family == "guardian" and order.get("slam",false)))
	var size := SOCKET.size_factor(foe) if skin else clampf(float(foe.stats.radius)*2.1,.72,1.55)
	var lead := .165 if foe.family == "guardian" or key == "hammer" else .11
	if blade: lead = (float(order.contact)-float(order.start))*(.31 if foe.family=="champion" else .21)
	var paths := [PackedVector3Array()]
	if pair: paths.append(PackedVector3Array())
	pending.insert(index,{"foe":foe,"order":order,"key":key,"distance":distance,"paths":paths,
		"size":size,"blade":blade,"lead":lead,"last":-INF,"age":0.0})

func _valid(s: Dictionary, age: float) -> bool:
	var f: Dictionary = s.foe
	if age >= LIFE or f.hp <= 0 or f.stun > 0 or not is_instance_valid(f.node) or not f.node.is_inside_tree():
		return false
	if s.key == "hammer": return f.node.skill.is_casting()
	if s.key == "bat_hunt" and s.order.get("blocked",false): return false
	if s.key == "" or is_same(s.order,f.get(s.key)): return true
	# Heavy/hero orders are removed on contact. An interrupted wind-up,
	# in contrast, never gets a strike stamp.
	return age >= 0.0 and float(f.strike)+.00001 >= float(s.order.contact)

func update(time: float, camera: Camera3D) -> void:
	visible.clear()
	if pending.is_empty(): return
	for i in range(pending.size()-1,-1,-1):
		var s: Dictionary = pending[i]
		var age := time-float(s.order.contact)
		# A contact on the current tick can differ from the accumulated
		# clock by a fraction of a microsecond. Match the damage window
		# before testing whether a removed order was interrupted.
		if age<0.0 and age>=-.000001: age=0.0
		if not _valid(s,age):
			pending.remove_at(i)
			continue
		s.age = age
	for s in pending:
		if visible.size() >= MAX_VISIBLE: break
		if s.age < -s.lead: continue
		var node: Node3D = s.foe.node
		if camera and camera.is_position_behind(node.global_position): continue
		if s.age > s.last:
			_sample(s)
			s.last = s.age
		if s.paths[0].size() >= 2: visible.append(s)

static func blade_edge(f: Dictionary) -> Vector3:
	if f.get("short_blade",false): return Vector3(-.323,.749,.405)
	if f.family=="champion": return Vector3(-.198,.482,1.069)
	if f.family=="bone": return Vector3(-.818,-.331,-.955)
	return Vector3(-.177,.423,.983)

# Use the exact wrist curve between displayed frames, including a fast first
# blow on a structure that has no separate wind-up. The local offsets are the
# outer blade vertices of the original HandR rigs.
func _blade(s: Dictionary, points: PackedVector3Array) -> void:
	var f: Dictionary = s.foe
	var rest: Array = f.parts.HandR
	var hand: Node3D = rest[0]
	var edge:=blade_edge(f)
	var stop := .24*(float(s.order.end)-float(s.order.contact))
	var a := maxf(-s.lead,s.last)
	var b := minf(s.age,stop)
	if b < a: return
	var count := clampi(ceili((b-a)*120.0),1,16)
	var parent := hand.get_parent_node_3d().global_transform
	for i in range(0 if points.is_empty() else 1,count+1):
		var t := lerpf(a,b,float(i)/float(count))
		if i==count and s.age<=stop:
			_append(points,hand.to_global(edge))
			continue
		var pose := MELEE.sample(f,s.order,float(s.order.contact)+t)
		if pose.is_empty(): continue
		var rot := Basis.from_euler(pose.wrist)*Basis.from_euler(rest[2],hand.rotation_order)
		_append(points,parent*(rest[1]+pose.hand+rot*(edge*hand.scale)))

func _append(path: PackedVector3Array, point: Vector3) -> void:
	if not point.is_finite(): return
	if not path.is_empty() and path[-1].distance_squared_to(point) < .0001: return
	if path.size() >= 24: path.remove_at(0)
	path.append(point)

func _tip(s: Dictionary, side: int) -> Vector3:
	var f: Dictionary = s.foe
	var node: Node3D = f.node
	if f.has("bestiary"): return SOCKET.sample(f,&"Skill" if s.key == "hammer" else &"Attack")
	match f.family:
		"guardian":
			var fist: Node3D = node.actor.find_child("Fist_R" if side == 0 else "Fist_L",true,false)
			return fist.global_position+node.global_basis.z*.38
		"brute":
			var leg: Node3D = f.parts["Leg0" if side == 0 else "Leg4"][0]
			# Track the front knee: the foot itself digs under the ground.
			return leg.to_global(Vector3(-.50 if side == 0 else .50,.20,-.41))
		"flyer":
			return node.to_global(Vector3(0,-.08,-.28))
	if f.parts.has("HandR"):
		var point := Vector3(-.34,1.41,.414) if f.family == "mage" else Vector3(0,.18,.09)
		return f.parts.HandR[0].to_global(point)
	return Vector3.INF

func _sample(s: Dictionary) -> void:
	if s.blade:
		_blade(s,s.paths[0])
		return
	var f: Dictionary = s.foe
	# Stop at the striking pose for punches and dives; don't draw the
	# retreat through the same path again.
	var end := .035 if f.has("bestiary") and s.key != "hammer" else .0
	if s.last >= end: return
	for i in s.paths.size():
		var path: PackedVector3Array = s.paths[i]
		var tip := _tip(s,i)
		if not tip.is_finite(): continue
		if path.is_empty() and s.age >= 0.0:
			# Instant structure contact, or wind-up skipped by a slow frame.
			# Backfill only a short approach to the actual striking point.
			var actor: Node3D = f.node
			var approach := actor.global_basis.z.normalized()*.46 + Vector3.UP*.38
			_append(path,tip+approach*float(s.size))
		_append(path,tip)

func draw(fx: Node3D, camera: Camera3D) -> void:
	for s in visible:
		var fade := smoothstep(-s.lead,-.012,s.age)*(1.0-smoothstep(.04,LIFE,s.age))
		var frost: bool=s.foe.get("bestiary","")=="B09-glacier"
		for path in s.paths:
			if path.size() >= 2: _ribbon(fx,camera,path,fade,float(s.size),frost)

# A thin cream cutting edge and a copper wake that narrows at both ends.
# Orient the width towards the viewer even for a straight thrust.
func _ribbon(fx: Node3D, camera: Camera3D, path: PackedVector3Array, fade: float, size: float, frost: bool) -> void:
	var edge:=Color("edffff") if frost else EDGE
	var glow:=Color("72eaff") if frost else GLOW
	var wake:=Color("438af5",0.) if frost else WAKE
	var eye := camera.global_position if camera else path[0]+Vector3.BACK
	var segments := clampi((path.size()-1)*2,6,14)
	var prev := path[0]
	var rim := prev
	var inner := prev
	var strength := .0
	var normal := Vector3.ZERO
	# Space the taper by distance, not time. A held weapon barely moves
	# through the wind-up, then covers most of the arc in a few frames.
	var distances := PackedFloat32Array([0.0])
	for k in range(1,path.size()):
		distances.append(distances[-1]+path[k-1].distance_to(path[k]))
	var width := minf(.22*size,distances[-1]*.31)
	var j := 0
	for i in range(1,segments+1):
		var u := float(i)/float(segments)
		var distance := u*distances[-1]
		while j < path.size()-2 and distances[j+1] < distance: j+=1
		var t := inverse_lerp(distances[j],distances[j+1],distance)
		var tip := path[j].cubic_interpolate(path[j+1],path[maxi(j-1,0)],path[mini(j+2,path.size()-1)],t)
		var across := (tip-prev).cross(eye-tip).normalized()
		if across.dot(normal) < 0: across = -across
		normal = normal.lerp(across,.68).normalized()
		var taper := pow(sin(PI*.99*u),.68)
		var w := width*taper
		var line := tip+normal*(w*.18)
		var tail := tip+normal*w
		var alpha := fade*taper
		fx._quad(prev,rim,line,tip,Color(edge,strength*.94),Color(glow,strength*.82),Color(glow,alpha*.82),Color(edge,alpha*.94))
		fx._quad(rim,inner,tail,line,Color(glow,strength*.82),wake,wake,Color(glow,alpha*.82))
		prev = tip
		rim = line
		inner = tail
		strength = alpha
