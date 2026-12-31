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
	var before: float=g.arcade_horde.sections
	var id: String=g.arcade_horde.place(kind,at,turns)
	if not check(id!="","%s at %s: %s"%[kind,at,g.message]): return {}
	check(g.arcade_horde.sections==before-1,"single charge")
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

func wall_width() -> void:
	# Compare against the untouched asset, including its projected shadow.
	var stash: Node3D=load("res://assets/live-kits.glb").instantiate()
	var source:=stash.find_child("Kit_wall",true,false)
	b.BEVELS.apply(source,true)
	for piece: MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		var original:=piece.get_aabb()
		var widened: AABB=b.models.wall.get_node(source.get_path_to(piece)).get_aabb()
		check(widened.size.is_equal_approx(original.size*Vector3(1,1,1.5)),"wall width or course height changed")
	var shape: Array=b.shape(b.snap("wall",Vector2(6,4),.5))
	check(is_equal_approx(shape[4],.405) and is_equal_approx(Vector2(shape[0],shape[1]).distance_to(Vector2(shape[2],shape[3])),2.),"wall collision thickness and span")
	stash.free()

func seam(panel: Dictionary,axis: Vector2) -> void:
	var center: Vector2=b._at(panel)
	var end := center-axis
	for i in 17:
		var point := (AT+axis*.61).lerp(end,i/16.0)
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
	check(absf(tip-(2.0-.983*.70))<.001 and absf(top-1.842)<.003,"full-height contact "+str([tip,top]))

func sight(panel: Dictionary) -> void:
	for x in [3.5,4.6]:
		for y in [.60,1.20,1.80,2.05]:
			var p := Vector3(x,y,4.7)
			var above: bool=y>1.9
			check(g.siege.projectile_clear(p,p+Vector3.FORWARD*1.4,"")==above,"shot at "+str(p))
			check(is_inf(b._focus_hit(panel,p,Vector3.FORWARD))==above,"reticle at "+str(p))

func contact_face(plan: Dictionary,direction := -1) -> Vector2:
	var section: Node3D=plan.get("node")
	if not section:
		section=b.template_for(plan).duplicate(0)
		b.JOINT.apply(section,plan)
	var end := Vector2.ZERO
	for part: MeshInstance3D in section.find_children("*","MeshInstance3D",true,false):
		if part.get_aabb().size.y<.01: continue
		for v: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if direction*v.x>end.x+.00001: end=Vector2(direction*v.x,0)
			if absf(direction*v.x-end.x)<.00001: end.y=maxf(end.y,absf(v.z))
	if not plan.has("node"): section.free()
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

func stone_hull(rig: Dictionary,upper := false) -> PackedVector2Array:
	var platform: MeshInstance3D=rig.node.get_node("TimberPlatform")
	var stones := PackedVector2Array()
	for v: Vector3 in platform.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if (upper and v.y>.34 and v.y<.65) or (not upper and v.y<.30):
			stones.append(Vector2(v.x,v.z)*platform.global_basis.get_scale().x)
	return Geometry2D.convex_hull(stones)

func headings(rig: Dictionary) -> void:
	var hull := stone_hull(rig)
	var faces := {}
	# A rotated plinth can meet either end of a straight wall.
	for degree in 360:
		rig.yaw=deg_to_rad(degree)
		for kind in ["wall"]:
			var plan: Dictionary=b.snap(kind,AT+Vector2.RIGHT*2,0)
			check(g.arcade_horde.reason(plan)=="" and plan.has("sockets"),kind+" at "+str(degree))
			if not faces.has(kind): faces[kind]=contact_face(plan)
			var tip: float=plan.x-AT.x-faces[kind].x
			var gap := tip-stone_edge(hull,rig.yaw,faces[kind].y)
			check(absf(gap)<.001,"%s at %d degrees gap %.5f"%[kind,degree,gap])
			var point := AT+Vector2.RIGHT*(tip+.64)*.5
			check(b.blocking(AT,point,0,.24,false),"no passage at "+str(degree))
	rig.yaw=0.0

