extends SceneTree
# Boot the player's actual live menu scene and drive the same key/mouse path.
var failures:=PackedStringArray()
var completed:=0
var captures:=""
func _initialize() -> void: call_deferred("_main")

func check(ok:bool, text:String) -> void:
	if ok: completed+=1
	else:
		failures.append(text)
		push_error(text)

func key(code:Key, down:=true, shift:=false) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=down
	ev.shift_pressed=shift
	root.push_input(ev,true)

func mouse() -> void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.pressed=true
	ev.position=root.get_visible_rect().get_center()
	root.push_input(ev,true)
	ev.pressed=false
	root.push_input(ev,true)

func aim(g:Node3D, at:Vector2) -> void:
	var target:=Vector3(at.x,g.ground(at)+.02,at.y)
	g.cam.position=target+Vector3(0,5,7)
	g.cam.look_at(target,Vector3.UP)

func run(g:Node3D, seconds:float, travel:=Vector2.ZERO) -> void:
	for i in ceili(seconds/.0167): g.tick(.0167,travel)

func capture(name:String) -> void:
	if captures=="" or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"saved frame "+name)

func pick_spot(g:Node3D,tier:int,skip:Array) -> Vector2:
	g.build.storeys.story=tier
	for p in [Vector2(8,4),Vector2(-8,4),Vector2(8,0),Vector2(-8,0),Vector2(8,-4),Vector2(-8,-4),Vector2(6,-6),Vector2(-6,-6),Vector2(5,-9),Vector2(-10,-8),Vector2(-10,6)]:
		if skip.any(func(old): return p.distance_squared_to(old)<17.0): continue
		g.position_xz=p+Vector2.DOWN*3.5
		var row:Dictionary=g.build.snap("watchtower",p,0)
		if g.build._blueprint_reason(row)=="": return p
	return Vector2.INF

func at_base(g:Node3D,tower:Dictionary) -> void:
	g.air=0
	g.floor_id=""
	g.lift_velocity=0
	g.position_xz=g.watchtower._climb_spot(tower,false)
	g.actor.position=Vector3(g.position_xz.x,g.ground(g.position_xz),g.position_xz.y)

func in_view(g:Node3D,tower:Dictionary,min_range:float,max_range:float,outside:=Vector2.INF) -> Vector2:
	var survey:Node3D=g.watchtower
	var center:Vector2=survey.point(tower)
	var origin:=Vector3(center.x,survey._deck_y(tower)+1.61,center.y)
	for range_m in [min_range,(min_range+max_range)*.5,max_range]:
		for i in range(32):
			var p:=center+Vector2.RIGHT.rotated(TAU*float(i)/32.0)*float(range_m)
			if outside.is_finite() and p.distance_squared_to(outside)<=27.0*27.0: continue
			if not survey._terrain_visible(origin,Vector3(p.x,g.ground(p)+.92,p.y)): continue
			if g._blocked(p,p,0.0,.38,"",false): continue
			return p
	return Vector2.INF

func natural_screen(g:Node3D,tower:Dictionary) -> Dictionary:
	# Find a living resource tree that is the only occluder for a real enemy.
	# Toggle HP during candidate discovery only; restore it before the live test.
	var s:Node3D=g.watchtower
	var center:Vector2=s.point(tower)
	var eye:=Vector3(center.x,s._deck_y(tower)+1.61,center.y)
	for tree:Dictionary in g.resources.values():
		if tree.type!="tree" or int(tree.hp)<=0: continue
		var trunk:=Vector2(tree.x,tree.z)
		var dist:=center.distance_to(trunk)
		if dist<6.0 or dist>22.0: continue
		var heading:=center.direction_to(trunk)
		for after in [3.4,4.7,6.1]:
			var p:=trunk+heading*float(after)
			if center.distance_to(p)>25.7 or g._blocked(p,p,0.0,.38,"",false): continue
			var target:=Vector3(p.x,g.ground(p)+.92,p.y)
			if s._terrain_visible(eye,target): continue
			var hp0:int=tree.hp
			tree.hp=0
			var prime:bool=s._terrain_visible(eye,target)
			tree.hp=hp0
			if not prime: continue
			for i in range(12):
				var bin:=Vector2.RIGHT.rotated(TAU*float(i)/12.0)
				var stand:=trunk+bin*2.35
				if g._blocked(stand,stand,0.0,.33,"",false): continue
				g.position_xz=stand
				g.air=0
				g.floor_id=""
				if not g._line_clear(trunk,tree.id): continue
				g.cam.position=Vector3(stand.x,g.ground(stand)+1.23,stand.y)
				g.cam.look_at(Vector3(trunk.x,g.ground(trunk)+1.10,trunk.y),Vector3.UP)
				g.yaw=-atan2(-bin.x,bin.y)
				if g.pick()!=tree.id: continue
				return {"tree":tree,"spot":p,"stance":stand,"cam":g.cam.transform,"yaw":g.yaw}
	return {}

