extends RefCounted
## A visual trajectory for the actor after the combat record has been removed.
## One tween owns the original rig, including when its pivots feed MultiMeshes.
const Hit = preload("res://scenes/orc_hit_acting.gd")

var body: Node3D
var start: Transform3D
var target: Vector3
var axis: Vector3
var yaw: float
var turn: float
var contact: float
var bank: float
var arc: float
var force: float
var style: StringName
var duration := .44
var family: String
var skinned: bool
var joints: Array[Node3D] = []
var initial: Array[Transform3D] = []
var rest: Array[Transform3D] = []
var face: float
var landing: float
var grip := Vector3(-.03,-1.51,-.03)
var bow := false
var hit: Hit
var clock: float

func _init(game: Node3D, foe: Dictionary, push: Vector2, energy: float, recoil: Dictionary, now: float) -> void:
	body = foe.node
	start = body.transform
	yaw = body.rotation.y
	family = foe.family
	skinned = foe.has("bestiary")
	clock = now
	style = recoil.get("style",&"")
	var away := push if not push.is_zero_approx() else Vector2.DOWN.rotated(-yaw)
	axis = Vector3(away.y,0,-away.x)
	# Fall on the back or the belly, whichever needs the smaller shoulder turn.
	turn = wrapf(atan2(away.x,away.y)-yaw,-PI*.5,PI*.5)
	face = 1. if away.dot(Vector2.DOWN.rotated(-yaw-turn))>=0 else -1.
	bank = -1.0 if int(foe.march_id)%2==0 else 1.0
	# Separate shoulder contact within the existing lifetime, even in a volley.
	contact = (.76 if style==&"overhead" else .86 if style==&"rising" else .81)+.022*(int(foe.march_id)%4)
	var weight := .52 if family=="champion" else .75 if family=="brute" else 1.0
	if foe.get("warlord",false) or String(foe.get("bestiary","")).begins_with("B"): weight=.21
	force = weight*energy
	arc = .53*force
	var distance := 1.55*force
	if not recoil.is_empty():
		arc = recoil.height
		distance = float(recoil.speed)*float(recoil.duration)*.94
		duration = float(recoil.duration)+.13
	if skinned:
		# The Death clips already move the chest away from the hips.
		distance *= .69
		arc *= .76
	if family=="flyer": arc *= .42
	var projected: Vector2 = foe.at
	var radius: float = foe.stats.radius
	var limit := float(game.data.meta.limit)-radius
	var steps := 8 if not recoil.is_empty() else ceili(distance/.42)
	for i in steps:
		var mark: Vector2 = (foe.at+away*(distance*(i+1)/steps)).clamp(Vector2.ONE*-limit,Vector2.ONE*limit)
		if game._blocked(projected,mark,0.0,radius): break
		projected = mark
	target = Vector3(projected.x,game.ground(projected),projected.y)
	if skinned: return
	# Keep the authored impulse and travel distance. Give the shoulders,
	# heels and equipment their own time to catch up before the ash pass.
	landing=duration+.095
	if family=="champion": landing+=.14
	elif family=="brute": landing+=.11
	elif family=="flyer": landing=maxf(.5,sqrt(maxf(0.,start.origin.y-target.y)*.19))
	hit = foe.get("hurt_acting")
	if not hit and game.position_xz.distance_squared_to(foe.at)>29.0*29.0: return
	# Capture the last visible pose, even midway through a leap or swing.
	var parts: Dictionary = foe.parts
	if family=="brute":
		for i in 8:
			if parts.has("Leg%d"%i): _capture(parts["Leg%d"%i][0])
	elif family=="flyer":
		for key in ["WingL","WingR"]:
			if parts.has(key): _capture(parts[key][0])
	elif family=="bone":
		if foe.has("skeleton_rig"):
			_capture(foe.skeleton_rig.skull,foe.skeleton_rig.head_rest)
			_capture(foe.skeleton_rig.chest,foe.skeleton_rig.chest_rest)
			for key in ["HandL","HandR","FootL","FootR"]: _part(parts[key])
	else:
		# Lay the broad side of the carried tool on the ground. These
		# rotations use the local handle axes, different on each kit.
		bow=foe.get("carries_bow",false)
		if family=="mage": grip=Vector3(.09,-1.20,.06)
		elif family=="champion": grip=Vector3(.08,-1.42,.02)
		elif foe.get("short_blade",false): grip=Vector3(-.03,-1.38,-.38)
		elif bow or foe.get("thrower",false): grip=Vector3(.04,-.06,-.76)
		for key in ["HandL","HandR","FootL","FootR","HeadPivot","BodyPivot"]:
			if parts.has(key): _part(parts[key])

