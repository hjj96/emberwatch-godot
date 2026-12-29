extends SceneTree
# godot --headless --path . --script res://tests/verify_woodland_motion.gd
const Woodland = preload("res://scenes/woodland_motion.gd")
const MAIN = preload("res://scenes/main_mode.gd")
const STEP := 1.0/60.0
const SIDE_CLEARANCE := .44
var issues: Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func fail(reason: String)->void:
	issues.append(reason)
	printerr(reason)

func open_main(fort: Node3D)->Node3D:
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	# Keep pose fixtures isolated until the natural wave check starts combat.
	g.arcade_horde.due=3600.0
	return g

func tangents(g: Node3D, want: int, isolated:=false)->Array[Dictionary]:
	var lines:Array[Dictionary]=[]
	var seen:Dictionary={}
	for picks: Array in g.woodland.cells.values():
		for tree: Woodland.Trunk in picks:
			var id:String=tree.resource.id
			if seen.has(id): continue
			seen[id]=true
			if not id.begins_with("forest-") or tree.resource.get("clearing",false): continue
			if not tree.visible(g) or tree.at.length()>MAIN.HERO_RADIUS: continue
			for i in 12:
				var axis:=Vector2.from_angle(float(i)*TAU/12.0)
				var flank:=axis.orthogonal()
				var lane:=tree.at+flank*(tree.clearance+SIDE_CLEARANCE)
				# The walk needs a two-metre lead-in in both directions.
				if lane.length()+2.5>MAIN.HERO_RADIUS: continue
				var start:=lane-axis*2.0
				var valid:=true
				if isolated:
					for near:Woodland.Trunk in g.woodland.candidates(lane):
						if near==tree: continue
						var d:=near.at-lane
						if absf(axis.dot(d))<2.25 and absf(axis.cross(d))<1.46:
							valid=false
							break
				if not valid: continue
				for j in 17:
					var here:=start+axis*float(j)*.25
					if g._blocked(here,here,0.0,.37,"",false) or g._surface(here,g.data.wet)>.065 or absf(g.ground(here)-tree.base_y)>.57:
						valid=false
						break
				if not valid: continue
				lines.append({"start":start,"axis":axis,"tree":tree,"lane":lane})
				if lines.size()>=want: return lines
	return lines

func paired_tangents(g:Node3D,want:int)->Array[Dictionary]:
	var lines:Array[Dictionary]=[]
	var seen:Dictionary={}
	for picks:Array in g.woodland.cells.values():
		for a:Woodland.Trunk in picks:
			if not a.resource.id.begins_with("forest-") or a.at.length()>MAIN.HERO_RADIUS or not a.visible(g): continue
			for b:Woodland.Trunk in g.woodland.candidates(a.at):
				if a==b or not b.resource.id.begins_with("forest-"): continue
				var ids:Array=[a.resource.id,b.resource.id]
				ids.sort()
				var key:String=ids[0]+":"+ids[1]
				if seen.has(key): continue
				seen[key]=true
				var gap:=a.at.distance_to(b.at)
				if gap<1.10 or gap>2.08 or not b.visible(g): continue
				var width:=gap-a.bark-b.bark
				if width<.91 or width>1.45: continue
				var across:=a.at.direction_to(b.at)
				var axis:=across.orthogonal()
				var lane:=a.at.lerp(b.at,.50)+across*(a.clearance-b.clearance)*.5
				if lane.length()+2.5>MAIN.HERO_RADIUS: continue
				var valid:=true
				var open_ground:float=g.ground(lane)
				for k in 17:
					var here:=lane+axis*(float(k)*.25-2.0)
					if g._blocked(here,here,0.0,.37,"",false) or g._surface(here,g.data.wet)>.065 or absf(g.ground(here)-open_ground)>.61:
						valid=false
						break
				if not valid: continue
				for near:Woodland.Trunk in g.woodland.candidates(lane):
					if near==a or near==b: continue
					var d:=near.at-lane
					if absf(axis.dot(d))<2.1 and absf(axis.cross(d))<1.44 and near.visible(g):
						valid=false
						break
				if not valid: continue
				lines.append({"start":lane-axis*2.0,"axis":axis,"tree":a,"mate":b,"lane":lane,"width":width})
				if lines.size()>=want: return lines
	return lines

