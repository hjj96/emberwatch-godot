extends SceneTree
## Sample the same fall curves with real Frontier rigs in either renderer.
const Fall = preload("res://scenes/enemy_fall.gd")
const Melee = preload("res://scenes/enemy_melee.gd")
var g: Node3D
var b: Node3D
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok: errors.append(message)

func _spawn(key: String) -> Dictionary:
	var entry := {"portal":0,"type":key,"x":1.0,"z":-7.5,"hp":42}
	if key=="bone":
		entry.type="runner"
		entry.bone=true
	if key.contains("-"):
		entry.bestiary=key
		entry.type=b.ThreatRoster.UNITS[key].type
	b.spawn_index+=1
	b._spawn(entry)
	var foe: Dictionary=b.enemies.back()
	foe.node.rotation.y=.27
	b._pose(foe,Vector2.UP,.04,1.0/60)
	return foe

func _fall(key: String, push: Vector2, style: StringName) -> float:
	var foe:=_spawn(key)
	var at: Vector2=foe.at
	var body: Node3D=foe.node
	var before:=body.transform
	var order:=Melee.recoil(foe,style,push,0,1.0) if style!=&"" else {}
	var fall:=Fall.new(g,foe,push,.78,order,1.0)
	var joint: Node3D=null if fall.joints.is_empty() else fall.joints[0]
	var rest:=joint.transform if joint else Transform3D.IDENTITY
	var span:=float(order.duration)+.13 if not order.is_empty() else .44
	_check(is_equal_approx(fall.duration,span),key+" changed lifetime")
	var height:=0.0
	for tick in 21:
		if fall.skinned: fall.skinned_pose(tick*.05)
		else: fall.sample(tick*.05)
		if tick==0: _check(body.transform.is_equal_approx(before),key+" launch discontinuity")
		if tick==9:
			height=body.position.y-before.origin.y
			if joint: _check(not joint.transform.is_equal_approx(rest),key+" frozen limb")
		_check(body.transform.is_finite() and body.scale.is_equal_approx(before.basis.get_scale()),key+" corrupted scale")
		_check(foe.at==at and foe.hp==42,key+" changed combat state")
	var displacement:=Vector2(body.position.x,body.position.z)-at
	_check(displacement.dot(push)>.1 and absf(displacement.cross(push))<.001,key+" wrong impact direction")
	var ground: float=g.ground(at+displacement)
	if fall.skinned:
		_check(absf(body.position.y-ground)<.001 and body.basis.y.is_equal_approx(Vector3.UP),key+" missed clip contact")
	elif key=="brute":
		_check(body.basis.y.normalized().y<-.95 and absf(body.position.y-ground-1.2*body.scale.y)<.01,"spider shell buried")
	elif key=="flyer":
		_check(absf(body.position.y-ground-.41*body.scale.y)<.01,"bat still airborne")
	else:
		var head:=body.basis.y.normalized()
		_check(head.dot(Vector3(push.x,0,push.y))>.98 and body.position.y-ground>.3,key+" buried or reversed fall")
	return height

func _run() -> void:
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	g=host.session
	g.updating=false
	b=g.siege
	await process_frame
	b.phase="wave"
	var rise:=_fall("runner",Vector2.RIGHT,&"rising")
	var slam:=_fall("runner",Vector2.LEFT,&"overhead")
	_check(rise>slam+.25,"no rising axe launch")
	_fall("champion",Vector2.UP,&"side")
	_fall("bone",Vector2.DOWN,&"side")
	_fall("brute",Vector2.RIGHT,&"")
	_fall("flyer",Vector2.LEFT,&"")
	_fall("01-drummer",Vector2.RIGHT,&"rising")
	_fall("33-draugr",Vector2.LEFT,&"side")
	_fall("10-troll",Vector2.UP,&"")
	for message in errors: push_error(message)
	print("ENEMY FALL ",g.map_id," rigs=8 rising=",rise," overhead=",slam," failures=",errors.size())
	quit(0 if errors.is_empty() else 1)