func _part(data: Array) -> void:
	_capture(data[0],Transform3D(Basis.from_euler(data[2]).scaled_local(data[0].scale),data[1]))

func _capture(joint: Node3D, base := Transform3D.IDENTITY) -> void:
	joints.append(joint)
	initial.append(joint.transform)
	rest.append(base)

# Sample to the authored first contact. The clip owns its own rebound and rest.
func skinned_pose(t: float) -> void:
	var age := minf(1.0,t*1.72)
	var impulse := 4.0*age*(1.0-age)
	var sling := smoothstep(0,.35,t)*(1.0-smoothstep(.35,.91,t))
	var heading := yaw+turn*minf(1.0,force)*.63*smoothstep(.04,.77,t)
	# Carry the impulse through the crouch in Death. Returning upright as
	# soon as the feet come down would split one hit into two separate falls.
	var tip := (.6*impulse+.75*sling)*force*(.31 if style==&"rising" else .18)
	var basis := Basis(axis,tip)*Basis(Vector3.UP,heading+bank*sling*.23*force)
	if t<.14: basis=start.basis.orthonormalized().slerp(basis,smoothstep(0,.14,t))
	var pos := start.origin.lerp(target,1.0-pow(1.0-t,3.0))
	pos.y += impulse*arc
	body.transform = Transform3D(basis.scaled_local(start.basis.get_scale()),pos)

func sample(t: float) -> void:
	var fly := minf(t/contact,1.0)
	var bounce := maxf((t-contact)/(1.0-contact),0.0)
	var kick := 4.0*bounce*(1.0-bounce)*(.64 if family=="champion" else 1.)
	var swept := 4.0*fly*(1.0-fly)
	var drift := 1.0-(1.0-t)*(1.0-t)
	var pos := start.origin.lerp(target,drift)
	pos.y = lerpf(start.origin.y,target.y,fly*fly)+arc*swept
	var spin := smoothstep(.015,contact,t)
	var heading := yaw+turn*spin+bank*swept*(.37 if style==&"side" else .15)
	var size := start.basis.get_scale()
	var roll: Basis
	if family=="brute":
		# Roll the shell about its centre. The leg pairs close in a wave.
		var angle := PI*(spin+.04*kick)
		roll = Basis(axis,angle)*Basis(Vector3.UP,yaw)
		pos.y += size.y*(.60*(1.0-cos(angle))+.085*kick)
		for i in joints.size():
			var curl := smoothstep(.02+.046*(i%4),.65,t)
			var sign_x := signf(initial[i].origin.x)
			joints[i].basis = Basis(Vector3.BACK,-sign_x*(1.25*curl-.31*kick))*initial[i].basis
	elif family=="flyer":
		# One wing stalls before the other, then the membranes flare at impact.
		roll = Basis(axis,.49*swept)*Basis(Vector3.UP,yaw+bank*spin*.90)
		pos.y += size.y*(.41*fly+.09*kick)
		for i in joints.size():
			var fold := smoothstep(.07*i,.48,t)*(1.0-smoothstep(.62,.95,t))
			var flutter := (.34-.15*i)*kick
			joints[i].basis = Basis(Vector3.BACK,signf(initial[i].origin.x)*(1.17*fold+.15*spin+flutter))*initial[i].basis
	else:
		var fall := spin if style==&"rising" else smoothstep(.12 if family=="champion" else .04,contact,t)
		var angle := fall*PI*.5+.055*kick
		roll = Basis(axis,angle)*Basis(Vector3.UP,heading)
		# The standing origin is at the soles. Prop up the spine by the depth
		# of the torso as the shoulder turns into the ground.
		var tuck := smoothstep(0,.27,t)*(1.0-smoothstep(.27,.69,t)) if style==&"overhead" else 0.0
		pos.y += size.y*(.46*fall+.063*kick-.14*tuck)
		if hit and hit.active: hit.sample(clock+duration*t,true)
		if joints.size()==6:
			if family=="bone": _scatter(t,swept,kick)
			else: _sprawl(t,swept,kick)
	if t<.13: roll=start.basis.orthonormalized().slerp(roll,smoothstep(0,.13,t))
	body.transform = Transform3D(roll.scaled_local(size),pos)