func hero_pass(g: Node3D, line: Dictionary, flipped:=false, mode:=&"walk")->Dictionary:
	var axis:Vector2=line.axis
	var tree:Woodland.Trunk=line.tree
	if flipped: axis=-axis
	var lane:Vector2=line.lane
	var start:=lane-axis*2.0
	g.position_xz=start
	g.yaw=atan2(-axis.x,-axis.y)
	g.pace=Vector2.ZERO
	g.air=0.0
	g.lift_velocity=0.0
	g.tide_stride.clear()
	g.woodland_walk.cancel(start,g.now-5.0)
	var mel=g.woodland_walk
	var before:int=mel.contacts
	var passages_before:int=mel.passages
	var deep:=0.0
	var turn:=0.0
	var tuck:=0.0
	var hold_frames:=0
	var mismatches:=0
	var side_changes:=0
	var prior_side:=0.0
	var max_weight:=0.0
	var max_reach:=0.0
	var max_neck:=0.0
	var clearance:=INF
	var peak_error:=INF
	var touched:=false
	var candidate_seen:=false
	var forbidden_contact:=false
	var points:=PackedVector2Array()
	for i in 93:
		if i==27 and mode==&"jump": g.jump_buffer=g.now+.1
		if i==27 and mode==&"combat": g.attack("")
		g.tick(STEP,axis*(.48/float(g.arcade_horde.SPEED)) if i<78 else Vector2.ZERO)
		g._update_view(STEP)
		if mel.tree!=null and mel.tree.resource.id==tree.resource.id:
			max_weight=maxf(max_weight,float(mel.weight))
			max_reach=maxf(max_reach,float(mel.reach))
			candidate_seen=true
		forbidden_contact=forbidden_contact or ((g.air>.01 or g.attack_at>=g.now) and mel.reach>.06)
		if mel.touching and mel.tree.resource.id==tree.resource.id:
			var glove:Vector3=mel.free_hand.global_position
			var radius:=Vector2(glove.x,glove.z).distance_to(tree.at)
			clearance=minf(clearance,radius-tree.bark)
			peak_error=minf(peak_error,glove.distance_to(mel.peak))
			touched=true
		if mel.squeeze>.51:
			hold_frames+=1
			var pose_side:float=mel.passage_side
			if prior_side!=0.0 and prior_side!=pose_side: side_changes+=1
			prior_side=pose_side
			if mode==&"walk" and line.has("mate") and mel.passage_a and mel.passage_b:
				if not mel.passage_a in [tree,line.mate] or not mel.passage_b in [tree,line.mate]: mismatches+=1
		deep=maxf(deep,float(mel.squeeze))
		var chest:Node3D=g.motion_keys.BodyPivot[0]
		var hold:Node3D=g.motion_keys.HandR[0]
		turn=maxf(turn,absf(chest.rotation.y-float(g.motion_keys.BodyPivot[2].y)))
		tuck=maxf(tuck,hold.position.x-float(g.motion_keys.HandR[1].x))
		var head:Node3D=g.motion_keys.HeadPivot[0]
		max_neck=maxf(max_neck,absf(head.rotation.y-float(g.motion_keys.HeadPivot[2].y)))
		points.append(g.position_xz)
	return {"weight":max_weight,"reach":max_reach,"neck":max_neck,"clearance":clearance,"error":peak_error,
		"touched":touched,"count":int(mel.contacts)-before,"seen":candidate_seen,"forbidden":forbidden_contact,"points":points,
		"recovered":mel.weight<.065 and mel.reach<.048 and mel.squeeze<.048,
		"pair":deep,"turn":turn,"tuck":tuck,"count_pair":int(mel.passages)-passages_before,"frames":hold_frames,
		"side_changes":side_changes,"mismatches":mismatches}

func orc_step(g:Node3D, foe:Dictionary, axis:Vector2, dt:float)->void:
	var old:Vector2=foe.at
	g.siege.elapsed+=dt
	g.siege._move(foe,old+axis*2.24*dt)
	var step:Vector2=foe.at-old
	g.siege._pose(foe,step.normalized(),step.length(),dt)

func orc_setup(g:Node3D,line:Dictionary,reversed:bool,rank:=0)->Dictionary:
	var axis:Vector2=-Vector2(line.axis) if reversed else line.axis
	var from:Vector2=line.lane-axis*1.95
	g.siege.spawn_index=rank
	g.siege._spawn({"type":"runner","portal":0,"x":from.x,"z":from.y,"rank":rank})
	var foe:Dictionary=g.siege.enemies.back()
	(foe.node as Node3D).rotation.y=atan2(-axis.x,-axis.y)
	return foe