func test_natural_clear(g:Node3D,tower:Dictionary,label:String) -> void:
	var probe:=natural_screen(g,tower)
	check(not probe.is_empty(),label+" natural native spruce provides a valid sight obstruction")
	if probe.is_empty(): return
	var target:Vector2=probe.spot
	var s:Node3D=g.watchtower
	var tree:Dictionary=probe.tree
	g.siege.spawn_index+=1
	g.siege._spawn({"portal":0,"type":"runner","x":target.x,"z":target.y})
	var foe:Dictionary=g.siege.enemies[-1]
	foe.stun=12.0
	s.scan()
	check(not s.marks.has(foe.id),label+" standing resource spruce keeps real enemy hidden")
	var limit:=int(tree.hp)+2
	for i in range(limit):
		if tree.hp<=0: break
		g.position_xz=probe.stance
		g.yaw=probe.yaw
		g.cam.transform=probe.cam
		mouse()
		run(g,.49)
	check(tree.hp<=0,label+" player chops same innate spruce by ordinary LMB")
	s.scan()
	check(s.marks.has(foe.id),label+" tower immediately spots same stationary foe after tree fall")

func portrait(g:Node3D,row:Dictionary) -> void:
	var pos:=Vector3(row.x,g.ground(Vector2(row.x,row.z)),row.z)
	var h:float=g.watchtower.height(row)
	g.cam.position=pos+Vector3(4.55,h*.62+2.95,-10.8)
	g.cam.look_at(pos+Vector3(0,h*.66,0),Vector3.UP)
	g._update_hud()
	g.watchtower.minis.queue_redraw()

