extends SceneTree
## godot --script res://tests/verify_status_contacts.gd
## Check the rendered transforms against the original body triangles and
## measure attachment drift when a different animation drives the joint.
const BAKER = preload("res://tools/bake_status_contacts.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const STATUS = preload("res://scenes/forge_status.gd")
const TOLERANCE := .0015
const LOCK_TOLERANCE := .0001
const SMOKE_COUNT := 4
var b: Node3D
var g: Node3D
var fx: Node3D
var id := ""
var errors := 0
var models := 0
var checked := 0
var peak_offset := 0.0
var peak_drift := 0.0
var pivot: Node3D
var rig: Skeleton3D
var joint := -1
var bind := Transform3D.IDENTITY
var faces := PackedVector3Array()
var anchors := PackedVector3Array()
var offsets := PackedFloat32Array()

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	errors+=1
	if errors<=15: push_error("STATUS CHECK "+id+" "+reason)

func collect(foe: Dictionary) -> void:
	faces.clear()
	anchors.clear()
	offsets.clear()
	joint = -1
	if id=="orc":
		pivot = foe.parts.BodyPivot[0]
		var src: Node3D = b.cast["_runner_orc__Moss"].find_child("BodyPivot*",true,false)
		for part: MeshInstance3D in src.find_children("*","MeshInstance3D",true,false):
			if not part.mesh or part.mesh.get_aabb().size.y<.001: continue
			var rel := src.global_transform.affine_inverse()*part.global_transform
			faces.append_array(rel*part.mesh.get_faces())
		return
	var model: Node3D = foe.node
	var mesh: MeshInstance3D = model.actor.find_children("*","MeshInstance3D",true,false)[0]
	rig = mesh.get_node(mesh.skeleton) as Skeleton3D
	var bone: String = BAKER.CORE.get(id.get_slice("-",0),"Body")
	if not rig:
		fail("missing skeleton")
		return
	joint = rig.find_bone(bone)
	for k in mesh.skin.get_bind_count():
		if mesh.skin.get_bind_name(k)==bone:
			bind=mesh.skin.get_bind_pose(k)
			break
	if joint<0:
		fail("missing body joint "+bone)
		return
	faces = BAKER.body_faces(mesh,bone)

func body_pose() -> Transform3D:
	if id=="orc": return pivot.global_transform
	return rig.global_transform*rig.get_bone_global_pose(joint)*bind

# Project onto the triangle plane inside the barycentric region, then onto
# the closest edge elsewhere. Short rays alone can miss rounded edge points.
func nearest(p: Vector3) -> float:
	var best := INF
	for k in range(0,faces.size(),3):
		var a := faces[k]
		var b1 := faces[k+1]
		var c := faces[k+2]
		if not AABB(a,Vector3.ZERO).expand(b1).expand(c).grow(.005).has_point(p): continue
		var ab := b1-a
		var ac := c-a
		var normal := ab.cross(ac)
		var d := normal.length_squared()
		if d>1.0e-16:
			var u := (p-a).cross(ac).dot(normal)
			var v := ab.cross(p-a).dot(normal)
			if u>=0 and v>=0 and u+v<=d:
				best=minf(best,absf((p-a).dot(normal))/sqrt(d))
				continue
		best=minf(best,p.distance_to(Geometry3D.get_closest_point_to_segment(p,a,b1)))
		best=minf(best,p.distance_to(Geometry3D.get_closest_point_to_segment(p,b1,c)))
		best=minf(best,p.distance_to(Geometry3D.get_closest_point_to_segment(p,c,a)))
	return best

func check_frame(foe: Dictionary, clip: String) -> void:
	fx._process(0.0)
	var inv := body_pose().affine_inverse()
	var model: Node3D = foe.node
	if not model.has_meta(&"flash_until"):
		if model.has_meta(&"crowd_skin"):
			if model.get_meta(&"forge_coat",0)!=7: fail("crowd coat missing")
		elif id!="orc":
			if model._mesh.material_overlay != fx.coats.get(7) or not model._mesh.material_overlay:
				fail("direct coat missing")
	var draw := fx.get_node("Smoke") as MultiMeshInstance3D
	var batch := draw.multimesh
	if batch.visible_instance_count!=SMOKE_COUNT:
		fail("wrong number of smoke emitters")
		return
	for point in SMOKE_COUNT:
		var world := draw.global_transform * batch.get_instance_transform(point)
		var local := inv*world.origin
		if not local.is_finite() or not world.basis.is_finite(): fail("non-finite "+clip)
		if clip=="Move":
			var gap := nearest(local)
			anchors.append(local)
			offsets.append(gap)
			peak_offset = maxf(peak_offset,gap)
			if gap>TOLERANCE: fail("%s #%d surface distance %.6f"%["smoke",point,gap])
		elif point<anchors.size():
			var drift := local.distance_to(anchors[point])
			peak_drift=maxf(peak_drift,drift)
			# Triangle inequality keeps the same original triangle within tolerance.
			if drift>LOCK_TOLERANCE or drift+offsets[point]>TOLERANCE:
				fail("%s %s #%d drift %.6f"%[clip,"smoke",point,drift])
		else: fail("missing reference")
		checked+=1

func examine(foe: Dictionary) -> void:
	collect(foe)
	if faces.is_empty():
		fail("no rigid body triangles")
		return
	var start: float = b.elapsed
	foe.forge_burn=start+2.18
	foe.forge_poison=start+2.18
	foe.forge_ice=start+1.85
	for phase in ["Move","Attack","Hurt"]:
		match phase:
			"Move":
				b.elapsed=start+.10
			"Attack":
				b.elapsed=start+.35
				foe.strike=b.elapsed-.045
				if id=="orc": b._swing_cue(foe,start+.16,foe.strike,start+.65)
				foe.forge_shell=start+1.50
			"Hurt":
				b.elapsed=start+.49
				b._damage(foe,1,Vector2(1.2,8.4),false)
				b.elapsed+=.11
		g.now=b.elapsed
		var forward := Vector2.DOWN.rotated((b.elapsed-start)*2.1)
		b._pose(foe,forward,.095 if phase=="Move" else 0.0,.065)
		if id!="orc" and foe.node.player.current_animation!=phase:
			fail("expected clip "+phase+", got "+str(foe.node.player.current_animation))
		if id=="orc" and phase=="Hurt" and not foe.has("hurt_acting"): fail("orc missed hit reaction")
		check_frame(foe,phase)
	b.elapsed=start+2.19
	fx._process(0.0)
	if foe.has("coat_mask") or foe.node.has_meta(&"forge_coat"): fail("lingering coat")
	if id!="orc" and foe.node._mesh.material_overlay: fail("overlay after expiry")
	for key in fx.batches:
		if fx.batches[key].visible_instance_count!=0: fail("expired "+str(key))
	models+=1

func check_crowd() -> void:
	id="orc"
	var units: Array[Dictionary] = []
	for i in 72:
		b.spawn_index=i
		b._spawn({"portal":0,"type":"orc","rank":0,"palette":"Moss","x":1.0,"z":6.0,"hp":1000})
		var foe: Dictionary=b.enemies.back()
		units.append(foe)
		if i%2: foe.forge_poison=b.elapsed+2
		if i%3: foe.forge_ice=b.elapsed+1
	fx._process(0.0)
	var first: Node3D = units[0].node
	if first.has_meta(&"crowd_skin"):
		var skin = first.get_meta(&"crowd_skin")
		for t in [0.0,0.12,1.12,2.4]:
			if t==0.0:
				g.hit_flash.strike(units[1],b.elapsed)
				units[4].node.hide()
			else:
				g.hit_flash.advance(b.elapsed+t)
				units[4].node.show()
			var start: float=b.elapsed
			b.elapsed+=t
			fx._process(0.0)
			b.horde_render._draw_skins()
			var n:=0
			for points in skin.actors:
				var body: Node3D = points[0]
				if not body.is_visible_in_tree(): continue
				var k := 0
				while k<units.size() and units[k].node!=body: k+=1
				var expected := (2 if k%2 and t<2 else 0) | (4 if k%3 and t<1 else 0)
				if skin.masks[n]!=expected: fail("neighbour tint after flash")
				n+=1
			b.elapsed=start
		if skin.coated: fail("crowd retained coat")
	print("STATUS CROWD actors=",units.size()," batched=",first.has_meta(&"crowd_skin")," native=",b.horde_kernel!=null)

func run() -> void:
	if DisplayServer.get_name()=="headless":
		fail("requires graphical driver")
		quit(1)
		return
	seed(8127)
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	g=host.session
	g.set_physics_process(false)
	g.set_process_unhandled_input(false)
	g.updating=false
	g._set_play_focus(true)
	g.position_xz=Vector2(1,10)
	g._update_view(.016,true)
	b=g.siege
	for node in b.get_children():
		if node.get_script()==STATUS: fx=node
	if not fx:
		fail("missing live renderer")
		quit(1)
		return
	fx.set_process(false)
	for shader in [STATUS.SMOKE,STATUS.COAT]:
		if "depth_test_disabled" in shader.code: fail("depth test disabled")
	b.begin()
	b.elapsed=3.0
	var ids := ROSTER.UNITS.keys()
	ids.push_front("orc")
	for name in ids:
		id=name
		b.spawn_index=models
		var spec := {"portal":0,"type":"orc","rank":0,"x":1.0,"z":6.0,"hp":1000}
		if id!="orc": spec.bestiary=id
		b._spawn(spec)
		var foe: Dictionary=b.enemies.back()
		examine(foe)
		b.enemies.erase(foe)
		foe.node.queue_free()
		if models%8==0: await process_frame
	await process_frame
	check_crowd()
	if models!=ids.size() or checked!=ids.size()*3*SMOKE_COUNT: fail("coverage")
	print("STATUS CHECK models=",models," poses=3 anchors=",checked," max_bind_m=",peak_offset," max_drift_m=",peak_drift," failures=",errors)
	host._leave_live()
	await process_frame
	await host.menu.stop_music_for_exit()
	host.queue_free()
	for i in 12: await process_frame
	quit(0 if errors==0 else 1)