func orc_pass(g:Node3D,line:Dictionary,reversed:bool,blocked_arm:=false,route_ai:=false)->Dictionary:
	var axis:Vector2=-Vector2(line.axis) if reversed else line.axis
	var foe:=orc_setup(g,line,reversed)
	var max_weight:=0.0
	var max_reach:=0.0
	var hit:=false
	var error:=INF
	var squeeze:=0.0
	g.position_xz=line.lane+axis.orthogonal()*6.0
	foe.carries_bow=blocked_arm
	# A destination beyond the actor supplies an entrance condition, not
	# frame-by-frame steering. The live _enemy chooses and collides the route.
	foe.goal=Vector2(line.lane)+axis*4.2
	# Measure the same length of path at the runner's actual speed.
	# The fixed-step pose fixture above covers 4.22 m in 113 frames.
	var frames := ceili(4.22/(float(foe.stats.speed)*STEP)) if route_ai else 113
	for i in frames:
		if route_ai:
			g.siege.elapsed+=STEP
			g.siege._enemy(foe,STEP)
		else: orc_step(g,foe,axis,STEP)
		var walk:Woodland=foe.get("woodland")
		if walk:
			max_weight=maxf(max_weight,walk.weight)
			squeeze=maxf(squeeze,walk.squeeze)
			max_reach=maxf(max_reach,walk.reach)
			if walk.touching and walk.tree.resource.id==line.tree.resource.id:
				error=minf(error,walk.free_hand.global_position.distance_to(walk.peak))
				hit=true
	var travel:Vector2=foe.at-Vector2(line.lane)+axis*1.95
	return {"hit":hit,"weight":max_weight,"reach":max_reach,"travel":travel.dot(axis),"error":error,"pair":squeeze}

func verify_case(g:Node3D,map:String)->void:
	# Two directions, same actual narrow passage; one is free hand, the
	# other axe side. Collision never changes to accommodate animation.
	var candidates:=tangents(g,10,true)
	if candidates.is_empty(): fail(map+" no living generated forest"); return
	var line:Dictionary=candidates[0]
	var a:=hero_pass(g,line)
	var b:=hero_pass(g,line,true)
	var flipped:=bool(b.touched)
	var hand:Dictionary=b if flipped else a
	var tool:Dictionary=a if flipped else b
	if not hand.touched or hand.count!=1 or hand.weight<.65 or hand.reach<.64 or hand.clearance<.033 or hand.error>.071 or not hand.recovered:
		fail(map+" free mitten missed living bark / repeated / recovery: "+str(hand).left(190))
	if tool.touched or tool.reach>.035 or tool.weight<.60: fail(map+" armed hand touched tree or failed turn")
	var jump:=hero_pass(g,line,flipped,&"jump")
	var combat:=hero_pass(g,line,flipped,&"combat")
	if jump.forbidden or combat.forbidden: fail(map+" brush interrupted jump or melee")
	var row: Dictionary=line.tree.resource
	row.hp=0
	g._fell(row,false)
	var felled:=hero_pass(g,line,flipped)
	if felled.touched or felled.seen: fail(map+" contacts invisibly after felling")
	var original:PackedVector2Array=hand.points
	var without:PackedVector2Array=felled.points
	for i in original.size():
		if original[i].distance_to(without[i])>.001:
			fail(map+" brush moves gameplay root at frame "+str(i))
			break
	row.hp=row.maxHp
	g._restore_resource(row.id)
	var reborn:=hero_pass(g,line,flipped)
	if not reborn.touched: fail(map+" living regrowth not brushable")
	# An otherwise standing asset may be hidden in previews. A valid
	# collision/HP entry alone must not trigger the pretend touch.
	var tree:Woodland.Trunk=line.tree
	tree.art.hide()
	var hidden:=hero_pass(g,line,flipped)
	tree.art.show()
	if hidden.touched or hidden.seen: fail(map+" hidden standing art still triggers bark reach")
	var foe_a:=orc_pass(g,line,false)
	var foe_b:=orc_pass(g,line,true)
	var reversed:=bool(foe_b.hit)
	var foe:Dictionary=foe_b if reversed else foe_a
	if not foe.hit or foe.reach<.58 or foe.weight<.56 or foe.travel<3.65:
		fail(map+" orc never plants spare hand by living bark "+str(foe_a)+str(foe_b))
	var armed:=orc_pass(g,line,reversed,true)
	if armed.reach>.035 or armed.weight<.48: fail(map+" orc banner/bow hijacked or no tuck")
	print("WOODLAND ",map," trees=",g.woodland.cells.size()," tree=",row.id,
		" hero=",str(hand).left(172)," armed=",tool.weight," orc=",foe,
		" probes=",g.woodland.offers," candidates=",g.woodland.visits)