func _main() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): captures=arg.trim_prefix("--capture=")
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for label in ["compact","frontier"]:
		fort._open_live(label)
		var g:Node3D=fort.session
		g.set_physics_process(false)
		await process_frame
		g._set_play_focus(true)
		var s:Node3D=g.watchtower
		var b:Node3D=g.build
		check(is_instance_valid(s.minis),label+" real live minimap")
		key(KEY_E); key(KEY_E,false)
		key(KEY_TAB); key(KEY_TAB); key(KEY_4); mouse()
		check(b.selected=="watchtower",label+" E → Ярусы → 4 wheel item")
		check(b.records.is_empty() and b.blueprints.is_empty(),label+" wheel release never builds")
		key(KEY_V)
		check(b.storeys.story==2 and s.gate(2)!="",label+" camp II unlock check")
		key(KEY_V)
		var ground_i:=pick_spot(g,1,[])
		check(ground_i.is_finite(),label+" valid dry first tier spot")
		if not ground_i.is_finite(): continue
		aim(g,ground_i)
		mouse()
		check(b.blueprints.size()==1 and b.records.is_empty(),label+" own transparent blueprint through LMB")
		if b.blueprints.is_empty(): continue
		var draft:Dictionary=b.blueprints.values()[0]
		check(draft.story==1 and draft.node.is_visible_in_tree() and draft.paint.albedo_color.a<.5 and draft.cost=={"wood":5,"stone":2},label+" unpaid cost/opacity")
		if captures!="":
			portrait(g,draft)
			await capture(label+"-01-blueprint")
		var here:Vector2=s._climb_spot(draft,false)
		g.position_xz=here
		g.bag.wood=6
		g.bag.stone=3
		for i in range(7): key(KEY_F)
		check(b.records.size()==1 and g.bag.wood==1 and g.bag.stone==1 and g.stock.wood==8,label+" exact cost through F")
		if b.records.is_empty(): continue
		var lower:Dictionary=b.records.values()[0]
		check(lower.story==1 and lower.node.is_visible_in_tree() and is_equal_approx(s.height(lower),4.1),label+" genuine tier I geometry")
		b.hide_selection()
		g.progress.coins=9
		at_base(g,lower)
		check(not s.has_method("hire") and s.hint().contains("26 м") and not s.hint().contains(" K "),label+" passive tier I vision hint")
		key(KEY_K)
		key(KEY_K)
		check(g.progress.coins==9 and s.find_child("TowerScout_*",true,false)==null,label+" no NPC or coin charge on K")
		check(s.marks.is_empty(),label+" no contacts before assault")
		if captures!="":
			portrait(g,lower)
			await capture(label+"-02-tier-I")
		key(KEY_F)
		run(g,.63)
		check(not s.climb.is_empty() and g.air>.3 and g.floor_id=="",label+" ascending over time")
		run(g,2.4)
		check(g.floor_id==lower.id and is_equal_approx(g.air+g.ground(g.position_xz),s._deck_y(lower)),label+" hero mounted real deck")
		run(g,.24)
		check(g.floor_id==lower.id,label+" safe standing platform")
		key(KEY_F)
		run(g,2.9)
		check(g.floor_id=="" and g.air<.01 and s.climb.is_empty(),label+" physical descent returns to base")
		g.progress.camp_level=2
		var ground_ii:=pick_spot(g,2,[ground_i])
		check(ground_ii.is_finite(),label+" valid second tier spot")
		if not ground_ii.is_finite(): continue
		var tall_plan:String=b.stake_blueprint("watchtower",ground_ii,0)
		check(tall_plan!="" and b.blueprints[tall_plan].cost=={"wood":8,"stone":4},label+" exact tier II cost")
		if tall_plan=="": continue
		var high_bill:= {"wood":8,"stone":4,"shard":0}
		b.storeys.story=1
		b.contribute_blueprint(tall_plan,high_bill,12)
		check(b.records.size()==2 and high_bill.wood==0 and high_bill.stone==0,label+" raising/lowering V doesn't change submitted bill")
		var taller:Dictionary=b.records.values()[-1]
		check(taller.story==2 and taller.node.is_visible_in_tree() and is_equal_approx(s.height(taller),6.45),label+" real tier II geometry")
		var unfinished_at:=pick_spot(g,1,[ground_i,ground_ii,s._climb_spot(taller,false)])
		check(unfinished_at.is_finite(),label+" dry site for partial tower")
		if unfinished_at.is_finite():
			var plan:String=b.stake_blueprint("watchtower",unfinished_at,0)
			check(plan!="" and b.contribute_blueprint(plan,{"wood":1},1)==1 and b.blueprints.has(plan),label+" leave an unfinished watchtower")
		at_base(g,taller)
		check(s.hint().contains("42 м") and g.progress.coins==9,label+" automatic tier II coverage without fee")
		var aim_point:=in_view(g,taller,33.0,41.0,s.point(lower))
		check(aim_point.is_finite(),label+" open site from taller tier")
		if aim_point.is_finite():
			# Actual enemy scene controlled for distance/LOS. No fabricated minimap points.
			key(KEY_ENTER)
			# Wait through actual normal dusk, including its world/phase gate.
			g.day_cycle.tick(g.day_cycle.seconds_left()+.001)
			check(g.siege.phase=="wave",label+" wave start activates spotting")
			g.siege._spawn({"portal":0,"type":"runner","x":aim_point.x,"z":aim_point.y})
			var f:Dictionary=g.siege.enemies[-1]
			var id:String=f.id
			s.tick(s.SCAN)
			check(s.sources.size()==2 and s.sources.has(lower.id) and s.sources.has(taller.id),label+" only completed towers provide coverage")
			check(s.marks.has(id) and s.marks[id].observers==[taller.id] and s.marks.size()<=s.MAX_CONTACTS,label+" long range is visible on the minimap without hiring")
			at_base(g,taller)
			if captures!="":
				portrait(g,taller)
				await capture(label+"-04-tier-II-detects")
			# The actual foe disappears behind a probe using the same solid schema as map props.
			var origin:Vector2=s.point(taller)
			var near_end:Vector2=f.at
			var block:=origin.lerp(near_end,.96)
			g.buckets[Vector2i((block/5.0).floor())]=g.buckets.get(Vector2i((block/5.0).floor()),[]).duplicate()
			g.buckets[Vector2i((block/5.0).floor())].append([block.x,block.y,block.x,block.y,1.77,100,null,"QA obstructing wall"])
			s.scan()
			check(not s.marks.has(id),label+" blocked sight removes contact")
			g.buckets[Vector2i((block/5.0).floor())].pop_back()
			s.scan()
			check(s.marks.has(id),label+" contact reacquired after cover clears")
			f.hp=0
			s.scan()
			check(not s.marks.has(id),label+" death removes contact")
			f.hp=34
			s.scan()
			# Test actual climb interruption: free fall, no hanging in a missing ladder.
			at_base(g,taller)
			key(KEY_F)
			run(g,.46)
			check(not s.climb.is_empty() and g.air>.0,label+" climbing when tower fails")
			taller.hp=0
			s.tick(.01)
			check(not s.marks.has(id) and s.sources==[lower.id],label+" collapsed tower immediately removes its last known contacts")
			run(g,1.1)
			check(s.climb.is_empty() and g.floor_id=="" and g.air<.01,label+" tower collapse interrupts climb and lands safely")
			test_natural_clear(g,lower,label)
		print("WATCHTOWER ",label," live checks=",completed," failures=",failures.size())
		fort._leave_live()
		await process_frame
		fort._open_live(label,"creator",true)
		g=fort.session
		g.set_physics_process(false)
		await process_frame
		g._set_play_focus(true)
		g.creator.storage.auto=false
		b=g.build
		var p2:=pick_spot(g,2,[])
		var inv:Dictionary=g.stock.duplicate()
		var made:String=b.place("watchtower",p2,0)
		check(made!="" and g.stock==inv,label+" Creator free high tower")
		if made!="":
			var layout:Dictionary=g.creator.storage.capture()
			var creator_tower:Dictionary=b.records[made]
			var survey:Node3D=g.watchtower
			at_base(g,creator_tower)
			var coins:int=g.progress.coins
			key(KEY_K)
			check(survey.marks.is_empty() and survey.find_child("TowerScout_*",true,false)==null and g.progress.coins==coins,label+" Creator tower has no NPC")
			key(KEY_ENTER)
			survey.scan()
			check(g.siege.phase=="wave" and survey.sources==[made],label+" Creator tower enters trial with automatic vision")
			key(KEY_F)
			run(g,.71)
			check(not survey.climb.is_empty() and g.air>.3,label+" real climb in flight when trial stops")
			key(KEY_BACKSPACE)
			run(g,.07)
			var reset_row:Dictionary=b.records.get(made,{})
			check(g.siege.phase=="prep" and survey.marks.is_empty() and survey.sources.is_empty() and g.progress.coins==coins and reset_row.get("story",0)==2,label+" trial reset clears contacts but retains tier II")
			check(survey.climb.is_empty() and g.floor_id=="" and g.air<.03,label+" restored tower cannot resume pre-reset climb")
			check(layout.pieces[0].story==2 and g.creator.storage.apply(layout),label+" Creator saves/replays two-tier tower")
			key(KEY_ENTER)
			survey.tick(survey.SCAN)
			check(survey.sources.size()==1 and survey.find_child("TowerScout_*",true,false)==null,label+" reloaded tower automatically active without NPC")
			key(KEY_BACKSPACE)
		fort._leave_live()
		await process_frame
	print("WATCHTOWER SUMMARY ok=",failures.is_empty()," checks=",completed)
	quit(0 if failures.is_empty() else 1)
