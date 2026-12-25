extends SceneTree
# Run in a window also with -- --individual-meshes for the fallback path.
const Flash = preload("res://scenes/hit_flash.gd")
var g: Node3D
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool, message:String) -> void:
	if not ok:
		errors+=1
		push_error("Hit flash / "+message)

func frame(tag: String) -> void:
	g._update_view(.016,true)
	g._update_hud()
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	for i in 2: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("impact-"+tag+".png"))==OK,tag)

func spawn(kind: String, at: Vector2) -> Dictionary:
	var s: Node3D = g.siege
	s._spawn({"type":kind,"portal":0,"x":at.x,"z":at.y,"hp":100,"palette":"Moss"})
	s.spawn_index+=1
	return s.enemies.back()

func white(foe: Dictionary) -> bool:
	var actor: Node3D = foe.node
	if actor.has_meta(&"crowd_skin"):
		return actor.get_meta(&"crowd_skin").white.actors.has(actor.get_meta(&"crowd_joints"))
	var root_model: Node3D = actor.actor if foe.family=="guardian" else actor
	for part: MeshInstance3D in root_model.find_children("*","MeshInstance3D",true,false):
		if part.mesh and part.material_override == Flash.WHITE: return true
	return false

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating=false
	g.enable_damage_type()
	g.position_xz = Vector2(0,8)
	g.pitch=.32
	g.yaw=0
	g._update_view(0,true)
	var s: Node3D=g.siege
	s.phase="wave"
	var a := spawn("orc",Vector2(-1,4.6))
	var b := spawn("orc",Vector2(1.3,4.5))
	var c := spawn("runner",Vector2(3.2,3))
	await frame("before")
	s._damage(a,0,g.position_xz,false)
	check(not white(a) and g.hit_flash.active.is_empty(),"zero damage")
	s._damage(a,17,g.position_xz,false,&"overhead")
	s._damage(c,36,Vector2(7,4),false)
	g.now+=.047
	g.hit_flash.advance(g.now)
	check(white(a) and white(c) and not white(b),"hero, bolt and matching neighbour")
	check(g.damage_type.by_target.has(a.id) and g.damage_type.by_target.has(c.id),"missing numbers during flash")
	await frame("white")
	g.now+=.012
	s._damage(a,7,g.position_xz,false)
	check(g.hit_flash.active.size()==2,"duplicate timer")
	g.now+=.007
	g.hit_flash.advance(g.now)
	check(not white(a) and not white(c),"overlapping damage extended a flash past 65 ms")
	g.now+=.14
	g.hit_flash.advance(g.now)
	check(not white(a) and g.hit_flash.active.is_empty(),"natural expiry")
	await frame("rise")
	var guardian := spawn("guardian",Vector2(4,0))
	var paint: Material=guardian.node.cue_paint
	s._damage(guardian,15,g.position_xz,false)
	check(white(guardian) and (not guardian.node.tell or paint==guardian.node.tell.material_override),"guardian or ground indicator")
	s._damage(b,140,g.position_xz,false)
	check(white(b),"lethal contact")
	g.clear_effects()
	check(not white(guardian) and not white(b) and g.hit_flash.active.is_empty(),"manual reset")
	# Stress the real render path using the same mesh hundreds of times.
	for i in 150:
		spawn("runner",Vector2((i%15-7)*1.25,-2.5-floori(i/15.0)*1.26))
	var before := get_node_count()
	for foe: Dictionary in s.enemies:
		if foe.hp>0: s._damage(foe,4,Vector2.ZERO,false)
	check(g.hit_flash.active.size()==153 and get_node_count()==before,"burst allocations or missed hits")
	g.now+=.047
	g.hit_flash.advance(g.now)
	await frame("crowd")
	g.now+=1.2
	g.hit_flash.advance(g.now)
	await frame("after")
	check(g.hit_flash.active.is_empty() and not white(c) and g.damage_type.by_target.is_empty(),"lingering damage or white tint")
	print("HIT FLASH batch=",a.node.has_meta(&"crowd_skin")," burst=153 new_nodes=",get_node_count()-before," errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	for i in 12: await process_frame
	quit(1 if errors else 0)
