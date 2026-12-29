extends "res://tests/verify_mob_combat.gd"
## Compare ordinary rigid meshes with the batched actor hierarchy, including
## headless CI where Siege would normally skip creation of the render groups.
const BATCH = preload("res://scenes/horde_render.gd")
const LEGACY = preload("res://scenes/legacy_gaze.gd")
const IRIS = preload("res://scenes/orcs/raider_eye.gdshader")
const UNITS := [
	{"type":"runner","palette":"Moss"}, {"type":"runner","palette":"Slate"},
	{"type":"runner","palette":"Ash"}, {"type":"runner","palette":"RedAsh"},
	{"type":"runner","palette":"CreamCrest"}, {"type":"orc","archer":true},
	{"type":"runner","mage":true}, {"type":"runner","mage":true,"palette":"Slate"},
	{"type":"runner","thrower":true,"palette":"Ash"},
	{"type":"runner","thrower":true,"palette":"CreamCrest"},
	{"type":"champion"}, {"type":"champion","warlord":true},
	{"type":"brute"}, {"type":"flyer"}, {"type":"runner","bone":true}, {"type":"guardian"}]

func _exercise(foe: Dictionary, batch: bool) -> void:
	var kind:=_role(foe)
	var pair: bool=kind in ["bone","brute"]
	var eyes: Array=[foe.parts.get("EyeGlow",[])] if pair else [foe.parts.get("EyeL",[]),foe.parts.get("EyeR",[])]
	if not batch:
		var count:=0
		for mesh: MeshInstance3D in foe.node.find_children("*","MeshInstance3D",true,false):
			if not mesh.is_visible_in_tree() or not mesh.mesh or not mesh.mesh.get_surface_count(): continue
			var mat:=mesh.get_active_material(0) as ShaderMaterial
			if mat and mat.shader==IRIS: count+=1
		_check(count==eyes.size(),kind+" wrong number of visible eye surfaces "+str(count))
	if batch and kind!="guardian":
		_check(foe.node.has_meta(&"crowd_skin"),"lost MultiMesh "+kind)
	for eye: Array in eyes:
		_check(not eye.is_empty(),kind+" missing eye")
		if eye.is_empty(): return
		if foe.node.has_meta(&"crowd_joints"):
			_check(eye[0] in foe.node.get_meta(&"crowd_joints"),kind+" discarded pivot")
	if kind not in ["guardian","mage","thrower","flyer"]:
		var size:=8 if kind=="brute" else 4 if kind=="bone" else 6
		_check(LEGACY.gait_view(foe).parts.size()==size,"native locomotion rig "+kind)
	var initial: Transform3D
	var scale_before: Vector3=eyes[0][0].scale
	var moved:=false
	var actor: Node3D=foe.node
	var facing:=Vector2.UP
	raid.elapsed=3.0
	for i in 150:
		raid.elapsed+=STEP
		if i==36: facing=Vector2.RIGHT
		if i==97: facing=Vector2.LEFT
		if i==43: raid._swing_cue(foe,raid.elapsed,raid.elapsed+.33,raid.elapsed+.57)
		raid._pose(foe,facing,0.0,STEP)
		if i==0: initial=eyes[0][0].transform
		elif not initial.is_equal_approx(eyes[0][0].transform): moved=true
		for data: Array in eyes:
			var joint: Node3D=data[0]
			_check(joint.position.distance_to(data[1])<.032 and joint.rotation.distance_to(data[2])<.133,"out of bounds "+kind)
	_check(moved and actor.is_visible_in_tree(),"static gaze "+kind)
	var expression: Vector4=foe.expression.frame
	_check(expression.is_finite() and (not actor.has_meta(&"crowd_skin") or
		expression==actor.get_meta(&"expression")),"lost eye frame "+kind)
	if foe.parts.has("BodyPivot"):
		raid._damage(foe,1,g.position_xz,false)
		raid.elapsed+=.08
		raid._pose(foe,facing,0.0,STEP)
		_check(foe.expression.frame.z>.94,"lost hit blink "+kind)
		_check(eyes[0][0].scale.is_equal_approx(scale_before),"flattened eyeball on hit "+kind)
		raid.elapsed+=.60
		raid._pose(foe,facing,0.0,STEP)
	_check(eyes[0][0].scale.is_equal_approx(scale_before),"lost eye proportions "+kind)
	var frozen: Transform3D=eyes[0][0].transform
	expression=foe.expression.frame
	LEGACY.pose(foe,facing,raid.elapsed,0.0,g)
	_check(eyes[0][0].transform==frozen and foe.expression.frame==expression,"animation on pause "+kind)
	foe.hp=0
	LEGACY.pose(foe,facing,raid.elapsed+1.0,STEP,g)
	_check(eyes[0][0].transform==frozen and foe.expression.frame==expression,"animation after death "+kind)

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	raid.phase="wave"
	if DisplayServer.get_name()=="headless":
		# Siege skips the cosmetic pass on a server. Exercise the same
		# clan templates as the graphical client before creating the batches.
		var stash: Node3D=raid.cast.values()[0].get_parent()
		preload("res://scenes/orcs/raider_clans.gd").dress(stash)
	var group: Node3D=raid.horde_render
	if not group:
		group=BATCH.new()
		raid.add_child(group)
		for key: String in raid.cast:
			var skin: Node3D=raid.cast[key]
			group.prepare(skin,skin.get_parent(),raid._motion_parts(skin))
	for batch in [false,true]:
		raid.horde_render=group if batch else null
		for unit: Dictionary in UNITS:
			var foe:=_spawn(unit,g.position_xz+Vector2.UP*4)
			_exercise(foe,batch)
		if batch: group._draw_skins()
		_clear_actors()
		await process_frame
	print("LEGACY GAZE roles=",UNITS.size()," renderers=2 errors=",errors.size())
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(0 if errors.is_empty() else 1)