func capture(name: String,towers := 1,focus := Vector3(6,1,4),offset := Vector3(1.5,2.8,6)) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	# Move back on the same ray. Orthographic framing stays identical while
	# the foreground goes in front of the camera's near clipping plane.
	g.cam.global_position=focus+offset.normalized()*25.
	g.cam.look_at(focus)
	await create_timer(.48).timeout # let the demolition tweens and chips settle
	check(b.records.values().filter(func(r): return b.mounts.RIGS.has(r.type) and r.node.visible).size()==towers,"visible tower count")
	# Keep the reticle off the seam for inspection at full resolution.
	g.canvas.hide()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("tower-join-"+name+".png"))==OK,"capture")
	g.canvas.show()

func exercise() -> void:
	g.position_xz=Vector2(4,2)
	g.arcade_horde.sections=250
	var forge: Node=g.battle_forge
	forge.grant_card(1)
	var rig: String=forge.place_card(1,AT)
	if not check(rig!="","ballista"): return
	headings(b.records[rig])
	preview()
	var wall := place("wall",Vector2(3.8,4),0)
	var other_wall := place("wall",Vector2(8.1,4),2)
	if wall.is_empty() or other_wall.is_empty(): return
	seam(wall,Vector2.LEFT)
	seam(other_wall,Vector2.RIGHT)
	sight(wall)
	await capture("line")
	var sections: float=g.arcade_horde.sections
	check(g.arcade_horde.place("wall",Vector2(4,4),2)=="" and g.arcade_horde.sections==sections,"reversed duplicate")
	check(g.arcade_horde.place("wall",AT,1)=="" and g.arcade_horde.sections==sections,"through platform")
	var next := place("wall",Vector2(2.2,4),0)
	if not next.is_empty(): check(b._at(next).distance_to(b._at(wall))==2.0,"continuous chain")
	place("wall",Vector2(6,2),1)
	place("wall",Vector2(6,6),3)
	var card := {"stat":"level"}
	forge.grant_boost(card)
	check(forge.apply_boost(rig,card) and b.records[rig].forge_id==forge.LEVELS.next(1),"level up with all sides occupied")
	seam(wall,Vector2.LEFT)
	seam(other_wall,Vector2.RIGHT)
	await capture("level-up")
	check(g.siege.dismantle(b.records[rig]),"tower removal")
	forge.grant_card(2)
	var replacement: String=forge.place_card(2,AT)
	if not check(replacement!="","tower rebuilt between four sections"): return
	seam(wall,Vector2.LEFT)
	seam(other_wall,Vector2.RIGHT)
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
	var straight:=place("wall",AT+Vector2.RIGHT*2.0,0)
	if not straight.is_empty(): seam(straight,Vector2.RIGHT)
	await capture("slant")

# A point of contact at ground level can still leave daylight above it.
# Measure the outer contour of the narrow insert at the recessed stone course.
func trim_edge(mesh: Mesh, direction: int) -> float:
	if mesh.get_surface_count()<2: return -INF
	var vertices: PackedVector3Array=mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	var origin := Vector3(3*direction,.35,0)
	var extent := 0.0
	for i in range(0,vertices.size(),3):
		var hit = Geometry3D.segment_intersects_triangle(origin,Vector3(0,.35,0),
			vertices[i],vertices[i+1],vertices[i+2])
		if hit != null: extent=maxf(extent,absf(hit.x))
	return extent

