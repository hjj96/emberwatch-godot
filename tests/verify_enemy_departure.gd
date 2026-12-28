extends SceneTree
## Run in a window, also with -- --individual-meshes. Advance real death
## tweens on a fixed clock, including actors interrupted in mid-strike.
const Mode = preload("res://scenes/main_mode.gd")
const Cases = preload("res://tests/verify_enemy_reach.gd")
const Departure = preload("res://scenes/enemy_departure.gd")
const STEP := .025
var g: Node3D
var raid: Node3D
var failures := 0
var bodies: Array[Node3D] = []
var dissolving := {}
var peak := 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, reason: String) -> void:
	if value: return
	failures+=1
	push_error("Enemy departure / "+reason)

func spawn(entry: Dictionary) -> void:
	var n:=bodies.size()
	var at:=Vector2.RIGHT.rotated(n*2.39996)*sqrt(5.+n*.75)
	raid._spawn(entry.merged({"type":"runner","portal":0,"x":at.x,"z":at.y,"hp":100}))
	raid.spawn_index+=1
	var foe: Dictionary=raid.enemies.back()
	var body: Node3D=foe.node
	bodies.append(body)
	if foe.has("bestiary"):
		var clip: StringName=&"Ranged" if body.player.has_animation(&"Ranged") else &"Attack"
		body._sample(clip,.32,raid.elapsed)
	elif foe.family=="guardian":
		body.begin_raid_attack(true)
		body.player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	elif foe.family=="flyer":
		body.position.y+=2.4

func check_surface(body: Node3D) -> void:
	var id:=body.get_instance_id()
	if dissolving.has(id): return
	if body.has_meta(&"crowd_skin"):
		if not body.has_meta(&"ember_age"): return
		var group:=body.get_meta(&"crowd_skin") as RefCounted
		var joints: Array=body.get_meta(&"crowd_joints")
		check(group.ash.actors.has(joints) and not group.actors.has(joints) and not group.white.actors.has(joints),"duplicated body")
	else:
		var burning:=false
		for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			if not part.is_visible_in_tree() or not part.mesh or not part.mesh.get_surface_count(): continue
			var surface:=part.material_override as ShaderMaterial
			if surface and surface.shader==Departure.BURN:
				burning=true
				break
		if not burning: return
	dissolving[id]=true

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[Mode.ID].pressed.emit()
	g=fort.session
	g.updating=false
	g.arcade_horde.auto_spawn=false
	raid=g.siege
	raid.begin()
	for key in Cases.Roster.UNITS: spawn({"bestiary":key})
	for kit in Cases.KITS: spawn(kit)
	spawn({"type":"flyer"})
	var previous:=get_processed_tweens()
	var count:=bodies.size()
	var graphics:=DisplayServer.get_name()!="headless"
	for foe in raid.enemies:
		raid._damage(foe,120,Vector2.ZERO,true,&"rising")
		raid._damage(foe,120,Vector2.ZERO)
		if graphics:
			check(not foe.node.is_queued_for_deletion() and foe.node.is_visible_in_tree(),"instant removal "+foe.id)
	check(raid.kills==count and g.events.filter(func(e):return e.kind=="foeDown").size()==count,"multiple awards")
	var animations: Array[Tween]=[]
	for tween: Tween in get_processed_tweens():
		if not previous.has(tween):
			tween.pause()
			animations.append(tween)
	raid.tick(STEP)
	check(raid.enemies.is_empty(),"dead target retained")
	if graphics:
		for i in 156:
			for tween in animations:
				if tween.is_valid(): tween.custom_step(STEP)
			g.now+=STEP
			g.hit_flash.advance(g.now)
			peak=maxi(peak,get_node_count_in_group(&"enemy_sparks"))
			if i%6!=0: continue
			for body in bodies:
				if not is_instance_valid(body): continue
				check(body.global_transform.is_finite(),"non-finite death pose")
				if body.get_script()==raid.RunicGuardian: body.player.advance(STEP*6.)
				check_surface(body)
			if i==12:
				check(dissolving.is_empty(),"fade before landing")
			if i in [6,36,60,90,138]: await RenderingServer.frame_post_draw
		check(dissolving.size()==count,"missing fade %d/%d"%[dissolving.size(),count])
		check(peak>0 and peak<=Departure.LIMIT,"particle budget")
	await process_frame
	await process_frame
	for body in bodies: check(not is_instance_valid(body),"unreleased actor")
	check(get_node_count_in_group(&"enemy_sparks")==0,"unreleased particles")
	print("DEPARTURE ",g.map_id," graphics=",graphics," bodies=",count," fades=",dissolving.size()," peak=",peak," errors=",failures)
	fort._leave_live()
	await process_frame
	quit(1 if failures else 0)