func _sprawl(t: float, swept: float, kick: float) -> void:
	# Continue the flinch through the wrists, then let the leading heel and
	# head catch up. Blend out of a mid-swing pose, not towards another guard.
	for i in 4:
		var side := 1.0 if i%2==0 else -1.0
		var lead := 1.0 if side==bank else .35
		var weight := smoothstep(.13+.084*lead,.72+.14*lead,t)
		var goal: Vector3
		var twist: Vector3
		if i<2:
			goal = Vector3(side*(1.03+.12*swept),.82+lead*(.54+.36*swept),face*(-.21+.36*swept+.085*kick))
			twist = grip if i==1 else Vector3(-.21,1.15,.07) if bow else Vector3(.04,.06,.76)
			twist.z+=side*(.49*swept+.18*kick)
		else:
			var heel:= -.21 if face>0 else .075
			goal = Vector3(side*.48,.18+lead*.36*swept,heel+face*lead*(.46*swept+.21*kick))
			twist = Vector3(-.27*lead,.20*side,.34*side)
		var source := joints[i].transform if hit and hit.active else initial[i]
		var end := Transform3D(Basis.from_euler(twist).scaled_local(initial[i].basis.get_scale()),goal)
		joints[i].transform = source.interpolate_with(end,weight)
	# Release the loaded chest even if the fatal blow caught an overhead
	# strike. The head trails the rib cage and rolls on the second bounce.
	var skull:=rest[4]
	skull.origin.z+=-.081 if face>0 else .015
	skull.basis*=Basis(Vector3.UP,bank*(.49-.23*kick))
	var chest:=rest[5]
	chest.origin.z+=.068 if face>0 else .016
	chest.basis*=Basis(Vector3.FORWARD,bank*(.14*swept-.068*kick))
	joints[4].transform=initial[4].interpolate_with(skull,smoothstep(.22,.89,t))
	joints[5].transform=initial[5].interpolate_with(chest,smoothstep(.11,.66,t))

func _scatter(t: float, swept: float, kick: float) -> void:
	# The loose skull twists after the ribs land. Let the sword arm and
	# boots splay independently, even when interrupted midway through a cut.
	for i in 6:
		var side:=1. if i%2==0 else -1.
		var goal:=rest[i]
		if i==0:
			goal.origin.x+=bank*(.16+.10*kick)
			goal.basis*=Basis(Vector3.UP,bank*(.77-.32*kick))
		elif i==1:
			goal.origin.z+=.055 if face>0 else 0.
			goal.basis*=Basis(Vector3.FORWARD,-bank*.27*swept)
		else:
			goal.origin.x+=side*(.21+.1*kick)
			goal.origin.z=face*(-.18+.44*swept+.12*kick)
			if i<4:
				goal.origin.z+=.11
				goal.basis=Basis.from_euler(Vector3(-.38,.34,-.12) if i==2 else Vector3(-.72,-2.17,.95))
			else: goal.basis*=Basis(Vector3.BACK,side*.49)
		joints[i].transform=initial[i].interpolate_with(goal,smoothstep(.08+.026*i,.72+.035*i,t))
