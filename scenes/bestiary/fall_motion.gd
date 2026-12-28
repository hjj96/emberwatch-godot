extends RefCounted
## The artist's Death clip defines the silhouette and the ground pose. Keep
## both. Add inertia at the extremities, then drive the fall, rebound and
## landing sound from one contact marker. A dying rig never returns to idle.
const EnemyFall = preload("res://scenes/enemy_fall.gd")
var rig: Skeleton3D
var player: AnimationPlayer
var start_pose: Array[Transform3D] = []
var contact: float
var length: float
var impact: float
var settle: float
var blend: float
var fall: EnemyFall

func play(collapse: Tween, actor: Node3D, landed: Callable, flight: EnemyFall) -> void:
	rig=actor.rig
	player=actor.player
	fall=flight
	contact=actor._fall_frame/30.
	length=player.get_animation(&"Death").length
	var mass: float=actor._mass
	impact=contact*lerpf(.83,1.12,mass)
	settle=(length-contact)*lerpf(.86,1.05,mass)
	blend=lerpf(.106,.165,mass)
	for i in rig.get_bone_count(): start_pose.append(rig.get_bone_pose(i))
	# Some cast-only channels, e.g. a contracted pupil or a hidden dart,
	# have no corresponding track in Death.
	rig.reset_bone_poses()
	player.play(&"Death",0.)
	_sample(0.)
	collapse.tween_method(_sample,0.,impact+settle,impact+settle)
	if landed.is_valid(): collapse.parallel().tween_callback(landed).set_delay(impact)
	collapse.tween_interval(.085)

func _sample(sec: float) -> void:
	if not start_pose.is_empty(): rig.reset_bone_poses()
	if sec<=impact:
		var t:=sec/impact
		# Brief resistance, acceleration through the tipping point.
		player.seek(contact*(t-.088*sin(t*PI)),true)
	else:
		player.seek(minf(length,contact+(sec-impact)*(length-contact)/settle),true)
	if fall:
		fall.skinned_pose(minf(1.,sec/impact))
		if sec>=impact: fall=null
	if start_pose.is_empty(): return
	var mix:=smoothstep(.0,blend,sec)
	if mix>=1.:
		start_pose.clear()
		return
	for i in start_pose.size():
		var goal:=rig.get_bone_pose(i)
		rig.set_bone_pose(i,start_pose[i].interpolate_with(goal,mix))

# Bake secondary motion once per species on top of the original keys. The
# impact offset propagates from the body to plumes, antennae, jaws and gear.
static func build(id: String, skeleton: Skeleton3D, src: Animation, marker: float) -> Animation:
	var clip:=src.duplicate() as Animation
	var prefix:=String(src.track_get_path(0)).get_slice(":",0)+":"
	for i in skeleton.get_bone_count():
		var bone:=String(skeleton.get_bone_name(i))
		var kick:=_inertia(bone,id)
		if kick.is_zero_approx(): continue
		var path:=NodePath(prefix+bone)
		var original:=src.find_track(path,Animation.TYPE_ROTATION_3D)
		var track:=clip.find_track(path,Animation.TYPE_ROTATION_3D)
		if track>=0: clip.remove_track(track)
		track=clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,path)
		var rest:=skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		var lag:=.027*float(i%5)
		var count:=ceili(src.length*30.)
		for j in count+1:
			var t:=minf(src.length,j/30.)
			var pose:=src.rotation_track_interpolate(original,t) if original>=0 else rest
			var u:=t/marker
			var impulse:=smoothstep(.03+lag,.38+lag,u)*(1.-smoothstep(.48+lag,.94,u))
			var after:=clampf((t-marker)/(src.length-marker),0.,1.)
			# On impact the free end catches up, wobbles, then lies still.
			var ring:=sin(TAU*(after*1.52-lag))*pow(1.-after,2.)*smoothstep(0.,.08,after)
			var twist:=kick*(PI/180.)*(impulse-.58*ring)
			clip.rotation_track_insert_key(track,t,pose*Quaternion.from_euler(twist))
	return clip

static func _inertia(bone: String, id: String) -> Vector3:
	var sign_x: float=-1. if bone.ends_with("L") or "-1" in bone or bone.ends_with("0") else 1.
	match bone:
		"Head","HeadA","Skull","Crown","Visage","Helmet","Queen","Bull","Cyclops","Mammoth":
			return Vector3(12.,-9.,-5.)
		"HeadB": return Vector3(-14.,21.,10.)
		"GripL","GripR","HandL","HandR","Hand1","Hand-1","GauntletL","GauntletR","FistL","FistR":
			return Vector3(-17.,9.*sign_x,21.*sign_x)
		"Jaw","Mandible","Chin","Fangs","Maw","Grin","LowerJaw","Bite0","Bite1","Bite2":
			return Vector3(-22.,3.,0.)
		"Diadem","Knot","Sprout","CapHinge","Lid","DaggerL","DaggerR","Crest","Hood","Pennant","Trunk":
			return Vector3(14.,-8.,18.*sign_x)
		"Clapper","Payload","Lantern","Tongue","Talisman","DungeonKey","Bookmark","Chain","WarCape":
			return Vector3(22.,6.,17.)
		"Chimney-1","Chimney1","Handle0","Handle1","Strut0","Strut1","Armrest0","Armrest1","Cover0","Cover1":
			return Vector3(-6.,0.,12.*sign_x)
		"Ram","Bow","Spring-1","Spring1","Liquid","Droplet","SwallowedSkull","Mask","Hook","CircularSaw":
			return Vector3(14.,0.,-5.) if id!="55-grinder" else Vector3(0.,0.,-64.)
		"Turret","LogFist0","LogFist1","Anchor","Labrys","Tail","DevilTail","Barb","HookedTail","Coil4":
			return Vector3(-14.,16.*sign_x,5.)
	for group in ["Wing","Hindwing","Fin","Train","Petal","Shroud","Ear","BatWing","Pincer","Scythe","Braid","Pennon","Silk","Branch"]:
		if bone.begins_with(group): return Vector3(-10.,16.*sign_x,22.*sign_x)
	if bone.begins_with("Curl") or bone.begins_with("Viper") or bone.begins_with("Adder") or bone.begins_with("Link"):
		return Vector3(13.,14.*sign_x,11.*sign_x)
	return Vector3.ZERO
