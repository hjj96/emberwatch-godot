extends SceneTree
## Exercise real placement, preview, sight, collision, demolition and refitting.
const AT := Vector2(6,4)
var errors := 0
var g: Node3D
var b: Node3D

func _initialize() -> void: run.call_deferred()

func check(ok: bool,detail: String) -> bool:
	if not ok:
		errors+=1
		push_error("Tower joint / "+detail)
	return ok

func place(kind: String,at: Vector2,turns: float) -> Dictionary:
	var before: float=g.progress.coins
	var id: String=g.arcade_horde.place(kind,at,turns)
	if not check(id!="","%s at %s: %s"%[kind,at,g.message]): return {}
	check(g.progress.coins==before-(9 if kind=="wall" else 5),"single charge")
	return b.records[id]

func preview() -> void:
	var point := Vector3(4,0,4)
	g.cam.global_position=point+Vector3.UP*5
	g.cam.look_at(point,Vector3.BACK)
	b.choose("wall")
	b.rotation_index=0
	b.preview()
	check(b.last_hint=="" and b.ghost_key.contains("(") and b.ghost.position.distance_to(point)<.01,"attached ghost")
	b.rotate_piece(2)
	b.preview()
	check(absf(b.ghost.rotation.y)>3.13 and b.ghost.position.distance_to(point)<.01,"other face")
	b.rotate_piece(1)
	b.preview()
	check(not b.ghost_key.contains("("),"unattached ghost")
	b.hide_selection()

func seam(panel: Dictionary,axis: Vector2) -> void:
	var center: Vector2=b._at(panel)
	var end := center-axis
	for i in 17:
		var point := (AT+axis*.88).lerp(end,i/16.0)
		check(b.blocking(point+axis.orthogonal(),point,0,.24,false),"walkable seam at "+str(point))
	var top := 0.0
	var tip := -INF
	for mesh: MeshInstance3D in panel.node.find_children("*","MeshInstance3D",true,false):
		if mesh.get_aabb().size.y<.01: continue
		for v: Vector3 in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = mesh.to_global(v)
			var relative := Vector2(p.x,p.z)-center
			tip=maxf(tip,-relative.dot(axis))
			if (relative+center-AT).length()<1.69: top=maxf(top,p.y)
	check(absf(tip-1.017)<.001 and top>.4 and top<.96,"contact and gun clearance "+str([tip,top]))

func sight(panel: Dictionary) -> void:
	for x in [3.5,4.6]:
		for y in [.60,1.20]:
			var p := Vector3(x,y,4.7)
			var low: bool=x>4 and y>1
			check(g.siege.projectile_clear(p,p+Vector3.FORWARD*1.4,"")==low,"shot at "+str(p))
			check(is_inf(b._focus_hit(panel,p,Vector3.FORWARD))==low,"reticle at "+str(p))

func contact_face(plan: Dictionary) -> Vector2:
	var section: Node3D=b.template_for(plan).duplicate(0)
	b.JOINT.apply(section,plan)
	var end := Vector2.ZERO
	for part: MeshInstance3D in section.find_children("*","MeshInstance3D",true,false):
		if part.get_aabb().size.y<.01: continue
		for v: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if -v.x>end.x+.00001: end=Vector2(-v.x,0)
			if absf(-v.x-end.x)<.00001: end.y=maxf(end.y,absf(v.z))
	section.free()
	return end

# Independent measurement from the actual lower stone course, clipped
# to the width of the physical end face. Signed gap detects penetration too.
func stone_edge(hull: PackedVector2Array,yaw: float,width: float) -> float:
	var extent := 0.0
	for i in range(1,hull.size()):
		var a := hull[i-1].rotated(yaw)
		var z := hull[i].rotated(yaw)
		if absf(a.y)<=width: extent=maxf(extent,a.x)
		for bound: float in [-width,width]:
			if (a.y-bound)*(z.y-bound)<0:
				extent=maxf(extent,a.lerp(z,(bound-a.y)/(z.y-a.y)).x)
	return extent