func verify_pair(g:Node3D,map:String)->void:
	var slots:=paired_tangents(g,3)
	if slots.is_empty():
		fail(map+" no actual pair of nearby generated trees qualifies")
		return
	var line:Dictionary=slots[0]
	var a:=hero_pass(g,line)
	var reversed:=hero_pass(g,line,true)
	var foe:=orc_pass(g,line,false,false,true)
	var back:=orc_pass(g,line,true,false,true)
	var mate:Woodland.Trunk=line.mate
	var row:Dictionary=mate.resource
	row.hp=0
	g._fell(row,false)
	var one:=hero_pass(g,line)
	var one_back:=hero_pass(g,line,true)
	for i in a.points.size():
		if a.points[i].distance_to(one.points[i])>.001:
			fail(map+" dual passage changed movement at frame "+str(i))
			break
	row.hp=row.maxHp
	g._restore_resource(row.id)
	var away:=a if a.pair>.5 else reversed
	if a.pair<.56 or reversed.pair<.56 or away.frames<9 or away.turn<.62 or away.tuck<.21:
		fail(map+" paired pose isn't visually distinct in both directions")
	if a.count_pair!=1 or reversed.count_pair!=1 or a.mismatches+reversed.mismatches!=0 or a.side_changes+reversed.side_changes!=0:
		fail(map+" selected corridor or leading shoulder cycled")
	if not a.recovered or not reversed.recovered or one.pair>.075 or one_back.pair>.075:
		fail(map+" dead second tree or past the gap did not cancel paired posture")
	if minf(foe.pair,back.pair)<.56 or minf(foe.travel,back.travel)<3.7:
		fail(map+" live attacker AI did not traverse / honor the shared paired squeeze")
	print("WOODLAND PAIR ",map," ",line.tree.resource.id," + ",row.id," width=",line.width,
		" host=",a.pair,"/",reversed.pair," frames=",away.frames," yaw=",away.turn," tool tuck=",away.tuck,
		" removed mate=",one.pair,"/",one_back.pair," orc=",foe.pair,"/",back.pair,
		" travel=",foe.travel,"/",back.travel)

func verify_natural_wave(g:Node3D,map:String)->int:
	var seen:Dictionary={}
	var contacts:Dictionary={}
	var pairs:Dictionary={}
	var peak:=0
	var max_probes:=0
	var max_visits:=0
	var peak_near:=0
	var dt:=.04
	# Real wave director, real spawn/forest pockets and collision. A
	# spectator stands off the route; does not inject headings or encounters.
	g.engineering.spawn_switch.button_pressed=true
	g.siege.begin()
	var portal:Dictionary=g.data.meta.portals[g.siege.opening.queue[0].portal]
	g.position_xz=Vector2(portal.x,portal.z)+Vector2(12.5,7.1)
	for i in 900:
		var old_probes:int=g.woodland.offers
		var old_visits:int=g.woodland.visits
		var near:=0
		g.tick(dt,Vector2.ZERO)
		peak=maxi(peak,g.siege.enemies.size())
		for foe:Dictionary in g.siege.enemies:
			var walk:Woodland=foe.get("woodland")
			if not walk: continue
			near+=1
			if walk.weight>.42: seen[foe.id]=true
			if walk.contacts>0: contacts[foe.id]=true
			if walk.squeeze>.5: pairs[foe.id]=true
		peak_near=maxi(peak_near,near)
		max_probes=maxi(max_probes,int(g.woodland.offers)-old_probes)
		max_visits=maxi(max_visits,int(g.woodland.visits)-old_visits)
		if g.siege.phase!="wave": break
	print("WOODLAND WAVE ",map," peak=",peak," near=",peak_near," dodges=",seen.size(),
		" contacts=",contacts.size()," paired=",pairs.size()," max probes per 40ms=",max_probes," candidate checks=",max_visits)
	if peak<16 or seen.size()<2 or max_probes>36 or max_visits>128:
		fail(map+" no natural wave squeezes, or too many spatial queries")
	return contacts.size()

