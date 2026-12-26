extends SceneTree
## Exercise both live rigs. Headless sessions normally skip cosmetic meshes.
const Mantle = preload("res://scenes/hero_mantle.gd")
const Footing = preload("res://scenes/hero_footing.gd")
const DT:=1.0/60.0
var errors:=0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool, message:String) -> void:
	if ok: return
	errors+=1
	push_error(message)

func _test(g:Node3D, model:Node3D, parts:Dictionary, guest:bool) -> void:
	var body:Node3D=parts.BodyPivot[0]
	var cape:Mantle=body.get_node_or_null("RuneMantle")
	var shadow:Footing=model.get_node_or_null("BootContact")
	if DisplayServer.get_name()=="headless":
		cape=Mantle.new()
		cape.fit(model,body,guest)
		shadow=Footing.new()
		shadow.fit(model)
	_check(is_instance_valid(cape) and is_instance_valid(shadow),"Missing live gear")
	if not is_instance_valid(cape) or not is_instance_valid(shadow): return
	var seam:=cape._points[0]
	var mid:=cape._points.size()-1-Mantle.COLS/2
	var rest:=cape._points[mid]
	var mesh:=cape.mesh
	var nodes:=model.get_child_count()
	for frame in 50:
		model.position.z-=11.14*DT
		cape.follow(DT)
	var run:=cape._points[mid]
	_check(run.y>rest.y+.22 and run.z<rest.z-.36,"Cloak did not stream behind the shoulders")
	var pose:=cape._points.duplicate()
	cape.follow(0.0)
	_check(cape._points==pose,"Fabric moved on pause")
	for frame in 9:
		model.rotate_y(.17)
		cape.follow(DT)
	_check(absf(cape._points[mid].x-run.x)>.15,"No delayed turn at the hem")
	_check(cape._points[0]==seam and cape.mesh==mesh,"Shoulder drift or replaced mesh")
	model.position+=Vector3(30,0,-12)
	cape.follow(DT)
	_check(cape._points[mid].distance_to(rest)<.075,"Fabric stretched on teleport")
	for dt in [.15,.016,.034,.016,.008,.20]:
		cape.follow(dt)
		for p in cape._points:
			_check(p.is_finite() and cape.custom_aabb.has_point(p),"Cloth outside culling bounds")
	var at:=Vector2(model.position.x,model.position.z)
	var floor_y:float=g.ground(at)
	model.position.y=floor_y+1.6
	shadow.follow(g,parts,1.6,true)
	_check(absf(shadow.global_position.y-floor_y)<.05,"Shadow rose with the hero")
	_check(shadow.ink.get_shader_parameter("left").z==0.0,"Airborne sole still planted")
	shadow.follow(g,parts,0.0,false)
	_check(not shadow.visible and model.get_child_count()==nodes,"Deck shadow or per-frame nodes")

func _run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	g.crew.set_local(true)
	await process_frame
	_test(g,g.crew.model,g.crew.parts,true)
	g.crew.set_local(false)
	_test(g,g.actor,g.motion_keys,false)
	print("MANTLE Frontier host + local companion, errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(0 if errors==0 else 1)