func headings(rig: Dictionary) -> void:
	var platform: MeshInstance3D=rig.node.get_node("TimberPlatform")
	var stones := PackedVector2Array()
	for v: Vector3 in platform.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.y<.30: stones.append(Vector2(v.x,v.z))
	var hull := Geometry2D.convex_hull(stones)
	var faces := {}
	# A rotated plinth can meet either end of a straight wall or fence.
	for degree in 360:
		rig.yaw=deg_to_rad(degree)
		for kind in ["wall","fence"]:
			var plan: Dictionary=b.snap(kind,AT+Vector2.RIGHT*2,0)
			check(g.arcade_horde.reason(plan)=="" and plan.has("sockets"),kind+" at "+str(degree))
			if not faces.has(kind): faces[kind]=contact_face(plan)
			var tip: float=plan.x-AT.x-faces[kind].x
			var gap := tip-stone_edge(hull,rig.yaw,faces[kind].y)
			check(absf(gap)<.001,"%s at %d degrees gap %.5f"%[kind,degree,gap])
			var point := AT+Vector2.RIGHT*(tip+.92)*.5
			check(b.blocking(AT,point,0,.24,false),"no passage at "+str(degree))
	rig.yaw=0.0

func capture(name: String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g.cam.global_position=Vector3(7.5,3.8,10)
	g.cam.look_at(Vector3(6,1,4))
	await create_timer(.48).timeout # let the demolition tweens and chips settle
	check(b.records.values().filter(func(r): return b.mounts.RIGS.has(r.type) and r.node.visible).size()==1,"one visible tower")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("tower-join-"+name+".png"))==OK,"capture")

func exercise() -> void:
	g.position_xz=Vector2(4,2)
	g.progress.coins=250
	var forge: Node=g.battle_forge
	forge.grant_card(1,2)
	var rig: String=forge.place_card(1,AT)
	if not check(rig!="","ballista"): return
	headings(b.records[rig])
	preview()
	var wall := place("wall",Vector2(3.8,4),0)
	var fence := place("fence",Vector2(8.1,4),2)
	if wall.is_empty() or fence.is_empty(): return
	seam(wall,Vector2.LEFT)
	seam(fence,Vector2.RIGHT)
	sight(wall)
	await capture("line")
	var coins: float=g.progress.coins
	check(g.arcade_horde.place("wall",Vector2(4,4),2)=="" and g.progress.coins==coins,"reversed duplicate")
	check(g.arcade_horde.place("wall",AT,1)=="" and g.progress.coins==coins,"through platform")
	var next := place("wall",Vector2(2.2,4),0)
	if not next.is_empty(): check(b._at(next).distance_to(b._at(wall))==2.0,"continuous chain")
	place("wall",Vector2(6,2),1)
	place("fence",Vector2(6,6),3)
	check(forge.fuse(rig,1) and b.records[rig].forge_id==16,"fusion with all sides occupied")
	await capture("fusion")
	check(g.siege.dismantle(b.records[rig]),"tower removal")
	forge.grant_card(2)
	var replacement: String=forge.place_card(2,AT)
	if not check(replacement!="","tower rebuilt between four sections"): return
	seam(wall,Vector2.LEFT)
	seam(fence,Vector2.RIGHT)
	g.siege._structure_hit(b.records[replacement],{"id":"test"},10000)
	if check(b.records[replacement].hp<=0,"tower destroyed"):
		check(not place("wall",AT,0).is_empty(),"close breach with wall")
	for section in b.records.values():
		if section.hp<=0: continue
		check(g.siege.dismantle(section),"dismantle "+str(section.id))
	check(not b.blocking(AT,AT,0,.4,false),"cleared seam")
	forge.grant_card(3)
	if not check(forge.place_card(3,AT,37.0/90.0)!="","rotated cannon"): return
	var axis:=Vector2.RIGHT.rotated(deg_to_rad(-13.0))
	var slant:=place("wall",AT-axis*2.1,-13.0/90.0)
	if slant.is_empty(): return
	seam(slant,-axis)
	var tail:=place("wall",b._at(slant)-axis*1.93,-13.0/90.0)
	if not tail.is_empty(): check(is_equal_approx(b._at(slant).distance_to(b._at(tail)),2.0),"diagonal chain")
	var straight:=place("fence",AT+Vector2.RIGHT*2.0,0)
	if not straight.is_empty(): seam(straight,Vector2.RIGHT)
	await capture("slant")

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.updating=false
	b=g.build
	await exercise()
	fort._leave_live()
	await process_frame
	print("TOWER JOINTS Frontier errors=",errors)
	quit(1 if errors else 0)