func pair_gallery(fort:Node3D,shot:String,folder:String)->void:
	var g:=open_main(fort)
	var passes:=paired_tangents(g,4)
	if passes.is_empty(): quit(2); return
	var line:Dictionary=passes[0]
	var axis:Vector2=line.axis
	var lane:Vector2=line.lane
	var hero:=shot!="paired-orc"
	var start:=lane-axis*2.35
	if shot=="paired-single":
		var tree:Woodland.Trunk=line.mate
		tree.resource.hp=0
		g._fell(tree.resource,false)
	g.position_xz=start
	g.yaw=atan2(-axis.x,-axis.y)
	g.woodland_walk.cancel(start,0.0)
	g.canvas.hide()
	var foe:=orc_setup(g,line,false) if not hero else {}
	if not hero:
		g.actor.hide()
		g.position_xz=lane+axis.orthogonal()*7.0
		foe.goal=lane+axis*4.2
	var side:=axis.orthogonal()
	# Look down the actual gap instead of putting the camera through a
	# foreground spruce. Pull back after the replant to frame the grove.
	for i in 74:
		var dt:=1.0/30.0
		if hero:
			g.tick(dt,axis*(.49/float(g.arcade_horde.SPEED)) if i<49 else Vector2.ZERO)
			g._update_view(dt)
		else:
			if i<48:
				g.siege.elapsed+=dt
				g.siege._enemy(foe,dt)
			else: orc_step(g,foe,Vector2.ZERO,dt)
		var at:Vector2=g.position_xz if hero else foe.at
		var focus:=lane.lerp(at,.53)
		var look:=Vector3(focus.x,g.ground(focus)+.90,focus.y)
		var wide:=smoothstep(39.0,66.0,float(i))
		var v:=axis*(3.52+wide*3.2)+side*(.35+wide*.40)
		g.cam.position=look+Vector3(v.x,.41+wide*1.95,v.y)
		g.cam.look_at(look)
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img.save_jpg(folder.path_join("%03d.jpg"%i),.94)!=OK: quit(3); return
	quit(0)

func gallery(fort:Node3D)->void:
	var shot:=OS.get_environment("WOODLAND_SHOT")
	var folder:=OS.get_environment("WOODLAND_CAPTURE")
	if shot.begins_with("paired"):
		await pair_gallery(fort,shot,folder)
		return
	var g:=open_main(fort)
	var lines:=tangents(g,5)
	if lines.is_empty(): quit(2); return
	var line:Dictionary=lines[0]
	var is_hero:=shot=="hero"
	var direction_test:=hero_pass(g,line,true) if is_hero else orc_pass(g,line,true)
	var flip:bool=direction_test.get("touched",direction_test.get("hit",false))
	g=open_main(fort)
	line=tangents(g,5)[0]
	var axis:Vector2=-Vector2(line.axis) if flip else line.axis
	var lane:Vector2=line.lane
	var start:=lane-axis*2.4
	g.position_xz=start
	g.yaw=atan2(-axis.x,-axis.y)
	g.woodland_walk.cancel(start,0.0)
	if g.canvas: g.canvas.hide()
	var foe:=orc_setup(g,line,flip) if not is_hero else {}
	if not is_hero: g.actor.hide()
	var view:=axis*.60-(lane-(line.tree as Woodland.Trunk).at).normalized()*.80
	if is_hero: view=axis*.84+(lane-(line.tree as Woodland.Trunk).at).normalized()*.53
	var v:=Vector3(view.x,0,view.y)
	for i in 108:
		var dt:=1.0/30.0
		if is_hero:
			g.tick(dt,axis*(.45/float(g.arcade_horde.SPEED)) if i<60 else Vector2.ZERO)
			g._update_view(dt)
		else:
			if i<68: orc_step(g,foe,axis,dt)
			else: orc_step(g,foe,Vector2.ZERO,dt)
		var at:Vector2=g.position_xz if is_hero else foe.at
		var framing:=lane.lerp(at,.57)
		var floor:float=g.ground(framing)
		var look:=Vector3(framing.x,floor+.955,framing.y)
		g.cam.position=look+v*lerpf(3.88,5.75,smoothstep(42.0,66.0,float(i)))+Vector3.UP*lerpf(.18,1.6,smoothstep(42.0,66.0,float(i)))
		g.cam.look_at(look)
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		if image.save_jpg(folder.path_join("%03d.jpg"%i),.94)!=OK: quit(3); return
	quit(0)

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	if OS.get_cmdline_user_args().has("--woodland-gallery"):
		await gallery(fort)
		return
	var wave:=OS.get_cmdline_user_args().has("--woodland-wave")
	var brushes:=0
	var g:=open_main(fort)
	var map:String=g.map_id
	if wave: brushes+=verify_natural_wave(g,map)
	else:
		verify_case(g,map)
		g=open_main(fort)
		verify_pair(g,map)
	if wave and brushes<1: fail("no bark contacts in the unsteered opening")
	fort.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