func reverse(kind: String,turns: float,card: int) -> void:
	for row in b.records.values():
		if row.hp>0: check(g.siege.dismantle(row),"clear "+str(row.id))
	var center := Vector2(5,6)
	g.position_xz = Vector2(5,3)
	g._set_play_focus(true)
	var section := place(kind,center,turns)
	if section.is_empty(): return
	var fixed: Vector3=section.node.position
	var parts: Array=section.node.find_children("*","MeshInstance3D",true,false)
	var part: MeshInstance3D=parts.filter(func(p): return p.get_aabb().size.y>.01).front()
	var original: Mesh=part.mesh
	var axis := Vector2.RIGHT.rotated(section.yaw)
	var forge: Node=g.battle_forge
	forge.clear_hand()
	forge.grant_card(card,2)
	var focus := Vector3(center.x-axis.x,.85,center.y-axis.y)
	var offset := Vector3(.35,1.9,4.3)
	await capture(kind+"-first",0,focus,offset)
	var installed: Array[Dictionary]=[]
	for end: int in 2:
		var direction := axis*(end*2-1)
		var tip := center+direction
		# Aim beside the intended tower centre, then directly at the end in the real preview.
		var aim := tip+direction+axis.orthogonal()*.20
		for degree in 360:
			var candidate: Dictionary=b.snap("turret",aim,degree/90.0)
			if not check(b.JOINT.side(section,candidate)==end and is_zero_approx(angle_difference(candidate.yaw,deg_to_rad(degree))),
				kind+" reverse snap "+str(degree)): return
		b.mounts.enabled=true
		check(b._at(b.snap("turret",aim,0)).is_equal_approx(aim.snapped(Vector2(2,2))),"deck pulled to barrier")
		b.mounts.enabled=false
		var point := Vector3(tip.x-direction.x*.03,0,tip.y-direction.y*.03)
		g.cam.global_position=point+Vector3.UP*5
		g.cam.look_at(point,Vector3.BACK)
		g._set_play_focus(true)
		g._update_hud()
		if not check(b.focused_id==section.id,"aim at free end of "+kind): return
		forge.use_slot(0)
		if not check(forge.pending.get("id")==card,"select card while aiming at "+kind): return
		var angle := 45 if end==0 else -13
		b.rotation_index=angle/90.0
		b.preview()
		if not check(b.ghost_paint==1,kind+" tip preview "+b.last_hint): return
		if end==0:
			b.hide_selection()
			check(not section.has("sockets") and part.mesh==original and forge.card_count(card)==2,"cancel mutated "+kind)
			forge.select_card(card)
			var hero: Vector2=g.position_xz
			g.position_xz=Vector2(4,-10)
			b.preview()
			check(b.ghost_paint==0 and g.confirm_build_selection(),"out of range preview")
			check(not section.has("sockets") and part.mesh==original and forge.card_count(card)==2,"red preview mutated "+kind)
			g.position_xz=hero
			b.preview()
		var shown: Vector3=b.ghost.position
		var preview_scale: Vector3=b.ghost.scale
		var before: int=b.records.size()
		g.confirm_build_selection()
		if not check(b.records.size()==before+1 and forge.card_count(card)==1-end,"confirm "+kind): return
		var rig: Dictionary=b.records.values().back()
		installed.append(rig)
		check(rig.node.scale.is_equal_approx(preview_scale),"preview scale differs from installed tower")
		check(rig.node.position.distance_to(shown)<.001 and is_zero_approx(angle_difference(-rig.node.rotation.y,deg_to_rad(angle))),
			"preview differs from placed tower")
		check(b._at(section).is_equal_approx(center) and section.node.position.is_equal_approx(fixed),"moved "+kind)
		if not check(section.get("sockets",Vector2.ZERO)[end]>0 and b.JOINT.side(section,rig)==end,"no joint on "+kind): return
		check(absf(part.get_aabb().end.y-original.get_aabb().end.y)<.003,"unchanged wall between towers")
		check(absf(rig.node.position.y-.34*.70-part.get_aabb().end.y)<.003,"stone crown aligned with wall")
		check(b._at(b.snap("turret",aim,0)).is_equal_approx(aim.snapped(Vector2(2,2))),"occupied end attracted tower")
		var face := contact_face(section,end*2-1)
		var gap := center.distance_to(b._at(rig))-face.x-stone_edge(stone_hull(rig),rig.yaw-section.yaw,face.y)
		check(absf(gap)<.001,kind+" signed gap "+str(gap))
		var upper := stone_edge(stone_hull(rig,true),rig.yaw-section.yaw,0)
		var daylight := center.distance_to(b._at(rig))-trim_edge(part.mesh,end*2-1)-upper
		check(absf(daylight)<.001,kind+" recessed stone gap "+str(daylight))
		if end==0: await capture(kind+"-attached",1,focus,offset)
	check(g.siege.dismantle(installed[0]),"detach first end")
	check(section.sockets.x==0 and section.sockets.y>0 and trim_edge(part.mesh,1)>1.0,"lost other end")
	g.siege._structure_hit(installed[1],{"id":"test"},10000)
	check(not section.has("sockets") and part.mesh==original,"release both ends")

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.updating=false
	b=g.build
	wall_width()
	await exercise()
	await reverse("wall",19.0/90.0,51)
	await reverse("wall",0,3)
	fort._leave_live()
	await process_frame
	print("TOWER JOINTS Frontier errors=",errors)
	quit(1 if errors else 0)
